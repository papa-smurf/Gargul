---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local GLOBAL_NAME = "GargulUI_PopupDialog_Window";

---@class PopupDialogInterface
---@field Current table|nil The dialog opened last, handle for the E2E tests (Yes, No and Cancel are its buttons)
---@field Windows table Every window built so far, a closed one is reused
GL:tableSet(GL, "Interface.Dialogs.PopupDialog", {});
local PopupDialog = GL.Interface.Dialogs.PopupDialog; ---@type PopupDialogInterface
PopupDialog.Windows = {};

--- Ask a question. Dialog: question, OnYes, OnNo, OnCancel, OnClose, withCancel, closeOnEscape
--- OnClose also fires after yes/no/cancel, so callers that use it need to guard against running twice
---
---@param Dialog table|string
---@return nil
function PopupDialog:open(Dialog)
    if (type(Dialog) == "string") then
        Dialog = self[Dialog];
    end

    -- Several questions can be open at once
    local Window = UI:freeDialog(self.Windows, function (number)
        return UI.Dialog("PopupDialog", GLOBAL_NAME .. number);
    end);

    Window:question(Dialog.question);
    Window:handlers(Dialog, Dialog.withCancel);
    Window:open();

    self.Current = Window;
end
