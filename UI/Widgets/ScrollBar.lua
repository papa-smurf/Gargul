---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

-- A click on an arrow scrolls this part of what's visible
local STEP = .2;

---@class UIScrollBar
local ScrollBar = {};

--- Called with (ScrollBar, position) while the player drags, position goes from 0 (top) to 1 (bottom)
---
---@param handler function|nil
---@return table
function ScrollBar:onScroll(handler)
    self.onScrollHandler = handler;

    return self;
end

--- Show how much of the content is visible and where we are, hides when everything fits
---
---@param visible number Visible part, in any unit (rows, pixels)
---@param total number Everything there is, in the same unit
---@param position number From 0 (top) to 1 (bottom)
---@return table
function ScrollBar:update(visible, total, position)
    if (visible <= 0 or total <= visible) then
        self:Hide();

        return self;
    end

    self.fraction = visible / total;
    self.step = visible * STEP / (total - visible);
    self.position = math.min(1, math.max(0, position));
    self:Show();
    self:place();

    return self;
end

--- The room for an arrow at both ends, short bars don't get arrows
---
---@return number
function ScrollBar:arrowRoom()
    local Art = self.hasArt and self:theme().ScrollBar.art;

    return Art and self:GetHeight() >= Art.minHeight and Art.arrowRoom or 0;
end

---@return number Height of the thumb
---@return number How far down the track it is
---@return number Height of the track
function ScrollBar:thumb()
    local height = self:GetHeight() - self:arrowRoom() * 2;
    local thumbHeight = math.min(height, math.max(UI:theme().ScrollBar.minThumb, height * self.fraction));

    -- Lists scroll per row, the thumb keeps following the cursor in between
    return thumbHeight, (height - thumbHeight) * (self.dragPosition or self.position), height;
end

---@return nil
function ScrollBar:place()
    local thumbHeight, top = self:thumb();
    local room = self:arrowRoom();

    self.Track:ClearAllPoints();
    self.Track:SetPoint("TOP", self, "TOP", 0, -room);
    self.Track:SetPoint("BOTTOM", self, "BOTTOM", 0, room);

    if (self.Art) then
        self.Art.Up:SetShown(room > 0);
        self.Art.Down:SetShown(room > 0);
    end

    self.Thumb:SetHeight(math.max(thumbHeight, 1));
    self.Thumb:ClearAllPoints();
    self.Thumb:SetPoint("TOP", self.Track, "TOP", 0, -top);
end

--- How far the cursor is below the top of the track
---
---@return number|nil
function ScrollBar:cursor()
    local top = self:GetTop();

    if (not top) then
        return nil;
    end

    local _, y = GetCursorPosition();

    return top - self:arrowRoom() - y / self:GetEffectiveScale();
end

---@return nil
function ScrollBar:startDrag()
    local cursor = self:cursor();

    if (not cursor) then
        return;
    end

    local thumbHeight, top, height = self:thumb();

    if (self:arrowRoom() > 0 and (cursor < 0 or cursor > height)) then
        self:scrollStep(cursor < 0 and -1 or 1);
        return;
    end

    -- Clicking next to the thumb brings it to the cursor
    local isOnThumb = cursor >= top and cursor <= top + thumbHeight;

    self.grabbedAt = isOnThumb and cursor - top or thumbHeight / 2;
    self.dragPosition = self.position;
    self:SetScript("OnUpdate", ScrollBar.drag);
    self:drag();
    self:restyle();
end

--- A click on one of the arrows
---
---@param direction number -1 is up, 1 is down
---@return nil
function ScrollBar:scrollStep(direction)
    if (self.onScrollHandler) then
        self.onScrollHandler(self, math.min(1, math.max(0, self.position + direction * self.step)));
    end
end

---@return nil
function ScrollBar:drag()
    local cursor = self:cursor();
    local thumbHeight, _, height = self:thumb();
    local room = height - thumbHeight;

    if (not cursor or room <= 0) then
        return;
    end

    local position = math.min(1, math.max(0, (cursor - self.grabbedAt) / room));

    if (position == self.dragPosition) then
        return;
    end

    self.dragPosition = position;
    self:place();

    if (self.onScrollHandler) then
        self.onScrollHandler(self, position);
    end
end

---@return nil
function ScrollBar:stopDrag()
    if (not self.dragPosition) then
        return;
    end

    self.dragPosition = nil;
    self:SetScript("OnUpdate", nil);
    self:place();
    self:restyle();
end

--- A top, a stretched middle and a bottom
---
---@param Owner table
---@param Anchor table
---@param layer string
---@return table
local function createColumn(Owner, Anchor, layer)
    local Column = {};
    for i = 1, 3 do
        Column[i] = Owner:CreateTexture(nil, layer, nil, 1);
    end

    local Top, Middle, Bottom = unpack(Column);
    Top:SetPoint("TOPLEFT", Anchor, "TOPLEFT");
    Top:SetPoint("TOPRIGHT", Anchor, "TOPRIGHT");
    Bottom:SetPoint("BOTTOMLEFT", Anchor, "BOTTOMLEFT");
    Bottom:SetPoint("BOTTOMRIGHT", Anchor, "BOTTOMRIGHT");
    Middle:SetPoint("TOPLEFT", Top, "BOTTOMLEFT");
    Middle:SetPoint("BOTTOMRIGHT", Bottom, "TOPRIGHT");

    return Column;
end

---@param Column table
---@param Names table
---@param capHeight number
---@return nil
local function styleColumn(Column, Names, capHeight)
    for i, Texture in ipairs(Column) do
        UI:setAtlas(Texture, Names[i]);
        Texture:SetHeight(capHeight);
    end
end

--- The game's own scrollbar, when the theme and the client have it
---
---@param Art? table track, thumb and thumbHover (top, middle, bottom), capHeight, up, down, arrowWidth, arrowHeight, arrowRoom, minHeight
---@param isActive boolean
---@return nil
function ScrollBar:applyArt(Art, isActive)
    self.hasArt = Art ~= nil and UI:atlasInfo(Art.up) ~= nil;

    if (self.hasArt and not self.Art) then
        self.Art = {
            Track = createColumn(self, self.Track, "ARTWORK"),
            Thumb = createColumn(self, self.Thumb, "OVERLAY"),
            Up = self:CreateTexture(nil, "ARTWORK"),
            Down = self:CreateTexture(nil, "ARTWORK"),
        };
        self.Art.Up:SetPoint("TOP");
        self.Art.Down:SetPoint("BOTTOM");
    end

    if (not self.Art) then
        return;
    end

    for i = 1, 3 do
        self.Art.Track[i]:SetShown(self.hasArt);
        self.Art.Thumb[i]:SetShown(self.hasArt);
    end

    if (self.hasArt) then
        styleColumn(self.Art.Track, Art.track, Art.capHeight);
        styleColumn(self.Art.Thumb, isActive and Art.thumbHover or Art.thumb, Art.capHeight);
        UI:setAtlas(self.Art.Up, Art.up);
        UI:setAtlas(self.Art.Down, Art.down);
        self.Art.Up:SetSize(Art.arrowWidth, Art.arrowHeight);
        self.Art.Down:SetSize(Art.arrowWidth, Art.arrowHeight);
    end
end

---@param Theme table
---@return nil
function ScrollBar:applyStyle(Theme)
    local Style = Theme.ScrollBar;
    local isActive = self.isHovered or self.dragPosition ~= nil;

    self:applyArt(Style.art, isActive);

    local clear = Theme.color.clear;
    self:SetWidth(Style.width + Style.edge * 2);
    self.Track:SetWidth(Style.width);
    self.Track:SetColorTexture(unpack(self.hasArt and clear or Style.track));
    self.Thumb:SetWidth(Style.width);
    self.Thumb:SetColorTexture(unpack((self.hasArt and clear) or (isActive and Style.thumbHover) or Style.thumb));
    self:place();
end

--- The width a scrollbar takes up, including the room next to it that can also be grabbed
---
---@return number
function UI:scrollBarWidth()
    local Style = self:theme().ScrollBar;

    return Style.width + Style.edge * 2;
end

--- The scrollbar of List, TextArea and Scroll. Anchor its right side and give it a height, then update() it
---
---@param Parent Frame
---@return table
function UI.ScrollBar(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.fraction, Frame.position, Frame.step = 1, 0, 0;
    Frame.hoverStyle = true;
    Frame:Hide();
    Frame:EnableMouse(true);
    Frame:SetFrameLevel(Parent:GetFrameLevel() + 5);
    Frame.Track = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Thumb = Frame:CreateTexture(nil, "OVERLAY");

    UI:adopt(Frame, nil, ScrollBar);
    UI:enableWidgetScripts(Frame);
    Frame:SetScript("OnMouseDown", function (_, mouseButton)
        if (mouseButton == "LeftButton") then
            Frame:startDrag();
        end
    end);
    Frame:SetScript("OnMouseUp", ScrollBar.stopDrag);
    Frame:SetScript("OnHide", ScrollBar.stopDrag);
    Frame:SetScript("OnSizeChanged", ScrollBar.place);
    Frame:restyle();

    return Frame;
end
