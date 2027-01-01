local L = Gargul_L;

--[[
    The master looter's side of Gargul Master Loot.

    Rolls for the master looter (Greed on random items, Need on self items) and runs the assign queue.

    Players can't be forced to pass, so we watch for deviations instead:
    - Observed roll messages (CHAT_MSG_LOOT) are the source of truth
    - Pass reports, state changes and heartbeats from the clients make us faster and more specific
    Any deviation raises a violation popup for the master looter. Random items aren't watched.
]]
---@type GL
local _, GL = ...;

GL.GargulMasterLoot = GL.GargulMasterLoot or {};

local deformat = LibStub("LibDeformat-3.0");

local Config = GL.Data.Constants.GargulMasterLoot;
local CommActions = GL.Data.Constants.Comm.Actions;

---@type GargulMasterLootMode
local Mode = GL.GargulMasterLoot.Mode;
local identity = Mode.identity;
local memberIdentity = Mode.memberIdentity;
local cleanText = Mode.cleanText;

--[[ CONSTANTS ]]
local TICK_TIMER_ID = "GML.Monitor.Tick";
local CANCEL_LOOT_ROLL_LISTENER_ID = "GMLMonitorCancelLootRollListener";
local LOGOUT_GRACE = math.max(Config.heartbeatTimeout, Config.graceSeconds) + 15; -- A logout without a "loaded" message within this time is treated as leaving
local ROLL_REMINDER_SECONDS = 15; -- Remind the master looter this long before a roll ends when they haven't rolled yet
local UNVERIFIED_MINIMUM = 3; -- This many missing passes on one roll, from most of the group, is one warning instead of many
local LOW_BAG_SPACE = 5;
local MAXIMUM_REASON_LENGTH = 120;
local LATE_AWARDS_TIMER_ID = "GML.Monitor.LateAwards";
local RECENT_AWARD_SECONDS = 300; -- The winner loots an assigned item well within this time
local ASSIGNED_AT_RANDOM = "random";
local ASSIGNED_ON_TIMEOUT = "timeout";

local ItemActions = Config.ItemActions;

local KIND_PASS = "pass";
local KIND_ROLL = "roll";
local KIND_RESOLVED = "resolved";
local KIND_SELF = "self";
local ROLL_TYPE_PASS = "Pass";

--- Patterns of the roll related loot messages. Not every client has every global, we only use what's there.
--- The placeholders differ per client and locale (some start with a loot history ID, some reorder them),
--- so we never rely on their order: the item link and player name are recognized by their contents.
---@type table
local Patterns = {};
local function addPattern(globalName, kind, rollType, isResult)
    local pattern = _G[globalName];
    if (type(pattern) ~= "string") then
        return;
    end

    table.insert(Patterns, {
        pattern = pattern,
        kind = kind,
        rollType = rollType,
        isResult = isResult == true, -- "Need Roll - 54 for [item] by Player", follows the selection
    });
end

-- Our own choice, so we can remind the master looter when auto roll is off. These go first, they're the most specific.
addPattern("LOOT_ROLL_NEED_SELF", KIND_SELF, "Need");
addPattern("LOOT_ROLL_GREED_SELF", KIND_SELF, "Greed");
addPattern("LOOT_ROLL_DISENCHANT_SELF", KIND_SELF, "Disenchant");
addPattern("LOOT_ROLL_TRANSMOG_SELF", KIND_SELF, "Transmog");
addPattern("LOOT_ROLL_PASSED_SELF", KIND_SELF, ROLL_TYPE_PASS);
addPattern("LOOT_ROLL_PASSED_SELF_AUTO", KIND_SELF, ROLL_TYPE_PASS);

-- Passes
addPattern("LOOT_ROLL_PASSED", KIND_PASS);
addPattern("LOOT_ROLL_PASSED_AUTO", KIND_PASS);
addPattern("LOOT_ROLL_PASSED_AUTO_FEMALE", KIND_PASS);

-- Anything but a pass
addPattern("LOOT_ROLL_NEED", KIND_ROLL, "Need");
addPattern("LOOT_ROLL_GREED", KIND_ROLL, "Greed");
addPattern("LOOT_ROLL_DISENCHANT", KIND_ROLL, "Disenchant");
addPattern("LOOT_ROLL_TRANSMOG", KIND_ROLL, "Transmog");
addPattern("LOOT_ROLL_ROLLED_NEED", KIND_ROLL, "Need", true);
addPattern("LOOT_ROLL_ROLLED_GREED", KIND_ROLL, "Greed", true);
addPattern("LOOT_ROLL_ROLLED_DE", KIND_ROLL, "Disenchant", true);
addPattern("LOOT_ROLL_ROLLED_TRANSMOG", KIND_ROLL, "Transmog", true);

-- The roll is over
addPattern("LOOT_ROLL_WON", KIND_RESOLVED);
addPattern("LOOT_ROLL_YOU_WON", KIND_RESOLVED);
addPattern("LOOT_ROLL_ALL_PASSED", KIND_RESOLVED);

---@class GargulMasterLootMonitor
---@field running boolean
---@field restorePending boolean True after a reload until the rolls that are still open are picked up again
---@field OpenRolls table
---@field AutoRolled table rollID => the roll type we picked for it
---@field RecentAwards table { itemID, id, at, claimed } of items we assigned, kept for RECENT_AWARD_SECONDS
---@field bagWarningAt number
---@field bagWarningLevel string|nil "low" or "full"
local Monitor = {
    running = false,
    restorePending = false,
    OpenRolls = {},
    AutoRolled = {},
    RecentAwards = {},
    bagWarningAt = 0,
    bagWarningLevel = nil,
};

GL.GargulMasterLoot.Monitor = Monitor; ---@type GargulMasterLootMonitor

---@param resumed? boolean We loaded a running session after a reload or login
---@return nil
function Monitor:start(resumed)
    if (self.running) then
        return;
    end

    self.running = true;
    self.restorePending = resumed == true;
    self.OpenRolls = {};
    self.AutoRolled = {};

    GL.Events:register("GMLMonitorStartLootRollListener", "START_LOOT_ROLL", function (_, rollID, rollTime)
        self:onStartLootRoll(rollID, rollTime);
    end);

    -- BoP items need a confirmation, but only for the rolls we made ourselves
    GL.Events:register("GMLMonitorConfirmLootRollListener", "CONFIRM_LOOT_ROLL", function (_, rollID, roll)
        self:onConfirmLootRoll(rollID, roll);
    end);

    GL.Events:register("GMLMonitorChatLootListener", "CHAT_MSG_LOOT", function (_, message)
        self:onChatLoot(message);
    end);

    -- Whether we have room ourselves decides if a random pick is possible
    GL.Events:register("GMLMonitorBagUpdateListener", "BAG_UPDATE_DELAYED", function ()
        if (#self:pendingAssignments() > 0) then
            self:assignmentsChanged();
        end
    end);

    -- The roll ended early (e.g. the item was looted), it can't be assigned anymore
    GL.Events:register(CANCEL_LOOT_ROLL_LISTENER_ID, "CANCEL_LOOT_ROLL", function (_, rollID)
        local Roll = self.OpenRolls[tostring(rollID)];
        if (Roll and Roll.action == ItemActions.ASSIGN and not Roll.assignee) then
            Roll.cancelled = true;
            GL:cancelTimer({ Roll.assignTimerID, Roll.playersTimerID, });
            GL.GroupLoot:releaseRollFrame(Roll.rollID);
            self:assignmentsChanged();
        end
    end);

    -- Nothing reaches us during a loading screen. Logins and reloads reset the clocks via Mode:engage,
    -- a zone change only gets some extra slack so it doesn't wipe warnings that are already out
    GL.Events:register("GMLMonitorEnteringWorldListener", "PLAYER_ENTERING_WORLD", function ()
        local graceUntil = GetTime() + Config.graceSeconds;

        for _, Entry in pairs(Mode.Members) do
            Entry.graceUntil = math.max(Entry.graceUntil or 0, graceUntil);
        end

        -- The client lists open rolls from here on, they don't start again after a reload
        if (self.restorePending) then
            self.restorePending = false;
            self:restoreRolls();
        end
    end);

    GL:interval(5, TICK_TIMER_ID, function () self:tick(); end);
end

---@return nil
function Monitor:stop()
    if (not self.running) then
        return;
    end

    self.running = false;
    self.restorePending = false;

    GL.Events:unregister({
        "GMLMonitorStartLootRollListener",
        "GMLMonitorConfirmLootRollListener",
        "GMLMonitorChatLootListener",
        "GMLMonitorBagUpdateListener",
        "GMLMonitorEnteringWorldListener",
        CANCEL_LOOT_ROLL_LISTENER_ID,
    });

    GL:cancelTimer(TICK_TIMER_ID);

    for _, Roll in pairs(self.OpenRolls) do
        GL:cancelTimer({ Roll.timerID, Roll.reminderTimerID, Roll.assignTimerID, Roll.playersTimerID, });

        -- Unassigned items go back to the master looter's own roll frame
        if (Roll.action == ItemActions.ASSIGN and not Roll.assignee and not Roll.cancelled) then
            GL.GroupLoot:releaseRollFrame(Roll.rollID);
            GL.GroupLoot:showRollFrame(Roll.rollID);
        end
    end

    self.OpenRolls = {};
    self.AutoRolled = {};
    self:assignmentsChanged();
end

--- Treat everyone as freshly seen. Used after we loaded or resumed a session.
---
---@return nil
function Monitor:resetClocks()
    local now = GetTime();

    for _, Entry in pairs(Mode.Members) do
        Entry.lastSeen = now;
        Entry.graceUntil = now + Config.graceSeconds;
        Entry.heartbeatViolation = nil;
        Entry.tamperReason = nil;
        Entry.logoutAt = nil;
    end
end

--- Any message from a member counts as proof of life
---
---@param Message CommMessage
---@return table|nil Entry
---@return string id
function Monitor:entryFor(Message)
    local id = identity(Message.senderFqn or (Message.Sender and Message.Sender.name));
    local Entry = Mode.Members[id];
    if (Entry) then
        Entry.lastSeen = GetTime();
    end

    return Entry, id;
end

--- Is this message for the running session?
---
---@param Message CommMessage
---@return boolean
function Monitor:validMessage(Message)
    local content = Message.content;

    return self.running
        and not Message.Sender.isSelf
        and Mode.Session ~= nil
        and type(content) == "table"
        and content.sessionID == Mode.Session.sessionID;
end

--[[ BAGS ]]

--- Free slots in bags that can hold anything (no quivers, soul bags etc.)
---
---@return number
function Monitor:freeBagSlots()
    local free = 0;

    for bag = 0, _G.NUM_BAG_SLOTS or 4 do
        local slots, bagType = GL.GetContainerNumFreeSlots(bag);

        if ((tonumber(bagType) or 0) == 0) then
            free = free + (tonumber(slots) or 0);
        end
    end

    return free;
end

--- The master looter wins everything, warn when that's about to stop fitting
---
---@return nil
function Monitor:checkBagSpace()
    local free = self:freeBagSlots();
    if (free > LOW_BAG_SPACE) then
        return;
    end

    local now = GetTime();
    local level = free == 0 and "full" or "low";
    if (level == self.bagWarningLevel and now - self.bagWarningAt < (free == 0 and 10 or 60)) then
        return;
    end

    self.bagWarningAt = now;
    self.bagWarningLevel = level;

    if (free == 0) then
        GL:warning(L["Gargul Master Loot: your bags are full! Make room right away or you can't receive the items you win"]);
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master");
        return;
    end

    GL:warning((L["Gargul Master Loot: only %d free bag slots left, make room for the items you'll win"]):format(free));
end

--[[ VIOLATIONS ]]

---@param Entry table|nil
---@param kind string
---@param reason string
---@param itemLink string|nil
---@param name? string Defaults to the name of Entry
---@return nil
function Monitor:violation(Entry, kind, reason, itemLink, name)
    name = name or (Entry and Entry.name) or "?";

    if (Entry and Entry.status ~= "accepted") then
        reason = ("%s (%s)"):format(reason, L["had not opted in"]);
    end

    GL.Interface.GargulMasterLoot.ViolationPopup:report({
        name = name,
        kind = kind,
        reason = reason,
        itemLink = itemLink,
    });
end

--- Tell the group someone rolled instead of passing, if the master looter wants that
---
---@param Entry table
---@param rollType string|nil
---@param itemLink string
---@return nil
function Monitor:announceRoll(Entry, rollType, itemLink)
    if (Entry.status ~= "accepted"
        or not GL.Settings:get("GargulMasterLoot.announceViolations")
    ) then
        return;
    end

    GL:sendChatMessage(
        (L.CHAT["Gargul Master Loot: %s rolled %s on %s instead of passing"]):format(Entry.name or "?", L.CHAT[rollType or "something"], itemLink),
        "GROUP"
    );
end

--- Clients report a broken auto-pass both right away and in every heartbeat after,
--- only warn when the problem is new or changed
---
---@param Entry table
---@param reason string
---@return nil
function Monitor:tamper(Entry, reason)
    if (Entry.tamperReason == reason) then
        return;
    end

    Entry.tamperReason = reason;
    self:violation(Entry, "tamper", reason);
end

--[[ INCOMING COMMS ]]

---@param Message CommMessage
---@return nil
function Monitor:onHeartbeat(Message)
    if (not self:validMessage(Message)) then
        return;
    end

    local Entry = self:entryFor(Message);
    if (not Entry) then
        return;
    end

    Entry.logoutAt = nil; -- They're back, also when their "loaded" message got lost

    if (Entry.heartbeatViolation) then
        Entry.heartbeatViolation = nil;
        GL:message((L["%s is reachable again"]):format(Entry.name));
    end

    if (Message.content.ok == false) then
        self:tamper(Entry, cleanText(Message.content.reason, MAXIMUM_REASON_LENGTH) or L["Auto-pass integrity check failed"]);
    elseif (Message.content.ok == true and Entry.tamperReason) then
        Entry.tamperReason = nil;
        GL:message((L["%s's auto-pass works again"]):format(Entry.name));
    end

    Mode:resendActionsIfStale(Entry, Message.content.actionsFingerprint, Mode.Session.sessionID);
end

---@param Message CommMessage
---@return nil
function Monitor:onPassReport(Message)
    if (not self:validMessage(Message)) then
        return;
    end

    local Entry, id = self:entryFor(Message);
    local itemID = GL:getItemIDFromLink(Message.content.itemLink);

    if (not Entry or not itemID) then
        return;
    end

    local Roll = self:findRoll(itemID, function (Candidate) return not Candidate.Reports[id]; end);

    if (Roll) then
        Roll.Reports[id] = true;
    end
end

---@param Message CommMessage
---@return nil
function Monitor:onStateChange(Message)
    if (not self:validMessage(Message)) then
        return;
    end

    local Entry, id = self:entryFor(Message);
    if (not Entry) then
        return;
    end

    local event = Message.content.event;

    if (event == "loaded") then
        Entry.logoutAt = nil;
        Entry.graceUntil = GetTime() + Config.graceSeconds;
        Entry.heartbeatViolation = nil;
        Mode:resendActionsIfStale(Entry, Message.content.actionsFingerprint, Mode.Session.sessionID);
    elseif (event == "loggingOut") then
        self:awaitReturn(Entry, id);
    elseif (event == "tamper") then
        self:tamper(Entry, cleanText(Message.content.reason, MAXIMUM_REASON_LENGTH) or L["Auto-pass was interrupted"]);
    elseif (event == "skipped") then
        -- The client didn't pass on purpose (e.g. we were out of range), keep the reason for if they roll
        local itemID = GL:getItemIDFromLink(Message.content.itemLink);
        local Roll = itemID and self:findRoll(itemID, function (Candidate) return not Candidate.Skipped[id]; end);

        if (Roll) then
            Roll.Skipped[id] = cleanText(Message.content.reason, MAXIMUM_REASON_LENGTH) or "?";
        end
    end
end

--- Warn when a player that logged out doesn't come back in time
---
---@param Entry table
---@param id string
---@return nil
function Monitor:awaitReturn(Entry, id)
    local logoutAt = GetTime();
    Entry.logoutAt = logoutAt;

    GL:after(LOGOUT_GRACE, "GML.Monitor.Logout." .. id, function ()
        if (Entry.logoutAt == logoutAt and Mode.Members[id] == Entry) then
            Entry.logoutAt = nil;
            self:violation(Entry, "left", L["logged out or reloaded without coming back (Gargul disabled?)"]);
        end
    end);
end

--- A client came back and asked about the session
---
---@param Message CommMessage
---@return nil
function Monitor:onSync(Message)
    if (not self.running) then
        return;
    end

    local Entry = self:entryFor(Message);
    if (Entry) then
        Entry.logoutAt = nil;
        Entry.graceUntil = GetTime() + Config.graceSeconds;
    end
end

--[[ HEARTBEATS ]]

--- Runs every few seconds: spot players that went quiet
---
---@return nil
function Monitor:tick()
    if (not self.running or not Mode:isActive()) then
        return;
    end

    local now = GetTime();

    -- Keep online state fresh, without touching member status
    local Online = {};
    for _, Member in pairs(GL.User:groupMembers()) do
        Online[memberIdentity(Member)] = Member.online ~= false;
    end

    local messagesBlocked = GL.InChatMessagingLockdown();

    for id, Entry in pairs(Mode.Members) do
        Entry.online = Online[id] ~= false;

        -- Nobody can reach us during a boss fight, start counting again after it
        if (messagesBlocked) then
            Entry.lastSeen = now;

            if (Entry.logoutAt) then
                self:awaitReturn(Entry, id);
            end
        end

        if (Entry.status == "accepted"
            and Entry.online
            and not Entry.heartbeatViolation
            and now > (Entry.graceUntil or 0)
            and now - (Entry.lastSeen or now) > Config.heartbeatTimeout
        ) then
            Entry.heartbeatViolation = true;
            self:violation(Entry, "silent", (L["no sign of Gargul for %d seconds (disabled or removed?)"]):format(math.floor(now - Entry.lastSeen)));
        elseif (not Entry.online) then
            -- Offline players can't be reached, don't count that against them when they return
            Entry.lastSeen = now;
            Entry.graceUntil = now + Config.graceSeconds;
        end
    end
end

--[[ ROLLS ]]

--- Find the oldest open roll of an item, optionally only those that pass the filter.
--- Identical items roll at the same time: matching messages to the oldest roll that
--- doesn't have one yet spreads them over all of those rolls.
---
---@param itemID number
---@param filter? fun(Roll: table): boolean
---@param preferred? fun(Roll: table): boolean Rolls that pass this go first
---@return table|nil
function Monitor:findRoll(itemID, filter, preferred)
    if (preferred) then
        local Preferred = self:findRoll(itemID, function (Roll)
            return (not filter or filter(Roll)) and preferred(Roll);
        end);

        if (Preferred) then
            return Preferred;
        end
    end

    local Found;

    for _, Roll in pairs(self.OpenRolls) do
        if (Roll.itemID == itemID
            and (not filter or filter(Roll))
            and (not Found or Roll.rollID < Found.rollID)
        ) then
            Found = Roll;
        end
    end

    return Found;
end

---@param rollID number
---@param rollTime number|nil
---@return nil
function Monitor:onStartLootRoll(rollID, rollTime)
    if (not self.running or not Mode:isActive() or not tonumber(rollID)) then
        return;
    end

    local seconds = Mode.rollSeconds(rollTime);
    self:track(tonumber(rollID), seconds, seconds, false);
end

--- Pick up the rolls that were still open when we reloaded, as if they just started
---
---@return nil
function Monitor:restoreRolls()
    if (not self.running
        or not Mode:isActive()
        or type(_G.GetActiveLootRollIDs) ~= "function"
        or type(_G.GetLootRollTimeLeft) ~= "function"
    ) then
        return;
    end

    local Session = Mode.Session;
    local Saved = type(Session.Rolls) == "table" and Session.Rolls or {};
    Session.Rolls = {};

    for _, activeRollID in ipairs(_G.GetActiveLootRollIDs() or {}) do
        local rollID = tonumber(activeRollID);
        local key = tostring(rollID);
        local Persisted = type(Saved[key]) == "table" and Saved[key] or nil;
        Session.Rolls[key] = Persisted;

        local timeLeft = rollID and (tonumber(_G.GetLootRollTimeLeft(rollID)) or 0) / 1000 or 0;
        if (timeLeft > 0 and not self.OpenRolls[key] and not (Persisted and Persisted.rolled)) then
            -- Only Retail tells how long a roll runs in total, elsewhere we only know what's left
            local duration = C_Loot and type(C_Loot.GetLootRollDuration) == "function" and C_Loot.GetLootRollDuration(rollID) or nil;

            self:track(rollID, math.max(Mode.rollSeconds(duration), timeLeft), timeLeft, true);
        end
    end
end

--- What we keep of a roll through a reload: who holds it for an assignment, whether we rolled on it already
--- and who gets it after the boss fight
---
---@param key string
---@param fresh boolean Forget what was kept for this roll ID before
---@return table
function Monitor:persistedRoll(key, fresh)
    local Session = Mode.Session;
    Session.Rolls = type(Session.Rolls) == "table" and Session.Rolls or {};

    local Persisted = Session.Rolls[key];
    if (fresh or type(Persisted) ~= "table" or type(Persisted.Received) ~= "table") then
        Persisted = { Received = {}, rolled = false, };
        Session.Rolls[key] = Persisted;
    end

    return Persisted;
end

--- Did this player's Gargul get the roll too? Only opted in players near us do.
--- A method because the E2E fakes can't reach local functions.
---
---@param Entry table|nil
---@return boolean
function Monitor:getsRoll(Entry)
    return Entry ~= nil
        and Entry.status == "accepted"
        and Entry.online ~= false
        and UnitIsVisible(Entry.unit or Entry.name) and true or false;
end

--- Watch a roll and do what Gargul Master Loot does with its item
---
---@param rollID number
---@param seconds number How long the roll runs in total
---@param timeLeft number Seconds until the roll ends
---@param restored boolean Picked up again after a reload
---@return nil
function Monitor:track(rollID, seconds, timeLeft, restored)
    local itemLink = GetLootRollItemLink(rollID);
    local itemID = itemLink and GL:getItemIDFromLink(itemLink);
    if (not itemID) then
        return;
    end

    -- Only those near us get this roll, decide that now: by the time the roll ends people have moved around.
    -- The passes we saw before a reload are gone, so nobody is expected to pass on a restored roll.
    local Eligible = {};
    local key = tostring(rollID);
    local Persisted = self:persistedRoll(key, not restored);
    if (not restored) then
        local messagesBlocked = GL.InChatMessagingLockdown();

        for id, Entry in pairs(Mode.Members) do
            if (self:getsRoll(Entry)) then
                Eligible[id] = true;

                -- Their Gargul holds the roll but can't tell us during a boss fight, so we don't know their bag space either
                if (messagesBlocked and not Entry.heartbeatViolation) then
                    Persisted.Received[id] = { bagSpace = true, assumed = true, };
                end
            end
        end
    end

    local Roll = {
        key = key,
        rollID = rollID,
        timerID = "GML.Monitor.Roll." .. key,
        reminderTimerID = "GML.Monitor.Reminder." .. key,
        assignTimerID = "GML.Monitor.Assign." .. key,
        playersTimerID = "GML.Monitor.Players." .. key,
        itemID = itemID,
        itemLink = itemLink,
        startedAt = GetTime() - (seconds - timeLeft),
        seconds = seconds,
        restored = restored,
        resolved = false,
        action = nil, -- What Gargul Master Loot does with the item, known once it loaded
        actionKnown = false,
        players = nil, -- The PackMule target the item goes to by itself, known once it loaded
        choosing = false, -- True while we wait for those players' Gargul, the master looter doesn't have to assign yet
        settled = false, -- True once everyone had a moment to report the roll
        assignee = nil, -- Identity of whoever the item was assigned to
        Picked = Persisted.Picked, -- { id, how, poolSize } of a winner we can't tell anyone about until the boss fight is over
        selfRoll = nil, -- What we picked ourselves, if the client tells us
        Eligible = Eligible,
        Persisted = Persisted,
        Received = Persisted.Received, -- Players whose Gargul holds the roll for an assignment
        Seen = {}, -- Players we saw a pass or roll of
        Passed = {},
        Reports = {},
        Skipped = {},
        Flagged = {},
    };

    self.OpenRolls[key] = Roll;

    GL:after(timeLeft + Config.missingPassGraceSeconds, Roll.timerID, function ()
        self:evaluate(Roll);
    end);

    self:withAction(Roll, function (action)
        if (not self.running or self.OpenRolls[key] ~= Roll or not action) then
            return;
        end

        if (action == ItemActions.RANDOM) then
            self:rollRandom(Roll);
            return;
        end

        -- Right after a reload our bags may not be known yet, Mode:resume checks them a little later.
        -- Items for specific players usually don't end up in our bags.
        if (not restored and GL:empty(Roll.players)) then
            self:checkBagSpace();
        end

        if (action == ItemActions.ASSIGN) then
            self:startAssignment(Roll);
        elseif (GL.Settings:get("GargulMasterLoot.autoRoll")) then
            self:autoRoll(Roll);
        else
            GL:after(math.max(5, seconds - ROLL_REMINDER_SECONDS - (GetTime() - Roll.startedAt)), Roll.reminderTimerID, function ()
                self:remindToRoll(Roll);
            end);
        end
    end);
end

--- Call func with the action of this roll, once its item has loaded
---
---@param Roll table
---@param func fun(action: string|nil)
---@return nil
function Monitor:withAction(Roll, func)
    if (Roll.actionKnown) then
        func(Roll.action);
        return;
    end

    GL:onItemLoadDo(Roll.itemLink, function (Details)
        if (not Roll.actionKnown) then
            Roll.action, Roll.players = Mode:itemAction(Details, Roll.itemID);
            Roll.actionKnown = true;
        end

        func(Roll.action);
    end);
end

--- Roll on the item ourselves and hide our roll frame
---
---@param Roll table
---@param rollType number
---@return nil
function Monitor:roll(Roll, rollType)
    Roll.Persisted.rolled = true;
    self.AutoRolled[Roll.rollID] = rollType;
    RollOnLoot(Roll.rollID, rollType);
    GL.GroupLoot:hideRollFrame(Roll.rollID);
end

--- Need (or Transmog / Greed when Need isn't allowed)
---
---@param Roll table
---@return nil
function Monitor:autoRoll(Roll)
    local rollType = Mode.bestRoll(Roll.rollID, true);
    if (rollType) then
        self:roll(Roll, rollType);
    end
end

--- Greed like everyone else, or pass when our bags are full
---
---@param Roll table
---@return nil
function Monitor:rollRandom(Roll)
    local rollType = self:freeBagSlots() > 0 and Mode.bestRoll(Roll.rollID, false) or nil;
    self:roll(Roll, rollType or GL.Data.Constants.GroupLootActions.PASS);
end

--[[ ASSIGNING ]]

--- Our own identity, used as the assignee when we keep an item
---
---@return string
local function ownIdentity()
    return identity(GL.User.name);
end

--- Everyone waits for us to pick who gets this item, or for Gargul when it goes to specific players
---
---@param Roll table
---@return nil
function Monitor:startAssignment(Roll)
    Roll.deadline = Roll.startedAt + Mode.assignSeconds(Roll.seconds);

    GL.GroupLoot:holdRollFrame(Roll.rollID);
    GL:after(math.max(Roll.deadline - GetTime(), .1), Roll.assignTimerID, function ()
        self:assignmentTimedOut(Roll);
    end);

    -- Picked before a reload. Group data isn't reliable right after it, so don't assign right away
    if (Roll.Picked) then
        GL:after(Config.playersSettleSeconds, Roll.playersTimerID, function () self:assignPickedAfterFight(Roll); end);
        return;
    end

    if (#GL.PackMule:targetPlayers(Roll.players) == 0) then
        GL.Interface.GargulMasterLoot.Assign:open();
        return;
    end

    Roll.choosing = true;
    GL:after(Config.playersSettleSeconds, Roll.playersTimerID, function ()
        Roll.settled = true;
        self:assignToPlayers(Roll, false);

        if (Roll.choosing) then
            GL:after(Config.playersWaitSeconds - Config.playersSettleSeconds, Roll.playersTimerID, function ()
                self:assignToPlayers(Roll, true);
            end);
        end
    end);
    self:assignToPlayers(Roll, false);
end

--- Players ignore an assignment that arrives before their Gargul holds the roll, and only pass once time runs out.
--- That's why everyone gets a moment to report the roll before we assign it by ourselves.
---
---@param Roll table
---@return boolean
function Monitor:canAssignYet(Roll)
    if (Roll.settled) then
        return true;
    end

    for id in pairs(Roll.Eligible) do
        if (not Roll.Received[id] or Roll.Received[id].assumed) then
            return false;
        end
    end

    return true;
end

--- The identity of a player in a PackMule target, empty when it's the disenchanter and there is none
---
---@param name string
---@return string
local function targetIdentity(name)
    if (name == GL.PackMule.SELF) then
        return ownIdentity();
    end

    if (name == GL.PackMule.DE) then
        name = GL.PackMule.disenchanter;
    end

    return not GL:empty(name) and identity(GL:addRealm(name)) or "";
end

--- The identities behind one entry of a PackMule target: all online players of a class, or one player
---
---@param name string
---@return table
local function targetIdentities(name)
    local class = GL.PackMule:classToken(name);
    if (not class) then
        return { targetIdentity(name), };
    end

    local Identities = {};
    for _, Member in ipairs(GL.PackMule:classMembers(class)) do
        table.insert(Identities, memberIdentity(Member));
    end

    return Identities;
end

--- Who gets an item that goes to specific players. The list decides: players with full bags or without the roll are skipped.
---
---@param Roll table
---@param final boolean Don't wait for players whose Gargul didn't report the roll yet
---@return string|nil id
---@return boolean waiting
function Monitor:choosePlayer(Roll, final)
    local Names, mode = GL.PackMule:targetPlayers(Roll.players);
    local Candidates, Pool, InPool = {}, {}, {};
    local waiting = false;

    for _, Candidate in ipairs(self:candidates(Roll)) do
        Candidates[Candidate.id] = Candidate;
    end

    for _, name in ipairs(Names) do
        for _, id in ipairs(targetIdentities(name)) do
            local Candidate = Candidates[id];

            if (Candidate) then
                if (Candidate.bagSpace and not InPool[id]) then
                    InPool[id] = true;
                    table.insert(Pool, id);
                end
            elseif (not final and self:getsRoll(Mode.Members[id])) then
                waiting = true;
            end
        end

        -- Players further down the list only matter when this one can't have it
        if (mode == "first" and (waiting or #Pool > 0)) then
            break;
        end
    end

    if (waiting or #Pool == 0) then
        return nil, waiting;
    end

    return Pool[math.random(#Pool)], false;
end

--- Give the item to one of its players, or leave it to the master looter when none of them can have it
---
---@param Roll table
---@param final boolean Don't wait for players whose Gargul didn't report the roll yet
---@return nil
function Monitor:assignToPlayers(Roll, final)
    if (not self.running or self.OpenRolls[Roll.key] ~= Roll or not Roll.choosing or Roll.cancelled) then
        return;
    end

    -- Right after a reload our bags may not be known yet, we'd skip ourselves
    if (Roll.restored and not Roll.settled and not final) then
        return;
    end

    local id, waiting = self:choosePlayer(Roll, final);
    if (waiting or (id and not final and not self:canAssignYet(Roll))) then
        return;
    end

    Roll.choosing = false;
    GL:cancelTimer(Roll.playersTimerID);

    if (id and self:assign(Roll, id)) then
        return;
    end

    GL:warning((L["Gargul Master Loot: nobody you picked for %s can receive it (%s), assign it yourself"]):format(
        Roll.itemLink,
        GL.PackMule:describeTarget(Roll.players)
    ));
    GL.Interface.GargulMasterLoot.Assign:open();
end

--- Items waiting for us to assign them, the most urgent one first
---
---@return table
function Monitor:pendingAssignments()
    local Pending = {};

    for _, Roll in pairs(self.OpenRolls) do
        if (Roll.action == ItemActions.ASSIGN
            and Roll.deadline
            and not Roll.choosing
            and not Roll.assignee
            and not Roll.Picked
            and not Roll.cancelled
        ) then
            table.insert(Pending, Roll);
        end
    end

    table.sort(Pending, function (a, b)
        if (a.deadline ~= b.deadline) then
            return a.deadline < b.deadline;
        end

        return a.rollID < b.rollID;
    end);

    return Pending;
end

--- Who we can assign this roll to: us, and everyone whose Gargul holds the roll
---
---@param Roll table
---@return table { id, name, fqn, isSelf, bagSpace }
function Monitor:candidates(Roll)
    local Candidates = {
        { id = ownIdentity(), name = GL.User.name, fqn = GL.User.fqn, isSelf = true, bagSpace = self:freeBagSlots() > 0, },
    };

    local Others = {};
    for id, Received in pairs(Roll.Received) do
        local Entry = Mode.Members[id];
        if (Entry) then
            table.insert(Others, { id = id, name = Entry.name, fqn = Entry.fqn, bagSpace = Received.bagSpace, });
        end
    end

    table.sort(Others, function (a, b) return (a.name or "") < (b.name or ""); end);

    for _, Candidate in ipairs(Others) do
        table.insert(Candidates, Candidate);
    end

    return Candidates;
end

---@return nil
function Monitor:assignmentsChanged()
    GL.Interface.GargulMasterLoot.Assign:refresh();
end

--- Candidates a random pick can land on: only those with room in their bags
---
---@param Roll table
---@return table
function Monitor:randomCandidates(Roll)
    local Pool = {};

    for _, Candidate in ipairs(self:candidates(Roll)) do
        if (Candidate.bagSpace) then
            table.insert(Pool, Candidate);
        end
    end

    return Pool;
end

--- Give the item to a random candidate
---
---@param Roll table
---@return boolean
function Monitor:assignRandom(Roll)
    local Pool = self:randomCandidates(Roll);
    if (#Pool == 0) then
        return false;
    end

    return self:assign(Roll, Pool[math.random(#Pool)].id, ASSIGNED_AT_RANDOM, #Pool);
end

--- Give the item to a player: they Need, everyone else (us included) passes
---
---@param Roll table
---@param id string Identity of the winner
---@param how? string ASSIGNED_AT_RANDOM or ASSIGNED_ON_TIMEOUT, nil when the master looter picked the winner
---@param poolSize? number How many players a random pick was made from
---@return boolean
function Monitor:assign(Roll, id, how, poolSize)
    if (not self.running
        or self.OpenRolls[Roll.key] ~= Roll
        or Roll.assignee
        or Roll.cancelled
        or Roll.action ~= ItemActions.ASSIGN
    ) then
        return false;
    end

    local isSelf = id == ownIdentity();
    local Entry = Mode.Members[id];
    if (not isSelf and not (Entry and Roll.Received[id])) then
        return false;
    end

    -- The message would get lost and everyone, the winner included, would pass
    if (not isSelf and GL.InChatMessagingLockdown()) then
        self:holdPick(Roll, id, how, poolSize);
        return true;
    end

    local winner = isSelf and (GL.User.fqn or GL.User.name) or (Entry.fqn or Entry.name);
    local winnerName = isSelf and GL.User.name or Entry.name;

    Roll.assignee = id;
    GL:cancelTimer({ Roll.assignTimerID, Roll.playersTimerID, });
    GL.GroupLoot:releaseRollFrame(Roll.rollID);

    GL.CommMessage.new({
        action = CommActions.gmlAssign,
        channel = "GROUP",
        content = {
            sessionID = Mode.Session.sessionID,
            rollID = Roll.rollID,
            itemLink = Roll.itemLink,
            winner = winner,
        },
    }):send();

    if (isSelf) then
        self:autoRoll(Roll);
    else
        self:roll(Roll, GL.Data.Constants.GroupLootActions.PASS);
    end

    if (how == ASSIGNED_ON_TIMEOUT) then
        GL:warning((L["Gargul Master Loot: you didn't assign %s in time, so you keep it"]):format(Roll.itemLink));
        GL:sendChatMessage(
            (L.CHAT["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"]):format(Roll.itemLink, GL.User.name),
            "GROUP"
        );
    elseif (how == ASSIGNED_AT_RANDOM) then
        GL:sendChatMessage(
            (L.CHAT["Gargul Master Loot: %s goes to %s, picked at random out of %d players"]):format(Roll.itemLink, GL:disambiguateName(winner), poolSize or 1),
            "GROUP"
        );
    else
        GL:message((L["Gargul Master Loot: %s goes to %s"]):format(Roll.itemLink, winnerName or "?"));
    end

    self:recordAward(Roll, winner, how);
    self:assignmentsChanged();

    return true;
end

--- Assign the item to this player as soon as the boss fight is over
---
---@param Roll table
---@param id string
---@param how? string
---@param poolSize? number
---@return nil
function Monitor:holdPick(Roll, id, how, poolSize)
    Roll.Picked = { id = id, how = how, poolSize = poolSize, };
    Roll.Persisted.Picked = Roll.Picked;

    GL:message((L["Gargul Master Loot: %s goes to %s as soon as the boss fight is over, WoW blocks addon messages until then"]):format(
        Roll.itemLink,
        Mode.Members[id].name or "?"
    ));

    self:assignPickedAfterFight(Roll);
    self:assignmentsChanged();
end

---@param Roll table
---@return nil
function Monitor:assignPickedAfterFight(Roll)
    GL:interval(.5, Roll.playersTimerID, function ()
        if (GL.InChatMessagingLockdown()) then
            return;
        end

        local Picked = Roll.Picked;

        GL:cancelTimer(Roll.playersTimerID);
        Roll.Picked = nil;
        Roll.Persisted.Picked = nil;

        -- They left the group in the meantime, pick someone else
        if (not self:assign(Roll, Picked.id, Picked.how, Picked.poolSize)) then
            self:assignmentsChanged();
        end
    end);
end

--- The boss fight outlasted the roll and everyone else passes: win the item ourselves and
--- award it to the player we picked after the fight, so we can trade it to them
---
---@param Roll table
---@param Winner table
---@param how? string
---@return nil
function Monitor:winForPlayer(Roll, Winner, how)
    Roll.assignee = ownIdentity();
    GL:cancelTimer({ Roll.assignTimerID, Roll.playersTimerID, });
    GL.GroupLoot:releaseRollFrame(Roll.rollID);
    self:autoRoll(Roll);

    GL:warning((L["Gargul Master Loot: the boss fight lasted too long to give %s to %s. You win it instead, trade it to them after the fight"]):format(
        Roll.itemLink,
        Winner.name or "?"
    ));

    -- Receiving the item doesn't make it ours
    self:rememberAward(Roll.itemID, GL.User.fqn or GL.User.name);

    -- Saved outside of the session, the award is due even when that ends or we reload
    local secondsLeft = Roll.startedAt + Roll.seconds - GetTime() + Config.missingPassGraceSeconds;
    local LateAwards = self:lateAwards();
    table.insert(LateAwards, {
        winner = Winner.fqn or Winner.name,
        awardedBy = GL.User.fqn,
        itemID = Roll.itemID,
        itemLink = Roll.itemLink,
        random = how == ASSIGNED_AT_RANDOM,
        dueAt = GetServerTime() + math.ceil(secondsLeft), -- Trading needs the item in our bags, so the roll has to be over
    });
    GL.DB.GargulMasterLoot.LateAwards = LateAwards;

    self:awaitLateAwards();
    self:assignmentsChanged();
end

--- Items we won for someone else and still have to award to them
---
---@return table
function Monitor:lateAwards()
    local LateAwards = GL.DB.GargulMasterLoot.LateAwards;

    return type(LateAwards) == "table" and LateAwards or {};
end

--- Award the items we won for someone else, once the boss fight and their roll are over
---
---@return nil
function Monitor:awaitLateAwards()
    GL:interval(1, LATE_AWARDS_TIMER_ID, function ()
        if (GL.InChatMessagingLockdown()) then
            return;
        end

        local Due, Waiting = {}, {};
        local waiting = false;

        for _, Award in ipairs(self:lateAwards()) do
            local isOurs = Award.awardedBy == GL.User.fqn; -- Saved data is shared with our other characters

            if (isOurs and GetServerTime() >= Award.dueAt) then
                table.insert(Due, Award);
            else
                table.insert(Waiting, Award);
                waiting = waiting or isOurs;
            end
        end

        GL.DB.GargulMasterLoot.LateAwards = #Waiting > 0 and Waiting or nil;
        if (not waiting) then
            GL:cancelTimer(LATE_AWARDS_TIMER_ID);
        end

        for _, Award in ipairs(Due) do
            GL.AwardedLoot:addWinner({
                winner = Award.winner,
                itemLink = Award.itemLink,
                date = Award.dueAt, -- We may have logged out in between
                broadcast = true,
                RollBracket = Award.random and { L["Random"], } or nil,
            });
        end
    end);
end

--- Continue with the awards that were still due before a reload
---
---@return nil
function Monitor:resumeLateAwards()
    local resume = false;

    for _, Award in ipairs(self:lateAwards()) do
        if (Award.awardedBy == GL.User.fqn) then
            resume = true;

            -- We may still have to receive it, which doesn't make it ours
            if (GetServerTime() < Award.dueAt) then
                self:rememberAward(Award.itemID, GL.User.fqn);
            end
        end
    end

    -- Our bags and group aren't known yet right after logging in
    if (resume) then
        GL:after(10, LATE_AWARDS_TIMER_ID, function () self:awaitLateAwards(); end);
    end
end

--- Put the assignment in the award history, so it shows up in /gl ah and exports like any other award
---
---@param Roll table
---@param winner string
---@param how? string
---@return nil
function Monitor:recordAward(Roll, winner, how)
    self:rememberAward(Roll.itemID, winner);

    GL.AwardedLoot:addWinner({
        winner = winner,
        itemLink = Roll.itemLink,

        -- Timeouts and random picks were announced already
        announce = how == nil,

        -- The winner gets the item from the roll, there's nothing to trade
        automaticallyAwarded = true,
        broadcast = true,
        RollBracket = how == ASSIGNED_AT_RANDOM and { L["Random"], } or nil,
    });
end

--- The award of an assigned item is in the history already, also for everyone we broadcast it to
---
---@param itemID number
---@param winner string
---@return nil
function Monitor:rememberAward(itemID, winner)
    table.insert(self.RecentAwards, { itemID = tonumber(itemID), id = identity(winner or ""), at = GetTime(), });
end

--- The most recent assignment of this item to this player
---
---@param itemID number
---@param playerName string
---@param includeClaimed boolean
---@return table|nil
function Monitor:recentAward(itemID, playerName, includeClaimed)
    local id = identity(playerName or "");
    local now = GetTime();

    for index = #self.RecentAwards, 1, -1 do
        local Award = self.RecentAwards[index];

        if (now - Award.at > RECENT_AWARD_SECONDS) then
            table.remove(self.RecentAwards, index);
        elseif (Award.itemID == tonumber(itemID)
            and Award.id == id
            and (includeClaimed or not Award.claimed)
        ) then
            return Award;
        end
    end

    return nil;
end

--- Was this item just assigned to this player? Keeps the award on receive setting from awarding it a second time.
---
---@param itemID number
---@param playerName string
---@return boolean
function Monitor:claimAward(itemID, playerName)
    local Award = self:recentAward(itemID, playerName, false);
    if (not Award) then
        return false;
    end

    Award.claimed = true;

    return true;
end

--- Was this item just assigned to this player, claimed or not?
---
---@param itemID number
---@param playerName string
---@return boolean
function Monitor:wasAssigned(itemID, playerName)
    return self:recentAward(itemID, playerName, true) ~= nil;
end

---@param Roll table
---@return nil
function Monitor:assignmentTimedOut(Roll)
    -- Picked up right before its deadline after a reload, its players still go first
    self:assignToPlayers(Roll, true);

    if (Roll.assignee) then
        return;
    end

    local Picked = Roll.Picked;
    local Winner = Picked and Mode.Members[Picked.id];

    if (Winner and GL.InChatMessagingLockdown()) then
        self:winForPlayer(Roll, Winner, Picked.how);
        return;
    end

    -- The boss fight ended just in time
    if (Winner and self:assign(Roll, Picked.id, Picked.how, Picked.poolSize)) then
        return;
    end

    self:assign(Roll, ownIdentity(), ASSIGNED_ON_TIMEOUT);
end

--- A player's Gargul is holding a roll for our assignment
---
---@param Message CommMessage
---@return nil
function Monitor:onRollReceived(Message)
    if (not self:validMessage(Message)) then
        return;
    end

    local Entry, id = self:entryFor(Message);
    local itemID = GL:getItemIDFromLink(Message.content.itemLink);
    if (not Entry or not itemID) then
        return;
    end

    local unreported = function (Candidate) return not Candidate.Received[id] or Candidate.Received[id].assumed; end;

    -- Roll IDs should match, but fall back to the oldest copy of the item just in case
    local Roll = self.OpenRolls[tostring(Message.content.rollID)];
    if (not Roll or Roll.itemID ~= itemID or not unreported(Roll)) then
        Roll = self:findRoll(itemID, unreported);
    end

    if (not Roll) then
        return;
    end

    Roll.Received[id] = { bagSpace = Message.content.bagSpace ~= false, };
    self:assignToPlayers(Roll, false);
    self:assignmentsChanged();
end

--- Auto roll is off and the roll is almost over: if we didn't roll yet nobody will win the item.
--- Clients without our own roll messages always get this reminder.
---
---@param Roll table
---@return nil
function Monitor:remindToRoll(Roll)
    if (not self.running
        or self.OpenRolls[Roll.key] ~= Roll
        or Roll.selfRoll
        or Roll.resolved
    ) then
        return;
    end

    self:withAction(Roll, function (action)
        if (self.OpenRolls[Roll.key] ~= Roll
            or Roll.selfRoll
            or action ~= ItemActions.SELF
        ) then
            return;
        end

        GL:warning((L["Gargul Master Loot: roll on %s! Everyone else passes, so nobody wins it unless you roll"]):format(Roll.itemLink));
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master");
    end);
end

--- We passed on an item everyone else passes on too
---
---@param Roll table
---@return nil
function Monitor:ownPass(Roll)
    self:withAction(Roll, function (action)
        if (not self.running or action ~= ItemActions.SELF) then
            return;
        end

        GL:warning((L["Gargul Master Loot: you passed on %s and so does everyone else, nobody wins it"]):format(Roll.itemLink));
    end);
end

--- Should this player pass on this roll? Nobody has to on random items.
---
---@param Roll table
---@param id string
---@return boolean
function Monitor:expectsPass(Roll, id)
    if (Roll.action == ItemActions.SELF) then
        return true;
    end

    return Roll.action == ItemActions.ASSIGN and Roll.assignee ~= id;
end

---@param rollID number
---@param roll number
---@return nil
function Monitor:onConfirmLootRoll(rollID, roll)
    rollID = tonumber(rollID);
    if (not self.running or not rollID or self.AutoRolled[rollID] == nil) then
        return;
    end

    ConfirmLootRoll(rollID, roll);
    StaticPopup_Hide("CONFIRM_LOOT_ROLL");
    GL.GroupLoot:hideRollFrame(rollID);
end

--- Was this roll made by our auto roll? Used to keep others from confirming it a second time.
---
---@param rollID number
---@return boolean
function Monitor:autoRolled(rollID)
    return self.running and self.AutoRolled[tonumber(rollID) or 0] ~= nil;
end

--- Check who didn't pass once a roll is over
---
---@param Roll table
---@return nil
function Monitor:evaluate(Roll)
    if (self.OpenRolls[Roll.key] ~= Roll) then
        return;
    end

    self.OpenRolls[Roll.key] = nil;
    self.AutoRolled[Roll.rollID] = nil;
    GL:cancelTimer({ Roll.reminderTimerID, Roll.assignTimerID, Roll.playersTimerID, });

    if (Mode.Session and type(Mode.Session.Rolls) == "table") then
        Mode.Session.Rolls[Roll.key] = nil;
    end

    if (Roll.action == ItemActions.ASSIGN) then
        GL.GroupLoot:releaseRollFrame(Roll.rollID);
        self:assignmentsChanged();
    end

    if (not self.running or not Mode:isActive()) then
        return;
    end

    self:withAction(Roll, function (action)
        -- Nobody passes on a cancelled roll that was waiting for its assignment
        if (Roll.cancelled or (action ~= ItemActions.SELF and action ~= ItemActions.ASSIGN)) then
            return;
        end

        local eligible = 0;
        local Missing = {};

        for id, Entry in pairs(Mode.Members) do
            if (Roll.Eligible[id]
                and Entry.status == "accepted"
                and Entry.online
                and self:expectsPass(Roll, id)
            ) then
                eligible = eligible + 1;

                if (not Roll.Passed[id] and not Roll.Flagged[id]) then
                    Roll.Flagged[id] = true;

                    local reason = Roll.Reports[id] and L["reported a pass, but none was seen"] or L["no pass seen"];
                    if (Roll.Skipped[id]) then
                        reason = ("%s (%s)"):format(reason, (L["their Gargul skipped the pass: %s"]):format(Roll.Skipped[id]));
                    end

                    table.insert(Missing, { Entry = Entry, reason = reason, });
                end
            end
        end

        -- Most of the group missing at once points at us not reading their passes, not at all of them cheating
        if (#Missing >= UNVERIFIED_MINIMUM and #Missing * 2 > eligible) then
            local Names = {};
            for _, Violation in ipairs(Missing) do
                table.insert(Names, Violation.Entry.name or "?");
            end

            table.sort(Names);
            GL:message((L["Gargul Master Loot: no pass seen on %s from %s"]):format(Roll.itemLink, table.concat(Names, ", ")));

            self:violation(
                nil,
                "unverified",
                L["no pass seen (if they did pass, Gargul may not recognize your loot messages)"],
                Roll.itemLink,
                (L["%d players:"]):format(#Missing)
            );

            return;
        end

        for _, Violation in ipairs(Missing) do
            self:violation(Violation.Entry, "missing", Violation.reason, Roll.itemLink);
        end
    end);
end

--- Parse a loot chat message
---
---@param message string
---@return table|nil
local function parse(message)
    for _, Definition in ipairs(Patterns) do
        local Results = { deformat(message, Definition.pattern), };

        if (Results[1] ~= nil) then
            local Parsed = {
                kind = Definition.kind,
                rollType = Definition.rollType,
                isResult = Definition.isResult,
                Names = {}, -- Every text that isn't the item link, one of them is the player
            };

            for _, value in ipairs(Results) do
                if (type(value) == "string") then
                    if (not Parsed.link and GL:getItemIDFromLink(value)) then
                        Parsed.link = value;
                    elseif (not tonumber(value)) then
                        table.insert(Parsed.Names, value);
                    end
                end
            end

            if (Parsed.link) then
                return Parsed;
            end
        end
    end

    return nil;
end

---@param message string
---@return nil
function Monitor:onChatLoot(message)
    if (not self.running or not Mode:isActive() or type(message) ~= "string") then
        return;
    end

    local Parsed = parse(message);
    if (not Parsed) then
        return;
    end

    local itemID = GL:getItemIDFromLink(Parsed.link);

    -- Identical items don't roll in order once we assign them one by one, our own roll tells them apart
    local weRolled = function (Candidate) return Candidate.Persisted.rolled or Candidate.selfRoll ~= nil; end;

    if (Parsed.kind == KIND_SELF) then
        local Roll = self:findRoll(itemID, function (Candidate) return not Candidate.selfRoll; end, function (Candidate)
            return Candidate.Persisted.rolled;
        end);
        if (Roll) then
            Roll.selfRoll = Parsed.rollType;
            GL:cancelTimer(Roll.reminderTimerID);

            if (Parsed.rollType == ROLL_TYPE_PASS) then
                self:ownPass(Roll);
            end
        end

        return;
    end

    if (Parsed.kind == KIND_RESOLVED) then
        -- Everyone has rolled, no point waiting for the full roll time
        local Roll = self:findRoll(itemID, function (Candidate) return not Candidate.resolved; end, weRolled);
        if (Roll) then
            Roll.resolved = true;
            GL:cancelTimer(Roll.reminderTimerID);
            GL:after(Config.missingPassGraceSeconds, Roll.timerID, function ()
                self:evaluate(Roll);
            end);
        end

        return;
    end

    local id, Entry;
    for _, name in ipairs(Parsed.Names) do
        if (Mode.Members[identity(name)]) then
            id = identity(name);
            Entry = Mode.Members[id];
            break;
        end
    end

    -- Not someone in our group or the master looter itself
    if (not Entry) then
        return;
    end

    -- The "Need Roll - 54 for [item] by Player" result follows the selection we already handled,
    -- or the roll on an item we assigned to them
    if (Parsed.isResult and self:findRoll(itemID, function (Candidate)
        return Candidate.Flagged[id] or Candidate.assignee == id;
    end)) then
        return;
    end

    -- No open roll means we never got this roll ourselves (out of range for example),
    -- we couldn't have won it so there's nothing to protect.
    -- Of identical items, a roll belongs to the one we assigned to them and a pass to one we didn't.
    local Roll = self:findRoll(itemID, function (Candidate) return not Candidate.Seen[id]; end, function (Candidate)
        return (Candidate.assignee == id) == (Parsed.kind == KIND_ROLL);
    end);
    if (not Roll) then
        return;
    end

    Roll.Seen[id] = true;

    if (Parsed.kind == KIND_PASS) then
        Roll.Passed[id] = true;
        return;
    end

    -- They rolled something else than pass
    Roll.Flagged[id] = true;

    self:withAction(Roll, function ()
        -- Random items are free for all, and whoever we assigned an item to is supposed to roll
        if (not self:expectsPass(Roll, id)) then
            Roll.Flagged[id] = nil;
            return;
        end

        local reason = (L["rolled %s instead of passing"]):format(L[Parsed.rollType or "something"]);
        if (Roll.Skipped[id]) then
            reason = ("%s (%s)"):format(reason, (L["their Gargul skipped the pass: %s"]):format(Roll.Skipped[id]));
        end

        self:violation(Entry, "roll", reason, Parsed.link);

        -- A pass their Gargul skipped on purpose (out of range, offline) isn't worth calling out
        if (not Roll.Skipped[id]) then
            self:announceRoll(Entry, Parsed.rollType, Parsed.link);
        end
    end);
end
