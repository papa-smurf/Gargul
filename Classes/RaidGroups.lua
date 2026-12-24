local L = Gargul_L;

--[[
    Saved raid rosters: invite them, sort the raid into their groups and assign their tanks
]]

local _, GL = ...;

---@class RaidGroups
local RaidGroups = {};
GL.RaidGroups = RaidGroups; ---@type RaidGroups

--[[ CONSTANTS ]]
local GROUPS, GROUP_SIZE = 8, 5;
local TANK_GROUP = 9;
local PARTY_SIZE = 5;
local ROSTERS_KEY, ACTIVE_KEY = "Utility.RaidRosters", "Utility.RaidRosterActive";
local INVITE_LISTENER = "RaidGroupsInviteListener";
local INVITE_TIMER = "RaidGroups.inviteTimeout";
local INVITE_TIMEOUT, CONVERT_TIMEOUT = 60, 10;
local SORT_TIMER = "RaidGroups.sort";
-- The game throttles moves in quick succession
local MOVE_INTERVAL, CHECKS_PER_MOVE = .5, 4;
local MAX_MOVE_FAILURES = 3;
-- Sorting a full raid takes 40 moves at most, more means someone else keeps moving people
local MAX_MOVES = 80;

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

--- The name a new roster gets by default, one that isn't taken yet
---
---@return string
function RaidGroups:defaultName()
    local Rosters = self:rosters();
    local number = #Rosters + 1;
    local Taken = {};

    for _, Roster in ipairs(Rosters) do
        Taken[Roster.name or ""] = true;
    end

    while (Taken[(L["Roster %d"]):format(number)]) do
        number = number + 1;
    end

    return (L["Roster %d"]):format(number);
end

--- Add a roster and switch to it
---
---@param name? string
---@param Parsed? table
---@return table
function RaidGroups:createRoster(name, Parsed)
    local Rosters = self:rosters();
    name = strtrim(name or "");

    local Roster = newRoster(name ~= "" and name or self:defaultName(), Parsed);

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

--- Forever names have a space in them, put the first and last names of a space separated line back together.
--- Group members are matched first, the words in between are paired up.
---
---@param Words string[]
---@param Members table<string, table> See RaidGroups:memberLookup
---@return string[]
local function joinLastNames(Words, Members)
    local Names, Unmatched, Filled = {}, {}, {};

    local function pairUnmatched()
        for index = 1, #Unmatched, 2 do
            table.insert(Names, table.concat(Unmatched, " ", index, math.min(index + 1, #Unmatched)));
        end

        Unmatched = {};
    end

    for _, word in ipairs(Words) do
        if (word ~= "") then
            table.insert(Filled, word);
        end
    end

    local index = 1;
    while (Filled[index]) do
        local word = Filled[index];
        local fullName = Filled[index + 1] and (word .. " " .. Filled[index + 1]);

        -- "-" is an empty spot, "Cline-Gloomhaunt" is already complete
        if (strfind(word, "-", 1, true)) then
            pairUnmatched();
            table.insert(Names, word);
        elseif (fullName and Members[RaidGroups:key(fullName)]) then
            pairUnmatched();
            table.insert(Names, fullName);
            index = index + 1;
        else
            table.insert(Unmatched, word);
        end

        index = index + 1;
    end

    pairUnmatched();

    return Names;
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
    elseif (GL.isForever and GL:strContains(input, ",")) then
        playerDelimiter = ",";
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

        if (GL.isForever and playerDelimiter == " ") then
            Players = joinLastNames(Players, self:memberLookup(self:members()));
        end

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

--- Whether we're allowed to invite and kick
---
---@return boolean
function RaidGroups:canManage()
    return (GL.User.hasAssist or UnitIsGroupLeader("player")) and true or false;
end

--- Group members by name and by name-realm, rosters can use either.
--- A name without a realm is the player on our own realm when there are several.
---
---@param Members table[]
---@return table<string, table>
function RaidGroups:memberLookup(Members)
    local Lookup = {};

    for _, Member in ipairs(Members) do
        local key = self:key(Member.name);

        if (not Lookup[key] or GL:iEquals(Member.realm, GL.User.realm)) then
            Lookup[key] = Member;
        end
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

--- Group members who aren't on the roster, sorted by name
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

    table.sort(Extras, function (a, b)
        return self:key(self:unitName(a)) < self:key(self:unitName(b));
    end);

    return Extras;
end

--- Who can go in a slot: group members without a slot and everyone assigned to another group.
--- Players in the slot's own group are left out, their order doesn't matter
---
---@param slot number
---@return table[] { name, classFile, group, }, group is nil for players who aren't on the roster
function RaidGroups:candidates(slot)
    local Roster = self:roster();
    local Lookup = self:memberLookup(self:members());
    local ownGroup = math.ceil(slot / GROUP_SIZE);
    local Candidates = {};

    for _, Member in ipairs(self:extras()) do
        table.insert(Candidates, { name = self:unitName(Member), classFile = Member.classFile, });
    end

    for assigned = 1, GROUPS * GROUP_SIZE do
        local name = Roster.Slots[assigned];
        local group = math.ceil(assigned / GROUP_SIZE);

        if (name and group ~= ownGroup) then
            local key = self:key(name);
            local Member = Lookup[key];

            table.insert(Candidates, { name = name, classFile = Member and Member.classFile or Roster.Classes[key], group = group, });
        end
    end

    return Candidates;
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
function RaidGroups:stopInviting()
    GL.Events:unregister(INVITE_LISTENER);
    GL:cancelTimer(INVITE_TIMER);
end

--- Invite everyone who's missing, turning the party into a raid when they don't fit
---
---@param Roster? string[] Who should be in the group, defaults to the active roster
---@return nil
function RaidGroups:invite(Roster)
    self:stopInviting();

    Roster = Roster or self:names();
    local Names = self:missing(Roster);

    if (not Names[1]) then
        return;
    end

    -- The game would answer every single invite with an error
    if (self:inGroup() and not self:canManage()) then
        return GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
    end

    local size = self:inGroup() and #self:members() or 1;

    if (GL.User.isInRaid or size + #Names <= PARTY_SIZE) then
        return inviteAll(Names);
    end

    if (self:inGroup() and not UnitIsGroupLeader("player")) then
        return GL:warning(L["Only the group leader can turn your party into a raid"]);
    end

    local Waiting = { Roster = Roster, Invited = {}, Latest = {}, };
    GL.Events:register(INVITE_LISTENER, "GL.GROUP_ROSTER_UPDATE_THROTTLED", function ()
        self:continueInviting(Waiting);
    end);

    if (self:inGroup()) then
        self:waitForRaid();
    else
        -- There's no raid to convert until someone accepts
        self:inviteNextBatch(Waiting);
    end
end

--- Invite as many players as fit in a party, and the next ones if none of them accept
---
---@param Waiting table
---@return nil
function RaidGroups:inviteNextBatch(Waiting)
    local isFirstBatch = next(Waiting.Invited) == nil;
    local Batch, Latest = {}, {};

    for _, name in ipairs(self:missing(Waiting.Roster)) do
        local key = self:key(name);

        if (#Batch < PARTY_SIZE - 1 and not Waiting.Invited[key]) then
            table.insert(Batch, name);
            Waiting.Invited[key], Latest[key] = true, true;
        end
    end

    if (not Batch[1]) then
        self:stopInviting();
        return GL:warning(L["Nobody accepted your invites"]);
    end

    if (not isFirstBatch) then
        GL:message(L["Nobody accepted yet, inviting the next players"]);
    end

    Waiting.Latest = Latest;
    GL:after(INVITE_TIMEOUT, INVITE_TIMER, function ()
        -- Someone accepted just now, the roster update takes it from here
        if (not IsInGroup()) then
            self:inviteNextBatch(Waiting);
        end
    end);

    inviteAll(Batch);
end

--- Turn the party into a raid, the roster update continues the invites
---
---@return nil
function RaidGroups:waitForRaid()
    GL:after(CONVERT_TIMEOUT, INVITE_TIMER, function ()
        self:stopInviting();
        GL:warning(L["Your party couldn't be turned into a raid, try inviting again"]);
    end);

    self:convertToRaid();
end

--- The group changed while we still have players to invite
---
---@param Waiting table
---@return nil
function RaidGroups:continueInviting(Waiting)
    if (not self:inGroup()) then
        return;
    end

    -- We joined someone else's group or gave lead away
    if (not UnitIsGroupLeader("player")) then
        self:stopInviting();

        return GL:warning(GL.User.isInRaid
            and L["You need to be the master looter or have an assist / lead role!"]
            or L["Only the group leader can turn your party into a raid"]);
    end

    if (not GL.User.isInRaid) then
        return self:waitForRaid();
    end

    self:stopInviting();

    -- The latest invites can still be accepted
    local Names = {};
    for _, name in ipairs(self:missing(Waiting.Roster)) do
        if (not Waiting.Latest[self:key(name)]) then
            table.insert(Names, name);
        end
    end

    inviteAll(Names);
end

--[[ REMOVING ]]

--- Remove everyone who isn't on the roster, after asking
---
---@return nil
function RaidGroups:removeExtras()
    if (not self:canManage()) then
        return GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
    end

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
    if (not self:canManage()) then
        return GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
    end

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
    local Members = self:members();
    local Lookup = self:memberLookup(Members);

    for _, Member in ipairs(Members) do
        -- Someone from another realm can have the same name as our tank
        local isTank = self:isTank(Member.fqn)
            or (Lookup[self:key(Member.name)] == Member and self:isTank(Member.name));

        if (isTank and Member.role ~= "MAINTANK") then
            table.insert(Names, self:unitName(Member));
        end
    end

    return Names;
end

--[[ SORTING ]]

--- The next move that brings everyone closer to their group, anyone not on the roster goes wherever there's room
---
---@param Members table[] { name, index, subgroup, role, desired, }
---@param Planned table<number, number> Roster names per group, present or not
---@return table|nil Move { Member, group, Other, }, Other trades places with Member. Nil when everyone is in place
---@return table|nil The member there's no place for
function RaidGroups:nextMove(Members, Planned)
    local Count, Extras = {}, {};

    for group = 1, GROUPS do
        Count[group], Extras[group] = 0, 0;
    end

    for _, Member in ipairs(Members) do
        Count[Member.subgroup] = Count[Member.subgroup] + 1;

        if (not Member.desired) then
            Extras[Member.subgroup] = Extras[Member.subgroup] + 1;
        end
    end

    for _, Member in ipairs(Members) do
        local target = Member.desired;

        if (target and Member.subgroup ~= target) then
            if (Count[target] < GROUP_SIZE) then
                return { Member = Member, group = target, };
            end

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

            return { Member = Member, group = target, Other = Other, };
        end
    end

    -- Keep the places of people who aren't here yet free
    for _, Member in ipairs(Members) do
        if (not Member.desired and (Planned[Member.subgroup] or 0) + Extras[Member.subgroup] > GROUP_SIZE) then
            for group = GROUPS, 1, -1 do
                if ((Planned[group] or 0) + Extras[group] < GROUP_SIZE and Count[group] < GROUP_SIZE) then
                    return { Member = Member, group = group, };
                end
            end
        end
    end
end

--- Sort the raid like the active roster
---
---@return nil
function RaidGroups:sort()
    if (GL.Timers[SORT_TIMER]) then
        return GL:warning(L["Sorting is still in progress, wait a bit!"]);
    end

    -- Keep the roster, a different one can be opened while we're sorting
    self:sortStep({ Roster = self:roster(), moves = 0, failures = 0, RolesCleared = {}, });
end

---@return string|nil Why we can't sort right now
function RaidGroups:sortProblem()
    if (not GL.User.isInRaid or not IsInRaid()) then
        return L["You need to be in a raid!"];
    end

    if (not GL.User.hasAssist) then
        return L["You need to be the master looter or have an assist / lead role!"];
    end

    for _, Member in ipairs(self:members()) do
        if (UnitAffectingCombat("raid" .. Member.index)) then
            return (L["Can't sort groups while %s is in combat!"]):format(GL:formatPlayerName(Member.name, { colorize = true, }));
        end
    end
end

--- The raid as it is now and where the roster wants everyone, see nextMove
---
---@param Roster table
---@return table[] Members
---@return table<number, number> Planned
function RaidGroups:sortState(Roster)
    local Present = self:members();
    local Lookup = self:memberLookup(Present);
    local Desired, Planned = {}, {};

    for slot = 1, GROUPS * GROUP_SIZE do
        local name = Roster.Slots[slot];

        if (name) then
            local group = math.ceil(slot / GROUP_SIZE);
            local Member = Lookup[self:key(name)];
            Planned[group] = (Planned[group] or 0) + 1;

            if (Member) then
                Desired[Member] = Desired[Member] or group;
            end
        end
    end

    local Members = {};
    for _, Member in ipairs(Present) do
        table.insert(Members, {
            name = GetRaidRosterInfo(Member.index),
            index = Member.index,
            subgroup = Member.subgroup,
            role = Member.role,
            desired = Desired[Member],
        });
    end

    return Members, Planned;
end

--- Make one move and plan again once it's done: people join, leave and get moved by others in the meantime
---
---@param Sort table
---@return nil
function RaidGroups:sortStep(Sort)
    local problem = self:sortProblem();

    if (problem) then
        return GL:warning(problem);
    end

    local Move, Stuck = self:nextMove(self:sortState(Sort.Roster));

    if (Stuck) then
        return GL:warning((L["Can't find a place for %s, are you trying to put more than 5 people in 1 group?"]):format(Stuck.name));
    end

    if (not Move) then
        return GL:success(L["Finished applying raid roster"]);
    end

    if (Sort.failures >= MAX_MOVE_FAILURES or Sort.moves >= MAX_MOVES) then
        return GL:warning((L["Something went wrong while moving %s"]):format(GL:formatPlayerName(Move.Member.name, { colorize = true, })));
    end

    -- Only take someone's main tank or assist role when they won't move with it
    if (Sort.failures > 0 and self:clearRoles(Move, Sort)) then
        GL:after(MOVE_INTERVAL, SORT_TIMER, function ()
            self:sortStep(Sort);
        end);

        return;
    end

    if (Sort.moves == 0) then
        GL:message(L["Sorting groups"]);
    end

    Sort.moves = Sort.moves + 1;

    if (Move.Other) then
        SwapRaidSubgroup(Move.Member.index, Move.Other.index);
    else
        SetRaidSubgroup(Move.Member.index, Move.group);
    end

    self:checkMove(Sort, Move, 1);
end

---@param Move table
---@param Sort table
---@return boolean Whether there was a role to clear
function RaidGroups:clearRoles(Move, Sort)
    local cleared = false;

    for _, Member in ipairs({ Move.Member, Move.Other, }) do
        if ((Member.role == "MAINTANK" or Member.role == "MAINASSIST") and not Sort.RolesCleared[Member.name]) then
            Sort.RolesCleared[Member.name] = true;
            ClearPartyAssignment(Member.role, Member.name);
            cleared = true;
        end
    end

    return cleared;
end

--- Continue sorting when the move is done or when it takes too long
---
---@param Sort table
---@param Move table
---@param check number
---@return nil
function RaidGroups:checkMove(Sort, Move, check)
    GL:after(MOVE_INTERVAL, SORT_TIMER, function ()
        local group = self:subgroupOf(Move.Member.name);

        -- No group means they left
        if (not group or group == Move.group) then
            Sort.failures = 0;
        elseif (check < CHECKS_PER_MOVE) then
            return self:checkMove(Sort, Move, check + 1);
        else
            Sort.failures = Sort.failures + 1;
        end

        self:sortStep(Sort);
    end);
end

---@param name string As returned by GetRaidRosterInfo
---@return number|nil
function RaidGroups:subgroupOf(name)
    for index = 1, _G.MAX_RAID_MEMBERS do
        local memberName, _, subgroup = GetRaidRosterInfo(index);

        if (memberName == name) then
            return subgroup;
        end
    end
end
