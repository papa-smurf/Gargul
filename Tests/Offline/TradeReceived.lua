--[[
    Offline tests for marking traded items as received, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/TradeReceived.lua

    Loads the real Classes/Events.lua, TradeWindow.lua, AwardedLoot.lua and Utils/PlayerNames.lua with a fake trade
    window. Covers names and items the game drops during a trade. Not part of the TOC.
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

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

--[[ WORLD ]]

local ITEM, OTHER_ITEM = 111, 222;
local NOW = 100000;
local noop = function () end;

_G.strfind, _G.strmatch, _G.strlower, _G.strupper = string.find, string.match, string.lower, string.upper;
_G.strsub, _G.strlen, _G.tinsert, _G.tremove = string.sub, string.len, table.insert, table.remove;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.Gargul_L = setmetatable({ CHAT = {}, }, { __index = function (_, key) return key; end, });
_G.Enum = { UICursorType = { Default = 0, Money = 1, }, };
_G.ERR_TRADE_COMPLETE, _G.MAX_TRADABLE_ITEMS, _G.TRADE_ENCHANT_SLOT = "Trade complete.", 6, 7;
_G.GetServerTime = function () return NOW; end;
_G.GetTime = function () return 1; end;
_G.GetRealmName = function () return "Realm"; end;
_G.UnitClassBase = noop;
_G.IsInRaid = function () return true; end;

-- What the game says about the trade and the raid right now
local Trade, Raid = {}, {};
_G.UnitName = function (unit)
    if (unit == "NPC") then
        return Trade.name, Trade.lastName;
    end

    local Member = unit == "player" and { "Me", "Myself", } or Raid[tonumber(unit:match("%d+$"))];
    if (Member) then
        return Member[1], Member[2];
    end
end;
_G.GetNumGroupMembers = function () return #Raid; end;
_G.TradeFrame = { IsShown = function () return Trade.isShown; end, };
_G.TradeFrameRecipientNameText = { GetText = function () return Trade.windowName; end, };
_G.GetTradePlayerItemInfo = function (slot)
    if (Trade.Items[slot]) then
        return "Item", 1, 1, 4;
    end
end;
_G.GetTradePlayerItemLink = function (slot)
    return Trade.Items[slot] and ("|Hitem:%d::|h[Item]|h"):format(Trade.Items[slot]) or nil;
end;
_G.GetTradeTargetItemInfo, _G.GetTradeTargetItemLink = noop, noop;
_G.GetPlayerTradeMoney = function () return 0; end;
_G.GetTargetTradeMoney = function () return Trade.theirGold; end;

local GL = {
    User = { name = "Me", realm = "Realm", fqn = "Me-Realm", unitInGroup = function () return false; end, },
    PackMule = {},
    Profiler = {},
    Exporter = { disenchantedItemIdentifier = "||de||", },
    Data = { Constants = { Comm = { Actions = {}, }, tradeTimeInMinutes = 240, }, }, -- Forever
    Settings = { get = noop, },
    ItemTooltip = { register = noop, },
    DB = { AwardHistory = {}, get = function (self, key) return self[key]; end, },
    debug = noop,
    registerForInit = noop,
    cancelTimer = noop,
    interval = noop,
    after = noop,
};

--- Load one function from a file whose other code needs far more of the client
local function loadFunction(path, signature)
    local body = readFile(path):match("\n(" .. signature:gsub("%p", "%%%0") .. "%(.-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));
    assert(loadstring("local _, GL = ...;\n" .. body))("Gargul", GL);
end

for _, path in ipairs({ "Utils/Tables.lua", "Utils/PlayerNames.lua", "Classes/Events.lua", "Classes/TradeWindow.lua", "Classes/AwardedLoot.lua", }) do
    if (path == "Classes/TradeWindow.lua") then
        loadFunction("Utils/Strings.lua", "function GL:explode");
        loadFunction("Utils/Strings.lua", "function GL:strStartsWith");
        loadFunction("Utils/Misc.lua", "function GL:iEquals");
        loadFunction("Utils/Items.lua", "function GL:getItemIDFromLink");
    end

    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

function GL:capitalize(value) return (value:gsub("^%l", string.upper)); end

GL.Events:_init({ SetScript = noop, RegisterEvent = noop, UnregisterEvent = noop, });
GL.AwardedLoot:_init();

local TradeWindow = GL.TradeWindow;
TradeWindow.AnnouncementCheckBox = { isChecked = function () return true; end, checked = noop, };

local Completed; -- What the rest of Gargul heard about the last finished trade
GL.Events:register("TestCompleted", "GL.TRADE_COMPLETED", function (_, Details) Completed = Details; end);

-- Don't swallow errors like the game does
local function fire(...) TradeWindow:handleEvents(...); end

local function award(itemID, player)
    local Award = { itemID = itemID, awardedTo = player, timestamp = NOW - 600, received = false, };
    table.insert(GL.DB.AwardHistory, Award);

    return Award;
end

--- Open a trade window with "Cline Gloomhaunt", or "Cline-Realm" on clients with realms
local function openTrade(isForever)
    GL.isForever = isForever;
    GL.PackMule.disenchanter = nil;
    GL.DB.AwardHistory, Completed = {}, nil;
    Raid = { { "Cline", "Gloomhaunt", }, { "Bob", "Builder", }, };
    Trade = { name = "Cline", isShown = true, Items = {}, theirGold = 0, };
    Trade.lastName = isForever and "Gloomhaunt" or nil;
    Trade.windowName = isForever and "Cline Gloomhaunt" or "Cline";
    fire("TRADE_SHOW");
end

local function put(...)
    Trade.Items = { ... };
    fire("TRADE_PLAYER_ITEM_CHANGED", 1);
end

local function accept(mine, theirs) fire("TRADE_ACCEPT_UPDATE", mine or 1, theirs or 1); end

local function close()
    Trade.isShown = false;
    fire("TRADE_CLOSED");
end

local function complete() fire("UI_INFO_MESSAGE", 1, _G.ERR_TRADE_COMPLETE); end

--[[ TESTS ]]

for _, isForever in ipairs({ true, false, }) do
    local client = isForever and "Forever: " or "Realms: ";
    local winner = isForever and "Cline Gloomhaunt" or "Cline-Realm";

    test(client .. "a normal trade", function ()
        openTrade(isForever);
        local Traded, Kept, Other = award(ITEM, winner), award(OTHER_ITEM, winner), award(ITEM, "Bob Builder");
        put(ITEM);
        accept();
        close();
        complete();

        equals(Traded.received, true, client .. "the traded item is received");
        equals(Kept.received, false, client .. "an item that wasn't traded isn't");
        equals(Other.received, false, client .. "neither is the same item for someone else");
        equals(Completed.announce, true, client .. "the trade can be announced");
    end);

    test(client .. "the game loses the partner's name", function ()
        openTrade(isForever);
        local Traded = award(ITEM, winner);
        put(ITEM);
        Trade.name, Trade.lastName, Trade.windowName = nil, nil, nil;
        accept();
        close();
        complete();

        equals(Traded.received, true, client .. "received without a name at the end");
        equals(Completed.partner, winner, client .. "announced with the full name");
    end);

    test(client .. "a cancel event right before completion", function ()
        openTrade(isForever);
        local Traded = award(ITEM, winner);
        put(ITEM);
        accept(1, 0);
        close();
        fire("TRADE_REQUEST_CANCEL");
        complete();

        equals(Traded.received, true, client .. "received after a cancel event");
        equals(Completed.MyItems[1].itemID, ITEM, client .. "announced with the item");
    end);

    test(client .. "the items leave before the window closes", function ()
        for _, accepted in ipairs({ 0, 1, }) do
            openTrade(isForever);
            local Traded = award(ITEM, winner);
            put(ITEM);
            accept();
            put();
            accept(accepted, accepted);
            close();
            complete();

            equals(Traded.received, true, client .. "received with an emptied window, accept " .. accepted);
        end
    end);

    test(client .. "items swapped after an accept", function ()
        openTrade(isForever);
        local Removed, Traded = award(ITEM, winner), award(OTHER_ITEM, winner);
        put(ITEM);
        accept(1, 0);
        put(OTHER_ITEM);
        accept(0, 0);
        accept();
        close();
        complete();

        equals(Removed.received, false, client .. "the item that was taken out isn't received");
        equals(Traded.received, true, client .. "the one that replaced it is");
    end);

    test(client .. "gold that shows up after the accept", function ()
        openTrade(isForever);
        award(ITEM, winner);
        put(ITEM);
        accept();
        Trade.theirGold = 500;
        fire("TRADE_MONEY_CHANGED");
        close();
        complete();

        equals(Completed.theirGold, 500, client .. "late gold counts");
    end);

    test(client .. "the items leave before the gold does", function ()
        openTrade(isForever);
        local Traded = award(ITEM, winner);
        Trade.theirGold = 500;
        put(ITEM);
        accept();
        put();
        accept();
        Trade.theirGold = 0;
        fire("TRADE_MONEY_CHANGED");
        close();
        complete();

        equals(Traded.received, true, client .. "received while gold was still showing");
        equals(Completed.theirGold, 500, client .. "and the gold still counts");
    end);

    test(client .. "everything taken out after an accept", function ()
        openTrade(isForever);
        local Removed = award(ITEM, winner);
        put(ITEM);
        accept(1, 0);
        put();
        accept(0, 0);
        accept(1, 0);
        accept();
        close();
        complete();

        equals(Removed.received, false, client .. "an empty trade doesn't mark anything");
    end);

    test(client .. "an accepted trade that fell through", function ()
        openTrade(isForever);
        local NotTraded = award(ITEM, winner);
        put(ITEM);
        accept(1, 0);
        close();

        Trade.isShown, Trade.Items, Trade.theirGold = true, {}, 100;
        fire("TRADE_SHOW");
        accept();
        close();
        complete();

        equals(NotTraded.received, false, client .. "its items don't leak into the next trade");
        equals(Completed.theirGold, 100, client .. "which does report its own gold");
    end);
end

test("Forever: only the first name", function ()
    openTrade(true);
    local Traded = award(ITEM, "Cline Gloomhaunt");
    Trade.lastName, Trade.windowName = nil, "Cline";
    fire("TRADE_SHOW");
    put(ITEM);
    accept();
    close();
    complete();

    equals(Traded.received, true, "completed from the raid");
end);

test("Forever: two raiders with the same first name", function ()
    openTrade(true);
    table.insert(Raid, { "Cline", "Dawnsong", });
    local Traded, Other = award(ITEM, "Cline Gloomhaunt"), award(ITEM, "Cline Dawnsong");
    Trade.lastName, Trade.windowName = nil, "Cline-Gloomhaunt (*)";
    fire("TRADE_SHOW");
    put(ITEM);
    accept();
    close();
    complete();

    equals(Traded.received, true, "the trade window knows which one");
    equals(Other.received, false, "the other one still has to get theirs");
end);

test("Forever: loot can be handed out for 4 hours after it was awarded", function ()
    openTrade(true);
    local Late, TooLate = award(ITEM, "Cline Gloomhaunt"), award(OTHER_ITEM, "Cline Gloomhaunt");
    Late.timestamp, TooLate.timestamp = NOW - 14000, NOW - 18001;

    local Added = {};
    local addItem = rawget(TradeWindow, "addItem");
    TradeWindow.addItem = function (_, itemID) table.insert(Added, itemID); end;
    GL.AwardedLoot:tradeInitiated();
    TradeWindow.addItem = addItem;

    equals(table.concat(Added, ","), tostring(ITEM), "only what can still be traded goes in the trade window");

    put(ITEM, OTHER_ITEM);
    accept();
    close();
    complete();

    equals(Late.received, true, "received in the last hour");
    equals(TooLate.received, false, "an old award isn't");
end);

test("Disenchanted items go to the disenchanter", function ()
    openTrade(true);
    GL.PackMule.disenchanter = "cline-gloomhaunt";
    local Traded = award(ITEM, GL.Exporter.disenchantedItemIdentifier);
    put(ITEM);
    accept();
    close();
    complete();

    equals(Traded.received, true, "however their name is spelled");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("All trade tests passed");
