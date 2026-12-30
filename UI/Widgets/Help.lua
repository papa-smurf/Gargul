---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIHelp
local Help = {};

---@return nil
function Help:refreshFont()
    if (UI:refreshFont(self.Label)) then
        self.Label:SetText("?");
    end
end

--- A picture instead of our own "?" badge, lit up while hovered
---
---@param icon string|nil
---@param Coords table|nil
---@return nil
function Help:showIcon(icon, Coords)
    self.Surface:shown(not icon);
    self.Label:SetShown(not icon);

    if (icon and not self.Icon) then
        self.Icon = self:CreateTexture(nil, "ARTWORK");
        self.Icon:SetAllPoints(self);
        self.Glow = self:CreateTexture(nil, "OVERLAY");
        self.Glow:SetAllPoints(self);
        self.Glow:SetBlendMode("ADD");
        self.Glow:SetAlpha(.3);
    end

    if (not self.Icon) then
        return;
    end

    self.Icon:SetShown(icon ~= nil);
    self.Glow:SetShown(icon ~= nil and self.isHovered or false);

    if (icon) then
        for _, Texture in ipairs({ self.Icon, self.Glow, }) do
            Texture:SetTexture(icon);
            Texture:SetTexCoord(unpack(Coords or { 0, 1, 0, 1, }));
        end
    end
end

---@param Theme table
---@return nil
function Help:applyStyle(Theme)
    local Style = Theme.Help;
    local State = self.isHovered and Style.hover or Style.normal;

    self:showIcon(Style.icon, Style.iconCoords);

    if (not Style.icon) then
        self.Surface:colors(State.fill, State.ring);
        self.Label:SetTextColor(unpack(State.text));
    end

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

--- A small "?" badge (or the theme's own icon) that explains something on hover: UI.Help(Parent):tooltip("What this does")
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
