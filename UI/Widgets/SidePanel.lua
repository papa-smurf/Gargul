---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UISidePanel
local SidePanel = {};

---@param text string
---@return table
function SidePanel:title(text)
    self.Title:text(text);

    return self;
end

--- Attach to the right of a game frame, the panel then shows, hides and scales along with it
---
---@param Host Frame
---@param offsetY? number
---@return table
function SidePanel:dock(Host, offsetY)
    self:SetParent(Host);
    self:ClearAllPoints();
    self:SetPoint("TOPLEFT", Host, "TOPRIGHT", UI:space("xs"), offsetY or 0);

    return self;
end

---@return nil
function SidePanel:open()
    self:Show();
    UI:flush();
end

---@param Theme table
---@return nil
function SidePanel:applyStyle(Theme)
    local Style, Window = Theme.SidePanel, Theme.Window;
    local inset = Window.inset;

    self.Surface:shape(Window.radius, Window.texture);
    self.Surface:colors(Window.fill, Window.ring);

    self:SetWidth(Style.width);
    self.Logo:SetTexture(Window.icon);
    self.Logo:SetSize(Style.iconSize, Style.iconSize);
    self.Logo:ClearAllPoints();
    self.Logo:SetPoint("LEFT", self, "TOPLEFT", inset + UI:space(Style.padding), -(inset + Style.titleHeight / 2));
    self.Title:size(Style.titleSize):color(Window.titleColor);
    self.Divider:SetColorTexture(unpack(Window.divider));
    self.Divider:ClearAllPoints();
    self.Divider:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -(inset + Style.titleHeight));
    self.Divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", -inset, -(inset + Style.titleHeight));

    self.Body:ClearAllPoints();
    self.Body:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -(inset + Style.titleHeight + 1));
    self.Body:width(Style.width - inset * 2);
    self.Body:padding(Style.padding):gap(Style.gap);
end

--- A small themed panel that sticks to a game frame (trade, loot): UI.SidePanel(TradeFrame):title("Gargul").
--- Add widgets to Panel.Body
---
---@param Host Frame
---@param globalName? string
---@return table
function UI.SidePanel(Host, globalName)
    local Frame = CreateFrame("Frame", globalName, Host);

    Frame:Hide();
    Frame:EnableMouse(true);
    Frame.Surface = UI:surface(Frame, "window");
    Frame.Logo = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Divider = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Divider:SetHeight(1);
    Frame.Title = UI.Text(Frame):font("bold");
    Frame.Title:SetPoint("LEFT", Frame.Logo, "RIGHT", 6, 0);
    Frame.Title:SetPoint("RIGHT", Frame, "RIGHT", -8, 0);
    Frame.Body = UI.Stack(Frame);

    UI:adopt(Frame, nil, SidePanel);

    Frame.Body:onLayout(function (_, _, height)
        local Theme = UI:theme();
        Frame:SetHeight(Theme.SidePanel.titleHeight + 1 + height + Theme.Window.inset * 2);
    end);

    Frame:HookScript("OnShow", function ()
        Frame.Body:invalidate();
    end);

    -- Stay closed once the game frame closes, the next one may not need us
    Frame:HookScript("OnHide", function ()
        local Parent = Frame:GetParent();

        if (Parent and not Parent:IsShown()) then
            Frame:Hide();
        end
    end);

    Frame:restyle();

    return Frame;
end
