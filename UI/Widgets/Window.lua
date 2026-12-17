---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIWindow
local Window = {};

---@param text string
---@return table
function Window:title(text)
    self.Title:text(text);

    return self;
end

--- Title bar icon, nil falls back to the theme's icon
---
---@param texture string|number|nil
---@return table
function Window:icon(texture)
    self.iconTexture = texture;
    self.Icon.Logo:SetTexture(texture or UI:theme().Window.icon);

    return self;
end

--- Width of the regular and the compact (minimized) view
---
---@param width number
---@param compactWidth? number
---@return table
function Window:width(width, compactWidth)
    self.normalWidth = width;
    self.compactWidth = compactWidth or width;
    self:applyWidth();

    return self;
end

---@param minimizable boolean
---@return table
function Window:minimizable(minimizable)
    self.Minimize:shown(minimizable);

    return self;
end

--- Switch between the regular view and the compact view without title bar
---
---@param compact boolean
---@return table
function Window:compact(compact)
    compact = compact and true or false;

    if (self.isCompact == compact) then
        return self;
    end

    self.isCompact = compact;
    self.TitleBar:SetShown(not compact);
    self:applyWidth();
    self:restyle();

    if (self.onCompactHandler) then
        self.onCompactHandler(self, compact);
    end

    self.Body:invalidate();
    UI:flush();

    return self;
end

--- Called with (Window, isCompact) when the view changes
---
---@param handler function|nil
---@return table
function Window:onCompact(handler)
    self.onCompactHandler = handler;

    return self;
end

--- Replaces the default close behavior (hiding the window)
---
---@param handler function|nil
---@return table
function Window:onClose(handler)
    self.onCloseHandler = handler;

    return self;
end

---@return nil
function Window:close()
    if (self.onCloseHandler) then
        self.onCloseHandler(self);
        return;
    end

    self:Hide();
end

---@param enable boolean
---@return table
function Window:closeOnRightClick(enable)
    self.closesOnRightClick = enable;

    return self;
end

--- Let another frame (e.g. an icon covering part of the window) move the window too
---
---@param Handle Frame
---@return table
function Window:dragHandle(Handle)
    local Owner = self;

    Handle:EnableMouse(true);
    Handle:RegisterForDrag("LeftButton");
    Handle:SetScript("OnDragStart", function ()
        Owner:StartMoving();
    end);
    Handle:SetScript("OnDragStop", function ()
        Owner:StopMovingOrSizing();
        UI:savePosition(Owner, Owner.identifier);
    end);
    Handle:HookScript("OnMouseUp", function (_, mouseButton)
        if (mouseButton == "RightButton" and Owner.closesOnRightClick) then
            Owner:close();
        end
    end);

    return self;
end

--- Change the scale without moving the top right corner, e.g. a scale button stays under the mouse
---
---@param scale number
---@return table
function Window:rescale(scale)
    local right, top, oldScale = self:GetRight(), self:GetTop(), self:GetScale();

    self:SetScale(scale);

    if (right and top) then
        self:ClearAllPoints();
        self:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right * oldScale / scale, top * oldScale / scale);
        UI:savePosition(self, self.identifier);
    end

    return self;
end

---@return nil
function Window:applyWidth()
    local width = self.isCompact and self.compactWidth or self.normalWidth;

    if (width) then
        self.fixedWidth = width;
        self:SetWidth(width);
        self.Body:width(width - UI:theme().Window.inset * 2);
    end
end

---@param bodyHeight number
---@return nil
function Window:fitToBody(bodyHeight)
    local Style = UI:theme().Window;
    local top = self.isCompact and Style.inset or Style.titleHeight;

    UI:pinTopLeft(self);
    self:SetHeight(top + bodyHeight + Style.inset);
end

---@param Theme table
---@return nil
function Window:applyStyle(Theme)
    local Style = Theme.Window;
    local titleHeight, inset = Style.titleHeight, Style.inset;

    for i, Shadow in ipairs(self.Shadows) do
        local Layer = Style.shadow[i];

        Shadow:shown(Layer ~= nil);

        if (Layer) then
            local spread = Layer[1];
            Shadow.radiusKey = Style.radius;
            Shadow.Insets = { left = -spread, right = -spread, top = -spread + Style.shadowOffset, bottom = -spread - Style.shadowOffset, };
            Shadow:apply();
            Shadow:color({ 0, 0, 0, Layer[2], });
        end
    end

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);

    self.TitleBar:ClearAllPoints();
    self.TitleBar:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -inset);
    self.TitleBar:SetPoint("TOPRIGHT", self, "TOPRIGHT", -inset, -inset);
    self.TitleBar:SetHeight(titleHeight - inset);
    self.TitleBar.Divider:SetColorTexture(unpack(Style.divider));
    self.Icon.Surface:apply();
    self.Icon.Surface:colors(Style.iconFill, Style.iconRing);
    self.Icon.Logo:SetTexture(self.iconTexture or Style.icon);
    self.Icon.Logo:ClearAllPoints();
    self.Icon.Logo:SetPoint("TOPLEFT", self.Icon, "TOPLEFT", Style.iconInset, -Style.iconInset);
    self.Icon.Logo:SetPoint("BOTTOMRIGHT", self.Icon, "BOTTOMRIGHT", -Style.iconInset, Style.iconInset);
    UI:maskIcon(self.Icon, self.Icon.Logo);
    self.Title:size(Style.titleSize):color(Style.titleColor);

    self.Body:ClearAllPoints();
    self.Body:SetPoint("TOPLEFT", self, "TOPLEFT", inset, self.isCompact and -inset or -titleHeight);
    self:applyWidth();
    self.Body:padding(self.isCompact and Style.compactPadding or Style.padding);
    self.Body:gap(self.isCompact and Style.compactGap or Style.gap);
end

---@param mouseButton string
---@return nil
local function handleMouseUp(self, mouseButton)
    if (mouseButton == "RightButton" and self.closesOnRightClick) then
        self:close();
    end
end

---@return nil
local function handleDragStop(self)
    self:StopMovingOrSizing();
    UI:savePosition(self, self.identifier);
end

--- A movable, themed window that sizes itself to its content. Add widgets to Window.Body.
---
---@param identifier string Used to remember the position
---@param globalName? string
---@return table
function UI.Window(identifier, globalName)
    local Frame = CreateFrame("Frame", globalName, UIParent);

    Frame:Hide();
    Frame.identifier = identifier;
    Frame.isCompact = false;
    Frame:SetFrameStrata("FULLSCREEN_DIALOG");
    Frame:SetToplevel(true);
    Frame:SetClampedToScreen(true);
    Frame:SetMovable(true);
    Frame:EnableMouse(true);
    Frame:RegisterForDrag("LeftButton");
    Frame:SetScript("OnDragStart", Frame.StartMoving);
    Frame:SetScript("OnDragStop", handleDragStop);
    Frame:SetScript("OnMouseUp", handleMouseUp);

    Frame.Shadows = {};
    for i = 1, 3 do
        Frame.Shadows[i] = UI:rounded(Frame, "Fill", "window", "BACKGROUND", i - 8);
    end
    Frame.Surface = UI:surface(Frame, "window");

    local TitleBar = CreateFrame("Frame", nil, Frame);
    TitleBar.Divider = TitleBar:CreateTexture(nil, "ARTWORK");
    TitleBar.Divider:SetHeight(1);
    TitleBar.Divider:SetPoint("BOTTOMLEFT");
    TitleBar.Divider:SetPoint("BOTTOMRIGHT");
    Frame.TitleBar = TitleBar;

    local Icon = CreateFrame("Frame", nil, TitleBar);
    Icon:SetSize(22, 22);
    Icon:SetPoint("LEFT", TitleBar, "LEFT", 12, 0);
    Icon.Surface = UI:surface(Icon, "md");
    Icon.Logo = Icon:CreateTexture(nil, "OVERLAY");
    Frame.Icon = Icon;

    Frame.Actions = UI.Row(TitleBar):gap("xxs");
    Frame.Actions:SetPoint("RIGHT", TitleBar, "RIGHT", -8, 0);
    Frame.Minimize = UI.Button(Frame.Actions):variant("ghost"):glyph("minimize"):size(22, 22):shown(false);
    Frame.Close = UI.Button(Frame.Actions):variant("ghost"):glyph("close"):size(22, 22);

    Frame.Title = UI.Text(TitleBar):font("bold");
    Frame.Title:SetPoint("LEFT", Icon, "RIGHT", 8, 0);
    Frame.Title:SetPoint("RIGHT", Frame.Actions, "LEFT", -8, 0);

    Frame.Body = UI.Stack(Frame);

    -- Shown in the owner's compact header, which takes the place of the title bar
    Frame.CompactActions = UI.Row(Frame):gap("xxs");
    Frame.Restore = UI.Button(Frame.CompactActions):variant("ghost"):glyph("restore"):size(18, 18);
    Frame.CompactClose = UI.Button(Frame.CompactActions):variant("ghost"):glyph("close"):size(18, 18);

    UI:adopt(Frame, nil, Window);

    Frame.Body:onLayout(function (_, _, height)
        Frame:fitToBody(height);
    end);
    Frame.Minimize:onClick(function ()
        Frame:compact(true);
    end);
    Frame.Restore:onClick(function ()
        Frame:compact(false);
    end);
    Frame.Close:onClick(function ()
        Frame:close();
    end);
    Frame.CompactClose:onClick(function ()
        Frame:close();
    end);

    Frame:width(380);
    Frame:restyle();
    UI:restorePosition(Frame, identifier);

    return Frame;
end
