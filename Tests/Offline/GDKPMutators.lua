--[[
    Offline tests for the default mutators editor, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GDKPMutators.lua

    Loads the real Interface/Settings/Pages/GDKPMutators.lua against fake frames. Covers that a mutator is
    never lost while a line is invalid and that player names in 'Apply to' survive. Not part of the TOC.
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

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");

local Stored = {};
local GL = Frames.start(ROOT, {
    Interface = {},
    GDKP = { Pot = { ValidAutoApplyPlaceholders = { "TANK", "HEALER", "DPS", }, }, },
    Settings = {
        get = function (_, key, default)
            if (key == "GDKP.Mutators") then
                return Stored;
            end

            return default;
        end,
        set = function (_, key, value)
            if (key == "GDKP.Mutators") then
                Stored = value;
            end
        end,
    },
    warning = function () end,
});
Frames.load(ROOT, "Utils/Tables.lua", GL);
Frames.load(ROOT, "Interface/Settings/Pages/GDKPMutators.lua", GL);

local Mutators = GL.Interface.SettingsWindow.Mutators;
local Window = Frames.new("Frame", UIParent);

---@param Names string[] Each gets 10%, 5 gold and the tank role
local function start(Names)
    Stored = {};
    for _, name in ipairs(Names) do
        Stored[name] = { name = name, percentage = "10", flat = "5", autoApplyTo = "TANK", };
    end

    Mutators:build(Window);
    Mutators:refresh();
end

local function control(index, key)
    local Line = Mutators.Table.Lines[index];

    return Line and Line.Controls[key];
end

local function typeInto(index, key, value)
    local Input = control(index, key);
    Frames.type(Input, value);

    return Input;
end

local function count()
    local total = 0;
    for _ in pairs(Stored) do
        total = total + 1;
    end

    return total;
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ TESTS ]]

test("A bad number keeps the last valid one", function ()
    start({ "Healers", "Tanks", });
    local Percentage = typeInto(2, "percentage", "-");

    equals(count(), 2, "both mutators are still there");
    equals(Stored.Tanks and Stored.Tanks.percentage, "10", "the old percentage");
    check(Percentage.isInvalid, "marked");

    typeInto(2, "percentage", "-5");
    equals(Stored.Tanks.percentage, "-5", "saved once it's valid");
    check(not Percentage.isInvalid, "no longer marked");

    typeInto(2, "percentage", "");
    equals(Stored.Tanks.percentage, "", "a number can be emptied");
end);

test("The other fields still save while one is wrong", function ()
    start({ "Tanks", });
    typeInto(1, "percentage", "abc");
    typeInto(1, "flat", "250");

    equals(Stored.Tanks.percentage, "10", "old percentage");
    equals(Stored.Tanks.flat, "250", "new flat rate");
end);

test("Clearing the name keeps the mutator", function ()
    start({ "Tanks", });
    local Name = typeInto(1, "name", "");

    check(Stored.Tanks ~= nil, "still stored");
    check(Name.isInvalid, "marked");

    typeInto(1, "name", "Main tanks");
    equals(count(), 1, "renamed, not added");
    check(Stored["Main tanks"] ~= nil, "under the new name");
end);

test("A duplicate name keeps both mutators, whichever line comes first", function ()
    for edited = 1, 2 do
        start({ "Healers", "Tanks", });
        local other = edited == 1 and "Tanks" or "Healers";
        local Name = typeInto(edited, "name", other);

        equals(count(), 2, "both kept, line " .. edited);
        check(Name.isInvalid, "the edited line is marked, line " .. edited);
        check(not control(3 - edited, "name").isInvalid, "the other isn't, line " .. edited);
    end
end);

test("A duplicate name is taken over once the other line gives it up", function ()
    start({ "Healers", "Tanks", });
    local Name = typeInto(1, "name", "Tanks");
    typeInto(2, "name", "Off tanks");

    equals(count(), 2, "both kept");
    check(Stored.Tanks and Stored["Off tanks"], "with their new names");
    check(not Name.isInvalid, "no longer marked");
end);

test("A new line is stored once it has a name", function ()
    start({ "Tanks", });
    Mutators.Table.AddButton:Click();

    check(not control(2, "name").isInvalid, "an empty new line isn't wrong");
    typeInto(2, "percentage", "3");
    equals(count(), 1, "not stored without a name");

    Mutators:refresh();
    equals(control(2, "percentage") and control(2, "percentage"):getText(), "3", "kept when the page is read again");

    typeInto(2, "name", "Healers");
    equals(Stored.Healers and Stored.Healers.percentage, "3", "stored with its name");
end);

test("Reading the page again shows what's stored", function ()
    start({ "Tanks", });
    typeInto(1, "percentage", "-");
    Mutators:refresh();

    equals(control(1, "percentage"):getText(), "10", "the stored percentage");
    check(not control(1, "percentage").isInvalid, "no longer marked");
    check(control(1, "Roles"):getValue().TANK, "the roles");
end);

test("A removed line is gone", function ()
    start({ "Healers", "Tanks", });
    Mutators.Table.Lines[1].Remove:Click();
    Mutators:refresh();

    equals(count(), 1, "one left");
    check(Stored.Tanks ~= nil, "the other one");
    equals(#Mutators.Table.Lines, 1, "one line shown");
end);

test("Names lose their dots and roles are stored in a fixed order", function ()
    start({ "Tanks", });
    local Name = typeInto(1, "name", "Main.tanks");

    equals(Name:getText(), "Maintanks", "the dot is gone");
    check(Stored.Maintanks ~= nil, "stored without it");

    control(1, "Roles"):choose("HEALER");
    equals(Stored.Maintanks.autoApplyTo, "TANK,HEALER", "both roles");
end);

--- Start with one mutator that applies to more than the dropdown knows
local function startWith(autoApplyTo)
    start({ "Tanks", "Other", });
    Stored.Tanks.autoApplyTo = autoApplyTo;
    Mutators:refresh();
end

test("Editing a mutator keeps the names and words the dropdown doesn't know", function ()
    startWith("tank, Cline Gloomhaunt,LEAD , DAMAGER");
    typeInto(1, "flat", "20"); -- Line 1 is "Other"

    equals(Stored.Tanks.autoApplyTo, "TANK,Cline Gloomhaunt,DAMAGER,LEAD", "all there, names keep their space");
    equals(Stored.Other.autoApplyTo, "TANK", "the other one didn't get them");
end);

test("Names and unknown words can be seen, kept and unticked", function ()
    startWith("TANK,Cline Gloomhaunt,LEAD");
    local Roles = control(2, "Roles");

    local Shown = {};
    for _, Option in ipairs(Roles.Options) do
        Shown[Option.value] = Option.text;
    end
    equals(Shown["Cline Gloomhaunt"], "Cline Gloomhaunt", "the name is an option");
    equals(Shown.LEAD, "LEAD", "so is the word");

    Roles:choose("HEALER");
    equals(Stored.Tanks.autoApplyTo, "TANK,HEALER,Cline Gloomhaunt,LEAD", "kept when another option is picked");

    Roles:choose("Cline Gloomhaunt");
    equals(Stored.Tanks.autoApplyTo, "TANK,HEALER,LEAD", "gone once unticked");

    Mutators:refresh();
    Mutators:refresh();
    local seen = 0;
    for _, Option in ipairs(control(2, "Roles").Options) do
        seen = seen + (Option.value == "LEAD" and 1 or 0);
    end
    equals(seen, 1, "options don't pile up");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("GDKPMutators: all tests passed");
