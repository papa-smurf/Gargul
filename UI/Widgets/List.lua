---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIList
local List = {};

--[[ ROWS ]]

--- The background of a clickable row: lists, menus, the settings navigation and gear rows all look the same
---
---@param Row table
---@param markerLeft? number Distance to the marker of a picked row, nil for rows that can't be picked
---@param Insets? table
---@return nil
function UI:rowBackground(Row, markerLeft, Insets)
    Row.Background = self:surface(Row, self:theme().List.rowRadius, { noRing = true, Insets = Insets, });
    Row.BackgroundInsets = Insets or {};

    if (markerLeft) then
        Row.Marker = Row:CreateTexture(nil, "ARTWORK");
        Row.Marker:SetSize(2, 14);
        Row.Marker:SetPoint("LEFT", Row, "LEFT", markerLeft, 0);
    end
end

--- The game's own row highlight, when the theme and the client have it
---
---@param Row table
---@param name string|nil
---@return boolean
local function applyRowArt(Row, name)
    local isShown = UI:atlasInfo(name) ~= nil;

    if (isShown and not Row.BackgroundArt) then
        local Insets = Row.BackgroundInsets;

        Row.BackgroundArt = Row:CreateTexture(nil, "BACKGROUND", nil, 2);
        Row.BackgroundArt:SetPoint("TOPLEFT", Row, "TOPLEFT", Insets.left or 0, -(Insets.top or 0));
        Row.BackgroundArt:SetPoint("BOTTOMRIGHT", Row, "BOTTOMRIGHT", -(Insets.right or 0), Insets.bottom or 0);
    end

    if (Row.BackgroundArt) then
        Row.BackgroundArt:SetShown(isShown);
    end

    return isShown and UI:setAtlas(Row.BackgroundArt, name);
end

--- Color a row with a rowBackground after it's hovered, picked or the theme changed
---
---@param Row table
---@param isPicked? boolean
---@param hoverArt? string Instead of the list's own rowHoverArt
---@return nil
function UI:styleRow(Row, isPicked, hoverArt)
    local Style = self:theme().List;

    -- Textures only change with the theme
    if (Row.styledRow ~= Style) then
        Row.styledRow = Style;
        Row.Background:shape(Style.rowRadius);

        if (Row.Marker) then
            Row.Marker:SetColorTexture(unpack(Style.marker));
        end
    end

    -- A picked row keeps its art while hovered
    local art = (isPicked and Style.rowSelectedArt) or (Row.isHovered and (hoverArt or Style.rowHoverArt)) or nil;
    local hasArt = applyRowArt(Row, art);

    Row.Background:colors((hasArt and Style.rowClear) or (Row.isHovered and Style.rowHover) or (isPicked and Style.rowSelected) or Style.rowClear);

    if (Row.Marker) then
        Row.Marker:SetShown(isPicked and true or false);
    end
end

---@param Row table
---@return nil
local function styleRow(Row)
    UI:withTheme(Row.List:theme(), UI.styleRow, UI, Row, Row.selected);
end

---@param Row table
---@return nil
local function rowEnter(Row)
    Row.isHovered = true;
    styleRow(Row);
    Row.List:showRowTooltip(Row);
end

---@param Row table
---@return nil
local function rowLeave(Row)
    Row.isHovered = false;
    styleRow(Row);

    if (Row.List.rowTooltipFn) then
        UI:hideTooltip(Row);
    end
end

---@param Row table
---@param mouseButton string
---@return nil
local function rowClick(Row, mouseButton)
    local Owner = Row.List;

    if (Owner.onRowClickHandler) then
        Owner.onRowClickHandler(Row, Row.Item, mouseButton);
    end
end

---@param index number
---@return table
function List:row(index)
    local Row = self.Rows[index];

    if (Row) then
        return Row;
    end

    Row = CreateFrame("Button", nil, self);
    Row.List = self;
    Row.index = index;
    UI:rowBackground(Row, 5, { left = 3, right = 3, top = 1, bottom = 1, });
    Row:SetScript("OnEnter", rowEnter);
    Row:SetScript("OnLeave", rowLeave);
    Row:SetScript("OnClick", rowClick);
    Row:Hide();

    if (self.rowBuilderFn) then
        self.rowBuilderFn(Row, self);
    end

    self.Rows[index] = Row;
    styleRow(Row);

    return Row;
end

--[[ CONFIGURATION ]]

--- Called once per row frame, add the row's widgets here
---
---@param builder function (Row, List)
---@return table
function List:rowBuilder(builder)
    self.rowBuilderFn = builder;

    return self;
end

--- Called for every visible row on refresh, set Row.selected to highlight it
---
---@param filler function (Row, Item, itemIndex, List)
---@return table
function List:rowFiller(filler)
    self.rowFillerFn = filler;

    return self;
end

---@param handler function (Row, Item, mouseButton)
---@return table
function List:onRowClick(handler)
    self.onRowClickHandler = handler;

    return self;
end

--- Called when the mouse enters a row, show the tooltip on Row. The list hides it again
---
---@param handler function (Row, Item)
---@return table
function List:rowTooltip(handler)
    self.rowTooltipFn = handler;

    return self;
end

---@param Row table
---@return nil
function List:showRowTooltip(Row)
    if (self.rowTooltipFn and Row.Item) then
        self.rowTooltipFn(Row, Row.Item);
    end
end

--- Text for when there are no items, nil for none. Give the list a minHeight so there's room for it
---
---@param text string|nil
---@return table
function List:emptyText(text)
    if (text and not self.Empty) then
        self.Empty = UI.Text(self):color("muted"):justify("CENTER"):wrap(true);
        self:placeEmptyText();
    end

    if (self.Empty) then
        self.Empty:text(text or "");
        self:refreshEmptyText();
    end

    return self;
end

---@return nil
function List:placeEmptyText()
    local Style = self:theme().List;

    self.Empty:ClearAllPoints();
    self.Empty:SetPoint("TOPLEFT", self, "TOPLEFT", Style.lineInset, -Style.emptyTop);
    self.Empty:SetPoint("TOPRIGHT", self, "TOPRIGHT", -Style.lineInset, -Style.emptyTop);
end

---@return nil
function List:refreshEmptyText()
    self.Empty:shown(self.Items ~= nil and #self.Items == 0);
end

---@param height number
---@return table
function List:rowHeight(height)
    self.rowHeightValue = height;

    return self:refresh();
end

--- Rows that need another height than the rest, e.g. group headings with room around them. Scrolling still goes
--- per row, a scrolling list keeps room for its tallest rows so it doesn't change height while it scrolls
---
---@param fn function (Item) returns a height, or nil for the regular one
---@return table
function List:rowHeightFor(fn)
    self.rowHeightFn = fn;

    return self:refresh();
end

---@param Item any
---@return number
function List:heightOf(Item)
    return (self.rowHeightFn and Item ~= nil and self.rowHeightFn(Item)) or self:currentRowHeight();
end

--- Rows that never scroll (e.g. the current winner)
---
---@param count number
---@return table
function List:pinned(count)
    self.pinnedCount = count;

    return self:refresh();
end

--- How many of the scrolling rows are visible at once
---
---@param count number
---@return table
function List:maxRows(count)
    self.maxRowsValue = count;

    return self:refresh();
end

--- Keep the bordered box at least this tall, even without rows (so an empty message can sit inside it)
---
---@param height number
---@return table
function List:minHeight(height)
    self.minHeightValue = height;
    self.contentHeight = nil;

    return self:refresh();
end

--- Keep room for this many rows (pinned ones included) while expanded, even when there are fewer items
---
---@param count? number
---@return table
function List:minRows(count)
    self.minRowsValue = count;

    return self:refresh();
end

--- Collapsed lists only show their pinned rows
---
---@param collapsed boolean
---@return table
function List:collapsed(collapsed)
    self.isCollapsed = collapsed and true or false;
    self.offset = 0;

    return self:refresh();
end

---@param Items table
---@return table
function List:items(Items)
    self.Items = Items or {};

    return self:refresh();
end

---@param delta number Positive scrolls up
---@return table
function List:scrollBy(delta)
    local offset = math.max(0, math.min(self:maxOffset(), self.offset - delta));

    if (offset ~= self.offset) then
        self.offset = offset;
        self:refresh();

        -- The mouse is on another item now
        for _, Row in ipairs(self.Rows) do
            if (self.rowTooltipFn and Row.isHovered) then
                UI:hideTooltip(Row);
                self:showRowTooltip(Row);
            end
        end
    end

    return self;
end

--- Scroll just far enough to show the item, or put it at the top
---
---@param itemIndex number
---@param atTop? boolean
---@return table
function List:reveal(itemIndex, atTop)
    local position = itemIndex - self.pinnedCount;

    if (position < 1 or self.isCollapsed) then
        return self;
    end

    if (atTop or position <= self.offset) then
        self.offset = position - 1;
    elseif (position > self.offset + self.maxRowsValue) then
        self.offset = position - self.maxRowsValue;
    end

    return self:refresh();
end

--- Whether an item is on one of the rows that show right now
---
---@param itemIndex number
---@return boolean
function List:isItemShown(itemIndex)
    if (itemIndex <= self.pinnedCount) then
        return true;
    end

    local position = itemIndex - self.pinnedCount;

    return not self.isCollapsed and position > self.offset and position <= self.offset + self.maxRowsValue;
end

--[[ RENDERING ]]

---@return number
function List:maxOffset()
    if (self.isCollapsed or not self.Items) then
        return 0;
    end

    return math.max(0, #self.Items - self.pinnedCount - self.maxRowsValue);
end

--- How far the scrolling rows stay from the right edge (more while the scrollbar shows), to line up a column header
---
---@return number
function List:rowInset()
    return self.rowRightInset or 1;
end

---@return number
function List:currentRowHeight()
    return self.rowHeightValue or self:theme().List.rowHeight;
end

--- Fill and position the visible rows
---
---@return table
function List:refresh()
    if (not self.Items) then
        return self;
    end

    local Theme = self:theme();

    -- Row builders and fillers get the list's stylesheet too
    if (UI.Theme ~= Theme) then
        return UI:withTheme(Theme, self.refresh, self);
    end

    local Style = Theme.List;
    local rowHeight = self:currentRowHeight();
    local Items = self.Items;
    local scrollingItems = math.max(0, #Items - self.pinnedCount);
    local hasScrollbar = not self.isCollapsed and scrollingItems > self.maxRowsValue;
    local rightInset = hasScrollbar and UI:scrollBarWidth() or 1;
    local visible, LastRow = 0, nil;
    local y, pinnedHeight = Style.padding, 0;

    self.rowRightInset = rightInset;
    self.offset = math.min(self.offset, self:maxOffset());

    for slot = 1, self.pinnedCount + self.maxRowsValue do
        local itemIndex = slot;
        local isPinned = slot <= self.pinnedCount;

        if (not isPinned) then
            itemIndex = slot + self.offset;
        end

        local Item = Items[itemIndex];
        local showRow = Item ~= nil and (isPinned or not self.isCollapsed);
        local Row = (showRow or self.Rows[slot]) and self:row(slot);

        if (showRow) then
            local height = self:heightOf(Item);

            Row:ClearAllPoints();
            Row:SetPoint("TOPLEFT", self, "TOPLEFT", 1, -y);
            Row:SetPoint("TOPRIGHT", self, "TOPRIGHT", isPinned and -1 or -rightInset, -y);
            Row:SetHeight(height);
            y = y + height;
            if (isPinned) then
                pinnedHeight = pinnedHeight + height;
            end
            Row.Item = Item;
            Row.selected = false;
            Row.hasControls = false;

            if (self.rowFillerFn) then
                self.rowFillerFn(Row, Item, itemIndex, self);
            end

            Row:Show();
            visible = visible + 1;
            LastRow = Row;
        elseif (Row) then
            Row:Hide();
            Row.Item = nil;
        end
    end

    -- Rows left over from a higher maxRows
    for slot = self.pinnedCount + self.maxRowsValue + 1, #self.Rows do
        self.Rows[slot]:Hide();
        self.Rows[slot].Item = nil;
    end

    local showDivider = self.pinnedCount > 0 and visible > self.pinnedCount;
    self.Divider:SetShown(showDivider);

    if (showDivider) then
        local dividerY = Style.padding + pinnedHeight;
        self.Divider:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -dividerY);
        self.Divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, -dividerY);
    end

    -- Room for the tallest rows that can scroll into view at once
    local scrollingHeight = y - Style.padding - pinnedHeight;
    if (hasScrollbar) then
        scrollingHeight = self.maxRowsValue * rowHeight;

        if (self.rowHeightFn) then
            local Extra = {};
            for index = self.pinnedCount + 1, #Items do
                local extra = self:heightOf(Items[index]) - rowHeight;
                if (extra > 0) then
                    table.insert(Extra, extra);
                end
            end

            table.sort(Extra, function (a, b) return a > b; end);
            for index = 1, math.min(#Extra, self.maxRowsValue) do
                scrollingHeight = scrollingHeight + Extra[index];
            end
        end
    end

    self:refreshScrollbar(hasScrollbar, scrollingHeight, scrollingItems, pinnedHeight);
    self:placeControls(LastRow);

    if (self.Empty) then
        self:refreshEmptyText();
    end

    for _, Row in ipairs(self.Rows) do
        if (Row:IsShown()) then
            styleRow(Row);
        end
    end

    local height = visible > 0 and Style.padding * 2 + pinnedHeight + scrollingHeight or 0;
    height = math.max(height, self.minHeightValue or 0);

    if (visible > 0 and not self.isCollapsed and self.minRowsValue) then
        height = math.max(height, Style.padding * 2 + self.minRowsValue * rowHeight);
    end

    if (height ~= self.contentHeight) then
        self.contentHeight = height;
        self:SetHeight(math.max(height, 1));
        self:invalidate();
    end

    -- With nothing to scroll the wheel goes to what's behind the list, like the settings page around it
    self:EnableMouseWheel(self:maxOffset() > 0);

    return self;
end

---@param shown boolean
---@param scrollingHeight number Height of the scrolling part
---@param scrollingItems number
---@param pinnedHeight number
---@return nil
function List:refreshScrollbar(shown, scrollingHeight, scrollingItems, pinnedHeight)
    if (not shown) then
        self.ScrollBar:Hide();
        return;
    end

    local top = self:theme().List.padding + pinnedHeight + 6;

    self.ScrollBar:ClearAllPoints();
    self.ScrollBar:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -top);
    self.ScrollBar:SetHeight(scrollingHeight - 10);
    self.ScrollBar:update(self.maxRowsValue, scrollingItems, self.offset / math.max(1, self:maxOffset()));
end

--- Keep the controls (e.g. an expand toggle) on the right edge of the last visible row
---
---@param Row table|nil
---@return nil
function List:placeControls(Row)
    local Controls = self.Controls;

    Controls:SetShown(Row ~= nil);

    if (not Row) then
        return;
    end

    Row.hasControls = true;
    Controls:ClearAllPoints();
    Controls:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Controls:SetHeight(self:currentRowHeight());

    if (self.onControlsPlacedHandler) then
        self.onControlsPlacedHandler(self, Row);
    end
end

--- Called with (List, Row) after the controls moved to a row
---
---@param handler function|nil
---@return table
function List:onControlsPlaced(handler)
    self.onControlsPlacedHandler = handler;

    return self;
end

---@param Theme table
---@return nil
function List:applyStyle(Theme)
    local Style = Theme.List;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);
    self.Divider:SetColorTexture(unpack(Style.divider));

    for _, Row in ipairs(self.Rows) do
        styleRow(Row);
    end

    if (self.Empty) then
        self:placeEmptyText();
    end

    self:refresh();
end

---@return number, number
function List:naturalSize()
    return self.fixedWidth or self:GetWidth(), self.fixedHeight or self.contentHeight or 0;
end

---@param delta number
---@return nil
local function handleMouseWheel(self, delta)
    if (not self.isCollapsed) then
        self:scrollBy(delta);
    end
end

--- Center a row's name and sub line (Row.Name and Row.Sub) on the row, from its edges or between two regions
---
---@param Row table
---@param hasSub boolean Hides the sub line and centers the name without one
---@param Options? table After and Before (the regions), left and right (distance to the edge, left = false for none), Name and Sub (other texts)
---@return nil
function UI:placeLines(Row, hasSub, Options)
    Options = Options or {};

    local Style = self:theme().List;
    local Name, Sub = Options.Name or Row.Name, Options.Sub or Row.Sub;
    local shift = hasSub and Style.lineShift or 0;

    for _, Text in ipairs({ Name, Sub, }) do
        local y = Text == Name and shift or -shift;

        Text:ClearAllPoints();

        if (Options.After) then
            Text:SetPoint("LEFT", Options.After, "RIGHT", Style.lineGap, y);
        elseif (Options.left ~= false) then
            Text:SetPoint("LEFT", Row, "LEFT", Options.left or Style.lineInset, y);
        end

        if (Options.Before) then
            Text:SetPoint("RIGHT", Options.Before, "LEFT", -Style.lineGap, y);
        else
            Text:SetPoint("RIGHT", Row, "RIGHT", -(Options.right or Style.lineInset), y);
        end
    end

    Sub:SetShown(hasSub);
end

--- A rounded, scrollable list with pooled rows: UI.List(Parent):rowBuilder(fn):rowFiller(fn):items(Items)
---
---@param Parent Frame
---@return table
function UI.List(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.Rows = {};
    Frame.Items = nil;
    Frame.offset = 0;
    Frame.pinnedCount = 0;
    Frame.maxRowsValue = 3;
    Frame.isCollapsed = false;
    Frame.Surface = UI:surface(Frame, "card");
    Frame.Divider = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Divider:SetHeight(1);
    Frame.ScrollBar = UI.ScrollBar(Frame):onScroll(function (_, position)
        Frame:scrollBy(Frame.offset - math.floor(Frame:maxOffset() * position + .5));
    end);
    Frame.Controls = CreateFrame("Frame", nil, Frame);
    Frame.Controls:SetSize(16, 16);
    Frame.Controls:SetFrameLevel(Frame:GetFrameLevel() + 10);
    Frame.Controls:Hide();
    Frame:EnableMouseWheel(true);
    Frame:SetScript("OnMouseWheel", handleMouseWheel);

    UI:adopt(Frame, Parent, List);
    Frame:restyle();

    return Frame;
end
