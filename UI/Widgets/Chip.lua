---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIChip
local Chip = {};

---@param value string|nil
---@return table
function Chip:text(value)
    self.Label:SetText(value or "");

    return self:invalidate();
end

--- A color from the theme's Chip styles, e.g. tmb or sr
---
---@param name string
---@return table
function Chip:variant(name)
    self.variantName = name;

    return self:restyle();
end

---@param Theme table
---@return nil
function Chip:applyStyle(Theme)
    local Style = Theme.Chip;
    local Color = Style[self.variantName] or Style.default;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(UI:fade(Color, Style.fillAlpha), UI:fade(Color, Style.ringAlpha));
    UI:applyFont(self.Label, "regular", Style.size);
    self.Label:SetTextColor(unpack(Color));
end

---@return number, number
function Chip:naturalSize()
    local Style = UI:theme().Chip;
    local textWidth = (self.Label.GetUnboundedStringWidth or self.Label.GetStringWidth)(self.Label);

    return self.fixedWidth or math.ceil(textWidth) + Style.paddingX * 2, self.fixedHeight or Style.height;
end

--- A small tinted tag: UI.Chip(Parent):text("SR"):variant("sr")
---
---@param Parent Frame
---@return table
function UI.Chip(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.Surface = UI:surface(Frame, "sm");
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetPoint("CENTER", Frame, "CENTER");

    UI:adopt(Frame, Parent, Chip);
    Frame:restyle();

    return Frame;
end
