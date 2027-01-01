---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local TITLE_GAP = 6;
local NO_MASK = "Interface\\Buttons\\WHITE8X8";

---@class UISidePanel
local SidePanel = {};

---@param text string
---@return table
function SidePanel:title(text)
    self.Title:text(text);
    self:placeTitle();

    return self;
end

--- Attach to the right of a game frame, the panel then shows, hides and scales along with it
---
---@param Host Frame
---@param offsetY? number
---@return table
function SidePanel:dock(Host, offsetY)
    self:SetParent(Host);
    self:SetFrameLevel(Host:GetFrameLevel() + 1);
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
    local inset, top = Window.inset, Window.titleTop or Window.inset;

    self.Surface:shape(Window.radius, Window.buttonlessTexture or Window.texture);
    self.Surface:colors(Window.fill, Window.ring);

    self:SetWidth(Style.width);
    self.Logo:SetTexture(Window.icon);
    self.Logo:SetSize(Style.iconSize, Style.iconSize);
    self.Title:size(Style.titleSize):color(Window.titleColor);
    self:placeTitle();

    if (Window.iconMask or self.IconMask) then
        UI:maskIcon(self, self.Logo, Window.iconMask or NO_MASK);
    end

    self.Divider:SetColorTexture(unpack(Window.divider));
    self.Divider:ClearAllPoints();
    self.Divider:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -(top + Style.titleHeight));
    self.Divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", -inset, -(top + Style.titleHeight));

    self.Body:ClearAllPoints();
    self.Body:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -(top + Style.titleHeight + 1));
    self.Body:width(Style.width - inset * 2);
    self.Body:padding(Style.padding):gap(Style.gap);
end

--- The logo with the title behind it, on the left or centered on the panel
---
---@return nil
function SidePanel:placeTitle()
    local Theme = UI:theme();
    local Style, Window = Theme.SidePanel, Theme.Window;
    local left = Window.inset + UI:space(Style.padding);
    local y = -((Window.titleTop or Window.inset) + Style.titleHeight / 2);

    if (Window.titleAlign == "center") then
        left = math.max(left, math.floor((Style.width - Style.iconSize - TITLE_GAP - self.Title:naturalSize()) / 2));
    end

    self.Logo:ClearAllPoints();
    self.Logo:SetPoint("LEFT", self, "TOPLEFT", left, y + Window.titleY);
    self.Title:ClearAllPoints();
    self.Title:SetPoint("LEFT", self.Logo, "RIGHT", TITLE_GAP, 0);
    self.Title:SetPoint("RIGHT", self, "RIGHT", -8, 0);
end

--- A small themed panel that sticks to a game frame (trade, loot): UI.SidePanel():title("Gargul").
--- Add widgets to Panel.Body, then Panel:dock(TradeFrame)
---
---@param globalName? string
---@return table
function UI.SidePanel(globalName)
    -- Creating frames inside an open game window gets the gamepad's action bars blocked, dock() moves it there
    local Frame = CreateFrame("Frame", globalName, UIParent);

    Frame:Hide();
    Frame:EnableMouse(true);
    Frame.Surface = UI:surface(Frame, "window");
    Frame.Logo = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Divider = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Divider:SetHeight(1);
    Frame.Title = UI.Text(Frame):font("bold");
    Frame.Body = UI.Stack(Frame);

    UI:adopt(Frame, nil, SidePanel);

    Frame.Body:onLayout(function (_, _, height)
        local Theme = UI:theme();
        local Window = Theme.Window;
        Frame:SetHeight((Window.titleTop or Window.inset) + Theme.SidePanel.titleHeight + 1 + height + Window.inset);
    end);

    Frame:HookScript("OnShow", function ()
        Frame:placeTitle();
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
