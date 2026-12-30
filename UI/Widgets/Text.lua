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
    self.colorGroup, self.colorKey = nil, nil;
    self:SetTextColor(unpack(UI:color(value)));

    return self;
end

--- A color from a theme group or component, follows theme switches: :themeColor("quality", "epic")
---
---@param group string quality|class|roll or a component like "GDKP"
---@param key string
---@return table
function Text:themeColor(group, key)
    self.colorGroup, self.colorKey = group, key;
    self:restyle();

    return self;
end

---@param justify string LEFT|CENTER|RIGHT
---@return table
function Text:justify(justify)
    self:SetJustifyH(justify);

    return self;
end

--- Same as fitHeight, wrapped text without the height for its lines would be cut off
---
---@param wrap boolean
---@return table
function Text:wrap(wrap)
    return self:fitHeight(wrap and true or false);
end

---@param Theme table
---@return nil
function Text:applyStyle(Theme)
    local size = UI:applyFont(self, self.fontKey or "regular", self.sizeKey or Theme.Text.size);

    self.lineHeight = math.ceil(size * 1.3);

    local Group = self.colorGroup and Theme[self.colorGroup];
    self:SetTextColor(unpack(Group and Group[self.colorKey] or UI:color(self.colorValue or Theme.Text.color)));
end

--- Wrap the text and grow its height with the lines, needs a width (fixed or from a parent stack)
---
---@param enable? boolean
---@return table
function Text:fitHeight(enable)
    self.fitsHeight = enable ~= false;
    self:SetWordWrap(self.fitsHeight);

    return self:invalidate();
end

--- Font strings can't handle the mouse themselves, a frame that owns them can
---
---@return Frame
function Text:mouseHost()
    if (not self.MouseHost) then
        local Host = CreateFrame("Frame", nil, self:GetParent());
        Host:SetAllPoints(self);
        Host:EnableMouse(true);

        self:SetParent(Host);
        self.MouseHost = Host;
    end

    return self.MouseHost;
end

--- Show the full text on hover when it's cut off with an ellipsis
---
---@return table
function Text:tooltipWhenCut()
    local Host = self:mouseHost();
    Host.tooltipWraps = true;

    local Window = Host:GetParent();
    while (Window and not Window.dragHandle) do
        Window = Window:GetParent();
    end

    -- Dragging doesn't reach the window through a frame that reacts to hovering, not even with its clicks turned off (verified)
    if (Window) then
        Window:dragHandle(Host);
    elseif (Host.SetMouseClickEnabled) then
        Host:SetMouseClickEnabled(false);
    end

    Host:SetScript("OnEnter", function ()
        if (self:IsTruncated()) then
            UI:showTooltip(Host, self:getText());
        end
    end);
    Host:SetScript("OnLeave", function ()
        UI:hideTooltip(Host);
    end);

    return self;
end

--- Hovering an item link in the text shows its tooltip (without comparison), clicking it works like a chat link (shift-click to link it)
---
---@return table
function Text:linkTooltips()
    local Host = self:mouseHost();
    Host:SetHyperlinksEnabled(true);
    Host:SetScript("OnHyperlinkEnter", function (_, link)
        if (type(link) ~= "string" or not strfind(link, "^item:")) then
            return;
        end

        UI:plainItemTooltip(Host, link);
    end);
    Host:SetScript("OnHyperlinkLeave", function ()
        UI:hideTooltip(Host);
    end);
    -- Escape can close a dialog while the mouse is still on the link
    Host:HookScript("OnHide", function ()
        UI:hideTooltip(Host);
    end);
    Host:SetScript("OnHyperlinkClick", function (_, link, text, button)
        SetItemRef(link, text, button);
    end);

    return self;
end

--- The height all lines need at the current width. Always measure through this, not GetStringHeight
---
---@return number
function Text:wrappedHeight()
    -- A font string cuts off what doesn't fit its height and then measures as what's left, so an
    -- earlier (too small) height would stick forever. Zero lets it take what it needs
    self:SetHeight(0);

    return math.max(self.lineHeight or 0, math.ceil(self:GetStringHeight()));
end

---@param maxWidth? number The width a parent stack will stretch us to
---@return number, number
function Text:naturalSize(maxWidth)
    local limit = self.fixedWidth or maxWidth;

    if (self.fitsHeight and limit) then
        self:SetWidth(limit);

        return limit, self.fixedHeight or self:wrappedHeight();
    end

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
