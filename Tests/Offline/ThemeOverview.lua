--[[
    Offline tests for the theme overview in /gl t, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/ThemeOverview.lua

    Opens the overview with stand-in windows on several screen sizes. Covers that nothing overlaps or leaves the
    screen, late windows, the 5 minute timers, hidden controls and that scales, views and the theme come back.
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

--- Anything that isn't listed is another stub, calling one does nothing
local function stub(Known)
    return setmetatable(Known or {}, {
        __index = function (Self, key)
            local Value = stub();
            rawset(Self, key, Value);
            return Value;
        end,
        __call = function () end,
    });
end

local tick;
local Alerts = { fire = function () error("the game's alert system isn't used"); end, };
local TestsWindow = { hide = function () end, };
local GL = Frames.start(ROOT, stub({
    Interface = stub({
        Alerts = Alerts,
        Award = stub({ Overview = {}, }),
        GDKP = stub({ Bidder = {}, MultiAuction = stub({ Client = {}, }), }),
        RaidGroups = {},
        SettingsWindow = {},
        SoftRes = stub({ LinkAlert = { show = function (_, url) Alerts:fire("GargulAlert", { title = "Link", message = url, onClick = function () end, }); end, }, }),
        Tests = { Window = TestsWindow, },
        TradeTime = { Overview = {}, },
    }),
    RollerUI = { rollTrackerExpanded = false, },
    Settings = { get = function (_, key, default) if (key == "UI.Roller.minimized") then return true; end return default; end, set = function () end, },
    User = stub({ fqn = "me-realm", }),
    interval = function (_, _, _, fn) tick = fn; end,
    cancelTimer = function () tick = nil; end,
}));
local UI = GL.UI;
_G.hooksecurefunc = function () end;
Frames.load(ROOT, "UI/Widgets/Alert.lua", GL);
Frames.load(ROOT, "Test.lua", GL);
local Test = GL.Test;

local Durations = {};
local Opened = {};

--- A real window with a fixed size
local function window(name, width, height)
    local Window = UI.Window(name):width(width);
    Window.fitToBody = function () end;
    Window.h = height;
    table.insert(Opened, Window);
    return Window;
end

local Settings = window("Settings", 880, 620);
local Groups = window("Groups", 760, 480);
local Auctions = window("Auctions", 680, 520);
local History = window("History", 740, 500);
local Roller = window("Roller", 372, 240):rememberMinimized();
local Bidder = window("Bidder", 320, 180);
local Timers = window("Timers", 300, 210);

local Interface = GL.Interface;
Interface.SettingsWindow.Window, Interface.RaidGroups.Window = Settings, Groups;
Interface.GDKP.MultiAuction.Client.Window, Interface.Award.Overview.Window = Auctions, History;
GL.RollerUI.Frame, Interface.GDKP.Bidder.Frame, Interface.TradeTime.Overview.Frame = Roller, Bidder, Timers;
Interface.SettingsWindow.open = function () Settings:Show(); end;
Interface.SettingsWindow.close = function () Settings:Hide(); end;

for name, Window in pairs({ RaidGroups = Groups, MultiAuction = Auctions, AwardHistory = History, Roller = Roller, Bidder = Bidder, TradeTimers = Timers, }) do
    Test["theme" .. name] = function (_, seconds)
        Durations[name] = seconds;
        if (Window ~= History) then Window:Show(); end
    end;
    Test["theme" .. name .. "Close"] = function () Window:Hide(); end;
end
Test.realItemIDs = function () return { 1, 2, }; end;

--- Every shown top level frame with a position, in screen units
local function boxes()
    local Boxes = {};
    for Widget in pairs(UI.Widgets) do
        local Frame = Widget.identifier and Widget or (Widget.parent and Widget.parent.Content == Widget and Widget.parent);
        if (Frame and Frame:IsShown() and Frame.place) then
            local scale = Frame:GetScale();
            local left, top = Frame.place[1] * scale, Frame.place[2] * scale;
            Boxes[Frame] = { left = left, top = top, right = left + Frame:GetWidth() * scale, bottom = top - Frame:GetHeight() * scale, };
        end
    end
    return Boxes;
end

local createFrame = _G.CreateFrame;
local function recordPlace(Frame)
    Frame.SetPoint = function (Self, point, _, relativePoint, x, y)
        if (point == "TOPLEFT" and relativePoint == "BOTTOMLEFT") then Self.place = { x, y, }; end
    end;
end
for _, Window in ipairs(Opened) do recordPlace(Window); end
_G.CreateFrame = function (kind, name, parent)
    local Frame = createFrame(kind, name, parent);
    if (parent == UIParent) then recordPlace(Frame); end
    return Frame;
end;

local function settle()
    for _ = 1, 30 do if (tick) then tick(); end end
end

--[[ TESTS ]]

for _, Screen in ipairs({ { 3440, 1440, }, { 2867, 1200, }, { 1835, 768, }, { 1365, 768, }, }) do
    test(("Nothing overlaps on %dx%d"):format(Screen[1], Screen[2]), function ()
        UIParent.w, UIParent.h = Screen[1], Screen[2];
        Test:themeOverview();
        tick();
        check(tick ~= nil, "waits for a window that isn't there yet");
        History:Show();
        settle();
        equals(tick, nil, "stops once everything is there");

        local List = {};
        for _, Box in pairs(boxes()) do table.insert(List, Box); end
        equals(#List, 9, "every window, the alert and the panel are placed");

        for index, Box in ipairs(List) do
            check(Box.left >= 0 and Box.bottom >= 0 and Box.right <= Screen[1] and Box.top <= Screen[2], "a window leaves the screen");

            for other = index + 1, #List do
                local Other = List[other];
                check(Box.right <= Other.left or Other.right <= Box.left or Box.bottom >= Other.top or Other.bottom >= Box.top, "two windows overlap");
            end
        end

        if (Screen[2] >= 1200) then equals(Settings:GetScale(), 1, "full size when there's room"); end
        equals(Roller.isCompact, false, "minimized windows are shown in full");
        Test:themeOverviewClose();
        equals(next(boxes()), nil, "everything closes");
        equals(Settings:GetScale(), 1, "the scale comes back");
        equals(Roller.isCompact, true, "the minimized view comes back");
    end);
end

test("Windows that change size with their scale don't keep resizing", function ()
    local height, changes, last = Settings.h, 0, nil;
    local setScale = Settings.SetScale;
    UIParent.w, UIParent.h = 1835, 768;

    -- Smaller letters are relatively wider: another line at one scale, gone again at the next
    Settings.SetScale = function (Self, scale)
        setScale(Self, scale);
        if (scale ~= last) then
            last, changes = scale, changes + 1;
            Self.h = height + (changes % 2) * 30;
        end
    end;

    History:Show();
    Test:themeOverview();
    settle();
    check(changes <= 2, ("settles right away, not after %d sizes"):format(changes));
    Test:themeOverviewClose();
    Settings.SetScale, Settings.h = nil, height;
end);

test("Timers run for 5 minutes and the rolls are open", function ()
    Test:themeOverview();
    equals(Durations.Roller, 300, "roll window");
    equals(Durations.Bidder, 300, "bid window");
    equals(Durations.MultiAuction, 300, "multi-auction");
    equals(GL.RollerUI.rollTrackerExpanded, true, "the rolls are shown");
    Test:themeOverviewClose();
    equals(GL.RollerUI.rollTrackerExpanded, false, "and collapsed again");
    check(rawget(Alerts, "fire") ~= nil and not pcall(Alerts.fire), "alerts go to the game again");
end);

test("Controls stay hidden while the overview is open", function ()
    local Controls = UI.Window("SomeTestHarness");

    Test:themeOverview();
    Controls:Show();
    Test:linkHarness(Controls, Roller);
    equals(Controls:IsShown(), false, "shown before it's linked");
    Controls:Show();
    equals(Controls:IsShown(), false, "shown after it's linked");
    Test:themeOverviewClose();
    Controls:Show();
    equals(Controls:IsShown(), true, "a harness on its own keeps its controls");
end);

test("A picked theme stays until the overview closes", function ()
    local before = UI.themeName;
    local Parent = UI.Window("PickerParent");
    local Select = Test:themeSelector(Parent.Body);

    Test:themeOverview();
    Select.onChangeHandler(Select, before == "Blizzard" and "Obsidian" or "Blizzard");
    local picked = UI.themeName;
    check(picked ~= before, "the theme changed");
    Test:themeRestore();
    equals(UI.themeName, picked, "closing /gl t or a harness keeps it");
    Test:themeOverviewClose();
    equals(UI.themeName, before, "closing the overview brings your own back");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("All theme overview tests passed");
