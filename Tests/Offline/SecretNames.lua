--[[
    Offline tests for player lookups the game keeps secret, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SecretNames.lua

    Loads the real Utils/PlayerNames.lua and Classes/Player.lua in a raid instance on Forever, where UnitGUID and
    UnitClassBase return a secret value for a player's name but not for their raid unit. Not part of the TOC.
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
    check(rawequal(actual, expected) or actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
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

--[[ WORLD ]]

-- A stand-in for the game's secret strings. Lua 5.1 can't make == fail, so the tests check what comes out instead
local SECRET = setmetatable({}, { __tostring = function () return "<secret>"; end, });
local luaType = type;
_G.type = function (value) return rawequal(value, SECRET) and "string" or luaType(value); end;
_G.issecretvalue = function (value) return rawequal(value, SECRET); end;

_G.strfind, _G.strmatch, _G.strlower, _G.strupper = string.find, string.match, string.lower, string.upper;
_G.strsub, _G.strlen, _G.tinsert = string.sub, string.len, table.insert;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.GetRealmName = function () return "Classic Beta PvP 2"; end;
_G.GetClassColor = function (class) return 1, 1, 1, class == "MAGE" and "FF3FC7EB" or "FFFFFFFF"; end;
_G.GetGuildInfo = function () return "Guild", "Raider", 3; end;
_G.IsInRaid = function () return true; end;

local Raid = {
    { first = "Me", last = "Myself", guid = "Player-1-00000001", class = "PRIEST", },
    { first = "Cline", last = "Gloomhaunt", guid = "Player-1-00000002", class = "MAGE", },
};
local restricted, unitsRestricted = true, false;

local function memberByUnit(unit)
    return unit == "player" and Raid[1] or Raid[tonumber(unit:match("^raid(%d+)$"))];
end

--- What the game answers for a unit, or for the name of someone in the raid
local function answer(unit, key)
    local Member = memberByUnit(unit);
    if (Member) then
        return unitsRestricted and unit ~= "player" and SECRET or Member[key];
    end

    for _, Candidate in ipairs(Raid) do
        if (strlower(unit) == strlower(Candidate.first .. " " .. Candidate.last)) then
            return restricted and SECRET or Candidate[key];
        end
    end
end

_G.GetNumGroupMembers = function () return #Raid; end;
_G.UnitGUID = function (unit) return answer(unit, "guid"); end;
_G.UnitClassBase = function (unit) return answer(unit, "class"); end;
_G.UnitName = function (unit)
    local Member = memberByUnit(unit);
    if (Member) then
        return Member.first, Member.last;
    end
end;
_G.GetPlayerInfoByGUID = function (guid)
    for _, Member in ipairs(Raid) do
        if (rawequal(guid, SECRET) or Member.guid == guid) then
            return Member.class, Member.class, "Human", "Human", 2, Member.first, "";
        end
    end
end;

local GL = {
    isForever = true,
    isEra = true,
    Data = { Constants = { ClassHexColors = {}, UnitClasses = { MAGE = 8, PRIEST = 5, }, }, },
    User = {
        name = "Me Myself", realm = "ClassicBetaPvP2", id = "Player-1-00000001", isInGroup = true, isInRaid = true, Guild = {},
        groupMembers = function () return { { name = "Cline Gloomhaunt", index = 2, }, }; end,
    },
    debug = function () end,
    empty = function (_, value) return not value or value == ""; end,
    iEquals = function (_, left, right) return strlower(tostring(left)) == strlower(tostring(right)); end,
};

for _, path in ipairs({ "Utils/PlayerNames.lua", "Utils/Colors.lua", "Classes/Player.lua", }) do
    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

--[[ TESTS ]]

test("a raid member who sends us a message in an instance", function ()
    local Player = GL.Player:fromName("Cline Gloomhaunt");

    check(Player, "the sender is found");
    equals(Player.id, "Player-1-00000002", "the sender has a readable ID");
    equals(Player.fqn, "Cline Gloomhaunt", "the sender has a full name");
    equals(Player.classFile, "MAGE", "the sender has a class");
end);

test("our own messages in an instance", function ()
    equals(GL.Player:fromName("Me Myself").id, GL.User.id, "we recognize ourselves");
end);

test("class colors in an instance", function ()
    equals(GL:formatPlayerName("Cline Gloomhaunt", { colorize = true, }), "|cFF3FC7EBCline Gloomhaunt|r", "names keep their class color");
    equals(GL:playerClassByName("Cline Gloomhaunt"), "MAGE", "playerClassByName");
    equals(GL.Player:classByName("Cline Gloomhaunt"), "mage", "classByName");
end);

test("everything about the raid is secret", function ()
    unitsRestricted = true;
    GL.Player.playerClassByName = {};

    equals(GL.Player:fromName("Cline Gloomhaunt"), false, "no player instead of one with a secret ID");
    equals(GL.Player.fromID(SECRET), false, "a secret ID is refused");
    equals(GL:playerNameFromGUID(SECRET), nil, "a secret ID has no name");
    equals(GL.Player:classByName("Cline Gloomhaunt"), "priest", "the default class");
    equals(GL:formatPlayerName("Cline Gloomhaunt", { colorize = true, }), "|c00FFFFFFCline Gloomhaunt|r", "the default color");
    equals(GL.Player:fromName("Me Myself").id, GL.User.id, "we still recognize ourselves");

    unitsRestricted = false;
end);

test("nothing is secret outside instances and on older clients", function ()
    restricted = false;
    equals(GL.Player:fromName("Cline Gloomhaunt").id, "Player-1-00000002", "outside an instance");

    _G.issecretvalue = nil;
    equals(GL.Player:fromName("Cline Gloomhaunt").id, "Player-1-00000002", "a client without secret values");
    equals(GL.Player:fromName("Someone Else"), false, "someone who isn't around");
end);

print(failures == 0 and "All tests passed" or (failures .. " failed"));
os.exit(failures == 0 and 0 or 1);
