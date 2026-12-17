---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIHelp
local Help = {};

---@param Theme table
---@return nil
function Help:applyStyle(Theme)
    local Style = Theme.Help;
    local State = self.isHovered and Style.hover or Style.normal;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(State.fill, State.ring);
    UI:applyFont(self.Label, "bold", Style.textSize);
    self.Label:SetTextColor(unpack(State.text));
end

---@return number, number
function Help:naturalSize()
    local size = UI:theme().Help.size;

    return self.fixedWidth or size, self.fixedHeight or size;
end

--- A small "?" badge that explains something on hover: UI.Help(Parent):tooltip("What this does")
---
---@param Parent Frame
---@return table
function UI.Help(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.hoverStyle = true;
    Frame.Surface = UI:surface(Frame, "md");
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetPoint("CENTER", Frame, "CENTER", 0, 0);

    UI:adopt(Frame, Parent, Help);
    Frame:EnableMouse(true);
    UI:enableWidgetScripts(Frame);
    Frame:restyle();

    -- A font string needs its font before it takes text
    Frame.Label:SetText("?");

    return Frame;
end
