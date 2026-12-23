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

---@return table|boolean
function GDKP:settingsForItemID(itemID)
    itemID = tonumber(itemID);
    if (not itemID) then
        return false;
    end

    local defaultMinimum = Settings:get("GDKP.defaultMinimumBid");
    local defaultIncrement = Settings:get("GDKP.defaultIncrement");
    if (GL:count(Settings:get("GDKP.ItemLevelDetails")) > 0) then
        local itemLevel = tonumber(GetDetailedItemLevelInfo(itemID) or 0);

        -- If there are item level specific settings then use them
        if (itemLevel > 0) then
            defaultMinimum = Settings:get(("GDKP.ItemLevelDetails.%s.minimum"):format(tostring(itemLevel)), defaultMinimum);
            defaultIncrement = Settings:get(("GDKP.ItemLevelDetails.%s.increment"):format(tostring(itemLevel)), defaultIncrement);
        end
    end

    if (not Settings:get("GDKP.storeMinimumAndIncrementPerItem")) then
        return {
            minimum = defaultMinimum,
            increment = defaultIncrement,
        }
    end

    local PerItemSettings = DB:get("GDKP.SettingsPerItem." .. itemID, {});

    PerItemSettings.minimum = PerItemSettings.minimum or defaultMinimum;
    PerItemSettings.increment = PerItemSettings.increment or defaultIncrement;

    return PerItemSettings;
end

---@return nil
function GDKP:resetPerItemSettings()
    DB:set("GDKP.SettingsPerItem", {});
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
        DB:set("GDKP.SettingsPerItem." .. Item.itemID, {
            minimum = Item.minimum,
            increment = Item.increment,
        });
    end

    GL:success((L["Successfully imported data for %s items"]):format(tostring(#Items)));
end
