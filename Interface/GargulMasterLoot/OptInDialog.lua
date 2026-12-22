local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GargulMasterLootOptIn_Window";

--- The dialog every player gets when someone wants to start Gargul Master Loot
---@class GargulMasterLootOptInDialog
---@field Dialogs table sessionID => the open window
---@field Windows table Every window built so far, a closed one is reused
local OptIn = {
    Dialogs = {},
    Windows = {},
};

GL.Interface.GargulMasterLoot.OptIn = OptIn; ---@type GargulMasterLootOptInDialog

--- A dialog that can only be left by answering it
---
---@param number number
---@return table
local function createWindow(number)
    local Window = UI.Dialog("PopupDialog", GLOBAL_NAME .. number, UI:theme().MasterLoot.dialogWidth)
        :title(L["Gargul Master Loot"]);
    Window.Close:shown(false);
    Window.Content:shown(true);

    Window.Explanation = UI.Text(Window.Content):color("muted"):justify("CENTER"):fitHeight(true);
    Window.GuildOption = UI.Checkbox(Window.Content)
        :text(L["Always accept when the master looter is in my guild"])
        :tooltip(L["You can change this later in Gargul's settings under Gargul Master Loot"])
        :alignSelf("center");

    Window.Yes:text(L["Accept"]);
    Window.No:text(L["Decline"]);

    return Window;
end

--- Ask the player to opt in
---
---@param Request table { sessionID, masterLooter, masterLooterInGuild }
---@param callback fun(accepted: boolean)
---@return nil
function OptIn:show(Request, callback)
    local sessionID = Request.sessionID;
    self:hide(sessionID);

    local Window = UI:freeDialog(self.Windows, createWindow);
    local masterLooter = tostring(Request.masterLooter or "?");
    local offerGuildOption = Request.masterLooterInGuild and true or false;

    local answered = false;
    local answer = function (accepted)
        if (answered) then
            return;
        end

        answered = true;

        if (accepted and offerGuildOption and Window.GuildOption:isChecked()) then
            GL.Settings:set("GargulMasterLoot.autoAcceptFromGuild", true);
        end

        self:hide(sessionID);
        callback(accepted);
    end;

    Window:handlers({ closeOnEscape = false, });
    Window:question((L["%s wants to master loot via group loot."]):format(masterLooter));
    Window.Explanation:text((L["If you accept, Gargul rolls on loot for you automatically: depending on the item it Greeds, passes, or waits for %s to assign it. %s is warned whenever that stops working. There is no way to switch it off while it's active, other than leaving the group."]):format(
        masterLooter,
        masterLooter
    ));
    Window.GuildOption:checked(false):shown(offerGuildOption);
    Window.Yes:onClick(function () answer(true); end);
    Window.No:onClick(function () answer(false); end);

    self.Dialogs[sessionID] = Window;

    Window:open();
    UI:remeasureWhenShown(Window, Window.Explanation);
    PlaySound((SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN) or 850);
end

--- Close the dialog of a session (e.g. because the ML gave up on it)
---
---@param sessionID string|nil
---@return nil
function OptIn:hide(sessionID)
    if (not sessionID or not self.Dialogs[sessionID]) then
        return;
    end

    local Window = self.Dialogs[sessionID];
    self.Dialogs[sessionID] = nil;
    Window:Hide();
end
