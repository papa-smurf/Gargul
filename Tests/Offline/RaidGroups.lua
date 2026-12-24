--[[
    Offline tests for raid groups (/gl groups), run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/RaidGroups.lua

    Loads the real Classes/RaidGroups.lua with a simulated raid and a fake clock. Covers sorting (moves that arrive late
    or never, combat, people joining), main tank roles, inviting, same-name players, filling slots, roster names, kicking
    and pasted rosters.
    Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

--[[ CLOCK ]]

local now = 1000;
local Scheduled = {};

local function schedule(seconds, func)
    local Handle = { at = now + seconds, func = func, };

    function Handle:Cancel()
        self.cancelled = true;
    end

    table.insert(Scheduled, Handle);
    return Handle;
end

--- Run every timer that's due within the given number of seconds, in order
local function advance(seconds)
    local target = now + seconds;

    while (true) do
        local Next, nextIndex;
        for index, Handle in ipairs(Scheduled) do
            if (not Handle.cancelled and Handle.at <= target and (not Next or Handle.at < Next.at)) then
                Next, nextIndex = Handle, index;
            end
        end

        if (not Next) then
            break;
        end

        now = Next.at;
        table.remove(Scheduled, nextIndex);
        Next.func();
    end

    now = target;
end

--[[ SIMULATED GROUP ]]

local SERVER_DELAY = .2;

local World, Calls, Messages, Listeners;

local function record(name, ...)
    table.insert(Calls, { name = name, args = { ... }, });
end

local function count(name)
    local total = 0;
    for _, Call in ipairs(Calls) do
        total = total + (Call.name == name and 1 or 0);
    end

    return total;
end

local function invited()
    local Names = {};
    for _, Call in ipairs(Calls) do
        if (Call.name == "InviteUnit") then
            table.insert(Names, Call.args[1]);
        end
    end

    return table.concat(Names, ",");
end

local function groupSize(group)
    local size = 0;
    for _, Member in ipairs(World.Members) do
        size = size + (Member.subgroup == group and 1 or 0);
    end

    return size;
end

--- Raid indexes don't stay the same after a move
local function shuffleIndexes()
    local Last = table.remove(World.Members);

    if (Last) then
        table.insert(World.Members, 1, Last);
    end
end

local function refuses(Member)
    return World.refuseAll or (World.refuseRoles and Member.role ~= nil);
end

_G.MAX_RAID_MEMBERS, _G.MEMBERS_PER_RAID_GROUP = 40, 5;
_G.C_Timer = { NewTimer = schedule, };
_G.GetTime = function () return now; end;
_G.strlower, _G.strupper, _G.strfind, _G.strsub, _G.strlen, _G.strmatch = string.lower, string.upper, string.find, string.sub, string.len, string.match;
_G.gsub, _G.strchar, _G.tinsert = string.gsub, string.char, table.insert;
_G.strtrim = function (value) return (tostring(value):gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.GetRealmName = function () return "Realm"; end;
_G.IsInGroup = function () return World.Members[1] ~= nil; end;
_G.IsInRaid = function () return World.isRaid; end;
_G.UnitIsGroupLeader = function () return World.isLead; end;
_G.UnitAffectingCombat = function (unit)
    local Member = World.Members[tonumber(unit:match("%d+"))];
    return Member and Member.inCombat or false;
end;
_G.GetRaidRosterInfo = function (index)
    local Member = World.Members[index];
    if (Member) then
        return Member.name, 0, Member.subgroup, 60, "Mage", "MAGE", "", true, false, Member.role, false;
    end
end;
_G.SetRaidSubgroup = function (index, group)
    local Member = World.Members[index];
    record("SetRaidSubgroup", Member.name, group);

    schedule(World.delay, function ()
        if (not refuses(Member) and groupSize(group) < 5) then
            Member.subgroup = group;
            shuffleIndexes();
        end
    end);
end;
_G.SwapRaidSubgroup = function (index, otherIndex)
    local Member, Other = World.Members[index], World.Members[otherIndex];
    record("SwapRaidSubgroup", Member.name, Other.name);

    schedule(World.delay, function ()
        if (not refuses(Member) and not refuses(Other)) then
            Member.subgroup, Other.subgroup = Other.subgroup, Member.subgroup;
            shuffleIndexes();
        end
    end);
end;
_G.ClearPartyAssignment = function (role, name)
    record("ClearPartyAssignment", role, name);
    for _, Member in ipairs(World.Members) do
        if (Member.name == name) then
            Member.role = nil;
        end
    end
end;
_G.UninviteUnit = function (name) record("UninviteUnit", name); end;
_G.ConvertToRaid = function () record("ConvertToRaid"); end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

--[[ GL ]]

local GL = {
    Profiler = { measure = function (_, _, func, ...) return func(...); end, },
    Player = { cacheClass = function () end, },
    DB = {
        get = function (_, key, default)
            local value = World.DB[key];
            return value == nil and default or value;
        end,
        set = function (_, key, value) World.DB[key] = value; end,
    },
    Events = {
        register = function (_, id, _, func) Listeners[id] = func; end,
        unregister = function (_, id) Listeners[id] = nil; end,
    },
    Interface = { Dialogs = { PopupDialog = { open = function (_, Dialog)
        record("PopupDialog", Dialog.question);
        Dialog.OnYes();
    end, }, }, },
    User = { name = "Me", realm = "Realm", fqn = "Me-Realm", },
    InviteUnit = function (name) record("InviteUnit", name); end,
    debug = function () end,
    uuid = function () return tostring({}); end,
    message = function (_, text) table.insert(Messages, "message: " .. text); end,
    warning = function (_, text) table.insert(Messages, "warning: " .. text); end,
    success = function (_, text) table.insert(Messages, "success: " .. text); end,
};

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

local function load(path)
    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

--- Load a single method from a file whose other code needs far more of the client
local function loadFunction(path, signature, prelude)
    local body = readFile(path):match("(" .. signature:gsub("%p", "%%%0") .. "%(.-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...; " .. (prelude or "") .. body, "@" .. path))("Gargul", GL);
end

load("Utils/Timers.lua");
load("Utils/Strings.lua");
load("Utils/PlayerNames.lua");
loadFunction("Utils/Misc.lua", "function GL:toboolean");
loadFunction("Utils/Misc.lua", "function GL:iEquals");
loadFunction("Utils/Misc.lua", "function GL:forEachGroupMember");
loadFunction("Utils/Tables.lua", "function GL:count");
loadFunction("Utils/Tables.lua", "function GL:empty");
loadFunction("Utils/Tables.lua", "function GL:inTable");
loadFunction("Classes/User.lua", "function User:groupMembers", "local User = GL.User; ");
load("Classes/RaidGroups.lua");

-- Class colors need a real unit
GL.formatPlayerName = function (_, name) return name; end;

local RaidGroups = GL.RaidGroups;

--[[ HELPERS ]]

local failures, passes = 0, 0;

local function check(condition, message)
    if (condition) then
        passes = passes + 1;
        return;
    end

    failures = failures + 1;
    print("FAIL: " .. message);
end

local function equals(actual, expected, message)
    check(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
end

--- What the game and User:refresh tell Gargul after the group changed
local function rosterUpdate()
    GL.User.isInGroup = IsInGroup();
    GL.User.isInRaid = World.isRaid;
    GL.User.hasAssist = World.isLead or World.hasAssist;

    local Matching = {};
    for _, func in pairs(Listeners) do
        table.insert(Matching, func);
    end

    for _, func in ipairs(Matching) do
        func();
    end
end

---@param Members? table[] { name, subgroup, role, inCombat, }
---@param Slots? table<number, string>
local function reset(Members, Slots)
    advance(1000);
    Scheduled, Calls, Messages, Listeners = {}, {}, {}, {};
    World = {
        Members = Members or {}, isRaid = Members ~= nil, isLead = Members ~= nil, hasAssist = false, delay = SERVER_DELAY,
        DB = { ["Utility.RaidRosters"] = { { name = "Test", Slots = Slots or {}, }, { name = "Other", Slots = {}, }, }, },
    };
    GL.Timers = {};
    GL.isForever = false;
    rosterUpdate();
end

local function said(text)
    for _, message in ipairs(Messages) do
        if (message:find(text, 1, true)) then
            return true;
        end
    end

    return false;
end

local function subgroupOf(name)
    for _, Member in ipairs(World.Members) do
        if (Member.name == name) then
            return Member.subgroup;
        end
    end
end

local FINISHED = "success: Finished applying raid roster";

World = { Members = {}, DB = {}, };

--[[ SORTING ]]

-- Any raid ends up like any roster, whatever the raid indexes do in the meantime
do
    math.randomseed(7);
    local unfinished, misplaced, crowded, mostMoves = 0, 0, 0, 0;

    for _ = 1, 300 do
        local Free, Members, Slots = {}, {}, {};
        for slot = 1, 40 do
            Free[slot] = slot;
        end

        for index = 1, math.random(1, 40) do
            local slot = table.remove(Free, math.random(#Free));
            Members[index] = { name = "Player" .. index, subgroup = math.ceil(slot / 5), };
        end

        -- Some of them, and some who aren't here
        for slot = 1, 40 do
            Free[slot] = slot;
        end
        for index = 1, 40 do
            if (math.random() < .7) then
                Slots[table.remove(Free, math.random(#Free))] = "Player" .. index;
            end
        end

        reset(Members, Slots);
        RaidGroups:sort();
        advance(60);

        unfinished = unfinished + ((#Messages <= 2 and said(FINISHED)) and 0 or 1);
        mostMoves = math.max(mostMoves, count("SetRaidSubgroup") + count("SwapRaidSubgroup"));
        for slot, name in pairs(Slots) do
            local group = subgroupOf(name);
            misplaced = misplaced + ((group and group ~= math.ceil(slot / 5)) and 1 or 0);
        end
        for group = 1, 8 do
            crowded = crowded + (groupSize(group) > 5 and 1 or 0);
        end
    end

    equals(unfinished, 0, "every sort finishes");
    equals(misplaced, 0, "everyone on the roster is in their group");
    equals(crowded, 0, "no group has more than 5 players");
    check(mostMoves <= 40, ("a sort never takes more than 40 moves (%d)"):format(mostMoves));
end

-- Moves that arrive late are waited for
do
    reset({ { name = "A", subgroup = 1, }, { name = "B", subgroup = 1, }, }, { [6] = "A", [11] = "B", });
    World.delay = 1.4;
    RaidGroups:sort();
    advance(1);
    equals(count("SetRaidSubgroup"), 1, "the next move waits for the first one");
    RaidGroups:sort();
    check(said("warning: Sorting is still in progress"), "a second sort is refused while the first one runs");
    advance(10);
    equals(count("SetRaidSubgroup"), 2, "a late move isn't sent twice");
    check(said(FINISHED), "late moves still finish the sort");
end

-- Moves that never arrive end in a warning, not in a success message
do
    reset({ { name = "A", subgroup = 1, }, }, { [6] = "A", });
    World.refuseAll = true;
    RaidGroups:sort();
    advance(30);
    equals(count("SetRaidSubgroup"), 3, "a refused move is tried three times");
    check(said("warning: Something went wrong while moving A"), "a refused move is reported");
    check(not said(FINISHED), "a refused move isn't a success");

    World.refuseAll = false;
    RaidGroups:sort();
    advance(5);
    check(said(FINISHED), "sorting works again after a failed sort");
end

-- Combat, losing assist and leaving stop the sort
do
    local function interrupted(interrupt)
        reset({ { name = "A", subgroup = 1, }, { name = "B", subgroup = 1, }, }, { [6] = "A", [11] = "B", });
        RaidGroups:sort();
        interrupt();
        advance(30);
        equals(count("SetRaidSubgroup"), 1, "no more moves after an interruption");
        check(not said(FINISHED), "an interrupted sort isn't a success");
    end

    interrupted(function () World.Members[2].inCombat = true; end);
    check(said("warning: Can't sort groups while B is in combat!"), "combat is reported");
    interrupted(function () World.isLead = false; rosterUpdate(); end);
    check(said("warning: You need to be the master looter"), "losing assist is reported");
    interrupted(function () World.Members, World.isRaid = {}, false; end);
    check(said("warning: You need to be in a raid!"), "leaving the raid is reported");
end

-- The plan follows the raid: people join, leave and get moved by someone else
do
    local Members, Slots = {}, {};
    for index = 1, 10 do
        Members[index] = { name = "P" .. index, subgroup = 1 + math.floor((index - 1) / 5), };
        Slots[index <= 5 and index + 5 or index - 5] = "P" .. index;
    end
    Slots[11] = "Late";

    reset(Members, Slots);
    RaidGroups:sort();
    advance(.6);
    table.insert(World.Members, 1, { name = "Late", subgroup = 8, });
    advance(.5);
    for index, Member in ipairs(World.Members) do
        if (Member.name == "P9") then
            table.remove(World.Members, index);
            break;
        end
    end
    for _, Member in ipairs(World.Members) do
        if (Member.name == "P1") then
            Member.subgroup = 7;
        end
    end
    advance(30);

    check(said(FINISHED), "a sort finishes when the raid changes halfway");
    equals(subgroupOf("Late"), 3, "someone who joined halfway goes to their group");
    equals(subgroupOf("P1"), 2, "someone who was moved by someone else goes back to their group");
end

-- The roster that was open when we clicked sort is used
do
    reset({ { name = "A", subgroup = 1, }, { name = "B", subgroup = 1, }, }, { [6] = "A", [11] = "B", });
    RaidGroups:sort();
    RaidGroups:activate(2);
    advance(10);
    equals(subgroupOf("B"), 3, "switching rosters doesn't change a sort that's running");
end

-- Main tanks and assists keep their role unless they can't be moved with it
do
    local function raid()
        return { { name = "Tank", subgroup = 1, role = "MAINTANK", }, { name = "Assist", subgroup = 1, role = "MAINASSIST", }, };
    end

    reset(raid(), { [1] = "Assist", [6] = "Tank", });
    RaidGroups:sort();
    advance(10);
    equals(count("ClearPartyAssignment"), 0, "roles stay when moving works");
    equals(subgroupOf("Tank"), 2, "a main tank is moved");

    reset(raid(), { [1] = "Assist", [6] = "Tank", });
    World.refuseRoles = true;
    RaidGroups:sort();
    advance(10);
    equals(count("ClearPartyAssignment"), 1, "only the role of the player who won't move is cleared");
    equals(subgroupOf("Tank"), 2, "a main tank is moved without their role");
    check(said(FINISHED), "clearing a role still finishes the sort");
end

--[[ SAME NAMES ]]

do
    for _, order in ipairs({ "ours last", "ours first", }) do
        local Members = { { name = "Foo-Other", subgroup = 1, }, { name = "Foo", subgroup = 1, }, { name = "Me", subgroup = 1, }, };
        if (order == "ours first") then
            Members[1], Members[2] = Members[2], Members[1];
        end

        reset(Members, { "Me", "Foo", });
        RaidGroups:setTank("Foo", true);
        equals(table.concat(RaidGroups:unassignedTanks(), ","), "Foo", "only our own Foo is a tank, " .. order);
        RaidGroups:removeExtras();
        equals(count("UninviteUnit"), 1, "one player is kicked, " .. order);
        equals(Calls[#Calls].args[1], "Foo-Other", "the Foo from the other realm is kicked, " .. order);
    end

    reset({ { name = "Foo-Other", subgroup = 1, }, { name = "Me", subgroup = 1, }, }, { "Me", "Foo", });
    equals(#RaidGroups:extras(), 0, "a name without a realm still finds someone from another realm");
end

--[[ FILLING SLOTS ]]

do
    local function names(List)
        local Names = {};
        for _, Entry in ipairs(List) do
            table.insert(Names, (Entry.fqn and RaidGroups:unitName(Entry) or Entry.name) .. (Entry.group and ("=" .. Entry.group) or ""));
        end

        return table.concat(Names, ",");
    end

    reset({
        { name = "zed", subgroup = 1, }, { name = "Me", subgroup = 1, }, { name = "Bob-Other", subgroup = 1, },
        { name = "Bob", subgroup = 1, }, { name = "Anna", subgroup = 1, },
    }, { [1] = "Me", [6] = "Away", });
    equals(names(RaidGroups:extras()), "Anna,Bob,Bob-Other,zed", "players not on the roster are sorted by name");
    equals(names(RaidGroups:candidates(2)), "Anna,Bob,Bob-Other,zed,Away=2", "players in the slot's own group are left out");
    equals(names(RaidGroups:candidates(7)), "Anna,Bob,Bob-Other,zed,Me=1", "players in another group come with their group");

    RaidGroups:roster().Classes = { away = "ROGUE", };
    local Candidates = RaidGroups:candidates(2);
    equals(Candidates[#Candidates].classFile, "ROGUE", "someone who isn't here keeps their class");

    RaidGroups:place(2, "Away");
    equals(RaidGroups:roster().Slots[2], "Away", "picking an assigned player moves them");
    equals(RaidGroups:roster().Slots[6], nil, "their old slot is empty");

    reset(nil, { [1] = "A", });
    equals(names(RaidGroups:candidates(6)), "A=1", "outside of a group only the roster is listed");
end

--[[ ROSTER NAMES ]]

do
    reset();
    equals(RaidGroups:defaultName(), "Roster 3", "the default name counts the rosters");
    RaidGroups:createRoster("Roster 4");
    equals(RaidGroups:defaultName(), "Roster 5", "the default name skips names that are taken");
    equals(RaidGroups:createRoster("  ").name, "Roster 5", "an empty name falls back to the default");
    equals(RaidGroups:createRoster(" Alts ").name, "Alts", "a given name is used");
    equals(RaidGroups:roster().name, "Alts", "a new roster is opened");
end

--[[ KICKING ]]

do
    reset({ { name = "Me", subgroup = 1, }, { name = "A", subgroup = 1, }, }, { "Me", });
    World.isLead = false;
    rosterUpdate();
    RaidGroups:removeExtras();
    RaidGroups:disband();
    equals(count("PopupDialog") + count("UninviteUnit"), 0, "without lead or assist nobody is kicked");

    World.hasAssist = true;
    rosterUpdate();
    RaidGroups:removeExtras();
    equals(count("UninviteUnit"), 1, "an assist can kick");
end

--[[ INVITING ]]

local INVITEES = { "Me", "A", "B", "C", "D", "E", "F", };

-- Solo: a party first, the rest once it's a raid
do
    reset(nil, INVITEES);
    RaidGroups:invite();
    equals(invited(), "A,B,C,D", "four players are invited first");

    World.Members, World.isLead = { { name = "Me", subgroup = 1, }, { name = "B", subgroup = 1, }, }, true;
    rosterUpdate();
    equals(count("ConvertToRaid"), 1, "the party is turned into a raid");
    equals(invited(), "A,B,C,D", "nobody else is invited before it's a raid");

    World.isRaid = true;
    rosterUpdate();
    equals(invited(), "A,B,C,D,E,F", "the rest is invited once it's a raid");
    advance(200);
    equals(#Messages, 0, "no warnings when it works");
end

-- Solo: nobody accepts
do
    reset(nil, INVITEES);
    RaidGroups:invite();
    advance(61);
    equals(invited(), "A,B,C,D,E,F", "the next players are invited when nobody accepts");
    check(said("message: Nobody accepted yet"), "the next invites are announced");
    advance(61);
    check(said("warning: Nobody accepted your invites"), "giving up is reported");
    equals(next(Listeners), nil, "no listener stays behind");

    -- The first batch gets another chance when the second one accepts
    reset(nil, INVITEES);
    RaidGroups:invite();
    advance(61);
    World.Members, World.isRaid, World.isLead = { { name = "Me", subgroup = 1, }, { name = "E", subgroup = 1, }, }, true, true;
    rosterUpdate();
    equals(invited(), "A,B,C,D,E,F,A,B,C,D", "earlier players are invited again");
end

-- Solo: we end up in someone else's raid
do
    reset(nil, INVITEES);
    RaidGroups:invite();
    World.Members, World.isRaid = { { name = "Boss", subgroup = 1, }, { name = "Me", subgroup = 1, }, }, true;
    rosterUpdate();
    advance(200);
    equals(invited(), "A,B,C,D", "nobody is invited to someone else's raid");
    check(said("warning: You need to be the master looter"), "stopping is reported");
end

-- In a party: wait for the raid, however long it takes
do
    reset({ { name = "Me", subgroup = 1, }, { name = "A", subgroup = 1, }, }, INVITEES);
    World.isRaid = false;
    rosterUpdate();
    RaidGroups:invite();
    advance(3);
    equals(invited(), "", "nobody is invited before it's a raid");
    World.isRaid = true;
    rosterUpdate();
    equals(invited(), "B,C,D,E,F", "everyone who's missing is invited once it's a raid");

    reset({ { name = "Me", subgroup = 1, }, { name = "A", subgroup = 1, }, }, INVITEES);
    World.isRaid = false;
    rosterUpdate();
    RaidGroups:invite();
    advance(11);
    check(said("warning: Your party couldn't be turned into a raid"), "a failed conversion is reported");
    equals(next(Listeners), nil, "no listener stays behind after a failed conversion");
end

-- A small roster fits in a party
do
    reset(nil, { "Me", "A", "B", });
    RaidGroups:invite();
    equals(invited(), "A,B", "a small roster is invited in one go");
    equals(next(Listeners), nil, "a small roster doesn't wait for a raid");
end

--[[ PASTED ROSTERS ]]

do
    local function slots(text)
        local Parsed = RaidGroups:parse(text);
        local Names = {};
        for slot = 1, 40 do
            if (Parsed and Parsed.Slots[slot]) then
                table.insert(Names, slot .. "=" .. Parsed.Slots[slot]);
            end
        end

        return table.concat(Names, ",");
    end

    reset();
    equals(slots("A B - C\nD"), "1=A,2=B,3=C,6=D", "a space separated paste");
    equals(slots("A, B\nC, D"), "1=A,2=B,6=C,7=D", "a comma separated paste");
    equals(slots("1:A,B\n3:C\n9:A"), "1=A,2=B,11=C", "a Gargul CSV");

    GL.isForever = true;
    equals(slots("Cline Gloomhaunt - Foo Bar\nAnn Lee"), "1=Cline Gloomhaunt,2=Foo Bar,6=Ann Lee", "Forever: last names stay with their first name");
    equals(slots("Cline-Gloomhaunt Foo Bar"), "1=Cline Gloomhaunt,2=Foo Bar", "Forever: hyphenated names");
    equals(slots("Cline Gloomhaunt,Foo Bar"), "1=Cline Gloomhaunt,2=Foo Bar", "Forever: commas without a space");
    equals(slots("Cline Gloomhaunt, Foo Bar"), "1=Cline Gloomhaunt,2=Foo Bar", "Forever: commas with a space");

    reset({ { name = "Foo Bar", subgroup = 1, }, });
    GL.isForever = true;
    equals(slots("Cline Foo Bar Ann Lee"), "1=Cline,2=Foo Bar,3=Ann Lee", "Forever: group members keep a first-name-only neighbour apart");
end

print(("%d passed, %d failed"):format(passes, failures));
os.exit(failures == 0 and 0 or 1);
