local L = Gargul_L;

--[[
    Gargul Master Loot: master loot via group loot.

    Everyone opts in and Gargul rolls for them. Per item quality the master looter (the "pseudo ML")
    picks an action: random (everyone Greeds), self (everyone passes, the ML Needs) or assign
    (everyone waits, the ML picks who Needs). Item rules override that action for specific items.
    Untradable and legendary items are assigned unless they have an item rule.
    Qualities and item rules can also go to specific players: that's assign for everyone else,
    the ML's Gargul picks who Needs.
    This class owns the lifecycle of such a session: roster/version checks,
    activation, pausing/ending, persistence and resuming after a reload.
]]
---@type GL
local _, GL = ...;

GL.GargulMasterLoot = GL.GargulMasterLoot or {};

---@type Version
local Version = GL.Version;

local CommActions = GL.Data.Constants.Comm.Actions;
local Config = GL.Data.Constants.GargulMasterLoot;

--[[ CONSTANTS ]]
local CHECK_TIMER_ID = "GML.Mode.Check";
local RESUME_TIMER_ID = "GML.Mode.Resume";
local UNCONFIRMED_TIMER_ID = "GML.Mode.Unconfirmed";
local VALIDATE_TIMER_ID = "GML.Mode.Validate";
local LATE_JOINERS_TIMER_ID = "GML.Mode.LateJoiners";
local LOOT_METHOD_SWITCH_TIMER_ID = "GML.Mode.LootMethodSwitch";
local LOOT_METHOD_SWITCH_LISTENER_ID = "GMLModeLootMethodSwitchListener";
local BROADCAST_ACTIONS_TIMER_ID = "GML.Mode.BroadcastActions";
local UNREACHABLE_TIMER_ID = "GML.Mode.Unreachable";
local DEFAULT_ROLL_SECONDS = 60;
local LEGENDARY = 5;
local CHECK_DIALOG_AFTER = 45; -- Seconds before we tell the ML about players who aren't ready
local LATE_JOINER_NOTICE_AFTER = 30;
local UNCONFIRMED_TIMEOUT = 300; -- A client that opted in but never got confirmation from the ML gives up after this long
local ACTIONS_IN_FLIGHT_SECONDS = 10; -- Players can still be receiving actions we broadcast this recently
local ACTIONS_RESEND_SECONDS = 60; -- The same actions go to the same player at most this often
local HEALTHY_COLOR = "1EFF00";
local PROBLEM_COLOR = "F7922E";
local OFFLINE_COLOR = "9D9D9D";
local PLAYERS_PREFIX = "players:"; -- Actions that go to specific players: this and a PackMule target

---@class GargulMasterLootMode
---@field _initialized boolean
---@field _coverageFingerprint string|nil
---@field Session table|nil The active (or armed) session
---@field Members table Master looter only: identity => Entry (name, fqn, status, lastSeen ...)
---@field Check table|nil Master looter only: the roster check that precedes activation
---@field PendingOptIns table sessionID => true while the opt-in dialog of that session is open
---@field RefusedOptIns table sessionID => true for sessions we already told the user we refused
---@field resumePending boolean True between loading a persisted session and resuming it
---@field actionsChangedAt number|nil Master looter only: when we last broadcast changed actions
---@field ActionsSentTo table Master looter only: identity => { fingerprint, at } of the actions we last sent that player
local Mode = {
    _initialized = false,
    _coverageFingerprint = nil,
    Session = nil,
    Members = {},
    Check = nil,
    PendingOptIns = {},
    RefusedOptIns = {},
    resumePending = false,
    actionsChangedAt = nil,
    ActionsSentTo = {},
};

GL.GargulMasterLoot.Mode = Mode; ---@type GargulMasterLootMode

local ItemActions = Config.ItemActions;

--- What it is and what it takes, shown in the unit menu tooltip and on the settings page
Mode.PITCH = L["Master looter control, with Group Loot under the hood.\n\nLoot drops and rolls like normal Group Loot, Gargul just makes the rolls for everyone:\n- Anyone can loot, not just one person\n- Nobody has to remember to pass"];
Mode.REQUIREMENT = L["Everyone in the group needs Gargul and has to accept."];

--- Setting keys of the qualities the master looter picks an action for. Legendaries only listen to item rules.
Mode.QualityKeys = {
    [0] = "poor",
    [1] = "common",
    [2] = "uncommon",
    [3] = "rare",
    [4] = "epic",
};

--- Recipes get an action of their own, some are worth a lot more than their quality suggests
Mode.RECIPE_KEY = "recipe";

--- Every key the master looter picks an action for
Mode.ActionKeys = { "poor", "common", "uncommon", "rare", "epic", Mode.RECIPE_KEY, };

--- Why a member isn't protected (yet), keyed by Entry.status
Mode.StatusLabels = {
    waiting = L["has not responded (no Gargul, or too old a version?)"],
    prompted = L["has not answered the dialog yet"],
    declined = L["declined"],
    outdated = L["has a Gargul version that's too old"],
    mismatch = L["covers different items than you, you both need the latest Gargul"],
    busy = L["is already in another Gargul Master Loot session"],
    offline = L["is offline"],
};

--- A comparable, lowercase version of a player name that includes the realm (the last name on Forever)
---
---@param name string|nil
---@return string
function Mode.identity(name)
    if (type(name) ~= "string" or name == "") then
        return "";
    end

    if (GL.isForever) then
        return strlower(GL:storedPlayerName(name));
    end

    -- Neither player names nor realms in a full name contain spaces
    name = (strtrim(name):gsub("%s+", ""));
    if (not strfind(name, "-", 1, true)) then
        name = ("%s-%s"):format(name, GL.User.realm or "");
    end

    return strlower(name);
end
local identity = Mode.identity;

--- Identity of an entry returned by GL.User:groupMembers()
---
---@param Member table
---@return string
function Mode.memberIdentity(Member)
    return identity(Member.fqn or Member.name);
end
local memberIdentity = Mode.memberIdentity;

--- Strip UI escape sequences and newlines from text another player sent us, optionally capping its length
---
---@param text any
---@param maximumLength? number
---@return string|nil
function Mode.cleanText(text, maximumLength)
    if (type(text) ~= "string") then
        return nil;
    end

    text = text:gsub("|H.-|h(.-)|h", "%1")
        :gsub("|T.-|t", "")
        :gsub("|A.-|a", "")
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :gsub("|", "")
        :gsub("[\r\n]+", " ");
    text = strtrim(text);

    if (maximumLength and strlen(text) > maximumLength) then
        -- Don't leave half a multibyte character behind
        text = strsub(text, 1, maximumLength):gsub("[\192-\255][\128-\191]*$", "") .. "...";
    end

    return text ~= "" and text or nil;
end
local cleanText = Mode.cleanText;

---@return nil
function Mode:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    -- Resume a session that survived a reload / short disconnect
    local Saved = GL.DB.GargulMasterLoot.Session;
    if (type(Saved) == "table"
        and Saved.active
        and type(Saved.sessionID) == "string"
        and type(Saved.masterLooter) == "string"
    ) then
        self.Session = Saved;
        self.Members = type(Saved.Members) == "table" and Saved.Members or {};
        Saved.Members = self.Members;

        -- Group data isn't reliable right after logging in, validating now could end a perfectly fine session
        self.resumePending = true;
        self:engage();
        GL:after(10, RESUME_TIMER_ID, function () self:resume(); end);
    end

    GL.GargulMasterLoot.Monitor:resumeLateAwards();

    local validate = function ()
        -- GetLootMethod can lag behind its event, give it a moment
        GL:after(1, VALIDATE_TIMER_ID, function () self:validate(); end);
    end

    GL.Events:register("GMLModeLootMethodChangedListener", "PARTY_LOOT_METHOD_CHANGED", validate);
    GL.Events:register("GMLModeRosterChangedListener", "GL.GROUP_ROSTER_UPDATE_THROTTLED", function ()
        validate();
        self:rosterChanged();
    end);
    GL.Events:register("GMLModeLeftGroupListener", "GL.USER_LEFT_GROUP", function ()
        if (self.Session or self.Check) then
            self:finish(L["You left the group"]);
        end
    end);

    -- Changing an action mid-session applies to everyone right away
    GL.Events:register("GMLModeActionsChangedListener", "GL.SETTING_CHANGED", function (_, key)
        if (type(key) ~= "string"
            or (not strfind(key, "GargulMasterLoot.QualityActions", 1, true)
                and not strfind(key, "GargulMasterLoot.ItemRules", 1, true))
            or not self:isMasterLooter()
        ) then
            return;
        end

        GL:after(1, BROADCAST_ACTIONS_TIMER_ID, function ()
            self.actionsChangedAt = GetTime();
            self:broadcastActions();
        end);
    end);
end

---@return boolean
function Mode:isActive()
    return type(self.Session) == "table" and self.Session.active == true;
end

---@return string|nil
function Mode:masterLooterName()
    return self.Session and self.Session.masterLooter or nil;
end

---@return string
function Mode:masterLooterIdentity()
    if (not self.Session) then
        return "";
    end

    return identity(self.Session.masterLooterFqn or self.Session.masterLooter);
end

--- Is the current user the master looter of the active session?
---
---@return boolean
function Mode:isMasterLooter()
    return self:isActive() and self:masterLooterIdentity() == identity(GL.User.name);
end

--- Group loot (or need before greed) is the only loot method this mode works with
---
---@return boolean
function Mode:groupLootActive()
    local method = GL.GetLootMethod();

    -- Retail doesn't let you pick a loot method and it can fluctuate (dungeons, instance changes),
    -- so the loot method says nothing about whether the session is still valid there
    if (GL.isRetail) then
        return true;
    end

    return method == "group" or method == "needbeforegreed";
end

--- Find a group member by name
---
---@param name string
---@return table|nil
function Mode:groupMember(name)
    local wanted = identity(name);
    if (wanted == "") then
        return nil;
    end

    for _, Member in pairs(GL.User:groupMembers()) do
        if (memberIdentity(Member) == wanted) then
            return Member;
        end
    end

    return nil;
end

--- The master looter of the current session, if they're in our group
---
---@return table|nil
function Mode:masterLooterMember()
    if (not self.Session) then
        return nil;
    end

    return self:groupMember(self.Session.masterLooterFqn or self.Session.masterLooter);
end

--- The group member that sent this message
---
---@param Message CommMessage
---@return table|nil
function Mode:sender(Message)
    return self:groupMember(Message.senderFqn or (Message.Sender and Message.Sender.name));
end

--- Can the person who sent this message manage loot (lead or assist)?
---
---@param Message CommMessage
---@return boolean
function Mode:senderIsManager(Message)
    local Member = self:sender(Message);
    return Member ~= nil and (Member.isLeader or Member.hasAssist);
end

--- Did the master looter of the current session send this message?
---
---@param Message CommMessage
---@return boolean
function Mode:senderIsMasterLooter(Message)
    local Member = self:sender(Message);
    return self.Session ~= nil
        and Member ~= nil
        and memberIdentity(Member) == self:masterLooterIdentity();
end

---@param List table|nil
---@param value any
---@return boolean
local function contains(List, value)
    for _, entry in pairs(List or {}) do
        if (entry == value) then
            return true;
        end
    end

    return false;
end

---@param action any
---@return boolean
local function isAction(action)
    return action == ItemActions.RANDOM or action == ItemActions.SELF or action == ItemActions.ASSIGN;
end

--- The action that gives items to specific players
---
---@param target? string A PackMule target that only holds players, nothing to let the master looter assign
---@return string
function Mode.playersAction(target)
    return PLAYERS_PREFIX .. (target or "");
end

--- The players an action gives items to, nil when it's another action
---
---@param action any
---@return string|nil target A PackMule target, empty when no players are picked yet
function Mode.actionPlayers(action)
    if (type(action) ~= "string" or strsub(action, 1, #PLAYERS_PREFIX) ~= PLAYERS_PREFIX) then
        return nil;
    end

    return strsub(action, #PLAYERS_PREFIX + 1);
end

--- An action the master looter can pick, specific players included
---
---@param action any
---@return boolean
local function isOwnAction(action)
    return isAction(action) or Mode.actionPlayers(action) ~= nil;
end

--- What everyone else gets to know about an action: who's on a list of players is nobody else's business
---
---@param action string
---@return string
local function sharedAction(action)
    return Mode.actionPlayers(action) and ItemActions.ASSIGN or action;
end

--- Only the qualities and actions we know, everything else is dropped
---
---@param Actions any
---@return table
function Mode.sanitizeActions(Actions)
    local Clean = {};
    if (type(Actions) ~= "table") then
        return Clean;
    end

    for _, key in ipairs(Mode.ActionKeys) do
        if (isAction(Actions[key])) then
            Clean[key] = Actions[key];
        end
    end

    return Clean;
end

--- Do our own settings decide? Not while we're in someone else's session
---
---@return boolean
function Mode:usesOwnRules()
    return not self.Session or self:isMasterLooter();
end

--- The action per quality: the master looter's settings, or what the master looter sent us.
--- Specific players are assign here, see ownQualityActions.
---
---@return table
function Mode:qualityActions()
    if (not self:usesOwnRules()) then
        return self.Session.Actions or {};
    end

    local Actions = self:ownQualityActions();
    for key, action in pairs(Actions) do
        Actions[key] = sharedAction(action);
    end

    return Actions;
end

--- The master looter's own action per quality, specific players included
---
---@return table
function Mode:ownQualityActions()
    local Actions = {};
    for _, key in ipairs(self.ActionKeys) do
        local action = GL.Settings:get("GargulMasterLoot.QualityActions." .. key);
        Actions[key] = isOwnAction(action) and action or nil;
    end

    return Actions;
end

--- Only positive item IDs with an action we know, capped so a session message stays small
---
---@param Rules any
---@param withPlayers? boolean Keep rules for specific players, only the master looter's own settings have those
---@return table
function Mode.sanitizeItemRules(Rules, withPlayers)
    local Clean = {};
    if (type(Rules) ~= "table") then
        return Clean;
    end

    local itemIDs = {};
    for key, action in pairs(Rules) do
        local itemID = tonumber(key);
        if (itemID
            and itemID > 0
            and itemID == math.floor(itemID)
            and (isAction(action) or (withPlayers and isOwnAction(action)))
        ) then
            table.insert(itemIDs, itemID);
            Clean[itemID] = action;
        end
    end

    GL.ItemDataManager:preloadNames(Clean); -- itemAction matches them by name

    if (#itemIDs <= Config.maximumItemRules) then
        return Clean;
    end

    -- Sorted so the master looter and everyone else drop the same rules
    table.sort(itemIDs);
    for i = Config.maximumItemRules + 1, #itemIDs do
        Clean[itemIDs[i]] = nil;
    end

    return Clean;
end

--- The action per item ID: the master looter's settings, or what the master looter sent us.
--- Specific players are assign here, see ownItemRules.
---
---@return table
function Mode:itemRules()
    if (not self:usesOwnRules()) then
        return self.Session.ItemRules or {};
    end

    local Rules = self:ownItemRules();
    for itemID, action in pairs(Rules) do
        Rules[itemID] = sharedAction(action);
    end

    return Rules;
end

--- The master looter's own rules, keyed by numeric item ID, specific players included
---
---@return table
function Mode:ownItemRules()
    return self.sanitizeItemRules(GL.Settings:get("GargulMasterLoot.ItemRules", {}), true);
end

---@param itemID number|string
---@param action string
---@return boolean
function Mode:setItemRule(itemID, action)
    return self:setItemRules({ itemID, }, action);
end

--- Give all of these items the same action, either all of them get it or none do
---
---@param itemIDs table
---@param action string
---@return boolean
function Mode:setItemRules(itemIDs, action)
    if (type(itemIDs) ~= "table" or not isOwnAction(action)) then
        return false;
    end

    local Rules = self:ownItemRules();
    local Valid, Seen = {}, {};
    local added = 0;
    for _, itemID in pairs(itemIDs) do
        itemID = tonumber(itemID);
        if (itemID and itemID > 0 and itemID == math.floor(itemID) and not Seen[itemID]) then
            Seen[itemID] = true;
            table.insert(Valid, itemID);
            added = added + (Rules[itemID] and 0 or 1);
        end
    end

    if (#Valid == 0) then
        return false;
    end

    if (GL:count(Rules) + added > Config.maximumItemRules) then
        GL:warning((L["You can't have more than %d item rules"]):format(Config.maximumItemRules));
        return false;
    end

    for _, itemID in ipairs(Valid) do
        Rules[itemID] = action;
    end

    GL.Settings:set("GargulMasterLoot.ItemRules", Rules);

    return true;
end

---@param itemID number|string
---@return nil
function Mode:removeItemRule(itemID)
    self:removeItemRules({ itemID, });
end

---@param itemIDs table
---@return nil
function Mode:removeItemRules(itemIDs)
    local Rules = self:ownItemRules();
    for _, itemID in pairs(itemIDs or {}) do
        itemID = tonumber(itemID);
        if (itemID) then
            Rules[itemID] = nil;
        end
    end

    GL.Settings:set("GargulMasterLoot.ItemRules", Rules);
end

---@return nil
function Mode:clearItemRules()
    GL.Settings:set("GargulMasterLoot.ItemRules", {});
end

--- Quest items and companion pets keep their normal group loot roll
---
---@param Details table
---@param itemID number
---@return boolean
function Mode:isExcluded(Details, itemID)
    if (contains(GL.Data.Constants.TradableItems, itemID)) then
        return false;
    end

    if (Details.classID == GL.LE_ITEM_CLASS_MISCELLANEOUS
        and Details.subclassID == GL.LE_ITEM_MISCELLANEOUS_SUBCLASS_COMPANION_PET
    ) then
        return true;
    end

    return Details.classID == GL.LE_ITEM_CLASS_QUESTITEM;
end

--- What Gargul Master Loot does with an item, nil when it isn't covered. Covers everything that
--- triggers a group loot roll (>= threshold) except quest items and pets.
---
---@param Details table
---@param itemID number
---@return string|nil action
---@return string|nil players Master looter only: the PackMule target an assigned item goes to by itself
function Mode:itemAction(Details, itemID)
    local action = self:ruleForItem(Details, itemID);
    if (not action) then
        return nil;
    end

    return sharedAction(action), self.actionPlayers(action);
end

--- The action an item gets and what decided that
---
---@param Details table
---@param itemID number
---@param withOwnRules? boolean Use our own rules, also while we're in someone else's session
---@return string|nil action Specific players included, nil when the item isn't covered
---@return string reason Why it isn't covered when there's no action
function Mode:ruleForItem(Details, itemID, withOwnRules)
    if (type(Details) ~= "table" or not itemID or not tonumber(Details.quality)) then
        return nil, L["The item isn't loaded"];
    end

    local threshold = GetLootThreshold and tonumber(GetLootThreshold());
    if (threshold and Details.quality < threshold) then
        return nil, L["Nobody rolls: it's below your loot threshold"];
    end

    if (self:isExcluded(Details, itemID)) then
        return nil, L["Nothing changes: quest items and companion pets keep their normal group loot roll"];
    end

    -- An item rule is a deliberate choice, so it also beats the safety checks below
    local useOwnRules = withOwnRules or self:usesOwnRules();
    local ruleAction = GL.ItemDataManager:valueByName(useOwnRules and self:ownItemRules() or self:itemRules(), itemID);
    if (ruleAction) then
        return ruleAction, L["Item rule"];
    end

    -- The master looter can't trade legendary and untradable items, so the winner has to win the roll itself
    if (Details.quality >= LEGENDARY) then
        return ItemActions.ASSIGN, L["Legendary items are assigned by hand unless they have an item rule"];
    end

    -- PackMule never passes recipes in group loot, its master loot rules tell whether a recipe can be traded
    local isRecipe = Details.classID == GL.LE_ITEM_CLASS_RECIPE;
    local context = isRecipe and "master" or "gml";
    if (not GL.PackMule:isItemPassable(Details, itemID, context)) then
        return ItemActions.ASSIGN, GL.PackMule:unpassableReason(Details, itemID, context) or L["Items that can't be traded are skipped"];
    end

    local Actions = useOwnRules and self:ownQualityActions() or self:qualityActions();
    if (isRecipe) then
        return Actions[self.RECIPE_KEY] or ItemActions.ASSIGN, L["Recipes"];
    end

    return Actions[self.QualityKeys[Details.quality]] or ItemActions.SELF,
        L["%s quality rule"]:format(_G["ITEM_QUALITY" .. Details.quality .. "_DESC"] or tostring(Details.quality));
end

---@param Details table
---@param itemID number
---@return boolean
function Mode:isCovered(Details, itemID)
    return self:itemAction(Details, itemID) ~= nil;
end

--- START_LOOT_ROLL's roll time, in seconds
---
---@param rollTime any Milliseconds on most clients
---@return number
function Mode.rollSeconds(rollTime)
    rollTime = tonumber(rollTime);
    if (not rollTime or rollTime <= 0) then
        return DEFAULT_ROLL_SECONDS;
    end

    return rollTime >= 1000 and rollTime / 1000 or rollTime;
end

--- How long the master looter has to assign an item
---
---@param rollSeconds number
---@return number
function Mode.assignSeconds(rollSeconds)
    return math.max(rollSeconds - Config.assignMarginSeconds, rollSeconds * .5);
end

--- How long players wait for an assignment before they pass
---
---@param rollSeconds number
---@return number
function Mode.holdSeconds(rollSeconds)
    return math.max(rollSeconds - Config.holdMarginSeconds, rollSeconds * .75);
end

--- The roll type to pick: Need (when wanted), Greed or Transmog, whichever the item allows
---
---@param rollID number
---@param need boolean
---@return number|nil
function Mode.bestRoll(rollID, need)
    local Actions = GL.Data.Constants.GroupLootActions;
    local canNeed, canGreed, _, _, _, _, _, canTransmog = select(6, GetLootRollItemInfo(rollID));

    -- Retail hides Greed when Transmog is available
    if (need and canNeed) then
        return Actions.NEED;
    elseif (need and canTransmog) then
        return Actions.TRANSMOG;
    elseif (canGreed) then
        return Actions.GREED;
    elseif (canTransmog) then
        return Actions.TRANSMOG;
    end

    return nil;
end

--- Send the actions to everyone in the session (master looter only)
---
---@return nil
function Mode:broadcastActions()
    if (not self:isMasterLooter()) then
        return;
    end

    GL.CommMessage.new({
        action = CommActions.gmlActions,
        channel = "GROUP",
        content = self:actionsContent(self.Session.sessionID),
    }):send();
end

---@param sessionID string
---@return table
function Mode:actionsContent(sessionID)
    return {
        sessionID = sessionID,
        actions = self:qualityActions(),
        itemRules = self:itemRules(),
    };
end

--- Short summary of the actions and item rules we use. Clients send theirs so the master looter
--- can spot anyone that missed an update without sending all item rules around.
---
---@return string
function Mode:actionsFingerprint()
    local Actions, Rules = self:qualityActions(), self:itemRules();
    local Parts = {};

    for _, key in ipairs(self.ActionKeys) do
        table.insert(Parts, Actions[key] or "-");
    end

    local itemIDs = {};
    for itemID in pairs(Rules) do
        table.insert(itemIDs, itemID);
    end

    table.sort(itemIDs);
    for _, itemID in ipairs(itemIDs) do
        table.insert(Parts, itemID .. Rules[itemID]);
    end

    return tostring(GL:stringHash(table.concat(Parts, ",")));
end

--- A player whose fingerprint doesn't match ours missed an update, send them our actions again
---
---@param Entry table
---@param fingerprint any What the player told us they have
---@param sessionID string
---@return nil
function Mode:resendActionsIfStale(Entry, fingerprint, sessionID)
    if (type(fingerprint) ~= "string") then
        return;
    end

    local current = self:actionsFingerprint();
    if (fingerprint == current) then
        return;
    end

    local now = GetTime();
    if (self.actionsChangedAt and now - self.actionsChangedAt < ACTIONS_IN_FLIGHT_SECONDS) then
        return;
    end

    local id = identity(Entry.fqn or Entry.name);
    local Sent = self.ActionsSentTo[id];
    if (Sent and Sent.fingerprint == current and now - Sent.at < ACTIONS_RESEND_SECONDS) then
        return;
    end

    self.ActionsSentTo[id] = { fingerprint = current, at = now, };

    GL.CommMessage.new({
        action = CommActions.gmlActions,
        channel = "WHISPER",
        recipient = Entry.fqn or Entry.name,
        content = self:actionsContent(sessionID),
    }):send();
end

--- The master looter changed an action
---
---@param Message CommMessage
---@return nil
function Mode:onActions(Message)
    local content = Message.content;

    if (Message.Sender.isSelf
        or type(content) ~= "table"
        or not self.Session
        or self.Session.sessionID ~= content.sessionID
        or not self:senderIsMasterLooter(Message)
    ) then
        return;
    end

    self.Session.Actions = self.sanitizeActions(content.actions);
    self.Session.ItemRules = self.sanitizeItemRules(content.itemRules);
    self:persist();
end

--- Fingerprint of the rules that decide which items are covered. Everyone in a session needs the same one,
--- otherwise players pass on items the master looter doesn't expect (or the other way around).
---
---@return string
function Mode:coverageFingerprint()
    if (self._coverageFingerprint) then
        return self._coverageFingerprint;
    end

    local Constants = GL.Data.Constants;
    local Parts = { tostring(Config.coverageRulesVersion), };

    for _, List in ipairs({
        Constants.TradableItems or {},
        Constants.UntradableItems or {},
        GL.PackMule and GL.PackMule.itemClassIDsToIgnore or {},
    }) do
        local Sorted = {};
        for _, value in pairs(List) do
            table.insert(Sorted, tonumber(value) or 0);
        end

        table.sort(Sorted);
        table.insert(Parts, table.concat(Sorted, ","));
    end

    self._coverageFingerprint = tostring(GL:stringHash(table.concat(Parts, ";")));

    return self._coverageFingerprint;
end

--- Persist the current session so we can resume after a reload
---
---@return nil
function Mode:persist()
    GL.DB.GargulMasterLoot.Session = self.Session;

    if (self.Session and GL.User.isPseudoMasterLooter) then
        self.Session.Members = self.Members;
    end
end

--- Start Monitor or Client depending on our role in the current session
---
---@return nil
function Mode:engage()
    if (not self.Session) then
        return;
    end

    if (self:masterLooterIdentity() == identity(GL.User.name)) then
        GL.User.isPseudoMasterLooter = true;
        GL.GargulMasterLoot.Monitor:start(true);
        GL.GargulMasterLoot.Monitor:resetClocks(); -- GetTime() restarts with every session of the game client
        return;
    end

    GL.GargulMasterLoot.Client:start();
end

--- Called shortly after a reload/login
---
---@return nil
function Mode:resume()
    self.resumePending = false;

    if (not self.Session) then
        return;
    end

    GL.User:refresh();
    self:validate();

    if (not self.Session) then
        return;
    end

    if (GL.User.isPseudoMasterLooter) then
        GL.GargulMasterLoot.Monitor:resetClocks();
        GL:success(L["Gargul Master Loot resumed"]);
        self:remindAboutAutoRoll();
        GL.GargulMasterLoot.Monitor:checkBagSpace();
        self:verifyMembers();
        return;
    end

    GL.GargulMasterLoot.Client:requestSync();
end

--- After a reload we can't tell who still has the session, so everyone who opted in is asked again.
--- Players that still have it confirm without seeing anything, anyone who lost it gets the opt-in dialog.
---
---@return nil
function Mode:verifyMembers()
    local Recipients = {};
    for _, Entry in pairs(self.Members) do
        if (Entry.status == "accepted" and Entry.online ~= false) then
            table.insert(Recipients, Entry);
        end
    end

    if (#Recipients == 0) then
        return;
    end

    -- One group message instead of a copy of every item rule per player. Anyone who lost the session
    -- sends a fingerprint when accepting again and gets the item rules then.
    self:broadcastActions();
    self:sendOptInRequest(self.Session, Recipients, true);
    self:warnAboutUnanswered(Recipients);
end

--- Warn the master looter about players that don't answer an opt-in request
---
---@param Entries table
---@return nil
function Mode:warnAboutUnanswered(Entries)
    local askedAt = GetTime();

    GL:after(10, UNREACHABLE_TIMER_ID, function ()
        local Unreachable = {};
        for _, Entry in pairs(Entries) do
            if ((Entry.lastSeen or 0) < askedAt and self.Members and self.Members[identity(Entry.fqn or Entry.name)] == Entry) then
                table.insert(Unreachable, Entry.name);
            end
        end

        if (#Unreachable > 0) then
            GL:warning((L["Gargul Master Loot: no answer from %s, their Gargul is probably disabled"]):format(table.concat(Unreachable, ", ")));
        end
    end);
end

--- With auto roll off nobody wins an item the master looter forgets to roll on
---
---@return nil
function Mode:remindAboutAutoRoll()
    if (GL.Settings:get("GargulMasterLoot.autoRoll")) then
        return;
    end

    GL:warning(L["Gargul Master Loot: auto roll is off, remember to Need on every item. Everyone else passes, so nobody wins what you don't roll on"]);
end

--[[ MASTER LOOTER: START / ROSTER CHECK / ACTIVATE ]]

--- Start a new Gargul Master Loot session (the current user becomes the master looter)
---
---@return boolean
function Mode:start()
    GL.User:refresh();

    if (self:isActive()) then
        if (self:isMasterLooter()) then
            GL:warning(L["Gargul Master Loot is already running, use /gl gml stop to end it"]);
        else
            GL:warning((L["%s is already running Gargul Master Loot, they have to stop it first"]):format(self.Session.masterLooter));
        end

        return false;
    end

    if (self.Check) then
        GL:warning(L["Gargul Master Loot is already starting, use /gl gml stop to cancel it"]);
        return false;
    end

    if (not GL.User.isInGroup) then
        GL:warning(L["You need to be in a group to use Gargul Master Loot"]);
        return false;
    end

    if (not GL.User.isLead and not GL.User.hasAssist) then
        GL:warning(L["Only the group leader or an assistant can start Gargul Master Loot"]);
        return false;
    end

    if (not self:groupLootActive()) then
        return self:offerGroupLoot();
    end

    local selfIdentity = identity(GL.User.name);
    local numberOfOtherMembers = 0;
    for _, Member in pairs(GL.User:groupMembers()) do
        if (memberIdentity(Member) ~= selfIdentity) then
            numberOfOtherMembers = numberOfOtherMembers + 1;
        end
    end

    if (numberOfOtherMembers == 0) then
        GL:warning(L["You're the only one in the group"]);
        return false;
    end

    self.Check = {
        sessionID = GL:uuid(),
        startedAt = GetTime(),
        dialogShownAt = nil,
        Members = {},
    };

    self:syncMembers(self.Check.Members);
    self:sendOptInRequest(self.Check);

    GL:message(L["Gargul Master Loot: waiting for everyone to accept..."]);
    GL:interval(1, CHECK_TIMER_ID, function () self:checkProgress(); end);

    return true;
end

--- Offer to switch to group loot first, only the group leader can change the loot method
---
---@return boolean
function Mode:offerGroupLoot()
    if (not GL.User.isLead) then
        GL:warning(L["Ask the group leader to set the loot method to Group Loot before starting Gargul Master Loot"]);
        return false;
    end

    local threshold = GetLootThreshold and tonumber(GetLootThreshold());
    local thresholdName = threshold and _G[("ITEM_QUALITY%d_DESC"):format(threshold)] or "?";

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Switch the loot method to Group Loot and start Gargul Master Loot? It covers %s or better items (your loot threshold), except quest items and pets."]):format(thresholdName),
        OnYes = function ()
            self:switchToGroupLootAndStart();
        end,
    });

    return false;
end

--- Change the loot method to group loot and start once the change went through
---
---@return nil
function Mode:switchToGroupLootAndStart()
    if (UnitAffectingCombat("player")) then
        GL:warning(L["You can't change the loot method while in combat"]);
        return;
    end

    GL.Events:register(LOOT_METHOD_SWITCH_LISTENER_ID, "PARTY_LOOT_METHOD_CHANGED", function ()
        GL.Events:unregister(LOOT_METHOD_SWITCH_LISTENER_ID);

        -- Replaces the timeout below. GetLootMethod can lag behind its event.
        GL:after(1, LOOT_METHOD_SWITCH_TIMER_ID, function ()
            if (not self:groupLootActive()) then
                GL:warning(L["The loot method didn't change to Group Loot, Gargul Master Loot was not started"]);
                return;
            end

            self:start();
        end);
    end);

    GL:after(5, LOOT_METHOD_SWITCH_TIMER_ID, function ()
        GL.Events:unregister(LOOT_METHOD_SWITCH_LISTENER_ID);
        GL:warning(L["The loot method didn't change to Group Loot, Gargul Master Loot was not started"]);
    end);

    GL.SetLootMethod("group");
end

--- Make sure Members holds exactly the people currently in our group (except us)
---
---@param Members table
---@return nil
function Mode:syncMembers(Members)
    local PresentIdentities = {};
    local selfIdentity = identity(GL.User.name);

    for _, Member in pairs(GL.User:groupMembers()) do
        local id = memberIdentity(Member);

        if (id ~= selfIdentity) then
            PresentIdentities[id] = true;

            local Entry = Members[id];
            if (not Entry) then
                Entry = { status = "waiting", lastSeen = GetTime(), joinedAt = GetTime(), };
                Members[id] = Entry;
            end

            Entry.name = Member.name;
            Entry.fqn = Member.fqn;
            Entry.unit = GL:storedPlayerName(GL:iEquals(Member.realm, GL.User.realm) and Member.name or Member.fqn);
            Entry.online = Member.online ~= false;
        end
    end

    for id in pairs(Members) do
        if (not PresentIdentities[id]) then
            Members[id] = nil;
        end
    end
end

--- Ask everyone (or just the given recipients) to opt in
---
---@param Context table Either self.Check or self.Session
---@param Recipients table|nil Entries, nil to ask the entire group
---@param withoutItemRules? boolean
---@return nil
function Mode:sendOptInRequest(Context, Recipients, withoutItemRules)
    local content = {
        sessionID = Context.sessionID,
        minimumVersion = Config.minimumVersion,
        coverage = self:coverageFingerprint(),
        actions = self:qualityActions(),
        itemRules = not withoutItemRules and self:itemRules() or nil,
    };

    local onResponse = function (Response) self:onOptInResponse(Response); end;

    if (not Recipients) then
        GL.CommMessage.new({
            action = CommActions.gmlOptInRequest,
            channel = "GROUP",
            content = content,
            onResponse = onResponse,
        }):send();

        return;
    end

    for _, Entry in pairs(Recipients) do
        GL.CommMessage.new({
            action = CommActions.gmlOptInRequest,
            channel = "WHISPER",
            recipient = Entry.fqn or Entry.name,
            content = content,
            onResponse = onResponse,
        }):send();
    end
end

--- The ML's view of a response to our opt-in request
---
---@param Response CommMessage
---@return nil
function Mode:onOptInResponse(Response)
    local Context = self.Check or self.Session;
    local content = Response.content;

    if (not Context
        or type(content) ~= "table"
        or content.sessionID ~= Context.sessionID
    ) then
        return;
    end

    local Members = self.Check and self.Check.Members or self.Members;
    local Entry = Members[identity(Response.senderFqn or (Response.Sender and Response.Sender.name))];
    if (not Entry) then
        return;
    end

    Entry.lastSeen = GetTime();

    -- Only one session per group: whoever runs the other one has to stop it first
    if (content.state == "busy") then
        Entry.status = "busy";

        if (self.Check) then
            self:cancelCheck((L["%s is already running Gargul Master Loot, they have to stop it first"]):format(
                cleanText(content.masterLooter, 50) or Entry.name
            ));
        end

        return;
    end

    if (type(Response.version) ~= "string"
        or not Version:leftIsNewerThanOrEqualToRight(Response.version, Config.minimumVersion)
    ) then
        Entry.status = "outdated";
        return;
    end

    Entry.version = Response.version;

    if (content.coverage ~= self:coverageFingerprint()) then
        Entry.status = "mismatch";
        return;
    end

    if (content.state == "accepted") then
        Entry.status = "accepted";
        Entry.heartbeatViolation = nil;
        Entry.logoutAt = nil;
        Entry.graceUntil = GetTime() + Config.graceSeconds;

        -- Players that opt in to a running session missed the activation, their Gargul leaves the session without it
        if (not self.Check) then
            GL.CommMessage.new({
                action = CommActions.gmlActivate,
                channel = "WHISPER",
                recipient = Entry.fqn or Entry.name,
                content = { sessionID = Context.sessionID, },
            }):send();
        end

        self:resendActionsIfStale(Entry, content.actionsFingerprint, Context.sessionID);
    elseif (content.state == "declined") then
        Entry.status = "declined";
    else
        -- Also when we had them as accepted: their Gargul lost the session and shows the opt-in dialog again
        Entry.status = "prompted";
    end
end

--- Entries (of a Members table) that are not yet opted in
---
---@param Members table
---@return table
function Mode:notReady(Members)
    local NotReady = {};

    for _, Entry in pairs(Members) do
        if (Entry.status ~= "accepted") then
            table.insert(NotReady, Entry);
        end
    end

    table.sort(NotReady, function (a, b) return (a.name or "") < (b.name or ""); end);

    return NotReady;
end

--- Called every second while we're waiting for people to opt in
---
---@return nil
function Mode:checkProgress()
    local Check = self.Check;
    if (not Check) then
        GL:cancelTimer(CHECK_TIMER_ID);
        return;
    end

    GL.User:refresh();

    if (not GL.User.isInGroup or not self:groupLootActive()) then
        self:cancelCheck(L["The group or loot method changed"]);
        return;
    end

    self:syncMembers(Check.Members);

    local NotReady = self:notReady(Check.Members);
    if (#NotReady == 0) then
        GL.Interface.GargulMasterLoot.RosterCheck:hide();
        self:activate();
        return;
    end

    local blockedForGood = false;
    for _, Entry in pairs(NotReady) do
        if (Entry.status == "declined" or Entry.status == "outdated" or Entry.status == "mismatch") then
            blockedForGood = true;
        end
    end

    local waited = GetTime() - Check.startedAt;
    if (not Check.dialogShownAt
        and (waited >= CHECK_DIALOG_AFTER or (blockedForGood and waited >= 5))
    ) then
        Check.dialogShownAt = GetTime();

        GL.Interface.GargulMasterLoot.RosterCheck:show(NotReady, {
            remove = function ()
                self:removeNotReady(Check);
            end,
            retry = function ()
                self:askAgain();
            end,
            cancel = function ()
                self:cancelCheck(L["Cancelled"]);
            end,
        });
    end
end

--- Can we remove players from the group? Party members can only be removed by the leader.
---
---@return boolean
function Mode:canRemovePlayers()
    return GL.User.isLead or (GL.User.isInRaid and GL.User.hasAssist);
end

--- Offer to remove the players that keep the roster check from passing. Players that are still
--- looking at the opt-in dialog are left alone.
---
---@param Check table
---@return nil
function Mode:removeNotReady(Check)
    -- Keep checking, the roster check dialog shows again if nothing changes
    Check.startedAt = GetTime();
    Check.dialogShownAt = nil;

    if (not self:canRemovePlayers()) then
        GL:warning(L["Only the group leader can remove players from a party"]);
        return;
    end

    local Removable, Names = {}, {};
    for _, Entry in pairs(self:notReady(Check.Members)) do
        if (Entry.status ~= "prompted" or Entry.online == false) then
            table.insert(Removable, Entry);
            table.insert(Names, Entry.name);
        end
    end

    if (#Removable == 0) then
        GL:message(L["Everyone who isn't ready yet is still answering the dialog, give them a moment"]);
        return;
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Remove %s from the group?"]):format(table.concat(Names, ", ")),
        OnYes = function ()
            if (self.Check ~= Check) then
                return;
            end

            for _, Entry in pairs(Removable) do
                if (Entry.status ~= "accepted") then
                    UninviteUnit(Entry.unit or Entry.name);
                end
            end
        end,
    });
end

--- Ask everyone who isn't ready yet (and is online) to opt in again
---
---@return boolean
function Mode:askAgain()
    local Context = self.Check or (self:isMasterLooter() and self.Session) or nil;
    if (not Context) then
        return false;
    end

    local Members = self.Check and self.Check.Members or self.Members;
    local Recipients = {};
    for _, Entry in pairs(self:notReady(Members)) do
        if (Entry.online ~= false) then
            table.insert(Recipients, Entry);
        end
    end

    -- Members that opted in but went quiet (Gargul disabled, reloading...) can't be trusted either
    local Quiet = {};
    if (not self.Check) then
        for _, Entry in pairs(Members) do
            if (Entry.status == "accepted"
                and Entry.online ~= false
                and (Entry.heartbeatViolation or Entry.logoutAt or Entry.tamperReason)
            ) then
                table.insert(Recipients, Entry);
                table.insert(Quiet, Entry);
            end
        end
    end

    if (self.Check) then
        self.Check.startedAt = GetTime();
        self.Check.dialogShownAt = nil;
    end

    if (#Recipients == 0) then
        GL:message(L["Everyone who's online is opted in"]);
        return false;
    end

    self:sendOptInRequest(Context, Recipients);
    GL:message((L["Gargul Master Loot: asked %d players again"]):format(#Recipients));

    if (#Quiet > 0) then
        self:warnAboutUnanswered(Quiet);
    end

    return true;
end

--- Abort the roster check
---
---@param reason string
---@return nil
function Mode:cancelCheck(reason)
    local Check = self.Check;
    if (not Check) then
        return;
    end

    GL:cancelTimer(CHECK_TIMER_ID);
    GL.Interface.GargulMasterLoot.RosterCheck:hide();
    self.Check = nil;

    -- Players that already accepted are armed, release them
    GL.CommMessage.new({
        action = CommActions.gmlEnd,
        channel = "GROUP",
        content = { sessionID = Check.sessionID, reason = reason, },
    }):send();

    GL:warning((L["Gargul Master Loot was not started: %s"]):format(reason));
end

--- Everyone opted in, make it official
---
---@return nil
function Mode:activate()
    local Check = self.Check;
    if (not Check) then
        return;
    end

    GL:cancelTimer(CHECK_TIMER_ID);
    self.Check = nil;

    self.Members = Check.Members;
    self.Session = {
        active = true,
        sessionID = Check.sessionID,
        masterLooter = GL.User.name,
        masterLooterFqn = GL.User.fqn,
        startedAt = GetServerTime(),
    };

    GL.User.isPseudoMasterLooter = true;
    self:persist();

    GL.CommMessage.new({
        action = CommActions.gmlActivate,
        channel = "GROUP",
        content = { sessionID = self.Session.sessionID, },
    }):send();

    GL.GargulMasterLoot.Monitor:start();
    GL.Events:fire("GL.GML_STARTED");

    GL:success(L["Gargul Master Loot is active. Gargul rolls for everyone using the action you picked per item quality (Gargul settings > Gargul Master Loot)."]);
    self:remindAboutAutoRoll();
    GL.GargulMasterLoot.Monitor:checkBagSpace();
end

--[[ ENDING ]]

--- End the session on request of the user (master looter or group leader)
---
---@return boolean
function Mode:stop()
    GL.User:refresh();

    if (self.Check) then
        self:cancelCheck(L["Cancelled"]);
        return true;
    end

    if (not self:isActive()) then
        GL:warning(L["Gargul Master Loot is not active"]);
        return false;
    end

    if (not GL.User.isPseudoMasterLooter and not GL.User.isLead) then
        GL:warning(L["Only the master looter or the group leader can stop Gargul Master Loot"]);
        return false;
    end

    GL.CommMessage.new({
        action = CommActions.gmlEnd,
        channel = "GROUP",
        content = { sessionID = self.Session.sessionID, reason = L["Stopped by the master looter or group leader"], },
    }):send();

    self:finish(L["Stopped by you"]);

    return true;
end

--- Clear everything about the current session locally
---
---@param reason string
---@return nil
function Mode:finish(reason)
    local hadSession = self.Session ~= nil;
    local sessionID = self.Session and self.Session.sessionID;

    GL:cancelTimer({ CHECK_TIMER_ID, RESUME_TIMER_ID, UNCONFIRMED_TIMER_ID, LATE_JOINERS_TIMER_ID, BROADCAST_ACTIONS_TIMER_ID, UNREACHABLE_TIMER_ID, });

    self.resumePending = false;
    self.Session = nil;
    self.Members = {};
    self.Check = nil;
    self.RefusedOptIns = {};
    self.actionsChangedAt = nil;
    self.ActionsSentTo = {};
    GL.User.isPseudoMasterLooter = false;
    GL.DB.GargulMasterLoot.Session = nil;

    GL.GargulMasterLoot.Monitor:stop();
    GL.GargulMasterLoot.Client:stop();
    GL.Interface.GargulMasterLoot.RosterCheck:hide();
    GL.Interface.GargulMasterLoot.OptIn:hide(sessionID);

    if (hadSession) then
        GL.Events:fire("GL.GML_ENDED");
        GL:warning((L["Gargul Master Loot ended: %s"]):format(reason or ""));
    end
end

--- Pause (end) the session when the conditions it relies on no longer hold
---
---@return nil
function Mode:validate()
    if (not self.Session or self.resumePending) then
        return;
    end

    GL.User:refresh();

    local reason;
    if (not GL.User.isInGroup) then
        reason = L["You're no longer in a group"];
    else
        local method = GL.GetLootMethod();

        if (method and not self:groupLootActive()) then
            reason = L["The loot method changed"];
        else
            local MasterLooter = self:masterLooterMember();

            if (not MasterLooter) then
                reason = L["The master looter left the group"];
            elseif (not MasterLooter.isLeader and not MasterLooter.hasAssist) then
                reason = L["The master looter no longer has lead or assist"];
            end
        end
    end

    if (not reason) then
        return;
    end

    -- Make sure everyone else hears about it as well
    if (GL.User.isPseudoMasterLooter) then
        GL.CommMessage.new({
            action = CommActions.gmlEnd,
            channel = "GROUP",
            content = { sessionID = self.Session.sessionID, reason = reason, },
        }):send();
    end

    self:finish(reason);
end

--[[ STATUS ]]

--- How a member is doing, and whether that's fine
---
---@param Entry table
---@return string label
---@return string color
function Mode:memberStatus(Entry)
    if (Entry.online == false) then
        return self.StatusLabels.offline, OFFLINE_COLOR;
    end

    if (Entry.status ~= "accepted") then
        return self.StatusLabels[Entry.status] or tostring(Entry.status), PROBLEM_COLOR;
    end

    if (Entry.tamperReason) then
        return (L["auto-pass problem: %s"]):format(Entry.tamperReason), PROBLEM_COLOR;
    end

    if (Entry.heartbeatViolation) then
        return L["no sign of Gargul lately"], PROBLEM_COLOR;
    end

    if (Entry.logoutAt) then
        return L["logged out or reloading"], PROBLEM_COLOR;
    end

    return L["protected"], HEALTHY_COLOR;
end

--- A protected summary in Lines and one line per member in MemberLines, problems first
---
---@param Lines table
---@param MemberLines table
---@param Members table
---@return nil
function Mode:appendMemberLines(Lines, MemberLines, Members)
    local Rows = {};
    local protected = 0;

    for _, Entry in pairs(Members) do
        local label, color = self:memberStatus(Entry);
        if (color == HEALTHY_COLOR) then
            protected = protected + 1;
        end

        table.insert(Rows, { name = Entry.name or "?", label = label, color = color, });
    end

    table.sort(Rows, function (a, b)
        if ((a.color == HEALTHY_COLOR) ~= (b.color == HEALTHY_COLOR)) then
            return b.color == HEALTHY_COLOR;
        end

        return a.name < b.name;
    end);

    table.insert(Lines, (L["%d of %d players protected"]):format(protected, #Rows));

    for _, Row in ipairs(Rows) do
        table.insert(MemberLines, ("|c00%s%s|r %s"):format(Row.color, Row.name, Row.label));
    end
end

--- A human readable overview of the current session, with the member list kept apart
---
---@return table Lines
---@return table MemberLines
function Mode:status()
    local Lines = {};
    local MemberLines = {};

    if (self.Check) then
        table.insert(Lines, (L["Starting: waiting for everyone to accept (%d seconds so far)"]):format(math.floor(GetTime() - self.Check.startedAt)));
        self:appendMemberLines(Lines, MemberLines, self.Check.Members);

        return Lines, MemberLines;
    end

    if (not self:isActive()) then
        table.insert(Lines, L["Gargul Master Loot is not active"]);

        return Lines, MemberLines;
    end

    if (self:isMasterLooter()) then
        table.insert(Lines, L["Active, you're the master looter"]);
        table.insert(Lines, (L["Free bag slots: %d"]):format(GL.GargulMasterLoot.Monitor:freeBagSlots()));

        if (not GL.Settings:get("GargulMasterLoot.autoRoll")) then
            table.insert(Lines, ("|c00%s%s|r"):format(PROBLEM_COLOR, L["Auto roll is off, remember to Need on every item"]));
        end

        table.insert(Lines, "");
        self:appendMemberLines(Lines, MemberLines, self.Members);

        return Lines, MemberLines;
    end

    table.insert(Lines, (L["Active, the master looter is %s"]):format(GL:formatPlayerName(self.Session.masterLooterFqn or self.Session.masterLooter, {
        includeRealm = "auto",
        colorize = true,
    })));

    if (self.Session.confirmed == false) then
        table.insert(Lines, L["Waiting for the master looter to confirm the start"]);
    end

    local ok, reason = GL.GargulMasterLoot.Client:integrity();
    if (ok) then
        table.insert(Lines, ("|c00%s%s|r"):format(HEALTHY_COLOR, L["Auto-pass works"]));
    else
        table.insert(Lines, ("|c00%s%s|r"):format(PROBLEM_COLOR, (L["Auto-pass problem: %s"]):format(tostring(reason))));
    end

    table.insert(Lines, (L["Items Gargul passed on for you: %d"]):format(self.Session.passes or 0));

    return Lines, MemberLines;
end

--- A human readable overview of the current session, used by /gl gml status
---
---@return table
function Mode:statusLines()
    local Lines, MemberLines = self:status();

    for _, line in ipairs(MemberLines) do
        table.insert(Lines, line);
    end

    return Lines;
end

--- Print the status in chat
---
---@return nil
function Mode:printStatus()
    GL:message(table.concat(self:statusLines(), "\n"));
end

--[[ MASTER LOOTER: LATE JOINERS / LEAVERS ]]

--- The group changed while a session is running (ML only)
---
---@return nil
function Mode:rosterChanged()
    if (not GL.User.isPseudoMasterLooter or not self:isActive()) then
        return;
    end

    local KnownNames = {};
    for id, Entry in pairs(self.Members) do
        KnownNames[id] = Entry.name or id;
    end

    self:syncMembers(self.Members);

    local Joined = {};
    for id, Entry in pairs(self.Members) do
        if (not KnownNames[id]) then
            table.insert(Joined, Entry);
        end
    end

    for id, name in pairs(KnownNames) do
        if (not self.Members[id]) then
            GL:message((L["%s left the group, Gargul Master Loot no longer applies to them"]):format(name));
        end
    end

    if (#Joined == 0) then
        self:persist();
        return;
    end

    self:sendOptInRequest(self.Session, Joined);

    GL:after(LATE_JOINER_NOTICE_AFTER, LATE_JOINERS_TIMER_ID, function ()
        local Unprotected = {};
        for _, Entry in pairs(self.Members) do
            if (Entry.status ~= "accepted") then
                table.insert(Unprotected, Entry.name);
            end
        end

        if (#Unprotected > 0) then
            GL:warning((L["Gargul Master Loot: not protected yet: %s"]):format(table.concat(Unprotected, ", ")));
        end
    end);

    self:persist();
end

--[[ CLIENT: INCOMING COMMS ]]

--- Answer an opt-in request, always telling the master looter which items we'd cover
---
---@param Message CommMessage
---@param sessionID string
---@param state string
---@param Extra? table
---@return nil
function Mode:respond(Message, sessionID, state, Extra)
    local content = Extra or {};
    content.sessionID = sessionID;
    content.state = state;
    content.coverage = self:coverageFingerprint();

    if (state == "accepted" and self.Session and not self:isMasterLooter()) then
        content.actionsFingerprint = self:actionsFingerprint();
    end

    Message:respond(content);
end

--- Refuse to join a session because we're already part of (or running) one
---
---@param Message CommMessage
---@param sessionID string
---@param Requester table
---@return nil
function Mode:refuseOptIn(Message, sessionID, Requester)
    local masterLooter = self.Session and self.Session.masterLooter or GL.User.name;
    self:respond(Message, sessionID, "busy", { masterLooter = masterLooter, });

    if (self.RefusedOptIns[sessionID]) then
        return;
    end

    self.RefusedOptIns[sessionID] = true;

    if (self.Check or self:isMasterLooter()) then
        GL:warning((L["%s tried to start Gargul Master Loot, but you're already running it"]):format(Requester.name));
    end
end

--- The ML asks us to opt in
---
---@param Message CommMessage
---@return nil
function Mode:onOptInRequest(Message)
    local content = Message.content;

    if (Message.Sender.isSelf
        or type(content) ~= "table"
        or type(content.sessionID) ~= "string"
        or not GL.User.isInGroup
        or not self:senderIsManager(Message)
    ) then
        return;
    end

    -- Whoever asks us to opt in becomes our master looter, never trust a name in the content
    local MasterLooter = self:sender(Message);

    -- Already part of this session, just confirm
    if (self.Session and self.Session.sessionID == content.sessionID) then
        if (not self:isMasterLooter() and self:senderIsMasterLooter(Message)) then
            self.Session.Actions = self.sanitizeActions(content.actions);

            -- After a reload the master looter broadcasts the item rules separately
            if (content.itemRules ~= nil) then
                self.Session.ItemRules = self.sanitizeItemRules(content.itemRules);
            end

            self:persist();
        end

        self:respond(Message, content.sessionID, "accepted");
        return;
    end

    -- Our master looter starting over means we missed the end of their previous session
    if (self.Session and not self:isMasterLooter() and self:senderIsMasterLooter(Message)) then
        self:finish(L["The master looter started a new session"]);
    end

    -- Only one session per group, whoever runs the current one has to stop it first
    if (self.Session or self.Check) then
        self:refuseOptIn(Message, content.sessionID, MasterLooter);
        return;
    end

    if (content.coverage ~= self:coverageFingerprint()) then
        self:respond(Message, content.sessionID, "mismatch");

        if (not self.RefusedOptIns[content.sessionID]) then
            self.RefusedOptIns[content.sessionID] = true;
            GL:warning((L["%s wants to start Gargul Master Loot, but your Gargul covers different items. Make sure you both run the latest Gargul"]):format(MasterLooter.name));
        end

        return;
    end

    self:respond(Message, content.sessionID, "prompted");

    if (self.PendingOptIns[content.sessionID]) then
        return;
    end

    local masterLooterInGuild = self:inOurGuild(MasterLooter);

    if (masterLooterInGuild and GL.Settings:get("GargulMasterLoot.autoAcceptFromGuild")) then
        self:acceptOptIn(content, MasterLooter, Message);
        GL:message((L["Opted in automatically because %s is in your guild (see Gargul settings > Gargul Master Loot)"]):format(MasterLooter.name));
        return;
    end

    self.PendingOptIns[content.sessionID] = true;

    GL.Interface.GargulMasterLoot.OptIn:show({
        sessionID = content.sessionID,
        masterLooter = MasterLooter.name,
        masterLooterInGuild = masterLooterInGuild,
    }, function (accepted)
        self.PendingOptIns[content.sessionID] = nil;

        if (not accepted) then
            self:respond(Message, content.sessionID, "declined");
            return;
        end

        self:acceptOptIn(content, MasterLooter, Message);
    end);
end

--- Is this group member in our guild? Asking the unit works before the guild roster has loaded, but only nearby.
---
---@param Member table
---@return boolean
function Mode:inOurGuild(Member)
    local ourGuild, _, _, ourGuildRealm = GetGuildInfo("player");
    ourGuild = ourGuild or GL.User.Guild.name;

    if (not ourGuild) then
        return false;
    end

    local unit = GL:storedPlayerName(GL:iEquals(Member.realm, GL.User.realm) and Member.name or Member.fqn);
    local theirGuild, _, _, theirGuildRealm = GetGuildInfo(unit);

    if (theirGuild) then
        return theirGuild == ourGuild and theirGuildRealm == ourGuildRealm;
    end

    return GL.User:playerIsGuildMember(Member.fqn or Member.name);
end

--- Join the session the master looter asked us to opt in to
---
---@param content table
---@param MasterLooter table
---@param Message CommMessage
---@return nil
function Mode:acceptOptIn(content, MasterLooter, Message)
    GL.User:refresh();

    -- Another dialog got accepted first
    if (self.Session or self.Check) then
        self:refuseOptIn(Message, content.sessionID, MasterLooter);
        GL:warning((L["You're already in %s's Gargul Master Loot session"]):format(self:masterLooterName() or GL.User.name));
        return;
    end

    self.Session = {
        active = true,
        confirmed = false,
        sessionID = content.sessionID,
        masterLooter = MasterLooter.name,
        masterLooterFqn = MasterLooter.fqn or Message.senderFqn,
        startedAt = GetServerTime(),
        passes = 0,
        Actions = self.sanitizeActions(content.actions),
        ItemRules = self.sanitizeItemRules(content.itemRules),
    };

    self:persist();
    self:engage();

    self:respond(Message, content.sessionID, "accepted");
    GL:success(L["You opted in to Gargul Master Loot: Gargul now rolls on loot for you"]);

    -- If the ML never confirms we shouldn't be stuck passing on everything forever
    GL:after(UNCONFIRMED_TIMEOUT, UNCONFIRMED_TIMER_ID, function ()
        if (self.Session
            and self.Session.sessionID == content.sessionID
            and self.Session.confirmed == false
        ) then
            self:finish(L["The master looter never confirmed the start"]);
        end
    end);
end

--- The roster check passed, the ML made it official
---
---@param Message CommMessage
---@return nil
function Mode:onActivate(Message)
    local content = Message.content;

    if (Message.Sender.isSelf
        or type(content) ~= "table"
        or not self.Session
        or self.Session.sessionID ~= content.sessionID
        or not self:senderIsMasterLooter(Message)
        or self.Session.confirmed == true
    ) then
        return;
    end

    self.Session.confirmed = true;
    GL:cancelTimer(UNCONFIRMED_TIMER_ID);
    self:persist();

    GL.Events:fire("GL.GML_STARTED");
    GL:success((L["Gargul Master Loot is active, %s is the master looter"]):format(self.Session.masterLooter));
end

--- Someone (ML or leader) ended the session
---
---@param Message CommMessage
---@return nil
function Mode:onEnd(Message)
    local content = Message.content;

    if (Message.Sender.isSelf or type(content) ~= "table") then
        return;
    end

    GL.Interface.GargulMasterLoot.OptIn:hide(content.sessionID);
    self.PendingOptIns[content.sessionID] = nil;

    if (not self.Session or self.Session.sessionID ~= content.sessionID) then
        return;
    end

    local Sender = self:sender(Message);
    if (not self:senderIsMasterLooter(Message) and not (Sender and Sender.isLeader)) then
        return;
    end

    self:finish(cleanText(content.reason, 120) or L["Ended by the master looter"]);
end

--- A client wants to know whether the session it persisted is still running
---
---@param Message CommMessage
---@return nil
function Mode:onSyncRequest(Message)
    local content = Message.content;

    if (Message.Sender.isSelf or type(content) ~= "table") then
        return;
    end

    local active = (self.Session ~= nil and self.Session.sessionID == content.sessionID)
        or (self.Check ~= nil and self.Check.sessionID == content.sessionID);

    Message:respond({
        sessionID = content.sessionID,
        active = active,
        coverage = self:coverageFingerprint(),
        actions = active and self:qualityActions() or nil,
        itemRules = active and self:itemRules() or nil,
    });

    if (active) then
        GL.GargulMasterLoot.Monitor:onSync(Message);
    end
end

GL:registerForInit(Mode, { "User", });
