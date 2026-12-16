--[[
    Offline tests for the trial account whisper transport, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/WhisperTransport.lua

    Loads the real LibDeflate and Tests/Fakes/WhisperTransport.lua with stubbed WoW APIs and a fake clock.
    Covers line length, chunking, out-of-order reassembly, priorities, progress callbacks, control messages,
    roll timer lateness and replacing outdated full-state messages.
    Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

--[[ CLOCK ]]

local now = 1000;
local Timers = {};

local function advance(seconds)
    local target = now + seconds;

    while (true) do
        local nextID;
        for id, Timer in pairs(Timers) do
            if (Timer.at <= target and (not nextID or Timer.at < Timers[nextID].at)) then
                nextID = id;
            end
        end

        if (not nextID) then
            break;
        end

        local Timer = Timers[nextID];
        Timers[nextID] = nil;
        now = math.max(now, Timer.at);
        Timer.func();
    end

    now = target;
end

--[[ WOW API ]]

local LibDeflate = dofile(ROOT .. "/Libs/LibDeflate/LibDeflate.lua");

_G.LibStub = { GetLibrary = function () return LibDeflate; end, };
_G.GetTime = function () return now; end;
_G.GetServerTime = function () return math.floor(now); end;
_G.geterrorhandler = function () return error; end;
_G.strlower, _G.strupper, _G.strfind, _G.strsub, _G.strlen, _G.strmatch = string.lower, string.upper, string.find, string.sub, string.len, string.match;
_G.tinsert, _G.tremove = table.insert, table.remove;
_G.floor, _G.max = math.floor, math.max;

local Whispers = {};
_G.SendChatMessage = function (message, chatType, _, target)
    table.insert(Whispers, { message = message, chatType = chatType, target = target, at = now, });
end;

local anonymousTimers = 0;
local Listened = {};
local GL = {
    after = function (_, seconds, identifier, func)
        if (not identifier) then
            anonymousTimers = anonymousTimers + 1;
            identifier = "anonymous" .. anonymousTimers;
        end

        Timers[identifier] = { at = now + math.max(seconds, .01), func = func, };
    end,
    cancelTimer = function (_, identifier) Timers[identifier] = nil; end,
    xd = function () end,
    unitPlayerName = function (_, name) return name; end,
    registerForInit = function () end,
    Comm = {
        Actions = {},
    },
    Data = { Constants = { Comm = { Actions = {
        startRollOff = "rollStart",
        gmlHeartbeat = "heartbeat",
        broadcastEquippedGear = "gear",
        broadcastGDKPAuctionQueue = "queue",
        broadcastLootCouncilVotes = "votes",
    }, }, }, },
    Tests = {},
};

-- Payloads registered here decompress to that payload, everything else isn't a comm message
local PayloadsByEncoded = {};
GL.CommMessage = {
    decompress = function (_, encoded) return PayloadsByEncoded[encoded]; end,
};

local WhisperTransport = assert(loadfile(ROOT .. "/Tests/Fakes/WhisperTransport.lua"))("Gargul", GL);

GL.Comm.listen = function (_, payload, distribution, sender)
    table.insert(Listened, { payload = payload, distribution = distribution, sender = sender, lateBy = WhisperTransport.lateBy, });
end;

--[[ HELPERS ]]

local failures, passes = 0, 0;

local function check(condition, message)
    if (condition) then
        passes = passes + 1;
        return;
    end

    failures = failures + 1;
    print("FAIL: " .. message);
end

local function reset()
    Whispers, Listened, Timers = {}, {}, {};
    WhisperTransport:clearQueues();
    WhisperTransport.Inbox = {};
    WhisperTransport.lastSentAt = 0;
    WhisperTransport.ControlHandlers = {};
end

local function addonPayload(size)
    local Parts = {};
    math.randomseed(size);
    for i = 1, size do
        Parts[i] = string.char(math.random(0, 255));
    end

    return LibDeflate:EncodeForWoWAddonChannel(table.concat(Parts));
end

local function deliver(Lines, sender)
    for _, Whisper in ipairs(Lines) do
        if (WhisperTransport:isTransportLine(Whisper.message)) then
            WhisperTransport:receiveLine(sender, Whisper.message);
        end
    end
end

local function whispersTo(target)
    local Lines = {};
    for _, Whisper in ipairs(Whispers) do
        if (Whisper.target == target) then
            table.insert(Lines, Whisper);
        end
    end

    return Lines;
end

--[[ TESTS ]]

-- A large broadcast reaches every target, arrives intact even out of order, and keeps its distribution
do
    reset();
    local encoded = addonPayload(1500);
    local Progress = {};

    WhisperTransport:send(encoded, "RAID", { "Alpha-Realm", "Bravo-Realm", }, "BULK", function (_, sent, total)
        table.insert(Progress, { sent = sent, total = total, });
    end);
    advance(120);

    local ToAlpha = whispersTo("Alpha-Realm");
    check(#ToAlpha > 1, "large payload is split over several lines");
    check(#ToAlpha == #whispersTo("Bravo-Realm"), "every target gets the same number of lines");

    for _, Whisper in ipairs(Whispers) do
        check(#Whisper.message <= 255, ("line is at most 255 characters (%d)"):format(#Whisper.message));
        check(Whisper.chatType == "WHISPER", "lines go out as whispers");
        check(not Whisper.message:find("|", 1, true), "lines contain no escape characters");
    end

    for index = 2, #Whispers do
        check(Whispers[index].at - Whispers[index - 1].at >= WhisperTransport.interval - .001, "lines are spaced at least one interval apart");
    end

    local Reversed = {};
    for index = #ToAlpha, 1, -1 do
        table.insert(Reversed, ToAlpha[index]);
    end

    deliver(Reversed, "Tester-Realm");
    check(#Listened == 1, "reassembled into exactly one comm message");
    check(Listened[1] and Listened[1].payload == encoded, "payload survives the round trip byte for byte");
    check(Listened[1] and Listened[1].distribution == "RAID", "distribution survives the round trip");
    check(Listened[1] and Listened[1].sender == "Tester-Realm", "sender is the whisper sender");

    local Final = Progress[#Progress];
    check(#Progress == #Whispers, "progress is reported once per line");
    check(Final and Final.sent == Final.total and Final.total == #encoded, "the last progress report says everything was sent");
end

-- A missing line means no delivery, and the partial message is dropped after the timeout
do
    reset();
    WhisperTransport:send(addonPayload(800), "PARTY", { "Alpha-Realm", }, "BULK");
    advance(60);

    local Lines = whispersTo("Alpha-Realm");
    table.remove(Lines, 2);
    deliver(Lines, "Tester-Realm");
    check(#Listened == 0, "an incomplete message is not delivered");

    local inboxSize = 0;
    for _ in pairs(WhisperTransport.Inbox) do
        inboxSize = inboxSize + 1;
    end
    check(inboxSize == 1, "the incomplete message waits in the inbox");

    advance(61);
    check(next(WhisperTransport.Inbox) == nil, "the incomplete message is dropped after the timeout");
end

-- Control messages jump the queue and keep spaces in their data (Forever names)
do
    reset();
    local Received = {};
    WhisperTransport.ControlHandlers.ROS = function (sender, data)
        table.insert(Received, { sender = sender, data = data, });
    end;

    WhisperTransport:send(addonPayload(1200), "RAID", { "Alpha-Realm", }, "BULK");
    advance(1.5);
    local roster = "0;Gargul Tester;Gargul Tester,PRIEST,2;Gargul Testertwo,MAGE,0";
    WhisperTransport:sendControl("ROS", roster, { "Alpha-Realm", });
    advance(1.5);

    local ControlLine = Whispers[#Whispers];
    check(ControlLine and ControlLine.message:find("^GLT1 C "), "the control message goes out before the rest of the bulk message");

    deliver({ ControlLine, }, "Gargul-Tester");
    check(#Received == 1 and Received[1].data == roster, "control data survives with its spaces");
    check(Received[1] and Received[1].sender == "Gargul-Tester", "control handlers get the sender");
end

-- Time spent in the queue is known while the message is handled, and comes off a roll's duration
do
    reset();
    WhisperTransport:send(addonPayload(30), "RAID", { "Alpha-Realm", }, "BULK");
    advance(7);
    deliver(whispersTo("Alpha-Realm"), "Tester-Realm");
    check(Listened[1] and Listened[1].lateBy == 7, ("lateBy is the time between queueing and arrival (%s)"):format(tostring(Listened[1] and Listened[1].lateBy)));
    check(WhisperTransport.lateBy == nil, "lateBy is cleared once the message is handled");

    local Handled = {};
    GL.Comm.Actions = {
        rollStart = function (Message) table.insert(Handled, Message.content.time); end,
    };
    WhisperTransport:compensateLateness();

    WhisperTransport.lateBy = 4;
    GL.Comm.Actions.rollStart({ content = { time = 30, }, });
    WhisperTransport.lateBy = 40;
    GL.Comm.Actions.rollStart({ content = { time = 30, }, });
    WhisperTransport.lateBy = nil;
    GL.Comm.Actions.rollStart({ content = { time = 30, }, });

    check(Handled[1] == 26, "a roll that arrives 4 seconds late gets 4 seconds less");
    check(Handled[2] == 1, "a roll never drops below one second");
    check(Handled[3] == 30, "messages that didn't come over whispers are left alone");
end

-- A newer full-state message replaces a queued older one, unless the older one is already on its way
do
    reset();
    WhisperTransport.Stats.messagesSuperseded = 0;

    local blocker = addonPayload(1000);
    local heartbeatOne, heartbeatTwo, heartbeatThree = addonPayload(20), addonPayload(21), addonPayload(22);
    local votesSessionOne, votesSessionTwo = addonPayload(23), addonPayload(24);
    PayloadsByEncoded[heartbeatOne] = { action = "heartbeat", };
    PayloadsByEncoded[heartbeatTwo] = { action = "heartbeat", };
    PayloadsByEncoded[heartbeatThree] = { action = "heartbeat", };
    PayloadsByEncoded[votesSessionOne] = { action = "votes", content = { i = 1, }, };
    PayloadsByEncoded[votesSessionTwo] = { action = "votes", content = { i = 2, }, };

    local droppedProgress;
    WhisperTransport:send(blocker, "RAID", { "Alpha-Realm", }, "NORMAL");
    WhisperTransport:send(heartbeatOne, "RAID", { "Alpha-Realm", "Bravo-Realm", }, "NORMAL", function (_, sent, total)
        droppedProgress = { sent = sent, total = total, };
    end);
    WhisperTransport:send(votesSessionOne, "RAID", { "Alpha-Realm", }, "NORMAL");
    WhisperTransport:send(votesSessionTwo, "RAID", { "Alpha-Realm", }, "NORMAL");
    WhisperTransport:send(heartbeatTwo, "RAID", { "Alpha-Realm", "Bravo-Realm", }, "NORMAL");
    advance(120);
    deliver(whispersTo("Alpha-Realm"), "Tester-Realm");

    local Payloads = {};
    for _, Message in ipairs(Listened) do
        Payloads[Message.payload] = true;
    end

    check(not Payloads[heartbeatOne], "the queued older heartbeat is dropped");
    check(Payloads[heartbeatTwo], "the newer heartbeat arrives");
    check(Payloads[votesSessionOne] and Payloads[votesSessionTwo], "votes of different sessions don't replace each other");
    check(Payloads[blocker], "other messages are left alone");
    check(WhisperTransport.Stats.messagesSuperseded == 2, ("one drop per target (%d)"):format(WhisperTransport.Stats.messagesSuperseded));
    check(droppedProgress and droppedProgress.sent == droppedProgress.total, "a dropped message still reports it finished");

    -- A long heartbeat that already started going out is finished
    reset();
    local longHeartbeat = addonPayload(800);
    PayloadsByEncoded[longHeartbeat] = { action = "heartbeat", };
    WhisperTransport:send(longHeartbeat, "RAID", { "Alpha-Realm", }, "NORMAL");
    advance(1.5);
    WhisperTransport:send(heartbeatThree, "RAID", { "Alpha-Realm", }, "NORMAL");
    advance(120);
    deliver(whispersTo("Alpha-Realm"), "Tester-Realm");

    check(#Listened == 2, ("a message that started going out is not cut off (%d delivered)"):format(#Listened));
end

-- Other whispers are left alone
do
    reset();
    check(not WhisperTransport:isTransportLine("GLT10 is not ours"), "lines need the marker followed by a space");
    check(not WhisperTransport:isTransportLine("hello"), "regular whispers are not transport lines");
    check(not WhisperTransport:isTransportLine(nil), "nil is not a transport line");
    WhisperTransport:receiveLine("Tester-Realm", "GLT1 D x y z broken");
    check(#Listened == 0, "malformed lines are ignored");
end

print(("%d passed, %d failed"):format(passes, failures));
os.exit(failures == 0 and 0 or 1);
