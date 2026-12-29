---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UISlider
local Slider = {};

---@param minimum number
---@param maximum number
---@param step? number
---@return table
function Slider:range(minimum, maximum, step)
    self.minimum, self.maximum, self.step = minimum, maximum, step or 1;

    return self:value(self.current or minimum);
end

--- Steps like .1 add up to values like 1.2000001
---
---@param value number
---@return number
function Slider:rounded(value)
    return tonumber(("%.4f"):format(math.min(self.maximum, math.max(self.minimum, value))));
end

---@param value number
---@return table
function Slider:value(value)
    value = self:rounded(tonumber(value) or self.minimum);
    self.current = value;
    self.ValueText:SetText(self.formatter and self.formatter(value) or tostring(value));

    return self:place();
end

--- How the value is shown next to the slider, e.g. function (value) return value .. "s"; end
---
---@param formatter function|nil
---@return table
function Slider:format(formatter)
    self.formatter = formatter;

    return self:value(self.current);
end

--- Called with (Slider, value) once the player lets go, for changes that are too heavy to apply while dragging
---
---@param handler function|nil
---@return table
function Slider:onRelease(handler)
    self.onReleaseHandler = handler;

    return self;
end

---@return number
function Slider:getValue()
    return self.current;
end

--- Called with (Slider, value) while the player drags
---
---@param handler function|nil
---@return table
function Slider:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

---@param enabled boolean
---@return table
function Slider:enabled(enabled)
    self.isDisabled = enabled == false;

    if (self.isDisabled and self.isDragging) then
        self:setDragging(false);
    end

    return self:restyle();
end

--- Move the fill and the thumb to the current value
---
---@return table
function Slider:place()
    local width = self.Rail:GetWidth();
    local span = self.maximum - self.minimum;
    local x = span > 0 and width * (self.current - self.minimum) / span or 0;

    self.Fill:SetWidth(math.max(x, .01));
    self.Thumb:ClearAllPoints();
    self.Thumb:SetPoint("CENTER", self.Rail, "LEFT", x, 0);

    return self;
end

---@return nil
function Slider:dragTo()
    local Rail = self.Rail;
    local width = Rail:GetWidth();

    if (not Rail:GetLeft() or width <= 0) then
        return;
    end

    local cursor = GetCursorPosition() / Rail:GetEffectiveScale();
    local fraction = math.min(1, math.max(0, (cursor - Rail:GetLeft()) / width));
    local step = self.step;
    local value = self.minimum + math.floor((self.maximum - self.minimum) * fraction / step + .5) * step;

    value = self:rounded(value);

    if (value == self.current) then
        return;
    end

    self:value(value);

    if (self.onChangeHandler) then
        self.onChangeHandler(self, value);
    end
end

---@param isDragging boolean
---@return nil
function Slider:setDragging(isDragging)
    self.isDragging = isDragging;
    self:SetScript("OnUpdate", isDragging and Slider.dragTo or nil);

    if (isDragging) then
        self:dragTo();
    elseif (self.onReleaseHandler) then
        self.onReleaseHandler(self, self.current);
    end

    self:restyle();
end

---@param Theme table
---@return nil
function Slider:applyStyle(Theme)
    local Style = Theme.Slider;

    -- Sizes and textures only change with the theme, hovering and dragging only recolor
    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Track.radiusKey, self.FillBox.radiusKey = Style.radius, Style.radius;
        self.Track.textureSet, self.FillBox.textureSet = Style.trackTexture, Style.texture;
        self.Track:apply();
        self.FillBox:apply();
        self.Track:color(Style.track);
        self.Thumb:SetSize(Style.thumbSize, Style.thumbSize);
        self.Thumb.Surface:shape(Style.thumbRadius, Style.thumbTexture);
        self.Rail:SetHeight(Style.trackHeight);
        self.Rail:ClearAllPoints();
        self.Rail:SetPoint("LEFT", self, "LEFT", Style.thumbSize / 2, 0);
        self.Rail:SetPoint("RIGHT", self, "RIGHT", -(Style.valueWidth + UI:space("sm") + Style.thumbSize / 2), 0);
        self.ValueText:SetWidth(Style.valueWidth);
        UI:applyFont(self.ValueText, "regular", Style.size);
    end

    self.FillBox:color(self.isDisabled and Style.disabledFill or Style.fill);
    self.ValueText:SetTextColor(unpack(self.isDisabled and Style.disabledText or Style.text));

    local State = (self.isDisabled and Style.thumbDisabled) or (self.isDragging and Style.thumbDrag) or (self.isHovered and Style.thumbHover) or Style.thumbNormal;
    self.Thumb.Surface:colors(State.fill, State.ring);
end

---@return number, number
function Slider:naturalSize()
    local Style = UI:theme().Slider;

    return self.fixedWidth or Style.width, self.fixedHeight or Style.height;
end

--- A themed slider with its value on the right: UI.Slider(Parent):range(0, 120, 1):value(60):onChange(fn)
---
---@param Parent Frame
---@return table
function UI.Slider(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.minimum, Frame.maximum, Frame.step, Frame.current = 0, 100, 1, 0;
    Frame.hoverStyle = true;
    Frame:EnableMouse(true);

    Frame.Rail = CreateFrame("Frame", nil, Frame);
    Frame.Track = UI:rounded(Frame.Rail, "Fill", "xs", "BACKGROUND");
    Frame.Fill = CreateFrame("Frame", nil, Frame.Rail);
    Frame.Fill:SetPoint("TOPLEFT");
    Frame.Fill:SetPoint("BOTTOMLEFT");
    Frame.FillBox = UI:rounded(Frame.Fill, "Fill", "xs", "ARTWORK");

    Frame.Thumb = CreateFrame("Frame", nil, Frame.Rail);
    Frame.Thumb:SetFrameLevel(Frame.Rail:GetFrameLevel() + 2);
    Frame.Thumb.Surface = UI:surface(Frame.Thumb, "control");

    Frame.ValueText = Frame:CreateFontString(nil, "OVERLAY");
    Frame.ValueText:SetPoint("RIGHT", Frame, "RIGHT");
    Frame.ValueText:SetJustifyH("RIGHT");

    UI:adopt(Frame, Parent, Slider);
    UI:enableWidgetScripts(Frame);
    Frame.Rail:SetScript("OnSizeChanged", function ()
        Frame:place();
    end);
    Frame:SetScript("OnMouseDown", function (_, mouseButton)
        if (mouseButton == "LeftButton" and not Frame.isDisabled) then
            Frame:setDragging(true);
        end
    end);
    Frame:SetScript("OnMouseUp", function ()
        if (Frame.isDragging) then
            Frame:setDragging(false);
        end
    end);
    Frame:SetScript("OnHide", function ()
        if (Frame.isDragging) then
            Frame:setDragging(false);
        end
    end);
    Frame:restyle();

    return Frame;
end
