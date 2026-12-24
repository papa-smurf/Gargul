--[[
    Offline tests for GDKP item prices, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GDKPPrices.lua

    Loads the real Classes/GDKP/GDKP.lua and Classes/ItemDataManager.lua with a fake item database.
    Covers the price order, prices for all versions of an item, splitting and merging, prices you set
    versus remembered ones, and importing. Not part of the TOC.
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

_G.strfind, _G.strlower, _G.strsub, _G.strlen = string.find, string.lower, string.sub, string.len;
_G.tinsert = table.insert;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

-- Two versions of a sword (normal and heroic), a ring with one version and a helm
local Names = { [100] = "Sword", [101] = "Sword", [200] = "Ring", [300] = "Helm", };
local Levels = { [100] = 200, [101] = 213, [200] = 200, [300] = 226, };
_G.GetDetailedItemLevelInfo = function (itemID) return Levels[itemID]; end;
_G.Gargul_ItemData = { DB = {}, _items = Names, _consumables = {}, };

local Settings, Fired = {}, 0;
local GL = {
    DB = { GDKP = {}, },
    Settings = {
        get = function (_, key, default)
            local value = Settings[key];
            local base, rest = key:match("^(GDKP%.ItemLevelDetails)%.(.+)$");
            if (value == nil and base) then
                local level, field = rest:match("^(%d+)%.(%a+)$");
                value = (Settings[base][level] or {})[field];
            end
            if (value == nil) then return default; end return value;
        end,
        set = function (_, key, value) Settings[key] = value; end,
    },
    Events = { fire = function () Fired = Fired + 1; end, },
    ItemDataManager = nil,
};
function GL.DB:get(key, default)
    local value = self;
    for part in key:gmatch("[^.]+") do
        value = type(value) == "table" and (value[part] or value[tonumber(part)]) or nil;
    end
    if (value == nil) then return default; end return value;
end
function GL.DB:set(key, value)
    local Parent, last = self, nil;
    for part in key:gmatch("[^.]+") do
        if (last) then Parent[last] = Parent[last] or {}; Parent = Parent[last]; end
        last = part;
    end
    Parent[last] = value;
end
function GL:registerForInit() end
function GL:count(Table) local total = 0; for _ in pairs(Table) do total = total + 1; end return total; end
function GL:empty(value) return value == nil or value == "" or (type(value) == "table" and not next(value)); end
function GL:lt(a, b) return tonumber(a) < tonumber(b); end
function GL:floor(value, precision) local factor = 10 ^ (precision or 0); return math.floor(value * factor) / factor; end
function GL:round(value) return value; end
function GL:tableFlip(Table) local Flipped = {}; for key, value in pairs(Table) do Flipped[value] = key; end return Flipped; end
function GL:explode(text, separator) local Parts = {}; for part in (text .. separator):gmatch("(.-)" .. separator) do table.insert(Parts, part); end return Parts; end
function GL:error() end
function GL:success() end
GL.GetItemInfo = function (itemID) return Names[tonumber(itemID)]; end;
GL.GetItemInfoInstant = function (itemID) return Names[tonumber(itemID)] and itemID; end;

assert(loadstring(readFile("Classes/ItemDataManager.lua"), "@ItemDataManager"))("Gargul", GL);
assert(loadstring(readFile("Classes/GDKP/GDKP.lua"), "@GDKP"))("Gargul", GL);

local GDKP = GL.GDKP;

local function reset()
    GL.DB.GDKP = {};
    Settings = {
        ["GDKP.defaultMinimumBid"] = 500,
        ["GDKP.defaultIncrement"] = 100,
        ["GDKP.storeMinimumAndIncrementPerItem"] = true,
        ["GDKP.precision"] = 0,
        ["GDKP.ItemLevelDetails"] = {},
    };
end

local function price(itemID)
    local Price = GDKP:settingsForItemID(itemID);

    return ("%s/%s %s"):format(Price.minimum, Price.increment, Price.source);
end

--[[ PRICE ORDER ]]

reset();
equals(price(100), "500/100 default", "nothing set uses the default");

Settings["GDKP.ItemLevelDetails"] = { ["213"] = { level = 213, minimum = 900, increment = 90, }, };
equals(price(101), "900/90 default", "item level price");
equals(price(100), "500/100 default", "other item levels keep the default");

GDKP:rememberPrice(101, 700, 70);
equals(price(101), "700/70 remembered", "remembered price beats the item level");

Settings["GDKP.storeMinimumAndIncrementPerItem"] = false;
equals(price(101), "900/90 default", "remembered prices are ignored while remembering is off");
check(not GDKP:rememberPrice(101, 1, 1), "nothing is remembered while it's off");
Settings["GDKP.storeMinimumAndIncrementPerItem"] = true;

GDKP:setItemPrice(100, 2000, 200, true);
equals(price(100), "2000/200 item", "your own price");
equals(price(101), "2000/200 name", "a price for all versions covers the other version");
equals(price(200), "500/100 default", "other names aren't covered");

GDKP:setItemPrice(101, 3000, 300, false);
equals(price(101), "3000/300 item", "a price for the exact item beats one for all versions");
equals(price(100), "2000/200 item", "and leaves the other version alone");

Settings["GDKP.storeMinimumAndIncrementPerItem"] = false;
equals(price(100), "2000/200 item", "your own prices count while remembering is off");
equals(price(101), "3000/300 item", "exact prices too");
Settings["GDKP.storeMinimumAndIncrementPerItem"] = true;

--[[ REMEMBERING NEVER OVERWRITES YOUR PRICES ]]

check(not GDKP:rememberPrice(100, 1, 1), "your price isn't remembered over");
check(not GDKP:rememberPrice(101, 1, 1), "your exact price isn't remembered over");
equals(price(100), "2000/200 item", "still your price");

reset();
GDKP:setItemPrice(100, 2000, 200, true);
check(not GDKP:rememberPrice(101, 1, 1), "a price for all versions also stops remembering the other version");
equals(GDKP:itemPriceEntry(101), nil, "nothing stored for it");

GDKP:rememberPrice(200, 0, 0);
equals(price(200), "500/100 remembered", "an empty minimum or increment falls back to the settings, not the saved variables");

--[[ ADDING A PRICE FOR ALL VERSIONS AGAIN ]]

reset();
GDKP:setItemPrice(100, 2000, 200, true);
GDKP:setItemPrice(101, 2500, 250, true);
equals(GL:count(GDKP:itemPrices()), 1, "a second price for the same name updates the first");
equals(price(100), "2500/250 item", "with the new amounts");

check(not GDKP:setItemPrice(100, -1, 10, true), "negative minimums are refused");
check(not GDKP:setItemPrice(100, 10, 0, true), "an increment of 0 is refused");

--[[ SPLIT AND MERGE ]]

reset();
GDKP:setItemPrice(100, 2000, 200, true);
check(GDKP:splitItemPrice(100), "split");
equals(GL:count(GDKP:itemPrices()), 2, "a price per version");
equals(price(101), "2000/200 item", "every version starts at the same price");
check(not GDKP:itemPriceEntry(100).allVersions, "split prices only cover their own version");

GDKP:setItemPrice(101, 4000, 400, false);
check(GDKP:mergeItemPrices(100), "merge");
equals(GL:count(GDKP:itemPrices()), 1, "one price left");
equals(price(101), "2000/200 name", "the merged price covers the other version again");

GDKP:setItemPrice(200, 100, 10, true);
check(not GDKP:splitItemPrice(200), "an item with one version can't be split");

_G.Gargul_ItemData = nil;
check(not GDKP:splitItemPrice(100), "splitting needs the item database");
_G.Gargul_ItemData = { DB = {}, _items = Names, _consumables = {}, };

reset();
GDKP:setItemPrice(100, 2000, 200, true);
GDKP:itemPrices()["101"] = { minimum = 50, increment = 5, }; -- Remembered before the price for all versions was set
check(GDKP:splitItemPrice(100), "split over a remembered price");
equals(price(101), "2000/200 item", "the remembered price makes room");

--[[ KEEPING REMEMBERED PRICES ]]

reset();
GDKP:rememberPrice(200, 600, 60);
GDKP:rememberPrice(300, 800, 80);
GDKP:keepItemPrice(200);
check(GDKP:itemPriceEntry(200).fixed, "kept");
check(not GDKP:rememberPrice(200, 1, 1), "a kept price isn't remembered over");
equals(GDKP:keepAllItemPrices(), 1, "keep all keeps the rest");
check(GDKP:itemPriceEntry(300).fixed, "kept by keep all");

GDKP:removeItemPrice(300);
equals(price(300), "500/100 default", "removed");

--[[ OLD SAVED VARIABLES ]]

reset();
Settings["GDKP.SettingsPerItem"] = { ["300"] = { minimum = 1500, increment = 150, }, [200] = { minimum = 1, }, };
equals(price(300), "1500/150 remembered", "prices without a mark count as remembered");
equals(price(200), "1/100 remembered", "a missing increment falls back");
check(Settings["GDKP.SettingsPerItem"][200].increment == nil, "looking a price up doesn't change what's stored");

--[[ IMPORT ]]

reset();
GDKP:rememberPrice(200, 1, 1);
Fired = 0;
GDKP:importPerItemSettings("ItemID,Minimum,Increment\n200,4000,400\n300,5000,500");
equals(price(200), "4000/400 item", "imported prices are your own");
check(GDKP:itemPriceEntry(300).fixed, "marked as yours");
check(not GDKP:rememberPrice(300, 1, 1), "auctions don't overwrite imported prices");
check(Fired > 0, "changes are announced");

print(failures == 0 and "All GDKP price tests passed" or (failures .. " test(s) failed"));
os.exit(failures == 0 and 0 or 1);
