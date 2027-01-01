--[[
    Offline tests for the curated loot, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/LootTables.lua

    Loads the real Data/Loot files, LootTables, ItemDataManager, ItemPicker and LootBrowser with fake frames and a fake
    clock. Covers which loot file loads on which client, translated names, loading the names (unknown items, combat,
    searching while loading), searching curated and scanned items together without starting a scan, when the scan
    popup shows, starting the scan after "Enable & Reload" and browsing raid > boss > item.
    Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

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
        failures = failures + 1;
        print(("FAIL (line %d): %s (expected %s, got %s)"):format(debug.getinfo(2, "l").currentline, message, tostring(expected), tostring(actual)));
        return;
    end

    passes = passes + 1;
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

--[[ WHICH LOOT FILE LOADS ]]

local LOOT_FILES = { "Era", "SoD", "Forever", "TBC", "Wrath", "Cata", "Mists", };
local NAME_FILES = { "cn", "de", "es", "fr", "it", "ko", "pt", "ru", "tw", };

--- Load every loot file like the TOC does, returns the ones that filled GL.Data.Loot
local function lootFor(Client)
    local GL = { tocVersion = Client.toc, isEra = Client.toc < 20000, isForever = Client.isForever == true, isSoD = Client.isSoD == true, Data = {}, };
    local Filled = {};

    for _, file in ipairs(LOOT_FILES) do
        local before = GL.Data.Loot;
        assert(loadstring(readFile("Data/Loot/" .. file .. ".lua"), "@" .. file))("Gargul", GL);

        if (GL.Data.Loot ~= before) then
            table.insert(Filled, file);
        end
    end

    return table.concat(Filled, ","), GL.Data.Loot;
end

local function hasInstance(Loot, name)
    for _, Instance in ipairs(Loot or {}) do
        if (Instance.name == name) then
            return true;
        end
    end

    return false;
end

test("Exactly one loot file loads per client, none on Retail", function ()
    local Clients = {
        { name = "Era", toc = 11507, expected = "Era", has = "Molten Core", },
        { name = "SoD", toc = 11507, isSoD = true, expected = "SoD", has = "Storm Cliffs", },
        { name = "Forever", toc = 16001, isForever = true, expected = "Forever", has = "Barrow Deeps", },
        { name = "TBC", toc = 20505, expected = "TBC", has = "Karazhan", },
        { name = "Wrath", toc = 30405, expected = "Wrath", has = "Ulduar", },
        { name = "Titan", toc = 38000, expected = "Wrath", has = "Icecrown Citadel", },
        { name = "Cata", toc = 40402, expected = "Cata", has = "Firelands", },
        { name = "Mists", toc = 50500, expected = "Mists", has = "Throne of Thunder", },
        { name = "Retail", toc = 120107, expected = "", },
    };

    for _, Client in ipairs(Clients) do
        local filled, Loot = lootFor(Client);

        equals(filled, Client.expected, Client.name .. " loads its own loot");
        if (Client.has) then
            check(hasInstance(Loot, Client.has), ("%s has %s"):format(Client.name, Client.has));
        end
    end

    local _, Era = lootFor({ toc = 11507, });
    check(not hasInstance(Era, "Barrow Deeps") and not hasInstance(Era, "Storm Cliffs"), "no Forever or SoD loot on Era");
end);

test("Every instance has bosses with items, raids come first", function ()
    for _, Client in ipairs({ { toc = 11507, }, { toc = 11507, isSoD = true, }, { toc = 16001, isForever = true, }, { toc = 20505, }, { toc = 30405, }, { toc = 40402, }, { toc = 50500, }, }) do
        local _, Loot = lootFor(Client);
        local sawDungeon = false;

        for _, Instance in ipairs(Loot) do
            check(type(Instance.name) == "string" and #Instance.Bosses > 0, Instance.name .. " has bosses");
            check(not (sawDungeon and Instance.isRaid), Instance.name .. " is listed before the dungeons");
            sawDungeon = sawDungeon or not Instance.isRaid;

            for _, Boss in ipairs(Instance.Bosses) do
                check(#Boss.Items > 0, ("%s > %s has items"):format(Instance.name, Boss.name or "trash"));
                check(Boss.icon == nil or (Boss.name and type(Boss.icon) == "number"), ("%s > %s: only bosses have a portrait"):format(Instance.name, Boss.name or "trash"));
                check(Boss.npc == nil or (Boss.name and type(Boss.npc) == "number" and not Boss.icon), ("%s > %s: an NPC only for bosses without a portrait"):format(Instance.name, Boss.name or "trash"));
            end
        end
    end

    local _, Cata = lootFor({ toc = 40402, });
    local Portraits = 0;
    for _, Instance in ipairs(Cata) do
        for _, Boss in ipairs(Instance.Bosses) do
            Portraits = Portraits + (Boss.icon and 1 or 0);
        end
    end
    check(Portraits > 20, "Cata's bosses have their journal portraits");
end);

test("Boss and instance names are translated for the player's language only", function ()
    local getLocale = _G.GetLocale;

    for _, case in ipairs({ { "deDE", "de", }, { "esMX", "es", }, { "enUS", nil, }, }) do
        local locale, expected = case[1], case[2];
        local GL, Loaded = { Data = {}, }, {};
        _G.GetLocale = function () return locale; end;

        for _, file in ipairs(NAME_FILES) do
            local before = GL.Data.LootNames;
            assert(loadstring(readFile("Data/Loot/Names/" .. file .. ".lua"), "@" .. file))("Gargul", GL);

            if (GL.Data.LootNames ~= before) then
                table.insert(Loaded, file);
            end
        end

        equals(table.concat(Loaded, ","), expected or "", locale .. " loads its names");
    end

    _G.GetLocale = getLocale;
end);

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");

local function nothing() end

local now, Timers, timerCount = 0, {}, 0;
local function advance(seconds)
    local target = now + seconds;

    while (true) do
        local dueID, Due;
        for id, Timer in pairs(Timers) do
            if (Timer.at <= target and (not Due or Timer.at < Due.at or (Timer.at == Due.at and Timer.order < Due.order))) then
                dueID, Due = id, Timer;
            end
        end

        if (not Due) then
            break;
        end

        Timers[dueID] = nil;
        now = math.max(now, Due.at);
        Due.fn();
    end

    now = target;
end

-- item ID = name, items the client doesn't know aren't listed
local Items = {
    [1001] = "Flamewaker Legplates",
    [1002] = "Choker of Enlightenment",
    [1003] = "Band of Accuria",
    [1004] = "Bonereaver's Edge",
    [1005] = "Lava Core",
    [1006] = "Deathbringer",
    [1007] = "Sapphiron Drape",
    [1008] = "Shared Cloak",
    [1009] = "Test Placeholder",
    [1010] = "Band of Accuria",
    [2001] = "Accurate Band",
};
local function link(itemID) return ("|cffa335ee|Hitem:%d::::::::::::::|h[%s]|h|r"):format(itemID, Items[itemID]); end
local Uncached = {}; -- Items GetItemInfo doesn't know yet
local function itemIDOf(value)
    local itemID = tonumber(value) or tonumber(tostring(value):match("item:(%d+)"));

    return Items[itemID] and itemID or nil;
end

local LOOT = {
    { id = 409, name = "Molten Core", isRaid = true, icon = 136346, Bosses = {
        { name = "Lucifron", npc = 12118, Items = { 1001, 1002, }, },
        { name = "Ragnaros", icon = 522261, Items = { 1003, 1004, 1009, 1010, 9999, }, },
        { trash = true, Items = { 1005, 1008, }, },
    }, },
    { id = 249, name = "Onyxia's Lair", isRaid = true, Bosses = {
        { name = "Onyxia", Items = { 1006, 1007, 1008, }, },
    }, },
};

local Requested, Silent, answered = {}, {}, true;
local Saved, Warnings, reloads = {}, {}, 0;
local inCombat, Instance = false, nil;

_G.strlen = string.len;

local GL;
GL = Frames.start(ROOT, {
    Data = { Loot = LOOT, LootNames = { ["Molten Core"] = "Geschmolzener Kern", }, Constants = { gearPlaceholderIcon = 134400, }, },
    DB = {
        get = function (_, key, default) if (Saved[key] ~= nil) then return Saved[key]; end return default; end,
        set = function (_, key, value) Saved[key] = value; end,
    },
    Interface = {},
    after = function (_, seconds, id, fn)
        timerCount = timerCount + 1;
        Timers[id or ("anonymous" .. timerCount)] = { at = now + seconds, fn = fn, order = timerCount, };
    end,
    cancelTimer = function (_, id) Timers[id] = nil; end,
    registerForInit = nothing,
    debug = nothing,
    success = nothing,
    warning = function (_, text) table.insert(Warnings, text); end,
    startHighlight = function (_, Frame) Frame.glowing = true; end,
    stopHighlight = function (_, Frame) Frame.glowing = nil; end,
    ReloadUI = function () reloads = reloads + 1; end,
    GetAddOnInfo = function () return nil; end,
    GetItemInfoInstant = function (value) local itemID = itemIDOf(value); if (itemID) then return itemID, "Armor"; end end,
    GetItemInfo = function (value)
        local itemID = itemIDOf(value);
        if (itemID and not Uncached[itemID]) then return Items[itemID], link(itemID), 4, 60, 0, "Armor", "Plate", 1, "INVTYPE_LEGS", 134400; end
    end,
    onItemLoadDo = function (_, IDs, callback)
        local isSingle = type(IDs) ~= "table";
        IDs = isSingle and { IDs, } or IDs;

        for _, itemID in ipairs(IDs) do
            table.insert(Requested, itemID);
        end

        if (not answered) then
            return;
        end

        GL:after(.1, nil, function ()
            local Details = {};
            for _, itemID in ipairs(IDs) do
                if (Items[itemID] and not Silent[itemID]) then
                    table.insert(Details, { id = itemID, name = Items[itemID], link = link(itemID), quality = 4, });
                end
            end

            callback(isSingle and Details[1] or Details);
        end);
    end,
    getCachedItem = nothing,
    inTable = function (_, Table, value) for _, v in pairs(Table) do if (v == value) then return true; end end return false; end,
});
GL.GL = GL;
_G.hooksecurefunc = nothing;
_G.UnitAffectingCombat = function () return inCombat; end;
_G.GetInstanceInfo = function () if (Instance) then return Instance.name, "raid", 0, "", 0, 0, false, Instance.id; end return "", "none"; end;
_G.UnitName = function () return "Me"; end;

assert(loadstring("local _, GL = ...; " .. readFile("Utils/Strings.lua"):match("\n(function GL:levenshtein%(.-\nend)\n"), "@Strings"))("Gargul", GL);
assert(loadstring("local _, GL = ...; " .. readFile("Utils/Items.lua"):match("\n(function GL:getItemIDFromLink%(.-\nend)\n"), "@Items"))("Gargul", GL);
for _, path in ipairs({
    "UI/Widgets/ItemIcon.lua", "Classes/LootTables.lua", "Classes/ItemDataManager.lua",
    "Interface/ItemPicker.lua", "Interface/LootBrowser.lua",
}) do
    Frames.load(ROOT, path, GL);
end

local UI = GL.UI;
local LootTables, Manager = GL.LootTables, GL.ItemDataManager;
local ItemPicker, LootBrowser = GL.Interface.ItemPicker, GL.Interface.LootBrowser;
local MoltenCore, Onyxia = LOOT[1], LOOT[2];

local Prompts = {};
Manager.promptSetup = function (_, question) table.insert(Prompts, question or "search"); end;

--- Fresh state: nothing loaded, nothing scanned, no timers
local function reset()
    Timers, Requested, Silent, Saved, Warnings, Prompts, Uncached = {}, {}, {}, {}, {}, {}, {};
    LootBrowser:close();
    LootBrowser._LastPicker, LootBrowser._Preloaded = nil, {};
    answered, inCombat, Instance, reloads = true, false, nil, 0;
    _G.Gargul_ItemData, _G.GargulItemDataDB = nil, nil;
    GL.Data.Loot = LOOT;

    for key, value in pairs({ _loading = false, _loaded = false, _retried = false, _Names = {}, _Retry = {}, _Waiting = {}, }) do
        LootTables[key] = value;
    end
    LootTables._Queue, LootTables._ItemIDs, LootTables._InstanceOf = nil, nil, nil;
    Manager._initialized, Manager._scanOffered = false, false;
    ItemPicker._itemDataPromptShown = false;
end

local function names(Results)
    local Names = {};
    for _, Result in ipairs(Results or {}) do
        table.insert(Names, Result.itemName .. "#" .. Result.itemID);
    end
    table.sort(Names);

    return table.concat(Names, ",");
end

local function has(List, value)
    for _, v in ipairs(List) do
        if (v == value) then
            return true;
        end
    end

    return false;
end

--- A scanned item database with these names
local function scanned(Names, Options)
    Options = Options or {};
    local Data = { DB = Options.DB or {}, _items = Names, _consumables = {}, populated = 0, };
    Data.countItems = function () local count = 0; for _ in pairs(Data._items) do count = count + 1; end return count; end;
    Data.populate = function () Data.populated = Data.populated + 1; end;
    Data.checkForUpdate = nothing;
    _G.Gargul_ItemData = Data;

    return Data;
end

--[[ LOADING ]]

test("Curated loot makes search ready without a scan", function ()
    reset();

    check(Manager:isReady(), "ready with curated loot");
    check(not Manager:hasScanned() and not Manager:isScanning(), "without a scan");
    GL.Data.Loot = {};
    check(not Manager:isReady(), "not on clients without curated loot");
end);

test("Names load in batches, items this client doesn't know are skipped", function ()
    reset();

    LootTables:load();
    advance(1);
    check(LootTables:isLoaded(), "loaded");
    check(not has(Requested, 9999), "an unknown item isn't asked for");
    equals(LootTables:names()[1004], "Bonereaver's Edge", "names come from the game");
    equals(LootTables:names()[9999], nil, "unknown items have no name");
end);

test("Items that don't answer are asked again once", function ()
    reset();
    Silent[1006] = true;

    LootTables:load();
    advance(1);
    local asked = 0;
    for _, itemID in ipairs(Requested) do
        asked = asked + (itemID == 1006 and 1 or 0);
    end
    equals(asked, 2, "asked twice");
    check(LootTables:isLoaded(), "and then it's done");
end);

test("Loading waits while in combat", function ()
    reset();
    inCombat = true;

    LootTables:load();
    advance(5);
    equals(#Requested, 0, "nothing asked in combat");
    inCombat = false;
    advance(2);
    check(#Requested > 0 and LootTables:isLoaded(), "loaded after combat");
end);

test("Loading starts a while after login", function ()
    reset();

    LootTables._initialized = false;
    LootTables:_init();
    advance(4);
    equals(#Requested, 0, "not right away");
    advance(2);
    check(LootTables:isLoaded(), "a few seconds later");
end);

test("Which instance an item drops in", function ()
    reset();

    equals(LootTables:instanceOf(1001), MoltenCore, "Lucifron's item");
    equals(LootTables:instanceOf("1006"), Onyxia, "as a string too");
    equals(LootTables:instanceOf(1008), nil, "not when it drops in both");
    check(LootTables:isCurated(1008) and not LootTables:isCurated(5), "but it's curated");
    equals(LootTables:instanceName(MoltenCore), "Geschmolzener Kern", "translated");
    equals(LootTables:bossName(MoltenCore.Bosses[3]), "Trash", "trash");
end);

test("The instance the player is in", function ()
    reset();

    equals(LootTables:currentInstance(), nil, "outside");
    Instance = { name = "Somewhere", id = 249, };
    equals(LootTables:currentInstance(), Onyxia, "by instance ID");
    Instance = { name = "Geschmolzener Kern", id = 1, };
    equals(LootTables:currentInstance(), MoltenCore, "or by its translated name");
end);

--[[ SEARCH ]]

test("Searching while the names load waits for them", function ()
    reset();
    local Results;

    Manager:search("accuria", 10, function (Found) Results = Found; end);
    equals(Results, nil, "waits");
    advance(1);
    equals(names(Results), "Band of Accuria#1003,Band of Accuria#1010", "both items with that name");
    check(Results[1].itemLink:find("|Hitem:", 1, true) ~= nil, "with a link");
end);

test("A server that doesn't answer doesn't keep search waiting", function ()
    reset();
    answered = false;
    local Results;

    Manager:search("accuria", 10, function (Found) Results = Found; end);
    advance(9);
    equals(Results, nil, "still waiting");
    advance(2);
    equals(names(Results), "", "gives up after 10 seconds");
end);

test("Curated and scanned items are searched together, without starting a scan", function ()
    reset();
    local Data = scanned({ [2001] = "Accurate Band", [1003] = "Band of Accuria", });
    local Results;

    Manager:search("band", 10, function (Found) Results = Found; end);
    advance(1);
    equals(names(Results), "Accurate Band#2001,Band of Accuria#1003,Band of Accuria#1010", "each item once");
    equals(Data.populated, 0, "no scan");
    equals(#Manager:itemIDsNamed("Band of Accuria"), 2, "names include curated items");
    equals(#Manager:itemIDsNamed("Accurate Band"), 1, "and scanned ones");
end);

test("Short queries and item IDs aren't searched", function ()
    reset();
    local Results;

    for _, query in ipairs({ "ba", "1003", "10a3", }) do
        Results = nil;
        Manager:search(query, 10, function (Found) Results = Found; end);
        equals(#Results, 0, query .. " isn't searched");
    end
end);

test("Whether the player scanned or is scanning", function ()
    reset();
    local Data = scanned({});

    check(not Manager:hasScanned(), "an empty database isn't a scan");
    Data._items[2001] = "Accurate Band";
    check(Manager:hasScanned(), "items found");
    Data._populating = true;
    check(Manager:isScanning(), "scanning");
    Data._populating, Data.DB.Populating = nil, true;
    check(Manager:isScanning(), "waiting to resume");
    Data.DB.Populating = nil;
    _G.Gargul_ItemData = nil;
    Saved["Utility.scanItemsAfterReload"] = true;
    check(Manager:isScanning(), "waiting for the reload");
end);

test("The scan starts after Enable & Reload", function ()
    reset();
    Saved["Utility.scanItemsAfterReload"] = true;
    local Data = scanned({});

    Manager:_init();
    equals(Saved["Utility.scanItemsAfterReload"], nil, "forgotten");
    advance(11);
    equals(Data.populated, 1, "the scan started");

    reset();
    Data = scanned({});
    Manager:_init();
    advance(11);
    equals(Data.populated, 0, "not without asking");
end);

--[[ SCAN POPUP ]]

local Parent = Frames.new("Frame");
local Selected = {};
local Input = UI.Input(Parent);
Input:SetWidth(200);
local Picker = ItemPicker:attach(Input, { autoSelect = true, onSelect = function (itemID) table.insert(Selected, itemID); end, });

local function search(text)
    Input.EditBox:SetFocus();
    Frames.type(Input, text);
    advance(2);
end

test("The scan popup only shows when nothing is found", function ()
    reset();

    search("bonereaver");
    check(ItemPicker:suggestionsVisible(), "curated items are suggested");
    equals(#Prompts, 0, "without asking to scan");

    search("nothing like this");
    check(not ItemPicker:suggestionsVisible(), "nothing to suggest");
    equals(#Prompts, 1, "asks to scan");
    search("nothing at all");
    equals(#Prompts, 1, "once per play session");

    for _, state in ipairs({ "scanned", "scanning", }) do
        reset();
        local Data = scanned({ [2001] = "Accurate Band", });
        Data._populating = state == "scanning";
        if (state == "scanning") then
            Data._items = {};
        end
        search("nothing like this");
        equals(#Prompts, 0, "not when " .. state);
    end

    Input.EditBox:ClearFocus();
    Frames.type(Input, "");
end);

--[[ BROWSER ]]

local function kinds()
    local Kinds = {};
    for _, Entry in ipairs(LootBrowser:frame().Entries) do
        table.insert(Kinds, Entry.kind == "item" and Entry.itemName or (Entry.kind .. ":" .. Entry.label));
    end

    return table.concat(Kinds, ",");
end

local function entry(label)
    for _, Entry in ipairs(LootBrowser:frame().Entries) do
        if (Entry.label == label or Entry.itemName == label) then
            return Entry;
        end
    end

    error(label .. " isn't listed");
end

test("The browse button sits inside the input", function ()
    reset();

    check(Input.TrailingButton and Input.TrailingButton:IsShown(), "shown");
    Input:enabled(false);
    check(not Input.TrailingButton:IsShown(), "hidden while the input is disabled");
    Input:enabled(true);
    check(Input.TrailingButton:IsShown(), "back when it's enabled");

    GL.Data.Loot = {};
    local Other = UI.Input(Parent);
    ItemPicker:attach(Other, {});
    equals(Other.TrailingButton, nil, "no button without curated loot");
end);

test("The browse button glows until the browser was opened once", function ()
    reset();
    local First, Second = UI.Input(Parent), UI.Input(Parent);
    local FirstPicker = ItemPicker:attach(First, { autoSelect = true, });
    ItemPicker:attach(Second, { autoSelect = true, });
    check(First.TrailingButton.glowing and Second.TrailingButton.glowing, "every browse button glows");

    First.TrailingButton:Click();
    check(not First.TrailingButton.glowing and not Second.TrailingButton.glowing, "opening it once stops all of them");
    equals(Saved["Utility.lootBrowserUsed"], true, "and is remembered");
    LootBrowser:close();
    FirstPicker:release();

    local Third = UI.Input(Parent);
    ItemPicker:attach(Third, { autoSelect = true, });
    check(not Third.TrailingButton.glowing, "new inputs don't glow anymore");
end);

test("Browsing raid > boss > item", function ()
    reset();

    Input.TrailingButton:Click();
    check(LootBrowser:isOpenFor(Picker), "opens");
    equals(kinds(), "instance:Geschmolzener Kern,instance:Onyxia's Lair", "raids first");
    local Rows = LootBrowser:frame().List.Rows;
    check(Rows[1].InstanceIcon:IsShown() and Rows[1].InstanceIcon.Icon:GetTexture() == 136346, "a raid shows its icon");
    check(not Rows[2].InstanceIcon:IsShown(), "no icon when the raid has none");

    Rows[1]:GetScript("OnEnter")(Rows[1]);
    local Preload = LootBrowser:frame().Preload;
    check(Preload and #Preload == 1 and Preload[1].creature == 12118, "hovering a raid starts loading its bosses' models");
    Rows[1]:GetScript("OnEnter")(Rows[1]);
    equals(#Preload, 1, "once");

    LootBrowser:click(entry("Geschmolzener Kern"));
    equals(kinds(), "back:Geschmolzener Kern,all:All items,boss:Lucifron,boss:Ragnaros,boss:Trash", "bosses, all items and trash");
    check(not Rows[1].InstanceIcon:IsShown(), "no icon on the way back");
    equals(Rows[2].InstanceIcon.Icon:GetTexture(), 136346, "all items show the raid's icon");
    check(Rows[3].Model and Rows[3].Model:IsShown() and Rows[3].Model.creature == 12118, "a boss without a portrait shows its 3D model");
    check(not Rows[3].InstanceIcon.Icon:IsShown(), "instead of the icon");
    check(not (Rows[2].Model and Rows[2].Model:IsShown()) and not (Rows[4].Model and Rows[4].Model:IsShown()), "only bosses with an NPC and no portrait get one");
    equals(Rows[4].InstanceIcon.Icon:GetTexture(), 522261, "bosses with one show their portrait");
    equals(select(1, Rows[4].InstanceIcon.Icon:GetTexCoord()), .1875, "cut to the boss's face");
    equals(select(1, Rows[3].InstanceIcon.Icon:GetTexCoord()), .07, "other icons keep the usual cut");
    equals(Rows[5].InstanceIcon.Icon:GetTexture(), 136346, "trash shows the raid's icon too");

    local Model = Rows[3].Model;
    Model.GetModelFileID = function () return 0; end;
    LootBrowser:back();
    check(not Rows[3]:IsShown(), "the model's row isn't used for the raids");
    Rows[1]:Click();
    check(Model:IsShown() and not Rows[3].InstanceIcon.Icon:IsShown(), "and back for the same boss");
    Model.npc = nil;
    LootBrowser:show(LootBrowser:frame().Entries);
    advance(5);
    check(not Model:IsShown() and Rows[3].InstanceIcon.Icon:IsShown(), "a creature the server doesn't answer for shows the raid's icon");
    equals(Rows[3].InstanceIcon.Icon:GetTexture(), 136346, "the raid's icon");
    LootBrowser:show(LootBrowser:frame().Entries);
    check(not Model:IsShown() and Rows[3].InstanceIcon.Icon:IsShown(), "it stays that way");
    Model.GetModelFileID = nil;

    LootBrowser:click(entry("Ragnaros"));
    equals(kinds(), "back:Geschmolzener Kern - Ragnaros", "the names load first");
    advance(1);
    equals(kinds(), "back:Geschmolzener Kern - Ragnaros,Band of Accuria,Bonereaver's Edge", "one item per name, no placeholders or unknown items");

    local Row = LootBrowser:frame().List.Rows[3];
    equals(Row.Item and Row.Item.itemName, "Bonereaver's Edge", "shown in a row");
    Row:Click();
    equals(Selected[#Selected], 1004, "clicking it picks it");
    check(not LootBrowser:isOpenFor(Picker), "and closes it, so the window shows the item was added");

    Instance = { name = "Onyxia's Lair", id = 249, };
    Input.TrailingButton:Click();
    advance(1);
    equals(kinds(), "back:Geschmolzener Kern - Ragnaros,Band of Accuria,Bonereaver's Edge", "opening it again goes back to Ragnaros, not the current raid");
    Instance = nil;

    LootBrowser:click(entry("Geschmolzener Kern - Ragnaros"));
    LootBrowser:click(entry("All items"));
    advance(1);
    equals(kinds(), "back:Geschmolzener Kern - All items,Flamewaker Legplates,Choker of Enlightenment,Band of Accuria,Bonereaver's Edge,Lava Core,Shared Cloak", "every item of the raid");

    LootBrowser:back();
    LootBrowser:back();
    equals(kinds(), "instance:Geschmolzener Kern,instance:Onyxia's Lair", "back to the raids");

    Input.TrailingButton:Click();
    check(not LootBrowser:isOpenFor(Picker), "the button closes it again");
end);

test("With raids and dungeons it starts with a choice between the two", function ()
    reset();
    local Deadmines = { id = 36, name = "The Deadmines", isRaid = false, icon = 136346, Bosses = {
        { name = "Edwin VanCleef", Items = { 1001, }, },
    }, };
    GL.Data.Loot = { LOOT[1], LOOT[2], Deadmines, };

    Input.TrailingButton:Click();
    equals(kinds(), "kind:Raids,kind:Dungeons", "raids or dungeons");
    local Rows = LootBrowser:frame().List.Rows;
    equals(Rows[1].InstanceIcon.Icon:GetTexture(), LootTables.RAID_ICON, "raids have the dungeon finder's raid icon");
    equals(Rows[2].InstanceIcon.Icon:GetTexture(), LootTables.DUNGEON_ICON, "dungeons its dungeon icon");

    LootBrowser:click(entry("Dungeons"));
    equals(kinds(), "back:Dungeons,instance:The Deadmines", "only the dungeons");
    LootBrowser:click(entry("The Deadmines"));
    LootBrowser:back();
    equals(kinds(), "back:Dungeons,instance:The Deadmines", "back to the dungeons");
    LootBrowser:close();

    Input.TrailingButton:Click();
    equals(kinds(), "back:Dungeons,instance:The Deadmines", "opening it again goes back to the dungeons");
    LootBrowser:back();
    LootBrowser:click(entry("Raids"));
    equals(kinds(), "back:Raids,instance:Geschmolzener Kern,instance:Onyxia's Lair", "only the raids");
    LootBrowser:close();

    LootBrowser._LastPicker = nil;
    Instance = { name = "The Deadmines", id = 36, };
    Input.TrailingButton:Click();
    LootBrowser:back();
    equals(kinds(), "back:Dungeons,instance:The Deadmines", "from the dungeon the player is in, back goes to the dungeons");
    LootBrowser:close();
end);

test("The row under the mouse stays highlighted when the list changes below it", function ()
    reset();
    Input.TrailingButton:Click();

    local Row = LootBrowser:frame().List.Rows[2];
    Frames.isMouseAway = true;
    Row.IsMouseOver = function () return true; end;
    Row.isHovered = false;

    LootBrowser:click(entry("Onyxia's Lair"));
    equals(Row.Item and Row.Item.label, "All items", "a new row under the mouse");
    check(Row.isHovered and Row.selected, "shown as hovered without moving the mouse");
    check(not LootBrowser:frame().List.Rows[1].selected, "the others aren't");

    Row.IsMouseOver, Frames.isMouseAway = nil, false;
    LootBrowser:close();
end);

test("Items the game hasn't loaded yet can be picked too", function ()
    reset();
    Uncached[1004] = true;

    Input.TrailingButton:Click();
    LootBrowser:click(entry("Geschmolzener Kern"));
    LootBrowser:click(entry("Ragnaros"));
    advance(1);
    LootBrowser:click(entry("Bonereaver's Edge"));
    equals(Selected[#Selected], 1004, "from the browser");
    equals(Input:getText(), "", "and the input stays empty");

    Silent[1004] = true;
    search("bonereaver");
    ItemPicker:suggestionsFrame().List.Rows[1]:Click();
    equals(Selected[#Selected], 1004, "from a search the server didn't answer in time");
    equals(Input:getText(), "", "the input is empty again");
    Input.EditBox:ClearFocus();
end);

test("The browser opens above the input when there's no room below", function ()
    reset();
    local Points = {};
    local Frame = LootBrowser:frame();
    Frame.SetPoint = function (_, point) table.insert(Points, point); end;
    local getBottom, getTop = Input.GetBottom, Input.GetTop;

    Input.TrailingButton:Click();
    equals(Points[#Points], "TOPLEFT", "below the input");
    LootBrowser:close();

    Input.GetBottom, Input.GetTop = function () return 40; end, function () return 60; end;
    Input.TrailingButton:Click();
    equals(Points[#Points], "BOTTOMLEFT", "above it near the bottom of the screen");
    LootBrowser:close();

    Input.GetBottom, Input.GetTop = getBottom, getTop;
    Frame.SetPoint = nil;
end);

test("It starts at the instance the player is in", function ()
    reset();
    Instance = { name = "Onyxia's Lair", id = 249, };

    Input.TrailingButton:Click();
    equals(kinds(), "back:Onyxia's Lair,all:All items,boss:Onyxia", "Onyxia's bosses");
    LootBrowser:close();
end);

test("Typing, clicking elsewhere, Escape and closing the window close it", function ()
    reset();

    Input.TrailingButton:Click();
    Frames.type(Input, "bon");
    check(not LootBrowser:isOpenFor(Picker), "typing switches back to search");

    Input.TrailingButton:Click();
    local Frame = LootBrowser:frame();
    Frames.isMouseAway = true;
    Frames.isMouseDown = true;
    Frames.run(Frame, "OnUpdate", 0);
    Frames.isMouseDown = false;
    Frames.run(Frame, "OnUpdate", 0);
    Frames.isMouseAway = false;
    check(not Frame:IsShown(), "a click elsewhere");

    Input.TrailingButton:Click();
    Frames.isMouseDown = true;
    Frames.run(Frame, "OnUpdate", 0);
    Frames.isMouseDown = false;
    Frames.run(Frame, "OnUpdate", 0);
    check(Frame:IsShown(), "a click inside keeps it open");

    check(has(UISpecialFrames, Frame:GetName()), "Escape closes it");

    Picker:release();
    check(not Frame:IsShown(), "closing the window does too");

    Input.TrailingButton:Click();
    Parent:Hide();
    Frames.run(Frame, "OnUpdate", 0);
    check(not Frame:IsShown(), "and so does hiding the input");
    Parent:Show();
end);

print(("%d passed, %d failed"):format(passes, failures));
os.exit(failures == 0 and 0 or 1);
