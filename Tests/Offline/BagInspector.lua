--[[
    Offline tests for the bag check (/gl inspect), run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/BagInspector.lua

    Loads the real Classes/BagInspector.lua, Classes/ItemDataManager.lua and Gargul_ItemData with a simulated raid and
    a fake clock. Covers asking, late and missing answers, older versions, items sharing a name, lists, the chat report
    and item scans (consumables, game updates). Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

--[[ CLOCK ]]

local now = 1000;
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

-- ID = { name, quality, classID }
local ITEMS = {
    [100] = { "Flask of Testing", 1, 0, },
    [101] = { "Flask of Testing", 1, 0, },
    [102] = { "Rare Flask", 3, 0, },
    [103] = { "Gray Potion", 0, 0, },
    [104] = { "Green Sword", 2, 2, },
    [105] = { "Epic Flask Holder", 4, 4, },
    [106] = { "Elixir, 50 Charges", 2, 0, },
};
for id = 200, 220 do
    ITEMS[id] = { "Filler " .. id, 3, 4, };
end

local Members, Bags, Sent, Messages, Chat, Database;
local rendered = 0;
local Unavailable = {}; -- Items the server doesn't answer for
local clientBuild, clientInterface = "1", 16001;

local function itemLink(id)
    return ("|cffffffff|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(id, ITEMS[id][1]);
end

_G.C_Timer = { NewTimer = schedule, };
_G.GetTime = function () return now; end;
_G.strlower, _G.strupper, _G.strfind, _G.strsub, _G.strlen, _G.strmatch = string.lower, string.upper, string.find, string.sub, string.len, string.match;
_G.gsub, _G.strchar, _G.tinsert, _G.tremove = string.gsub, string.char, table.insert, table.remove;
_G.strtrim = function (value) return (tostring(value):gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.GetRealmName = function () return "Realm"; end;
_G.GetBuildInfo = function () return "1.16.1", clientBuild, "", clientInterface; end;
_G.UnitAffectingCombat = function () return false; end;
_G.GetItemInfo = function (id)
    local Item = ITEMS[tonumber(id)];
    if (Item and not Unavailable[tonumber(id)]) then
        return Item[1], itemLink(tonumber(id)), Item[2];
    end
end;
_G.GetItemInfoInstant = function (id)
    local Item = ITEMS[tonumber(id)];
    if (Item) then
        return tonumber(id), "", "", "", 1, Item[3], 0;
    end
end;
_G.CreateFrame = function ()
    return {
        RegisterEvent = function () end,
        UnregisterEvent = function () end,
        SetScript = function (self, script, func)
            self[script] = func;
            if (func and script ~= "OnEvent") then
                schedule(.01, function () func({ SetScript = function () end, }); end);
            end
        end,
    };
end;
_G.Gargul_L = setmetatable({ CHAT = setmetatable({}, { __index = function (_, key) return key; end, }), }, { __index = function (_, key) return key; end, });

--[[ GL ]]

local GL = {
    Profiler = { measure = function (_, _, func, ...) return func(...); end, },
    Data = { Constants = { Comm = { Actions = { inspectBags = 5, }, }, }, },
    DB = {
        get = function (_, key) return Database[key]; end,
        set = function (_, key, value) Database[key] = value; end,
    },
    Interface = { BagInspector = {
        open = function () GL_OPENED = true; end,
        refresh = function () rendered = rendered + 1; end,
    }, },
    User = { name = "Me", realm = "Realm", fqn = "Me-Realm", groupMembers = function () return Members; end, },
    CommMessage = { new = function (Message)
        Message.send = function (self) table.insert(Sent, self); return self; end;
        return Message;
    end, },
    LE_ITEM_CLASS_CONSUMABLE = 0,
    GetItemInfo = _G.GetItemInfo,
    GetItemInfoInstant = _G.GetItemInfoInstant,
    GetItemCount = function (id) return (Bags["Me-Realm"] or {})[id] or 0; end,
    registerForInit = function () end,
    debug = function () end,
    uuid = function () return tostring({}); end,
    sendChatMessage = function (_, text) table.insert(Chat, text); end,
    onItemLoadDo = function (_, IDs, callback)
        schedule(.1, function ()
            local Details = {};
            for _, id in pairs(IDs) do
                if (ITEMS[id] and not Unavailable[id]) then
                    table.insert(Details, { id = id, link = itemLink(id), quality = ITEMS[id][2], });
                end
            end
            callback(Details);
        end);
    end,
};
for _, kind in ipairs({ "error", "notice", "success", "warning", }) do
    GL[kind] = function (_, text) table.insert(Messages, kind .. ": " .. text); end;
end
_G.Gargul = GL;

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

local function load(path, addon, Namespace)
    assert(loadstring(readFile(path), "@" .. path))(addon or "Gargul", Namespace or GL);
end

--- Load a single method from a file whose other code needs far more of the client
local function loadFunction(path, signature, prelude)
    local body = readFile(path):match("(" .. signature:gsub("%p", "%%%0") .. "%(.-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...; " .. (prelude or "") .. body, "@" .. path))("Gargul", GL);
end

GL.Interface.ItemPicker = {};
load("Utils/Timers.lua");
load("Utils/Strings.lua");
load("Utils/PlayerNames.lua");
loadFunction("Utils/Misc.lua", "function GL:iEquals");
loadFunction("Utils/Misc.lua", "function GL:forEachGroupMember");
loadFunction("Utils/Tables.lua", "function GL:empty");
loadFunction("Utils/Items.lua", "function GL:getItemIDFromLink");
loadFunction("Interface/ItemPicker.lua", "function ItemPicker.itemIDFromInput", "local ItemPicker = GL.Interface.ItemPicker; ");
load("Classes/ItemDataManager.lua");
load("Classes/BagInspector.lua");

local BagInspector = GL.BagInspector;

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

local function equals(actual, expected, message)
    check(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
end

local function reset()
    Scheduled, Sent, Messages, Chat, Database, GL_OPENED = {}, {}, {}, {}, {}, false;
    GL.Timers = {};
    GL.User.isInGroup, GL.User.hasAssist, GL.User.isMasterLooter = true, true, false;
    Bags = { ["Me-Realm"] = { [100] = 1, [101] = 2, }, };
    Members = {
        { name = "Me", fqn = "Me-Realm", class = "mage", online = true, },
        { name = "Bob", fqn = "Bob-Realm", class = "rogue", online = true, },
        { name = "Bob", fqn = "Bob-Other", class = "druid", online = true, },
        { name = "Off", fqn = "Off-Realm", class = "priest", online = false, },
    };
    _G.Gargul_ItemData = { DB = {}, _items = { [102] = "Rare Flask", }, _consumables = { [100] = "Flask of Testing", [101] = "Flask of Testing", }, };
    BagInspector.Answers, BagInspector.WaitingUntil, BagInspector.AskedItems = {}, {}, {};
    BagInspector.AskedPlayers, BagInspector.IDsByItem = {}, {};
end

local function answer(Message, fqn, Content)
    Message.onResponse({ senderFqn = fqn, Sender = { fqn = fqn, }, content = Content, });
end

local function player(fqn)
    for _, Player in ipairs(BagInspector:players()) do
        if (Player.fqn == fqn) then
            return Player;
        end
    end
end

local function said(text)
    for _, message in ipairs(Messages) do
        if (message:find(text, 1, true)) then
            return true;
        end
    end

    return false;
end

--[[ ANSWERING ]]

do
    reset();
    local Report;
    local function ask(content)
        Report = nil;
        BagInspector:report({ content = content, respond = function (_, Result) Report = Result; end, });
    end

    ask({ "100", 101, "nope", -5, });
    equals(Report["100"], 1, "string keys come back as strings, older versions need that");
    equals(Report[101], 2, "number keys come back as numbers");
    equals(Report["nope"], nil, "junk is ignored");
    ask("100");
    equals(Report, nil, "junk content isn't answered");

    local Many = {};
    for i = 1, 500 do
        Many[i] = tostring(i);
    end
    ask(Many);
    local answered = 0;
    for _ in pairs(Report) do
        answered = answered + 1;
    end
    equals(answered, 100, "answers are capped");
end

--[[ ASKING ]]

do
    reset();
    BagInspector:add(100);
    BagInspector:add(102, 3);
    equals(player("Bob-Realm").status, "waiting", "waiting right after adding an item");
    advance(1);
    equals(#Sent, 1, "items added together are asked together");
    equals(Sent[1].channel, "GROUP", "the group is asked");
    equals(table.concat(Sent[1].content, ","), "100,101,102", "items sharing a name are asked too");
    equals(type(Sent[1].content[1]), "string", "IDs are sent as strings");

    local Me = player("Me-Realm");
    equals(Me.Counts[1], 3, "our own bags count right away, same names together");
    equals(Me.Counts[2], 0, "nothing of the second item");
    equals(Me.Short[2], true, "0 of 3 is short");

    answer(Sent[1], "Bob-Other", { ["100"] = 0, ["101"] = 4, ["102"] = 2, ["999"] = 7, });
    equals(player("Bob-Other").Counts[1], 4, "answer counted");
    equals(player("Bob-Other").Short[2], true, "2 of 3 is short");
    equals(player("Bob-Realm").status, "waiting", "a namesake from another realm isn't mixed up");
    equals(BagInspector.Answers["bob-other"][999], nil, "items we didn't ask for are ignored");
    equals(player("Off-Realm").status, "offline", "offline");

    advance(6);
    equals(player("Bob-Realm").status, "noResponse", "no answer in time");
    answer(Sent[1], "Bob-Realm", { ["100"] = "2", ["102"] = 3, });
    equals(player("Bob-Realm").status, "answered", "late answers still count");
    equals(player("Bob-Realm").isShort, false, "has everything");
    answer(Sent[1], "Bob-Realm", "broken");
    equals(player("Bob-Realm").Counts[1], 2, "broken answers change nothing");

    BagInspector:add(105);
    advance(1);
    equals(#Sent, 2, "a new item is asked");
    equals(table.concat(Sent[2].content, ","), "105", "only the new item");

    BagInspector:add(101);
    check(said("already on the list"), "an item with the same name isn't added twice");
    BagInspector:setRequired(105, 0);
    equals(BagInspector:required(105), 1, "required is at least 1");

    -- Players joining or coming online
    advance(10);
    Members[4].online = true;
    table.insert(Members, { name = "New", fqn = "New-Realm", class = "mage", online = true, });
    BagInspector:rosterChanged();
    equals(#Sent, 4, "both are asked");
    equals(Sent[3].channel, "WHISPER", "with a whisper");
    equals(Sent[3].recipient, "Off-Realm", "to them");
    equals(player("New-Realm").status, "waiting", "waiting for the newcomer");
    BagInspector:rosterChanged();
    equals(#Sent, 4, "but only once");

    BagInspector:remove(105);
    table.insert(Members, { name = "Later", fqn = "Later-Realm", class = "mage", online = true, });
    BagInspector:rosterChanged();
    equals(table.concat(Sent[5].content, ","), "100,101,102,105", "about items on other lists too, those aren't asked again");
    BagInspector:add(105);
    advance(1);
    equals(#Sent, 5, "an item that was asked before isn't asked again");

    table.remove(Sent);
    BagInspector:refresh();
    advance(1);
    equals(#Sent, 5, "refresh asks everyone again");
    equals(#Sent[5].content, 4, "about every item");
    equals(player("Bob-Realm").status, "waiting", "old answers are gone");

    GL.User.hasAssist = false;
    BagInspector:refresh();
    advance(1);
    equals(#Sent, 5, "without assist nobody is asked");
end

--[[ OPENING ]]

do
    reset();
    BagInspector:inspect(" 100, 102 " .. itemLink(106) .. itemLink(104) .. " 100 424242");
    local IDs = {};
    for _, Item in ipairs(BagInspector:items()) do
        table.insert(IDs, Item.id);
    end
    equals(table.concat(IDs, ","), "100,102,106,104", "IDs and links in any mix, numbers in item names don't count");
    check(GL_OPENED, "opened");

    BagInspector:inspect("");
    equals(#BagInspector:items(), 4, "the last items are remembered");
    BagInspector:inspect("nonsense");
    check(said("Invalid item link or ID"), "nonsense is reported");
    equals(#BagInspector:items(), 4, "and changes nothing");

    local Many = {};
    for id = 200, 220 do
        table.insert(Many, id);
    end
    BagInspector:inspect(table.concat(Many, ","));
    equals(#BagInspector:items(), 12, "capped");

    GL_OPENED, GL.User.hasAssist = false, false;
    BagInspector:inspect("");
    check(not GL_OPENED and said("error: "), "needs lead, assist or master looter");
    GL.User.isInGroup = false;
    BagInspector:inspect("");
    check(GL_OPENED, "solo is fine");
end

--[[ LISTS ]]

do
    reset();
    BagInspector:add(100, 5);
    BagInspector:saveList("  ");
    equals(#BagInspector:lists(), 0, "a list needs a name");
    BagInspector:saveList("Raid");
    equals(BagInspector:activeIndex(), 1, "a new list is active");
    BagInspector:add(102);
    equals(#BagInspector:items(), 2, "changes go to the active list");
    BagInspector:activate(0);
    equals(#BagInspector:items(), 1, "not to the unsaved one");
    BagInspector:setRequired(100, 2);
    BagInspector:activate(1);
    equals(BagInspector:required(100), 5, "lists don't share amounts");
    BagInspector:clear();
    equals(#BagInspector:items(), 0, "clear starts over");
    equals(#BagInspector:lists()[1].Items, 2, "without touching the saved list");
    BagInspector:activate(1);
    BagInspector:renameList("Raid 2");
    equals(BagInspector:lists()[1].name, "Raid 2", "renamed");
    BagInspector:deleteList();
    equals(BagInspector:activeIndex(), 0, "back to the unsaved list");
    BagInspector:deleteList();
    equals(#BagInspector:lists(), 0, "the unsaved list can't be deleted");
end

--[[ REPORT ]]

do
    reset();
    BagInspector:add(100, 5);
    BagInspector:add(102);
    advance(1);
    answer(Sent[1], "Bob-Other", { ["100"] = 5, ["102"] = 1, });
    advance(6);
    BagInspector:postReport();
    equals(#Chat, 3, "a line per item and one for no answer");
    equals(Chat[1], "Missing " .. itemLink(100) .. "x5: Me (3)", "with the amount they do have");
    equals(Chat[2], "Missing " .. itemLink(102) .. ": Me", "no amount when one is enough");
    equals(Chat[3], "No bag check answer from: Bob", "offline players aren't listed");

    for i = 1, 60 do
        table.insert(Members, { name = "Longplayername" .. i, fqn = ("Longplayername%d-Realm"):format(i), class = "mage", online = true, });
    end
    local Lines, names = BagInspector:reportLines(), 0;
    for _, line in ipairs(Lines) do
        check(#line <= 255, "a chat message can't be longer than 255: " .. #line);
        names = names + select(2, line:gsub("Longplayername", ""));
    end
    equals(names, 60, "nobody gets lost between the lines");

    reset();
    Bags["Me-Realm"][102] = 1;
    Members = { Members[1], };
    BagInspector:add(102);
    advance(1);
    BagInspector:postReport();
    equals(#Chat, 0, "nothing to post");
    check(said("Nobody is missing anything"), "we do hear about it");
end

--[[ ITEM DATA ]]

do
    reset();
    local ItemData = {};
    _G.Gargul_ItemData = nil;
    _G.GargulItemDataDB, _G.GargulSkippedItemDB = nil, nil;
    loadFunction("Utils/Strings.lua", "function GL:levenshtein");
    load("Gargul_ItemData/bootstrap.lua", "Gargul_ItemData", ItemData);

    local function search(query, includeConsumables)
        local Names = {};
        GL.ItemDataManager:search(query, 10, function (Results)
            for _, Result in ipairs(Results) do
                table.insert(Names, Result.itemName);
            end
        end, includeConsumables);
        advance(1);
        table.sort(Names);

        return table.concat(Names, ",");
    end

    -- Someone who scanned with an older version: everything below rare was skipped
    local Skipped = { ["100"] = true, ["101"] = true, ["103"] = true, ["104"] = true, ["106"] = true, };
    local Old = { "102\tRare Flask", "105\tEpic Flask Holder", };
    for id = 200, 220 do
        table.insert(Old, ("%d\tFiller %d"):format(id, id));
    end
    _G.GargulItemDataDB = { ItemData = table.concat(Old, "\n"), InterfaceVersion = 16001, };
    _G.GargulSkippedItemDB = Skipped;

    local realGetItemInfo = GL.GetItemInfo;
    local Fetched = {};
    GL.GetItemInfo = function (id)
        Fetched[tonumber(id)] = true;
        return realGetItemInfo(id);
    end;

    GL.isEnabled = true;
    GL.ItemDataManager._initialized = false;
    GL.ItemDataManager.isEnabled = function () return true; end;
    GL.ItemDataManager:_init();
    advance(60);
    GL.GetItemInfo = realGetItemInfo;

    check(Fetched[100] and Fetched[103] and Fetched[106], "skipped consumables are scanned");
    check(not Fetched[104] and not Fetched[102], "nothing else is");
    equals(_G.GargulItemDataDB.ConsumablesScanned, true, "the scan is remembered");
    equals(_G.GargulItemDataDB.Populating, nil, "and done");
    equals(search("flask"), "Epic Flask Holder,Rare Flask", "other searches stay the same");
    equals(search("flask", true), "Epic Flask Holder,Flask of Testing,Flask of Testing,Rare Flask", "the bag check finds consumables");
    equals(search("gray", true), "", "poor quality is left out");
    equals(search("green", true), "", "and so is common gear");
    equals(#GL.ItemDataManager:itemIDsNamed("Flask of Testing"), 0, "names stay the same for others");
    equals(#GL.ItemDataManager:itemIDsNamed("Flask of Testing", true), 2, "both flasks");

    -- After a /reload it comes back from the saved strings and doesn't scan again
    ItemData.DB, ItemData._items, ItemData._consumables = nil, {}, {};
    GL.ItemDataManager._initialized = false;
    local scans = 0;
    local populate = ItemData.populate;
    ItemData.populate = function (...) scans = scans + 1; return populate(...); end;
    GL.ItemDataManager:_init();
    advance(60);
    equals(scans, 0, "the scan happens once");
    ItemData:_init();
    equals(ItemData._consumables[106], "Elixir, 50 Charges", "consumables are saved");
    equals(ItemData:countItems(), 23, "the item count leaves consumables out");

    -- An older Gargul_ItemData folder stayed behind: Gargul still loads and says what to do
    local checkForUpdate = ItemData.checkForUpdate;
    ItemData.checkForUpdate = nil;
    GL.ItemDataManager._initialized = false;
    check(pcall(GL.ItemDataManager._init, GL.ItemDataManager), "an outdated folder doesn't break loading");
    check(not said("folder is outdated"), "the warning waits for the chat to be there");
    advance(60);
    check(said("folder is outdated"), "we hear about it");
    equals(scans, 0, "and nothing is scanned");
    check(pcall(GL.ItemDataManager.rescan, GL.ItemDataManager), "/gl rescanitems doesn't break either");
    equals(search("flask"), "Epic Flask Holder,Rare Flask", "searching still works");
    ItemData.checkForUpdate = checkForUpdate;

    -- A first scan gets both in one go
    ItemData.DB = nil;
    _G.GargulItemDataDB, _G.GargulSkippedItemDB = nil, nil;
    ItemData:_init();
    ItemData:populate();
    advance(60);
    equals(_G.GargulItemDataDB.ConsumablesScanned, true, "a full scan covers consumables");
    equals(ItemData._consumables[100], "Flask of Testing", "consumable found");
    equals(ItemData._items[105], "Epic Flask Holder", "item found");

    --[[ GAME UPDATES ]]

    ItemData.populate = populate;

    local function logout()
        ItemData.EventFrame.OnEvent(ItemData.EventFrame, "PLAYER_LOGOUT");
        Scheduled, GL.Timers = {}, {};
        ItemData.DB, ItemData._items, ItemData._consumables = nil, {}, {};
        ItemData._populating, ItemData._dirty, ItemData._itemCount = false, false, 0;
    end

    --- Everything but the scan itself, which starts after 10 seconds. ADDON_LOADED can come before or after our init
    local function login(eventFirst)
        GL.ItemDataManager._initialized = false;
        if (eventFirst) then
            ItemData.EventFrame.OnEvent(ItemData.EventFrame, "ADDON_LOADED", "Gargul_ItemData");
        end
        GL.ItemDataManager:_init();
        if (not eventFirst) then
            ItemData.EventFrame.OnEvent(ItemData.EventFrame, "ADDON_LOADED", "Gargul_ItemData");
        end
    end

    -- A new build only looks for new items, slow ones are never written off
    logout();
    clientBuild = "2";
    ITEMS[300], ITEMS[301] = { "New Sword", 4, 2, }, { "Slow Sword", 4, 2, };
    ITEMS[102][1] = "Renamed Flask";
    Unavailable[301] = true;
    login(true);
    advance(60);
    equals(ItemData._items[300], "New Sword", "a new build finds new items");
    equals(ItemData._items[102], "Rare Flask", "without checking known ones");
    equals(ItemData._items[301], nil, "slow item isn't there yet");
    equals(_G.GargulSkippedItemDB["301"], nil, "but isn't skipped either");
    equals(_G.GargulItemDataDB.Populating, nil, "the scan still ends");

    logout();
    login();
    advance(60);
    equals(ItemData._items[301], nil, "nothing to scan without an update");

    logout();
    clientBuild = "3";
    Unavailable = {};
    login();
    advance(60);
    equals(ItemData._items[301], "Slow Sword", "the next scan finds the slow item");

    -- A patch checks known items too, also when you log out before the scan starts
    for _, eventFirst in ipairs({ true, false, }) do
        logout();
        clientInterface = clientInterface + 1;
        ITEMS[102][1] = "Renamed Flask " .. clientInterface;
        login(eventFirst);
        advance(5);
        logout();
        login(eventFirst);
        advance(60);
        equals(ItemData._items[102], "Renamed Flask " .. clientInterface, "a patch picks up new names");
        equals(_G.GargulItemDataDB.RecheckFrom, nil, "and finishes");
    end

    -- Quality changes, by hand this time
    local count = ItemData:countItems();
    ITEMS[104][2], ITEMS[105][2], ITEMS[100][2] = 3, 2, 3;
    Unavailable[102] = true;
    GL.ItemDataManager:rescan();
    GL.ItemDataManager:rescan();
    check(said("notice: Populating item database..."), "a second rescan shows the progress");
    advance(60);
    equals(ItemData._items[104], "Green Sword", "now rare");
    equals(_G.GargulSkippedItemDB["104"], nil, "and no longer skipped");
    equals(ItemData._items[105], nil, "no longer rare");
    equals(ItemData._items[100], "Flask of Testing", "a rare consumable is a normal item");
    equals(ItemData._consumables[100], nil, "and not kept twice");
    check(ItemData._items[102] ~= nil, "a known item that doesn't load stays");
    equals(ItemData:countItems(), count + 1, "the count follows");
    Unavailable = {};

    -- Logging out halfway: names are saved and the check continues where it was
    for id = 1000, 2199 do
        ITEMS[id] = { "Potion " .. id, 1, 0, };
    end
    logout();
    clientInterface = clientInterface + 1;
    login();
    advance(10.015);
    local reached = _G.GargulItemDataDB.RecheckFrom;
    check(reached and reached > 1000 and reached < 2199, "logged out halfway: " .. tostring(reached));
    logout();
    login();
    equals(ItemData._consumables[1000], "Potion 1000", "consumables found before logging out are saved");
    local Checked = {};
    GL.GetItemInfo = function (id)
        Checked[tonumber(id)] = true;
        return realGetItemInfo(id);
    end;
    advance(60);
    GL.GetItemInfo = realGetItemInfo;
    check(not Checked[1000] and Checked[2199], "only the rest is checked");
    equals(ItemData._consumables[2199], "Potion 2199", "and found");
    equals(_G.GargulItemDataDB.Populating, nil, "done");

    -- Players who never scanned get asked first
    logout();
    _G.GargulItemDataDB, _G.GargulSkippedItemDB = { InterfaceVersion = 1, }, nil;
    login();
    advance(60);
    equals(ItemData:countItems(), 0, "no scan without asking");
end

check(rendered > 0, "the window hears about changes");

print(("%d passed, %d failed"):format(passes, failures));
os.exit(failures == 0 and 0 or 1);
