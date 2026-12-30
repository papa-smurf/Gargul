--[[
    Offline tests for sharing settings, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SettingsShare.lua

    Loads the real Utils/Tables.lua, Data/DefaultSettings.lua, Classes/Settings.lua and Classes/SettingsShare.lua.
    The settings window is a stub with one page. Covers what a page and a whole profile send (personal settings
    stay out), the changes a receiver is shown (lists grouped as "(N entries)", other settings counted per module)
    and applying them to the active profile. Also what happens with values of the wrong type, several shares from one
    player and shares during combat.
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
_G.strjoin = function (delimiter, ...) return table.concat({ ... }, delimiter); end;
_G.tinsert, _G.tremove = table.insert, table.remove;
_G.floor = math.floor;
_G.UnitName = function () return "Me"; end;
_G.GetRealmName = function () return "Realm"; end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

local GL = {
    Data = { Constants = { tradeTimeInMinutes = 120, }, },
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
function GL:success() end
function GL:notice() end
function GL:uuid() return "shared"; end
function GL:formatPlayerName(name) return name; end
function GL:playerNamesMatch(a, b) return a:lower() == b:lower(); end
function GL:afterCombatDo(func) func(); end
function GL:stripRealm(name) return (name:gsub("%-.*$", "")); end

GL.Events = {
    fire = function () end,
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
        testNumber = 14,
        chatLocale = "deDE",
        ShortcutKeys = { award = "ALT_CLICK", },
        AutoRoll = { activeProfile = "mine", },
        Rolling = { scale = 1.5, },
        PackMule = { Rules = { { item = "Bolt", }, }, },
    },
    SettingsProfiles = {},
};
function GL.DB:set(key, value) return GL:tableSet(self, key, value); end
function GL.DB:get(key, default) return GL:tableGet(self, key, default); end

load("Classes/Settings.lua");

local Settings = GL.Settings;
Settings:prepareProfiles();
Settings:overrideDefaultsWithUserSettings();

local Page = {
    id = "test",
    title = "Test page",
    Groups = {
        {
            Settings = {
                { id = "testNumber", type = "number", label = "Test number", },
                { id = "MasterLooting.doCountdown", type = "checkbox", label = "Countdown", },
                { id = "UI.theme", type = "select", label = "Theme", },
                { id = "test.button", type = "button", label = "Button", },
                { id = "gdkp.itemPrices", type = "custom", stores = "GDKP.SettingsPerItem", label = "Prices per item", },
                { id = "ShortcutKeys.award", type = "select", label = "Award hotkey", },
                { id = "PlusOnes.automaticallyAcceptDataFrom", type = "text", label = "Accept data from", },
            },
        },
    },
};

local function sameValue(left, right)
    if (type(left) ~= "table" or type(right) ~= "table") then
        return left == right;
    end

    for key, value in pairs(left) do
        if (not sameValue(value, right[key])) then return false; end
    end

    for key in pairs(right) do
        if (left[key] == nil) then return false; end
    end

    return true;
end

GL.Interface.SettingsWindow = {
    Sections = { { title = "Section", Pages = { Page, }, }, },
    findPage = function (_, id) return id == Page.id and Page or nil; end,
    pageSettings = function (_, ForPage) return ForPage.Groups[1].Settings; end,
    changeProfiles = function (_, change) return change(); end,
    Rows = {
        hasValue = function (_, Setting) return Setting.type ~= "button" and Setting.type ~= "custom"; end,
        sameValue = function (_, left, right) return sameValue(left, right); end,
        describeValue = function (_, Setting, value)
            if (Setting.type == "checkbox") then return value and "On" or "Off"; end
            return tostring(value);
        end,
    },
};

load("Classes/SettingsShare.lua");
local Share = GL.SettingsShare;

local function keys(List)
    local Result = {};
    for _, key in ipairs(List) do Result[key] = true; end
    return Result;
end

--[[ TESTS ]]

test("A page shares its own settings", function ()
    local Keys = keys(Share:pageKeys(Page));

    check(Keys.testNumber, "regular settings");
    check(Keys["GDKP.SettingsPerItem"], "custom rows with the key they store in");
    check(Keys["ShortcutKeys.award"], "personal settings when they're on the page");
    check(not Keys["UI.theme"], "not settings that are the same in every profile");
    check(not Keys["test.button"], "not buttons");

    local Data = Share:collect("test");
    equals(Data.testNumber, 14, "sends the value");
    equals(Data.MasterLooting.doCountdown, GL.Data.DefaultSettings.MasterLooting.doCountdown, "sends defaults too");
end);

test("A profile shares everything but personal settings", function ()
    local Data = Share:collect();

    equals(Data.testNumber, 14, "profile settings");
    equals(Data.PackMule.Rules[1].item, "Bolt", "settings that aren't on a page");
    equals(Data.ShortcutKeys, nil, "no hotkeys");
    equals(Data.chatLocale, nil, "no chat language");
    equals(Data.MinimapButton, nil, "no minimap button");
    equals(Data.debugModeEnabled, nil, "no troubleshooting options");
    equals(Data.AutoRoll and Data.AutoRoll.activeProfile, nil, "not which Auto roll profile is used");
    equals(Data.SettingsShare and Data.SettingsShare.blockIncoming, nil, "not whether shares are blocked");
    equals(Data.Rolling.scale, nil, "no scales");
    check(Settings:get("ShortcutKeys.award") == "ALT_CLICK", "collecting doesn't change our own settings");
end);

test("The receiver sees what changes, lists as one line", function ()
    local Prices = {};
    for i = 1, 50 do Prices[tostring(i)] = { minimum = i, }; end

    local Groups, count = Share:changes({
        testNumber = 20,
        MasterLooting = { doCountdown = GL.Data.DefaultSettings.MasterLooting.doCountdown, },
        GDKP = { SettingsPerItem = Prices, },
        ShortcutKeys = { award = "SHIFT_CLICK", },
    }, "test");

    equals(count, 3, "only what differs");
    equals(Groups[1].title, "Section - Test page", "grouped by page");
    equals(Groups[1].Lines[1], "Test number: 14 -> 20", "old and new value");
    equals(Groups[1].Lines[2], "Prices per item (50 entries)", "lists show how many entries");
    equals(Groups[1].Lines[3], "Award hotkey: ALT_CLICK -> SHIFT_CLICK", "a shared page includes personal settings");

    local _, none = Share:changes(Share:collect("test"), "test");
    equals(none, 0, "our own settings change nothing");
end);

test("A shared profile leaves personal settings out of the changes", function ()
    local Data = Share:collect();
    Data.testNumber = 20;
    Data.PackMule.Rules = { { item = "Bolt", }, { item = "Cloth", }, };

    local Groups, count = Share:changes(Data, "all");

    equals(count, 2, "test number and the PackMule rules");
    equals(Groups[1].Lines[1], "Test number: 14 -> 20", "page settings by page");
    equals(Groups[#Groups].title, "Other settings", "the rest is counted per module");
    equals(Groups[#Groups].Lines[1], "PackMule (1 change)", "a module and how many of its values change");
end);

test("Applying a shared profile keeps personal settings", function ()
    local Data = Share:collect();
    Data.testNumber = 22;

    Share:apply(Data, "all");

    equals(Settings:get("testNumber"), 22, "shared values are used");
    equals(Settings:get("ShortcutKeys.award"), "ALT_CLICK", "hotkeys stay");
    equals(Settings:get("AutoRoll.activeProfile"), "mine", "the Auto roll profile stays");
    equals(Settings:get("Rolling.scale"), 1.5, "scales stay");
end);

test("Applying a page only changes that page", function ()
    Settings:set("PackMule.Rules", {});
    Share:apply({ testNumber = 11, PackMule = { Rules = { { item = "Bolt", }, }, }, }, "test");

    equals(Settings:get("testNumber"), 11, "the page's settings");
    equals(#Settings:get("PackMule.Rules"), 0, "nothing outside the page");
end);

test("Who we accept data from and the PackMule backup never go along", function ()
    local PRIVATE = { "BoostedRolls.automaticallyAcceptDataFrom", "PlusOnes.automaticallyAcceptDataFrom", "TMB.shareWhitelist", "PackMule.RulesBackup", };
    for _, key in ipairs(PRIVATE) do
        Settings:set(key, "Mine");
    end

    local Profile, OnPage = Share:collect(), Share:collect("test");
    local Incoming = { testNumber = 13, };
    for _, key in ipairs(PRIVATE) do
        equals(GL:tableGet(Profile, key), nil, key .. " in a profile");
        equals(GL:tableGet(OnPage, key), nil, key .. " on a page");
        GL:tableSet(Incoming, key, "Theirs");
    end

    Share:apply(GL:cloneTable(Incoming), "test");
    equals(Settings:get("PlusOnes.automaticallyAcceptDataFrom"), "Mine", "we keep ours when a page has it anyway");
    Share:apply(Incoming, "all");
    for _, key in ipairs(PRIVATE) do
        equals(Settings:get(key), "Mine", key .. " stays");
    end
end);

--- Receive settings, returns what we answered and the dialogs that opened
local function receive(Data, sender, Dialogs, Answers)
    GL.Interface.SettingsShare = { ask = function (_, Details) table.insert(Dialogs, Details); end, };
    Share:receive({
        content = { scope = "all", Data = Data, },
        Sender = { fqn = sender, },
        respond = function (_, Content) table.insert(Answers, Content.answer); end,
    });
end

test("Received values of another type are left out", function ()
    local Dialogs, Answers = {}, {};
    Settings:set("RollTracking.sortByPlusOne", "ASC");

    receive({
        testNumber = "abc",
        MasterLooting = "broken",
        GDKP = { antiSnipe = {}, defaultIncrement = 7, },
        RollTracking = { sortByPlusOne = 0, Brackets = { { "MS", 1, 50, 1, false, true, }, }, },
        somethingNew = { "kept", },
    }, "Friend-Realm", Dialogs, Answers);
    equals(#Dialogs, 1, "asks");
    Dialogs[1].apply();

    equals(Settings:get("testNumber"), GL.Data.DefaultSettings.testNumber, "text for a number");
    equals(type(Settings:get("MasterLooting")), "table", "text for a table");
    equals(Settings:get("GDKP.antiSnipe"), GL.Data.DefaultSettings.GDKP.antiSnipe, "a table for a number");
    equals(Settings:get("GDKP.defaultIncrement"), 7, "the right type");
    equals(Settings:get("RollTracking.sortByPlusOne"), 0, "a setting with more than one type");
    equals(Settings:get("RollTracking.Brackets")[1][3], 50, "lists");
    equals(Settings:get("somethingNew")[1], "kept", "settings without a default");
end);

test("One question per player at a time", function ()
    local Dialogs, Answers = {}, {};

    receive({ testNumber = 41, }, "Friend-Realm", Dialogs, Answers);
    receive({ testNumber = 42, }, "friend-realm", Dialogs, Answers);
    equals(#Dialogs, 1, "one dialog");
    equals(Answers[1], "declined", "the second is declined");

    receive({ testNumber = 43, }, "Other-Realm", Dialogs, Answers);
    equals(#Dialogs, 2, "someone else can still share");

    Dialogs[1].decline();
    Dialogs[2].decline();
    receive({ testNumber = 44, }, "Friend-Realm", Dialogs, Answers);
    equals(#Dialogs, 3, "again after an answer");
    Dialogs[3].decline();
end);

test("The question waits for the end of combat", function ()
    local Dialogs, Answers, afterCombat = {}, {}, nil;
    local afterCombatDo = GL.afterCombatDo;
    GL.afterCombatDo = function (_, func) afterCombat = func; end;

    receive({ testNumber = 51, }, "Friend-Realm", Dialogs, Answers);
    receive({ testNumber = 52, }, "Friend-Realm", Dialogs, Answers);
    equals(#Dialogs, 0, "nothing in combat");
    equals(Answers[1], "declined", "waiting counts as open");

    afterCombat();
    equals(#Dialogs, 1, "after combat");
    Dialogs[1].decline();
    GL.afterCombatDo = afterCombatDo;
end);

test("Saving as a new profile picks a free name and switches", function ()
    local before = Settings:activeProfileID();
    Share:saveAsProfile({ testNumber = 30, }, "test", "Friend-Realm");

    check(Settings:activeProfileID() ~= before, "switched");
    equals(Settings:activeProfile().name, "Settings from Friend", "named after the sender");
    equals(Settings:get("testNumber"), 30, "with the shared settings");
end);

if (failures > 0) then
    print(("SettingsShare: %d failure(s)"):format(failures));
    os.exit(1);
end

print("SettingsShare: all tests passed");
