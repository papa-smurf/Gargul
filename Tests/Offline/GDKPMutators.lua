--[[
    Offline tests for the default mutators editor, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GDKPMutators.lua

    Loads the real Interface/Settings/Pages/GDKPMutators.lua against fake inputs. Covers that a mutator is
    never lost while a line is invalid. Not part of the TOC.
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

_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

local Stored = {};
local GL = {
    Interface = {},
    UI = {},
    GDKP = { Pot = { ValidAutoApplyPlaceholders = { "TANK", "HEALER", "DPS", }, }, },
    Settings = {
        get = function () return Stored; end,
        set = function (_, _, value) Stored = value; end,
    },
};

local File = assert(io.open(ROOT .. "/Interface/Settings/Pages/GDKPMutators.lua", "rb"));
local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
File:close();
assert(loadstring(source, "@GDKPMutators.lua"))("Gargul", GL);

local Mutators = GL.Interface.SettingsWindow.Mutators;

local function fakeInput()
    return {
        value = "",
        text = function (self, value) self.value = value or ""; return self; end,
        getText = function (self) return self.value; end,
        invalid = function (self, invalid) self.isInvalid = invalid; return self; end,
    };
end

-- Lines without frames
function Mutators:line(index)
    self.Pool[index] = self.Pool[index] or {
        Name = fakeInput(),
        Percentage = fakeInput(),
        Flat = fakeInput(),
        Roles = {
            Picked = {},
            value = function (self, Picked) self.Picked = Picked or {}; return self; end,
            getValue = function (self) return self.Picked; end,
        },
        shown = function () end,
    };

    return self.Pool[index];
end

---@param Names string[] Each gets 10%, 5 gold and the tank role
local function start(Names)
    Stored = {};
    for _, name in ipairs(Names) do
        Stored[name] = { name = name, percentage = "10", flat = "5", autoApplyTo = "TANK", };
    end

    Mutators.Lines, Mutators.Pool = {}, {};
    Mutators.Box, Mutators.Header = {}, { shown = function () end, };
    Mutators:refresh();
end

local function typeInto(index, field, value)
    local Line = Mutators.Lines[index];

    Line[field].value = value;
    Mutators:save(Line);

    return Line[field];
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
    local Percentage = typeInto(2, "Percentage", "-");

    equals(count(), 2, "both mutators are still there");
    equals(Stored.Tanks and Stored.Tanks.percentage, "10", "the old percentage");
    check(Percentage.isInvalid, "marked");

    typeInto(2, "Percentage", "-5");
    equals(Stored.Tanks.percentage, "-5", "saved once it's valid");
    check(not Percentage.isInvalid, "no longer marked");

    typeInto(2, "Percentage", "");
    equals(Stored.Tanks.percentage, "", "a number can be emptied");
end);

test("The other fields still save while one is wrong", function ()
    start({ "Tanks", });
    typeInto(1, "Percentage", "abc");
    typeInto(1, "Flat", "250");

    equals(Stored.Tanks.percentage, "10", "old percentage");
    equals(Stored.Tanks.flat, "250", "new flat rate");
end);

test("Clearing the name keeps the mutator", function ()
    start({ "Tanks", });
    local Name = typeInto(1, "Name", "");

    check(Stored.Tanks ~= nil, "still stored");
    check(Name.isInvalid, "marked");

    typeInto(1, "Name", "Main tanks");
    equals(count(), 1, "renamed, not added");
    check(Stored["Main tanks"] ~= nil, "under the new name");
end);

test("A duplicate name keeps both mutators, whichever line comes first", function ()
    for edited = 1, 2 do
        start({ "Healers", "Tanks", });
        local other = edited == 1 and "Tanks" or "Healers";
        local Name = typeInto(edited, "Name", other);

        equals(count(), 2, "both kept, line " .. edited);
        check(Name.isInvalid, "the edited line is marked, line " .. edited);
        check(not Mutators.Lines[3 - edited].Name.isInvalid, "the other isn't, line " .. edited);
    end
end);

test("A duplicate name is taken over once the other line gives it up", function ()
    start({ "Healers", "Tanks", });
    local Name = typeInto(1, "Name", "Tanks");
    typeInto(2, "Name", "Off tanks");

    equals(count(), 2, "both kept");
    check(Stored.Tanks and Stored["Off tanks"], "with their new names");
    check(not Name.isInvalid, "no longer marked");
end);

test("A new line is stored once it has a name", function ()
    start({ "Tanks", });
    local Line = Mutators:fillLine(2, { name = "", });
    Mutators:validate(Line);

    check(not Line.Name.isInvalid, "an empty new line isn't wrong");
    typeInto(2, "Percentage", "3");
    equals(count(), 1, "not stored without a name");

    Mutators:refresh();
    equals(Mutators.Lines[2] and Mutators.Lines[2].Percentage.value, "3", "kept when the page is read again");

    typeInto(2, "Name", "Healers");
    equals(Stored.Healers and Stored.Healers.percentage, "3", "stored with its name");
end);

test("Reading the page again shows what's stored", function ()
    start({ "Tanks", });
    typeInto(1, "Percentage", "-");
    Mutators:refresh();

    equals(Mutators.Lines[1].Percentage.value, "10", "the stored percentage");
    check(not Mutators.Lines[1].Percentage.isInvalid, "no longer marked");
    check(Mutators.Lines[1].Roles.Picked.TANK, "the roles");
end);

test("A removed line is gone", function ()
    start({ "Healers", "Tanks", });
    table.remove(Mutators.Lines, 1);
    Mutators:save();
    Mutators:refresh();

    equals(count(), 1, "one left");
    check(Stored.Tanks ~= nil, "the other one");
    equals(#Mutators.Lines, 1, "one line shown");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("GDKPMutators: all tests passed");
