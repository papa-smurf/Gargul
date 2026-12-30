local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.Award = GL.Interface.Award or {};

local UI = GL.UI; ---@type UI
local Settings = GL.Settings; ---@type Settings
local Constants = GL.Data.Constants; ---@type Data

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_AwardHistoryExport_Window";
local REFRESH_TIMER = "AwardHistoryExportRefresh";

--- The export of the dates ticked in the award history, docked to its right
---@class AwardHistoryExport
---@field Window table|nil
local Export = {
    isVisible = false,
    Window = nil,
    Includes = {},
    token = 0,
};

GL.Interface.Award.Export = Export; ---@type AwardHistoryExport

---@return AwardHistoryOverview
local function History()
    return GL.Interface.Award.Overview;
end

---@return table
local function formatOptions()
    local Formats = Constants.ExportFormats;

    return {
        { value = Formats.TMB, text = L["Thatsmybis TMB (default)"], },
        { value = Formats.TMBWithRealm, text = L["Thatsmybis TMB with player realm"], },
        { value = Formats.DFTUS, text = L["DFT-Fight-Club (US date format)"], },
        { value = Formats.DFTEU, text = L["DFT-Fight-Club (EU date format)"], },
        { value = Formats.RRobin, text = L["RRobin"], },
        { value = Formats.Softres, text = L["Softres.it"], },
        { value = Formats.Custom, text = L["Custom (create your own format)"], },
        { value = Formats.JSON, text = L["Detailed (JSON)"], },
    };
end

---@return string[]
local function customFormatHelp()
    return {
        L["Available values:"],
        "@ID",
        "@LINK",
        "@WOWHEAD",
        "@ITEM",
        "@ILVL",
        "@QUALITY",
        "@WINNER",
        "@REALM",
        "@NORMALIZED - " .. L["Winner including realm if from different realm"],
        "@DATE",
        "@TIME",
        "@OS",
        "@SR",
        "@WL",
        "@PL",
        "@TMB",
        "@LOOTCOUNCIL",
        "@LCVOTES",
        "@ROLLTYPE",
        "@CHECKSUM",
        "@YEAR",
        "@YY",
        "@MONTH",
        "@DAY",
        "@HOUR",
        "@MINUTE",
        " ",
        L["\\t is replaced by a tab"],
    };
end

---@return boolean
local function isSoftresFormat()
    return Settings:get("ExportingLoot.format") == Constants.ExportFormats.Softres;
end

--- "2026-12-30  ·  abc123", with both dates when the raid took more than one
---
---@param Raid table See Exporter:softresRaids
---@return string
local function describeRaid(Raid)
    local first, last = date(L["%Y-%m-%d"], Raid.first), date(L["%Y-%m-%d"], Raid.last);

    return ("%s  ·  %s"):format(first == last and last or ("%s - %s"):format(first, last), Raid.id);
end

--- Build the panel once, it's hidden and shown from then on
---
---@return table
function Export:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().AwardHistory;
    local Window = UI.Window("AwardHistoryExport", GLOBAL_NAME):title(L["Export"]):width(Style.exportWidth);
    self.Window = Window;

    Window:escape();
    Window:dock(function ()
        return History().Window;
    end);
    Window:onHidden(function ()
        self.isVisible = false;
        GL:cancelTimer(REFRESH_TIMER);
    end);

    local Body = Window.Body;

    local FormatLabel = UI.Row(Body):gap("sm");
    UI.Text(FormatLabel):text(L["The format in which awarded loot should be exported"]):size("sm"):color("muted"):grow();
    self.ItemsChip = UI.Chip(FormatLabel):variant("sr");

    self.Format = UI.Select(Body):options(formatOptions()):onChange(function (_, value)
        Settings:set("ExportingLoot.format", value);
        self:refreshControls();
        self:refresh();
        History():refreshFooter();
    end);

    -- Only for the custom format
    self.Custom = UI.Stack(Body):gap("xs");
    UI.FieldLabel(self.Custom, L["Your custom format"], customFormatHelp());

    self.CustomFormat = UI.Input(self.Custom);
    self.CustomFormat.EditBox:SetMaxLetters(0);
    self.CustomFormat:onChange(function (_, value)
        if (not GL:empty(value)) then
            Settings:set("ExportingLoot.customFormat", value);
            GL:after(.25, REFRESH_TIMER, function ()
                self:refresh();
            end);
        end
    end);

    -- Only for softres.it, which takes one raid at a time
    self.Softres = UI.Stack(Body):gap("xs");
    UI.FieldLabel(self.Softres, L["Softres raid"], L["Everything awarded during this raid is exported, also on dates you didn't tick"]);
    self.SoftresRaid = UI.Select(self.Softres):onChange(function (_, softresID)
        GL.Exporter.softresID = softresID;
        self:refresh();
        History():refreshFooter();
    end);
    UI.Text(self.Softres):size("sm"):color("muted"):text(L["Copy this export as-is and upload it in Softres by clicking the |c00A79EFFImport Result|r button!"]):fitHeight();

    local Includes = UI.Stack(Body):gap("xs");
    self.IncludeOptions = Includes;
    for _, Definition in ipairs({
        { "ExportingLoot.includeDisenchantedItems", L["Include disenchanted items"], },
        { "ExportingLoot.includeOffspecItems", L["Include offspec items"], },
        { "ExportingLoot.includeBonusRollItems", L["Include items won with bonus roll"], },
    }) do
        local setting = Definition[1];

        self.Includes[setting] = UI.Checkbox(Includes):text(Definition[2]):onChange(function (_, checked)
            Settings:set(setting, checked);
            self:refresh();
            History():refreshFooter();
        end);
    end

    self.Output = UI.TextArea(Body):height(Style.exportHeight):stickToEnd(false);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Settings"]):grow(true, 0):onClick(function ()
        History():close();
        GL.Settings:draw("ExportingLoot", function ()
            History():open(true);
        end);
    end);
    UI.Button(Footer):text(L["Close"]):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

--- Put the saved export settings in the controls
---
---@return nil
function Export:refreshControls()
    if (not self.Window) then
        return;
    end

    local format = Settings:get("ExportingLoot.format", Constants.ExportFormats.TMB);

    self.Format:value(format);
    self.Custom:shown(format == Constants.ExportFormats.Custom);
    self.CustomFormat:text(Settings:get("ExportingLoot.customFormat"));
    self.IncludeOptions:shown(not isSoftresFormat()); -- softres.it always gets the whole raid

    for setting, Checkbox in pairs(self.Includes) do
        Checkbox:checked(Settings:get(setting) and true or false);
    end
end

--- List the softres.it raids on the ticked dates
---
---@return nil
function Export:refreshRaids()
    local Raid, Raids;

    if (isSoftresFormat()) then
        Raid, Raids = GL.Exporter:pickedSoftresRaid(History().Selected);
    end

    local Options = {};
    for _, Option in ipairs(Raids or {}) do
        table.insert(Options, { value = Option.id, text = describeRaid(Option), });
    end

    self.Softres:shown(Raid ~= nil);
    self.SoftresRaid:options(Options):value(Raid and Raid.id);
end

--- Export the dates ticked in the history
---
---@return nil
function Export:refresh()
    if (not self.isVisible) then
        return;
    end

    local Selected = History().Selected;
    local token = self.token + 1;
    self.token = token;
    self:refreshRaids();

    GL.Exporter:exportString(Selected, function (text, count)
        if (self.token ~= token or not self.isVisible) then
            return;
        end

        self.ItemsChip:text((L["Items: %s"]):format(count));
        self.Output:placeholder(GL:empty(Selected) and L["Tick a date to see what was awarded on it"]
            or isSoftresFormat() and L["None of the ticked dates have loot from a softres.it raid"]
            or L["Nothing to export"]);
        self.Output:text(count > 0 and text or "");
        self.Output.Scroll:SetVerticalScroll(0);
    end);
end

--[[ PUBLIC ]]

---@return nil
function Export:open()
    local Window = self:window();

    self.isVisible = true;
    self:refreshControls();
    Window:Show();
    self:refresh();
    UI:flush();
end

---@return nil
function Export:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end

---@return nil
function Export:toggle()
    if (self.isVisible) then
        self:close();
    else
        self:open();
    end
end
