---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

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
    self.position = math.min(1, math.max(0, position));
    self:Show();
    self:place();

    return self;
end

---@return number Height of the thumb
---@return number How far down it is
function ScrollBar:thumb()
    local height = self:GetHeight();
    local thumbHeight = math.min(height, math.max(UI:theme().ScrollBar.minThumb, height * self.fraction));

    -- Lists scroll per row, the thumb keeps following the cursor in between
    return thumbHeight, (height - thumbHeight) * (self.dragPosition or self.position);
end

---@return nil
function ScrollBar:place()
    local thumbHeight, top = self:thumb();

    self.Thumb:SetHeight(math.max(thumbHeight, 1));
    self.Thumb:ClearAllPoints();
    self.Thumb:SetPoint("TOP", self.Track, "TOP", 0, -top);
end

--- How far the cursor is below the top of the bar
---
---@return number|nil
function ScrollBar:cursor()
    local top = self:GetTop();

    if (not top) then
        return nil;
    end

    local _, y = GetCursorPosition();

    return top - y / self:GetEffectiveScale();
end

---@return nil
function ScrollBar:startDrag()
    local cursor = self:cursor();

    if (not cursor) then
        return;
    end

    -- Clicking next to the thumb brings it to the cursor
    local thumbHeight, top = self:thumb();
    local isOnThumb = cursor >= top and cursor <= top + thumbHeight;

    self.grabbedAt = isOnThumb and cursor - top or thumbHeight / 2;
    self.dragPosition = self.position;
    self:SetScript("OnUpdate", ScrollBar.drag);
    self:drag();
    self:restyle();
end

---@return nil
function ScrollBar:drag()
    local cursor = self:cursor();
    local room = self:GetHeight() - self:thumb();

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

---@param Theme table
---@return nil
function ScrollBar:applyStyle(Theme)
    local Style = Theme.ScrollBar;
    local isActive = self.isHovered or self.dragPosition ~= nil;

    self:SetWidth(Style.width + Style.edge * 2);
    self.Track:SetWidth(Style.width);
    self.Track:SetColorTexture(unpack(Style.track));
    self.Thumb:SetWidth(Style.width);
    self.Thumb:SetColorTexture(unpack(isActive and Style.thumbHover or Style.thumb));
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

    Frame.fraction, Frame.position = 1, 0;
    Frame.hoverStyle = true;
    Frame:Hide();
    Frame:EnableMouse(true);
    Frame:SetFrameLevel(Parent:GetFrameLevel() + 5);
    Frame.Track = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Track:SetPoint("TOP");
    Frame.Track:SetPoint("BOTTOM");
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
