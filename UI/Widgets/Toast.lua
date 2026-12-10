---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIToast
local Toast = {};

--- Show a message above Anchor (or in the center of the screen) that fades away by itself
---
---@param text string
---@param Anchor? Frame
---@param color? string|table Defaults to the theme's Toast color
---@return table
function Toast:show(text, Anchor, color)
    local Theme = UI:theme();

    self.colorValue = color;
    self.Label:SetTextColor(unpack(UI:color(color or Theme.Toast.color)));
    self.Label:SetText(text);
    self:SetWidth(math.max(Theme.Toast.width, math.ceil(self.Label:GetStringWidth()) + Theme.space.xl * 2));
    self:ClearAllPoints();

    if (Anchor) then
        self:SetScale(Anchor:GetEffectiveScale() / UIParent:GetEffectiveScale());
        self:SetPoint("BOTTOMLEFT", Anchor, "TOPLEFT", 8, 6);
    else
        self:SetScale(1);
        self:SetPoint("CENTER", UIParent, "CENTER", 0, 120);
    end

    self.hideAt = GetTime() + Theme.Toast.duration;
    self:SetAlpha(1);
    self:Show();

    return self;
end

---@return table
function Toast:dismiss()
    self:Hide();

    return self;
end

---@param handler function|nil
---@return table
function Toast:onHide(handler)
    self.onHideHandler = handler;

    return self;
end

---@return nil
function Toast:tick()
    local left = (self.hideAt or 0) - GetTime();

    if (left <= 0) then
        self:Hide();
    elseif (left < .3) then
        self:SetAlpha(left / .3);
    end
end

---@return nil
function Toast:handleHide()
    if (self.onHideHandler) then
        self.onHideHandler(self);
    end
end

---@param Theme table
---@return nil
function Toast:applyStyle(Theme)
    local Style = Theme.Toast;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);
    self:SetHeight(Style.height);
    UI:applyFont(self.Label, "bold", Style.size);
    self.Label:SetTextColor(unpack(UI:color(self.colorValue or Style.color)));
end

--- A small notification bubble, create it once and call :show() as often as needed
---
---@return table
function UI.Toast()
    local Frame = CreateFrame("Frame", nil, UIParent);

    Frame:Hide();
    Frame:SetFrameStrata("FULLSCREEN_DIALOG");
    Frame:SetFrameLevel(100);
    Frame.Surface = UI:surface(Frame, "card");
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetPoint("CENTER");
    Frame:SetScript("OnUpdate", Toast.tick);
    Frame:SetScript("OnHide", Toast.handleHide);

    UI:adopt(Frame, nil, Toast);
    Frame:restyle();

    return Frame;
end
