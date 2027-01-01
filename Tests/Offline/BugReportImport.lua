--[[
    Offline tests for importing settings from a /gl bug output, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/BugReportImport.lua

    Loads the real bug report, settings, profiles and import window code. Two players with their own Gargul: one makes
    a report, the other imports it. Covers what a report holds, that item rules don't bloat it, what an import changes,
    going back (also after a reload or on another character), reports from before the shared settings and broken ones.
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

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local LibDeflate = dofile(ROOT .. "/Libs/LibDeflate/LibDeflate.lua");
local playerName = "Me";

_G.LibStub = setmetatable({ GetLibrary = function () return LibDeflate; end, }, { __call = function () return {}; end, });
_G.strlen, _G.strupper, _G.strchar, _G.strrep = string.len, string.upper, string.char, string.rep;
_G.strjoin = function (delimiter, ...) return table.concat({ ... }, delimiter); end;
_G.tremove, _G.floor = table.remove, math.floor;
_G.UnitName = function () return playerName; end;
_G.GetRealmName = function () return "Realm"; end;
_G.GetServerTime = function () return 1000; end;
_G.GetGameTime = function () return 12, 30; end;
_G.GetBuildInfo = function () return "1.60.1", "71619", "Dec 21 2026", 16001; end;
_G.GetNumGroupMembers = function () return 0; end;
_G.GetInstanceInfo = function () return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0; end;
_G.C_CVar = { GetCVar = function () return "1"; end, };
_G.C_GamePad = { IsEnabled = function () return true; end, };
_G.date = os.date;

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

--- A player with their own Gargul, Saved is what they have in their saved variables
local function newClient(name, Saved)
    local Client = { Messages = {}, };
    local GL = Frames.start(ROOT, {
        tocVersion = 16001,
        Data = { Constants = { tradeTimeInMinutes = 120, }, },
        Interface = { Dialogs = {}, },
        User = { name = name, realm = "Realm", fqn = name .. "-Realm", id = "Player-1", },
        Events = { fire = function () end, register = function () end, },
        ErrorLog = { recent = function () return {}; end, },
        SoftRes = { available = function () return false; end, },
        TMB = { available = function () return false; end, },
        CommRecorder = { enabled = false, },
        GDKP = { Session = { activeSessionID = function () return false; end, }, },
        GargulMasterLoot = { Mode = { isActive = function () return false; end, }, },
        GetNumAddOns = function () return 1; end,
        GetAddOnInfo = function () return "Gargul"; end,
        GetAddOnMetadata = function () return "9.0.2"; end,
        GetAddOnEnableState = function () return 2; end,
        IsAddOnLoaded = function () return true; end,
        IsGamepadUI = function () return true; end,
    });

    Frames.load(ROOT, "Utils/Misc.lua", GL);
    Frames.load(ROOT, "Utils/Tables.lua", GL);
    function GL:explode(s, delimiter)
        local Result = {};
        for match in (s .. delimiter):gmatch("(.-)%" .. delimiter) do
            table.insert(Result, match);
        end
        return Result;
    end
    for _, kind in ipairs({ "error", "notice", "success", "warning", "message", }) do
        GL[kind] = function (_, text) table.insert(Client.Messages, text); end;
    end
    GL.frameMessage = function (_, text) Client.report = text; end;

    Frames.load(ROOT, "Classes/JSON.lua", GL);
    Frames.load(ROOT, "Classes/Base64.lua", GL);
    Frames.load(ROOT, "Data/DefaultSettings.lua", GL);

    GL.DB = Saved;
    Saved.Settings, Saved.SettingsProfiles, Saved.Utility = Saved.Settings or {}, Saved.SettingsProfiles or {}, Saved.Utility or {};
    GL.DB.set = function (self, key, value) return GL:tableSet(self, key, value); end;
    GL.DB.get = function (self, key, default) return GL:tableGet(self, key, default); end;

    local Page = {
        id = "test",
        title = "Test page",
        Settings = {
            { id = "soundChannel", type = "select", label = "Sound channel", },
            { id = "GDKP.defaultIncrement", type = "number", label = "Increment", },
        },
    };
    GL.Interface.SettingsWindow = {
        Sections = { { title = "Section", Pages = { Page, }, }, },
        findPage = function () return Page; end,
        pageSettings = function () return Page.Settings; end,
        changeProfiles = function (_, change) return change(); end,
        Rows = {
            hasValue = function () return true; end,
            sameValue = function (_, left, right) return sameValue(left, right); end,
            describeValue = function (_, _, value) return tostring(value); end,
        },
    };

    Frames.load(ROOT, "Classes/Settings.lua", GL);
    Frames.load(ROOT, "Classes/SettingsShare.lua", GL);
    Frames.load(ROOT, "Classes/Profiles.lua", GL);
    GL.Settings:prepareProfiles();
    GL.Settings:overrideDefaultsWithUserSettings();
    Frames.load(ROOT, "Interface/TextImporter.lua", GL);
    Frames.load(ROOT, "Tests/Tools/BugReportImport.lua", GL);

    Client.GL, Client.Settings, Client.Profiles, Client.Tool, Client.Saved = GL, GL.Settings, GL.Profiles, GL.Tests.Tools.BugReportImport, Saved;
    return Client;
end

local function decode(GL, report)
    return GL.JSON:decode((LibDeflate:DecompressZlib(GL.Base64.decode(report))));
end

local function encode(GL, Report)
    return GL.Base64.encode((LibDeflate:CompressZlib(GL.JSON:encode(Report))));
end

--[[ THE REPORTER ]]

playerName = "Aldric";
local Reporter = newClient("Aldric", {
    Settings = {
        chatLocale = "deDE",
        soundChannel = "Master",
        debugModeEnabled = true,
        GDKP = { defaultIncrement = 50, auctioneerScale = .7, },
        ShortcutKeys = { award = "CTRL_CLICK", },
        GargulMasterLoot = { ItemRules = { [19019] = "random", }, },
        Rolling = { scale = 1.3, },
        UI = { RaidGroups = { scale = .8, }, },
        AutoRoll = {
            activeProfile = "theirs",
            Profiles = {
                theirs = { name = "Raid", data = { [18814] = "need", GroupLoot = { [230000] = "pass", }, Names = { { name = "*Dragonscale", action = "greed", appliesTo = "both", }, }, }, },
                unused = { name = "Unused", data = { [1] = "pass", }, },
            },
        },
        PackMule = {
            activeProfile = "mule",
            Profiles = { mule = { name = "Default", data = { Rules = { { item = "Bolt", target = "Zoe", }, }, }, }, },
        },
    },
});
Reporter.GL:bugReport();
local REPORT = Reporter.report;

--[[ THE ONE WHO IMPORTS ]]

playerName = "Me";
local MINE = {
    Settings = {
        soundChannel = "SFX",
        ShortcutKeys = { award = "ALT_CLICK", },
        GDKP = { overviewScale = 1.1, },
        Rolling = { scale = .9, },
        UI = { RollOff = { timer = 20, }, },
        AutoRoll = { activeProfile = "a", Profiles = { a = { name = "Default", data = { [2589] = "pass", }, }, }, },
        PackMule = { activeProfile = "p", Profiles = { p = { name = "Default", data = { Rules = { { item = "Linen", target = "Me", }, }, }, }, }, },
    },
};
local Me = newClient("Me", MINE);

--- Everything an import could touch
local function snapshot(Client)
    return Client.GL:cloneTable({
        Profiles = Client.Saved.SettingsProfiles,
        Shared = Client.Saved.Settings,
        BugReportImport = Client.Saved.Utility.BugReportImport,
    });
end

--[[ TESTS ]]

test("A report holds the shared settings this character uses", function ()
    local Report = decode(Me.GL, REPORT);
    local Shared = Report.SharedSettings;

    equals(Shared.Rules.AutoRoll.data["18814"], "need", "Auto roll rules");
    equals(Shared.Rules.AutoRoll.data.GroupLoot["230000"], "pass", "group loot rules");
    equals(Shared.Rules.PackMule.data.Rules[1].target, "Zoe", "PackMule rules");
    equals(Report.Settings.GargulMasterLoot.ItemRules["19019"], "random", "Gargul Master Loot rules");
    equals(Shared.Scales["Rolling.scale"], 1.3, "window scales");
    equals(Shared.Scales["UI.RaidGroups.scale"], .8, "also under UI");
    equals(Me.GL:count(Shared.Scales), 3, "but no rules that end in scale");
    check(not LibDeflate:DecompressZlib(Me.GL.Base64.decode(REPORT)):find("null,null"), "item IDs don't pad lists");
    equals(Report.Settings.RollTracking.Brackets[1][3], 100, "real lists stay lists");
    equals(Report.Settings.UI, nil, "no window settings");
    equals(Reporter.Settings:get("GargulMasterLoot.ItemRules")[19019], "random", "their own settings don't change");
end);

test("A report says whether they play with a gamepad", function ()
    local Client = decode(Me.GL, REPORT).Context.Client;

    equals(Client.gamepadEnabled, true, "gamepad support is on");
    equals(Client.gamepadUI, true, "and so is the game's gamepad interface");

    local GamePad = _G.C_GamePad;
    _G.C_GamePad = nil;
    Client = Reporter.GL:bugReportContext().Client;
    _G.C_GamePad = GamePad;
    equals(Client.gamepadEnabled, nil, "unknown on a client without gamepad support");
    equals(Client.build, "71619", "which doesn't break the rest");
end);

test("Pasting shows what the import does", function ()
    local before = snapshot(Me);
    Me.Tool:open();

    Me.Tool.Importer:update("nonsense");
    check(not Me.Tool.Importer.ImportButton:IsEnabled(), "no import for something else");
    Me.Tool.Importer:update(strsub(REPORT, 1, 400));
    check(not Me.Tool.Importer.ImportButton:IsEnabled(), "nor for half a report");

    Me.Tool.Importer:update("```\n" .. REPORT .. "\n```");
    check(Me.Tool.Importer.ImportButton:IsEnabled(), "a report can be imported, also from a Discord code block");

    local text = Me.Tool.Importer.Preview:getText();
    check(text:find("Aldric: Gargul 9.0.2, client 1.60.1 (16001)", 1, true), "who it's from");
    check(text:find("PackMule rules: theirs", 1, true), "what's in it");
    check(text:find("Sound channel: SFX -> Master", 1, true), "what differs");
    check(not text:find("another game version", 1, true), "same game version");
    check(sameValue(before, snapshot(Me)), "nothing changes yet");
end);

test("An import uses their settings in a new profile", function ()
    check(Me.Tool:import(REPORT), "imported");

    local Settings, Profiles = Me.Settings, Me.Profiles;
    equals(Settings:activeProfile().name, "Bug report: Aldric", "a new profile");
    equals(Settings:get("soundChannel"), "Master", "their settings");
    equals(Settings:get("GDKP.defaultIncrement"), 50, "nested ones too");
    equals(Settings:get("ShortcutKeys.award"), "CTRL_CLICK", "their hotkeys");
    equals(Settings:get("GargulMasterLoot.ItemRules")["19019"], "random", "their item rules");
    equals(Profiles:getProfileData("AutoRoll")["18814"], "need", "their Auto roll rules");
    equals(Profiles:getProfileData("PackMule").Rules[1].item, "Bolt", "their PackMule rules");
    equals(Settings:get("Rolling.scale"), 1.3, "their scale");
    equals(Settings:get("GDKP.overviewScale"), 1, "a scale they never changed");

    equals(Settings:get("chatLocale"), nil, "our chat language");
    equals(Settings:get("debugModeEnabled"), false, "our troubleshooting options");
    equals(Settings:get("UI.RollOff.timer"), 20, "ours for what a report doesn't have");

    equals(Me.Saved.SettingsProfiles.Profiles.default.data.soundChannel, "SFX", "our profile stays as it was");
    equals(Profiles:getProfile("PackMule", "p").data.Rules[1].item, "Linen", "and so do our rules");
end);

test("Importing again replaces the last import", function ()
    Me.Tool:import(REPORT);

    equals(#Me.Settings:profiles(), 2, "ours and one import");
    equals(Me.GL:count(Me.Profiles:getProfiles("PackMule")), 2, "one set of their rules");
end);

test("Undo brings everything back, also after a reload", function ()
    local Fresh = newClient("Me", Me.GL:cloneTable(MINE));
    Fresh.Tool:undo();
    local before = snapshot(Fresh);

    Fresh.Tool:import(REPORT);
    local Reloaded = newClient("Me", Fresh.Saved);
    equals(Reloaded.Settings:get("soundChannel"), "Master", "the import survives a reload");

    Reloaded.Tool:close();
    check(sameValue(before, snapshot(Reloaded)), "everything is as it was");
    equals(Reloaded.Settings:get("soundChannel"), "SFX", "our settings");
    equals(Reloaded.Settings:get("Rolling.scale"), .9, "our scale");
    equals(Reloaded.Profiles:getProfileData("AutoRoll")[2589], "pass", "our rules");
    check(not Reloaded.Tool:undo(), "nothing left to undo");
end);

test("Undo on another character frees the one that imported", function ()
    local Main = newClient("Me", Me.GL:cloneTable(MINE));
    Main.Tool:undo();
    local altID = Main.Settings:createProfile("Raid leader");
    Main.Tool:import(REPORT);

    playerName = "Alt";
    newClient("Alt", Main.Saved).Tool:close();
    playerName = "Me";

    local Back = newClient("Me", Main.Saved);
    equals(Back.Settings:activeProfileID(), altID, "back on the profile it had");
    equals(#Back.Settings:profiles(), 2, "the import is gone");
end);

test("Reports from before the shared settings", function ()
    local Old = decode(Me.GL, REPORT);
    Old.SharedSettings = nil;
    Old.tocVersion = 11508;
    Old.Settings.soundChannel = 5;
    Old.Settings.PackMule.activeProfile = "unknown";
    -- How these had their item rules: a list padded with nulls
    Old.Settings.GargulMasterLoot.ItemRules = { [300] = "random", };

    local Client = newClient("Me", Me.GL:cloneTable(MINE));
    Client.Tool:undo();
    local report = encode(Client.GL, Old);

    local text = Client.Tool:describe(Client.Tool:decode(report));
    check(text:find("Made before reports had rules", 1, true), "says what's missing");
    check(text:find("PackMule rules: yours stay active", 1, true), "and what happens instead");
    check(text:find("another game version", 1, true), "and that it's from another client");

    Client.Tool:import(report);
    equals(Client.Settings:get("GDKP.defaultIncrement"), 50, "their settings");
    equals(Client.Settings:get("GargulMasterLoot.ItemRules")[300], "random", "padded item rules keep their ID");
    equals(Client.Settings:get("soundChannel"), Client.Settings.Defaults.soundChannel, "broken values are left out");
    equals(Client.Profiles:getProfileData("PackMule").Rules[1].item, "Linen", "our rules stay active");
    equals(Client.Settings:get("Rolling.scale"), .9, "so do our scales");
end);

test("Reports from v8 had their rules between the settings", function ()
    local Old = decode(Me.GL, REPORT);
    Old.SharedSettings = nil;
    Old.Settings.PackMule.Rules = { { item = "Bolt", target = "Zoe", }, };
    Old.Settings.AutoRoll.Profiles = { theirs = { name = "Raid", data = { [18814] = "need", }, }, };
    Old.Settings.Rolling.scale = 1.3;

    local Client = newClient("Me", Me.GL:cloneTable(MINE));
    Client.Tool:undo();
    local report = encode(Client.GL, Old);
    check(Client.Tool:describe(Client.Tool:decode(report)):find("Made with Gargul v8 or older", 1, true), "says they can't be imported");

    Client.Tool:import(report);
    equals(Client.Settings:get("soundChannel"), "Master", "their settings");
    equals(Client.Settings:activeProfile().data.PackMule.Rules, nil, "no unused rules left behind");
    equals(Client.Settings:activeProfile().data.AutoRoll.Profiles, nil, "also not for Auto roll");
    equals(Client.Profiles:getProfileData("PackMule").Rules[1].item, "Linen", "our rules stay active");
    equals(Client.Profiles:getProfileData("AutoRoll")[2589], "pass", "for Auto roll too");
    equals(Client.Settings:get("Rolling.scale"), .9, "so do our scales");
end);

if (failures > 0) then
    print(("BugReportImport: %d failure(s)"):format(failures));
    os.exit(1);
end

print("BugReportImport: all tests passed");
