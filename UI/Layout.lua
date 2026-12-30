---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--- Root containers whose layout is outdated, redone once on the next frame (or on UI:flush)
local Pending = {};

local Scheduler = CreateFrame("Frame");
Scheduler:Hide();
Scheduler:SetScript("OnUpdate", function ()
    UI:flush();
end);

---@param Widget table
---@return nil
function UI:invalidate(Widget)
    local Root = Widget.isContainer and Widget or Widget.LayoutParent;

    if (not Root) then
        return;
    end

    while (Root.LayoutParent) do
        Root = Root.LayoutParent;
    end

    Pending[Root] = true;
    Scheduler:Show();
end

--- Run outdated layouts right away instead of waiting for the next frame
---
---@return nil
function UI:flush()
    Scheduler:Hide();

    -- A layout callback can invalidate again (e.g. a window resizing its content), but never endlessly
    for _ = 1, 5 do
        if (not next(Pending)) then
            return;
        end

        local Roots = Pending;
        Pending = {};

        for Root in pairs(Roots) do
            -- Added to a container in the meantime, that one lays it out. On its own it would ignore the room it has
            if (not Root.LayoutParent) then
                -- An error in one window can't leave the others half drawn
                xpcall(function ()
                    Root:layout();
                end, geterrorhandler());
            end
        end
    end
end

---@param Child Frame|nil
---@param Parent Frame
---@return boolean
local function isInside(Child, Parent)
    while (Child) do
        if (Child == Parent) then
            return true;
        end

        Child = Child:GetParent();
    end

    return false;
end

--- Lay out everything in a frame again (or everything there is). Needed when its scale changes: the game rounds letters to
--- whole screen pixels, so the same text gets relatively wider or narrower
---
---@param Frame? Frame
---@return nil
function UI:remeasure(Frame)
    for Widget in pairs(self.Widgets) do
        if (Widget.isContainer and not Widget.LayoutParent and (not Frame or isInside(Widget, Frame))) then
            self:invalidate(Widget);
        end
    end
end

local ScaleWatcher = CreateFrame("Frame");
ScaleWatcher:RegisterEvent("UI_SCALE_CHANGED");
ScaleWatcher:RegisterEvent("DISPLAY_SIZE_CHANGED");
ScaleWatcher:SetScript("OnEvent", function ()
    UI:remeasure();
end);

---@class UIContainer
local Container = {
    isContainer = true,
};

--- Add a child (widgets created with a container as parent are added automatically)
---
---@param Child table
---@param index? number Position among the other children, defaults to last
---@return table
function Container:add(Child, index)
    if (Child.LayoutParent) then
        Child.LayoutParent:remove(Child);
    end

    if (Child:GetParent() ~= self) then
        Child:SetParent(self);
    end

    Child.LayoutParent = self;
    table.insert(self.Children, math.min(index or #self.Children + 1, #self.Children + 1), Child);

    return self:invalidate();
end

---@param Child table
---@return table
function Container:remove(Child)
    for i, Existing in ipairs(self.Children) do
        if (Existing == Child) then
            table.remove(self.Children, i);
            break;
        end
    end

    Child.LayoutParent = nil;

    return self:invalidate();
end

--- Space between children, a theme space key or pixels
---
---@param value string|number
---@return table
function Container:gap(value)
    self.gapValue = value;

    return self:invalidate();
end

--- Padding like CSS: (all), (vertical, horizontal) or (top, right, bottom, left)
---
---@param top string|number
---@param right? string|number
---@param bottom? string|number
---@param left? string|number
---@return table
function Container:padding(top, right, bottom, left)
    right = right == nil and top or right;
    self.paddingValue = { top, right, bottom == nil and top or bottom, left == nil and right or left, };

    return self:invalidate();
end

--- How children line up across the container: start, center, end or stretch
---
---@param align string
---@return table
function Container:align(align)
    self.alignValue = align;

    return self:invalidate();
end

--- Called with (Container, width, height) after each layout of a root container
---
---@param handler function|nil
---@return table
function Container:onLayout(handler)
    self.onLayoutHandler = handler;

    return self;
end

---@return number, number, number, number
function Container:paddings()
    local Padding = self.paddingValue;

    if (not Padding) then
        return 0, 0, 0, 0;
    end

    return UI:space(Padding[1]), UI:space(Padding[2]), UI:space(Padding[3]), UI:space(Padding[4]);
end

--- Continue on the next line when the children don't fit. Only for rows with a known width: fixed or stretched by a parent stack
---
---@param wrap? boolean
---@return table
function Container:wrap(wrap)
    self.wrapEnabled = wrap ~= false;

    return self:invalidate();
end

---@param Child table
---@param maxWidth? number
---@return number, number
local function measureChild(Child, maxWidth)
    local width, height;

    if (Child.isContainer) then
        width, height = Child:measure(maxWidth);
    else
        width, height = Child:naturalSize(maxWidth);
    end

    Child.layoutWidth, Child.layoutHeight = width or 0, height or 0;

    return Child.layoutWidth, Child.layoutHeight;
end

--- Split the visible (measured) children of a wrapping row into lines that fit the given width
---
---@param Container table
---@param limit number
---@param gap number
---@return table[] Lines of { Children, width, height }
local function buildLines(Container, limit, gap)
    local Lines, Line = {}, nil;

    for _, Child in ipairs(Container.Children) do
        if (Child:IsShown()) then
            if (not Line or Line.width + gap + Child.layoutWidth > limit) then
                Line = { Children = {}, width = -gap, height = 0, };
                table.insert(Lines, Line);
            end

            table.insert(Line.Children, Child);
            Line.width = Line.width + gap + Child.layoutWidth;
            Line.height = math.max(Line.height, Child.layoutHeight);
        end
    end

    return Lines;
end

---@param limit number
---@return number, number
function Container:measureLines(limit)
    local top, right, bottom, left = self:paddings();
    local gap = UI:space(self.gapValue);

    for _, Child in ipairs(self.Children) do
        if (Child:IsShown()) then
            measureChild(Child);
        end
    end

    local Lines = buildLines(self, limit - left - right, gap);
    local height = math.max(0, #Lines - 1) * gap;

    for _, Line in ipairs(Lines) do
        height = height + Line.height;
    end

    return limit, self.fixedHeight or height + top + bottom;
end

--- Measure a row's growing children again with the width they end up with, wrapped text inside them needs it for its height
---
---@param innerWidth number
---@return number The height of the tallest child
function Container:measureGrowers(innerWidth)
    local growers, tallest = 0, 0;

    for _, Child in ipairs(self.Children) do
        if (Child.growFactor and Child:IsShown()) then
            growers = growers + 1;
        end
    end

    local share = growers > 0 and math.floor((innerWidth - self.contentMain) / growers) or 0;

    for _, Child in ipairs(self.Children) do
        if (Child:IsShown()) then
            local width = Child.layoutWidth;

            if (Child.growFactor and width + share > 0) then
                measureChild(Child, width + share);
                Child.layoutWidth = width; -- arrange adds the share itself
            end

            tallest = math.max(tallest, Child.layoutHeight);
        end
    end

    return tallest;
end

--- The size this container needs for its visible children
---
---@param maxWidth? number The width a parent stack will stretch us to
---@return number, number
function Container:measure(maxWidth)
    if (self.pinnedThemeName and UI.Theme ~= self:theme()) then
        return UI:withTheme(self:theme(), self.measure, self, maxWidth);
    end

    local top, right, bottom, left = self:paddings();
    local vertical = self.direction == "vertical";
    local limit = self.fixedWidth or maxWidth;
    local main, cross, count = 0, 0, 0;

    if (self.wrapEnabled and not vertical and limit) then
        return self:measureLines(limit);
    end

    for _, Child in ipairs(self.Children) do
        if (Child:IsShown()) then
            local width, height = measureChild(Child, vertical and limit and limit - left - right or nil);

            if (Child.growFactor and Child.growBasis) then
                if (vertical) then
                    height = Child.growBasis;
                    Child.layoutHeight = height;
                else
                    width = Child.growBasis;
                    Child.layoutWidth = width;
                end
            end

            main = main + (vertical and height or width);
            cross = math.max(cross, vertical and width or height);
            count = count + 1;
        end
    end

    main = main + math.max(0, count - 1) * UI:space(self.gapValue);
    self.contentMain = main;

    if (not vertical and limit) then
        cross = self:measureGrowers(limit - left - right);
    end

    local width = (vertical and cross or main) + left + right;
    local height = (vertical and main or cross) + top + bottom;

    return self.fixedWidth or width, self.fixedHeight or height;
end

--- Position and size the visible children inside the given size (measure first)
---
---@param width number
---@param height number
---@return nil
function Container:arrange(width, height)
    if (self.pinnedThemeName and UI.Theme ~= self:theme()) then
        return UI:withTheme(self:theme(), self.arrange, self, width, height);
    end

    local top, right, bottom, left = self:paddings();
    local gap = UI:space(self.gapValue);
    local vertical = self.direction == "vertical";
    local innerWidth = math.max(0, width - left - right);
    local innerHeight = math.max(0, height - top - bottom);
    local innerMain = vertical and innerHeight or innerWidth;
    local innerCross = vertical and innerWidth or innerHeight;
    local defaultAlign = self.alignValue or (vertical and "stretch" or "center");

    if (self.wrapEnabled and not vertical) then
        return self:arrangeLines(innerWidth, top, left, gap);
    end

    local growers = 0;
    for _, Child in ipairs(self.Children) do
        if (Child.growFactor and Child:IsShown()) then
            growers = growers + 1;
        end
    end

    -- Growing children also shrink when there's too little room, e.g. long item names
    local extra = innerMain - (self.contentMain or 0);
    if (growers == 0) then
        extra = math.max(0, extra);
    end

    local share = growers > 0 and math.floor(extra / growers) or 0;
    local remainder = extra - share * growers;
    local offset = 0;

    for _, Child in ipairs(self.Children) do
        if (Child:IsShown()) then
            local main = vertical and Child.layoutHeight or Child.layoutWidth;
            local cross = vertical and Child.layoutWidth or Child.layoutHeight;
            local align = Child.alignSelfValue or defaultAlign;
            local crossOffset = 0;

            if (Child.growFactor) then
                growers = growers - 1;
                main = math.max(0, main + share + (growers == 0 and remainder or 0));
            end

            if (align == "stretch") then
                cross = innerCross;
            elseif (align == "center") then
                crossOffset = math.floor((innerCross - cross) / 2);
            elseif (align == "end") then
                crossOffset = innerCross - cross;
            end

            local childWidth = vertical and cross or main;
            local childHeight = vertical and main or cross;

            Child:ClearAllPoints();
            Child:SetPoint(
                "TOPLEFT",
                self,
                "TOPLEFT",
                left + (vertical and crossOffset or offset),
                -(top + (vertical and offset or crossOffset))
            );
            Child:SetSize(math.max(childWidth, 0), math.max(childHeight, 0));

            if (Child.isContainer) then
                Child:arrange(childWidth, childHeight);
            end

            offset = offset + main + gap;
        end
    end
end

--- Arrange a wrapping row line by line, each line's growers fill up that line
---
---@param innerWidth number
---@param top number
---@param left number
---@param gap number
---@return nil
function Container:arrangeLines(innerWidth, top, left, gap)
    local y = top;

    for _, Line in ipairs(buildLines(self, innerWidth, gap)) do
        local growers, fixed, widest, equal = 0, 0, 0, true;

        for _, Child in ipairs(Line.Children) do
            if (Child.growFactor) then
                growers = growers + 1;
                widest = math.max(widest, Child.layoutWidth);
                equal = equal and Child.growBasis == 0;
            else
                fixed = fixed + Child.layoutWidth;
            end
        end

        -- Basis 0 means equally wide, unless that's too narrow for the widest grower
        local room = innerWidth - (#Line.Children - 1) * gap;
        local equalWidth = growers > 0 and math.floor((room - fixed) / growers) or 0;
        equal = equal and equalWidth >= widest;

        local extra = innerWidth - Line.width;
        local share = equal and equalWidth or (growers > 0 and math.floor(extra / growers) or 0);
        local remainder = (equal and room - fixed or extra) - share * growers;
        local x = left;

        for _, Child in ipairs(Line.Children) do
            local width, height = Child.layoutWidth, Child.layoutHeight;
            local align = Child.alignSelfValue or self.alignValue or "center";

            if (Child.growFactor) then
                growers = growers - 1;

                width = math.max(0, (equal and 0 or width) + share + (growers == 0 and remainder or 0));
            end

            local yOffset = 0;
            if (align == "stretch") then
                height = Line.height;
            elseif (align == "center") then
                yOffset = math.floor((Line.height - height) / 2);
            elseif (align == "end") then
                yOffset = Line.height - height;
            end

            Child:ClearAllPoints();
            Child:SetPoint("TOPLEFT", self, "TOPLEFT", x, -(y + yOffset));
            Child:SetSize(width, height);

            if (Child.isContainer) then
                Child:arrange(width, height);
            end

            x = x + width + gap;
        end

        y = y + Line.height + gap;
    end
end

--- Lay out a root container: size it to its content (or fixed size) and arrange its children
---
---@return nil
function Container:layout()
    local Theme = self:theme();

    if (UI.Theme ~= Theme) then
        UI:withTheme(Theme, self.layout, self);
        return;
    end

    local width, height = self:measure();

    -- A zero sized frame has no position, so whatever is anchored to an empty container would drift
    self:SetSize(math.max(width, 1), math.max(height, 1));
    self:arrange(width, height);

    if (self.onLayoutHandler) then
        self.onLayoutHandler(self, width, height);
    end
end

---@param direction string vertical|horizontal
---@param Parent Frame
---@param globalName? string
---@return table
local function createContainer(direction, Parent, globalName)
    local Frame = CreateFrame("Frame", globalName, Parent);
    Frame.Children = {};
    Frame.direction = direction;

    return UI:adopt(Frame, Parent, Container);
end

--- Places its children below each other, stretched to its width by default
---
---@param Parent Frame
---@param globalName? string
---@return table
function UI.Stack(Parent, globalName)
    return createContainer("vertical", Parent, globalName);
end

--- Places its children next to each other, vertically centered by default
---
---@param Parent Frame
---@param globalName? string
---@return table
function UI.Row(Parent, globalName)
    return createContainer("horizontal", Parent, globalName);
end

--- Empty space that grows, e.g. to push the next children of a row to the right
---
---@param Parent Frame
---@return table
function UI.Spacer(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);
    Frame.fixedWidth, Frame.fixedHeight = 0, 0;
    Frame.growFactor = 1;

    return UI:adopt(Frame, Parent);
end
