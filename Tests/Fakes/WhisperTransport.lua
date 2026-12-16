---@type GL
local _, GL = ...;

GL.Tests = GL.Tests or {};
GL.Tests.Fakes = GL.Tests.Fakes or {};

--- Comm and virtual group control messages over hidden whispers, for trial accounts.
--- Line format: GLT1 <kind> <msgID> <part> <parts> <chunk>.
--- Kind D = "<distribution code><server time queued> <chat-safe payload>", C = "<TYPE> <data>".
--- The server delivers about 1.4 whispers per second and bursts lose lines, so one line per interval.
---@class WhisperTransportFake
local WhisperTransport = {
    interval = 1,
    nextMessageID = 0,
    lastSentAt = 0,
    pumpScheduled = false,
    Queues = { ALERT = {}, NORMAL = {}, BULK = {}, },
    Inbox = {},

    ---@type number|nil Seconds between queueing and arrival of the comm message being handled, only set during Comm:listen
    lateBy = nil,

    ---@type table<string, function> Control message handlers by type: function (sender, data)
    ControlHandlers = {},

    Stats = { linesSent = 0, linesReceived = 0, messagesReceived = 0, messagesSuperseded = 0, lastLateBy = 0, },
};

GL.Tests.Fakes.WhisperTransport = WhisperTransport; ---@type WhisperTransportFake

local LibDeflate = LibStub:GetLibrary("LibDeflate");

local MARKER = "GLT1";
local MAX_LINE_LENGTH = 255;
local INBOX_TIMEOUT = 60;
local PUMP_TIMER_ID = "Tests.Fakes.WhisperTransport.Pump";
local PRIORITIES = { "ALERT", "NORMAL", "BULK", };

local DISTRIBUTION_CODES = { PARTY = "P", RAID = "R", WHISPER = "W", GUILD = "G", INSTANCE_CHAT = "I", };
local DISTRIBUTION_BY_CODE = {};
for distribution, code in pairs(DISTRIBUTION_CODES) do
    DISTRIBUTION_BY_CODE[code] = distribution;
end

---@param message any
---@return boolean
function WhisperTransport:isTransportLine(message)
    if (type(message) ~= "string" or (_G.issecretvalue and _G.issecretvalue(message))) then
        return false;
    end

    return strsub(message, 1, strlen(MARKER) + 1) == MARKER .. " ";
end

---@return number
function WhisperTransport:queuedLines()
    local count = 0;
    for _, priority in ipairs(PRIORITIES) do
        count = count + #self.Queues[priority];
    end

    return count;
end

--[[ SENDING ]]

--- Comm messages that hold their sender's complete current state: a newer one makes a queued older one pointless
---
---@param encoded string
---@return string|nil
function WhisperTransport:supersedeKey(encoded)
    local Payload = GL.CommMessage:decompress(encoded);
    if (type(Payload) ~= "table" or not Payload.action) then
        return nil;
    end

    local Actions = GL.Data.Constants.Comm.Actions;
    local action = Payload.action;

    if (action == Actions.broadcastLootCouncilVotes) then
        return ("%s:%s"):format(action, tostring(type(Payload.content) == "table" and Payload.content.i));
    end

    if (action == Actions.gmlHeartbeat
        or action == Actions.broadcastEquippedGear
        or action == Actions.broadcastGDKPAuctionQueue
    ) then
        return tostring(action);
    end
end

--- Drop queued messages for target with the same supersede key, unless some of their lines went out already
---
---@param target string
---@param key string
---@return nil
function WhisperTransport:dropSuperseded(target, key)
    local Dropped = {};

    for _, priority in ipairs(PRIORITIES) do
        local Queue = self.Queues[priority];

        for index = #Queue, 1, -1 do
            local Message = Queue[index].Message;

            if (Message.key == key and Message.target == target and Message.linesSent == 0) then
                -- Reported as sent so progress callbacks still complete
                tremove(Queue, index).onSent();
                Dropped[Message] = true;
            end
        end
    end

    for _ in pairs(Dropped) do
        self.Stats.messagesSuperseded = self.Stats.messagesSuperseded + 1;
    end
end

--- Split content over as many lines as it takes and queue them for every target
---
---@param kind string "D" or "C"
---@param content string
---@param Targets string[]
---@param priority string
---@param onProgress? function (linesSent, linesTotal)
---@param supersedeKey? string Queued messages with the same key are dropped, see supersedeKey()
---@return nil
function WhisperTransport:enqueue(kind, content, Targets, priority, onProgress, supersedeKey)
    self.nextMessageID = (self.nextMessageID + 1) % 100000;
    local messageID = self.nextMessageID;

    -- Leave room for the header, its part counters can grow to three digits
    local headerLength = strlen(("%s %s %s 999 999 "):format(MARKER, kind, messageID));
    local chunkLength = MAX_LINE_LENGTH - headerLength;

    local Chunks = {};
    for position = 1, strlen(content), chunkLength do
        tinsert(Chunks, strsub(content, position, position + chunkLength - 1));
    end

    if (#Chunks == 0) then
        Chunks = { "", };
    end

    local Queue = self.Queues[priority] or self.Queues.BULK;
    local linesTotal = #Chunks * #Targets;
    local linesSent = 0;

    for _, target in ipairs(Targets) do
        if (supersedeKey) then
            self:dropSuperseded(target, supersedeKey);
        end

        local Message = { key = supersedeKey, target = target, linesSent = 0, };

        for part, chunk in ipairs(Chunks) do
            tinsert(Queue, {
                Message = Message,
                target = target,
                line = ("%s %s %s %s %s %s"):format(MARKER, kind, messageID, part, #Chunks, chunk),
                onSent = function ()
                    linesSent = linesSent + 1;
                    if (onProgress) then
                        onProgress(linesSent, linesTotal);
                    end
                end,
            });
        end
    end

    self:pump();
end

--- CommTransport's Remote backend
---
---@param encoded string Encoded for the addon channel
---@param distribution string
---@param Targets string[]
---@param priority string
---@param callback? function AceComm progress callback: (callbackArg, sent, textlen)
---@return nil
function WhisperTransport:send(encoded, distribution, Targets, priority, callback)
    local printable = LibDeflate:EncodeForPrint(LibDeflate:DecodeForWoWAddonChannel(encoded) or "");
    if (not printable) then
        return;
    end

    local textLength = strlen(encoded);
    local content = ("%s%d %s"):format(DISTRIBUTION_CODES[distribution] or "W", GetServerTime(), printable);
    local supersedeKey = self:supersedeKey(encoded);

    self:enqueue("D", content, Targets, priority, function (linesSent, linesTotal)
        if (type(callback) == "function") then
            callback(nil, floor(textLength * linesSent / linesTotal), textLength);
        end
    end, supersedeKey and ("%s:%s"):format(distribution, supersedeKey));
end

---@param controlType string
---@param data? string
---@param Targets string[]
---@return nil
function WhisperTransport:sendControl(controlType, data, Targets)
    self:enqueue("C", ("%s %s"):format(controlType, data or ""), Targets, "ALERT");
end

---@return nil
function WhisperTransport:pump()
    if (self.pumpScheduled or self:queuedLines() == 0) then
        return;
    end

    self.pumpScheduled = true;
    local wait = max(0, self.lastSentAt + self.interval - GetTime());

    GL:after(wait, PUMP_TIMER_ID, function ()
        self.pumpScheduled = false;
        self:sendNextLine();
        self:pump();
    end);
end

---@return nil
function WhisperTransport:sendNextLine()
    local Entry;
    for _, priority in ipairs(PRIORITIES) do
        Entry = tremove(self.Queues[priority], 1);
        if (Entry) then
            break;
        end
    end

    if (not Entry) then
        return;
    end

    self.lastSentAt = GetTime();
    self.Stats.linesSent = self.Stats.linesSent + 1;
    Entry.Message.linesSent = Entry.Message.linesSent + 1;

    local ok, err = pcall(SendChatMessage, Entry.line, "WHISPER", nil, GL:unitPlayerName(Entry.target));
    if (not ok) then
        GL:xd(("[WhisperTransport] SendChatMessage to %s failed: %s"):format(Entry.target, tostring(err)));
    end

    Entry.onSent();
end

--- Drop everything that hasn't gone out yet
---@return nil
function WhisperTransport:clearQueues()
    self.Queues = { ALERT = {}, NORMAL = {}, BULK = {}, };
    self.pumpScheduled = false;
    GL:cancelTimer(PUMP_TIMER_ID);
end

--[[ RECEIVING ]]

---@param sender string
---@param message string
---@return nil
function WhisperTransport:receiveLine(sender, message)
    local kind, messageID, part, parts, chunk = strmatch(message, "^%S+ (%a) (%d+) (%d+) (%d+) ?(.*)$");
    part, parts = tonumber(part), tonumber(parts);
    if (not kind or not part or not parts or part < 1 or part > parts) then
        return;
    end

    self.Stats.linesReceived = self.Stats.linesReceived + 1;

    local key = ("%s:%s:%s"):format(sender, kind, messageID);
    local Message = self.Inbox[key];
    if (not Message) then
        Message = { parts = parts, received = 0, Chunks = {}, };
        self.Inbox[key] = Message;
    end

    if (not Message.Chunks[part]) then
        Message.Chunks[part] = chunk;
        Message.received = Message.received + 1;
    end

    if (Message.received < Message.parts) then
        GL:after(INBOX_TIMEOUT, ("Tests.Fakes.WhisperTransport.Inbox.%s"):format(key), function ()
            if (self.Inbox[key]) then
                GL:xd(("[WhisperTransport] Dropped incomplete message %s (%s/%s lines)"):format(key, Message.received, Message.parts));
                self.Inbox[key] = nil;
            end
        end);

        return;
    end

    self.Inbox[key] = nil;
    GL:cancelTimer(("Tests.Fakes.WhisperTransport.Inbox.%s"):format(key));
    self.Stats.messagesReceived = self.Stats.messagesReceived + 1;

    local content = table.concat(Message.Chunks);
    if (kind == "D") then
        self:receiveComm(sender, content);
    elseif (kind == "C") then
        self:receiveControl(sender, content);
    end
end

---@param sender string
---@param content string
---@return nil
function WhisperTransport:receiveComm(sender, content)
    local code, queuedAt, printable = strmatch(content, "^(%a)(%d+) (.*)$");
    local decoded = printable and LibDeflate:DecodeForPrint(printable);
    if (not decoded) then
        GL:xd(("[WhisperTransport] Couldn't decode a comm message from %s"):format(sender));
        return;
    end

    self.lateBy = max(0, GetServerTime() - tonumber(queuedAt));
    self.Stats.lastLateBy = self.lateBy;

    local ok, err = pcall(GL.Comm.listen, GL.Comm, LibDeflate:EncodeForWoWAddonChannel(decoded), DISTRIBUTION_BY_CODE[code] or "WHISPER", sender);
    self.lateBy = nil;

    if (not ok) then
        geterrorhandler()(err);
    end
end

--- Durations in comm messages count from when they arrive, take off the time they spent in the whisper queue
---@return nil
function WhisperTransport:compensateLateness()
    local Actions = GL.Data.Constants.Comm.Actions;
    local Shorten = {
        [Actions.startRollOff] = function (Content, lateBy)
            if (type(Content.time) == "number") then
                Content.time = max(1, Content.time - lateBy);
            end
        end,
    };

    for action, shorten in pairs(Shorten) do
        local handler = GL.Comm.Actions[action];

        GL.Comm.Actions[action] = function (Message)
            if (self.lateBy and self.lateBy > 0 and type(Message.content) == "table") then
                shorten(Message.content, self.lateBy);
            end

            return handler(Message);
        end;
    end
end

---@param sender string
---@param content string
---@return nil
function WhisperTransport:receiveControl(sender, content)
    local controlType, data = strmatch(content, "^(%S+) ?(.*)$");
    local handler = controlType and self.ControlHandlers[controlType];

    if (handler) then
        handler(sender, data or "");
    end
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
function WhisperTransport:_init()
    -- A frame of our own: transport lines never reach Gargul's whisper listeners (GDKP whisper bids would read
    -- the first number in a line as a bid, SoftRes/PlusOnes/BoostedRolls would treat them as commands)
    self.Frame = CreateFrame("Frame");
    self.Frame:RegisterEvent("CHAT_MSG_WHISPER");
    self.Frame:SetScript("OnEvent", function (_, _, message, sender)
        if (self:isTransportLine(message)) then
            self:receiveLine(sender, message);
        end
    end);

    local EventsFrame = GL.Events.Frame;
    local originalOnEvent = EventsFrame:GetScript("OnEvent");
    EventsFrame:SetScript("OnEvent", function (frame, event, message, ...)
        if ((event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM") and self:isTransportLine(message)) then
            return;
        end

        return originalOnEvent(frame, event, message, ...);
    end);

    local hide = function (_, _, message)
        return self:isTransportLine(message);
    end;

    addChatFilter("CHAT_MSG_WHISPER", hide);
    addChatFilter("CHAT_MSG_WHISPER_INFORM", hide);

    self:compensateLateness();
end

GL:registerForInit(WhisperTransport);

return WhisperTransport;
