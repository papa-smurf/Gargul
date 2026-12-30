---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UICheckbox
local Checkbox = {};

---@param checked boolean
---@return table
function Checkbox:checked(checked)
    self.checkedValue = checked and true or false;

    return self:restyle();
end

---@return boolean
function Checkbox:isChecked()
    return self.checkedValue;
end

---@param value? string
---@return table
function Checkbox:text(value)
    self.Label:SetText(value or "");
    self:fit();

    return self:invalidate();
end

---@param enabled boolean
---@return table
function Checkbox:enabled(enabled)
    self:SetEnabled(enabled ~= false);

    return self:restyle();
end

--- Called with (Checkbox, checked) when the player toggles it
---
---@param handler function|nil
---@return table
function Checkbox:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

---@param mouseButton string
---@return nil
function Checkbox:handleClick(mouseButton)
    self:checked(not self.checkedValue);

    if (self.onChangeHandler) then
        self.onChangeHandler(self, self.checkedValue);
    end

    self:dispatchClick(mouseButton);
end

---@return string
function Checkbox:state()
    if (not self:IsEnabled()) then
        return "disabled";
    end

    if (self.checkedValue) then
        return self.isHovered and "checkedHover" or "checked";
    end

    return self.isHovered and "hover" or "normal";
end

---@param Theme table
---@return nil
function Checkbox:applyStyle(Theme)
    local Style = Theme.Checkbox;
    local State = Style[self:state()];

    -- Textures and fonts only change with the theme, hovering only recolors
    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Box:SetSize(Style.size, Style.size);
        self.Box.Surface:shape(Style.radius, Style.texture);

        if (not UI:setAtlas(self.Check, Style.checkAtlas)) then
            self.Check:SetTexture(Style.checkTexture);
            self.Check:SetTexCoord(0, 1, 0, 1);
        end

        self.Check:SetDesaturated(Style.desaturate);
        self.Check:SetSize(Style.checkSize, Style.checkSize);
        UI:applyFont(self.Label, "regular", Style.textSize);
        self.Label:ClearAllPoints();
        self.Label:SetPoint("LEFT", self.Box, "RIGHT", UI:space(Style.gap), 0);
        self.Label:SetPoint("RIGHT", self, "RIGHT");
    end

    self.Box.Surface:colors(State.fill, State.ring);
    self.Check:SetVertexColor(unpack(State.check or Style.check));
    self.Check:SetShown(self.checkedValue);
    self.Label:SetTextColor(unpack(self:IsEnabled() and Style.text or Style.disabledText));
end

---@return number, number
function Checkbox:naturalSize()
    local Style = self:theme().Checkbox;
    local width = Style.size;

    if (not GL:empty(self.Label:GetText())) then
        local textWidth = (self.Label.GetUnboundedStringWidth or self.Label.GetStringWidth)(self.Label);
        width = width + UI:space(Style.gap) + math.ceil(textWidth);
    end

    return self.fixedWidth or width, self.fixedHeight or math.max(Style.size, Style.height);
end

--- Size to the content when no container does it for us
---
---@return nil
function Checkbox:fit()
    if (not self.LayoutParent) then
        self:SetSize(self:naturalSize());
    end
end

--- A themed checkbox with an optional label: UI.Checkbox(Parent):text("Enabled"):checked(true):onChange(fn)
---
---@param Parent Frame
---@param globalName? string
---@return table
function UI.Checkbox(Parent, globalName)
    local Frame = CreateFrame("Button", globalName, Parent);

    Frame.checkedValue = false;
    Frame.hoverStyle = true;
    Frame.Box = CreateFrame("Frame", nil, Frame);
    Frame.Box:SetPoint("LEFT");
    Frame.Box.Surface = UI:surface(Frame.Box, "xs");
    Frame.Check = Frame.Box:CreateTexture(nil, "OVERLAY");
    Frame.Check:SetPoint("CENTER");
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetWordWrap(false);
    Frame.Label:SetJustifyH("LEFT");
    Frame:SetMotionScriptsWhileDisabled(true);

    UI:adopt(Frame, Parent, Checkbox);
    UI:enableWidgetScripts(Frame);
    Frame:SetScript("OnClick", Checkbox.handleClick);
    Frame:restyle();
    Frame:fit();

    return Frame;
end
