---@type GL
local _, GL = ...;

GL.Tests = GL.Tests or {};
GL.Tests.Tools = GL.Tests.Tools or {};

--- Measures how many whispers per second reach another player before the server starts dropping them.
--- Target the other tester and run it, their Gargul prints what arrived, yours prints what the server accepted.
---@class WhisperCalibrationTool
local WhisperCalibration = {
    running = false,
    runID = nil,
    target = nil,
    Sent = {},
    Accepted = {},
    SystemMessages = {},

    --- Per sender, per run: what arrived
    Received = {},
};

GL.Tests.Tools.WhisperCalibration = WhisperCalibration; ---@type WhisperCalibrationTool

local MARKER = "GLTCAL";
local LINE_LENGTH = 250;
local PAUSE_BETWEEN_PHASES = 5;
local REPORT_AFTER_SILENCE = 8;

-- The server queues whispers and delivers about 1.4/s, so arrivals lag far behind the sender
local RECEIVER_REPORT_AFTER_SILENCE = 30;
local SENDER_REPORT_TIMER_ID = "Tests.Tools.WhisperCalibration.SenderReport";

--- rate = whispers per second, 0 sends the whole phase in one go
local PHASES = {
    { rate = 0, count = 10, },
    { rate = 1, count = 10, },
    { rate = 2, count = 20, },
    { rate = 4, count = 20, },
    { rate = 8, count = 20, },
};

---@param message any
---@return boolean
local function isCalibrationLine(message)
    if (type(message) ~= "string" or (_G.issecretvalue and _G.issecretvalue(message))) then
        return false;
    end

    return strsub(message, 1, strlen(MARKER) + 1) == MARKER .. " ";
end

---@param runID string
---@param phase number
---@param seq number
---@return string
local function buildLine(runID, phase, seq)
    local Phase = PHASES[phase];
    local line = ("%s %s %s %s %s %s "):format(MARKER, runID, phase, seq, Phase.count, Phase.rate);

    return line .. strrep("x", LINE_LENGTH - strlen(line));
end

---@param Seqs table<number, boolean>
---@param count number
---@return string
local function missingRanges(Seqs, count)
    local Ranges = {};
    local rangeStart;

    for seq = 1, count + 1 do
        if (seq <= count and not Seqs[seq]) then
            rangeStart = rangeStart or seq;
        elseif (rangeStart) then
            tinsert(Ranges, rangeStart == seq - 1 and tostring(rangeStart) or ("%s-%s"):format(rangeStart, seq - 1));
            rangeStart = nil;
        end
    end

    return #Ranges > 0 and table.concat(Ranges, ",") or "none";
end

---@param rate number
---@return string
local function rateLabel(rate)
    return rate == 0 and "burst" or ("%s/s"):format(rate);
end

--[[ SENDER ]]

--- Who to whisper: the given name, your target, or whoever whispered you last
---
---@param playerName? string
---@return string|nil
function WhisperCalibration:resolveTarget(playerName)
    if (type(playerName) == "string" and playerName ~= "") then
        return playerName;
    end

    if (UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player")) then
        return GL:playerNameFromUnit("target");
    end

    local lastTell = _G.ChatEdit_GetLastTellTarget and _G.ChatEdit_GetLastTellTarget();
    if (type(lastTell) == "string" and lastTell ~= "") then
        return lastTell;
    end

    return nil;
end

---@param playerName? string Defaults to your target, then to whoever whispered you last
---@return nil
function WhisperCalibration:start(playerName)
    if (self.running) then
        GL:warning("Whisper calibration is already running");
        return;
    end

    local target = self:resolveTarget(playerName);
    if (not target) then
        GL:error("Pass the other tester's name, target them, or have them whisper you first");
        return;
    end

    self.target = GL:unitPlayerName(target);
    self.runID = tostring(GetServerTime() % 100000);
    self.running = true;
    self.Sent = {};
    self.Accepted = {};
    self.SystemMessages = {};

    GL.Events:register("TestsWhisperCalibrationInformListener", "CHAT_MSG_WHISPER_INFORM", function (_, message)
        if (not isCalibrationLine(message)) then
            return;
        end

        local runID, phase = strmatch(message, "^%S+ (%S+) (%d+)");
        if (runID == self.runID) then
            phase = tonumber(phase);
            self.Accepted[phase] = (self.Accepted[phase] or 0) + 1;
        end
    end);

    GL.Events:register("TestsWhisperCalibrationSystemListener", "CHAT_MSG_SYSTEM", function (_, message)
        if (type(message) == "string" and not (_G.issecretvalue and _G.issecretvalue(message))) then
            tinsert(self.SystemMessages, message);
        end
    end);

    local delay = 0;
    for phase, Phase in ipairs(PHASES) do
        for seq = 1, Phase.count do
            if (Phase.rate > 0) then
                delay = delay + 1 / Phase.rate;
            end

            GL:after(delay, ("Tests.Tools.WhisperCalibration.%s.%s"):format(phase, seq), function ()
                if (not self.running) then
                    return;
                end

                self.Sent[phase] = (self.Sent[phase] or 0) + 1;
                local ok, err = pcall(SendChatMessage, buildLine(self.runID, phase, seq), "WHISPER", nil, self.target);
                if (not ok) then
                    tinsert(self.SystemMessages, ("SendChatMessage error: %s"):format(tostring(err)));
                end
            end);
        end

        delay = delay + PAUSE_BETWEEN_PHASES;
    end

    GL:message(("Whisper calibration started, sending to %s for about %s seconds"):format(self.target, ceil(delay)));
    GL:after(delay + REPORT_AFTER_SILENCE, SENDER_REPORT_TIMER_ID, function ()
        self:report();
        self:stop();
    end);
end

---@return nil
function WhisperCalibration:report()
    local Lines = { ("Whisper calibration %s to %s (sender side)"):format(self.runID, tostring(self.target)), };

    for phase, Phase in ipairs(PHASES) do
        tinsert(Lines, ("  %s: sent %s/%s, echoed by server %s (unreliable, compare with the receiver)"):format(
            rateLabel(Phase.rate),
            self.Sent[phase] or 0,
            Phase.count,
            self.Accepted[phase] or 0
        ));
    end

    if (#self.SystemMessages > 0) then
        tinsert(Lines, "  System messages during the run:");
        for _, message in ipairs(self.SystemMessages) do
            tinsert(Lines, "    " .. message);
        end
    end

    GL:xd(table.concat(Lines, "\n"));
end

---@return nil
function WhisperCalibration:stop()
    if (not self.running) then
        return;
    end

    self.running = false;
    GL.Events:unregister("TestsWhisperCalibrationInformListener");
    GL.Events:unregister("TestsWhisperCalibrationSystemListener");
    GL:cancelTimer(SENDER_REPORT_TIMER_ID);

    for phase, Phase in ipairs(PHASES) do
        for seq = 1, Phase.count do
            GL:cancelTimer(("Tests.Tools.WhisperCalibration.%s.%s"):format(phase, seq));
        end
    end
end

--[[ RECEIVER ]]

---@param sender string
---@param message string
---@return nil
function WhisperCalibration:receive(sender, message)
    local runID, phase, seq, count, rate = strmatch(message, "^%S+ (%S+) (%d+) (%d+) (%d+) (%d+)");
    if (not runID) then
        return;
    end

    phase, seq, count, rate = tonumber(phase), tonumber(seq), tonumber(count), tonumber(rate);

    local key = ("%s:%s"):format(sender, runID);
    self.Received[key] = self.Received[key] or { sender = sender, runID = runID, Phases = {}, };
    local Run = self.Received[key];

    Run.Phases[phase] = Run.Phases[phase] or { count = count, rate = rate, Seqs = {}, received = 0, };
    local Phase = Run.Phases[phase];

    if (not Phase.Seqs[seq]) then
        Phase.Seqs[seq] = true;
        Phase.received = Phase.received + 1;
    end

    local now = GetTime();
    Phase.firstAt = Phase.firstAt or now;
    Phase.lastAt = now;

    GL:after(RECEIVER_REPORT_AFTER_SILENCE, ("Tests.Tools.WhisperCalibration.Receive.%s"):format(key), function ()
        self:reportReceived(key);
    end);
end

---@param key string
---@return nil
function WhisperCalibration:reportReceived(key)
    local Run = self.Received[key];
    if (not Run) then
        return;
    end

    self.Received[key] = nil;

    local Lines = { ("Whisper calibration %s from %s (receiver side)"):format(Run.runID, Run.sender), };
    local phaseCount = 0;
    for phase in pairs(Run.Phases) do
        phaseCount = max(phaseCount, phase);
    end

    for phase = 1, phaseCount do
        local Phase = Run.Phases[phase];
        if (Phase) then
            local span = (Phase.lastAt or 0) - (Phase.firstAt or 0);
            tinsert(Lines, ("  %s: received %s/%s in %.1fs, missing: %s"):format(
                rateLabel(Phase.rate),
                Phase.received,
                Phase.count,
                span,
                missingRanges(Phase.Seqs, Phase.count)
            ));
        else
            tinsert(Lines, ("  phase %s: nothing arrived"):format(phase));
        end
    end

    GL:xd(table.concat(Lines, "\n"));
end

--[[ SETUP ]]

---@param event string
---@param filter function
---@return nil
local function addChatFilter(event, filter)
    local add = (_G.ChatFrameUtil and _G.ChatFrameUtil.AddMessageEventFilter) or _G.ChatFrame_AddMessageEventFilter;
    if (type(add) == "function") then
        add(event, filter);
    end
end

---@return nil
function WhisperCalibration:_init()
    GL.Events:register("TestsWhisperCalibrationReceiveListener", "CHAT_MSG_WHISPER", function (_, message, sender)
        if (isCalibrationLine(message)) then
            self:receive(sender, message);
        end
    end);

    local hide = function (_, _, message)
        return isCalibrationLine(message);
    end;

    addChatFilter("CHAT_MSG_WHISPER", hide);
    addChatFilter("CHAT_MSG_WHISPER_INFORM", hide);
end

GL:registerForInit(WhisperCalibration);

return WhisperCalibration;
