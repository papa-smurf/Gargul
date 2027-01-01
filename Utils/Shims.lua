---@type GL
local _, GL = ...;

-- AddOns
--- Legacy argument order (character, addon); C_AddOns takes (addon, character).
---@param character? string
---@param addon string|number
---@return number
GL.GetAddOnEnableState = function (character, addon)
    if (C_AddOns and C_AddOns.GetAddOnEnableState) then
        return C_AddOns.GetAddOnEnableState(addon, character);
    end

    return GetAddOnEnableState(character, addon);
end;
GL.GetAddOnInfo = GetAddOnInfo or C_AddOns.GetAddOnInfo;
GL.GetAddOnMetadata = GetAddOnMetadata or C_AddOns.GetAddOnMetadata;
GL.GetNumAddOns = GetNumAddOns or C_AddOns.GetNumAddOns;
GL.IsAddOnLoaded = IsAddOnLoaded or C_AddOns.IsAddOnLoaded;

-- ChatInfo
--- Retail and Forever drop every addon message during boss fights
---@return boolean
GL.InChatMessagingLockdown = function ()
    return C_ChatInfo ~= nil
        and C_ChatInfo.InChatMessagingLockdown ~= nil
        and C_ChatInfo.InChatMessagingLockdown() == true;
end;

-- InputInterfaceStyle
--- The game's gamepad interface is on. It blocks the action bars when add-ons touch the windows and menus it navigates
---@return boolean
GL.IsGamepadUI = function ()
    local gamepad = Enum and Enum.InputDeviceInterfaceType and Enum.InputDeviceInterfaceType.Gamepad;

    return gamepad ~= nil
        and C_InputInterfaceStyle ~= nil
        and C_InputInterfaceStyle.GetCurrentStyle() == gamepad;
end;

-- Container
GL.GetContainerNumSlots = GetContainerNumSlots or C_Container.GetContainerNumSlots;
GL.GetContainerNumFreeSlots = GetContainerNumFreeSlots or C_Container.GetContainerNumFreeSlots;
GL.UseContainerItem = UseContainerItem or C_Container.UseContainerItem;

-- CurrencyInfo
GL.GetCoinTextureString = GetCoinTextureString or C_CurrencyInfo.GetCoinTextureString;

-- Item
GL.GetItemInfo = GetItemInfo or C_Item.GetItemInfo;
GL.GetItemInfoInstant = GetItemInfoInstant or C_Item.GetItemInfoInstant;
GL.GetItemCount = GetItemCount or C_Item.GetItemCount;

-- Item class IDs (LE_ITEM_CLASS_* may not exist in Retail/TBC anniversary)
-- Prefer LE_* when available, else Enum.ItemClass.* (Retail), else numeric fallback
GL.LE_ITEM_CLASS_CONSUMABLE = LE_ITEM_CLASS_CONSUMABLE or (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0;
GL.LE_ITEM_CLASS_RECIPE = LE_ITEM_CLASS_RECIPE or (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9;
GL.LE_ITEM_CLASS_QUESTITEM = LE_ITEM_CLASS_QUESTITEM or (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12;
GL.LE_ITEM_CLASS_MISCELLANEOUS = LE_ITEM_CLASS_MISCELLANEOUS or (Enum and Enum.ItemClass and Enum.ItemClass.Miscellaneous) or 15;

-- Loot slot types (LOOT_SLOT_* absent in Retail and Forever, those use Enum.LootSlotType)
-- Numeric values per Blizzard's LootConstantsDocumentation.lua
GL.LOOT_SLOT_ITEM = LOOT_SLOT_ITEM or (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or 1;
GL.LOOT_SLOT_MONEY = LOOT_SLOT_MONEY or (Enum and Enum.LootSlotType and Enum.LootSlotType.Money) or 2;
GL.LOOT_SLOT_CURRENCY = LOOT_SLOT_CURRENCY or (Enum and Enum.LootSlotType and Enum.LootSlotType.Currency) or 3;

-- Number of buttons in the default loot frame (LOOTFRAME_NUMBUTTONS is nil on Forever)
GL.LOOTFRAME_NUMBUTTONS = tonumber(LOOTFRAME_NUMBUTTONS) or 4;

-- Item bind types (Enum.ItemBind.* may not exist in all clients)
-- Numeric values: None=0, OnAcquire=1, Quest=4 (verified in-game)
GL.LE_ITEM_BIND_NONE = (Enum and Enum.ItemBind and Enum.ItemBind.None) or 0;
GL.LE_ITEM_BIND_ON_ACQUIRE = (Enum and Enum.ItemBind and Enum.ItemBind.OnAcquire) or 1;
GL.LE_ITEM_BIND_QUEST = (Enum and Enum.ItemBind and Enum.ItemBind.Quest) or 4;

-- ItemMiscellaneousSubclass.CompanionPet (numeric value 2 per wowpedia)
GL.LE_ITEM_MISCELLANEOUS_SUBCLASS_COMPANION_PET = (Enum and Enum.ItemMiscellaneousSubclass and Enum.ItemMiscellaneousSubclass.CompanionPet) or 2;

-- PartyInfo
local inviteUnit = InviteUnit or C_PartyInfo.InviteUnit;
GL.InviteUnit = function (name)
    return inviteUnit(GL:unitPlayerName(name));
end;

-- UI reload: C_UI.Reload exists from 1.13.2+, ReloadUI is legacy alias
GL.ReloadUI = C_UI and C_UI.Reload or ReloadUI;

---@param method string
---@param player? string
---@param threshold? string
---
---@test /script _G.Gargul.SetLootMethod("master", _G.Gargul.User.name, "common");
GL.SetLootMethod = function (method, player, threshold)
    if (UnitAffectingCombat("player")) then
        return GL:afterCombatDo(function ()
            GL.SetLootMethod(method, player, threshold);
        end);
    end

    player = player and GL:storedPlayerName(player) or nil;

    if (not GL.User.isInGroup) then
        return print(ERR_NOT_IN_GROUP);
    end

    local Methods = {
        freeforall = 0,
        roundrobin = 1,
        master = 2,
        group = 3,
        needbeforegreed = 4,
        personalloot = 5,
    };

    local eventID = "SetLootMethodLootMethodChangedListener";
    GL.Events:unregister(eventID);

    local unregisterEventTimer = "SetLootMethodUnregisterEvent";
    local delayedSetThresholdTimer = "SetLootMethodSetThresholdDelay";
    GL:cancelTimer{ unregisterEventTimer, delayedSetThresholdTimer };

    if (threshold) then
        local skipSetLootMethod = (function ()
            local currentLootMethod = GL.GetLootMethod();
            if (currentLootMethod == method
                or currentLootMethod == Methods[method]
            ) then
                GL.SetLootThreshold(threshold);
                return true;
            end

            GL.Events:register(eventID, "PARTY_LOOT_METHOD_CHANGED", function ()
                GL.Events:unregister(eventID);

                GL:after(.5, delayedSetThresholdTimer, function ()
                    GL.SetLootThreshold(threshold);
                end);
            end);

            GL:after(1, unregisterEventTimer, function ()
                GL.Events:unregister(eventID);
            end);

            return false;
        end)();

        if (skipSetLootMethod) then
            return;
        end
    end

    if (_G.SetLootMethod) then
        return SetLootMethod(method, player);
    end

    C_PartyInfo.SetLootMethod(Methods[method], player);
end;

---@param threshold string
---@param retry? boolean
---
---@test /script _G.Gargul.SetLootThreshold("legendary");
GL.SetLootThreshold = function (threshold, retry)
    local eventID = "SetLootThresholdLootMethodChangedListener";
    GL.Events:unregister(eventID);

    local getThresholdTimerID = "GetLootThresholdRetryTimer";
    local setThresholdTimerID = "SetLootThresholdRetryTimer";
    GL:cancelTimer{ getThresholdTimerID, setThresholdTimerID };

    local Thresholds = {
        poor = 0,
        common = 1,
        uncommon = 2,
        rare = 3,
        epic = 4,
        legendary = 5,
        artifact = 6,
        heirloom = 7,
        wowtoken = 8,
    };

    if (not retry) then
        GL.Events:register(eventID, "PARTY_LOOT_METHOD_CHANGED", function ()
            GL:cancelTimer(setThresholdTimerID);

            if (GetLootThreshold() ~= threshold) then
                retry = true;
                GL.SetLootThreshold(threshold, retry);
            end
        end);

        retry = true;
        GL:after(.5, setThresholdTimerID, function ()
            GL.SetLootThreshold(threshold, retry);
        end);
    else
        GL:after(.5, getThresholdTimerID, function ()
            if (GetLootThreshold() ~= Thresholds[threshold]) then
                GL:error(("Unable to set loot threshold to %s"):format(threshold));
            end
        end);
    end

    local method = SetLootThreshold and SetLootThreshold or C_PartyInfo.SetLootThreshold;
    method(Thresholds[threshold]);
end

--- More reboust, client-agnostic implementation which always includes a raid index for ease of use
---
---@test /dump _G.Gargul.GetLootMethod();
---
--- Only when loot master is enabled
---@test /dump GetRaidRosterInfo(select(2, _G.Gargul.GetLootMethod()));
GL.GetLootMethod = function ()
    local method, masterLootPartyID, masterLooterRaidID;

    if (GL.User.isMasterLooter) then
        return "master", GL.User.raidIndex;
    end

    if (GetLootMethod) then
        method, masterLootPartyID, masterLooterRaidID = GetLootMethod();
    else
        local Methods = {
            [0] = "freeforall",
            [1] = "roundrobin",
            [2] = "master",
            [3] = "group",
            [4] = "needbeforegreed",
            [5] = "personalloot",
        };

        method, masterLootPartyID, masterLooterRaidID = C_PartyInfo.GetLootMethod();
        method = Methods[method];
    end

    local masterLooterIndex = masterLootPartyID or masterLooterRaidID;

    if (method ~= "master") then
        return method;
    end

    if (GL.User.isInRaid) then
        return method, masterLooterIndex;
    end

    for index = 1, _G.MEMBERS_PER_RAID_GROUP do
        local isMasterLooter = select(11, GetRaidRosterInfo(index));

        if (isMasterLooter) then
            return method, index;
        end
    end
end;
