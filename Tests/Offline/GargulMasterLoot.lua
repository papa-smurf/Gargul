--[[
    Offline tests for Gargul Master Loot, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GargulMasterLoot.lua

    Loads the real addon files with stubbed WoW APIs and a fake clock. Covers what the in-game
    E2E suite has to stub out: roll frame hiding, the loot method switch, guild checks, the opt-in dialog and timers.
    Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

--[[ CLOCK ]]

local now = 1000;
local Scheduled = {};

local function schedule(seconds, func, repeating)
    local Handle = { at = now + seconds, func = func, seconds = seconds, repeating = repeating, cancelled = false, };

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
        if (Next.repeating) then
            Next.at = now + Next.seconds;
        else
            table.remove(Scheduled, nextIndex);
        end

        Next.func(Next);
    end

    now = target;
end

--[[ WOW API ]]

local Calls = {};
local function record(name, ...)
    table.insert(Calls, { name = name, args = { ... }, });
end

local function count(name)
    local total = 0;
    for _, Call in ipairs(Calls) do
        if (Call.name == name) then
            total = total + 1;
        end
    end

    return total;
end

local function last(name)
    for index = #Calls, 1, -1 do
        if (Calls[index].name == name) then
            return Calls[index].args;
        end
    end
end

local inCombat = false;
local lootMethod = "freeforall";
local lootThreshold = 2;
local freeBagSlots = 20;
local RollInfo = {};
local ActiveRolls = {};
local RollTimeLeft = {};
local GuildByUnit = {};
local GuildRoster = {};
local Invisible = {};
local Sent = {};

local function stubNamespace()
    return setmetatable({}, { __index = function () return function () end; end, });
end

--- Just enough of LibDeformat: turns a format string into a pattern and returns the captures
local function deformat(text, format)
    local pattern = format:gsub("%%s", "\1"):gsub("%%d", "\2")
        :gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        :gsub("\1", "(.-)"):gsub("\2", "(%%d+)");

    return text:match("^" .. pattern .. "$");
end

_G.C_Timer = {
    NewTimer = function (seconds, func) return schedule(seconds, func, false); end,
    NewTicker = function (seconds, func) return schedule(seconds, func, true); end,
};
_G.GetTime = function () return now; end;
_G.GetServerTime = function () return math.floor(now); end;
_G.date = os.date;
_G.strlower, _G.strupper, _G.strfind, _G.strsub, _G.strlen, _G.strmatch = string.lower, string.upper, string.find, string.sub, string.len, string.match;
_G.strtrim = function (value) return (tostring(value):gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.tinsert = table.insert;
_G.UnitAffectingCombat = function () return inCombat; end;
_G.GetLootThreshold = function () return lootThreshold; end;
_G.ITEM_QUALITY2_DESC = "Uncommon";
_G.ITEM_QUALITY4_DESC = "Epic";
_G.ERR_NOT_IN_GROUP = "You aren't in a group.";
_G.RollOnLoot = function (...) record("RollOnLoot", ...); end;
_G.ConfirmLootRoll = function (...) record("ConfirmLootRoll", ...); end;
_G.StaticPopup_Hide = function (...) record("StaticPopup_Hide", ...); end;
_G.SetLootMethod = function (...) record("SetLootMethod", ...); end;
_G.GetLootRollItemLink = function () return "|cff1eff00|Hitem:25::::::::|h[Item]|h|r"; end;
_G.GetLootRollItemInfo = function (rollID)
    local Info = RollInfo[rollID] or {};
    return nil, nil, 1, 2, false, Info.need, Info.greed, false, nil, nil, nil, nil, Info.transmog;
end;
_G.GetActiveLootRollIDs = function () return ActiveRolls; end;
_G.GetLootRollTimeLeft = function (rollID) return RollTimeLeft[rollID] or 0; end;
_G.GetGuildInfo = function (unit)
    local Guild = GuildByUnit[unit];
    if (not Guild) then
        return nil;
    end

    record("GetGuildInfo", unit);
    return Guild.name, "Member", 3, Guild.realm;
end;
_G.GetNumGuildMembers = function () return #GuildRoster; end;
_G.GetGuildRosterInfo = function (index) return GuildRoster[index], "Member", 3, 60, "Warrior", "", "", "", true, 0, "WARRIOR"; end;
_G.UnitIsVisible = function (unit) return not Invisible[unit]; end;
_G.UninviteUnit = function (...) record("UninviteUnit", ...); end;
_G.PlaySound = function (...) record("PlaySound", ...); end;
_G.NUM_BAG_SLOTS = 4;
_G.GetContainerNumFreeSlots = function (bag) return bag == 0 and freeBagSlots or 0, 0; end;
_G.LOOT_ROLL_NEED_SELF = "You have selected Need for: %s";
_G.LOOT_ROLL_PASSED_SELF = "You passed on: %s";
_G.LOOT_ROLL_PASSED = "%s passed on: %s";
_G.LOOT_ROLL_NEED = "%s has selected Need for: %s";
_G.LOOT_ROLL_ALL_PASSED = "Everyone passed on: %s";
_G.LOOT_ROLL_ROLLED_NEED = "Need Roll - %d for %s by %s";
_G.LOOT_ROLL_WON = "%s won: %s";
_G.C_AddOns, _G.C_Container, _G.C_CurrencyInfo, _G.C_Item, _G.C_PartyInfo, _G.C_UI = stubNamespace(), stubNamespace(), stubNamespace(), stubNamespace(), stubNamespace(), stubNamespace();
_G.LibStub = function (name) return name == "LibDeformat-3.0" and deformat or stubNamespace(); end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });
rawset(_G.Gargul_L, "CHAT", setmetatable({}, { __index = function (_, key) return key; end, }));

--[[ GL ]]

local Messages = {};
local Listeners = {};
local SettingValues = {};

local DEFAULT_GROUP = {
    { name = "Leader", realm = "Realm", fqn = "Leader-Realm", isLeader = true, hasAssist = true, },
    { name = "Member", realm = "Realm", fqn = "Member-Realm", isLeader = false, hasAssist = false, },
};
local Group = DEFAULT_GROUP;

local GL = {
    isRetail = false,
    isEra = true,
    isForever = false,
    Data = {
        Constants = {
            GroupLootActions = { PASS = 0, NEED = 1, GREED = 2, TRANSMOG = 4, },
            GargulMasterLoot = {
                minimumVersion = "1.0.0",
                coverageRulesVersion = 1,
                heartbeatInterval = 20,
                heartbeatTimeout = 60,
                graceSeconds = 30,
                missingPassGraceSeconds = 5,
                assignMarginSeconds = 10,
                holdMarginSeconds = 4,
                playersWaitSeconds = 8,
                playersSettleSeconds = 3,
                maximumItemRules = 500,
                ItemActions = { RANDOM = "random", SELF = "self", ASSIGN = "assign", },
                RollFrames = { { prefix = "ElvUI_LootRollFrame", count = 10, }, },
            },
            Comm = { Actions = setmetatable({}, { __index = function (_, key) return key; end, }), },
            TradableItems = { 3, 1, 2, },
            UntradableItems = { 9, },
        },
    },
    Version = {},
    CommMessage = {
        new = function (Message)
            function Message:send()
                table.insert(Sent, self);
                return self;
            end

            return Message;
        end,
    },
    DB = { GargulMasterLoot = {}, },
    Profiler = { measure = function (_, _, func, ...) return func(...); end, },
    Settings = {
        get = function (_, key) return SettingValues[key]; end,
        set = function (_, key, value)
            SettingValues[key] = value;
            record("SettingsSet", key, value);
        end,
    },
    Interface = {
        Dialogs = { PopupDialog = { open = function (_, Dialog) record("PopupDialog", Dialog); end, }, },
        GargulMasterLoot = {
            OptIn = {
                show = function (_, Details, callback) record("OptIn", Details, callback); end,
                hide = function () end,
            },
            RosterCheck = {
                show = function (_, NotReady, Handlers) record("RosterCheck", NotReady, Handlers); end,
                hide = function () end,
            },
            ViolationPopup = { report = function (_, Violation) record("Violation", Violation); end, },
            Assign = {
                open = function () record("AssignOpen"); end,
                refresh = function () record("AssignRefresh"); end,
            },
        },
    },
    User = {
        name = "Leader",
        realm = "Realm",
        fqn = "Leader-Realm",
        isInGroup = true,
        isLead = true,
        hasAssist = true,
        Guild = {},
        GuildMembers = {},
        GuildMemberNames = {},
        guildMembersCachedAt = 0,
        refresh = function () end,
        groupMembers = function () return Group; end,
    },
    Events = {
        register = function (_, id, event, func) Listeners[id] = { event = event, func = func, }; end,
        unregister = function (_, ids)
            for _, id in ipairs(type(ids) == "table" and ids or { ids, }) do
                Listeners[id] = nil;
            end
        end,
        fire = function (_, event, ...)
            local Matching = {};
            for _, Listener in pairs(Listeners) do
                if (Listener.event == event) then
                    table.insert(Matching, Listener);
                end
            end

            for _, Listener in ipairs(Matching) do
                Listener.func(event, ...);
            end
        end,
    },
    registerForInit = function () end,
    debug = function () end,
    uuid = (function ()
        local id = 0;
        return function ()
            id = id + 1;
            return "uuid" .. id;
        end;
    end)(),
    warning = function (_, text) table.insert(Messages, { level = "warning", text = text, }); end,
    message = function (_, text) table.insert(Messages, { level = "message", text = text, }); end,
    success = function (_, text) table.insert(Messages, { level = "success", text = text, }); end,
    error = function (_, text) table.insert(Messages, { level = "error", text = text, }); end,
    empty = function (_, value) return value == nil or value == "" or (type(value) == "table" and next(value) == nil); end,
    toboolean = function (_, value) return value ~= nil and value ~= false and value ~= ""; end,
    iEquals = function (_, a, b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower(); end,
    stripRealm = function (_, name) return (tostring(name):gsub("%-.*$", "")); end,
    storedPlayerName = function (_, name) return name; end,
    formatPlayerName = function (_, name) return name; end,
    disambiguateName = function (_, name) return (name:gsub("%-.*$", "")); end,
    addRealm = function (_, name) return name:find("-", 1, true) and name or (name .. "-Realm"); end,
    getItemIDFromLink = function (_, link) return tonumber(tostring(link):match("item:(%d+)")); end,
    onItemLoadDo = function (_, _, callback) callback({ quality = 2, bindType = 0, }); end,
    sendChatMessage = function (_, message, chatType) record("ChatMessage", message, chatType); end,
};
GL.GargulMasterLoot = {
    Client = {
        start = function () record("ClientStart"); end,
        stop = function () end,
        integrity = function () return true; end,
    },
};

GL.AwardedLoot = { addWinner = function (_, Award) record("Award", Award); end, };
GL.Data.Constants.addonHexColor = "FFF569";

--- Just enough of a GL.UI widget: remembers text, visibility, checked and click handler
local function fakeWidget()
    local Widget = { visible = true, content = "", checkedValue = false, };

    function Widget:text(value) self.content = value; return self; end
    function Widget:shown(shown) self.visible = shown and true or false; return self; end
    function Widget:checked(checked) self.checkedValue = checked and true or false; return self; end
    function Widget:isChecked() return self.checkedValue; end
    function Widget:onClick(handler) self.handler = handler; return self; end
    function Widget:click() self.handler(self); end

    -- Styling methods do nothing and chain
    return setmetatable(Widget, { __index = function () return function (self) return self; end; end, });
end

--- Records what UI.Dialog would have shown
local function fakeDialog()
    local Dialog = fakeWidget();
    Dialog.visible = false;
    for _, key in ipairs({ "Close", "Yes", "No", "Cancel", "Question", "Content", }) do
        Dialog[key] = fakeWidget();
    end

    function Dialog:question(text) self.Question:text(text); return self; end
    function Dialog:IsShown() return self.visible; end
    function Dialog:Hide() self.visible = false; end
    function Dialog:open() self.visible = true; record("DialogShow", self); end

    return Dialog;
end

_G.UIParent = {};
GL.UI = {
    theme = function () return { MasterLoot = { dialogWidth = 440, warningTop = 135, }, }; end,
    color = function () return {}; end,
    hex = function () return "FFFFFFFF"; end,
    flush = function () end,
    remeasureWhenShown = function () end,
    Dialog = fakeDialog,
    Text = fakeWidget,
    Checkbox = fakeWidget,
    freeDialog = function (_, Pool, create)
        for _, Window in ipairs(Pool) do
            if (not Window:IsShown()) then
                return Window;
            end
        end

        local Window = create(#Pool + 1);
        table.insert(Pool, Window);
        return Window;
    end,
};

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", "");
    File:close();

    return source;
end

local function load(path)
    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

--- Load a single method from a file whose other code needs far more of the client
local function loadFunction(path, signature, prelude)
    local body = readFile(path):match("(" .. signature:gsub("%p", "%%%0") .. ".-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...; " .. (prelude or "") .. body, "@" .. path))("Gargul", GL);
end

load("Utils/Timers.lua");
loadFunction("Utils/Misc.lua", "function GL:afterCombatDo");
loadFunction("Utils/Strings.lua", "function GL:stringHash");
loadFunction("Utils/Strings.lua", "function GL:explode");
loadFunction("Utils/Tables.lua", "function GL:count");
loadFunction("Classes/Version.lua", "function Version:validateAndSplit", "local Version = GL.Version; ");
loadFunction("Classes/Version.lua", "function Version:leftIsOlderThanRight", "local Version = GL.Version; ");
loadFunction("Classes/Version.lua", "function Version:leftIsNewerThanOrEqualToRight", "local Version = GL.Version; ");
loadFunction("Classes/User.lua", "function User:guildMembers", "local User = GL.User; ");
loadFunction("Classes/User.lua", "function User:playerIsGuildMember", "local User = GL.User; ");
loadFunction("Utils/Tables.lua", "function GL:inTable");
load("Utils/Shims.lua");
load("Classes/PackMule.lua");
GL.PackMule.isItemPassable = function (_, Details) return Details.untradable ~= true; end;
GL.GetLootMethod = function () return lootMethod; end;
GL.PackMule.itemClassIDsToIgnore = { GL.LE_ITEM_CLASS_RECIPE, GL.LE_ITEM_CLASS_QUESTITEM, };
load("Classes/GroupLoot.lua");
load("Classes/ItemDataManager.lua");
load("Classes/GargulMasterLoot/Mode.lua");
load("Classes/GargulMasterLoot/Monitor.lua");

-- Keep the recording stubs for Mode's tests, the real ones are tested on their own
local OptInStub = GL.Interface.GargulMasterLoot.OptIn;
load("Interface/GargulMasterLoot/OptInDialog.lua");
local OptInDialog = GL.Interface.GargulMasterLoot.OptIn;
GL.Interface.GargulMasterLoot.OptIn = OptInStub;

local ViolationPopupStub = GL.Interface.GargulMasterLoot.ViolationPopup;
load("Interface/GargulMasterLoot/ViolationPopup.lua");
local ViolationPopup = GL.Interface.GargulMasterLoot.ViolationPopup;
GL.Interface.GargulMasterLoot.ViolationPopup = ViolationPopupStub;

local ClientStub = GL.GargulMasterLoot.Client;
load("Classes/GargulMasterLoot/Client.lua");
local Client = GL.GargulMasterLoot.Client;
local realIntegrity = Client.integrity;
GL.GargulMasterLoot.Client = ClientStub;

local Mode = GL.GargulMasterLoot.Mode;
local Monitor = GL.GargulMasterLoot.Monitor;
local playerIsGuildMember = GL.User.playerIsGuildMember;

--[[ RUNNER ]]

local passed, failed = 0, 0;

local function reset()
    Calls, Messages, RollInfo, SettingValues, GuildByUnit, GuildRoster = {}, {}, {}, {}, {}, {};
    ActiveRolls, RollTimeLeft = {}, {};
    Invisible, Sent, Group, freeBagSlots = {}, {}, DEFAULT_GROUP, 20;
    Monitor.bagWarningAt, Monitor.bagWarningLevel = 0, nil;
    ViolationPopup.Violations, ViolationPopup.soundPlayedAt, ViolationPopup.Window = {}, 0, nil;
    GL.DB.GargulMasterLoot = {};
    GL.User.isPseudoMasterLooter, GL.User.isInRaid = false, false;

    for _, Handle in ipairs(Scheduled) do
        Handle.cancelled = true;
    end
    Scheduled = {};
    GL.Timers = {};

    for id in pairs(Listeners) do
        Listeners[id] = nil;
    end

    inCombat, lootMethod, lootThreshold = false, "freeforall", 2;
    GL.isRetail = false;
    GL.User.name = "Leader";
    GL.User.isLead, GL.User.hasAssist, GL.User.isInGroup = true, true, true;
    GL.User.Guild = {};
    GL.User.GuildMembers, GL.User.GuildMemberNames, GL.User.guildMembersCachedAt = {}, {}, 0;
    GL.User.playerIsGuildMember = playerIsGuildMember;
    Monitor.running, Monitor.restorePending = false, false;
    Monitor.OpenRolls, Monitor.AutoRolled = {}, {};
    Mode.Session, Mode.Check, Mode.PendingOptIns, Mode.RefusedOptIns, Mode.Members = nil, nil, {}, {}, {};
    Mode.actionsChangedAt, Mode.ActionsSentTo = nil, {};
    _G.GroupLootContainer, _G.GroupLootContainer_RemoveFrame, _G.NUM_GROUP_LOOT_FRAMES = nil, nil, nil;

    for index = 1, 4 do
        _G["GroupLootFrame" .. index] = nil;
    end

    _G.ElvUI_LootRollFrame1, _G.EnumerateFrames = nil, nil;
    GL.GroupLoot.Held, GL.GroupLoot.Found, GL.GroupLoot.Hooked = {}, {}, {};
    Client.armed, Client.Held, Client.AutoRolled = false, {}, {};
    Monitor.RecentAwards = {};
    GL.PackMule.disenchanter = nil;
end

local function test(title, func)
    reset();

    local ok, err = pcall(func);
    if (ok) then
        passed = passed + 1;
        print("PASS  " .. title);
    else
        failed = failed + 1;
        print("FAIL  " .. title .. "\n      " .. tostring(err));
    end
end

local function equals(actual, expected, label)
    if (actual ~= expected) then
        error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2);
    end
end

local function hasMessage(level, fragment)
    for _, Message in ipairs(Messages) do
        if (Message.level == level and Message.text:find(fragment, 1, true)) then
            return true;
        end
    end

    return false;
end

local function rollFrame(rollID, shown)
    local Frame = { rollID = rollID, shown = shown ~= false, hideCalls = 0, };

    function Frame:IsShown()
        return self.shown;
    end

    function Frame:Hide()
        self.shown = false;
        self.hideCalls = self.hideCalls + 1;
    end

    return Frame;
end

local function startMasterLooterSession()
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", };
    Monitor:start();
end

local function startRoll(rollID, Info)
    RollInfo[rollID] = Info;
    GL.Events:fire("START_LOOT_ROLL", rollID, 60000);
end

local function optInMessage(Responses, sessionID, coverage)
    GL.User.name = "Member";

    return {
        Sender = { isSelf = false, name = "Leader", },
        senderFqn = "Leader-Realm",
        content = { sessionID = sessionID or "s-guild", coverage = coverage or Mode:coverageFingerprint(), },
        respond = function (_, Content)
            table.insert(Responses, Content.state);
            Responses.Last = Content;
        end,
    };
end

local LEADER = { name = "Leader", realm = "Realm", fqn = "Leader-Realm", };

--[[ GroupLoot:hideRollFrame ]]

test("hideRollFrame removes only the frame of that roll, on the next frame, via the container", function ()
    local Removed = {};
    _G.GroupLootContainer = {};
    _G.GroupLootContainer_RemoveFrame = function (_, Frame) table.insert(Removed, Frame); end;
    _G.GroupLootFrame1 = rollFrame(7);
    _G.GroupLootFrame2 = rollFrame(8);

    GL.GroupLoot:hideRollFrame(8);
    equals(#Removed, 0, "removed before the next frame");
    advance(.02);
    equals(#Removed, 1, "frames removed");
    equals(Removed[1], _G.GroupLootFrame2, "removed frame");
end);

test("hideRollFrame falls back to Hide() and checks 4 frames when NUM_GROUP_LOOT_FRAMES is local (Retail)", function ()
    _G.GroupLootFrame4 = rollFrame(3);
    GL.GroupLoot:hideRollFrame(3);
    advance(.02);
    equals(_G.GroupLootFrame4.hideCalls, 1, "Hide calls on frame 4");
end);

test("hideRollFrame ignores hidden frames, missing frames and a nil rollID", function ()
    _G.GroupLootFrame1 = rollFrame(5, false);
    GL.GroupLoot:hideRollFrame(5);
    GL.GroupLoot:hideRollFrame(nil);
    advance(.02);
    equals(_G.GroupLootFrame1.hideCalls, 0, "Hide calls on a hidden frame");
end);

--[[ MASTER LOOTER AUTO ROLL ]]

test("The master looter Needs when Need is allowed and the frame gets hidden", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    _G.GroupLootFrame1 = rollFrame(11);
    startMasterLooterSession();
    startRoll(11, { need = true, greed = true, });
    equals(count("RollOnLoot"), 1, "RollOnLoot calls");
    equals(last("RollOnLoot")[2], 1, "roll type");
    advance(.02);
    equals(_G.GroupLootFrame1.hideCalls, 1, "Hide calls");
end);

test("Transmog beats Greed when Need isn't allowed (Retail hides Greed then)", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    startMasterLooterSession();
    startRoll(12, { need = false, greed = true, transmog = true, });
    equals(last("RollOnLoot")[2], 4, "roll type");
end);

test("Greed when only Greed is allowed", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    startMasterLooterSession();
    startRoll(13, { need = false, greed = true, });
    equals(last("RollOnLoot")[2], 2, "roll type");
end);

test("No roll when nothing is allowed, when the setting is off or when the item isn't covered", function ()
    startMasterLooterSession();
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    startRoll(14, { need = false, greed = false, });

    SettingValues["GargulMasterLoot.autoRoll"] = false;
    startRoll(15, { need = true, greed = true, });

    SettingValues["GargulMasterLoot.autoRoll"] = true;
    local onItemLoadDo = GL.onItemLoadDo;
    GL.onItemLoadDo = function (_, _, callback) callback({ quality = 2, classID = GL.LE_ITEM_CLASS_QUESTITEM, }); end;
    startRoll(16, { need = true, greed = true, });
    GL.onItemLoadDo = onItemLoadDo;

    equals(count("RollOnLoot"), 0, "RollOnLoot calls");
end);

test("No roll when the item finishes loading after the session ended", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    local Pending = {};
    local onItemLoadDo = GL.onItemLoadDo;
    GL.onItemLoadDo = function (_, _, callback) table.insert(Pending, callback); end;
    startMasterLooterSession();
    startRoll(17, { need = true, greed = true, });
    Monitor:stop();
    GL.onItemLoadDo = onItemLoadDo;

    for _, callback in ipairs(Pending) do
        callback({ quality = 2, });
    end

    equals(count("RollOnLoot"), 0, "RollOnLoot calls");
end);

test("Items below the loot threshold aren't covered", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    lootThreshold = 4;
    startMasterLooterSession();
    startRoll(18, { need = true, greed = true, });
    equals(count("RollOnLoot"), 0, "RollOnLoot calls");
end);

--[[ CONFIRM_LOOT_ROLL ]]

test("Only our own auto rolls are confirmed, and autoRolled reflects that", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    startMasterLooterSession();
    startRoll(21, { need = true, greed = true, });
    GL.Events:fire("CONFIRM_LOOT_ROLL", 21, 1);
    GL.Events:fire("CONFIRM_LOOT_ROLL", 99, 1);
    equals(count("ConfirmLootRoll"), 1, "ConfirmLootRoll calls");
    equals(last("ConfirmLootRoll")[1], 21, "confirmed rollID");
    equals(last("StaticPopup_Hide")[1], "CONFIRM_LOOT_ROLL", "hidden popup");
    equals(Monitor:autoRolled(21), true, "autoRolled(21)");
    equals(Monitor:autoRolled("21"), true, "autoRolled(\"21\")");
    equals(Monitor:autoRolled(99), false, "autoRolled(99)");
    Monitor:stop();
    equals(Monitor:autoRolled(21), false, "autoRolled after stop");
    equals(Listeners.GMLMonitorConfirmLootRollListener, nil, "confirm listener after stop");
end);

test("A finished roll is forgotten", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    startMasterLooterSession();
    startRoll(22, { need = true, greed = true, });
    equals(Monitor:autoRolled(22), true, "autoRolled while open");
    advance(66);
    equals(Monitor.AutoRolled[22], nil, "AutoRolled entry after the roll");
    equals(Monitor.running, true, "still running");
    Monitor:stop();
end);

--[[ LOOT METHOD SWITCH ]]

test("Assistants get told to ask the leader, no dialog", function ()
    GL.User.isLead = false;
    equals(Mode:start(), false, "start()");
    equals(count("PopupDialog"), 0, "dialogs");
    assert(hasMessage("warning", "Ask the group leader"), "missing warning");
end);

test("The leader's dialog names the threshold and what isn't covered, start() returns false", function ()
    equals(Mode:start(), false, "start()");
    equals(count("PopupDialog"), 1, "dialogs");

    local question = last("PopupDialog")[1].question;
    for _, fragment in ipairs({ "Uncommon or better", "quest items", "pets", }) do
        assert(question:find(fragment, 1, true), ("'%s' missing from: %s"):format(fragment, question));
    end
end);

test("Master loot also counts as not group loot and gets the dialog", function ()
    lootMethod = "master";
    Mode:start();
    equals(count("PopupDialog"), 1, "dialogs");
end);

test("Retail never offers a switch", function ()
    GL.isRetail = true;
    local offered = false;
    local Originals = { offerGroupLoot = Mode.offerGroupLoot, syncMembers = Mode.syncMembers, sendOptInRequest = Mode.sendOptInRequest, };
    Mode.offerGroupLoot = function () offered = true; return false; end;
    Mode.syncMembers = function () end;
    Mode.sendOptInRequest = function () end;
    Mode:start();

    for key, func in pairs(Originals) do
        Mode[key] = func;
    end

    equals(offered, false, "offered");
    assert(Mode.Check ~= nil, "the roster check didn't start");
    GL:cancelTimer("GML.Mode.Check");
end);

test("Yes switches to group loot and starts once the change went through", function ()
    local started = 0;
    local start = Mode.start;
    Mode:offerGroupLoot();
    Mode.start = function () started = started + 1; end;
    last("PopupDialog")[1].OnYes();
    equals(count("SetLootMethod"), 1, "SetLootMethod calls");
    equals(last("SetLootMethod")[1], "group", "method");

    lootMethod = "group";
    GL.Events:fire("PARTY_LOOT_METHOD_CHANGED");
    equals(Listeners.GMLModeLootMethodSwitchListener, nil, "listener after the event");
    advance(.9);
    equals(started, 0, "started before GetLootMethod caught up");
    advance(.2);
    equals(started, 1, "started");
    advance(10);
    equals(started, 1, "started after the old timeout");
    assert(not hasMessage("warning", "didn't change"), "the timeout warning fired anyway");
    Mode.start = start;
end);

test("No switch in combat", function ()
    inCombat = true;
    Mode:switchToGroupLootAndStart();
    equals(count("SetLootMethod"), 0, "SetLootMethod calls");
    assert(hasMessage("warning", "combat"), "missing combat warning");
    equals(Listeners.GMLModeLootMethodSwitchListener, nil, "listener");
end);

test("The event fires but the method didn't become group loot: warn, don't start", function ()
    local started = false;
    local start = Mode.start;
    Mode.start = function () started = true; end;
    Mode:switchToGroupLootAndStart();
    GL.Events:fire("PARTY_LOOT_METHOD_CHANGED");
    advance(1.1);
    Mode.start = start;
    equals(started, false, "started");
    assert(hasMessage("warning", "didn't change"), "missing warning");
end);

test("No event at all: warn after 5 seconds and stop listening", function ()
    Mode:switchToGroupLootAndStart();
    advance(4.9);
    assert(not hasMessage("warning", "didn't change"), "warned too early");
    advance(.2);
    assert(hasMessage("warning", "didn't change"), "missing warning");
    equals(Listeners.GMLModeLootMethodSwitchListener, nil, "listener");
end);

--[[ GUILD CHECK ]]

test("A nearby master looter in our guild is recognised without the guild roster", function ()
    GuildByUnit.player = { name = "Pals", };
    GuildByUnit.Leader = { name = "Pals", };
    equals(Mode:inOurGuild(LEADER), true, "inOurGuild");
end);

test("A same-named guild on another realm, or another guild, doesn't count", function ()
    GuildByUnit.player = { name = "Pals", };
    GuildByUnit.Leader = { name = "Pals", realm = "OtherRealm", };
    equals(Mode:inOurGuild(LEADER), false, "same name, other realm");
    GuildByUnit.Leader = { name = "Rivals", };
    equals(Mode:inOurGuild(LEADER), false, "other guild");
end);

test("Cross-realm members are looked up by their full name", function ()
    GuildByUnit.player = { name = "Pals", };
    GuildByUnit["Leader-Other"] = { name = "Pals", };
    equals(Mode:inOurGuild({ name = "Leader", realm = "Other", fqn = "Leader-Other", }), true, "inOurGuild");
end);

test("Out of range falls back to the guild roster", function ()
    GuildByUnit.player = { name = "Pals", };
    GL.User.Guild = { name = "Pals", };
    GuildRoster = { "Leader-Realm", };
    equals(Mode:inOurGuild(LEADER), true, "in the roster");
    GuildRoster = { "Someone-Realm", };
    GL.User.guildMembersCachedAt = 0;
    equals(Mode:inOurGuild(LEADER), false, "not in the roster");
end);

test("Not being in a guild ourselves is always false", function ()
    GuildByUnit.Leader = { name = "Pals", };
    GuildRoster = { "Leader-Realm", };
    equals(Mode:inOurGuild(LEADER), false, "inOurGuild");
end);

test("An empty guild roster isn't cached, so it's read again once it loaded", function ()
    GL.User.Guild = { name = "Pals", };
    equals(GL.User:playerIsGuildMember("Leader-Realm"), false, "before the roster loaded");
    GuildRoster = { "Leader-Realm", };
    equals(GL.User:playerIsGuildMember("Leader-Realm"), true, "after the roster loaded");
end);

--[[ AUTO ACCEPT FROM GUILD ]]

test("Auto accepts when the setting is on and the master looter is in our guild", function ()
    SettingValues["GargulMasterLoot.autoAcceptFromGuild"] = true;
    GuildByUnit.player = { name = "Pals", };
    GuildByUnit.Leader = { name = "Pals", };
    local Responses = {};
    Mode:onOptInRequest(optInMessage(Responses));
    equals(count("OptIn"), 0, "opt-in dialogs");
    equals(Responses[#Responses], "accepted", "last response");
    equals(Mode.Session and Mode.Session.sessionID, "s-guild", "session");
    equals(count("ClientStart"), 1, "client starts");
    assert(hasMessage("message", "Opted in automatically"), "missing notice");
    GL:cancelTimer("GML.Mode.Unconfirmed");
end);

test("Still asks when the master looter isn't in our guild, or the setting is off", function ()
    SettingValues["GargulMasterLoot.autoAcceptFromGuild"] = true;
    GuildByUnit.player = { name = "Pals", };
    GuildByUnit.Leader = { name = "Rivals", };
    Mode:onOptInRequest(optInMessage({}));
    Mode.PendingOptIns = {};

    SettingValues["GargulMasterLoot.autoAcceptFromGuild"] = false;
    GuildByUnit.Leader = { name = "Pals", };
    Mode:onOptInRequest(optInMessage({}));

    equals(count("OptIn"), 2, "opt-in dialogs");
    equals(Mode.Session, nil, "session");
end);

test("The opt-in dialog is told whether the master looter is in our guild", function ()
    GuildByUnit.player = { name = "Pals", };
    GuildByUnit.Leader = { name = "Pals", };
    Mode:onOptInRequest(optInMessage({}));
    equals(last("OptIn")[1].masterLooterInGuild, true, "in our guild");

    Mode.PendingOptIns = {};
    GuildByUnit.Leader = { name = "Rivals", };
    Mode:onOptInRequest(optInMessage({}));
    equals(last("OptIn")[1].masterLooterInGuild, false, "outside our guild");
end);

--[[ OPT-IN DIALOG ]]

local function showOptIn(masterLooterInGuild)
    local Answers = {};
    OptInDialog:show({ sessionID = "s" .. now, masterLooter = "Leader", masterLooterInGuild = masterLooterInGuild, }, function (accepted)
        table.insert(Answers, accepted);
    end);

    return last("DialogShow")[1], Answers;
end

test("No guild checkbox when the master looter isn't in our guild", function ()
    local Dialog, Answers = showOptIn(false);
    equals(Dialog.GuildOption.visible, false, "checkbox shown");
    Dialog.Yes:click();
    equals(Answers[1], true, "answer");
    equals(Dialog:IsShown(), false, "dialog shown");
    equals(count("SettingsSet"), 0, "settings changed");
end);

test("The guild checkbox shows unticked, Accept without ticking it changes nothing", function ()
    local Dialog, Answers = showOptIn(true);
    equals(Dialog.GuildOption.visible, true, "checkbox shown");
    equals(Dialog.GuildOption:isChecked(), false, "ticked");
    Dialog.Yes:click();
    equals(Answers[1], true, "answer");
    equals(count("SettingsSet"), 0, "settings changed");
end);

test("Ticking the guild checkbox and accepting turns on auto accept", function ()
    local Dialog, Answers = showOptIn(true);
    Dialog.GuildOption:checked(true);
    Dialog.Yes:click();
    equals(Answers[1], true, "answer");
    equals(SettingValues["GargulMasterLoot.autoAcceptFromGuild"], true, "setting");
end);

test("Declining never turns on auto accept, even when ticked", function ()
    local Dialog, Answers = showOptIn(true);
    Dialog.GuildOption:checked(true);
    Dialog.No:click();
    equals(Answers[1], false, "answer");
    equals(count("SettingsSet"), 0, "settings changed");
end);

test("The guild checkbox is unticked again the next time", function ()
    local Dialog = showOptIn(true);
    Dialog.GuildOption:checked(true);
    Dialog.No:click();
    local NextDialog = showOptIn(true);
    equals(NextDialog.GuildOption:isChecked(), false, "ticked");
    NextDialog.No:click();
end);

test("Accepting through the dialog still works", function ()
    local Responses = {};
    Mode:onOptInRequest(optInMessage(Responses));
    last("OptIn")[2](true);
    equals(Responses[#Responses], "accepted", "last response");
    equals(Mode.Session and Mode.Session.sessionID, "s-guild", "session");
    GL:cancelTimer("GML.Mode.Unconfirmed");
end);

--[[ GL.SetLootMethod ]]

test("SetLootMethod in combat waits for combat to end, then applies once", function ()
    inCombat = true;
    GL.SetLootMethod("group");
    equals(count("SetLootMethod"), 0, "calls in combat");
    inCombat = false;
    GL.Events:fire("PLAYER_REGEN_ENABLED");
    equals(count("SetLootMethod"), 1, "calls after combat");
    equals(last("SetLootMethod")[1], "group", "method");
    GL.Events:fire("PLAYER_REGEN_ENABLED");
    equals(count("SetLootMethod"), 1, "calls after a second combat");
end);

test("SetLootMethod out of combat applies right away", function ()
    GL.SetLootMethod("group");
    equals(count("SetLootMethod"), 1, "calls");
end);

--[[ HELPERS FOR SESSIONS ]]

local ITEM_LINK = "|cff1eff00|Hitem:25::::::::|h[Item]|h|r";

--- { "Name", "Realm"?, leader = true?, assist = true? } per member
local function setGroup(Members)
    Group = {};

    for _, Member in ipairs(Members) do
        local name, realm = Member[1], Member[2] or "Realm";

        table.insert(Group, {
            name = name,
            realm = realm,
            fqn = name .. "-" .. realm,
            isLeader = Member.leader == true,
            hasAssist = Member.leader == true or Member.assist == true,
            classFile = Member.class,
            classUnknown = Member.classUnknown,
            online = Member.online ~= false,
        });
    end
end

local function sentOf(action)
    local Found = {};
    for _, Message in ipairs(Sent) do
        if (Message.action == action) then
            table.insert(Found, Message);
        end
    end

    return Found;
end

local function callsOf(name)
    local Found = {};
    for _, Call in ipairs(Calls) do
        if (Call.name == name) then
            table.insert(Found, Call.args);
        end
    end

    return Found;
end

local function countMessages(level, fragment)
    local total = 0;
    for _, Message in ipairs(Messages) do
        if (Message.level == level and Message.text:find(fragment, 1, true)) then
            total = total + 1;
        end
    end

    return total;
end

local function containsLine(Lines, fragment)
    for _, line in ipairs(Lines) do
        if (line:find(fragment, 1, true)) then
            return true;
        end
    end

    return false;
end

--- We (Leader) run a session and everyone in the group opted in
local function activeMasterLooterSession(Names)
    local Members = { { "Leader", leader = true, }, };
    for _, Member in ipairs(Names) do
        table.insert(Members, type(Member) == "table" and Member or { Member, });
    end

    setGroup(Members);
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", };
    GL.User.isPseudoMasterLooter = true;
    Mode.Members = {};
    Mode:syncMembers(Mode.Members);

    -- Roll tests run past the heartbeat timeout, keep heartbeat warnings out of them
    for _, Entry in pairs(Mode.Members) do
        Entry.status = "accepted";
        Entry.graceUntil = now + 10000;
    end

    Monitor:start();
end

local function response(senderFqn, content)
    return {
        Sender = { isSelf = false, name = (senderFqn:gsub("%-.*$", "")), },
        senderFqn = senderFqn,
        content = content,
        version = "9.9.9",
    };
end

local function requestFrom(senderFqn, sessionID, Responses)
    local Message = optInMessage(Responses, sessionID);
    Message.Sender.name = (senderFqn:gsub("%-.*$", ""));
    Message.senderFqn = senderFqn;

    return Message;
end

local function chatLoot(format, ...)
    GL.Events:fire("CHAT_MSG_LOOT", format:format(...));
end

--[[ IDENTITY ]]

test("Same names on different realms are different players, a missing realm means ours", function ()
    equals(Mode.identity("Bob"), Mode.identity("Bob-Realm"), "same realm");
    assert(Mode.identity("Bob") ~= Mode.identity("Bob-Other"), "other realm got the same identity");

    setGroup({ { "Leader", leader = true, }, { "Bob", }, { "Bob", "Other", }, });
    local Members = {};
    Mode:syncMembers(Members);

    local total = 0;
    for _ in pairs(Members) do
        total = total + 1;
    end

    equals(total, 2, "members");
    equals(Members[Mode.identity("Bob-Other")].fqn, "Bob-Other", "cross-realm Bob");
end);

test("A master looter with our name on another realm isn't us", function ()
    setGroup({ { "Leader", leader = true, }, { "Bob", }, { "Bob", "Other", assist = true, }, });
    GL.User.name = "Bob";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Bob", masterLooterFqn = "Bob-Other", };
    equals(Mode:isMasterLooter(), false, "isMasterLooter");
    equals(Mode:masterLooterMember().fqn, "Bob-Other", "master looter");
end);

--[[ ONE SESSION PER GROUP ]]

test("A client in a session refuses another one without a dialog and names its master looter", function ()
    setGroup({ { "Leader", leader = true, }, { "Member", }, { "Other", assist = true, }, });
    Mode.Session = { active = true, confirmed = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", };
    local Responses = {};
    Mode:onOptInRequest(requestFrom("Other-Realm", "s2", Responses));
    equals(Responses[1], "busy", "response");
    equals(Responses.Last.masterLooter, "Leader", "master looter in the response");
    equals(count("OptIn"), 0, "dialogs");
    equals(Mode.Session.sessionID, "s1", "session");
end);

test("A new session from our own master looter replaces the one whose end we missed", function ()
    setGroup({ { "Leader", leader = true, }, { "Member", }, });
    Mode.Session = { active = true, confirmed = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", };
    local Responses = {};
    Mode:onOptInRequest(requestFrom("Leader-Realm", "s2", Responses));
    equals(Responses[1], "prompted", "response");
    equals(Mode.Session, nil, "old session");
    equals(count("OptIn"), 1, "dialogs");
    assert(hasMessage("warning", "The master looter started a new session"), "missing warning");
end);

test("The master looter refuses too and is warned once that someone tried", function ()
    activeMasterLooterSession({ "Member", });
    setGroup({ { "Leader", leader = true, }, { "Member", }, { "Other", assist = true, }, });
    local Responses = {};
    local Message = requestFrom("Other-Realm", "s2", Responses);
    GL.User.name = "Leader";
    Mode:onOptInRequest(Message);
    Mode:onOptInRequest(Message);
    equals(Responses[1], "busy", "response");
    equals(Responses.Last.masterLooter, "Leader", "master looter in the response");
    equals(countMessages("warning", "Other tried to start"), 1, "warnings");
    equals(Mode.Session.sessionID, "s1", "session");
    Monitor:stop();
end);

test("A running roster check refuses other requests as well", function ()
    setGroup({ { "Leader", leader = true, }, { "Other", assist = true, }, });
    Mode.Check = { sessionID = "c1", startedAt = now, Members = {}, };
    local Responses = {};
    local Message = requestFrom("Other-Realm", "s2", Responses);
    GL.User.name = "Leader";
    Mode:onOptInRequest(Message);
    equals(Responses[1], "busy", "response");
    equals(Responses.Last.masterLooter, "Leader", "master looter in the response");
end);

test("Starting is cancelled when someone is already in a session, the starter learns who runs it", function ()
    lootMethod = "group";
    Mode:start();
    local Request = sentOf("gmlOptInRequest")[1];
    Request.onResponse(response("Member-Realm", { sessionID = Mode.Check.sessionID, state = "busy", masterLooter = "Other|cffff0000", }));
    equals(Mode.Check, nil, "check");
    assert(hasMessage("warning", "Other is already running Gargul Master Loot, they have to stop it first"), "missing warning");
    equals(#sentOf("gmlEnd"), 1, "end messages releasing armed players");
end);

test("Starting while you're in someone else's session warns instead", function ()
    lootMethod = "group";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Member", masterLooterFqn = "Member-Realm", };
    equals(Mode:start(), false, "start()");
    assert(hasMessage("warning", "Member is already running Gargul Master Loot"), "missing warning");
    equals(Mode.Check, nil, "check");
end);

test("Accepting a second dialog after joining a session keeps the first session", function ()
    local First, Second = {}, {};
    Mode:onOptInRequest(optInMessage(First, "s1"));
    Mode:onOptInRequest(optInMessage(Second, "s2"));

    local Dialogs = callsOf("OptIn");
    equals(#Dialogs, 2, "dialogs");
    Dialogs[1][2](true);
    Dialogs[2][2](true);

    equals(First[#First], "accepted", "first response");
    equals(Second[#Second], "busy", "second response");
    equals(Mode.Session.sessionID, "s1", "session");
    assert(hasMessage("warning", "You're already in Leader's"), "missing warning");
    GL:cancelTimer("GML.Mode.Unconfirmed");
end);

--[[ COVERAGE ]]

test("A request that covers different items is refused without a dialog, with one warning", function ()
    local Responses = {};
    Mode:onOptInRequest(optInMessage(Responses, "s1", "other"));
    Mode:onOptInRequest(optInMessage(Responses, "s1", "other"));
    equals(Responses[1], "mismatch", "response");
    equals(count("OptIn"), 0, "dialogs");
    equals(countMessages("warning", "covers different items"), 1, "warnings");
end);

test("Players that cover different items (or don't say) can't be ready", function ()
    lootMethod = "group";
    Mode:start();
    local Request = sentOf("gmlOptInRequest")[1];
    equals(Request.content.coverage, Mode:coverageFingerprint(), "coverage in the request");

    Request.onResponse(response("Member-Realm", { sessionID = Mode.Check.sessionID, state = "accepted", }));
    equals(Mode.Check.Members["member-realm"].status, "mismatch", "without coverage");

    Request.onResponse(response("Member-Realm", { sessionID = Mode.Check.sessionID, state = "accepted", coverage = Mode:coverageFingerprint(), }));
    advance(1.1);
    equals(Mode:isActive(), true, "active once the coverage matches");
    Monitor:stop();
end);

test("The coverage fingerprint changes with the item lists", function ()
    local before = Mode:coverageFingerprint();
    table.insert(GL.Data.Constants.TradableItems, 4);
    Mode._coverageFingerprint = nil;
    local after = Mode:coverageFingerprint();
    table.remove(GL.Data.Constants.TradableItems);
    Mode._coverageFingerprint = nil;

    assert(before ~= after, "fingerprint didn't change");
    equals(Mode:coverageFingerprint(), before, "fingerprint after restoring");
end);

--[[ MISSING PASSES ]]

test("Only players near us when the roll started are expected to pass", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    activeMasterLooterSession({ "Near", "Away", });
    Invisible = { Away = true, };
    startRoll(31, { need = true, });
    Invisible = { Near = true, };
    advance(66);

    local Violations = callsOf("Violation");
    equals(#Violations, 1, "violations");
    equals(Violations[1][1].name, "Near", "flagged player");
    Monitor:stop();
end);

test("A roll instead of a pass is flagged and announced when that's enabled", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    SettingValues["GargulMasterLoot.announceViolations"] = true;
    activeMasterLooterSession({ "Good", "Bad", });
    startRoll(32, { need = true, });
    chatLoot(_G.LOOT_ROLL_PASSED, "Good", ITEM_LINK);
    chatLoot(_G.LOOT_ROLL_NEED, "Bad", ITEM_LINK);
    advance(66);

    local Violations = callsOf("Violation");
    equals(#Violations, 1, "violations");
    equals(Violations[1][1].name, "Bad", "flagged player");
    equals(Violations[1][1].kind, "roll", "kind");

    local Chat = callsOf("ChatMessage");
    equals(#Chat, 1, "chat messages");
    assert(Chat[1][1]:find("Bad rolled Need on", 1, true), "chat: " .. tostring(Chat[1][1]));
    equals(Chat[1][2], "GROUP", "chat type");
    Monitor:stop();
end);

test("Rolls aren't announced by default", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    activeMasterLooterSession({ "Bad", });
    startRoll(33, { need = true, });
    chatLoot(_G.LOOT_ROLL_NEED, "Bad", ITEM_LINK);
    equals(count("Violation"), 1, "violations");
    equals(count("ChatMessage"), 0, "chat messages");
    Monitor:stop();
end);

test("Most of the group without a seen pass is one warning, not one per player", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    activeMasterLooterSession({ "A", "B", "C", "D", });
    startRoll(34, { need = true, });
    advance(66);

    local Violations = callsOf("Violation");
    equals(#Violations, 1, "violations");
    equals(Violations[1][1].kind, "unverified", "kind");
    equals(Violations[1][1].name, "4 players:", "name");
    assert(hasMessage("message", "from A, B, C, D"), "missing names in chat");
    Monitor:stop();
end);

test("A few missing passes are still reported per player", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    activeMasterLooterSession({ "A", "B", "C", "D", "E", "F", });
    startRoll(35, { need = true, });

    for _, name in ipairs({ "A", "B", "C", "D", }) do
        chatLoot(_G.LOOT_ROLL_PASSED, name, ITEM_LINK);
    end

    advance(66);

    local Names = {};
    for _, Violation in ipairs(callsOf("Violation")) do
        equals(Violation[1].kind, "missing", "kind");
        table.insert(Names, Violation[1].name);
    end

    table.sort(Names);
    equals(table.concat(Names, ","), "E,F", "flagged players");
    Monitor:stop();
end);

--[[ AUTO ROLL OFF ]]

test("With auto roll off the master looter is reminded before the roll ends", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = false;
    activeMasterLooterSession({ "A", });
    startRoll(36, { need = true, });
    advance(44);
    assert(not hasMessage("warning", "roll on"), "reminded too early");
    advance(2);
    assert(hasMessage("warning", "roll on"), "missing reminder");
    equals(count("PlaySound"), 1, "sounds");
    equals(count("RollOnLoot"), 0, "RollOnLoot calls");
    Monitor:stop();
end);

test("No reminder once we rolled, passing ourselves gets a warning instead", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = false;
    activeMasterLooterSession({ "A", });
    startRoll(37, { need = true, });
    chatLoot(_G.LOOT_ROLL_NEED_SELF, ITEM_LINK);
    advance(50);
    assert(not hasMessage("warning", "roll on"), "reminded after rolling");

    startRoll(38, { need = true, });
    chatLoot(_G.LOOT_ROLL_PASSED_SELF, ITEM_LINK);
    assert(hasMessage("warning", "you passed on"), "missing pass warning");
    advance(50);
    assert(not hasMessage("warning", "roll on"), "reminded after passing");
    Monitor:stop();
end);

test("Starting a session with auto roll off warns about it", function ()
    lootMethod = "group";
    Mode:start();
    local Request = sentOf("gmlOptInRequest")[1];
    Request.onResponse(response("Member-Realm", { sessionID = Mode.Check.sessionID, state = "accepted", coverage = Mode:coverageFingerprint(), }));
    advance(1.1);
    assert(hasMessage("warning", "auto roll is off"), "missing warning");
    Monitor:stop();
end);

--[[ BAG SPACE ]]

test("Low bag space is a warning once a minute, full bags one every roll (at most every 10 seconds)", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    activeMasterLooterSession({ "A", });
    freeBagSlots = 3;
    startRoll(41, { need = true, });
    startRoll(42, { need = true, });
    equals(countMessages("warning", "only 3 free bag slots"), 1, "low space warnings");

    freeBagSlots = 0;
    startRoll(43, { need = true, });
    startRoll(44, { need = true, });
    equals(countMessages("warning", "your bags are full"), 1, "full bag warnings");
    advance(11);
    startRoll(45, { need = true, });
    equals(countMessages("warning", "your bags are full"), 2, "full bag warnings after 10 seconds");
    Monitor:stop();
end);

--[[ TEXT FROM OTHER PLAYERS ]]

test("Text from other players loses escape sequences, newlines and excess length", function ()
    equals(Mode.cleanText("|cffff0000Red|r |Hitem:1|h[Link]|h |TInterface\\x:0|t\nok"), "Red [Link]  ok", "cleaned");
    equals(Mode.cleanText(("x"):rep(200), 10), ("x"):rep(10) .. "...", "capped");
    equals(Mode.cleanText("|||"), nil, "nothing left");
    equals(Mode.cleanText(5), nil, "not a string");
end);

test("The reason in an end message is cleaned up", function ()
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", };
    GL.User.name = "Member";
    Mode:onEnd({
        Sender = { isSelf = false, name = "Leader", },
        senderFqn = "Leader-Realm",
        content = { sessionID = "s1", reason = "|cffff0000Bye|r\nnow", },
    });
    equals(Mode.Session, nil, "session");
    assert(hasMessage("warning", "ended: Bye now"), "missing cleaned reason");
end);

test("Tamper reasons from clients are cleaned up", function ()
    activeMasterLooterSession({ "A", });
    Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = false, reason = "|cffff0000Bad|r", }));
    equals(Mode.Members["a-realm"].tamperReason, "Bad", "tamper reason");
    Monitor:stop();
end);

--[[ REMOVE THEM ]]

test("Remove them leaves players who are still answering alone and asks first", function ()
    setGroup({ { "Leader", leader = true, }, { "Slow", }, { "Nope", }, { "Old", }, });
    lootMethod = "group";
    Mode:start();
    local Check = Mode.Check;
    Check.Members["slow-realm"].status = "prompted";
    Check.Members["nope-realm"].status = "declined";

    Mode:removeNotReady(Check);
    local Dialog = last("PopupDialog")[1];
    assert(Dialog.question:find("Nope", 1, true) and Dialog.question:find("Old", 1, true), "question: " .. Dialog.question);
    assert(not Dialog.question:find("Slow", 1, true), "asks to remove a player that's still answering");
    equals(count("UninviteUnit"), 0, "removed before confirming");

    Dialog.OnYes();
    equals(count("UninviteUnit"), 2, "removed players");
    GL:cancelTimer("GML.Mode.Check");
end);

test("An assistant in a party can't remove anyone and gets told", function ()
    GL.User.isLead = false;
    Mode:removeNotReady({ Members = {}, startedAt = now, });
    assert(hasMessage("warning", "Only the group leader"), "missing warning");
    equals(count("PopupDialog"), 0, "dialogs");
end);

test("Nothing to remove when everyone left is still answering", function ()
    setGroup({ { "Leader", leader = true, }, { "Slow", }, });
    lootMethod = "group";
    Mode:start();
    Mode.Check.Members["slow-realm"].status = "prompted";
    Mode:removeNotReady(Mode.Check);
    equals(count("PopupDialog"), 0, "dialogs");
    assert(hasMessage("message", "still answering"), "missing message");
    GL:cancelTimer("GML.Mode.Check");
end);

--[[ STATUS ]]

test("The master looter's status shows bag space and lists problems first", function ()
    activeMasterLooterSession({ "A", "B", });
    Mode.Members["b-realm"].tamperReason = "RollOnLoot was replaced";
    local Lines = Mode:statusLines();

    equals(Lines[1], "Active, you're the master looter", "first line");
    assert(containsLine(Lines, "Free bag slots: 20"), "missing bag space");
    assert(containsLine(Lines, "1 of 2 players protected"), "missing summary");

    local firstMember;
    for _, line in ipairs(Lines) do
        if (line:find("|c00", 1, true) and (line:find("A|r", 1, true) or line:find("B|r", 1, true))) then
            firstMember = line;
            break;
        end
    end

    assert(firstMember and firstMember:find("B|r auto-pass problem", 1, true), "first member line: " .. tostring(firstMember));
    Monitor:stop();
end);

test("The status keeps the member list apart so the settings can box it", function ()
    activeMasterLooterSession({ "A", "B", });
    local Lines, MemberLines = Mode:status();

    assert(containsLine(Lines, "2 of 2 players protected"), "missing summary");
    assert(not containsLine(Lines, "A|r"), "member line in the status");
    equals(#MemberLines, 2, "member lines");
    Monitor:stop();
end);

test("A client's status names the master looter and counts passes, the first pass is explained once", function ()
    GL.User.name = "Member";
    Mode.Session = { active = true, confirmed = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", passes = 0, };
    Client:countPass("[A]");
    Client:countPass("[B]");
    equals(countMessages("message", "passed on [A] for you, Leader is the master looter"), 1, "first pass messages");
    equals(countMessages("message", "[B]"), 0, "second pass messages");

    local Lines = Mode:statusLines();
    assert(containsLine(Lines, "the master looter is "), "missing master looter");
    assert(containsLine(Lines, "Leader"), "missing master looter name");
    assert(containsLine(Lines, "passed on for you: 2"), "missing pass count");
end);

test("Status without a session says so", function ()
    Mode:printStatus();
    assert(hasMessage("message", "not active"), "missing status");
end);

--[[ ACTIONS PER QUALITY ]]

local function setAction(quality, action)
    SettingValues["GargulMasterLoot.QualityActions." .. quality] = action;
end

--- Run func with every item loading as the given details
local function withItem(Details, func)
    local onItemLoadDo = GL.onItemLoadDo;
    GL.onItemLoadDo = function (_, _, callback) callback(Details); end;

    local ok, err = pcall(func);
    GL.onItemLoadDo = onItemLoadDo;

    if (not ok) then
        error(err, 0);
    end
end

--- We're Member in Leader's session, with these actions
local function asOfflineClient(Actions)
    setGroup({ { "Leader", leader = true, }, { "Member", }, });
    GL.User.name = "Member";
    Mode.Session = {
        active = true,
        confirmed = true,
        sessionID = "s1",
        masterLooter = "Leader",
        masterLooterFqn = "Leader-Realm",
        passes = 0,
        Actions = Actions,
    };

    local integrity = Client.integrity;
    Client.integrity = function () return true; end;
    Client:start();

    return function ()
        Client:stop();
        Client.integrity = integrity;
    end;
end

local function assignMessage(senderFqn, rollID, winner)
    return response(senderFqn, { sessionID = "s1", rollID = rollID, itemLink = ITEM_LINK, winner = winner, });
end

test("Each quality gets the master looter's action, unknown or missing actions fall back to Self", function ()
    lootThreshold = 0;
    setAction("poor", "random");
    setAction("rare", "assign");
    setAction("uncommon", "bogus");
    equals(Mode:itemAction({ quality = 0, }, 25), "random", "poor");
    equals(Mode:itemAction({ quality = 3, }, 25), "assign", "rare");
    equals(Mode:itemAction({ quality = 2, }, 25), "self", "unknown action");
    equals(Mode:itemAction({ quality = 1, }, 25), "self", "no action");
end);

test("Legendary and untradable items without a rule are assigned, quest items and items below the threshold aren't covered", function ()
    setAction("epic", "random");
    equals(Mode:itemAction({ quality = 4, untradable = true, }, 25), "assign", "untradable epic");
    equals(Mode:itemAction({ quality = 5, }, 25), "assign", "legendary");
    equals(Mode:itemAction({ quality = 2, classID = GL.LE_ITEM_CLASS_QUESTITEM, }, 25), nil, "quest item");
    equals(Mode:itemAction({ quality = 1, }, 25), nil, "below the threshold");
end);

test("Recipes get their own action whatever their quality, untradable ones are assigned", function ()
    local isItemPassable = GL.PackMule.isItemPassable;
    local Contexts = {};
    GL.PackMule.isItemPassable = function (_, Details, _, context)
        table.insert(Contexts, context);
        return Details.untradable ~= true;
    end;

    setAction("uncommon", "random");
    equals(Mode:itemAction({ quality = 2, classID = GL.LE_ITEM_CLASS_RECIPE, }, 25), "assign", "recipe without an action");
    equals(Contexts[1], "master", "context used for recipes");

    setAction("recipe", "self");
    equals(Mode:itemAction({ quality = 2, classID = GL.LE_ITEM_CLASS_RECIPE, }, 25), "self", "recipe set to self");
    equals(Mode:itemAction({ quality = 2, classID = GL.LE_ITEM_CLASS_RECIPE, untradable = true, }, 25), "assign", "untradable recipe");
    equals(Mode:itemAction({ quality = 2, }, 25), "random", "other uncommon item");
    equals(Contexts[#Contexts], "gml", "context used for other items");

    GL.PackMule.isItemPassable = isItemPassable;
end);

test("Clients use the actions the master looter sent, not their own settings", function ()
    setAction("uncommon", "assign");
    GL.User.name = "Member";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", Actions = { uncommon = "random", }, };
    equals(Mode:itemAction({ quality = 2, }, 25), "random", "client");
    Mode.Session.Actions = nil;
    equals(Mode:itemAction({ quality = 2, }, 25), "self", "client without actions");
end);

test("The opt-in request carries the actions", function ()
    setAction("rare", "assign");
    lootMethod = "group";
    Mode:start();
    equals(sentOf("gmlOptInRequest")[1].content.actions.rare, "assign", "rare in the request");
    GL:cancelTimer("GML.Mode.Check");
end);

test("Accepting stores the actions we know and drops the rest", function ()
    local Message = optInMessage({}, "s-actions");
    Message.content.actions = { rare = "assign", epic = "bogus", legendary = "random", };
    Mode:onOptInRequest(Message);
    last("OptIn")[2](true);
    equals(Mode.Session.Actions.rare, "assign", "rare");
    equals(Mode.Session.Actions.epic, nil, "unknown action");
    equals(Mode.Session.Actions.legendary, nil, "unknown quality");
    GL:cancelTimer("GML.Mode.Unconfirmed");
end);

test("Changing an action mid-session tells everyone a second later, only when we're the master looter", function ()
    Mode._initialized = false;
    Mode:_init();
    activeMasterLooterSession({ "A", });
    setAction("rare", "random");
    GL.Events:fire("GL.SETTING_CHANGED", "GargulMasterLoot.QualityActions.rare", "random");
    GL.Events:fire("GL.SETTING_CHANGED", "GargulMasterLoot.autoRoll", true);
    advance(.9);
    equals(#sentOf("gmlActions"), 0, "sent right away");
    advance(.2);
    equals(#sentOf("gmlActions"), 1, "sent");
    equals(sentOf("gmlActions")[1].content.actions.rare, "random", "rare");
    Monitor:stop();

    Mode.Session.masterLooter, Mode.Session.masterLooterFqn = "Member", "Member-Realm";
    GL.Events:fire("GL.SETTING_CHANGED", "GargulMasterLoot.QualityActions.rare", "self");
    advance(2);
    equals(#sentOf("gmlActions"), 1, "sent by someone that isn't the master looter");
end);

test("Clients only take new actions from their master looter", function ()
    setGroup({ { "Leader", leader = true, }, { "Member", }, { "Other", assist = true, }, });
    GL.User.name = "Member";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", Actions = { rare = "assign", }, };
    Mode:onActions(response("Other-Realm", { sessionID = "s1", actions = { rare = "random", }, }));
    equals(Mode.Session.Actions.rare, "assign", "after someone else");
    Mode:onActions(response("Leader-Realm", { sessionID = "s1", actions = { rare = "random", }, }));
    equals(Mode.Session.Actions.rare, "random", "after the master looter");
end);

test("A client that resyncs picks up the current actions", function ()
    local cleanup = asOfflineClient({ rare = "assign", });
    Client:requestSync();
    sentOf("gmlSyncRequest")[1].onResponse({ content = { sessionID = "s1", active = true, coverage = Mode:coverageFingerprint(), actions = { rare = "random", }, }, });
    equals(Mode.Session.Actions.rare, "random", "rare");
    cleanup();
end);

test("A client that comes back covering other items than the master looter leaves", function ()
    for _, coverage in ipairs({ "other", false, }) do
        local cleanup = asOfflineClient({ rare = "assign", });
        Client:requestSync();
        local Sent = sentOf("gmlSyncRequest");
        Sent[#Sent].onResponse({ content = { sessionID = "s1", active = true, coverage = coverage or nil, actions = { rare = "random", }, }, });
        equals(Mode.Session, nil, "session with coverage " .. tostring(coverage));
        cleanup();
    end
end);

test("The master looter's sync response says what's covered", function ()
    activeMasterLooterSession({ "A", });
    local Responded;
    local Request = response("A-Realm", { sessionID = "s1", });
    Request.respond = function (_, content) Responded = content; end;
    Mode:onSyncRequest(Request);
    equals(Responded.coverage, Mode:coverageFingerprint(), "coverage");
    Monitor:stop();
end);

--[[ ITEM RULES ]]

local function setItemRules(Rules)
    SettingValues["GargulMasterLoot.ItemRules"] = Rules;
end

--- Run func with a Gargul Master Loot constant set to value
local function withConfig(key, value, func)
    local Config = GL.Data.Constants.GargulMasterLoot;
    local original = Config[key];
    Config[key] = value;

    local ok, err = pcall(func);
    Config[key] = original;

    if (not ok) then
        error(err, 0);
    end
end

test("An item rule beats the quality and Recipes actions, also for legendary and untradable items, and does nothing below the threshold", function ()
    setAction("uncommon", "assign");
    setAction("recipe", "assign");
    setItemRules({ [25] = "random", [26] = "self", });
    equals(Mode:itemAction({ quality = 2, }, 25), "random", "rule over the quality action");
    equals(Mode:itemAction({ quality = 2, }, "25"), "random", "item ID as a string");
    equals(Mode:itemAction({ quality = 2, classID = GL.LE_ITEM_CLASS_RECIPE, }, 26), "self", "rule over the Recipes action");
    equals(Mode:itemAction({ quality = 2, }, 27), "assign", "item without a rule");
    equals(Mode:itemAction({ quality = 5, }, 25), "random", "legendary");
    equals(Mode:itemAction({ quality = 5, }, 27), "assign", "legendary without a rule");
    equals(Mode:itemAction({ quality = 2, untradable = true, }, 26), "self", "untradable");
    equals(Mode:itemAction({ quality = 2, untradable = true, }, 27), "assign", "untradable without a rule");
    equals(Mode:itemAction({ quality = 2, classID = GL.LE_ITEM_CLASS_QUESTITEM, }, 25), nil, "quest item");
    equals(Mode:itemAction({ quality = 1, }, 25), nil, "below the threshold");

    setItemRules({ [25] = Mode.playersAction("!Bob"), });
    local action, players = Mode:itemAction({ quality = 5, }, 25);
    equals(action, "assign", "legendary for specific players");
    equals(players, "!Bob", "players of the legendary");
end);

test("Clients follow the master looter's item rule for a legendary", function ()
    setItemRules({ [25] = "random", });
    GL.User.name = "Member";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", ItemRules = { [25] = "self", }, };
    equals(Mode:itemAction({ quality = 5, }, 25), "self", "with a rule");
    equals(Mode:itemAction({ quality = 5, }, 26), "assign", "without a rule");
end);

test("An item rule covers other items with the same name, a rule of their own comes first", function ()
    local GetItemInfo = GL.GetItemInfo;
    local Names = { [25] = "Benediction", [26] = "Benediction", [27] = "Anathema", };
    GL.GetItemInfo = function (itemID) return Names[itemID]; end;

    setAction("uncommon", "assign");
    setItemRules({ [25] = "random", });
    equals(Mode:itemAction({ quality = 2, }, 26), "random", "same name");
    equals(Mode:itemAction({ quality = 2, }, 27), "assign", "other name");

    setItemRules({ [25] = "random", [26] = "self", });
    equals(Mode:itemAction({ quality = 2, }, 26), "self", "its own rule");

    GL.GetItemInfo = GetItemInfo;
end);

test("With different rules for the same name the lowest item ID decides, so everyone picks the same action", function ()
    local GetItemInfo = GL.GetItemInfo;
    GL.GetItemInfo = function () return "Benediction"; end;

    setItemRules({ [900] = "assign", [31] = "self", [4000] = "assign", [30] = "random", [77] = "self", });
    equals(Mode:itemAction({ quality = 2, }, 5000), "random", "lowest ID");

    local Keys = GL.ItemDataManager:keysByName({ [900] = true, ["31"] = true, [31] = true, [5000] = true, ["30"] = true, }, 5000);
    equals(#Keys, 5, "keys");
    equals(Keys[1], 5000, "its own key");
    equals(Keys[2], "30", "lowest ID, stored as a string");
    equals(Keys[3], 31, "number before string");
    equals(Keys[4], "31", "string after number");
    equals(Keys[5], 900, "highest ID");

    GL.GetItemInfo = GetItemInfo;
end);

test("Item rules keep whole positive item IDs with an action we know, past the cap the highest IDs go", function ()
    local Clean = Mode.sanitizeItemRules({ [25] = "random", ["26"] = "self", [27] = "bogus", [28] = true, [-1] = "self", [0] = "self", [1.5] = "self", foo = "assign", });
    equals(Clean[25], "random", "item ID");
    equals(Clean[26], "self", "item ID as a string");
    equals(Clean["26"], nil, "string key");
    equals(GL:count(Clean), 2, "rules kept");
    equals(GL:count(Mode.sanitizeItemRules("rules")), 0, "not a table");

    withConfig("maximumItemRules", 2, function ()
        Clean = Mode.sanitizeItemRules({ [30] = "self", [10] = "random", [20] = "assign", });
    end);
    equals(Clean[10], "random", "lowest ID");
    equals(Clean[20], "assign", "second lowest ID");
    equals(Clean[30], nil, "highest ID");
end);

test("Adding a rule past the cap warns and changes nothing, existing rules can still change", function ()
    local Results = {};
    withConfig("maximumItemRules", 2, function ()
        Results.first = Mode:setItemRule(25, "random");
        Results.second = Mode:setItemRule("26", "self");
        Results.third = Mode:setItemRule(27, "self");
        Results.change = Mode:setItemRule(25, "assign");
        Results.bogus = Mode:setItemRule(28, "bogus");
    end);
    equals(Results.first, true, "first rule");
    equals(Results.second, true, "second rule");
    equals(Results.third, false, "past the cap");
    equals(Results.change, true, "changing a rule");
    equals(Results.bogus, false, "unknown action");
    equals(countMessages("warning", "can't have more than 2 item rules"), 1, "warnings");
    equals(SettingValues["GargulMasterLoot.ItemRules"][25], "assign", "changed rule");
    equals(SettingValues["GargulMasterLoot.ItemRules"][27], nil, "rule past the cap");

    Mode:removeItemRule("25");
    equals(SettingValues["GargulMasterLoot.ItemRules"][25], nil, "removed rule");
    equals(SettingValues["GargulMasterLoot.ItemRules"][26], "self", "other rule");
    Mode:clearItemRules();
    equals(next(SettingValues["GargulMasterLoot.ItemRules"]), nil, "after clearing");
end);

test("Items with the same name are added, changed and removed together, past the cap none of them are added", function ()
    local Results = {};
    withConfig("maximumItemRules", 3, function ()
        Results.pair = Mode:setItemRules({ 25, "26", 25, }, "random");
        Results.tooMany = Mode:setItemRules({ 27, 28, }, "self");
        Results.change = Mode:setItemRules({ 25, 26, 27, }, "assign");
        Results.nothingValid = Mode:setItemRules({ "foo", -1, }, "self");
    end);
    equals(Results.pair, true, "pair");
    equals(Results.tooMany, false, "past the cap");
    equals(SettingValues["GargulMasterLoot.ItemRules"][27], "assign", "added with the change");
    equals(SettingValues["GargulMasterLoot.ItemRules"][28], nil, "nothing added past the cap");
    equals(Results.change, true, "change, with one new item");
    equals(Results.nothingValid, false, "no valid item IDs");
    equals(SettingValues["GargulMasterLoot.ItemRules"][25], "assign", "changed together");

    Mode:removeItemRules({ 25, "26", });
    equals(SettingValues["GargulMasterLoot.ItemRules"][25], nil, "removed");
    equals(SettingValues["GargulMasterLoot.ItemRules"][26], nil, "removed together");
    equals(SettingValues["GargulMasterLoot.ItemRules"][27], "assign", "other rule");
end);

test("The opt-in request carries the item rules", function ()
    setItemRules({ [25] = "random", });
    lootMethod = "group";
    Mode:start();
    equals(sentOf("gmlOptInRequest")[1].content.itemRules[25], "random", "rule in the request");
    GL:cancelTimer("GML.Mode.Check");
end);

test("Actions and sync responses carry the item rules, sync responses for another session don't", function ()
    setItemRules({ [25] = "random", });
    activeMasterLooterSession({ "A", });
    Mode:broadcastActions();
    equals(sentOf("gmlActions")[1].content.itemRules[25], "random", "rule in the actions");

    local Responded;
    local Request = response("A-Realm", { sessionID = "s1", });
    Request.respond = function (_, Content) Responded = Content; end;
    Mode:onSyncRequest(Request);
    equals(Responded.itemRules[25], "random", "rule in the sync response");

    Request.content.sessionID = "s2";
    Mode:onSyncRequest(Request);
    equals(Responded.itemRules, nil, "rules for another session");
    Monitor:stop();
end);

test("Changing an item rule mid-session tells everyone a second later", function ()
    Mode._initialized = false;
    Mode:_init();
    activeMasterLooterSession({ "A", });
    setItemRules({ [25] = "self", });
    GL.Events:fire("GL.SETTING_CHANGED", "GargulMasterLoot.ItemRules", SettingValues["GargulMasterLoot.ItemRules"]);
    advance(.9);
    equals(#sentOf("gmlActions"), 0, "sent right away");
    advance(.2);
    equals(#sentOf("gmlActions"), 1, "sent");
    equals(sentOf("gmlActions")[1].content.itemRules[25], "self", "rule");
    equals(Mode.actionsChangedAt ~= nil, true, "the change is remembered");
    Monitor:stop();
end);

test("Accepting stores the item rules we can use and drops the rest", function ()
    local Message = optInMessage({}, "s-rules");
    Message.content.itemRules = { [25] = "self", [26] = "bogus", [0] = "random", };
    Mode:onOptInRequest(Message);
    last("OptIn")[2](true);
    equals(Mode.Session.ItemRules[25], "self", "rule");
    equals(Mode.Session.ItemRules[26], nil, "unknown action");
    equals(Mode.Session.ItemRules[0], nil, "invalid item ID");
    GL:cancelTimer("GML.Mode.Unconfirmed");
end);

test("Clients use the item rules from their master looter, not their own", function ()
    setGroup({ { "Leader", leader = true, }, { "Member", }, { "Other", assist = true, }, });
    setAction("uncommon", "assign");
    setItemRules({ [25] = "assign", });
    GL.User.name = "Member";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", Actions = { uncommon = "assign", }, };
    equals(Mode:itemAction({ quality = 2, }, 25), "assign", "without rules from the master looter");

    Mode:onActions(response("Other-Realm", { sessionID = "s1", actions = { uncommon = "assign", }, itemRules = { [25] = "self", }, }));
    equals(Mode:itemAction({ quality = 2, }, 25), "assign", "after someone else");

    Mode:onActions(response("Leader-Realm", { sessionID = "s1", actions = { uncommon = "assign", }, itemRules = { [25] = "random", }, }));
    equals(Mode:itemAction({ quality = 2, }, 25), "random", "after the master looter");
    equals(Mode:itemAction({ quality = 2, }, 26), "assign", "item without a rule");
end);

test("A client that resyncs picks up the current item rules", function ()
    local cleanup = asOfflineClient({ rare = "assign", });
    Mode.Session.ItemRules = { [25] = "assign", };
    Client:requestSync();
    sentOf("gmlSyncRequest")[1].onResponse({ content = { sessionID = "s1", active = true, coverage = Mode:coverageFingerprint(), actions = { rare = "assign", }, itemRules = { [25] = "random", [26] = "self", }, }, });
    equals(Mode.Session.ItemRules[25], "random", "changed rule");
    equals(Mode.Session.ItemRules[26], "self", "new rule");
    cleanup();
end);

test("After a reload the item rules go out once to the group, the re-ask to each player leaves them out", function ()
    setItemRules({ [25] = "random", });
    activeMasterLooterSession({ "A", "B", });
    Mode:verifyMembers();
    equals(#sentOf("gmlOptInRequest"), 2, "re-asks");
    equals(sentOf("gmlOptInRequest")[1].content.itemRules, nil, "rules in a re-ask");
    equals(type(sentOf("gmlOptInRequest")[1].content.actions), "table", "actions in a re-ask");
    equals(#sentOf("gmlActions"), 1, "broadcasts");
    equals(sentOf("gmlActions")[1].channel, "GROUP", "broadcast channel");
    equals(sentOf("gmlActions")[1].content.itemRules[25], "random", "rule in the broadcast");
    Monitor:stop();
end);

test("A re-ask without item rules keeps ours and the answer carries our fingerprint", function ()
    local Responses = {};
    local Message = optInMessage(Responses, "s1");
    Message.content.actions = { rare = "assign", };
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", ItemRules = { [25] = "random", }, };
    Mode:onOptInRequest(Message);
    equals(Responses[1], "accepted", "response");
    equals(count("OptIn"), 0, "dialogs");
    equals(Mode.Session.ItemRules[25], "random", "kept rule");
    equals(Mode.Session.Actions.rare, "assign", "actions");
    equals(Responses.Last.actionsFingerprint, Mode:actionsFingerprint(), "fingerprint in the answer");
end);

test("Clients end up with the master looter's fingerprint, any difference shows", function ()
    setAction("rare", "assign");
    setItemRules({ [25] = "random", [30] = "self", });
    local fingerprint = Mode:actionsFingerprint();
    local Content = Mode:actionsContent("s1");

    setGroup({ { "Leader", leader = true, }, { "Member", }, });
    GL.User.name = "Member";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", };
    Mode:onActions(response("Leader-Realm", Content));
    equals(Mode:actionsFingerprint(), fingerprint, "after receiving the actions");

    Mode.Session.ItemRules[30] = "assign";
    equals(Mode:actionsFingerprint() ~= fingerprint, true, "different action of a rule");
    Mode.Session.ItemRules[30] = nil;
    equals(Mode:actionsFingerprint() ~= fingerprint, true, "missing rule");
end);

test("A stale fingerprint in a heartbeat gets the actions whispered, at most once a minute, not while a change is on its way", function ()
    setItemRules({ [25] = "random", });
    activeMasterLooterSession({ "A", "B", });
    Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = true, actionsFingerprint = Mode:actionsFingerprint(), }));
    Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = true, }));
    equals(#sentOf("gmlActions"), 0, "matching or no fingerprint");

    Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = true, actionsFingerprint = "stale", }));
    equals(#sentOf("gmlActions"), 1, "stale fingerprint");
    local Whisper = sentOf("gmlActions")[1];
    equals(Whisper.channel, "WHISPER", "channel");
    equals(Whisper.recipient, "A-Realm", "recipient");
    equals(Whisper.content.itemRules[25], "random", "rule");

    Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = true, actionsFingerprint = "stale", }));
    equals(#sentOf("gmlActions"), 1, "again within a minute");
    Mode.ActionsSentTo["a-realm"].at = GetTime() - 61;
    Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = true, actionsFingerprint = "stale", }));
    equals(#sentOf("gmlActions"), 2, "a minute later");

    Mode.actionsChangedAt = GetTime() - 5;
    Monitor:onHeartbeat(response("B-Realm", { sessionID = "s1", ok = true, actionsFingerprint = "stale", }));
    equals(#sentOf("gmlActions"), 2, "right after a change");
    Mode.actionsChangedAt = GetTime() - 11;
    Monitor:onHeartbeat(response("B-Realm", { sessionID = "s1", ok = true, actionsFingerprint = "stale", }));
    equals(#sentOf("gmlActions"), 3, "a while after a change");
    Monitor:stop();
end);

test("Back from a loading screen with a stale fingerprint gets the actions", function ()
    setItemRules({ [25] = "random", });
    activeMasterLooterSession({ "A", });
    Monitor:onStateChange(response("A-Realm", { sessionID = "s1", event = "loaded", actionsFingerprint = Mode:actionsFingerprint(), }));
    equals(#sentOf("gmlActions"), 0, "matching fingerprint");
    Monitor:onStateChange(response("A-Realm", { sessionID = "s1", event = "loaded", actionsFingerprint = "stale", }));
    equals(#sentOf("gmlActions"), 1, "stale fingerprint");
    equals(sentOf("gmlActions")[1].recipient, "A-Realm", "recipient");
    Monitor:stop();
end);

test("Accepting the re-ask with a stale fingerprint gets the item rules, a matching one doesn't", function ()
    setItemRules({ [25] = "random", });
    activeMasterLooterSession({ "A", "B", });
    Mode:verifyMembers();
    local Request = sentOf("gmlOptInRequest")[1];
    local function accept(senderFqn, fingerprint)
        Request.onResponse(response(senderFqn, { sessionID = "s1", state = "accepted", coverage = Mode:coverageFingerprint(), actionsFingerprint = fingerprint, }));
    end

    accept("A-Realm", Mode:actionsFingerprint());
    equals(#sentOf("gmlActions"), 1, "only the broadcast");
    accept("B-Realm", "stale");
    equals(#sentOf("gmlActions"), 2, "after a stale fingerprint");
    equals(sentOf("gmlActions")[2].recipient, "B-Realm", "recipient");
    equals(sentOf("gmlActions")[2].content.itemRules[25], "random", "rule");
    Monitor:stop();
end);

test("Clients send their fingerprint with heartbeats and after a loading screen", function ()
    local cleanup = asOfflineClient({ rare = "assign", });
    Mode.Session.ItemRules = { [25] = "random", };
    Client.lastSentAt = 0;
    Client:heartbeat();
    equals(sentOf("gmlHeartbeat")[1].content.actionsFingerprint, Mode:actionsFingerprint(), "heartbeat");

    GL.Events:fire("PLAYER_ENTERING_WORLD");
    advance(3.1);
    local Loaded = sentOf("gmlStateChange")[#sentOf("gmlStateChange")];
    equals(Loaded.content.event, "loaded", "event");
    equals(Loaded.content.actionsFingerprint, Mode:actionsFingerprint(), "after a loading screen");
    cleanup();
end);

--[[ BOSS FIGHTS: ADDON MESSAGES ARE BLOCKED ]]

--- Run func while we can switch the addon message block on and off
local function withLockdown(func)
    local locked = false;
    local original = _G.C_ChatInfo;
    _G.C_ChatInfo = { InChatMessagingLockdown = function () return locked; end, };

    local ok, err = pcall(func, function (value) locked = value; end);
    _G.C_ChatInfo = original;

    if (not ok) then
        error(err, 0);
    end
end

test("Nobody is flagged as silent during a boss fight, only those that stay silent after it", function ()
    withLockdown(function (setLocked)
        activeMasterLooterSession({ "A", "B", });
        Monitor:resetClocks();

        setLocked(true);
        advance(300);
        equals(count("Violation"), 0, "violations during the fight");

        setLocked(false);
        advance(20);
        Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = true, }));
        equals(countMessages("message", "is reachable again"), 0, "reachable again messages");

        advance(50);
        equals(count("Violation"), 1, "violations after the fight");
        equals(last("Violation")[1].name, "B", "who");
        equals(last("Violation")[1].kind, "silent", "kind");
        Monitor:stop();
    end);
end);

test("Silent players are still flagged on clients that can't block addon messages", function ()
    activeMasterLooterSession({ "A", });
    Monitor:resetClocks();
    advance(70);
    equals(count("Violation"), 1, "violations");
    equals(last("Violation")[1].kind, "silent", "kind");
    Monitor:stop();
end);

test("A player who comes back during a boss fight isn't reported as gone", function ()
    withLockdown(function (setLocked)
        activeMasterLooterSession({ "A", "B", });
        Monitor:resetClocks();
        Monitor:onStateChange(response("A-Realm", { sessionID = "s1", event = "loggingOut", }));
        Monitor:onStateChange(response("B-Realm", { sessionID = "s1", event = "loggingOut", }));

        -- The fight ends right before we'd stop waiting for them
        setLocked(true);
        advance(72);
        setLocked(false);
        advance(9);
        equals(count("Violation"), 0, "violations during and right after the fight");

        -- A's "loaded" message was lost in the fight, the heartbeat has to do
        for _ = 1, 8 do
            advance(10);
            Monitor:onHeartbeat(response("A-Realm", { sessionID = "s1", ok = true, }));
        end

        local Left = {};
        for _, Violation in ipairs(callsOf("Violation")) do
            if (Violation[1].kind == "left") then
                table.insert(Left, Violation[1].name);
            end
        end

        equals(table.concat(Left, ","), "B", "reported as gone");
        Monitor:stop();
    end);
end);

--- A and B hold an item set to Assign when the boss gets pulled
local function rollDuringBossFight(rollID, setLocked)
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", "B", });
    startRoll(rollID, { need = true, greed = true, });
    for _, fqn in ipairs({ "A-Realm", "B-Realm", }) do
        Monitor:onRollReceived(response(fqn, { sessionID = "s1", rollID = rollID, itemLink = ITEM_LINK, }));
    end
    setLocked(true);

    return Monitor.OpenRolls[tostring(rollID)];
end

test("An item assigned during a boss fight goes to the winner once the fight is over", function ()
    withLockdown(function (setLocked)
        local Roll = rollDuringBossFight(201, setLocked);
        equals(Monitor:assign(Roll, Mode.identity("A")), true, "assigned");
        equals(#Monitor:pendingAssignments(), 0, "waiting for the master looter");
        assert(hasMessage("message", "as soon as the boss fight is over"), "missing message");

        advance(20);
        equals(#sentOf("gmlAssign"), 0, "assignments sent during the fight");
        equals(count("RollOnLoot"), 0, "our rolls during the fight");
        equals(count("Award"), 0, "awards during the fight");

        setLocked(false);
        advance(1);
        equals(#sentOf("gmlAssign"), 1, "assignments sent");
        equals(sentOf("gmlAssign")[1].content.winner, "A-Realm", "winner");
        equals(last("RollOnLoot")[2], 0, "our roll");
        equals(last("Award")[1].winner, "A-Realm", "awarded to");

        chatLoot(_G.LOOT_ROLL_NEED, "A", ITEM_LINK);
        chatLoot(_G.LOOT_ROLL_PASSED, "B", ITEM_LINK);
        advance(66);
        equals(#sentOf("gmlAssign"), 1, "assignments sent afterwards");
        equals(count("RollOnLoot"), 1, "our rolls");
        equals(count("Violation"), 0, "violations");
        Monitor:stop();
    end);
end);

test("A boss fight that outlasts the roll: we win the item and award it to the winner after the fight", function ()
    withLockdown(function (setLocked)
        local Roll = rollDuringBossFight(202, setLocked);
        Monitor:assign(Roll, Mode.identity("A"));
        advance(51);
        equals(count("RollOnLoot"), 1, "our rolls");
        equals(last("RollOnLoot")[2], 1, "our roll");
        assert(hasMessage("warning", "trade it to them after the fight"), "missing warning");
        equals(Monitor:claimAward(25, "Leader"), true, "receiving it awards it to us");

        chatLoot(_G.LOOT_ROLL_PASSED, "A", ITEM_LINK);
        chatLoot(_G.LOOT_ROLL_PASSED, "B", ITEM_LINK);
        advance(60);
        equals(count("Award"), 0, "awards during the fight");

        setLocked(false);
        advance(5);
        equals(count("Award"), 1, "awards");
        equals(last("Award")[1].winner, "A-Realm", "awarded to");
        equals(last("Award")[1].automaticallyAwarded, nil, "nothing to trade");
        equals(#sentOf("gmlAssign"), 0, "assignments sent");
        equals(count("Violation"), 0, "violations");
        Monitor:stop();
    end);
end);

test("A fight that ends after our own roll but before the roll is over: the award waits for the item", function ()
    withLockdown(function (setLocked)
        Monitor:assign(rollDuringBossFight(203, setLocked), Mode.identity("A"));
        advance(51);
        setLocked(false);
        advance(3);
        equals(count("Award"), 0, "awards while the item is still being rolled");

        chatLoot(_G.LOOT_ROLL_PASSED, "A", ITEM_LINK);
        chatLoot(_G.LOOT_ROLL_PASSED, "B", ITEM_LINK);
        advance(15);
        equals(count("Award"), 1, "awards");
        Monitor:stop();
    end);
end);

test("Keeping an item during a boss fight works right away, not picking anyone still means we keep it", function ()
    withLockdown(function (setLocked)
        Monitor:assign(rollDuringBossFight(204, setLocked), Mode.identity("Leader"));
        equals(last("RollOnLoot")[2], 1, "our roll");
        equals(last("Award")[1].winner, "Leader-Realm", "awarded to");
        Monitor:stop();

        setLocked(false);
        rollDuringBossFight(205, setLocked);
        advance(51);
        equals(last("RollOnLoot")[1], 205, "rollID");
        assert(hasMessage("warning", "didn't assign"), "missing warning");
        Monitor:stop();
    end);
end);

test("A winner who leaves during the boss fight has to be replaced, a cancelled roll isn't assigned after it", function ()
    withLockdown(function (setLocked)
        Monitor:assign(rollDuringBossFight(206, setLocked), Mode.identity("A"));
        Mode.Members[Mode.identity("A")] = nil;
        setLocked(false);
        advance(1);
        equals(#sentOf("gmlAssign"), 0, "assignments sent");
        equals(#Monitor:pendingAssignments(), 1, "waiting for the master looter");
        Monitor:stop();

        Monitor:assign(rollDuringBossFight(207, setLocked), Mode.identity("A"));
        GL.Events:fire("CANCEL_LOOT_ROLL", 207);
        setLocked(false);
        advance(60);
        equals(#sentOf("gmlAssign"), 0, "assignments sent after cancelling");
        equals(count("RollOnLoot"), 0, "our rolls");
        Monitor:stop();
    end);
end);

test("A boss fight that ends right at the deadline: the winner still gets it, or we do when they can't", function ()
    withLockdown(function (setLocked)
        local Roll = rollDuringBossFight(209, setLocked);
        Monitor:assign(Roll, Mode.identity("A"));
        setLocked(false);
        Monitor:assignmentTimedOut(Roll);
        advance(1);
        equals(#sentOf("gmlAssign"), 1, "assignments sent");
        equals(sentOf("gmlAssign")[1].content.winner, "A-Realm", "winner");
        Monitor:stop();

        Roll = rollDuringBossFight(210, setLocked);
        Monitor:assign(Roll, Mode.identity("A"));
        Roll.Received[Mode.identity("A")] = nil;
        setLocked(false);
        Monitor:assignmentTimedOut(Roll);
        equals(last("RollOnLoot")[1], 210, "rollID");
        equals(last("RollOnLoot")[2], 1, "our roll");
        Monitor:stop();
    end);
end);

test("A random pick during a boss fight stays the same player and is announced after it", function ()
    withLockdown(function (setLocked)
        local Roll = rollDuringBossFight(208, setLocked);
        local random = math.random;
        math.random = function (total) return total; end;
        Monitor:assignRandom(Roll);
        math.random = random;

        equals(count("ChatMessage"), 0, "chat messages during the fight");
        setLocked(false);
        advance(1);
        equals(sentOf("gmlAssign")[1].content.winner, "B-Realm", "winner");
        assert(last("ChatMessage")[1]:find("picked at random out of 3 players", 1, true), "chat: " .. last("ChatMessage")[1]);
        Monitor:stop();
    end);
end);

--[[ INTEGRITY ]]

test("Another addon hooking RollOnLoot is fine, replacing it isn't", function ()
    local cleanup = asOfflineClient({});
    local stubbed, original = Client.integrity, _G.RollOnLoot;
    local secure = true;
    Client.integrity = realIntegrity;
    _G.issecurevariable = function (name) return name ~= "RollOnLoot" or secure; end;
    GL.Events.Registry = { EventListeners = { START_LOOT_ROLL = { GMLClientStartLootRollListener = true, }, }, };

    local ok, err = pcall(function ()
        equals(Client:integrity(), true, "untouched");

        _G.RollOnLoot = function () end;
        equals(Client:integrity(), true, "hooked");

        secure = false;
        local intact, reason = Client:integrity();
        equals(intact, false, "replaced");
        equals(reason, "RollOnLoot was replaced", "reason");
    end);

    _G.RollOnLoot, _G.issecurevariable, GL.Events.Registry, Client.integrity = original, nil, nil, stubbed;
    cleanup();
    assert(ok, err);
end);

test("Players on a version older than the minimum show as outdated", function ()
    local minimumVersion = readFile("Data/Constants.lua"):match("GargulMasterLoot = {.-minimumVersion = \"([%d%.]+)\"");
    local Statuses = {};

    withConfig("minimumVersion", minimumVersion, function ()
        lootMethod = "group";
        Mode:start();
        local Request = sentOf("gmlOptInRequest")[1];

        for _, version in ipairs({ "8.1.5", minimumVersion, }) do
            local Response = response("Member-Realm", { sessionID = Mode.Check.sessionID, state = "accepted", coverage = Mode:coverageFingerprint(), });
            Response.version = version;
            Request.onResponse(Response);
            Statuses[version] = Mode.Check.Members["member-realm"].status;
        end
    end);

    GL:cancelTimer("GML.Mode.Check");
    equals(Statuses["8.1.5"], "outdated", "8.1.5");
    equals(Statuses[minimumVersion], "accepted", "the minimum version");
end);

--[[ MASTER LOOTER: RANDOM ]]

test("On random items the master looter Greeds, passes with full bags, and nobody is flagged for rolling", function ()
    setAction("uncommon", "random");
    SettingValues["GargulMasterLoot.announceViolations"] = true;
    activeMasterLooterSession({ "A", });
    startRoll(51, { need = true, greed = true, });
    equals(last("RollOnLoot")[2], 2, "roll type");
    chatLoot(_G.LOOT_ROLL_NEED, "A", ITEM_LINK);
    advance(66);
    equals(count("Violation"), 0, "violations");
    equals(count("ChatMessage"), 0, "chat messages");

    freeBagSlots = 0;
    startRoll(52, { need = true, greed = true, });
    equals(last("RollOnLoot")[2], 0, "roll type with full bags");
    Monitor:stop();
end);

--[[ MASTER LOOTER: ASSIGN ]]

test("Assigning: nothing is rolled until we pick someone who has the roll, then they Need and we pass", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", "B", });
    startRoll(61, { need = true, greed = true, });
    equals(count("RollOnLoot"), 0, "rolls before assigning");
    equals(count("AssignOpen"), 1, "assign window");
    equals(GL.GroupLoot.Held[61], true, "our roll frame held");

    local Roll = Monitor.OpenRolls["61"];
    equals(#Monitor:candidates(Roll), 1, "candidates before any report");
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 61, itemLink = ITEM_LINK, }));
    equals(#Monitor:candidates(Roll), 2, "candidates after A reported");

    equals(Monitor:assign(Roll, Mode.identity("B")), false, "assigning to B, who never got the roll");
    equals(Monitor:assign(Roll, Mode.identity("A")), true, "assigning to A");
    equals(Monitor:assign(Roll, Mode.identity("A")), false, "assigning twice");

    local Assignments = sentOf("gmlAssign");
    equals(#Assignments, 1, "assignments sent");
    equals(Assignments[1].channel, "GROUP", "channel");
    equals(Assignments[1].content.winner, "A-Realm", "winner");
    equals(Assignments[1].content.rollID, 61, "rollID");
    equals(last("RollOnLoot")[2], 0, "our roll");
    equals(GL.GroupLoot.Held[61], nil, "our roll frame still held");
    equals(#Monitor:pendingAssignments(), 0, "pending assignments");

    chatLoot(_G.LOOT_ROLL_NEED, "A", ITEM_LINK);
    chatLoot(_G.LOOT_ROLL_PASSED, "B", ITEM_LINK);
    advance(66);
    equals(count("Violation"), 0, "violations");
    Monitor:stop();
end);

test("Rolling on an item assigned to someone else is flagged, so is not passing", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", "B", "C", "D", "E", });
    startRoll(62, { need = true, greed = true, });
    local Roll = Monitor.OpenRolls["62"];
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 62, itemLink = ITEM_LINK, }));
    Monitor:assign(Roll, Mode.identity("A"));
    chatLoot(_G.LOOT_ROLL_NEED, "A", ITEM_LINK);
    chatLoot(_G.LOOT_ROLL_NEED, "B", ITEM_LINK);
    chatLoot(_G.LOOT_ROLL_PASSED, "C", ITEM_LINK);
    chatLoot(_G.LOOT_ROLL_PASSED, "D", ITEM_LINK);
    advance(66);

    local Kinds = {};
    for _, Violation in ipairs(callsOf("Violation")) do
        Kinds[Violation[1].name] = Violation[1].kind;
    end

    equals(Kinds.A, nil, "assignee");
    equals(Kinds.B, "roll", "B rolled");
    equals(Kinds.E, "missing", "E never passed");
    Monitor:stop();
end);

test("Not assigning in time: we Need, everyone hears about it in group chat", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    startRoll(71, { need = true, greed = true, });
    advance(49);
    equals(count("RollOnLoot"), 0, "rolls before the deadline");
    advance(2);
    equals(last("RollOnLoot")[2], 1, "our roll");
    equals(sentOf("gmlAssign")[1].content.winner, "Leader-Realm", "winner");
    assert(hasMessage("warning", "didn't assign"), "missing warning");

    local Chat = callsOf("ChatMessage");
    equals(#Chat, 1, "chat messages");
    assert(Chat[1][1]:find("wasn't assigned in time, Leader keeps it", 1, true), "chat: " .. tostring(Chat[1][1]));
    equals(Chat[1][2], "GROUP", "chat type");
    Monitor:stop();
end);

test("Assignments end up in the award history, announced like any other award", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    startRoll(74, { need = true, greed = true, });
    local Roll = Monitor.OpenRolls["74"];
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 74, itemLink = ITEM_LINK, bagSpace = true, }));
    Monitor:assign(Roll, Mode.identity("A"));

    local Award = last("Award")[1];
    equals(Award.winner, "A-Realm", "winner");
    equals(Award.itemLink, ITEM_LINK, "item");
    equals(Award.announce, true, "announced");
    equals(Award.automaticallyAwarded, true, "nothing to trade");
    equals(Award.broadcast, true, "broadcast");

    equals(Monitor:claimAward(25, "B"), false, "claimed for someone else");
    equals(Monitor:wasAssigned(25, "B"), false, "assigned to someone else");
    equals(Monitor:claimAward(25, "A"), true, "claimed when A receives it");
    equals(Monitor:claimAward(25, "A"), false, "claimed twice");
    equals(Monitor:wasAssigned(25, "A"), true, "still known as assigned after claiming");
    Monitor:stop();
end);

test("Items we keep because time ran out are awarded to us without a second announcement", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    startRoll(75, { need = true, greed = true, });
    advance(51);
    local Award = last("Award")[1];
    equals(Award.winner, "Leader-Realm", "winner");
    equals(Award.announce, false, "announced");
    Monitor:stop();
end);

test("A random pick only lands on players with bag space, and is announced in group chat", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", "B", "C", });
    startRoll(76, { need = true, greed = true, });
    local Roll = Monitor.OpenRolls["76"];

    equals(#Monitor:randomCandidates(Roll), 1, "pool before reports");
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 76, itemLink = ITEM_LINK, bagSpace = true, }));
    Monitor:onRollReceived(response("B-Realm", { sessionID = "s1", rollID = 76, itemLink = ITEM_LINK, bagSpace = false, }));
    Monitor:onRollReceived(response("C-Realm", { sessionID = "s1", rollID = 76, itemLink = ITEM_LINK, }));

    local Pool = {};
    for _, Candidate in ipairs(Monitor:randomCandidates(Roll)) do
        Pool[Candidate.name] = true;
    end
    equals(Pool.Leader and Pool.A and Pool.C and not Pool.B, true, "pool");

    local random = math.random;
    math.random = function (count) return count; end;
    local ok = Monitor:assignRandom(Roll);
    math.random = random;

    equals(ok, true, "assigned");
    local Picked = Monitor:randomCandidates(Roll);
    equals(sentOf("gmlAssign")[1].content.winner, Picked[#Picked].fqn, "winner");

    local Chat = callsOf("ChatMessage");
    equals(#Chat, 1, "chat messages");
    assert(Chat[1][1]:find("picked at random out of 3 players", 1, true), "chat: " .. tostring(Chat[1][1]));

    local Award = last("Award")[1];
    equals(Award.announce, false, "announced twice");
    equals(Award.RollBracket[1], "Random", "roll type");
    Monitor:stop();
end);

test("Without anyone else to pick from, random does nothing", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    startRoll(77, { need = true, greed = true, });
    freeBagSlots = 0;
    equals(Monitor:assignRandom(Monitor.OpenRolls["77"]), false, "assigned");
    equals(#sentOf("gmlAssign"), 0, "assignments sent");
    Monitor:stop();
end);

test("A cancelled roll can't be assigned anymore and nobody missed a pass on it", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", "B", "C", });
    startRoll(73, { need = true, greed = true, });
    GL.Events:fire("CANCEL_LOOT_ROLL", 73);
    equals(#Monitor:pendingAssignments(), 0, "pending assignments");
    equals(GL.GroupLoot.Held[73], nil, "roll frame still held");
    advance(66);
    equals(count("Violation"), 0, "violations");
    equals(count("RollOnLoot"), 0, "rolls");
    Monitor:stop();
end);

test("Untradable items are assigned even when their quality is set to random", function ()
    setAction("uncommon", "random");
    activeMasterLooterSession({ "A", });
    withItem({ quality = 2, untradable = true, }, function ()
        startRoll(72, { need = true, greed = true, });
    end);
    equals(count("RollOnLoot"), 0, "rolls");
    equals(count("AssignOpen"), 1, "assign window");
    Monitor:stop();
end);

test("Identical items: the roll, result and win of the copy we assigned aren't held against the other copy", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    startRoll(111, { need = true, greed = true, });
    startRoll(112, { need = true, greed = true, });
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 111, itemLink = ITEM_LINK, }));
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 112, itemLink = ITEM_LINK, }));

    -- The newer copy first, like after a reload
    Monitor:assign(Monitor.OpenRolls["112"], Mode.identity("A"));
    chatLoot(_G.LOOT_ROLL_NEED, "A", ITEM_LINK);
    chatLoot(_G.LOOT_ROLL_ROLLED_NEED, 54, ITEM_LINK, "A");
    chatLoot(_G.LOOT_ROLL_WON, "A", ITEM_LINK);
    equals(count("Violation"), 0, "violations after the assigned copy");
    equals(Monitor.OpenRolls["111"].resolved, false, "other copy resolved");

    advance(6);
    equals(Monitor.OpenRolls["112"], nil, "assigned copy still open");
    equals(#Monitor:pendingAssignments(), 1, "other copy waiting");

    Monitor:assign(Monitor.OpenRolls["111"], Mode.identity("Leader"));
    chatLoot(_G.LOOT_ROLL_PASSED, "A", ITEM_LINK);
    advance(60);
    equals(count("Violation"), 0, "violations");
    Monitor:stop();
end);

test("The assign window is redrawn when our bags change, so random becomes possible once we have room", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    startRoll(113, { need = true, greed = true, });
    local refreshes = count("AssignRefresh");
    GL.Events:fire("BAG_UPDATE_DELAYED");
    equals(count("AssignRefresh"), refreshes + 1, "redrawn while waiting");

    Monitor:assign(Monitor.OpenRolls["113"], Mode.identity("Leader"));
    refreshes = count("AssignRefresh");
    GL.Events:fire("BAG_UPDATE_DELAYED");
    equals(count("AssignRefresh"), refreshes, "redrawn with nothing to assign");
    Monitor:stop();
end);

--[[ MASTER LOOTER: SPECIFIC PLAYERS ]]

local function reportRoll(name, rollID, bagSpace)
    Monitor:onRollReceived(response(name .. "-Realm", { sessionID = "s1", rollID = rollID, itemLink = ITEM_LINK, bagSpace = bagSpace ~= false, }));
end

--- Who the items were assigned to so far, in order
local function winners()
    local Names = {};
    for _, Message in ipairs(sentOf("gmlAssign")) do
        table.insert(Names, (Message.content.winner:gsub("%-.*$", "")));
    end

    return table.concat(Names, ",");
end

local function setPlayers(quality, target)
    setAction(quality, Mode.playersAction(target));
end

test("Specific players are assign for everyone else, the names stay with the master looter", function ()
    setAction("uncommon", "assign");
    local fingerprint = Mode:actionsFingerprint();

    setPlayers("uncommon", "!Bob,!Alice");
    equals(Mode:qualityActions().uncommon, "assign", "action we send");
    equals(Mode:actionsFingerprint(), fingerprint, "fingerprint");

    activeMasterLooterSession({ "A", });
    Mode:broadcastActions();
    equals(sentOf("gmlActions")[1].content.actions.uncommon, "assign", "action in the message");

    local action, players = Mode:itemAction({ quality = 2, }, 25);
    equals(action, "assign", "our action");
    equals(players, "!Bob,!Alice", "our players");
    Monitor:stop();

    GL.User.name = "Member";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", Actions = { uncommon = "assign", }, };
    equals(select(2, Mode:itemAction({ quality = 2, }, 25)), nil, "players for someone else");
end);

test("Item rules, legendary and untradable items don't go to a quality's players, recipes have their own", function ()
    setPlayers("uncommon", "!Bob");
    setPlayers("recipe", "!Alice");
    setItemRules({ [25] = "assign", });
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", };

    equals(select(2, Mode:itemAction({ quality = 2, }, 25)), nil, "item rule");
    equals(select(2, Mode:itemAction({ quality = 5, }, 26)), nil, "legendary");
    equals(select(2, Mode:itemAction({ quality = 2, untradable = true, }, 26)), nil, "untradable");
    equals(select(2, Mode:itemAction({ quality = 2, }, 26)), "!Bob", "uncommon");
    equals(select(2, Mode:itemAction({ quality = 2, classID = GL.LE_ITEM_CLASS_RECIPE, }, 26)), "!Alice", "recipe");
end);

test("Item rules for specific players are assign for everyone else and beat the quality's players", function ()
    setPlayers("uncommon", "!Bob");
    setItemRules({ [25] = "assign", });
    local fingerprint = Mode:actionsFingerprint();

    equals(Mode:setItemRules({ 25, }, Mode.playersAction("!A,!B")), true, "saved");
    equals(Mode:ownItemRules()[25], "players:!A,!B", "our own rule");
    equals(Mode:itemRules()[25], "assign", "rule we send");
    equals(Mode:actionsFingerprint(), fingerprint, "fingerprint");
    equals(Mode.sanitizeItemRules({ [25] = "players:!A", })[25], nil, "players sent by someone else");

    activeMasterLooterSession({ "A", "B", });
    Mode:broadcastActions();
    equals(sentOf("gmlActions")[1].content.itemRules[25], "assign", "rule in the message");

    startRoll(221, { need = true, greed = true, });
    reportRoll("B", 221);
    equals(winners(), "", "assigned while A can still report");
    reportRoll("A", 221);
    equals(winners(), "A", "winner");
    equals(count("AssignOpen"), 0, "assign window");
    Monitor:stop();
end);

test("ruleForItem says what decides, also with our own rules in someone else's session", function ()
    setPlayers("uncommon", "!Bob");
    setAction("recipe", "random");
    setItemRules({ [25] = "self", });

    local function rule(Details, itemID, withOwnRules)
        local action, reason = Mode:ruleForItem(Details, itemID, withOwnRules);
        return tostring(action) .. " / " .. tostring(reason);
    end

    equals(rule({ quality = 2, }, 25), "self / Item rule", "item rule");
    equals(rule({ quality = 2, }, 26), "players:!Bob / Uncommon quality rule", "quality");
    equals(rule({ quality = 2, classID = GL.LE_ITEM_CLASS_RECIPE, }, 26), "random / Recipes", "recipe");
    equals(rule({ quality = 5, }, 25), "self / Item rule", "legendary with a rule");
    equals(rule({ quality = 5, }, 26), "assign / Legendary items are assigned by hand unless they have an item rule", "legendary");
    equals(rule({ quality = 2, untradable = true, }, 25), "self / Item rule", "untradable with a rule");
    equals(Mode:ruleForItem({ quality = 2, untradable = true, }, 26), "assign", "untradable");
    equals(rule({ quality = 1, }, 25), "nil / Nobody rolls: it's below your loot threshold", "below the threshold");
    equals(Mode:ruleForItem({ quality = 2, classID = GL.LE_ITEM_CLASS_QUESTITEM, }, 25), nil, "quest item");

    GL.User.name = "Member";
    Mode.Session = { active = true, sessionID = "s1", masterLooter = "Leader", masterLooterFqn = "Leader-Realm", Actions = { uncommon = "random", }, };
    equals(rule({ quality = 2, }, 25), "random / Uncommon quality rule", "the master looter's rules");
    equals(rule({ quality = 2, }, 25, true), "self / Item rule", "our own rules");
end);

test("First available: the highest player on the list with the roll gets it, without the assign window", function ()
    setPlayers("uncommon", "!Away,!B,!A");
    activeMasterLooterSession({ "A", "B", "C", "Away", });
    Invisible = { Away = true, };
    startRoll(201, { need = true, greed = true, });
    equals(#Monitor:pendingAssignments(), 0, "waiting for the master looter");

    reportRoll("A", 201);
    reportRoll("C", 201);
    equals(winners(), "", "assigned while B can still report");
    reportRoll("B", 201);
    equals(winners(), "B", "winner");
    equals(last("RollOnLoot")[2], 0, "our roll");
    equals(count("AssignOpen"), 0, "assign window");
    equals(last("Award")[1].announce, true, "announced");
    advance(10);
    equals(winners(), "B", "assigned once");
    Monitor:stop();
end);

test("Nothing is assigned before the others had a moment to report the roll", function ()
    setPlayers("uncommon", "SELF");
    activeMasterLooterSession({ "A", });
    startRoll(202, { need = true, greed = true, });
    advance(2.9);
    equals(winners(), "", "assigned right away");
    advance(.2);
    equals(winners(), "Leader", "winner without a report");
    equals(last("RollOnLoot")[2], 1, "our roll");

    startRoll(203, { need = true, greed = true, });
    reportRoll("A", 203);
    equals(winners(), "Leader,Leader", "winner once everyone reported");
    Monitor:stop();
end);

test("A listed player who never reports the roll is skipped after a while", function ()
    setPlayers("uncommon", "!A,!B");
    activeMasterLooterSession({ "A", "B", });
    startRoll(204, { need = true, greed = true, });
    reportRoll("B", 204);
    advance(7.9);
    equals(winners(), "", "gave up on A too early");
    advance(.2);
    equals(winners(), "B", "winner");
    Monitor:stop();
end);

test("Specific players during a boss fight: the listed winner gets it once the fight is over", function ()
    withLockdown(function (setLocked)
        setPlayers("uncommon", "!A,!B");
        activeMasterLooterSession({ "A", "B", });
        startRoll(216, { need = true, greed = true, });
        reportRoll("B", 216);
        setLocked(true);
        advance(20);
        equals(winners(), "", "assigned during the fight");
        equals(countMessages("message", "as soon as the boss fight is over"), 1, "messages");

        setLocked(false);
        advance(1);
        equals(winners(), "B", "winner");
        Monitor:stop();
    end);
end);

test("Listed players with full bags are skipped", function ()
    setPlayers("uncommon", "!SELF,!A,!B");
    activeMasterLooterSession({ "A", "B", });
    freeBagSlots = 0;
    startRoll(205, { need = true, greed = true, });
    reportRoll("A", 205, false);
    reportRoll("B", 205);
    equals(winners(), "B", "winner");
    equals(countMessages("warning", "your bags are full"), 0, "warnings about our own bags");
    Monitor:stop();
end);

test("Random one: picks among the listed players once all of them reported", function ()
    setPlayers("uncommon", "A,B");
    activeMasterLooterSession({ "A", "B", "C", });
    local random = math.random;
    math.random = function (total) return total; end;

    startRoll(206, { need = true, greed = true, });
    reportRoll("C", 206);
    reportRoll("A", 206);
    advance(4);
    local before = winners();
    reportRoll("B", 206);
    math.random = random;

    equals(before, "", "assigned before B reported");
    equals(winners(), "B", "winner");
    Monitor:stop();
end);

-- D is offline and the game didn't tell E's class yet: neither counts as a hunter
local HUNTERS = {
    { "A", class = "HUNTER", },
    { "B", class = "HUNTER", },
    { "C", class = "PRIEST", },
    { "D", class = "HUNTER", online = false, },
    { "E", class = "HUNTER", classUnknown = true, },
};

test("A class: one of its online players with the roll gets it, otherwise the next one on the list", function ()
    setPlayers("uncommon", "!HUNTER,!C");
    activeMasterLooterSession(HUNTERS);
    local random = math.random;
    math.random = function (total) return total; end;

    startRoll(230, { need = true, greed = true, });
    reportRoll("A", 230, false);
    reportRoll("C", 230);
    reportRoll("E", 230);
    equals(winners(), "", "assigned while B, a hunter, can still report");
    reportRoll("B", 230);
    equals(winners(), "B", "the hunter with bag space");

    startRoll(231, { need = true, greed = true, });
    reportRoll("A", 231, false);
    reportRoll("B", 231, false);
    reportRoll("E", 231);
    reportRoll("C", 231);
    equals(winners(), "B,C", "no hunter has bag space");
    math.random = random;
    Monitor:stop();
end);

test("Random one: a player on the list by name and by class gets one chance", function ()
    setPlayers("uncommon", "A,HUNTER");
    activeMasterLooterSession(HUNTERS);
    local random, picks = math.random, nil;
    math.random = function (total) picks = total; return 1; end;

    startRoll(232, { need = true, greed = true, });
    reportRoll("A", 232);
    reportRoll("B", 232);
    reportRoll("C", 232);
    reportRoll("E", 232);
    math.random = random;

    equals(winners(), "A", "winner");
    equals(picks, 2, "picked from A and B");
    Monitor:stop();
end);

test("The disenchanter gets it when there is one, otherwise the next on the list", function ()
    setPlayers("uncommon", "!DE,!A");
    activeMasterLooterSession({ "A", "B", });
    startRoll(207, { need = true, greed = true, });
    reportRoll("A", 207);
    reportRoll("B", 207);
    equals(winners(), "A", "without a disenchanter");

    GL.PackMule.disenchanter = "B";
    startRoll(208, { need = true, greed = true, });
    reportRoll("A", 208);
    reportRoll("B", 208);
    equals(winners(), "A,B", "with a disenchanter");
    Monitor:stop();
end);

test("Players on another realm need their realm in the list", function ()
    setPlayers("uncommon", "!A-Other");
    activeMasterLooterSession({ "A", });
    startRoll(209, { need = true, greed = true, });
    reportRoll("A", 209);
    equals(winners(), "", "same name on our realm");
    equals(count("AssignOpen"), 1, "assign window");
    Monitor:stop();
end);

test("Nobody on the list can have it: a warning and the assign window, then it works like any assigned item", function ()
    setPlayers("uncommon", "!Gone");
    activeMasterLooterSession({ "A", });
    startRoll(210, { need = true, greed = true, });
    assert(hasMessage("warning", "nobody you picked for"), "missing warning");
    equals(count("AssignOpen"), 1, "assign window");
    equals(#Monitor:pendingAssignments(), 1, "waiting for the master looter");

    advance(51);
    equals(winners(), "Leader", "winner after the deadline");
    assert(hasMessage("warning", "didn't assign"), "missing timeout warning");
    Monitor:stop();
end);

test("An empty list lets the master looter assign, without a warning", function ()
    setPlayers("uncommon", nil);
    activeMasterLooterSession({ "A", });
    startRoll(211, { need = true, greed = true, });
    equals(count("AssignOpen"), 1, "assign window");
    equals(countMessages("warning", "nobody you picked for"), 0, "warnings");
    Monitor:stop();
end);

test("A cancelled roll or a stopped session doesn't assign anything later", function ()
    setPlayers("uncommon", "!A");
    activeMasterLooterSession({ "A", });
    startRoll(212, { need = true, greed = true, });
    GL.Events:fire("CANCEL_LOOT_ROLL", 212);
    reportRoll("A", 212);
    advance(10);
    equals(winners(), "", "after cancelling");

    startRoll(213, { need = true, greed = true, });
    Monitor:stop();
    advance(10);
    equals(winners(), "", "after stopping");
    equals(count("AssignOpen"), 0, "assign window");
end);

--[[ MASTER LOOTER: RELOADING ]]

--- What a reload does to the master looter: timers, listeners and rolls are gone, the saved session is left.
--- ActiveRollTimes holds the seconds left on every roll the client still lists.
local function reloadMasterLooter(ActiveRollTimes)
    for _, Handle in ipairs(Scheduled) do
        Handle.cancelled = true;
    end
    Scheduled, GL.Timers = {}, {};

    for id in pairs(Listeners) do
        Listeners[id] = nil;
    end

    Monitor.running, Monitor.OpenRolls, Monitor.AutoRolled = false, {}, {};
    GL.GroupLoot.Held = {};

    for rollID, secondsLeft in pairs(ActiveRollTimes) do
        table.insert(ActiveRolls, rollID);
        RollTimeLeft[rollID] = secondsLeft * 1000;
    end

    Mode:engage();
    GL.Events:fire("PLAYER_ENTERING_WORLD");
end

test("After a reload the assign window is back for an open roll, with the players that hold it", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", "B", });
    startRoll(63, { need = true, greed = true, });
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 63, itemLink = ITEM_LINK, bagSpace = true, }));

    freeBagSlots = 0;
    reloadMasterLooter({ [63] = 30, });
    equals(countMessages("warning", "bags are full"), 0, "bag warnings before our bags are known");
    equals(count("AssignOpen"), 2, "assign window");
    equals(GL.GroupLoot.Held[63], true, "our roll frame held");
    equals(#Monitor:candidates(Monitor.OpenRolls["63"]), 2, "candidates");

    advance(19);
    equals(count("RollOnLoot"), 0, "rolls before the deadline");
    advance(2);
    equals(last("RollOnLoot")[2], 1, "our roll after the deadline");

    advance(20);
    equals(count("Violation"), 0, "violations for passes we couldn't see");
    equals(next(Mode.Session.Rolls), nil, "rolls kept after they ended");
    Monitor:stop();
end);

test("After a reload an open roll still goes to its specific players", function ()
    setPlayers("uncommon", "!A,!B");
    activeMasterLooterSession({ "A", "B", });
    startRoll(214, { need = true, greed = true, });
    reportRoll("B", 214);

    reloadMasterLooter({ [214] = 40, });
    advance(8.1);
    equals(winners(), "B", "winner");
    equals(count("AssignOpen"), 0, "assign window");
    Monitor:stop();
end);

--- Everything in memory is gone after a reload, only the saved data is left
local function reloadWithLateAwards(ActiveRollTimes)
    Monitor.RecentAwards = {};
    reloadMasterLooter(ActiveRollTimes);
    Monitor:resumeLateAwards();
end

test("A roll that starts during a boss fight can go to anyone near us whose Gargul should hold it", function ()
    withLockdown(function (setLocked)
        setAction("uncommon", "assign");
        activeMasterLooterSession({ "A", "B", "Away", "Silent", "Declined", });
        Invisible = { Away = true, };
        Mode.Members[Mode.identity("Silent")].heartbeatViolation = true;
        Mode.Members[Mode.identity("Declined")].status = "declined";
        setLocked(true);
        startRoll(217, { need = true, greed = true, });

        local Roll = Monitor.OpenRolls["217"];
        local Names = {};
        for _, Candidate in ipairs(Monitor:candidates(Roll)) do
            table.insert(Names, Candidate.name);
        end
        equals(table.concat(Names, ","), "Leader,A,B", "candidates");

        Monitor:assign(Roll, Mode.identity("B"));
        advance(20);
        equals(winners(), "", "assigned during the fight");
        setLocked(false);
        advance(1);
        equals(winners(), "B", "winner");
        equals(last("RollOnLoot")[2], 0, "our roll");
        Monitor:stop();
    end);
end);

test("Outside of boss fights players still have to report the roll, a late report brings their bag space", function ()
    withLockdown(function (setLocked)
        setAction("uncommon", "assign");
        activeMasterLooterSession({ "A", });
        startRoll(218, { need = true, greed = true, });
        equals(#Monitor:candidates(Monitor.OpenRolls["218"]), 1, "candidates without a report");
        Monitor:stop();

        activeMasterLooterSession({ "A", });
        setLocked(true);
        startRoll(219, { need = true, greed = true, });
        setLocked(false);
        reportRoll("A", 219, false);
        equals(Monitor:candidates(Monitor.OpenRolls["219"])[2].bagSpace, false, "bag space");
        Monitor:stop();
    end);
end);

test("Specific players get a roll that started during a boss fight, also when it ends right away", function ()
    withLockdown(function (setLocked)
        setPlayers("uncommon", "!A,!B");
        activeMasterLooterSession({ "A", "B", });
        setLocked(true);
        startRoll(220, { need = true, greed = true, });
        setLocked(false);
        advance(1);
        equals(winners(), "", "assigned before their Gargul holds the roll");
        advance(3);
        equals(winners(), "A", "winner");
        Monitor:stop();
    end);
end);

test("A pick made during a boss fight survives a reload", function ()
    withLockdown(function (setLocked)
        local Roll = rollDuringBossFight(221, setLocked);
        Monitor:assign(Roll, Mode.identity("B"), "random", 3);
        local opened = count("AssignOpen");

        reloadMasterLooter({ [221] = 40, });
        equals(#Monitor:pendingAssignments(), 0, "waiting for the master looter");
        equals(count("AssignOpen"), opened, "assign window");
        advance(10);
        equals(winners(), "", "assigned during the fight");

        setLocked(false);
        advance(1);
        equals(winners(), "B", "winner");
        assert(last("ChatMessage")[1]:find("picked at random out of 3 players", 1, true), "chat: " .. last("ChatMessage")[1]);
        Monitor:stop();

        -- The fight ends while we reload
        Monitor:assign(rollDuringBossFight(222, setLocked), Mode.identity("A"));
        setLocked(false);
        reloadMasterLooter({ [222] = 40, });
        equals(winners(), "B", "assigned while the group isn't known yet");
        advance(4);
        equals(winners(), "B,A", "winner");
        Monitor:stop();
    end);
end);

test("A pick made before a reload still counts when the fight outlasts the roll", function ()
    withLockdown(function (setLocked)
        Monitor:assign(rollDuringBossFight(223, setLocked), Mode.identity("A"));
        reloadWithLateAwards({ [223] = 5, }); -- Past the deadline already
        advance(1);
        equals(last("RollOnLoot")[2], 1, "our roll");
        assert(not hasMessage("warning", "didn't assign"), "told off for not assigning");

        advance(30);
        equals(count("Award"), 0, "awards during the fight");
        setLocked(false);
        advance(2);
        equals(count("Award"), 1, "awards");
        equals(last("Award")[1].winner, "A-Realm", "awarded to");
        Monitor:stop();
    end);
end);

test("An award that's still due survives a reload and the end of the session, and stays with our character", function ()
    withLockdown(function (setLocked)
        Monitor:assign(rollDuringBossFight(224, setLocked), Mode.identity("A"));
        advance(51);
        equals(#GL.DB.GargulMasterLoot.LateAwards, 1, "late awards");

        reloadWithLateAwards({ [224] = 9, });
        equals(count("RollOnLoot"), 1, "our rolls");
        equals(Monitor:claimAward(25, "Leader"), true, "receiving it awards it to us");
        Mode:finish("test");
        advance(60);
        equals(count("Award"), 0, "awards during the fight");

        -- Another character doesn't touch it
        local fqn = GL.User.fqn;
        GL.User.fqn = "Alt-Realm";
        setLocked(false);
        advance(5);
        Monitor:resumeLateAwards();
        advance(20);
        equals(count("Award"), 0, "awards on another character");
        equals(#GL.DB.GargulMasterLoot.LateAwards, 1, "late awards kept");
        GL.User.fqn = fqn;

        Monitor:resumeLateAwards();
        advance(9);
        equals(count("Award"), 0, "awards before our bags are known");
        advance(20);
        equals(count("Award"), 1, "awards");
        equals(last("Award")[1].winner, "A-Realm", "awarded to");
        assert(last("Award")[1].date < now - 60, "dated when we logged back in");
        equals(GL.DB.GargulMasterLoot.LateAwards, nil, "late awards left");
    end);
end);

test("After a reload we don't skip ourselves while our bags aren't known yet", function ()
    setPlayers("uncommon", "!SELF,!B");
    activeMasterLooterSession({ "A", "B", });
    startRoll(215, { need = true, greed = true, });
    reportRoll("B", 215);
    equals(winners(), "", "assigned before the reload");

    freeBagSlots = 0;
    reloadMasterLooter({ [215] = 40, });
    equals(winners(), "", "assigned without knowing our bags");

    freeBagSlots = 20;
    advance(3.1);
    equals(winners(), "Leader", "winner");
    Monitor:stop();
end);

test("After a reload we roll on open rolls of other items too, also when they started during the loading screen", function ()
    SettingValues["GargulMasterLoot.autoRoll"] = true;
    activeMasterLooterSession({ "A", });
    RollInfo[65] = { need = true, greed = true, };
    reloadMasterLooter({ [65] = 30, });
    equals(last("RollOnLoot")[1], 65, "rollID");
    equals(last("RollOnLoot")[2], 1, "roll type");
    Monitor:stop();
end);

test("Rolls we handled before the reload aren't picked up again, neither is anything after the next loading screen", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    startRoll(64, { need = true, greed = true, });
    Monitor:onRollReceived(response("A-Realm", { sessionID = "s1", rollID = 64, itemLink = ITEM_LINK, }));
    Monitor:assign(Monitor.OpenRolls["64"], Mode.identity("A"));

    reloadMasterLooter({ [64] = 30, });
    equals(Monitor.OpenRolls["64"], nil, "assigned roll picked up");
    equals(count("AssignOpen"), 1, "assign window");

    table.insert(ActiveRolls, 66);
    RollTimeLeft[66] = 30000;
    GL.Events:fire("PLAYER_ENTERING_WORLD");
    equals(Monitor.OpenRolls["66"], nil, "picked up after a zone change");
    Monitor:stop();
end);

test("A session that just started doesn't take over rolls that were already open", function ()
    setAction("uncommon", "assign");
    activeMasterLooterSession({ "A", });
    table.insert(ActiveRolls, 67);
    RollTimeLeft[67] = 30000;
    GL.Events:fire("PLAYER_ENTERING_WORLD");
    equals(Monitor.OpenRolls["67"], nil, "open roll");
    equals(count("AssignOpen"), 0, "assign window");
    Monitor:stop();
end);

--[[ CLIENT ]]

test("Clients Greed on random items when they have bag space, pass otherwise, without reporting it", function ()
    local cleanup = asOfflineClient({ uncommon = "random", });
    startRoll(81, { need = true, greed = true, });
    equals(last("RollOnLoot")[2], 2, "roll type");
    freeBagSlots = 0;
    startRoll(82, { need = true, greed = true, });
    equals(last("RollOnLoot")[2], 0, "roll type with full bags");
    equals(#sentOf("gmlPassReport"), 0, "pass reports");
    cleanup();
end);

test("Clients hold assigned items and Need once the master looter picks them, confirming BoP", function ()
    local cleanup = asOfflineClient({ uncommon = "assign", });
    startRoll(91, { need = true, greed = true, });
    equals(count("RollOnLoot"), 0, "rolls while waiting");
    equals(GL.GroupLoot.Held[91], true, "roll frame held");
    equals(sentOf("gmlRollReceived")[1].content.rollID, 91, "reported roll");
    equals(sentOf("gmlRollReceived")[1].content.bagSpace, true, "reported bag space");

    Client:onAssign(assignMessage("Leader-Realm", 91, "Member-Realm"));
    equals(last("RollOnLoot")[2], 1, "roll type");
    equals(Monitor:claimAward(25, "Member"), true, "award remembered");
    equals(GL.GroupLoot.Held[91], nil, "roll frame still held");
    assert(hasMessage("success", "was assigned to you"), "missing message");

    GL.Events:fire("CONFIRM_LOOT_ROLL", 91, 1);
    equals(count("ConfirmLootRoll"), 1, "confirmations");
    cleanup();
end);

test("Clients pass when the item goes to someone else or nobody assigns it in time, other senders are ignored", function ()
    local cleanup = asOfflineClient({ uncommon = "assign", });
    setGroup({ { "Leader", leader = true, }, { "Member", }, { "Other", assist = true, }, });
    startRoll(92, { need = true, greed = true, });
    Client:onAssign(assignMessage("Other-Realm", 92, "Member-Realm"));
    equals(count("RollOnLoot"), 0, "rolls after someone else assigned it");

    Client:onAssign(assignMessage("Leader-Realm", 92, "Other-Realm"));
    equals(last("RollOnLoot")[2], 0, "roll type");
    equals(#sentOf("gmlPassReport"), 1, "pass reports");

    startRoll(93, { need = true, greed = true, });
    advance(55);
    equals(count("RollOnLoot"), 1, "rolls before giving up");
    advance(2);
    equals(count("RollOnLoot"), 2, "rolls after giving up");
    equals(last("RollOnLoot")[1], 93, "rollID");
    equals(last("RollOnLoot")[2], 0, "roll type");
    cleanup();
end);

test("Held rolls are given back when the session ends", function ()
    local cleanup = asOfflineClient({ uncommon = "assign", });
    startRoll(94, { need = true, greed = true, });
    cleanup();
    equals(next(Client.Held), nil, "held rolls");
    equals(next(GL.GroupLoot.Held), nil, "held roll frames");
    assert(hasMessage("warning", "roll on it yourself"), "missing warning");
end);

--[[ KEEPING HELD ROLL FRAMES HIDDEN ]]

test("Held roll frames are hidden again whenever they come back, add-on frames included", function ()
    local Blizzard = rollFrame(5);
    _G.GroupLootFrame1 = Blizzard;
    GL.GroupLoot:holdRollFrame(5);
    equals(Blizzard.shown, false, "hidden right away");

    Blizzard.shown = true;
    advance(.25);
    equals(Blizzard.shown, false, "hidden after showing again");

    _G.ElvUI_LootRollFrame1 = rollFrame(5);
    advance(.25);
    equals(_G.ElvUI_LootRollFrame1.shown, false, "known add-on frame");

    local Unknown = rollFrame(nil);
    Unknown.rollid = 5;
    _G.EnumerateFrames = function (Previous) return Previous == nil and Unknown or nil; end;
    GL.GroupLoot:holdRollFrame(5);
    advance(.6);
    equals(Unknown.shown, false, "scanned add-on frame");
    Unknown.shown = true;
    advance(.25);
    equals(Unknown.shown, false, "scanned add-on frame after showing again");

    local Other = rollFrame(6);
    _G.GroupLootFrame2 = Other;
    advance(.25);
    equals(Other.shown, true, "frame of another roll");

    GL.GroupLoot:releaseRollFrame(5);
    Blizzard.shown = true;
    advance(.5);
    equals(Blizzard.shown, true, "frame after releasing");
    equals(GL.Timers["GroupLoot.HeldRollFrames"], nil, "ticker after releasing");
end);

test("A held roll frame that shows is hidden on the next frame, without waiting for the ticker", function ()
    local Frame = rollFrame(7, false);
    function Frame:HookScript(_, handler) self.onShow = handler; end
    function Frame:Show()
        self.shown = true;
        if (self.onShow) then
            self.onShow(self);
        end
    end

    _G.GroupLootFrame1 = Frame;
    GL.GroupLoot:holdRollFrame(7);
    Frame:Show();
    advance(.02);
    equals(Frame.shown, false, "hidden");
end);

--[[ VIOLATION POPUP ]]

test("Violations close together share one popup and one sound", function ()
    ViolationPopup:report({ name = "A", reason = "x", });
    ViolationPopup:report({ name = "B", reason = "y", });
    equals(count("PlaySound"), 1, "sounds");
    equals(count("DialogShow"), 0, "popups before the next frame");
    advance(.2);
    equals(count("DialogShow"), 1, "popups");

    local Lines = last("DialogShow")[1].Lines;
    assert(Lines[1].content:find("A|r x", 1, true) and Lines[2].content:find("B|r y", 1, true), "popup: " .. Lines[1].content);

    advance(5);
    ViolationPopup:report({ name = "C", reason = "z", });
    equals(count("PlaySound"), 2, "sounds after a while");
end);

--[[ UNIT MENU ]]

test("Your portrait's menu offers Gargul Master Loot, but not with the gamepad interface on", function ()
    local OldMenu, OldStyle, OldEnum = _G.Menu, _G.C_InputInterfaceStyle, _G.Enum;
    local OldLockdown = _G.InCombatLockdown;
    local modify;
    local style, buttons, dividers = 0, 0, 0;
    local Root = {
        CreateDivider = function () dividers = dividers + 1; end,
        CreateButton = function () buttons = buttons + 1; return {}; end,
    };

    local ok, message = pcall(function ()
        _G.Menu = { ModifyMenu = function (_, callback) modify = callback; end, };
        _G.InCombatLockdown = function () return false; end;
        load("Interface/GargulMasterLoot/UnitMenu.lua");
        GL.Interface.GargulMasterLoot.UnitMenu:_init();

        _G.C_InputInterfaceStyle = nil;
        modify(nil, Root);
        equals(buttons, 1, "buttons on clients without a gamepad interface");

        _G.Enum = setmetatable({ InputDeviceInterfaceType = { Gamepad = 1, }, }, { __index = OldEnum, });
        _G.C_InputInterfaceStyle = { GetCurrentStyle = function () return style; end, };
        modify(nil, Root);
        equals(buttons, 2, "buttons with mouse and keyboard");

        style = 1;
        modify(nil, Root);
        equals(buttons, 2, "buttons with the gamepad interface");
        equals(dividers, 2, "dividers with the gamepad interface");
    end);

    _G.Menu, _G.C_InputInterfaceStyle, _G.Enum, _G.InCombatLockdown = OldMenu, OldStyle, OldEnum, OldLockdown;
    assert(ok, message);
end);

print(("\n%d passed, %d failed"):format(passed, failed));
os.exit(failed == 0 and 0 or 1);
