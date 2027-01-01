local L = Gargul_L;

---@type GL
local _, GL = ...;

---@class ItemDataManager
---@field _initialized boolean
---@field _progressCallbacks table
local ItemDataManager = {
    _initialized = false,
    _progressCallbacks = {},
};
GL.ItemDataManager = ItemDataManager;

--- Check if Gargul_ItemData addon is loaded
---
---@return boolean
function ItemDataManager:isLoaded()
    return _G.Gargul_ItemData ~= nil;
end

--- Check if Gargul_ItemData addon is enabled
---
---@return boolean
function ItemDataManager:isEnabled()
    local name = "Gargul_ItemData";

    local addonName, title, notes, loadable, reason = GL.GetAddOnInfo(name);
    if (not addonName) then
        return false;
    end

    -- For LoadOnDemand addons, if loadable is true or reason is "DEMAND_LOADED", it's available
    if (loadable or reason == "DEMAND_LOADED") then
        return true;
    end

    -- Otherwise check enable state
    local enableState = GL.GetAddOnEnableState(UnitName("player"), name);
    return enableState == 2;
end

--- Gargul_ItemData is a separate folder, so an older copy can stay behind when Gargul is updated
---
---@return boolean
function ItemDataManager:isOutdated()
    return self:isLoaded() and type(_G.Gargul_ItemData.checkForUpdate) ~= "function";
end

---@return nil
function ItemDataManager:warnOutdated()
    GL:warning(L["Your Gargul_ItemData folder is outdated, so item search may miss items. Reinstall Gargul to fix this"]);
end

--- Enable Gargul_ItemData addon
---
---@return boolean success
function ItemDataManager:enable()
    if (C_AddOns and C_AddOns.EnableAddOn) then
        -- Retail: enable for this character
        C_AddOns.EnableAddOn("Gargul_ItemData", UnitName("player"));
    elseif (EnableAddOn) then
        -- Classic: enable for this character
        EnableAddOn("Gargul_ItemData", UnitName("player"));
    else
        return false;
    end
    
    return true;
end

--- Load the item data when it's enabled. Is there anything in it to search?
---
---@return boolean
function ItemDataManager:isReady()
    if (not self:isLoaded() and self:isEnabled()) then
        self:load();
    end

    if (not self:isLoaded()) then
        return false;
    end

    -- ADDON_LOADED of a load on demand add-on can still be queued
    local ItemData = _G.Gargul_ItemData;
    if (not ItemData.DB) then
        ItemData:_init();
    end

    return self:countItems() > 0;
end

--- Register a progress callback for item population
---
---@param callback function Called with (progress: number 0-100, done: boolean|nil)
---@return nil
function ItemDataManager:onProgress(callback)
    tinsert(self._progressCallbacks, callback);
end

--- Unregister a previously registered progress callback
---
---@param callback function The same reference passed to onProgress
---@return nil
function ItemDataManager:offProgress(callback)
    for i = #self._progressCallbacks, 1, -1 do
        if (self._progressCallbacks[i] == callback) then
            table.remove(self._progressCallbacks, i);
        end
    end
end

--- Broadcast progress to all registered listeners
--- Called by Gargul_ItemData (bootstrap) during population
---
---@param progress number 0-100
---@param done boolean|nil Whether population is complete
---@return nil
function ItemDataManager:_fireProgress(progress, done)
    for _, callback in ipairs(self._progressCallbacks) do
        pcall(callback, progress, done);
    end
end

--- Load Gargul_ItemData addon if it's enabled but not loaded
---
---@return boolean success
function ItemDataManager:load()
    if (self:isLoaded()) then
        return true;
    end

    local LoadAddOn = LoadAddOn or (C_AddOns and C_AddOns.LoadAddOn);
    if (not LoadAddOn) then
        return false;
    end

    local loaded, reason = LoadAddOn("Gargul_ItemData");
    if (not loaded) then
        GL:warning(("Failed to load Gargul_ItemData: %s"):format(tostring(reason)));
        return false;
    end

    return true;
end

--- Prompt user to enable and populate item search data
---
---@return nil
function ItemDataManager:promptSetup()
    local needsEnable = not self:isEnabled();

    -- Its own window: the buttons get their own labels
    self.SetupDialog = self.SetupDialog or GL.UI.Dialog("PopupDialog", "GargulUI_ItemDataSetup_Window", GL.UI:theme().Windows.itemDataDialogWidth);

    local Window = self.SetupDialog;
    Window.Yes:text(needsEnable and L["Enable & Reload"] or L["Start Scan"]);
    Window.No:text(L["No Thanks"]);
    Window:question(L["Enable item search?\n\nThis lets you search for items by name in Gargul's item rules. The first scan takes a few minutes while item data is downloaded. You can keep playing normally during this process, as it will be paused during combat."]);
    Window:handlers({
        OnYes = function ()
            if (needsEnable) then
                self:enable();
                GL.ReloadUI();
                return;
            end

            -- Already enabled, just load and populate
            if (not self:isLoaded()) then
                self:load();
            end

            if (self:isLoaded()) then
                local ItemData = _G.Gargul_ItemData;
                -- Always re-init to pick up any external DB reset
                ItemData:_init();
                ItemData:populate();
            end
        end,
    });
    Window:open();
end

--- Start populating Gargul_ItemData with item links
---
---@return nil
function ItemDataManager:populate()
    if (not self:isLoaded()) then
        GL:warning(L["Gargul_ItemData is not loaded."]);
        return;
    end

    GL:success(L["Starting item data population. This may take a while..."]);
    _G.Gargul_ItemData:populate();
end

--- Scan every item again (/gl rescanitems), shows the progress when a scan is already running
---
---@return nil
function ItemDataManager:rescan()
    if (not self:isLoaded()) then
        if (not self:isEnabled()) then
            self:promptSetup();
            return;
        end

        if (not self:load()) then
            return;
        end
    end

    if (self:isOutdated()) then
        self:warnOutdated();
        return;
    end

    local ItemData = _G.Gargul_ItemData;
    local progress = ItemData:progress();
    if (progress) then
        GL:notice((L["Populating item database... %d%%"]):format(progress));
        return;
    end

    GL:success(L["Starting item data population. This may take a while..."]);
    ItemData:rescan();
end

--- Stop populating item data
---
---@return nil
function ItemDataManager:stopPopulate()
    if (not self:isLoaded()) then
        return;
    end

    _G.Gargul_ItemData:stopPopulate();
end

--- Search for items (async - results delivered via callback)
---
---@param query string
---@param maxResults number|nil
---@param callback function Called with (results)
---@param includeConsumables? boolean Also search consumables below rare
---@return nil
function ItemDataManager:search(query, maxResults, callback, includeConsumables)
    callback = callback or function () end;

    if (not self:isLoaded()) then
        callback({});
        return;
    end

    _G.Gargul_ItemData:search(query, maxResults, callback, includeConsumables);
end

--- Every item ID in the item database with exactly this name, empty when item data isn't loaded
---
---@param name string
---@param includeConsumables? boolean Also look through consumables below rare
---@return table
function ItemDataManager:itemIDsNamed(name, includeConsumables)
    local itemIDs = {};
    local ItemData = self:isLoaded() and _G.Gargul_ItemData;
    if (type(name) ~= "string" or name == "" or not ItemData) then
        return itemIDs;
    end

    -- ADDON_LOADED of a load on demand add-on can still be queued
    if (not ItemData.DB) then
        ItemData:_init();
    end

    for _, Names in ipairs({ ItemData._items or {}, includeConsumables and ItemData._consumables or {}, }) do
        for itemID, itemName in pairs(Names) do
            if (itemName == name) then
                tinsert(itemIDs, itemID);
            end
        end
    end

    return itemIDs;
end

--[[ ITEMS PICKED BY NAME

    Items sharing a name are usually versions of the same item, so anything a player picks through the
    item search (ItemPicker) covers every item with that name. Keep the picked ID in a table keyed by
    item ID, and find it again with the functions below instead of indexing the table yourself.
]]

--- The keys of an item ID keyed table that belong to itemID: its own first, then those of items with the same
--- name from the lowest ID up. Everyone in a group has to end up with the same first key
---
---@param Table table
---@param itemID number|string
---@return table
function ItemDataManager:keysByName(Table, itemID)
    local Keys = {};
    itemID = tonumber(itemID);
    if (not itemID) then
        return Keys;
    end

    -- SavedVariables may turn numeric keys into strings
    if (Table[itemID] ~= nil) then
        tinsert(Keys, itemID);
    end
    if (Table[tostring(itemID)] ~= nil) then
        tinsert(Keys, tostring(itemID));
    end

    local name = GL.GetItemInfo(itemID);
    if (not name) then
        return Keys;
    end

    local Others = {};
    for key in pairs(Table) do
        local otherID = tonumber(key);
        if (otherID and otherID ~= itemID and GL.GetItemInfo(otherID) == name) then
            tinsert(Others, key);
        end
    end

    table.sort(Others, function (a, b)
        local aID, bID = tonumber(a), tonumber(b);
        if (aID ~= bID) then
            return aID < bID;
        end

        return type(a) == "number" and type(b) ~= "number";
    end);

    for _, key in ipairs(Others) do
        tinsert(Keys, key);
    end

    return Keys;
end

--- The value an item ID keyed table has for itemID, or else for an item with the same name
---
---@param Table table
---@param itemID number|string
---@return any
function ItemDataManager:valueByName(Table, itemID)
    local key = self:keysByName(Table, itemID)[1];

    if (key ~= nil) then
        return Table[key];
    end
end

--- Matching by name only works for items the game has loaded, call this when a table is read from storage
---
---@param Table table Keyed by item ID
---@return nil
function ItemDataManager:preloadNames(Table)
    for key in pairs(Table) do
        local itemID = tonumber(key);
        if (itemID) then
            GL.GetItemInfo(itemID);
        end
    end
end

--- Get the number of cached items
---
---@return number
function ItemDataManager:countItems()
    if (not self:isLoaded()) then
        return 0;
    end

    return _G.Gargul_ItemData:countItems();
end

--- Initialize the ItemDataManager
---
---@return nil
function ItemDataManager:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    -- If the addon is enabled, load it and check if population needs to resume
    if (not self:isLoaded() and self:isEnabled()) then
        self:load();
    end

    if (self:isOutdated()) then
        GL:after(10, "ItemDataManagerOutdated", function () self:warnOutdated(); end);
        return;
    end

    if (self:isLoaded()) then
        -- Check the SavedVariable global directly (ADDON_LOADED for the LoD addon
        -- may be queued so ItemData.DB might not be set yet)
        local db = type(GargulItemDataDB) == "table" and GargulItemDataDB;
        if (not db) then
            return;
        end

        -- Game updated: scan to pick up new items
        _G.Gargul_ItemData:checkForUpdate(db);
        local shouldPopulate = db.Populating;

        -- Scanned before consumables were kept: get those too, this happens once
        if (not db.ConsumablesScanned and type(db.ItemData) == "string" and db.ItemData ~= "") then
            shouldPopulate = true;
        end

        if (shouldPopulate) then
            GL:after(10, "ItemDataManagerAutoResume", function ()
                local ItemData = _G.Gargul_ItemData;
                if (ItemData and not ItemData._populating) then
                    if (not ItemData.DB) then
                        ItemData:_init();
                    end
                    ItemData:populate();
                end
            end);
        end
    end
end

GL:registerForInit(ItemDataManager);
