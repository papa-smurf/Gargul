local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local Settings = GL.Settings; ---@type Settings
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local WIDTH = 560;
local GLOBAL_NAME = "GargulUI_GDKPExport_Window";
local CUSTOM_FORMAT = 1;
local JSON_FORMAT = 2;
local SHARE_FORMAT = 3;

---@class GDKPExport
---@field Window table|nil
local Export = {
    isVisible = false,
    session = nil,
    Window = nil,

    ---@type string
    disenchantedItemIdentifier = "||de||",
};

GL.Interface.GDKP.Export = Export; ---@type GDKPExport

---@param session string
---@return nil
function Export:open(session)
    local Window = self:window();

    self.session = session;
    self.isVisible = true;
    self:refreshControls();
    self:refresh();
    Window:Show();
    UI:flush();
end

---@return nil
function Export:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end

--- Refresh the export a moment after the last keystroke
---
---@return nil
function Export:queueRefresh()
    GL:after(.25, "GDKPExportRefresh", function ()
        if (self.isVisible) then
            self:refresh();
        end
    end);
end

---@return table
function Export:customFormatHelp()
    return {
        L["Available values:"],
        "@ID",
        "@LINK",
        "@ITEM",
        "@ILVL",
        "@QUALITY",
        "@GOLD",
        "@WINNER",
        "@REALM",
        "@NORMALIZED - " .. L["Winner including realm if from different realm"],
        "@CLASS",
        "@GUILD",
        "@YEAR",
        "@YY",
        "@MONTH",
        "@DAY",
        "@HOUR",
        "@MINUTE",
        "@DATE",
        "@TIME",
        "@ICON",
        "@WOWHEAD",
        "@CHECKSUM",
        "@TITLE - " .. L["The title of the GDKP session"],
        "@START - " .. L["Date/time at which the first item was awarded"],
        " ",
        L["\\t is replaced by a tab"],
    };
end

--- The window is built once and reused
---
---@return table
function Export:window()
    if (self.Window) then
        return self.Window;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local Window = UI.Window("GDKPExport", GLOBAL_NAME):title(L["Export GDKP Session"]):width(WIDTH);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
        GL:cancelTimer("GDKPExportRefresh");
    end);

    local Body = Window.Body;

    self.Title = UI.Text(Body):font("bold"):size("lg");

    local Fields = UI.Stack(Body):gap("xs");
    Overview:fieldLabel(Fields, L["Format"]);
    self.Format = UI.Select(Fields)
        :options({
            { value = CUSTOM_FORMAT, text = L["Custom (create your own format)"], },
            { value = JSON_FORMAT, text = L["Detailed (JSON)"], },
            { value = SHARE_FORMAT, text = L["Share (can be imported by other players)"], },
        })
        :onChange(function (_, value)
            Settings:set("GDKP.exportFormat", value);
            self:refreshControls();
            self:refresh();
        end);

    -- Only for the custom format
    self.Custom = UI.Stack(Body):gap("xs");

    Overview:fieldLabel(self.Custom, L["Your custom header"]);
    self.Header = UI.Input(self.Custom);
    self.Header.EditBox:SetMaxLetters(0);
    self.Header.EditBox:HookScript("OnTextChanged", function (_, userInput)
        if (userInput) then
            Settings:set("GDKP.customExportHeader", self.Header:getText());
            self:queueRefresh();
        end
    end);

    Overview:fieldLabel(self.Custom, L["Your custom format"], self:customFormatHelp());
    self.Entry = UI.Input(self.Custom);
    self.Entry.EditBox:SetMaxLetters(0);
    self.Entry.EditBox:HookScript("OnTextChanged", function (_, userInput)
        local value = self.Entry:getText();

        if (userInput and not GL:empty(value)) then
            Settings:set("GDKP.customExportFormat", value);
            self:queueRefresh();
        end
    end);

    self.Disenchanted = UI.Checkbox(Body):text(L["Include disenchanted items"]):onChange(function (_, checked)
        Settings:set("GDKP.ExportAuctions.includeDisenchantedItems", checked);
        self:refresh();
    end);

    self.Output = UI.TextArea(Body):height(260);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Close"]):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

--- Put the saved settings in the controls
---
---@return nil
function Export:refreshControls()
    local format = Settings:get("GDKP.exportFormat", CUSTOM_FORMAT);

    self.Format:value(format);
    self.Custom:shown(format == CUSTOM_FORMAT);
    self.Header:text(Settings:get("GDKP.customExportHeader"));
    self.Entry:text(Settings:get("GDKP.customExportFormat"));
    self.Disenchanted:checked(Settings:get("GDKP.ExportAuctions.includeDisenchantedItems") and true or false);
end

---@param text string
---@return nil
function Export:setOutput(text)
    self.Output:text(text or "");
    self.Output.Scroll:SetVerticalScroll(0);
end

---@return nil
function Export:refresh()
    local Session = GDKPSession:byID(self.session);

    if (type(Session) ~= "table") then
        return;
    end

    self.Title:text(tostring(Session.title));

    -- We can't work with this session since there are no auction attached
    if (type(Session.Auctions) ~= "table") then
        return;
    end

    local Auctions = {};
    for _, Auction in pairs(Session.Auctions) do
        if (type(Auction) == "table"
            and type(Auction.Winner) == "table"
            and type(Auction.itemID) == "number"
        ) then
            -- We use cloneTable to tie any table references
            tinsert(Auctions, GL:cloneTable(Auction));
        end
    end

    -- Add items that were disenchanted during this session
    local DisenchantedItems = {};
    if (Settings:get("GDKP.ExportAuctions.includeDisenchantedItems")) then
        local disenchanterIdentifier = Settings:get("ExportingLoot.disenchanterIdentifier");
        for checksum, AwardEntry in pairs(DB:get("AwardHistory") or {}) do
            (function ()
                local itemID = GL:getItemIDFromLink(AwardEntry.itemLink);

                -- This item is not tied to this GDKP session or is not disenchanted
                if (not AwardEntry.GDKPSession
                    or AwardEntry.GDKPSession ~= Session.ID
                    or AwardEntry.awardedTo ~= self.disenchantedItemIdentifier
                    or type(itemID) ~= "number"
                ) then
                    return;
                end

                tinsert(DisenchantedItems, {
                    checksum = checksum,
                    ID = checksum,
                    itemLink = AwardEntry.itemLink,
                    price = 0,
                    itemID = itemID,
                    createdAt = AwardEntry.timestamp,
                    Winner = {
                        name = disenchanterIdentifier,
                        class = "PRIEST",
                        realm = GL.User.realm,
                    },
                });
            end)();
        end
    end

    local exportFormat = Settings:get("GDKP.exportFormat");

    if (exportFormat == CUSTOM_FORMAT) then
        self:exportAuctionsToCustomFormat(Session, GL:tableConcat(Auctions, DisenchantedItems));

    elseif (exportFormat == JSON_FORMAT) then
        local exportString = self:transformAuctionsToJSONFormat(Session, DisenchantedItems);
        self:setOutput(exportString);
    elseif (exportFormat == SHARE_FORMAT) then
        local zlibEncodeSucceeded;
        local LibDeflate = LibStub:GetLibrary("LibDeflate");
        local exportString = GL.JSON:encode(Session);

        zlibEncodeSucceeded, exportString = pcall(function () return LibDeflate:CompressZlib(exportString); end);

        if (not zlibEncodeSucceeded) then
            return GL:error(L["Unable to zlib compress the data. Contact support via https://discord.gg/D3mDhYPVzf"]);
        end

        exportString = GL.Base64.encode(exportString);
        self:setOutput(exportString);
    end
end

---@param Session GDKPSession
---@param DisenchantedItems table
---@return string
function Export:transformAuctionsToJSONFormat(Session, DisenchantedItems)
    local Details = GL:cloneTable(Session);
    if (not GL:empty(DisenchantedItems)) then
        Details.DisenchantedItems = DisenchantedItems;
    end

    return GL.JSON:encode(Details);
end

---@param Auctions GDKPSession
---@param Auctions table
---@return string
function Export:exportAuctionsToCustomFormat(Session, Auctions)
    local exportString = GL.Settings:get("GDKP.customExportHeader");
    local customExportFormat = GL.Settings:get("GDKP.customExportFormat");

    -- Determine the start of the raid, determined by the item that was awarded first
    local timestamps = {};
    for _, Details in pairs(Auctions or {}) do
        tinsert(timestamps, Details.createdAt);
    end
    table.sort(timestamps);
    local startedAt = timestamps[1] and date(L["%Y-%m-%d %H:%M"], timestamps[1]) or "";

    -- Make sure that all relevant item data is cached
    local first = true;
    GL:onItemLoadDo(GL:tableColumn(Auctions, "itemLink"), function (Result)
        local Details = {};
        for _, ItemDetails in pairs(Result or {}) do
            Details[ItemDetails.id] = ItemDetails;
        end
        Result = nil;

        for _, Auction in pairs(Auctions) do
            local exportEntry = customExportFormat;
            local concernsManualAdjustment = GL.GDKP.Auction:concernsManualAdjustment(Auction);
            -- Marker item may not have loaded; fall back to safe defaults below.
            local ItemDetails = Details[Auction.itemID] or {};

            if (concernsManualAdjustment) then
                ItemDetails.name = L["Pot changed"];
                ItemDetails.link = ItemDetails.link or Auction.itemLink or L["Pot changed"];
                ItemDetails.level = ItemDetails.level or 0;
                ItemDetails.quality = ItemDetails.quality or 1;
            end

            local wowheadLink, iconLink;
            local icon = ItemDetails.icon and GL.Data.IconTexturePaths:byID(ItemDetails.icon) or nil;

            if (GL.isEra) then
                wowheadLink = ("https://classic.wowhead.com/item=%s"):format(Auction.itemID);
            elseif (GL.isRetail) then
                wowheadLink = ("https://www.wowhead.com/item=%s"):format(Auction.itemID);
            else
                wowheadLink = ("https://www.wowhead.com/mop/item=%s"):format(Auction.itemID);
            end

            if (icon) then
                local lastForwardSlash = strfind(icon, "/[^/]*$");
                icon = strsub(icon, lastForwardSlash or 1);
                iconLink = "https://wow.zamimg.com/images/wow/icons/large" .. strlower(icon) .. ".jpg";
            else
                icon = "";
            end

            if (not GL:empty(ItemDetails)) then
                local Values = {
                    ["@ID"] = Auction.itemID,
                    ["@LINK"] = ItemDetails.link:gsub("\124","\124\124"),
                    ["@ITEM"] = C_Item.GetItemNameByID and C_Item.GetItemNameByID(ItemDetails.link) or ItemDetails.name,
                    ["@ILVL"] = ItemDetails.level,
                    ["@QUALITY"] = ItemDetails.quality,
                    ["@GOLD"] = Auction.price,
                    ["@CLASS"] = Auction.Winner.class,
                    ["@GUILD"] = Auction.Winner.guild,
                    ["@WINNER"] = Auction.Winner.name,
                    ["@REALM"] = Auction.Winner.realm,
                    ["@NORMALIZED"] = GL:formatPlayerName(Auction.Winner.name, { realm = Auction.Winner.realm, }),
                    ["@YEAR"] = date("%Y", Auction.createdAt),
                    ["@YY"] = date("%y", Auction.createdAt),
                    ["@MONTH"] = date("%m", Auction.createdAt),
                    ["@DAY"] = date("%d", Auction.createdAt),
                    ["@HOUR"] = date("%H", Auction.createdAt),
                    ["@MINUTE"] = date("%M", Auction.createdAt),
                    ["@DATE"] = date(L["%Y-%m-%d"], Auction.createdAt),
                    ["@TIME"] = date("%H:%M", Auction.createdAt),
                    ["@TITLE"] = Session.title,
                    ["@START"] = startedAt,
                    ["@ICON"] = iconLink or "",
                    ["@WOWHEAD"] = wowheadLink,
                    ["@CHECKSUM"] = Auction.checksum,
                    ["\\t"] = "\t",
                };

                for find, replace in pairs(Values) do
                    exportEntry = exportEntry:gsub(find, replace);
                end

                -- This kicks in whenever an empty header is provided
                if (first and GL:empty(exportString)) then
                    exportString = exportEntry;
                else
                    exportString = exportString .. "\n" .. exportEntry;
                end

                first = false;
            end
        end

        self:setOutput(exportString);
    end);
end
