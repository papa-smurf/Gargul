---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;

--[[ SETTING ROWS

    Turns a setting definition into a row: label and description on the left, the control on the right.
    Definitions (see Interface/Settings/Pages/*.lua):

    {
        id = "GDKP.showBidWindow",  -- The setting key, or a unique name for buttons and custom rows
        type = "checkbox",          -- checkbox, slider, select, number, text, sound, color, theme, button, info or custom
        label = L["..."],
        description = L["..."],     -- Optional
        icon = "Interface/...",     -- Optional, a texture in front of the label
        keywords = L["..."],        -- Optional, extra words the search should find it by
        parent = "GDKP.x",          -- Optional, only shown while that checkbox is on
        showIf = function () end,   -- Optional, only shown while this returns true
        invert = true,              -- Checkbox that shows the opposite of the stored value
        reload = true,              -- Changing it needs a /reload
        onChange = function (value) end,
        get = function () end, set = function (value) end, -- Instead of reading and writing id
        default = any,              -- Instead of the default from DefaultSettings
        noReset = true,             -- No reset button

        min, max, step, format = function (value) end, saveOnRelease = true, -- slider
        options = function () return { { value, text, }, } end,              -- select
        multiple = L["Nothing picked"],                                      -- select: pick several, the value is a set
        dynamicOptions = true,                                               -- select: read options again on every refresh
        display = function (value) return text or nil end,                   -- select: describes values that aren't an option
        min, max, integer = true,                                            -- number
        parse = function (text) return value or nil end,                     -- number and text: nil is invalid (red)
        display = function (value) return text end,                          -- number: how the saved value is shown
        width = number,                                                      -- number and text: other than the default
        glow = true,                                                         -- color ("RRGGBB"): the icon glows in it, like highlighted loot
        buttonText, action = function () end, confirm = L["..."],            -- button
                                                                             -- info: only label and description
        below = function (Parent, Row) end,                                  -- Any type with a control: extra widgets below it, extend Row.fill to fill them
        build = function (Parent, Row) return Widget; end,                   -- custom, full width below the label
        watch = { "PackMule.Profiles", },                                    -- custom: also refresh when these keys (or keys in them) change
        stores = "GDKP.SettingsPerItem",                                     -- custom: the setting it saves to, for sharing a page
    }
]]

---@class SettingsRows
local Rows = {};
SettingsWindow.Rows = Rows;

--[[ SLIDER TEXTS ]]

Rows.Format = {};

---@param value number
---@return string
function Rows.Format.seconds(value)
    return L["%ss"]:format(value);
end

---@param value number
---@return string
function Rows.Format.minutes(value)
    return L["%sm"]:format(value);
end

---@param value number
---@return string
function Rows.Format.secondsOrOff(value)
    return value == 0 and L["Off"] or Rows.Format.seconds(value);
end

---@param value number
---@return string
function Rows.Format.percentage(value)
    return ("%d%%"):format(math.floor(value * 100 + .5));
end

--- For values that are already 0 to 100
---
---@param value number
---@return string
function Rows.Format.percent(value)
    return ("%d%%"):format(value);
end

--[[ OPTIONS ]]

Rows.Options = {};

--- Item qualities in their own color, for select options
---
---@param first? number Defaults to poor
---@param last? number Defaults to legendary
---@return table
function Rows.Options.quality(first, last)
    local Options = {};
    local Colors = GL.Data.Constants.ItemQualityColors;

    for quality = first or 0, last or 5 do
        table.insert(Options, {
            value = quality,
            text = ("|c00%s%s|r"):format(Colors[quality].hex, _G["ITEM_QUALITY" .. quality .. "_DESC"] or Colors[quality].description),
        });
    end

    return Options;
end

--[[ VALUES ]]

---@param Setting table
---@return boolean
function Rows:hasValue(Setting)
    return Setting.type ~= "button" and Setting.type ~= "custom" and Setting.type ~= "info";
end

--- Sets (multiple selects) and lists compare by content
---
---@param left any
---@param right any
---@return boolean
local function sameValue(left, right)
    if (type(left) ~= "table" or type(right) ~= "table") then
        if (type(left) == "number" or type(right) == "number") then
            return tonumber(left) == tonumber(right);
        end

        return left == right;
    end

    for key, value in pairs(left) do
        if (not sameValue(value, right[key])) then
            return false;
        end
    end

    for key in pairs(right) do
        if (left[key] == nil) then
            return false;
        end
    end

    return true;
end

---@param left any
---@param right any
---@return boolean
function Rows:sameValue(left, right)
    return sameValue(left, right);
end

---@param Setting table
---@return any
function Rows:value(Setting)
    local value;

    if (Setting.get) then
        value = Setting.get();
    else
        value = Settings:get(Setting.id);
    end

    if (Setting.invert) then
        return not value;
    end

    return value;
end

---@param Setting table
---@return any
function Rows:default(Setting)
    local value = Setting.default;

    if (value == nil) then
        value = GL:tableGet(Settings.Defaults, Setting.id);
    end

    if (Setting.invert) then
        return not value;
    end

    return value;
end

---@param Setting table
---@return boolean
function Rows:isDefault(Setting)
    if (Setting.noReset or not self:hasValue(Setting)) then
        return true;
    end

    local value, default = self:value(Setting), self:default(Setting);

    if (Setting.type == "checkbox") then
        return (value and true or false) == (default and true or false);
    end

    if (default == nil) then
        return true;
    end

    return sameValue(value, default);
end

---@param Setting table
---@param value any
---@return nil
function Rows:save(Setting, value)
    local stored = value;

    if (Setting.invert) then
        stored = not value;
    end

    if (Setting.set) then
        Setting.set(stored);
    else
        Settings:set(Setting.id, stored);
    end

    if (Setting.onChange) then
        Setting.onChange(value);
    end

    if (Setting.reload) then
        SettingsWindow:needsReload();
    end

    SettingsWindow:settingChanged(Setting);
end

---@param Setting table
---@return nil
function Rows:reset(Setting)
    if (self:isDefault(Setting)) then
        return;
    end

    local default = self:default(Setting);

    -- Never hand out the defaults table itself, edits would change the defaults
    if (type(default) == "table") then
        default = GL:cloneTable(default);
    end

    self:save(Setting, default);
end

--- Whether the parent (and its parents) are on and showIf agrees
---
---@param Setting table
---@return boolean
function Rows:isAvailable(Setting)
    if (Setting.showIf and not Setting.showIf()) then
        return false;
    end

    if (not Setting.parent) then
        return true;
    end

    local Parent = SettingsWindow:findSetting(Setting.parent);

    return not Parent or (self:value(Parent) and self:isAvailable(Parent)) and true or false;
end

--- The setting itself, or the closest parent you can see while it's hidden
---
---@param Setting table
---@return table
function Rows:reachable(Setting)
    while (Setting.parent and not self:isAvailable(Setting)) do
        local Parent = SettingsWindow:findSetting(Setting.parent);

        if (not Parent) then
            break;
        end

        Setting = Parent;
    end

    return Setting;
end

---@param Setting table
---@param value any
---@return string
function Rows:describeValue(Setting, value)
    if (Setting.type == "checkbox") then
        return value and L["On"] or L["Off"];
    end

    if (Setting.type == "slider" and Setting.format) then
        return Setting.format(value);
    end

    if (Setting.type == "select" and Setting.multiple) then
        local Picked = {};

        for _, Option in ipairs(self:options(Setting)) do
            if (type(value) == "table" and value[Option.value]) then
                table.insert(Picked, Option.text);
            end
        end

        return #Picked > 0 and table.concat(Picked, ", ") or Setting.multiple;
    end

    if (Setting.type == "number" and Setting.display) then
        return Setting.display(value);
    end

    if (Setting.type == "color" and UI:savedColor(value)) then
        return ("|cFF%s#%s|r"):format(value, value);
    end

    if (Setting.type == "select" or Setting.type == "sound") then
        for _, Option in ipairs(self:options(Setting)) do
            if (Option.value == value) then
                return Option.text;
            end
        end
    end

    if (Setting.type == "select" and Setting.display) then
        return Setting.display(value) or tostring(value);
    end

    return tostring(value);
end

---@param Setting table
---@return table
function Rows:options(Setting)
    if (Setting.type == "sound") then
        local Options = {};

        for _, name in ipairs(LibStub("LibSharedMedia-3.0"):List("sound")) do
            table.insert(Options, { value = name, text = name, });
        end

        return Options;
    end

    return Setting.options and Setting.options() or {};
end

--[[ CONTROLS ]]

local Controls = {};

---@param Row table
---@param Setting table
---@return table
function Controls.checkbox(Row, Setting)
    local Checkbox = UI.Checkbox(Row.Line):onChange(function (_, checked)
        Rows:save(Setting, checked);
    end);

    Row.fill = function ()
        Checkbox:checked(Rows:value(Setting) and true or false);
    end;

    -- Clicking the label toggles it too
    Row.Info:EnableMouse(true);
    Row.Info:SetScript("OnMouseUp", function ()
        Checkbox:checked(not Checkbox:isChecked());
        Rows:save(Setting, Checkbox:isChecked());
    end);

    return Checkbox;
end

---@param Row table
---@param Setting table
---@return table
function Controls.slider(Row, Setting)
    local Slider = UI.Slider(Row.Line)
        :width(UI:theme().Settings.sliderWidth)
        :range(Setting.min, Setting.max, Setting.step or 1)
        :format(Setting.format);

    Slider:onChange(function (_, value)
        if (not Setting.saveOnRelease) then
            Rows:save(Setting, value);
        end
    end);
    Slider:onRelease(function (_, value)
        if (Setting.saveOnRelease) then
            Rows:save(Setting, value);
        end
    end);

    Row.fill = function ()
        if (not Slider.isDragging) then
            Slider:value(tonumber(Rows:value(Setting)) or Setting.min);
        end
    end;

    return Slider;
end

---@param Row table
---@param Setting table
---@return table
function Controls.select(Row, Setting)
    local Select = UI.Select(Row.Line):width(Setting.width or UI:theme().Settings.controlWidth);

    if (Setting.multiple) then
        Select:multiple(Setting.multiple);
    end

    Select:options(Rows:options(Setting));
    Select:onChange(function (_, value)
        Rows:save(Setting, value);
    end);

    Row.fill = function ()
        -- Options can depend on the game (guild ranks), set them again when they change
        if (Setting.dynamicOptions) then
            Select:options(Rows:options(Setting));
        end

        Select:value(Rows:value(Setting));
    end;

    return Select;
end

---@param Row table
---@param Setting table
---@return table
function Controls.sound(Row, Setting)
    local LSM = LibStub("LibSharedMedia-3.0");
    local Wrapper = UI.Row(Row.Line):gap("xs");

    local Select = UI.Select(Wrapper):width(UI:theme().Settings.controlWidth):options(Rows:options(Setting));
    Select:onChange(function (_, value)
        Rows:save(Setting, value);
        GL:playSound(LSM:Fetch("sound", value));
    end);

    UI.Button(Wrapper):text(L["Play"]):onClick(function ()
        GL:playSound(LSM:Fetch("sound", Rows:value(Setting)));
    end);

    Row.fill = function ()
        Select:value(Rows:value(Setting));
    end;

    return Wrapper;
end

--- Saves while typing as long as the text is valid, puts the saved value back when leaving the box
---
---@param Row table
---@param Setting table
---@return table
function Controls.number(Row, Setting)
    local Input = UI.Input(Row.Line):width(Setting.width or UI:theme().Settings.numberWidth);

    local function parse(text)
        if (Setting.parse) then
            return Setting.parse(strtrim(text or ""));
        end

        local value = tonumber(strtrim(text or ""));

        if (not value
            or (Setting.min and value < Setting.min)
            or (Setting.max and value > Setting.max)
            or (Setting.integer and value ~= math.floor(value))
        ) then
            return nil;
        end

        return value;
    end

    Input:onChange(function (_, text)
        local value = parse(text);

        Input:invalid(value == nil and strtrim(text or "") ~= "");

        if (value ~= nil) then
            Rows:save(Setting, value);
        end
    end);
    Input:onBlur(function ()
        Input:invalid(false);
        Row.fill();
    end);
    Input:onSubmit(function ()
        Input:clearFocus();
    end);

    Row.fill = function ()
        if (not Input.hasFocus) then
            local value = Rows:value(Setting);

            if (Setting.display) then
                Input:text(value ~= nil and Setting.display(value) or "");
            else
                Input:text(value ~= nil and tostring(value) or "");
            end
        end
    end;

    return Input;
end

---@param Row table
---@param Setting table
---@return table
function Controls.text(Row, Setting)
    local Input = UI.Input(Row.Line):width(Setting.width or UI:theme().Settings.controlWidth);

    Input:onChange(function (_, text)
        local value = text;

        if (Setting.parse) then
            value = Setting.parse(text);
        end

        Input:invalid(value == nil);

        if (value ~= nil) then
            Rows:save(Setting, value);
        end
    end);
    Input:onBlur(function ()
        Input:invalid(false);
        Row.fill();
    end);
    Input:onSubmit(function ()
        Input:clearFocus();
    end);

    Row.fill = function ()
        if (not Input.hasFocus) then
            Input:text(Rows:value(Setting) or "");
        end
    end;

    return Input;
end

---@param Row table
---@param Setting table
---@return table
function Controls.color(Row, Setting)
    local Swatch = UI.ColorSwatch(Row.Line):tooltip(L["Click to change the color"]):onChange(function (_, hex)
        Rows:save(Setting, hex);
    end);

    Row.fill = function ()
        local hex = Rows:value(Setting);

        if (not UI:savedColor(hex)) then
            hex = Rows:default(Setting);
        end

        Swatch:value(hex);

        if (Setting.glow) then
            GL:startHighlight(Row.Icon, UI:rgba(hex));
        end
    end;

    return Swatch;
end

--- The preview tiles of the quick start guide, full width below the label
---
---@param Row table
---@param Setting table
---@return table
function Controls.theme(Row, Setting)
    local Locale = GL.Interface.Locale; ---@type LocaleInterface
    local Tiles = Locale:buildThemeTiles(Row, function (name)
        Rows:save(Setting, name);
    end);

    Row.fill = function ()
        Locale:refreshThemeTiles(Tiles);
    end;

    return Tiles;
end

---@param Row table
---@param Setting table
---@return table
function Controls.button(Row, Setting)
    local function run()
        if (not Setting.confirm) then
            Setting.action();
            return;
        end

        GL.Interface.Dialogs.PopupDialog:open({
            question = Setting.confirm,
            OnYes = Setting.action,
        });
    end

    local Button = UI.Button(Row.Line):text(Setting.buttonText or Setting.label);
    Row:clickable(Button, run);

    return Button;
end

--[[ ROW ]]

-- The highlight and hover color stick out a bit, the text stays lined up with the card's title
local ROW_INSETS = { left = -6, right = -6, top = -4, bottom = -4, };

---@class SettingsRow
local Row = {};

--- Read the setting again and show or hide what depends on it
---
---@return nil
function Row:refresh()
    local Setting = self.Setting;
    local available = Rows:isAvailable(Setting);

    if (self.inSearch) then
        local Parent = not available and Setting.parent and SettingsWindow:findSetting(Setting.parent);

        self.Hint:text(Parent and L["Turn on \"%s\" to use this"]:format(Parent.label) or "");
        self.Hint:shown(Parent and true or false);
    else
        self:shown(available);
    end

    if (self.fill) then
        self.fill();
    end

    if (self.ResetButton) then
        self.ResetButton:shown(not Rows:isDefault(Setting));
    end
end

--- Briefly light up the row, e.g. after jumping to it from the search
---
---@return nil
function Row:highlight()
    local Style = UI:theme().Settings;
    local startedAt = GetTime();
    local r, g, b, a = unpack(Style.highlight);

    self.Highlight:shown(true);
    self:SetScript("OnUpdate", function ()
        local progress = (GetTime() - startedAt) / Style.highlightDuration;

        if (progress >= 1) then
            self.Highlight:shown(false);
            self:SetScript("OnUpdate", nil);
            return;
        end

        self.Highlight:colors({ r, g, b, a * (1 - progress * progress), });
    end);
end

--- Rows that only hold a call to action: clicking anywhere on the row does what the button does
---
---@param Button table
---@param onClick function
---@return nil
function Row:clickable(Button, onClick)
    -- The row takes the clicks, so hovering the button doesn't clear the row's hover
    Button:EnableMouse(false);

    local function hoverButton()
        Button.isHovered = self.isHovered;
        Button:restyle();
    end

    self.hoverStyle = true;
    UI:rowBackground(self, nil, ROW_INSETS);
    self:EnableMouse(true);
    UI:enableWidgetScripts(self);
    self:onEnter(hoverButton);
    self:onLeave(hoverButton);
    self:SetScript("OnMouseUp", function (_, mouseButton)
        if (mouseButton == "LeftButton" and self:IsMouseOver()) then
            onClick();
        end
    end);
    self:SetScript("OnHide", function ()
        if (self.isHovered) then
            self:dispatchLeave();
        end
    end);
end

---@param Theme table
---@return nil
function Row:applyStyle(Theme)
    local Style = Theme.Settings;

    -- Sizes only change with the theme, hovering only recolors
    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Label:size(Style.labelSize):color(Style.labelColor);
        self.Description:size(Style.descriptionSize):color(Style.descriptionColor);
        self.Highlight:apply();

        if (self.ResetButton) then
            self.ResetButton:variant(Style.resetVariant);
        end
    end

    if (self.Background) then
        UI:styleRow(self);
    end
end

--- A row for one setting
---
---@param Parent table A container
---@param Setting table
---@param Options? table inSearch: always shown (a hint says what turns it on), custom rows open their page when clicked
---@return table
function Rows:build(Parent, Setting, Options)
    Options = Options or {};

    local Frame = UI.Stack(Parent):gap("xs");
    UI:mix(Frame, Row);
    Frame.Setting = Setting;
    Frame.inSearch = Options.inSearch;
    Frame.Highlight = UI:surface(Frame, "sm", {
        noRing = true,
        subLevel = 0,
        Insets = ROW_INSETS,
    });
    Frame.Highlight:shown(false);

    local Line = UI.Row(Frame):gap("lg");
    Frame.Line = Line;

    if (Setting.icon) then
        local iconSize = UI:theme().Settings[Setting.glow and "glowIconSize" or "iconSize"];
        Frame.Icon = UI.ItemIcon(Line):size(iconSize, iconSize):texture(Setting.icon);
    end

    local Info = UI.Stack(Line):gap("xxs"):grow();
    Frame.Info = Info;

    Frame.Label = UI.Text(Info):text(Setting.label):font("bold"):fitHeight();
    Frame.Description = UI.Text(Info):text(Setting.description or ""):fitHeight();
    Frame.Description:shown(not GL:empty(Setting.description));

    if (self:hasValue(Setting) and Settings:isShared(Setting.id)) then
        Frame.Shared = UI.Text(Info):text(L["Same in every settings profile"]):size("sm"):themeColor("Settings", "sharedColor"):fitHeight();
    end

    Frame.Hint = UI.Text(Info):size("sm"):color("accent"):fitHeight();
    Frame.Hint:shown(false);

    if (self:hasValue(Setting) and not Setting.noReset) then
        local resetSize = UI:theme().Settings.resetSize;

        Frame.ResetButton = UI.Button(Line):glyph("undo"):size(resetSize, resetSize):onClick(function ()
            self:reset(Setting);
        end):tooltip(function (Owner)
            UI:showTooltip(Owner, {
                L["Reset"],
                L["Back to the default: %s"]:format(self:describeValue(Setting, self:default(Setting))),
            });
        end);
    end

    if (Setting.type == "custom") then
        if (Options.inSearch) then
            Frame:clickable(UI.Button(Line):text(L["Open"]), function ()
                SettingsWindow:showSetting(Setting.id);
            end);
        else
            Frame.Custom = Setting.build(Frame, Frame);
        end
    elseif (Controls[Setting.type]) then
        Frame.Control = Controls[Setting.type](Frame, Setting);

        if (Setting.below) then
            Setting.below(Frame, Frame);
        end
    end

    Frame:restyle();
    Frame:refresh();

    return Frame;
end
