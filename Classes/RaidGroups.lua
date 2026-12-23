local L = Gargul_L;

--[[
    Saved raid rosters: invite them, sort the raid into their groups and assign their tanks
]]

local _, GL = ...;

---@class RaidGroups
local RaidGroups = {
    migrationInProgress = false,
};
GL.RaidGroups = RaidGroups; ---@type RaidGroups

--[[ CONSTANTS ]]
local GROUPS, GROUP_SIZE = 8, 5;
local TANK_GROUP = 9;
local PARTY_SIZE = 5;
local ROSTERS_KEY, ACTIVE_KEY = "Utility.RaidRosters", "Utility.RaidRosterActive";
local CONVERT_LISTENER = "RaidGroupsConvertListener";
local CONVERT_TIMER = "RaidGroups.convertTimeout";

--[[ ROSTERS ]]

---@param name string
---@param Parsed? table As returned by parse()
---@return table
local function newRoster(name, Parsed)
    return {
        name = name,
        Slots = Parsed and Parsed.Slots or {},
        Tanks = Parsed and Parsed.Tanks or {},
        Classes = {},
    };
end

---@param name string
---@return string
function RaidGroups:key(name)
    return GL:playerNameKey(name);
end

--- The saved rosters, there's always at least one
---
---@return table[]
function RaidGroups:rosters()
    local Rosters = GL.DB:get(ROSTERS_KEY);

    if (not Rosters or not Rosters[1]) then
        -- The old window kept a single roster as text
        local Parsed = self:parse(GL.DB:get("Utility.RaidGroupsString", ""));

        Rosters = { newRoster((L["Roster %d"]):format(1), Parsed), };
        GL.DB:set(ROSTERS_KEY, Rosters);
    end

    return Rosters;
end

---@return number
function RaidGroups:activeIndex()
    return math.max(1, math.min(GL.DB:get(ACTIVE_KEY, 1), #self:rosters()));
end

---@return table
function RaidGroups:roster()
    local Roster = self:rosters()[self:activeIndex()];

    Roster.Slots, Roster.Tanks, Roster.Classes = Roster.Slots or {}, Roster.Tanks or {}, Roster.Classes or {};

    return Roster;
end

--- An empty slot, in the same group as the given one if there's room
---
---@param near number
---@return number|nil
function RaidGroups:freeSlot(near)
    local Slots = self:roster().Slots;
    local first = (math.ceil(near / GROUP_SIZE) - 1) * GROUP_SIZE + 1;

    for slot = first, first + GROUP_SIZE - 1 do
        if (not Slots[slot]) then
            return slot;
        end
    end

    for slot = 1, GROUPS * GROUP_SIZE do
        if (not Slots[slot]) then
            return slot;
        end
    end
end

---@param index number
---@return nil
function RaidGroups:activate(index)
    GL.DB:set(ACTIVE_KEY, index);
end

--- Add a roster and switch to it
---
---@param name? string
---@param Parsed? table
---@return table
function RaidGroups:createRoster(name, Parsed)
    local Rosters = self:rosters();
    local Roster = newRoster(name or (L["Roster %d"]):format(#Rosters + 1), Parsed);

    table.insert(Rosters, Roster);
    self:activate(#Rosters);

    return Roster;
end

---@param name string
---@return nil
function RaidGroups:renameRoster(name)
    name = strtrim(name or "");

    if (name ~= "") then
        self:roster().name = name;
    end
end

--- Delete the active roster, the last one is emptied instead
---
---@return nil
function RaidGroups:deleteRoster()
    local Rosters = self:rosters();
    local index = self:activeIndex();

    table.remove(Rosters, index);

    if (not Rosters[1]) then
        Rosters[1] = newRoster((L["Roster %d"]):format(1));
    end

    self:activate(math.max(1, index - 1));
end

---@param Parsed table
---@return nil
function RaidGroups:replaceRoster(Parsed)
    local Roster = self:roster();

    Roster.Slots, Roster.Tanks = Parsed.Slots, Parsed.Tanks;
end

---@param name string
---@return number|nil
function RaidGroups:slotOf(name)
    local key = self:key(name);

    for slot, player in pairs(self:roster().Slots) do
        if (self:key(player) == key) then
            return slot;
        end
    end
end

--- Put a player in a slot. Someone already on the roster trades places with whoever is there,
--- a newcomer moves whoever is there to a free slot (nothing happens when the roster is full)
---
---@param slot number
---@param name string
---@return nil
function RaidGroups:place(slot, name)
    name = GL:storedPlayerName(strtrim((gsub(name or "", "[,:]", ""))));

    if (name == "") then
        return;
    end

    local Slots = self:roster().Slots;
    local from = self:slotOf(name);

    if (from) then
        Slots[from] = Slots[slot];
    elseif (Slots[slot]) then
        local free = self:freeSlot(slot);

        if (not free) then
            return;
        end

        Slots[free] = Slots[slot];
    end

    Slots[slot] = name;
end

---@param from number
---@param to number
---@return nil
function RaidGroups:swapSlots(from, to)
    local Slots = self:roster().Slots;

    Slots[from], Slots[to] = Slots[to], Slots[from];
end

---@param slot number
---@return nil
function RaidGroups:clearSlot(slot)
    local Roster = self:roster();
    local name = Roster.Slots[slot];

    if (name) then
        Roster.Tanks[self:key(name)] = nil;
        Roster.Slots[slot] = nil;
    end
end

--- Change the name in a slot, keeping the tank mark
---
---@param slot number
---@param name string
---@return nil
function RaidGroups:rename(slot, name)
    local isTank = self:isTank(self:roster().Slots[slot]);

    if (strtrim(name or "") == "") then
        return;
    end

    self:clearSlot(slot);
    self:place(slot, name);

    if (isTank) then
        self:setTank(self:roster().Slots[self:slotOf(name) or slot], true);
    end
end

---@param name? string
---@return boolean
function RaidGroups:isTank(name)
    return name ~= nil and self:roster().Tanks[self:key(name)] == true;
end

---@param name? string
---@param isTank boolean
---@return nil
function RaidGroups:setTank(name, isTank)
    if (name) then
        self:roster().Tanks[self:key(name)] = isTank or nil;
    end
end

---@return string[] Names in group order
function RaidGroups:names()
    local Names = {};
    local Slots = self:roster().Slots;

    for slot = 1, GROUPS * GROUP_SIZE do
        if (Slots[slot]) then
            table.insert(Names, Slots[slot]);
        end
    end

    return Names;
end

--[[ IMPORT / EXPORT ]]

--- Read a Wowhead comp link, a Raid-Helper export or a Gargul group CSV
---
---@param input? string
---@return table|nil Parsed { Slots, Tanks, players, Skipped, }
---@return string|nil error
function RaidGroups:parse(input)
    local invalid = L["Invalid group data provided, check your format!"];
    input = strtrim((gsub(tostring(input or ""), "\r", "")));

    if (input == "") then
        return nil, invalid;
    end

    if (strfind(input, "/raid%-composition")) then
        input = self:normalizeWowheadInput(input);
    elseif (not strfind(input, ":", 1, true)) then
        input = self:normalizeRaidHelperInput(input);
    end

    local Parsed = { Slots = {}, Tanks = {}, Skipped = {}, players = 0, };
    local Seen, Filled = {}, {};

    for line in input:gmatch("[^\n]+") do
        local Segments = GL:explode(strtrim(line), ":");
        local group = tonumber(Segments[1]);

        if (strtrim(line) ~= "") then
            if (not group or group < 1 or group > TANK_GROUP or group % 1 ~= 0) then
                return nil, invalid;
            end

            for _, name in ipairs(GL:explode(Segments[2] or "", ",")) do
                name = GL:storedPlayerName(strtrim(name));

                if (name ~= "" and name ~= "-") then
                    local key = self:key(name);

                    if (group == TANK_GROUP) then
                        Parsed.Tanks[key] = true;
                    elseif (Seen[key]) then
                        return nil, (L["%s is listed twice on the roster!"]):format(name);
                    else
                        Seen[key] = true;
                        Filled[group] = (Filled[group] or 0) + 1;

                        if (Filled[group] > GROUP_SIZE) then
                            table.insert(Parsed.Skipped, name);
                        else
                            Parsed.Slots[(group - 1) * GROUP_SIZE + Filled[group]] = name;
                            Parsed.players = Parsed.players + 1;
                        end
                    end
                end
            end
        end
    end

    if (Parsed.players == 0) then
        return nil, invalid;
    end

    return Parsed;
end

--- The active roster as a Gargul group CSV, tanks are listed as group 9
---
---@return string
function RaidGroups:exportRoster()
    local Slots = self:roster().Slots;
    local Lines, Tanks = {}, {};

    for group = 1, GROUPS do
        local Names = {};

        for position = 1, GROUP_SIZE do
            local name = Slots[(group - 1) * GROUP_SIZE + position];

            if (name) then
                table.insert(Names, name);

                if (self:isTank(name)) then
                    table.insert(Tanks, name);
                end
            end
        end

        if (Names[1]) then
            table.insert(Lines, ("%d:%s"):format(group, table.concat(Names, ",")));
        end
    end

    if (Tanks[1]) then
        table.insert(Lines, ("%d:%s"):format(TANK_GROUP, table.concat(Tanks, ",")));
    end

    return table.concat(Lines, "\n");
end

--- Output everyone currently in the group in a CSV format
---
---@return nil
function RaidGroups:toCSV()
    local csv = "";
    for _, Player in pairs(GL.User:groupMembers()) do
        csv = csv .. Player.name .. ",";
    end

    GL:frameMessage(strsub(csv, 1, -2));
end

--- Transform the raid helper comp tool format to something Gargul can use
---
---@param input string
---@return string
function RaidGroups:normalizeRaidHelperInput(input)
    local playerDelimiter = " ";

    -- Determine the correct delimiter
    if (GL:strContains(input, ", ")) then
        playerDelimiter = ", ";
    elseif (GL:strContains(input, "; ")) then
        playerDelimiter = "; ";
    end

    local group = 1;
    local output = "";
    for line in input:gmatch("[^\n]+") do
        if (group > GROUPS) then
            break;
        elseif (group > 1) then
            output = output .. "\n";
        end

        output = output .. group .. ":";

        local Players = GL:explode(line, playerDelimiter);

        local PlayerNames = {};
        for _, playerName in pairs(Players) do
            playerName = strtrim(playerName);

            if (playerName ~= "-") then
                table.insert(PlayerNames, playerName);
            end
        end

        output = output .. table.concat(PlayerNames, ",");
        group = group + 1;
    end

    return output;
end

--- Transform the wowhead raid comp format to something Gargul can use
--- Example: https://tbc.wowhead.com/raid-composition#0xr000g;Zhorax;Gargul;;;;SomeWarrior
---
---@param input string
---@return string
function RaidGroups:normalizeWowheadInput(input)
    local firstSemicolonPosition = strfind(input, ";");
    local firstHashtagPosition = strfind(input, "#");

    if (not firstSemicolonPosition
        or not firstHashtagPosition
    ) then
        return "";
    end

    -- A helper function to transform a wowhead spec hash into a spec index (see https://wow.tools/dbc/?dbc=talenttab&build=2.5.2.40260#page=1)
    local function specHashToSpec(specHash)
        local wowheadSpecIndexes = { 0, 41, 61, 81, 161, 163, 164, 181, 182, 183, 201, 202, 203, 261, 262, 263, 281, 282, 283, 301, 302, 303, 361, 362, 363, 381, 382, 383, };
        local wowheadSpecHashes = "0bcdfghjkmnpqrstvwxyzBCDFGHJKLMNPQRSTVWXYZ123456789";
        local hashPosition = strfind(wowheadSpecHashes, specHash);

        if (not hashPosition) then
            return 0;
        end

        return wowheadSpecIndexes[hashPosition] or 0;
    end

    -- IDs of specs we consider to be tanks
    local TankSpecs = {
        163, -- Prot Warrior
        281, -- Feral
        383, -- Prot Pally
    }

    local urlLength = GL:count(input);
    local raiderString = GL:urlDecode(strsub(input, firstSemicolonPosition + 1));
    local specString = strsub(
        input,
        firstHashtagPosition + 2, -- 2 because we want to skip the leading zero
        urlLength - firstHashtagPosition - (urlLength - firstSemicolonPosition - firstHashtagPosition) - 1 -- Quick math
    );
    local Specs = GL:explode(specString);
    local Members = GL:explode(raiderString, ";");
    local Groups = {{}, {}, {}, {}, {}, {}, {}, {}, {}}; -- 9 groups, 9th is reserved for tank assignments
    local membersProcessed = 0;
    local currentGroupNumber = 1;

    for _, member in ipairs(Members) do
        -- Everything past group 8 is considered "benched" in the comp tool
        if (currentGroupNumber > GROUPS) then
            break;
        end

        membersProcessed = membersProcessed + 1;

        if (type(member) == "string"
            and not GL:empty(member)
        ) then
            -- Add the member to its group
            table.insert(Groups[currentGroupNumber], member);

            -- If the member's spec is concerned "tank" we add it to the tank group as well
            local spec = specHashToSpec(Specs[membersProcessed] or 0);
            if (GL:inTable(TankSpecs, spec)) then
                table.insert(Groups[TANK_GROUP], member);
            end
        end

        -- Our current group has 5 members in it, switch to the next group
        if (math.fmod(membersProcessed, GROUP_SIZE) == 0) then
            currentGroupNumber = currentGroupNumber + 1;
        end
    end

    local Lines = {};
    for group, GroupMembers in ipairs(Groups) do
        table.insert(Lines, group .. ":" .. table.concat(GroupMembers, ","));
    end

    return table.concat(Lines, "\n");
end

--[[ THE GROUP WE'RE IN ]]

---@return boolean
function RaidGroups:inGroup()
    return GL.User.isInGroup and true or false;
end

---@return table[] Nobody while we're not in a group
function RaidGroups:members()
    return self:inGroup() and GL.User:groupMembers() or {};
end

--- Group members by name and by name-realm, rosters can use either
---
---@param Members table[]
---@return table<string, table>
function RaidGroups:memberLookup(Members)
    local Lookup = {};

    for _, Member in ipairs(Members) do
        Lookup[self:key(Member.name)] = Lookup[self:key(Member.name)] or Member;
    end

    for _, Member in ipairs(Members) do
        if (Member.fqn) then
            Lookup[self:key(Member.fqn)] = Member;
        end
    end

    return Lookup;
end

--- Who of these isn't in the group, we ourselves don't count
---
---@param Names? string[] Defaults to the active roster
---@return string[]
function RaidGroups:missing(Names)
    local Lookup = self:memberLookup(self:members());
    local Missing = {};

    for _, name in ipairs(Names or self:names()) do
        if (not Lookup[self:key(name)]
            and not GL:playerNamesMatch(name, GL.User.name)
            and not GL:playerNamesMatch(name, GL.User.fqn)
        ) then
            table.insert(Missing, name);
        end
    end

    return Missing;
end

--- Group members who aren't on the roster
---
---@return table[]
function RaidGroups:extras()
    local Members = self:members();
    local Lookup = self:memberLookup(Members);
    local OnRoster, Extras = {}, {};

    for _, name in ipairs(self:names()) do
        local Member = Lookup[self:key(name)];

        if (Member) then
            OnRoster[Member] = true;
        end
    end

    for _, Member in ipairs(Members) do
        if (not OnRoster[Member]) then
            table.insert(Extras, Member);
        end
    end

    return Extras;
end

--- The name to hand to Blizzard for a group member
---
---@param Member table
---@return string
function RaidGroups:unitName(Member)
    return GL:storedPlayerName(GL:iEquals(Member.realm, GL.User.realm) and Member.name or Member.fqn);
end

--- Fill the active roster with the group as it is now
---
---@return nil
function RaidGroups:copyGroup()
    local Roster = self:roster();
    local Slots, Tanks, Filled = {}, {}, {};

    for _, Member in ipairs(self:members()) do
        local group = Member.subgroup or 1;
        local name = self:unitName(Member);
        Filled[group] = (Filled[group] or 0) + 1;
        Slots[(group - 1) * GROUP_SIZE + Filled[group]] = name;

        if (Member.role == "MAINTANK") then
            Tanks[self:key(name)] = true;
        end
    end

    Roster.Slots, Roster.Tanks = Slots, Tanks;
end

--[[ INVITING ]]

---@param Names string[]
---@return nil
local function inviteAll(Names)
    for _, name in ipairs(Names) do
        GL.InviteUnit(name);
    end
end

-- Game API calls live in methods, file locals would slip past the fake group the tests put around us
---@return nil
function RaidGroups:convertToRaid()
    local convert = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid;
    convert();
end

---@return nil
function RaidGroups:stopWaitingToConvert()
    GL.Events:unregister(CONVERT_LISTENER);
    GL:cancelTimer(CONVERT_TIMER);
end

--- Invite everyone who's missing, turning the party into a raid when they don't fit
---
---@param Roster? string[] Who should be in the group, defaults to the active roster
---@return nil
function RaidGroups:invite(Roster)
    local Names = self:missing(Roster);

    self:stopWaitingToConvert();

    if (not Names[1]) then
        return;
    end

    -- The game would answer every single invite with an error
    if (self:inGroup() and not GL.User.hasAssist and not UnitIsGroupLeader("player")) then
        return GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
    end

    local size = self:inGroup() and #self:members() or 1;

    if (GL.User.isInRaid or size + #Names <= PARTY_SIZE) then
        return inviteAll(Names);
    end

    if (self:inGroup()) then
        if (not UnitIsGroupLeader("player")) then
            return GL:warning(L["Only the group leader can turn your party into a raid"]);
        end

        self:convertToRaid();
        GL:after(1, nil, function ()
            inviteAll(Names);
        end);

        return;
    end

    -- There's no raid to convert until someone accepts
    local First, Rest = {}, {};
    for index, name in ipairs(Names) do
        table.insert(index < PARTY_SIZE and First or Rest, name);
    end

    GL.Events:register(CONVERT_LISTENER, "GL.GROUP_ROSTER_UPDATE_THROTTLED", function ()
        if (not GL.User.isInGroup) then
            return;
        end

        if (not GL.User.isInRaid) then
            if (UnitIsGroupLeader("player")) then
                self:convertToRaid();
            end

            return;
        end

        self:stopWaitingToConvert();
        inviteAll(Rest);
    end);
    GL:after(120, CONVERT_TIMER, function ()
        self:stopWaitingToConvert();
    end);

    inviteAll(First);
end

--[[ REMOVING ]]

--- Remove everyone who isn't on the roster, after asking
---
---@return nil
function RaidGroups:removeExtras()
    -- An empty roster would remove everyone
    if (not self:names()[1]) then
        return GL:warning(L["This roster is empty: paste one, copy your raid or click a slot"]);
    end

    local Names = {};
    for _, Member in ipairs(self:extras()) do
        if (not GL:playerNamesMatch(Member.name, GL.User.name)) then
            table.insert(Names, self:unitName(Member));
        end
    end

    if (not Names[1]) then
        return GL:message(L["Everyone in your group is on the roster"]);
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Remove %s from the group?"]):format(table.concat(Names, ", ")),
        OnYes = function ()
            for _, playerName in ipairs(Names) do
                UninviteUnit(playerName);
            end
        end,
    });
end

---@return nil
function RaidGroups:disband()
    GL.Interface.Dialogs.PopupDialog:open({
        question = L["Are you sure?"],
        OnYes = function ()
            GL:forEachGroupMember(function (Member)
                if (not GL:playerNamesMatch(Member.name, GL.User.name)) then
                    UninviteUnit(self:unitName(Member));
                end
            end);
        end,
    });
end

--[[ TANKS ]]

--- Roster tanks in the group who aren't a main tank yet
---
---@return string[]
function RaidGroups:unassignedTanks()
    local Names = {};

    for _, Member in ipairs(self:members()) do
        local name = self:unitName(Member);

        if (Member.role ~= "MAINTANK" and (self:isTank(name) or self:isTank(Member.name))) then
            table.insert(Names, name);
        end
    end

    return Names;
end

--[[ SORTING ]]

--- Work out the moves that put everyone in their group, anyone not on the roster goes wherever there's room
---
---@param Members table[] { name, subgroup, role, desired, }, subgroup is updated along the way
---@param Planned table<number, number> Roster names per group, present or not
---@return table[]|nil Migrations
---@return table|nil The member there's no place for
function RaidGroups:planSort(Members, Planned)
    local Migrations, Count = {}, {};

    for group = 1, GROUPS do
        Count[group] = 0;
    end

    for _, Member in ipairs(Members) do
        Count[Member.subgroup] = Count[Member.subgroup] + 1;

        if (Member.role == "MAINTANK" or Member.role == "MAINASSIST") then
            table.insert(Migrations, { "stripRole", Member.role, Member.name, });
        end
    end

    local function move(Member, group)
        table.insert(Migrations, { "set", Member.name, group, });
        Count[Member.subgroup] = Count[Member.subgroup] - 1;
        Count[group] = Count[group] + 1;
        Member.subgroup = group;
    end

    for _, Member in ipairs(Members) do
        local target = Member.desired;

        if (target and Member.subgroup ~= target) then
            if (Count[target] < GROUP_SIZE) then
                move(Member, target);
            else
                -- Trade with someone who doesn't belong there, ideally one who belongs where we are
                local Other, best = nil, 0;

                for _, Candidate in ipairs(Members) do
                    if (Candidate.subgroup == target and Candidate.desired ~= target) then
                        local score = Candidate.desired == Member.subgroup and 3 or (not Candidate.desired and 2 or 1);

                        if (score > best) then
                            Other, best = Candidate, score;
                        end
                    end
                end

                if (not Other) then
                    return nil, Member;
                end

                table.insert(Migrations, { "swap", Member.name, Other.name, });
                Member.subgroup, Other.subgroup = target, Member.subgroup;
            end
        end
    end

    -- Keep the places of people who aren't here yet free
    local Extras = {};
    for group = 1, GROUPS do
        Extras[group] = 0;
    end

    for _, Member in ipairs(Members) do
        if (not Member.desired) then
            Extras[Member.subgroup] = Extras[Member.subgroup] + 1;
        end
    end

    local function crowded(group)
        return (Planned[group] or 0) + Extras[group] > GROUP_SIZE;
    end

    for _, Member in ipairs(Members) do
        if (not Member.desired and crowded(Member.subgroup)) then
            for group = GROUPS, 1, -1 do
                if ((Planned[group] or 0) + Extras[group] < GROUP_SIZE and Count[group] < GROUP_SIZE) then
                    Extras[Member.subgroup] = Extras[Member.subgroup] - 1;
                    Extras[group] = Extras[group] + 1;
                    move(Member, group);
                    break;
                end
            end
        end
    end

    return Migrations;
end

--- Sort the raid like the active roster
---
---@return nil
function RaidGroups:sort()
    if (not GL.User.isInRaid) then
        return GL:warning(L["You need to be in a raid!"]);
    end

    if (not GL.User.hasAssist) then
        return GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
    end

    if (self.migrationInProgress) then
        return GL:warning(L["Sorting is still in progress, wait a bit!"]);
    end

    local Present = self:members();
    local Lookup = self:memberLookup(Present);
    local Desired, Planned = {}, {};

    for slot, name in pairs(self:roster().Slots) do
        local group = math.ceil(slot / GROUP_SIZE);
        local Member = Lookup[self:key(name)];
        Planned[group] = (Planned[group] or 0) + 1;

        if (Member) then
            Desired[Member] = group;
        end
    end

    local Members = {};
    for _, Member in ipairs(Present) do
        if (UnitAffectingCombat("raid" .. Member.index)) then
            return GL:warning((L["Can't sort groups while %s is in combat!"]):format(GL:formatPlayerName(Member.name, { colorize = true, })));
        end

        table.insert(Members, {
            name = GetRaidRosterInfo(Member.index),
            subgroup = Member.subgroup,
            role = Member.role,
            desired = Desired[Member],
        });
    end

    local Migrations, Stuck = self:planSort(Members, Planned);

    if (not Migrations) then
        return GL:warning((L["Can't find a place for %s, are you trying to put more than 5 people in 1 group?"]):format(Stuck.name));
    end

    if (Migrations[1]) then
        GL:message(L["Sorting groups"]);
        self.migrationInProgress = true;
        self:processMigrations(Migrations, 1);
    else
        GL:success(L["Finished applying raid roster"]);
    end
end

---@param name string As returned by GetRaidRosterInfo
---@return number|nil
function RaidGroups:raidIndex(name)
    for index = 1, _G.MAX_RAID_MEMBERS do
        if (GetRaidRosterInfo(index) == name) then
            return index;
        end
    end
end

-- One move at a time: the game throttles moves in quick succession and raid indexes change after each one
---@param Migrations table[]
---@param step number
---@return nil
function RaidGroups:processMigrations(Migrations, step)
    local action, first, second = unpack(Migrations[step]);

    if (action == "stripRole") then
        ClearPartyAssignment(first, second);
    else
        local index = self:raidIndex(first);
        local otherIndex = action == "swap" and self:raidIndex(second);

        -- Someone left while we were sorting
        if (not index or (action == "swap" and not otherIndex)) then
            self.migrationInProgress = false;
            return GL:warning((L["Something went wrong while moving %s"]):format(GL:formatPlayerName(first, { colorize = true, })));
        end

        if (action == "set") then
            SetRaidSubgroup(index, second);
        else
            SwapRaidSubgroup(index, otherIndex);
        end
    end

    if (step < #Migrations) then
        GL:after(.5, nil, function ()
            self:processMigrations(Migrations, step + 1);
        end);
    else
        GL:after(2, nil, function ()
            self.migrationInProgress = false;
            GL:success(L["Finished applying raid roster"]);
        end);
    end
end
