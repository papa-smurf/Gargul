---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIAlert
local Alert = {};

--- A texture path or file ID, nil uses the theme's Alert icon
---
---@param path? string|number
---@return table
function Alert:icon(path)
    self.iconPath = path;

    return self:restyle();
end

---@param value? string
---@return table
function Alert:title(value)
    self.Title:text(value);

    return self;
end

---@param value? string
---@return table
function Alert:message(value)
    self.Message:text(value):shown(not GL:empty(value));

    return self;
end

--- What clicking the alert does, e.g. "Click to copy"
---
---@param value? string
---@return table
function Alert:hint(value)
    self.Hint:text(value):shown(not GL:empty(value));

    return self;
end

---@param enabled boolean
---@return table
function Alert:highlight(enabled)
    self.isHighlighted = enabled;
    self:applyRing(UI:theme().Alert);

    return self;
end

---@param Style table
---@return nil
function Alert:applyRing(Style)
    self.Surface:colors(Style.fill, self.isHighlighted and Style.hoverRing or Style.ring);
end

---@param Theme table
---@return nil
function Alert:applyStyle(Theme)
    local Style = Theme.Alert;
    local padding, gap = UI:space(Style.padding), UI:space(Style.gap);

    self.Surface:shape(Style.radius, Style.texture);
    self:applyRing(Style);

    self.Body:width(Style.width):padding(Style.padding):gap(Style.gap);
    self.Texts:width(Style.width - padding * 2 - Style.iconSize - gap):gap(Style.textGap);

    self.Icon:size(Style.iconSize, Style.iconSize);
    self.Icon.Surface:shape(Style.iconRadius);
    self.Icon.Surface:colors(Style.iconFill, Style.iconRing);
    self.Icon.Texture:SetTexture(self.iconPath or Style.icon);
    self.Icon.Texture:ClearAllPoints();
    self.Icon.Texture:SetPoint("TOPLEFT", self.Icon, "TOPLEFT", Style.iconInset, -Style.iconInset);
    self.Icon.Texture:SetPoint("BOTTOMRIGHT", self.Icon, "BOTTOMRIGHT", -Style.iconInset, Style.iconInset);
    UI:maskIcon(self.Icon, self.Icon.Texture);

    self.Title:size(Style.titleSize):color(Style.title);
    self.Message:size(Style.messageSize):color(Style.message);
    self.Hint:size(Style.hintSize):color(Style.hint);
end

--- The themed content of a game alert frame (icon, title, message, hint), see Interface/Alerts.lua.
--- It fills Parent and sizes Parent to fit, the game's alert system handles placement, fading and clicks.
---
---@param Parent Frame
---@return table
function UI.Alert(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame:SetAllPoints(Parent);
    Frame.Surface = UI:surface(Frame, "card");

    Frame.Body = UI.Row(Frame);
    Frame.Body:SetPoint("TOPLEFT", Frame, "TOPLEFT");

    local Icon = CreateFrame("Frame", nil, Frame.Body);
    -- The ring goes on top: pixel rounding can push the icon over a ring that sits underneath
    Icon.Surface = UI:surface(Icon, "md", { ringLayer = "OVERLAY", });
    Icon.Texture = Icon:CreateTexture(nil, "ARTWORK");
    UI:adopt(Icon, Frame.Body);
    Frame.Icon = Icon;

    Frame.Texts = UI.Stack(Frame.Body);
    Frame.Title = UI.Text(Frame.Texts):font("bold"):fitHeight();
    Frame.Message = UI.Text(Frame.Texts):fitHeight():shown(false);
    Frame.Hint = UI.Text(Frame.Texts):font("bold"):fitHeight():shown(false);

    UI:adopt(Frame, nil, Alert);

    Frame.Body:onLayout(function (_, width, height)
        Parent:SetSize(width, height);
    end);

    Frame:restyle();

    return Frame;
end
