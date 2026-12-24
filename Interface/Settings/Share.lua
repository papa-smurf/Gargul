local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--- The progress of settings we send, and the dialog that asks whether to accept shared settings
---@class SettingsShareInterface
---@field ProgressWindow table|nil
---@field Dialogs table[]
GL.Interface.SettingsShare = {
    ProgressWindow = nil,
    Dialogs = {},
};

---@type SettingsShareInterface
local SettingsShare = GL.Interface.SettingsShare;

--[[ SENDING ]]

---@param percentage number
---@return nil
function SettingsShare:progress(percentage)
    self.ProgressWindow = self.ProgressWindow or UI.ProgressWindow("SettingsShareProgress", "GargulUI_SettingsShareProgress_Window", L["Sharing settings..."]);
    self.ProgressWindow:progress(percentage);
end

---@return nil
function SettingsShare:finished()
    if (self.ProgressWindow) then
        self.ProgressWindow:finished();
    end
end

--[[ RECEIVING ]]

---@param number number
---@return table
local function createDialog(number)
    local globalName = ("GargulUI_SettingsShareDialog_Window%d"):format(number);
    local Window = UI.Dialog("PopupDialog", globalName, UI:theme().Settings.shareDialogWidth);

    Window.Content:shown(true);
    Window.Changes = UI.TextArea(Window.Content):height(UI:theme().Settings.shareChangesHeight);
    Window.Block = UI.Checkbox(Window.Content, globalName .. "_Block"):text(L["Block all incoming settings"]);
    Window.Block:onChange(function (_, checked)
        GL.Settings:set("SettingsShare.blockIncoming", checked);
    end);

    Window.Yes:text(L["Apply to this profile"]);
    Window.No:text(L["Save as new profile"]);
    Window.Cancel:text(L["Decline"]);

    return Window;
end

--- Details: sender, Page (nil for the whole profile), Changes ({ title, Lines }), count, apply, saveAsProfile, decline
---
---@param Details table
---@return nil
function SettingsShare:ask(Details)
    local Window = UI:freeDialog(self.Dialogs, createDialog);
    local sender = GL:formatPlayerName(Details.sender, { colorize = true, });
    local question = Details.Page
        and L["%s wants to share their \"%s\" settings with you"]:format(sender, Details.Page.title)
        or L["%s wants to share their settings profile with you"]:format(sender);

    local accent = UI:hex(UI:color("accent"));
    local Lines = {};
    for _, Group in ipairs(Details.Changes) do
        tinsert(Lines, ("|c%s%s|r"):format(accent, Group.title));

        for _, line in ipairs(Group.Lines) do
            tinsert(Lines, "  " .. line);
        end

        tinsert(Lines, "");
    end

    Window:question(("%s\n%s"):format(question, L["This changes %d settings in profile \"%s\":"]:format(Details.count, GL.Settings:activeProfile().name)));
    Window.Changes:text(strtrim(table.concat(Lines, "\n")));
    Window.Block:checked(false);

    -- Closing it without picking an answer declines too
    local answered = false;
    local answer = function (handler)
        return function ()
            answered = true;
            handler();
        end;
    end;

    Window:handlers({
        OnYes = answer(Details.apply),
        OnNo = answer(Details.saveAsProfile),
        OnCancel = answer(Details.decline),
        OnClose = function ()
            if (not answered) then
                Details.decline();
            end
        end,
    }, true);

    Window:open();
    self.Current = Window;
end
