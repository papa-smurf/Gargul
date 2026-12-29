--[[
    Offline tests for GDKP auctions, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GDKPAuctions.lua

    Loads the real auctioneer and multi-auction classes with a fake client. Covers when the auctioneer window closes
    and multi-auctions without an increment. Not part of the TOC.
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

--[[ WORLD ]]

local function nothing() end
local function permissive(Table)
    return setmetatable(Table, { __index = function () return nothing; end, });
end

_G.strsub, _G.strlower, _G.strfind, _G.strmatch, _G.strlen = string.sub, string.lower, string.find, string.match, string.len;
_G.tinsert, _G.tremove, _G.ceil = table.insert, table.remove, math.ceil;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.strjoin = function (separator, ...) return table.concat({ ... }, separator); end;
_G.GetServerTime = function () return 1000; end;
_G.GetTime = function () return 1000; end;
_G.Enum = { ItemBind = { OnAcquire = 1, OnEquip = 2, Quest = 4, }, };
_G.Gargul_L = setmetatable({ CHAT = setmetatable({}, { __index = function (_, key) return key; end, }), }, {
    __index = function (_, key) return key; end,
});

local Stored, Sent = {}, nil;
local ui = {}; -- What happened to the auctioneer window
local AuctioneerUI = permissive({
    clearItem = function (Self) Self.itemLink = false; end,
    close = function () ui.closed = true; end,
    getWindow = function () return true; end,
    minimize = function () ui.minimized = true; end,
    selectedBid = function () return { bidder = "Bob-Realm", bid = 500, }; end,
    setItemByLink = function (Self, itemLink) Self.itemLink = itemLink; end,
});
local Auction = permissive({
    Queue = {},
    announceStart = function (_, itemLink) ui.started = itemLink; return true; end,
    storeCurrent = function () return true; end,
});
function Auction:reset() self.Current = {}; end
function Auction:removeFromQueue(identifier) self.Queue[identifier] = nil; end

local GL = permissive({
    AwardedLoot = permissive({}),
    CommMessage = { new = function (Message)
        Sent = Message;

        return { send = nothing, };
    end, },
    DB = permissive({}),
    Data = { Constants = {
        Comm = { Actions = {}, },
        GDKP = { QueuedAuctionNoBidsActions = { NOTHING = "NOTHING", SKIP = "SKIP", DISENCHANT = "DISENCHANT", }, },
    }, },
    Events = permissive({}),
    GDKP = permissive({ Auction = Auction, MultiAuction = {}, Pot = {}, Session = {}, }),
    Interface = {
        Dialogs = { PopupDialog = { open = function (_, Options) Options.OnYes(); end, }, },
        GDKP = { Auctioneer = AuctioneerUI, MultiAuction = { Auctioneer = permissive({}), Client = permissive({}), }, },
    },
    PackMule = { disenchant = function (_, _, _, callback) callback(); end, },
    Player = permissive({}),
    Settings = { get = function (_, key, default)
        if (Stored[key] == nil) then
            return default;
        end

        return Stored[key];
    end, },
    User = permissive({ fqn = "Me-Realm", isInGroup = true, }),
    Version = permissive({ lastNotBackwardsCompatibleNotice = 0, }),
    after = function (_, _, _, fn) fn(); end,
    formatPlayerName = function (_, name) return name; end,
    getItemQualityFromLink = function () return 4; end,
    itemIDFromDehydratedLink = function () return 1; end,
    playerNamesMatch = function (_, a, b) return a == b; end,
    onItemLoadDo = function (_, link, callback) callback({ link = link, name = "Item", quality = 4, level = 1, bindType = 1, }); end,
});

local function loadFunction(path, signature)
    local body = readFile(path):match("\n(" .. signature:gsub("%p", "%%%0") .. "%(.-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...;\n" .. body))("Gargul", GL);
end

assert(loadstring(readFile("Utils/Tables.lua"), "@Tables"))("Gargul", GL);
loadFunction("Utils/Strings.lua", "function GL:explode");
for _, name in ipairs({ "floor", "round", "higherThanZero", "gt", "gte", "lt", "lte", "e", }) do
    loadFunction("Utils/Misc.lua", "function GL:" .. name);
end
GL.empty = function (_, value) return not value or value == "" or value == 0 or (type(value) == "table" and not next(value)); end;

for _, path in ipairs({
    "Classes/GDKP/Auctioneer.lua",
    "Classes/GDKP/MultiAuction/Auctioneer.lua",
    "Classes/GDKP/MultiAuction/Client.lua",
}) do
    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ WHEN THE AUCTIONEER WINDOW CLOSES ]]

local Auctioneer = GL.GDKP.Auctioneer;
Auctioneer.storeDetailsForFutureAuctions = nothing;

local HANDLED = {
    award = function () Auctioneer:award(); end,
    disenchant = function () Auctioneer:disenchant("Item"); end,
    ["auto award"] = function ()
        Stored["GDKP.autoAwardViaAuctioneer"] = true;
        Auctioneer:timeRanOut();
    end,
    ["skipped without bids"] = function ()
        Stored["GDKP.queuedAuctionNoBidsAction"] = "SKIP";
        Auction.Current.TopBid = nil;
        Auctioneer:timeRanOut();
    end,
    ["disenchanted without bids"] = function ()
        Stored["GDKP.queuedAuctionNoBidsAction"] = "DISENCHANT";
        Auction.Current.TopBid = nil;
        Auctioneer:timeRanOut();
    end,
};

--- Handle the current item in every way there is
---
---@param Settings table
---@param queued boolean Whether another item is waiting
---@param verify function
local function whenHandled(Settings, queued, verify)
    for name, handle in pairs(HANDLED) do
        Stored, ui = {}, {};
        for key, value in pairs(Settings) do
            Stored[key] = value;
        end

        AuctioneerUI.itemLink = "Item";
        Auction.inProgress = false;
        Auction.Current = { itemLink = "Item", minimumBid = 100, Bids = {}, TopBid = { bid = 500, Bidder = { name = "Bob-Realm", }, }, };
        Auction.Queue = queued and { next = { identifier = "next", itemLink = "Next", order = 1, }, } or {};
        handle();
        verify(name);
    end
end

test("It stays open while a halted queue has items", function ()
    whenHandled({ ["GDKP.queueIsHalted"] = true, }, true, function (name)
        check(not ui.closed, name .. ": open");
        check(not ui.started, name .. ": nothing starts by itself");
        check(Auction.Queue.next ~= nil, name .. ": the item is still queued");
    end);
end);

test("It stays open while the queue continues, also for the last item", function ()
    whenHandled({}, true, function (name)
        check(not ui.closed, name .. ": open");
        equals(ui.started, "Next", name .. ": the next item starts");
    end);
end);

test("It closes when the queue is empty or disabled", function ()
    whenHandled({}, false, function (name)
        check(ui.closed, name .. ": closed, empty");
    end);

    whenHandled({ ["GDKP.disableQueues"] = true, }, true, function (name)
        check(ui.closed, name .. ": closed, disabled");
    end);
end);

test("Minimize on award only applies to items the player handles", function ()
    whenHandled({ ["GDKP.minimizeAuctioneerOnAward"] = true, ["GDKP.queueIsHalted"] = true, }, true, function (name)
        equals(ui.minimized == true, name == "award" or name == "disenchant", name);
    end);
end);

--[[ MULTI-AUCTIONS WITHOUT AN INCREMENT ]]

local MultiAuctioneer, Client = GL.GDKP.MultiAuction.Auctioneer, GL.GDKP.MultiAuction.Client;
MultiAuctioneer:_init();
Client:_init();
MultiAuctioneer.userIsAllowedToBroadcast = function () return true; end;

test("An increment of 0 or lower becomes the default", function ()
    Stored = { ["GDKP.defaultIncrement"] = 25, };
    equals(Client:validIncrement(0), 25, "0");
    equals(Client:validIncrement(-5), 25, "negative");
    equals(Client:validIncrement(nil), 25, "missing");
    equals(Client:validIncrement("10"), 10, "text");
    equals(Client:validIncrement(.5), .5, "silver");

    Stored["GDKP.defaultIncrement"] = 0;
    equals(Client:validIncrement(0), 1, "even when the default is 0");
end);

test("Starting a multi-auction", function ()
    Stored = { ["GDKP.defaultIncrement"] = 25, ["GDKP.defaultMinimumBid"] = 100, };
    local Items = { { auctionID = 1, link = "A", minimum = 0, increment = 0, }, { auctionID = 2, link = "B", minimum = 5, increment = 10, }, };
    Client.encodeAuctionsForComm = function (_, Auctions) return Auctions; end;
    MultiAuctioneer.waitingForAuctionStart = false;

    check(MultiAuctioneer:announceStart(Items, 60, 10, 0), "started");
    equals(Sent.content.ItemDetails[1].increment, 25, "0 became the default");
    equals(Sent.content.ItemDetails[1].minimum, 0, "a minimum of 0 is fine");
    equals(Sent.content.ItemDetails[2].increment, 10, "the other one stays");
end);

test("Adding an item to a running multi-auction", function ()
    Stored = { ["GDKP.defaultIncrement"] = 25, };
    MultiAuctioneer.auctionStartedByMe = function () return true; end;
    MultiAuctioneer.syncNewItems = nothing;
    Client.AuctionDetails = { precision = 0, Auctions = { { auctionID = 1, link = "A", }, }, };
    Client:addToCurrentSession({ link = "B", duration = 60, minimum = 10, increment = .4, });

    equals(Client.AuctionDetails.Auctions[2].increment, 25, "rounded down to 0 becomes the default");
end);

test("An item another version added without an increment", function ()
    Stored = { ["GDKP.defaultIncrement"] = 25, };
    MultiAuctioneer.auctionStartedByMe = function () return false; end;
    Client.AuctionDetails = { initiator = "Boss-Realm", precision = 0, Auctions = {}, };
    Client:updateBids({
        Sender = { fqn = "Boss-Realm", },
        content = { { 100, 2000, "Bob-Realm", nil, { auctionID = 1, link = "A", minimum = 100, increment = 0, endsAt = 2000, }, }, },
    });

    equals(Client.AuctionDetails.Auctions[1].increment, 25, "the default");
    check(not Client:isBidValidForAuction(1, 100), "the same price isn't enough");
    check(Client:isBidValidForAuction(1, 125), "a real raise is");
    equals(Client:roundBidToClosestIncrement(1, 130), 125, "rounding works");
end);

test("A session another version started without an increment", function ()
    Stored = { ["GDKP.defaultIncrement"] = 25, };
    GL.hydrateItemLink = function (_, link, callback) callback(link); end;

    local Result;
    Client:decodeAuctionsFromComm({ { 1, "A", 100, 0, 2000, }, }, function (Auctions) Result = Auctions; end);

    equals(Result[1].increment, 25, "the default");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("GDKPAuctions: all tests passed");
