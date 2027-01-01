local L = Gargul_L;

--[[
    This class lets the master looter appoint "pack mules"
    The pack mules (player) will automatically receive all items
    that they're eligible for according to the rules as set up by the ML

    Rules: { item = "itemID, link or name pattern", target = "...", } or { quality, operator, target, rotation, }.
    Quality rules with the same rotation share one round robin, they used to be one "and higher"/"and lower" rule.
    Targets are comma separated player names, classes (HUNTER) and the fixed words below, a leading ! means "first one available".
    Group loot rolls are Auto roll's job (see AutoRoll.lua)
]]
---@type GL
local _, GL = ...;

---@class PackMule
---@field _initialized boolean
---@field disenchanter boolean
---@field noDisenchanterSetWarningGiving boolean
---@field processing boolean
---@field setupWindowIsActive boolean
---@field itemClassIDsToIgnore table
---@field playerIsInHeroicInstance boolean
---@field LootChangedTimer number|nil
---@field RoundRobinItems table
---@field LootErrors table
---@field PendingHandouts table
---@field handoutSequence number
local PackMule = {
    _initialized = false,
    disenchanter = false,
    noDisenchanterSetWarningGiving = false,

    ---@test /dump _G.Gargul.PackMule.processing
    processing = false,
    setupWindowIsActive = false,

    -- We ignore recipes and questitems by default
    -- since they might not always be tradable
    itemClassIDsToIgnore = {
        GL.LE_ITEM_CLASS_RECIPE,
        GL.LE_ITEM_CLASS_QUESTITEM,
    },

    playerIsInHeroicInstance = false,

    LootChangedTimer = nil,
    LootErrors = {},
    PendingHandouts = {},
    RoundRobinItems = {},

    SELF = "SELF",
    DE = "DE",
    RR = "RR",
    RANDOM = "RANDOM",
    IGNORE = "IGNORE",
    NAME_MATCHES = { "exact", "contains", "starts", "ends", },
};

GL.PackMule = PackMule; ---@type PackMule
local Settings = GL.Settings; ---@type Settings

--[[ CONSTANTS ]]

--- Placeholders used to be translated, these are every translation they ever had
local PLACEHOLDER_WORDS = {
    SELF = { "SELF", },
    DE = { "DE", "分解", },
    RR = { "RR", },
    RANDOM = { "RANDOM", },
    IGNORE = { "IGNORE", "忽略", },
    PASS = { "PASS", "PASSER", "放棄", },
    GREED = { "GREED", "CUPIDITÉ", "CODICIA", "贪婪", "貪婪", },
    NEED = { "NEED", "BESOIN", "需求", },
};

--- What players type for SELF and DE. Only in capitals: character names never are, so "Disenchanter" stays a player
local TYPED_WORDS = { SELF = "ME", DE = "DISENCHANTER", };

--- Classes in the game's order, with the interface version that added them
local CLASSES = {
    { token = "WARRIOR", since = 0, },
    { token = "PALADIN", since = 0, },
    { token = "HUNTER", since = 0, },
    { token = "ROGUE", since = 0, },
    { token = "PRIEST", since = 0, },
    { token = "DEATHKNIGHT", since = 30000, },
    { token = "SHAMAN", since = 0, },
    { token = "MAGE", since = 0, },
    { token = "WARLOCK", since = 0, },
    { token = "MONK", since = 50000, },
    { token = "DRUID", since = 0, },
    { token = "DEMONHUNTER", since = 70000, },
    { token = "EVOKER", since = 100000, },
};

---@return nil
function PackMule:_init()
    -- No need to initialize this class twice
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    -- Check whether the user is in a heroic instance
    -- More info about difficultyIDs: https://wowpedia.fandom.com/wiki/DifficultyID
    local _, _, difficultyID = GetInstanceInfo();
    self.playerIsInHeroicInstance = GL:inTable({ 2, 174, }, difficultyID);

    local Profiles = GL.Profiles;
    local namespace = Profiles.NAMESPACE_PACKMULE;
    if (not next(Profiles:getProfiles(namespace))) then
        Profiles:createProfile(namespace, L["Default"], { Rules = {}, });
    elseif (not Profiles:getActiveProfileID(namespace)) then
        Profiles:setActiveProfile(namespace, next(Profiles:getProfiles(namespace)));
    end

    -- Item rules also match items with the same name, that needs their names
    for _, Profile in pairs(Profiles:getProfiles(namespace)) do
        for _, Rule in ipairs(Profile.data and Profile.data.Rules or {}) do
            local itemID = self:ruleItemID(Rule);

            if (itemID) then
                GL.GetItemInfo(itemID);
            end
        end
    end

    GL.Events:register("PackMuleZoneChangeListener", "ZONE_CHANGED_NEW_AREA", function ()
        self:zoneChanged();

        -- Race conditions can cause initial GetInstanceInfo calls to return the previous instance
        GL:after(2, "PackMuleZoneChanged", function ()
            self:zoneChanged();
        end);
    end);

    GL.Events:register("PackMuleLootLootAnnouncedListener", "GL.LOOT_ANNOUNCED", function ()
        if (self.LootChangedTimer) then
            GL:debug("Cancel PackMule.LootChangedTimer");

            GL:cancelTimer(self.LootChangedTimer);
            self.LootChangedTimer = nil;
        end

        -- Do nothing if packmule is not enabled or the user holds the shift key
        if (not Settings:get("PackMule.enabledForMasterLoot")
            or IsShiftKeyDown()
        ) then
            return;
        end

        -- We keep scouring the loot window every .2 second because
        -- the loot in a loot window can change for any number of reasons:
        -- Quick loot is enabled for items
        -- There was money in the loot window
        -- The player has another weak aura or addon that distributes specific items
        GL:debug("Schedule new PackMule.LootChangedTimer");
        self.LootChangedTimer = GL:interval(.2, "PackMule.LootChangedTimer", function ()
            GL:debug("Run PackMule.LootChangedTimer");

            self:lootReady();
        end);
    end);

    -- Make sure to auto accept BoP loot when rolling on items
    GL.Events:register("PackMuleConfirmLootRollListener", "CONFIRM_LOOT_ROLL", function (_, rollID, roll)
        if (not GL.Settings:get("PackMule.autoConfirmGroup")
            or GL.GargulMasterLoot.Monitor:autoRolled(rollID)
            or GL.GargulMasterLoot.Client:autoRolled(rollID)
        ) then
            return;
        end

        ConfirmLootRoll(rollID, roll);
        StaticPopup_Hide("CONFIRM_LOOT_ROLL");
    end);

    -- Always auto loot gold
    GL.Events:register("PackMuleLootReadyListener", "LOOT_READY", function ()
        -- Shift should disable this
        if (IsShiftKeyDown()
            or not Settings:get("PackMule.lootGold")
        ) then
            return;
        end

        local slotType = GetLootSlotType(1);
        if (slotType == GL.LOOT_SLOT_MONEY) then
            local guid = GetLootSourceInfo(1);

            -- Exclude gold from items (lockboxes etc)
            if (GL:strStartsWith(guid, "Item-")) then
                return;
            end

            LootSlot(1);
        end
    end);

    -- Make sure to auto accept BoP loot when opening containers
    GL.Events:register("PackMuleLootOpenedListener", "LOOT_OPENED", function ()
        if (IsShiftKeyDown() -- Shift should disable this
            or (GL.User.isInGroup and not GL.Settings:get("PackMule.autoConfirmGroup"))
            or (not GL.User.isInGroup and not GL.Settings:get("PackMule.autoConfirmSolo"))
        ) then
            return;
        end

        -- Auto confirm loot you open (lockbox etc)
        local lootThreshold = GetLootThreshold();
        for itemIndex = GetNumLootItems(), 1, -1 do
            local itemLink = GetLootSlotLink(itemIndex);
            local _, _, _, _, quality, locked = GetLootSlotInfo(itemIndex);

            -- We have to make sure that the item is lootable before we attempt to
            if (itemLink and not locked and quality and (not GL.User.isInGroup or quality < lootThreshold)) then
                LootSlot(itemIndex);
                ConfirmLootSlot(itemIndex);
            end
        end
    end);

    -- Shared listeners for master-loot hand-out outcomes. Registered once (not
    -- per hand-out) so concurrent hand-outs can't claim each other's events. See giveMasterLoot.
    GL.Events:register("PackMuleMasterLootClearedListener", "LOOT_SLOT_CLEARED", function (_, slot)
        -- A slot clearing is a definitive success for the hand-out that targeted it
        for _, Handout in pairs(self.PendingHandouts) do
            if (Handout.itemIndex == slot) then
                self:resolveHandout(Handout.handoutID);
                return;
            end
        end
    end);

    GL.Events:register("PackMuleMasterLootErrorListener", "UI_ERROR_MESSAGE", function (_, errorType)
        if (GL:empty(self.PendingHandouts)) then
            return;
        end

        local category = self:categorizeLootError(errorType);
        if (not category) then
            return;
        end

        local Handout = self:oldestPendingHandout();
        if (not Handout) then
            return;
        end

        self:resolveHandout(Handout.handoutID);
        self:reportLootError(Handout.playerName, category, Handout.itemLink);
    end);

    -- Make sure we stop checking the loot window after the player is done looting
    GL.Events:register("PackMuleLootClosedListener", "LOOT_CLOSED", function ()
        if (self.LootChangedTimer) then
            GL:debug("Cancel PackMule.LootChangedTimer");

            GL:cancelTimer(self.LootChangedTimer);
            self.LootChangedTimer = nil;
        end

        -- Cancel in-flight hand-out timers so a closed window can't report a false failure.
        local pendingHandoutIDs = GL:tableKeys(self.PendingHandouts);
        self.PendingHandouts = {};
        for _, handoutID in pairs(pendingHandoutIDs) do
            GL:cancelTimer("PackMule.Handout." .. handoutID);
        end

        -- Flush any pending error reports before wiping them for the next window.
        local pendingErrorKeys = GL:tableKeys(self.LootErrors);
        for _, key in pairs(pendingErrorKeys) do
            self:flushLootError(key);
        end

        self.LootErrors = {};
    end);
end

--- Whether an item may be automatically handled (PackMule and Auto roll quality rules, Gargul Master Loot)
---
---@param Details table Item details as returned by GL:onItemLoadDo
---@param itemID number
---@param context string "master", "group" or "gml" (Gargul Master Loot)
---@return boolean
function PackMule:isItemPassable(Details, itemID, context)
    return self:unpassableReason(Details, itemID, context) == nil;
end

--- Why quality rules leave an item alone, nil when they don't
---
---@param Details table Item details as returned by GL:onItemLoadDo
---@param itemID number
---@param context string "master", "group" or "gml" (Gargul Master Loot)
---@return string|nil
function PackMule:unpassableReason(Details, itemID, context)
    if (type(Details) ~= "table" or not Details.quality) then
        return L["The item isn't loaded"];
    end

    local bindType = Details.bindType or GL.LE_ITEM_BIND_NONE;
    local bindOnPickup = GL:inTable({ GL.LE_ITEM_BIND_ON_ACQUIRE, GL.LE_ITEM_BIND_QUEST, }, bindType);

    -- Check whether the item is whitelisted
    if (GL:inTable(GL.Data.Constants.TradableItems, itemID)) then
        return nil;
    end

    -- We ignore legendary+ loot for obvious reasons
    if (Details.quality >= 5) then
        return L["Legendary items are never handled by quality"];
    end

    -- When group looting we have some additional rules
    if (context ~= "master") then
        -- Skip companion pets in group loot even if they're BoE!
        if (Details.classID == GL.LE_ITEM_CLASS_MISCELLANEOUS
            and Details.subclassID == GL.LE_ITEM_MISCELLANEOUS_SUBCLASS_COMPANION_PET
        ) then
            return L["Companion pets are skipped"];
        end

        -- Always skip recipes and quest items
        if (GL:inTable(self.itemClassIDsToIgnore, Details.classID)) then
            return L["Recipes and quest items are skipped"];
        end
    end

    -- Untradable items are skipped in quality rules whether they're BoP or not!
    if (GL:inTable(GL.Data.Constants.UntradableItems, itemID)) then
        return L["Items that can't be traded are skipped"];
    end

    -- The item is not BoP so we can safely PackMule it
    if (not bindOnPickup) then
        return nil;
    end

    -- Recipes and Quest Items are skipped in quality rules
    if (GL:inTable(self.itemClassIDsToIgnore, Details.classID)) then
        return L["Recipes and quest items are skipped"];
    end

    -- Retail BoP items can't be traded when they're an upgrade for whoever looted them,
    -- so Gargul Master Loot can't promise the master looter is able to hand them out
    if (context == "gml" and GL.isRetail) then
        return L["Bind on Pickup items are skipped"];
    end

    -- PackMule doesn't pack BoP items unless in a raid or heroic instance
    if (not GL.User.isInRaid
        and not self.playerIsInHeroicInstance ---@todo: ADD ALL RAID FORMS TO THIS TO REPLACE isInRaid
    ) then
        return L["Bind on Pickup items are only handled in raids and heroic dungeons"];
    end

    return nil;
end

--- Check whether the user is in a heroic instance
---@return nil
function PackMule:zoneChanged()
    -- Check whether the user is in a heroic instance
    -- More info about difficultyIDs: https://wowpedia.fandom.com/wiki/DifficultyID
    local _, _, difficultyID = GetInstanceInfo();
    self.playerIsInHeroicInstance = GL:inTable({ 2, 174, }, difficultyID);
end

---@param itemIndex number
---@param itemID number
---@return boolean
function PackMule:lootSlotStillHoldsItem(itemIndex, itemID)
    local slotLink = GetLootSlotLink(itemIndex);
    return slotLink ~= nil and GL:getItemIDFromLink(slotLink) == itemID;
end

--- Record a failed hand-out for reporting. Failures for the same player and reason
--- are grouped together so the player only gets one message, not one per item or
--- per retry.
---
---@param playerName string
---@param reasonCategory "bagsFull"|"unique"|"outOfRange"|"notEligible"|"other"|"stillInWindow"
---@param itemLink string
---@return nil
function PackMule:reportLootError(playerName, reasonCategory, itemLink)
    local key = playerName .. "-" .. reasonCategory;
    local Entry = self.LootErrors[key];

    if (not Entry) then
        Entry = {
            playerName = playerName,
            reasonCategory = reasonCategory,
            ItemLinks = {},
            Reported = {},
        };
        self.LootErrors[key] = Entry;
    end

    -- Already surfaced this exact item for this player+reason: stay quiet until
    -- LOOT_CLOSED so LootChangedTimer retries don't re-report the same failure.
    if (Entry.Reported[itemLink]
        or GL:inTable(Entry.ItemLinks, itemLink)
    ) then
        return;
    end

    -- Arm a single debounced flush when the batch goes from empty to non-empty.
    -- Repeated failures within the .5s window collapse into this one flush.
    if (GL:empty(Entry.ItemLinks)) then
        GL:after(.5, "PackMule.LootError." .. key, function ()
            self:flushLootError(key);
        end);
    end

    table.insert(Entry.ItemLinks, itemLink);
end

---@param key string
---@return nil
function PackMule:flushLootError(key)
    local Entry = self.LootErrors[key];
    if (not Entry
        or GL:empty(Entry.ItemLinks)
    ) then
        return;
    end

    GL:cancelTimer("PackMule.LootError." .. key);

    local name = GL:disambiguateName(Entry.playerName);
    local links = table.concat(Entry.ItemLinks, ", ");
    local firstLink = Entry.ItemLinks[1];

    -- Suppress these items on future retries, then clear the pending batch
    for _, link in ipairs(Entry.ItemLinks) do
        Entry.Reported[link] = true;
    end
    Entry.ItemLinks = {};

    local message;
    if (Entry.reasonCategory == "bagsFull") then
        message = (L["%s's bags are full (%s)"]):format(name, links);
    elseif (Entry.reasonCategory == "unique") then
        message = (L["%s already has the maximum number of: %s"]):format(name, links);
    elseif (Entry.reasonCategory == "outOfRange") then
        message = (L["%s is out of range (%s)"]):format(name, links);
    elseif (Entry.reasonCategory == "notEligible") then
        message = (L["%s is no longer eligible for: %s"]):format(name, links);
    else
        message = (L["Could not give %s to %s"]):format(links, name);
    end

    self:showLootErrorAlert(firstLink, message);
    GL:error(message);
end

---@param itemLink string
---@param message string
---@return nil
function PackMule:showLootErrorAlert(itemLink, message)
    GL.Interface.Alerts:fire("GargulAlert", {
        icon = GL.UI:itemIcon(itemLink),
        title = L["Loot error!"],
        message = message,
    });
end

---@param errorType number
---@return "bagsFull"|"unique"|"outOfRange"|"notEligible"|"other"|nil
function PackMule:categorizeLootError(errorType)
    if (GL:isGameMessageID("ERR_LOOT_MASTER_INV_FULL", errorType)) then
        return "bagsFull";
    end

    if (GL:isGameMessageID("ERR_LOOT_MASTER_UNIQUE_ITEM", errorType)
        or GL:isGameMessageID("ERR_ITEM_MAX_COUNT", errorType)
        or GL:isGameMessageID("ERR_ITEM_MAX_COUNT_EQUIPPED_SOCKETED", errorType)
        or GL:isGameMessageID("ERR_ITEM_MAX_COUNT_SOCKETED", errorType)
    ) then
        return "unique";
    end

    if (GL:isGameMessageID("ERR_LOOT_TOO_FAR", errorType)
        or GL:isGameMessageID("ERR_TOO_FAR_TO_INTERACT", errorType)
    ) then
        return "outOfRange";
    end

    if (GL:isGameMessageID("ERR_LOOT_PLAYER_NOT_FOUND", errorType)) then
        return "notEligible";
    end

    if (GL:isGameMessageID("ERR_LOOT_MASTER_OTHER", errorType)) then
        return "other";
    end

    return nil;
end

--- Resolve (and stop tracking) a single in-flight hand-out.
---
---@param handoutID string
---@return nil
function PackMule:resolveHandout(handoutID)
    GL:cancelTimer("PackMule.Handout." .. handoutID);
    self.PendingHandouts[handoutID] = nil;
end

--- Wrapper around GiveMasterLoot that detects and reports failed hand-outs.
---
--- Flow: success = LOOT_SLOT_CLEARED, failure = a known error, silent failure = the
--- 1.5s fallback (re-checks the slot), aborted = LOOT_CLOSED.
---
---@param itemIndex number
---@param playerIndex number
---@param itemLink string
---@param playerName string
---@return nil
function PackMule:giveMasterLoot(itemIndex, playerIndex, itemLink, playerName)
    itemLink = itemLink or GetLootSlotLink(itemIndex) or "";
    local itemID = GL:getItemIDFromLink(itemLink);

    self.handoutSequence = (self.handoutSequence or 0) + 1;
    local handoutID = GL:uuid();

    self.PendingHandouts[handoutID] = {
        handoutID = handoutID,
        order = self.handoutSequence,
        playerName = playerName,
        itemLink = itemLink,
        itemID = itemID,
        itemIndex = itemIndex,
    };

    GiveMasterLoot(itemIndex, playerIndex);

    -- If nothing resolved this hand-out, report it only if its slot still holds the item.
    GL:after(1.5, "PackMule.Handout." .. handoutID, function ()
        local Handout = self.PendingHandouts[handoutID];

        -- Drop the hand-out from the registry. The one-shot has already cleared its timer.
        self:resolveHandout(handoutID);

        if (not Handout
            or not Handout.itemID
            or not self:lootSlotStillHoldsItem(Handout.itemIndex, Handout.itemID)
        ) then
            return;
        end

        self:reportLootError(Handout.playerName, "stillInWindow", Handout.itemLink);
    end);
end

---@return table|nil
function PackMule:oldestPendingHandout()
    local Oldest;
    for _, Handout in pairs(self.PendingHandouts) do
        if (not Oldest or Handout.order < Oldest.order) then
            Oldest = Handout;
        end
    end

    return Oldest;
end

--- Check all loot and implement applicable rules
---@return nil
function PackMule:lootReady()
    if (self.processing) then
        return;
    end

    self.processing = true;

    -- Safety feature to make sure we can't end up in a locked state
    GL:after(.5, "PackMuleResetProcessingFlag", function ()
        self.processing = false;
    end);

    if (not GL.User.isMasterLooter) then
        self.processing = false;
        return;
    end

    for itemIndex = GetNumLootItems(), 1, -1 do
        (function ()
            local _, _, _, _, _, locked = GetLootSlotInfo(itemIndex);

            -- Locked means that you aren't able to loot it (tinted red)
            if (locked) then
                return;
            end

            local itemLink = GetLootSlotLink(itemIndex);

            -- Some items don't have an itemLink (money for example)
            if (not itemLink) then
                return;
            end

            local itemID = GL.GetItemInfoInstant(itemLink);
            if (not itemID) then -- Should not be possible, but better safe than lua error
                return;
            end

            ---@param name string
            ---@return number|nil
            local function candidateIndex(name)
                name = GL:formatPlayerName(name);

                for playerIndex = 1, GetNumGroupMembers() do
                    if (GL:playerNamesMatch(GL:groupMemberIdentity(GetMasterLootCandidate(itemIndex, playerIndex)) or "", name)) then
                        return playerIndex;
                    end
                end
            end

            -- Check if there is a preferred target for this item and if so: hand it out!
            self:getTargetForItem(itemID, function (target)
                if (not target) then
                    self.processing = false;
                    return;
                end

                target = GL:formatPlayerName(target);
                local playerIndex = candidateIndex(target);
                if (playerIndex) then
                    self:giveMasterLoot(itemIndex, playerIndex, itemLink, target);
                end
            end, function (name)
                return candidateIndex(name) ~= nil;
            end);
        end)();
    end

    self.processing = false;
end

--- Return all valid rules from the PackMule configuration
---
---@return table
---@test /dump _G.Gargul.PackMule:getValidRules();
function PackMule:getValidRules()
    local ValidRules, Positions = {}, {};
    for _, Rule in ipairs(self:activeRules()) do
        if (self:ruleIsValid(Rule)) then
            tinsert(ValidRules, Rule);
            Positions[Rule] = #ValidRules;
        end
    end

    -- Sort the rules, item ID specific rules first. The others keep their order
    table.sort(ValidRules, function (a, b)
        local aItem = a and a.item or false;
        local bItem = b and b.item or false;

        -- This is to make sure we support item names, IDs and links
        local ruleAConcernsItemID = false;
        local ruleAItemID = tonumber(aItem) or GL:getItemIDFromLink(aItem);
        if (ruleAItemID) then
            ruleAItemID = math.floor(ruleAItemID);
            ruleAConcernsItemID = GL:higherThanZero(ruleAItemID);
        end

        local ruleBConcernsItemID = false;
        local ruleBItemID = tonumber(bItem) or GL:getItemIDFromLink(bItem);
        if (ruleBItemID) then
            ruleBItemID = math.floor(ruleBItemID);
            ruleBConcernsItemID = GL:higherThanZero(ruleBItemID);
        end

        local aNum = ruleAConcernsItemID and ruleAItemID or 999999999999;
        local bNum = ruleBConcernsItemID and ruleBItemID or 999999999999;

        if (aNum ~= bNum) then
            return aNum < bNum;
        end

        return Positions[a] < Positions[b];
    end);

    return ValidRules;
end

--- Get the designated PackMule target for an item ID or link (no return, callback is needed because of async item lookup)
---
---@param itemLinkOrId string|number
---@param callback function
---@param isCandidate? function (name) Whether a player can receive the item, players of a class who can't are skipped
---@return nil
function PackMule:getTargetForItem(itemLinkOrId, callback, isCandidate)
    -- This method has no value without a callback
    if (type(callback) ~= "function") then
        return;
    end

    local concernsID = GL:higherThanZero(tonumber(itemLinkOrId));
    local itemID;

    if (concernsID) then
        itemID = math.floor(tonumber(itemLinkOrId));
    else
        itemID = GL:getItemIDFromLink(itemLinkOrId);
    end

    -- We can't work without an item ID!
    if (not GL:higherThanZero(itemID)) then
        return;
    end

    -- Load the item details first and then call the callback with the player target (only if any)
    GL:onItemLoadDo(itemLinkOrId, function (Details)
        if (not Details) then
            return;
        end

        local RuleThatApplies, reason = self:ruleForItem(Details, itemID);

        -- There is no rule or we specifically want to ignore it
        if (not RuleThatApplies or self:placeholder(RuleThatApplies.target) == self.IGNORE) then
            return callback(false, reason);
        end

        local Targets = {};

        -- Only commas separate entries, Forever names contain spaces
        local RuleTargets = GL:explode(strtrim(RuleThatApplies.target), ",");
        local GroupMemberNames = GL.User:groupMemberNames(true);

        for _, ruleTarget in pairs(RuleTargets) do
            local targetContainsExclamationMark = strfind(ruleTarget, "!");
            ruleTarget = strtrim(ruleTarget);
            ruleTarget = ruleTarget:gsub("!", "");

            local placeholder = self:placeholder(ruleTarget);
            local class = self:classToken(ruleTarget);

            -- SELF serves as a placeholder for the current player name
            if (placeholder == self.SELF) then
                ruleTarget = GL.User.fqn;

            -- DE serves as a placeholder for the registered disenchanter
            elseif (placeholder == self.DE) then
                ruleTarget = self.disenchanter;

                if (GL:empty(self.disenchanter)) then
                    if (not self.noDisenchanterSetWarningGiving) then
                        GL:warning(L["No disenchanter set, use /gl sd [mydisenchanter] to set one"]);
                        self.noDisenchanterSetWarningGiving = true;
                    end

                    return callback(false, reason); -- No point continuing, don't want the item to end up in the wrong hands!
                end

            -- RR placeholder represents the next player in a round robin scheme for this rule
            elseif (placeholder == self.RR) then
                ruleTarget = self:roundRobinTargetForRule(RuleThatApplies);

            -- Check whether we need to give the item to a random player
            elseif (placeholder == self.RANDOM) then
                for _, Player in pairs(GL.User:groupMembers()) do
                    -- No need giving items to a random who's offline
                    if (Player.online) then
                        tinsert(Targets, GL:formatPlayerName(Player.fqn));
                    end
                end

                -- No need to continue, if a ML sets up RANDOM and something else
                -- at the same time then he can expect some weird behavior.
                break;

            -- A class takes one spot in the list, a random one of its players gets it
            elseif (class) then
                local Members = {};
                for _, Player in ipairs(self:classMembers(class)) do
                    local name = GL:formatPlayerName(Player.fqn);

                    if (not isCandidate or isCandidate(name)) then
                        table.insert(Members, name);
                    end
                end

                ruleTarget = nil;

                if (targetContainsExclamationMark and Members[1]) then
                    Targets = Members;
                    break;
                end

                for _, name in ipairs(Members) do
                    table.insert(Targets, name);
                end
            end

            -- Group loot actions (from before Auto roll took over group loot) aren't players
            if (ruleTarget and not GL:inTable({ "PASS", "GREED", "NEED", }, placeholder)) then
                ruleTarget = GL:addRealm(ruleTarget);

                -- GroupMemberNames are always in lowercase
                if (GL:inTable(GroupMemberNames, ruleTarget)) then
                    -- This is a high prio target, return it and stop checking
                    if (targetContainsExclamationMark) then
                        Targets = { ruleTarget, };
                        break;
                    end

                    tinsert(Targets, ruleTarget);
                end
            end
        end

        -- Someone who's on the list by name and by class doesn't get a bigger chance
        local Unique, Seen = {}, {};
        for _, target in ipairs(Targets) do
            local key = strlower(GL:formatPlayerName(target));

            if (not Seen[key]) then
                Seen[key] = true;
                table.insert(Unique, target);
            end
        end
        Targets = Unique;

        -- Count the number of potential targets
        local numberOfTargets = #Targets;

        -- There is no potential target for this item!
        if (numberOfTargets < 1) then
            return callback(false, reason);
        end

        -- Fetch a (random) target from the eligible target pool
        local target = strlower(Targets[math.random(numberOfTargets)] or "");

        -- This should technically be impossible, but you never know!
        if (GL:empty(target)) then
            return callback(false, reason);
        end

        return callback(target, reason);
    end);
end

--- The item rule for an item: its own, or else the one of an item with the same name (the lowest ID)
---
---@param Rules table As returned by getValidRules
---@param itemID number
---@param name string|nil
---@return table|nil
function PackMule:itemRuleFor(Rules, itemID, name)
    local SameName;

    for _, Rule in ipairs(Rules) do
        local ruleItemID = self:ruleItemID(Rule);

        if (ruleItemID and ruleItemID == itemID) then
            return Rule;
        end

        if (ruleItemID and name and not SameName and GL.GetItemInfo(ruleItemID) == name) then
            SameName = Rule;
        end
    end

    return SameName;
end

--- The rule that decides what happens to an item when master looting, and why. An item rule beats a name rule,
--- which beats a quality rule. The first matching name rule wins, quality rules skip what isItemPassable rejects
---
---@param Details table Item details as returned by GL:onItemLoadDo
---@param itemID number
---@return table|nil Rule
---@return string|nil reason
function PackMule:ruleForItem(Details, itemID)
    local Rules = self:getValidRules();
    local ItemRule = self:itemRuleFor(Rules, itemID, Details.name);

    if (ItemRule) then
        return ItemRule, L["Item rule"];
    end

    local QualityRule, qualityReason, skipped;

    for _, Rule in ipairs(Rules) do
        local quality = tonumber(Rule.quality or "");
        local operator = tostring(Rule.operator or "");

        -- Check if this is a non item-specific rule (aka quality based rule)
        if (Rule.operator and Details.quality and quality and (
            (operator == "=" and Details.quality == quality)
            or (operator == ">" and Details.quality > quality)
            or (operator == ">=" and Details.quality >= quality)
            or (operator == "<" and Details.quality < quality)
            or (operator == "<=" and Details.quality <= quality)
        )) then
            local label = L["%s quality rule"]:format(_G["ITEM_QUALITY" .. Details.quality .. "_DESC"] or tostring(Details.quality));
            local unpassable = self:unpassableReason(Details, itemID, "master");

            if (unpassable) then
                skipped = ("%s: %s"):format(label, unpassable);
            else
                QualityRule, qualityReason = Rule, label;
            end
        elseif (not Rule.operator
            and not self:ruleItemID(Rule)
            and self:lootMatchesSpecificRule(Details.name, Rule.item)
        ) then
            return Rule, L["Name rule: %s"]:format(self:describeNamePattern(Rule.item));
        end
    end

    if (QualityRule) then
        return QualityRule, qualityReason;
    end

    return nil, skipped;
end

--[[ RULE HELPERS ]]

--- The fixed word for a placeholder in any language it was ever translated to, nil for player names
---
---@param word string|nil
---@return string|nil SELF, DE, RR, RANDOM, IGNORE, PASS, GREED or NEED
function PackMule:placeholder(word)
    word = strupper(strtrim(tostring(word or "")));

    for placeholder, Words in pairs(PLACEHOLDER_WORDS) do
        for _, translation in ipairs(Words) do
            if (word == translation) then
                return placeholder;
            end
        end
    end
end

--- The classes this client has, the way targets hold them
---
---@return table
function PackMule:classes()
    local Classes = {};

    for _, Class in ipairs(CLASSES) do
        if ((GL.tocVersion or 0) >= Class.since) then
            table.insert(Classes, Class.token);
        end
    end

    return Classes;
end

--- The class a word in a target stands for. Only in capitals like ME, so "Hunter" stays a player
---
---@param word any
---@return string|nil
function PackMule:classToken(word)
    word = strtrim(tostring(word or ""));

    for _, class in ipairs(self:classes()) do
        if (word == class) then
            return class;
        end
    end
end

--- A class the way the game calls it in the player's language
---
---@param class string
---@return string
function PackMule:className(class)
    local Names = _G.LOCALIZED_CLASS_NAMES_MALE;

    return Names and Names[class] or class;
end

--- Group members of a class who are online. Players whose class the game didn't tell yet aren't in any
---
---@param class string
---@return table Entries of GL.User:groupMembers()
function PackMule:classMembers(class)
    local Members = {};

    for _, Player in pairs(GL.User:groupMembers()) do
        if (Player.online and not Player.classUnknown and Player.classFile == class) then
            table.insert(Members, Player);
        end
    end

    return Members;
end

--- Split an old target into its master loot part and its group loot roll
---
---@param target string
---@return string|nil masterTarget Players and placeholders, the fixed words for placeholders
---@return string|nil roll need, greed or pass (the first one, like group loot used to pick)
---@return boolean ignore
function PackMule:splitTarget(target)
    target = strtrim(tostring(target or ""));

    if (self:placeholder(target) == self.IGNORE) then
        return nil, nil, true;
    end

    local Master, roll = {}, nil;

    for _, part in ipairs(GL:explode(target, ",")) do
        part = strtrim(part);

        local marked = strsub(part, 1, 1) == "!";
        local word = strtrim((part:gsub("!", "")));
        local placeholder = self:placeholder(word);

        if (GL:inTable({ "PASS", "GREED", "NEED", }, placeholder)) then
            roll = roll or strlower(placeholder);
        elseif (word ~= "" and placeholder ~= self.IGNORE) then
            table.insert(Master, (marked and "!" or "") .. (placeholder or word));
        end
    end

    return #Master > 0 and table.concat(Master, ",") or nil, roll, false;
end

--- Rows that come from one "and higher"/"and lower" rule keep sharing its round robin
---
---@param Rule table
---@param target string|nil
---@return string|nil
function PackMule:rotationFor(Rule, target)
    if (Rule.operator == "=") then
        return nil;
    end

    for _, part in ipairs(GL:explode(target or "", ",")) do
        if (self:placeholder((part:gsub("!", ""))) == self.RR) then
            return ("quality%d"):format(Rule.quality);
        end
    end
end

--- Split rules from when PackMule also handled group loot: master loot keeps its targets (one quality rule
--- per row), group loot rolls become Auto roll rules. "And higher" quality rules beat other overlapping ones
---
---@param Rules table
---@return table MasterRules
---@return table Group { Items = { [itemID] = action, }, Names = { { name, action, }, }, Qualities = { [key] = action, }, }
function PackMule:splitRules(Rules)
    local MasterRules, MasterTargets, Rotations = {}, {}, {};
    local Group = { Items = {}, Names = {}, Qualities = {}, };
    local QualityKeys = { [0] = "poor", "common", "uncommon", "rare", "epic", };

    for _, Rule in ipairs(Rules or {}) do
        if (not Rule.operator and not GL:empty(Rule.item)) then
            local masterTarget, roll, ignore = self:splitTarget(Rule.target);
            local action = roll or "none";

            if (masterTarget or roll or ignore) then
                table.insert(MasterRules, { item = Rule.item, target = masterTarget or self.IGNORE, });

                local itemID = self:ruleItemID(Rule);
                if (itemID) then
                    Group.Items[itemID] = action;
                else
                    table.insert(Group.Names, { name = Rule.item, action = action, });
                end
            end
        end
    end

    for quality = self:lowestQuality(), 4 do
        local Best, BestHigher;

        for _, Rule in ipairs(Rules or {}) do
            local ruleQuality, operator = tonumber(Rule.quality), Rule.operator;

            if (operator and ruleQuality and (
                (operator == "=" and quality == ruleQuality)
                or (operator == ">" and quality > ruleQuality)
                or (operator == ">=" and quality >= ruleQuality)
                or (operator == "<" and quality < ruleQuality)
                or (operator == "<=" and quality <= ruleQuality)
            )) then
                Best = Rule;

                if (operator == ">" or operator == ">=") then
                    BestHigher = Rule;
                end
            end
        end

        local Rule = BestHigher or Best;
        if (Rule) then
            local masterTarget, roll = self:splitTarget(Rule.target);

            MasterTargets[quality] = masterTarget;
            Rotations[quality] = self:rotationFor(Rule, masterTarget);
            Group.Qualities[QualityKeys[quality]] = roll;
        end
    end

    return self:withQualityTargets(MasterTargets, MasterRules, Rotations), Group;
end

--- The item ID of an item rule (IDs and links), nil for name rules and quality rules
---
---@param Rule table
---@return number|nil
function PackMule:ruleItemID(Rule)
    if (Rule.operator or type(Rule.item) ~= "string" and type(Rule.item) ~= "number") then
        return nil;
    end

    local itemID = tonumber(Rule.item) or GL:getItemIDFromLink(tostring(Rule.item));
    itemID = itemID and math.floor(itemID);

    return GL:higherThanZero(itemID) and itemID or nil;
end

--- A target split into what the settings window shows: a single placeholder, a list of players or custom text
---
---@param target string|nil
---@return string kind SELF, DE, RR, RANDOM, IGNORE, players or custom (empty is IGNORE)
---@return table Names Players (SELF, DE and classes included), for players
---@return string|nil mode first or random, for players
function PackMule:parseTarget(target)
    target = strtrim(tostring(target or ""));

    if (target == "") then
        return self.IGNORE, {};
    end

    local Parts = {};
    for _, part in ipairs(GL:explode(target, ",")) do
        part = strtrim(part);

        if (part ~= "") then
            table.insert(Parts, part);
        end
    end

    if (#Parts == 1 and strsub(Parts[1], 1, 1) ~= "!") then
        local placeholder = self:placeholder(Parts[1]);

        if (placeholder and not GL:inTable({ "PASS", "GREED", "NEED", }, placeholder)) then
            return placeholder, {};
        end
    end

    local Names, marked = {}, 0;
    for _, part in ipairs(Parts) do
        local isMarked = strsub(part, 1, 1) == "!";
        local name = strtrim((part:gsub("^!", "")));
        local placeholder = self:placeholder(name);

        if (name == "" or (placeholder and placeholder ~= self.SELF and placeholder ~= self.DE)) then
            return "custom", {};
        end

        marked = marked + (isMarked and 1 or 0);
        table.insert(Names, placeholder or name);
    end

    if (#Names == 0 or (marked > 0 and marked < #Names)) then
        return "custom", {};
    end

    return "players", Names, marked > 0 and "first" or "random";
end

--- The target for a list of players: everyone marked with ! takes the first one available
---
---@param Names table
---@param mode string first or random
---@return string|nil
function PackMule:playersTarget(Names, mode)
    local Parts = {};

    for _, name in ipairs(Names or {}) do
        name = strtrim(tostring(name or ""));

        if (name ~= "") then
            table.insert(Parts, (mode == "first" and "!" or "") .. name);
        end
    end

    return #Parts > 0 and table.concat(Parts, ",") or nil;
end

--- The players in a target that can only hold players, a target that's just SELF or DE included
---
---@param target string|nil
---@return table Names Players (SELF and DE included), empty when there are none
---@return string mode first or random
function PackMule:targetPlayers(target)
    local kind, Names, mode = self:parseTarget(target);

    if (kind == self.SELF or kind == self.DE) then
        return { kind, }, "random";
    end

    return Names, mode or "first";
end

--- A name in a list of players, the way it's typed
---
---@param name string Player name, SELF or DE
---@return string
function PackMule:playerLabel(name)
    return TYPED_WORDS[name] or name;
end

--- SELF or DE for the words players type, anything else stays what it is
---
---@param word string
---@return string
function PackMule:typedName(word)
    for placeholder, typed in pairs(TYPED_WORDS) do
        if (word == typed) then
            return placeholder;
        end
    end

    return word;
end

---@param PackMule table
---@param target string
---@param swap function
---@return string
local function swapWords(PackMule, target, swap)
    return (target:gsub("[^,!%s]+", function (word)
        return swap(PackMule, word);
    end));
end

--- A stored target the way players type it, with ME instead of SELF
---
---@param target string
---@return string
function PackMule:typedTarget(target)
    return swapWords(self, target, self.playerLabel);
end

--- A typed target the way rules store it, with SELF instead of ME
---
---@param target string
---@return string
function PackMule:storedTarget(target)
    return swapWords(self, target, self.typedName);
end

---@param Names table Player names, classes, SELF and DE
---@param mode string first or random
---@return string
function PackMule:describePlayers(Names, mode)
    local Shown = {};

    for _, name in ipairs(Names) do
        table.insert(Shown, self:classToken(name) and self:className(name) or self:playerLabel(name));
    end

    return (mode == "first" and L["First one available: %s"] or L["Random one: %s"]):format(table.concat(Shown, ", "));
end

--- What a target means, for people
---
---@param target string|nil
---@return string
function PackMule:describeTarget(target)
    local kind, Names, mode = self:parseTarget(target);
    local Labels = {
        [self.SELF] = L["Me"],
        [self.DE] = L["Disenchanter"],
        [self.RR] = L["Round robin"],
        [self.RANDOM] = L["Random player"],
        [self.IGNORE] = L["Leave it"],
    };

    if (Labels[kind]) then
        return Labels[kind];
    end

    if (kind == "players") then
        return self:describePlayers(Names, mode);
    end

    return self:typedTarget(strtrim(tostring(target or "")));
end

--- Name rules are stored with asterisks: *text* contains, text* starts with, *text ends with
---
---@param match string exact, contains, starts or ends
---@param text string
---@return string|nil
function PackMule:namePattern(match, text)
    -- A space at the start or end matters ("Zandalarian " only matches the whole word), more than one in a row is a typo
    text = tostring(text or ""):gsub("%*", ""):gsub("%s%s+", " ");

    if (strtrim(text) == "") then
        return nil;
    end

    if (match == "contains") then
        return "*" .. text .. "*";
    elseif (match == "starts") then
        return text .. "*";
    elseif (match == "ends") then
        return "*" .. text;
    end

    return text;
end

--- Whether two name patterns are the same rule, spaces at the start or end make it another one
---
---@param pattern any
---@param other any
---@return boolean
function PackMule:isSamePattern(pattern, other)
    return type(pattern) == "string" and type(other) == "string" and strlower(pattern) == strlower(other);
end

--- The opposite of namePattern, following how lootMatchesSpecificRule reads asterisks
---
---@param pattern string
---@return string match exact, contains, starts or ends
---@return string text
function PackMule:parseNamePattern(pattern)
    pattern = tostring(pattern or "");

    local first = strfind(pattern, "*", 1, true);
    local text = pattern:gsub("%*", "");

    if (not first) then
        return "exact", text;
    end

    if (strfind(pattern, "*", first + 1, true)) then
        return "contains", text;
    end

    return first == 1 and "ends" or "starts", text;
end

---@param pattern string
---@return string
function PackMule:describeNamePattern(pattern)
    local match, text = self:parseNamePattern(pattern);
    local Formats = {
        exact = L["is \"%s\""],
        contains = L["contains \"%s\""],
        starts = L["starts with \"%s\""],
        ends = L["ends with \"%s\""],
    };

    return Formats[match]:format(text);
end

--- Check whether the dropped item's name matches the rule's item name
--- *ruleItemName results in GL:strEndsWith(lootName, ruleItemname
--- ruleItemName* results in GL:strStartsWith(lootName, ruleItemname
--- *ruleItemName* results in strfind(lootName, ruleItemname
---
---@param lootName string
---@param ruleItemName string
---@return boolean
function PackMule:lootMatchesSpecificRule(lootName, ruleItemName)
    if (type(lootName) ~= "string")
        or type(ruleItemName) ~= "string"
    then
        return false;
    end

    lootName = strlower(lootName);
    ruleItemName = strlower(ruleItemName);

    -- No need to check any further, they match
    if (lootName == ruleItemName) then
        return true;
    end

    -- Find the first asterisk in the ruleItemName
    -- When found this indicates that this is a wildcard rule
    local firstAsteriskPosition = strfind(ruleItemName, "*");

    -- No asterisk was found so we're looking for
    -- an exact match which we already checked before
    if (not firstAsteriskPosition) then
        return false;
    end

    -- Find the last asterisk
    local lastAsteriskPosition = strfind(ruleItemName, "*", firstAsteriskPosition + 1);

    -- Remove all asterisks from the ruleItemName
    ruleItemName = ruleItemName:gsub("%*", "");

    -- If there's only 1 asterisk then the name either
    -- has to start with or end with the name provided in the rule
    if (not lastAsteriskPosition) then

        if (firstAsteriskPosition == 1) then
            return GL:strEndsWith(lootName, ruleItemName);
        end

        return GL:strStartsWith(lootName, ruleItemName);
    end

    -- There are two asterisks, so check if the ruleItemName exists in the lootName
    -- As plain text: strContains reads characters like - and ( as a Lua pattern
    return strfind(lootName, ruleItemName, 1, true) ~= nil;
end

--- The rules of the active PackMule profile. Always read them here, a copy goes stale when the profile changes
---
---@return table
function PackMule:activeRules()
    local Data = GL.Profiles:getProfileData(GL.Profiles.NAMESPACE_PACKMULE);

    return type(Data.Rules) == "table" and Data.Rules or {};
end

---@param Rules table
---@return nil
function PackMule:saveRules(Rules)
    local profileID = GL.Profiles:getActiveProfileID(GL.Profiles.NAMESPACE_PACKMULE);
    if (profileID) then
        Settings:set(("PackMule.Profiles.%s.data.Rules"):format(profileID), Rules);
    end
end

--- The lowest quality with its own row in the settings window, the loot threshold can't go lower outside Era
---@return number
function PackMule:lowestQuality()
    return GL.isEra and 0 or 2;
end

--- The target quality rules give an item of this quality, the last matching rule wins
---
---@param quality number
---@param Rules? table
---@return string|nil target
---@return string|nil rotation
function PackMule:qualityTarget(quality, Rules)
    local target, rotation;

    for _, Rule in ipairs(Rules or self:activeRules()) do
        local ruleQuality, operator = tonumber(Rule.quality), Rule.operator;

        if (operator and ruleQuality and self:ruleIsValid(Rule) and (
            (operator == "=" and quality == ruleQuality)
            or (operator == ">" and quality > ruleQuality)
            or (operator == ">=" and quality >= ruleQuality)
            or (operator == "<" and quality < ruleQuality)
            or (operator == "<=" and quality <= ruleQuality)
        )) then
            target, rotation = Rule.target, Rule.rotation;
        end
    end

    return target, rotation;
end

--- Quality rules as the settings window shows them: one per quality, the lowest row also covers the qualities
--- below it and epic covers (whitelisted) legendaries
---
---@param Targets table [quality] = target
---@param Rules table The other rules stay as they are
---@param Rotations? table [quality] = rotation
---@return table
function PackMule:withQualityTargets(Targets, Rules, Rotations)
    local Result = {};

    for _, Rule in ipairs(Rules) do
        if (not Rule.operator) then
            table.insert(Result, Rule);
        end
    end

    local lowest = self:lowestQuality();
    for quality = lowest, 4 do
        local target = Targets[quality];

        if (not GL:empty(target)) then
            table.insert(Result, {
                quality = quality,
                operator = (quality == lowest and "<=") or (quality == 4 and ">=") or "=",
                target = target,
                rotation = Rotations and Rotations[quality],
            });
        end
    end

    return Result;
end

---@param quality number
---@param target? string Nothing to leave items of this quality alone
---@return nil
function PackMule:setQualityTarget(quality, target)
    local Targets, Rotations = {}, {};

    for row = self:lowestQuality(), 4 do
        Targets[row], Rotations[row] = self:qualityTarget(row);
    end

    if (Targets[quality] ~= target) then
        Targets[quality], Rotations[quality] = target, nil;
    end

    self:saveRules(self:withQualityTargets(Targets, self:activeRules(), Rotations));
end

--- Item rules (IDs and links) and name rules, the order they're stored in
---
---@return table[] { Rule, itemID, }
---@return table[] Name rules
function PackMule:itemAndNameRules()
    local ItemRules, NameRules = {}, {};

    for _, Rule in ipairs(self:activeRules()) do
        if (not Rule.operator and not GL:empty(Rule.item)) then
            local itemID = self:ruleItemID(Rule);

            if (itemID) then
                table.insert(ItemRules, { Rule = Rule, itemID = itemID, });
            else
                table.insert(NameRules, Rule);
            end
        end
    end

    return ItemRules, NameRules;
end

--- Give every given item (usually all items sharing a name) the same target
---
---@param itemIDs table
---@param target string
---@return boolean
function PackMule:setItemTarget(itemIDs, target)
    if (GL:empty(target)) then
        return false;
    end

    local Rules = self:withoutItemRules(itemIDs);

    for _, itemID in ipairs(itemIDs) do
        table.insert(Rules, { item = tostring(itemID), target = target, });
    end

    self:saveRules(Rules);
    return true;
end

---@param itemIDs table
---@return table The rules without those of the given items
function PackMule:withoutItemRules(itemIDs)
    local Remove, Rules = {}, {};

    for _, itemID in ipairs(itemIDs or {}) do
        Remove[tonumber(itemID) or 0] = true;
    end

    for _, Rule in ipairs(self:activeRules()) do
        local itemID = self:ruleItemID(Rule);

        if (not itemID or not Remove[itemID]) then
            table.insert(Rules, Rule);
        end
    end

    return Rules;
end

---@param itemIDs table
---@return nil
function PackMule:removeItemRules(itemIDs)
    self:saveRules(self:withoutItemRules(itemIDs));
end

--- Remove every item rule (isName = false) or every name rule (isName = true)
---
---@param isName boolean
---@return nil
function PackMule:clearRules(isName)
    local Rules = {};

    for _, Rule in ipairs(self:activeRules()) do
        local isItemRule = not Rule.operator and not GL:empty(Rule.item);
        local isNameRule = isItemRule and not self:ruleItemID(Rule);

        if (not isItemRule or (isName and not isNameRule) or (not isName and isNameRule)) then
            table.insert(Rules, Rule);
        end
    end

    self:saveRules(Rules);
end

--- Add a name rule or change the target of the one with the same pattern
---
---@param pattern string
---@param target string
---@return boolean
function PackMule:setNameTarget(pattern, target)
    if (GL:empty(pattern) or GL:empty(target) or strtrim((pattern:gsub("%*", ""))) == "") then
        return false;
    end

    local Rules = self:activeRules();

    for _, Rule in ipairs(Rules) do
        if (not Rule.operator and not self:ruleItemID(Rule) and self:isSamePattern(Rule.item, pattern)) then
            Rule.target = target;
            self:saveRules(Rules);

            return true;
        end
    end

    table.insert(Rules, { item = pattern, target = target, });
    self:saveRules(Rules);

    return true;
end

--- Change the name of a name rule, it keeps its place and target
---
---@param pattern string
---@param newPattern string
---@return boolean False when another rule already has that name
function PackMule:renameNameRule(pattern, newPattern)
    local Rules = self:activeRules();
    local Renamed;

    for _, Rule in ipairs(Rules) do
        if (not Rule.operator and not self:ruleItemID(Rule)) then
            if (self:isSamePattern(Rule.item, pattern)) then
                Renamed = Rule;
            elseif (self:isSamePattern(Rule.item, newPattern)) then
                return false;
            end
        end
    end

    if (not Renamed) then
        return false;
    end

    Renamed.item = newPattern;
    self:saveRules(Rules);

    return true;
end

---@param pattern string
---@return nil
function PackMule:removeNameRule(pattern)
    local Rules = {};

    for _, Rule in ipairs(self:activeRules()) do
        if (Rule.operator or self:ruleItemID(Rule) or not self:isSamePattern(Rule.item, pattern)) then
            table.insert(Rules, Rule);
        end
    end

    self:saveRules(Rules);
end

--- Check if a given rule is valid
---
---@param Rule table
---@return boolean
function PackMule:ruleIsValid(Rule)
    -- Every rule must have a target (who to give the item to)
    if (type(Rule.target) ~= "string"
        or GL:empty(Rule.target)
    ) then
        return false;
    end

    -- If there's an operator then it has to be valid and there has to be a quality
    if (Rule.operator
        and (
            not GL:inTable({ "=", "<", "<=", ">", ">=", }, Rule.operator)
            or not Rule.quality
            or type(Rule.quality) ~= "number"
        )
    ) then
        return false;
    end

    -- If there's no operator then we need a specific item name to continue
    if (not Rule.operator
        and (type(Rule.item) ~= "string"
            or GL:empty(Rule.item)
        )
    ) then
        return false;
    end

    return true;
end

--- Disenchant a given item, marking it as disenchanted, posting a message and sending it to the disenchanter
--- A confirmation dialog is shown by default but can be disabled using byPassConfirmationDialog = true
---
---@param itemLink string
---@param byPassConfirmationDialog boolean
---@param callback function
---@param moreItems? number How many other items the callback disenchants after this one
---@return nil
function PackMule:disenchant(itemLink, byPassConfirmationDialog, callback, moreItems)
    if (GL.User.isInGroup
        and not GL.User.isMasterLooter
        and not GL.User.hasAssist
        and not GL.User.isLead
    ) then
        return GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
    end

    if (type(callback) ~= "function") then
        callback = function () end;
    end

    local itemID = GL:getItemIDFromLink(itemLink);
    byPassConfirmationDialog = GL:toboolean(byPassConfirmationDialog);

    -- Make sure an itemlink was provided
    if (not GL:higherThanZero(itemID)) then
        callback(false);
        return;
    end

    -- We show the player selector if there is no disenchanter
    -- set yet or if the old disenchanter is not in our group
    if (GL:empty(self.disenchanter)
        or not GL.User:unitInGroup(self.disenchanter)
    ) then
        local PlayerNames = {};
        for _, Player in pairs(GL.User:groupMembers()) do
            tinsert(PlayerNames, Player.fqn);
        end

        -- Show the player selector
        GL.Interface.PlayerSelector:draw(L["Who is your disenchanter?"], PlayerNames, function (playerName)
            local question = GL:higherThanZero(moreItems)
                and L["Set %s as your disenchanter?\n\n%s and %d more will immediately be marked as disenchanted"]
                or L["Set %s as your disenchanter?\n\n%s will immediately be marked as disenchanted"];

            GL.Interface.Dialogs.PopupDialog:open({
                question = question:format(GL:formatPlayerName(playerName, { colorize = true, }), itemLink, moreItems),
                OnYes = function ()
                    self:setDisenchanter(playerName);
                    self:disenchant(itemLink, true, callback);

                    GL.Interface.PlayerSelector:close();
                end,
            });
        end);

        return;
    end

    if (byPassConfirmationDialog) then
        self:assignLootToPlayer(itemID, self.disenchanter);
        GL.Interface.PlayerSelector:close();
        GL.AwardedLoot:addWinner({
            winner = GL.Exporter.disenchantedItemIdentifier,
            itemLink = itemLink,
            announce = false,
        });
        self:announceDisenchantment(itemLink);
        callback(true);

        return;
    end

    -- Make sure the initiator confirms his choice
    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Send %s to %s? Type /gl cd to remove this disenchanter!"]):format(
            itemLink,
            GL:formatPlayerName(self.disenchanter, { colorize = true, })
        ),
        OnYes = function ()
            self:assignLootToPlayer(itemID, self.disenchanter);
            GL.Interface.PlayerSelector:close();
            GL.AwardedLoot:addWinner({
                winner = GL.Exporter.disenchantedItemIdentifier,
                itemLink = itemLink,
                announce = false,
            });
            self:announceDisenchantment(itemLink);
            callback(true);
        end,
    });
end

--- Clear the disenchanter
---@return nil
function PackMule:clearDisenchanter()
    self.disenchanter = nil;
end

--- sets the disenchanter
---
---@param disenchanter string
---@return nil
function PackMule:setDisenchanter(disenchanter)
    -- Better safe than lua error
    disenchanter = tostring(disenchanter);
    if (GL:empty(disenchanter)) then
        return;
    end

    self.disenchanter = GL:addRealm(disenchanter);

    GL:sendChatMessage(
        (L.CHAT["%s was set as disenchanter"]):format(GL:formatPlayerName(self.disenchanter)),
        "GROUP"
    );
end

--- Announce the disenchantment of an item in the group chat
---
---@param itemLink string
---@return nil
function PackMule:announceDisenchantment(itemLink)
    if (not GL.Settings:get("PackMule.announceDisenchantedItems")) then
        return;
    end

    GL:sendChatMessage(
        (L.CHAT["%s will be disenchanted by %s"]):format(itemLink, GL:disambiguateName(self.disenchanter)),
        "GROUP"
    );
end

--- Returns next target player in a round robin fashion for a particular rule item
---
---@param Rule string
---@return string?
function PackMule:roundRobinTargetForRule(Rule)
    local ruleID = Rule.rotation or Rule.quality;
    if (not GL:empty(Rule.item)) then
        ruleID = Rule.item;
    end

    -- This is apparently possible?
    if (not ruleID) then
        return;
    end

    -- first time we've seen this item
    if (not self.RoundRobinItems[ruleID]) then
        self.RoundRobinItems[ruleID] = {};
    end

    local EligiblePlayers = {};
    for _, Player in pairs(GL.User:groupMembers()) do
        local player = strlower(Player.fqn);

        -- this player hasn't received one of these items yet
        if (Player.online and not self.RoundRobinItems[ruleID][player]) then
            tinsert(EligiblePlayers, player);
        end
    end

    -- Count the number of potential targets
    local numberOfTargets = #EligiblePlayers;

    if (numberOfTargets < 1) then
        -- everyone has received one of these, start over
        GL:debug("PackMule:roundRobinTargetForRule - starting over");
        self.RoundRobinItems[ruleID] = {};

        return self:roundRobinTargetForRule(Rule);
    end

    -- Fetch a (random) target from the eligible target pool
    local targetPlayer = EligiblePlayers[math.random(numberOfTargets)] or false;

    -- Something else went wrong, this shouldn't be possible!
    if (not targetPlayer) then
        return GL:error(L["Something went wrong determining a target in 'roundRobinTargetForRule'. Contact support!"]);
    end

    self.RoundRobinItems[ruleID][targetPlayer] = 1;
    return targetPlayer;
end

--- Assign a item to a player
---
---@param itemID number
---@param playerName string
---@return nil
function PackMule:assignLootToPlayer(itemID, playerName)
    -- Try to determine the loot index of the item
    local itemIndex = false;
    local itemCount = GetNumLootItems();
    for lootIndex = 1, itemCount do
        local itemLink = GetLootSlotLink(lootIndex);
        local lootItemID = GL:getItemIDFromLink(itemLink);

        if (lootItemID and lootItemID == itemID) then
            itemIndex = lootIndex;
            break;
        end
    end

    -- The item could not be found, most likely
    -- because it was handed out manually already
    if (not itemIndex) then
        GL:debug("No itemIndexOfAwardedItem found in PackMule:assignLootToPlayer");
        return;
    end

    -- Try to determine the index of the player who should receive it
    local playerIndex = false;
    for _, Player in pairs(GL.User:groupMembers()) do
        local candidate = GetMasterLootCandidate(itemIndex, Player.index);

        if (candidate) then
            candidate = GL:addRealm(GL:groupMemberIdentity(candidate));

            if (candidate and GL:playerNamesMatch(candidate, playerName)) then
                playerIndex = Player.index;
                break;
            end
        end
    end

    -- The player we want to assign the item to is not currently in the raid anymore
    -- Or is not eligible to receive the item according to the GetMasterLootCandidate API
    if (not playerIndex) then
        GL:debug("No index found in PackMule:assignLootToPlayer");
        return;
    end

    -- Make sure we fire an event when the user receives the item
    local eventID = "PackMuleItemMasterLootedListener" .. GL:uuid();
    GL.Events:register(eventID, "LOOT_SLOT_CLEARED", function (_, slot)
        GL.Events:unregister(eventID);

        if (slot == itemIndex) then
            GL.Events:fire("GL.ITEM_MASTER_LOOTED", playerName, itemID);
        end
    end);

    -- Assign the item to the winner
    self:giveMasterLoot(itemIndex, playerIndex, GetLootSlotLink(itemIndex), playerName);

    -- Make sure the event listener doesn't linger
    GL:after(1, nil, function ()
        GL.Events:unregister(eventID);
    end);
end

GL:registerForInit(PackMule);
