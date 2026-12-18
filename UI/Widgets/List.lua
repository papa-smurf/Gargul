---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIList
local List = {};

--[[ ROWS ]]

---@param Row table
---@return nil
local function styleRow(Row)
    local Style = UI:theme().List;
    local Color = Style.rowClear;

    if (Row.isHovered) then
        Color = Style.rowHover;
    elseif (Row.selected) then
        Color = Style.rowSelected;
    end

    Row.Background:colors(Color);
    Row.Marker:SetShown(Row.selected and true or false);
end

---@param Row table
---@return nil
local function rowEnter(Row)
    Row.isHovered = true;
    styleRow(Row);
end

---@param Row table
---@return nil
local function rowLeave(Row)
    Row.isHovered = false;
    styleRow(Row);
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
    Row.Background = UI:surface(Row, UI:theme().List.rowRadius, {
        noRing = true,
        Insets = { left = 3, right = 3, top = 1, bottom = 1, },
    });
    Row.Marker = Row:CreateTexture(nil, "ARTWORK");
    Row.Marker:SetSize(2, 14);
    Row.Marker:SetPoint("LEFT", Row, "LEFT", 5, 0);
    Row:SetScript("OnEnter", rowEnter);
    Row:SetScript("OnLeave", rowLeave);
    Row:SetScript("OnClick", rowClick);
    Row:Hide();

    if (self.rowBuilderFn) then
        self.rowBuilderFn(Row, self);
    end

    self.Rows[index] = Row;
    self:styleRows();

    return Row;
end

---@return nil
function List:styleRows()
    local Style = UI:theme().List;

    for _, Row in ipairs(self.Rows) do
        Row.Background.Fill.radiusKey = Style.rowRadius;
        Row.Background:apply();
        Row.Marker:SetColorTexture(unpack(Style.marker));
        styleRow(Row);
    end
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

---@param height number
---@return table
function List:rowHeight(height)
    self.rowHeightValue = height;

    return self:refresh();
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

---@return boolean
function List:isExpanded()
    return not self.isCollapsed;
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

--[[ RENDERING ]]

---@return number
function List:maxOffset()
    if (self.isCollapsed) then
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
    return self.rowHeightValue or UI:theme().List.rowHeight;
end

--- Fill and position the visible rows
---
---@return table
function List:refresh()
    if (not self.Items) then
        return self;
    end

    local Style = UI:theme().List;
    local rowHeight = self:currentRowHeight();
    local Items = self.Items;
    local scrollingItems = math.max(0, #Items - self.pinnedCount);
    local hasScrollbar = not self.isCollapsed and scrollingItems > self.maxRowsValue;
    local rightInset = hasScrollbar and Style.scrollWidth + 6 or 1;
    local visible, LastRow = 0, nil;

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
            local y = Style.padding + visible * rowHeight;

            Row:ClearAllPoints();
            Row:SetPoint("TOPLEFT", self, "TOPLEFT", 1, -y);
            Row:SetPoint("TOPRIGHT", self, "TOPRIGHT", isPinned and -1 or -rightInset, -y);
            Row:SetHeight(rowHeight);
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
        local y = Style.padding + self.pinnedCount * rowHeight;
        self.Divider:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -y);
        self.Divider:SetPoint("TOPRIGHT", self, "TOPRIGHT", -10, -y);
    end

    self:refreshScrollbar(hasScrollbar, visible - self.pinnedCount, scrollingItems);
    self:placeControls(LastRow);

    for _, Row in ipairs(self.Rows) do
        if (Row:IsShown()) then
            styleRow(Row);
        end
    end

    local height = visible > 0 and Style.padding * 2 + visible * rowHeight or 0;
    height = math.max(height, self.minHeightValue or 0);

    if (visible > 0 and not self.isCollapsed and self.minRowsValue) then
        height = math.max(height, Style.padding * 2 + self.minRowsValue * rowHeight);
    end

    if (height ~= self.contentHeight) then
        self.contentHeight = height;
        self:SetHeight(math.max(height, 1));
        self:invalidate();
    end

    return self;
end

---@param shown boolean
---@param visibleRows number
---@param scrollingItems number
---@return nil
function List:refreshScrollbar(shown, visibleRows, scrollingItems)
    self.ScrollTrack:SetShown(shown);
    self.ScrollThumb:SetShown(shown);

    if (not shown) then
        return;
    end

    local Style = UI:theme().List;
    local rowHeight = self:currentRowHeight();
    local top = Style.padding + self.pinnedCount * rowHeight + 6;
    local trackHeight = visibleRows * rowHeight - 10;
    local thumbHeight = math.max(10, trackHeight * (self.maxRowsValue / scrollingItems));
    local maxOffset = self:maxOffset();
    local thumbOffset = maxOffset > 0 and (trackHeight - thumbHeight) * (self.offset / maxOffset) or 0;

    self.ScrollTrack:ClearAllPoints();
    self.ScrollTrack:SetPoint("TOPRIGHT", self, "TOPRIGHT", -3, -top);
    self.ScrollTrack:SetHeight(trackHeight);
    self.ScrollThumb:SetHeight(thumbHeight);
    self.ScrollThumb:ClearAllPoints();
    self.ScrollThumb:SetPoint("TOPLEFT", self.ScrollTrack, "TOPLEFT", 0, -thumbOffset);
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
    self.ScrollTrack:SetColorTexture(unpack(Style.scrollTrack));
    self.ScrollThumb:SetColorTexture(unpack(Style.scrollThumb));
    self.ScrollTrack:SetWidth(Style.scrollWidth);
    self.ScrollThumb:SetWidth(Style.scrollWidth);
    self:styleRows();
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
    Frame.ScrollTrack = Frame:CreateTexture(nil, "ARTWORK");
    Frame.ScrollThumb = Frame:CreateTexture(nil, "OVERLAY");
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
