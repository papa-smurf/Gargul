local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.TMB = GL.Interface.TMB or {};

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local WIDTH = 520;
local GLOBAL_NAME = "GargulUI_TMBImporter_Window";
local GUIDE_URL = "https://github.com/papa-smurf/Gargul/wiki/Gargul-and-ThatsMyBIS";

---@class TMBImporter
---@field Window table|nil
---@field Input table|nil
---@field ImportButton table|nil
---@field source string|nil
local Importer = {
    isVisible = false,
    Window = nil,
    Input = nil,
    ImportButton = nil,
    source = nil,
};

GL.Interface.TMB.Importer = Importer; ---@type TMBImporter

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

--- What to tell the player for the kind of data we're about to receive
---
---@param source? string
---@return string title, string description, boolean withGuide
local function textsFor(source)
    if (source == "dft") then
        return L["DFT"], L["Export your DFT data as per the sheet's instructions. Afterwards paste the contents as-is in the box below and click 'Import'. That's it!"], false;
    end

    if (source == "cpr") then
        return L["CPR"], L["On your classicpr.io run click on the 'Gargul Export' button and copy the contents. Afterwards paste the contents as-is in the box below and click 'Import'. That's it!"], false;
    end

    return L["TMB"], L["Paste your TMB export contents as-is in the box below and click 'Import'"], true;
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Importer:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("TMBImport", GLOBAL_NAME):title(L["TMB"]):width(WIDTH);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
    end);

    local Body = Window.Body;

    self.Description = UI.Text(Body):wrap(true):color("muted");

    self.Guide = UI.Button(Body):tooltip(GUIDE_URL):onClick(function ()
        GL.Interface.Dialogs.HyperlinkDialog:open({
            description = GL:printfn(L["How to use Gargul with ${source}"], { source = GL.TMB:source(), }),
            hyperlink = GUIDE_URL,
        });
    end);

    self.Input = UI.TextArea(Body):readOnly(false):stickToEnd(false):height(UI:theme().TMB.importHeight):placeholder(L["Paste your TMB export here"]);
    self.Input.EditBox:SetMaxLetters(0);
    self.Input:onChange(function (_, text)
        self:update(text);
    end);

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

--- Show a message below the input, errors are red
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

--- Nothing to import until something is pasted
---
---@param text string
---@return nil
function Importer:update(text)
    local hasText = strtrim(text or "") ~= "";

    self:setStatus("");
    self.ImportButton:enabled(hasText);
end

---@return nil
function Importer:import()
    local text = strtrim(self.Input:getText());

    if (text == "") then
        return;
    end

    self:setStatus("");
    GL.TMB:import(text, nil, self.source);
end

---@param source? string dft, cpr or rrobin
---@return nil
function Importer:draw(source)
    local Window = self:window();
    local title, description, withGuide = textsFor(source);

    self.source = source;
    Window:title(title);
    fitText(self.Description, description);
    self.Guide:text(GL:printfn(L["How to use Gargul with ${source}"], { source = title, })):shown(withGuide);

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
