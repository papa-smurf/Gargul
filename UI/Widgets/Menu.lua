---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

---@class UIMenu
local Menu = {};

---@return table
local function style()
    return UI:theme().Menu;
end

--[[ ENTRIES ]]

local Item = {};

---@param Theme table
---@return nil
function Item:applyStyle(Theme)
    local Style = Theme.Menu;

    -- Sizes only change with the theme, hovering only recolors
    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Surface.Fill.radiusKey = Style.itemRadius;
        self.Surface:apply();
        self:padding(0, Style.itemPaddingX):height(Style.itemHeight);
        self.tooltipOffset = -Style.tooltipGap;
    end

    self.Surface:colors(self.isHovered and Style.itemHover or Theme.color.clear);
end

---@param mouseButton string
---@return nil
function Item:handleMouseUp(mouseButton)
    if (mouseButton == "LeftButton" and self:IsMouseOver() and self.onClickHandler) then
        self.onClickHandler(self, mouseButton);
    end
end

---@param Owner table
---@return table
local function createItem(Owner)
    local Row = UI.Row(Owner.Body):gap("sm");

    UI:mix(Row, Item);
    Row.hoverStyle = true;

    -- The menu shares the tooltip strata and would cover a tooltip above the row, so it goes beside the menu
    Row.tooltipAnchor = "ANCHOR_LEFT";
    Row.tooltipWraps = true;
    Row.Surface = UI:surface(Row, "sm", { noRing = true, });
    Row:EnableMouse(true);
    UI:enableWidgetScripts(Row);
    Row:SetScript("OnMouseUp", Item.handleMouseUp);
    Row:restyle();

    return Row;
end

local Divider = {};

---@param Theme table
---@return nil
function Divider:applyStyle(Theme)
    local Style = Theme.Menu;

    self.Line:SetColorTexture(unpack(Style.divider));
    self:height(Style.dividerSpacing * 2 + 1);
end

--- Clicked text that closes the menu
---
---@param text string
---@param onClick function
---@return table
function Menu:item(text, onClick)
    local Row = createItem(self);

    Row.Label = UI.Text(Row):size(style().size):grow();
    Row.Label:text(text);
    Row:onClick(function ()
        self:Hide();
        onClick();
    end);

    return Row;
end

--- A checkbox that keeps the menu open, isChecked is read every time the menu opens
---
---@param text string
---@param isChecked function
---@param onChange function (checked)
---@return table
function Menu:check(text, isChecked, onChange)
    local Row = createItem(self);
    local Checkbox = UI.Checkbox(Row):text(text);
    Row.Checkbox = Checkbox;

    -- The row takes the clicks, so hovering the checkbox doesn't clear the row's hover
    Checkbox:EnableMouse(false);
    Checkbox:onChange(function (_, checked)
        onChange(checked);
    end);
    Row:onClick(function ()
        Checkbox:Click();
    end);
    Row:onEnter(function ()
        Checkbox.isHovered = true;
        Checkbox:restyle();
    end);
    Row:onLeave(function ()
        Checkbox.isHovered = false;
        Checkbox:restyle();
    end);

    self:onOpen(function ()
        Checkbox:checked(isChecked());
    end);

    return Row;
end

--- A row without hover effects for custom content
---
---@return table
function Menu:row()
    local Row = UI.Row(self.Body):gap("sm");

    Row.applyStyle = function (Target, Theme)
        Target:padding(0, Theme.Menu.itemPaddingX):height(Theme.Menu.itemHeight);
    end;
    Row:restyle();

    return Row;
end

--- A window scale slider (5% to 150%, steps of 5%). The window rescales while dragging, the menu is pinned
--- to the screen meanwhile so it doesn't move along with the window it hangs off.
---
---@param text string
---@param getScale function Returns the current scale as a fraction (1 = 100%)
---@param setScale function (scale) Saves and applies a scale as a fraction
---@return table
function Menu:scale(text, getScale, setScale)
    local Row = self:row();
    local isPinned = false;

    UI.Text(Row):text(text);
    local Slider = UI.Slider(Row):range(5, 150, 5):grow();

    Slider:onChange(function (_, percentage)
        if (not isPinned) then
            isPinned = true;

            local left, bottom = self:GetLeft(), self:GetBottom();
            if (left and bottom) then
                self:ClearAllPoints();
                self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom);
            end
        end

        setScale(percentage / 100);
    end);

    self:onOpen(function ()
        isPinned = false;
        Slider:value(math.floor((tonumber(getScale()) or 1) * 100 + .5));
    end);

    return Row;
end

--- The scale slider of a window with a scaleSetting
---
---@param Window table A UI.Window
---@return table
function Menu:windowScale(Window)
    return self:scale(L["Window Scale"], function ()
        return Window:savedScale();
    end, function (scale)
        Window:changeScale(scale);
    end);
end

---@param text string
---@return table
function Menu:label(text)
    local Row = self:row();

    UI.Text(Row):text(text):size(style().labelSize):color("muted");

    return Row;
end

---@return table
function Menu:divider()
    local Frame = CreateFrame("Frame", nil, self.Body);

    Frame.Line = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Line:SetHeight(1);
    Frame.Line:SetPoint("LEFT", Frame, "LEFT", 6, 0);
    Frame.Line:SetPoint("RIGHT", Frame, "RIGHT", -6, 0);
    UI:adopt(Frame, self.Body, Divider);
    Frame:restyle();

    return Frame;
end

--- Called every time the menu opens, e.g. to refresh custom rows
---
---@param handler function
---@return table
function Menu:onOpen(handler)
    table.insert(self.OpenHandlers, handler);

    return self;
end

--[[ SHOWING ]]

--- Open below Anchor (right edges lined up), or close when it's already open there
---
---@param Anchor Frame
---@return nil
function Menu:toggle(Anchor)
    if (self:IsShown() and self.Anchor == Anchor) then
        self:Hide();
        return;
    end

    self:open(Anchor);
end

---@param Anchor Frame
---@return nil
function Menu:open(Anchor)
    for _, handler in ipairs(self.OpenHandlers) do
        handler(self);
    end

    self.Anchor = Anchor;
    self:SetScale(Anchor:GetEffectiveScale() / UIParent:GetEffectiveScale());
    self:ClearAllPoints();
    self:SetPoint("TOPRIGHT", Anchor, "BOTTOMRIGHT", 0, -UI:space("xs"));

    self.Catcher:Show();

    self:Show();
    UI:flush();
end

--- Close along with whatever the menu hangs off, e.g. when its window closes
---
---@return nil
function Menu:followAnchor()
    if (not self.Anchor or not self.Anchor:IsVisible()) then
        self:Hide();
    end
end

---@param Theme table
---@return nil
function Menu:applyStyle(Theme)
    local Style = Theme.Menu;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);
    self.Body:padding(Style.padding);
    self.MinWidth:width(Style.minWidth);
end

--- A themed popup menu: UI.Menu():item(text, fn):check(text, isChecked, onChange):divider(), then :toggle(Button)
---
---@return table
function UI.Menu()
    local Frame = CreateFrame("Frame", nil, UIParent);

    -- Above every window: toplevel windows raise themselves when clicked and would cover a menu in their own strata
    Frame:Hide();
    Frame:SetFrameStrata("TOOLTIP");
    Frame:SetFrameLevel(10);
    Frame:EnableMouse(true);
    Frame:SetClampedToScreen(true);
    Frame.OpenHandlers = {};
    Frame.Surface = UI:surface(Frame, "card");

    Frame.Body = UI.Stack(Frame);
    Frame.Body:SetPoint("TOPLEFT");
    Frame.Body:onLayout(function (_, width, height)
        Frame:SetSize(width, height);
    end);

    -- Zero height, only keeps the menu from getting narrower than minWidth
    Frame.MinWidth = CreateFrame("Frame", nil, Frame.Body);
    UI:adopt(Frame.MinWidth, Frame.Body):height(0);

    -- Clicking anywhere outside the menu closes it
    Frame.Catcher = CreateFrame("Button", nil, UIParent);
    Frame.Catcher:Hide();
    Frame.Catcher:SetFrameStrata("TOOLTIP");
    Frame.Catcher:SetFrameLevel(0);
    Frame.Catcher:SetAllPoints(UIParent);
    Frame.Catcher:EnableMouse(true);
    Frame.Catcher:RegisterForClicks("AnyUp");
    Frame.Catcher:SetScript("OnClick", function ()
        Frame:Hide();
    end);

    Frame:SetScript("OnHide", function ()
        Frame.Catcher:Hide();
        Frame.Anchor = nil;
    end);

    UI:adopt(Frame, nil, Menu);
    Frame:SetScript("OnUpdate", Frame.followAnchor);
    Frame:restyle();

    return Frame;
end
