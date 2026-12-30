--[[
    Offline tests for the roll window, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/RollerUI.lua

    Draws the real window against fake frames. Covers its size, the minimized view and what it shows for items you
    can't use, roll offs that ended and reopening it after the same item is rolled again. Not part of the TOC.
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

local ITEM = "|cffa335ee|Hitem:19019|h[Thunderfury]|h|r";
local BUTTONS = { { "MS", 1, 100, }, { "OS", 1, 99, }, };

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local Stored, Rolls = {}, {};
local canUse = true;

local function nothing() end

local GL = Frames.start(ROOT, {
    Settings = {
        get = function (_, key, default)
            if (Stored[key] == nil) then return default; end
            return Stored[key];
        end,
        set = function (_, key, value) Stored[key] = value; end,
    },
    AutoRoll = { hasAnyRulesInAnyProfile = function () return false; end, },
    Data = { Constants = { GearPanelToggle = { label = ">", }, }, },
    Events = { register = nothing, unregister = nothing, },
    LootCouncil = { userIsMember = function () return false; end, },
    Player = { fromID = function (name) return { name = name, class = "mage", }; end, },
    RollOff = {
        CurrentRollOff = { initiator = "Foobar", },
        buildSortedRollData = function () return Rolls; end,
        gearDisplayForRollEntry = function () return {}; end,
    },
    SoftRes = { available = function () return false; end, },
    TMB = { available = function () return false; end, },
    after = nothing,
    canUserUseItem = function (_, _, callback) callback(canUse); end,
    cancelTimer = nothing,
    GetItemInfo = nothing,
    GetItemInfoInstant = nothing,
    higherThanZero = function (_, value) return (tonumber(value) or 0) > 0; end,
    onItemLoadDo = function (_, link, callback) callback({ link = link, quality = 4, level = 80, inventoryType = "INVTYPE_HEAD", }); end,
});
_G.INVTYPE_HEAD = "Head";
GameTooltip.GetOwner = nothing;

for _, widget in ipairs({ "Chip", "Card", "ItemIcon", "ProgressBar", "Toast", "GearPanel", }) do
    Frames.load(ROOT, ("UI/Widgets/%s.lua"):format(widget), GL);
end
Frames.load(ROOT, "Classes/RollerUI.lua", GL);

local UI, RollerUI = GL.UI, GL.RollerUI;

local function open()
    RollerUI:hide();
    RollerUI:show(30, ITEM, "icon", nil, BUTTONS);
    UI:flush();

    return RollerUI.Window;
end

local function rollFor(count)
    Rolls = {};
    for index = 1, count do
        Rolls[index] = { player = "Player" .. index, displayName = "Player" .. index, class = "mage", amount = 100 - index, classification = "MS", };
    end

    RollerUI:refreshRollTracker();
    UI:flush();
end

test("It stays small in every theme", function ()
    for theme, height in pairs({ Obsidian = 120, Azeroth = 135, Retail = 135, }) do
        UI:activateTheme(theme);

        local Window = open();
        check(Window:GetHeight() <= height, ("%s: at most %d high, got %d"):format(theme, height, Window:GetHeight()));
        equals(Window:GetWidth(), 372, theme .. ": as wide as the tracker needs");

        Window:compact(true);
        check(Window:GetHeight() < height - 20 and Window:GetWidth() == 340, theme .. ": smaller while minimized");
        Window:compact(false);
    end

    UI:activateTheme("Obsidian");
end);

test("The title bar says who started it and counts the rolls", function ()
    local Window = open();
    equals(Window.Title:getText(), "Roll", "no rolls yet");
    check(Window.Subtitle:getText():find("Foobar", 1, true), "who started it");

    Stored["Rolling.showRollTracker"] = true;
    Window = open();
    local height = Window:GetHeight();
    rollFor(2);
    equals(Window.Title:getText(), "Rolls: 2", "two rolls");
    check(Window:GetHeight() > height, "room for the rolls");
    equals(RollerUI.Tracker.Rows[1]:GetHeight(), UI:resolvedTheme("Obsidian", "dense").List.rowHeight, "dense rows");

    Stored["Rolling.showRollTracker"] = nil;
    Rolls = {};
end);

test("The time follows the countdown until it ended", function ()
    open();
    RollerUI:tick(RollerUI.Bar, 12.34);
    equals(RollerUI.TimeText:getText(), "12.3s", "the time left");
    equals(RollerUI.ItemInfo:getText(), "Head  ·  Item level 80", "what the item is");

    RollerUI:markRollOffEnded();
    RollerUI:tick(RollerUI.Bar, 5);
    equals(RollerUI.TimeText:getText(), "Ended", "stays ended");
end);

test("Long item info never runs into the time or the chips", function ()
    open();
    RollerUI:tick(RollerUI.Bar, 282.5);
    RollerUI.ItemInfo:text(("Main Hand  ·  "):rep(10));
    RollerUI.TMBChip:text("TMB 3"):shown(true);
    RollerUI.SRChip:text("SR 2"):shown(true);
    UI:flush();

    local ItemInfo, Meta = RollerUI.ItemInfo, RollerUI.Meta;
    local gap = UI:resolvedTheme("Obsidian", "dense").space.sm;
    local used = ItemInfo:GetWidth() + RollerUI.TMBChip:GetWidth() + RollerUI.SRChip:GetWidth() + 2 * gap;

    equals(RollerUI.TimeText:GetParent(), RollerUI.ItemName:GetParent(), "the time is on the name's line");
    equals(Meta:GetWidth(), RollerUI.ItemName:GetParent():GetWidth(), "the info line is as wide as the name's line");
    check(ItemInfo:IsTruncated(), "cut off");
    check(used <= Meta:GetWidth(), ("everything fits (%d of %d)"):format(used, Meta:GetWidth()));
end);

test("Items you can't use say so in both views", function ()
    canUse = false;

    local Window = open();
    RollerUI:tick(RollerUI.Bar, 10);
    equals(RollerUI.ItemInfo:getText(), "You can't use this item!", "below the name");
    equals(RollerUI.TimeText:getText(), "10.0s", "next to the time");

    Window:compact(true);
    RollerUI:tick(RollerUI.Bar, 9);
    check(not RollerUI.Meta:IsShown(), "no second line while minimized");
    equals(RollerUI.TimeText:getText(), "Can't use", "so it replaces the time");

    Window:compact(false);
    canUse = true;
    open();
    equals(RollerUI.ItemInfo:getText(), "Head  ·  Item level 80", "back to normal for the next item");
end);

test("It stays minimized for the next roll and the next session", function ()
    open().Minimize:Click();
    check(open().isCompact, "the next roll");
    check(Stored["UI.Roller.minimized"], "saved");

    RollerUI:hide();
    RollerUI.Frame = nil;
    check(open().isCompact, "after a reload");
    check(RollerUI.Window.CompactActions:IsShown() and not RollerUI.Meta:IsShown(), "drawn that way");

    RollerUI.Window.Restore:Click();
    equals(Stored["UI.Roller.minimized"], false, "until it's restored");
end);

test("Rolling the same item again reopens with the new buttons", function ()
    local FakeRollOff = GL.RollOff;
    local Saved, respond = {}, nil;

    _G.RANDOM_ROLL_RESULT, _G.SOUNDKIT = "", {};
    _G.FlashClientIcon, _G.GetServerTime = nothing, function () return 1; end;
    GL.createPattern, GL.registerForInit, GL.playSound, GL.isItemOfInterest = nothing, nothing, nothing, nothing;
    GL.Data.Constants.Comm = { Actions = {}, };
    GL.DB = { get = function (_, key, default) return Saved[key] or default; end, set = function (_, key, value) Saved[key] = value; end, };
    GL.User = { id = "Me", fqn = "Me-Realm", };
    GL.ItemTooltip = { register = nothing, };
    GL.iEquals = function (_, a, b) return tostring(a):lower() == tostring(b):lower(); end;
    GL.AutoRoll.onRollStart = nothing;
    GL.LootCouncil.beginSession = nothing;
    GL.Events.fire = nothing;
    GL.hydrateItemLink = function (_, link, callback) callback(link); end;
    GL.timeLeft = function () return 20; end;
    GL.CommMessage = { new = function (Message)
        respond = Message.onResponse;
        return { send = nothing, };
    end, };
    Frames.load(ROOT, "Classes/BoostedRolls.lua", GL);
    GL.BoostedRolls.normalizedName = function (_, name) return name:lower(); end;

    GL.RollOff = nil;
    Frames.load(ROOT, "Classes/RollOff.lua", GL);
    local RollOff = GL.RollOff;
    RollOff.refreshRollsTable = nothing;
    RollOff.buildSortedRollData, RollOff.gearDisplayForRollEntry = FakeRollOff.buildSortedRollData, FakeRollOff.gearDisplayForRollEntry;

    local MS, OS = { "MS", 1, 100, 1, false, false, }, { "OS", 1, 99, 2, true, false, };
    local function start(SupportedRolls, Boosted, note)
        RollerUI:hide();
        RollOff:start({ Sender = { id = "Foobar", }, senderFqn = "Foobar-Realm", content = {
            item = ITEM, time = 30, SupportedRolls = SupportedRolls, b = Boosted, note = note,
        }, });
    end
    local function reopened()
        local Labels = {};

        RollerUI:hide();
        RollerUI:reopen();
        for _, Button in ipairs(RollerUI.RollButtons) do
            if (Button:IsShown()) then table.insert(Labels, Button.identifier); end
        end

        return table.concat(Labels, " ");
    end

    start({ MS, OS, }, nil, "First");
    equals(reopened(), "MS OS", "the first roll");
    RollOff.CurrentRollOff.Rolls = { { player = "Foobar", amount = 50, }, };

    start({ OS, MS, }, nil, "Second");
    equals(reopened(), "OS MS", "in the new order");
    equals(RollOff.CurrentRollOff.note, "Second", "with the new note");
    equals(#RollOff.CurrentRollOff.Rolls, 1, "rolls are kept");

    start({ MS, OS, }, { i = "BR", h = 1, p = 1, R = { ["me-realm"] = "41-140", }, });
    equals(reopened(), "BR MS OS", "with the boosted roll button in front");

    start({ MS, OS, }, { i = "BR", h = 2, p = 2, });
    equals(reopened(), "MS OS", "still waiting for the new boosted roll");
    respond({ content = { identifier = "BR", hash = 2, RangePerPlayer = { ["me-realm"] = "51-150", }, }, });
    equals(reopened(), "MS BR OS", "added in its new spot");
    equals(RollOff.CurrentRollOff.SupportedRolls[2][2], "51", "with its new range");

    GL.RollOff = FakeRollOff;
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("RollerUI: all tests passed");
