--- Necessary workaround to make sure alerts use a non-secure mixin. Will otherwise freeze UI in ERA/TBC
_G.Gargul_ContainedAlertFrameMixin = {};
Gargul_ContainedAlertFrameMixin.OnPostShow = ContainedAlertFrameMixin.OnPostShow;
Gargul_ContainedAlertFrameMixin.OnPostHide = ContainedAlertFrameMixin.OnPostHide;
Gargul_ContainedAlertFrameMixin.SetAlertContainer = ContainedAlertFrameMixin.SetAlertContainer;
Gargul_ContainedAlertFrameMixin.GetAlertContainer = ContainedAlertFrameMixin.GetAlertContainer;
Gargul_ContainedAlertFrameMixin.OnManagedAlertFrameVisibilityChanged = ContainedAlertFrameMixin.OnManagedAlertFrameVisibilityChanged;
Gargul_ContainedAlertFrameMixin.ManagesOwnOutroAnimation = ContainedAlertFrameMixin.ManagesOwnOutroAnimation;
Gargul_ContainedAlertFrameMixin.SetExternallyManagedOutroAnimation = ContainedAlertFrameMixin.SetExternallyManagedOutroAnimation;

---@type GL
local _, GL = ...;

local THEMED_ALERT_DURATION = 15;

--- Put the GL.UI content in a pooled GargulAlert frame, once per frame
---
---@param Alert Frame
---@return table
local function buildThemedAlert(Alert)
    Alert.Content = GL.UI.Alert(Alert);

    if (Alert.RegisterForClicks) then
        Alert:RegisterForClicks("LeftButtonUp", "RightButtonUp");
    end

    Alert:HookScript("OnEnter", function ()
        Alert.Content:highlight(true);
    end);
    Alert:HookScript("OnLeave", function ()
        Alert.Content:highlight(false);
    end);

    -- Right click dismisses like every other game alert
    Alert:SetScript("OnClick", function (_, mouseButton, down)
        if (mouseButton == "RightButton") then
            if (not (_G.AlertFrame_OnClick and _G.AlertFrame_OnClick(Alert, mouseButton, down))) then
                Alert:Hide();
            end

            return;
        end

        local onClick = Alert.onAlertClick;
        Alert:Hide();

        if (onClick) then
            onClick();
        end
    end);

    return Alert.Content;
end

---@class AlertInterface
GL.Interface.Alerts = {
    Types = {
        --- Themed by GL.UI. Details: title, message, hint (what a click does), icon, onClick, duration
        GargulAlert = AlertFrame:AddQueuedAlertFrameSubSystem("GargulAlert", function (self, Details)
            local Content = self.Content or buildThemedAlert(self);

            self.onAlertClick = Details.onClick;
            self.waitAndAnimOut.animOut:SetStartDelay(Details.duration or THEMED_ALERT_DURATION);

            Content:icon(Details.icon)
                :title(Details.title)
                :message(Details.message)
                :hint(Details.hint)
                :highlight(false);
            GL.UI:flush();
        end, 6, math.huge),

        GargulNotification = AlertFrame:AddQueuedAlertFrameSubSystem("GargulNotification", function (self, Details)
            -- Override the defaults with whatever the user wants to show
            Details = GL:tableMerge({
                message = "",
                icon = "Interface/AddOns/Gargul/Assets/Icons/gargul",
                hex = "",
            }, Details);
            local Alert = self;

            Alert.Icon:SetTexture(Details.icon);
            Alert.Message:SetText(Details.message);

            if (type(Details.onClick) == "function") then
                Alert:SetScript("OnClick", function ()
                    Details.onClick();
                    Alert:Hide();
                end);
            end
        end, 6, math.huge),

        Item = AlertFrame:AddQueuedAlertFrameSubSystem("GargulItem", function (self, itemID, title, message)
            local Alert = self;

            GL:onItemLoadDo(itemID, function (Details)
                local longestLength = math.max(strlen(Details.name), strlen(message));
                title = title or Details.link;

                Alert.Label:SetText(title);

                Alert.Icon:SetTexture(Details.icon);
                Alert.Message:SetText(message);

                Alert:SetScript("OnEnter", function ()
                    GameTooltip:SetOwner(Alert, "ANCHOR_TOP");
                    GameTooltip:SetHyperlink(Details.link);
                    GameTooltip:Show();
                end);

                Alert:SetScript("OnLeave", function ()
                    GameTooltip:Hide();
                end);

                Alert:SetWidth(Alert:GetWidth() + (longestLength * 3));
            end);
        end, 6, math.huge),
    },
};

local Alerts = GL.Interface.Alerts;

function Alerts:fire(frameType, ...)
    if (self.Types[frameType]) then
        self.Types[frameType]:AddAlert(...);
        return true;
    end

    return true;
end
