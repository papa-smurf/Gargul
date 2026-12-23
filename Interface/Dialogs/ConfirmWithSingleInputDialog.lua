---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local GLOBAL_NAME = "GargulUI_ConfirmWithSingleInputDialog_Window";

---@class ConfirmWithSingleInputDialog
---@field Current table|nil The dialog opened last
---@field Windows table Every window built so far, a closed one is reused
GL:tableSet(GL, "Interface.Dialogs.ConfirmWithSingleInputDialog", {});
local Dialog = GL.Interface.Dialogs.ConfirmWithSingleInputDialog; ---@type ConfirmWithSingleInputDialog
Dialog.Windows = {};

--- A dialog with an input, Yes answers with what was typed
---
---@param number number
---@return table
local function create(number)
    local Window = UI.Dialog("PopupDialog", GLOBAL_NAME .. number);

    Window.Content:shown(true);
    Window.Input = UI.Input(Window.Content, GLOBAL_NAME .. number .. "_Input");
    Window.Input.EditBox:SetMaxLetters(0);

    local yes = function ()
        Window:answer("OnYes", Window.Input:getText());
    end;

    Window.Input:onSubmit(yes);
    Window.Yes:onClick(yes);

    return Window;
end

--- Ask a question with an input. Details: question, OnYes(text), OnNo(text), inputValue, focus, selected (typing replaces inputValue)
---
---@param Details table
---@return nil
function Dialog:open(Details)
    local Window = UI:freeDialog(self.Windows, create);

    Window:question(Details.question);
    Window:handlers({
        OnYes = function (value)
            if (Details.OnYes) then
                Details.OnYes(value);
            end
        end,
        OnNo = function ()
            if (Details.OnNo) then
                Details:OnNo(Window.Input:getText());
            end
        end,
    });

    Window.Input:text(Details.inputValue or "");
    Window:open();
    self.Current = Window;

    if (Details.focus) then
        Window.Input:focus();
    end

    -- Windows are pooled, the previous dialog may have left its text selected
    Window.Input.EditBox:HighlightText(0, Details.selected and -1 or 0);
end
