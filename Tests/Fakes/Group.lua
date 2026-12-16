---@type GL
local _, GL = ...;

GL.Tests = GL.Tests or {};
GL.Tests.Fakes = GL.Tests.Fakes or {};

--- Virtual group: Gargul believes you're in a party or raid with the given players.
--- Only the raw WoW group APIs are faked. User:refresh, User:groupMembers and friends run for real on top of them.
--- Trial accounts can't invite or be invited since patch 12.1.7, this is how they group up for testing.
---@class GroupFake
local Group = {
    active = false,
    isRaid = false,
    leaderFqn = nil,

    ---@type table[] { fqn, name, realm, classFile, rank, subgroup, online }, includes you
    Roster = {},
};

GL.Tests.Fakes.Group = Group; ---@type GroupFake

local Env = GL.Tests.Fakes.Env;

local OVERRIDES = {
    "IsInGroup", "IsInRaid", "GetNumGroupMembers", "GetNumSubgroupMembers", "GetRaidRosterInfo",
    "UnitInParty", "UnitInRaid", "UnitIsConnected", "UnitIsGroupLeader", "UnitIsGroupAssistant",
    "UnitName", "UnitExists", "UnitGUID", "GetPlayerInfoByGUID", "IsMasterLooter", "GetLootMethod",
};

--- Namespaces that call the raw group APIs themselves, Env only swaps a handful by default
local NAMESPACES = {
    "Player", "RollOff", "SoftRes", "TMB", "PlusOnes", "BoostedRolls", "RaidGroups", "TradeTime",
    "LootCouncil", "BagInspector", "Version", "MasterLooterUI", "LootPriority", "TradeWindow",
    "GDKP.Auction", "GDKP.Session", "GDKP.Pot", "GDKP.MultiAuction.Auctioneer", "GDKP.MultiAuction.Client",
};

local UNIT_TOKEN_PREFIXES = {
    "target", "focus", "mouseover", "pet", "vehicle", "npc", "nameplate", "boss", "arena", "soft", "none", "questnpc",
};

---@param fqn string
---@return boolean
local function isSelf(fqn)
    return GL:playerNamesMatch(fqn, GL.User.fqn);
end

--- How GetRaidRosterInfo names a player: no realm for your own realm
---
---@param Member table
---@return string
local function rosterName(Member)
    if (GL:iEquals(Member.realm, GL.User.realm)) then
        return Member.name;
    end

    return ("%s-%s"):format(Member.name, Member.realm);
end

--- Comm, Player:fromName and friends identify players by GUID. Without a real group the client can't
--- resolve someone else's GUID, so every member brings their own (see VirtualGroup's roster sync)
---
---@param playerName string
---@param classFile? string
---@param rank? number
---@param Details? table { guid, raceFile, gender }
---@return table
function Group:newMember(playerName, classFile, rank, Details)
    local fqn = GL:addRealm(playerName, nil, false);
    local name, realm = GL:stripRealm(fqn);
    Details = Details or {};

    return {
        fqn = fqn,
        name = name,
        realm = realm or GL.User.realm,
        classFile = strupper(classFile or "PRIEST"),
        rank = rank or 0,
        online = true,
        guid = Details.guid ~= "" and Details.guid or nil,
        raceFile = Details.raceFile ~= "" and Details.raceFile or nil,
        gender = tonumber(Details.gender) or 2,
    };
end

---@return table
function Group:selfMember()
    local _, raceFile = UnitRace("player");

    return self:newMember(GL.User.fqn, GL.User.classFile, 0, {
        guid = UnitGUID("player"),
        raceFile = raceFile,
        gender = UnitSex("player"),
    });
end

---@param guid any
---@return table|nil
function Group:memberByGUID(guid)
    if (type(guid) ~= "string" or guid == "") then
        return nil;
    end

    for _, Member in ipairs(self.Roster) do
        if (Member.guid == guid) then
            return Member;
        end
    end

    return nil;
end

---@return table[]
function Group:members()
    return self.Roster;
end

---@param playerName any
---@return table|nil, number|nil
function Group:memberByName(playerName)
    if (type(playerName) ~= "string" or playerName == "") then
        return nil;
    end

    -- Looking the realm up in the group would ask UnitInParty, which is us
    local fqn = GL:addRealm(playerName, nil, false);
    for index, Member in ipairs(self.Roster) do
        if (GL:playerNamesMatch(fqn, Member.fqn) or GL:playerNamesMatch(playerName, Member.name)) then
            return Member, index;
        end
    end

    return nil;
end

--- Resolve "player", "raidN", "partyN" or a player name
---
---@param unit any
---@return table|nil, number|nil
function Group:memberByUnit(unit)
    if (type(unit) ~= "string") then
        return nil;
    end

    if (unit == "player") then
        return self:memberByName(GL.User.fqn);
    end

    local raidIndex = tonumber(strmatch(unit, "^raid(%d+)$"));
    if (raidIndex) then
        if (not self.isRaid) then
            return nil;
        end

        return self.Roster[raidIndex], raidIndex;
    end

    local partyIndex = tonumber(strmatch(unit, "^party(%d+)$"));
    if (partyIndex) then
        if (self.isRaid) then
            return nil;
        end

        local seen = 0;
        for index, Member in ipairs(self.Roster) do
            if (not isSelf(Member.fqn)) then
                seen = seen + 1;
                if (seen == partyIndex) then
                    return Member, index;
                end
            end
        end

        return nil;
    end

    -- Other unit tokens (target, mouseover, nameplateN, ...) are real units
    for _, prefix in ipairs(UNIT_TOKEN_PREFIXES) do
        if (strsub(unit, 1, strlen(prefix)) == prefix) then
            return nil;
        end
    end

    return self:memberByName(unit);
end

---@return nil
function Group:installOverrides()
    Env:set("IsInGroup", function ()
        return true;
    end);

    Env:set("IsInRaid", function ()
        return self.isRaid;
    end);

    Env:set("GetNumGroupMembers", function ()
        return #self.Roster;
    end);

    Env:set("GetNumSubgroupMembers", function ()
        return self.isRaid and 0 or #self.Roster - 1;
    end);

    Env:set("GetRaidRosterInfo", function (index)
        local Member = self.Roster[index];
        if (not Member) then
            return nil;
        end

        local localizedClass = (_G.LOCALIZED_CLASS_NAMES_MALE and _G.LOCALIZED_CLASS_NAMES_MALE[Member.classFile]) or Member.classFile;

        return rosterName(Member), Member.rank, Member.subgroup, GL.User.level, localizedClass, Member.classFile,
            GL.User.zone, Member.online, false, nil, false, "NONE";
    end);

    Env:set("UnitInParty", function (unit)
        if (self:memberByUnit(unit)) then
            return true;
        end

        return UnitInParty(unit);
    end);

    Env:set("UnitInRaid", function (unit)
        local Member, index = self:memberByUnit(unit);
        if (Member) then
            return self.isRaid and index or nil;
        end

        return UnitInRaid(unit);
    end);

    Env:set("UnitIsConnected", function (unit)
        local Member = self:memberByUnit(unit);
        if (Member) then
            return Member.online;
        end

        return UnitIsConnected(unit);
    end);

    Env:set("UnitIsGroupLeader", function (unit)
        local Member = self:memberByUnit(unit);
        if (Member) then
            return Member.rank == 2;
        end

        return UnitIsGroupLeader(unit);
    end);

    Env:set("UnitIsGroupAssistant", function (unit)
        local Member = self:memberByUnit(unit);
        if (Member) then
            return Member.rank == 1;
        end

        return UnitIsGroupAssistant(unit);
    end);

    Env:set("UnitName", function (unit)
        if (type(unit) == "string" and unit ~= "player") then
            local isGroupUnit = strmatch(unit, "^raid%d+$") or strmatch(unit, "^party%d+$");
            local Member = isGroupUnit and self:memberByUnit(unit);
            if (Member) then
                local realm = not GL:iEquals(Member.realm, GL.User.realm) and Member.realm or nil;
                local firstName, lastName = strmatch(Member.name, "^(%S+)%s+(.+)$");
                if (firstName) then
                    return firstName, lastName;
                end

                return Member.name, realm;
            end
        end

        return UnitName(unit);
    end);

    Env:set("UnitExists", function (unit)
        if (type(unit) == "string" and (strmatch(unit, "^raid%d+$") or strmatch(unit, "^party%d+$"))) then
            return self:memberByUnit(unit) ~= nil;
        end

        return UnitExists(unit);
    end);

    Env:set("UnitGUID", function (unit)
        if (unit ~= "player") then
            local Member = self:memberByUnit(unit);
            if (Member and Member.guid) then
                return Member.guid;
            end
        end

        return UnitGUID(unit);
    end);

    Env:set("GetPlayerInfoByGUID", function (guid)
        local Member = self:memberByGUID(guid);
        if (Member and Member.guid ~= UnitGUID("player")) then
            local localizedClass = (_G.LOCALIZED_CLASS_NAMES_MALE and _G.LOCALIZED_CLASS_NAMES_MALE[Member.classFile]) or Member.classFile;
            local realm = GL:iEquals(Member.realm, GL.User.realm) and "" or Member.realm;

            return localizedClass, Member.classFile, Member.raceFile or "Human", Member.raceFile or "Human",
                Member.gender, Member.name, realm;
        end

        return GetPlayerInfoByGUID(guid);
    end);

    Env:set("IsMasterLooter", function ()
        return false;
    end);

    Env:set("GetLootMethod", function ()
        return "group";
    end);
end

---@return nil
function Group:applyRoster()
    self.isRaid = self.isRaid or #self.Roster > (_G.MEMBERS_PER_RAID_GROUP or 5);

    for index, Member in ipairs(self.Roster) do
        Member.subgroup = self.isRaid and math.ceil(index / 5) or 1;
        Member.rank = GL:playerNamesMatch(Member.fqn, self.leaderFqn) and 2 or (Member.rank == 1 and 1 or 0);
        GL.Player:cacheClass(Member.fqn, Member.classFile);
    end

    GL.User.groupSetupChangedAt = GetServerTime();
    GL.User.groupMemberNamesCachedAt = -1;
    GL.User:refresh();

    GL.Events:fire("GROUP_ROSTER_UPDATE");
    GL.Events:fire("GL.GROUP_ROSTER_UPDATE_THROTTLED");
end

--- Become part of a virtual group. Re-run to change the roster, the leader or party/raid
---
---@param Members table[] From Group:newMember, you're added when missing
---@param leaderFqn string
---@param isRaid? boolean
---@return boolean
function Group:set(Members, leaderFqn, isRaid)
    local Loot = GL.Tests.Fakes.Loot;
    if (Loot and Loot.installed) then
        GL:error("A PackMule E2E is running, stop it before joining a virtual group");
        return false;
    end

    self.Roster = {};
    local hasSelf = false;
    for _, Member in ipairs(Members) do
        if (not self:memberByName(Member.fqn)) then
            tinsert(self.Roster, Member);
            hasSelf = hasSelf or isSelf(Member.fqn);
        end
    end

    if (not hasSelf) then
        tinsert(self.Roster, 1, self:selfMember());
    end

    self.leaderFqn = leaderFqn;
    self.isRaid = isRaid == true;

    if (not self.active) then
        self.active = true;
        Env:activate();

        for _, path in ipairs(NAMESPACES) do
            Env:swapNamespace(GL:tableGet(GL, path));
        end

        self:installOverrides();
    end

    self:applyRoster();
    return true;
end

---@return boolean
function Group:isLeader()
    return self.active and GL:playerNamesMatch(self.leaderFqn, GL.User.fqn);
end

--- Leave the virtual group, Gargul sees the real (solo) state again
---@return nil
function Group:clear()
    if (not self.active) then
        return;
    end

    for _, name in ipairs(OVERRIDES) do
        Env:clear(name);
    end

    local Loot = GL.Tests.Fakes.Loot;
    if (not Loot or not Loot.installed) then
        Env:deactivate();
    end

    self.active = false;
    self.Roster = {};
    self.leaderFqn = nil;
    self.isRaid = false;

    GL.User.groupSetupChangedAt = GetServerTime();
    GL.User.groupMemberNamesCachedAt = -1;
    GL.User:refresh();

    GL.Events:fire("GROUP_ROSTER_UPDATE");
    GL.Events:fire("GL.GROUP_ROSTER_UPDATE_THROTTLED");
end

return Group;
