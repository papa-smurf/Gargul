---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIScroll
local Scroll = {};

---@return number
function Scroll:range()
    return math.max(0, (self.Content.contentHeight or 0) - self.Frame:GetHeight());
end

---@return number
function Scroll:offset()
    return self.Frame:GetVerticalScroll();
end

---@param offset number
---@return table
function Scroll:scrollTo(offset)
    self.Frame:SetVerticalScroll(math.max(0, math.min(self:range(), offset or 0)));
    self:refreshScrollbar();

    return self;
end

---@param delta number Positive scrolls up
---@return table
function Scroll:scrollBy(delta)
    return self:scrollTo(self:offset() - delta * UI:theme().Scroll.step);
end

---@return table
function Scroll:scrollToTop()
    return self:scrollTo(0);
end

--- Scroll so Child (anything inside the content) sits near the top
---
---@param Child Frame
---@return table
function Scroll:reveal(Child)
    UI:flush();

    local top, childTop = self.Content:GetTop(), Child and Child:GetTop();
    if (top and childTop) then
        self:scrollTo(top - childTop - UI:space("md"));
    end

    return self;
end

---@return nil
function Scroll:refreshScrollbar()
    local range = self:range();
    local shown = range > 0;

    self.ScrollTrack:SetShown(shown);
    self.ScrollThumb:SetShown(shown);

    if (not shown) then
        return;
    end

    local trackHeight = self.ScrollTrack:GetHeight();
    local visible = self.Frame:GetHeight();
    local thumbHeight = math.max(16, trackHeight * visible / (visible + range));

    self.ScrollThumb:SetHeight(thumbHeight);
    self.ScrollThumb:ClearAllPoints();
    self.ScrollThumb:SetPoint("TOPRIGHT", self.ScrollTrack, "TOPRIGHT", 0, -(trackHeight - thumbHeight) * (self:offset() / range));
end

---@param Theme table
---@return nil
function Scroll:applyStyle(Theme)
    local Style = Theme.Scroll;

    self.ScrollTrack:SetColorTexture(unpack(Style.scrollTrack));
    self.ScrollThumb:SetColorTexture(unpack(Style.scrollThumb));
    self.ScrollTrack:SetWidth(Style.scrollWidth);
    self.ScrollThumb:SetWidth(Style.scrollWidth);
    self.Frame:ClearAllPoints();
    self.Frame:SetPoint("TOPLEFT");
    self.Frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(Style.scrollWidth + Style.gutter), 0);
    self:refreshScrollbar();
end

---@return number, number
function Scroll:naturalSize()
    return self.fixedWidth or self:GetWidth(), self.fixedHeight or UI:theme().Scroll.height;
end

--- A scrolling area with a Stack inside: UI.Scroll(Parent):height(400), add widgets to Scroll.Content
---
---@param Parent Frame
---@return table
function UI.Scroll(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    local ScrollFrame = CreateFrame("ScrollFrame", nil, Frame);
    Frame.Frame = ScrollFrame;

    -- Not inside a container, so it lays itself out and only its height comes from its children
    local Content = UI.Stack(ScrollFrame);
    Content:SetSize(1, 1);
    ScrollFrame:SetScrollChild(Content);
    Frame.Content = Content;

    Frame.ScrollTrack = Frame:CreateTexture(nil, "ARTWORK");
    Frame.ScrollTrack:SetPoint("TOPRIGHT", Frame, "TOPRIGHT", 0, -2);
    Frame.ScrollTrack:SetPoint("BOTTOMRIGHT", Frame, "BOTTOMRIGHT", 0, 2);
    Frame.ScrollThumb = Frame:CreateTexture(nil, "OVERLAY");

    Content:onLayout(function (_, _, height)
        Content.contentHeight = height;
        Frame:scrollTo(Frame:offset());
    end);

    ScrollFrame:EnableMouseWheel(true);
    ScrollFrame:SetScript("OnMouseWheel", function (_, delta)
        Frame:scrollBy(delta);
    end);
    ScrollFrame:SetScript("OnSizeChanged", function (_, width)
        Content:width(math.max(math.floor(width), 1));
        Frame:refreshScrollbar();
    end);

    UI:adopt(Frame, Parent, Scroll);
    Frame:restyle();

    return Frame;
end
