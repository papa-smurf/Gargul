--[[
    Runs every case of Tests/E2E/PackMuleRules.lua outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/PackMuleRules.lua

    Uses the same cases, step runner and fake loot window as the game, with a fake clock so nothing has to wait.
    Loads the real PackMule, DroppedLoot, User, Events, Timers and player name code. The game itself only runs
    the cases marked with inGame. Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");

local failures = 0;
local function fail(message)
    failures = failures + 1;
    print("FAIL: " .. message);
end

--[[ CLOCK ]]

local now, sequence = 1000, 0;
local Timers = {};

local function schedule(seconds, func, repeating)
    sequence = sequence + 1;

    local Timer = { at = now + seconds, order = sequence, func = func, every = repeating and seconds or nil, };
    function Timer:Cancel() Timers[self] = nil; end
    Timers[Timer] = true;

    return Timer;
end

--- Jump to the next timer and run it
---
---@return boolean
local function runNextTimer()
    local Next;
    for Timer in pairs(Timers) do
        if (not Next or Timer.at < Next.at or (Timer.at == Next.at and Timer.order < Next.order)) then
            Next = Timer;
        end
    end

    if (not Next) then
        return false;
    end

    now = Next.at;
    if (Next.every) then
        Next.at = now + Next.every;
    else
        Timers[Next] = nil;
    end
    Next.func();

    return true;
end

--[[ WORLD ]]

_G.GetTime = function () return now; end;
_G.GetServerTime = function () return 1700000000 + math.floor(now); end;
_G.C_Timer = {
    After = function (seconds, func) schedule(seconds, func); end,
    NewTimer = function (seconds, func) return schedule(seconds, func); end,
    NewTicker = function (seconds, func) return schedule(seconds, func, true); end,
};

_G.strupper, _G.strlen, _G.strrep, _G.tremove, _G.date = string.upper, string.len, string.rep, table.remove, os.date;
_G.getglobal = function (name) return _G[name]; end;
_G.Gargul_L.CHAT = _G.Gargul_L;
_G.LibStub = function () return {}; end;
_G.MasterLooterFrame = CreateFrame("Frame");

_G.C_AddOns, _G.C_Container, _G.C_CurrencyInfo, _G.C_PartyInfo = {}, {}, {}, {};
_G.C_Item = {
    GetItemInfo = function (itemID)
        local name = "Item " .. itemID;
        return name, ("|cffffffff|Hitem:%d:::::::::::::|h[%s]|h|r"):format(itemID, name), 1, 1, 1, "Armor", "Miscellaneous", 1, "", 134400, 0, 4, 0, 0;
    end,
    GetItemInfoInstant = function (itemID) return itemID, "Armor", "Miscellaneous", "", 134400, 4, 0; end,
};

_G.GetBuildInfo = function () return "1.15.8", "1", "", 11508; end;
_G.UnitName = function (unit) return unit == "player" and "Tester" or nil; end;
_G.UnitGUID = function (unit) return unit == "player" and "Player-1-00000001" or nil; end;
_G.GetRealmName = function () return "Test Realm"; end;
_G.IsInRaid = function () return false; end;
_G.IsInGroup = function () return false; end;
_G.IsShiftKeyDown = function () return false; end;
_G.GetInstanceInfo = function () return "Test", "none", 0; end;
_G.GetLootThreshold = function () return 2; end;

--[[ ADD-ON ]]

local Stored = {};
local ProfileData = { PackMule = { Rules = {}, }, AutoRoll = {}, };
local StepStatus = {};
local nothing = function () end;

local GL = {
    Data = {},
    DB = { get = nothing, set = nothing, },
    GargulMasterLoot = {},
    Profiler = { tracking = false, measure = function (_, _, func, ...) func(...); end, },
    SoftRes = {},
    TMB = {},
    Test = { themeRollerClose = nothing, themeBidderClose = nothing, },
    UI = { itemIcon = nothing, },
    Interface = {
        Alerts = { fire = nothing, },
        ReminderToAssignLootUsingGargul = { draw = nothing, close = nothing, },
        ShortcutKeysLegend = { draw = nothing, close = nothing, },
        Tests = { Runner = {
            isVisible = true,
            setActiveScenario = nothing,
            appendStepLog = nothing,
            setStepStatus = function (_, step, status, message) StepStatus[step] = { status = status, message = message, }; end,
        }, },
    },
};
_G.Gargul = GL;

GL.debug, GL.xd, GL.error, GL.warning = nothing, nothing, nothing, nothing;
GL.highlightItem, GL.onItemLoadDo = nothing, nothing;
function GL:registerForInit() end

GL.Settings = {
    get = function (_, key, default)
        if (Stored[key] ~= nil) then return Stored[key]; end
        return default;
    end,
    set = function (_, key, value)
        Stored[key] = value;

        if (key == "PackMule.Profiles.p.data.Rules") then
            ProfileData.PackMule.Rules = value;
        elseif (key == "AutoRoll.Profiles.p.data") then
            ProfileData.AutoRoll = value;
        end
    end,
};

GL.Profiles = {
    NAMESPACE_AUTOROLL = "AutoRoll",
    NAMESPACE_PACKMULE = "PackMule",
    getProfiles = function (_, namespace) return { p = { data = ProfileData[namespace], }, }; end,
    getProfileData = function (_, namespace) return ProfileData[namespace]; end,
    getActiveProfileID = function () return "p"; end,
    setProfileData = function (_, namespace, Data) ProfileData[namespace] = Data; end,
};

local function load(path)
    Frames.load(ROOT, path, GL);
end

for _, path in ipairs({
    "Data/Constants.lua", "Utils/Tables.lua", "Utils/Strings.lua", "Utils/Misc.lua", "Utils/Timers.lua",
    "Utils/PlayerNames.lua", "Utils/Shims.lua",
}) do
    load(path);
end

-- The rest of Utils/Items.lua needs the game's tooltips
do
    local File = assert(io.open(ROOT .. "/Utils/Items.lua", "rb"));
    local source = File:read("*a"):gsub("\r\n", "\n");
    File:close();

    local body = assert(source:match("\n(function GL:getItemIDFromLink.-\nend)\n"), "GL:getItemIDFromLink not found");
    assert(loadstring("local _, GL = ...; " .. body, "@Utils/Items.lua"))("Gargul", GL);
end

for _, path in ipairs({ "Classes/Events.lua", "Classes/User.lua", "Classes/DroppedLoot.lua", "Classes/PackMule.lua", }) do
    load(path);
end

-- Events swallows errors in its listeners, a test shouldn't
setfenv(GL.Events.listen, setmetatable({
    pcall = function (func)
        local ok, message = pcall(func);
        if (not ok) then
            fail("Lua error in an event listener: " .. tostring(message));
        end

        return ok, message;
    end,
}, { __index = _G, }));

GL.Events:_init(CreateFrame("Frame"));
GL.User:_init();
GL.DroppedLoot:_init();
GL.PackMule:_init();

for _, path in ipairs({
    "Tests/Base.lua", "Tests/Fakes/Env.lua", "Tests/Fakes/Loot.lua",
    "Tests/E2E/Base.lua", "Tests/E2E/PackMuleBase.lua", "Tests/E2E/PackMuleRules.lua",
}) do
    load(path);
end

--[[ RUN ]]

local E2E = GL.Tests.E2E.PackMuleRules;
local MAX_SECONDS = 600;

-- A failed case stops the scenario, so every case gets its own run
E2E.allCases = true;
local AllCases = E2E.CASES;

for _, Case in ipairs(AllCases) do
    StepStatus = {};
    E2E.CASES = { Case, };

    local startedAt = now;
    E2E:start(true);
    while (E2E.isRunning and now - startedAt < MAX_SECONDS and runNextTimer()) do end

    if (E2E.isRunning) then
        fail(Case.title .. ": never finished");
        E2E:stop();
    end

    for step, title in ipairs(E2E:getStepTitles()) do
        local Status = StepStatus[step];

        if (Status and Status.status == "fail") then
            fail(Status.message);
            break;
        elseif (not Status or Status.status ~= "success") then
            fail(("%s: step \"%s\" didn't finish"):format(Case.title, title));
            break;
        end
    end
end

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print(("PackMuleRules: all %d cases passed"):format(#AllCases));
