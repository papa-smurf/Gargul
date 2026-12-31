local L = Gargul_L;

--[[
    The player's side of Gargul Master Loot (everyone except the master looter).

    Rolls on every covered item the way the master looter wants (Greed, pass, or wait for an assignment),
    reports passes to the master looter, sends heartbeats and tells the master looter immediately
    when something about our own state changes.

    There is deliberately no setting or UI to turn this off while a session is active:
    the only legitimate way out is leaving the group (or the master looter ending the session).
]]
---@type GL
local _, GL = ...;

GL.GargulMasterLoot = GL.GargulMasterLoot or {};

local CommActions = GL.Data.Constants.Comm.Actions;
local Config = GL.Data.Constants.GargulMasterLoot;

---@type GargulMasterLootMode
local Mode = GL.GargulMasterLoot.Mode;

--[[ CONSTANTS ]]
local HEARTBEAT_TIMER_ID = "GML.Client.Heartbeat";
local START_LOOT_ROLL_LISTENER_ID = "GMLClientStartLootRollListener";
local CONFIRM_LOOT_ROLL_LISTENER_ID = "GMLClientConfirmLootRollListener";
local CANCEL_LOOT_ROLL_LISTENER_ID = "GMLClientCancelLootRollListener";
local LOGOUT_LISTENER_ID = "GMLClientLogoutListener";
local ENTERING_WORLD_LISTENER_ID = "GMLClientEnteringWorldListener";

local ItemActions = Config.ItemActions;

-- Captured while the add-on loads so we can notice it being replaced later
local OriginalRollOnLoot = _G.RollOnLoot;

---@class GargulMasterLootClient
---@field armed boolean
---@field lastSentAt number
---@field reportedTamper string|nil
---@field Held table key => roll that waits for the master looter to assign it
---@field AutoRolled table rollID => the roll type we picked for it
local Client = {
    armed = false,
    lastSentAt = 0,
    reportedTamper = nil,
    Held = {},
    AutoRolled = {},
};

GL.GargulMasterLoot.Client = Client; ---@type GargulMasterLootClient

---@return nil
function Client:start()
    if (self.armed) then
        return;
    end

    self.armed = true;
    self.reportedTamper = nil;
    self.Held = {};
    self.AutoRolled = {};

    GL.Events:register(START_LOOT_ROLL_LISTENER_ID, "START_LOOT_ROLL", function (_, rollID, rollTime)
        self:onStartLootRoll(rollID, rollTime);
    end);

    -- BoP items need a confirmation, but only for the rolls we made ourselves
    GL.Events:register(CONFIRM_LOOT_ROLL_LISTENER_ID, "CONFIRM_LOOT_ROLL", function (_, rollID, roll)
        rollID = tonumber(rollID);
        if (not rollID or self.AutoRolled[rollID] == nil) then
            return;
        end

        ConfirmLootRoll(rollID, roll);
        StaticPopup_Hide("CONFIRM_LOOT_ROLL");
        GL.GroupLoot:hideRollFrame(rollID);
    end);

    -- The roll ended early (everyone rolled, the item was looted), nothing left to wait for
    GL.Events:register(CANCEL_LOOT_ROLL_LISTENER_ID, "CANCEL_LOOT_ROLL", function (_, rollID)
        local Held = self:heldRoll(rollID);
        if (Held) then
            self:release(Held);
        end

        self.AutoRolled[tonumber(rollID) or 0] = nil;
    end);

    -- Best effort: tell the master looter we're going away. A reload shows up as "loaded" soon after.
    GL.Events:register(LOGOUT_LISTENER_ID, "PLAYER_LOGOUT", function ()
        self:send(CommActions.gmlStateChange, { event = "loggingOut", });
    end);

    GL.Events:register(ENTERING_WORLD_LISTENER_ID, "PLAYER_ENTERING_WORLD", function ()
        GL:after(3, "GML.Client.Loaded", function ()
            -- The fingerprint lets the master looter resend anything we missed during the loading screen
            self:send(CommActions.gmlStateChange, { event = "loaded", actionsFingerprint = Mode:actionsFingerprint(), });
        end);
    end);

    GL:interval(Config.heartbeatInterval, HEARTBEAT_TIMER_ID, function () self:heartbeat(); end);
end

---@return nil
function Client:stop()
    if (not self.armed) then
        return;
    end

    self.armed = false;

    GL.Events:unregister({
        START_LOOT_ROLL_LISTENER_ID,
        CONFIRM_LOOT_ROLL_LISTENER_ID,
        CANCEL_LOOT_ROLL_LISTENER_ID,
        LOGOUT_LISTENER_ID,
        ENTERING_WORLD_LISTENER_ID,
    });

    GL:cancelTimer(HEARTBEAT_TIMER_ID);

    -- Give back the rolls we were holding, the player decides on them again
    for _, Held in pairs(self.Held) do
        self:release(Held);

        if (not GL.GroupLoot:showRollFrame(Held.rollID)) then
            GL:warning((L["Gargul Master Loot ended before %s was assigned, roll on it yourself if you still can"]):format(Held.itemLink));
        end
    end

    self.Held = {};
    self.AutoRolled = {};
end

--- Was this roll made by us? Used to keep others from confirming it a second time.
---
---@param rollID number
---@return boolean
function Client:autoRolled(rollID)
    return self.armed and self.AutoRolled[tonumber(rollID) or 0] ~= nil;
end

--- Send something to the master looter
---
---@param action number
---@param content table
---@return boolean
function Client:send(action, content)
    local Session = Mode.Session;
    if (not Session or Mode:isMasterLooter()) then
        return false;
    end

    content.sessionID = Session.sessionID;

    GL.CommMessage.new({
        action = action,
        channel = "WHISPER",
        recipient = Session.masterLooterFqn or Session.masterLooter,
        content = content,
    }):send();

    self.lastSentAt = GetTime();

    return true;
end

--- Check that nothing got in the way of passing. This can't stop a determined
--- user but it does catch the accidental and the lazy ways out.
---
---@return boolean, string|nil
function Client:integrity()
    if (not Mode:isActive() or not Mode.Session) then
        return false, L["Gargul Master Loot session is missing"];
    end

    -- hooksecurefunc swaps the function too, but it stays secure and still rolls
    if (OriginalRollOnLoot and RollOnLoot ~= OriginalRollOnLoot and not issecurevariable("RollOnLoot")) then
        return false, L["RollOnLoot was replaced"];
    end

    local Listeners = GL.Events.Registry.EventListeners["START_LOOT_ROLL"];
    if (type(Listeners) ~= "table" or not Listeners[START_LOOT_ROLL_LISTENER_ID]) then
        return false, L["The auto-pass listener was removed"];
    end

    if (not GL.Timers[HEARTBEAT_TIMER_ID]) then
        return false, L["The heartbeat was stopped"];
    end

    -- Group data isn't reliable yet right after logging in
    if (not Mode.resumePending and not Mode:masterLooterMember()) then
        return false, L["The master looter is not in the group"];
    end

    return true;
end

--- When the master looter can't roll (offline or too far away) and everyone passes,
--- the item ends up on the corpse for whoever loots it first. Don't pass in that case.
---
---@return boolean, string|nil
function Client:masterLooterCanRoll()
    local MasterLooter = Mode:masterLooterMember();
    if (not MasterLooter) then
        return false, L["the master looter is not in the group"];
    end

    if (MasterLooter.online == false) then
        return false, L["the master looter is offline"];
    end

    local unit = GL:storedPlayerName(GL:iEquals(MasterLooter.realm, GL.User.realm) and MasterLooter.name or MasterLooter.fqn);
    if (not UnitIsVisible(unit)) then
        return false, L["the master looter is out of range"];
    end

    return true;
end

--- Make the master looter aware of a problem with our auto-passing (once per kind of problem)
---
---@param reason string
---@return nil
function Client:reportTamper(reason)
    if (self.reportedTamper == reason) then
        return;
    end

    self.reportedTamper = reason;
    self:send(CommActions.gmlStateChange, { event = "tamper", reason = reason, });
end

--- Tell the master looter we're still here (skipped when we recently sent something else)
---
---@return nil
function Client:heartbeat()
    if (not self.armed) then
        return;
    end

    local ok, reason = self:integrity();
    if (not ok) then
        self:reportTamper(reason);
    else
        self.reportedTamper = nil;
    end

    if (GetTime() - self.lastSentAt < Config.heartbeatInterval - 1) then
        return;
    end

    self:send(CommActions.gmlHeartbeat, { ok = ok, reason = reason, actionsFingerprint = Mode:actionsFingerprint(), });
end

--- Roll on everything Gargul Master Loot covers, the way the master looter wants
---
---@param rollID number
---@param rollTime? number
---@return nil
function Client:onStartLootRoll(rollID, rollTime)
    if (not self.armed or not rollID or not Mode:isActive() or Mode:isMasterLooter()) then
        return;
    end

    local ok, reason = self:integrity();
    if (not ok) then
        self:reportTamper(reason);
    end

    local itemLink = GetLootRollItemLink(rollID);
    local itemID = itemLink and GL:getItemIDFromLink(itemLink);
    if (not itemID) then
        return;
    end

    local seconds = Mode.rollSeconds(rollTime);
    local startedAt = GetTime();

    GL:onItemLoadDo(itemLink, function (Details)
        if (not self.armed) then
            return;
        end

        local action = Mode:itemAction(Details, itemID);
        if (not action) then
            return;
        end

        -- Nobody depends on the master looter here, so neither do we
        if (action == ItemActions.RANDOM) then
            self:rollRandom(rollID);
            return;
        end

        local canRoll, skipReason = self:masterLooterCanRoll();
        if (not canRoll) then
            GL:warning((L["Gargul Master Loot did not pass on %s: %s. Roll as you normally would."]):format(itemLink, skipReason));

            self:send(CommActions.gmlStateChange, {
                event = "skipped",
                itemLink = itemLink,
                reason = skipReason,
            });

            return;
        end

        if (action == ItemActions.ASSIGN) then
            self:hold(rollID, itemLink, itemID, startedAt + Mode.holdSeconds(seconds) - GetTime());
            return;
        end

        self:pass(rollID, itemLink);
    end);
end

--- Pass, and tell the master looter
---
---@param rollID number
---@param itemLink string
---@return nil
function Client:pass(rollID, itemLink)
    -- Replacing RollOnLoot is caught by integrity() and reported to the master looter
    RollOnLoot(rollID, GL.Data.Constants.GroupLootActions.PASS);
    GL.GroupLoot:hideRollFrame(rollID);

    self:send(CommActions.gmlPassReport, {
        rollID = rollID,
        itemLink = itemLink,
    });

    self:countPass(itemLink);
end

--- Greed (or Transmog) when there's room in our bags, pass otherwise
---
---@param rollID number
---@return nil
function Client:rollRandom(rollID)
    local rollType = GL.GargulMasterLoot.Monitor:freeBagSlots() > 0 and Mode.bestRoll(rollID, false) or nil;
    rollType = rollType or GL.Data.Constants.GroupLootActions.PASS;

    self.AutoRolled[rollID] = rollType;
    RollOnLoot(rollID, rollType);
    GL.GroupLoot:hideRollFrame(rollID);
end

--- Wait for the master looter to tell who gets this item, nobody sees roll buttons meanwhile
---
---@param rollID number
---@param itemLink string
---@param itemID number
---@param timeout number Seconds before we give up and pass
---@return nil
function Client:hold(rollID, itemLink, itemID, timeout)
    local key = tostring(rollID);
    local Held = {
        key = key,
        rollID = rollID,
        itemLink = itemLink,
        itemID = itemID,
        heldAt = GetTime(),
        timerID = "GML.Client.Hold." .. key,
    };

    self.Held[key] = Held;
    GL.GroupLoot:holdRollFrame(rollID);

    GL:after(math.max(timeout, .1), Held.timerID, function ()
        if (self.Held[key] == Held) then
            self:resolve(Held, false);
        end
    end);

    self:send(CommActions.gmlRollReceived, {
        rollID = rollID,
        itemLink = itemLink,
        bagSpace = GL.GargulMasterLoot.Monitor:freeBagSlots() > 0,
    });
end

--- The held roll of this rollID
---
---@param rollID any
---@return table|nil
function Client:heldRoll(rollID)
    return self.Held[tostring(tonumber(rollID) or "")];
end

--- Stop holding a roll without rolling on it
---
---@param Held table
---@return nil
function Client:release(Held)
    GL:cancelTimer(Held.timerID);
    GL.GroupLoot:releaseRollFrame(Held.rollID);

    if (self.Held[Held.key] == Held) then
        self.Held[Held.key] = nil;
    end
end

--- Need when the item was assigned to us, pass otherwise
---
---@param Held table
---@param won boolean
---@return nil
function Client:resolve(Held, won)
    self:release(Held);

    if (not won) then
        self:pass(Held.rollID, Held.itemLink);
        return;
    end

    local rollType = Mode.bestRoll(Held.rollID, true);
    if (not rollType) then
        GL:warning((L["%s was assigned to you, but you can't roll on it"]):format(Held.itemLink));
        return;
    end

    self.AutoRolled[Held.rollID] = rollType;
    RollOnLoot(Held.rollID, rollType);
    GL.GroupLoot:hideRollFrame(Held.rollID);
    GL:success((L["Gargul Master Loot: %s was assigned to you"]):format(Held.itemLink));
end

--- The master looter assigned an item
---
---@param Message CommMessage
---@return nil
function Client:onAssign(Message)
    local content = Message.content;

    if (not self.armed
        or Message.Sender.isSelf
        or type(content) ~= "table"
        or not Mode.Session
        or content.sessionID ~= Mode.Session.sessionID
        or type(content.winner) ~= "string"
        or not Mode:senderIsMasterLooter(Message)
    ) then
        return;
    end

    local itemID = GL:getItemIDFromLink(content.itemLink);
    GL.GargulMasterLoot.Monitor:rememberAward(itemID, content.winner);

    local Held = self:heldRoll(content.rollID);

    -- Roll IDs should match, but fall back to the oldest held copy of the item just in case
    if (not Held or Held.itemID ~= itemID) then
        Held = nil;

        for _, Candidate in pairs(self.Held) do
            if (Candidate.itemID == itemID and (not Held or Candidate.heldAt < Held.heldAt)) then
                Held = Candidate;
            end
        end
    end

    if (not Held) then
        return;
    end

    self:resolve(Held, Mode.identity(content.winner) == Mode.identity(GL.User.name));
end

--- Keep track of how often we passed, and explain the first one since roll windows now disappear by themselves
---
---@param itemLink string
---@return nil
function Client:countPass(itemLink)
    local Session = Mode.Session;
    if (not Session) then
        return;
    end

    Session.passes = (tonumber(Session.passes) or 0) + 1;

    if (Session.passes == 1) then
        GL:message((L["Gargul Master Loot passed on %s for you, %s is the master looter. Type /gl gml status for details"]):format(
            itemLink,
            tostring(Session.masterLooter)
        ));
    end
end

--- After a reload/login: is the session we persisted still running?
---
---@return nil
function Client:requestSync()
    local Session = Mode.Session;
    if (not Session) then
        return;
    end

    local sessionID = Session.sessionID;

    GL.CommMessage.new({
        action = CommActions.gmlSyncRequest,
        channel = "WHISPER",
        recipient = Session.masterLooterFqn or Session.masterLooter,
        content = { sessionID = sessionID, },
        onResponse = function (Response)
            local content = Response.content;

            if (type(content) ~= "table"
                or content.sessionID ~= sessionID
                or not Mode.Session
                or Mode.Session.sessionID ~= sessionID
            ) then
                return;
            end

            if (content.active == false) then
                Mode:finish(L["The master looter ended Gargul Master Loot while you were away"]);
            elseif (content.active == true and content.coverage ~= Mode:coverageFingerprint()) then
                -- One of us updated Gargul in the meantime, the opt-in checks the same
                Mode:finish(("%s %s"):format(tostring(Mode.Session.masterLooter), Mode.StatusLabels.mismatch));
            elseif (content.active == true and content.actions ~= nil) then
                Mode.Session.Actions = Mode.sanitizeActions(content.actions);
                Mode.Session.ItemRules = Mode.sanitizeItemRules(content.itemRules);
                Mode:persist();
            end
        end,
    }):send();

    self.lastSentAt = GetTime();
end
