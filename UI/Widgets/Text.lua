---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIText
local Text = {};

---@param value string|number|nil
---@return table
function Text:text(value)
    self:SetText(value == nil and "" or tostring(value));

    return self:invalidate();
end

---@return string
function Text:getText()
    return self:GetText() or "";
end

--- Font size, a theme size key ("sm") or pixels
---
---@param sizeKey string|number
---@return table
function Text:size(sizeKey)
    self.sizeKey = sizeKey;
    self:restyle();

    return self:invalidate();
end

---@param fontKey string regular|bold
---@return table
function Text:font(fontKey)
    self.fontKey = fontKey;
    self:restyle();

    return self:invalidate();
end

--- A theme color key ("muted") or a { r, g, b, a } table
---
---@param value string|table
---@return table
function Text:color(value)
    self.colorValue = value;
    self:SetTextColor(unpack(UI:color(value)));

    return self;
end

---@param justify string LEFT|CENTER|RIGHT
---@return table
function Text:justify(justify)
    self:SetJustifyH(justify);

    return self;
end

---@param wrap boolean
---@return table
function Text:wrap(wrap)
    self:SetWordWrap(wrap);

    return self:invalidate();
end

---@param Theme table
---@return nil
function Text:applyStyle(Theme)
    local size = UI:applyFont(self, self.fontKey or "regular", self.sizeKey or Theme.Text.size);

    self.lineHeight = math.ceil(size * 1.3);
    self:SetTextColor(unpack(UI:color(self.colorValue or Theme.Text.color)));
end

---@return number, number
function Text:naturalSize()
    local width = self.fixedWidth or math.ceil((self.GetUnboundedStringWidth or self.GetStringWidth)(self));

    return width, self.fixedHeight or self.lineHeight;
end

--- A themed font string: UI.Text(Parent):text("Hi"):size("sm"):color("muted")
---
---@param Parent Frame
---@param layer? string
---@return table
function UI.Text(Parent, layer)
    local FontString = Parent:CreateFontString(nil, layer or "OVERLAY");

    UI:adopt(FontString, Parent, Text);
    FontString:SetJustifyH("LEFT");
    FontString:SetWordWrap(false);
    FontString:restyle();

    return FontString;
end
