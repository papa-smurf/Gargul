--[[
    Offline tests for typing in the rows of the GDKP lists, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GDKPRowInputs.lua

    Loads the real multi-auction, multi-auction setup and auctioneer windows with fake frames. Rows are reused for other
    items while someone types: covers that nothing typed for one item ends up on another. Not part of the TOC.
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

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");

local function nothing() end
local function permissive(Table)
    return setmetatable(Table, { __index = function () return nothing; end, });
end

_G.Enum = {
    ItemClass = { Armor = 4, },
    ItemArmorSubclass = { Cloth = 1, Leather = 2, Mail = 3, Plate = 4, Shield = 6, },
    ItemBind = { OnAcquire = 1, OnEquip = 2, Quest = 4, },
};
_G.ITEM_MOD_AGILITY_SHORT, _G.ITEM_MOD_INTELLECT_SHORT, _G.ITEM_MOD_SPIRIT_SHORT = "agility", "intellect", "spirit";
_G.ITEM_MOD_STRENGTH_SHORT, _G.ARMOR = "strength", "armor";
_G.GetServerTime = function () return 1000; end;
_G.hooksecurefunc, _G.UnitClassBase = nothing, nothing;
_G.IsModifiedClick = function () return false; end;

local now = 100;
_G.GetTime = function () now = now + 10; return now; end;

local Bids, Broadcasts = {}, 0;
local ClientClass = {
    AuctionDetails = { Auctions = {}, precision = 0, },
    bid = function (_, auctionID, bid) table.insert(Bids, { auctionID, bid, }); end,
    isBidValidForAuction = function (_, _, bid) return bid >= 100; end,
    minimumBidForAuction = function () return 100; end,
    roundBidToClosestIncrement = function (_, _, bid) return bid; end,
};
local Queue = {};
local GL = Frames.start(ROOT, permissive({
    Data = { Constants = permissive({}), },
    DB = permissive({}),
    Events = permissive({}),
    GDKP = {
        Auction = permissive({ Current = {}, Queue = Queue, broadcastQueue = function () Broadcasts = Broadcasts + 1; end, }),
        Auctioneer = permissive({}),
        MultiAuction = { Auctioneer = { auctionStartedByMe = function () return false; end, }, Client = ClientClass, },
        Pot = permissive({}),
        Session = permissive({}),
    },
    Interface = { GDKP = { MultiAuction = {}, }, },
    Settings = { get = function (_, key, default) return key == "ShortcutKeys.rollOffOrAuction" and "ALT_CLICK" or default; end, set = nothing, },
    User = { fqn = "me-realm", id = "Player-1", name = "me", realm = "realm", class = "mage", },
    e = function (_, a, b) return a == b; end,
    floor = function (_, value) return math.floor(tonumber(value) or 0); end,
    goldToMoney = function (_, value) return tostring(value); end,
    goldToMoneyTexture = function (_, value) return tostring(value); end,
    disambiguateName = function (_, name) return name; end,
    gt = function (_, a, b) return a > b; end,
    gte = function (_, a, b) return a >= b; end,
    higherThanZero = function (_, value) return type(value) == "number" and value > 0; end,
    inTable = function (_, Table, value)
        for _, entry in pairs(Table) do
            if (entry == value) then
                return true;
            end
        end

        return false;
    end,
    lt = function (_, a, b) return a < b; end,
    lte = function (_, a, b) return a <= b; end,
    playerNamesMatch = function (_, a, b) return a == b; end,
    GetItemInfo = nothing,
    tableGet = function (_, _, _, default) return default; end,
}));

for _, path in ipairs({
    "UI/Widgets/Chip.lua",
    "UI/Widgets/ItemIcon.lua",
    "UI/Widgets/ProgressBar.lua",
    "Interface/GDKP/Overview.lua",
    "Interface/GDKP/Auctioneer.lua",
    "Interface/GDKP/MultiAuction/Auctioneer.lua",
    "Interface/GDKP/MultiAuction/Client.lua",
}) do
    Frames.load(ROOT, path, GL);
end

local UI = GL.UI;

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--- A list that uses a window's own rows
local function listOf(build, fill)
    return UI.List(UIParent):rowHeight(20):maxRows(5):rowBuilder(build):rowFiller(fill);
end

--[[ BIDDING ON SEVERAL ITEMS ]]

local Window = GL.Interface.GDKP.MultiAuction.Client;

--- A running session with items A, B and C, B is in the second row
local function startSession()
    Bids = {};
    ClientClass.AuctionDetails = { Auctions = {}, precision = 0, };
    for auctionID, name in ipairs({ "A", "B", "C", }) do
        ClientClass.AuctionDetails.Auctions[auctionID] = {
            auctionID = auctionID,
            endsAt = 2000,
            increment = 10,
            itemLevel = 100 - auctionID,
            link = name,
            minimum = 100,
            name = name,
        };
    end

    Window:clear();
    Window:open();
    Window.showInactive = false;
    Window:refresh(true);

    local Row = Window.List.Rows[2];
    assert(Row.Item.link == "B", "B isn't in the second row");

    return Row;
end

--- Another item closes, so the second row shows C
local function closeFirst()
    ClientClass.AuctionDetails.Auctions[1].endsAt = 0;
    Window:refresh(true);
end

local function pressEnter(Input)
    Frames.run(Input.EditBox, "OnEnterPressed");
end

test("A bid that's being typed doesn't go to another item", function ()
    local Row = startSession();
    Row.BidInput:focus();
    Frames.type(Row.BidInput, "500");
    closeFirst();

    equals(Row.Item.link, "C", "the row shows C now");
    check(not Row.BidInput.hasFocus, "the box let go of the focus");
    equals(Row.BidInput:getText(), "", "C's box is empty");
    equals(Window.List.Rows[1].BidInput:getText(), "500", "the bid moved along with B");

    pressEnter(Row.BidInput);
    equals(#Bids, 0, "Enter right after the shift bids on nothing");

    pressEnter(Window.List.Rows[1].BidInput);
    equals(Bids[1] and Bids[1][1], 2, "Enter in B's row bids on B");
    equals(Bids[1] and Bids[1][2], 500, "with what was typed");
end);

test("A refresh doesn't interrupt typing", function ()
    local Row = startSession();
    Row.BidInput:focus();
    Frames.type(Row.BidInput, "50");
    ClientClass.AuctionDetails.Auctions[2].CurrentBid = { player = "bob-realm", amount = 200, };
    Window:refresh(true);

    check(Row.BidInput.hasFocus, "still focused");
    equals(Row.BidInput:getText(), "50", "still there");
end);

test("A new session starts with empty boxes", function ()
    local Row = startSession();
    Row.BidInput:focus();
    Frames.type(Row.BidInput, "500");
    Row = startSession(); -- The same auction IDs

    check(not Row.BidInput.hasFocus, "the box let go of the focus");
    equals(Row.BidInput:getText(), "", "empty");
end);

--[[ THE AUCTIONEER'S LISTS ]]

test("The queue panel keeps a typed minimum and increment on their item", function ()
    local Auctioneer = GL.Interface.GDKP.Auctioneer;

    for key, input in pairs({ minimumBid = "MinInput", increment = "IncInput", }) do
        local Entries = {};
        for index, name in ipairs({ "A", "B", "C", }) do
            Entries[index] = { identifier = name, itemLink = name, minimumBid = index * 100, increment = index, };
            Queue[name] = Entries[index];
        end

        local List = listOf(function (Row) Auctioneer:buildQueueRow(Row); end, function (Row, Entry, index)
            Auctioneer:fillQueueRow(Row, Entry, index);
        end);
        List:items(Entries);

        local Input = List.Rows[2][input];
        Input:focus();
        Frames.type(Input, "25");
        List:refresh();
        check(Input.hasFocus, key .. ": a refresh doesn't interrupt typing");

        List:items({ Entries[2], Entries[3], }); -- A is up for auction
        check(not Input.hasFocus, key .. ": the box let go of the focus");
        equals(Input:getText(), tostring(Entries[3][key]), key .. ": the box shows C's value");
        equals(Entries[2][key], 25, key .. ": B keeps what was typed");
        equals(List.Rows[1][input]:getText(), "25", key .. ": and shows it");
    end

    check(Broadcasts > 0, "typed values are shared");
end);

test("The multi-auction setup keeps a typed minimum and increment on their item", function ()
    local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;

    for key, input in pairs({ minimum = "MinInput", increment = "IncInput", }) do
        local Entries = {};
        for index, name in ipairs({ "A", "B", "C", }) do
            Entries[index] = { link = name, minimum = index * 100, increment = index, };
        end

        local List = listOf(function (Row) Setup:buildRow(Row); end, function (Row, Entry) Setup:fillRow(Row, Entry); end);
        List:items(Entries);

        local Input = List.Rows[2][input];
        Input:focus();
        Frames.type(Input, "25");
        List:refresh();
        check(Input.hasFocus, key .. ": a refresh doesn't interrupt typing");

        List:items({ Entries[2], Entries[3], });
        check(not Input.hasFocus, key .. ": the box let go of the focus");
        equals(Input:getText(), tostring(Entries[3][key]), key .. ": the box shows C's value");
        equals(Entries[2][key], 25, key .. ": B keeps what was typed");
    end
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("GDKPRowInputs: all tests passed");
