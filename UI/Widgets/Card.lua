---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UICard
local Card = {};

---@param Theme table
---@return nil
function Card:applyStyle(Theme)
    local Style = Theme.Card;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);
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
