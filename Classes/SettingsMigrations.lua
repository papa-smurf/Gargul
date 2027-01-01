local L = Gargul_L;

--[[
    One-time changes to stored settings, each remembers in DB.Settings that it's done.
    Settings:_init runs them after the settings profiles are ready and before the settings are active:
    use DB.Settings (what every settings profile shares) and DB.SettingsProfiles, not Settings:get/set.
]]
---@type GL
local _, GL = ...;

---@type DB
local DB = GL.DB;

---@type Settings
local Settings = GL.Settings;

---@class SettingsMigrations
local SettingsMigrations = {};
GL.SettingsMigrations = SettingsMigrations;

--- PackMule settings that Auto roll took over
local MOVED_TO_AUTO_ROLL = {
    enabledForGroupLoot = "groupLoot",
    needWithoutAssist = "needWithoutAssist",
    autoDisableForGroupLoot = "autoDisableGroupLoot",
};

---@return nil
function SettingsMigrations:run()
    self:migratePackMuleTargets();
    self:splitPackMuleRules();
    self:movePackMuleRulesToProfiles();
    self:forgetRemovedThemes();
    self:extendForeverTradeTimes();
end

--- PackMule targets used to be space separated too, rewrite those rules once with commas
---@return nil
function SettingsMigrations:migratePackMuleTargets()
    if (DB.Settings._PackMuleCommaTargets) then
        return;
    end

    local Placeholders = {};
    for _, placeholder in ipairs({ "SELF", "DE", "RR", "RANDOM", "PASS", "GREED", "NEED", "IGNORE", }) do
        Placeholders[L[placeholder]] = true;
    end

    --- On Forever a space can be part of a name, only lists of placeholders were split there
    local function isList(target)
        if (not GL.isForever) then
            return true;
        end

        for word in target:gmatch("%S+") do
            if (not Placeholders[word:gsub("!", "")]) then
                return false;
            end
        end

        return true;
    end

    for _, Profile in pairs(DB.SettingsProfiles.Profiles) do
        for _, Rule in pairs(GL:tableGet(Profile.data or {}, "PackMule.Rules") or {}) do
            local target = strtrim(tostring(Rule.target or ""));

            if (target ~= "" and not strfind(target, ",", 1, true) and isList(target)) then
                Rule.target = target:gsub("%s+", ",");
            end
        end
    end

    DB.Settings._PackMuleCommaTargets = true;
end

---@return string[]
local function profileIDsDefaultFirst()
    local profileIDs = {};
    for id in pairs(DB.SettingsProfiles.Profiles) do
        table.insert(profileIDs, id);
    end

    table.sort(profileIDs, function (a, b)
        if ((a == Settings.DEFAULT_PROFILE) ~= (b == Settings.DEFAULT_PROFILE)) then
            return a == Settings.DEFAULT_PROFILE;
        end

        return tostring(a) < tostring(b);
    end);

    return profileIDs;
end

--[[ GROUP LOOT RULES TO AUTO ROLL ]]

--- The Auto roll profile of characters that never picked one, like Profiles:getActiveProfileID
---
---@param RollProfiles table
---@return string
local function fallbackRollProfile(RollProfiles)
    for id, Profile in pairs(RollProfiles) do
        if (GL:iEquals(Profile.name, L["Default"])) then
            return id;
        end
    end

    local id = next(RollProfiles);
    if (not id) then
        id = GL:uuid();
        RollProfiles[id] = { name = L["Default"], data = {}, };
    end

    return id;
end

--- The same group loot rules always give the same text, no rules give an empty one
---
---@param Group table As returned by PackMule:splitRules
---@return string
local function groupFingerprint(Group)
    local Lines = {};

    for itemID, action in pairs(Group.Items) do
        table.insert(Lines, ("i%s=%s"):format(itemID, action));
    end
    for _, Rule in ipairs(Group.Names) do
        table.insert(Lines, ("n%s=%s"):format(strlower(Rule.name), Rule.action));
    end
    for quality, action in pairs(Group.Qualities) do
        table.insert(Lines, ("q%s=%s"):format(quality, action));
    end

    table.sort(Lines);
    return table.concat(Lines, ";");
end

--- Add group loot rules to an Auto roll profile, rules that are already there win
---
---@param RollData table
---@param Group table
---@return nil
local function addGroupRules(RollData, Group)
    RollData.GroupLoot = RollData.GroupLoot or {};
    RollData.Names = RollData.Names or {};
    RollData.Qualities = RollData.Qualities or {};
    RollData.Qualities.group = RollData.Qualities.group or {};

    for itemID, action in pairs(Group.Items) do
        if (RollData.GroupLoot[itemID] == nil and RollData.GroupLoot[tostring(itemID)] == nil) then
            RollData.GroupLoot[itemID] = action;
        end
    end

    for _, Rule in ipairs(Group.Names) do
        local exists = false;
        for _, Existing in ipairs(RollData.Names) do
            exists = exists or GL:iEquals(Existing.name, Rule.name);
        end

        if (not exists) then
            table.insert(RollData.Names, { name = Rule.name, action = Rule.action, appliesTo = "group", });
        end
    end

    for quality, action in pairs(Group.Qualities) do
        RollData.Qualities.group[quality] = RollData.Qualities.group[quality] or action;
    end
end

--- Merges group loot rules into Auto roll profiles. One that already got other rules is copied as it was before
---
---@param RollProfiles table
---@return function (id, Group, suffix) Returns the ID of the profile that has the rules
local function groupRuleMerger(RollProfiles)
    local Merged, Originals, Copies = {}, {}, {};

    return function (id, Group, suffix)
        local fingerprint = groupFingerprint(Group);

        if (Merged[id] and Merged[id] ~= fingerprint) then
            local key = id .. "|" .. fingerprint;

            if (not Copies[key]) then
                Copies[key] = GL:uuid();
                RollProfiles[Copies[key]] = {
                    name = ("%s (%s)"):format(RollProfiles[id].name or L["Default"], suffix),
                    data = GL:cloneTable(Originals[id]),
                };
            end

            id = Copies[key];
        end

        if (not Merged[id]) then
            RollProfiles[id].data = RollProfiles[id].data or {};
            Originals[id] = GL:cloneTable(RollProfiles[id].data);
            addGroupRules(RollProfiles[id].data, Group);
            Merged[id] = fingerprint;
        end

        return id;
    end;
end

--- The Auto roll profile of every character we know uses a settings profile, false when they never picked one
---
---@param settingsProfileID string
---@param AutoRoll table
---@return table [character] = id|false
---@return boolean Whether any of them picked one
local function rollProfilesByCharacter(settingsProfileID, AutoRoll)
    local Store = DB.SettingsProfiles;
    local Picked, Result, anyPicked = AutoRoll.ActiveProfileByChar or {}, {}, false;

    local function add(character)
        local used = Store.ActiveByCharacter[character];
        used = used and Store.Profiles[used] and used or Settings.DEFAULT_PROFILE;

        if (used == settingsProfileID) then
            local id = Picked[character];
            Result[character] = id and AutoRoll.Profiles[id] and id or false;
            anyPicked = anyPicked or Result[character] ~= false;
        end
    end

    for character in pairs(Picked) do
        add(character);
    end
    for character in pairs(Store.ActiveByCharacter) do
        add(character);
    end

    return Result, anyPicked;
end

--- Give a settings profile's group loot rules to the Auto roll profiles its characters use
---
---@param settingsProfileID string
---@param Data table The settings profile's settings
---@param Group table
---@param merge function See groupRuleMerger
---@return nil
local function moveGroupRules(settingsProfileID, Data, Group, merge)
    local AutoRoll = DB.Settings.AutoRoll;
    local suffix = DB.SettingsProfiles.Profiles[settingsProfileID].name or settingsProfileID;
    local activeID = GL:tableGet(Data, "AutoRoll.activeProfile");
    local ByCharacter, anyPicked = rollProfilesByCharacter(settingsProfileID, AutoRoll);

    activeID = activeID and AutoRoll.Profiles[activeID] and activeID;
    if (activeID or not anyPicked) then
        GL:tableSet(Data, "AutoRoll.activeProfile", merge(activeID or fallbackRollProfile(AutoRoll.Profiles), Group, suffix));
        return;
    end

    -- Its characters have their own Auto roll profile, an active one here would replace all of those
    for character, pickedID in pairs(ByCharacter) do
        local id = pickedID or fallbackRollProfile(AutoRoll.Profiles);
        local mergedID = merge(id, Group, suffix);

        if (mergedID ~= id) then
            AutoRoll.ActiveProfileByChar[character] = mergedID;
        end
    end

    -- Characters we don't know about yet use Default
    if (settingsProfileID == Settings.DEFAULT_PROFILE) then
        merge(fallbackRollProfile(AutoRoll.Profiles), Group, suffix);
    end
end

--- Group loot moved from PackMule to Auto roll. Once per settings profile: PackMule keeps the master loot part of
--- its rules (the originals stay in PackMule.RulesBackup), the group loot part goes to the Auto roll profiles that
--- settings profile uses. Profiles sharing an Auto roll profile but with other group loot rules get their own copy
---@return nil
function SettingsMigrations:splitPackMuleRules()
    if (DB.Settings._PackMuleSplit) then
        return;
    end

    DB.Settings.AutoRoll = DB.Settings.AutoRoll or {};
    DB.Settings.AutoRoll.Profiles = DB.Settings.AutoRoll.Profiles or {};

    local merge = groupRuleMerger(DB.Settings.AutoRoll.Profiles);

    -- Default first, so it keeps the Auto roll profile it shares with others
    for _, settingsProfileID in ipairs(profileIDsDefaultFirst()) do
        local Data = DB.SettingsProfiles.Profiles[settingsProfileID].data or {};
        local PackMule = type(Data.PackMule) == "table" and Data.PackMule or {};

        for old, new in pairs(MOVED_TO_AUTO_ROLL) do
            if (PackMule[old] ~= nil) then
                GL:tableSet(Data, "AutoRoll." .. new, PackMule[old]);
                PackMule[old] = nil;
            end
        end

        if (type(PackMule.Rules) == "table" and next(PackMule.Rules)) then
            local MasterRules, Group = GL.PackMule:splitRules(PackMule.Rules);
            PackMule.RulesBackup = GL:cloneTable(PackMule.Rules);
            PackMule.Rules = MasterRules;

            if (groupFingerprint(Group) ~= "") then
                moveGroupRules(settingsProfileID, Data, Group, merge);
            end
        end
    end

    DB.Settings._PackMuleSplit = true;
end

--[[ PACKMULE PROFILES ]]

--- The same rules in the same order always give the same text
---
---@param Rules table
---@return string
local function rulesFingerprint(Rules)
    local Lines = {};

    for _, Rule in ipairs(Rules) do
        local Parts = {};

        for key, value in pairs(type(Rule) == "table" and Rule or {}) do
            table.insert(Parts, ("%s=%s"):format(tostring(key), tostring(value)));
        end

        table.sort(Parts);
        table.insert(Lines, table.concat(Parts, ","));
    end

    return table.concat(Lines, ";");
end

--- PackMule rules moved from every settings profile to PackMule profiles that they all share. Once: every
--- settings profile gets one with its rules, settings profiles with the same rules share one
---@return nil
function SettingsMigrations:movePackMuleRulesToProfiles()
    if (DB.Settings._PackMuleProfiles) then
        return;
    end

    DB.Settings.PackMule = DB.Settings.PackMule or {};
    DB.Settings.PackMule.Profiles = DB.Settings.PackMule.Profiles or {};

    local MuleProfiles = DB.Settings.PackMule.Profiles;
    local ByFingerprint = {};

    -- Default first, so its rules get the Default profile
    for _, settingsProfileID in ipairs(profileIDsDefaultFirst()) do
        local Profile = DB.SettingsProfiles.Profiles[settingsProfileID];
        Profile.data = type(Profile.data) == "table" and Profile.data or {};

        local Rules = GL:tableGet(Profile.data, "PackMule.Rules");
        Rules = type(Rules) == "table" and Rules or {};

        local key = rulesFingerprint(Rules);
        if (not ByFingerprint[key]) then
            ByFingerprint[key] = GL:uuid();
            MuleProfiles[ByFingerprint[key]] = {
                name = settingsProfileID == Settings.DEFAULT_PROFILE and L["Default"] or Profile.name or settingsProfileID,
                data = { Rules = Rules, },
            };
        end

        GL:tableSet(Profile.data, "PackMule.activeProfile", ByFingerprint[key]);
        Profile.data.PackMule.Rules = nil;
    end

    DB.Settings._PackMuleProfiles = true;
end

--[[ THEMES ]]

--- Azeroth is gone and Retail became Blizzard, the default. Without a saved theme players get that one. The
--- login tips start over, the first one tells where to pick another theme
---@return nil
function SettingsMigrations:forgetRemovedThemes()
    if (DB.Settings._RemovedThemesForgotten) then
        return;
    end

    local theme = GL:tableGet(DB.Settings, "UI.theme");
    if (theme == "Azeroth" or theme == "Retail") then
        GL:tableSet(DB.Settings, "UI.theme", nil);
    end

    GL:tableSet(DB, "Utility.lastWelcomeTip", nil);

    DB.Settings._RemovedThemesForgotten = true;
end

--[[ TRADE TIMERS ]]

--- Forever items can be traded for 4 hours. The old maximum of 2 would hide them for the first half, and raid BoEs
--- would disappear before the rest
---@return nil
function SettingsMigrations:extendForeverTradeTimes()
    if (not GL.isForever or DB.Settings._ForeverTradeTimersExtended) then
        return;
    end

    local OldDefaults = {
        ["LootTradeTimers.maximumTradeTimeLeft"] = 120,
        ["LootTradeTimers.Broadcast.maximumTradeTimeLeft"] = 120,
        ["LootTradeTimers.raidBoEDuration"] = 180,
    };

    for _, Profile in pairs(DB.SettingsProfiles.Profiles) do
        for key, oldDefault in pairs(OldDefaults) do
            if (GL:tableGet(Profile.data or {}, key) == oldDefault) then
                GL:tableSet(Profile.data, key, GL.Data.Constants.tradeTimeInMinutes);
            end
        end
    end

    DB.Settings._ForeverTradeTimersExtended = true;
end
