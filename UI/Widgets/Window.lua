---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

---@class UIWindow
local Window = {};

--- Every window that's docked to another one
local DockedWindows = {};

--- Saves the corner the game picked, that one still fits after a change of resolution
---
---@param Target table
---@return nil
local function finishDrag(Target)
    Target:StopMovingOrSizing();
    UI:savePosition(Target, Target.identifier);
    UI:pinTopLeft(Target);
end

---@param text string
---@return table
function Window:title(text)
    self.Title:text(text);
    self:refreshTitle();

    return self;
end

--- Muted text behind the title, cut off when it doesn't fit
---
---@param text string|nil
---@return table
function Window:subtitle(text)
    if (not self.Subtitle) then
        self.Subtitle = UI.Text(self.TitleBar):size("sm"):color("muted"):tooltipWhenCut();
        self:restyle();
    end

    self.Subtitle:text(text);

    return self;
end

--- Title bar icon, nil falls back to the theme's icon
---
---@param texture string|number|nil
---@return table
function Window:icon(texture)
    self.iconTexture = texture;

    return self:restyle();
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

--- Minimize the window if the player left it that way, and remember it from now on. Call this once it's built
---
---@param key? string The setting that holds it
---@return table
function Window:rememberMinimized(key)
    self.minimizedKey = key or ("UI.%s.minimized"):format(self.identifier);

    return self:compact(GL.Settings:get(self.minimizedKey));
end

--- The player minimized or restored the window, compact() alone isn't remembered
---
---@param minimized boolean
---@return nil
function Window:minimizedByPlayer(minimized)
    if (self.minimizedKey) then
        GL.Settings:set(self.minimizedKey, minimized);
    end

    self:compact(minimized);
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

--- Called with (Window) once the window is really hidden, not when the whole interface is (Alt-Z, cinematics)
---
---@param handler function
---@return table
function Window:onHidden(handler)
    self:HookScript("OnHide", function ()
        if (not self:IsShown()) then
            handler(self);
        end
    end);

    return self;
end

--- Called with (Window, delta, finished) while the bottom grip is dragged. delta is how far the cursor moved
--- down since the drag started, in the window's scale. Resize the content, the window follows it
---
---@param handler function|nil
---@return table
function Window:onResize(handler)
    self.onResizeHandler = handler;

    return self;
end

--- The bottom grip shows more or fewer rows of a list, never more than fit on the screen. Applies the saved rows
--- right away, turn the grip on with resizable(true)
---
---@param List table
---@param key string The setting that holds the rows
---@param Options? table min and max rows, apply(rows) to show them (default: that many rows, also with fewer items)
---@return table
function Window:resizeRows(List, key, Options)
    Options = Options or {};

    local min, max = Options.min or 1, Options.max or math.huge;
    local apply = Options.apply or function (rows)
        List:maxRows(rows):minRows(rows);
    end;
    local Start;

    self.RowResize = { key = key, min = min, max = max, };

    local saved = self:savedRows();
    if (saved) then
        apply(saved);
    end

    return self:onResize(function (_, delta, finished)
        local rowHeight = List:currentRowHeight();

        if (not Start) then
            -- There can be fewer rows on the screen than we make room for
            local shown = math.floor((List:GetHeight() - List:theme().List.padding * 2) / rowHeight + .5) - List.pinnedCount;
            local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / self:GetEffectiveScale();
            local fits = shown + math.floor((screenHeight - self:GetHeight()) / rowHeight);

            Start = {
                rows = math.max(min, self:savedRows() or shown),
                max = math.max(min, math.min(max, fits)),
            };
        end

        local rows = math.max(min, math.min(Start.max, Start.rows + math.floor(delta / rowHeight + .5)));
        apply(rows);

        if (finished) then
            Start = nil;
            GL.Settings:set(key, rows);
        end
    end);
end

--- The rows the player sized the window to, nil until they do
---
---@return number|nil
function Window:savedRows()
    local Resize = self.RowResize;
    local rows = Resize and tonumber(GL.Settings:get(Resize.key));

    return rows and math.max(Resize.min, math.min(Resize.max, math.floor(rows))) or nil;
end

--- Show or hide the bottom grip that calls the onResize handler
---
---@param enable boolean
---@return table
function Window:resizable(enable)
    self.Grip:shown(enable and self.onResizeHandler ~= nil);

    return self;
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
        local Target = Owner:dragTarget();

        if (Target) then
            Target:StartMoving();
        end
    end);
    Handle:SetScript("OnDragStop", function ()
        local Target = Owner:dragTarget();

        if (Target) then
            finishDrag(Target);
        end
    end);
    Handle:HookScript("OnMouseUp", function (_, mouseButton)
        if (mouseButton == "RightButton" and Owner.closesOnRightClick) then
            Owner:close();
        end
    end);

    return self;
end

--- Texts don't have the same width at every scale, so what's in the window is laid out again
---
---@param scale number
---@return nil
function Window:SetScale(scale)
    self:setFrameScale(scale);

    if (scale ~= self.appliedScale) then
        self.appliedScale = scale;
        UI:remeasure(self);
    end
end

--- Change the scale without moving the top right corner, e.g. a scale button stays under the mouse. Docked windows scale along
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

    for _, Docked in ipairs(DockedWindows) do
        if (Docked:IsShown() and Docked:dockHost() == self) then
            Docked:placeDocked();
        end
    end

    -- Drawn glyphs are sized in screen pixels, hidden ones follow when they're shown
    for Widget in pairs(UI.Widgets) do
        if (Widget.GlyphBars and Widget:IsVisible()) then
            Widget:restyle();
        end
    end

    return self;
end

--- Keep the window to the right of another one, also when its height changes. It takes over the host's scale and
--- dragging it drags the host
---
---@param Host Frame|function The host, or a function that returns it for when it's built later or can change
---@param fixed? boolean Keep our own scale and don't drag anything, for game frames
---@return table
function Window:dock(Host, fixed)
    self.DockedTo = Host;
    self.dockFixed = fixed and true or false;
    table.insert(DockedWindows, self);

    self:HookScript("OnShow", self.placeDocked);

    self:SetScript("OnDragStart", not fixed and function ()
        local Target = self:dockHost();

        if (Target) then
            Target:StartMoving();
        end
    end or nil);
    self:SetScript("OnDragStop", not fixed and function ()
        local Target = self:dockHost();

        if (Target) then
            finishDrag(Target);
        end
    end or nil);

    return self;
end

--- What moves when this window is dragged: itself, or the window it's docked to
---
---@return Frame|nil
function Window:dragTarget()
    if (not self.DockedTo) then
        return self;
    end

    return not self.dockFixed and self:dockHost() or nil;
end

---@return Frame|nil
function Window:dockHost()
    if (type(self.DockedTo) == "function") then
        return self.DockedTo();
    end

    return self.DockedTo;
end

---@return nil
function Window:placeDocked()
    local Host = self:dockHost();

    if (not Host) then
        return;
    end

    if (not self.dockFixed) then
        self:SetScale(Host:GetScale());
    end

    self:ClearAllPoints();
    self:SetPoint("TOPLEFT", Host, "TOPRIGHT", UI:space("xs"), 0);
end

--- Remember the scale under this setting, and use the one that was saved. UI.Menu's windowScale lets players change it
---
---@param key string
---@param onRescale? function (Window, scale) Called when the player changes it, e.g. for another window that shares the setting
---@return table
function Window:scaleSetting(key, onRescale)
    self.scaleKey = key;
    self.onRescaleHandler = onRescale;
    self:SetScale(self:savedScale());

    return self;
end

---@return number
function Window:savedScale()
    return self.scaleKey and tonumber(GL.Settings:get(self.scaleKey)) or 1;
end

--- Save the scale and apply it
---
---@param scale number
---@return table
function Window:changeScale(scale)
    if (self.scaleKey) then
        GL.Settings:set(self.scaleKey, scale);
    end

    self:rescale(scale);

    if (self.onRescaleHandler) then
        self.onRescaleHandler(self, scale);
    end

    return self;
end

--- For colors inside texts and other things that only a refresh updates, widgets restyle themselves. Called with
--- (Window) after a theme switch, a hidden window catches up once it's shown
---
---@param handler function|nil
---@return table
function Window:onThemeChange(handler)
    self.onThemeChangeHandler = handler;
    self.handledTheme = UI:theme();

    return self;
end

---@return nil
function Window:handleThemeChange()
    local Theme = UI:theme();

    if (not self.onThemeChangeHandler or self.handledTheme == Theme or not self:IsShown()) then
        return;
    end

    self.handledTheme = Theme;
    self.onThemeChangeHandler(self);
end

--- Whether Escape closes the window, it needs a global name for that
---
---@param enable? boolean
---@return table
function Window:escape(enable)
    local name = self:GetName();

    if (not name) then
        return self;
    end

    for index = #UISpecialFrames, 1, -1 do
        if (UISpecialFrames[index] == name) then
            table.remove(UISpecialFrames, index);
        end
    end

    if (enable ~= false) then
        table.insert(UISpecialFrames, name);
    end

    return self;
end

--- Add the "..." button that opens a menu to the title bar. It closes along with the window
---
---@param Menu table|function A UI.Menu, or a function that returns it to build it on the first click
---@param inCompact? boolean Also show it while the window is minimized
---@return table
function Window:menu(Menu, inCompact)
    local Style = self:theme().Window;

    local function add(Actions, Buttons, size)
        local Button = UI.Button(Actions):variant("ghost"):glyph("menu"):size(size, size):tooltip(L["Settings"]);
        table.insert(Buttons, Button);

        Button:onClick(function ()
            local Opened = type(Menu) == "function" and Menu() or Menu;
            Opened:toggle(Button);
        end);
        Actions:add(Button, 1);

        return Button;
    end

    self.MenuButton = add(self.Actions, self.TitleButtons, Style.actionSize);

    if (inCompact) then
        self.CompactMenuButton = add(self.CompactActions, self.CompactButtons, Style.compactActionSize);
    end

    return self;
end

---@return nil
function Window:applyWidth()
    local width = self.isCompact and self.compactWidth or self.normalWidth;

    if (width) then
        self.fixedWidth = width;
        self:SetWidth(width);
        self.Body:width(width - self:theme().Window.inset * 2);
        self:refreshTitle();
    end
end

---@param bodyHeight number
---@return nil
function Window:fitToBody(bodyHeight)
    local Style = self:theme().Window;
    local top = self.isCompact and Style.inset or Style.titleHeight;

    UI:pinTopLeft(self);
    self:SetHeight(top + bodyHeight + Style.inset);
    self:placeDocked();
end

--- How far the icon and the title go above the middle of the title bar. Both end up on whole screen pixels and the icon
--- follows the title, so they line up the same way in every window
---
---@param Style table
---@return number icon
---@return number title
function Window:titleOffsets(Style)
    local top = Style.titleTop or Style.inset;
    local middle = top + (Style.titleHeight - top) / 2;
    local textHeight = self.Title:GetStringHeight();

    local textMiddle = UI:snap(self, middle - Style.titleY - textHeight / 2) + textHeight / 2;
    local iconMiddle = UI:snap(self, textMiddle - Style.iconSize / 2) + Style.iconSize / 2;

    return middle - iconMiddle, middle - textMiddle;
end

--- The icon, the title and what's behind it, up to the buttons
---
---@param Style table
---@return nil
function Window:placeTitle(Style)
    local gap = UI:space("md");
    local iconY, titleY = self:titleOffsets(Style);

    self.Icon:SetSize(Style.iconSize, Style.iconSize);
    self.Icon:ClearAllPoints();
    self.Actions:ClearAllPoints();
    self.Actions:SetPoint("RIGHT", self.TitleBar, "RIGHT", -UI:space(Style.actionsRight), 0);

    self.Title:ClearAllPoints();

    if (Style.titleAlign == "center" and self:centerTitle(Style, iconY, titleY)) then
        return;
    end

    self.Icon:SetPoint("LEFT", self.TitleBar, "LEFT", UI:space("lg"), iconY);
    self.Title:SetPoint("LEFT", self.Icon, "RIGHT", gap, titleY - iconY);

    if (self.Subtitle) then
        self.Subtitle:ClearAllPoints();
        self.Subtitle:SetPoint("LEFT", self.Title, "RIGHT", gap, 0);
    end

    (self.Subtitle or self.Title):SetPoint("RIGHT", self.Actions, "LEFT", -gap, titleY);
end

--- Center the icon and the title together on the window, false when they don't fit next to the buttons that way
---
---@param Style table
---@param iconY number
---@param titleY number
---@return boolean
function Window:centerTitle(Style, iconY, titleY)
    local gap = UI:space("sm");
    local buttons = UI:space(Style.actionsRight) + self.Actions:GetWidth() + UI:space("md");
    local room = (self.normalWidth or Style.width) - Style.inset * 2 - math.max(UI:space("lg"), buttons) * 2;
    local width = Style.iconSize + gap + self.Title:naturalSize();

    if (self.Subtitle or width > room) then
        return false;
    end

    self.Icon:SetPoint("LEFT", self.TitleBar, "CENTER", -math.floor(width / 2), iconY);
    self.Title:SetPoint("LEFT", self.Icon, "RIGHT", gap, titleY - iconY);

    return true;
end

--- The title's place depends on its text, the buttons, the scale and the width of the window
---
---@return nil
function Window:refreshTitle()
    local Theme = self:theme();

    UI:withTheme(Theme, self.placeTitle, self, Theme.Window);
end

--- The frame around the window: minimized ones have no title bar, and it may need room for the title buttons
---
---@param Style table
---@return nil
function Window:shapeSurface(Style)
    local texture = self.isCompact and Style.plainTexture;

    if (not self.isCompact and Style.buttonlessTexture) then
        local hasButtons = false;
        for _, Button in ipairs(self.TitleButtons) do
            hasButtons = hasButtons or Button:IsShown();
        end

        texture = not hasButtons and Style.buttonlessTexture;
    end

    self.Surface:shape(Style.radius, texture or Style.texture);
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

    self:shapeSurface(Style);
    self.Surface:colors(Style.fill, Style.ring);

    local titleTop = Style.titleTop or inset;
    self.TitleBar:ClearAllPoints();
    self.TitleBar:SetPoint("TOPLEFT", self, "TOPLEFT", inset, -titleTop);
    self.TitleBar:SetPoint("TOPRIGHT", self, "TOPRIGHT", -inset, -titleTop);
    self.TitleBar:SetHeight(titleHeight - titleTop);
    self.TitleBar.Divider:SetColorTexture(unpack(Style.divider));
    self:placeTitle(Style);

    for _, Button in ipairs(self.TitleButtons) do
        Button:size(Style.actionSize, Style.actionSize);
    end

    for _, Button in ipairs(self.CompactButtons) do
        Button:size(Style.compactActionSize, Style.compactActionSize);
    end

    self.Icon.Surface:apply();
    self.Icon.Surface:colors(Style.iconFill, Style.iconRing);
    self.Icon.Logo:SetTexture(self.iconTexture or Style.icon);
    self.Icon.Logo:ClearAllPoints();
    self.Icon.Logo:SetPoint("TOPLEFT", self.Icon, "TOPLEFT", Style.iconInset, -Style.iconInset);
    self.Icon.Logo:SetPoint("BOTTOMRIGHT", self.Icon, "BOTTOMRIGHT", -Style.iconInset, Style.iconInset);
    UI:maskIcon(self.Icon, self.Icon.Logo, not self.iconTexture and Style.iconMask or nil);
    self.Title:size(Style.titleSize):color(Style.titleColor);
    self.Grip:place();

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

--- Wrapped text measured while hidden (or before its font loaded) can come out too small, so lay out
--- again once shown and on the frame after
---
---@return nil
local function handleShow(self)
    self:handleThemeChange();
    self:refreshTitle();
    self.Body:invalidate();

    C_Timer.After(0, function ()
        if (self:IsShown()) then
            self:refreshTitle();
            self.Body:invalidate();
        end
    end);
end

--[[ RESIZE GRIP ]]

---@class UIWindowGrip
local Grip = {};

--- Keep the lines above the window border, a thick border (e.g. a metal frame) would cover them
---
---@return nil
function Grip:place()
    local inset = self:theme().Window.inset;

    self:SetHeight(inset + 10);

    for i, Line in ipairs(self.Lines) do
        Line:ClearAllPoints();
        Line:SetPoint("BOTTOM", self, "BOTTOM", 0, inset + 2 + (i - 1) * 3);
    end

    self:refresh();
end

--- Highlight the lines while hovered or dragged
---
---@return nil
function Grip:refresh()
    local Style = self:theme().Window;
    local Color = (self.isHovered or self.dragStart) and Style.gripHover or Style.grip;

    for _, Line in ipairs(self.Lines) do
        Line:SetColorTexture(unpack(Color));
    end
end

---@param finished boolean
---@return nil
function Grip:reportDrag(finished)
    local Owner = self:GetParent();
    local _, y = GetCursorPosition();
    local delta = (self.dragStart - y) / Owner:GetEffectiveScale();

    if (Owner.onResizeHandler and (finished or delta ~= self.lastDelta)) then
        self.lastDelta = delta;
        Owner.onResizeHandler(Owner, delta, finished);
    end
end

---@return nil
function Grip:stopDrag()
    if (not self.dragStart) then
        return;
    end

    self:SetScript("OnUpdate", nil);
    self:reportDrag(true);
    self.dragStart = nil;
    self:refresh();
end

---@param mouseButton string
---@return nil
local function gripMouseDown(self, mouseButton)
    if (mouseButton ~= "LeftButton") then
        return;
    end

    local _, y = GetCursorPosition();

    self.dragStart, self.lastDelta = y, nil;
    self:SetScript("OnUpdate", function ()
        self:reportDrag(false);
    end);
end

---@param mouseButton string
---@return nil
local function gripMouseUp(self, mouseButton)
    if (mouseButton == "LeftButton") then
        self:stopDrag();
    else
        handleMouseUp(self:GetParent(), mouseButton);
    end
end

---@param Owner table
---@return table
local function createGrip(Owner)
    local Frame = CreateFrame("Frame", nil, Owner);

    Frame:SetPoint("BOTTOMLEFT");
    Frame:SetPoint("BOTTOMRIGHT");
    Frame:EnableMouse(true);
    Frame:Hide();

    Frame.Lines = {};
    for i = 1, 2 do
        Frame.Lines[i] = Frame:CreateTexture(nil, "OVERLAY");
        Frame.Lines[i]:SetSize(20, 1);
    end

    UI:adopt(Frame, nil, Grip);

    Frame:SetScript("OnMouseDown", gripMouseDown);
    Frame:SetScript("OnMouseUp", gripMouseUp);
    Frame:SetScript("OnEnter", function ()
        Frame.isHovered = true;
        Frame:refresh();
    end);
    Frame:SetScript("OnLeave", function ()
        Frame.isHovered = false;
        Frame:refresh();
    end);
    Frame:SetScript("OnShow", function ()
        Frame:SetFrameLevel(Owner:GetFrameLevel() + 20);
    end);
    Frame:SetScript("OnHide", function ()
        Frame.isHovered = false;
        Frame:stopDrag();
        Frame:refresh();
    end);

    return Frame;
end

--- A movable, themed window that sizes itself to its content. Add widgets to Window.Body.
---
---@param identifier string Used to remember the position
---@param globalName? string
---@param density? string Draw everything in it in one of the theme's densities, e.g. "dense" for windows that are often on screen
---@return table
function UI.Window(identifier, globalName, density)
    local Frame = CreateFrame("Frame", globalName, UIParent);

    -- Before anything goes in it, so it's all styled right from the start
    if (density) then
        UI.hasOwnThemes = true;
        Frame.densityName = density;
    end

    Frame:Hide();
    Frame.identifier = identifier;
    Frame.isCompact = false;
    Frame.setFrameScale, Frame.appliedScale = Frame.SetScale, 1; -- The game's own, Window:SetScale goes on top
    Frame:SetFrameStrata("FULLSCREEN_DIALOG");
    Frame:SetToplevel(true);
    Frame:SetClampedToScreen(true);
    Frame:SetMovable(true);
    Frame:EnableMouse(true);
    Frame:RegisterForDrag("LeftButton");
    Frame:SetScript("OnDragStart", Frame.StartMoving);
    Frame:SetScript("OnDragStop", finishDrag);
    Frame:SetScript("OnMouseUp", handleMouseUp);
    Frame:HookScript("OnShow", handleShow);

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
    -- The ring goes on top: pixel rounding can push the logo over a ring that sits underneath
    Icon.Surface = UI:surface(Icon, "md", { ringLayer = "OVERLAY", });
    Icon.Logo = Icon:CreateTexture(nil, "ARTWORK");
    Frame.Icon = Icon;

    Frame.Actions = UI.Row(TitleBar):gap("xxs");
    Frame.Minimize = UI.Button(Frame.Actions):variant("ghost"):glyph("minimize"):tooltip(L["Minimize"]):shown(false);
    Frame.Close = UI.Button(Frame.Actions):variant("ghost"):glyph("close");
    Frame.TitleButtons = { Frame.Minimize, Frame.Close, };

    Frame.Title = UI.Text(TitleBar):font("bold");

    Frame.Body = UI.Stack(Frame);
    Frame.Grip = createGrip(Frame);

    -- Shown in the owner's compact header, which takes the place of the title bar
    Frame.CompactActions = UI.Row(Frame):gap("xxs");
    Frame.Restore = UI.Button(Frame.CompactActions):variant("ghost"):glyph("restore"):tooltip(L["Restore"]);
    Frame.CompactClose = UI.Button(Frame.CompactActions):variant("ghost"):glyph("close");
    Frame.CompactButtons = { Frame.Restore, Frame.CompactClose, };

    UI:adopt(Frame, nil, Window);

    Frame.Body:onLayout(function (_, _, height)
        Frame:fitToBody(height);
    end);
    Frame.Actions:onLayout(function ()
        local Theme = Frame:theme();

        UI:withTheme(Theme, Frame.shapeSurface, Frame, Theme.Window);
        Frame:refreshTitle();
    end);
    Frame.Minimize:onClick(function ()
        Frame:minimizedByPlayer(true);
    end);
    Frame.Restore:onClick(function ()
        Frame:minimizedByPlayer(false);
    end);
    Frame.Close:onClick(function ()
        Frame:close();
    end);
    Frame.CompactClose:onClick(function ()
        Frame:close();
    end);

    Frame:width(Frame:theme().Window.width);
    Frame:restyle();
    UI:restorePosition(Frame, identifier);

    return Frame;
end
