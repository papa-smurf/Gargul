local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

--- The dialog every player gets when someone wants to start Gargul Master Loot
---@class GargulMasterLootOptInDialog
---@field GuildOption Frame|nil
local OptIn = {
    Dialogs = {},
    GuildOption = nil,
};

GL.Interface.GargulMasterLoot.OptIn = OptIn; ---@type GargulMasterLootOptInDialog

--- The "always accept from guild members" checkbox shown under the question, unticked every time
---
---@return Frame
function OptIn:guildOption()
    if (not self.GuildOption) then
        local Wrapper = CreateFrame("Frame");
        local Checkbox = GL.Interface:createCheckbox({
            Parent = Wrapper,
            checked = false,
            label = L["Always accept when the master looter is in my guild"],
            tooltip = L["You can change this later in Gargul's settings under Gargul Master Loot"],
        });
        Checkbox:SetPoint("LEFT", Wrapper, "LEFT");

        Wrapper:SetSize(Checkbox:GetWidth() + 4 + Checkbox.Label:GetStringWidth(), Checkbox:GetHeight() + 6);
        Wrapper.Checkbox = Checkbox;
        self.GuildOption = Wrapper;
    end

    self.GuildOption.Checkbox:SetChecked(false);

    return self.GuildOption;
end

--- Ask the player to opt in
---
---@param Request table { sessionID, masterLooter, masterLooterInGuild }
---@param callback fun(accepted: boolean)
---@return nil
function OptIn:show(Request, callback)
    local sessionID = Request.sessionID;
    local dialogType = "GML_OPTIN_" .. tostring(sessionID);

    local answered = false;
    local answer = function (accepted)
        if (answered) then
            return;
        end

        answered = true;

        local Answered = self.Dialogs[sessionID];
        self.Dialogs[sessionID] = nil;

        -- StaticPopup still needs the definition while it hides after the click
        if (Answered) then
            GL:after(1, "GML.OptIn.Unregister." .. tostring(sessionID), function ()
                Answered:unregister();
            end);
        end

        callback(accepted);
    end;

    local masterLooter = tostring(Request.masterLooter or "?");
    local GuildOption = Request.masterLooterInGuild and self:guildOption() or nil;

    local Dialog = GL.Dialog.new(dialogType)
        :setMessage((L["|c00%sGargul Master Loot|r\n\n%s wants to master loot via group loot.\n\nIf you accept, Gargul rolls on loot for you automatically: depending on the item it Greeds, passes, or waits for %s to assign it. %s is warned whenever that stops working. There is no way to switch it off while it's active, other than leaving the group.\n\nDo you accept?"]):format(
            GL.Data.Constants.addonHexColor,
            masterLooter,
            masterLooter,
            masterLooter
        ))
        :setCloseOnEscape(false)
        :setPaddingTop(1)
        :setButtons({
            {
                label = L["Accept"],
                onClick = function ()
                    if (GuildOption and GuildOption.Checkbox:GetChecked()) then
                        GL.Settings:set("GargulMasterLoot.autoAcceptFromGuild", true);
                    end

                    answer(true);
                end,
            },
            { label = L["Decline"], onClick = function () answer(false); end, },
        });

    if (GuildOption) then
        Dialog:appendFrame(GuildOption):setOnShow(function ()
            GuildOption:Show();
        end);
    end

    self.Dialogs[sessionID] = Dialog;
    Dialog:show();
end

--- Close the dialog of a session (e.g. because the ML gave up on it)
---
---@param sessionID string|nil
---@return nil
function OptIn:hide(sessionID)
    if (not sessionID or not self.Dialogs[sessionID]) then
        return;
    end

    self.Dialogs[sessionID]:hide();
    self.Dialogs[sessionID]:unregister();
    self.Dialogs[sessionID] = nil;
end
