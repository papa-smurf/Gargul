---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UICard
local Card = {};

--- Another color from the theme's Card styles, e.g. danger for a warning. nil for the normal one
---
---@param name? string
---@return table
function Card:variant(name)
    self.variantName = name;

    return self:restyle();
end

---@param Theme table
---@return nil
function Card:applyStyle(Theme)
    local Style = Theme.Card;
    local Colors = Style[self.variantName] or Style;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Colors.fill, Colors.ring);
end

--- A row (or stack) container on a subtle rounded surface: UI.Card(Parent):padding("md"):gap("md")
---
---@param Parent Frame
---@param direction? string horizontal (default) or vertical
---@return table
function UI.Card(Parent, direction)
    local Frame = direction == "vertical" and UI.Stack(Parent) or UI.Row(Parent);

    Frame.Surface = UI:surface(Frame, "card");
    UI:mix(Frame, Card);
    Frame:restyle();

    return Frame;
end
