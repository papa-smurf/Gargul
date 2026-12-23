local _, GL = ...;

---@type DB
local DB = GL.DB;

---@type Events
local Events = GL.Events;

---@type Settings
local Settings = GL.Settings;

local Constants = GL.Data.Constants;

---@class TradeTime
GL.TradeTime = {
    _initialized = false,
    initializedAt = 0,

    State = {},
    TestItems = {},
    testEnabled = false, -- Demo mode: every item in your bags gets a fake trade time

    -- Item GUIDs we know have no trade time, these never gain one later
    WithoutTradeTime = {},
};

---@type TradeTime
local TradeTime = GL.TradeTime;

--[[ CONSTANTS ]]
-- Group info can lag behind after a login or reload, don't trust "not in a raid" before this
local GROUP_INFO_GRACE_PERIOD = 60;
local MAXIMUM_RAID_BOE_DURATION = 14400; -- The longest duration the settings allow, in seconds

---@return nil
function TradeTime:_init()
    if (self._initialized
        or not C_Item
        or not C_Item.GetItemGUID -- This adaptation only works on newer game versions
    ) then
        return;
    end

    self._initialized = true;
    self.initializedAt = GetTime();

    self:pruneRaidBoEsOfOtherCharacters();

    -- We keep using the same timer ID (TradeTimeOverviewInit) so that whenever a
    -- new event comes in we prolong the timer by 1 second as a way of throttling
    GL:after(5, "TradeTimeEventInitiator", function ()
        Events:register({
            "ZONE_CHANGED",
            "PLAYER_ENTERING_WORLD",
            "PLAYER_UNGHOST",
            "LOADING_SCREEN_DISABLED",
        }, function ()
            GL:after(5, "TradeTimeOverviewInit", function ()
                self:process();
            end);
        end);

        Events:register({
            "BAG_UPDATE_DELAYED",
        }, function ()
            GL:after(1, "TradeTimeOverviewInit", function ()
                self:process();
            end);
        end);

        for _, setting in pairs({ "LootTradeTimers.includeRaidBoEs", "LootTradeTimers.raidBoEDuration", }) do
            Settings:onChange(setting, function ()
                GL:after(.5, "TradeTimeRaidBoESettingChanged", function ()
                    self:process(true);
                end);
            end);
        end

        self:process();
    end);

    -- Initialize the TradeTime UI
    GL.Interface.TradeTime.Overview:_init();
end

---@param force? boolean Fire the change event even if no items were gained or lost
---@return nil
function TradeTime:process(force)
    local Details = {};
    local WithoutTradeTime = {};
    local somethingChanged = force == true;
    local skipKnownItems = not GL.TradeTime.testEnabled and GL:empty(self.TestItems);

    -- Test mode fakes trade times, that would make it look like our raid BoEs became bound
    local trackRaidBoEs = skipKnownItems and UnitGUID("player") ~= nil;
    local showRaidBoEs = trackRaidBoEs and Settings:get("LootTradeTimers.includeRaidBoEs");
    local raidBoEDuration = (tonumber(Settings:get("LootTradeTimers.raidBoEDuration")) or 180) * 60;
    local canTagRaidBoEs, groupInfoIsReliable = self:canTagRaidBoEs();
    local hasBaseline = DB:get(self:characterKey("SeenUnbound")) ~= nil;
    local SeenUnbound = DB:get(self:characterKey("SeenUnbound"), {});
    local RaidBoEs = DB:get(self:characterKey("RaidBoEs"), {});
    local KeptRaidBoEs = {};
    local NowUnbound = {};
    local itemsInBags = 0;
    local now = GetServerTime();
    local demoBoEs = GL.TradeTime.testEnabled and Settings:get("LootTradeTimers.includeRaidBoEs");
    local demoItems = 0;

    GL:forEachItemInBags(function (Location, bag, slot)
        local itemGUID = C_Item.GetItemGUID(Location);
        itemsInBags = itemsInBags + 1;

        -- This is a BoE we picked up in a raid earlier, keep showing it until it expires
        local RaidBoE = itemGUID and trackRaidBoEs and RaidBoEs[itemGUID];
        if (RaidBoE) then
            local secondsRemaining = RaidBoE.acquiredAt + raidBoEDuration - now;

            if (secondsRemaining > 0
                and GL:inventoryItemTradeTimeRemaining(bag, slot) == Constants.itemIsNotBound
            ) then
                NowUnbound[itemGUID] = true;
                KeptRaidBoEs[itemGUID] = RaidBoE;

                if (showRaidBoEs) then
                    Details[itemGUID] = self:raidBoEDetails(Location, RaidBoE, secondsRemaining);
                    somethingChanged = somethingChanged or not self.State[itemGUID];
                end

                return;
            end
        end

        if (skipKnownItems and itemGUID and self.WithoutTradeTime[itemGUID]) then
            WithoutTradeTime[itemGUID] = true;
            NowUnbound[itemGUID] = SeenUnbound[itemGUID];
            return;
        end

        -- Item is not soulbound or does not have any trade time remaining
        local timeRemaining = GL:inventoryItemTradeTimeRemaining(bag, slot);
        if (timeRemaining < 1 or timeRemaining == Constants.itemIsNotBound) then
            -- An uncached item can have an incomplete tooltip, check it again next time
            local itemIsCached = itemGUID
                and C_Item.IsItemDataCached
                and C_Item.IsItemDataCached(Location);

            if (not itemIsCached) then
                if (itemGUID) then
                    NowUnbound[itemGUID] = SeenUnbound[itemGUID];
                end

                return;
            end

            if (timeRemaining == Constants.itemIsNotBound and trackRaidBoEs) then
                -- We can't tell yet whether this item came from a raid, check it again next time
                if (hasBaseline and not SeenUnbound[itemGUID] and not groupInfoIsReliable) then
                    return;
                end

                NowUnbound[itemGUID] = true;

                if (hasBaseline
                    and canTagRaidBoEs
                    and not SeenUnbound[itemGUID]
                    and self:qualifiesAsRaidBoE(Location)
                ) then
                    RaidBoE = { acquiredAt = now, };
                    KeptRaidBoEs[itemGUID] = RaidBoE;

                    if (showRaidBoEs) then
                        Details[itemGUID] = self:raidBoEDetails(Location, RaidBoE, raidBoEDuration);
                        somethingChanged = true;
                    end

                    return;
                end
            end

            WithoutTradeTime[itemGUID] = true;

            return;
        end

        Details[itemGUID] = {
            itemIcon = C_Item.GetItemIcon(Location),
            itemID = C_Item.GetItemID(Location),
            itemGUID = itemGUID,
            itemLink = C_Item.GetItemLink(Location),
            secondsRemaining = timeRemaining,
            measuredAt = now,
        };

        -- Every third demo item poses as a raid BoE so those bars can be tested too
        if (demoBoEs) then
            demoItems = demoItems + 1;

            if (demoItems % 3 == 0) then
                Details[itemGUID] = self:raidBoEDetails(Location, {}, math.min(timeRemaining, raidBoEDuration));
            end
        end

        -- Seems like we received a new item with a trade time remaining.
        if (not self.State[itemGUID]) then
            somethingChanged = true;
        end
    end);

    self.WithoutTradeTime = WithoutTradeTime;

    -- Empty bags usually mean the client hasn't loaded them yet, forgetting what we've seen would be premature
    if (trackRaidBoEs and itemsInBags > 0) then
        DB:set(self:characterKey("SeenUnbound"), NowUnbound);
        DB:set(self:characterKey("RaidBoEs"), KeptRaidBoEs);
    end

    -- We didn't gain any new items, lets see if we lost some
    if (not somethingChanged) then
        for itemGUID in pairs(self.State) do
            if (not Details[itemGUID]) then
                somethingChanged = true;
                break;
            end
        end
    end

    -- Nothing changed, nothing to report
    if (not somethingChanged) then
        return;
    end

    self.State = Details;
    Events:fire("GL.TRADE_TIME_DURATIONS_CHANGED", Details);
end

--- Whether new unbound items should be considered raid loot right now
---
---@return boolean, boolean Whether we can tag new items, whether the group info can be trusted
function TradeTime:canTagRaidBoEs()
    local inInstance, instanceType = IsInInstance();
    local inRaidInstance = inInstance and instanceType == "raid";
    local inRaidGroup = IsInRaid();

    if (inRaidInstance
        and not inRaidGroup
        and GetTime() - self.initializedAt < GROUP_INFO_GRACE_PERIOD
    ) then
        return false, false;
    end

    return inRaidInstance and inRaidGroup, true;
end

---@param Location ItemLocationMixin
---@return boolean
function TradeTime:qualifiesAsRaidBoE(Location)
    local itemQuality = tonumber(C_Item.GetItemQuality(Location));
    if (not itemQuality
        or itemQuality < (tonumber(Settings:get("LootTradeTimers.raidBoEMinimumQuality")) or 4)
    ) then
        return false;
    end

    local itemID = C_Item.GetItemID(Location);
    if (not itemID or GL:inTable(Constants.ItemsThatShouldntBeAnnounced, itemID)) then
        return false;
    end

    -- Unbound items without a bind type (materials, consumables) aren't what we're after
    local bindType = select(14, GL.GetItemInfo(itemID));
    return GL:inTable({ Enum.ItemBind.OnEquip, Enum.ItemBind.OnUse, }, bindType);
end

---@param Location ItemLocationMixin
---@param RaidBoE table
---@param secondsRemaining number
---@return table
function TradeTime:raidBoEDetails(Location, RaidBoE, secondsRemaining)
    local itemGUID = C_Item.GetItemGUID(Location);

    return {
        isBoE = true,
        hidden = RaidBoE.hidden == true,
        itemIcon = C_Item.GetItemIcon(Location),
        itemID = C_Item.GetItemID(Location),
        itemGUID = itemGUID,
        itemLink = C_Item.GetItemLink(Location),
        secondsRemaining = secondsRemaining,
        measuredAt = GetServerTime(),
    };
end

--- Remember that the player hid a raid BoE so it stays hidden after a reload
---
---@param itemGUID string
---@return nil
function TradeTime:hideRaidBoE(itemGUID)
    if (not UnitGUID("player")
        or not DB:get(self:characterKey("RaidBoEs." .. itemGUID))
    ) then
        return;
    end

    DB:set(self:characterKey("RaidBoEs." .. itemGUID .. ".hidden"), true);
end

--- Other characters only clean up their raid BoEs when they log in, make sure those don't linger
---
---@return nil
function TradeTime:pruneRaidBoEsOfOtherCharacters()
    local expiredBefore = GetServerTime() - MAXIMUM_RAID_BOE_DURATION;

    for characterKey, Character in pairs(DB:get("TradeTime", {})) do
        local CharacterRaidBoEs = type(Character) == "table" and type(Character.RaidBoEs) == "table" and Character.RaidBoEs or {};

        for itemGUID, RaidBoE in pairs(CharacterRaidBoEs) do
            if (type(RaidBoE) ~= "table"
                or not tonumber(RaidBoE.acquiredAt)
                or RaidBoE.acquiredAt < expiredBefore
            ) then
                DB:set(("TradeTime.%s.RaidBoEs.%s"):format(characterKey, itemGUID), nil);
            end
        end
    end
end

--- Raid BoE data is stored per character, otherwise switching characters would make every item look new
---
---@param key string
---@return string
function TradeTime:characterKey(key)
    return ("TradeTime.%s.%s"):format(UnitGUID("player"), key);
end

---@return table
function TradeTime:getState()
    return self.State;
end

GL:registerForInit(TradeTime);
