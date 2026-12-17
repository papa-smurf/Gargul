local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.SoftRes = GL.Interface.SoftRes or {};

local UI = GL.UI; ---@type UI
local SoftRes = GL.SoftRes; ---@type SoftRes

--[[ CONSTANTS ]]
local WIDTH = 520;
local GLOBAL_NAME = "GargulUI_SoftResImporter_Window";

---@class SoftResImporter
---@field Window table|nil
---@field Input table|nil
---@field Preview table|nil
---@field ImportButton table|nil
local Importer = {
    isVisible = false,
    Window = nil,
    Input = nil,
    Preview = nil,
    ImportButton = nil,
};

GL.Interface.SoftRes.Importer = Importer; ---@type SoftResImporter

--- Give a wrapped text a width and the height its text needs, a layout can't measure wrapped text
---
---@param Text table
---@param value string
---@return nil
local function fitText(Text, value)
    local width = WIDTH - UI:theme().Window.inset * 2 - UI:space(UI:theme().Window.padding) * 2;

    Text:width(width);
    Text:SetWidth(width);
    Text:SetHeight(0); -- A previous height would cut the text off and make it measure as that height
    Text:text(value);
    Text:height(math.max(Text.lineHeight or 0, math.ceil(Text:GetStringHeight())));
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Importer:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("SoftReserveImport", GLOBAL_NAME):title(L["Soft-Reserves"]):icon("Interface\\AddOns\\Gargul\\Assets\\Icons\\softres"):width(WIDTH);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
    end);

    local Body = Window.Body;

    self.Description = UI.Text(Body):wrap(true):color("muted");
    fitText(self.Description, L["In order to get started you first need to create a raid on softres.it. Afterwards click on 'Addon Export', select 'Gargul', copy the data and paste it in the form below."]);

    self.Input = UI.TextArea(Body):readOnly(false):stickToEnd(false):height(170):placeholder(L["Paste your softres.it Gargul export here"]);
    self.Input.EditBox:SetMaxLetters(0);
    self.Input:onChange(function (_, text)
        self:update(text);
    end);

    --[[
        PREVIEW OF WHAT'S ABOUT TO BE IMPORTED
    ]]
    local Preview = UI.Card(Body, "vertical"):padding("md", "lg"):gap("sm"):shown(false);
    self.Preview = Preview;

    local TitleRow = UI.Row(Preview):gap("sm");
    self.PreviewTitle = UI.Text(TitleRow):font("bold"):size("lg"):grow();
    self.PreviewDate = UI.Text(TitleRow):size("sm"):color("muted");

    local Chips = UI.Row(Preview):gap("xs");
    self.PlayersChip = UI.Chip(Chips):variant("sr");
    self.ReservesChip = UI.Chip(Chips):variant("sr");
    self.HardChip = UI.Chip(Chips):variant("hr");
    self.LockedChip = UI.Chip(Chips):variant("prio"):text(L["Locked"]);
    self.HiddenChip = UI.Chip(Chips):text(L["Hidden"]);

    self.Status = UI.Text(Body):wrap(true):color("danger"):shown(false);

    local Buttons = UI.Row(Body):gap("sm");
    self.ImportButton = UI.Button(Buttons):text(L["Import"]):variant("primary"):enabled(false):grow(true, 0):onClick(function ()
        self:import();
    end);
    UI.Button(Buttons):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

--- Show a message below the preview, errors are red
---
---@param message? string
---@param color? string A theme color key, danger by default
---@return nil
function Importer:setStatus(message, color)
    if (not self.Window) then
        return;
    end

    message = message or "";

    self.Status:color(color or "danger");
    self.Status:shown(message ~= "");
    fitText(self.Status, message);
    UI:flush();
end

--- Check what was pasted: preview it when it's valid, tell what's wrong when it isn't
---
---@param text string
---@return nil
function Importer:update(text)
    text = strtrim(text or "");

    self.Preview:shown(false);
    self.ImportButton:enabled(false);

    if (text == "") then
        self:setStatus("");
        return;
    end

    -- Weakaura and CSV data can't be previewed, softres.it exports are base64
    if (GL:strContains(text, ",")) then
        self:setStatus("");
        self.ImportButton:enabled(true);
        return;
    end

    local Data, errorMessage = SoftRes:decodeGargulData(text);

    if (not Data) then
        self:setStatus(errorMessage);
        return;
    end

    local Metadata = Data.metadata;
    local players, reserves = 0, 0;

    for _, Entry in pairs(Data.softreserves) do
        local numberOfItems = type(Entry.items) == "table" and #Entry.items or 0;

        if (numberOfItems > 0) then
            players = players + 1;
            reserves = reserves + numberOfItems;
        end
    end

    local hardReserves = type(Data.hardreserves) == "table" and #Data.hardreserves or 0;
    local instances = SoftRes:instanceNames(Metadata.instances);
    local updatedAt = tonumber(Metadata.updated_at or Metadata.updatedAt) or 0;

    self.PreviewTitle:text(GL:empty(instances) and tostring(Metadata.id) or instances);
    self.PreviewDate:text(updatedAt > 0 and ("%s %s"):format(date(L["%Y-%m-%d"], updatedAt), date(L["%H:%M"], updatedAt)) or "");
    self.PlayersChip:text((L["Players: %s"]):format(players));
    self.ReservesChip:text((L["Reserves: %s"]):format(reserves));
    self.HardChip:text((L["Hard-reserves: %s"]):format(hardReserves)):shown(hardReserves > 0);
    self.LockedChip:shown(GL:higherThanZero(tonumber(Metadata.lockedAt or Metadata.locked_at)));
    self.HiddenChip:shown(Metadata.hidden == true);
    self.Preview:shown(true);

    self:setStatus(L["Ready to import"], "success");
    self.ImportButton:enabled(true);
end

---@return nil
function Importer:import()
    local text = strtrim(self.Input:getText());

    if (text == "") then
        return;
    end

    self:setStatus("");
    SoftRes:import(text, true);
end

---@return nil
function Importer:draw()
    local Window = self:window();

    if (self.isVisible) then
        return;
    end

    self.isVisible = true;
    self.Input:text("");
    self:update("");
    Window:Show();
    self.Input:focus();
    UI:flush();
end

-- Close the import window and clean up after ourselves
---@return nil
function Importer:close()
    if (self.Window) then
        self.Window:Hide();
        self.Input:text("");
        self:update("");
    end

    self.isVisible = false;
end
