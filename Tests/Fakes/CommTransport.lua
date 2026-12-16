---@type GL
local _, GL = ...;

GL.Tests = GL.Tests or {};
GL.Tests.Fakes = GL.Tests.Fakes or {};

--- Replaces Comm:transmit while in a virtual group (or when toggled with "Comm loopback" in /gl t).
--- Messages to yourself and the echo of your own broadcasts go to Comm:deliverToSelf, the way the server would echo them.
--- Messages for other players go to the Remote backend (whispers), or are dropped when there is none.
--- Solo trial accounts don't need this: Comm:transmit delivers their messages to themselves.
---@class CommTransportFake
local CommTransport = {
    installed = false,
    verbose = false,
    originalTransmit = nil,

    ---@type table|nil Backend with send(encoded, distribution, targets, priority, callback), see Tests/Fakes/WhisperTransport.lua
    Remote = nil,
};

GL.Tests.Fakes.CommTransport = CommTransport; ---@type CommTransportFake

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
        if (not GL.Comm:isSelf(Member.fqn)) then
            tinsert(Targets, Member.fqn);
        end
    end

    return Targets;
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
        if (GL.Comm:isSelf(recipient)) then
            self:trace(("deliver %s B on %s to ourselves"):format(length, distribution));
            GL.Comm:deliverToSelf(encoded, distribution, callback);
            return;
        end

        tinsert(Targets, recipient);
    else
        -- The server echoes group, raid and guild addon messages back to the sender
        GL.Comm:deliverToSelf(encoded, distribution);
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

return CommTransport;
