---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local PICKER_GAP = 16;

---@class UIColorSwatch
local ColorSwatch = {};

--- What the game's color picker is on now
---
---@return string "RRGGBB"
local function pickedHex()
    local r, g, b = ColorPickerFrame:GetColorRGB();

    return ("%02X%02X%02X"):format(math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5));
end

---@param hex string "RRGGBB"
---@return table
function ColorSwatch:value(hex)
    if (hex ~= self.hex) then
        -- Changed by something else (reset, another profile), the picker would put its own color back
        self:closePicker();
        self.hex = hex;
        self:restyle();
    end

    return self;
end

---@return string "RRGGBB"
function ColorSwatch:getValue()
    return self.hex;
end

--- Called with (ColorSwatch, hex) while the player picks, and with the old color when they cancel
---
---@param handler function|nil
---@return table
function ColorSwatch:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

---@param hex string
---@return nil
function ColorSwatch:pick(hex)
    if (hex == self.hex) then
        return;
    end

    self.hex = hex;
    self:restyle();

    if (self.onChangeHandler) then
        self.onChangeHandler(self, hex);
    end
end

--- Open the game's color picker next to the swatch
---
---@return nil
function ColorSwatch:openPicker()
    local Picker = ColorPickerFrame;
    local original = self.hex;
    local r, g, b = unpack(UI:rgba(original));
    local opened;

    -- Shared with every addon, this tells whether it's still ours
    self.pickerCallback = function ()
        if (not opened) then
            return;
        end

        -- The picker can round the color it was opened with
        local hex = pickedHex();
        self:pick(hex == opened and original or hex);
    end;

    local function cancel()
        self:pick(original);
    end

    if (Picker.SetupColorPickerAndShow) then
        Picker:SetupColorPickerAndShow({
            r = r,
            g = g,
            b = b,
            hasOpacity = false,
            swatchFunc = self.pickerCallback,
            cancelFunc = cancel,
        });
    else
        -- The color picker from before 10.2.5
        Picker:Hide();
        Picker.func, Picker.cancelFunc, Picker.opacityFunc = self.pickerCallback, cancel, nil;
        Picker.hasOpacity = false;
        Picker.previousValues = { r = r, g = g, b = b, };
        Picker:SetColorRGB(r, g, b);
        Picker:Show();
    end
    opened = pickedHex();

    -- Our windows would cover it
    Picker:SetFrameStrata("FULLSCREEN_DIALOG");
    Picker:SetClampedToScreen(true);
    Picker:Raise();

    local scale = self:GetEffectiveScale() / Picker:GetEffectiveScale();
    Picker:ClearAllPoints();
    Picker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", self:GetRight() * scale + PICKER_GAP, self:GetTop() * scale);
end

---@return nil
function ColorSwatch:closePicker()
    local Picker = ColorPickerFrame;

    if (self.pickerCallback and Picker:IsShown() and (Picker.swatchFunc == self.pickerCallback or Picker.func == self.pickerCallback)) then
        Picker:Hide();
    end

    self.pickerCallback = nil;
end

---@param Theme table
---@return nil
function ColorSwatch:applyStyle(Theme)
    local Style = Theme.ColorSwatch;

    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Surface:shape(Style.radius);
    end

    self.Surface:colors(UI:rgba(self.hex), self.isHovered and Style.ringHover or Style.ring);
end

---@return number, number
function ColorSwatch:naturalSize()
    local Style = UI:theme().ColorSwatch;

    return self.fixedWidth or Style.width, self.fixedHeight or Style.height;
end

--- A color the player can change with the game's color picker: UI.ColorSwatch(Parent):value("F48CBA"):onChange(fn)
---
---@param Parent Frame
---@return table
function UI.ColorSwatch(Parent)
    local Frame = CreateFrame("Button", nil, Parent);

    Frame.hex = "FFFFFF";
    Frame.hoverStyle = true;
    Frame.Surface = UI:surface(Frame, "sm");

    UI:adopt(Frame, Parent, ColorSwatch);
    UI:enableWidgetScripts(Frame);
    Frame:SetScript("OnClick", ColorSwatch.openPicker);
    Frame:SetScript("OnHide", ColorSwatch.closePicker);
    Frame:restyle();

    return Frame;
end
