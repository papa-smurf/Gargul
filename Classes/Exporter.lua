local L = Gargul_L;

local _, GL = ...;

---@type Data
local Constants = GL.Data.Constants;

---@type DB
local DB = GL.DB;

--- Turns the award history into the export formats. The window lives in Interface/Award (Overview and Export)
---@class Exporter
local Exporter = {
    ---@type string
    disenchantedItemIdentifier = "||de||",

    ---@type string|nil The softres.it raid picked in the export, the latest one when it's not on the ticked dates
    softresID = nil,
};

GL.Exporter = Exporter; ---@type Exporter

--- Show the award history with the export next to it
---
---@return nil
function Exporter:draw()
    GL.Interface.Award.Overview:open(true);
end

--- Close the export next to the award history
---
---@return nil
function Exporter:close()
    GL.Interface.Award.Export:close();
end

--- The export settings changed: refresh the export and the history's export count
---
---@return nil
function Exporter:refreshExportString()
    local Export = GL.Interface.Award.Export;

    if (Export.isVisible) then
        Export:refreshControls();
        Export:refresh();
    end

    if (GL.Interface.Award.Overview:isOpen()) then
        GL.Interface.Award.Overview:refreshFooter();
    end
end

--- Build the export for the given dates (all dates if nil) in the format picked in the settings
---
---@param Dates table|nil Set of date strings
---@param callback fun(text: string, count: number)
---@return nil
function Exporter:exportString(Dates, callback)
    local exportFormat = GL.Settings:get("ExportingLoot.format");

    if (exportFormat == Constants.ExportFormats.JSON) then
        local Entries = self:getLootEntries(true, Dates);

        callback(GL.JSON:encode(Entries), #Entries);
        return;
    end

    if (exportFormat == Constants.ExportFormats.Softres) then
        self:exportSoftresRaid(Dates, callback);
        return;
    end

    local LootEntries = self:getLootEntries(false, Dates);

    if (not LootEntries[1]) then
        callback("", 0);
        return;
    end

    -- The custom formats need item names and levels
    GL:onItemLoadDo(GL:tableColumn(LootEntries, "itemLink"), function ()
        local exportString = "";

        if (exportFormat == Constants.ExportFormats.Custom) then
            exportString = self:transformEntriesToCustomFormat(LootEntries);

        elseif (exportFormat == Constants.ExportFormats.RRobin) then
            exportString = self:transformEntriesToCustomFormat(LootEntries, "@ID,@DATE @TIME,@WINNER-@REALM");

        elseif (GL:inTable({ Constants.ExportFormats.TMB, Constants.ExportFormats.TMBWithRealm, }, exportFormat)) then
            exportString = self:transformEntriesToTMBFormat(LootEntries);

        elseif (GL:inTable({ Constants.ExportFormats.DFTUS, Constants.ExportFormats.DFTEU, }, exportFormat)) then
            exportString = self:transformEntriesToDFTFormat(LootEntries);
        end

        callback(exportString, #LootEntries);
    end);
end

--- How many awards the export of these dates holds
---
---@param Dates? table Set of date strings
---@return number
function Exporter:exportCount(Dates)
    if (GL.Settings:get("ExportingLoot.format") ~= Constants.ExportFormats.Softres) then
        return #self:getLootEntries(false, Dates);
    end

    local Raid = self:pickedSoftresRaid(Dates);

    return Raid and Raid.count or 0;
end

--- The softres.it raids with awards on the given dates (all dates if nil), latest first
---
---@param Dates? table Set of date strings
---@return table[] Raids { id, first, last, count, } of the whole raid, also what's on other dates
function Exporter:softresRaids(Dates)
    local ByID = {};

    for _, AwardEntry in pairs(DB:get("AwardHistory") or {}) do
        if (type(AwardEntry) == "table" and GL.SoftRes:isSoftresRaid(AwardEntry.softresID)) then
            local id = tostring(AwardEntry.softresID);
            local timestamp = tonumber(AwardEntry.timestamp) or 0;
            local Raid = ByID[id] or { id = id, first = timestamp, last = timestamp, count = 0, };

            ByID[id] = Raid;
            Raid.count = Raid.count + 1;
            Raid.first = math.min(Raid.first, timestamp);
            Raid.last = math.max(Raid.last, timestamp);
            Raid.isOnDates = Raid.isOnDates or not Dates or Dates[date(L["%Y-%m-%d"], timestamp)] == true;
        end
    end

    local Raids = {};
    for _, Raid in pairs(ByID) do
        if (Raid.isOnDates) then
            table.insert(Raids, Raid);
        end
    end

    table.sort(Raids, function (a, b)
        if (a.last ~= b.last) then
            return a.last > b.last;
        end

        return a.id < b.id;
    end);

    return Raids;
end

--- The raid the softres.it export is about
---
---@param Dates? table Set of date strings
---@return table|nil, table[] Raid, Raids
function Exporter:pickedSoftresRaid(Dates)
    local Raids = self:softresRaids(Dates);

    for _, Raid in ipairs(Raids) do
        if (Raid.id == self.softresID) then
            return Raid, Raids;
        end
    end

    return Raids[1], Raids;
end

--- The same export as the one in /gl sr, also works once the soft-reserves are cleared
---
---@param Dates table|nil Set of date strings
---@param callback fun(text: string, count: number)
---@return nil
function Exporter:exportSoftresRaid(Dates, callback)
    local Raid = self:pickedSoftresRaid(Dates);

    if (not Raid) then
        callback("", 0);
        return;
    end

    local SoftRes = GL.SoftRes;
    local encoded, errorMessage = SoftRes:encodeAwards(Raid.id, SoftRes:awardsForRaid(Raid.id), SoftRes:playerMapFor(Raid.id));

    if (not encoded) then
        GL:error(errorMessage);
        callback("", 0);
        return;
    end

    callback(encoded, Raid.count);
end

--- Fetch export entries for the given dates (all dates if nil)
---
---@param raw? boolean
---@param Dates? table Set of date strings
---@return table
function Exporter:getLootEntries(raw, Dates)
    local Entries = {};
    raw = raw == true;

    for _, AwardEntry in pairs(DB:get("AwardHistory") or {}) do
        (function ()
            if (type(AwardEntry) ~= "table" or not tonumber(AwardEntry.timestamp)) then
                return;
            end

            local concernsDisenchantedItem = AwardEntry.awardedTo == self.disenchantedItemIdentifier;

            local dateString = date(L["%Y-%m-%d"], AwardEntry.timestamp);
            if (
                (not concernsDisenchantedItem or GL.Settings:get("ExportingLoot.includeDisenchantedItems"))
                and (not AwardEntry.OS or GL.Settings:get("ExportingLoot.includeOffspecItems"))
                and (not AwardEntry.isBonusLoot or GL.Settings:get("ExportingLoot.includeBonusRollItems"))
                and (not Dates or Dates[dateString])
                and not GL:empty(AwardEntry.itemLink)
                and not GL:empty(AwardEntry.awardedTo)
            ) then
                if (raw) then
                    tinsert(Entries, AwardEntry);
                    return;
                end

                local awardedTo = AwardEntry.awardedTo;

                if (concernsDisenchantedItem) then
                    awardedTo = GL.Settings:get("ExportingLoot.disenchanterIdentifier");
                end

                -- Just in case an itemID is not available we will extract it from the item link
                local itemID = AwardEntry.itemID or GL:getItemIDFromLink(AwardEntry.itemLink);

                local checksum = AwardEntry.checksum; -- Old entries may not possess a checksum yet
                if (not checksum) then
                    checksum = GL:strPadRight(GL:strLimit(GL:stringHash(AwardEntry.timestamp .. itemID) .. GL:stringHash(awardedTo), 20, ""), "0", 20);
                end

                tinsert(Entries, {
                    timestamp = AwardEntry.timestamp,
                    awardedTo = awardedTo,
                    itemID = itemID,
                    itemLink = AwardEntry.itemLink,
                    OS = AwardEntry.OS and 1 or 0,
                    SR = AwardEntry.SR and 1 or 0,
                    WL = AwardEntry.WL and 1 or 0,
                    PL = AwardEntry.PL and 1 or 0,
                    TMB = AwardEntry.TMB and 1 or 0,
                    LC = AwardEntry.LC and 1 or 0,
                    LCVotes = AwardEntry.LCVotes or 0,
                    winningRollType = AwardEntry.winningRollType or "-",
                    checksum = checksum,
                });
            end
        end)();
    end

    -- Sort the entries by award time
    table.sort(Entries, function (a, b)
        return a.timestamp < b.timestamp;
    end);

    return Entries;
end

--- Transform the table of entries to the user specified (custom) format
---
---@return string
function Exporter:transformEntriesToCustomFormat(Entries, format)
    format = format or GL.Settings:get("ExportingLoot.customFormat");
    local exportString = "";

    -- Make sure that all relevant item data is cached
    GL:onItemLoadDo(GL:tableColumn(Entries, "itemLink"), function (Result)
        local Details = {};
        for _, ItemDetails in pairs(Result or {}) do
            Details[ItemDetails.id] = ItemDetails;
        end
        Result = nil;

        for _, AwardEntry in pairs(Entries) do
            local exportEntry = format;
            local ItemDetails = Details[AwardEntry.itemID];
            local wowheadLink;

            if (GL.isEra) then
                wowheadLink = ("https://classic.wowhead.com/item=%s"):format(AwardEntry.itemID);
            elseif (GL.isRetail) then
                wowheadLink = ("https://www.wowhead.com/item=%s"):format(AwardEntry.itemID);
            else
                wowheadLink = ("https://www.wowhead.com/mop/item=%s"):format(AwardEntry.itemID);
            end

            if (ItemDetails) then
                local Values = {
                    ["@ID"] = AwardEntry.itemID,
                    ["@LINK"] = ItemDetails.link:gsub("\124","\124\124"),
                    ["@ITEM"] = ItemDetails.name,
                    ["@ILVL"] = ItemDetails.level,
                    ["@QUALITY"] = ItemDetails.quality,
                    ["@WINNER"] = GL:formatPlayerName(AwardEntry.awardedTo, { includeRealm = "never", }),
                    ["@REALM"] = GL:getRealmFromName(AwardEntry.awardedTo),
                    ["@NORMALIZED"] = GL:formatPlayerName(AwardEntry.awardedTo),
                    ["@OS"] = GL:toboolean(AwardEntry.OS),
                    ["@SR"] = GL:toboolean(AwardEntry.SR),
                    ["@WL"] = GL:toboolean(AwardEntry.WL),
                    ["@PL"] = GL:toboolean(AwardEntry.PL),
                    ["@TMB"] = GL:toboolean(AwardEntry.TMB),
                    ["@LOOTCOUNCIL"] = GL:toboolean(AwardEntry.LC),
                    ["@LCVOTES"] = AwardEntry.LCVotes or 0,
                    ["@ROLLTYPE"] = AwardEntry.winningRollType,
                    ["@CHECKSUM"] = AwardEntry.checksum,
                    ["@YEAR"] = date("%Y", AwardEntry.timestamp),
                    ["@YY"] = date("%y", AwardEntry.timestamp),
                    ["@MONTH"] = date("%m", AwardEntry.timestamp),
                    ["@DAY"] = date("%d", AwardEntry.timestamp),
                    ["@HOUR"] = date("%H", AwardEntry.timestamp),
                    ["@MINUTE"] = date("%M", AwardEntry.timestamp),
                    ["@DATE"] = date(L["%Y-%m-%d"], AwardEntry.timestamp),
                    ["@TIME"] = date("%H:%M", AwardEntry.timestamp),
                    ["@WOWHEAD"] = wowheadLink,
                    ["\\t"] = "\t",
                };

                for find, replace in pairs(Values) do
                    -- We transform booleans to 0 or 1
                    if (type(replace) == "boolean") then
                        replace = replace and 1 or 0;
                    end

                    exportEntry = exportEntry:gsub(find, replace);
                end

                exportString = exportString .. "\n" .. exportEntry;
            end

        end
    end);

    return strtrim(exportString);
end

--- Transform the table of entries to the TMB CSV format
---
---@return string
function Exporter:transformEntriesToTMBFormat(Entries)
    local ItemIDConversions = {
        [18423] = 18422, -- Head of Onyxia
        [19003] = 19002, -- Head of Nefarian
        [32386] = 32385, -- Magtheridon's Head
        [43959] = 44083, -- Reins of the Grand Black War Mammoth
        [209693] = 211452, -- Perfect Blackfathom Pearl
        [217350] = 217351, -- Thermaplugg's Engineering Notes
        [221346] = 221363, -- Scapula of the Fallen Avatar
    };

    local exportFormat = GL.Settings:get("ExportingLoot.format");
    local exportString = "dateTime,character,itemID,offspec,id";

    for _, AwardEntry in pairs(Entries) do
        exportString = ("%s\n%s,%s,%s,%s,%s"):format(
            exportString,
            date(L["%Y-%m-%d"], AwardEntry.timestamp),
            GL:formatPlayerName(AwardEntry.awardedTo, {
                includeRealm = exportFormat == Constants.ExportFormats.TMB and "never"
                    or exportFormat == Constants.ExportFormats.TMBWithRealm and "always"
                    or "auto",
            }),
            ItemIDConversions[AwardEntry.itemID] and ItemIDConversions[AwardEntry.itemID] or AwardEntry.itemID, -- Convert specific item IDs for TMB compatibility
            AwardEntry.OS,
            AwardEntry.checksum
        );
    end

    return exportString;
end

--- Transform the table of entries to the DFT sheet format
---
---@return string
function Exporter:transformEntriesToDFTFormat(Entries)
    -- Get the desired export format
    local exportFormat = GL.Settings:get("ExportingLoot.format");

    -- We need to load all items first to make sure the item names are available
    local exportString = "";
    for _, AwardEntry in pairs(Entries) do
        local dateString = "";

        -- Check whether the player wants an EU or US date string
        if (exportFormat == Constants.ExportFormats.DFTEU) then
            dateString = date("%d/%m/%Y", AwardEntry.timestamp);
        else
            dateString = date("%m/%d/%Y", AwardEntry.timestamp);
        end

        exportString = ("%s%s;[%s];%s\n"):format(
            exportString,
            dateString,
            AwardEntry.itemID,
            GL:formatPlayerName(AwardEntry.awardedTo)
        );
    end;

    return exportString;
end
