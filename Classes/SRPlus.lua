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
local Settings = GL.Settings;

--- Soft reserves with a plus. On sr.plus a raider keeps the same pick week after week and every
--- week without it lifts their whole roll on that item: 1-100 becomes 30-130. The site works the
--- shift out, Gargul only reads it. Plain reserves and hard reserves travel in the same import.
---@class SRPlus
local SRPlus = {
    _initialized = false,
    identifier = "SR+", -- Roll classification and button label, also the key of L["SR+"]
    source = "sr.plus", -- Every import string carries this so nothing else is mistaken for one
    announcedImportAt = false,
    broadcastInProgress = false,
    maxNumberOfReservedItems = 6,
    requestingData = false,

    MaterializedData = {
        ClassByPlayerName = {},
        DetailsByPlayerName = {},
        HardReserveDetailsByID = {},
        PlayerNamesByItemID = {},
        ReservedItemIDs = {},
    },
};
GL.SRPlus = SRPlus;

---@return table
local function emptyMaterializedData()
    return {
        ClassByPlayerName = {},
        DetailsByPlayerName = {},
        HardReserveDetailsByID = {},
        PlayerNamesByItemID = {},
        ReservedItemIDs = {},
    };
end

--- @return boolean
function SRPlus:_init()
    if (self._initialized) then
        return false;
    end

    GL.Events:register("SRPlusWhisperListener", "CHAT_MSG_WHISPER", function (event, message, sender)
        if (self:available()
            and self:userIsAllowedToBroadcast()
            and Settings:get("SRPlus.enableWhisperCommand", true)
        ) then
            self:handleWhisperCommand(event, message, sender);
        end
    end);

    GL.Events:register("AlertsSRPlusImported", "GL.SRPLUS_IMPORTED", function ()
        if (not GL.Interface.Alerts:fire("GargulNotification", {
            message = "|c00BE3333" .. L["Import successful!"] .. "|r",
        })) then
            GL:success(L["SR+ reserves imported successfully"]);
        end
    end);

    -- A raid night is over long before this
    if (self:available()
        and DB:get("SRPlus.MetaData.importedAt") < GetServerTime() - 36000
    ) then
        self:clear();
    end

    GL.Events:register("SRPlusUserJoinedGroupListener", "GL.USER_JOINED_NEW_GROUP", function () self:requestData(); end);
    GL.Events:register("SRPlusGroupRosterListener", "GL.GROUP_ROSTER_UPDATE_THROTTLED", function () self:recordGroup(); end);

    -- After a reload the group takes a moment to settle
    GL:after(5, "SRPlusRequestDataAfterReload", function ()
        if (not GL.User.isInGroup) then
            return;
        end

        self:requestData();
    end);

    self:materializeData();

    self._initialized = true;
    return true;
end

--- Whisper !sr+ to the loot master to hear what you reserved and which range to roll
---
---@param _ string
---@param message string
---@param sender string
---@return nil
function SRPlus:handleWhisperCommand(_, message, sender)
    local validPrefixDetected = false;
    for _, prefix in pairs(GL:explode(L["!sr+|!srplus"], "|") or {}) do
        if (GL:strStartsWith(message, prefix)) then
            validPrefixDetected = true;
            break;
        end
    end

    if (not validPrefixDetected) then
        return;
    end

    local name = GL:disambiguateName(sender);
    local Details = self:getDetailsForPlayer(name);
    local Reserves = Details.Items or {};

    if (GL:empty(Reserves)) then
        GL:sendChatMessage(
            L.CHAT["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"],
            "WHISPER", nil, sender
        );

        return;
    end

    local ItemIDs = {};
    for itemID in pairs(Reserves) do
        tinsert(ItemIDs, itemID);
    end

    GL:onItemLoadDo(ItemIDs, function (Loaded)
        local Entries = {};

        for _, Entry in pairs(Loaded) do
            local idString = tostring(Entry.id);
            local entryString = Entry.link;

            if (Reserves[idString] > 1) then
                entryString = (L.CHAT["%s (%sx)"]):format(entryString, Reserves[idString]);
            end

            local low, high = self:rangeFor(name, Entry.id);
            if (low) then
                entryString = (L.CHAT["%s (roll %d-%d)"]):format(entryString, low, high);
            end

            tinsert(Entries, entryString);
        end

        if (not GL:empty(Entries)) then
            GL:sendChatMessage(
                (L.CHAT["You reserved %s"]):format(table.concat(Entries, " ")),
                "WHISPER", nil, sender
            );
        end
    end);
end

--- Check whether SR+ data is available
---
---@return boolean
function SRPlus:available()
    return GL:higherThanZero(DB:get("SRPlus.MetaData.importedAt", 0));
end

--- Request SR+ data from the person in charge (ML or leader)
---
---@return nil
function SRPlus:requestData()
    if (self.requestingData
        or (_G.UnitInBattleground and UnitInBattleground("player"))
    ) then
        return;
    end

    self.requestingData = true;

    local playerToRequestFrom = (function ()
        if (GL.User.isMasterLooter) then
            return;
        end

        local lootMethod, masterLooterIndex = GL.GetLootMethod();

        if (lootMethod ~= "master"
            and GL.User.isLead
        ) then
            return;
        end

        if (lootMethod == "master") then
            return GetRaidRosterInfo(masterLooterIndex);
        end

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

    if (GL:empty(playerToRequestFrom)) then
        self.requestingData = false;
        return;
    end

    GL.CommMessage.new({
        action = CommActions.requestSRPlusData,
        content = {
            id = DB:get("SRPlus.MetaData.id"),
            updatedAt = DB:get("SRPlus.MetaData.updatedAt"),
        },
        channel = "WHISPER",
        recipient = playerToRequestFrom,
    }):send();

    self.requestingData = false;
end

--- Reply to a player's SR+ data request
---
---@param CommMessage CommMessage
---@return nil
function SRPlus:replyToDataRequest(CommMessage)
    if (not self:available()
        or not GL.User.isInGroup
    ) then
        return;
    end

    local playerID = CommMessage.content.id or "";
    local playerUpdatedAt = tonumber(CommMessage.content.updatedAt) or 0;

    -- Their copy is at least as fresh as ours
    if (not GL:empty(playerID)
        and playerID == DB:get("SRPlus.MetaData.id", "")
        and playerUpdatedAt >= DB:get("SRPlus.MetaData.updatedAt", 0)
    ) then
        return;
    end

    GL.CommMessage.new({
        action = CommActions.broadcastSRPlus,
        content = DB:get("SRPlus.MetaData.importString"),
        channel = "WHISPER",
        recipient = CommMessage.senderFqn,
    }):send();
end

--- The roll start payload tells raiders which SR+ raid the loot master is running
---
---@return table|nil
function SRPlus:payloadForStart()
    if (not self:available()) then
        return;
    end

    return {
        id = DB:get("SRPlus.MetaData.id"),
        u = DB:get("SRPlus.MetaData.updatedAt", 0),
    };
end

--- Fetch the loot master's SR+ data when ours is missing or older than theirs
---
---@param Payload table|nil The sp payload of a roll start
---@return nil
function SRPlus:syncFromStart(Payload)
    if (type(Payload) ~= "table"
        or GL:empty(Payload.id)
        or GL.User.isMasterLooter
    ) then
        return;
    end

    if (Payload.id == DB:get("SRPlus.MetaData.id", "")
        and (tonumber(Payload.u) or 0) <= DB:get("SRPlus.MetaData.updatedAt", 0)
    ) then
        return;
    end

    self:requestData();
end

--- Check if an item is reserved by the current player
---
---@param itemIdentifier number|string
---@return boolean
function SRPlus:itemIsReservedByMe(itemIdentifier)
    local itemID = tonumber(itemIdentifier);

    if (not itemID
        and type(itemIdentifier) == "string"
    ) then
        itemID = GL:getItemIDFromLink(itemIdentifier);
    end

    if (not itemID) then
        return false;
    end

    return self:itemIDIsReservedByPlayer(itemID, GL.User.fqn);
end

---@param itemID number
---@return boolean
function SRPlus:itemIDIsReservedByMe(itemID)
    return self:itemIDIsReservedByPlayer(itemID, GL.User.fqn);
end

---@param itemLink string
---@return boolean
function SRPlus:itemLinkIsReservedByMe(itemLink)
    return self:itemIDIsReservedByMe(GL:getItemIDFromLink(itemLink));
end

--- Materialize the SR+ data to make it more accessible during runtime
---
---@return boolean
function SRPlus:materializeData()
    local ReservedItemIDs = {};
    local DetailsByPlayerName = {};
    local PlayerNamesByItemID = {};
    local HardReserveDetailsByID = {};
    local ClassByPlayerName = {};

    for _, Entry in pairs(DB:get("SRPlus.Reserves", {})) do
        local class = strlower(Entry.class or "");
        local name = GL:playerNameKey(Entry.name or "");

        if (type(name) == "string"
            and not GL:empty(name)
        ) then
            if (not DetailsByPlayerName[name]) then
                DetailsByPlayerName[name] = {
                    class = class,
                    Items = {},
                    Shifts = {},
                    Plus = {},
                };
            end

            if (not GL:empty(class)
                and Constants.Classes[class]
            ) then
                ClassByPlayerName[name] = class;
            end

            for _, Item in pairs(Entry.Items or {}) do
                local itemID = tonumber(Item.id) or 0;
                local shift = tonumber(Item.shift) or 0;

                if (GL:higherThanZero(itemID)) then
                    local _, itemType = GL.GetItemInfoInstant(itemID);
                    if (not itemType) then
                        self:clearCorrupted();
                        return false;
                    end

                    -- Numeric keys in lua tables have some insanely annoying drawbacks
                    local idString = tostring(itemID);

                    if (not PlayerNamesByItemID[idString]) then
                        PlayerNamesByItemID[idString] = {};
                    end

                    tinsert(PlayerNamesByItemID[idString], name);

                    local Details = DetailsByPlayerName[name];
                    Details.Items[idString] = (Details.Items[idString] or 0) + 1;

                    -- One shift per item, the site already summed it
                    if (shift > (Details.Shifts[idString] or 0)) then
                        Details.Shifts[idString] = shift;
                    end

                    -- A plus pick is flagged even before it carries a shift
                    if (Item.plus or shift > 0) then
                        Details.Plus[idString] = true;
                    end
                end
            end
        end
    end

    for _, Entry in pairs(DB:get("SRPlus.HardReserves", {})) do
        local id = tonumber(Entry.id or 0);

        if (GL:higherThanZero(id)) then
            HardReserveDetailsByID[tostring(id)] = {
                id = id,
                note = Entry.note or "",
            };
        end
    end

    for idString in pairs(PlayerNamesByItemID) do
        tinsert(ReservedItemIDs, idString);
    end

    for idString in pairs(HardReserveDetailsByID) do
        if (not PlayerNamesByItemID[idString]) then
            tinsert(ReservedItemIDs, idString);
        end
    end

    self.MaterializedData.ClassByPlayerName = ClassByPlayerName;
    self.MaterializedData.DetailsByPlayerName = DetailsByPlayerName;
    self.MaterializedData.HardReserveDetailsByID = HardReserveDetailsByID;
    self.MaterializedData.PlayerNamesByItemID = PlayerNamesByItemID;
    self.MaterializedData.ReservedItemIDs = ReservedItemIDs;

    return true;
end

--- Draw either the importer or the overview, depending on what we have
---
---@return nil
function SRPlus:draw()
    if (not self:available()) then
        GL.Interface.SRPlus.Importer:draw();
        return;
    end

    if (GL:empty(self.MaterializedData.ReservedItemIDs)) then
        return GL.Interface.SRPlus.Overview:draw();
    end

    -- Every item has to be cached before the overview draws its icons and links
    GL:onItemLoadDo(
        self.MaterializedData.ReservedItemIDs or {},
        function (_, error)
            if (not error) then
                return GL.Interface.SRPlus.Overview:draw();
            end

            self:clearCorrupted();
        end
    );
end

--- The note of a hard reserve, nil when the item isn't hard reserved or has no note
---
---@param itemID number|string
---@return nil|string
function SRPlus:getHardReserveNoteByID(itemID)
    local Details = self.MaterializedData.HardReserveDetailsByID[tostring(itemID)];

    if (not Details or GL:empty(Details.note)) then
        return;
    end

    return Details.note;
end

---@param itemLink string
---@return nil|string
function SRPlus:getHardReserveNoteByItemLink(itemLink)
    return self:getHardReserveNoteByID(GL:getItemIDFromLink(itemLink));
end

--- Get the reserve details of a given player
---
---@param name string
---@return table
function SRPlus:getDetailsForPlayer(name)
    name = GL:playerNameKey(name);

    if (GL:empty(name)) then
        return {};
    end

    return GL:tableGet(self.MaterializedData.DetailsByPlayerName or {}, name, {});
end

--- Get a player's class from the import, or fall back to what Gargul knows
---
---@param name string
---@param defaultClass string|nil
---@return string
function SRPlus:getPlayerClass(name, defaultClass)
    name = GL:playerNameKey(name);
    defaultClass = defaultClass or "priest";

    local ClassByPlayerName = self.MaterializedData.ClassByPlayerName or {};
    if (ClassByPlayerName[name]) then
        return ClassByPlayerName[name];
    end

    return GL.Player:classByName(name, defaultClass);
end

--- Check whether a given item id is reserved (soft or hard)
---
---@param itemID number|string
---@param inRaidOnly? boolean
---@return boolean
function SRPlus:idIsReserved(itemID, inRaidOnly)
    if (type(inRaidOnly) ~= "boolean") then
        inRaidOnly = GL.User.isInGroup and Settings:get("SRPlus.hideInfoOfPeopleNotInGroup");
    end

    if (self:IDIsHardReserved(itemID)) then
        return true;
    end

    -- The item linked to this id can have multiple IDs (head of Onyxia for example)
    for _, linkedID in pairs(GL:getLinkedItemsForID(itemID, true) or {}) do
        local Reserves = self.MaterializedData.PlayerNamesByItemID[tostring(linkedID)];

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

---@param itemLink string
---@param inRaidOnly? boolean
---@return boolean
function SRPlus:linkIsReserved(itemLink, inRaidOnly)
    return self:idIsReserved(GL:getItemIDFromLink(itemLink), inRaidOnly);
end

--- Check whether a given item id is hard reserved
---
---@param itemID number|string
---@return boolean
function SRPlus:IDIsHardReserved(itemID)
    for _, linkedID in pairs(GL:getLinkedItemsForID(itemID, true) or {}) do
        if (self.MaterializedData.HardReserveDetailsByID[tostring(linkedID)] ~= nil) then
            return true;
        end
    end

    return false;
end

---@param itemLink string
---@return boolean
function SRPlus:linkIsHardReserved(itemLink)
    return self:IDIsHardReserved(GL:getItemIDFromLink(itemLink));
end

--- Clear all SR+ data
---
---@return nil
function SRPlus:clear()
    DB:set("SRPlus", {});
    self.MaterializedData = emptyMaterializedData();

    GL.Interface.SRPlus.Overview:close();

    GL.Events:fire("GL.SRPLUS_CLEARED");
end

--- Clear our data and let the user know that we ran into corrupted data
---
---@return nil
function SRPlus:clearCorrupted()
    self:clear();
    self:draw();
    GL:error(L["One or more items could not be found. SR+ was cleared. Make sure you import items that exist for this game version!"]);
end

--- Check whether the given player reserved the given item id
---
---@param itemID number|string
---@param playerName string
---@return boolean
function SRPlus:itemIDIsReservedByPlayer(itemID, playerName)
    local PlayerNamesByItemID = self.MaterializedData.PlayerNamesByItemID or {};
    local name = GL:playerNameKey(GL:disambiguateName(playerName));

    for _, linkedID in pairs(GL:getLinkedItemsForID(itemID, true) or {}) do
        if (GL:inTable(PlayerNamesByItemID[tostring(linkedID)] or {}, name)) then
            return true;
        end
    end

    return false;
end

--- The shift a player holds on an item, 0 for a plain reserve or no reserve at all
---
---@param playerName string
---@param itemID number|string
---@return number
function SRPlus:shiftFor(playerName, itemID)
    local Details = self:getDetailsForPlayer(GL:disambiguateName(playerName));
    local shift = 0;

    for _, linkedID in pairs(GL:getLinkedItemsForID(itemID, true) or {}) do
        shift = math.max(shift, tonumber(GL:tableGet(Details, "Shifts." .. tostring(linkedID), 0)) or 0);
    end

    return shift;
end

--- Remember everyone in the group, so the night export can tell the site who was there
---
---@return nil
function SRPlus:recordGroup()
    if (not self:available()
        or not GL.User.isInGroup
    ) then
        return;
    end

    local Seen = DB:get("SRPlus.Seen", {});
    local changed = false;

    for _, Player in pairs(GL.User:groupMembers()) do
        local name = GL:stripRealm(Player.name);
        local key = GL:playerNameKey(name);

        if (not GL:empty(key) and not Seen[key]) then
            Seen[key] = name;
            changed = true;
        end
    end

    if (changed) then
        DB:set("SRPlus.Seen", Seen);
    end
end

--- Whether the player's reserve on this item is a plus pick, shifted or not
---
---@param playerName string
---@param itemID number
---@return boolean
function SRPlus:isPlusPick(playerName, itemID)
    local Details = self:getDetailsForPlayer(GL:disambiguateName(playerName));

    for _, linkedID in pairs(GL:getLinkedItemsForID(itemID, true) or {}) do
        if (GL:tableGet(Details, "Plus." .. tostring(linkedID))) then
            return true;
        end
    end

    return false;
end

--- The roll range a plus holder uses on an item, nil when they roll a plain 1-100
---
---@param playerName string
---@param itemID number|string
---@return number|nil, number|nil
function SRPlus:rangeFor(playerName, itemID)
    local shift = self:shiftFor(playerName, itemID);

    if (shift <= 0) then
        return;
    end

    return shift, 100 + shift;
end

--- Fetch the names of everyone who reserved an item
---
---@param itemID number|string
---@param inRaidOnly? boolean
---@return table
function SRPlus:byItemID(itemID, inRaidOnly)
    itemID = tonumber(itemID);
    if (not GL:higherThanZero(itemID)) then
        return {};
    end

    if (type(inRaidOnly) ~= "boolean") then
        inRaidOnly = GL.User.isInGroup and Settings:get("SRPlus.hideInfoOfPeopleNotInGroup");
    end

    local GroupMemberNames = {};
    if (inRaidOnly) then
        GroupMemberNames = GL.User:groupMemberNames();
    end

    local Reservations = {};
    for _, linkedID in pairs(GL:getLinkedItemsForID(itemID, true)) do
        for _, playerName in pairs(GL:tableGet(self.MaterializedData.PlayerNamesByItemID or {}, tostring(linkedID), {})) do
            if (not inRaidOnly or GL:inTable(GroupMemberNames, playerName)) then
                tinsert(Reservations, playerName);
            end
        end
    end

    return Reservations;
end

---@param itemLink string
---@param inRaidOnly? boolean
---@return table
function SRPlus:byItemLink(itemLink, inRaidOnly)
    return self:byItemID(GL:getItemIDFromLink(itemLink), inRaidOnly);
end

--- Everyone who reserved an item, most reserves first, as "Name", "Name (2x)" or "Name (+30)"
---
---@param itemID number
---@param inRaidOnly? boolean
---@param colorize? boolean
---@return table
function SRPlus:playerReserveAmountsByItemID(itemID, inRaidOnly, colorize)
    local ReservationsByPlayerName = {};
    for _, playerName in pairs(self:byItemID(itemID, inRaidOnly)) do
        ReservationsByPlayerName[playerName] = (ReservationsByPlayerName[playerName] or 0) + 1;
    end

    local Reservations = {};
    for playerName, reservations in pairs(ReservationsByPlayerName) do
        tinsert(Reservations, {
            player = playerName,
            reservations = reservations,
            shift = self:shiftFor(playerName, itemID),
            plus = self:isPlusPick(playerName, itemID),
        });
    end

    table.sort(Reservations, function (a, b)
        if (a.reservations ~= b.reservations) then
            return a.reservations > b.reservations;
        end

        if (a.shift ~= b.shift) then
            return a.shift > b.shift;
        end

        return a.player < b.player;
    end);

    local Entries = {};
    for _, Entry in pairs(Reservations) do
        local entryString = GL:capitalize(Entry.player);

        if (colorize) then
            entryString = ("|c00%s%s|r"):format(
                GL:classHexColor(self:getPlayerClass(Entry.player, 0), Constants.disabledTextColor),
                entryString
            );
        end

        if (Entry.reservations > 1) then
            entryString = (L["%s (%sx)"]):format(entryString, Entry.reservations);
        end

        if (Entry.shift > 0) then
            entryString = (L["%s (+%s)"]):format(entryString, Entry.shift);
        elseif (Entry.plus) then
            entryString = (L["%s (plus)"]):format(entryString);
        end

        tinsert(Entries, entryString);
    end

    return Entries;
end

---@param itemLink string
---@param inRaidOnly? boolean
---@return table
function SRPlus:playerReserveAmountsByItemLink(itemLink, inRaidOnly)
    return self:playerReserveAmountsByItemID(GL:getItemIDFromLink(itemLink), inRaidOnly);
end

--- Lines appended to an item's tooltip
---
---@param itemLink string
---@return table
function SRPlus:tooltipLines(itemLink)
    if (not self:available()
        or not Settings:get("SRPlus.enableTooltips")
    ) then
        return {};
    end

    local Lines = {};
    local itemID = GL:getItemIDFromLink(itemLink);

    if (self:IDIsHardReserved(itemID)) then
        tinsert(Lines, ("\n|cFFCC2743%s|r"):format(L["This item is hard-reserved"]));

        local note = self:getHardReserveNoteByID(itemID);
        if (note) then
            tinsert(Lines, (L["|c00CC2743 Note: %s"]):format(note));
        end

        return Lines;
    end

    local Entries = self:playerReserveAmountsByItemID(itemID, nil, true);
    if (GL:empty(Entries)) then
        return {};
    end

    tinsert(Lines, ("\n|cFFEFB8CD%s|r"):format(L["Reserved by"]));

    for _, entry in pairs(Entries) do
        tinsert(Lines, entry);
    end

    return Lines;
end

--- How many times did the given player reserve the given item?
---
---@param idOrLink number|string
---@param playerName string
---@return number
function SRPlus:playerReservesOnItem(idOrLink, playerName)
    local itemID;
    if (GL:higherThanZero(tonumber(idOrLink))) then
        itemID = math.floor(tonumber(idOrLink));
    else
        itemID = GL:getItemIDFromLink(idOrLink);
    end

    local reserved = 0;
    local Details = self:getDetailsForPlayer(playerName);

    for _, linkedID in pairs(GL:getLinkedItemsForID(itemID, true) or {}) do
        reserved = reserved + (GL:tableGet(Details, "Items." .. tostring(linkedID), 0) or 0);
    end

    return reserved;
end

--- Swap the MS button for an SR+ button when the player holds a plus on this item
---
---@param SupportedRolls table The roll brackets of a roll off, changed in place
---@param itemID number
---@return number shift The shift applied, 0 when the brackets were left alone
function SRPlus:applyToSupportedRolls(SupportedRolls, itemID)
    if (type(SupportedRolls) ~= "table"
        or not self:available()
    ) then
        return 0;
    end

    local low, high = self:rangeFor(GL.User.fqn, itemID);
    if (not low) then
        return 0;
    end

    for index, Bracket in ipairs(SupportedRolls) do
        -- Already swapped, a reopened roller passes the same table again
        if (Bracket[1] == self.identifier) then
            return low;
        end

        -- The first main spec bracket is the one a plus lifts
        if (not GL:toboolean(Bracket[5])) then
            SupportedRolls[index] = { self.identifier, low, high, Bracket[4], false, Bracket[6], };
            return low;
        end
    end

    return 0;
end

--- Classify a roll that didn't match any bracket, SR+ ranges differ per player and item
---
---@param playerName string
---@param itemID number
---@param low number
---@param high number
---@return table|nil RollType { identifier, low, high, priority, isOS, addPlusOne }
function SRPlus:classifyRoll(playerName, itemID, low, high)
    if (not self:available()) then
        return;
    end

    local expectedLow, expectedHigh = self:rangeFor(playerName, itemID);
    if (not expectedLow or low ~= expectedLow or high ~= expectedHigh) then
        return;
    end

    return self:rollBracketFor(playerName, itemID);
end

--- The bracket an SR+ roll of the given player on the given item belongs to
---
---@param playerName string
---@param itemID number
---@return table|nil
function SRPlus:rollBracketFor(playerName, itemID)
    local low, high = self:rangeFor(playerName, itemID);
    if (not low) then
        return;
    end

    -- Takes the main spec priority and plus one behavior so it sorts and awards like an MS roll
    local MainSpec;
    for _, Bracket in pairs(Settings:get("RollTracking.Brackets", {})) do
        if (not GL:toboolean(Bracket[5])) then
            MainSpec = Bracket;
            break;
        end
    end

    return { self.identifier, low, high, MainSpec and MainSpec[4] or 2, false, MainSpec and MainSpec[6] or false, };
end

--- The tag shown next to a reserver's roll in the loot master's list
---
---@param playerName string
---@param itemID number
---@return string|nil
function SRPlus:rollNoteFor(playerName, itemID)
    if (not self:available()
        or not self:itemIDIsReservedByPlayer(itemID, playerName)
    ) then
        return;
    end

    local low, high = self:rangeFor(playerName, itemID);
    if (low) then
        return ("|c00F48CBA" .. L["SR+ %s-%s"] .. "|r"):format(low, high);
    end

    return ("|c00F48CBA%s|r"):format(self:isPlusPick(playerName, itemID) and self.identifier or L["SR"]);
end

--- Import an sr.plus export string
---
---@param data string
---@param openOverview? boolean True when the user pasted it, false when it arrived over comm
---@return boolean
function SRPlus:import(data, openOverview)
    openOverview = GL:toboolean(openOverview);
    local broadcast = openOverview;
    local reportStatus = openOverview;

    if (GL:empty(data)) then
        self:setImportStatus(L["Invalid SR+ data provided"]);
        return false;
    end

    if (not self:importGargulData(data)) then
        return false;
    end

    local finalize = function (RewiredNames)
        if (reportStatus) then
            for reserveName, playerName in pairs(RewiredNames) do
                GL:notice((L["Auto name fix: the SR of '%s' is now linked to '%s'"]):format(
                    GL:capitalize(reserveName),
                    GL:formatPlayerName(playerName, { colorize = true, })
                ));
            end
        end

        DB:set("SRPlus.MetaData.playerMap", RewiredNames);

        self.MaterializedData = emptyMaterializedData();

        if (not self:materializeData()) then
            return false;
        end

        GL.Events:fire("GL.SRPLUS_IMPORTED");

        if (reportStatus) then
            local PlayersWhoDidntReserve = self:playersWithoutReserves();
            if (not GL:empty(PlayersWhoDidntReserve)) then
                local MissingReservers = {};
                for _, name in pairs(PlayersWhoDidntReserve) do
                    tinsert(MissingReservers, GL:formatPlayerName(name, { colorize = true, }));
                end

                GL:warning(L["The following players did not reserve anything:"]);
                GL:message(table.concat(MissingReservers, " "));
            end
        end

        GL.Interface.SRPlus.Importer:close();

        if (broadcast
            and self:userIsAllowedToBroadcast()
        ) then
            self:broadcast();
        end

        -- userIsAllowedToBroadcast includes its own isInGroup check, hence the repeat
        if (not GL.User.isInGroup
            or (broadcast
                and self:userIsAllowedToBroadcast()
            )
        ) then
            if (Settings:get("SRPlus.enableWhisperCommand", true)
                and (not GL.User.isInGroup
                    or not self.announcedImportAt
                    or self.announcedImportAt <= GetServerTime() - 300
                )
            ) then
                GL:sendChatMessage(
                    L.CHAT["I just imported SR+ reserves into Gargul. Whisper !sr+ to double-check your reserves and roll ranges!"],
                    "GROUP"
                );
                self.announcedImportAt = GetServerTime();
            end
        end

        if (openOverview) then
            self:draw();
        end

        return true;
    end

    if (not Settings:get("SRPlus.fixPlayerNames", true)) then
        return finalize({});
    end

    -- Name fixing is the same job as for soft reserves, only the list differs
    local Reserves = DB.SRPlus.Reserves or {};
    local Proposals, Ambiguous = GL.SoftRes:proposeNameFixes(Reserves);

    if (not reportStatus) then
        return finalize(GL.SoftRes:applyNameFixes(Proposals, Reserves));
    end

    for _, description in pairs(Ambiguous) do
        GL:warning(description);
    end

    if (GL:empty(Proposals)) then
        return finalize({});
    end

    GL.SoftRes:confirmNameFixes(Proposals, function (Confirmed)
        finalize(GL.SoftRes:applyNameFixes(Confirmed, Reserves));
    end, Reserves);

    return true;
end

--- Show a message in the importer window, if it's open
---
---@param message string
---@return nil
function SRPlus:setImportStatus(message)
    local StatusMessage = GL.Interface:get("SRPlus.Importer", "Label.StatusMessage");

    if (StatusMessage) then
        StatusMessage:SetText(message);
    end
end

--- Decode an sr.plus export string and store it
---
---@param data string
---@return boolean
function SRPlus:importGargulData(data)
    local importString = data;
    local base64DecodeSucceeded;
    base64DecodeSucceeded, data = pcall(function () return GL.Base64.decode(data); end);

    if (not base64DecodeSucceeded) then
        self:setImportStatus(L["Unable to base64 decode data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"]);
        return false;
    end

    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    local zlibDecodeSucceeded;
    zlibDecodeSucceeded, data = pcall(function () return LibDeflate:DecompressZlib(data); end);

    if (not zlibDecodeSucceeded) then
        self:setImportStatus(L["Unable to zlib decompress the data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"]);
        return false;
    end

    local jsonDecodeSucceeded;
    jsonDecodeSucceeded, data = pcall(function () return GL.JSON:decode(data); end);

    if (not jsonDecodeSucceeded) then
        self:setImportStatus(L["Unable to JSON decode data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"]);
        return false;
    end

    if (type(data) ~= "table"
        or data.source ~= self.source
        or type(data.raid) ~= "table"
        or GL:empty(data.raid.id)
        or type(data.reserves) ~= "table"
    ) then
        self:setImportStatus(L["Invalid data provided. Make sure to click the 'SR+ export' button on your sr.plus raid and paste the full contents here"]);
        return false;
    end

    local id = tostring(data.raid.id);

    local Reserves = {};
    for _, Entry in pairs(data.reserves) do
        local name = Entry.name;
        local class = strlower(tostring(Entry.class or ""));

        -- WoW itself uses Death Knight
        if (class == "deathknight") then
            class = "death knight";
        end

        if (not Constants.Classes[class]) then
            class = "priest";
        end

        if (type(name) == "string"
            and not GL:empty(name)
            and type(Entry.items) == "table"
        ) then
            local Items = {};

            for _, Item in pairs(Entry.items) do
                local itemID = tonumber(type(Item) == "table" and Item.id or Item) or 0;
                local shift = type(Item) == "table" and tonumber(Item.shift) or 0;
                local plus = type(Item) == "table" and Item.plus == true;

                if (GL:higherThanZero(itemID)) then
                    tinsert(Items, {
                        id = itemID,
                        shift = math.max(math.floor(shift or 0), 0),
                        plus = plus or GL:higherThanZero(shift),
                    });
                end
            end

            if (not GL:empty(Items)) then
                tinsert(Reserves, {
                    name = name,
                    class = class,
                    Items = Items,
                });
            end
        end
    end

    local HardReserves = {};
    for _, Entry in pairs(data.hardReserves or {}) do
        local itemID = tonumber(type(Entry) == "table" and Entry.id or Entry) or 0;

        if (GL:higherThanZero(itemID)) then
            tinsert(HardReserves, {
                id = itemID,
                note = type(Entry) == "table" and tostring(Entry.note or "") or "",
            });
        end
    end

    -- A re-import of the same night keeps who was seen so far
    local Seen = {};
    if (DB:get("SRPlus.MetaData.id") == id) then
        Seen = DB:get("SRPlus.Seen", {});
    end

    DB:set("SRPlus", {
        Reserves = Reserves,
        HardReserves = HardReserves,
        Seen = Seen,
        MetaData = {
            id = id,
            url = tostring(data.raid.url or ("https://sr.plus/r/" .. id)),
            name = tostring(data.raid.name or ""),
            startsAt = tonumber(data.raid.startsAt) or 0,
            updatedAt = tonumber(data.raid.updatedAt) or 0,
            importedAt = GetServerTime(),
            importString = importString,
        },
    });

    self:recordGroup();

    return true;
end

--- Broadcast our SR+ data to the group
---
---@return boolean
function SRPlus:broadcast()
    if (self.broadcastInProgress) then
        GL:error(L["Broadcast still in progress"]);
        return false;
    end

    if (not self:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return false;
    end

    if (not self:available()
        or GL:empty(DB:get("SRPlus.MetaData.importString"))
    ) then
        GL:warning(L["There is nothing to broadcast"]);
        return false;
    end

    self.broadcastInProgress = true;

    GL.CommMessage.new({
        action = CommActions.broadcastSRPlus,
        content = DB:get("SRPlus.MetaData.importString"),
        channel = "GROUP",
    }):send();

    GL:after(10, nil, function ()
        GL:success(L["Broadcast finished!"]);
        self.broadcastInProgress = false;
    end);

    return true;
end

--- Process an incoming SR+ broadcast
---
---@param CommMessage CommMessage
---@return boolean
function SRPlus:receiveBroadcast(CommMessage)
    if (CommMessage.Sender.isSelf) then
        return true;
    end

    local importString = CommMessage.content;
    if (not GL:empty(importString)) then
        GL:warning((L["Attempting to process incoming SR+ data from %s"]):format(CommMessage.Sender.name));
        return self:import(importString);
    end

    GL:warning((L["Couldn't process SR+ data received from %s"]):format(CommMessage.Sender.name));
    return false;
end

--- Post the sr.plus raid link in group chat
---
---@return boolean
function SRPlus:postLink()
    local url = DB:get("SRPlus.MetaData.url", false);

    if (GL:empty(url)) then
        GL:warning(L["No sr.plus URL available, import your SR+ reserves first!"]);
        return false;
    end

    GL:sendChatMessage(url, "GROUP");

    return true;
end

--- Names of everyone in the group who didn't reserve anything
---
---@return table
function SRPlus:playersWithoutReserves()
    local PlayerNames = {};

    for _, playerName in pairs(GL.User:groupMemberNames()) do
        if (not self.MaterializedData.DetailsByPlayerName[GL:playerNameKey(playerName)]) then
            tinsert(PlayerNames, GL:capitalize(playerName));
        end
    end

    return PlayerNames;
end

--- Post the names of the players who didn't reserve anything
---
---@return boolean
function SRPlus:postMissingReserves()
    if (not self:available()) then
        GL:warning(L["There is nothing to broadcast"]);
        return false;
    end

    local PlayerNames = self:playersWithoutReserves();

    if (#PlayerNames < 1) then
        GL:success(L["Everyone filled out their soft-reserves"]);
        return true;
    end

    GL:sendChatMessage(
        (L.CHAT["Missing soft-reserves from: %s"]):format(table.concat(PlayerNames, " ")),
        "GROUP"
    );

    return true;
end

--- Show the night export so the loot master can paste it on sr.plus
---
---@return nil
function SRPlus:exportNight()
    if (not self:available()) then
        GL:warning(L["There is nothing to broadcast"]);
        return;
    end

    local encoded = self:buildNightExport();
    if (not encoded) then
        GL:error(L["Something went wrong!"]);
        return;
    end

    GL.Interface.Dialogs.HyperlinkDialog:open({
        description = L["Copy this export as-is and paste it on your sr.plus raid page to close the night"],
        hyperlink = encoded,
    });
end

--- Everything awarded since this import, as a string sr.plus reads to close the night
---
---@return string|nil
function SRPlus:buildNightExport()
    self:recordGroup();

    local id = DB:get("SRPlus.MetaData.id", "");
    local importedAt = DB:get("SRPlus.MetaData.importedAt", 0);

    local Awards = {};
    for _, AwardEntry in pairs(DB:get("AwardHistory") or {}) do
        if (AwardEntry.srplusID == id
            or (GL:empty(AwardEntry.srplusID) and (AwardEntry.timestamp or 0) >= importedAt)
        ) then
            tinsert(Awards, AwardEntry);
        end
    end

    table.sort(Awards, function (a, b)
        if ((a.timestamp or 0) ~= (b.timestamp or 0)) then
            return (a.timestamp or 0) < (b.timestamp or 0);
        end

        return (a.itemID or 0) < (b.itemID or 0);
    end);

    -- SerializeJSON turns an empty table into {}, so an empty award list gets swapped in afterwards
    local emptyArray = ("@@GARGUL_EMPTY_ARRAY_%s@@"):format((GL:uuid():gsub("%-", "")));

    local Present = {};
    for _, name in pairs(DB:get("SRPlus.Seen", {})) do
        tinsert(Present, name);
    end
    table.sort(Present);

    local Rows = {};
    for _, AwardEntry in ipairs(Awards) do
        -- The winner's last roll of the winning type is the one that counted
        local WinningRoll;
        for i = #(AwardEntry.Rolls or {}), 1, -1 do
            local Roll = AwardEntry.Rolls[i];

            if (GL:playerNamesMatch(Roll.player, AwardEntry.awardedTo)
                and (GL:empty(AwardEntry.winningRollType) or GL:iEquals(Roll.classification, AwardEntry.winningRollType))
            ) then
                WinningRoll = Roll;
                break;
            end
        end

        local shift = 0;
        if (WinningRoll and GL:iEquals(WinningRoll.classification, self.identifier)) then
            shift = tonumber(WinningRoll.min) or 0;
        end

        tinsert(Rows, {
            item = AwardEntry.itemID,
            winner = AwardEntry.awardedTo,
            class = AwardEntry.winnerClass,
            type = AwardEntry.winningRollType or "",
            roll = WinningRoll and WinningRoll.amount or nil,
            min = WinningRoll and WinningRoll.min or nil,
            max = WinningRoll and WinningRoll.max or nil,
            shift = shift,
            os = AwardEntry.OS == true,
            reserved = AwardEntry.SR == true,
            at = AwardEntry.timestamp,
        });
    end

    local serializeSucceeded, json = pcall(function ()
        return C_EncodingUtil.SerializeJSON({
            source = "gargul-srplus",
            version = 1,
            raid = { id = id, },
            exportedAt = GetServerTime(),
            awards = not GL:empty(Rows) and Rows or emptyArray,
            present = not GL:empty(Present) and Present or emptyArray,
        });
    end);

    if (not serializeSucceeded or GL:empty(json)) then
        return;
    end

    json = json:gsub(('"%s"'):format(emptyArray), "[]");

    local compressed = C_EncodingUtil.CompressString(json, Enum.CompressionMethod.Zlib);
    local encoded = compressed and C_EncodingUtil.EncodeBase64(compressed, Enum.Base64Variant.Standard);

    if (GL:empty(encoded)) then
        return;
    end

    return encoded;
end

--- Check whether the current user is allowed to broadcast SR+ data
---
---@return boolean
function SRPlus:userIsAllowedToBroadcast()
    return not GL.User.isInGroup or (GL.User.isMasterLooter or GL.User.hasAssist);
end

GL:registerForInit(SRPlus);
