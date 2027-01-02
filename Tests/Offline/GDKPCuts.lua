--[[
    Offline tests for who keeps their GDKP cut when the raid changes, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GDKPCuts.lua

    Loads the real Classes/GDKP/Pot.lua with a fake raid. Covers players added by hand, raiders who leave
    and raiders without a base cut. Not part of the TOC.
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

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

--[[ WORLD ]]

_G.strfind, _G.strmatch, _G.strlower, _G.strupper = string.find, string.match, string.lower, string.upper;
_G.strsub, _G.strlen, _G.tinsert, _G.tremove = string.sub, string.len, table.insert, table.remove;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.strjoin = function (separator, ...) return table.concat({ ... }, separator); end;
local Roles, Ranks, MasterLooters = {}, {}, {};
_G.GetRealmName = function () return "Realm"; end;
_G.UnitGroupRolesAssigned = function (name) return Roles[name] or "NONE"; end;
_G.Gargul_L = setmetatable({ CHAT = {}, }, { __index = function (_, key) return key; end, });

local BASE, ADJUST = "+___base___+", "+___adjust___+";
local Raid, Session = {}, {};
local GL = {
    Data = { Constants = { GDKP = {
        baseMutatorIdentifier = BASE,
        adjustMutatorIdentifier = ADJUST,
        adjustPercentageMutatorIdentifier = "+__%adjust%__+",
        potIncreaseItemID = 1,
    }, }, },
    Settings = { get = function (_, key, default) if (key == "GDKP.precision") then return 0; end return default; end, },
    Events = { fire = function () end, },
    Player = { fromName = function () return false; end, },
    User = { name = "Me", realm = "Realm", fqn = "Me-Realm", },
    GDKP = {
        Auction = {},
        Session = {
            byID = function (_, ID) return ID == Session.ID and Session or nil; end,
            store = function () return true; end,
        },
    },
};

function GL.User:groupMembers()
    local Members = {};
    for _, name in ipairs(Raid) do
        local rank = Ranks[name] or 0;
        table.insert(Members, {
            name = name,
            realm = "Realm",
            fqn = name .. "-Realm",
            class = "mage",
            rank = rank,
            isLeader = rank == 2,
            hasAssist = rank > 0,
            isML = MasterLooters[name],
        });
    end

    return Members;
end

function GL:addRealm(name, realm) return name:find("-", 1, true) and name or ("%s-%s"):format(name, realm or "Realm"); end
function GL:stripRealm(name) return name:match("^([^-]+)-?(.*)$"); end
function GL:formatPlayerName(name) return name or ""; end
function GL:disambiguateName(name) return name or ""; end
function GL:playerNamesMatch(a, b) return strlower(a or "") == strlower(b or ""); end
function GL:unitValueByName(unitFunction, name) return unitFunction(name); end
function GL:warning() end
function GL:error() end
function GL.GDKP:playerGUID(player, realm) return strlower(GL:addRealm(player, realm)); end

--- Load one function from a file whose other code needs far more of the client
local function loadFunction(path, signature)
    local body = readFile(path):match("\n(" .. signature:gsub("%p", "%%%0") .. "%(.-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...;\n" .. body))("Gargul", GL);
end

assert(loadstring(readFile("Utils/Tables.lua"), "@Tables"))("Gargul", GL);
loadFunction("Utils/Strings.lua", "function GL:explode");
loadFunction("Utils/Misc.lua", "function GL:toboolean");
loadFunction("Utils/Misc.lua", "function GL:floor");
loadFunction("Utils/Misc.lua", "function GL:higherThanZero");
assert(loadstring(readFile("Classes/GDKP/Pot.lua"), "@Pot"))("Gargul", GL);

local Pot = GL.GDKP.Pot;

--- What Session.lua does when the group changes
local function raidIs(...)
    Raid = { ... };
    Pot:clearUnavailablePlayerDetails(Session.ID);
    Pot:calculateCuts(Session.ID);
end

--- A session with a pot of 1200 gold
local function start(...)
    Roles, Ranks, MasterLooters = {}, {}, {};
    Session = { ID = "1", Auctions = { { price = 1200, }, }, Pot = { Mutators = {}, }, };
    raidIs(...);
end

local function cut(player)
    return Session.Pot.Cuts[player .. "-realm"];
end

local function hasBase(player)
    return ((Session.Pot.DistributionDetails[player .. "-realm"] or {})[BASE]) and true or false;
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ TESTS ]]

test("A player added by hand keeps their cut when the raid changes", function ()
    start("Me", "Bob");
    check(Pot:addPlayer("1", "Bankalt"), "added");

    raidIs("Me", "Bob", "Joiner");
    check(hasBase("bankalt"), "base after someone joined");
    equals(cut("bankalt"), 300, "cut after someone joined");

    raidIs("Me", "Bob");
    raidIs("Me", "Bob", "Bankalt");
    raidIs("Me", "Bob");
    check(hasBase("bankalt"), "base after joining and leaving themselves");
    equals(cut("bankalt"), 400, "cut after joining and leaving themselves");
end);

test("A player added by hand without a base stays without one", function ()
    start("Me");
    Pot:addPlayer("1", "Bankalt");
    Pot:setPlayerMutatorValue("1", "bankalt-realm", BASE, false);
    raidIs("Me", "Bob");

    check(not hasBase("bankalt"), "still unticked");
end);

test("A raider who leaves loses their base cut and gets it back when they return", function ()
    start("Me", "Bob");
    raidIs("Me");
    check(not hasBase("bob"), "no base after leaving");
    equals(cut("bob"), 0, "no cut after leaving");
    equals(cut("me"), 1200, "the rest goes to who's left");

    raidIs("Me", "Bob");
    check(hasBase("bob"), "base after returning");
end);

test("A raider who leaves with an adjustment keeps their cut", function ()
    start("Me", "Bob");
    Pot:setPlayerMutatorValue("1", "bob-realm", ADJUST, "0");
    raidIs("Me");

    check(hasBase("bob"), "still has a base");
end);

test("A raider in the raid without a base stays without one", function ()
    start("Me", "Bob");
    Pot:setPlayerMutatorValue("1", "bob-realm", BASE, false);
    raidIs("Me", "Bob", "Joiner");

    check(not hasBase("bob"), "still unticked");
    equals(cut("bob"), 0, "no cut");
end);

test("Mutators still apply to raiders who get their role later", function ()
    start("Me", "Bob");
    Pot:addMutator("1", { name = "Tanks", flat = "100", autoApplyTo = "TANK", });
    Pot:addPlayer("1", "Bankalt");
    Roles = { ["Bob-Realm"] = "TANK", ["Bankalt-Realm"] = "TANK", };
    raidIs("Me", "Bob", "Bankalt");

    check(Session.Pot.DistributionDetails["bob-realm"].Tanks, "a raider");
    check(Session.Pot.DistributionDetails["bankalt-realm"].Tanks, "a player added by hand who joined");
    check(hasBase("bob") and hasBase("bankalt"), "both keep their base");
end);

test("Renaming a player added by hand keeps their cut", function ()
    start("Me");
    Pot:addPlayer("1", "Bankalt");
    check(Pot:renamePlayer("1", "bankalt-realm", "Otheralt"), "renamed");
    raidIs("Me", "Bob");

    check(hasBase("otheralt"), "the new name has a base");
    equals(cut("bankalt"), nil, "the old name is gone");
    equals(Session.Pot.ManualPlayers["bankalt-realm"], nil, "and forgotten");
end);

test("Saving a player under the same name changes nothing", function ()
    start("Me");
    Pot:addPlayer("1", "Bankalt");
    Pot:renamePlayer("1", "bankalt-realm", "Bankalt");
    raidIs("Me", "Bob");

    check(hasBase("bankalt"), "still has a base");
end);

test("Deleting, clearing and importing forget who was added by hand", function ()
    for name, forget in pairs({
        delete = function () Pot:deletePlayer("1", "bankalt-realm"); end,
        clear = function () Pot:resetCuts("1"); end,
        import = function () Pot:importCuts("1", { ["me-realm"] = 1200, }); end,
    }) do
        start("Me");
        Pot:addPlayer("1", "Bankalt");
        forget();
        raidIs("Me", "Bankalt");
        raidIs("Me");

        check(not hasBase("bankalt"), name .. ": treated like any raider who left");
    end
end);

test("Sessions from before players added by hand were remembered still work", function ()
    start("Me", "Bob");
    Session.Pot.ManualPlayers = nil;
    raidIs("Me");
    check(not hasBase("bob"), "raid change");
    check(Pot:deletePlayer("1", "bob-realm"), "delete");
    check(Pot:addPlayer("1", "Bankalt"), "add");
end);

test("A locked session doesn't change", function ()
    start("Me", "Bob");
    Session.lockedAt = 1;
    raidIs("Me");

    equals(cut("bob"), 600, "still has their cut");
end);

--[[ AUTO APPLY TO ]]

--- Who gets a mutator, both when it's added and when a raider gets their cut afterwards
local function appliedTo(autoApplyTo)
    local Results = {};

    for index, addFirst in ipairs({ true, false, }) do
        start();
        Raid = { "Leader", "Helper", "Damage", "Healer", "Looter", };
        Ranks = { Leader = 2, Helper = 1, };
        Roles = { ["Damage-Realm"] = "DAMAGER", ["Healer-Realm"] = "HEALER", ["damage-realm"] = "DAMAGER", ["healer-realm"] = "HEALER", };
        MasterLooters = { Looter = true, };

        if (not addFirst) then
            Pot:calculateCuts("1");
        end
        Pot:addMutator("1", { name = "Bonus", flat = "1", autoApplyTo = autoApplyTo, });
        Pot:calculateCuts("1");

        local Names = {};
        for player, Mutators in pairs(Session.Pot.DistributionDetails) do
            if (Mutators.Bonus) then
                table.insert(Names, (player:gsub("%-realm$", "")));
            end
        end
        table.sort(Names);
        Results[index] = table.concat(Names, ",");
    end

    equals(Results[1], Results[2], autoApplyTo .. ": the same for new and existing raiders");

    return Results[1];
end

test("Every role works in both spellings", function ()
    for autoApplyTo, expected in pairs({
        RL = "leader",
        LEAD = "leader",
        ASSIST = "helper",
        DPS = "damage",
        DAMAGER = "damage",
        HEALER = "healer",
        HEAL = "healer",
        ML = "looter",
        ["RL, HEALER"] = "healer,leader",
        [" dps ,assist"] = "damage,helper",
        ["Looter-Realm, RL"] = "leader,looter",
        [""] = "",
        ["RL,"] = "leader",
        TANK = "",
    }) do
        equals(appliedTo(autoApplyTo), expected, ("%q"):format(autoApplyTo));
    end
end);

test("A player added by hand who isn't in the raid only gets what's meant for them", function ()
    start("Me");
    Pot:addMutator("1", { name = "Manual", flat = "1", autoApplyTo = "", });
    Pot:addMutator("1", { name = "Leader", flat = "1", autoApplyTo = "RL", });
    Pot:addMutator("1", { name = "Bank", flat = "1", autoApplyTo = "RL, Bankalt-Realm", });
    Pot:addPlayer("1", "Bankalt");

    local Mutators = Session.Pot.DistributionDetails["bankalt-realm"];
    check(not Mutators.Manual, "not one without auto apply");
    check(not Mutators.Leader, "not the leader's");
    check(Mutators.Bank, "the one with their name");
end);

--- Whether a typed name gets the mutator, with the real name functions
---
---@param typed string
---@param fqn string
---@param Group string[] Everyone in the group
---@param isForever? boolean
local function nameApplies(typed, fqn, Group, isForever)
    local Real = setmetatable({ isForever = isForever, User = { realm = "Realm", fqn = "Me-Realm", }, }, { __index = GL, });
    Real.User.groupMembers = function () return {}; end;
    -- Without realms, like the real one
    Real.User.groupMemberNames = function ()
        local Names = {};
        for _, name in ipairs(Group) do
            table.insert(Names, (name:gsub("%-.*$", "")));
        end

        return Names;
    end;
    Real.GDKP = { Session = {}, Auction = {}, };

    for _, path in ipairs({ "Utils/Strings.lua", "Utils/PlayerNames.lua", "Classes/GDKP/Pot.lua", }) do
        assert(loadstring(readFile(path), "@" .. path))("Gargul", Real);
    end
    Real.unitValueByName = function () end;
    Real.iEquals = function (_, left, right) return strlower(left or "") == strlower(right or ""); end;

    return Real.GDKP.Pot:appliesToRoles(typed, Real.GDKP.Pot:getPlayerRoles({ fqn = fqn, class = "mage", }));
end

test("Typed names work with and without their realm", function ()
    local Group = { "Bob-Realm", "Ann-Other", };
    check(nameApplies("bob", "Bob-Realm", Group), "our realm, without");
    check(nameApplies("Bob-Realm", "Bob-Realm", Group), "our realm, with");
    check(nameApplies("RL, Ann", "Ann-Other", Group), "another realm, without");
    check(nameApplies("Ann-Other", "Ann-Other", Group), "another realm, with");
    check(not nameApplies("Ann-Realm", "Ann-Other", Group), "the wrong realm");
    check(not nameApplies("Bo", "Bob-Realm", Group), "part of a name");
end);

test("Two raiders with the same name: without a realm it's the one on ours", function ()
    local Group = { "Bob-Realm", "Bob-Other", };
    check(nameApplies("Bob", "Bob-Realm", Group), "ours");
    check(not nameApplies("Bob", "Bob-Other", Group), "not the other one");
    check(nameApplies("Bob-Other", "Bob-Other", Group), "unless the realm is typed");
end);

test("Both spellings of a Forever name work", function ()
    local Group = { "Cline Gloomhaunt", };
    check(nameApplies("cline gloomhaunt", "Cline Gloomhaunt", Group, true), "with a space");
    check(nameApplies("DPS, Cline-Gloomhaunt", "Cline Gloomhaunt", Group, true), "with a dash");
    check(not nameApplies("Cline Otherlast", "Cline Gloomhaunt", Group, true), "another last name");
    check(nameApplies("mage", "Cline Gloomhaunt", Group, true), "keywords still work");
end);

test("New mutators leave a locked session alone", function ()
    start("Leader");
    Ranks = { Leader = 2, };
    Session.lockedAt = 1;
    Pot:addMutator("1", { name = "Bonus", flat = "1", autoApplyTo = "RL", });

    check(not Session.Pot.DistributionDetails["leader-realm"].Bonus, "not applied");
end);

--[[ THE "HOW ARE CUTS CALCULATED?" TOOLTIP ]]

local PERCENTAGE = "+__%adjust%__+";

test("The example in the tooltip is right", function ()
    local Raiders = { "Leader", "Extra", "Docka", "Dockb", };
    for i = 1, 21 do
        table.insert(Raiders, "Normal" .. string.char(96 + i));
    end

    start(unpack(Raiders));
    Session.Auctions[1].price = 1000;
    Pot:setPlayerMutatorValue("1", "extra-realm", PERCENTAGE, "50");
    Pot:setPlayerMutatorValue("1", "docka-realm", PERCENTAGE, "-50");
    Pot:setPlayerMutatorValue("1", "dockb-realm", PERCENTAGE, "-50");
    Pot:setPlayerMutatorValue("1", "leader-realm", PERCENTAGE, "200");
    Pot:calculateCuts("1");

    equals(GL:floor(Session.lastAvailableBase, 2), 37.73, "one full cut");
    equals(cut("normala"), 37, "normal cut");
    equals(cut("extra"), 56, "50% extra");
    equals(cut("docka"), 18, "-50%");
    equals(cut("leader"), 113, "200% extra");
end);

test("The management cut, mutators and gold adjustments come off before the base cuts", function ()
    start("Me", "Bob");
    Session.Auctions[1].price = 2000;
    Session.managementCut = 10;
    Pot:addMutator("1", { name = "Tanks", percentage = "10", autoApplyTo = "", });
    Pot:setPlayerMutatorValue("1", "me-realm", "Tanks", true);
    Pot:setPlayerMutatorValue("1", "bob-realm", ADJUST, "-200");
    Pot:calculateCuts("1");

    -- 2000 - 200 management + 200 taken from Bob = 2000, 10% of that is 200, 1800 left for 2 cuts
    equals(cut("me"), 1100, "a cut and 10% of what's left after the gold amounts");
    equals(cut("bob"), 700, "a cut minus 200");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("GDKPCuts: all tests passed");
