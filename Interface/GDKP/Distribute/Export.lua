local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local Settings = GL.Settings; ---@type Settings
local Constants = GL.Data.Constants; ---@type Constants
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPCutsExport_Window";

---@class GDKPDistributeExport
---@field Window table|nil
---@field sessionID string|nil
local Export = {
    isVisible = false,
    sessionID = nil,
    Window = nil,
};

GL.Interface.GDKP.Distribute.Export = Export; ---@type GDKPDistributeExport

---@param sessionID string
---@return nil
function Export:open(sessionID)
    local Window = self:window();

    self.sessionID = sessionID;
    self.isVisible = true;
    self.Header:text(Settings:get("GDKP.customPotExportHeader"));
    self.Entry:text(Settings:get("GDKP.customPotExportFormat"));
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
    GL:after(.25, "GDKPCutsExportRefresh", function ()
        if (self.isVisible) then
            self:refresh();
        end
    end);
end

---@return table
function Export:customFormatHelp()
    return {
        L["Available values:"],
        "@PLAYER",
        "@REALM",
        "@CUT",
        "@ADJUSTGOLD",
        "@ADJUSTPERCENTAGE",
        "@MUTATORS",
        "@SPENT",
        "@BID",
        "@RECEIVED - " .. L["total gold received from the player"],
        "@GIVEN - " .. L["total gold given to the player"],
        "@TRADED - " .. L["gold traded to the player"],
        "@MAILED - " .. L["gold mailed to the player"],
        "@START - " .. L["date/time at which the first item was awarded"],
        "@END - " .. L["date/time at which the session was locked"],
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
    local Window = UI.Window("GDKPPotExport", GLOBAL_NAME):title(L["Export"]):width(UI:theme().GDKP.cutsExportWidth);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
        GL:cancelTimer("GDKPCutsExportRefresh");
    end);

    local Body = Window.Body;

    self.Title = UI.Text(Body):font("bold"):size("lg");

    local Fields = UI.Stack(Body):gap("xs");
    Overview:fieldLabel(Fields, L["Header"]);
    self.Header = UI.Input(Fields);
    self.Header.EditBox:SetMaxLetters(0);
    self.Header.EditBox:HookScript("OnTextChanged", function (_, userInput)
        if (userInput) then
            Settings:set("GDKP.customPotExportHeader", self.Header:getText());
            self:queueRefresh();
        end
    end);

    Overview:fieldLabel(Fields, L["Format"], self:customFormatHelp());
    self.Entry = UI.Input(Fields);
    self.Entry.EditBox:SetMaxLetters(0);
    self.Entry.EditBox:HookScript("OnTextChanged", function (_, userInput)
        local value = self.Entry:getText();

        if (userInput and not GL:empty(value)) then
            Settings:set("GDKP.customPotExportFormat", value);
            self:queueRefresh();
        end
    end);

    self.Output = UI.TextArea(Body):height(UI:theme().GDKP.cutsExportHeight);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Close"]):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

---@return nil
function Export:refresh()
    if (not self.Window) then
        return;
    end

    local Session = GDKPSession:byID(self.sessionID);

    if (type(Session) ~= "table") then
        return;
    end

    self.Title:text(tostring(Session.title));

    local Cuts = GL:tableGet(Session, "Pot.Cuts", {});
    if (type(Cuts) ~= "table") then
        return;
    end

    local Players = {};
    for player in pairs(Cuts) do
        tinsert(Players, player);
    end
    table.sort(Players);

    self.Output:text(self:customFormat(Session, Players, Cuts));
    self.Output.Scroll:SetVerticalScroll(0);
end

---@param Session table
---@param Players string[] Sorted player GUIDs
---@param Cuts table
---@return string
function Export:customFormat(Session, Players, Cuts)
    local exportString = Settings:get("GDKP.customPotExportHeader") or "";
    local customExportFormat = Settings:get("GDKP.customPotExportFormat") or "";
    local endedAt = Session.lockedAt and date(L["%Y-%m-%d %H:%M"], Session.lockedAt) or "";
    local DistributionDetails = GL:tableGet(Session, "Pot.DistributionDetails", {});
    local Identifiers = {
        [Constants.GDKP.adjustMutatorIdentifier] = true,
        [Constants.GDKP.adjustPercentageMutatorIdentifier] = true,
        [Constants.GDKP.baseMutatorIdentifier] = true,
    };

    -- The raid started when the first item was awarded
    local timestamps = {};
    for _, Auction in pairs(Session.Auctions or {}) do
        tinsert(timestamps, Auction.createdAt);
    end
    table.sort(timestamps);
    local startedAt = timestamps[1] and date(L["%Y-%m-%d %H:%M"], timestamps[1]) or "";

    for _, player in ipairs(Players) do
        local Details = DistributionDetails[player];

        if (Details) then
            local copperGiven, copperReceived, copperTraded, copperMailed = GDKPSession:goldTradedWithPlayer(player, Session.ID);

            local Mutators = {};
            for mutator, value in pairs(Details) do
                if (value and not Identifiers[mutator]) then
                    tinsert(Mutators, mutator);
                end
            end
            table.sort(Mutators);

            local Values = {
                ["@PLAYER"] = GL:formatPlayerName(player, { includeRealm = "never", }),
                ["@REALM"] = GL:getRealmFromName(player),
                ["@CUT"] = Cuts[player],
                ["@ADJUSTGOLD"] = tonumber(Details[Constants.GDKP.adjustMutatorIdentifier] or 0) or 0,
                ["@ADJUSTPERCENTAGE"] = tonumber(Details[Constants.GDKP.adjustPercentageMutatorIdentifier] or 0) or 0,
                ["@SPENT"] = GDKPSession:goldSpentByPlayer(player, Session.ID),
                ["@BID"] = GDKPSession:goldBidByPlayer(player, Session.ID),
                ["@MUTATORS"] = GL:implode(Mutators, "|"),
                ["@RECEIVED"] = copperReceived / 10000,
                ["@GIVEN"] = copperGiven / 10000,
                ["@TRADED"] = copperTraded / 10000,
                ["@MAILED"] = copperMailed / 10000,
                ["@START"] = startedAt,
                ["@END"] = endedAt,
                ["\\t"] = "\t",
            };

            local exportEntry = customExportFormat;
            for find, replace in pairs(Values) do
                local escaped = tostring(replace or ""):gsub("%%", "%%%%");
                exportEntry = exportEntry:gsub(find, escaped);
            end

            exportString = GL:empty(exportString) and exportEntry or exportString .. "\n" .. exportEntry;
        end
    end

    return strtrim(exportString);
end
