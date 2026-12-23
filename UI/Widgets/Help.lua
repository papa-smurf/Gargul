---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIHelp
local Help = {};

--- After a cold start the "?" can stay blank in its new font until the font is switched away and back
---
---@return nil
function Help:refreshFont()
    local face, size, flags = self.Label:GetFont();

    if (not face) then
        return;
    end

    self.Label:SetFont(STANDARD_TEXT_FONT, size, "");
    self.Label:SetFont(face, size, flags or "");
    self.Label:SetText("?");
end

---@param Theme table
---@return nil
function Help:applyStyle(Theme)
    local Style = Theme.Help;
    local State = self.isHovered and Style.hover or Style.normal;

    self.Surface:colors(State.fill, State.ring);
    self.Label:SetTextColor(unpack(State.text));

    -- Textures and fonts only change with the theme, hovering only recolors
    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Surface:shape(Style.radius, Style.texture);
        -- Regular: bold at this size stayed blank after a cold start on Obsidian
        UI:applyFont(self.Label, "regular", Style.textSize);
        self:refreshFont();
    end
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
    -- Sized by the badge, not by measuring the "?": a font that's still loading measures zero wide and never draws
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetAllPoints(Frame);
    Frame.Label:SetJustifyH("CENTER");
    Frame.Label:SetJustifyV("MIDDLE");
    Frame.Label:SetWordWrap(false);

    UI:adopt(Frame, Parent, Help);
    Frame:EnableMouse(true);
    UI:enableWidgetScripts(Frame);
    Frame:restyle();

    -- The immediate refresh isn't always enough after a cold start
    Frame:HookScript("OnShow", function ()
        if (Frame.fontRefreshedOnShow) then
            return;
        end

        Frame.fontRefreshedOnShow = true;
        C_Timer.After(0, function ()
            Frame:refreshFont();
        end);
    end);

    return Frame;
end

--- A muted label above a form field, with a "?" that explains it when help is given
---
---@param Parent table
---@param text string
---@param help? string|table|function Tooltip content
---@return table The row holding the label
function UI.FieldLabel(Parent, text, help)
    local Row = UI.Row(Parent):gap("sm");
    UI.Text(Row):text(text):size("sm"):color("muted");

    if (help) then
        UI.Help(Row):tooltip(help);
    end

    return Row;
end
