local L = Gargul_L;

---@type GL
local _, GL = ...;

---@type DB
local DB = GL.DB;

---@type Settings
local Settings = GL.Settings;

---@class GDKP
GL.GDKP = {};

---@type GDKP
local GDKP = GL.GDKP;

---@param player string
---@return string
function GDKP:playerGUID(player, realm)
    return strlower(GL:addRealm(player, realm));
end

---@return string
function GDKP:myGUID()
    return strlower(GL.User.fqn);
end

--[[ ITEM PRICES

    Settings GDKP.SettingsPerItem[itemID] = { minimum, increment, fixed, allVersions, }, part of a settings profile
    fixed: set or imported by the player, auctions never overwrite it. Entries without it were remembered from an auction.
    allVersions: the price covers every item with the same name (see ItemDataManager:keysByName).
]]

--- Every stored price, keyed by item ID (string keys after a reload)
---
---@return table
function GDKP:itemPrices()
    local Prices = Settings:get("GDKP.SettingsPerItem");

    if (type(Prices) ~= "table") then
        Prices = {};
        Settings:set("GDKP.SettingsPerItem", Prices, true);
    end

    return Prices;
end

--- The stored entry of exactly this item
---
---@param itemID number|string
---@return table|nil, string|number|nil Entry, key
function GDKP:itemPriceEntry(itemID)
    local Prices = self:itemPrices();
    itemID = tonumber(itemID);

    if (not itemID) then
        return nil;
    end

    for _, key in ipairs({ tostring(itemID), itemID, }) do
        if (type(Prices[key]) == "table") then
            return Prices[key], key;
        end
    end
end

--- The fixed price of another item with the same name that covers all versions
---
---@param itemID number|string
---@return table|nil, string|number|nil Entry, key
function GDKP:sharedItemPriceEntry(itemID)
    local Prices = self:itemPrices();

    for _, key in ipairs(GL.ItemDataManager:keysByName(Prices, itemID)) do
        local Entry = Prices[key];

        if (type(Entry) == "table" and Entry.fixed and Entry.allVersions) then
            return Entry, key;
        end
    end
end

--- Minimum and increment by item level, then the defaults
---
---@param itemID number
---@return number, number
function GDKP:defaultPriceForItemID(itemID)
    local defaultMinimum = Settings:get("GDKP.defaultMinimumBid");
    local defaultIncrement = Settings:get("GDKP.defaultIncrement");

    if (GL:count(Settings:get("GDKP.ItemLevelDetails") or {}) > 0) then
        local getLevel = GetDetailedItemLevelInfo or (C_Item and C_Item.GetDetailedItemLevelInfo);
        local itemLevel = tonumber(getLevel and getLevel(itemID) or 0) or 0;

        if (itemLevel > 0) then
            defaultMinimum = Settings:get(("GDKP.ItemLevelDetails.%s.minimum"):format(tostring(itemLevel)), defaultMinimum);
            defaultIncrement = Settings:get(("GDKP.ItemLevelDetails.%s.increment"):format(tostring(itemLevel)), defaultIncrement);
        end
    end

    return defaultMinimum, defaultIncrement;
end

--- Minimum and increment for an item. In order: your price for this exact item, your price for all
--- versions with its name, the remembered price (when remembering is on), the item level price, the default
---
---@param itemID number|string
---@return table|boolean { minimum, increment, source, }
function GDKP:settingsForItemID(itemID)
    itemID = tonumber(itemID);
    if (not itemID) then
        return false;
    end

    local defaultMinimum, defaultIncrement = self:defaultPriceForItemID(itemID);
    local Own = self:itemPriceEntry(itemID);
    local Entry, source;

    if (Own and Own.fixed) then
        Entry, source = Own, "item";
    else
        Entry = self:sharedItemPriceEntry(itemID);
        source = Entry and "name";

        if (not Entry and Own and Settings:get("GDKP.storeMinimumAndIncrementPerItem")) then
            Entry, source = Own, "remembered";
        end
    end

    Entry = Entry or {};

    return {
        minimum = tonumber(Entry.minimum) or defaultMinimum,
        increment = tonumber(Entry.increment) or defaultIncrement,
        source = source or "default",
    };
end

--- Set your own price. allVersions covers every item with the same name, an existing price for that name is updated
---
---@param itemID number|string
---@param minimum number
---@param increment number
---@param allVersions boolean
---@return boolean
function GDKP:setItemPrice(itemID, minimum, increment, allVersions)
    itemID = tonumber(itemID);
    minimum, increment = tonumber(minimum), tonumber(increment);

    if (not itemID or not minimum or not increment or minimum < 0 or increment <= 0) then
        return false;
    end

    local Prices = self:itemPrices();
    local _, key = self:itemPriceEntry(itemID);

    if (allVersions and not (key and Prices[key].fixed)) then
        local _, sharedKey = self:sharedItemPriceEntry(itemID);
        key = sharedKey or key;
    end

    key = key or tostring(itemID);
    Prices[key] = {
        minimum = minimum,
        increment = increment,
        fixed = true,
        allVersions = allVersions and true or nil,
    };

    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");

    return true;
end

---@param itemID number|string
---@return nil
function GDKP:removeItemPrice(itemID)
    local _, key = self:itemPriceEntry(itemID);

    if (key) then
        self:itemPrices()[key] = nil;
        GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
    end
end

--- Turn a remembered price into one of your own, so auctions no longer change it
---
---@param itemID number|string
---@return nil
function GDKP:keepItemPrice(itemID)
    local Entry = self:itemPriceEntry(itemID);

    if (Entry) then
        Entry.fixed = true;
        GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
    end
end

---@return number How many were kept
function GDKP:keepAllItemPrices()
    local kept = 0;

    for _, Entry in pairs(self:itemPrices()) do
        if (type(Entry) == "table" and not Entry.fixed) then
            Entry.fixed = true;
            kept = kept + 1;
        end
    end

    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");

    return kept;
end

--- Every item ID of the versions of an item, nil when there's only one or the item database doesn't know the name
---
---@param itemID number|string
---@return table|nil
function GDKP:itemVersions(itemID)
    itemID = tonumber(itemID);
    local name = itemID and GL.GetItemInfo(itemID);

    if (not name) then
        return nil;
    end

    local itemIDs, Seen = {}, {};
    for _, versionID in ipairs(GL.ItemDataManager:itemIDsNamed(name)) do
        versionID = tonumber(versionID);
        if (versionID and not Seen[versionID]) then
            Seen[versionID] = true;
            tinsert(itemIDs, versionID);
        end
    end

    if (not Seen[itemID]) then
        tinsert(itemIDs, itemID);
    end

    if (#itemIDs < 2) then
        return nil;
    end

    table.sort(itemIDs);

    return itemIDs;
end

--- Replace a price for all versions with a price per version, each starting at the same amounts
---
---@param itemID number|string
---@return boolean
function GDKP:splitItemPrice(itemID)
    local Entry, key = self:itemPriceEntry(itemID);
    local itemIDs = self:itemVersions(itemID);

    if (not Entry or not itemIDs) then
        return false;
    end

    local Prices = self:itemPrices();
    Prices[key] = nil;

    for _, versionID in ipairs(itemIDs) do
        local Existing = self:itemPriceEntry(versionID);

        -- A version with its own price keeps it
        if (not (Existing and Existing.fixed)) then
            local _, existingKey = self:itemPriceEntry(versionID);
            if (existingKey) then
                Prices[existingKey] = nil;
            end

            Prices[tostring(versionID)] = { minimum = Entry.minimum, increment = Entry.increment, fixed = true, };
        end
    end

    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");

    return true;
end

--- One price for every version again, the one of itemID. Other versions lose their own price
---
---@param itemID number|string
---@return boolean
function GDKP:mergeItemPrices(itemID)
    local Entry, key = self:itemPriceEntry(itemID);

    if (not Entry) then
        return false;
    end

    local Prices = self:itemPrices();
    for _, otherKey in ipairs(GL.ItemDataManager:keysByName(Prices, itemID)) do
        if (otherKey ~= key and type(Prices[otherKey]) == "table" and Prices[otherKey].fixed) then
            Prices[otherKey] = nil;
        end
    end

    Entry.fixed, Entry.allVersions = true, true;
    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");

    return true;
end

--- Remember what an auction used, unless the player set a price for this item (or all its versions) themselves
---
---@param itemID number|string
---@param minimum number|string
---@param increment number|string
---@return boolean Whether it was remembered
function GDKP:rememberPrice(itemID, minimum, increment)
    itemID = tonumber(itemID);

    if (not itemID or not Settings:get("GDKP.storeMinimumAndIncrementPerItem")) then
        return false;
    end

    local Own = self:itemPriceEntry(itemID);
    if ((Own and Own.fixed) or self:sharedItemPriceEntry(itemID)) then
        return false;
    end

    local precision = Settings:get("GDKP.precision");
    minimum = GL:floor(tonumber(minimum) or 0, precision);
    increment = GL:floor(tonumber(increment) or 0, precision);

    if (GL:lt(minimum, .0001)) then
        minimum = Settings:get("GDKP.defaultMinimumBid");
    end

    if (GL:lt(increment, .0001)) then
        increment = Settings:get("GDKP.defaultIncrement");
    end

    local _, key = self:itemPriceEntry(itemID);
    self:itemPrices()[key or tostring(itemID)] = { minimum = minimum, increment = increment, };

    return true;
end

--- Delete every session and its auctions but keep the item prices, which live in the same table. Reloads
---
---@return nil
function GDKP:deleteAllSessionData()
    DB:set("GDKP", {});
    GL.ReloadUI();
end

---@return nil
function GDKP:resetPerItemSettings()
    Settings:set("GDKP.SettingsPerItem", {}, true);
    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
end

--- Read a price CSV without storing anything
---
---@param data string
---@return table|nil Items { itemID, minimum, increment }, nil when the data can't be read at all
---@return table Problems One message per skipped line, or why nothing can be read
function GDKP:parsePerItemSettings(data)
    if (type(data) ~= "string" or GL:empty(data)) then
        return nil, { L["Nothing to import!"], };
    end

    local defaultMinimum = Settings:get("GDKP.defaultMinimumBid");
    local defaultIncrement = Settings:get("GDKP.defaultIncrement");
    local precision = Settings:get("GDKP.precision");

    local Items, IndexByID, Problems = {}, {}, {};
    local Columns;

    local parseLine = function (Segments)
        local itemID = tonumber(Segments[Columns.ItemID] or "");
        local minimum = tonumber(defaultMinimum);
        local increment = tonumber(defaultIncrement);

        if (not itemID or not GL.GetItemInfoInstant(itemID)) then
            return (L["Unknown item ID: %s"]):format(tostring(itemID or ""));
        end

        if (not Segments[Columns.Minimum] and not Segments[Columns.Increment]) then
            return (L["Either minimum or increment is required for item ID: %s"]):format(tostring(itemID));
        end

        if (Columns.Minimum) then
            minimum = tonumber(Segments[Columns.Minimum] or "");
        end

        if (Columns.Increment) then
            increment = tonumber(Segments[Columns.Increment] or "");
        end

        if (not minimum) then
            return (L["Invalid 'Minimum' provided for item ID '%s'"]):format(itemID);
        end

        if (not increment) then
            return (L["Invalid 'Increment' provided for item ID '%s'"]):format(itemID);
        end

        increment = GL:round(increment, precision);
        minimum = GL:round(minimum, precision);

        if (GL:lt(increment, .0001) or GL:lt(minimum, .0001)) then
            return L["Increment or minimum can't be lower than .0001!"];
        end

        -- The last line of an item wins
        IndexByID[itemID] = IndexByID[itemID] or #Items + 1;
        Items[IndexByID[itemID]] = { itemID = itemID, minimum = minimum, increment = increment, };
    end;

    for line in data:gmatch("[^\n]+") do
        local Segments = GL:explode(line, ",");

        if (not Columns) then
            Columns = GL:tableFlip(Segments);

            if (not Columns.ItemID or (not Columns.Minimum and not Columns.Increment)) then
                return nil, { L["Missing header, note: it's case-sensitive!"], };
            end
        else
            local problem = parseLine(Segments);
            if (problem) then
                tinsert(Problems, problem);
            end
        end
    end

    return Items, Problems;
end

---@param data string
---@return nil
function GDKP:importPerItemSettings(data)
    local Items, Problems = self:parsePerItemSettings(data);

    for _, problem in ipairs(Problems) do
        GL:error(problem);
    end

    if (not Items or #Items == 0) then
        return;
    end

    for _, Item in ipairs(Items) do
        local _, key = self:itemPriceEntry(Item.itemID);
        self:itemPrices()[key or tostring(Item.itemID)] = {
            minimum = Item.minimum,
            increment = Item.increment,
            fixed = true,
        };
    end

    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
    GL:success((L["Successfully imported data for %s items"]):format(tostring(#Items)));
end
