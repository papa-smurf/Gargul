--[[
    Offline tests for settings profiles, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SettingsProfiles.lua

    Loads the real Utils/Tables.lua, Data/DefaultSettings.lua, Classes/Settings.lua and Classes/Profiles.lua.
    Covers moving old settings into the Default profile, what every profile shares, switching (change events),
    creating, copying, renaming, deleting, resetting, replacing a profile's data, GDKP item prices moving into the
    Default profile and the Auto roll profile each settings profile remembers.
    Not part of the TOC.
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

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ WORLD ]]

_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.strmatch, _G.strsub, _G.strfind, _G.strlower, _G.strlen = string.match, string.sub, string.find, string.lower, string.len;
_G.strupper = string.upper;
_G.strjoin = function (delimiter, ...) return table.concat({ ... }, delimiter); end;
_G.tinsert, _G.tremove = table.insert, table.remove;
_G.UnitName = function () return "Me"; end;
_G.GetRealmName = function () return "Realm"; end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

local Fired = {};
local GL = {
    Data = { Constants = {}, },
    Interface = {},
    User = { fqn = "Me-Realm", },
};
function GL:explode(s, delimiter)
    local Result = {};
    for match in (s .. delimiter):gmatch("(.-)%" .. delimiter) do
        table.insert(Result, match);
    end
    return Result;
end
function GL:toboolean(value) return not GL:empty(value); end
function GL:iEquals(a, b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower(); end
function GL:warning() end
function GL:registerForInit() end
function GL:higherThanZero(value) return (tonumber(value) or 0) > 0; end
function GL:getItemIDFromLink(link) return tonumber(tostring(link or ""):match("item:(%d+)")); end

local uuid = 0;
function GL:uuid()
    uuid = uuid + 1;
    return "profile" .. uuid;
end

GL.Events = {
    fire = function (_, name) Fired[name] = (Fired[name] or 0) + 1; end,
    register = function () end,
};

local function load(path)
    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

load("Utils/Tables.lua");
load("Data/DefaultSettings.lua");
GL.Data.DefaultSettings.testNumber = 11;

GL.DB = {
    Settings = {
        fontSize = 14,
        testNumber = 14,
        UI = {
            theme = "Azeroth",
            RollOff = { timer = 20, },
            Award = { Position = { point = "TOP", }, },
            RaidGroups = { scale = .8, },
        },
        Rolling = { scale = 1.2, closeAfterRoll = true, },
        AutoRoll = {
            enabled = true,
            Profiles = { a = { name = "Default", data = {}, }, b = { name = "Raid", data = {}, }, },
            ActiveProfileByChar = { ["Me-Realm"] = "b", },
        },
        PackMule = { Rules = { { item = "Bolt", target = "Me", }, }, },
        PerCharacter = { ["Me-Realm"] = { chatLocale = "deDE", }, },
        _AutoRollRulesCleared = true,
    },
    SettingsProfiles = {},
    GDKP = { SettingsPerItem = { ["19019"] = { minimum = 100, increment = 10, }, }, Ledger = {}, },
};
function GL.DB:set(key, value) return GL:tableSet(self, key, value); end
function GL.DB:get(key, default) return GL:tableGet(self, key, default); end

load("Classes/Settings.lua");
load("Classes/Profiles.lua");
load("Classes/PackMule.lua");

local Settings = GL.Settings;
local Profiles = GL.Profiles;

Settings:prepareProfiles();
Settings:overrideDefaultsWithUserSettings();

--[[ TESTS ]]

test("Old settings become the Default profile", function ()
    local Store = GL.DB.SettingsProfiles;

    equals(Settings:activeProfileID(), "default", "Default is active");
    equals(Store.Profiles.default.name, "Default", "named Default");
    equals(Settings:get("testNumber"), 14, "a profile setting kept its value");
    equals(Store.Profiles.default.data.UI.RollOff.timer, 20, "UI settings that aren't layout live in the profile");
    equals(Settings:get("PackMule.Rules")[1].item, "Bolt", "PackMule rules live in the profile");
    equals(Store.Profiles.default.data.AutoRoll.enabled, true, "Auto roll on/off lives in the profile");
    equals(GL.DB.Settings.testNumber, nil, "profile settings left the shared table");
    equals(Store.Profiles.default.data.fontSize, nil, "the font size of the old windows is gone");
    equals(Settings:get("GDKP.SettingsPerItem")["19019"].minimum, 100, "GDKP item prices moved into the profile");
    equals(GL.DB.GDKP.SettingsPerItem, nil, "and left the GDKP data");
    check(GL.DB.GDKP.Ledger ~= nil, "other GDKP data stays");
end);

test("Space separated PackMule targets get commas, once", function ()
    local Data = Settings:activeProfile().data;
    local Original = Data.PackMule.Rules;
    local function migrate(target, isForever)
        GL.isForever = isForever;
        GL.DB.Settings._PackMuleCommaTargets = nil;
        Data.PackMule.Rules = { { item = "Bolt", target = target, }, };
        Settings:migratePackMuleTargets();

        return Data.PackMule.Rules[1].target;
    end

    equals(migrate("Ann  Bob !SELF"), "Ann,Bob,!SELF", "a space separated list");
    equals(migrate("Ann Lee,Bob"), "Ann Lee,Bob", "comma separated rules stay");
    equals(migrate("Cline Gloomhaunt", true), "Cline Gloomhaunt", "Forever: a name stays whole");
    equals(migrate("SELF !DE", true), "SELF,!DE", "Forever: placeholders");

    Data.PackMule.Rules[1].target = "Ann Bob";
    Settings:migratePackMuleTargets();
    equals(Data.PackMule.Rules[1].target, "Ann Bob", "only once");

    GL.isForever = nil;
    Data.PackMule.Rules = Original;
end);

test("PackMule rules split into master loot and Auto roll, once", function ()
    local Store = GL.DB.SettingsProfiles.Profiles;
    local AutoRollProfiles = GL.DB.Settings.AutoRoll.Profiles;
    local Data = Store.default.data;
    local Original = Data.PackMule.Rules;

    GL.DB.Settings._PackMuleSplit = nil;
    Data.AutoRoll.activeProfile = "a";
    Data.PackMule.enabledForGroupLoot = true;
    Data.PackMule.needWithoutAssist = false;
    Data.PackMule.Rules = {
        { item = "25", target = "SELF,GREED", },
        { item = "26", target = "NEED", },
        { item = "27", target = "Ann, !Bob", },
        { item = "*ushroom", target = "忽略", },
        { quality = 2, operator = "<=", target = "分解,PASSER", },
        { quality = 3, operator = ">=", target = "CUPIDITÉ", },
        { quality = 4, operator = "=", target = "Bob", },
    };
    Store.raid = { name = "Raid", data = {
        AutoRoll = { activeProfile = "a", },
        PackMule = { Rules = { { item = "25", target = "PASS", }, }, },
    }, };
    Store.alt = { name = "Alt", data = {
        AutoRoll = { activeProfile = "a", },
        PackMule = { Rules = { { item = "25", target = "PASS", }, }, },
    }, };

    Settings:splitPackMuleRules();

    local Rules = Data.PackMule.Rules;
    equals(Rules[1].target, "SELF", "players stay with master loot");
    equals(Rules[2].target, "IGNORE", "a roll-only item rule leaves the item alone when master looting");
    equals(Rules[3].target, "Ann,!Bob", "player lists stay");
    equals(Rules[4].target, "IGNORE", "translated placeholders become fixed words");
    equals(#Rules, 5, "one quality rule left, the others only rolled");
    equals(Rules[5].quality .. Rules[5].operator .. Rules[5].target, "2<=DE", "the lowest row covers what's below it");
    equals(Data.PackMule.RulesBackup[1].target, "SELF,GREED", "the original rules are kept");

    local Roll = AutoRollProfiles.a.data;
    equals(Roll.GroupLoot[25], "greed", "the roll part of a mixed rule goes to group loot");
    equals(Roll.GroupLoot[26], "need", "roll-only item rules");
    equals(Roll.GroupLoot[27], "none", "player-only rules do nothing on group loot");
    equals(Roll.Names[1].name .. Roll.Names[1].action .. Roll.Names[1].appliesTo, "*ushroomnonegroup", "IGNORE on both sides");
    equals(Roll.Qualities.group.uncommon, "pass", "translated roll words");
    equals(Roll.Qualities.group.rare, "greed", "and higher");
    equals(Roll.Qualities.group.epic, "greed", "and higher beats an overlapping rule");
    equals(Data.AutoRoll.groupLoot, true, "the group loot switch moved to Auto roll");
    equals(Data.PackMule.enabledForGroupLoot, nil, "and left PackMule");

    local raidProfile, altProfile = Store.raid.data.AutoRoll.activeProfile, Store.alt.data.AutoRoll.activeProfile;
    check(raidProfile ~= "a", "another settings profile with other rules gets its own Auto roll profile");
    equals(altProfile, raidProfile, "profiles with the same rules share that copy");
    equals(AutoRollProfiles[raidProfile].data.GroupLoot[25], "pass", "with its own rules");
    equals(AutoRollProfiles[raidProfile].data.GroupLoot[26], nil, "and not those of the first");

    Data.PackMule.Rules = { { item = "25", target = "NEED", }, };
    Settings:splitPackMuleRules();
    equals(Data.PackMule.Rules[1].target, "NEED", "only once");

    AutoRollProfiles[raidProfile] = nil;
    Store.raid, Store.alt = nil, nil;
    AutoRollProfiles.a.data = {};
    Data.AutoRoll.activeProfile, Data.AutoRoll.groupLoot = nil, nil;
    Data.PackMule.Rules, Data.PackMule.RulesBackup = Original, nil;
end);

test("PackMule rules move to Automatic loot profiles, once", function ()
    local Store = GL.DB.SettingsProfiles.Profiles;
    local Data = Store.default.data;
    local Original = Data.PackMule.Rules;

    GL.DB.Settings._PackMuleProfiles = nil;
    Data.PackMule.Rules = { { item = "Bolt", target = "SELF", }, };
    Store.raid = { name = "Raid", data = { PackMule = { Rules = { { item = "Cloth", target = "DE", }, }, }, }, };
    Store.alt = { name = "Alt", data = { PackMule = { Rules = { { target = "DE", item = "Cloth", }, }, }, }, };
    Store.empty = { name = "Empty", };

    Settings:movePackMuleRulesToProfiles();

    local MuleProfiles = GL.DB.Settings.PackMule.Profiles;
    local defaultID, raidID = Data.PackMule.activeProfile, Store.raid.data.PackMule.activeProfile;
    local emptyID = Store.empty.data.PackMule.activeProfile;

    equals(MuleProfiles[defaultID].name, "Default", "the Default settings profile gets the Default profile");
    equals(MuleProfiles[defaultID].data.Rules[1].item, "Bolt", "with its rules");
    equals(MuleProfiles[raidID].name, "Alt", "others are named after the first settings profile with those rules");
    equals(MuleProfiles[raidID].data.Rules[1].item, "Cloth", "with their own rules");
    equals(Store.alt.data.PackMule.activeProfile, raidID, "the same rules share a profile");
    equals(#MuleProfiles[emptyID].data.Rules, 0, "no rules is a profile without rules");
    check(emptyID ~= defaultID, "and doesn't pick up the rules of another");
    equals(Data.PackMule.Rules, nil, "the rules left the settings profile");
    equals(Store.raid.data.PackMule.Rules, nil, "in every settings profile");

    Data.PackMule.Rules = { { item = "Bolt", target = "DE", }, };
    Settings:movePackMuleRulesToProfiles();
    equals(Data.PackMule.activeProfile, defaultID, "only once");

    Store.raid, Store.alt, Store.empty = nil, nil, nil;
    GL.DB.Settings.PackMule, GL.DB.Settings._PackMuleProfiles = nil, nil;
    Data.PackMule.Rules, Data.PackMule.activeProfile = Original, nil;
end);

test("Layout, theme, module profiles and per-character settings are shared", function ()
    local SharedSettings, Data = GL.DB.Settings, GL.DB.SettingsProfiles.Profiles.default.data;

    equals(SharedSettings.UI.theme, "Azeroth", "theme");
    equals(SharedSettings.UI.Award.Position.point, "TOP", "positions");
    equals(SharedSettings.UI.RaidGroups.scale, .8, "scales under UI");
    equals(SharedSettings.Rolling.scale, 1.2, "scales elsewhere");
    equals(SharedSettings.AutoRoll.Profiles.a.name, "Default", "Auto roll profiles");
    equals(SharedSettings._AutoRollRulesCleared, true, "internal flags");
    equals(Data.UI.theme, nil, "the profile has no theme");
    equals(Data.Rolling.scale, nil, "the profile has no copy of a shared default");
    equals(Settings:get("Rolling.scale"), 1.2, "shared settings read from the shared table");
    equals(Settings:get("LootTradeTimers.scale"), 1, "shared defaults come from DefaultSettings");
    equals(Settings:get("chatLocale"), "deDE", "per-character overrides still win");
    check(Settings:isShared("GDKP.MultiAuction.setupScale"), "nested scale keys are shared");
    check(Settings:isShared("UI.Roller.minimized"), "minimized windows are shared");
    check(not Settings:isShared("GDKP.Mutators"), "regular settings aren't shared");
end);

test("Minimized windows move out of the active profile", function ()
    local Data = GL.DB.SettingsProfiles.Profiles.default.data;

    GL:tableSet(Data, "LootTradeTimers.minimize", true);
    GL:tableSet(Data, "GDKP.minimizeBidderQueue", true);
    GL:tableSet(GL.DB.Settings, "GDKP.minimizeBidderQueue", false);
    Settings:prepareProfiles();
    Settings:overrideDefaultsWithUserSettings();

    equals(Settings:get("LootTradeTimers.minimize"), true, "still minimized");
    equals(Settings:get("GDKP.minimizeBidderQueue"), false, "what's already shared wins");

    Data = GL.DB.SettingsProfiles.Profiles.default.data;
    equals(Data.LootTradeTimers.minimize, nil, "gone from the profile, so sharing it leaves this out");
    equals(Data.GDKP.minimizeBidderQueue, nil, "both of them");
end);

test("Each settings profile remembers its Auto roll profile", function ()
    equals(Profiles:getActiveProfileID("AutoRoll"), "b", "the old per-character choice is the fallback");

    Profiles:setActiveProfile("AutoRoll", "a");
    equals(GL.DB.SettingsProfiles.Profiles.default.data.AutoRoll.activeProfile, "a", "stored in the settings profile");
    equals(Profiles:getActiveProfileID("AutoRoll"), "a", "and read from it");
end);

test("A new profile starts from the defaults and switches", function ()
    Fired = {};
    local id = Settings:createProfile("Raid night");

    check(id ~= nil, "created");
    equals(Settings:activeProfileID(), id, "switched to it");
    equals(Settings:get("testNumber"), GL.Data.DefaultSettings.testNumber, "defaults");
    equals(Settings:get("UI.theme"), "Azeroth", "the theme stays");
    equals(Settings:get("Rolling.scale"), 1.2, "scales stay");
    check((Fired["GL.SETTING_CHANGED.testNumber"] or 0) > 0, "changed settings fire their event");
    check((Fired["GL.SETTING_CHANGED.PackMule.Rules"] or 0) > 0, "tables around a changed value fire too");
    check(Fired["GL.SETTING_CHANGED.Rolling.scale"] == nil, "shared settings don't fire");
    check((Fired["GL.SETTINGS_PROFILES_CHANGED"] or 0) > 0, "the profile list changed");
    equals(Profiles:getActiveProfileID("AutoRoll"), "b", "no Auto roll choice yet falls back like before");
    equals(Settings:createProfile("raid NIGHT"), nil, "names are unique, ignoring case");
    equals(Settings:createProfile("   "), nil, "names can't be empty");
end);

test("Switching keeps every profile's own values", function ()
    local raidID = Settings:activeProfileID();

    Settings:set("testNumber", 16);
    Settings:set("Rolling.scale", 2);
    Settings:switchProfile("default");
    equals(Settings:get("testNumber"), 14, "Default kept its value");
    equals(Settings:get("Rolling.scale"), 2, "shared changes show in every profile");

    Settings:switchProfile(raidID);
    equals(Settings:get("testNumber"), 16, "the other profile kept its value");
    equals(GL.DB.SettingsProfiles.ActiveByCharacter["Me-Realm"], raidID, "the character remembers it");
end);

test("Copy, rename and delete", function ()
    local raidID = Settings:activeProfileID();
    local copyID = Settings:createProfile("Raid copy", raidID);

    equals(Settings:get("testNumber"), 16, "a copy starts with the same values");
    Settings:set("testNumber", 12);
    Settings:switchProfile(raidID);
    equals(Settings:get("testNumber"), 16, "changing the copy leaves the original alone");

    check(not Settings:renameProfile(copyID, "Raid night"), "renaming to a taken name fails");
    check(Settings:renameProfile(copyID, "Alt raid"), "renaming works");
    equals(GL.DB.SettingsProfiles.Profiles[copyID].name, "Alt raid", "new name");

    check(not Settings:deleteProfile("default"), "Default can't be deleted");
    check(Settings:deleteProfile(raidID), "deleting the active profile works");
    equals(Settings:activeProfileID(), "default", "and goes back to Default");
    equals(Settings:get("testNumber"), 14, "with Default's values");

    local names = {};
    for _, Profile in ipairs(Settings:profiles()) do
        table.insert(names, Profile.name);
    end
    equals(table.concat(names, ","), "Default,Alt raid", "Default first, then by name");
end);

test("Replacing a profile's data, e.g. with shared settings", function ()
    Fired = {};
    Settings:replaceProfileData("default", { testNumber = 18, UI = { theme = "Obsidian", }, });

    equals(Settings:get("testNumber"), 18, "the new data is used right away");
    equals(Settings:get("MasterLooting.doCountdown"), GL.Data.DefaultSettings.MasterLooting.doCountdown, "missing settings are defaults");
    equals(Settings:get("UI.theme"), "Azeroth", "shared settings in the data are ignored");
    check((Fired["GL.SETTING_CHANGED.testNumber"] or 0) > 0, "changed settings fire their event");

    local altID;
    for id, Profile in pairs(GL.DB.SettingsProfiles.Profiles) do
        if (Profile.name == "Alt raid") then
            altID = id;
        end
    end

    Settings:replaceProfileData(altID, { testNumber = 12, Rolling = { scale = 3, }, });
    equals(Settings:get("testNumber"), 18, "another profile's data doesn't change the active settings");
    equals(GL.DB.SettingsProfiles.Profiles[altID].data.testNumber, 12, "it's stored in that profile");
    equals(GL.DB.SettingsProfiles.Profiles[altID].data.Rolling.scale, nil, "without shared settings");

    local Brackets = Settings:withDefaults({ RollTracking = { Brackets = { { "MS", 1, 100, }, }, }, }).RollTracking.Brackets;
    equals(#Brackets, 1, "data tables replace the default lists instead of merging into them");
end);

test("Resets only touch what they should", function ()
    local altID;
    for id, Profile in pairs(GL.DB.SettingsProfiles.Profiles) do
        if (Profile.name == "Alt raid") then
            altID = id;
        end
    end

    Settings:resetToDefault();
    equals(Settings:get("testNumber"), GL.Data.DefaultSettings.testNumber, "the active profile is reset");
    equals(GL.DB.SettingsProfiles.Profiles[altID].data.testNumber, 12, "other profiles stay");
    equals(Settings:get("UI.theme"), "Azeroth", "shared settings stay");
    check(GL.DB.Settings.AutoRoll.Profiles.a ~= nil, "Auto roll profiles stay");

    Settings:resetUI();
    equals(GL.DB.Settings.UI, nil, "resetting the UI clears shared layout");
    equals(GL.DB.SettingsProfiles.Profiles[altID].data.UI, nil, "and the UI settings in every profile");
end);

if (failures > 0) then
    print(("SettingsProfiles: %d failure(s)"):format(failures));
    os.exit(1);
end

print("SettingsProfiles: all tests passed");
