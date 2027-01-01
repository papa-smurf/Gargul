local L = Gargul_L;

---@type GL
local _, GL = ...;

local DB = GL.DB; ---@type DB
local CommActions = GL.Data.Constants.Comm.Actions;
local SOFTRES_BASE_POINTS = 100;

---@class BoostedRolls
local BoostedRolls = {
    _initialized = false,
    broadcastInProgress = false,
    requestingData = false,
    MaterializedData = {
        DetailsByPlayerName = {},
    },
    QueuedUpdates = {},
    QueuedUpdateBroadcastTimer = false,
    QueuedUpdateFirstQueuedAt = false,
};
GL.BoostedRolls = BoostedRolls; ---@type BoostedRolls

--[[ INITIALIZATION ]]

---@return boolean
function BoostedRolls:_init()
    if (self._initialized) then
        return false;
    end

    --- Register listener for whisper command.
    GL.Events:register("BoostedRollsWhisperListener", "CHAT_MSG_WHISPER", function (event, message, sender)
        if (GL.Settings:get("BoostedRolls.enableWhisperCommand", true)) then
            self:handleWhisperCommand(event, message, sender);
        end
    end);

    GL.Events:register("BoostedRollsUserJoinedGroupListener", "GL.USER_JOINED_NEW_GROUP", function () self:requestData(); end);

    -- Bonus rolls imported from Softres are worthless without the soft-reserves they belong to
    GL.Events:register("BoostedRollsSoftresClearedListener", "GL.SOFTRES_CLEARED", function ()
        if (self:importedFromSoftres()) then
            self:clear(false);
        end
    end);

    -- Make sure BoostedRoll changes are only broadcasted once every 3 seconds
    -- but never wait longer than 10 seconds in total in case updates keep coming in
    GL.Events:register("BoostedRollsUpdateQueuedListener", "GL.BOOSTED_ROLLS_UPDATE_QUEUED", function ()
        local debounceSeconds = 3;
        local maxWaitSeconds = 10;

        GL.Interface.BoostedRolls.Overview:refreshTable();
        GL:cancelTimer(self.QueuedUpdateBroadcastTimer);

        self.QueuedUpdateFirstQueuedAt = self.QueuedUpdateFirstQueuedAt or GetServerTime();
        local waitedSoFar = GetServerTime() - self.QueuedUpdateFirstQueuedAt;
        local delay = math.max(0, math.min(debounceSeconds, maxWaitSeconds - waitedSoFar));

        self.QueuedUpdateBroadcastTimer = GL:after(delay, nil, function ()
            self.QueuedUpdateFirstQueuedAt = false;
            self:broadcastQueuedUpdates();
        end);
    end);

    self:materializeData();

    self._initialized = true;
    return true;
end

--[[ IDENTITY ]]

---@param player string
---@param realm? string
---@return string
function BoostedRolls:playerGUID(player, realm)
    return strlower(GL:addRealm(player, realm));
end

---@return string
function BoostedRolls:myGUID()
    return strlower(GL.User.fqn);
end

--- Get the normalized player name (or alias parent if available)
---
---@param playerName string
---@return string
function BoostedRolls:normalizedName(playerName)
    local normalizedName = strlower(GL:addRealm(playerName));

    --- Follow alias table if present
    return DB:get("BoostedRolls.Aliases." .. normalizedName, normalizedName);
end

--[[ TRUST ]]

--- Check whether we trust the given player (currently used to auto-accept incoming broadcasts)
---
---@param playerName? string
---@return boolean
function BoostedRolls:playerIsTrusted(playerName)
    if (not playerName) then
        return false;
    end

    local trustedPlayerCSV = GL.Settings:get("BoostedRolls.automaticallyAcceptDataFrom", "");
    local TrustedPlayers = GL:explode(trustedPlayerCSV, ",");
    for _, player in pairs(TrustedPlayers) do
        if (GL:playerNamesMatch(player, GL:formatPlayerName(playerName))) then
            return true;
        end
    end

    return false;
end

--- Mark a given player as "trusted"
---
---@param playerName string
---@return nil
function BoostedRolls:markPlayerAsTrusted(playerName)
    playerName = strtrim(playerName);

    if (GL:empty(playerName)
        or self:playerIsTrusted(playerName)
    ) then
        return;
    end

    local trustedPlayerCSV = GL.Settings:get("BoostedRolls.automaticallyAcceptDataFrom", "");
    local TrustedPlayers = GL:explode(trustedPlayerCSV, ",");

    table.insert(TrustedPlayers, playerName);
    GL.Settings:set("BoostedRolls.automaticallyAcceptDataFrom", table.concat(TrustedPlayers, ","));
end

--- Remove a player from the list of "trusted" players
---
---@param playerName string
---@return nil
function BoostedRolls:removePlayerFromTrusted(playerName)
    playerName = strtrim(playerName);

    if (GL:empty(playerName)
        or not self:playerIsTrusted(playerName)
    ) then
        return;
    end

    local trustedPlayerCSV = GL.Settings:get("BoostedRolls.automaticallyAcceptDataFrom", "");
    local TrustedPlayers = GL:explode(trustedPlayerCSV, ",");
    local NewTrustedPlayers = {};
    local nameFormatted = GL:formatPlayerName(playerName);
    local fqn = GL:addRealm(playerName);

    for _, trustedPlayer in pairs(TrustedPlayers) do
        if (not GL:playerNamesMatch(trustedPlayer, nameFormatted)
            and not GL:playerNamesMatch(trustedPlayer, fqn)
        ) then
            table.insert(NewTrustedPlayers, trustedPlayer);
        end
    end

    GL.Settings:set("BoostedRolls.automaticallyAcceptDataFrom", table.concat(NewTrustedPlayers, ","));
end

--[[ STATE ]]

--- Check whether boosted rolls are enabled
---
---@return boolean
function BoostedRolls:enabled()
    return GL.Settings:get("BoostedRolls.enabled", false);
end

--- Raiders don't get a boosted roll button when a roll bracket already uses its text
---
---@return string|nil What's wrong, nil when the button text is fine
function BoostedRolls:identifierError()
    if (not self:enabled()) then
        return;
    end

    local identifier = GL.Settings:get("BoostedRolls.identifier", "BR");

    for _, Bracket in pairs(GL.Settings:get("RollTracking.Brackets", {})) do
        if (Bracket[1] == identifier) then
            return (L["The boosted roll button won't show, \"%s\" is also the identifier of a roll bracket"]):format(identifier);
        end
    end
end

--- Where the boosted roll button goes between the other roll buttons, behind them unless the position is one of theirs
---
---@param position any Saved or received over comm
---@param numberOfBrackets number
---@return number
function BoostedRolls:buttonIndex(position, numberOfBrackets)
    position = math.floor(tonumber(position) or 0);

    return position >= 1 and position <= numberOfBrackets and position or numberOfBrackets + 1;
end

--- Check whether there are boosted rolls available
---
---@return boolean
function BoostedRolls:available()
    return GL:higherThanZero(DB:get("BoostedRolls.MetaData.importedAt", 0));
end

--- Check whether the current boosted roll data was imported from a Softres.it string
---
---@return boolean
function BoostedRolls:importedFromSoftres()
    return DB:get("BoostedRolls.MetaData.source") == GL.Data.Constants.BoostedRollSources.softres;
end

--- Check whether changes made by hand are sent to the group, Softres bonuses never are (the broadcast has no room for them)
---
---@return boolean
function BoostedRolls:sharesChanges()
    return not self:importedFromSoftres()
        and GL:toboolean(GL.Settings:get("BoostedRolls.automaticallyShareData"))
        and GL:toboolean(self:userIsAllowedToBroadcast());
end

--- The points an award's undo gives back
---
---@param AwardEntry table
---@return number
function BoostedRolls:refundFor(AwardEntry)
    local uuid = DB:get("BoostedRolls.MetaData.uuid");
    local SoftresBonus, ItemBoost = AwardEntry.BRBonus, AwardEntry.BRBoost;

    -- With Softres data the cost is a roll total, only the bonus itself comes back
    if (type(SoftresBonus) == "table") then
        if (not self:importedFromSoftres() or SoftresBonus.uuid ~= uuid) then
            return 0;
        end

        return (SoftresBonus.itemBonus or 0) + (SoftresBonus.sharedBonus or 0);
    end

    if (self:importedFromSoftres() or not self:hasPoints(AwardEntry.awardedTo)) then
        return 0;
    end

    local boost = type(ItemBoost) == "table" and ItemBoost.uuid == uuid and ItemBoost.bonus or 0;

    return math.max(0, tonumber(AwardEntry.BRCost) or 0) + boost;
end

--- Check whether a bonus roll is consumed the moment it's used, as opposed to only on a win
---
---@return boolean
function BoostedRolls:consumedOnUse()
    return self:importedFromSoftres() and GL:toboolean(DB:get("BoostedRolls.MetaData.consumedOnUse", false));
end

--- Determine if a player is present in the table
---
---@param name string
---@return boolean
function BoostedRolls:hasPoints(name)
    if (type(name) ~= "string") then
        return false;
    end

    local normalizedName = self:normalizedName(name);

    return self.MaterializedData.DetailsByPlayerName[normalizedName] ~= nil;
end

--- Get a player's points
---
---@param name string
---@return number
function BoostedRolls:getPoints(name)
    local default = GL.Settings:get("BoostedRolls.defaultPoints", 0);

    if (type(name) ~= "string") then
        return default;
    end

    local normalizedName = self:normalizedName(name);

    return GL:tableGet(self.MaterializedData or {}, "DetailsByPlayerName." .. normalizedName .. ".points", default);
end

--- Get a player's Softres bad luck protection options for an item. The first option is rolled with the regular
--- boosted roll button, the others get their own button: " S" (shared pool) and "+" (item and shared pool combined)
---
---@param name string
---@param itemID number|string
---@return table[] Array of { kind = "item"|"shared"|"combined", suffix = ""|" S"|"+", points = number, }
function BoostedRolls:softresRollOptions(name, itemID)
    local Options = {};

    if (type(name) ~= "string"
        or not self:importedFromSoftres()
        or not self:hasPoints(name)
    ) then
        return Options;
    end

    itemID = tonumber(itemID);
    local Details = self.MaterializedData.DetailsByPlayerName[self:normalizedName(name)];
    local reserved = GL.SoftRes:itemIDIsReservedByPlayer(itemID, name);
    local allowUnreserved = DB:get("BoostedRolls.MetaData.reservedOnly") == false
        and GL.Settings:get("SoftRes.BadLuckProtection.allowUnreserved", true);

    if (not reserved and not allowUnreserved) then
        return Options;
    end

    local boostedID = reserved and self:boostedItemID(name, itemID);
    local itemBonus = boostedID and Details.ItemBonuses[boostedID] or 0;
    local sharedBonus = math.max(0, Details.points - SOFTRES_BASE_POINTS);

    if (itemBonus > 0) then
        tinsert(Options, { kind = "item", points = SOFTRES_BASE_POINTS + itemBonus, });
    end

    if (sharedBonus > 0) then
        tinsert(Options, { kind = "shared", points = SOFTRES_BASE_POINTS + sharedBonus, });
    end

    if (itemBonus > 0 and sharedBonus > 0
        and GL.Settings:get("SoftRes.BadLuckProtection.allowCombined", true)
    ) then
        tinsert(Options, { kind = "combined", points = SOFTRES_BASE_POINTS + itemBonus + sharedBonus, });
    end

    for index, Option in ipairs(Options) do
        Option.suffix = index == 1 and "" or (Option.kind == "shared" and " S" or "+");
    end

    return Options;
end

--- Find the Softres bad luck protection option a roll range belongs to. Identical ranges count as the item's own bonus first
---
---@param name string
---@param itemID number|string
---@param low number
---@param high number
---@return table|nil See softresRollOptions
function BoostedRolls:softresRollOptionForRange(name, itemID, low, high)
    for _, Option in ipairs(self:softresRollOptions(name, itemID)) do
        if (self:minBoostedRoll(Option.points) == tonumber(low)
            and self:maxBoostedRoll(Option.points) == tonumber(high)
        ) then
            return Option;
        end
    end
end

--- The item a player's bonus for itemID is stored under: itself, or another that counts as the same item
---
---@param name string
---@param itemID number|string
---@return number|nil
function BoostedRolls:boostedItemID(name, itemID)
    if (not self:hasPoints(name)) then
        return;
    end

    local Boosts = self.MaterializedData.DetailsByPlayerName[self:normalizedName(name)].ItemBonuses;
    local Keys = self:importedFromSoftres() and GL.SoftRes:sameItemKeys(Boosts, itemID)
        or GL.ItemDataManager:keysByName(Boosts, itemID);

    for _, boostedID in ipairs(Keys) do
        if (Boosts[boostedID] > 0) then
            return boostedID;
        end
    end
end

--- The extra points a player gets on one item, without Softres data. That has options of its own, see softresRollOptions
---
---@param name string
---@param itemID number|string
---@return number
function BoostedRolls:itemBoost(name, itemID)
    local boostedID = not self:importedFromSoftres() and self:boostedItemID(name, itemID);

    if (not boostedID) then
        return 0;
    end

    return self.MaterializedData.DetailsByPlayerName[self:normalizedName(name)].ItemBonuses[boostedID];
end

--- The points a player rolls with on an item, item boost included
---
---@param name string
---@param itemID number|string
---@return number
function BoostedRolls:pointsForItem(name, itemID)
    return self:getPoints(name) + self:itemBoost(name, itemID);
end

--- The boosted roll buttons a player with an entry gets for an item
---
---@param name string
---@param itemID number|string
---@return table[] See softresRollOptions
function BoostedRolls:rollOptions(name, itemID)
    if (self:importedFromSoftres()) then
        return self:softresRollOptions(name, itemID);
    end

    if (not self:hasPoints(name)) then
        return {};
    end

    return { { suffix = "", points = self:pointsForItem(name, itemID), }, };
end

--- Who has a bonus on this item
---
---@param Tooltip table See GL.ItemTooltip:build
---@param itemLink string
---@return nil
function BoostedRolls:buildTooltip(Tooltip, itemLink)
    if (not self:enabled() or not self:available()) then
        return;
    end

    -- Softres bonuses show next to the reservation itself, unless those are hidden
    local fromSoftres = self:importedFromSoftres();
    if (fromSoftres and GL.Settings:get("SoftRes.enableTooltips")) then
        return;
    end

    local itemID = GL:getItemIDFromLink(itemLink);
    local Players = {};

    for name in pairs(self.MaterializedData.DetailsByPlayerName or {}) do
        local bonus = self:itemBonusOnWin(name, itemID);

        if (bonus > 0) then
            table.insert(Players, {
                name = name,
                bonus = bonus,
                points = fromSoftres and SOFTRES_BASE_POINTS + bonus or self:pointsForItem(name, itemID),
            });
        end
    end

    if (#Players == 0) then
        return;
    end

    table.sort(Players, function (a, b)
        if (a.points ~= b.points) then
            return a.points > b.points;
        end

        return a.name < b.name;
    end);

    local Section = Tooltip:section(L["Boosted Rolls"], { limit = 10, });
    for _, Player in ipairs(Players) do
        Section:player(Player.name, ("%s (+%s)"):format(Player.points, Player.bonus));
    end
end

GL.ItemTooltip:register("BoostedRolls", 250, function (Tooltip, itemLink)
    BoostedRolls:buildTooltip(Tooltip, itemLink);
end);

--[[ ROLL MATH ]]

--- Format a boosted roll.
---
---@param points any
---@return number|nil
function BoostedRolls:toPoints(points)
    points = tonumber(points);

    if not points then
        return;
    end

    points = math.max(0, math.floor(points));
    return points;
end

--- Get the reserve threshold, or nil when unlimited (threshold set to 0).
---
---@return number|nil
function BoostedRolls:threshold()
    local threshold = GL.Settings:get("BoostedRolls.reserveThreshold", 0);

    if (not GL:higherThanZero(threshold)) then
        return;
    end

    return threshold;
end

--- Calculate roll points from points.
---
---@param points number
---@return number
function BoostedRolls:rollPoints(points)
    local threshold = self:threshold();

    if (not threshold) then
        return points;
    end

    return math.min(threshold, points);
end

--- Calculate reserve from points.
---
---@param points number
---@return number
function BoostedRolls:reserve(points)
    local threshold = self:threshold();

    if (not threshold) then
        return 0;
    end

    return math.max(0, points - threshold);
end

--- Calculate max roll from points.
---
---@param points number
---@return number
function BoostedRolls:maxBoostedRoll(points)
    local threshold = self:threshold();

    if (not threshold) then
        return math.max(1, points);
    end

    return math.max(1, math.min(threshold, points));
end

--- Calculate min roll from points.
---
---@param points number
---@return number
function BoostedRolls:minBoostedRoll(points)
    local Systems = GL.Data.Constants.BoostedRollSystems;
    local system = GL.Settings:get("BoostedRolls.system", Systems.INCREASED_BOTH);

    -- Fixed will result in player with 140 points rolling /rnd 140-140
    if (system == Systems.FIXED) then
        return self:maxBoostedRoll(points);
    end

    -- Increased max will result in player with 140 points rolling /rnd 1-140
    if (system == Systems.INCREASED_MAX) then
        return 1;
    end

    -- /rnd 1-100 yields 100 possible numbers
    -- /rnd 60-160 (60 points) yields 101 possible numbers which would give an undesired disadvantage,
    -- hence the -99 which effectively turns it into /rnd 61-160 instead
    return math.max(1, self:maxBoostedRoll(points) - 99);
end

--- Turn a regular 1-100 roll into the roll the same player would have made with these points
---
---@param roll number
---@param points number
---@return number, number, number The roll, the lowest and the highest roll possible
function BoostedRolls:projectRoll(roll, points)
    local Systems = GL.Data.Constants.BoostedRollSystems;
    local system = GL.Settings:get("BoostedRolls.system", Systems.INCREASED_BOTH);
    local low, high = self:minBoostedRoll(points), self:maxBoostedRoll(points);
    local projected = roll + high - 100;

    if (system == Systems.FIXED) then
        projected = high;
    elseif (system == Systems.INCREASED_MAX) then
        projected = math.ceil(roll * high / 100);
    end

    return math.max(low, math.min(high, projected)), low, high;
end

--- Detect boosted rolls.
---
---@param low number
---@param high number
---@return boolean
function BoostedRolls:isBoostedRoll(low, high)
    local threshold = self:threshold();

    --- Check maximum.
    if (self:maxBoostedRoll(high) ~= high or (threshold and high > threshold)) then
        return false;
    end

    --- Check minimum.
    return self:minBoostedRoll(high) == low;
end

--[[ MUTATIONS ]]

--- Snapshot the settings we're about to override for a Softres import (unless already snapshotted) and apply Softres-friendly defaults.
---
---@return table
function BoostedRolls:applySoftresSettings()
    local PreviousSettings = self:importedFromSoftres()
        and DB:get("BoostedRolls.MetaData.PreviousSettings")
        or {
            enabled = GL.Settings:get("BoostedRolls.enabled", false),
            automaticallyShareData = GL.Settings:get("BoostedRolls.automaticallyShareData", true),
            reserveThreshold = GL.Settings:get("BoostedRolls.reserveThreshold", 0),
            defaultPoints = GL.Settings:get("BoostedRolls.defaultPoints", 0),
        };

    GL.Settings:set("BoostedRolls.enabled", true);
    GL.Settings:set("BoostedRolls.automaticallyShareData", false);
    GL.Settings:set("BoostedRolls.reserveThreshold", 0);
    GL.Settings:set("BoostedRolls.defaultPoints", SOFTRES_BASE_POINTS);

    return PreviousSettings;
end

--- Restore the settings that were overridden by a Softres import.
---
---@return nil
function BoostedRolls:restorePreviousSettings()
    local PreviousSettings = DB:get("BoostedRolls.MetaData.PreviousSettings");

    if (type(PreviousSettings) ~= "table") then
        return;
    end

    GL.Settings:set("BoostedRolls.enabled", PreviousSettings.enabled);
    GL.Settings:set("BoostedRolls.automaticallyShareData", PreviousSettings.automaticallyShareData);
    GL.Settings:set("BoostedRolls.reserveThreshold", PreviousSettings.reserveThreshold);
    GL.Settings:set("BoostedRolls.defaultPoints", PreviousSettings.defaultPoints);
end

--- Clear all boosted roll data
---
---@param redraw? boolean Defaults to true
---@return nil
function BoostedRolls:clear(redraw)
    redraw = redraw ~= false;

    if (self:importedFromSoftres()) then
        self:restorePreviousSettings();
    end

    self.QueuedUpdates = {};
    DB.BoostedRolls = {
        Points = {},
        ItemBonuses = {},
        Aliases = {},
        MetaData = {},
    };
    self.MaterializedData = {
        DetailsByPlayerName = {},
    };

    GL.Events:fire("GL.BOOSTEDROLLS_CLEARED");
    GL.Interface.BoostedRolls.Overview:close();

    if (redraw) then
        self:draw();
    end
end

--- Import Softres.it bad luck protection, converting the shared bonus into Boosted Roll points (100 base + bonus).
--- Item bonuses are kept separately, players can roll with either pool or both combined.
---
---@param BonusRolls table Array of { name, bonus, perItemBonus? } as provided by the Softres.it Gargul export
---@param PlayerMap table Map of Softres name -> in-game name, as returned by SoftRes:fixPlayerNames
---@param Options table { softresID string, consumedOnUse boolean, reservedOnly? boolean, force? boolean }
---@return boolean
function BoostedRolls:importFromSoftres(BonusRolls, PlayerMap, Options)
    Options = Options or {};

    if (GL:empty(BonusRolls)) then
        return false;
    end

    -- Softres names keep their original casing in the player map
    local LowercasePlayerMap = {};
    for softresName, playerName in pairs(PlayerMap or {}) do
        LowercasePlayerMap[strlower(softresName)] = playerName;
    end
    PlayerMap = LowercasePlayerMap;

    local softresID = tostring(Options.softresID or "");
    local consumedOnUse = GL:toboolean(Options.consumedOnUse);
    -- Exports from before bonusrolls_reserved_only only allowed bonuses on reserved items
    local reservedOnly = Options.reservedOnly ~= false;
    local force = GL:toboolean(Options.force);

    -- We already imported this exact Softres data, no need (and no want, we might've consumed bonuses since) to redo it
    if (not force
        and self:importedFromSoftres()
        and DB:get("BoostedRolls.MetaData.softresID", "") == softresID
    ) then
        return false;
    end

    local apply = function ()
        local PreviousSettings = self:applySoftresSettings();

        local Points = {};
        local ItemBonuses = {};
        local Aliases = {};

        for _, Entry in pairs(BonusRolls) do
            local softresName = strlower(tostring(Entry.name or ""));
            local bonus = math.max(0, tonumber(Entry.bonus) or 0);

            -- perItemBonus is keyed by item ID (as a string, JSON keys are always strings)
            local PlayerItemBonuses = {};
            if (type(Entry.perItemBonus) == "table") then
                for itemID, itemBonus in pairs(Entry.perItemBonus) do
                    itemID = tonumber(itemID);
                    itemBonus = tonumber(itemBonus);

                    if (GL:higherThanZero(itemID) and GL:higherThanZero(itemBonus)) then
                        PlayerItemBonuses[itemID] = itemBonus;
                    end
                end
            end

            if (not GL:empty(softresName)
                and (bonus > 0 or not GL:empty(PlayerItemBonuses))
            ) then
                local mainName = PlayerMap[softresName] or softresName;
                local mainGUID = self:playerGUID(mainName);
                local _, mainRealm = GL:stripRealm(mainGUID);

                Points[mainGUID] = SOFTRES_BASE_POINTS + bonus;

                if (not GL:empty(PlayerItemBonuses)) then
                    ItemBonuses[mainGUID] = PlayerItemBonuses;
                end

                -- The player's name was "fixed", link the original Softres name as an alias
                if (PlayerMap[softresName]) then
                    local aliasGUID = self:playerGUID(softresName, mainRealm);

                    if (aliasGUID ~= mainGUID) then
                        Aliases[aliasGUID] = mainGUID;
                    end
                end
            end
        end

        if (GL:empty(Points)) then
            return false;
        end

        self.QueuedUpdates = {};
        DB.BoostedRolls = {
            Points = Points,
            ItemBonuses = ItemBonuses,
            Aliases = Aliases,
            MetaData = {
                importedAt = GetServerTime(),
                updatedAt = GetServerTime(),
                uuid = GL:uuid(),
                source = GL.Data.Constants.BoostedRollSources.softres,
                softresID = softresID,
                consumedOnUse = consumedOnUse,
                reservedOnly = reservedOnly,
                PreviousSettings = PreviousSettings,
            },
        };

        self:materializeData();
        GL.Events:fire("GL.BOOSTEDROLLS_IMPORTED");
        GL.Interface.BoostedRolls.Overview:refreshTable();

        return true;
    end;

    -- There's existing non-Softres data, ask the user before overwriting it
    if (self:available()
        and not self:importedFromSoftres()
    ) then
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Softres.it bonus rolls were found. Do you want to clear your existing boosted roll data and import the new bonus rolls?"],
            OnYes = apply,
        });

        return false;
    end

    return apply();
end

--- The bonus a player loses by winning an item, whatever they rolled with
---
---@param name string
---@param itemID number|string
---@return number
function BoostedRolls:itemBonusOnWin(name, itemID)
    if (not self:enabled() or not self:hasPoints(name)) then
        return 0;
    end

    if (not self:importedFromSoftres()) then
        return self:itemBoost(name, itemID);
    end

    local boostedID = GL.SoftRes:itemIDIsReservedByPlayer(itemID, name) and self:boostedItemID(name, itemID);

    return boostedID and self.MaterializedData.DetailsByPlayerName[self:normalizedName(name)].ItemBonuses[boostedID] or 0;
end

--- Use up what a player spends by winning an item
---
---@param name string
---@param itemID number|string
---@param usesItemBonus boolean Whether they lose their bonus on this item, see itemBonusOnWin
---@param low? number The minimum of their boosted roll, if that's what they won with
---@param high? number The maximum of their boosted roll
---@return table { BRCost = number|nil, BRBonus = table|nil, BRBoost = table|nil } To store with the award, BRCost is only set for Softres rolls
function BoostedRolls:consumeOnWin(name, itemID, usesItemBonus, low, high)
    local Spent = {};
    usesItemBonus = GL:toboolean(usesItemBonus);

    if (not self:enabled()) then
        return Spent;
    end

    if (self:importedFromSoftres()) then
        Spent.BRCost, Spent.BRBonus = self:consumeSoftresBonus(name, itemID, low, high, usesItemBonus);
    elseif (usesItemBonus) then
        Spent.BRBoost = self:consumeItemBoost(name, itemID);
    end

    return Spent;
end

--- Consume a player's Softres bad luck protection: the item's bonus, the shared pool, or both.
--- The roll range tells which one was used.
---
---@param playerName string
---@param itemID number|string
---@param low? number The minimum of the boosted roll
---@param high? number The maximum of the boosted roll
---@param usesItemBonus? boolean Whether the item's bonus is used up, defaults to what the roll used
---@return number|nil The points that were consumed, or nil if nothing was consumed
---@return table|nil What was consumed, see restoreSoftresBonus
function BoostedRolls:consumeSoftresBonus(playerName, itemID, low, high, usesItemBonus)
    if (not self:importedFromSoftres() or not self:hasPoints(playerName)) then
        return;
    end

    local Option = self:softresRollOptionForRange(playerName, itemID, low, high);
    local normalizedName = self:normalizedName(playerName);
    local Details = self.MaterializedData.DetailsByPlayerName[normalizedName];
    itemID = self:boostedItemID(playerName, itemID);

    if (usesItemBonus == nil) then
        usesItemBonus = Option ~= nil and Option.kind ~= "shared";
    end
    usesItemBonus = usesItemBonus and itemID ~= nil;

    if (not Option and not usesItemBonus) then
        return;
    end

    local Consumed = { uuid = DB:get("BoostedRolls.MetaData.uuid"), };

    if (usesItemBonus) then
        Consumed.itemID, Consumed.itemBonus = itemID, Details.ItemBonuses[itemID];
        Details.ItemBonuses[itemID] = nil;

        if (DB.BoostedRolls.ItemBonuses and DB.BoostedRolls.ItemBonuses[normalizedName]) then
            DB.BoostedRolls.ItemBonuses[normalizedName][itemID] = nil;
        end
    end

    if (Option and Option.kind ~= "item") then
        Consumed.sharedBonus = math.max(0, Details.points - SOFTRES_BASE_POINTS);
        Details.points = SOFTRES_BASE_POINTS;
        DB.BoostedRolls.Points[normalizedName] = SOFTRES_BASE_POINTS;
    end

    DB:set("BoostedRolls.MetaData.updatedAt", GetServerTime());

    -- Bonuses on items the player didn't reserve can never be spent
    local hasBonusLeft = Details.points > SOFTRES_BASE_POINTS;
    for bonusItemID, bonus in pairs(Details.ItemBonuses) do
        hasBonusLeft = hasBonusLeft or (bonus > 0 and GL.SoftRes:itemIDIsReservedByPlayer(bonusItemID, playerName));
    end

    if (not hasBonusLeft) then
        self:deletePoints(normalizedName);
    end

    GL.Interface.BoostedRolls.Overview:refreshTable();

    return Option and Option.points, Consumed;
end

--- Give back bad luck protection that was used on an award which got undone
---
---@param playerName string
---@param Consumed table Returned by consumeSoftresBonus
---@return nil
function BoostedRolls:restoreSoftresBonus(playerName, Consumed)
    -- A newer import already holds the right numbers
    if (type(playerName) ~= "string"
        or type(Consumed) ~= "table"
        or not self:importedFromSoftres()
        or Consumed.uuid ~= DB:get("BoostedRolls.MetaData.uuid")
    ) then
        return;
    end

    local normalizedName = self:normalizedName(playerName);

    if (not self.MaterializedData.DetailsByPlayerName[normalizedName]) then
        self:addPlayer(normalizedName, true);
    end

    local Details = self.MaterializedData.DetailsByPlayerName[normalizedName];

    if (Consumed.sharedBonus) then
        self:setPoints(normalizedName, Details.points + Consumed.sharedBonus, true);
    end

    if (Consumed.itemID and Consumed.itemBonus) then
        self:setItemBonus(normalizedName, Consumed.itemID, (Details.ItemBonuses[Consumed.itemID] or 0) + Consumed.itemBonus, true);
    end

    GL.Interface.BoostedRolls.Overview:refreshTable();
end

--- Use up a player's item boost once they won the item, whatever they rolled with. Without Softres data only
---
---@param name string
---@param itemID number|string
---@return table|nil What was used up, see restoreItemBoost
function BoostedRolls:consumeItemBoost(name, itemID)
    local boost = self:itemBoost(name, itemID);

    if (boost <= 0) then
        return;
    end

    local normalizedName = self:normalizedName(name);
    itemID = self:boostedItemID(name, itemID);

    self:queueUpdate(normalizedName, nil, { itemID = itemID, bonus = 0, });
    self.MaterializedData.DetailsByPlayerName[normalizedName].ItemBonuses[itemID] = nil;
    GL.Interface.BoostedRolls.Overview:refreshTable();

    return { uuid = DB:get("BoostedRolls.MetaData.uuid"), itemID = itemID, bonus = boost, };
end

--- Give back an item boost that was used on an award which got undone
---
---@param name string
---@param Consumed table Returned by consumeItemBoost
---@return nil
function BoostedRolls:restoreItemBoost(name, Consumed)
    -- A newer import already holds the right numbers
    if (type(name) ~= "string"
        or type(Consumed) ~= "table"
        or self:importedFromSoftres()
        or Consumed.uuid ~= DB:get("BoostedRolls.MetaData.uuid")
        or not self:hasPoints(name)
    ) then
        return;
    end

    local normalizedName = self:normalizedName(name);
    local current = self.MaterializedData.DetailsByPlayerName[normalizedName].ItemBonuses[Consumed.itemID] or 0;

    self:queueUpdate(normalizedName, nil, { itemID = Consumed.itemID, bonus = current + Consumed.bonus, });
    GL.Interface.BoostedRolls.Overview:refreshTable();
end

--- Set a player's bonus for one item
---
---@param name string
---@param itemID number
---@param bonus number
---@param dontBroadcast? boolean
---@return nil
function BoostedRolls:setItemBonus(name, itemID, bonus, dontBroadcast)
    local normalizedName = self:normalizedName(name);
    local Details = self.MaterializedData.DetailsByPlayerName[normalizedName];
    itemID = tonumber(itemID);
    bonus = self:toPoints(bonus);

    if (not Details or not itemID or not bonus) then
        return;
    end

    -- Zero stays in memory so it can be raised again until the next reload
    Details.ItemBonuses[itemID] = bonus;

    DB.BoostedRolls.ItemBonuses = DB.BoostedRolls.ItemBonuses or {};
    DB.BoostedRolls.ItemBonuses[normalizedName] = DB.BoostedRolls.ItemBonuses[normalizedName] or {};
    DB.BoostedRolls.ItemBonuses[normalizedName][itemID] = bonus > 0 and bonus or nil;
    DB:set("BoostedRolls.MetaData.updatedAt", GetServerTime());

    if (not dontBroadcast and self:sharesChanges()) then
        self:shareUpdate({ playerName = normalizedName, itemBonus = { itemID = itemID, bonus = bonus, }, });
    end
end

--- Add one player with the default points
---
---@param name string
---@param dontBroadcast? boolean
---@return nil
function BoostedRolls:addPlayer(name, dontBroadcast)
    local normalizedName = self:normalizedName(name);

    if (self.MaterializedData.DetailsByPlayerName[normalizedName]) then
        return;
    end

    local default = GL.Settings:get("BoostedRolls.defaultPoints", 0);

    DB:set("BoostedRolls.Points." .. normalizedName, default);
    DB:set("BoostedRolls.MetaData.importedAt", DB:get("BoostedRolls.MetaData.importedAt") or GetServerTime());
    DB:set("BoostedRolls.MetaData.updatedAt", GetServerTime());

    if (not DB:get("BoostedRolls.MetaData.uuid")) then
        DB:set("BoostedRolls.MetaData.uuid", GL:uuid());
    end

    self:materializeData();

    if (not dontBroadcast and self:sharesChanges()) then
        self:shareUpdate({ playerName = normalizedName, points = default, });
    end
end

--- Set aliases
---
---@param name string
---@param aliases table
---@param dontBroadcast? boolean
---@return nil
function BoostedRolls:setAliases(name, aliases, dontBroadcast)
    if (type(name) ~= "string") then
        return;
    end

    dontBroadcast = GL:toboolean(dontBroadcast);

    local mainGUID = self:playerGUID(name);
    local _, mainRealm = GL:stripRealm(mainGUID);

    if (self.MaterializedData.DetailsByPlayerName[mainGUID]) then
        --- Reset old aliases
        for _, alias in pairs(self.MaterializedData.DetailsByPlayerName[mainGUID].Aliases) do
            DB.BoostedRolls.Aliases[alias] = nil;
        end

        --- Set new aliases
        local cleanAliases = {};
        for _, alias in pairs(aliases) do
            alias = self:playerGUID(alias, mainRealm);

            --- Check that this alias does not yet exist, otherwise skip.
            if (not DB.BoostedRolls.Aliases[alias]) then
                DB.BoostedRolls.Aliases[alias] = mainGUID;
                table.insert(cleanAliases, alias);
            end
        end
        self.MaterializedData.DetailsByPlayerName[mainGUID].Aliases = cleanAliases;
        DB:set("BoostedRolls.MetaData.updatedAt", GetServerTime());

        if (not dontBroadcast and self:sharesChanges()) then
            self:shareUpdate({ playerName = mainGUID, aliases = aliases, });
        end
    end
end

--- Set a player's points
---
---@param name string
---@param points number
---@param dontBroadcast? boolean
---@return number|nil
function BoostedRolls:setPoints(name, points, dontBroadcast)
    if (type(name) ~= "string") then
        return;
    end

    dontBroadcast = GL:toboolean(dontBroadcast);

    local normalizedName = self:normalizedName(name);

    if (not self.MaterializedData.DetailsByPlayerName[normalizedName]) then
        return;
    end

    points = math.max(0, math.min(GL.Settings:get("BoostedRolls.maxmimumPoints", points), points));
    self.MaterializedData.DetailsByPlayerName[normalizedName].points = points;
    DB:set("BoostedRolls.Points." .. normalizedName, points);
    DB:set("BoostedRolls.MetaData.updatedAt", GetServerTime());

    if (not dontBroadcast and self:sharesChanges()) then
        self:shareUpdate({ playerName = normalizedName, points = points, });
    end

    return points;
end

--- Delete an entry
---
---@param name string
---@param dontBroadcast? boolean
---@return nil
function BoostedRolls:deletePoints(name, dontBroadcast)
    if (type(name) ~= "string") then
        return;
    end

    dontBroadcast = GL:toboolean(dontBroadcast);

    local normalizedName = self:normalizedName(name);

    if (not self.MaterializedData.DetailsByPlayerName[normalizedName]) then
        return;
    end

    for _, alias in pairs(self.MaterializedData.DetailsByPlayerName[normalizedName].Aliases or {}) do
        DB.BoostedRolls.Aliases[alias] = nil;
    end

    self.MaterializedData.DetailsByPlayerName[normalizedName] = nil;
    DB.BoostedRolls.Points[normalizedName] = nil;

    if (DB.BoostedRolls.ItemBonuses) then
        DB.BoostedRolls.ItemBonuses[normalizedName] = nil;
    end
    DB:set("BoostedRolls.MetaData.updatedAt", GetServerTime());

    if (not dontBroadcast and self:sharesChanges()) then
        self:shareUpdate({ playerName = normalizedName, delete = true, });
    end
end

--- Charge the winner of an item and remember the cost as the default for the next award
---
---@param name string
---@param cost number|string|nil
---@return number|nil What they paid, less than the cost when they didn't have enough points. Store this with the award
function BoostedRolls:payForAward(name, cost)
    cost = self:toPoints(cost);

    if (not cost) then
        return;
    end

    if (cost > 0) then
        GL.Settings:set("BoostedRolls.defaultCost", cost);
    end

    return self:subtractPoints(name, cost);
end

--- Add points to a give user's balance
---
---@param playerName string
---@param points number
---
---@return number
function BoostedRolls:addPoints(playerName, points)
    playerName = self:normalizedName(playerName);
    local currentPoints = self:getPoints(playerName) or 0;

    return self:queueUpdate(playerName, currentPoints + points);
end

--- Subtract points from a give user's balance
---
---@param playerName string
---@param points number
---@return number The points they lost, they can't go below zero
function BoostedRolls:subtractPoints(playerName, points)
    if (points <= 0 or not self:hasPoints(playerName)) then
        return 0;
    end

    playerName = self:normalizedName(playerName);
    local currentPoints = self:getPoints(playerName);
    local paid = math.min(currentPoints, points);

    self:queueUpdate(playerName, currentPoints - paid);
    GL.Interface.BoostedRolls.Overview:refreshTable();

    return paid;
end

--- Adds missing raiders with default points
---
---@return nil
function BoostedRolls:addMissingRaiders()
    local default = GL.Settings:get("BoostedRolls.defaultPoints", 0);
    local AddedPlayers = {};

    -- Not in a group, add the current player
    if (not GL.User.isInGroup) then
        if (not self:hasPoints(self:myGUID())) then
            DB:set("BoostedRolls.Points." .. self:myGUID(), default);
            table.insert(AddedPlayers, self:myGUID());
        end

    -- Go through everyone in the raid
    else
        for _, Player in pairs(GL.User:groupMembers()) do
            local normalizedName = self:normalizedName(Player.fqn);
            if (not self:hasPoints(normalizedName)) then
                DB:set("BoostedRolls.Points." .. normalizedName, default);
                table.insert(AddedPlayers, normalizedName);
            end
        end
    end

    if (GL:empty(AddedPlayers)) then
        return;
    end

    DB:set("BoostedRolls.MetaData.importedAt", GetServerTime());
    DB:set("BoostedRolls.MetaData.updatedAt", GetServerTime());

    if (not DB:get("BoostedRolls.MetaData.uuid")) then
        DB:set("BoostedRolls.MetaData.uuid", GL:uuid());
    end

    self:materializeData();

    -- Let the rest of the group know about the newly added players
    if (self:sharesChanges()) then
        for _, playerName in pairs(AddedPlayers) do
            table.insert(self.QueuedUpdates, {
                playerName = playerName,
                points = default,
            });
        end

        GL.Events:fire("GL.BOOSTED_ROLLS_UPDATE_QUEUED");
    end
end

--[[ MATERIALIZATION ]]

--- Materialize the boosted roll data to make it more accessible during runtime
---
---@return nil
function BoostedRolls:materializeData()
    local DetailsByPlayerName = {}; -- Details including aliases by player name

    --- Create entries from points data
    for name, points in pairs(DB:get("BoostedRolls.Points", {})) do
        name = self:playerGUID(name);
        points = self:toPoints(points or 0);

        if (type(name) == "string"
            and not GL:empty(name)
            and not DetailsByPlayerName[name]
        ) then
            GL:tableSet(DetailsByPlayerName, name .. ".Aliases", {});
            DetailsByPlayerName[name].points = points;
            DetailsByPlayerName[name].ItemBonuses = {};
            DetailsByPlayerName[name].class = GL.Player:classByName(name);
        end
    end

    --- Add item bonuses
    for name, ItemBonuses in pairs(DB:get("BoostedRolls.ItemBonuses", {})) do
        name = self:playerGUID(name);

        if (DetailsByPlayerName[name] and type(ItemBonuses) == "table") then
            for itemID, bonus in pairs(ItemBonuses) do
                itemID = tonumber(itemID);
                bonus = self:toPoints(bonus);

                if (itemID and GL:higherThanZero(bonus)) then
                    DetailsByPlayerName[name].ItemBonuses[itemID] = bonus;
                end
            end

            GL.ItemDataManager:preloadNames(DetailsByPlayerName[name].ItemBonuses);
        end
    end

    --- Add aliases
    for alias, main in pairs(DB:get("BoostedRolls.Aliases", {})) do
        alias = self:playerGUID(alias or "");
        main = self:playerGUID(main or "");

        if (type(alias) == "string" and type(main) == "string"
            and not GL:empty(alias) and not GL:empty(main)
        ) then
            if (DetailsByPlayerName[main] and not DetailsByPlayerName[alias]) then
                table.insert(DetailsByPlayerName[main].Aliases, alias);
            end
        end
    end

    self.MaterializedData.DetailsByPlayerName = DetailsByPlayerName;
end

--[[ IMPORT & EXPORT ]]

--- Read a CSV or TSV string without importing it
---
---@param data string
---@return table Points
---@return table Aliases
---@return number totalLines
---@return number skippedLines
---@return table<string, table<number, number>> ItemBonuses
function BoostedRolls:parseImport(data)
    local Points = {};
    local Aliases = {};
    local ItemBonuses = {};
    local totalLines = 0;
    local skippedLines = 0;

    -- If the user copy/pasted from google sheets there will be addition quotes that need to be removed
    data = tostring(data or ""):gsub("\"", "");

    for line in data:gmatch("[^\n]+") do
        totalLines = totalLines + 1;

        --- We expect lines to be in the form,
        --- where the individual variables are comma, tab, or spaces separated:
        --- PlayerName,Points,Alias1,Alias2...,ItemID+Bonus...
        --- e.g., "Foobar,240,Barfoo,19019+20"
        --- This facilitates imports from CSV, TSV files or pasting from Google Docs
        local Segments = GL:separateImportValues(line);

        local playerName = Segments[1] and self:playerGUID(Segments[1]);
        local points = self:toPoints(Segments[2]);

        if (not GL:empty(playerName) and not Points[playerName] and points) then
            Points[playerName] = points;

            --- Further segments are item boosts or aliases (alts)
            for i = 3, #Segments do
                local itemID, bonus = strmatch(Segments[i], "^(%d+)%s*%+%s*(%d+)$");

                if (itemID) then
                    ItemBonuses[playerName] = ItemBonuses[playerName] or {};
                    ItemBonuses[playerName][tonumber(itemID)] = tonumber(bonus);
                else
                    local alias = self:playerGUID(tostring(Segments[i]));
                    if (not GL:empty(alias) and not Points[alias] and not Aliases[alias]) then
                        Aliases[alias] = playerName;
                    end
                end
            end
        else
            skippedLines = skippedLines + 1;
        end
    end

    return Points, Aliases, totalLines, skippedLines, ItemBonuses;
end

--- Import a CSV or TSV data string
---
---@param data string
---@param openOverview? boolean Defaults to false
---@param MetaData? table Defaults to freshly generated metadata
---@param ItemBoosts? table<string, table<number, number>> Item boosts that came next to the data, see broadcastContent
---@return boolean
function BoostedRolls:import(data, openOverview, MetaData, ItemBoosts)
    local Points, Aliases, totalLines, skippedLines, ItemBonuses = self:parseImport(data);

    if (GL:empty(Points)) then
        GL.Interface.BoostedRolls.Importer:setStatus(L["Invalid data provided. Make sure that the contents follows the required format and no header row is included"]);

        return false;
    end

    -- This data no longer comes from Softres, restore whatever settings we overrode on its behalf
    if (self:importedFromSoftres()) then
        self:restorePreviousSettings();
    end

    MetaData = MetaData or {};

    for name, Boosts in pairs(type(ItemBoosts) == "table" and ItemBoosts or {}) do
        name = self:playerGUID(tostring(name));

        for itemID, bonus in pairs(Points[name] and type(Boosts) == "table" and Boosts or {}) do
            itemID, bonus = tonumber(itemID), self:toPoints(bonus);

            if (itemID and GL:higherThanZero(bonus)) then
                ItemBonuses[name] = ItemBonuses[name] or {};
                ItemBonuses[name][itemID] = bonus;
            end
        end
    end

    self.QueuedUpdates = {}; -- Those belong to the data we're replacing
    DB.BoostedRolls = {
        Points = Points,
        Aliases = Aliases,
        ItemBonuses = ItemBonuses,
        MetaData = {
            importedAt = MetaData.importedAt or GetServerTime(),
            updatedAt = MetaData.updatedAt or GetServerTime(),
            uuid = MetaData.uuid or GL:uuid(),
        },
    };

    if (skippedLines > 0) then
        GL:success((L["Import of boosted roll data successful, %d/%d line(s) were skipped due to an invalid format"]):format(skippedLines, totalLines));
    else
        GL:success(L["Import of boosted roll data successful"]);
    end
    self:materializeData();
    GL.Events:fire("GL.BOOSTEDROLLS_IMPORTED");
    GL.Interface.BoostedRolls.Importer:close();

    if (openOverview) then
        self:draw();

        -- The user is in charge of automatically sharing TMB data
        -- after importing it, let's get crackin'!
        if (GL.Settings:get("BoostedRolls.automaticallyShareData")
            and self:userIsAllowedToBroadcast()
        ) then
            self:broadcast();
        end
    end

    return true;
end

--- Every player's item boosts, empty with Softres data (those come with the soft-reserves)
---
---@return table<string, table<number, number>>
function BoostedRolls:itemBoosts()
    local Boosts = {};

    if (self:importedFromSoftres()) then
        return Boosts;
    end

    for name, Entry in pairs(self.MaterializedData.DetailsByPlayerName) do
        for itemID, bonus in pairs(Entry.ItemBonuses) do
            if (bonus > 0) then
                Boosts[name] = Boosts[name] or {};
                Boosts[name][itemID] = bonus;
            end
        end
    end

    return Boosts;
end

--- Export to CSV
---
---@param displayFrame boolean
---@param withoutItemBoosts? boolean
---@return string
function BoostedRolls:export(displayFrame, withoutItemBoosts)
    local Boosts = withoutItemBoosts and {} or self:itemBoosts();

    -- Calculate max aliases to output a CSV compliant string
    local numAliases = 0;
    for _, Entry in pairs(self.MaterializedData.DetailsByPlayerName) do
        numAliases = math.max(numAliases, #Entry.Aliases);
    end

    -- Create CSV string
    local csv = "";
    for name, Entry in pairs(self.MaterializedData.DetailsByPlayerName) do
        csv = ("%s%s,%s"):format(csv, name, Entry.points);

        -- Always add maximum aliases
        for i = 1,numAliases do
            csv = csv .. ",";
            if (Entry.Aliases[i]) then
                csv = ("%s%s"):format(csv, Entry.Aliases[i]);
            end
        end

        local ItemIDs = {};
        for itemID in pairs(Boosts[name] or {}) do
            table.insert(ItemIDs, itemID);
        end
        table.sort(ItemIDs);

        for _, itemID in ipairs(ItemIDs) do
            csv = ("%s,%d+%d"):format(csv, itemID, Boosts[name][itemID]);
        end

        csv = csv .. "\n";
    end

    if (displayFrame) then
        GL:frameMessage(csv);
    end

    return csv;
end

--[[ COMM ]]

--- Broadcast our boosted roll data to the raid or group
---
---@return boolean
function BoostedRolls:broadcast()
    if (self.broadcastInProgress) then
        GL:error(L["Broadcast still in progress"]);
        return false;
    end

    -- No need to broadcast anything when not in a group, this also doesn't warrent a warning
    if (not GL.User.isInGroup) then
        return false;
    end

    if (not self:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return false;
    end

    -- Check if there's anything to share
    if (not self:available()) then
        GL:warning(L["Nothing to broadcast, import Boosted Rolls data first!"]);
        return false;
    end

    -- No need to keep any queued updates, we're doing a full broadcast now anyways
    self.QueuedUpdates = {};

    self.broadcastInProgress = true;
    GL.Events:fire("GL.BOOSTEDROLLS_BROADCAST_STARTED");

    local Broadcast = function ()
        GL:message(L["Broadcasting..."]);

        GL.Interface.BoostedRolls.Overview:setBroadcastProgress(L["Broadcasting..."]);

        GL.CommMessage.new({
            action = CommActions.broadcastBoostedRollsData,
            content = self:broadcastContent(),
            channel = "GROUP",
        }):send(function ()
            GL:success(L["Broadcast finished!"]);

            self.broadcastInProgress = false;
            self:broadcastQueuedUpdates();
            GL.Events:fire("GL.BOOSTEDROLLS_BROADCAST_ENDED");

            GL.Interface.BoostedRolls.Overview:setBroadcastProgress(L["Broadcast finished!"]);
        end, function (sent, total)
            GL.Interface.BoostedRolls.Overview:setBroadcastProgress((L["Sent %s of %s bytes"]):format(sent, total));
        end);
    end

    -- We're about to send a lot of data which will put strain on CTL
    -- Make sure we're out of combat before doing so!
    GL:afterCombatDo(Broadcast, function ()
        GL:notice(L["You are currently in combat, delaying broadcast"]);
    end);

    return true;
end

--- Item boosts travel next to the import string, older versions would read them as aliases
---
---@return table
function BoostedRolls:broadcastContent()
    return {
        importString = self:export(false, true),
        itemBoosts = self:itemBoosts(),
        MetaData = DB:get("BoostedRolls.MetaData", {}),
    };
end

--- Process an incoming boosted roll broadcast
---
---@param CommMessage CommMessage
---@return boolean|nil
function BoostedRolls:receiveBroadcast(CommMessage)
    -- No need to update our tables if we broadcasted them ourselves
    if (CommMessage.Sender.isSelf) then
        return true;
    end

    local importString = CommMessage.content.importString or "";
    local MetaData = CommMessage.content.MetaData or {};
    local importBroadcast = function ()
        if (GL:empty(importString)) then
            GL:warning((L["Couldn't process BoostedRolls data received from %s"]):format(CommMessage.Sender.name));

            return false;
        end

        GL:warning((L["Attempting to process incoming BoostedRolls data from %s"]):format(CommMessage.Sender.name));

        return self:import(importString, false, MetaData, CommMessage.content.itemBoosts);
    end;

    --- Check whether we can trust this sender (and as such immediately accept the incoming broadcast)
    if (self:playerIsTrusted(CommMessage.Sender.name)
        or self:playerIsTrusted(CommMessage.senderFqn)
    ) then
        importBroadcast();
        return;
    end

    --- Display different messages depending on whether it is an update of the same import or completely new data.
    local uuid = DB:get("BoostedRolls.MetaData.uuid", "");
    local updatedAt = DB:get("BoostedRolls.MetaData.updatedAt", 0);
    local question;
    if (MetaData.uuid and uuid == MetaData.uuid) then -- This is an update to our dataset
        question = (L[ [[
Are you sure you want to update your existing boosted rolls with data from %s?

Your latest update was on |c00A79EFF%s, theirs on |c00A79EFF%s.]]]):format(
            GL:formatPlayerName(CommMessage.Sender.name, { colorize = true, }),
            date(L["%Y-%m-%d %H:%M"], updatedAt),
            date(L["%Y-%m-%d %H:%M"], MetaData.updatedAt or 0)
        );
    elseif (not GL:empty(uuid)) then -- This is a different dataset, not an update
        question = (L["Are you sure you want to clear your existing boosted roll data and import new data broadcasted by %s?"]):format(CommMessage.Sender.name);
    else -- We don't have a dataset yet, import!
        return importBroadcast();
    end

    local Dialog = {
        question = question,
        OnYes = importBroadcast,
        sender = CommMessage.Sender.name,
    };

    GL.Interface.Dialogs.IncomingBoostedRollDataDialog:open(Dialog);
end

--- Request BoostedRolls data from the person in charge (ML or Leader)
---
---@return nil
function BoostedRolls:requestData()
    if (self.requestingData
        or (_G.UnitInBattleground and UnitInBattleground("player"))
    ) then
        return;
    end

    self.requestingData = true;

    local playerToRequestFrom = (function ()
        -- We are the ML, we need to import the data ourselves
        if (GL.User.isMasterLooter) then
            return;
        end

        local lootMethod, masterLooterIndex = GL.GetLootMethod();

        -- Master looting is not active and we are the leader, this means we should import it ourselves
        if (lootMethod ~= "master"
            and GL.User.isLead
        ) then
            return;
        end

        -- Master looting is active, return the name of the master looter
        if (lootMethod == "master") then
            return GetRaidRosterInfo(masterLooterIndex);
        end

        -- Fetch the group leader
        local maximumNumberOfGroupMembers = _G.MEMBERS_PER_RAID_GROUP;
        if (GL.User.isInRaid) then
            maximumNumberOfGroupMembers = _G.MAX_RAID_MEMBERS;
        end

        for index = 1, maximumNumberOfGroupMembers do
            local name, rank = GetRaidRosterInfo(index);

            -- Rank 2 means leader
            if (name and rank == 2) then
                return name;
            end
        end
    end)();

    -- There's no one to request data from, return
    if (GL:empty(playerToRequestFrom)) then
        self.requestingData = false;
        return;
    end

    -- We send a data request to the person in charge
    -- He will compare the ID and importedAt timestamp on his end to see if we actually need his data
    GL.CommMessage.new({
        action = CommActions.requestBoostedRollsData,
        content = DB:get("BoostedRolls.MetaData", {}),
        channel = "WHISPER",
        recipient = playerToRequestFrom,
    }):send();

    -- Keep the guard up for a bit instead of resetting it immediately, so that
    -- multiple requestData() calls in quick succession (e.g. repeated group-join events)
    -- don't all fire off a whisper
    GL:after(5, nil, function ()
        self.requestingData = false;
    end);
end

--- Reply to a player's BoostedRolls data request
---
---@param CommMessage CommMessage
---@return nil
function BoostedRolls:replyToDataRequest(CommMessage)
    -- I don't have boosted rolls enabled, leave me alone!
    if (not self:enabled()) then
        return;
    end

    -- I don't have any data, leave me alone!
    if (not self:available()) then
        return;
    end

    -- We're not in a group (anymore), no need to help this person out
    if (not GL.User.isInGroup) then
        return;
    end

    -- Nice try, but we don't allow auto-sharing
    if (not GL.Settings:get("BoostedRolls.automaticallyShareData")) then
        return;
    end

    -- Nice try, but we're not allowed to share data
    if (not self:userIsAllowedToBroadcast()) then
        return;
    end

    -- The player is not in the same guild, this is something we won't support in data requests
    if (not GL.User:playerIsGuildMember(CommMessage.senderFqn)) then
        return;
    end

    local uuid = CommMessage.content.uuid or "";
    local lastUpdate = CommMessage.content.updatedAt or 0;
    -- Your data is up to date, leave me alone!
    if (not GL:empty(uuid)
        and uuid == DB:get("BoostedRolls.MetaData.uuid", "")
        and lastUpdate >= DB:get("BoostedRolls.MetaData.updatedAt", 0)
    ) then
        return;
    end

    -- Looks like you need my data, here it is!
    GL.CommMessage.new({
        action = CommActions.broadcastBoostedRollsData,
        content = self:broadcastContent(),
        channel = "WHISPER",
        recipient = CommMessage.senderFqn,
    }):send();
end

--- Change a player's points or item bonus and always share it, whatever the "Automatically share data" setting says.
--- Meant for awards, changes made by hand follow the setting (see sharesChanges)
---
---@param playerName string
---@param points? number
---@param ItemBonus? table { itemID = number, bonus = number }
---@return number
function BoostedRolls:queueUpdate(playerName, points, ItemBonus)
    local dontBroadcast = true;
    playerName = self:normalizedName(playerName);

    if (points) then
        points = self:setPoints(playerName, points, dontBroadcast);

        -- Nil when we don't have this player
        if (points) then
            self:shareUpdate({ playerName = playerName, points = points, });
        end
    end

    if (ItemBonus) then
        self:setItemBonus(playerName, ItemBonus.itemID, ItemBonus.bonus, dontBroadcast);
        self:shareUpdate({ playerName = playerName, itemBonus = ItemBonus, });
    end

    -- Return the BR points after sanitation
    return self:getPoints(playerName);
end

--- What an update changes, two of the same kind for the same player can be merged
---
---@param Update table
---@return string
local function updateKind(Update)
    if (Update.itemBonus) then
        return "item" .. tostring(Update.itemBonus.itemID);
    end

    return Update.aliases and "aliases" or "points";
end

--- Queue an update for the group. A newer update replaces the queued one it makes obsolete, so clicking
--- +/- ten times still sends a single update
---
---@param Update table { playerName = string, points? = number, aliases? = table, delete? = boolean, itemBonus? = table }
---@return nil
function BoostedRolls:shareUpdate(Update)
    local kind = updateKind(Update);
    local replaced = false;
    Update.playerName = self:playerGUID(Update.playerName);

    for i = #self.QueuedUpdates, 1, -1 do
        local Queued = self.QueuedUpdates[i];

        if (Queued.playerName == Update.playerName) then
            if (Update.delete) then
                table.remove(self.QueuedUpdates, i);

            -- Whatever was queued before a delete is about a previous entry
            elseif (Queued.delete) then
                break;

            elseif (updateKind(Queued) == kind) then
                -- An alias can move between players, so those have to stay in the order they were made
                if (Update.aliases) then
                    table.remove(self.QueuedUpdates, i);
                else
                    self.QueuedUpdates[i] = Update;
                    replaced = true;
                end

                break;
            end
        end
    end

    if (not replaced) then
        table.insert(self.QueuedUpdates, Update);
    end

    -- Fire an event to let the application know that an update was queued
    GL.Events:fire("GL.BOOSTED_ROLLS_UPDATE_QUEUED");
end

--- Send out the queued updates
---
---@return boolean|nil
function BoostedRolls:broadcastQueuedUpdates()
    if (not GL.User.isInGroup) then
        self.QueuedUpdates = {};
        return false;
    end

    -- A full broadcast sends what's queued when it's done, receivers would overwrite anything that arrives before it
    if (self.broadcastInProgress or #self.QueuedUpdates == 0) then
        return false;
    end

    if (not self:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return false;
    end

    GL.CommMessage.new({
        action = CommActions.broadcastBoostedRollsMutation,
        content = {
            updates = self.QueuedUpdates,
            uuid = DB:get("BoostedRolls.MetaData.uuid", ""),
        },
        channel = "GROUP",
    }):send();

    self.QueuedUpdates = {};
end

--- Process an incoming boosted roll update
---
---@param CommMessage CommMessage
---@return boolean|nil
function BoostedRolls:receiveUpdate(CommMessage)
    -- No need to update our tables if we broadcasted them ourselves
    if (CommMessage.Sender.isSelf) then
        GL.Interface.BoostedRolls.Overview:refreshTable();
        return true;
    end

    local uuid = DB:get("BoostedRolls.MetaData.uuid", "");

    local importUuid = CommMessage.content.uuid or GL:uuid();
    local updates = CommMessage.content.updates or {};

    local importBroadcast = (function (update)
        if (type(update) ~= "table" or type(update.playerName) ~= "string" or update.playerName == "") then
            return;
        end

        local playerName = update.playerName;
        local aliases = update.aliases or nil;
        local points = update.points or nil;
        local delete = update.delete or false;
        local dontBroadcast = true;

        if (points) then
            -- The sender added this player
            if (not self:hasPoints(playerName)) then
                self:addPlayer(playerName, dontBroadcast);
            end

            self:setPoints(playerName, points, dontBroadcast);
        end

        if (aliases) then
            self:setAliases(playerName, aliases, dontBroadcast);
        end

        if (delete) then
            self:deletePoints(playerName, dontBroadcast);
        end

        if (type(update.itemBonus) == "table") then
            local itemID = tonumber(update.itemBonus.itemID);
            self:setItemBonus(playerName, itemID, update.itemBonus.bonus, dontBroadcast);

            -- The item needs a name to show and to match others with the same name
            if (itemID) then
                GL:onItemLoadDo(itemID, function ()
                    GL.Interface.BoostedRolls.Overview:refreshTable();
                end);
            end
        end

        GL.Interface.BoostedRolls.Overview:refreshTable();
    end);

    --- We only update if we have the same source data.
    if (not GL:empty(uuid) and importUuid == uuid) then
        for _, update in pairs(updates) do
            importBroadcast(update);
        end
    end
end

--- Check whether the current user is allowed to broadcast BoostedRolls data
---
---@return boolean
function BoostedRolls:userIsAllowedToBroadcast()
    return GL.User.isInGroup and (GL.User.isMasterLooter or GL.User.hasAssist);
end

--[[ UI ENTRY POINTS ]]

--- Draw either the importer or overview
--- based on the current boosted roll data
---
---@return nil
function BoostedRolls:draw()
    -- Show the boosted rolls overview instead
    GL.Interface.BoostedRolls.Overview:draw();
end

--- Checks and handles whisper commands if enabled.
---
---@param _ string
---@param message string
---@param sender string
---@return nil
function BoostedRolls:handleWhisperCommand(_, message, sender)
    local validPrefixDetected = false;
    for _, prefix in pairs(GL:explode(L["!bonus|!rb|!br"], "|") or {}) do
        if (GL:strStartsWith(message, prefix)) then
            validPrefixDetected = true;
            break;
        end
    end

    if (not validPrefixDetected) then
        return;
    end

    -- Everything after the command is the name, which can contain spaces
    local name = GL:textAfterFirstWord(message);
    local askingForSelf = GL:empty(name);

    name = askingForSelf and GL:formatPlayerName(sender) or name;
    name = self:normalizedName(name);

    local points = self:getPoints(name);
    local low = self:minBoostedRoll(points);
    local high = self:maxBoostedRoll(points);
    local ext = "";
    if (not self:hasPoints(name)) then
        ext = " " .. L.CHAT["(default)"];
    end

    local identifier = GL.Settings:get("BoostedRolls.identifier", "BR");
    local chatMessage = askingForSelf
        and (L.CHAT["Your %s roll is /rnd %d-%d%s"]):format(identifier, low, high, ext)
        or (L.CHAT["Player %s's %s roll is /rnd %d-%d%s"]):format(GL:capitalize(name), identifier, low, high, ext);

    GL:sendChatMessage(chatMessage, "WHISPER", nil, sender);
end

-- materializeData stamps names with User.realm
GL:registerForInit(BoostedRolls, { "User", });
