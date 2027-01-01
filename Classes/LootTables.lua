local L = Gargul_L;

---@type GL
local _, GL = ...;

local LOAD_TIMER_ID = "LootTablesLoad";
local WAIT_TIMER_ID = "LootTablesWait";
local BATCH_SIZE = 100;
local START_DELAY = 5;
local WAIT_SECONDS = 10;

--- The curated loot of this client's raids (Data/Loot), so items can be searched and browsed without a scan.
--- Item names come from the game, so they're always in the player's language.
---
---@class LootTables
---@field _Names table [itemID] = item name, filled while loading
---@field _InstanceOf table|nil [itemID] = Instance, false when it drops in several
---@field _ItemIDs table|nil Every curated item ID once
---@field _Queue table|nil Item IDs still to load
---@field _Retry table Item IDs that didn't load, tried once more at the end
---@field _Waiting table Callbacks waiting for the names
local LootTables = {
    -- The dungeon finder's own raid and dungeon icons, every client has them
    RAID_ICON = 136351,
    DUNGEON_ICON = 136334,

    _initialized = false,
    _loading = false,
    _loaded = false,
    _retried = false,
    _Names = {},
    _InstanceOf = nil,
    _ItemIDs = nil,
    _Queue = nil,
    _Retry = {},
    _Waiting = {},
};
GL.LootTables = LootTables; ---@type LootTables

---@return nil
function LootTables:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    if (self:hasLoot()) then
        GL:after(START_DELAY, LOAD_TIMER_ID, function ()
            self:load();
        end);
    end
end

--- Instances in raid order: { id, name, isRaid, Bosses = { { name, trash, other, Items, }, }, }
---
---@return table
function LootTables:instances()
    return GL.Data.Loot or {};
end

---@return boolean
function LootTables:hasLoot()
    return next(self:instances()) ~= nil;
end

--- There's loot for raids as well as dungeons
---
---@return boolean
function LootTables:hasRaidsAndDungeons()
    local raids, dungeons = false, false;
    for _, Instance in ipairs(self:instances()) do
        if (Instance.isRaid) then
            raids = true;
        else
            dungeons = true;
        end
    end

    return raids and dungeons;
end

--- Every curated item ID once, in raid order
---
---@return table
function LootTables:itemIDs()
    if (self._ItemIDs) then
        return self._ItemIDs;
    end

    local ItemIDs, Seen = {}, {};
    for _, Instance in ipairs(self:instances()) do
        for _, Boss in ipairs(Instance.Bosses or {}) do
            for _, itemID in ipairs(Boss.Items or {}) do
                if (not Seen[itemID]) then
                    Seen[itemID] = true;
                    table.insert(ItemIDs, itemID);
                end
            end
        end
    end

    self._ItemIDs = ItemIDs;

    return ItemIDs;
end

--- Is this item in the curated loot of this client?
---
---@param itemID number|string
---@return boolean
function LootTables:isCurated(itemID)
    self:instanceOf(itemID);

    return self._InstanceOf[tonumber(itemID)] ~= nil;
end

--- The instance an item drops in, nil when it's not curated or drops in several
---
---@param itemID number|string
---@return table|nil
function LootTables:instanceOf(itemID)
    if (not self._InstanceOf) then
        local InstanceOf = {};

        for _, Instance in ipairs(self:instances()) do
            for _, Boss in ipairs(Instance.Bosses or {}) do
                for _, id in ipairs(Boss.Items or {}) do
                    local Known = InstanceOf[id];

                    if (Known == nil) then
                        InstanceOf[id] = Instance;
                    elseif (Known ~= Instance) then
                        InstanceOf[id] = false;
                    end
                end
            end
        end

        self._InstanceOf = InstanceOf;
    end

    return self._InstanceOf[tonumber(itemID)] or nil;
end

--- The names loaded so far: [itemID] = name
---
---@return table
function LootTables:names()
    return self._Names;
end

---@return boolean
function LootTables:isLoaded()
    return self._loaded;
end

--- A boss or instance name in the player's language
---
---@param english string
---@return string
function LootTables:translate(english)
    local Names = GL.Data.LootNames;

    return Names and Names[english] or english;
end

---@param Instance table
---@return string
function LootTables:instanceName(Instance)
    return self:translate(Instance.name);
end

---@param Boss table
---@return string
function LootTables:bossName(Boss)
    if (Boss.trash) then
        return L["Trash"];
    end

    if (Boss.other) then
        return L["Other loot"];
    end

    return self:translate(Boss.name);
end

--- The instance the player is in, matched on its instance ID or else its name
---
---@return table|nil
function LootTables:currentInstance()
    if (type(GetInstanceInfo) ~= "function") then
        return nil;
    end

    local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo();
    if (not instanceType or instanceType == "none") then
        return nil;
    end

    for _, Instance in ipairs(self:instances()) do
        if (Instance.id and Instance.id == instanceID) then
            return Instance;
        end
    end

    for _, Instance in ipairs(self:instances()) do
        if (name and self:instanceName(Instance) == name) then
            return Instance;
        end
    end

    return nil;
end

--- Run callback once the names are loaded, or after WAIT_SECONDS when that takes longer
---
---@param callback function
---@return nil
function LootTables:whenLoaded(callback)
    if (self._loaded or not self:hasLoot()) then
        callback();
        return;
    end

    -- Counted from the first one, later calls shouldn't push it back
    table.insert(self._Waiting, callback);
    if (#self._Waiting == 1) then
        GL:after(WAIT_SECONDS, WAIT_TIMER_ID, function ()
            self:_releaseWaiting();
        end);
    end

    self:load();
end

---@return nil
function LootTables:_releaseWaiting()
    GL:cancelTimer(WAIT_TIMER_ID);

    local Waiting = self._Waiting;
    self._Waiting = {};

    for _, callback in ipairs(Waiting) do
        pcall(callback);
    end
end

--- Load the item names in batches, paused in combat. Items this client doesn't know are skipped
---
---@return nil
function LootTables:load()
    if (self._loading or self._loaded or not self:hasLoot()) then
        return;
    end

    GL:cancelTimer(LOAD_TIMER_ID);
    self._loading = true;
    self._Queue = {};

    for _, itemID in ipairs(self:itemIDs()) do
        if (not self._Names[itemID] and GL.GetItemInfoInstant(itemID)) then
            table.insert(self._Queue, itemID);
        end
    end

    self:_loadNextBatch();
end

---@return nil
function LootTables:_loadNextBatch()
    if (UnitAffectingCombat("player")) then
        GL:after(1, LOAD_TIMER_ID, function ()
            self:_loadNextBatch();
        end);
        return;
    end

    if (#self._Queue == 0) then
        if (not self._retried and next(self._Retry)) then
            self._retried = true;
            for itemID in pairs(self._Retry) do
                table.insert(self._Queue, itemID);
            end
            self._Retry = {};
        else
            self._loading = false;
            self._loaded = true;
            self._Queue = nil;
            self:_releaseWaiting();
            return;
        end
    end

    local Batch = {};
    while (#Batch < BATCH_SIZE and #self._Queue > 0) do
        table.insert(Batch, table.remove(self._Queue));
    end

    GL:onItemLoadDo(Batch, function (Details)
        local Seen = {};

        for _, Item in pairs(Details or {}) do
            if (type(Item) == "table" and Item.id and Item.name) then
                self._Names[Item.id] = Item.name;
                Seen[Item.id] = true;
            end
        end

        if (not self._retried) then
            for _, itemID in ipairs(Batch) do
                if (not Seen[itemID]) then
                    self._Retry[itemID] = true;
                end
            end
        end

        GL:after(.1, LOAD_TIMER_ID, function ()
            self:_loadNextBatch();
        end);
    end);
end

GL:registerForInit(LootTables);
