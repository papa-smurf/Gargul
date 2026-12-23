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
    local visible = self.Frame:GetHeight();

    self.ScrollBar:update(visible, visible + range, range > 0 and self:offset() / range or 0);
end

---@param Theme table
---@return nil
function Scroll:applyStyle(Theme)
    local BarStyle = Theme.ScrollBar;

    self.Frame:ClearAllPoints();
    self.Frame:SetPoint("TOPLEFT");
    self.Frame:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(BarStyle.width + Theme.Scroll.gutter), 0);

    -- The visible bar lines up with our right edge, the room to grab it sticks out
    self.ScrollBar:ClearAllPoints();
    self.ScrollBar:SetPoint("TOPRIGHT", self, "TOPRIGHT", BarStyle.edge, -2);
    self.ScrollBar:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", BarStyle.edge, 2);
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

    Frame.ScrollBar = UI.ScrollBar(Frame):onScroll(function (_, position)
        Frame:scrollTo(Frame:range() * position);
    end);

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
