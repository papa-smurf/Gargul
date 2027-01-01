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

--- The scanned item data, loaded when it's enabled. Nil when it isn't
---
---@return table|nil
function ItemDataManager:scannedItemData()
    if (not self:isLoaded() and self:isEnabled()) then
        self:load();
    end

    if (not self:isLoaded()) then
        return nil;
    end

    -- ADDON_LOADED of a load on demand add-on can still be queued
    local ItemData = _G.Gargul_ItemData;
    if (not ItemData.DB) then
        ItemData:_init();
    end

    return ItemData;
end

--- Is there anything to search, curated loot or scanned items?
---
---@return boolean
function ItemDataManager:isReady()
    return (GL.LootTables ~= nil and GL.LootTables:hasLoot()) or self:hasScanned();
end

--- Did the player scan their item data, or is a scan finding items right now?
---
---@return boolean
function ItemDataManager:hasScanned()
    return self:scannedItemData() ~= nil and self:countItems() > 0;
end

--- Is a scan running, waiting to resume, or waiting for the reload that enables Gargul_ItemData?
---
---@return boolean
function ItemDataManager:isScanning()
    if (GL.DB and GL.DB.get and GL.DB:get("Utility.scanItemsAfterReload")) then
        return true;
    end

    local ItemData = self:isLoaded() and _G.Gargul_ItemData;

    return ItemData and (ItemData._populating or (ItemData.DB and ItemData.DB.Populating)) and true or false;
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
---@param question? string What the scan is for, item search in general by default
---@return nil
function ItemDataManager:promptSetup(question)
    local needsEnable = not self:isEnabled();

    -- Its own window: the buttons get their own labels
    self.SetupDialog = self.SetupDialog or GL.UI.Dialog("PopupDialog", "GargulUI_ItemDataSetup_Window", GL.UI:theme().Windows.itemDataDialogWidth);

    local Window = self.SetupDialog;
    Window.Yes:text(needsEnable and L["Enable & Reload"] or L["Start Scan"]);
    Window.No:text(L["No Thanks"]);
    Window:question(question or L["Enable item search?\n\nThis lets you search for items by name in Gargul's item rules. The first scan takes a few minutes while item data is downloaded. You can keep playing normally during this process, as it will be paused during combat."]);
    Window:handlers({
        OnYes = function ()
            if (needsEnable) then
                self:enable();
                GL.DB:set("Utility.scanItemsAfterReload", true);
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

--- Ask whoever opens soft-reserves to scan, so more of the item names players whisper are recognized.
--- Once per play session, and only when they never scanned
---
---@return boolean Whether the question was asked
function ItemDataManager:offerScan()
    if (self._scanOffered or self:hasScanned() or self:isScanning()) then
        return false;
    end

    self._scanOffered = true;
    self:promptSetup(L["Scan your item data?\n\nPlayers can whisper you the names of items they want to reserve. A scan lets Gargul recognize more of those names. It takes a few minutes and pauses during combat, you can keep playing."]);

    return true;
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

--- The name tables to search: curated loot first, then consumables when asked for, then scanned items
---
---@param includeConsumables? boolean
---@return table
function ItemDataManager:nameSources(includeConsumables)
    local Sources = {};

    if (GL.LootTables) then
        table.insert(Sources, GL.LootTables:names());
    end

    local ItemData = self:isLoaded() and _G.Gargul_ItemData;
    if (ItemData) then
        if (not ItemData.DB) then
            ItemData:_init();
        end

        if (includeConsumables) then
            table.insert(Sources, ItemData._consumables or {});
        end
        table.insert(Sources, ItemData._items or {});
    end

    return Sources;
end

--- A white link for an item the client hasn't loaded yet. The colon after the ID is what GL:getItemIDFromLink reads
---
---@param itemID number
---@param name string
---@return string
function ItemDataManager.fallbackLink(itemID, name)
    return ("|cFFFFFFFF|Hitem:%d::::::::::::::|h[%s]|h|r"):format(itemID, name);
end

--- Search curated loot and scanned items by name. Results come in through the callback, item links load first
---
---@param query string
---@param maxResults number|nil
---@param callback function Called with a list of { itemID, itemLink, itemName, }
---@param includeConsumables? boolean Also search consumables below rare
---@return nil
function ItemDataManager:search(query, maxResults, callback, includeConsumables)
    callback = callback or function () end;
    maxResults = maxResults or 10;
    query = strtrim(query or "");

    -- At least two letters, so pasted item IDs don't trigger a search
    local _, digits = query:gsub("%d", "");
    if (strlen(query) < 3 or strlen(query) - digits < 2) then
        callback({});
        return;
    end

    local find = function ()
        local queryLower = strlower(query);
        local Candidates, Seen = {}, {};

        -- Over-collect per source so there's enough to sort before trimming
        for _, Names in ipairs(self:nameSources(includeConsumables)) do
            local limit = #Candidates + maxResults * 10;

            for itemID, itemName in pairs(Names) do
                if (#Candidates >= limit) then
                    break;
                end

                if (not Seen[itemID]) then
                    local itemNameLower = strlower(itemName);

                    if (strfind(itemNameLower, queryLower, 1, true)) then
                        Seen[itemID] = true;
                        table.insert(Candidates, {
                            itemID = itemID,
                            itemName = itemName,
                            itemNameLower = itemNameLower,
                            distance = GL:levenshtein(itemNameLower, queryLower),
                        });
                    end
                end
            end
        end

        -- Exact matches first, then the closest names
        table.sort(Candidates, function (a, b)
            local aExact, bExact = a.itemNameLower == queryLower, b.itemNameLower == queryLower;
            if (aExact ~= bExact) then
                return aExact;
            end

            if (a.distance ~= b.distance) then
                return a.distance < b.distance;
            end

            return a.itemID < b.itemID;
        end);

        local Trimmed, ItemIDs = {}, {};
        for index = 1, math.min(#Candidates, maxResults) do
            table.insert(Trimmed, Candidates[index]);
            table.insert(ItemIDs, Candidates[index].itemID);
        end

        if (#ItemIDs == 0) then
            callback({});
            return;
        end

        GL:onItemLoadDo(ItemIDs, function (Details)
            local LinkByID = {};
            for _, Item in pairs(Details or {}) do
                if (type(Item) == "table" and Item.id and Item.link) then
                    LinkByID[Item.id] = Item.link;
                end
            end

            local Results = {};
            for _, Candidate in ipairs(Trimmed) do
                table.insert(Results, {
                    itemID = Candidate.itemID,
                    itemLink = LinkByID[Candidate.itemID] or self.fallbackLink(Candidate.itemID, Candidate.itemName),
                    itemName = Candidate.itemName,
                });
            end

            callback(Results);
        end);
    end;

    -- Curated names load after login, wait for them
    if (GL.LootTables) then
        GL.LootTables:whenLoaded(find);
    else
        find();
    end
end

--- Every item ID in curated loot and the item database with exactly this name
---
---@param name string
---@param includeConsumables? boolean Also look through consumables below rare
---@return table
function ItemDataManager:itemIDsNamed(name, includeConsumables)
    local itemIDs, Seen = {}, {};
    if (type(name) ~= "string" or name == "") then
        return itemIDs;
    end

    for _, Names in ipairs(self:nameSources(includeConsumables)) do
        for itemID, itemName in pairs(Names) do
            if (itemName == name and not Seen[itemID]) then
                Seen[itemID] = true;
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

    -- The player enabled item data to scan, that needed a reload. Cleared right away, a flag left behind would
    -- count as a scan in progress forever
    local scanAfterReload = GL.DB:get("Utility.scanItemsAfterReload") and true or false;
    GL.DB:set("Utility.scanItemsAfterReload", nil);

    -- If the addon is enabled, load it and check if population needs to resume
    if (not self:isLoaded() and self:isEnabled()) then
        self:load();
    end

    if (self:isOutdated()) then
        GL:after(10, "ItemDataManagerOutdated", function () self:warnOutdated(); end);
        return;
    end

    if (self:isLoaded()) then
        local shouldPopulate = scanAfterReload;

        -- Check the SavedVariable global directly (ADDON_LOADED for the LoD addon
        -- may be queued so ItemData.DB might not be set yet)
        local db = type(GargulItemDataDB) == "table" and GargulItemDataDB;
        if (db) then
            -- Game updated: scan to pick up new items
            _G.Gargul_ItemData:checkForUpdate(db);
            shouldPopulate = shouldPopulate or db.Populating;

            -- Scanned before consumables were kept: get those too, this happens once
            if (not db.ConsumablesScanned and type(db.ItemData) == "string" and db.ItemData ~= "") then
                shouldPopulate = true;
            end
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
