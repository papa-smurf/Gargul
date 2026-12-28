--[[
    Offline tests for virtual groups (/gl vg), run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/VirtualGroup.lua

    Gives every simulated player their own copy of the real virtual group and whisper transport code.
    Covers invites, accepting while in another virtual group, leaving, disbanding and restoring the group after a reload.
    Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

--[[ CLOCK ]]

local now = 1000;
local Timers = {};

local function advance(seconds)
    local target = now + seconds;

    while (true) do
        local nextID;
        for id, Timer in pairs(Timers) do
            if (Timer.at <= target and (not nextID or Timer.at < Timers[nextID].at)) then
                nextID = id;
            end
        end

        if (not nextID) then
            break;
        end

        local Timer = Timers[nextID];
        Timers[nextID] = nil;
        now = math.max(now, Timer.at);
        Timer.func();
    end

    now = target;
end

--[[ WOW API ]]

local LibDeflate = dofile(ROOT .. "/Libs/LibDeflate/LibDeflate.lua");

_G.LibStub = { GetLibrary = function () return LibDeflate; end, };
_G.GetTime = function () return now; end;
_G.GetServerTime = function () return math.floor(now); end;
_G.strlower, _G.strupper, _G.strfind, _G.strsub, _G.strlen, _G.strmatch = string.lower, string.upper, string.find, string.sub, string.len, string.match;
_G.tinsert, _G.tremove = table.insert, table.remove;
_G.floor, _G.max = math.floor, math.max;
_G.hooksecurefunc = function () end;
_G.RANDOM_ROLL_RESULT = "";
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.strsplit = function (separator, value)
    local Parts = {};
    for part in (value .. separator):gmatch("(.-)" .. separator) do
        table.insert(Parts, part);
    end

    return unpack(Parts);
end;

--[[ PLAYERS ]]

local Players = {};

local function newPlayer(name, SavedVariables)
    local fqn = name .. "-Realm";
    local Player = { name = name, fqn = fqn, Messages = {}, Alerts = {}, Listeners = {}, SavedVariables = SavedVariables or {}, };
    local GL = {
        User = { fqn = fqn, name = name, realm = "Realm", },
        Events = { register = function (_, _, event, func) Player.Listeners[event] = func; end, fire = function () end, },
        Commands = { CommandDescriptions = {}, ShorthandDictionary = {}, Dictionary = {}, },
        Interface = { Alerts = { fire = function (_, _, Details) table.insert(Player.Alerts, Details); end, }, Dialogs = { PopupDialog = {}, }, },
        Tests = { Fakes = {}, },
    };

    function GL:after(seconds, identifier, func)
        Timers[fqn .. identifier] = { at = now + math.max(seconds, .01), func = func, };
    end
    function GL:cancelTimer(identifier) Timers[fqn .. identifier] = nil; end
    function GL:message(message) table.insert(Player.Messages, message); end
    function GL:xd() end
    function GL:registerForInit() end
    function GL:createPattern(pattern) return pattern; end
    function GL:unitPlayerName(value) return value; end
    function GL:formatPlayerName(value) return value; end
    function GL:addRealm(value) return value:find("-", 1, true) and value or value .. "-Realm"; end
    function GL:stripRealm(value) return value:match("^([^-]+)-?(.*)$"); end
    function GL:playerNamesMatch(left, right) return left ~= nil and right ~= nil and left:lower() == right:lower(); end
    function GL:cloneTable(Table)
        local Clone = {};
        for key, value in pairs(Table) do
            Clone[key] = value;
        end

        return Clone;
    end

    -- Group.lua fakes the game's group functions, only its roster matters here
    local Group = { active = false, isRaid = false, Roster = {}, };
    function Group:newMember(member, classFile, rank) return { fqn = member, name = member, classFile = classFile or "PRIEST", rank = rank or 0, }; end
    function Group:selfMember() return self:newMember(fqn); end
    function Group:members() return self.Roster; end
    function Group:isLeader() return self.active and self.leaderFqn == fqn; end
    function Group:clear() self.active, self.Roster, self.leaderFqn = false, {}, nil; end
    function Group:memberByName(member)
        for _, Member in ipairs(self.Roster) do
            if (GL:playerNamesMatch(Member.fqn, GL:addRealm(member))) then
                return Member;
            end
        end
    end
    function Group:set(Members, leaderFqn, isRaid)
        self.active, self.leaderFqn, self.isRaid, self.Roster = true, leaderFqn, isRaid, {};
        for _, Member in ipairs(Members) do
            if (not self:memberByName(Member.fqn)) then
                table.insert(self.Roster, Member);
            end
        end
        if (not self:memberByName(fqn)) then
            table.insert(self.Roster, 1, self:selfMember());
        end

        return true;
    end
    GL.Tests.Fakes.Group = Group;
    GL.Tests.Fakes.CommTransport = {
        install = function (self) self.installed = true; end,
        uninstall = function (self) self.installed = false; end,
    };

    local Environment = setmetatable({
        GargulDB = Player.SavedVariables,
        SendChatMessage = function (line, _, _, target)
            if (Players[target]) then
                Players[target].Transport:receiveLine(fqn, line);
            end
        end,
    }, { __index = _G, });

    local function load(path)
        return setfenv(assert(loadfile(ROOT .. path)), Environment)("Gargul", GL);
    end

    Player.Group = Group;
    Player.Comm = GL.Tests.Fakes.CommTransport;
    Player.Transport = load("/Tests/Fakes/WhisperTransport.lua");
    Player.VirtualGroup = load("/Tests/Fakes/VirtualGroup.lua");
    Player.VirtualGroup:_init();
    Player.vg = GL.Commands.Dictionary.virtualgroup;
    Players[fqn] = Player;

    return Player;
end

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

local function reset()
    Timers, Players = {}, {};
    return newPlayer("Alpha"), newPlayer("Bravo"), newPlayer("Charlie");
end

local function logout(Player)
    Player.Listeners.PLAYER_LOGOUT();
    Players[Player.fqn] = nil;
    for id in pairs(Timers) do
        if (id:sub(1, #Player.fqn) == Player.fqn) then
            Timers[id] = nil;
        end
    end
end

local function login(Player)
    local Reloaded = newPlayer(Player.name, Player.SavedVariables);
    Reloaded.Listeners.PLAYER_ENTERING_WORLD();

    return Reloaded;
end

local function join(Leader, Member)
    Leader.vg("invite", Member.fqn);
    advance(5);
    Member.vg("accept");
    advance(10);
end

local function together(Leader, Member)
    return Leader.Group:isLeader()
        and Leader.Group:memberByName(Member.fqn) ~= nil
        and Member.Group.active
        and Member.Group.leaderFqn == Leader.fqn
        and Member.Comm.installed
        and Member.Comm.Remote == Member.Transport;
end

--[[ TESTS ]]

-- A plain invite
do
    local Alpha, Bravo = reset();
    join(Alpha, Bravo);
    check(#Bravo.Alerts == 1, "an invite shows an alert");
    check(together(Alpha, Bravo), "accepting joins the group");
end

-- Inviting someone puts you in a group of one, their invite still has to work
do
    local Alpha, Bravo = reset();
    Bravo.vg("invite", "Charlie");
    advance(5);
    join(Alpha, Bravo);
    check(#Bravo.Alerts == 1, "an invite shows an alert while in a group of one");
    check(together(Alpha, Bravo), "accepting leaves the group of one and joins");
end

-- Switching groups tells the old leader
do
    local Alpha, Bravo, Charlie = reset();
    join(Charlie, Bravo);
    join(Alpha, Bravo);
    check(together(Alpha, Bravo), "a member can switch to another group");
    check(not Charlie.Group:memberByName(Bravo.fqn), "the old leader sees them leave");
end

-- A leader who switches disbands their own group
do
    local Alpha, Bravo, Charlie = reset();
    join(Bravo, Charlie);
    join(Alpha, Bravo);
    check(together(Alpha, Bravo), "a leader can switch to another group");
    check(not Charlie.Group.active, "their old group is disbanded");
end

-- The leader lost the group (crash) and invites again, the member never noticed
do
    local _, Bravo = reset();
    join(Players["Alpha-Realm"], Bravo);
    local Alpha = newPlayer("Alpha");
    join(Alpha, Bravo);
    check(together(Alpha, Bravo), "a leader who lost the group can invite the same player again");
end

-- Leaving, and declining while in a group
do
    local Alpha, Bravo, Charlie = reset();
    join(Alpha, Bravo);
    Charlie.vg("invite", "Bravo");
    advance(5);
    Bravo.vg("decline");
    advance(5);
    check(together(Alpha, Bravo), "declining keeps you in your group");

    Bravo.vg("leave");
    advance(5);
    check(not Alpha.Group:memberByName(Bravo.fqn), "the leader sees a member leave");
    check(not Bravo.Group.active and not Bravo.Comm.installed, "the transport stops after leaving");

    Bravo.vg("accept");
    check(Bravo.Messages[#Bravo.Messages]:find("Nobody invited you", 1, true), "a declined invite is gone");
end

-- The leader reloads
do
    local Alpha, Bravo, Charlie = reset();
    join(Alpha, Bravo);
    join(Alpha, Charlie);
    Alpha.vg("raid");
    Alpha.vg("assist", "Bravo");
    advance(10);

    logout(Alpha);
    advance(5);
    Alpha = login(Alpha);
    check(Alpha.Group:isLeader() and #Alpha.Group.Roster == 3, "the leader's group is back right after a reload");
    check(Alpha.Group.isRaid and Alpha.Group:memberByName("Bravo").rank == 1, "raid and assist survive a reload");

    advance(90);
    check(together(Alpha, Bravo) and together(Alpha, Charlie), "members who are still there stay in the group");
    check(not next(Alpha.VirtualGroup.Unconfirmed), "everyone answered");
end

-- A member reloads, the raid changes meanwhile
do
    local Alpha, Bravo = reset();
    join(Alpha, Bravo);
    logout(Bravo);
    Alpha.vg("raid");
    advance(5);
    Bravo = login(Bravo);
    advance(90);
    check(together(Alpha, Bravo), "a member is back in the group after a reload");
    check(Bravo.Group.isRaid, "a member gets the changes they missed");
end

-- Both reload, one takes much longer
do
    local Alpha, Bravo = reset();
    join(Alpha, Bravo);
    logout(Alpha);
    logout(Bravo);
    Alpha = login(Alpha);
    advance(20);
    Bravo = login(Bravo);
    advance(90);
    check(together(Alpha, Bravo), "both can reload at the same time");
end

-- Someone left or disbanded while the other was reloading
do
    local Alpha, Bravo = reset();
    join(Alpha, Bravo);
    logout(Alpha);
    Bravo.vg("leave");
    advance(5);
    Alpha = login(Alpha);
    advance(90);
    check(not Alpha.Group:memberByName(Bravo.fqn), "a member who left during the reload is removed");

    Alpha, Bravo = reset();
    join(Alpha, Bravo);
    logout(Bravo);
    Alpha.vg("disband");
    advance(5);
    Bravo = login(Bravo);
    advance(90);
    check(not Bravo.Group.active and not Bravo.Comm.installed, "a group disbanded during the reload is gone");
end

-- Nobody answers
do
    local Alpha, Bravo = reset();
    join(Alpha, Bravo);
    logout(Bravo);
    logout(Alpha);
    Alpha = login(Alpha);
    advance(90);
    check(Alpha.Group:isLeader() and #Alpha.Group.Roster == 1, "a member who never answers is removed");

    logout(Alpha);
    Bravo = login(Bravo);
    advance(90);
    check(not Bravo.Group.active and not Bravo.Comm.installed, "a member leaves when the leader never answers");
end

-- The leader reloads before the roster reached the new member
do
    local Alpha, Bravo = reset();
    Alpha.vg("invite", "Bravo");
    advance(5);
    Bravo.vg("accept");
    while (not Alpha.Group:memberByName("Bravo")) do
        advance(.005);
    end
    check(not Bravo.Group.active, "the roster is still on its way");

    logout(Alpha);
    Alpha = login(Alpha);
    advance(90);
    check(together(Alpha, Bravo), "a member who just accepted still gets in after the leader reloaded");
end

-- Two players invite each other
do
    local Alpha, Bravo = reset();
    Alpha.vg("invite", "Bravo");
    Bravo.vg("invite", "Alpha");
    advance(5);
    Bravo.vg("accept");
    advance(10);
    check(together(Alpha, Bravo), "one of two crossed invites can be accepted");
    check(not Alpha.VirtualGroup.ReceivedInvite, "the other invite is gone");
end

-- A loot test clears the group while it's still being checked
do
    local Alpha, Bravo = reset();
    join(Alpha, Bravo);
    logout(Alpha);
    logout(Bravo);
    Bravo = login(Bravo);
    Bravo.Group:clear();
    check(pcall(advance, 90), "checking stops when the group is gone");
end

-- Open invites survive, old groups don't
do
    local Alpha, Bravo = reset();
    Alpha.vg("invite", "Bravo");
    advance(5);
    logout(Alpha);
    Alpha = login(Alpha);
    Bravo.vg("accept");
    advance(10);
    check(together(Alpha, Bravo), "an invite can be accepted after the leader reloaded");

    logout(Alpha);
    advance(601);
    Alpha = login(Alpha);
    check(not Alpha.Group.active, "a group from more than 10 minutes ago isn't restored");
end

print(("%d passed, %d failed"):format(passes, failures));
os.exit(failures == 0 and 0 or 1);
