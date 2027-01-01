--[[
    Offline tests for giving an award to someone else, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/AwardHistory.lua

    Loads the real award history, player selector, AwardedLoot and player name code with fake frames. Covers who can be
    picked or typed, their realm and class, and what an old award no longer does. Not part of the TOC.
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

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");

local NOON = os.time({ year = 2027, month = 1, day = 1, hour = 12, });
local HOUR = 3600;
local LINK = "|cffa335ee|Hitem:100|h[Sword]|h|r";
local now = NOON;

local function nothing() end

_G.strupper, _G.strlen, _G.tremove, _G.date = string.upper, string.len, table.remove, os.date;
_G.Gargul_L.CHAT = setmetatable({}, { __index = function (_, key) return key; end, });
_G.GetServerTime = function () return now; end;
_G.GetRealmName = function () return "Realm"; end;
_G.GetClassColor = function () return 1, 1, 1, "ffffffff"; end;
_G.UnitClassBase, _G.UnitGUID, _G.UnitAffectingCombat = nothing, nothing, nothing;

local Group, Question; -- Who's in the group and the confirmation that's open
local Done = {}; -- What an edit did
local function did(what)
    return function () Done[what] = (Done[what] or 0) + 1; end;
end

local GL = Frames.start(ROOT, {
    BoostedRolls = { importedFromSoftres = nothing, enabled = nothing, },
    Data = { Constants = {
        Comm = { Actions = {}, },
        tradeTimeInMinutes = 120,
        UnitClasses = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, PRIEST = 5, MAGE = 8, },
    }, },
    DB = { AwardHistory = {}, get = function (self, key)
        local checksum = key:match("^AwardHistory%.(.+)$");
        if (checksum) then return self.AwardHistory[checksum]; end

        return self[key];
    end, },
    DroppedLoot = {},
    Events = { fire = function (_, event) did(event)(); end, register = nothing, unregister = nothing, },
    Exporter = { disenchantedItemIdentifier = "||de||", },
    Interface = { Dialogs = { PopupDialog = { open = function (_, Dialog) Question = Dialog; end, }, }, },
    ItemTooltip = { register = nothing, },
    Player = { classByName = function (_, _, default) return default; end, },
    PlusOnes = { getPlusOnes = function () return 0; end, },
    User = {
        name = "Me", realm = "Realm", fqn = "Me-Realm", isMasterLooter = true, Guild = {},
        unitInGroup = function () return true; end,
        groupMembers = function () return Group; end,
        groupMemberNames = function ()
            local Names = {};
            for _, Member in ipairs(Group) do table.insert(Names, (Member.fqn:gsub("%-.*$", ""))); end

            return Names;
        end,
    },
    after = nothing,
    cancelTimer = nothing,
    debug = nothing,
    higherThanZero = function (_, value) return (tonumber(value) or 0) > 0; end,
    gt = function (_, a, b) return (tonumber(a) or 0) > b; end,
    registerForInit = nothing,
    sendChatMessage = did("announced"),
    warning = did("warned"),
});
GL.Settings.get = function (_, key, default)
    if (key == "AwardingLoot.awardMessagesEnabled" or key == "AwardingLoot.autoTradeAfterAwardingAnItem") then return true; end

    return default;
end;

local function loadFunction(path, signature)
    local body = readFile(path):match("\n(" .. signature:gsub("%p", "%%%0") .. "%(.-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...;\n" .. body))("Gargul", GL);
end

loadFunction("Utils/Strings.lua", "function GL:explode");
loadFunction("Utils/Strings.lua", "function GL:capitalize");
loadFunction("Utils/Misc.lua", "function GL:iEquals");
loadFunction("Utils/Colors.lua", "function GL:classColorize");

for _, path in ipairs({
    "Utils/Tables.lua", "Utils/PlayerNames.lua", "UI/Widgets/PlayerGrid.lua",
    "Interface/PlayerSelector.lua", "Interface/Award/Overview.lua", "Classes/AwardedLoot.lua",
}) do
    Frames.load(ROOT, path, GL);
end

GL.AwardedLoot.queueEditMutation = did("broadcast");
GL.AwardedLoot.initiateTrade = did("traded");

local Overview, Selector = GL.Interface.Award.Overview, GL.Interface.PlayerSelector;

local function member(fqn, classFile) return { fqn = fqn, classFile = classFile, }; end
local function roll(player, class) return { player = player, class = class, }; end

--- Start over: who's in the group (nil when solo) and how long ago the items were awarded
local function start(Members, hoursAgo)
    now = NOON;
    Done, Question = {}, nil;
    GL.isForever = nil;
    GL.Data.Constants.tradeTimeInMinutes = 120;
    GL.User.isInGroup = Members ~= nil;
    GL.User.isMasterLooter = true;
    Group = Members or { member("Me-Realm", "PRIEST"), };
    GL.DB.AwardHistory = {
        sword = {
            checksum = "sword", itemLink = LINK, timestamp = now - hoursAgo * HOUR, awardedTo = "Winner-Realm",
            awardedBy = "Me-Realm", winnerClass = 1, received = true,
            Rolls = { roll("Winner", "warrior"), roll("Gone", "mage"), roll("Far-Other", "hunter"), },
        },
    };
end

local function add(checksum, Award)
    Award.checksum, Award.itemLink = checksum, LINK;
    GL.DB.AwardHistory[checksum] = Award;
end

local function edit()
    Overview:buildData();
    for _, Entry in ipairs(Overview.Entries) do
        if (Entry.key == "sword") then Overview:reassign(Entry); end
    end
end

--- "Name-Realm" per listed player, gray ones between brackets
local function listed()
    local Names = {};
    for _, Player in ipairs(Selector.Grid.Sorted) do
        table.insert(Names, (Player.inactive and "(%s)" or "%s"):format(Player.name));
    end

    return table.concat(Names, " ");
end

local function pick(name)
    for _, Tile in ipairs(Selector.Grid.Tiles) do
        if (Tile.Player and Tile.Player.name == name) then
            Tile:Click();
            assert(Question, "no confirmation");

            return Question.OnYes();
        end
    end

    error(name .. " isn't listed");
end

local function typeName(name)
    Frames.type(Selector.Search, name);
    if (not Selector.OtherButton:IsShown()) then return false; end

    Selector.OtherButton:Click();
    Question.OnYes();

    return true;
end

--[[ WHO'S LISTED ]]

test("In the raid", function ()
    start({ member("Me-Realm", "PRIEST"), member("Winner-Realm", "WARRIOR"), member("Bob-Realm", "PALADIN"), }, 1);
    edit();

    equals(listed(), "Bob-Realm Me-Realm (Far-Other) (Gone-Realm)", "the group, and gray who left");
    check(not typeName("Stranger"), "names can't be typed");
end);

test("After the raid", function ()
    start(nil, 1);
    edit();
    equals(listed(), "Far-Other Gone-Realm Me-Realm", "everyone who rolled, and nobody is gray");

    start({ member("Me-Realm", "PRIEST"), member("New-Realm", "PALADIN"), }, 30);
    edit();
    equals(listed(), "Far-Other Gone-Realm Me-Realm New-Realm", "also in the next raid");
end);

test("Other awards of that raid", function ()
    start(nil, 30);
    local raid = GL.DB.AwardHistory.sword.timestamp;
    add("shield", { timestamp = raid + 60, awardedTo = "Lucky-Realm", winnerClass = 2, });
    add("dust", { timestamp = raid + 60, awardedTo = "||de||", });
    add("old", { timestamp = raid - 72 * HOUR, awardedTo = "Lastweek-Realm", });
    edit();
    equals(listed(), "Far-Other Gone-Realm Lucky-Realm Me-Realm", "who won something, not the disenchanter or other raids");

    -- 23:00 and 01:00
    start(nil, 30);
    GL.DB.AwardHistory.sword.timestamp = NOON - 37 * HOUR;
    add("shield", { timestamp = NOON - 35 * HOUR, awardedTo = "Late-Realm", });
    edit();
    check(listed():find("Late-Realm", 1, true), "a raid that went past midnight is one raid");
end);

test("Awards from someone on another realm", function ()
    start(nil, 30);
    GL.DB.AwardHistory.sword.awardedBy = "Boss-Other";
    edit();
    check(listed():find("Gone-Other", 1, true), "names without a realm are from theirs");

    pick("Far-Other");
    equals(GL.DB.AwardHistory.sword.awardedBy, "Boss-Other", "they're still the one who awarded it");
    edit();
    check(listed():find("Gone-Other", 1, true), "also when it's changed again");
end);

test("Not allowed to change awards", function ()
    start({ member("Me-Realm", "PRIEST"), }, 1);
    Selector:close();
    GL.User.isMasterLooter = false;
    edit();
    check(not Selector.isVisible and Done.warned == 1, "a warning instead");
end);

--[[ WHAT AN EDIT DOES ]]

test("Someone in the raid", function ()
    start({ member("Me-Realm", "PRIEST"), member("Bob-Other", "PALADIN"), member("Bob-Realm", "MAGE"), }, 1);
    edit();
    pick("Bob-Other");

    local Award = GL.DB.AwardHistory.sword;
    equals(Award.awardedTo, "Bob-Other", "the right one of two players with the same name");
    equals(Award.winnerClass, 2, "with their own class");
    equals(Award.received, false, "still has to get it");
    check(Done.announced == 1 and Done.broadcast == 1 and Done.traded == 1, "announced, broadcast and traded");
    equals(Done["GL.ITEM_AWARD_EDITED"], 1, "the history hears about it");
    check(not Selector.isVisible, "closed");
end);

test("Someone who left the raid", function ()
    start({ member("Me-Realm", "PRIEST"), }, 1);
    edit();
    pick("Far-Other");

    equals(GL.DB.AwardHistory.sword.awardedTo, "Far-Other", "keeps their realm");
    equals(GL.DB.AwardHistory.sword.winnerClass, 3, "and their class");
    check(Done.announced == 1 and Done.broadcast == 1, "the group hears about it");
    equals(Done.traded, nil, "there's nobody to trade");
end);

test("An item that's too old to trade", function ()
    for _, received in ipairs({ true, false, }) do
        start({ member("Me-Realm", "PRIEST"), member("New-Realm", "PALADIN"), }, 30);
        GL.DB.AwardHistory.sword.received = received;
        edit();
        pick("Gone-Realm");

        local Award = GL.DB.AwardHistory.sword;
        equals(Award.awardedTo, "Gone-Realm", "changed");
        equals(Award.winnerClass, 8, "with their class");
        equals(Award.received, received, "stays given or not");
        equals(Done["GL.ITEM_AWARD_EDITED"], 1, "the history hears about it");
        check(not Done.announced and not Done.broadcast and not Done.traded, "the new group doesn't");
    end
end);

test("Typed names", function ()
    for typed, expected in pairs({ stranger = "Stranger-Realm", ["Stranger - Living Flame"] = "Stranger-LivingFlame", }) do
        start(nil, 30);
        edit();
        check(typeName(typed), typed .. " can be typed");
        equals(GL.DB.AwardHistory.sword.awardedTo, expected, typed);
        equals(GL.DB.AwardHistory.sword.winnerClass, nil, "without the old winner's class");
    end

    start(nil, 1);
    edit();
    check(typeName("Stranger"), "also for a recent item when solo");
    equals(Done.traded, nil, "without trading");
end);

--[[ FOREVER ]]

test("Items can be traded for 4 hours on Forever, 2 elsewhere", function ()
    for _, Case in ipairs({ { 120, 1.9, false, }, { 120, 2.1, true, }, { 240, 3.9, false, }, { 240, 4.1, true, }, }) do
        start({ member("Me-Realm", "PRIEST"), }, Case[2]);
        GL.Data.Constants.tradeTimeInMinutes = Case[1];
        edit();
        equals(typeName("Stranger"), Case[3], ("typing after %s hours with %s minutes"):format(Case[2], Case[1]));
        equals(Done.broadcast, nil, "nothing is broadcast");
    end
end);

test("Last names on Forever", function ()
    start(nil, 30);
    GL.isForever = true;
    Group = { member("Me Myself", "PRIEST"), };
    local Award = GL.DB.AwardHistory.sword;
    Award.awardedTo, Award.awardedBy = "Cline Gloomhaunt", "Me Myself";
    Award.Rolls = { roll("Cline Gloomhaunt", "warrior"), roll("Cline Dawnsong", "mage"), };
    edit();
    equals(listed(), "Cline Dawnsong Me Myself", "the winner is left out, not everyone called Cline");

    pick("Cline Dawnsong");
    equals(GL.DB.AwardHistory.sword.awardedTo, "Cline Dawnsong", "picked");

    for _, typed in ipairs({ "bob builder", "Bob-Builder", }) do
        edit();
        check(typeName(typed), typed .. " can be typed");
        equals(GL.DB.AwardHistory.sword.awardedTo, "Bob Builder", typed);
        GL.DB.AwardHistory.sword.awardedTo = "Cline Gloomhaunt";
    end
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("Award history: all tests passed");
