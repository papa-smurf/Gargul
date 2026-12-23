local L = Gargul_L;

---@type GL
local _, GL = ...;

---@type DB
local DB = GL.DB;

---@type Constants
local Constants = GL.Data.Constants;

---@type CommActions
local CommActions = Constants.Comm.Actions;

---@type Settings
local Settings = GL.Settings; ---@type Settings

---@class SoftRes
local SoftRes = {
    _initialized = false,
    announcedImportSoftResAt = false,
    broadcastInProgress = false,
    maxNumberOfSoftReservedItems = 6,
    requestingData = false,
    lastTooltipData = nil,
    lastTooltipItemLink = nil,
    lastTooltipTime = nil,
    PendingBonusRolls = nil, -- Bonus rolls from the last imported Gargul string, consumed by BoostedRolls:importFromSoftres

    MaterializedData = {
        ClassByPlayerName = {},
        DetailsByPlayerName = {},
        HardReserveDetailsByID = {},
        PlayerNamesByItemID = {},
        ReservedItemIDs = {},
        SoftReservedItemIDs = {},
    },
};
GL.SoftRes = SoftRes;

--- @return boolean
function SoftRes:_init()
    if (self._initialized) then
        return false;
    end

    --- Connect to LootReserve
    GL:after(5, nil, function ()
        if (type(_G.LootReserve) ~= "table"
            or type(_G.LootReserve.RegisterListener) ~= "function"
        ) then
            return;
        end

        local success, result = pcall(function ()
            return _G.LootReserve:RegisterListener(
                "RESERVES",
                GL.name,
                function (Reserves)
                    self:importLootReserveData(Reserves);
                end
            );
        end);

        if (success and result) then
            _G.LootReserve:PromptListener("RESERVES", GL.name)
        else
            GL:error(L["Failed to connect to LootReserve, contact support (include message below)"]);
            DevTools_Dump{ success, result };
        end
    end);

    --- Register listener for whisper command.
    GL.Events:register("SoftResWhisperListener", "CHAT_MSG_WHISPER", function (event, message, sender)
        if (self:available()
            and self:userIsAllowedToBroadcast()
            and GL.Settings:get("SoftRes.enableWhisperCommand", true)
        ) then
            self:handleWhisperCommand(event, message, sender);
        end
    end);

    --- Show an alert after sucessfully importing data
    GL.Events:register("AlertsSoftresImported", "GL.SOFTRES_IMPORTED", function ()
        self:showImportedAlert();
    end);

    -- Remove old SoftRes data if it's more than 10h old
    if (self:available()
        and DB:get("SoftRes.MetaData.importedAt") < GetServerTime() - 36000
    ) then
        self:clear();
    end

    GL.Events:register("SoftResUserJoinedGroupListener", "GL.USER_JOINED_NEW_GROUP", function () self:requestData(); end);

    -- If the user reloads instead of a login we have to wait a couple seconds for the game to update the group setup
    GL:after(5, "SoftResRequestDataAfterReload", function ()
        if (not GL.User.isInGroup) then
            return;
        end

        -- Check if we need to sync up with an existing multi-auction session
        self:requestData();
    end);

    local reportStatus = false; -- No need to notify of "fixed" names after every /reload
    self:materializeData(reportStatus);

    self._initialized = true;
    return true;
end

--- Checks and handles whisper commands if enabled.
---
---@param _ string
---@param message string
---@param sender string
---@return nil
function SoftRes:handleWhisperCommand(_, message, sender)
    local validPrefixDetected = false;
    for _, prefix in pairs(GL:explode(L["!sr|!softres|!softreserve"], "|") or {}) do
        if (GL:strStartsWith(message, prefix)) then
            validPrefixDetected = true;
            break;
        end
    end

    if (not validPrefixDetected) then
        return;
    end

    local name = GL:disambiguateName(sender);

    -- Fetch everything soft-reserved by the sender
    local Reserves = GL:tableGet(self.MaterializedData.DetailsByPlayerName, ("%s.Items"):format(
        GL:playerNameKey(name)
    ), {});

    -- Nothing reserved
    if (GL:empty(Reserves)) then
        GL:sendChatMessage(
            L.CHAT["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"],
            "WHISPER", nil, sender
        );

        return;
    end

    -- Make sure to preload all items with their corresponding item link before moving on
    local ItemIDs = {};
    for itemID in pairs(Reserves) do
        tinsert(ItemIDs, itemID);
    end

    GL:onItemLoadDo(ItemIDs, function (Details)
        local Entries = {};

        for _, Entry in pairs(Details) do
            local itemIDString = tostring(Entry.id);
            local entryString = Entry.link;

            if (Reserves[itemIDString] > 1) then
                entryString = (L.CHAT["%s (%sx)"]):format(entryString, Reserves[itemIDString]);
            end

            tinsert(Entries, entryString);
        end

        -- Let the sender know what he/she soft-reserved
        if (not GL:empty(Entries)) then
            GL:sendChatMessage(
                (L.CHAT["You reserved %s"]):format(table.concat(Entries, " ")),
                "WHISPER", nil, sender
            );

            -- Nudge players who didn't use all their reserves
            local reserved = self:reserveCount(self:getDetailsForPlayer(name));
            local limit = self:reserveLimitFor(name);
            if (reserved > 0 and reserved < limit) then
                GL:sendChatMessage(
                    (L.CHAT["You only reserved %s of %s items, add the rest on softres.it"]):format(reserved, limit),
                    "WHISPER", nil, sender
                );
            end

            return;
        end
    end);
end

--- Check whether there are soft-reserves available
---
---@return boolean
function SoftRes:available()
    return GL:higherThanZero(DB:get("SoftRes.MetaData.importedAt", 0));
end

--- Request SoftRes data from the person in charge (ML or Leader)
---
---@return nil
function SoftRes:requestData()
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
    -- He will compare the ID and updatedAt timestamp on his end to see if we actually need his data
    GL.CommMessage.new({
        action = CommActions.requestSoftResData,
        content = {
            currentSoftResID = GL.DB:get("SoftRes.MetaData.id"),
            softResDataUpdatedAt = GL.DB:get("SoftRes.MetaData.updatedAt"),
        },
        channel = "WHISPER",
        recipient = playerToRequestFrom,
    }):send();

    self.requestingData = false;
end

--- Reply to a player's SoftRes data request
---
---@param CommMessage CommMessage
---@return nil
function SoftRes:replyToDataRequest(CommMessage)
    -- I don't have any data, leave me alone!
    if (not self:available()) then
        return;
    end

    -- We're not in a group (anymore), no need to help this person out
    if (not GL.User.isInGroup) then
        return;
    end

    -- Nice try, but our SoftRes is marked as "hidden", no data for you!
    if (GL.DB:get("SoftRes.MetaData.hidden", true)) then
        return;
    end

    local playerSoftResID = CommMessage.content.currentSoftResID or "";
    local playerSoftResUpdatedAt = tonumber(CommMessage.content.softResDataUpdatedAt) or 0;

    -- Your data is newer than mine, leave me alone!
    if (not GL:empty(playerSoftResID)
        and playerSoftResUpdatedAt > 0
        and playerSoftResID == GL.DB:get("SoftRes.MetaData.id", "")
        and playerSoftResUpdatedAt > GL.DB:get("SoftRes.MetaData.updatedAt", 0)
    ) then
        return;
    end

    -- Looks like you need my data, here it is!
    GL.CommMessage.new({
        action = CommActions.broadcastSoftRes,
        content = DB:get("SoftRes.MetaData.importString"),
        channel = "WHISPER",
        recipient = CommMessage.senderFqn,
    }):send();
end

--- Check if an item is reserved by the current player
---
---@param itemIdentifier number|string
---@return boolean
function SoftRes:itemIsReservedByMe(itemIdentifier)
    local itemID = tonumber(itemIdentifier);
    local identifierIsLink = type(itemIdentifier) == "string";

    -- A string was provided, treat it as an item link and fetch its ID
    if (not itemID
        and identifierIsLink
    ) then
        itemID = GL:getItemIDFromLink(itemIdentifier);
    end

    if (not itemID) then
        return false;
    end

    return self:itemIDIsReservedByPlayer(itemID, GL.User.fqn);
end

--- Check if an item ID is reserved by the current player
---
---@param itemID number
---@return boolean
function SoftRes:itemIDIsReservedByMe(itemID)
    return self:itemIDIsReservedByPlayer(itemID, GL.User.fqn);
end

--- Check if an itemlink is reserved by the current player
---
---@param itemLink string
---@return boolean
function SoftRes:itemLinkIsReservedByMe(itemLink)
    return self:itemIDIsReservedByMe(GL:getItemIDFromLink(itemLink));
end

--- Materialize the SoftRes data to make it more accessible during runtime
---
---@return boolean
function SoftRes:materializeData()
    local ReservedItemIDs = {}; -- All reserved item ids (both soft- and hard)
    local SoftReservedItemIDs = {}; -- Soft-reserved item ids
    local DetailsByPlayerName = {}; -- Item ids per player name
    local PlayerNamesByItemID = {}; -- Player names per reserved item id
    local HardReserveDetailsByID = {}; -- Hard reserve details per item id

    for _, SoftResEntry in pairs(DB:get("SoftRes.SoftReserves", {})) do
        local class = strlower(SoftResEntry.class or "");
        local name = GL:playerNameKey(SoftResEntry.name or "");
        local note = SoftResEntry.note or "";
        local plusOnes = SoftResEntry.plusOnes or 0;

        if (type(name) == "string"
            and not GL:empty(name)
        ) then
            if (not DetailsByPlayerName[name]) then
                GL:tableSet(DetailsByPlayerName, name .. ".Items", {});
                DetailsByPlayerName[name].note = note;
                DetailsByPlayerName[name].class = class;

                if (GL:higherThanZero(plusOnes)) then
                    DetailsByPlayerName[name].plusOnes = plusOnes;
                else
                    DetailsByPlayerName[name].plusOnes = 0;
                end
            end

            if (GL:higherThanZero(tonumber(SoftResEntry.reserveLimit))) then
                DetailsByPlayerName[name].reserveLimit = tonumber(SoftResEntry.reserveLimit);
            end

            -- Store the player's class in the ClassByPlayerName array if the class is valid
            if (not GL:empty(class)
                and Constants.Classes[class]
            ) then
                self.MaterializedData.ClassByPlayerName[name] = class;
            end

            DetailsByPlayerName[name].ItemOrder = DetailsByPlayerName[name].ItemOrder or {};
            DetailsByPlayerName[name].ItemNotes = DetailsByPlayerName[name].ItemNotes or {};

            for idString, itemNote in pairs(SoftResEntry.ItemNotes or {}) do
                DetailsByPlayerName[name].ItemNotes[idString] = itemNote;
            end

            for _, itemID in pairs(SoftResEntry.Items or {}) do
                if (GL:higherThanZero(itemID)) then
                    local _, itemType = GL.GetItemInfoInstant(itemID);
                    if (not itemType) then
                        self:clearCorrupted();
                        return false;
                    end

                    -- This seems very counterintuitive, but using numeric keys
                    -- in a lua tables has some insanely annoying drawbacks
                    local idString = tostring(itemID);

                    if (not DetailsByPlayerName[name].Items[idString]) then
                        tinsert(DetailsByPlayerName[name].ItemOrder, idString);
                    end

                    if (not PlayerNamesByItemID[idString]) then
                        PlayerNamesByItemID[idString] = {};
                    end

                    -- It's now possible to reserve the same item multiple times so we no longer
                    -- check whether the given playername is unique!
                    tinsert(PlayerNamesByItemID[idString], name);

                    if (DetailsByPlayerName[name].Items[idString]) then
                        DetailsByPlayerName[name].Items[idString] = DetailsByPlayerName[name].Items[idString] + 1;
                    else
                        DetailsByPlayerName[name].Items[idString] = 1;
                    end
                end
            end
        end
    end

    for _, HardResEntry in pairs(DB:get("SoftRes.HardReserves", {})) do
        local id = tonumber(HardResEntry.id or 0);
        local reservedFor = GL:capitalize(HardResEntry["for"] or "");
        local note = HardResEntry.note or "";

        if (GL:higherThanZero(id)) then
            HardReserveDetailsByID[tostring(id)] = {
                id = id,
                reservedFor = reservedFor,
                note = note,
            };
        end
    end

    local reservedItemIDsIndex = 1;
    for idString in pairs(PlayerNamesByItemID) do
        SoftReservedItemIDs[idString] = true;
        ReservedItemIDs[idString] = reservedItemIDsIndex;

        reservedItemIDsIndex = reservedItemIDsIndex + 1;
    end

    for idString in pairs(HardReserveDetailsByID) do
        if (not ReservedItemIDs[idString]) then
            ReservedItemIDs[idString] = reservedItemIDsIndex;
            reservedItemIDsIndex = reservedItemIDsIndex + 1;
        end
    end

    self.MaterializedData.DetailsByPlayerName = DetailsByPlayerName;
    self.MaterializedData.HardReserveDetailsByID = HardReserveDetailsByID;
    self.MaterializedData.PlayerNamesByItemID = PlayerNamesByItemID;
    self.MaterializedData.ReservedItemIDs = GL:tableFlip(ReservedItemIDs);
    self.MaterializedData.SoftReservedItemIDs = SoftReservedItemIDs;

    return true;
end

--- Draw either the importer or overview
--- based on the current soft-reserve data
function SoftRes:draw()
    -- No data available, show importer
    if (not self:available()) then
        GL.Interface.SoftRes.Importer:draw();
        return;
    end

    -- No items were reserved yet (this is possible!)
    if (GL:empty(self.MaterializedData.ReservedItemIDs)) then
        return GL.Interface.SoftRes.Overview:draw();
    end

    -- Show the soft-reserve overview after all items are loaded
    -- This is to ensure that all item data is available before we draw the UI
    GL:onItemLoadDo(
        self.MaterializedData.ReservedItemIDs or {},
        function (_, error)
            if (not error) then
                return GL.Interface.SoftRes.Overview:draw();
            end

            self:clearCorrupted();
        end
    );
end

--- Empty values are returned as nil so callers can skip them
---
---@param itemID number|string
---@return nil|string, nil|string
function SoftRes:getHardReserveDetailsByID(itemID)
    local Details = GL:tableGet(SoftRes, "MaterializedData.HardReserveDetailsByID." .. tostring(itemID));

    if (not Details) then
        return;
    end

    local reservedFor = not GL:empty(Details.reservedFor) and Details.reservedFor or nil;
    local note = not GL:empty(Details.note) and Details.note or nil;

    return reservedFor, note;
end

---@param itemLink string
---@return nil|string, nil|string
function SoftRes:getHardReserveDetailsByItemLink(itemLink)
    return self:getHardReserveDetailsByID(GL:getItemIDFromLink(itemLink));
end

--- Get soft-reserve details for a given player
---
---@param name string The name of the player
---@return table
function SoftRes:getDetailsForPlayer(name)
    name = GL:playerNameKey(name);

    if (GL:empty(name)) then
        return {};
    end

    return GL:tableGet(self.MaterializedData.DetailsByPlayerName or {}, name, {});
end

--- Get a player's class by his name or return the default
---
---@param name string The name of the player
---@param defaultClass string|nil The default class in case the player's class could not be determined
function SoftRes:getPlayerClass(name, defaultClass)
    name = GL:playerNameKey(name);
    defaultClass = defaultClass or "priest";

    -- We try to fetch the class from the softreserve data first
    local ClassByPlayerName = self.MaterializedData.ClassByPlayerName or {};
    if (ClassByPlayerName[name]) then
        return ClassByPlayerName[name]
    end

    return GL.Player:classByName(name, defaultClass);
end

--- Check whether a given item id is reserved (either soft or hard)
---
---@param itemID number|string
---@param inRaidOnly? boolean
---@return boolean
function SoftRes:idIsReserved(itemID, inRaidOnly)
    if (type(inRaidOnly) ~= "boolean") then
        inRaidOnly = GL.User.isInGroup and Settings:get("SoftRes.hideInfoOfPeopleNotInGroup");
    end

    -- The item is hard-reserved
    if (self:IDIsHardReserved(itemID)) then
        return true;
    end

    -- The item linked to this id can have multiple IDs (head of Onyxia for example)
    local AllLinkedItemIDs = GL:getLinkedItemsForID(itemID, true);

    for _, itemID in pairs(AllLinkedItemIDs or {}) do
        local idString = tostring(itemID);
        local Reserves = self.MaterializedData.PlayerNamesByItemID[idString];

        if (Reserves) then
            if (not inRaidOnly) then
                return true;
            end

            for _, name in pairs(Reserves) do
                if (GL.User:unitInGroup(name)) then
                    return true;
                end
            end
        end
    end

    return false;
end

--- Check whether a given itemLink is reserved (either soft or hard)
---
---@param itemLink string
---@param inRaidOnly boolean
---@return boolean
function SoftRes:linkIsReserved(itemLink, inRaidOnly)
    return self:idIsReserved(GL:getItemIDFromLink(itemLink), inRaidOnly);
end

--- Check whether a given item id is hard-reserved
---
---@param itemID number|string
---@return boolean
function SoftRes:IDIsHardReserved(itemID)
    -- The item linked to this id can have multiple IDs (head of Onyxia for example)
    local AllLinkedItemIDs = GL:getLinkedItemsForID(itemID, true);

    for _, itemID in pairs(AllLinkedItemIDs or {}) do
        if (self.MaterializedData.HardReserveDetailsByID[tostring(itemID)] ~= nil) then
            return true;
        end
    end

    return false;
end

--- Check whether a given itemlink is hard-reserved
---
---@param itemLink string
---@return boolean
function SoftRes:linkIsHardReserved(itemLink)
    return self:IDIsHardReserved(GL:getItemIDFromLink(itemLink));
end

--- Clear all SoftRes data
---
---@return nil
function SoftRes:clear()
    DB:set("SoftRes", {});
    self.MaterializedData = {
        ClassByPlayerName = {},
        DetailsByPlayerName = {},
        HardReserveDetailsByID = {},
        PlayerNamesByItemID = {},
        ReservedItemIDs = {},
        SoftReservedItemIDs = {},
    };

    GL.Interface.SoftRes.Overview:close();

    GL.Events:fire("GL.SOFTRES_CLEARED");
end

--- Clear our data and let the user know that we encountered corruped data
function SoftRes:clearCorrupted()
    self:clear();
    self:draw();
    GL:error(L["One or more items could not be found. SoftRes was cleared. Make sure you import items that exist for this game version ( classic / SoD / retail )!"]);
end

--- Check whether the given player reserved the given item id
---
---@param itemID number|string
---@param playerName string
---@return boolean
function SoftRes:itemIDIsReservedByPlayer(itemID, playerName)
    local SoftResData = self.MaterializedData.PlayerNamesByItemID or {};

    -- The item linked to this id can have multiple IDs (head of Onyxia for example)
    local AllLinkedItemIDs = GL:getLinkedItemsForID(itemID, true);

    for _, itemID in pairs(AllLinkedItemIDs or {}) do
        if (GL:inTable(
            SoftResData[tostring(itemID)] or {},
            GL:playerNameKey(GL:disambiguateName(playerName))
        )) then
            return true;
        end
    end

    return false;
end

--- Fetch an item's reservations based on its ID
---
---@param itemID number|string
---@param inRaidOnly? boolean
---
---@return table
---
---@test /dump _G.Gargul.SoftRes:byItemID(52030);
function SoftRes:byItemID(itemID, inRaidOnly)
    -- An invalid item id was provided
    itemID = tonumber(itemID);
    if (not GL:higherThanZero(itemID)) then
        return {};
    end

    if (type(inRaidOnly) ~= "boolean") then
        inRaidOnly = GL.User.isInGroup and Settings:get("SoftRes.hideInfoOfPeopleNotInGroup");
    end

    -- The item linked to this id can have multiple IDs (head of Onyxia for example)
    local AllLinkedItemIDs = GL:getLinkedItemsForID(itemID, true);

    local GroupMemberNames = {};
    if (inRaidOnly) then
        GroupMemberNames = GL.User:groupMemberNames();
    end

    local ActiveReservations = {};
    for _, id in pairs(AllLinkedItemIDs) do
        local idString = tostring(id);

        -- If inRaidOnly is true we need to make sure we only return details of people who are actually in the raid
        for _, playerName in pairs(GL:tableGet(self.MaterializedData.PlayerNamesByItemID or {}, idString, {})) do
            if (not inRaidOnly or GL:inTable(GroupMemberNames, playerName)) then
                tinsert(ActiveReservations, playerName);
            end
        end
    end

    return ActiveReservations;
end

--- Fetch an item's soft reserves based on its item link
---
---@param itemLink string
---@param inRaidOnly boolean
---
---@return table
---
---@test /dump _G.Gargul.SoftRes:byItemLink("|cffa335ee|Hitem:52030::::::::80:::::|h[Conqueror's Mark of Sanctification]|h|r");
function SoftRes:byItemLink(itemLink, inRaidOnly)
    return self:byItemID(GL:getItemIDFromLink(itemLink), inRaidOnly);
end

--- Fetch an item's soft reserve amounts in a "Playername (x3)" format
---
---@param itemID number
---@param inRaidOnly? boolean
---@return table
function SoftRes:playerReserveAmountsByItemID(itemID, inRaidOnly)
    local SoftReserves = self:byItemID(itemID, inRaidOnly);
    local ActiveSoftResDetails = {};

    local ReservationsByPlayerName = {};
    for _, playerName in pairs(SoftReserves) do
        if (not ReservationsByPlayerName[playerName]) then
            ReservationsByPlayerName[playerName] = 1;
        else
            ReservationsByPlayerName[playerName] = ReservationsByPlayerName[playerName] + 1;
        end
    end

    -- This is necessary so we can sort the table based on number of reserves per item
    local Reservations = {};
    for playerName, reservations in pairs(ReservationsByPlayerName) do
        tinsert(Reservations, {
            player = playerName,
            reservations = reservations,
        })
    end
    ReservationsByPlayerName = {}; -- We no longer need this table, clean it up!

    -- Sort the reservations based on whoever reserved it more often (highest to lowest)
    table.sort(Reservations, function (a, b)
        if (a.reservations and b.reservations) then
            return a.reservations > b.reservations;
        end

        return false;
    end);

    -- Add the reservation details to ActiveReservations (add 2x / 3x etc when same item was reserved multiple times)
    for _, Entry in pairs(Reservations) do
        local entryString = Entry.player;

        -- User reserved the same item multiple times
        if (Entry.reservations > 1) then
            entryString = ("%s (%sx)"):format(GL:formatPlayerName(Entry.player), Entry.reservations);
        end

        tinsert(ActiveSoftResDetails, GL:capitalize(entryString));
    end

    return ActiveSoftResDetails;
end

--- Fetch an item's soft reserve amounts in a "Playername (x3)" format
---
---@param itemID number
---@param inRaidOnly boolean
---
---@return table
---
---@test /dump _G.Gargul.SoftRes:playerReserveAmountsByItemLink("|cffa335ee|Hitem:52030::::::::80:::::|h[Conqueror's Mark of Sanctification]|h|r");
function SoftRes:playerReserveAmountsByItemLink(itemLink, inRaidOnly)
    return self:playerReserveAmountsByItemID(GL:getItemIDFromLink(itemLink), inRaidOnly);
end

--- Append the soft reserves as defined in DB.SoftRes to an item's tooltip
---
---@param itemLink string
---@return table
function SoftRes:tooltipLines(itemLink)
    -- The player doesn't want to see softres details on tooltips
    if (not Settings:get("SoftRes.enableTooltips")) then
        return {};
    end

    local Lines = {};

    -- Check if the item is hard-reserved
    local itemID = GL:getItemIDFromLink(itemLink);
    if (self:IDIsHardReserved(itemID)) then
        local hardReservedFor, hardReservedNote = self:getHardReserveDetailsByID(itemID);

        tinsert(Lines, ("\n|cFFcc2743%s|r"):format(L["This item is hard-reserved"]));

        if (hardReservedFor) then
            tinsert(Lines, ("|cFFcc2743 %s|r"):format(
                (L["For: %s"]):format(GL:formatPlayerName(hardReservedFor, { colorize = true, })))
            );
        end

        if (hardReservedNote) then
            tinsert(Lines, (L["|c00CC2743 Note: %s"]):format(hardReservedNote));
        end

        return Lines;
    end

    local Reservations = self:byItemLink(itemLink);

    local itemHasActiveReservations = false;
    local ReservationsByPlayerName = {};
    for _, playerName in pairs(Reservations) do
        if (not ReservationsByPlayerName[playerName]) then
            ReservationsByPlayerName[playerName] = 1;
        else
            ReservationsByPlayerName[playerName] = ReservationsByPlayerName[playerName] + 1;
        end

        itemHasActiveReservations = true;
    end

    -- No active reservations were found for this item
    if (not itemHasActiveReservations) then
        return {};
    end

    -- Add the header
    tinsert(Lines, ("\n|cFFEFB8CD%s|r"):format(L["Reserved by"]));

    -- This is necessary so we can sort the table based on number of reserves per item
    local ActiveReservations = {};
    for playerName, reservations in pairs(ReservationsByPlayerName) do
        tinsert(ActiveReservations, {
            player = playerName,
            reservations = reservations,
        });
    end
    ReservationsByPlayerName = {}; -- We no longer need this table, clean it up!

    -- Sort the reservations based on whoever reserved it more often (highest to lowest)
    table.sort(ActiveReservations, function (a, b)
        if (a.reservations and b.reservations) then
            return a.reservations > b.reservations;
        end

        return false;
    end);

    -- Add the reservation details to ActiveReservations (add 2x / 3x etc when same item was reserved multiple times)
    for _, Entry in pairs(ActiveReservations) do
        local class = self:getPlayerClass(Entry.player, 0);
        local entryString = ("|c00%s%s"):format(
            GL:classHexColor(class, GL.Data.Constants.disabledTextColor),
            GL:capitalize(Entry.player)
        );

        -- User reserved the same item multiple times
        if (Entry.reservations > 1) then
            entryString = (L["%s (%sx)"]):format(entryString, Entry.reservations);
        end

        -- Add the actual soft reserves to the tooltip
        tinsert(Lines, entryString);
    end

    return Lines;
end

--- How many times did the given player reserve the given item?
---
---@param idOrLink number|string
---@param playerName string
---@return number
function SoftRes:playerReservesOnItem(idOrLink, playerName)
    local concernsID = GL:higherThanZero(tonumber(idOrLink));
    local itemID;

    if (concernsID) then
        itemID = math.floor(tonumber(idOrLink));
    else
        itemID = GL:getItemIDFromLink(idOrLink);
    end

    -- The item linked to this id can have multiple IDs (head of Onyxia for example)
    local AllLinkedItemIDs = GL:getLinkedItemsForID(itemID, true);

    local reserved = 0;

    for _, itemID in pairs(AllLinkedItemIDs or {}) do
        reserved = reserved + GL:tableGet(self.MaterializedData.DetailsByPlayerName, ("%s.Items.%s"):format(
            GL:playerNameKey(playerName),
            itemID
        ), 0);
    end

    return reserved;
end

--- Try to import the data provided in the import window
---
---@param data string
---@return boolean
function SoftRes:import(data, openOverview)
    openOverview = GL:toboolean(openOverview);
    local broadcast = openOverview; -- Automatically broadcast after importing?
    local reportStatus = openOverview; -- Notify of fixed names and other messages?
    local success = false;
    -- Captured first: importing replaces MetaData, and a later broadcast of the same raid must not forget who imported it
    local previousID = DB:get("SoftRes.MetaData.id");
    local wasImporter = GL:toboolean(DB:get("SoftRes.MetaData.importedBySelf"));

    -- Cleared here so a CSV/Weakaura import (which never sets it) can't reuse stale bonus rolls
    self.PendingBonusRolls = nil;

    -- Make sure all the required properties are available and of the correct type
    if (GL:empty(data)) then
        GL.Interface.SoftRes.Importer:setStatus(L["Invalid soft-reserve data provided"]);
        return false;
    end

    -- A CSV string was provided, import it
    if (GL:strContains(data, ",")) then
        success = self:importCSVData(data, reportStatus);
    else
        -- Assume Gargul data was provided
        success = self:importGargulData(data);
    end

    -- Whatever the data was, we couldn't import it
    if (not success) then
        return false;
    end

    -- The rest of the import only runs once we know which name fixes to apply,
    -- which can be after the user answered the confirmation dialog
    local finalize = function (RewiredNames)
        if (reportStatus) then
            for softResName, playerName in pairs(RewiredNames) do
                GL:notice((L["Auto name fix: the SR of '%s' is now linked to '%s'"]):format(
                    GL:capitalize(softResName),
                    GL:formatPlayerName(playerName, { colorize = true, })
                ));
            end
        end

        DB:set("SoftRes.MetaData.playerMap", RewiredNames);

        -- Convert any Softres.it bad luck protection into Boosted Roll points
        if (Settings:get("SoftRes.BadLuckProtection.importBonusRolls", true)) then
            GL.BoostedRolls:importFromSoftres(self.PendingBonusRolls, RewiredNames, {
                softresID = DB:get("SoftRes.MetaData.id"),
                consumedOnUse = DB:get("SoftRes.MetaData.bonusRollsConsumedOnUse", false),
                reservedOnly = DB:get("SoftRes.MetaData.bonusRollsReservedOnly", true),
                force = openOverview,
            });
        end

        -- Reset the materialized data
        self.MaterializedData = {
            ClassByPlayerName = {},
            DetailsByPlayerName = {},
            HardReserveDetailsByID = {},
            PlayerNamesByItemID = {},
            ReservedItemIDs = {},
            SoftReservedItemIDs = {},
        };

        -- Materialize the data for ease of use
        if (not self:materializeData()) then
            return false;
        end

        -- Only the player who pasted the export is the importer. Receiving the same raid again keeps that
        DB:set("SoftRes.MetaData.importedBySelf", openOverview or (wasImporter and previousID == DB:get("SoftRes.MetaData.id")));

        GL.Events:fire("GL.SOFTRES_IMPORTED");

        if (reportStatus) then
            -- Display missing soft-reserves
            local PlayersWhoDidntReserve = self:playersWithoutSoftReserves();
            if (not GL:empty(PlayersWhoDidntReserve)) then
                local MissingReservers = {};
                for _, name in pairs(PlayersWhoDidntReserve) do
                    tinsert(MissingReservers, GL:formatPlayerName(name, { colorize = true, }));
                end

                GL:warning(L["The following players did not reserve anything:"]);
                GL:message(table.concat(MissingReservers, " "));
            end

            -- Display players who didn't use all their reserves
            local Incomplete = self:playersWithIncompleteSoftReserves();
            if (not GL:empty(Incomplete)) then
                local IncompleteReservers = {};
                for _, Player in ipairs(Incomplete) do
                    tinsert(IncompleteReservers, ("%s (%s/%s)"):format(
                        GL:formatPlayerName(Player.name, { colorize = true, }),
                        Player.reserved,
                        Player.limit
                    ));
                end

                GL:warning(L["The following players did not use all their reserves:"]);
                GL:message(table.concat(IncompleteReservers, " "));
            end
        end

        GL.Interface.SoftRes.Importer:close();

        if (broadcast
            and self:userIsAllowedToBroadcast()
        ) then
            -- Automatically broadcast this data if it's not marked as "hidden" and the user has the required permissions
            if (not GL.DB:get("SoftRes.MetaData.hidden", true)) then
                self:broadcast();
            end
        end

        -- Yes, we need to repeat this if-statement since userIsAllowedToBroadcast includes its own isInGroup check
        if (not GL.User.isInGroup
            or (broadcast
                and self:userIsAllowedToBroadcast()
            )
        ) then
            -- Let everyone know how to double-check their soft-reserves
            if (GL.Settings:get("SoftRes.enableWhisperCommand", true)
                and (not GL.User.isInGroup
                    or not self.announcedImportSoftResAt -- Hasn't been announced yet
                    or self.announcedImportSoftResAt <= GetServerTime() - 300 -- Was announced 5 minutes ago or more
                )
            ) then
                GL:sendChatMessage(
                    L.CHAT["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"],
                    "GROUP"
                );
            end
        end

        if (openOverview) then
            self:draw();
        end

        return true;
    end

    if (not Settings:get("SoftRes.fixPlayerNames", true)) then
        return finalize({});
    end

    local Proposals, Ambiguous = self:proposeNameFixes();

    -- Don't put a dialog in front of everyone receiving our broadcast
    if (not reportStatus) then
        return finalize(self:applyNameFixes(Proposals));
    end

    for _, description in pairs(Ambiguous) do
        GL:warning(description);
    end

    if (GL:empty(Proposals)) then
        return finalize({});
    end

    self:confirmNameFixes(Proposals, function (Confirmed)
        finalize(self:applyNameFixes(Confirmed));
    end);

    return true;
end

--- Ask the user whether the proposed name fixes are correct before applying them
---
---@param Proposals table Soft-reserve name -> group member name
---@param callback function Called exactly once with the proposals to apply
---@return nil
function SoftRes:confirmNameFixes(Proposals, callback)
    -- The soft-reserve side isn't in our group, so its class can only come from
    -- the imported data. MaterializedData isn't built yet at this point
    local ClassBySoftResName = {};
    for _, Reservation in pairs(DB.SoftRes.SoftReserves or {}) do
        ClassBySoftResName[Reservation.name] = Reservation.class;
    end

    GL.Interface.SoftRes.NameFix:open({
        Proposals = Proposals,
        ClassBySoftResName = ClassBySoftResName,
        callback = callback,
    });
end

--- Import data from LootReserve. This happens automatically via an event listener
---
---@param Reserves table
---@return nil
function SoftRes:importLootReserveData(Reserves)
    if (GL:empty(Reserves)) then
        return;
    end

    local SoftReserveData = {};
    for player, Reserved in pairs(Reserves or {}) do
        if (not GL:empty(Reserved)) then
            SoftReserveData[player] = {
                Items = Reserved,
                name = GL:formatPlayerName(player, { includeRealm = "never", decorator = strlower, }),
            };
        end
    end

    if (GL:empty(SoftReserveData)) then
        return;
    end

    -- Reset the materialized data
    self.MaterializedData = {
        ClassByPlayerName = {},
        DetailsByPlayerName = {},
        HardReserveDetailsByID = {},
        PlayerNamesByItemID = {},
        ReservedItemIDs = {},
        SoftReservedItemIDs = {},
    };

    DB:set("SoftRes", {
        SoftReserves = {},
        HardReserves = {}, -- The weakaura format (CSV) doesn't include hard-reserves
        MetaData = {
            source = Constants.SoftReserveSources.lootReserve,
            importedAt = GetServerTime(),
            importString = "",
        },
    });

    -- We don't care for the playerName key in our database
    for _, Entry in pairs(SoftReserveData) do
        DB:add("SoftRes.SoftReserves", Entry);
    end

    -- Materialize the data for ease of use
    self:materializeData();

    GL.Events:fire("GL.SOFTRES_IMPORTED");
end

--- Decode a Gargul export (base64 > zlib > json) without importing it
---
---@param data string
---@return table|nil, string|nil The decoded data, or nil and the reason it failed
function SoftRes:decodeGargulData(data)
    local base64DecodeSucceeded;
    base64DecodeSucceeded, data = pcall(function () return GL.Base64.decode(data); end);

    -- Something went wrong while base64 decoding the payload
    if (not base64DecodeSucceeded) then
        return nil, L["Unable to base64 decode data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"];
    end

    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    local zlibDecodeSucceeded;
    zlibDecodeSucceeded, data = pcall(function () return LibDeflate:DecompressZlib(data); end);

    -- Something went wrong while zlib decoding the payload
    if (not zlibDecodeSucceeded or not data) then
        return nil, L["Unable to zlib decompress the data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"];
    end

    -- Something went wrong while json decoding the payload
    local jsonDecodeSucceeded;
    jsonDecodeSucceeded, data = pcall(function () return GL.JSON:decode(data); end);
    if (not jsonDecodeSucceeded) then
        return nil, L["Unable to JSON decode data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"];
    end

    -- Make sure all the required properties are available and of the correct type
    if (not data or type(data) ~= "table"
        or not data.softreserves or type(data.softreserves) ~= "table"
        or not GL:tableGet(data, "metadata.id", false)
    ) then
        return nil, L["Invalid data provided. Make sure to click the 'Gargul Export' button on softres.it and paste the full contents here"];
    end

    return data;
end

--- Import a Gargul data string
---
---@param data string
---@return boolean
function SoftRes:importGargulData(data)
    local importString = data;
    local errorMessage;
    data, errorMessage = self:decodeGargulData(data);

    if (not data) then
        GL.Interface.SoftRes.Importer:setStatus(errorMessage);

        return false;
    end

    -- Store softres meta data (id, url etc)
    local Metadata = data.metadata;
    local createdAt = tonumber(Metadata.created_at or Metadata.createdAt) or 0;
    local updatedAt = tonumber(Metadata.updated_at or Metadata.updatedAt) or 0;
    local lockedAt = tonumber(Metadata.lockedAt or Metadata.locked_at) or 0;
    local discordUrl = tostring(Metadata.discordUrl or "");
    local hidden = GL:toboolean(Metadata.hidden or false);
    local id = tostring(Metadata.id) or "";
    local url = Metadata.url;
    local raidStartsAt = tonumber(Metadata.raidStartsAt) or 0;
    local bonusRollsConsumedOnUse = GL:toboolean(Metadata.bonusrolls_consumed_on_use or false);
    local bonusRollsReservedOnly = Metadata.bonusrolls_reserved_only ~= false;
    local note = type(Metadata.note) == "string" and Metadata.note or "";

    local Instances = {};
    if (type(Metadata.instances) == "table") then
        for _, instance in pairs(Metadata.instances) do
            if (type(instance) == "string" and instance ~= "") then
                tinsert(Instances, instance);
            end
        end
    end

    DB.SoftRes.MetaData = {
        bonusRollsConsumedOnUse = bonusRollsConsumedOnUse,
        bonusRollsReservedOnly = bonusRollsReservedOnly,
        createdAt = createdAt,
        discordUrl = discordUrl,
        hidden = hidden,
        id = id,
        importedAt = GetServerTime(),
        importString = importString,
        instances = Instances,
        lockedAt = lockedAt,
        note = note,
        raidStartsAt = raidStartsAt,
        updatedAt = updatedAt,
        url = url or ( "https://softres.it/raid/" .. id ),
    };

    -- Consumed by SoftRes:import (after fixPlayerNames), converted into Boosted Roll points
    self.PendingBonusRolls = data.bonusrolls;

    local differentPlusOnes = false;
    local PlusOnes = {};
    local SoftReserveEntries = {};
    for _, Entry in pairs(data.softreserves) do
        local Items = Entry.items or false;
        local name = Entry.name or false;
        local class = Entry.class or false;
        local note = Entry.note or "";
        local plusOnes = tonumber(Entry.plusOnes) or 0;
        local reserveLimit = tonumber(Entry.maxReserves) or 0;

        -- WoW itself uses Death Knight, so let's rewrite for compatibility
        if (strlower(class) == "deathknight") then
            class = "death knight";
        end

        -- Someone provided an invalid class...
        if (not Constants.Classes[class]) then
            class = "priest";
        end

        -- Make sure we have a name, class and some items
        if (not GL:inTable({Items, name, class}, false)
            and type(Items) == "table"
        ) then
            local hasItems = false;

            -- Tamper protection, plusOnes can't be lower than zero
            if (not GL:higherThanZero(plusOnes)) then
                plusOnes = 0;
            end

            local PlayerEntry = {
                class = class,
                name = name,
                note = note,
                plusOnes = plusOnes,
                Items = {},
            };

            if (GL:higherThanZero(reserveLimit)) then
                PlayerEntry.reserveLimit = reserveLimit;
            end

            -- Softres.it tells us in which order the player reserved their items
            local SortedItems = {};
            for position, Item in pairs(Items) do
                if (type(Item) == "table") then
                    tinsert(SortedItems, { Item = Item, position = position, order = tonumber(Item.order) or position, });
                end
            end

            table.sort(SortedItems, function (a, b)
                if (a.order ~= b.order) then
                    return a.order < b.order;
                end

                return a.position < b.position;
            end);

            local ItemNotes = {};
            for _, Sorted in ipairs(SortedItems) do
                local itemID = tonumber(Sorted.Item.id) or 0;

                if (GL:higherThanZero(itemID)) then
                    hasItems = true;

                    tinsert(PlayerEntry.Items, itemID);

                    local itemNote = Sorted.Item.note;
                    if (type(itemNote) == "string" and itemNote ~= "") then
                        ItemNotes[tostring(itemID)] = itemNote;
                    end
                end
            end

            if (next(ItemNotes)) then
                PlayerEntry.ItemNotes = ItemNotes;
            end

            local currentPlusOneValue = GL.PlusOnes:getPlusOnes(name);

            -- We don't simply overwrite the PlusOnes if plusone data is already present
            -- If the player doesn't have any plusones yet then we set it to whatever is provided by softres
            if (GL:higherThanZero(currentPlusOneValue)
                and currentPlusOneValue ~= plusOnes
            ) then
                differentPlusOnes = true;
            else
                GL.PlusOnes:setPlusOnes(name, plusOnes);
            end

            PlusOnes[name] = plusOnes;

            if (hasItems) then
                tinsert(SoftReserveEntries, PlayerEntry);
            end
        end
    end

    DB.SoftRes.SoftReserves = SoftReserveEntries;

    local HardReserveEntries = {};
    for _, Entry in pairs(data.hardreserves or {}) do
        local HardReserveEntry = {
            id = tonumber(Entry.id) or 0,
            ["for"] = type(Entry["for"]) == "string" and Entry["for"] or "",
            note = type(Entry.note) == "string" and Entry.note or "",
        };

        if (GL:higherThanZero(HardReserveEntry.id)) then
            tinsert(HardReserveEntries, HardReserveEntry);
        end
    end

    DB.SoftRes.HardReserves = HardReserveEntries;

    -- At this point in Era we don't really know anyone's plus one because SoftRes doesn't support realm tags (yet)
    if (differentPlusOnes) then
        -- Show a confirmation dialog before overwriting the plusOnes
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["The PlusOne values provided collide with the ones already present. Do you want to replace your old PlusOne values?"],
            OnYes = function ()
                GL.PlusOnes:clearPlusOnes();
                GL.PlusOnes:setPlusOnes(PlusOnes);
                GL.Interface.SoftRes.Overview:close();
                self:draw();
            end,
        });
    end

    GL.Interface.SoftRes.Importer:close();

    return true;
end

--- Import a Weakaura data string (legacy)
---
---@param data string
---@param reportStatus boolean
---@return boolean
function SoftRes:importCSVData(data, reportStatus)
    if (reportStatus) then
        GL:warning(L["Softres Weakaura and CSV data are deprecated, use the Gargul export instead!"]);
    end

    local PlusOnes = {};
    local Columns = {};
    local differentPlusOnes = false;
    local first = true;
    local SoftReserveData = {};
    for line in data:gmatch("[^\n]+") do
        local Segments = GL:explode(line, ",");

        if (first) then
            Columns = GL:tableFlip(Segments);
            first = false;
        else -- The first line includes the heading, we don't need that
            local itemID = tonumber(Segments[Columns.ItemId]);
            local playerName = tostring(Segments[Columns.Name]);
            local class = tostring(Segments[Columns.Class]);
            local note = tostring(Segments[Columns.Note]);
            local plusOnes = tonumber(Segments[Columns.Plus]);

            if (GL:higherThanZero(itemID)
                and not GL:empty(playerName)
            ) then
                -- WoW itself uses Death Knight, so let's rewrite for compatibility
                if (strlower(class) == "deathknight") then
                    class = "death knight";
                end

                playerName = GL:playerNameKey(playerName);

                if (not SoftReserveData[playerName]) then
                    SoftReserveData[playerName] = {
                        Items = {},
                        name = playerName,
                        class = class,
                        note = note,
                        plusOnes = plusOnes,
                    };
                end

                local currentPlusOneValue = GL.PlusOnes:getPlusOnes(playerName);

                -- We don't simply overwrite the PlusOnes if plusone data is already present
                -- If the player doesn't have any plusones yet then we set it to whatever is provided by softres
                if (GL:higherThanZero(currentPlusOneValue)
                    and currentPlusOneValue ~= plusOnes
                ) then
                    differentPlusOnes = true;
                else
                    GL.PlusOnes:setPlusOnes(playerName, plusOnes);
                end

                PlusOnes[playerName] = plusOnes;

                tinsert(SoftReserveData[playerName].Items, itemID);
            end
        end
    end

    -- The user attempted to import invalid data
    if (GL:empty(SoftReserveData)) then
        GL.Interface.SoftRes.Importer:setStatus(L["Invalid data provided. Make sure to click the 'Gargul Export' button on softres.it and paste the full contents here"]);

        return false;
    end

    DB:set("SoftRes", {
        SoftReserves = {},
        HardReserves = {}, -- The weakaura format (CSV) doesn't include hard-reserves
        MetaData = {
            source = Constants.SoftReserveSources.weakaura,
            importedAt = GetServerTime(),
            importString = data,
        },
    });

    -- We don't care for the playerName key in our database
    for _, Entry in pairs(SoftReserveData) do
        DB:add("SoftRes.SoftReserves", Entry);
    end

    if (differentPlusOnes) then
        -- Show a confirmation dialog before overwriting the plusOnes
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["The PlusOne values provided collide with the ones already present. Do you want to replace your old PlusOne values?"],
            OnYes = function ()
                GL.PlusOnes:clearPlusOnes();
                GL.PlusOnes:setPlusOnes(PlusOnes);
                GL.Interface.SoftRes.Overview:close();
                self:draw();
            end,
        });
    end

    return not GL:empty(DB.SoftRes.SoftReserves);
end

--- Class names reach us in several shapes ("Death Knight", "deathknight", "DEATHKNIGHT")
---
---@param class string
---@return string
local function normalizeClass(class)
    return (strlower(tostring(class or "")):gsub("[%s%-]", ""));
end

--- Work out which soft-reserve names are likely typos of someone in our group.
--- Nothing is changed here, feed the result to SoftRes:applyNameFixes.
---
--- A proposal is only made when there is exactly one sensible explanation. Names
--- that merely look a bit alike (Trym vs Hulf) are never linked, and a tie between
--- two equally likely candidates is reported instead of guessed at.
---
---@return table Proposals Soft-reserve name -> group member name
---@return table Ambiguous Human readable description of the ties we refused to resolve
function SoftRes:proposeNameFixes()
    local GroupMemberNames = {};
    local MemberByName = {};
    local MemberByFoldedName = {};
    local ambiguousFold = {};
    for _, playerName in pairs(GL.User:groupMemberNames()) do
        playerName = GL:playerNameKey(playerName);
        local folded = GL:foldName(playerName);

        tinsert(GroupMemberNames, playerName);
        MemberByName[playerName] = playerName;

        -- Two people in the raid whose names only differ in accents, e.g. Sorina
        -- and Sørina. Folding can't tell them apart so it mustn't try
        if (MemberByFoldedName[folded]
            and MemberByFoldedName[folded] ~= playerName
        ) then
            ambiguousFold[folded] = true;
        end

        MemberByFoldedName[folded] = playerName;
    end

    local Proposals = {};
    local MemberReserved = {};
    local Unclaimed = {};

    -- Someone reserving under their exact name is certain, so let those claim
    -- their player before the accent and spacing variants get a go
    local Variants = {};
    local VariantsByFold = {};
    for _, Reservation in pairs(DB.SoftRes.SoftReserves or {}) do
        local member = MemberByName[GL:playerNameKey(Reservation.name)];

        if (member) then
            MemberReserved[member] = true;
        else
            local folded = GL:foldName(Reservation.name);

            tinsert(Variants, Reservation);
            VariantsByFold[folded] = (VariantsByFold[folded] or 0) + 1;
        end
    end

    -- Accents, capitalisation, realm suffixes and stray spaces all fold away.
    -- Only link on that when one reserve folds onto one player, or Sorîna (who
    -- isn't even here) ends up on Sorina's reserves
    for _, Reservation in pairs(Variants) do
        local folded = GL:foldName(Reservation.name);
        local member = not ambiguousFold[folded] and MemberByFoldedName[folded] or nil;

        -- Forever reserves often only hold a first name, groupMemberIdentity links it if one member has that first name
        if (not member and GL.isForever) then
            member = MemberByName[GL:playerNameKey(GL:groupMemberIdentity(Reservation.name))];
        end

        if (member
            and not MemberReserved[member]
            and VariantsByFold[folded] == 1
        ) then
            MemberReserved[member] = true;
            Proposals[Reservation.name] = member;
        else
            tinsert(Unclaimed, {
                name = Reservation.name,
                folded = folded,
                class = normalizeClass(Reservation.class),
                length = GL:utf8Length(folded),
                firstCharacter = GL:utf8Codepoints(folded)[1],
                fuzzyMatchable = GL:nameIsFuzzyMatchable(folded),
            });
        end
    end

    local MembersWithoutReserve = {};
    for _, playerName in pairs(GroupMemberNames) do
        if (not MemberReserved[playerName]) then
            tinsert(MembersWithoutReserve, playerName);
        end
    end

    if (GL:empty(MembersWithoutReserve) or GL:empty(Unclaimed)) then
        return Proposals, {};
    end

    -- Score every remaining combination, keeping only the plausible ones
    local Candidates = {};
    for _, member in pairs(MembersWithoutReserve) do
        local memberFolded = GL:foldName(member);
        local memberClass = normalizeClass(GL.Player:classByName(member, false) or "");
        local memberLength = GL:utf8Length(memberFolded);
        local memberFirstCharacter = GL:utf8Codepoints(memberFolded)[1];
        local memberFuzzyMatchable = GL:nameIsFuzzyMatchable(memberFolded);

        for _, Candidate in pairs(Unclaimed) do
            if (memberFuzzyMatchable
                and Candidate.fuzzyMatchable
                -- Once accents are folded away, typos practically never hit the first letter
                and memberFirstCharacter == Candidate.firstCharacter
                -- Shorter than this and a typo is indistinguishable from a different name
                and math.max(memberLength, Candidate.length) >= 4
            ) then
                -- A quarter of the name may be wrong, so short names get very little slack.
                -- The old flat allowance of 4 made any two short names look like a typo.
                local maximumDistance = math.max(1, math.floor(math.max(memberLength, Candidate.length) / 4));

                -- Only treat a class difference as evidence when we actually know both classes.
                -- classByName falls back to priest, which would otherwise read as a match.
                if (not GL:empty(memberClass)
                    and not GL:empty(Candidate.class)
                    and memberClass ~= Candidate.class
                ) then
                    maximumDistance = 1;
                end

                local distance = GL:nameDistance(memberFolded, Candidate.folded);

                if (distance <= maximumDistance) then
                    tinsert(Candidates, {
                        member = member,
                        name = Candidate.name,
                        distance = distance,
                    });
                end
            end
        end
    end

    -- Sort on the data itself, never on table order, so an import always
    -- produces the exact same result no matter how the reservations are stored
    table.sort(Candidates, function (a, b)
        if (a.distance ~= b.distance) then
            return a.distance < b.distance;
        end

        if (a.name ~= b.name) then
            return a.name < b.name;
        end

        return a.member < b.member;
    end);

    local Ambiguous = {};
    local memberTaken = {};
    local nameTaken = {};

    for _, Candidate in ipairs(Candidates) do
        if (not memberTaken[Candidate.member]
            and not nameTaken[Candidate.name]
        ) then
            local Rival;

            -- Another candidate that explains this pairing equally well
            for _, Other in ipairs(Candidates) do
                if (Other ~= Candidate
                    and Other.distance == Candidate.distance
                    and not memberTaken[Other.member]
                    and not nameTaken[Other.name]
                    and (Other.member == Candidate.member or Other.name == Candidate.name)
                ) then
                    Rival = Other;
                    break;
                end
            end

            memberTaken[Candidate.member] = true;
            nameTaken[Candidate.name] = true;

            if (not Rival) then
                Proposals[Candidate.name] = Candidate.member;
            else
                -- Nobody involved in a tie gets matched to anything
                memberTaken[Rival.member] = true;
                nameTaken[Rival.name] = true;

                -- The tie is either two reserves for one raider, or two raiders for one reserve
                local subject, first, second = Candidate.member, Candidate.name, Rival.name;
                if (Rival.name == Candidate.name) then
                    subject, first, second = Candidate.name, Candidate.member, Rival.member;
                end

                tinsert(Ambiguous, (L["'%s' could be either '%s' or '%s'"]):format(
                    GL:capitalize(subject),
                    GL:capitalize(first),
                    GL:capitalize(second)
                ));
            end
        end
    end

    return Proposals, Ambiguous;
end

--- Point the given soft-reserves at their corrected player names
---
---@param Proposals table Soft-reserve name -> group member name
---@return table Applied
function SoftRes:applyNameFixes(Proposals)
    local Applied = {};

    if (GL:empty(Proposals)) then
        return Applied;
    end

    for _, Reservation in pairs(DB.SoftRes.SoftReserves or {}) do
        local correctedName = Proposals[Reservation.name];

        if (correctedName) then
            Applied[Reservation.name] = correctedName;
            Reservation.name = correctedName;
        end
    end

    return Applied;
end

--- Attempt to fix players misspelling their character name on softres
---
---@return table
function SoftRes:fixPlayerNames()
    return self:applyNameFixes((self:proposeNameFixes()));
end

--- Broadcast our soft reserves table to the raid or group
---
---@return boolean
function SoftRes:broadcast()
    if (self.broadcastInProgress) then
        GL:error(L["Broadcast still in progress"]);
        return false;
    end

    if (not self:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return false;
    end

    -- Check if there's anything to share
    if (not self:available()
        or GL:empty(DB:get("SoftRes.MetaData.importString"))
    ) then
        GL:warning(L["There is nothing to broadcast"]);
        return false;
    end

    self.broadcastInProgress = true;

    GL.CommMessage.new({
        action = CommActions.broadcastSoftRes,
        content = DB:get("SoftRes.MetaData.importString"),
        channel = "GROUP",
    }):send();

    GL:after(10, nil, function ()
        GL:success(L["Broadcast finished!"]);
        self.broadcastInProgress = false;
    end);

    return true;
end

--- Process an incoming soft reserve broadcast
---
---@param CommMessage CommMessage
function SoftRes:receiveSoftRes(CommMessage)
    -- No need to update our tables if we broadcasted them ourselves
    if (CommMessage.Sender.isSelf) then
        GL:debug("Sync:receiveSoftRes received by self, skip");
        return true;
    end

    local importString = CommMessage.content;
    if (not GL:empty(importString)) then
        GL:warning((L["Attempting to process incoming Softres data from %s"]):format(CommMessage.Sender.name));
        return self:import(importString);
    end

    GL:warning((L["Couldn't process Softres data received from %s"]):format(CommMessage.Sender.name));
    return false;
end

local POST_LINK_COOLDOWN = 30;

--- Seconds until the softres.it link can be shared again, 0 when it can
---
---@return number
function SoftRes:postLinkCooldown()
    if (not self.linkPostedAt) then
        return 0;
    end

    return math.max(0, math.ceil(self.linkPostedAt + POST_LINK_COOLDOWN - GetTime()));
end

--- Attempt to post the softres.it link in either party or raid chat
---
---@return boolean
function SoftRes:postLink()
    if (not self:userIsAllowedToPostLink()
        or self:postLinkCooldown() > 0
    ) then
        return false;
    end

    local softResLink = DB:get("SoftRes.MetaData.url", false);

    if (not softResLink) then
        GL:warning(L["No softres.it URL available, make sure you exported using the 'Gargul Export' button on softres.it!"]);
        return false;
    end

    self.linkPostedAt = GetTime();

    -- Post the link in the chat for all group members to see
    GL:sendChatMessage(
        softResLink,
        "GROUP"
    );

    -- Solo there's no one to send it to, show the alert ourselves (handy for testing)
    if (not GL.User.isInGroup) then
        self:queueURLAlert(softResLink, GL.User.fqn);

        return true;
    end

    -- Group members with Gargul also get an alert that lets them copy it
    GL.CommMessage.new({
        action = CommActions.shareSoftResURL,
        content = softResLink,
        channel = "GROUP",
    }):send();

    return true;
end

--- Only accept softres.it links, anyone in the group can send this
---
---@param url any
---@return boolean
local function isSoftResURL(url)
    if (type(url) ~= "string" or strlen(url) > 200) then
        return false;
    end

    local address = strlower(strtrim(url));
    address = address:gsub("^https?://", ""):gsub("^www%.", "");

    return GL:strStartsWith(address, "softres.it/");
end

--- A group member shared the softres.it link, show an alert to copy it once we're out of combat
---
---@param CommMessage CommMessage
---@return nil
function SoftRes:receiveURL(CommMessage)
    if (CommMessage.Sender.isSelf
        or not isSoftResURL(CommMessage.content)
    ) then
        return;
    end

    self:queueURLAlert(strtrim(CommMessage.content), CommMessage.senderFqn);
end

---@return nil
function SoftRes:showImportedAlert()
    GL.Interface.Alerts:fire("GargulAlert", {
        icon = "Interface\\AddOns\\Gargul\\Assets\\Icons\\softres",
        title = L["Import successful!"],
        message = L["Soft-reserves imported successfully"],
    });
end

--- Show the softres.it link alert, or as soon as we leave combat
---
---@param url string
---@param sender string
---@return nil
function SoftRes:queueURLAlert(url, sender)
    self.SharedURL = {
        url = url,
        sender = sender,
    };

    -- Several shares during one fight only show the latest link
    if (self.sharedURLAlertQueued) then
        return;
    end

    self.sharedURLAlertQueued = true;
    GL:afterCombatDo(function ()
        self.sharedURLAlertQueued = false;
        GL.Interface.SoftRes.LinkAlert:show(self.SharedURL.url, self.SharedURL.sender);
    end);
end

--- How many reserves a player placed in total
---
---@param Details table An entry of MaterializedData.DetailsByPlayerName
---@return number
function SoftRes:reserveCount(Details)
    local count = 0;

    for _, amount in pairs(Details.Items or {}) do
        count = count + amount;
    end

    return count;
end

--- Everyone on the soft-reserve sheet
---
---@return string[]
function SoftRes:playerNames()
    local Names = {};

    for key in pairs(self.MaterializedData.DetailsByPlayerName or {}) do
        tinsert(Names, GL:capitalize(key));
    end

    table.sort(Names);

    return Names;
end

--- How many reserves a player is allowed (softres.it's maxReserves), 0 when unknown
---
---@param playerName string
---@return number
function SoftRes:reserveLimitFor(playerName)
    local Details = self.MaterializedData.DetailsByPlayerName[GL:playerNameKey(playerName)];

    return Details and tonumber(Details.reserveLimit) or 0;
end

--- Players in our group that placed some, but not all of their reserves
---
---@return table[] { name, reserved, limit, }
function SoftRes:playersWithIncompleteSoftReserves()
    local Incomplete = {};

    local InGroup = {};
    for _, playerName in pairs(GL.User:groupMemberNames()) do
        InGroup[GL:playerNameKey(playerName)] = true;
    end

    for key, Details in pairs(self.MaterializedData.DetailsByPlayerName or {}) do
        local reserved = self:reserveCount(Details);
        local limit = self:reserveLimitFor(key);

        if (reserved > 0
            and reserved < limit
            and (not GL.User.isInGroup or InGroup[key])
        ) then
            tinsert(Incomplete, { name = GL:capitalize(key), reserved = reserved, limit = limit, });
        end
    end

    table.sort(Incomplete, function (a, b)
        return a.name < b.name;
    end);

    return Incomplete;
end

--- Turn softres.it instance identifiers into something readable ("molten_core" > "Molten Core")
---
---@param Instances? table
---@return string
function SoftRes:instanceNames(Instances)
    local Names = {};

    for _, instance in pairs(Instances or {}) do
        if (type(instance) == "string" and instance ~= "") then
            local name = instance:gsub("[_%-]+", " "):gsub("(%a)([%w']*)", function (first, rest)
                return strupper(first) .. rest;
            end);

            tinsert(Names, name);
        end
    end

    return table.concat(Names, ", ");
end

--- Return the names of all players that didn't soft-reserve yet
---
---@return table
function SoftRes:playersWithoutSoftReserves()
    local PlayerNames = {};

    -- Materialized data is available, use it!
    if (not GL:empty(self.MaterializedData.DetailsByPlayerName)) then
        for _, playerName in pairs(GL.User:groupMemberNames()) do
            if (not self.MaterializedData.DetailsByPlayerName[GL:playerNameKey(playerName)]) then
                tinsert(PlayerNames, GL:capitalize(playerName));
            end
        end

        return PlayerNames;
    end

    -- No materialized data yet, use the raw softres data instead
    local GroupMemberReserved = {};
    for _, playerName in pairs(GL.User:groupMemberNames()) do
        GroupMemberReserved[GL:playerNameKey(playerName)] = false;
    end

    for _, Reservation in pairs(DB.SoftRes.SoftReserves or {}) do
        GroupMemberReserved[GL:playerNameKey(Reservation.name)] = true;
    end

    for name, reserved in pairs(GroupMemberReserved) do
        if (not reserved) then
            tinsert(PlayerNames, name);
        end
    end

    return PlayerNames;
end

--- Attempt to post the names of the players who didn't soft-reserve anything
---
---@return boolean
function SoftRes:postMissingSoftReserves()
    if (not self:available()) then
        GL:warning(L["Invalid data provided. Make sure to click the 'Gargul Export' button on softres.it and paste the full contents here"]);
        return false;
    end

    local PlayerNames = self:playersWithoutSoftReserves();

    -- Players who only used some of their reserves are listed with how many they placed
    for _, Player in ipairs(self:playersWithIncompleteSoftReserves()) do
        tinsert(PlayerNames, ("%s (%s/%s)"):format(Player.name, Player.reserved, Player.limit));
    end

    if (#PlayerNames < 1) then
        GL:success(L["Everyone filled out their soft-reserves"]);
        return true;
    end

    -- Post the link in the chat for all group members to see
    GL:sendChatMessage(
        (L.CHAT["Missing soft-reserves from: %s"]):format(table.concat(PlayerNames, " ")),
        "GROUP"
    );

    return true;
end

--- Build and show an export string of everything awarded during this soft-reserve session
---
---@return nil
function SoftRes:exportSession()
    if (not self:available()) then
        GL:warning(L["Invalid data provided. Make sure to click the 'Gargul Export' button on softres.it and paste the full contents here"]);
        return;
    end

    local softresID = DB:get("SoftRes.MetaData.id", "");
    local importedAt = DB:get("SoftRes.MetaData.importedAt", 0);
    local hasSoftResID = not GL:empty(softresID);

    -- softres.it awards know their raid ID, anything imported elsewhere only has the import time to go by
    local AwardRows = {};
    for _, AwardEntry in pairs(DB:get("AwardHistory") or {}) do
        local belongsToSession;
        if (hasSoftResID) then
            belongsToSession = AwardEntry.softresID == softresID;
        else
            belongsToSession = (AwardEntry.timestamp or 0) >= importedAt;
        end

        if (belongsToSession) then
            table.insert(AwardRows, AwardEntry);
        end
    end

    table.sort(AwardRows, function (a, b)
        local timestampA = a.timestamp or 0;
        local timestampB = b.timestamp or 0;

        if (timestampA ~= timestampB) then
            return timestampA < timestampB;
        end

        return (a.itemID or 0) < (b.itemID or 0);
    end);

    -- SerializeJSON turns empty tables into {}, so we tag them and swap in the right literal later
    local placeholderID = GL:uuid():gsub("%-", "");
    local emptyArray = ("@@GARGUL_EMPTY_ARRAY_%s@@"):format(placeholderID);
    local emptyObject = ("@@GARGUL_EMPTY_OBJECT_%s@@"):format(placeholderID);

    local Data = {};
    local CanonicalRows = {};
    for _, AwardEntry in ipairs(AwardRows) do
        local isBonusLoot = AwardEntry.isBonusLoot == true;
        local received = AwardEntry.received == true;
        local Rolls = {};
        local canonicalRolls = "";

        for _, Roll in ipairs(AwardEntry.Rolls or {}) do
            -- Rolls awarded before we started recording the range report 0 for both bounds
            local min = Roll.min or 0;
            local max = Roll.max or 0;

            table.insert(Rolls, {
                amount = Roll.amount,
                player = Roll.player,
                timestamp = Roll.time,
                min = min,
                max = max,
            });

            canonicalRolls = ("%s\t%s\t%s\t%s\t%s\t%s"):format(
                canonicalRolls,
                tostring(Roll.amount),
                tostring(Roll.player),
                tostring(Roll.time),
                tostring(min),
                tostring(max)
            );
        end

        table.insert(Data, {
            itemID = AwardEntry.itemID,
            awardedBy = AwardEntry.awardedBy,
            awardedTo = AwardEntry.awardedTo,
            isBonusLoot = isBonusLoot,
            received = received,
            timestamp = AwardEntry.timestamp,
            rolls = not GL:empty(Rolls) and Rolls or emptyArray,
        });
        table.insert(CanonicalRows, ("%s\t%s\t%s\t%s\t%s\t%s%s"):format(
            tostring(AwardEntry.itemID),
            tostring(AwardEntry.awardedBy),
            tostring(AwardEntry.awardedTo),
            tostring(AwardEntry.timestamp),
            isBonusLoot and "1" or "0",
            received and "1" or "0",
            canonicalRolls
        ));
    end

    -- Checksum our own rows instead of the JSON, we don't control its key order or number formatting
    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    local checksum = ("%08x"):format(LibDeflate:Adler32(table.concat(CanonicalRows, "\n")));
    local PlayerMap = DB:get("SoftRes.MetaData.playerMap", {});

    local serializeSucceeded, json = pcall(function ()
        return C_EncodingUtil.SerializeJSON({
            ID = softresID,
            data = not GL:empty(Data) and Data or emptyArray,
            checksum = checksum,
            playerMap = not GL:empty(PlayerMap) and PlayerMap or emptyObject,
        });
    end);

    if (not serializeSucceeded or GL:empty(json)) then
        GL:error(L["Something went wrong!"]);
        return;
    end

    json = json:gsub(('"%s"'):format(emptyArray), "[]"):gsub(('"%s"'):format(emptyObject), "{}");

    local compressed = C_EncodingUtil.CompressString(json, Enum.CompressionMethod.Zlib);
    if (not compressed) then
        GL:error(L["Unable to zlib compress the data. Contact support via https://discord.gg/D3mDhYPVzf"]);
        return;
    end

    local encoded = C_EncodingUtil.EncodeBase64(compressed, Enum.Base64Variant.Standard);
    if (not encoded) then
        GL:error(L["Something went wrong!"]);
        return;
    end

    GL.Interface.Dialogs.HyperlinkDialog:open({
        description = L["Copy this export as-is and upload it in Softres by clicking the |c00A79EFFImport Result|r button!"],
        hyperlink = encoded,
    });
end

--- Check whether the current user is allowed to broadcast SoftRes data
---
---@return boolean
function SoftRes:userIsAllowedToBroadcast()
    return not GL.User.isInGroup or (GL.User.isMasterLooter or GL.User.hasAssist);
end

--- The player who imported the soft-reserves, and raid members with assist (includes the raid leader)
---
---@return boolean
function SoftRes:userIsAllowedToPostLink()
    if (GL:toboolean(DB:get("SoftRes.MetaData.importedBySelf"))) then
        return true;
    end

    return GL.User.isInRaid and GL.User.hasAssist;
end

GL:registerForInit(SoftRes);
