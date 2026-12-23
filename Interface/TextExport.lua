local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local WIDTH = 440;
local HEIGHT = 240;
local GLOBAL_NAME = "GargulUI_TextExport_Window";

--- A window with text to copy
---@class TextExport
---@field Window table|nil
---@field Output table|nil
local TextExport = {
    Window = nil,
    Output = nil,
};

GL.Interface.TextExport = TextExport; ---@type TextExport

--- Show an export, selected and ready to copy
---
---@param title string What's being exported
---@param text string
---@return nil
function TextExport:open(title, text)
    self:show(("%s - %s"):format(L["Export"], title), text);
end

--- Show any text to copy
---
---@param title string The full window title
---@param text string
---@param Options? table { width, height, highlightLimit, } Text of highlightLimit characters or more isn't selected
---@return nil
function TextExport:show(title, text, Options)
    Options = Options or {};

    local Window = self.Window;

    if (not Window) then
        Window = UI.Window("TextExport", GLOBAL_NAME);
        Window.ownedByGargul = true;
        self.Window = Window;
        tinsert(UISpecialFrames, GLOBAL_NAME);

        self.Output = UI.TextArea(Window.Body):stickToEnd(false);
    end

    -- The window is shared, so every caller gets its own size
    Window:width(Options.width or WIDTH):title(title);
    self.Output:height(Options.height or HEIGHT);
    Window:Show();
    self.Output:text(text);
    UI:flush();

    self.Output.Scroll:SetVerticalScroll(0);
    self.Output:focus();

    local highlight = not Options.highlightLimit or #text < Options.highlightLimit;
    self.Output.EditBox:HighlightText(0, highlight and -1 or 0);
end

---@return nil
function TextExport:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
