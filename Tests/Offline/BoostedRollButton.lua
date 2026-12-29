--[[
    Offline tests for the spot of the boosted roll button, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/BoostedRollButton.lua

    Loads the real boosted roll and roll bracket settings code with fake frames, and the part of Classes/RollOff.lua
    that adds the button. Covers dragging it between the brackets, what gets saved, broken positions, older
    versions and the extra Softres buttons. Not part of the TOC.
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

local Stored = {};
local Built = {};

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local GL = Frames.start(ROOT, {
    DB = {},
    Data = { Constants = { Comm = { Actions = {}, }, }, },
    Interface = {},
    User = { fqn = "Me-Realm", },
    ItemTooltip = { register = function () end, },
    Settings = {
        Defaults = {
            RollTracking = { Brackets = { { "MS", 1, 100, 2, false, false, }, { "OS", 1, 99, 3, true, false, }, }, },
            BoostedRolls = { buttonPosition = 0, },
        },
        get = function (_, key, default)
            if (Stored[key] ~= nil) then return Stored[key]; end
            return default;
        end,
        set = function (_, key, value)
            Stored[key] = value;

            -- The settings window refreshes rows that show a setting that changed
            for _, Row in ipairs(Built) do
                for _, watched in ipairs(Row.Setting.watch or {}) do
                    if (watched == key) then Row:refresh(); end
                end
            end
        end,
        isShared = function () return false; end,
    },
    registerForInit = function () end,
    toboolean = function (_, value) return value and true or false; end,
    cloneTable = function (_, Table)
        local Clone = {};
        for key, value in pairs(Table) do
            Clone[key] = type(value) == "table" and { unpack(value) } or value;
        end
        return Clone;
    end,
});

for _, path in ipairs({
    "UI/Widgets/Card.lua",
    "Classes/BoostedRolls.lua",
    "Interface/Settings/Rows.lua",
    "Interface/Settings/Pages/MasterLooting.lua",
}) do
    Frames.load(ROOT, path, GL);
end

local UI = GL.UI;
UI:activateTheme("Obsidian");

GL.BoostedRolls.normalizedName = function (_, name) return name:lower(); end;

local SettingsWindow = GL.Interface.SettingsWindow;
local opened;
SettingsWindow.showSetting = function (_, id) opened = id; end;
SettingsWindow.settingChanged = function () end;

--- The local function in Classes/RollOff.lua that adds our boosted roll buttons to a roll
local addBoostedRollBracket = (function ()
    local File = assert(io.open(ROOT .. "/Classes/RollOff.lua", "rb"));
    local source = File:read("*a"):gsub("\r\n", "\n");
    File:close();

    local Suffixes = assert(source:match("(local BOOSTED_RANGE_KEY_SUFFIXES = .-\n};)\n"), "suffixes not found");
    local body = assert(source:match("(local function addBoostedRollBracket.-\nend)\n"), "addBoostedRollBracket not found");

    return assert(loadstring("local _, GL = ...; " .. Suffixes .. body .. " return addBoostedRollBracket;"))("Gargul", GL);
end)();

local function setting(id)
    for _, Group in ipairs(SettingsWindow.Pages.rollTracking.Groups) do
        for _, Setting in ipairs(Group.Settings) do
            if (Setting.id == id) then return Setting; end
        end
    end
end

---@param position? number
---@param disabled? boolean
---@return table The table with the roll brackets
local function openBrackets(position, disabled)
    Built = {};
    Stored = {
        ["RollTracking.Brackets"] = { { "MS", 1, 100, 2, false, false, }, { "OS", 1, 99, 3, true, false, }, { "TMOG", 1, 98, 4, true, false, }, },
        ["BoostedRolls.enabled"] = not disabled,
        ["BoostedRolls.identifier"] = "BR",
        ["BoostedRolls.buttonPosition"] = position,
    };

    local Row = SettingsWindow.Rows:build(UI.Stack(Frames.new("Frame", UIParent)), setting("RollTracking.Brackets"));
    table.insert(Built, Row);
    UI:flush();

    return Row.Custom;
end

--- What the table shows from top to bottom
local function shownOrder(Table)
    local Order = {};
    for _, Line in ipairs(Table.Lines) do
        local isLocked = Line.LockedCell and Line.LockedCell:IsShown();
        table.insert(Order, isLocked and Line.LockedText:getText() or Line.Controls.identifier:getText());
    end

    return table.concat(Order, " ");
end

local function storedBrackets()
    local Order = {};
    for _, Bracket in ipairs(Stored["RollTracking.Brackets"]) do table.insert(Order, tostring(Bracket[1])); end

    return table.concat(Order, " ");
end

local function drag(Table, from, to)
    local Line = Table.Lines[from];
    local step = Line:GetHeight() + UI:space("xs");

    Frames.run(Line.Handle, "OnMouseDown", "LeftButton");
    Frames.cursorY = 1000 - step * (to - .5);
    Frames.run(Line.Handle, "OnUpdate");
    Frames.run(Line.Handle, "OnMouseUp", "LeftButton");
end

--[[ SETTINGS ]]

test("The boosted roll button shows between the brackets", function ()
    equals(shownOrder(openBrackets()), "MS OS TMOG BR", "last by default");
    equals(shownOrder(openBrackets(1)), "BR MS OS TMOG", "first");
    equals(shownOrder(openBrackets(3)), "MS OS BR TMOG", "in between");
    equals(shownOrder(openBrackets(50)), "MS OS TMOG BR", "too far is last");
    equals(shownOrder(openBrackets(2, true)), "MS OS TMOG", "not while boosted rolls are off");
end);

test("Dragging saves its spot and leaves the brackets alone", function ()
    local Table = openBrackets();

    drag(Table, 4, 1);
    equals(shownOrder(Table), "BR MS OS TMOG", "moved to the top");
    equals(Stored["BoostedRolls.buttonPosition"], 1, "saved");
    equals(storedBrackets(), "MS OS TMOG", "it never becomes a bracket");

    drag(Table, 1, 2);
    equals(Stored["BoostedRolls.buttonPosition"], 2, "moved down");

    drag(Table, 2, 4);
    equals(Stored["BoostedRolls.buttonPosition"], 0, "last stays last, however many brackets there are");
end);

test("Brackets can still be moved, changed and removed around it", function ()
    local Table = openBrackets(2);

    drag(Table, 4, 1);
    equals(shownOrder(Table), "TMOG MS BR OS", "a bracket moved past it");
    equals(storedBrackets(), "TMOG MS OS", "the brackets in their new order");
    equals(Stored["BoostedRolls.buttonPosition"], 3, "it kept its neighbours");

    Table.Lines[1].Remove:Click();
    equals(shownOrder(Table), "MS BR OS", "one bracket less");
    equals(Stored["BoostedRolls.buttonPosition"], 2, "still between them");

    Frames.type(Table.Lines[3].Controls.identifier, "Off");
    equals(storedBrackets(), "MS Off", "the bracket below it saves");
    equals(Stored["RollTracking.Brackets"][2][3], 99, "with its own range");
end);

test("Its line links to its settings and can't be edited", function ()
    local Table = openBrackets(1);
    local Line = Table.Lines[1];

    check(not Line.Remove:IsShown() and not Line.Controls.min:IsShown() and not Line.Controls.os:IsShown(), "nothing to edit or remove");
    Line.LockedButton:Click();
    equals(opened, "BoostedRolls.identifier", "opens the boosted roll settings");

    GL.Settings:set("BoostedRolls.identifier", "Boost");
    equals(shownOrder(Table), "Boost MS OS TMOG", "follows its text");

    GL.Settings:set("BoostedRolls.enabled", false);
    equals(shownOrder(Table), "MS OS TMOG", "gone when boosted rolls are turned off");
    check(Table.Lines[1].Remove:IsShown() and Table.Lines[1].Controls.min:IsShown(), "the reused line can be edited again");
    check(not Line.LockedButton:IsShown(), "without the link");

    Frames.type(Table.Lines[1].Controls.identifier, "Main");
    equals(storedBrackets(), "Main OS TMOG", "and saves");
    equals(Stored["BoostedRolls.buttonPosition"], 1, "its spot is kept for when they're back on");
end);

test("It doesn't take the place of a bracket", function ()
    local Table = openBrackets();

    Table:maxLines(4);
    check(Table.AddButton:IsEnabled(), "3 of 4 brackets used");
    Table:maxLines(3);
    check(not Table.AddButton:IsEnabled(), "full");
end);

test("Default brackets puts it back at the end", function ()
    openBrackets(1);
    setting("rollTracking.resetBrackets").action();

    equals(Stored["BoostedRolls.buttonPosition"], 0, "last again");
    equals(storedBrackets(), "MS OS", "with the default brackets");
end);

--[[ ROLL WINDOW ]]

local RANGES = { ["me-realm"] = "41-140", };
local SOFTRES_RANGES = { ["me-realm"] = "21-120", ["me-realm#s"] = "6-105", ["me-realm#c"] = "26-125", };

--- The buttons a raider gets, in order
local function buttons(position, Ranges, identifier)
    local SupportedRolls = { { "MS", 1, 100, 2, false, false, }, { "OS", 1, 99, 3, true, false, }, };
    local added = addBoostedRollBracket(SupportedRolls, identifier or "BR", Ranges, position);
    local Labels = {};

    for _, Roll in ipairs(SupportedRolls) do table.insert(Labels, Roll[1]); end

    return table.concat(Labels, ", "), added;
end

test("Raiders get the button where the master looter put it", function ()
    equals(buttons(1, RANGES), "BR, MS, OS", "first");
    equals(buttons(2, RANGES), "MS, BR, OS", "in between");
    equals(buttons(0, RANGES), "MS, OS, BR", "last");
    equals(buttons(nil, RANGES), "MS, OS, BR", "a master looter with an older version");
end);

test("Positions that make no sense put it last", function ()
    for _, position in ipairs({ 3, 99, -1, "x", {}, true, 0 / 0, math.huge, }) do
        equals(buttons(position, RANGES), "MS, OS, BR", "position " .. tostring(position));
    end

    equals(buttons("1", RANGES), "BR, MS, OS", "a number as text still works");
    equals(buttons(1.9, RANGES), "BR, MS, OS", "rounded down");
end);

test("The Softres buttons stay together", function ()
    equals(buttons(1, SOFTRES_RANGES), "BR, BR S, BR+, MS, OS", "first");
    equals(buttons(2, SOFTRES_RANGES), "MS, BR, BR S, BR+, OS", "in between");
    equals(buttons(0, SOFTRES_RANGES), "MS, OS, BR, BR S, BR+", "last");
end);

test("Raiders without a boosted roll only get the brackets", function ()
    local labels, added = buttons(1, { ["someone-realm"] = "41-140", });
    check(labels == "MS, OS" and not added, "no range for us");

    labels, added = buttons(1, RANGES, "OS");
    check(labels == "MS, OS" and not added, "a bracket already has its text");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("BoostedRollButton: all tests passed");
