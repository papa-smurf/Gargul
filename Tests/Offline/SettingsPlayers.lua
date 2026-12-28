--[[
    Offline tests for settings that give items to specific players, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SettingsPlayers.lua

    Loads the real quality rows of the Gargul Master Loot and Automatic loot pages, PackMule and the UI library
    with fake frames. Covers picking Specific players, typing names, how one of them is picked, switching back,
    refreshing while typing, resetting and how the setting is described. Not part of the TOC.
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

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local GL = Frames.start(ROOT, {
    Data = {
        Constants = {
            GargulMasterLoot = { ItemActions = { RANDOM = "random", SELF = "self", ASSIGN = "assign", }, },
            Comm = { Actions = {}, },
        },
    },
    Settings = {
        Defaults = { GargulMasterLoot = { QualityActions = { epic = "self", }, }, },
        get = function (_, key, default)
            if (Stored[key] ~= nil) then return Stored[key]; end
            return default;
        end,
        set = function (_, key, value) Stored[key] = value; end,
        isShared = function () return false; end,
    },
    Events = { register = function () end, fire = function () end, },
    Interface = {},
    GargulMasterLoot = {},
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

for _, path in ipairs({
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

--[[ AUTOMATIC LOOT ]]

test("Automatic loot still saves its players", function ()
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

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("SettingsPlayers: all tests passed");
