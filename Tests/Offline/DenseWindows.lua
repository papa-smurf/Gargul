--[[
    Offline tests for the bid window, the raider queue and the trade timers, run outside the game with the bundled
    Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/DenseWindows.lua

    Draws the real windows against fake frames. Covers their size, the minimized view and theme switches. The roll
    window has its own tests in RollerUI.lua. Not part of the TOC.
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

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local Stored = {
    ["GDKP.enableBidderQueue"] = true,
    ["LootTradeTimers.enabled"] = true,
    ["LootTradeTimers.maximumNumberOfBars"] = 5,
};
local TradeState = {};

local function nothing() end
local function no() return false; end

local Auction = {
    Current = { minimumBid = 100, minimumIncrement = 10, },
    Queue = {},
    getQueuedAutoBid = no,
    userIsTopBidder = no,
};

local GL = Frames.start(ROOT, {
    Settings = {
        get = function (_, key, default)
            if (Stored[key] == nil) then return default; end
            return Stored[key];
        end,
        set = function (_, key, value) Stored[key] = value; end,
    },
    Data = { Constants = { tradeTimeInMinutes = 240, }, }, -- Forever
    DB = { get = nothing, },
    Events = { register = nothing, unregister = nothing, },
    Exporter = {},
    GDKP = { Auction = Auction, },
    Interface = { GDKP = {}, },
    SoftRes = { linkIsHardReserved = no, linkIsReserved = no, },
    TMB = { byItemLink = nothing, },
    TradeTime = { getState = function () return TradeState; end, },
    User = { isMasterLooter = true, fqn = "me-realm", },
    after = nothing,
    canUserUseItem = function (_, _, callback) callback(true); end,
    cancelTimer = nothing,
    GetItemInfo = nothing,
    GetItemInfoInstant = nothing,
    getItemNameFromLink = function () return "Thunderfury"; end,
    getItemQualityFromLink = function () return 5; end,
    higherThanZero = function (_, value) return (tonumber(value) or 0) > 0; end,
    interval = nothing,
    onItemLoadDo = function (_, link, callback) callback({ link = link, quality = 5, level = 80, inventoryType = "INVTYPE_HEAD", }); end,
    registerForInit = nothing,
});
_G.INVTYPE_HEAD = "Head";
_G.GetServerTime = function () return 0; end;
GameTooltip.GetOwner = nothing;

for _, path in ipairs({
    "UI/Widgets/Chip.lua", "UI/Widgets/Card.lua", "UI/Widgets/ItemIcon.lua", "UI/Widgets/ProgressBar.lua",
    "UI/Widgets/Toast.lua", "Interface/GDKP/Bidder.lua", "Interface/GDKP/BidderQueue.lua", "Interface/TradeTime/Overview.lua",
}) do
    Frames.load(ROOT, path, GL);
end

local UI = GL.UI;
UI.itemTooltip = nothing;

local Bidder, BidderQueue, TradeTimers = GL.Interface.GDKP.Bidder, GL.Interface.GDKP.BidderQueue, GL.Interface.TradeTime.Overview;

for index = 1, 5 do
    Auction.Queue[index] = { identifier = index, itemID = 19019, itemLink = ITEM, order = index, };
    TradeState["item" .. index] = { itemGUID = "item" .. index, itemLink = ITEM, secondsRemaining = 1000 * index, measuredAt = 0, };
end

--- Every window with five items (the bid window has one) and the height it may take per theme
local Windows = {
    {
        name = "Bid window",
        Obsidian = 172,
        Blizzard = 184,
        open = function ()
            Bidder:hide();
            Bidder:show(30, ITEM);

            return Bidder.Window;
        end,
    },
    { name = "Raider queue", Obsidian = 148, Blizzard = 156, open = function () return BidderQueue:open(); end, },
    {
        name = "Trade timers",
        Obsidian = 188,
        Blizzard = 196,
        open = function ()
            TradeTimers:refreshNow();

            return TradeTimers.Window;
        end,
    },
};

test("They stay small in every theme, full and minimized", function ()
    for _, theme in ipairs({ "Blizzard", "Obsidian", }) do
        UI:activateTheme(theme);

        for _, Entry in ipairs(Windows) do
            local name = ("%s in %s"):format(Entry.name, theme);
            local Window = Entry.open();
            UI:flush();

            local width, height = Window:GetWidth(), Window:GetHeight();
            check(height <= Entry[theme], ("%s: at most %d high, got %d"):format(name, Entry[theme], height));

            Window:compact(true);
            check(Window:GetHeight() < height and Window:GetWidth() < width, name .. ": smaller while minimized");
            check(Window.CompactActions:IsVisible(), name .. ": can be restored");
            Window:compact(false);
            equals(Window:GetHeight(), height, name .. ": back to full");
        end
    end
end);

test("Everything in the bid window is dense", function ()
    local Dense = UI:resolvedTheme("Obsidian", "dense");

    Bidder:hide();
    Bidder:show(30, ITEM);
    equals(Bidder.BidInput:GetHeight(), Dense.Button.height, "the bid box is as tall as the buttons");
    equals(Bidder.ItemIcon:GetWidth(), Dense.GDKP.bidderIconSize, "the icon");
    equals(Bidder.ItemInfo:getText(), "Head  ·  Item level 80", "what the item is");
    equals(Bidder.Status:getText(), "Min bid: 100g   Increment: 10g", "what to bid");

    Bidder:tick(Bidder.Bar, 12.34);
    equals(Bidder.TimeText:getText(), "12.3s", "the time left");
    equals(Bidder.TimeText:GetParent(), Bidder.ItemName:GetParent(), "on the name's line");

    Bidder.Window:compact(true);
    check(not Bidder.ItemInfo:IsShown() and Bidder.TimeText:IsShown() and Bidder.Status:IsShown(), "minimized keeps the time and the top bid");
    equals(Bidder.ItemIcon:GetWidth(), Dense.GDKP.bidderCompactIconSize, "with a smaller icon");
    Bidder.Window:compact(false);
end);

test("Rows follow the theme's dense sizes, also after a switch", function ()
    UI:registerTheme("Tall", { extends = "Obsidian", densities = { dense = {
        components = function ()
            return {
                GDKP = { bidderQueueRowHeight = 40, bidderQueueIconSize = 30, bidderQueueWidth = 500, },
                TradeTimers = { rowHeight = 50, iconSize = 40, width = 600, },
            };
        end,
    }, }, });

    local Queue = BidderQueue:open();
    TradeTimers:refreshNow();

    local function sizes(expected)
        UI:flush();
        local QueueRow, TimerRow = BidderQueue.List.Rows[1], TradeTimers.List.Rows[1];

        equals(("%d %d %d %d %d %d"):format(
            QueueRow:GetHeight(), QueueRow.Icon:GetWidth(), Queue:GetWidth(),
            TimerRow:GetHeight(), TimerRow.Icon:GetWidth(), TradeTimers.Window:GetWidth()
        ), expected, "rows, icons and widths");
    end

    sizes("20 16 230 28 22 300");
    UI:activateTheme("Tall");
    sizes("40 30 500 50 40 600");
    UI:activateTheme("Obsidian");
    sizes("20 16 230 28 22 300");
    UI:registerTheme("Tall", nil);
end);

test("Hovering a trade timer doesn't shift its time", function ()
    TradeTimers:refreshNow();

    local Row = TradeTimers.List.Rows[1];
    local offset;
    Row.Time.SetPoint = function (_, _, Target, _, x) offset = Target == Row and x or nil; end;

    Row:restyle();
    Row:showActions(true);
    Row:showActions(false);
    equals(offset, -UI:resolvedTheme("Obsidian", "dense").space.md, "the same spot as before");
end);

test("Minimized trade timers only show the item that expires first, without a scrollbar", function ()
    local maximum = Stored["LootTradeTimers.maximumNumberOfBars"];
    Stored["LootTradeTimers.maximumNumberOfBars"] = 3;
    TradeTimers:refreshNow();

    local List, Window = TradeTimers.List, TradeTimers.Window;
    check(List.ScrollBar:IsShown(), "more items than fit in full");

    List:scrollBy(-2);
    Window:compact(true);
    equals(List.Rows[1].Item.Details.itemGUID, "item1", "the first item, also after scrolling");
    check(not List.ScrollBar:IsShown(), "no scrollbar");
    equals(TradeTimers.MoreCount:getText(), "+4", "how many more there are");

    List:scrollBy(-1);
    equals(List.Rows[1].Item.Details.itemGUID, "item1", "doesn't scroll");

    Window:compact(false);
    check(List.ScrollBar:IsShown(), "back in full");
    Stored["LootTradeTimers.maximumNumberOfBars"] = maximum;
    TradeTimers:refreshNow();
end);

test("Fresh loot on Forever shows its 4 hours", function ()
    local Original = TradeState;
    TradeState = { fresh = { itemGUID = "fresh", itemLink = ITEM, secondsRemaining = 14280, measuredAt = 0, }, };
    TradeTimers:refreshNow();

    local Row = TradeTimers.List.Rows[1];
    equals(Row.Item and Row.Item.Details.itemGUID, "fresh", "not hidden for having too much time left");
    equals(Row.Time:getText(), "3:58:00", "the time left");
    equals(Row.Item and Row.Item.duration, 14400, "the bar counts down from 4 hours");

    TradeState = Original;
    TradeTimers:refreshNow();
end);

test("Ctrl-clicking a trade timer opens the dressing room", function ()
    local dressedUp;

    -- Like Blizzard's: the second argument is an item location, not a mouse button
    _G.HandleModifiedItemClick = function (link, itemLocation)
        if (not itemLocation or not itemLocation:IsValid()) then
            dressedUp = link;
        end
    end;

    TradeTimers:clickRow({ Details = { itemLink = ITEM, }, }, "LeftButton");
    equals(dressedUp, ITEM, "the item that was clicked");
end);

test("They stay minimized after a reload", function ()
    for index, Entry in ipairs(Windows) do
        local Window = Entry.open();
        Window.Minimize:Click();
        check(Window.isCompact, Entry.name .. ": minimized");

        local Owner = ({ Bidder, BidderQueue, TradeTimers, })[index];
        Window:Hide();
        Owner.Window, Owner.Frame = nil, nil;

        Window = Entry.open();
        check(Window.isCompact and Window.CompactActions:IsVisible(), Entry.name .. ": still minimized");
        Window.Restore:Click();
        check(not Window.isCompact, Entry.name .. ": restored");
    end
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("DenseWindows: all tests passed");
