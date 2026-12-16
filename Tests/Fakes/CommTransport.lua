---@type GL
local _, GL = ...;

GL.Tests = GL.Tests or {};
GL.Tests.Fakes = GL.Tests.Fakes or {};

--- Replaces Comm:transmit for accounts that can't send addon messages (trial accounts since patch 12.1.7 / Forever 1.60.1).
--- Messages to yourself and the echo of your own broadcasts are handed straight to Comm:listen, the way the server would echo them.
--- Messages for other players go to the Remote backend (whispers), or are dropped when there is none.
---@class CommTransportFake
local CommTransport = {
    installed = false,
    verbose = false,
    originalTransmit = nil,
    LocalQueue = {},
    flushScheduled = false,

    ---@type table|nil Backend with send(encoded, distribution, targets, priority, callback), see Tests/Fakes/WhisperTransport.lua
    Remote = nil,
};

GL.Tests.Fakes.CommTransport = CommTransport; ---@type CommTransportFake

local FLUSH_TIMER_ID = "Tests.Fakes.CommTransport.Flush";

---@return boolean
function CommTransport:isTrialAccount()
    return (_G.IsTrialAccount and _G.IsTrialAccount() == true)
        or (_G.IsVeteranTrialAccount and _G.IsVeteranTrialAccount() == true)
        or false;
end

---@param playerName any
---@return boolean
function CommTransport:isSelf(playerName)
    if (type(playerName) ~= "string" or playerName == "") then
        return false;
    end

    return GL:playerNamesMatch(playerName, GL.User.name)
        or GL:playerNamesMatch(GL:addRealm(playerName, nil, false), GL.User.fqn);
end

---@param message string
---@return nil
function CommTransport:trace(message)
    if (self.verbose) then
        GL:xd(("[CommTransport] %s"):format(message));
    end
end

--- Everyone but us who should receive a broadcast. Empty until a virtual group exists
---
---@return string[]
function CommTransport:broadcastTargets()
    local Group = GL.Tests.Fakes.Group;
    if (not Group or not Group.active) then
        return {};
    end

    local Targets = {};
    for _, Member in pairs(Group:members()) do
        if (not self:isSelf(Member.fqn)) then
            tinsert(Targets, Member.fqn);
        end
    end

    return Targets;
end

--- Deliver in the order things were sent, on a later frame just like a real echo
---
---@param encoded string
---@param distribution string
---@param sender string
---@return nil
function CommTransport:deliverLocally(encoded, distribution, sender)
    tinsert(self.LocalQueue, { encoded = encoded, distribution = distribution, sender = sender, });

    if (self.flushScheduled) then
        return;
    end

    self.flushScheduled = true;
    GL:after(0, FLUSH_TIMER_ID, function ()
        self:flush();
    end);
end

---@return nil
function CommTransport:flush()
    self.flushScheduled = false;

    local Queue = self.LocalQueue;
    self.LocalQueue = {};

    for _, Entry in ipairs(Queue) do
        self:trace(("deliver %s B on %s from %s"):format(strlen(Entry.encoded), Entry.distribution, Entry.sender));
        GL.Comm:listen(Entry.encoded, Entry.distribution, Entry.sender);
    end
end

---@param encoded string
---@param distribution string
---@param recipient? string
---@param priority string
---@param callback? function
---@return nil
function CommTransport:transmit(encoded, distribution, recipient, priority, callback)
    local length = strlen(encoded);
    local Targets = {};

    if (distribution == "WHISPER") then
        if (self:isSelf(recipient)) then
            self:deliverLocally(encoded, distribution, GL.User.name);
        else
            tinsert(Targets, recipient);
        end
    else
        -- The server echoes group, raid and guild addon messages back to the sender
        self:deliverLocally(encoded, distribution, GL.User.name);
        Targets = self:broadcastTargets();
    end

    if (#Targets > 0 and self.Remote) then
        self:trace(("remote %s B on %s to %s"):format(length, distribution, table.concat(Targets, ", ")));
        self.Remote:send(encoded, distribution, Targets, priority, callback);
        return;
    end

    if (#Targets > 0) then
        self:trace(("dropped %s B on %s to %s (no remote transport)"):format(length, distribution, table.concat(Targets, ", ")));
    end

    if (type(callback) == "function") then
        GL:after(0, nil, function ()
            callback(nil, length, length);
        end);
    end
end

---@return nil
function CommTransport:install()
    if (self.installed) then
        return;
    end

    self.installed = true;
    self.originalTransmit = rawget(GL.Comm, "transmit");
    GL.Comm.transmit = function (_, ...)
        return self:transmit(...);
    end;
end

---@return nil
function CommTransport:uninstall()
    if (not self.installed) then
        return;
    end

    GL.Comm.transmit = self.originalTransmit;
    self.originalTransmit = nil;
    self.LocalQueue = {};
    self.flushScheduled = false;
    GL:cancelTimer(FLUSH_TIMER_ID);
    self.installed = false;
end

---@return nil
function CommTransport:toggle()
    if (self.installed) then
        self:uninstall();
        GL:message("Comm loopback off: addon messages go over the wire again");
        return;
    end

    self:install();
    GL:message("Comm loopback on: messages to yourself never touch the wire");
end

--- Trial accounts can't send addon messages at all, so take over right away
---@return nil
function CommTransport:_init()
    if (self:isTrialAccount()) then
        self:install();
        return;
    end

    -- Account restrictions may not be known yet during ADDON_LOADED
    GL.Events:register("TestsCommTransportLoginListener", "PLAYER_LOGIN", function ()
        GL.Events:unregister("TestsCommTransportLoginListener");

        if (self:isTrialAccount()) then
            self:install();
        end
    end);
end

GL:registerForInit(CommTransport, { "Comm", "User", });

return CommTransport;
