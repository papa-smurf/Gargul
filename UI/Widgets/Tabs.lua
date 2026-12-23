---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UITabs
local Tabs = {};

--- The tabs as an ordered list of { value = "all", text = "All", }, can be set again to change their text
---
---@param Options table
---@return table
function Tabs:options(Options)
    self.Options = Options or {};

    for index, Option in ipairs(self.Options) do
        local Button = self.Buttons[index];

        if (not Button) then
            Button = UI.Button(self):onClick(function ()
                self:choose(self.Options[index].value);
            end);
            self.Buttons[index] = Button;
        end

        Button:text(Option.text):grow(self.fills, 0):shown(true);
    end

    for index = #self.Options + 1, #self.Buttons do
        self.Buttons[index]:shown(false);
    end

    return self:refresh();
end

--- Make the tabs equally wide and fill the whole width
---
---@return table
function Tabs:fill()
    self.fills = true;

    return self:options(self.Options);
end

---@param value any
---@return table
function Tabs:value(value)
    self.selected = value;

    return self:refresh();
end

---@return any
function Tabs:getValue()
    return self.selected;
end

--- Called with (Tabs, value) when the player clicks a tab
---
---@param handler function|nil
---@return table
function Tabs:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

--- The button of one tab, e.g. to hide or disable it
---
---@param value any
---@return table|nil
function Tabs:tab(value)
    for index, Option in ipairs(self.Options) do
        if (Option.value == value) then
            return self.Buttons[index];
        end
    end
end

---@param enabled boolean All tabs at once, use tab(value) for one
---@return table
function Tabs:enabled(enabled)
    for _, Button in ipairs(self.Buttons) do
        Button:enabled(enabled);
    end

    return self;
end

---@param enabled boolean All tabs at once, use tab(value) for one
---@return table
function Tabs:enabled(enabled)
    for _, Button in ipairs(self.Buttons) do
        Button:enabled(enabled);
    end

    return self;
end

---@param value any
---@return nil
function Tabs:choose(value)
    self:value(value);

    if (self.onChangeHandler) then
        self.onChangeHandler(self, value);
    end
end

---@return table
function Tabs:refresh()
    for index, Option in ipairs(self.Options) do
        self.Buttons[index]:variant(Option.value == self.selected and "primary" or "default");
    end

    return self;
end

--- Buttons to switch between views or filters: UI.Tabs(Parent):options({ { value = 1, text = "All", }, }):value(1):onChange(fn)
---
---@param Parent Frame
---@return table
function UI.Tabs(Parent)
    local Frame = UI.Row(Parent):gap("xs");

    Frame.Options, Frame.Buttons = {}, {};
    Frame.fills = false;

    return UI:mix(Frame, Tabs);
end
