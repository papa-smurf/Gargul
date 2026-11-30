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
local RollInfo = {};
local GuildByUnit = {};
local GuildRoster = {};

local function stubNamespace()
    return setmetatable({}, { __index = function () return function () end; end, });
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
_G.C_AddOns, _G.C_Container, _G.C_CurrencyInfo, _G.C_Item, _G.C_PartyInfo, _G.C_UI = stubNamespace(), stubNamespace(), stubNamespace(), stubNamespace(), stubNamespace(), stubNamespace();
_G.LibStub = function () return stubNamespace(); end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

--[[ GL ]]

local Messages = {};
local Listeners = {};
local SettingValues = {};

local GL = {
    isRetail = false,
    isEra = true,
    isForever = false,
    Data = {
        Constants = {
            GroupLootActions = { PASS = 0, NEED = 1, GREED = 2, TRANSMOG = 4, },
            GargulMasterLoot = { heartbeatTimeout = 60, graceSeconds = 30, missingPassGraceSeconds = 5, },
            Comm = { Actions = setmetatable({}, { __index = function (_, key) return key; end, }), },
        },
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
        GargulMasterLoot = { OptIn = { show = function (_, Details, callback) record("OptIn", Details, callback); end, }, },
    },
    User = {
        name = "Leader",
        realm = "Realm",
        isInGroup = true,
        isLead = true,
        hasAssist = true,
        Guild = {},
        GuildMembers = {},
        GuildMemberNames = {},
        guildMembersCachedAt = 0,
        refresh = function () end,
        groupMembers = function ()
            return {
                { name = "Leader", realm = "Realm", fqn = "Leader-Realm", isLeader = true, hasAssist = true, },
                { name = "Member", realm = "Realm", fqn = "Member-Realm", isLeader = false, hasAssist = false, },
            };
        end,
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
    getItemIDFromLink = function (_, link) return tonumber(tostring(link):match("item:(%d+)")); end,
    onItemLoadDo = function (_, _, callback) callback({ quality = 2, bindType = 0, }); end,
};
GL.GargulMasterLoot = { Client = { start = function () record("ClientStart"); end, }, };
GL.PackMule = { isItemPassable = function (_, Details) return Details.uncovered ~= true; end, };
GL.Data.Constants.addonHexColor = "FFF569";

--- Just enough of a frame for the opt-in dialog's checkbox
local function fakeFrame()
    local Frame = { shown = false, checked = false, width = 22, height = 22, };

    function Frame:SetSize(width, height) self.width, self.height = width, height; end
    function Frame:SetPoint() end
    function Frame:GetWidth() return self.width; end
    function Frame:GetHeight() return self.height; end
    function Frame:Show() self.shown = true; end
    function Frame:Hide() self.shown = false; end
    function Frame:SetChecked(checked) self.checked = checked == true; end
    function Frame:GetChecked() return self.checked; end

    return Frame;
end

_G.CreateFrame = function () return fakeFrame(); end;
GL.Interface.createCheckbox = function (_, Options)
    local Checkbox = fakeFrame();
    Checkbox.label = Options.label;
    Checkbox.checked = Options.checked == true;
    Checkbox.Label = { GetStringWidth = function () return 200; end, };

    return Checkbox;
end;

--- Records what GL.Dialog would have shown instead of creating a StaticPopup
GL.Dialog = {
    new = function (dialogType)
        local Dialog = { dialogType = dialogType, };

        function Dialog:setMessage(message) self.message = message; return self; end
        function Dialog:setCloseOnEscape() return self; end
        function Dialog:setPaddingTop() return self; end
        function Dialog:setButtons(Buttons) self.Buttons = Buttons; return self; end
        function Dialog:appendFrame(Frame) self.AppendFrame = Frame; return self; end
        function Dialog:setOnShow(onShow) self.onShow = onShow; return self; end
        function Dialog:hide() end
        function Dialog:unregister() end
        function Dialog:show()
            record("DialogShow", self);
            if (self.onShow) then
                self.onShow(self, {});
            end

            return self;
        end

        return Dialog;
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
loadFunction("Classes/User.lua", "function User:guildMembers", "local User = GL.User; ");
loadFunction("Classes/User.lua", "function User:playerIsGuildMember", "local User = GL.User; ");
load("Utils/Shims.lua");
GL.GetLootMethod = function () return lootMethod; end;
load("Classes/GroupLoot.lua");
load("Classes/GargulMasterLoot/Mode.lua");
load("Classes/GargulMasterLoot/Monitor.lua");

-- Keep the recording stub for Mode's tests, the real dialog is tested on its own
local OptInStub = GL.Interface.GargulMasterLoot.OptIn;
load("Interface/GargulMasterLoot/OptInDialog.lua");
local OptInDialog = GL.Interface.GargulMasterLoot.OptIn;
GL.Interface.GargulMasterLoot.OptIn = OptInStub;

local Mode = GL.GargulMasterLoot.Mode;
local Monitor = GL.GargulMasterLoot.Monitor;
local playerIsGuildMember = GL.User.playerIsGuildMember;

--[[ RUNNER ]]

local passed, failed = 0, 0;

local function reset()
    Calls, Messages, RollInfo, SettingValues, GuildByUnit, GuildRoster = {}, {}, {}, {}, {}, {};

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
    Monitor.running = false;
    Monitor.OpenRolls, Monitor.AutoRolled = {}, {};
    Mode.Session, Mode.Check, Mode.PendingOptIns, Mode.Members = nil, nil, {}, {};
    _G.GroupLootContainer, _G.GroupLootContainer_RemoveFrame, _G.NUM_GROUP_LOOT_FRAMES = nil, nil, nil;

    for index = 1, 4 do
        _G["GroupLootFrame" .. index] = nil;
    end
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

local function optInMessage(Responses)
    GL.User.name = "Member";

    return {
        Sender = { isSelf = false, name = "Leader", },
        senderFqn = "Leader-Realm",
        content = { sessionID = "s-guild", },
        respond = function (_, Content) table.insert(Responses, Content.state); end,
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
    GL.onItemLoadDo = function (_, _, callback) callback({ quality = 2, uncovered = true, }); end;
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
    for _, fragment in ipairs({ "tradable Uncommon or better", "legendaries", "recipes", "quest items", "pets", }) do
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
    equals(Dialog.AppendFrame, nil, "appended frame");
    Dialog.Buttons[1].onClick();
    equals(Answers[1], true, "answer");
    equals(count("SettingsSet"), 0, "settings changed");
end);

test("The guild checkbox shows unticked, Accept without ticking it changes nothing", function ()
    local Dialog, Answers = showOptIn(true);
    assert(Dialog.AppendFrame, "no checkbox");
    equals(Dialog.AppendFrame.shown, true, "checkbox shown");
    assert(Dialog.AppendFrame.Checkbox.label:find("Always accept", 1, true), "label: " .. tostring(Dialog.AppendFrame.Checkbox.label));
    equals(Dialog.AppendFrame.Checkbox:GetChecked(), false, "ticked");
    Dialog.Buttons[1].onClick();
    equals(Answers[1], true, "answer");
    equals(count("SettingsSet"), 0, "settings changed");
end);

test("Ticking the guild checkbox and accepting turns on auto accept", function ()
    local Dialog, Answers = showOptIn(true);
    Dialog.AppendFrame.Checkbox:SetChecked(true);
    Dialog.Buttons[1].onClick();
    equals(Answers[1], true, "answer");
    equals(SettingValues["GargulMasterLoot.autoAcceptFromGuild"], true, "setting");
end);

test("Declining never turns on auto accept, even when ticked", function ()
    local Dialog, Answers = showOptIn(true);
    Dialog.AppendFrame.Checkbox:SetChecked(true);
    Dialog.Buttons[2].onClick();
    equals(Answers[1], false, "answer");
    equals(count("SettingsSet"), 0, "settings changed");
end);

test("The guild checkbox is unticked again the next time", function ()
    local Dialog = showOptIn(true);
    Dialog.AppendFrame.Checkbox:SetChecked(true);
    Dialog.Buttons[2].onClick();
    advance(1);
    local NextDialog = showOptIn(true);
    equals(NextDialog.AppendFrame.Checkbox:GetChecked(), false, "ticked");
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

print(("\n%d passed, %d failed"):format(passed, failed));
os.exit(failed == 0 and 0 or 1);
