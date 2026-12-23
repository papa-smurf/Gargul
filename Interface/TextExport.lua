local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local WIDTH = 440;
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

--- Show the text, selected and ready to copy
---
---@param title string
---@param text string
---@return nil
function TextExport:open(title, text)
    local Window = self.Window;

    if (not Window) then
        Window = UI.Window("TextExport", GLOBAL_NAME):width(WIDTH);
        Window.ownedByGargul = true;
        self.Window = Window;
        tinsert(UISpecialFrames, GLOBAL_NAME);

        self.Output = UI.TextArea(Window.Body):stickToEnd(false):height(240);
        self.Output.EditBox:SetMaxLetters(0);
    end

    Window:title(("%s - %s"):format(L["Export"], title));
    Window:Show();
    self.Output:text(text);
    UI:flush();

    self.Output:focus();
    self.Output.EditBox:HighlightText();
end

---@return nil
function TextExport:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
