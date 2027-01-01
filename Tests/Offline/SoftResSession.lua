--[[
    Offline tests for in-game soft-reserves, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SoftResSession.lua

    Loads the real SoftRes and session files (Classes/SoftRes*.lua) once per simulated player and passes their messages
    around with a fake clock. Covers the rules, hidden sessions, imported lists, late joiners, players taking over,
    whispers, the CSV, the softres.it export and what the windows show (with fake frames). Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua"); -- First: some of its globals are replaced below

--[[ CLOCK ]]

local now = 1000000;
local Scheduled = {};

local function schedule(seconds, func)
    local Handle = { at = now + seconds, func = func, };

    function Handle:Cancel()
        self.cancelled = true;
    end

    table.insert(Scheduled, Handle);
    return Handle;
end

--- Run every timer that's due within the given number of seconds, in order
local function advance(seconds)
    local target = now + seconds;

    while (true) do
        local Next, nextIndex;
        for index, Handle in ipairs(Scheduled) do
            if (not Handle.cancelled and Handle.at <= target and (not Next or Handle.at < Next.at)) then
                Next, nextIndex = Handle, index;
            end
        end

        if (not Next) then
            break;
        end

        now = Next.at;
        table.remove(Scheduled, nextIndex);
        Next.func();
    end

    now = target;
end

--[[ WORLD ]]

-- ID = { name, item level, slot }
local ITEMS = {
    [100] = { "Sword of Testing", 80, "INVTYPE_WEAPON", },
    [101] = { "Helm of Testing", 80, "INVTYPE_HEAD", },
    [102] = { "Helm of Testing", 90, "INVTYPE_HEAD", },
    [103] = { "Ring, \"Quoted\"", 80, "INVTYPE_FINGER", },
    [104] = { "Thunderfury", 80, "INVTYPE_WEAPON", },
    [105] = { "Thunderfury, Blessed", 80, "INVTYPE_WEAPON", },
    [106] = { "Hard Reserved Axe", 80, "INVTYPE_WEAPON", },
    [107] = { "Test Helm Unused", 80, "INVTYPE_HEAD", },
};
for id = 200, 206 do
    ITEMS[id] = { "Cloak " .. id, 80, "INVTYPE_CLOAK", };
end
local UNKNOWN_ITEM = 999999;

local function itemLink(id)
    return ("|cffa335ee|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(id, ITEMS[id][1]);
end

_G.C_Timer = { NewTimer = schedule, After = function (_, func) func(); end, };
_G.C_Timer.NewTicker = function (seconds, func)
    local Ticker = {};
    local function plan()
        Ticker.Handle = schedule(seconds, function () plan(); func(); end);
    end

    function Ticker:Cancel()
        self.Handle:Cancel();
    end

    plan();
    return Ticker;
end;
_G.date = os.date;
_G.GetTime = function () return now; end;
_G.GetServerTime = function () return math.floor(now); end;
_G.strlower, _G.strupper, _G.strfind, _G.strsub, _G.strlen, _G.strmatch = string.lower, string.upper, string.find, string.sub, string.len, string.match;
_G.gsub, _G.strchar, _G.strbyte, _G.tinsert, _G.tremove, _G.strsplit = string.gsub, string.char, string.byte, table.insert, table.remove, nil;
_G.strtrim = function (value) return (tostring(value):gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.strjoin = function (delimiter, ...) return table.concat({ ... }, delimiter); end;
_G.GetRealmName = function () return "Realm"; end;
_G.UnitAffectingCombat = function () return false; end;
_G.UnitClassBase = function () return "MAGE"; end;
_G.UnitGUID = function () return nil; end;
_G.INVTYPE_HEAD, _G.INVTYPE_WEAPON, _G.INVTYPE_CLOAK, _G.INVTYPE_FINGER = "Head", "One-Hand", "Back", "Finger";
_G.Gargul_L = setmetatable({ CHAT = setmetatable({}, { __index = function (_, key) return key; end, }), }, { __index = function (_, key) return key; end, });

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

assert(loadstring(readFile("Libs/LibStub/LibStub.lua"), "@LibStub"))();
assert(loadstring(readFile("Libs/LibDeflate/LibDeflate.lua"), "@LibDeflate"))();

--[[ PLAYERS ]]

local Clients = {}; -- By full name
local Group = {}; -- Full names of everyone in the raid
local Assists = {}; -- Full names that can broadcast
local Leader; -- Full name
local Chat, Whispers, Traffic = {}, {}, {};
local isItemDataLoaded = true;
local CommActions = {
    response = 1, broadcastSoftRes = 2, requestSoftResData = 3, shareSoftResURL = 4,
    broadcastSoftResSession = 50, submitSoftReserves = 51, broadcastSoftResChanges = 52,
};

local function copy(value)
    if (type(value) ~= "table") then
        return value;
    end

    local Copy = {};
    for key, item in pairs(value) do
        Copy[copy(key)] = copy(item);
    end

    return Copy;
end

--- Like the game: players from other realms are only found with their realm
local function inGroup(name)
    for _, fqn in ipairs(Group) do
        if (fqn:lower() == name:lower() or fqn:lower() == name:lower() .. "-realm") then
            return fqn;
        end
    end

    return nil;
end

--- Give a message to whoever it's for. The sender's name is filled in here, like the server does
local function deliver(Message, senderFqn)
    local Recipients = {};
    if (Message.channel == "WHISPER") then
        Recipients = { inGroup(Message.recipient) or Message.recipient, };
    else
        Recipients = copy(Group);
    end

    table.insert(Traffic, { action = Message.action, from = senderFqn, to = Message.channel == "WHISPER" and Recipients[1] or "GROUP", content = copy(Message.content), });

    schedule(.1, function ()
        for _, fqn in ipairs(Recipients) do
            local Client = Clients[fqn];

            if (Client and not Client.isOffline) then
                Client.receive({
                    action = Message.action,
                    channel = Message.channel == "WHISPER" and "WHISPER" or "RAID",
                    content = copy(Message.content),
                    senderFqn = senderFqn,
                    Sender = { name = senderFqn:match("^[^%-]+"), fqn = senderFqn, isSelf = senderFqn == fqn, },
                    respond = function (_, content)
                        if (Message.onResponse and not Clients[senderFqn].isOffline) then
                            schedule(.1, function ()
                                Message.onResponse({ content = copy(content), senderFqn = fqn, Sender = { fqn = fqn, }, });
                            end);
                        end
                    end,
                });
            end
        end
    end);
end

local Sources = {};
local function load(path, GL)
    Sources[path] = Sources[path] or readFile(path);
    assert(loadstring(Sources[path], "@" .. path))("Gargul", GL);
end

--- Load a single method from a file whose other code needs far more of the client
local function loadFunction(path, signature, GL, prelude)
    Sources[path] = Sources[path] or readFile(path);
    local body = Sources[path]:match("\n(" .. signature:gsub("%p", "%%%0") .. "%(.-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...; " .. (prelude or "") .. body, "@" .. path))("Gargul", GL);
end

--- A player with their own copy of Gargul
local function newClient(fqn, Saved)
    local Client = { Alerts = {}, Messages = {}, Events = {}, Questions = {}, ScanQuestions = {}, Links = {}, Points = {}, imports = 0, fqn = fqn, };
    local GL;

    GL = {
        name = "Gargul",
        Profiler = { measure = function (_, _, func, ...) return func(...); end, },
        Data = {
            Constants = {
                Comm = { Actions = CommActions, },
                Classes = { mage = 1, priest = 1, warrior = 1, ["death knight"] = 1, druid = 1, },
                SoftReserveSources = { gargul = "gargul", weakaura = "weakaura", lootReserve = "lootReserve", },
            },
            ItemLinks = {},
            NormalModeHardModeLinks = {},
        },
        Events = {
            register = function (_, _, event, func) Client.Events[event] = func; end,
            unregister = function () end,
            fire = function (_, event) Client.fired = event; end,
        },
        ItemTooltip = { register = function () end, },
        Settings = { get = function (_, key, default)
            if (key == "SoftRes.fixPlayerNames") then
                return false;
            end

            return default;
        end, },
        PlusOnes = {
            getPlusOnes = function (_, name) return Client.Points[name] or 0; end,
            setPlusOnes = function (_, name, value) Client.Points[name] = value; end,
        },
        BoostedRolls = { importFromSoftres = function (_, BonusRolls) Client.imports, Client.BonusRolls = Client.imports + 1, BonusRolls; end, },
        Player = {
            isMasterLooter = function () return false; end,
            hasAssist = function (_, name) return Assists[inGroup(name) or ""] == true; end,
            hasLead = function (_, name) return inGroup(name) ~= nil and inGroup(name) == Leader; end,
            classByName = function (_, name, default) return name == "Zoe-Other" and "druid" or default; end,
        },
        Interface = {
            ItemPicker = {},
            Alerts = { fire = function (_, _, Alert) table.insert(Client.Alerts, Alert); end, },
            Dialogs = { PopupDialog = { open = function (_, Dialog) table.insert(Client.Questions, Dialog); end, }, },
            TextExport = { open = function (_, _, text) Client.export = text; end, },
            SoftRes = {
                Importer = { close = function () end, setStatus = function (_, text) Client.status = text; end, draw = function () end, },
                Overview = { close = function () end, draw = function () end, openChanges = function () end, },
                Reserve = { close = function () end, open = function () end, },
                LinkAlert = { show = function (_, url) table.insert(Client.Links, url); end, },
            },
        },
        CommMessage = { new = function (Message)
            Message.send = function (self) deliver(self, fqn); return self; end;
            return Message;
        end, },
        GetItemInfoInstant = function (id)
            if (ITEMS[tonumber(id)]) then
                return tonumber(id), "Armor";
            end
        end,
        GetItemInfo = function (id)
            local Item = ITEMS[tonumber(id)];
            if (Item) then
                return Item[1], itemLink(tonumber(id)), 4, Item[2], 60, "Armor", "Plate", 1, Item[3];
            end
        end,
        onItemLoadDo = function (_, IDs, callback)
            local isSingle = type(IDs) ~= "table";

            -- The real one never calls back without items either
            if (not isSingle and #IDs == 0) then
                return;
            end

            schedule(.1, function ()
                local Details = {};
                for _, id in pairs(isSingle and { IDs, } or IDs) do
                    if (ITEMS[id]) then
                        table.insert(Details, 1, { id = id, link = itemLink(id), });
                    end
                end
                callback(isSingle and Details[1] or Details);
            end);
        end,
        sendChatMessage = function (_, text, channel, _, recipient)
            assert(#text <= 255, "a chat message can't be longer than 255: " .. text);
            table.insert(channel == "WHISPER" and Whispers or Chat, { from = fqn, to = recipient, text = text, });
        end,
        registerForInit = function () end,
        debug = function () end,
        unitIsConnected = function (_, name) return Clients[inGroup(name) or ""] ~= nil; end,
        afterCombatDo = function (_, func) func(); end,
        classColorize = function (_, name) return name; end,
    };
    for _, kind in ipairs({ "error", "notice", "success", "warning", "message", }) do
        GL[kind] = function (_, text) table.insert(Client.Messages, text); end;
    end

    GL.User = setmetatable({
        name = fqn:match("^[^%-]+"),
        realm = "Realm",
        fqn = fqn,
        isMasterLooter = false,
        unitInGroup = function (_, name) return not GL.User.isInGroup or inGroup(name) ~= nil; end,
        groupMemberNames = function (_, withRealm)
            local Names = {};
            for _, member in ipairs(#Group > 0 and Group or { fqn, }) do
                table.insert(Names, withRealm and member or (member:match("^[^%-]+")));
            end
            return Names;
        end,
    }, { __index = function (_, key)
        if (key == "isInGroup" or key == "isInRaid") then
            return inGroup(fqn) ~= nil;
        elseif (key == "isLead") then
            return Leader == fqn and inGroup(fqn) ~= nil;
        elseif (key == "hasAssist") then
            return Assists[fqn] == true;
        end
    end, });

    load("Utils/Timers.lua", GL);
    load("Utils/Strings.lua", GL);
    load("Utils/Tables.lua", GL);
    load("Utils/PlayerNames.lua", GL);
    load("Classes/Base64.lua", GL);
    load("Classes/JSON.lua", GL);
    for _, method in ipairs({ "toboolean", "higherThanZero", "uuid", "iEquals", }) do
        loadFunction("Utils/Misc.lua", "function GL:" .. method, GL);
    end
    loadFunction("Utils/Items.lua", "function GL:getLinkedItemsForID", GL);
    loadFunction("Utils/Items.lua", "function GL:getItemIDFromLink", GL);
    for _, method in ipairs({ "isSearchable", "filterResults", }) do
        loadFunction("Interface/ItemPicker.lua", "function ItemPicker." .. method, GL, "local ItemPicker, MAX_RESULTS = GL.Interface.ItemPicker, 10; ");
    end
    GL.Interface.ItemPicker.isPlaceholderName = function (name) return name:find("^Test ") ~= nil; end;
    load("Classes/DB.lua", GL);

    for _, identifier in ipairs(GL.DB.Tables) do
        GL.DB[identifier] = Saved and copy(Saved[identifier]) or {};
    end

    load("Classes/ItemDataManager.lua", GL);
    Client.realSearch, Client.realIsReady = GL.ItemDataManager.search, GL.ItemDataManager.isReady;
    GL.ItemDataManager.isReady = function () return isItemDataLoaded; end;
    GL.ItemDataManager.hasScanned = function () return Client.hasScanned == true; end;
    GL.ItemDataManager.isScanning = function () return Client.isScanning == true; end;
    GL.ItemDataManager.promptSetup = function (_, question) table.insert(Client.ScanQuestions, question); end;
    GL.ItemDataManager.search = function (_, query, _, callback)
        local Results = {};

        for id, Item in pairs(ITEMS) do
            if (Item[1]:lower():find(query:lower(), 1, true)) then
                table.insert(Results, { itemID = id, itemName = Item[1], itemLink = itemLink(id), });
            end
        end
        table.sort(Results, function (a, b) return a.itemID < b.itemID; end);

        schedule(.1, function () callback(Results); end);
    end;

    load("Classes/SoftRes.lua", GL);
    load("Classes/SoftResSession.lua", GL);
    load("Classes/SoftResSharing.lua", GL);
    load("Classes/SoftResAnnouncements.lua", GL);
    load("Classes/SoftResWhispers.lua", GL);
    GL.SoftRes.requestData = function () end; -- Tests ask for the list themselves
    GL.SoftRes.showImportedAlert = function () Client.sawImport = true; end;

    local Handlers = {
        [CommActions.broadcastSoftRes] = function (Message) GL.SoftRes:receiveSoftRes(Message); end,
        [CommActions.requestSoftResData] = function (Message) GL.SoftRes:replyToDataRequest(Message); end,
        [CommActions.shareSoftResURL] = function (Message) GL.SoftRes:receiveURL(Message); end,
        [CommActions.broadcastSoftResSession] = function (Message) GL.SoftResSession:receiveState(Message); end,
        [CommActions.submitSoftReserves] = function (Message) GL.SoftResSession:receiveSubmission(Message); end,
        [CommActions.broadcastSoftResChanges] = function (Message) GL.SoftResSession:receiveChanges(Message); end,
    };
    Client.receive = function (Message) Handlers[Message.action](Message); end;
    Client.GL, Client.DB, Client.SoftRes, Client.Session = GL, GL.DB, GL.SoftRes, GL.SoftResSession;

    Clients[fqn] = Client;
    return Client;
end

--- Log out and back in
local function relog(Client)
    local Saved = copy({ SoftRes = Client.DB.SoftRes, AwardHistory = Client.DB.AwardHistory, Utility = Client.DB.Utility, });
    Client = newClient(Client.fqn, Saved);
    Client.SoftRes:_init();
    Client.Session:_init();

    return Client;
end

--[[ HELPERS ]]

local failures, passes = 0, 0;

local function check(condition, message)
    if (condition) then
        passes = passes + 1;
        return;
    end

    failures = failures + 1;
    print(("FAIL (line %d): %s"):format(debug.getinfo(2, "l").currentline, message));
end

local function equals(actual, expected, message)
    if (actual ~= expected) then
        print(("line %d:"):format(debug.getinfo(2, "l").currentline));
    end
    check(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
end

--- "100,100,101", sorted
local function items(Client, name)
    local IDs = copy(Client.Session:itemsOf(name));
    table.sort(IDs);

    return table.concat(IDs, ",");
end

local function lastWhisper(to)
    for index = #Whispers, 1, -1 do
        if (not to or Whispers[index].to == to) then
            return Whispers[index].text;
        end
    end

    return "";
end

local function contains(Rows, text)
    for _, Row in ipairs(Rows) do
        local value = type(Row) == "table" and (Row.text or Row.title) or Row;
        if (value:find(text, 1, true)) then
            return true;
        end
    end

    return false;
end

local function traffic(action)
    local amount = 0;
    for _, Message in ipairs(Traffic) do
        amount = amount + (Message.action == action and 1 or 0);
    end

    return amount;
end

--- Host, Bob and Eve are in a raid, Host leads and Eve assists
local function raid()
    Scheduled, Clients, Chat, Whispers, Traffic = {}, {}, {}, {}, {};
    isItemDataLoaded = true;
    Group = { "Host-Realm", "Bob-Realm", "Eve-Realm", "Walk-Realm", };
    Assists = { ["Host-Realm"] = true, ["Eve-Realm"] = true, };
    Leader = "Host-Realm";

    return newClient("Host-Realm"), newClient("Bob-Realm"), newClient("Eve-Realm");
end

local function reserve(Client, Items)
    local success, Reason;
    Client.Session:requestReserves(Items, function (isOK, Why) success, Reason = isOK, Why; end);
    advance(4);

    return success, Reason and Reason.code;
end

local function encode(Client, Data)
    return Client.GL.Base64.encode((LibStub("LibDeflate"):CompressZlib(Client.GL.JSON:encode(Data))));
end

--- A softres.it export
local function sheet(Overrides)
    local Data = {
        metadata = {
            id = "abc123", created_at = 900000, updated_at = 950000, hidden = false, note = "Sheet note",
            url = "https://softres.it/raid/abc123", bonusrolls_consumed_on_use = true,
        },
        softreserves = {
            { name = "bob", class = "warrior", note = "hi", plusOnes = 2, maxReserves = 2, items = {
                { id = 100, order = 1, note = "please", }, { id = 101, order = 2, }, }, },
            { name = "eve", class = "mage", note = "", plusOnes = 0, maxReserves = 2, items = { { id = 100, order = 1, }, }, },
        },
        hardreserves = { { id = 106, ["for"] = "bank", note = "", }, },
        bonusrolls = { { name = "bob", value = 5, }, },
    };

    for key, value in pairs(Overrides or {}) do
        Data[key] = value;
    end

    return Data;
end

--[[ A SESSION FROM SCRATCH ]]

do
    local Host, Bob, Eve = raid();

    check(not Bob.Session:start({ maxReserves = 2, }), "players without lead or assist can't start one");
    check(Host.Session:start({ maxReserves = 2, maxPerItem = 1, minutes = 10, note = " Have fun ", }), "started");
    advance(1);

    check(Host.Session:isHost() and Host.Session:isOpen(), "the host has it");
    check(Bob.Session:isOpen() and not Bob.Session:isHost(), "so do others");
    equals(Bob.Session:current().note, "Have fun", "with its note");
    equals(Bob.Session:current().createdBySelf, nil, "which isn't theirs");
    check(contains(Bob.Alerts, "Soft-reserves are open"), "they get an alert");
    equals(#Host.Alerts, 0, "the host doesn't");
    check(contains(Chat, "Soft-reserves are open, 2 per player"), "and it's in group chat");
    check(contains(Chat, "close in 10 minutes"), "with the time");

    equals((reserve(Bob, { 100, 101, })), true, "Bob reserves");
    equals(items(Host, "Bob"), "100,101", "the host has it");
    equals(items(Bob, "Bob"), "100,101", "Bob too");
    equals(items(Eve, "Bob"), "100,101", "and so does everyone else");
    equals(select(2, reserve(Bob, { 100, 101, 104, })), "limit", "no more than the limit");
    equals(select(2, reserve(Bob, { 100, 100, })), "perItem", "not twice");
    equals(select(2, reserve(Bob, { UNKNOWN_ITEM, })), "unknownItem", "unknown item");
    equals(select(2, reserve(Bob, { -5, })), "unknownItem", "junk");
    equals(items(Bob, "Bob"), "100,101", "nothing changed");
    equals(#Host.Session:changes(), 0, "changes in an open in-game session aren't tracked");
    equals(#Chat, 2, "or announced");

    equals((reserve(Host, { 104, })), true, "the host can reserve");
    equals(items(Bob, "Host"), "104", "others see it");

    -- Someone else's name in the message doesn't do anything
    Host.receive({ action = CommActions.submitSoftReserves, senderFqn = "Bob-Realm", Sender = { fqn = "Bob-Realm", },
        content = { id = Host.DB.SoftRes.MetaData.id, name = "Eve", Items = { 105, }, }, respond = function () end, });
    equals(items(Host, "Eve"), "", "Eve has nothing");
    equals(items(Host, "Bob"), "105", "it's Bob's");

    -- Not from a player either
    Host.receive({ action = CommActions.broadcastSoftResChanges, senderFqn = "Bob-Realm", Sender = { fqn = "Bob-Realm", },
        content = { id = Host.DB.SoftRes.MetaData.id, previous = 0, revision = 99, Players = { { name = "eve", Entry = { name = "eve", Items = { 100, }, }, }, }, }, });
    Eve.receive({ action = CommActions.broadcastSoftResChanges, senderFqn = "Bob-Realm", Sender = { fqn = "Bob-Realm", },
        content = { id = Host.DB.SoftRes.MetaData.id, previous = 0, revision = 99, Players = { { name = "eve", Entry = { name = "eve", Items = { 100, }, }, }, }, }, });
    equals(items(Host, "Eve") .. items(Eve, "Eve"), "", "players can't change others");

    check(not Eve.Session:edit("Bob", { 100, }), "during a session only the host edits");
    check(Host.Session:edit("Bob", { 100, 101, 104, }), "without limits");
    advance(4);
    equals(items(Bob, "Bob"), "100,101,104", "Bob gets it");
    equals((reserve(Bob, { 100, 104, })), true, "going down is fine");

    -- The timer runs out
    advance(600);
    check(not Host.Session:isOpen() and Host.Session:current().locked, "locked");
    check(not Bob.Session:isOpen() and Bob.Session:current().locked, "for everyone");
    check(contains(Chat, "Soft-reserves are locked: 3 items reserved by 2 players"), "group chat knows");
    check(contains(Bob.Alerts, "Soft-reserves are locked"), "alert");
    equals(select(2, reserve(Bob, { 100, })), "locked", "too late");
    equals(items(Bob, "Bob"), "100,104", "nothing changed");

    -- By hand after the lock
    Host.Alerts, Bob.Alerts = {}, {};
    Host.Session:edit("Bob", { 100, 105, });
    Host.Session:edit("Bob", { 105, });
    advance(6);
    equals(items(Eve, "Bob"), "105", "shared");
    check(contains(Bob.Alerts, "Soft-reserves changed in-game"), "everyone is told");
    equals(#Host.Alerts, 0, "except whoever did it");
    check(contains(Chat, "I changed the soft-reserves of Bob. Removed: " .. itemLink(100)), "group chat says what changed");
    local _, Added, Removed = Eve.Session:changeFor("Bob");
    equals(table.concat(Added, ",") .. "/" .. table.concat(Removed, ","), "105/100,104", "and it's on the list");
    Host.Session:edit("Bob", { 100, 104, });
    advance(6);
    equals(#Eve.Session:changes(), 0, "undoing it leaves no change");

    -- Unlock, and everything is over when the host clears it
    Host.Session:unlock();
    advance(1);
    check(Bob.Session:isOpen(), "open again");
    equals(Bob.Session:secondsLeft(), 0, "without a timer");
    Host.SoftRes:clear();
    advance(1);
    check(not Bob.SoftRes:available(), "gone for everyone");
    check(contains(Chat, "I closed the soft-reserve session"), "announced");
end

--[[ RECONNECTING AND TAKING OVER ]]

do
    local Host, Bob, Eve = raid();
    Host.Session:start({ maxReserves = 1, maxPerItem = 1, minutes = 60, });
    advance(1);
    reserve(Bob, { 100, });

    -- Bob misses a few changes
    Bob.isOffline = true;
    Host.Session:edit("Eve", { 101, });
    advance(5);
    Bob.isOffline = false;
    Host.Session:edit("Walk", { 104, });
    advance(12);
    equals(items(Bob, "Eve"), "101", "asks for what was missed");
    equals(items(Bob, "Walk"), "104", "and has the rest");

    -- The host reloads after the timer ran out
    Host = relog(Host);
    now = now + 3600;
    advance(10);
    check(Host.Session:current().locked, "locks after a reload");
    Host.Session:unlock();
    advance(1);

    -- More than 10 hours later
    now = now + 40000;
    Host = relog(Host);
    check(Host.SoftRes:available(), "our own session is never cleared");
    Bob = relog(Bob);
    check(not Bob.SoftRes:available(), "someone else's is");

    -- Eve takes over
    Host.isOffline = true;
    check(not Host.Session:canTakeOver() and Eve.Session:canTakeOver(), "assistants can take over");
    Eve.Session:takeOver();
    advance(5);
    check(Eve.Session:isHost() and Bob.Session:isOpen(), "Eve runs it now");
    equals((reserve(Bob, { 105, })), true, "and handles reserves");
    Host = relog(Host);
    check(Host.Session:isHost(), "the first host doesn't know yet");
    advance(12);
    check(not Host.Session:isHost(), "but finds out when he's back");
    equals(items(Host, "Bob"), "105", "with everything that changed");
    check(Host.Session:isOwn(), "it's still not cleared for him");
end

--[[ HIDDEN ]]

do
    local Host, Bob, Eve = raid();
    Host.Session:start({ maxReserves = 2, maxPerItem = 2, hideReserves = true, });
    advance(1);
    equals(traffic(CommActions.broadcastSoftRes), 0, "the list isn't sent");
    check(Bob.Session:isOpen(), "the session is");

    reserve(Bob, { 100, 100, });
    reserve(Eve, { 101, });
    equals(items(Bob, "Bob"), "100,100", "own reserves");
    equals(items(Bob, "Eve") .. items(Eve, "Bob"), "", "not those of others");
    equals(items(Host, "Eve"), "101", "the host has them all");
    check(not Eve.Session:canTakeOver() and not Eve.Session:canEdit(), "nobody else can run it");

    Host.Session:edit("Bob", { 104, });
    advance(5);
    equals(items(Bob, "Bob"), "104", "changed by the host");

    for _, Message in ipairs(Traffic) do
        if (Message.to == "GROUP" and Message.action == CommActions.broadcastSoftResSession) then
            equals(Message.content.Own, nil, "nobody's reserves go to the group");
        end
    end

    -- Bob lost his data
    Bob = newClient("Bob-Realm");
    Bob.SoftRes.requestingData = false;
    Bob.Session:requestList("Host-Realm");
    advance(6);
    equals(items(Bob, "Bob"), "104", "a late joiner gets their own reserves");

    Host.Session:lock();
    advance(1);
    equals(items(Bob, "Eve"), "101", "everyone gets everything after the lock");
    check(Eve.Session:canTakeOver(), "and could take over");
end

--[[ IMPORTED LISTS ]]

do
    local Host, Bob, Eve = raid();
    local original = encode(Host, sheet());
    check(Host.SoftRes:import(original, true), "imported");
    advance(1);
    equals(items(Bob, "Bob"), "100,101", "shared as before");
    equals(Traffic[1].content, original, "with the export as it was");
    equals(Bob.imports, 1, "bonus rolls imported");
    equals(Bob.Session:revision(), 0, "nothing changed yet");

    -- Changed by hand
    check(not Bob.Session:edit("Bob", { 104, }), "not by just anyone");
    Host.Session:edit("Bob", { 101, 104, });
    Host.Session:edit("Walk", { 105, });
    advance(6);
    equals(items(Bob, "Bob"), "101,104", "shared");
    check(contains(Bob.Alerts, "Soft-reserves changed in-game"), "with an alert");
    check(contains(Chat, "I changed the soft-reserves of Bob. Removed: " .. itemLink(100) .. " Added: " .. itemLink(104)), "and in chat");
    equals(#Bob.Session:changes(), 2, "two players changed");
    equals(Bob.Session:changes()[1].by, "Host-Realm", "by whom");
    check(Bob.SoftRes:itemWasAdded(104, "bob"), "the tooltip knows what was added");
    equals(Bob.SoftRes:playersWhoLostItem(100)[1], "bob", "and removed");
    equals(Bob.imports, 1, "bonus rolls aren't imported again");

    -- Two people at the same time
    Host.Session:edit("Walk", { 101, });
    Eve.Session:edit("Eve", { 104, });
    advance(15);
    for _, Client in ipairs({ Host, Bob, Eve, }) do
        equals(items(Client, "Walk") .. "/" .. items(Client, "Eve"), "101/104", "both changes reach " .. Client.fqn);
    end

    -- Late joiner
    local Late = newClient("Walk-Realm");
    Late.Session:requestList("Host-Realm");
    advance(6);
    equals(items(Late, "Bob"), "101,104", "has the changed list");
    equals(#Late.Session:changes(), 3, "and knows what changed");
    check(contains(Late.Alerts, "Soft-reserves changed in-game"), "with an alert");
    check(contains(Late.Messages, "These soft-reserves were changed in-game:"), "and all changes in chat");
    check(contains(Late.Messages, "Bob - Removed: "), "by name");
    equals(Late.imports, 1, "with bonus rolls");
    equals(Late.Points.bob, 2, "and plus ones");
    equals(Late.SoftRes:reserveLimitFor("bob"), 2, "and limits");
    equals(Late.DB.SoftRes.MetaData.note, "Sheet note", "and the note");
    check(Late.SoftRes:IDIsHardReserved(106), "and hard-reserves");

    -- An older version reads the same string
    local Old = Host.SoftRes:decodeGargulData(Host.Session:shareString());
    equals(Old.metadata.id, "abc123", "same raid");
    equals(#Old.softreserves, 3, "every player");
    equals(Old.bonusrolls[1].value, 5, "bonus rolls kept");
    equals(Old.metadata.bonusrolls_consumed_on_use, true, "and their settings");
    local List = Host.SoftRes:readGargulData(Old, "");
    equals(#List.SoftReserves, 3, "readable");
    for _, Entry in ipairs(List.SoftReserves) do
        if (Entry.name == "bob") then
            equals(Entry.note, "hi", "player note kept");
            equals(Entry.plusOnes, 2, "plus ones kept");
        end
    end

    -- The softres.it export again, by someone who didn't get the changes
    Bob.receive({ action = CommActions.broadcastSoftRes, content = original, senderFqn = "Eve-Realm", Sender = { name = "Eve", fqn = "Eve-Realm", }, });
    equals(items(Bob, "Bob"), "101,104", "doesn't undo the changes");

    -- By the importer himself: asks first, then everyone gets the clean list
    Host.SoftRes:import(original, true);
    equals(#Host.Questions, 1, "asks before dropping changes");
    equals(items(Host, "Bob"), "101,104", "and waits");
    Host.Questions[1].OnYes();
    advance(5);
    equals(items(Host, "Bob"), "100,101", "clean");
    equals(items(Bob, "Bob"), "100,101", "for everyone");
    equals(#Bob.Session:changes(), 0, "no changes left");

    -- Undo
    Host.Session:edit("Bob", {});
    equals(Host.SoftRes:reserveLimitFor("Bob"), 2, "limit is still known without reserves");
    equals(#Host.SoftRes:playersWithoutSoftReserves(), 3, "Bob counts as missing");
    Host.Session:edit("Bob", { 100, 101, });
    equals(#Host.Session:changes(), 0, "back to the import");
    equals(Host.Session:entryFor("bob").ItemNotes["100"], "please", "item note is back");
end

--[[ OPENING AN IMPORTED LIST ]]

do
    local Host, Bob, Eve = raid();
    local Data = sheet();
    table.insert(Data.softreserves, { name = "walk", class = "mage", maxReserves = 3, items = { { id = 100, order = 1, }, { id = 101, order = 2, }, { id = 104, order = 3, }, }, });
    Host.SoftRes:import(encode(Host, Data), true);
    advance(1);
    equals(Host.Session:commonLimit(), 2, "most players have 2");
    Host.Session:start({ maxReserves = 1, maxPerItem = 1, });
    advance(1);
    check(Bob.Session:isOpen(), "open");
    equals(items(Bob, "Bob"), "100,101", "reserves are kept");
    equals(Bob.SoftRes:reserveLimitFor("bob"), 1, "the session's limit");
    equals(Bob.SoftRes:reserveLimitFor("walk"), 3, "extra reserves stay");
    equals(select(2, reserve(Bob, { 100, 104, })), "limit", "over the new limit");
    equals(select(2, reserve(Bob, { 106, })), "hardReserved", "hard-reserved");
    equals((reserve(Bob, { 104, })), true, "within it");
    equals(#Eve.Session:changes(), 1, "it's a change to the import");
    Host.Session:lock();
    advance(1);
    check(contains(Chat, "Changed since the import: Bob"), "announced on lock");

    -- A stranger's list doesn't replace our own session
    Eve.SoftRes:clear();
    Eve.SoftRes:import(encode(Eve, sheet({ metadata = { id = "other", hidden = false, }, })), true);
    advance(1);
    equals(#Host.Questions, 1, "the host is asked");
    equals(Host.DB.SoftRes.MetaData.id, "abc123", "nothing happened yet");
    equals(Bob.DB.SoftRes.MetaData.id, "other", "others do get it");
    Host.Questions[1].OnNo();
    Eve.SoftRes.broadcastInProgress = false;
    Eve.SoftRes:broadcast();
    advance(1);
    equals(#Host.Questions, 1, "not asked again");
end

--[[ TRAPS ]]

do
    local Host = raid();
    local Data = sheet();
    table.insert(Data.softreserves[1].items, { id = UNKNOWN_ITEM, order = 3, });
    check(Host.SoftRes:import(encode(Host, Data), true), "unknown items don't stop an import");
    equals(Host.SoftRes:reserveCount(Host.SoftRes:getDetailsForPlayer("bob")), 2, "they're skipped");
    check(contains(Host.Messages, "Items skipped because they don't exist in this version of the game: 1"), "with a warning");

    Data = sheet({ hardreserves = {}, });
    Data.softreserves = { { name = "bob", class = "mage", items = { { id = UNKNOWN_ITEM, order = 1, }, }, }, };
    Host.SoftRes:import(encode(Host, Data), true);
    check(not Host.SoftRes:available(), "a list for another version is still refused");

    -- LootReserve doesn't undo a session
    Host.Session:start({ maxReserves = 1, maxPerItem = 1, });
    Host.SoftRes:importLootReserveData({ ["Bob-Realm"] = { 100, }, });
    check(Host.Session:isOpen(), "still open");
    equals(items(Host, "Bob"), "", "nothing imported");
    Host.SoftRes:clear();
    Host.SoftRes:importLootReserveData({ ["Bob-Realm"] = { 100, }, });
    equals(items(Host, "Bob"), "100", "without a session it still works");
    Host.Session:edit("Bob", { 101, });
    check(Host.Session:isGeneratedID(Host.DB.SoftRes.MetaData.id), "these lists get an ID when they change");
    check(Host.Session:shareString() ~= nil, "so they can be shared");

    -- 10 hours
    now = now + 40000;
    Host = relog(Host);
    check(not Host.SoftRes:available(), "lists without a session are still cleared");
end

--[[ HIDDEN SESSIONS AND LISTS WE ALREADY HAVE ]]

do
    -- Someone without reserves can't tell that nobody has any
    local Host, Bob, Eve = raid();
    local Data = sheet();
    table.remove(Data.softreserves, 2);
    Host.SoftRes:import(encode(Host, Data), true);
    advance(1);
    Eve.DB.SoftRes, Bob.DB.SoftRes = {}, {};
    Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    advance(6);
    check(Eve.DB.SoftRes.MetaData.partial, "Eve only has her own part");
    Bob = newClient("Bob-Realm");
    Bob.Session:requestList("Eve-Realm");
    advance(12);
    equals(items(Bob, "Bob"), "100,101", "a late joiner who asked Eve still gets their reserves");

    -- On the list everyone already has
    Host, Bob, Eve = raid();
    Host.SoftRes:import(encode(Host, sheet()), true);
    advance(1);
    Host.Session:edit("Walk", { 105, });
    advance(4);
    Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    advance(6);
    check(Bob.Session:isOpen() and Bob.Session:isHidden(), "hidden session");
    equals(items(Bob, "Bob") .. "/" .. items(Bob, "Eve"), "100,101/100", "Bob keeps the list he had");
    equals(#Bob.Session:changes(), 1, "with its changes");
    equals((reserve(Eve, { 104, })), true, "Eve reserves something else");
    equals(items(Bob, "Eve"), "100", "which nobody gets to see");
    Host.Session:edit("Bob", { 103, });
    advance(5);
    equals(items(Bob, "Bob"), "103", "his own are updated");
    check(not Eve.Session:canTakeOver() and not Eve.Session:canEdit(), "an old list isn't enough to run it");
    Traffic = {};
    Eve.Session:sendState("Bob-Realm");
    check(Traffic[1].content.Own == nil and Traffic[1].content.empty == false, "or to tell what someone reserved");
    Eve.Session:handleWhisper("!sr", "Walk-Realm");
    check(lastWhisper():find("Whisper Host to", 1, true), "whispers go to the host");
    Host.Session:edit("Bob", {});
    advance(5);
    equals(items(Bob, "Bob"), "", "removed by the host");

    Host.Session:lock();
    advance(1);
    equals(items(Bob, "Eve"), "104", "everything is there after the lock");

    -- Closed without a lock
    Host.Session:changeRules({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    advance(1);
    reserve(Eve, { 101, });
    Host.SoftRes:clear();
    advance(1);
    check(Bob.SoftRes:available() and not Bob.Session:current(), "the list stays without the session");
    equals(items(Bob, "Eve"), "104", "with what he knew");

    -- Another list than the one Eve imported
    local function start()
        Host, Bob, Eve = raid();
        Eve.SoftRes:import(encode(Eve, sheet({ metadata = { id = "other", hidden = true, }, })), true);
        advance(1);
        Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
        advance(6);
    end

    start();
    equals(#Eve.Questions, 1, "asks first");
    check(Eve.Questions[1].question:find("the soft-reserves you imported", 1, true), "about her list");
    equals(#Bob.Questions, 0, "Bob has nothing to lose");
    equals(items(Eve, "Bob"), "100,101", "it's still there");
    Eve.Questions[1].OnNo();
    Eve.Questions[1].OnClose();
    Host.Session:lock();
    advance(1);
    equals(Eve.DB.SoftRes.MetaData.id, "other", "no means no, also after the lock");
    equals(#Eve.Questions, 1, "without asking again");

    start();
    Eve.Questions[1].OnYes();
    Eve.Questions[1].OnClose();
    check(Eve.Session:isOpen() and Eve.DB.SoftRes.MetaData.partial, "yes joins the session");

    start();
    reserve(Bob, { 100, });
    Host.Session:lock();
    advance(1);
    equals(Eve.DB.SoftRes.MetaData.id, "other", "still waiting for an answer");
    Eve.Questions[1].OnYes();
    equals(items(Eve, "Bob"), "100", "which gives her the latest list");
    check(not Eve.DB.SoftRes.MetaData.partial and #Eve.Questions == 1, "in full, with one question");
end

--[[ CLOSING THE QUESTION WITH ESCAPE ]]

do
    local Host, _, Eve = raid();
    Host.Session:start({ maxReserves = 1, maxPerItem = 1, });
    advance(1);
    Eve.DB.SoftRes = {};
    Eve.SoftRes:import(encode(Eve, sheet()), true);
    advance(1);
    equals(#Host.Questions, 1, "asked");
    Host.Questions[1].OnClose();
    equals(Host.Session.Offer, nil, "closing it isn't an answer");
    Eve.SoftRes.broadcastInProgress = false;
    Eve.SoftRes:broadcast();
    advance(1);
    equals(#Host.Questions, 2, "so it asks again");
    Host.Questions[2].OnYes();
    Host.Questions[2].OnClose();
    equals(Host.DB.SoftRes.MetaData.id, "abc123", "yes still works");
end

--[[ SOMEONE WHO OUTRANKS THE HOST ]]

do
    local NEW = { metadata = { id = "new", hidden = false, }, };

    -- Host leads the raid, Eve has a session
    local function start(hideReserves)
        local Host, Bob, Eve = raid();
        Eve.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = hideReserves, });
        advance(1);
        reserve(Bob, { 100, });

        return Host, Bob, Eve;
    end

    for _, hideReserves in ipairs({ false, true, }) do
        local Host, Bob, Eve = start(hideReserves);
        check(Host.Session:canReplace() and not Bob.Session:canReplace() and not Eve.Session:canReplace(), "only the leader can import over it");

        check(not Host.SoftRes:import(encode(Host, sheet(NEW)), true), "asks first");
        check(Host.Questions[1].question:find("ends the session of Eve", 1, true), "about Eve's session");
        check(Bob.Session:isOpen() and Eve.Session:isOpen(), "nothing happened yet");
        Host.Questions[1].OnYes();
        advance(2);
        for _, Client in ipairs({ Host, Bob, Eve, }) do
            equals(Client.DB.SoftRes.MetaData.id, "new", Client.fqn .. " has the leader's list");
            equals(Client.Session:current(), nil, "without a session");
        end
        equals(#Eve.Questions, 0, "Eve isn't asked");
        check(contains(Eve.Alerts, "Your soft-reserve session was ended"), "she's told");
        check(contains(Eve.Messages, "Host replaced it"), "by whom");
        check(not contains(Chat, "I closed the soft-reserve session"), "it's not her who closed it");
        check(not contains(Host.Alerts, "session was"), "the leader knows");
    end

    -- A hidden list isn't shared, the session still ends
    local Host, Bob, Eve = start(true);
    Host.SoftRes:import(encode(Host, sheet({ metadata = { id = "new", hidden = true, }, })), true, true);
    advance(2);
    check(Host.SoftRes:available() and not Bob.SoftRes:available() and not Eve.SoftRes:available(), "gone for everyone else");

    -- Eve was offline: nobody uses her session again, and she finds out
    for _, isSameSheet in ipairs({ false, true, }) do
        Host, Bob, Eve = raid();
        Eve.SoftRes:import(encode(Eve, sheet()), true);
        Eve.Session:start({ maxReserves = 2, maxPerItem = 1, });
        advance(1);
        Eve.isOffline = true;
        Host.SoftRes:import(encode(Host, sheet(not isSameSheet and NEW or nil)), true, true);
        advance(2);
        local id = isSameSheet and "abc123" or "new";
        equals(Bob.DB.SoftRes.MetaData.id, id, "Bob has the leader's list");
        Host = relog(Host);
        Eve.isOffline = false;
        Eve.Session:edit("Bob", { 105, });
        Eve.Session:lock();
        advance(10);
        for _, Client in ipairs({ Host, Bob, }) do
            equals(Client.DB.SoftRes.MetaData.id, id, Client.fqn .. " keeps the leader's list");
            equals(items(Client, "Bob"), "100,101", "as it was");
            equals(Client.Session:current(), nil, "without her session");
        end
        check(not Eve.Session:isHost() and contains(Eve.Alerts, "Your soft-reserve session was ended"), "Eve is told");
    end

    -- After a reload she asks by herself
    Host, Bob, Eve = start();
    Eve.isOffline = true;
    Host.SoftRes:import(encode(Host, sheet(NEW)), true, true);
    advance(2);
    Eve = relog(Eve);
    advance(10);
    check(not Eve.Session:isHost() and contains(Eve.Alerts, "Your soft-reserve session was ended"), "told after a reload");

    -- A new session instead of an import, also when Eve is offline
    for _, hideReserves in ipairs({ false, true, }) do
        for _, isOffline in ipairs({ false, true, }) do
            Host, Bob, Eve = start(hideReserves);
            Eve.isOffline = isOffline;
            check(not Host.Session:startsWithList(), "it starts empty");
            check(Host.Session:start({ maxReserves = 1, maxPerItem = 1, hideReserves = hideReserves, }), "the leader starts one");
            advance(2);
            local id = Host.DB.SoftRes.MetaData.id;
            check(id ~= Eve.DB.SoftRes.MetaData.id or not isOffline, "a new list");
            equals(items(Host, "Bob"), "", "without the old reserves");

            if (isOffline) then
                Eve.isOffline = false;
                Eve.Session:edit("Bob", { 105, });
                Eve.Session:lock();
                advance(10);
            end

            check(contains(Eve.Alerts, "Your soft-reserve session was ended") and not Eve.Session:isHost(), "Eve is told");
            equals(#Host.Questions + #Eve.Questions, 0, "nobody is asked to go back");
            equals(Host.DB.SoftRes.MetaData.id, id, "the leader keeps it");
            equals(Bob.DB.SoftRes.MetaData.id, id, "so does Bob");
            equals(Bob.Session:current().host, "Host-Realm", "he knows the host");
            check(reserve(Bob, { 101, }), "and can reserve");
            equals(items(Host, "Bob"), "101", "with the leader");
        end
    end

    -- A question about an assistant's list is outdated once the leader's comes in
    Host, Bob, Eve = start();
    Assists["Bob-Realm"] = true;
    Bob.SoftRes:clear();
    Bob.SoftRes:import(encode(Bob, sheet({ metadata = { id = "other", hidden = false, }, })), true);
    advance(1);
    equals(#Eve.Questions, 1, "asked about Bob's");
    Host.SoftRes:import(encode(Host, sheet(NEW)), true, true);
    advance(1);
    equals(Eve.DB.SoftRes.MetaData.id, "new", "the leader's comes in");
    Eve.Questions[1].OnYes();
    equals(Eve.DB.SoftRes.MetaData.id, "new", "yes doesn't bring Bob's back");

    -- An assistant can't take the leader's place as the one who ended it
    Bob.Session:rememberReplaced("ended", "Host-Realm");
    Bob.Session:rememberReplaced("ended", "Eve-Realm");
    check(Bob.Session:wasReplaced("list", "ended", "Eve-Realm"), "it stays over");

    -- Without the leader her session counts again
    Host, Bob, Eve = start();
    Eve.isOffline = true;
    Host.SoftRes:import(encode(Host, sheet(NEW)), true, true);
    advance(2);
    Eve.isOffline = false;
    Leader = "Eve-Realm";
    Group = { "Bob-Realm", "Eve-Realm", };
    Eve.Session:lock();
    advance(1);
    equals(Bob.DB.SoftRes.MetaData.id, Eve.DB.SoftRes.MetaData.id, "Bob follows the new leader");

    -- Cleared first, like in older versions
    Host, Bob, Eve = start();
    Host.SoftRes:clear();
    Host.SoftRes:import(encode(Host, sheet(NEW)), true);
    advance(2);
    equals(#Eve.Questions, 0, "still not asked");
    equals(Eve.DB.SoftRes.MetaData.id, "new", "Eve has the list");
    check(contains(Eve.Alerts, "Your soft-reserve session was ended"), "and is told");

    -- A whispered list can be an old one
    Host, Bob, Eve = raid();
    Host.SoftRes:import(encode(Host, sheet()), true);
    Eve.DB.SoftRes = {};
    Scheduled = {};
    Eve.Session:start({ maxReserves = 2, maxPerItem = 1, });
    Host.Session:sendList("Eve-Realm");
    advance(.5);
    check(Eve.Session:isHost() and #Eve.Questions == 1, "so that one is a question");

    -- The leader's own list isn't replaced without asking
    Host, Bob, Eve = raid();
    Host.SoftRes:import(encode(Host, sheet()), true);
    advance(1);
    Eve.DB.SoftRes = {};
    Eve.SoftRes:import(encode(Eve, sheet(NEW)), true);
    advance(1);
    equals(#Host.Questions, 1, "the leader is asked");
    check(Host.Questions[1].question:find("is sharing other soft-reserves. Replace the ones you imported", 1, true), "about his list");
    equals(Bob.DB.SoftRes.MetaData.id, "new", "Bob has Eve's for now");
    Host.Questions[1].OnNo();
    Host.Questions[1].OnClose();
    advance(1);
    equals(Host.DB.SoftRes.MetaData.id .. Bob.DB.SoftRes.MetaData.id, "abc123abc123", "no gives everyone the leader's list again");

    -- Equals: asked, like before
    Host, Bob, Eve = raid();
    Leader = "Walk-Realm";
    Host.Session:start({ maxReserves = 2, maxPerItem = 1, });
    advance(1);
    check(not Eve.Session:canReplace(), "an assistant can't import over another assistant's session");
    Eve.SoftRes:clear();
    Eve.SoftRes:import(encode(Eve, sheet(NEW)), true);
    advance(1);
    check(Host.Session:isHost() and #Host.Questions == 1, "the host is asked");

    -- Taking over
    Host, Bob, Eve = start();
    Host.Session:takeOver();
    advance(1);
    check(Host.Session:isHost() and not Eve.Session:isHost(), "the leader runs it");
    equals(items(Host, "Bob"), "100", "with what was reserved");
    check(contains(Eve.Alerts, "Your soft-reserve session was taken over"), "Eve is told");
    equals(#Bob.Alerts, 1, "it's not news to others");
end

--[[ A HOST WHO ISN'T HERE ]]

do
    for _, hideReserves in ipairs({ false, true, }) do
        for _, NewGroup in ipairs({ {}, { "Bob-Realm", "Eve-Realm", }, }) do
            local Host, Bob = raid();
            local opened;
            Bob.GL.Interface.SoftRes.Importer.draw = function () opened = "importer"; end;
            Bob.GL.Interface.SoftRes.Overview.draw = function () opened = "overview"; end;
            Bob.GL.Interface.SoftRes.Reserve.open = function () opened = "reserve"; end;
            local function draw()
                opened = nil;
                Bob.SoftRes:draw();
                advance(1);

                return opened;
            end

            Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = hideReserves, });
            advance(1);
            equals(draw(), "reserve", "with the host there you can reserve");

            Group = NewGroup;
            equals(draw(), hideReserves and "importer" or "overview", "without him you can't");
            check(not Bob.Session:canReserve() and Bob.Session:canReplace(), "his session can be replaced");
            equals(Bob.Session:stateText(), "You're not in the host's group", "it says why");
            Traffic = {};
            equals(select(2, reserve(Bob, { 100, })), "notInGroup", "reserving is refused");
            equals(#Traffic, 0, "without asking him");

            -- The host himself isn't bothered
            check(Host.Session:canReserve() or #NewGroup > 0, "your own session works without a group");

            Group = { "Host-Realm", "Bob-Realm", };
            equals(draw(), "reserve", "it's back once you're together again");
        end
    end

    -- What's left of a hidden session isn't in the way
    local Host, Bob = raid();
    Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    advance(1);
    reserve(Bob, { 100, });
    check(not Bob.Session:start({ maxReserves = 1, }), "not while the host is there");
    Group = {};
    check(Bob.Session:start({ maxReserves = 1, maxPerItem = 1, }), "you can start your own");
    check(Bob.Session:isHost() and not Bob.DB.SoftRes.MetaData.partial, "a new one");
    equals(items(Bob, "Bob"), "", "without the old reserves");

    Host, Bob = raid();
    Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    advance(1);
    Group = {};
    Bob.SoftRes:import(encode(Bob, sheet()), true);
    equals(#Bob.Questions, 0, "or import without a question");
    equals(Bob.DB.SoftRes.MetaData.id, "abc123", "right away");
end

--[[ LOOT AND ROLLS IN CHAT ]]

do
    local Host = raid();
    local GL = Host.GL;
    local Settings = { ["MasterLooting.announceRollStart"] = true, ["SoftRes.announceInfoWhenRolling"] = true, ["SoftRes.announceInfoInChat"] = true, };
    GL.Settings.get = function (_, key, default)
        if (Settings[key] ~= nil) then
            return Settings[key];
        end

        return default;
    end;
    GL.TMB = { byItemLink = function () return {}; end, byItemID = function () return {}; end, announceDetailsOfItemInChat = function () end, };
    GL.LOOT_SLOT_ITEM = 1;
    GL.RollOff, GL.DroppedLoot = {}, { Announced = {}, };
    loadFunction("Classes/RollOff.lua", "function RollOff:postStartMessage", GL, "local L, RollOff, TMB = Gargul_L, GL.RollOff, GL.TMB; ");
    loadFunction("Classes/DroppedLoot.lua", "function DroppedLoot:announce", GL,
        "local L, DroppedLoot, TMB, SoftRes, Constants = Gargul_L, GL.DroppedLoot, GL.TMB, GL.SoftRes, { ItemsThatShouldntBeAnnounced = {}, }; ");

    local function announce(quality)
        Chat = {};
        GL.DroppedLoot.Announced = {};
        GL.DroppedLoot:announce({ Functions = {
            GetNumLootItems = function () return 1; end,
            GetLootSlotInfo = function () return nil, nil, nil, nil, quality; end,
            GetLootSlotLink = function () return itemLink(100); end,
            GetLootSlotType = function () return 1; end,
            GetLootSourceInfo = function () return "boss"; end,
        }, });
        GL.RollOff:postStartMessage(itemLink(100), 10);
    end

    Host.SoftRes:import(encode(Host, sheet({ metadata = { id = "hidden", hidden = true, }, })), true);
    announce(4);
    check(contains(Chat, "Reserved by: ") and contains(Chat, "This item was reserved by: "), "a hidden softres.it list is announced like before");

    Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    announce(4);
    equals(#Chat, 2, "loot and the roll are announced during a hidden session");
    check(not contains(Chat, "eserved by"), "but not who reserved it");
    announce(2);
    equals(#Chat, 1, "a low quality item isn't linked, that would give it away");

    Host.Session:lock();
    announce(2);
    check(contains(Chat, "Reserved by: ") and contains(Chat, "This item was reserved by: "), "after the lock it's all announced");
end

--[[ A HOST WITHOUT ASSIST ]]

do
    local Host, Bob = raid();
    local Rules = { maxReserves = 2, maxPerItem = 1, minutes = 1, };
    Host.SoftRes:import(encode(Host, sheet()), true);
    Host.Session:start(Rules);
    advance(1);
    Assists["Host-Realm"] = nil;
    Chat, Host.Messages = {}, {};
    Host.Session:lock();
    check(Host.Session:isOpen() and Bob.Session:isOpen(), "it stays open for everyone");
    check(contains(Host.Messages, "assist / lead role"), "with a warning");
    check(not Host.Session:changeRules({ maxReserves = 5, maxPerItem = 1, }), "the rules can't change either");
    equals(Host.Session:current().maxReserves, 2, "nothing did");
    advance(60);
    check(not Host.Session:isOpen() and not Bob.Session:isOpen(), "the timer still ends it");
    equals(#Chat, 0, "nothing is announced that others didn't get");

    Assists["Host-Realm"] = true;
    Host.Session:edit("Bob", { 104, });
    Host.Session:edit("Eve", { 101, });
    Host.Session:edit("Walk", { 105, });
    Host.Session:lock();
    advance(1);
    check(Bob.Session:current().locked, "with assist it locks");
    check(contains(Chat, "Changed since the import: Bob, Eve, Walk"), "changed players are listed");
    check(not contains(Chat, ",,"), "with one comma");

    Assists["Host-Realm"] = nil;
    Host.Session:unlock();
    check(Host.Session:current().locked, "unlocking needs assist too");
end

--[[ OTHER REALMS ]]

do
    local Host, Bob = raid();
    table.insert(Group, "Zoe-Other");
    local Zoe = newClient("Zoe-Other");
    check(not Host.GL.User:unitInGroup("Zoe") and Host.GL.User:unitInGroup("Zoe-Other"), "the game needs her realm");

    Host.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    advance(1);
    equals((reserve(Zoe, { 100, })), true, "she can reserve");
    equals(items(Host, "Zoe"), "100", "the host has it");
    equals(Host.Session:entryFor("zoe").class, "druid", "with her class");
    Host.Session:edit("Zoe", { 101, });
    advance(5);
    equals(items(Zoe, "Zoe"), "101", "she gets what the host changed");
    Host.Session:handleWhisper("!sr " .. itemLink(104), "Zoe-Other");
    advance(5);
    equals(items(Host, "Zoe") .. "/" .. items(Zoe, "Zoe"), "101,104/101,104", "whispers work too");
    equals(lastWhisper("Zoe"), "", "answered with her realm");

    -- Same name, but not in the group
    Host.Session:handleWhisper("!sr " .. itemLink(104), "Bob-Elsewhere");
    check(lastWhisper("Bob-Elsewhere"):find("not in the host's group", 1, true), "Bob from another realm isn't ours");
    equals(items(Host, "Bob"), "", "nothing reserved");

    Host.Session:lock();
    Host.Session:edit("Zoe", { 104, });
    Host.GL.Settings.get = function (_, key, default) return key == "SoftRes.hideInfoOfPeopleNotInGroup" or default; end;
    check(Host.SoftRes:idIsReserved(104), "her items are reserved");
    equals(Host.SoftRes:byItemID(104)[1], "zoe", "by her");
    equals(Host.SoftRes:playersWhoLostItem(101)[1], "zoe", "and removed ones are known");
    Host.Session:edit("Stranger", { 103, });
    check(not Host.SoftRes:idIsReserved(103), "those of strangers are left out");

    -- Two players with the same name
    table.insert(Group, "Bob-Other");
    Host.Session:edit("Bob-Other", { 105, });
    equals(Host.SoftRes:byItemID(105)[1], "bob-other", "the right one");
    equals(Host.SoftRes:groupMembersByKey()["bob-other"], "Bob-Other", "found by name and realm");
    equals(Host.SoftRes:groupMembersByKey()["bob"], "Bob-Realm", "the first one without");
end

--[[ OLDER VERSIONS ]]

do
    local Host, Bob, Eve = raid();
    Host.SoftRes:import(encode(Host, sheet()), true);
    advance(1);
    Traffic = {};
    Host.Session:edit("Bob", { 104, });
    advance(10);
    Host.Session:edit("Bob", { 105, });
    advance(15);
    equals(traffic(CommActions.broadcastSoftRes), 0, "not while edits keep coming");
    Bob.Alerts = {};
    advance(15);
    equals(traffic(CommActions.broadcastSoftResChanges), 2, "changes go out right away");
    equals(traffic(CommActions.broadcastSoftRes), 1, "the full list once");
    equals(#Bob.Alerts + #Bob.Questions, 0, "which newer versions ignore");
    equals(items(Bob, "Bob"), "105", "they already have it");
    advance(60);
    equals(traffic(CommActions.broadcastSoftRes), 1, "and not again");

    -- Eve didn't share hers yet
    Eve.Session:edit("Eve", { 101, });
    Host.Session:edit("Walk", { 101, });
    advance(60);
    equals(items(Host, "Eve") .. "/" .. items(Eve, "Walk"), "101/101", "nobody's edits get lost");

    -- Not needed: locking an open session sends everything
    Host.Session:start({ maxReserves = 2, maxPerItem = 1, });
    Traffic = {};
    Host.Session:edit("Bob", { 100, });
    advance(60);
    equals(traffic(CommActions.broadcastSoftRes), 0, "not during a session");
    Host.Session:changeRules({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    Host.Session:edit("Bob", { 101, });
    advance(60);
    equals(traffic(CommActions.broadcastSoftRes), 0, "certainly not a hidden one");

    -- Hidden on softres.it, shared by hand
    Host = raid();
    Host.SoftRes:import(encode(Host, sheet({ metadata = { id = "hidden", hidden = true, }, })), true);
    Host.SoftRes:broadcast();
    Host.Session:edit("Bob", { 104, });
    advance(60);
    equals(traffic(CommActions.broadcastSoftResChanges), 1, "changes to a hidden list that was shared by hand");
    equals(traffic(CommActions.broadcastSoftRes), 1, "without sending the list again");
end

--[[ LISTS WITHOUT AN ID ]]

do
    local Host, Bob, Eve = raid();
    Host.SoftRes:import(encode(Host, sheet()), true);
    advance(1);
    for _, Client in ipairs({ Host, Bob, Eve, }) do
        Client.DB.SoftRes.MetaData.id = nil;
    end
    Traffic = {};
    Host.Session:edit("Bob", { 104, });
    advance(12);
    equals(traffic(CommActions.requestSoftResData), 0, "nobody has to ask for the list");
    equals(traffic(CommActions.broadcastSoftRes), 1, "it's sent once");
    equals(items(Bob, "Bob") .. "/" .. items(Eve, "Bob"), "104/104", "to everyone");
    equals(Bob.DB.SoftRes.MetaData.id, Host.DB.SoftRes.MetaData.id, "with its new ID");
    Host.Session:edit("Bob", { 105, });
    advance(4);
    equals(traffic(CommActions.broadcastSoftResChanges), 1, "after that only changes");
    equals(items(Bob, "Bob"), "105", "which they can use");
end

--[[ SHARED LINKS ]]

do
    local _, Bob = raid();
    local function share(sender)
        Bob.receive({ action = CommActions.shareSoftResURL, content = "https://softres.it/raid/abc123", senderFqn = sender, Sender = { fqn = sender, }, });
    end

    share("Stranger-Realm");
    equals(#Bob.Links, 0, "strangers can't send us links");
    share("Host-Realm");
    equals(#Bob.Links, 1, "group members can");
    Group = {};
    share("Stranger-Realm");
    equals(#Bob.Links, 1, "without a group nobody can");
end

--[[ PLUS ONES ]]

do
    local GL = raid().GL;
    for _, method in ipairs({ "playerGUID", "toPlusOne", "parseImport", }) do
        loadFunction("Classes/PlusOnes.lua", "function PlusOnes:" .. method, GL, "local PlusOnes = GL.PlusOnes; ");
    end

    local Totals, skipped = GL.PlusOnes:parseImport("Foobar,1\nBob,4\nFoobar,2\n\nnonsense");
    equals(Totals["foobar-realm"], 2, "the last line of a player counts");
    equals(Totals["bob-realm"], 4, "others are read");
    equals(skipped, 1, "lines without a number are skipped");
end

--[[ WHISPERS ]]

do
    local Host, Bob, Eve = raid();
    local function say(text, name)
        Host.Session:handleWhisper(text, (name or "Walk") .. "-Realm");
        advance(1);

        return lastWhisper((name or "Walk") .. "-Realm");
    end

    equals(Host.Session:whisperArguments("hello"), nil, "not for us");
    equals(Host.Session:whisperArguments("!sr"), "", "only the command");
    equals(Host.Session:whisperArguments("!sr?"), "", "glued to the command");
    equals(Host.Session:whisperArguments("!SoftRes  clear "), "clear", "longest command first, in any case");
    equals(Host.Session:whisperArguments("!sr[x]"), "[x]", "links don't need a space");

    Host.Session:start({ maxReserves = 2, maxPerItem = 1, });
    advance(1);
    check(say("!sr"):find("didn't reserve anything yet", 1, true), "nothing yet");
    say("!sr " .. itemLink(100));
    advance(4);
    equals(items(Host, "Walk"), "100", "by link");
    equals(items(Bob, "Walk"), "100", "shared");
    check(contains(Whispers, "You reserved " .. itemLink(100)), "confirmed");
    check(lastWhisper():find("You used 1 of 2", 1, true), "with what's left");
    check(contains(Chat, "whisper me !sr followed by an item name or link"), "the group knows names work");
    say("!sr " .. itemLink(101));
    equals(items(Host, "Walk"), "100,101", "another item is added");

    -- All reserves are used
    check(say("!sr " .. itemLink(104)):find("You used all 2 reserves. Whisper me !sr and a number", 1, true), "asks what to replace");
    check(contains(Whispers, "1: " .. itemLink(100) .. ", 2: " .. itemLink(101)), "from what they have");
    equals(items(Host, "Walk"), "100,101", "nothing changed yet");
    say("!sr 2");
    equals(items(Host, "Walk"), "100,104", "only that one is replaced");
    check(say("!sr " .. itemLink(105) .. itemLink(101) .. itemLink(103)):find("You can reserve 2 items at most", 1, true), "more than fits");
    say("!sr " .. itemLink(101) .. itemLink(103));
    equals(items(Host, "Walk"), "101,103", "with one possible answer there's nothing to ask");
    say("!sr clear");
    equals(items(Host, "Walk"), "", "cleared");

    -- Names
    check(say("!sr he"):find("Type more", 1, true), "too short");
    check(say("!sr nonsense"):find("can't find", 1, true), "no match");
    say("!sr quoted");
    equals(items(Host, "Walk"), "103", "one match is reserved");
    say("!sr clear");
    say("!sr thunderfury");
    equals(items(Host, "Walk"), "104", "a full name beats longer ones");
    say("!sr clear");
    say("!sr helm of testing");
    equals(items(Host, "Walk"), "101", "items sharing a name are one match");
    say("!sr clear");
    say("!sr of testing");
    equals(items(Host, "Walk"), "", "several matches change nothing");
    check(contains(Whispers, "1: " .. itemLink(100) .. ", 2: " .. itemLink(101)), "they're listed, one per name");
    say("!sr 1");
    equals(items(Host, "Walk"), "100", "picked");
    check(say("!sr 1"):find("isn't on a list", 1, true), "a list works once");
    say("!sr of testing");
    say("!sr 2");
    equals(items(Host, "Walk"), "100,101", "and adds too");
    check(say("!sr cloak"):find("Not listed?", 1, true), "more than 5");
    check(not contains(Whispers, "6: "), "only 5 are listed");
    equals(items(Host, "Walk"), "100,101", "still unchanged");
    now = now + 400;
    check(say("!sr 1"):find("isn't on a list", 1, true), "expired");
    say("!sr clear");
    say("!sr 100");
    equals(items(Host, "Walk"), "100", "item ID");
    check(say("!sr 424242"):find("doesn't exist", 1, true), "unknown ID");
    isItemDataLoaded = false;
    check(say("!sr thunderfury"):find("can't search by name", 1, true), "no item data");

    check(say("!sr " .. itemLink(100), "Stranger"):find("not in the host's group", 1, true), "strangers can't reserve");
    Eve.Session:handleWhisper("!sr " .. itemLink(101), "Walk-Realm");
    check(lastWhisper():find("Whisper Host to", 1, true), "others name the host");
    Eve.Session:handleWhisper("!sr", "Walk-Realm");
    advance(1);
    check(contains(Whispers, "You reserved " .. itemLink(100)), "but can tell what's reserved");

    Host.Session:lock();
    say("!sr " .. itemLink(101));
    check(contains(Whispers, "Soft-reserves are locked"), "locked");
    equals(items(Host, "Walk"), "100", "unchanged");

    -- Without scanned item data the real search finds names in the curated loot
    Host = raid();
    local Manager = Host.GL.ItemDataManager;
    Manager.search, Manager.isReady = Host.realSearch, Host.realIsReady;
    Host.GL.LootTables = {
        hasLoot = function () return true; end,
        whenLoaded = function (_, callback) callback(); end,
        names = function () return { [100] = ITEMS[100][1], [101] = ITEMS[101][1], }; end,
    };
    Host.Session:start({ maxReserves = 2, maxPerItem = 1, });
    advance(1);
    check(contains(Chat, "whisper me !sr followed by an item name or link"), "curated loot is enough to offer names");
    say("!sr " .. ITEMS[100][1]:lower());
    equals(items(Host, "Walk"), "100", "a whispered name is reserved");

    -- Amounts
    Host = raid();
    isItemDataLoaded = false;
    Host.Session:start({ maxReserves = 4, maxPerItem = 3, });
    advance(1);
    check(contains(Chat, "whisper me !sr followed by an item link"), "without item data only links are mentioned");
    isItemDataLoaded = true;
    local function reserved(text)
        say("!sr clear");
        say(text);

        return items(Host, "Walk");
    end
    equals(reserved("!sr sword of testing x3"), "100,100,100", "name x3");
    equals(reserved("!sr 2x Sword of Testing"), "100,100", "2x name");
    equals(reserved("!sr sword of testing (2x)"), "100,100", "like we list them");
    equals(reserved("!sr 100 X2"), "100,100", "ID");
    equals(reserved("!sr " .. itemLink(100) .. "x2"), "100,100", "link");
    equals(reserved("!sr " .. itemLink(100) .. " x2 " .. itemLink(101)), "100,100,101", "each link has its own");
    equals(reserved("!sr " .. itemLink(100) .. " 2x " .. itemLink(101)), "100,101,101", "in front of a link");
    equals(reserved("!sr |cnIQ4:|Hitem:101::::|h[Helm |A:Star:1:1|a]|h|r 2x"), "101,101", "links with a named color and an icon");
    check(lastWhisper():find("Put x2 behind an item", 1, true), "explained");
    say("!sr helm of testing x3");
    equals(items(Host, "Walk"), "101,101,101", "it's the total");
    say("!sr helm of testing x1");
    equals(items(Host, "Walk"), "101", "so it can go down");
    say("!sr helm of testing");
    equals(items(Host, "Walk"), "101,101", "without one it's one more");
    say("!sr " .. itemLink(102) .. " x0");
    equals(items(Host, "Walk"), "", "x0 removes it, by name");
    check(say("!sr sword of testing x4"):find("same item 3 times at most", 1, true), "within the rules");
    check(say("!sr sword of testing x99999999999"):find("at most", 1, true), "however high");
    say("!sr cloak x2");
    say("!sr 1");
    equals(items(Host, "Walk"), "200,200", "remembered while picking");

    -- Giving up more than one
    say("!sr clear");
    say("!sr " .. itemLink(100) .. " x2 " .. itemLink(101) .. itemLink(103));
    say("!sr thunderfury x2");
    check(contains(Whispers, "1: " .. itemLink(100) .. " (2x), 2: " .. itemLink(101) .. ", 3: " .. itemLink(103)), "shows how many they have");
    say("!sr 1");
    equals(items(Host, "Walk"), "100,100,101,103", "still one short");
    say("!sr 3");
    equals(items(Host, "Walk"), "100,101,104,104", "replaced one of each");
    check(contains(Whispers, "You reserved " .. itemLink(100) .. ", " .. itemLink(101) .. ", " .. itemLink(104) .. " (2x)"), "it's clear which item (2x) is for");
    Host.Session:lock();
    Host.Session:edit("Walk", { 101, 103, 104, 104, 105, });
    advance(6);
    check(contains(Chat, "Removed: " .. itemLink(100) .. " Added: " .. itemLink(103) .. ", " .. itemLink(105)), "same in group chat");

    -- An imported list without a session works like it always did
    Host, Bob = raid();
    Host.SoftRes:import(encode(Host, sheet()), true);
    advance(1);
    say("!sr " .. itemLink(104), "Eve");
    equals(items(Host, "Eve"), "100", "can't be changed");
    check(lastWhisper():find("add the rest on softres.it", 1, true), "with the softres.it hint");
end

--[[ ITEMS SHARING A NAME ]]

do
    -- 101 is on the list, 102 drops
    local Host, Bob = raid();
    Host.SoftRes:import(encode(Host, sheet()), true);
    advance(1);
    check(Bob.SoftRes:idIsReserved(102) and Bob.SoftRes:itemIDIsReservedByPlayer(102, "Bob"), "an imported reserve counts for both");
    equals(Bob.SoftRes:byItemID(102)[1], "bob", "tooltips list the player");
    equals(#Bob.SoftRes:byItemID(102), 1, "once");
    equals(Bob.SoftRes:playerReservesOnItem(102, "bob"), 1, "rolls count it");
    check(not Bob.SoftRes:itemIDIsReservedByPlayer(102, "eve") and not Bob.SoftRes:idIsReserved(103), "nobody else, nothing else");

    Host.Session:edit("Walk", { 102, });
    Host.Session:edit("Bob", { 100, });
    advance(6);
    check(Bob.SoftRes:itemWasAdded(101, "walk"), "changes: added");
    equals(Bob.SoftRes:playersWhoLostItem(102)[1], "bob", "and removed");

    -- Linked items still count
    ITEMS[108] = { "Other Faction's Helm", 80, "INVTYPE_HEAD", };
    Host.GL.Data.ItemLinks["108"] = { 102, };
    check(Host.SoftRes:itemIDIsReservedByPlayer(108, "walk"), "linked items have another name");
    ITEMS[108] = nil;

    -- Hard-reserves keep their details
    Host, Bob = raid();
    Host.SoftRes:import(encode(Host, sheet({ hardreserves = { { id = 102, ["for"] = "bank", note = "Sorry", }, }, })), true);
    check(Host.SoftRes:IDIsHardReserved(101), "hard-reserved by name");
    equals(table.concat({ Host.SoftRes:getHardReserveDetailsByID(101) }, ","), "Bank,Sorry", "for whom and why");

    -- Rules
    Host, Bob = raid();
    Host.Session:start({ maxReserves = 3, maxPerItem = 1, });
    advance(1);
    equals(select(2, reserve(Bob, { 101, 102, })), "perItem", "both is reserving it twice");
    equals((reserve(Bob, { 102, })), true, "one is fine");
    equals((reserve(Bob, { 101, })), true, "so is swapping them");

    -- Names that aren't loaded yet work as soon as they are
    local GetItemInfo = Host.GL.GetItemInfo;
    Host.GL.GetItemInfo = function () end;
    Host.SoftRes:materializeData();
    check(Host.SoftRes:itemIDIsReservedByPlayer(101, "bob") and not Host.SoftRes:itemIDIsReservedByPlayer(102, "bob"), "without names only the item itself");
    Host.GL.GetItemInfo = GetItemInfo;
    check(Host.SoftRes:itemIDIsReservedByPlayer(102, "bob"), "with names both");
end

--[[ SOFTRES BONUSES ]]

do
    local Host = raid();
    local GL = Host.GL;
    Host.SoftRes:import(encode(Host, sheet()), true);

    GL.BoostedRolls = {
        MaterializedData = { DetailsByPlayerName = { bob = { points = 100, ItemBonuses = { [101] = 20, [104] = 30, }, }, }, },
        enabled = function () return true; end,
        hasPoints = function (_, name) return name == "bob"; end,
        normalizedName = function (_, name) return name; end,
        importedFromSoftres = function () return true; end,
        deletePoints = function () Host.deletedPoints = true; end,
        softresRollOptionForRange = function () end,
    };
    GL.Interface.BoostedRolls = { Overview = { refreshTable = function () end, }, };
    GL.DB.BoostedRolls = { ItemBonuses = { bob = { [101] = 20, [104] = 30, }, }, MetaData = { uuid = "x", }, };
    for _, method in ipairs({ "boostedItemID", "itemBoost", "itemBonusOnWin", "softresRollOptions", "consumeSoftresBonus", }) do
        loadFunction("Classes/BoostedRolls.lua", "function BoostedRolls:" .. method, GL, "local BoostedRolls, DB, SOFTRES_BASE_POINTS = GL.BoostedRolls, GL.DB, 100; ");
    end

    equals(GL.BoostedRolls:itemBonusOnWin("bob", 102), 20, "the bonus counts for both items");
    equals(GL.BoostedRolls:itemBonusOnWin("bob", 104), 0, "not for one that isn't reserved");
    equals(GL.BoostedRolls:itemBoost("bob", 102), 0, "it isn't a manual boost");
    equals(GL.BoostedRolls:softresRollOptions("bob", 102)[1].points, 120, "with its own roll button");
    local _, Consumed = GL.BoostedRolls:consumeSoftresBonus("bob", 102, 1, 100, true);
    equals(Consumed.itemID .. "/" .. Consumed.itemBonus, "101/20", "winning uses up the right one");
    equals(GL.DB.BoostedRolls.ItemBonuses.bob[101], nil, "for good");
    check(Host.deletedPoints, "nothing usable is left");
end

-- Awarding finds the winner's own roll, its range tells which bonus they used
do
    local Host = raid();
    local GL = Host.GL;
    local used;

    _G.IsShiftKeyDown = function () return false; end;
    GL.BoostedRolls = {
        importedFromSoftres = function () return true; end,
        itemBonusOnWin = function () return 0; end,
        payForAward = function () end,
        consumeOnWin = function (_, player, itemID, _, low, high)
            used = ("%s %s %s-%s"):format(player, itemID, tostring(low), tostring(high));
            return {};
        end,
    };
    GL.AwardedLoot = { addWinner = function () end, };
    GL.LootCouncil = { awardDetails = function () end, endSession = function () end, };
    GL.MasterLooterUI = { closeReopenMasterLooterUIButton = function () end, };
    GL.Interface.Dialogs.AwardDialog = {
        open = function (_, Dialog) Dialog.OnYes(); end,
        offSpec = function () return false; end,
        plusOne = function () return false; end,
        boostedRollCost = function () end,
        usesItemBoost = function () return false; end,
    };

    -- Players from our own realm are stored without it
    GL.RollOff = { CurrentRollOff = { Rolls = {
        { player = "Bob", classification = "BR", min = 6, max = 105, },
        { player = "Zoe-Other", classification = "BR", min = 26, max = 125, },
        { player = "Eve", classification = "MS", min = 1, max = 100, },
    }, }, };
    loadFunction("Classes/RollOff.lua", "function RollOff:award", GL, "local L, RollOff = Gargul_L, GL.RollOff; ");

    local function award(winner)
        used = nil;
        GL.RollOff:award(winner, itemLink(100), { "BR", false, false, false, false, });

        return used;
    end

    equals(award("Bob"), "Bob-Realm 100 6-105", "a winner from our own realm");
    equals(award("Zoe-Other"), "Zoe-Other 100 26-125", "a winner from another realm");
    equals(award("Eve"), "Eve-Realm 100 nil-nil", "someone without a boosted roll");
end

--[[ CSV ]]

do
    local Host = raid();
    Host.Session:start({ maxReserves = 3, maxPerItem = 2, });
    Host.Session:edit("Bob", { 100, 100, 103, });
    Host.Session:lock();
    Host.Session:edit("Bob", { 100, 100, 101, });
    Host.DB.AwardHistory = {
        a = { softresID = Host.DB.SoftRes.MetaData.id, awardedTo = "Bob-Realm", itemID = 100, BRCost = 4, },
        b = { softresID = "other", awardedTo = "Bob-Realm", itemID = 101, },
        c = { softresID = Host.DB.SoftRes.MetaData.id, awardedTo = "Bob-Realm", itemID = 102, },
    };
    Host.SoftRes:exportSession();
    advance(1);

    local Lines = {};
    for line in (Host.export or ""):gmatch("[^\n]+") do
        table.insert(Lines, line);
    end
    equals(#Lines, 4, "a header and three items");
    equals(Lines[1], "player,class,itemID,item,reserved,won,bonusUsed,changed", "header");
    equals(Lines[2], "Bob,priest,100,Sword of Testing,2,1,4,", "won with bonus");
    equals(Lines[3], "Bob,priest,101,Helm of Testing,1,1,0,added", "added, won the other one with that name");
    equals(Lines[4], "Bob,priest,103,\"Ring, \"\"Quoted\"\"\",0,0,0,removed", "removed, with quotes");
end

--[[ SOFTRES.IT EXPORT ]]

-- The game's own encoders
_G.Enum = _G.Enum or {};
_G.Enum.CompressionMethod, _G.Enum.Base64Variant = { Zlib = 1, }, { Standard = 0, };

--- A client that awarded loot during two softres.it raids and one of its own
local function exporter()
    local Client = raid();
    local GL = Client.GL;
    local Values = { ["ExportingLoot.format"] = 8, };

    _G.C_EncodingUtil = {
        SerializeJSON = function (Data) return GL.JSON:encode(Data); end,
        CompressString = function (text) return (LibStub("LibDeflate"):CompressZlib(text)); end,
        EncodeBase64 = function (text) return GL.Base64.encode(text); end,
    };
    GL.Data.Constants.ExportFormats = { TMB = 1, DFTUS = 2, DFTEU = 3, Custom = 4, TMBWithRealm = 5, JSON = 6, RRobin = 7, Softres = 8, };
    GL.Settings.get = function (_, key, default)
        if (Values[key] ~= nil) then
            return Values[key];
        end

        return default;
    end;
    GL.Settings.set = function (_, key, value) Values[key] = value; end;
    GL.Interface.Dialogs.HyperlinkDialog = { open = function (_, Dialog) Client.hyperlink = Dialog.hyperlink; end, };
    load("Classes/Exporter.lua", GL);

    local function award(key, id, timestamp, softresID, Extra)
        local Award = { checksum = key, itemID = id, itemLink = itemLink(id), awardedTo = "Bob-Realm", awardedBy = "Host-Realm", timestamp = timestamp, softresID = softresID, received = true, };
        for field, value in pairs(Extra or {}) do
            Award[field] = value;
        end
        Client.DB.AwardHistory[key] = Award;
    end

    -- Noon, so no timezone moves them to another day
    local first = os.time({ year = 2026, month = 12, day = 1, hour = 12, });
    award("a", 100, first, "abc123", { Rolls = { { amount = 5, player = "Bob", time = first, }, }, });
    award("b", 101, first + 86400, "abc123", { OS = true, });
    award("c", 104, first + 86400, "other");
    award("d", 105, first + 86400, "gargul-1");
    award("e", 103, first + 172800, nil);

    local Days = {};
    for index = 0, 2 do
        Days[index + 1] = os.date("%Y-%m-%d", first + index * 86400);
    end

    return Client, Days, Values;
end

local function decode(Client, text)
    return Client.GL.JSON:decode((LibStub("LibDeflate"):DecompressZlib(Client.GL.Base64.decode(text))));
end

local function export(Client, Dates)
    local result, amount;
    Client.GL.Exporter:exportString(Dates, function (text, count) result, amount = text, count; end);

    return result ~= "" and decode(Client, result) or nil, amount;
end

do
    local Host, Days, Values = exporter();
    local GL = Host.GL;

    -- "bobb" is Bob
    Values["SoftRes.fixPlayerNames"] = true;
    local Data = sheet();
    Data.softreserves[1].name = "bobb";
    Host.SoftRes:import(encode(Host, Data), false);
    equals(Host.DB.SoftRes.MetaData.playerMap.bobb, "bob", "the name is fixed on import");

    Host.SoftRes:exportSession();
    local FromSession = decode(Host, Host.hyperlink);
    equals(FromSession.ID, "abc123", "/gl sr exports its raid");
    equals(#FromSession.data, 2, "with everything awarded in it");
    equals(FromSession.playerMap.bobb, "bob", "and the fixed name");

    Host.SoftRes:clear();
    local Cleared, amount = export(Host, { [Days[1]] = true, });
    equals(Cleared.ID, "abc123", "/gl export still knows the raid");
    equals(amount, 2, "all of it, also what's on another date or for offspec");
    equals(Cleared.data[1].itemID .. "/" .. Cleared.data[2].itemID, "100/101", "oldest first");
    equals(Cleared.data[1].rolls[1].amount, 5, "with the rolls");
    equals(Cleared.checksum, FromSession.checksum, "the same export");
    equals(Cleared.playerMap.bobb, "bob", "the fixed name survives a clear");

    -- More than one raid on a date
    local Raid, Raids = GL.Exporter:pickedSoftresRaid({ [Days[2]] = true, });
    equals(#Raids, 2, "raids we made up an ID for aren't listed");
    equals(Raid.id, "abc123", "the first one is picked");
    GL.Exporter.softresID = "other";
    equals(export(Host, { [Days[2]] = true, }).ID, "other", "until you pick another");
    equals(GL.Exporter:exportCount({ [Days[2]] = true, }), 1, "the button counts that one");
    equals(export(Host, { [Days[1]] = true, }).ID, "abc123", "a raid that isn't on the date is ignored");
    equals(select(2, export(Host, { [Days[3]] = true, })), 0, "nothing without a softres.it raid");

    -- Importing it again without the group, or another raid
    Values["SoftRes.fixPlayerNames"] = false;
    Host.SoftRes:import(encode(Host, Data), false);
    equals(export(Host, { [Days[1]] = true, }).playerMap.bobb, "bob", "importing it again without fixes keeps them");
    Host = relog(Host);
    equals(Host.SoftRes:playerMapFor("abc123").bobb, "bob", "also after a relog");

    -- With only part of the group there
    Host.DB.SoftRes.MetaData.playerMap = { evee = "eve", };
    Host.SoftRes:rememberPlayerMap();
    Host.SoftRes:clear();
    equals(Host.SoftRes:playerMapFor("abc123").bobb, "bob", "fixing other names keeps the earlier ones");
    equals(Host.SoftRes:playerMapFor("abc123").evee, "eve", "and adds the new ones");

    -- Raids that can't be exported anymore are forgotten
    Host.DB.AwardHistory = {};
    Host.DB.SoftRes.MetaData = { id = "new", playerMap = { evee = "eve", }, };
    Host.SoftRes:rememberPlayerMap();
    equals(Host.SoftRes:playerMapFor("abc123").bobb, nil, "forgotten with its awards");
    equals(Host.SoftRes:playerMapFor("new").evee, "eve", "the new one isn't");
end

-- A list imported before this existed only has its fixes in the list itself
do
    local Host = exporter();
    Host.SoftRes:import(encode(Host, sheet()), false);
    Host.DB.SoftRes.MetaData.playerMap = { bobb = "bob", };
    Host = relog(Host);
    Host.SoftRes:clear();
    equals(Host.SoftRes:playerMapFor("abc123").bobb, "bob", "remembered at login");
end

--[[ WINDOWS ]]

--- Load the real windows for a player
local function addWindows(Client)
    local GL = Client.GL;
    local Listeners = {};

    Frames.start(ROOT, GL);
    for _, path in ipairs({
        "UI/Widgets/Chip.lua", "UI/Widgets/Card.lua", "UI/Widgets/ItemIcon.lua", "UI/Widgets/ProgressBar.lua",
        "Interface/SoftRes/Importer.lua", "Interface/SoftRes/Overview.lua", "Interface/SoftRes/Reserve.lua", "Interface/SoftRes/StartSession.lua",
    }) do
        load(path, GL);
    end

    GL.Events.register = function (_, listener, event, func) Listeners[listener] = { event = event, func = func, }; end;
    GL.Events.unregister = function (_, listener) Listeners[listener] = nil; end;
    GL.Events.fire = function (_, event)
        for _, Listener in pairs(copy(Listeners)) do
            if (Listener.event == event) then Listener.func(); end
        end
    end;
    GL.Interface.ItemPicker.attach = function (_, Input, Options)
        Input.pick = Options.onSelect;

        return { release = function () end, };
    end;
    GL.Interface.Dialogs.ConfirmWithSingleInputDialog = { open = function (_, Dialog) table.insert(Client.Questions, Dialog); end, };
    GL.Settings.set = function () end;
    GL.getCachedItem = function (_, id) return { link = itemLink(tonumber(id)), name = ITEMS[tonumber(id)][1], }; end;
    GL.classHexColor = function () return "FFFFFF"; end;
    GL.RaidGroups = { missing = function () return {}; end, };
    GL.BoostedRolls.enabled = function () return false; end;
    GL.User.groupMembers = function ()
        local Members = {};
        for _, fqn in ipairs(Group) do
            table.insert(Members, { name = fqn:match("^[^%-]+"), class = "mage", });
        end

        return Members;
    end;

    return GL.Interface.SoftRes;
end

-- The export next to the award history
do
    local Host, Days, Values = exporter();
    addWindows(Host);
    local GL = Host.GL;
    local refreshed = 0;

    GL.Settings.set = function (_, key, value) Values[key] = value; end;
    GL.Interface.Award = { Overview = {
        Selected = { [Days[2]] = true, },
        Window = GL.UI.Window("History"),
        refreshFooter = function () refreshed = refreshed + 1; end,
    }, };
    load("Interface/Award/Export.lua", GL);
    local Export = GL.Interface.Award.Export;

    Export:open();
    check(Export.Softres:IsShown(), "pick a raid");
    check(not Export.IncludeOptions:IsShown(), "without options that do nothing");
    equals(#Export.SoftresRaid.Options, 2, "both raids of that date");
    equals(Export.SoftresRaid.Options[1].text, ("%s - %s  ·  abc123"):format(Days[1], Days[2]), "with the dates it took");
    equals(Export.SoftresRaid:getValue(), "abc123", "one is picked");
    equals(decode(Host, Export.Output:getText()).ID, "abc123", "and exported");

    Export.SoftresRaid:choose("other");
    equals(decode(Host, Export.Output:getText()).ID, "other", "picking another exports that one");
    equals(refreshed, 1, "and updates the export button");

    GL.Interface.Award.Overview.Selected = { [Days[3]] = true, };
    Export:refresh();
    check(not Export.Softres:IsShown(), "nothing to pick");
    equals(Export.Output:getText(), "", "or to export");

    Values["ExportingLoot.format"] = 6;
    Export:refreshControls();
    Export:refresh();
    check(Export.IncludeOptions:IsShown() and not Export.Softres:IsShown(), "other formats have their options back");
    check(Export.Output:getText() ~= "", "and their export");
end

do
    local Host, Bob = raid();
    local HostUI, BobUI = addWindows(Host), addWindows(Bob);
    local Overview, Reserve = HostUI.Overview, BobUI.Reserve;

    -- Start one from the importer
    Host.SoftRes:draw();
    check(HostUI.Importer.isVisible and HostUI.Importer.StartButton:IsEnabled(), "without a list you can start a session");
    HostUI.StartSession:open();
    check(HostUI.StartSession.isVisible, "the dialog opens");
    HostUI.StartSession.Minutes:value(10);
    HostUI.StartSession:save();
    advance(1);
    check(not HostUI.StartSession.isVisible and not HostUI.Importer.isVisible, "both close");
    check(Overview.isVisible, "the overview opens without any reserves");
    check(Overview.LockButton:IsShown() and not Overview.StartButton:IsShown() and not Overview.Warning:IsShown(), "with a lock button");
    check(Overview.SessionText:getText():find("Soft-reserves are open, 9:59 left", 1, true), "and the time left");
    equals(#Host.ScanQuestions, 1, "the host is asked to scan item data");
    check(Host.ScanQuestions[1]:find("whisper", 1, true) and Host.Session:isOpen(), "for whispered names, the session is open already");
    equals(#Bob.ScanQuestions, 0, "players aren't asked");
    advance(60);
    check(Overview.SessionText:getText():find("8:59 left", 1, true), "which counts down");

    -- Change the rules while it's open
    Overview.RulesButton:Click();
    equals(HostUI.StartSession.SaveButton:getText(), "Save", "the same dialog changes the rules");
    equals(HostUI.StartSession.MaxReserves:getValue(), 2, "filled in");
    equals(HostUI.StartSession.Minutes.Label:GetText(), "Don't change", "the timer is left alone");
    local endsAt = Host.Session:current().endsAt;
    HostUI.StartSession.MaxReserves:value(3);
    HostUI.StartSession.Note:text("New note");
    HostUI.StartSession:save();
    advance(1);
    equals(Bob.Session:current().maxReserves, 3, "Bob has the new limit");
    equals(Bob.Session:current().note, "New note", "and note");
    equals(Bob.Session:current().endsAt, endsAt, "with the same timer");
    equals(#Bob.Alerts, 1, "without another alert");
    equals(Chat[#Chat].text, "I changed the soft-reserve rules: 3 per player, max 1 of the same item", "chat knows");
    Host.GL.ItemDataManager._scanOffered = false;
    Overview.RulesButton:Click();
    HostUI.StartSession:save();
    advance(1);
    equals(#Host.ScanQuestions, 1, "changing the rules doesn't ask to scan");
    Host.Session:changeRules({ maxReserves = 2, maxPerItem = 1, minutes = 5, });
    advance(1);
    equals(Chat[#Chat].text, "Soft-reserves close in 5 minutes", "a new timer is announced");
    check(not Bob.Session:changeRules({ maxReserves = 9, }), "only the host can");

    -- Bob reserves
    Bob.SoftRes:draw();
    advance(1);
    check(Reserve.isVisible and not BobUI.Overview.isVisible, "players get their own reserves");
    Reserve.ItemInput.pick(100);
    equals(Reserve.Status:getText(), "Saving...", "asks the host");
    advance(4);
    equals(Reserve.Status:getText(), "Saved", "saved");
    equals(#Reserve.List.Items, 1, "listed");
    equals(Reserve.UsedChip.Label:GetText(), "1/2", "counted");
    Reserve.ItemInput.pick(100);
    equals(Reserve.Status:getText(), "You can reserve the same item 1 times at most", "refused");
    Reserve:remove(1);
    advance(4);
    equals(#Reserve.List.Items, 0, "removed");
    Reserve.ItemInput.pick(101);
    advance(4);

    -- The host sees it and changes it after the lock
    Overview:select("bob");
    equals(#Overview.DetailList.Items, 1, "the host sees Bob's item");
    Overview.LockButton:Click();
    advance(1);
    check(not Overview.LockButton:IsShown() and Overview.UnlockButton:IsShown(), "locked");
    check(not Reserve.ItemInput:IsShown(), "Bob can't add items anymore");

    -- Unlocking asks for the rules
    Overview.UnlockButton:Click();
    check(Host.Session:current().locked, "nothing happens until they're confirmed");
    equals(HostUI.StartSession.SaveButton:getText(), "Unlock", "that's what the button says");
    HostUI.StartSession.Hide:checked(true);
    HostUI.StartSession.MaxReserves:value(4);
    HostUI.StartSession:save();
    advance(1);
    check(Bob.Session:isOpen() and Bob.Session:isHidden(), "open again, hidden this time");
    equals(#Host.ScanQuestions, 2, "unlocking asks to scan");
    Host.Session:lock();
    advance(1);
    Overview.UnlockButton:Click();
    HostUI.StartSession:save();
    advance(1);
    equals(#Host.ScanQuestions, 2, "once per play session");
    for _, state in ipairs({ "hasScanned", "isScanning", }) do
        Host.GL.ItemDataManager._scanOffered = false;
        Host[state] = true;
        check(not Host.GL.ItemDataManager:offerScan(), ("not asked when %s"):format(state));
        Host[state] = nil;
    end
    equals(#Host.ScanQuestions, 2, "not after a scan or while scanning");
    Host.GL.ItemDataManager._scanOffered = true;
    equals(Bob.Session:current().maxReserves, 4, "with new rules");
    equals(Bob.Session:secondsLeft(), 0, "without the old timer");
    equals(items(Bob, "Bob"), "101", "Bob keeps his reserves");
    Host.Session:changeRules({ maxReserves = 2, maxPerItem = 1, });
    Overview.LockButton:Click();
    advance(1);
    Overview.ItemInput.pick(104);
    advance(1);
    check(Overview.Warning:IsShown() and Overview.WarningText:getText():find("after the session was locked, for 1 players", 1, true), "a warning");
    equals(Overview.DetailList.Items[2].state, "added", "marked as added");
    Overview:removeItem(101);
    advance(1);
    equals(Overview.DetailList.Items[2].state, "removed", "marked as removed");
    advance(5);

    -- Everyone gets to see that
    BobUI.Overview:openChanges();
    advance(1);
    check(BobUI.Overview.Warning:IsShown(), "Bob gets the warning too");
    equals(BobUI.Overview.mode, "changes", "and the changes");
    equals(#BobUI.Overview.DetailList.Items, 2, "both of them");
    check(not BobUI.Overview.ItemInput:IsShown() and not BobUI.Overview.UnlockButton:IsShown(), "without buttons to edit");
    equals(BobUI.Overview.DetailList.Items[1].action, nil, "or remove");

    -- Items sharing a name share a row
    Host.Session:edit("Eve", { 101, });
    Host.Session:edit("Walk", { 102, });
    local Shared = {};
    for _, Row in ipairs(Overview:itemRows()) do
        Shared[Row.itemID] = Row.amount;
    end
    equals(Shared[101], 2, "reserved by two players");
    equals(Shared[102], nil, "in one row");

    -- Someone who isn't here
    Overview:addPlayer();
    Host.Questions[#Host.Questions].OnYes("Stranger");
    Overview.ItemInput.pick(105);
    advance(1);
    equals(items(Host, "Stranger"), "105", "added by name");

    Host.SoftRes:clear();
    advance(1);
    check(not Reserve.isVisible, "clearing closes the reserve window");
end

do
    local Host, _, Eve = raid();
    local EveUI = addWindows(Eve);

    -- Taking over an open session asks to scan, a locked one doesn't
    for _, locked in ipairs({ false, true, }) do
        Host.isOffline = false;
        Host.Session:start({ maxReserves = 2, maxPerItem = 1, minutes = 10, });
        advance(1);
        if (locked) then
            Host.Session:lock();
            advance(1);
        end

        Host.isOffline = true;
        Eve.GL.ItemDataManager._scanOffered = false;
        EveUI.Overview:draw();
        advance(1);
        EveUI.Overview.TakeOverButton:Click();
        Eve.Questions[#Eve.Questions].OnYes();
        advance(1);
        check(Eve.Session:isHost(), "Eve took over");
        equals(#Eve.ScanQuestions, 1, locked and "not asked for a locked session" or "asked to scan for an open session");
        Host.SoftRes:clear();
        Eve.SoftRes:clear();
        advance(1);
    end
end

-- The import button, and leaving the host's group
do
    local Host, Bob, Eve = raid();
    local HostUI, BobUI = addWindows(Host), addWindows(Bob);
    Eve.Session:start({ maxReserves = 2, maxPerItem = 1, hideReserves = true, });
    advance(1);

    Bob.SoftRes:draw();
    check(BobUI.Reserve.isVisible and not BobUI.Reserve.LeaderRow:IsShown(), "players can't import over a session");
    Host.SoftRes:draw();
    check(HostUI.Reserve.LeaderRow:IsShown(), "the leader can, also when it's hidden");
    check(not HostUI.Reserve.TakeOverButton:IsShown(), "but not take it over");
    HostUI.Reserve.ImportButton:Click();
    check(HostUI.Importer.isVisible and not HostUI.Reserve.isVisible, "with the importer");
    check(HostUI.Importer.StartButton:IsShown(), "or a new session");
    HostUI.Importer.Input:text(encode(Host, sheet()));
    HostUI.Importer:import();
    Host.Questions[1].OnYes();
    advance(2);
    check(not HostUI.Importer.isVisible and HostUI.Overview.isVisible, "then the overview opens");
    check(not HostUI.Overview.ImportButton:IsShown(), "with nothing to replace");
    check(not BobUI.Reserve.isVisible, "Bob's window closes");
    equals(items(Bob, "Bob"), "100,101", "he has the list");

    -- A visible one
    Host.SoftRes:clear();
    Eve.SoftRes:clear();
    Bob.SoftRes:clear();
    Eve.Session:start({ maxReserves = 2, maxPerItem = 1, });
    advance(1);
    HostUI.Overview:draw();
    check(HostUI.Overview.ImportButton:IsShown() and HostUI.Overview.TakeOverButton:IsShown(), "the overview has both");
    HostUI.Overview:close();

    -- Taking over from the leader's own reserves
    reserve(Bob, { 100, });
    Host.SoftRes:draw();
    advance(1);
    check(HostUI.Reserve.LeaderRow:IsShown() and HostUI.Reserve.TakeOverButton:IsShown(), "so does the reserve window");
    Host.Questions = {};
    HostUI.Reserve.TakeOverButton:Click();
    check(#Host.Questions == 1 and not Host.Session:isHost(), "asks first");
    Host.Questions[1].OnYes();
    advance(1);
    check(Host.Session:isHost() and not Eve.Session:isHost(), "the leader runs it");
    equals(items(Host, "Bob"), "100", "nothing is lost");
    check(not HostUI.Reserve.isVisible and HostUI.Overview.LockButton:IsShown() and HostUI.Overview.isVisible, "the overview opens");

    -- An assistant isn't bothered with it while reserving
    local EveUI = addWindows(Eve);
    Eve.SoftRes:draw();
    advance(1);
    check(EveUI.Reserve.isVisible and not EveUI.Reserve.LeaderRow:IsShown() and Eve.Session:canTakeOver(), "only in the overview");
    EveUI.Reserve:close();
    for _, Client in ipairs({ Host, Eve, Bob, }) do
        Client.SoftRes:clear();
    end
    Eve.Session:start({ maxReserves = 2, maxPerItem = 1, });
    advance(1);
    HostUI.Overview:draw();

    -- A new session in its place
    Host.Questions = {};
    HostUI.Overview.ImportButton:Click();
    HostUI.Importer.StartButton:Click();
    check(HostUI.StartSession.isVisible, "the rules come first");
    equals(HostUI.StartSession.SaveButton:getText(), "Start session", "for a new one");
    HostUI.StartSession.MaxReserves:value(1);
    HostUI.StartSession:save();
    equals(#Host.Questions, 1, "asks once");
    check(Host.Questions[1].question:find("ends the session of Eve", 1, true), "about Eve's session");
    check(Eve.Session:isOpen() and HostUI.StartSession.isVisible, "nothing happened yet");
    Host.Questions[1].OnYes();
    advance(2);
    check(Host.Session:isHost() and not Eve.Session:isHost(), "the leader has a new one");
    equals(Bob.Session:current().maxReserves, 1, "with his rules");
    check(not HostUI.StartSession.isVisible and not HostUI.Importer.isVisible and HostUI.Overview.isVisible, "the overview opens");
    HostUI.Importer:draw();
    check(not HostUI.Importer.StartButton:IsShown(), "your own session has to be closed first");
    HostUI.Importer:close();

    Bob.SoftRes:draw();
    check(BobUI.Reserve.isVisible, "Bob can reserve");
    Group = {};
    Bob.GL.Events:fire("GL.GROUP_ROSTER_UPDATE_THROTTLED");
    advance(1);
    check(not BobUI.Reserve.isVisible, "until he leaves the group");
    Bob.SoftRes:draw();
    advance(1);
    check(not BobUI.Reserve.isVisible and BobUI.Overview.isVisible, "then he gets the overview");
    check(not BobUI.Overview.ReserveButton:IsShown() and not BobUI.Overview.OpenChip:IsShown(), "which isn't open for him");
    check(BobUI.Overview.ImportButton:IsShown(), "and can be replaced");
end

--[[ TAKING OVER FROM A HOST WHO'S STILL HERE ]]

do
    local function start()
        local Host, Bob, Eve = raid();
        Eve.Session:start({ maxReserves = 2, maxPerItem = 1, });
        advance(30);

        return Host, Bob, Eve;
    end

    local function agree(Clients, name, expected, message)
        for _, Client in ipairs(Clients) do
            equals(items(Client, name), expected, ("%s (%s)"):format(message, Client.fqn));
            equals(Client.Session:current().host, "Host-Realm", ("one host (%s)"):format(Client.fqn));
        end
    end

    -- Reserving right before, during and after it
    for _, offset in ipairs({ 0, .05, .1, .5, 1, 2, 2.9, 3, 3.1, 5, }) do
        for _, isFirst in ipairs({ true, false, }) do
            local Host, Bob, Eve = start();
            local isSaved, Why;
            local function request()
                Bob.Session:requestReserves({ 100, }, function (...) isSaved, Why = ...; end);
            end

            if (isFirst) then
                request();
                advance(offset);
                Host.Session:takeOver();
            else
                Host.Session:takeOver();
                advance(offset);
                request();
            end
            advance(30);
            check(isSaved or Why.code == "noAnswer", "saved, or told to try again");
            agree({ Host, Bob, Eve, }, "Bob", isSaved and "100" or "", "what Bob was told");
        end
    end

    -- The host is several changes ahead, one of them is newer with the leader
    local Host, Bob, Eve = start();
    Eve.Session:edit("Walk", { 104, });
    advance(5);
    Eve.Session:edit("Bob", { 100, });
    Eve.Session:edit("Eve", { 101, });
    Eve.Session:edit("Walk", {});
    Host.Session:takeOver();
    Host.Session:edit("Bob", { 105, });
    advance(30);
    agree({ Host, Bob, Eve, }, "Bob", "105", "the newest counts");
    agree({ Host, Bob, Eve, }, "Eve", "101", "an unsent change isn't lost");
    agree({ Host, Bob, Eve, }, "Walk", "", "neither is a removal");

    -- Only from the previous host, and not much later
    Host, Bob, Eve = start();
    Assists["Bob-Realm"] = true;
    Eve.Session:edit("Walk", { 104, });
    advance(5);
    Host.Session:takeOver();
    advance(5);
    local function handOver(Client)
        Client.GL.CommMessage.new({ action = CommActions.broadcastSoftResChanges, channel = "WHISPER", recipient = "Host-Realm", content = {
            id = Host.DB.SoftRes.MetaData.id, session = Host.Session:current().id, handover = true, Players = { { name = "walk", }, },
        }, }):send();
        advance(1);
    end
    handOver(Bob);
    equals(items(Host, "Walk"), "104", "others can't hand anything over");
    now = now + 120;
    handOver(Eve);
    equals(items(Host, "Walk"), "104", "nor can the previous host much later");
    now = now - 120;
    handOver(Eve);
    equals(items(Host, "Walk"), "", "but right after it they can");

    -- The previous host follows the new one
    Host.Session:changeRules({ maxReserves = 1, maxPerItem = 1, hideReserves = true, });
    advance(2);
    check(Eve.Session:isHidden() and not Eve.Session:canTakeOver(), "hidden for the previous host too");
    Host.SoftRes:clear();
    advance(2);
    equals(Eve.Session:current(), nil, "and closed");

    -- Questions that are still open when the session changes
    Host, Bob, Eve = start();
    local HostUI = addWindows(Host);
    HostUI.Overview:draw();
    HostUI.Overview.TakeOverButton:Click();
    Eve.SoftRes:clear();
    Eve.Session:start({ maxReserves = 2, maxPerItem = 1, });
    advance(2);
    Host.Questions[1].OnYes();
    check(not Host.Session:isHost(), "a new session isn't the one we were asked about");

    Assists["Bob-Realm"] = true;
    Host.Questions = {};
    Host.SoftRes:import(encode(Host, sheet()), true);
    Bob.Session:takeOver();
    advance(2);
    Host.Questions[1].OnYes();
    check(#Host.Questions == 2 and Host.Questions[2].question:find("ends the session of Bob", 1, true), "asks again for another host");
    Host.Questions[2].OnYes();
    equals(Host.DB.SoftRes.MetaData.id, "abc123", "then it's imported");
end

--[[ FORGED SENDERS ]]

do
    local source = readFile("Classes/Comm.lua");
    local condition = source:match("local remainder = .-\n%s*if (%b()) then");
    assert(condition, "sender check not found in Classes/Comm.lua");
    local isForged = assert(loadstring("local GL, ciSenderFqn, ciPlayerName = ...; local remainder = strsub(ciSenderFqn, strlen(ciPlayerName) + 1); return " .. condition));
    local GL = newClient("Host-Realm").GL;

    equals(isForged(GL, "bob-realm", "bob"), false, "same player");
    equals(isForged(GL, "bob-realm", "bob-realm"), false, "with realm");
    equals(isForged(GL, "cline gloomhaunt", "cline"), false, "with last name");
    equals(isForged(GL, "bobby-realm", "bob"), true, "Bob isn't Bobby");
    equals(isForged(GL, "eve-realm", "bob"), true, "or Eve");
end

print(("%d passed, %d failed"):format(passes, failures));
os.exit(failures == 0 and 0 or 1);
