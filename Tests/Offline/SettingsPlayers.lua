--[[
    Offline tests for settings that give items to specific players, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SettingsPlayers.lua

    Loads the real quality rows and item rules of the Gargul Master Loot and PackMule pages, PackMule itself and the
    UI library with fake frames. Covers picking Specific players, typing names and classes, how one of them is picked, switching
    back, refreshing while typing, resetting, how the setting is described, picking another rule while typing, new
    PackMule item and name rules for specific players, renaming name rules (Auto roll's too), lists without rules and
    what "Check an item" says about Gargul Master Loot, and rules grouped by the instance their items drop in. Not part of
    the TOC.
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
local warned;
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
    GetItemInfoInstant = function (itemID) return tonumber(itemID), Items[tonumber(itemID)] and "Armor" or nil; end,
    onItemLoadDo = function () end,
    GargulMasterLoot = {},
    Profiles = { NAMESPACE_PACKMULE = "PackMule", getActiveProfileID = function () return muleProfileID; end, },
    isEra = true,
    registerForInit = function () end,
    warning = function (_, message) warned = message; end,
    addRealm = function (_, name) return name:find("-", 1, true) and name or name .. "-Realm"; end,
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
loadFunction("Utils/Items.lua", "function GL:getItemIDFromLink");
loadFunction("Utils/Misc.lua", "function GL:higherThanZero");

for _, path in ipairs({
    "UI/Widgets/ItemIcon.lua",
    "Classes/ItemDataManager.lua",
    "Classes/PackMule.lua",
    "Classes/GargulMasterLoot/Mode.lua",
    "Interface/Settings/Rows.lua",
    "Interface/Settings/RuleList.lua",
    "Interface/Settings/Pages/GargulMasterLoot.lua",
    "Interface/Settings/Pages/AutomaticLoot.lua",
    "Interface/Settings/Pages/AutoRoll.lua",
}) do
    Frames.load(ROOT, path, GL);
end

local itemAndNameRules, setItemTarget = GL.PackMule.itemAndNameRules, GL.PackMule.setItemTarget;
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
for _, kind in ipairs({ "Input", "Select", "Text", }) do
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

    local Parts = { Setting = Setting, Row = Row, Selects = {}, Inputs = {}, Texts = {}, };
    for _, Made in ipairs(Widgets) do
        table.insert(Parts[Made.kind .. "s"], Made.Widget);
    end

    --- Whether a text can be seen
    function Parts.says(text)
        for _, Text in ipairs(Parts.Texts) do
            if (Text:getText() == text and Text:IsVisible()) then return true; end
        end

        return false;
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

    typeNames(Parts, "Bob,  ME, Alice-Other,DISENCHANTER , ");
    submit(Parts);
    equals(Stored[ID], "players:!Bob,!SELF,!Alice-Other,!DE", "first one available");

    equals(Parts.Names:getText(), "Bob, ME, Alice-Other, DISENCHANTER", "tidied up after typing");

    typeNames(Parts, "Bob,SELF,Alice-Other,DE");
    submit(Parts);
    equals(Parts.Names:getText(), "Bob, ME, Alice-Other, DISENCHANTER", "tidied up when nothing changed");

    Parts.Mode:choose("random");
    equals(Stored[ID], "players:Bob,SELF,Alice-Other,DE", "random one");

    local Again = build(ID);
    equals(Again.Mode:getValue(), "random", "mode when it's opened again");
    equals(Again.Names:getText(), "Bob, ME, Alice-Other, DISENCHANTER", "names when it's opened again");
end);

test("Players can be called Me, Disenchanter or De", function ()
    Stored = { [ID] = "players:", };
    local Parts = build(ID);

    typeNames(Parts, "Me, disenchanter, De, Random");
    submit(Parts);
    equals(Stored[ID], "players:!Me,!disenchanter,!De-Realm,!Random-Realm", "saved as players");
    equals(Parts.Names:getText(), "Me, disenchanter, De-Realm, Random-Realm", "shown as players");

    local Names = GL.PackMule:targetPlayers("!Me,!disenchanter,!De-Realm,!Random-Realm");
    equals(table.concat(Names, " "), "Me disenchanter De-Realm Random-Realm", "and used as players");
end);

test("Rules saved by older versions keep working", function ()
    local function read(target)
        local kind, Names = GL.PackMule:parseTarget(target);

        return kind .. " " .. table.concat(Names, " ");
    end

    equals(read("self"), "SELF ", "any case");
    equals(read("!Bob,!self,!De"), "players Bob SELF DE", "in a list too");
    equals(read("!Bob,!SELF,!DE"), "players Bob SELF DE", "and the way they're stored now");

    Stored = { [ID] = "players:!Bob,!self", };
    local Parts = build(ID);
    equals(Parts.Names:getText(), "Bob, ME", "shown the way it's typed now");
    Parts.Names:focus();
    Parts.Names:clearFocus();
    equals(Stored[ID], "players:!Bob,!SELF", "still you after leaving the names");
end);

test("Custom targets use the same words", function ()
    autoLootTarget = "!Bob,SELF,RR";
    local Parts = build("autoLoot.quality.4");
    local Custom = Parts.Inputs[2];
    equals(Custom:getText(), "!Bob,ME,RR", "shown");

    Custom:focus();
    Frames.type(Custom, "!Bob, !DISENCHANTER, Me, RR");
    Custom:clearFocus();
    equals(autoLootTarget, "!Bob, !DE, Me, RR", "saved, Me is a player");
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

    equals(Rows:describeValue(Setting, Mode.playersAction("!Bob,!SELF")), "First one available: Bob, ME", "first one");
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

test("Classes can be picked next to the names", function ()
    Stored = { [ID] = "players:!Bob", };
    local Parts = build(ID);
    local Classes = Parts.Selects[3];
    check(Classes:IsVisible(), "shown with the names");
    check(not next(Classes:getValue()), "nothing ticked without classes");

    Classes:choose("PRIEST");
    equals(Stored[ID], "players:!Bob,!PRIEST", "added to the end and saved");
    equals(Parts.Names:getText(), "Bob, PRIEST", "shown in the names");

    Classes:choose("HUNTER");
    Classes:choose("PRIEST");
    equals(Stored[ID], "players:!Bob,!HUNTER", "unticking removes it");

    local Again = build(ID);
    check(Again.Selects[3]:getValue().HUNTER, "ticked when it's opened again");
end);

test("Classes can be typed in capitals, a player called Hunter stays a player", function ()
    Stored = { [ID] = "players:", };
    local Parts = build(ID);
    local Classes = Parts.Selects[3];

    typeNames(Parts, "Hunter, MAGE");
    check(Classes:getValue().MAGE and not Classes:getValue().HUNTER, "the typed class is ticked while typing");
    submit(Parts);
    equals(Stored[ID], "players:!Hunter,!MAGE", "saved");

    local Names = GL.PackMule:targetPlayers("!Hunter,!MAGE");
    equals(GL.PackMule:classToken(Names[1]), nil, "Hunter is a player");
    equals(GL.PackMule:classToken(Names[2]), "MAGE", "MAGE is a class");
end);

test("Classes are described in the player's language", function ()
    local Setting = findDefinition(ID);
    local Rows = SettingsWindow.Rows;
    local Localized, tocVersion = _G.LOCALIZED_CLASS_NAMES_MALE, GL.tocVersion;
    _G.LOCALIZED_CLASS_NAMES_MALE, GL.tocVersion = { HUNTER = "Jäger", PRIEST = "Priester", }, 11508;

    equals(Rows:describeValue(Setting, Mode.playersAction("!Hunter,!HUNTER,!PRIEST")), "First one available: Hunter, Jäger, Priester", "names");

    local Options = build(ID).Selects[3].Options;
    local Texts = {};
    for _, Option in ipairs(Options) do
        table.insert(Texts, Option.name);
    end
    check(Options[1].text:find("|c", 1, true) == 1, "in class colors");
    equals(table.concat(Texts, " "), "DRUID Jäger MAGE PALADIN Priester ROGUE SHAMAN WARLOCK WARRIOR", "the picker, sorted by name");

    _G.LOCALIZED_CLASS_NAMES_MALE, GL.tocVersion = Localized, tocVersion;
end);

test("Only the classes a client has can be picked or typed", function ()
    local tocVersion = GL.tocVersion;
    local function classes(version)
        GL.tocVersion = version;
        return table.concat(GL.PackMule:classes(), " ");
    end

    local original = "WARRIOR PALADIN HUNTER ROGUE PRIEST SHAMAN MAGE WARLOCK DRUID";
    equals(classes(11508), original, "Era");
    equals(classes(20505), original, "The Burning Crusade");
    equals(classes(30405), "WARRIOR PALADIN HUNTER ROGUE PRIEST DEATHKNIGHT SHAMAN MAGE WARLOCK DRUID", "Wrath");
    equals(classes(50503), "WARRIOR PALADIN HUNTER ROGUE PRIEST DEATHKNIGHT SHAMAN MAGE WARLOCK MONK DRUID", "Mists");
    equals(classes(110200), "WARRIOR PALADIN HUNTER ROGUE PRIEST DEATHKNIGHT SHAMAN MAGE WARLOCK MONK DRUID DEMONHUNTER EVOKER", "Retail");

    GL.tocVersion = 11508;
    equals(GL.PackMule:classToken("DEATHKNIGHT"), nil, "no death knights in Era");
    equals(#build(ID).Selects[3].Options, 9, "or in its picker");
    GL.tocVersion = 50503;
    equals(GL.PackMule:classToken(" MONK "), "MONK", "monks in Mists");
    equals(#build(ID).Selects[3].Options, 11, "and in its picker");

    GL.tocVersion = tocVersion;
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

test("How to separate names stays visible while typing", function ()
    local accent = "|c" .. UI:hex(UI:color("accent"));
    local hint = ("Player names or classes like %sHUNTER|r, separated by commas. %sME|r is you, %sDISENCHANTER|r is your disenchanter"):format(accent, accent, accent);
    local customHint = "Player names and placeholders, separated by commas";

    autoLootTarget = "!Bob";
    local Parts = build("autoLoot.quality.4");
    typeNames(Parts, "Bob, Ali");
    check(Parts.says(hint) and not Parts.says(customHint), "specific players");

    Parts.Names:clearFocus();
    autoLootTarget = "!Bob,RR";
    Parts.Row:refresh();
    check(Parts.says(customHint) and not Parts.says(hint), "custom");

    autoLootTarget = "SELF";
    Parts.Row:refresh();
    check(not Parts.says(hint) and not Parts.says(customHint), "neither for Me");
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

--- The rows of the list that show a rule, rows are reused so look them up again after every change
local function ruleRows()
    local Rows, Seen = {}, {};

    for _, Made in ipairs(Widgets) do
        local Row = Made.Widget:GetParent();
        if (Row and Row.Remove and Row.Item and not Row.Item.isEditor and Row:IsShown() and not Seen[Row]) then
            Seen[Row] = true;
            table.insert(Rows, Row);
        end
    end

    return Rows;
end

--- The item rule list of a page: a row per item, and the editor for the selected rule under it
local function buildRules(id)
    local Parts = build(id);

    function Parts.row(name, itemID)
        for _, Row in ipairs(ruleRows()) do
            if (Row.Item.name == name and (not itemID or Row.Item.itemID == itemID)) then return Row; end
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

    typeNames(Parts, "Bob, ME");
    submit(Parts);
    equals(Stored[RULES][100], "players:!Bob,!SELF", "saved");
    equals(Stored[RULES][101], "players:!Bob,!SELF", "the other sword too");
    equals(Stored[RULES][200], "random", "another item");
    equals(Parts.row("Sword").Selects[1]:getValue(), "players", "the dropdown");
    equals(Parts.row("Sword").Count:getText(), "First one available: Bob, ME", "who gets it");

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
    local function sword(itemID) return Parts.row("Sword", itemID); end

    check(sword(100) and sword(101), "a row for each");
    sword(101):Click();
    equals(Parts.Names:getText(), "Alice", "the names of the one that was clicked");
    Parts.Row:refresh();
    equals(Parts.Names:getText(), "Alice", "still after a refresh");
    sword(100):Click();
    equals(Parts.Names:getText(), "Bob", "and of the other");

    sword(101):Click();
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

--- The list row a widget is in, and the editor panel when that's the row under a rule
local function rowOf(Widget)
    local Child, Frame = nil, Widget;
    while (Frame and not Frame.Item) do
        Child, Frame = Frame, Frame:GetParent();
    end

    return Frame, Child;
end

test("The names open right under the clicked rule, in the list", function ()
    Stored = { [RULES] = { [100] = "players:!Bob", [200] = "players:!Alice", [101] = "self", }, };
    local Parts = buildRules(RULES);

    Parts.row("Ring"):Click();
    local Row = rowOf(Parts.Names);
    check(Row and Row.Item.isEditor and Parts.Names:IsVisible(), "in the list");
    equals(Row.index, Parts.row("Ring").index + 1, "right under the ring");
    equals(Parts.Names:getText(), "Alice", "its names");

    Parts.row("Sword", 100):Click();
    equals(rowOf(Parts.Names).index, Parts.row("Sword", 100).index + 1, "moves along to the next rule that's clicked");
    equals(Parts.Names:getText(), "Bob", "with its names");

    Parts.row("Sword", 100).Selects[1]:choose("self");
    check(not Parts.Names:IsVisible(), "gone once the rule doesn't need names");
    for _, Row in ipairs(ruleRows()) do
        check(Row.Remove:IsShown() and Row.Name:IsShown(), "every rule still shows: " .. tostring(Row.Item.name));
    end
    local List = Parts.row("Ring").List;
    for _, Entry in ipairs(List.Items) do
        check(not Entry.isEditor, "no empty row left behind");
    end
end);

test("The editor's row has no rule parts and is as tall as the editor", function ()
    Stored = { [RULES] = { [100] = "players:!Bob", [200] = "random", }, };
    local Parts = buildRules(RULES);
    Parts.row("Sword"):Click();
    UI:flush();

    local Row, Editor = rowOf(Parts.Names);
    check(not Row:IsMouseEnabled(), "can't be clicked");
    check(not Row.Remove:IsShown() and not Row.Name:IsShown() and not Row.Selects[1]:IsShown() and not Row.Icon:IsShown(), "no rule parts");
    check(Editor:GetHeight() > Parts.row("Ring"):GetHeight(), "taller than a rule");
    equals(Row:GetHeight(), Editor:GetHeight(), "the row fits the editor");
end);

test("Picking a rule at the bottom of the list scrolls its editor into view", function ()
    local Rules = {};
    for itemID = 300, 311 do
        Items[itemID], Rules[itemID] = ("Item %d"):format(itemID), "players:!Bob";
    end
    Stored = { [RULES] = Rules, };
    local Parts = buildRules(RULES);
    local List = Parts.row("Item 300").List;
    equals(List.offset, 0, "at the top");

    Parts.row("Item 309"):Click();
    check(Parts.Names:IsVisible(), "the editor shows");
    equals(List.offset, 1, "scrolled just far enough");
    check(Parts.row("Item 309"), "and the rule is still there");

    for itemID = 300, 311 do
        Items[itemID] = nil;
    end
end);

--- Like the game: the edit box that has the keyboard
local function trackKeyboardFocus(Parts)
    _G.GetCurrentKeyBoardFocus = function ()
        return Parts.Names.hasFocus and Parts.Names.EditBox or nil;
    end;
end

test("The editor keeps what's typed when the rules above it change", function ()
    Stored = { [RULES] = { [100] = "players:!Bob", }, };
    local Parts = buildRules(RULES);
    trackKeyboardFocus(Parts);
    Parts.row("Sword"):Click();
    typeNames(Parts, "Bob, Carl");

    Stored[RULES][200] = "random";
    Parts.Row:refresh();
    equals(Parts.row("Ring").index, 1, "a new rule above it");
    check(Parts.Names.hasFocus and Parts.Names:IsVisible(), "still typing");
    equals(rowOf(Parts.Names).index, Parts.row("Sword").index + 1, "under its own rule");
    equals(Parts.Names:getText(), "Bob, Carl", "what's typed");
    equals(Stored[RULES][100], "players:!Bob", "not saved yet");
    _G.GetCurrentKeyBoardFocus = nil;
end);

test("Scrolling the editor away saves what's typed", function ()
    local Rules = {};
    for itemID = 300, 311 do
        Items[itemID], Rules[itemID] = ("Item %d"):format(itemID), "players:!Bob";
    end
    Stored = { [RULES] = Rules, };
    local Parts = buildRules(RULES);
    trackKeyboardFocus(Parts);
    Parts.row("Item 300"):Click();
    typeNames(Parts, "Carl");

    Parts.row("Item 305").List:scrollBy(-3);
    check(not Parts.Names:IsVisible() and not Parts.Names.hasFocus, "gone, and so is the keyboard");
    equals(Stored[RULES][300], "players:!Carl", "saved");

    Parts.row("Item 305").List:scrollBy(3);
    check(Parts.Names:IsVisible(), "back when it scrolls into view");
    equals(Parts.Names:getText(), "Carl", "with the names");

    _G.GetCurrentKeyBoardFocus = nil;
    for itemID = 300, 311 do
        Items[itemID] = nil;
    end
end);

test("A new rule the filter hides still opens its names", function ()
    Stored = { [RULES] = { [200] = "random", }, };
    local Parts = buildRules(RULES);
    local onItemLoadDo, itemIDsNamed = GL.onItemLoadDo, GL.ItemDataManager.itemIDsNamed;
    GL.onItemLoadDo = function (_, IDs, callback) if (type(IDs) == "table") then callback({ { name = Items[IDs[1]], }, }); end end;
    GL.ItemDataManager.itemIDsNamed = function (_, name) return name == "Sword" and { 100, 101, } or { 200, }; end;

    Frames.type(Parts.Inputs[2], "ring");
    Parts.Selects[1]:choose("players");
    pickItem(100);
    equals(Parts.Inputs[2]:getText(), "", "the filter is cleared");
    check(Parts.row("Sword") and Parts.Names:IsVisible() and Parts.Names.hasFocus, "the names show, ready to type");
    equals(rowOf(Parts.Names).index, Parts.row("Sword").index + 1, "under the new rule");

    GL.onItemLoadDo, GL.ItemDataManager.itemIDsNamed = onItemLoadDo, itemIDsNamed;
end);

test("The names get their own line, the dropdowns go below them", function ()
    Stored = { [ID] = "players:!Bob", };
    local Parts = build(ID);
    local Line = Parts.Mode:GetParent();

    check(Parts.Names:GetParent() ~= Line, "names on their own line");
    equals(Parts.Selects[3]:GetParent(), Line, "classes next to how one is picked");
    equals(Line.Children[1], Parts.Selects[3], "classes first");
    equals(Parts.Names:GetParent().Children[1], Parts.Names, "the names above the dropdowns");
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

--- PackMule's own rules, saved in a table. Returns the target of a rule
local function useMuleRules(Rules)
    local Mule = GL.PackMule;
    Mule.itemAndNameRules, Mule.setItemTarget = itemAndNameRules, setItemTarget;
    Mule.activeRules = function () return Rules; end;
    Mule.saveRules = function (_, New)
        Rules = New;
        for _, Row in ipairs(Built) do Row:refresh(); end
    end;

    return function (item)
        for _, Rule in ipairs(Rules) do
            if (Rule.item == item) then return Rule.target; end
        end
    end;
end

test("A new PackMule item rule can go to specific players right away", function ()
    local target = useMuleRules({ { item = "200", target = "!Alice", }, });
    local Parts = buildRules("autoLoot.itemRules");
    local onItemLoadDo, itemIDsNamed = GL.onItemLoadDo, GL.ItemDataManager.itemIDsNamed;
    GL.onItemLoadDo = function (_, IDs, callback) if (type(IDs) == "table") then callback({ { name = Items[IDs[1]], }, }); end end;
    GL.ItemDataManager.itemIDsNamed = function (_, name) return name == "Sword" and { 100, 101, } or { 200, }; end;

    Parts.Selects[1]:choose("players");
    pickItem(101);
    equals(target("100"), "IGNORE", "nobody gets it without names");
    check(Parts.Names:IsVisible() and Parts.Names.hasFocus, "names shown with the cursor in them");

    typeNames(Parts, "Bob, ME");
    submit(Parts);
    equals(target("100"), "!Bob,!SELF", "saved");
    equals(target("101"), "!Bob,!SELF", "the other sword too");

    pickItem(200);
    equals(target("200"), "!Alice", "adding an item again keeps its players");
    equals(Parts.Names:getText(), "Alice", "and shows them");
    GL.onItemLoadDo, GL.ItemDataManager.itemIDsNamed = onItemLoadDo, itemIDsNamed;
end);

test("A new PackMule name rule can go to specific players right away", function ()
    local target = useMuleRules({ { item = "*Plans*", target = "!Alice", }, });
    local Parts = build("autoLoot.nameRules");
    local NameInput, Names = Parts.Inputs[1], Parts.Inputs[4];
    Parts.Names = Names;

    Parts.Selects[1]:choose("players");
    NameInput:focus();
    Frames.type(NameInput, "Formula");
    Frames.run(NameInput.EditBox, "OnEnterPressed");
    equals(target("*Formula*"), "IGNORE", "nobody gets it without names");
    check(Names:IsVisible() and Names.hasFocus, "names shown with the cursor in them");

    typeNames(Parts, "Bob");
    submit(Parts);
    equals(target("*Formula*"), "!Bob", "saved");

    Frames.type(NameInput, "plans");
    Frames.run(NameInput.EditBox, "OnEnterPressed");
    equals(target("*Plans*"), "!Alice", "adding a name again keeps its players");
    equals(Names:getText(), "Alice", "and shows them");
end);

test("The dropdown of a PackMule rule stays on Specific players while it has no names", function ()
    local target = useMuleRules({ { item = "100", target = "SELF", }, { item = "200", target = "DE", }, });
    local Parts = buildRules("autoLoot.itemRules");
    local function shown(name) return Parts.row(name).Selects[1]:getValue(); end

    Parts.row("Sword").Selects[1]:choose("players");
    equals(shown("Sword"), "players", "the picked rule");
    equals(shown("Ring"), "DE", "another rule");
    check(Parts.Names.hasFocus, "the cursor is in the names");
    equals(target("100"), "SELF", "nothing saved without names");

    Parts.row("Sword").Selects[1]:choose("SELF");
    equals(shown("Sword"), "SELF", "changed your mind");
    check(not Parts.Names:IsVisible(), "names hidden");

    Parts.row("Sword").Selects[1]:choose("players");
    Parts.row("Ring"):Click();
    equals(shown("Sword"), "SELF", "another rule was picked instead");
end);

--- A list of name rules: its rows, and the name of the selected rule below it
local function buildNameRules(id)
    local Parts = build(id);
    Parts.Name, Parts.Names = Parts.Inputs[3], Parts.Inputs[4];

    for _, Select in ipairs(Parts.Selects) do
        if (Select:GetParent() == Parts.Name:GetParent()) then Parts.Match = Select; end
    end

    function Parts.row(name)
        for _, Row in ipairs(ruleRows()) do
            if (Row.Item.name == name) then return Row; end
        end
    end

    function Parts.rename(text)
        Parts.Name:focus();
        Frames.type(Parts.Name, text);
        Frames.run(Parts.Name.EditBox, "OnEnterPressed");
    end

    return Parts;
end

test("The name of a PackMule name rule can be changed", function ()
    local target = useMuleRules({ { item = "* zandalarian *", target = "!Bob", }, { item = "Plans*", target = "DE", }, });
    local Parts = buildNameRules("autoLoot.nameRules");
    check(not Parts.Name:IsVisible(), "nothing to edit before a rule is picked");

    Parts.row("* zandalarian *"):Click();
    check(Parts.Name:IsVisible() and not Parts.Name.hasFocus, "shown after a click, without taking the keyboard");
    equals(Parts.Name:getText(), " zandalarian ", "the text");
    equals(Parts.Match:getValue(), "contains", "and how it matches");

    Parts.rename("Zandalarian ");
    equals(target("*Zandalarian *"), "!Bob", "renamed, with its players");
    equals(target("* zandalarian *"), nil, "the old name is gone");
    check(Parts.Name:IsVisible() and Parts.Names:IsVisible(), "still selected");
    equals(Parts.Names:getText(), "Bob", "with its players");

    Parts.Match:choose("starts");
    equals(target("Zandalarian *"), "!Bob", "another match");

    Parts.rename("  ");
    equals(Parts.Name:getText(), "Zandalarian ", "an empty name puts the old one back");
    equals(target("Zandalarian *"), "!Bob", "and changes nothing");
end);

test("A name that's taken is refused and stays marked until it's fixed", function ()
    local target = useMuleRules({ { item = "*Bolt*", target = "SELF", }, { item = "*Plans*", target = "DE", }, });
    local Parts = buildNameRules("autoLoot.nameRules");
    warned = nil;

    Parts.row("*Bolt*"):Click();
    Parts.rename("plans");
    equals(warned, "There's already a rule for this name", "warning");
    check(Parts.Name.isInvalid, "marked");
    equals(target("*Bolt*") .. target("*Plans*"), "SELFDE", "nothing changed");
    Parts.Row:refresh();
    equals(Parts.Name:getText(), "plans", "still there to fix");

    Parts.rename("Cloth");
    check(not Parts.Name.isInvalid, "fixed");
    equals(target("*Cloth*"), "SELF", "saved");
end);

test("A name that's being typed goes to its own rule, or nowhere when that's removed", function ()
    local target = useMuleRules({ { item = "*Bolt*", target = "SELF", }, { item = "*Plans*", target = "DE", }, });
    local Parts = buildNameRules("autoLoot.nameRules");

    Parts.row("*Bolt*"):Click();
    Parts.Name:focus();
    Frames.type(Parts.Name, "Cloth");
    Parts.Row:refresh();
    equals(Parts.Name:getText(), "Cloth", "a refresh doesn't touch it");
    Parts.row("*Plans*"):Click();
    equals(target("*Cloth*"), "SELF", "saved when another rule is picked");
    equals(target("*Plans*"), "DE", "the other rule keeps its name");
    equals(Parts.Name:getText(), "Plans", "and shows it");

    Parts.Name:focus();
    Frames.type(Parts.Name, "Recipe");
    Parts.row("*Plans*").Remove:Click();
    Parts.Name:clearFocus();
    equals(target("*Plans*"), nil, "removed");
    equals(target("*Recipe*"), nil, "and not back under another name");
end);

test("The list shows a name while it's typed, clicking away saves it", function ()
    local target = useMuleRules({ { item = "*Bolt*", target = "!Bob", }, { item = "*Plans*", target = "DE", }, });
    local Parts = buildNameRules("autoLoot.nameRules");
    local Row, Other = Parts.row("*Bolt*"), Parts.row("*Plans*");
    local function shows(pattern, message)
        equals(Row.Name:getText(), GL.PackMule:describeNamePattern(pattern), message);
        equals(Other.Name:getText(), GL.PackMule:describeNamePattern("*Plans*"), message .. ", the other rule");
    end

    Row:Click();
    Parts.Name:focus();
    Frames.type(Parts.Name, "Clo");
    shows("*Clo*", "while typing");
    equals(target("*Bolt*"), "!Bob", "not saved yet");
    equals(target("*Clo*"), nil, "no rule for half a name");

    Frames.type(Parts.Name, "Cloth");
    Frames.clickAway(Parts.Name);
    equals(target("*Cloth*"), "!Bob", "saved by clicking away");
    shows("*Cloth*", "after saving");

    Parts.Name:focus();
    Frames.type(Parts.Name, "");
    shows("*Cloth*", "an empty name shows the saved one");
    Frames.type(Parts.Name, "plans");
    shows("*plans*", "a taken name shows while typing");
    Frames.clickAway(Parts.Name);
    check(Parts.Name.isInvalid, "then it's marked");
    shows("*Cloth*", "and the list is back to the saved name");

    Parts.Name:focus();
    Frames.type(Parts.Name, "Silk");
    check(not Parts.Name.isInvalid, "typing removes the mark");
    shows("*Silk*", "and the list follows again");
    Parts.Name:clearFocus();

    typeNames(Parts, "Alice");
    Frames.clickAway(Parts.Names);
    equals(target("*Silk*"), "!Alice", "player names are saved by clicking away too");
end);

test("The list shows players while they're typed", function ()
    local target = useMuleRules({ { item = "*Bolt*", target = "!Bob", }, { item = "*Plans*", target = "!Carl", }, { item = "*Silk*", target = "!Bob,RR", }, });
    local Parts = buildNameRules("autoLoot.nameRules");
    local name = "*Bolt*";
    local function shows(text, message) equals(Parts.row(name).Count:getText(), text, message); end

    Parts.row(name):Click();
    typeNames(Parts, "Bob, De");
    shows("First one available: Bob, De", "PackMule, halfway a name");
    typeNames(Parts, "Bob, Dennis, ME");
    shows("First one available: Bob, Dennis, ME", "PackMule");
    equals(Parts.row("*Plans*").Count:getText(), "First one available: Carl", "not on another rule");
    equals(target("*Bolt*"), "!Bob", "not saved yet");
    typeNames(Parts, "");
    shows("First one available: Bob", "without names it shows who gets it now");
    Parts.Names:clearFocus();
    shows("First one available: Bob", "also afterwards");

    typeNames(Parts, "Alice");
    Frames.clickAway(Parts.Names);
    equals(target("*Bolt*"), "!Alice", "saved");
    shows("First one available: Alice", "after saving");

    name = "*Silk*";
    Parts.row(name):Click();
    local Custom = Parts.Inputs[5];
    Custom:focus();
    Frames.type(Custom, "!Bob,ME,RR");
    shows("!Bob,ME,RR", "custom");
    Custom:clearFocus();
    equals(target("*Silk*"), "!Bob,SELF,RR", "custom saved");
    shows("!Bob,ME,RR", "custom after saving");

    Stored = { [RULES] = { [100] = "players:!Bob", [200] = "random", }, };
    Parts = buildRules(RULES);
    name = "Sword";
    Parts.row(name):Click();
    typeNames(Parts, "Bob, Alice");
    shows("First one available: Bob, Alice", "Gargul Master Loot");
    equals(Stored[RULES][100], "players:!Bob", "Gargul Master Loot isn't saved yet");
    typeNames(Parts, "Bob, , ");
    Parts.Names:clearFocus();
    shows("First one available: Bob", "nothing changed in the end");
end);

test("Clicking in the list while typing does what you clicked, not something for the rule that moved there", function ()
    local target = useMuleRules({ { item = "*Bolt*", target = "SELF", }, { item = "*Plans*", target = "DE", }, { item = "*Silk*", target = "RR", }, });
    local Parts = buildNameRules("autoLoot.nameRules");

    -- Saving "Zeal" moves Bolt from the first row to the last, so every other rule moves up
    Parts.row("*Bolt*"):Click();
    local Plans = Parts.row("*Plans*");
    Parts.Name:focus();
    Frames.type(Parts.Name, "Zeal");
    check(Plans.List, "a row knows its list");
    Frames.clickAway(Parts.Name, Plans.List);
    equals(Plans.Item.name, "*Plans*", "a dropdown that was opened stays with its rule");
    equals(target("*Zeal*"), nil, "so nothing is saved yet");
    Frames.clickAway(Parts.Name, Plans.List, function ()
        equals(Plans.Item.name, "*Plans*", "nothing moved yet");
        Plans.Remove:Click();
    end);
    equals(target("*Plans*"), nil, "the clicked rule is removed");
    equals(target("*Silk*"), "RR", "the one below it stays");
    equals(Parts.Name:getText(), "Zeal", "what was typed stays too");

    Frames.clickAway(Parts.Name);
    equals(target("*Zeal*"), "SELF", "and is saved afterwards");

    Parts.row("*Zeal*"):Click();
    Parts.Name:focus();
    Frames.type(Parts.Name, "Aged");
    local Silk = Parts.row("*Silk*");
    Frames.clickAway(Parts.Name, Silk.List, function () Silk:Click(); end);
    equals(target("*Aged*"), "SELF", "saved when another rule is picked");
    equals(Parts.Name:getText(), "Silk", "the clicked rule is picked");
end);

test("A name rule can't become an item rule", function ()
    local target = useMuleRules({ { item = "Bolt", target = "SELF", }, });
    local Parts = buildNameRules("autoLoot.nameRules");

    Parts.row("Bolt"):Click();
    Parts.rename("17966");
    equals(target("Bolt"), "SELF", "still a name rule");
    equals(Parts.Name:getText(), "Bolt", "the name is back");
end);

test("Custom text is saved to its own rule when another one is picked", function ()
    local target = useMuleRules({ { item = "*Bolt*", target = "!Bob,RR", }, { item = "*Plans*", target = "!Carl,RR", }, { item = "*Silk*", target = "SELF", }, });
    local Parts = buildNameRules("autoLoot.nameRules");
    local Custom = Parts.Inputs[5];

    Parts.row("*Bolt*"):Click();
    Custom:focus();
    Frames.type(Custom, "!Alice,RR");
    Parts.row("*Plans*"):Click();
    equals(target("*Bolt*"), "!Alice,RR", "saved");
    equals(target("*Plans*"), "!Carl,RR", "the other one is unchanged");
    equals(Custom:getText(), "!Carl,RR", "and shown");

    Custom:focus();
    Frames.type(Custom, "!Dave,RR");
    Parts.row("*Silk*"):Click();
    equals(target("*Plans*"), "!Dave,RR", "also when the next rule isn't custom");
    equals(target("*Silk*"), "SELF", "which stays what it is");
end);

test("Two rules that become one don't select the rule below them", function ()
    local target = useMuleRules({ { item = "100", target = "SELF", }, { item = "101", target = "DE", }, { item = "300", target = "!Alice", }, });
    Items[300] = "Trinket";
    local Parts = buildNameRules("autoLoot.itemRules");

    for _, Made in ipairs(Widgets) do
        local Row = Made.Widget:GetParent();
        if (Row and Row.Remove and Row.Item and Row.Item.itemID == 101) then
            Row.Selects[1]:choose("SELF");
            break;
        end
    end

    equals(target("101"), "SELF", "changed");
    check(Parts.row("Sword").selected, "the changed rule is selected");
    check(not Parts.row("Trinket").selected, "the one below it isn't");
    check(not Parts.Inputs[3]:IsVisible(), "and its players aren't shown");
    Items[300] = nil;
end);

test("An item that doesn't exist says so", function ()
    useMuleRules({ { item = "133655", target = "SELF", }, { item = "100", target = "SELF", }, });
    local Parts = buildNameRules("autoLoot.itemRules");
    check(Parts.says("Unknown item ID: 133655"), "an icon ID instead of an item ID");
    check(Parts.says("Sword"), "a real item");
end);

test("A new rule still asks for its players after its name was changed", function ()
    local target = useMuleRules({ { item = "*Bolt*", target = "SELF", }, });
    local Parts = buildNameRules("autoLoot.nameRules");

    Parts.row("*Bolt*").Selects[1]:choose("players");
    Parts.rename("Cloth");
    check(Parts.Names:IsVisible(), "names still shown");
    equals(Parts.row("*Cloth*").Selects[1]:getValue(), "players", "the dropdown");

    typeNames(Parts, "Bob");
    submit(Parts);
    equals(target("*Cloth*"), "!Bob", "saved");
end);

test("The name of an Auto roll name rule can be changed", function ()
    local Rules = { { name = "*Bolt*", action = "greed", appliesTo = "both", }, };
    GL.AutoRoll = {
        nameRules = function () return Rules; end,
        renameNameRule = function (_, name, newName)
            equals(name, "*Bolt*", "the old name");
            Rules[1].name = newName;
            for _, Row in ipairs(Built) do Row:refresh(); end
            return true;
        end,
    };

    local Parts = buildNameRules("autoRoll.nameRules");
    Parts.row("*Bolt*"):Click();
    check(Parts.Name:IsVisible(), "shown after a click");
    Parts.rename("Cloth");
    equals(Rules[1].name, "*Cloth*", "renamed");
    check(Parts.Name:IsVisible(), "still selected");
end);

test("Without rules there's only the row to add one", function ()
    local function onlyAdds(id, message)
        local Parts = build(id);
        check(Parts.Inputs[1]:IsVisible() and not Parts.Inputs[2]:IsVisible() and not Parts.says("Your rules (0)"), message);

        return Parts;
    end

    GL.AutoRoll = { nameRules = function () return {}; end, itemRules = function () return {}; end, };
    Stored = { [RULES] = {}, };
    useMuleRules({});
    onlyAdds("autoLoot.itemRules", "PackMule items");
    onlyAdds("autoRoll.itemRules", "Auto roll items");
    onlyAdds("autoRoll.nameRules", "Auto roll names");
    onlyAdds(RULES, "Gargul Master Loot items");

    local Parts = onlyAdds("autoLoot.nameRules", "PackMule names");
    GL.PackMule:setNameTarget("*Bolt*", "SELF");
    check(Parts.says("Your rules (1)") and Parts.Inputs[2]:IsVisible(), "the rest shows with the first rule");

    Frames.type(Parts.Inputs[2], "zzz");
    check(Parts.says("No name rules match your filter") and Parts.Inputs[2]:IsVisible(), "and stays when nothing matches the filter");
    GL.PackMule:clearRules(true);
    check(not Parts.says("No name rules match your filter") and not Parts.Inputs[2]:IsVisible(), "until the last one is gone");
    Frames.type(Parts.Inputs[2], "");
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

--[[ GROUPED BY INSTANCE ]]

local CuratedItems = { [301] = "Core Leggings", [302] = "Core Helm", [303] = "Ony Cloak", [304] = "Ony Ring", [305] = "Lava Core", };
GL.Data.Loot = {
    { id = 409, name = "Molten Core", isRaid = true, icon = 136346, Bosses = { { name = "Lucifron", Items = { 301, 302, 305, }, }, }, },
    { id = 249, name = "Onyxia's Lair", isRaid = true, Bosses = { { name = "Onyxia", Items = { 303, 304, }, }, }, },
};
GL.after, GL.cancelTimer = function () end, function () end;
Frames.load(ROOT, "Classes/LootTables.lua", GL);
for itemID, name in pairs(CuratedItems) do
    Items[itemID] = name;
    GL.LootTables._Names[itemID] = name;
end
GL.LootTables._loaded = true;

--- What the list shows, top to bottom: "# heading (rules)" or the rule's name
local function shown(Parts)
    local Rows, Seen = {}, {};

    for _, Made in ipairs(Widgets) do
        local Row = Made.Widget:GetParent();
        if (Row and Row.Remove and Row.Item and Row:IsShown() and not Seen[Row]) then
            Seen[Row] = true;
            table.insert(Rows, Row);
        end
    end
    table.sort(Rows, function (a, b) return a.index < b.index; end);

    local Lines = {};
    for _, Row in ipairs(Rows) do
        table.insert(Lines, Row.Item.isHeading and ("# %s (%s)"):format(Row.Item.label, Row.Count:getText()) or Row.Item.name);
    end

    return table.concat(Lines, " | "), Rows;
end

--- Give every list the same rules: items for the item lists, name patterns for the name lists
local function useRules(itemIDs, patterns)
    local MuleRules, RollItems, RollNames, MasterItems = {}, {}, {}, {};

    for _, itemID in ipairs(itemIDs) do
        table.insert(MuleRules, { item = tostring(itemID), target = "SELF", });
        RollItems[itemID] = { gargul = "need", group = "need", };
        MasterItems[itemID] = "self";
    end
    for _, pattern in ipairs(patterns or {}) do
        table.insert(MuleRules, { item = pattern, target = "SELF", });
        table.insert(RollNames, { name = pattern, action = "greed", appliesTo = "both", });
    end

    useMuleRules(MuleRules);
    GL.AutoRoll = { itemRules = function () return RollItems; end, nameRules = function () return RollNames; end, };
    Stored = { [RULES] = MasterItems, };

    return RollItems;
end

local ITEM_LISTS = { "autoLoot.itemRules", "autoRoll.itemRules", RULES, };
local NAME_LISTS = { "autoLoot.nameRules", "autoRoll.nameRules", };

test("Item rules are grouped by instance in every list", function ()
    useRules({ 301, 302, 303, 100, });

    for _, id in ipairs(ITEM_LISTS) do
        equals(shown(build(id)), "# Molten Core (2 rules) | Core Helm | Core Leggings | # Other (2 rules) | Ony Cloak | Sword", id);
    end
end);

test("No headings without an instance that has 2 rules", function ()
    useRules({ 301, 303, 100, });

    for _, id in ipairs(ITEM_LISTS) do
        equals(shown(build(id)), "Core Leggings | Ony Cloak | Sword", id);
    end
end);

test("An Auto roll item shown as two rows is one rule", function ()
    local RollItems = useRules({ 301, 303, });
    RollItems[301] = { gargul = "need", group = "greed", };

    local list = shown(build("autoRoll.itemRules"));
    equals(list, "Core Leggings | Core Leggings | Ony Cloak", "no heading for a single item");

    RollItems[302] = { gargul = "need", group = "need", };
    equals(shown(build("autoRoll.itemRules")), "# Molten Core (2 rules) | Core Helm | Core Leggings | Core Leggings | # Other (1 rule) | Ony Cloak", "two items do get one");
end);

test("Items sharing a name from several instances go under Other", function ()
    Items[306], CuratedItems[306] = "Core Helm", "Core Helm";
    GL.Data.Loot[2].Bosses[1].Items[3] = 306;
    GL.LootTables._InstanceOf, GL.LootTables._Names[306] = nil, "Core Helm";
    useRules({ 301, 302, 305, 306, });

    equals(shown(build(RULES)), "# Molten Core (2 rules) | Core Leggings | Lava Core | # Other (1 rule) | Core Helm", "the helm drops in both");

    Items[306], CuratedItems[306], GL.Data.Loot[2].Bosses[1].Items[3], GL.LootTables._Names[306] = nil, nil, nil, nil;
    GL.LootTables._InstanceOf = nil;
end);

test("Name rules are grouped by the items they match", function ()
    useRules({}, { "*Core*", "Core Leggings", "*Ony*", "*o*", });

    for _, id in ipairs(NAME_LISTS) do
        equals(shown(build(id)), "# Molten Core (2 rules) | *Core* | Core Leggings | # Other (2 rules) | *o* | *Ony*", id);
    end
end);

test("Name rules are grouped once the curated names loaded", function ()
    useRules({}, { "*Core*", "Core Leggings", "*Ony*", });
    local Names, Waiting = GL.LootTables._Names, {};
    GL.LootTables._Names, GL.LootTables._loaded = {}, false;
    GL.LootTables.whenLoaded = function (_, callback) table.insert(Waiting, callback); end;

    local Parts = build("autoLoot.nameRules");
    equals(shown(Parts), "*Core* | *Ony* | Core Leggings", "not yet");
    shown(build("autoLoot.nameRules"));
    equals(#Waiting, 1, "waits for the names once");

    GL.LootTables._Names, GL.LootTables._loaded = Names, true;
    Waiting[1]();
    equals(shown(Parts), "# Molten Core (2 rules) | *Core* | Core Leggings | # Other (1 rule) | *Ony*", "grouped when they're in");
    GL.LootTables.whenLoaded = nil;
end);

test("The filter hides rules and empty groups, headings can't be picked or removed", function ()
    useRules({ 301, 302, 303, 100, });
    local Parts = build(RULES);

    Frames.type(Parts.Inputs[2], "helm");
    equals(shown(Parts), "# Molten Core (2 rules) | Core Helm", "only the group with a match");
    Frames.type(Parts.Inputs[2], "cloak");
    equals(shown(Parts), "# Other (2 rules) | Ony Cloak", "the cloak stays under Other");
    Frames.type(Parts.Inputs[2], "");

    local _, Rows = shown(Parts);
    local Heading = Rows[1];
    check(Heading.Item.isHeading and not Heading:IsMouseEnabled(), "a heading can't be clicked");
    check(not Heading.Remove:IsShown() and not Heading.Selects[1]:IsShown() and not Heading.Icon:IsShown(), "or removed and has no dropdown");
    check(Rows[2]:IsMouseEnabled() and Rows[2].Remove:IsShown() and Rows[2].Icon:IsShown(), "rules can");
end);

test("Headings show the instance's icon, Other has none", function ()
    useRules({ 301, 302, 303, 100, }, { "*Core*", "Core Leggings", "*o*", });

    for _, id in ipairs({ RULES, "autoLoot.nameRules", }) do
        local _, Rows = shown(build(id));
        local Heading, Other = Rows[1], nil;
        for _, Row in ipairs(Rows) do
            if (Row.Item.key == "heading:other") then Other = Row; end
        end

        check(Heading.HeadingIcon and Heading.HeadingIcon:IsShown() and Heading.HeadingIcon.Icon:GetTexture() == 136346, id .. ": Molten Core's icon");
        check(Other and not (Other.HeadingIcon and Other.HeadingIcon:IsShown()), id .. ": none for Other");
        check(not (Rows[2].HeadingIcon and Rows[2].HeadingIcon:IsShown()), id .. ": none on rules");
        check(not (Heading.HeadingLine and Heading.HeadingLine:IsShown()), id .. ": no line above the first heading");
        check(Other.HeadingLine and Other.HeadingLine:IsShown(), id .. ": a line above the next one");
        check(not (Rows[2].HeadingLine and Rows[2].HeadingLine:IsShown()), id .. ": none above rules");
        check(Heading:GetHeight() > Rows[2]:GetHeight(), id .. ": headings are taller, so they stand apart from the rules");
    end
end);

test("The filter finds rules by the instance their items drop in", function ()
    useRules({ 301, 302, 303, 100, }, { "*Core*", "Core Leggings", "*Ony*", });
    GL.LootTables.translate = function (_, english) return english == "Molten Core" and "Geschmolzener Kern" or english; end;

    local Parts = build(RULES);
    local Filter = Parts.Inputs[2];
    check(Filter.Placeholder:GetText() == "Filter by name, ID or instance", "the placeholder says so");
    check(Filter:GetWidth() >= Filter:placeholderWidth() and Filter:placeholderWidth() > UI:textWidth(Filter.Placeholder),
        "the filter is wide enough to show all of it, next to its search icon");
    Frames.type(Parts.Inputs[2], "kern");
    equals(shown(Parts), "# Geschmolzener Kern (2 rules) | Core Helm | Core Leggings", "by the translated name");
    Frames.type(Parts.Inputs[2], "molten");
    equals(shown(Parts), "# Geschmolzener Kern (2 rules) | Core Helm | Core Leggings", "and the English one");
    Frames.type(Parts.Inputs[2], "onyx");
    equals(shown(Parts), "# Other (2 rules) | Ony Cloak", "an instance without its own group");
    Frames.type(Parts.Inputs[2], "");

    Parts = build("autoLoot.nameRules");
    Frames.type(Parts.Inputs[2], "kern");
    equals(shown(Parts), "# Geschmolzener Kern (2 rules) | *Core* | Core Leggings", "name rules too");
    Frames.type(Parts.Inputs[2], "");
    GL.LootTables.translate = nil;
end);

GL.Data.Loot = nil;
GL.LootTables = nil;

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("SettingsPlayers: all tests passed");
