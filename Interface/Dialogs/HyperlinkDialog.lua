local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local GLOBAL_NAME = "GargulUI_HyperlinkDialog_Window";

---@class HyperlinkDialogInterface
---@field Windows table Every window built so far, a closed one is reused
GL:tableSet(GL, "Interface.Dialogs.HyperlinkDialog", {});
local HyperlinkDialog = GL.Interface.Dialogs.HyperlinkDialog; ---@type HyperlinkDialogInterface
HyperlinkDialog.Windows = {};

---@param number number
---@return table
local function create(number)
    local Window = UI.Dialog("PopupDialog", GLOBAL_NAME .. number);

    -- No answers here, just a Close button
    Window.Yes:shown(false);
    Window.No:shown(false);

    Window.Content:shown(true);
    Window.Link = UI.Input(Window.Content, GLOBAL_NAME .. number .. "_Link");
    Window.Link.EditBox:SetMaxLetters(0);
    Window.Link:onSubmit(function (_, value)
        local Handler = Window.OnConfirm;

        if (Handler and Handler(value) and Window.closeOnConfirm) then
            Window:Hide();
        end
    end);

    Window.Close = UI.Button(Window.Yes:GetParent(), GLOBAL_NAME .. number .. "_Close"):text(L["Close"]):grow(true, 0):onClick(function ()
        Window:Hide();
    end);

    return Window;
end

--- Show a link (or any text) to copy. Dialog: hyperlink, description, OnConfirm(value) (enter), closeOnConfirm
---
---@param Dialog table
---@return table|nil
function HyperlinkDialog:open(Dialog)
    Dialog.hyperlink = tostring(Dialog.hyperlink);
    Dialog.description = tostring(Dialog.description);

    if (GL:empty(Dialog.hyperlink)) then
        return;
    end

    local Window = UI:freeDialog(self.Windows, create);

    Window.OnConfirm = Dialog.OnConfirm;
    Window.closeOnConfirm = Dialog.closeOnConfirm;

    Window:question(Dialog.description);
    Window:handlers({});
    Window.Link:text(Dialog.hyperlink);
    Window:open();

    Window.Link.EditBox:HighlightText();
    Window.Link:focus();

    return Window;
end
