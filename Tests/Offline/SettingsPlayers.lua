--[[
    Offline tests for settings that give items to specific players, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SettingsPlayers.lua

    Loads the real quality rows and item rules of the Gargul Master Loot and PackMule pages, PackMule itself and the
    UI library with fake frames. Covers picking Specific players, typing names, how one of them is picked, switching
    back, refreshing while typing, resetting, how the setting is described, picking another rule while typing and
    what "Check an item" says about Gargul Master Loot. Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

local failures = 0;
local function check(condition, message)
    if (not condition) then
        failures = failures + 1;
        print("FAIL: " .. message);
    end
end

local function equals(actual, expected, message)
    check(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ WORLD ]]

_G.strupper, _G.strlen = string.upper, string.len;

local ID = "GargulMasterLoot.QualityActions.epic";
local Stored = {};
local Built = {};
local autoLootTarget;
local muleProfileID = "p";
local pickItem;
local Items = { [100] = "Sword", [101] = "Sword", [200] = "Ring", };

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local GL = Frames.start(ROOT, {
    Data = {
        Constants = {
            GargulMasterLoot = { maximumItemRules = 500, ItemActions = { RANDOM = "random", SELF = "self", ASSIGN = "assign", }, },
            ItemQualityColors = {},
            Comm = { Actions = {}, },
        },
    },
    Settings = {
        Defaults = { GargulMasterLoot = { QualityActions = { epic = "self", }, }, },
        get = function (_, key, default)
            if (Stored[key] ~= nil) then return Stored[key]; end
            return default;
        end,
        set = function (_, key, value)
            Stored[key] = value;

            -- The settings window refreshes the rows of a setting that changed
            for _, Row in ipairs(Built) do
                if (Row.Setting.id == key) then Row:refresh(); end
            end
        end,
        isShared = function () return false; end,
    },
    Events = { register = function () end, fire = function () end, },
    Interface = {
        ItemPicker = {
            attach = function (_, _, Options) pickItem = Options.onSelect; return { release = function () end, }; end,
            acceptDrops = function () return function () end; end,
        },
    },
    SettingsSearch = { normalize = function (_, text) return text:lower(); end, },
    GetItemInfo = function (itemID) return Items[tonumber(itemID)], nil, 4; end,
    GetItemInfoInstant = function (itemID) return tonumber(itemID); end,
    onItemLoadDo = function () end,
    GargulMasterLoot = {},
    Profiles = { NAMESPACE_PACKMULE = "PackMule", getActiveProfileID = function () return muleProfileID; end, },
    isEra = true,
    registerForInit = function () end,
    iEquals = function (_, a, b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower(); end,
});

local function loadFunction(path, signature)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("\r\n", "\n");
    File:close();

    local body = assert(source:match("(" .. signature:gsub("%p", "%%%0") .. ".-\nend)\n"), signature .. " not found");
    assert(loadstring("local _, GL = ...; " .. body, "@" .. path))("Gargul", GL);
end

loadFunction("Utils/Strings.lua", "function GL:explode");
loadFunction("Utils/Tables.lua", "function GL:inTable");
loadFunction("Utils/Tables.lua", "function GL:tableGet");
loadFunction("Utils/Tables.lua", "function GL:count");

for _, path in ipairs({
    "UI/Widgets/ItemIcon.lua",
    "Classes/ItemDataManager.lua",
    "Classes/PackMule.lua",
    "Classes/GargulMasterLoot/Mode.lua",
    "Interface/Settings/Rows.lua",
    "Interface/Settings/RuleList.lua",
    "Interface/Settings/Pages/GargulMasterLoot.lua",
    "Interface/Settings/Pages/AutomaticLoot.lua",
}) do
    Frames.load(ROOT, path, GL);
end

GL.PackMule.qualityTarget = function () return autoLootTarget; end;
GL.PackMule.setQualityTarget = function (_, _, target) autoLootTarget = target; end;

local UI = GL.UI;
UI:activateTheme("Obsidian");

local SettingsWindow = GL.Interface.SettingsWindow;
local Mode = GL.GargulMasterLoot.Mode;

SettingsWindow.settingChanged = function ()
    for _, Row in ipairs(Built) do
        Row:refresh();
    end
end;
SettingsWindow.findSetting = function () end;
SettingsWindow.OnClosed = {};

--- Every setting definition with this ID, wherever the pages put it
local function findDefinition(id)
    local Visited = {};

    local function search(Table)
        if (type(Table) ~= "table" or Visited[Table]) then
            return nil;
        end
        Visited[Table] = true;

        if (rawget(Table, "id") == id and rawget(Table, "type")) then
            return Table;
        end

        for _, Value in pairs(Table) do
            local Found = search(Value);
            if (Found) then return Found; end
        end
    end

    return assert(search(SettingsWindow.Pages), id .. " not found");
end

--- Every widget below a frame that has the given method, the fake frames only know their parent
local Widgets = {};
for _, kind in ipairs({ "Input", "Select", }) do
    local create = UI[kind];
    UI[kind] = function (...)
        local Widget = create(...);
        table.insert(Widgets, { kind = kind, Widget = Widget, });

        return Widget;
    end;
end

--- Build a setting's row, with its widgets in the order they were made
local function build(id)
    Built, Widgets = {}, {};

    local Setting = findDefinition(id);
    local Row = SettingsWindow.Rows:build(UI.Stack(Frames.new("Frame", UIParent)), Setting);
    table.insert(Built, Row);

    local Parts = { Setting = Setting, Row = Row, Selects = {}, Inputs = {}, };
    for _, Made in ipairs(Widgets) do
        table.insert(Made.kind == "Input" and Parts.Inputs or Parts.Selects, Made.Widget);
    end

    Parts.Action, Parts.Mode, Parts.Names = Parts.Selects[1], Parts.Selects[2], Parts.Inputs[1];

    return Parts;
end

local function typeNames(Parts, text)
    Parts.Names:focus();
    Frames.type(Parts.Names, text);
end

--- Enter, the way the edit box reports it
local function submit(Parts)
    Frames.run(Parts.Names.EditBox, "OnEnterPressed");
end

--[[ GARGUL MASTER LOOT ]]

test("Picking Specific players shows the names, ready to type", function ()
    Stored = { [ID] = "random", };
    local Parts = build(ID);
    check(not Parts.Names:IsVisible(), "no names for another action");

    Parts.Action:choose("players");
    equals(Stored[ID], "players:", "nobody yet");
    equals(Parts.Action:getValue(), "players", "the dropdown");
    check(Parts.Names:IsVisible() and Parts.Names.hasFocus, "names shown with the cursor in them");
end);

test("Names are saved with how one of them is picked", function ()
    Stored = { [ID] = "players:", };
    local Parts = build(ID);
    check(not Parts.Names.hasFocus, "opening the page doesn't take the keyboard");

    typeNames(Parts, "Bob,  me, Alice-Other,disenchanter, ");
    submit(Parts);
    equals(Stored[ID], "players:!Bob,!SELF,!Alice-Other,!DE", "first one available");

    equals(Parts.Names:getText(), "Bob, Me, Alice-Other, Disenchanter", "tidied up after typing");

    typeNames(Parts, "Bob,me,Alice-Other,DE");
    submit(Parts);
    equals(Parts.Names:getText(), "Bob, Me, Alice-Other, Disenchanter", "tidied up when nothing changed");

    Parts.Mode:choose("random");
    equals(Stored[ID], "players:Bob,SELF,Alice-Other,DE", "random one");

    local Again = build(ID);
    equals(Again.Mode:getValue(), "random", "mode when it's opened again");
    equals(Again.Names:getText(), "Bob, Me, Alice-Other, Disenchanter", "names when it's opened again");
end);

test("Leaving the names saves them, removing them all keeps Specific players", function ()
    Stored = { [ID] = "players:!Bob", };
    local Parts = build(ID);

    typeNames(Parts, "Alice");
    Parts.Names:clearFocus();
    equals(Stored[ID], "players:!Alice", "saved");

    typeNames(Parts, "");
    Parts.Names:clearFocus();
    equals(Stored[ID], "players:", "nobody");
    check(Parts.Names:IsVisible(), "names still shown");
end);

test("A refresh doesn't touch what's being typed", function ()
    Stored = { [ID] = "players:!Bob", };
    local Parts = build(ID);

    typeNames(Parts, "Bob, Ali");
    Parts.Row:refresh();
    equals(Parts.Names:getText(), "Bob, Ali", "text");
end);

test("Another action hides the names, leaving them doesn't bring them back", function ()
    Stored = { [ID] = "players:!Bob", };
    local Parts = build(ID);

    typeNames(Parts, "Bob, Alice");
    Parts.Action:choose("assign");
    Parts.Names:clearFocus();
    equals(Stored[ID], "assign", "the action");
    check(not Parts.Names:IsVisible(), "names hidden");
end);

test("Specific players count as changed and can be reset", function ()
    Stored = { [ID] = "players:!Bob", };
    local Parts = build(ID);
    local Rows = SettingsWindow.Rows;

    check(not Rows:isDefault(Parts.Setting), "changed");
    Rows:reset(Parts.Setting);
    equals(Stored[ID], "self", "back to the default");
    check(Rows:isDefault(Parts.Setting) and not Parts.Names:IsVisible(), "after the reset");
end);

test("Shared settings say who gets the items", function ()
    local Setting = findDefinition(ID);
    local Rows = SettingsWindow.Rows;

    equals(Rows:describeValue(Setting, Mode.playersAction("!Bob,!SELF")), "First one available: Bob, Me", "first one");
    equals(Rows:describeValue(Setting, Mode.playersAction("Bob,Alice")), "Random one: Bob, Alice", "random one");
    equals(Rows:describeValue(Setting, Mode.playersAction()), "Specific players", "nobody yet");
    equals(Rows:describeValue(Setting, "bogus"), "bogus", "something else");
end);

test("Recipes can go to specific players too", function ()
    local id = "GargulMasterLoot.QualityActions.recipe";
    Stored = { [id] = "assign", };
    local Parts = build(id);

    Parts.Action:choose("players");
    typeNames(Parts, "Bob");
    submit(Parts);
    equals(Stored[id], "players:!Bob", "saved");
end);

--[[ PACKMULE ]]

test("PackMule still saves its players", function ()
    autoLootTarget = "SELF";
    local Parts = build("autoLoot.quality.4");
    check(not Parts.Names:IsVisible(), "no names for Me");

    Parts.Action:choose("players");
    equals(autoLootTarget, "SELF", "nothing saved without names");
    check(Parts.Names:IsVisible() and Parts.Names.hasFocus, "names shown with the cursor in them");

    typeNames(Parts, "Bob, Alice");
    submit(Parts);
    equals(autoLootTarget, "!Bob,!Alice", "first one available");
    Parts.Row:refresh();
    equals(Parts.Action:getValue(), "players", "the dropdown");

    Parts.Mode:choose("random");
    equals(autoLootTarget, "Bob,Alice", "random one");

    local Again = build("autoLoot.quality.4");
    equals(Again.Names:getText(), "Bob, Alice", "names when it's opened again");
    equals(Again.Mode:getValue(), "random", "mode when it's opened again");
end);

test("A refresh of the PackMule page doesn't touch what's being typed", function ()
    autoLootTarget = "!Bob";
    local Parts = build("autoLoot.quality.4");

    typeNames(Parts, "Bob, Ali");
    Parts.Row:refresh();
    equals(Parts.Names:getText(), "Bob, Ali", "text");

    muleProfileID, autoLootTarget = "other", "!Carl";
    Parts.Row:refresh();
    equals(Parts.Names:getText(), "Carl", "another PackMule profile shows its own names");
    muleProfileID = "p";
end);

--[[ ITEM RULES ]]

local RULES = "GargulMasterLoot.ItemRules";

--- The item rule list of a page: a row per item, and the editor for the selected rule below it
local function buildRules(id)
    local Parts = build(id);
    local ListRow = {};

    for _, Made in ipairs(Widgets) do
        local Parent = Made.Widget:GetParent();
        if (Parent and Parent.Remove and Parent.Item) then
            ListRow[Parent.Item.name] = Parent;
        end
    end

    function Parts.row(name)
        for _, Row in pairs(ListRow) do
            if (Row.Item and Row.Item.name == name) then return Row; end
        end
    end

    -- The editor's names box is made after the add and filter boxes
    Parts.Names = Parts.Inputs[3];
    for _, Input in ipairs(Parts.Inputs) do
        if (Input.EditBox and Input ~= Parts.Inputs[1] and Input ~= Parts.Inputs[2]) then
            Parts.Names = Input;
            break;
        end
    end

    return Parts;
end

test("An item rule can go to specific players, every item with that name included", function ()
    Stored = { [RULES] = { [100] = "assign", [101] = "assign", [200] = "random", }, };
    local Parts = buildRules(RULES);
    check(not Parts.Names:IsVisible(), "no names before a rule needs them");

    Parts.row("Sword").Selects[1]:choose("players");
    equals(Stored[RULES][100], "players:", "nobody yet");
    check(Parts.Names:IsVisible() and Parts.Names.hasFocus, "names shown with the cursor in them");

    typeNames(Parts, "Bob, me");
    submit(Parts);
    equals(Stored[RULES][100], "players:!Bob,!SELF", "saved");
    equals(Stored[RULES][101], "players:!Bob,!SELF", "the other sword too");
    equals(Stored[RULES][200], "random", "another item");
    equals(Parts.row("Sword").Selects[1]:getValue(), "players", "the dropdown");
    equals(Parts.row("Sword").Count:getText(), "First one available: Bob, Me", "who gets it");

    Parts.row("Sword").Selects[1]:choose("self");
    equals(Stored[RULES][100], "self", "back to another action");
    check(not Parts.Names:IsVisible(), "names hidden");
end);

test("A new item rule can go to specific players right away", function ()
    Stored = { [RULES] = { [200] = "players:!Alice", }, };
    local Parts = buildRules(RULES);
    local onItemLoadDo, itemIDsNamed = GL.onItemLoadDo, GL.ItemDataManager.itemIDsNamed;
    GL.onItemLoadDo = function (_, IDs, callback) if (type(IDs) == "table") then callback({ { name = Items[IDs[1]], }, }); end end;
    GL.ItemDataManager.itemIDsNamed = function (_, name) return name == "Sword" and { 100, 101, } or { 200, }; end;

    Parts.Selects[1]:choose("players");
    pickItem(101);
    equals(Stored[RULES][100], "players:", "nobody yet");
    check(Parts.Names:IsVisible() and Parts.Names.hasFocus, "names shown with the cursor in them");
    typeNames(Parts, "Bob");
    submit(Parts);
    equals(Stored[RULES][100], "players:!Bob", "saved");
    equals(Stored[RULES][101], "players:!Bob", "the other sword too");

    pickItem(200);
    equals(Stored[RULES][200], "players:!Alice", "adding an item again keeps its players");
    equals(Parts.Names:getText(), "Alice", "and shows them");

    Parts.Selects[1]:choose("random");
    pickItem(200);
    equals(Stored[RULES][200], "random", "another action");
    GL.onItemLoadDo, GL.ItemDataManager.itemIDsNamed = onItemLoadDo, itemIDsNamed;
end);

test("The dropdown of a rule can be seen", function ()
    Stored = { [RULES] = { [100] = "assign", }, };
    local Select = buildRules(RULES).row("Sword").Selects[1];
    equals(Select:GetHeight(), UI:theme().Select.height, "height");
    equals(Select:GetWidth(), UI:theme().Settings.numberWidth * 1.5, "width");
end);

test("Picking another rule while typing saves the names for the rule they belong to", function ()
    Stored = { [RULES] = { [100] = "players:!Bob", [200] = "players:!Alice", }, };
    local Parts = buildRules(RULES);
    Parts.row("Sword"):Click();
    equals(Parts.Names:getText(), "Bob", "names of the sword");

    typeNames(Parts, "Bob, Carl");
    Parts.row("Ring"):Click();
    equals(Stored[RULES][100], "players:!Bob,!Carl", "sword");
    equals(Stored[RULES][200], "players:!Alice", "ring");
    equals(Parts.Names:getText(), "Alice", "names of the ring");
end);

test("Items with the same name but other values are edited one by one", function ()
    Stored = { [RULES] = { [100] = "players:!Bob", [101] = "players:!Alice", }, };
    local Parts = buildRules(RULES);
    local Rows = {};
    for _, Made in ipairs(Widgets) do
        local Row = Made.Widget:GetParent();
        if (Row and Row.Remove and Row.Item and Row.Item.name == "Sword") then Rows[Row.Item.itemID] = Row; end
    end

    check(Rows[100] and Rows[101], "a row for each");
    Rows[101]:Click();
    equals(Parts.Names:getText(), "Alice", "the names of the one that was clicked");
    Parts.Row:refresh();
    equals(Parts.Names:getText(), "Alice", "still after a refresh");
    Rows[100]:Click();
    equals(Parts.Names:getText(), "Bob", "and of the other");

    Rows[101]:Click();
    typeNames(Parts, "Bob");
    submit(Parts);
    equals(Stored[RULES][101], "players:!Bob", "saved for that one");
    check(Parts.Names:IsVisible(), "still selected now they're one entry");
    equals(Parts.Names:getText(), "Bob", "with its names");
end);

test("Removing a rule while typing its names doesn't bring it back", function ()
    Stored = { [RULES] = { [100] = "players:!Bob", [200] = "random", }, };
    local Parts = buildRules(RULES);
    Parts.row("Sword"):Click();
    typeNames(Parts, "Bob, Carl");
    Parts.row("Sword").Remove:Click();
    Parts.Names:clearFocus();
    equals(Stored[RULES][100], nil, "sword");
    equals(Stored[RULES][200], "random", "ring");
    check(not Parts.Names:IsVisible(), "names hidden");
end);

test("PackMule's item rules still take players, also when another rule is picked while typing", function ()
    local Targets = { [100] = "SELF", [200] = "!Alice", };
    GL.PackMule.itemAndNameRules = function ()
        local Rules = {};
        for itemID, target in pairs(Targets) do table.insert(Rules, { itemID = itemID, Rule = { target = target, }, }); end
        return Rules, {};
    end;
    GL.PackMule.setItemTarget = function (_, itemIDs, target)
        for _, itemID in ipairs(itemIDs) do Targets[itemID] = target; end
        for _, Row in ipairs(Built) do Row:refresh(); end
    end;

    local Parts = buildRules("autoLoot.itemRules");
    Parts.row("Sword").Selects[1]:choose("players");
    equals(Targets[100], "SELF", "nothing saved without names");
    check(Parts.Names:IsVisible(), "names shown");

    typeNames(Parts, "Bob");
    submit(Parts);
    equals(Targets[100], "!Bob", "saved");

    typeNames(Parts, "Bob, Carl");
    Parts.row("Ring"):Click();
    equals(Targets[100], "!Bob,!Carl", "sword");
    equals(Targets[200], "!Alice", "ring");
    equals(Parts.Names:getText(), "Alice", "names of the ring");
end);

test("Check an item says what happens and what decided it", function ()
    Stored = { [RULES] = { [100] = "players:!Bob", }, [ID] = "random", };
    local explain;
    local checker = SettingsWindow.RuleList.checker;
    SettingsWindow.RuleList.checker = function (_, _, Config) explain = Config.explain; end;
    findDefinition("gml.checker").build();
    SettingsWindow.RuleList.checker = checker;

    local function said(Details)
        Details.classID, Details.bindType = Details.classID or 2, 2;
        return table.concat(explain(Details), " / ");
    end

    GL.Data.Constants.TradableItems, GL.Data.Constants.UntradableItems = {}, { 300, };
    equals(said({ id = 100, quality = 4, }), "Goes to: First one available: Bob / Decided by: Item rule", "item rule");
    equals(said({ id = 101, quality = 4, }), "Goes to: First one available: Bob / Decided by: Item rule", "same name");
    equals(said({ id = 200, quality = 4, }), "Random: everyone with free bag space Greeds / Decided by: 4 quality rule", "quality");
    equals(said({ id = 100, quality = 5, }), "Goes to: First one available: Bob / Decided by: Item rule", "legendary with a rule");
    equals(said({ id = 200, quality = 5, }), "Assign: you pick who gets it / Decided by: Legendary items are assigned by hand unless they have an item rule", "legendary");
    equals(said({ id = 300, quality = 4, }), "Assign: you pick who gets it / Decided by: Items that can't be traded are skipped", "untradable");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("SettingsPlayers: all tests passed");
