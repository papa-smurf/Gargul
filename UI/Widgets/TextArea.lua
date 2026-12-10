---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local SCROLL_LINES = 3;

---@class UITextArea
local TextArea = {};

---@param value? string
---@return table
function TextArea:text(value)
    self.value = value or "";
    self.EditBox:SetText(self.value);

    return self;
end

---@return string
function TextArea:getText()
    return self.value;
end

--- Read only text can still be selected and copied
---
---@param readOnly? boolean
---@return table
function TextArea:readOnly(readOnly)
    self.isReadOnly = readOnly ~= false;

    return self;
end

--- Jump to the end and stay there while text is added, until the player scrolls up
---
---@return table
function TextArea:scrollToBottom()
    self.followEnd = true;
    self.Scroll:SetVerticalScroll(self.Scroll:GetVerticalScrollRange());

    return self;
end

---@param delta number Positive scrolls up
---@return table
function TextArea:scrollBy(delta)
    local Scroll = self.Scroll;
    local offset = Scroll:GetVerticalScroll() - delta * self.lineHeight * SCROLL_LINES;

    Scroll:SetVerticalScroll(math.max(0, math.min(Scroll:GetVerticalScrollRange(), offset)));

    return self;
end

---@return nil
function TextArea:refreshScrollbar()
    local Scroll, Track, Thumb = self.Scroll, self.ScrollTrack, self.ScrollThumb;
    local range = Scroll:GetVerticalScrollRange();
    local shown = range > 0;

    Track:SetShown(shown);
    Thumb:SetShown(shown);

    if (not shown) then
        return;
    end

    local trackHeight = Track:GetHeight();
    local visible = Scroll:GetHeight();
    local thumbHeight = math.max(10, trackHeight * visible / (visible + range));

    Thumb:SetHeight(thumbHeight);
    Thumb:ClearAllPoints();
    Thumb:SetPoint("TOPLEFT", Track, "TOPLEFT", 0, -(trackHeight - thumbHeight) * (Scroll:GetVerticalScroll() / range));
end

---@param Theme table
---@return nil
function TextArea:applyStyle(Theme)
    local Style = Theme.TextArea;
    local padding = Style.padding;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);
    self.lineHeight = math.ceil(UI:applyFont(self.EditBox, "regular", Style.size) * 1.3);
    self.EditBox:SetTextColor(unpack(Style.color));
    self.Scroll:ClearAllPoints();
    self.Scroll:SetPoint("TOPLEFT", self, "TOPLEFT", padding, -padding);
    self.Scroll:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(padding + Style.scrollWidth), padding);
    self.ScrollTrack:SetColorTexture(unpack(Style.scrollTrack));
    self.ScrollThumb:SetColorTexture(unpack(Style.scrollThumb));
    self.ScrollTrack:SetWidth(Style.scrollWidth);
    self.ScrollThumb:SetWidth(Style.scrollWidth);
    self:refreshScrollbar();
end

---@return number, number
function TextArea:naturalSize()
    return self.fixedWidth or self:GetWidth(), self.fixedHeight or UI:theme().TextArea.height;
end

--- A scrollable, multi-line text box, read only by default: UI.TextArea(Parent):text(log):scrollToBottom()
---
---@param Parent Frame
---@return table
function UI.TextArea(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.value = "";
    Frame.isReadOnly = true;
    Frame.followEnd = true;
    Frame.lineHeight = 14;
    Frame.Surface = UI:surface(Frame, "card");

    local Scroll = CreateFrame("ScrollFrame", nil, Frame);
    local EditBox = CreateFrame("EditBox", nil, Scroll);
    EditBox:SetMultiLine(true);
    EditBox:SetAutoFocus(false);
    EditBox:SetMaxLetters(0);
    EditBox:SetTextInsets(0, 0, 0, 0);
    EditBox:SetSize(1, 1);
    Scroll:SetScrollChild(EditBox);
    Frame.Scroll, Frame.EditBox = Scroll, EditBox;

    Frame.ScrollTrack = Frame:CreateTexture(nil, "ARTWORK");
    Frame.ScrollTrack:SetPoint("TOPRIGHT", Frame, "TOPRIGHT", -3, -6);
    Frame.ScrollTrack:SetPoint("BOTTOMRIGHT", Frame, "BOTTOMRIGHT", -3, 6);
    Frame.ScrollThumb = Frame:CreateTexture(nil, "OVERLAY");

    EditBox:SetScript("OnEscapePressed", EditBox.ClearFocus);
    EditBox:SetScript("OnTextChanged", function (_, userInput)
        if (userInput and Frame.isReadOnly) then
            EditBox:SetText(Frame.value);
        end

        Scroll:UpdateScrollChildRect();
    end);

    Scroll:EnableMouse(true);
    Scroll:EnableMouseWheel(true);
    Scroll:SetScript("OnMouseDown", function ()
        EditBox:SetFocus();
    end);
    Scroll:SetScript("OnMouseWheel", function (_, delta)
        Frame:scrollBy(delta);
    end);
    Scroll:SetScript("OnSizeChanged", function (_, width)
        EditBox:SetWidth(math.max(width, 1));
        Frame:refreshScrollbar();
    end);
    Scroll:SetScript("OnScrollRangeChanged", function (_, _, range)
        range = range or Scroll:GetVerticalScrollRange();
        Scroll:SetVerticalScroll(Frame.followEnd and range or math.min(Scroll:GetVerticalScroll(), range));
        Frame:refreshScrollbar();
    end);
    Scroll:SetScript("OnVerticalScroll", function (_, offset)
        Frame.followEnd = offset >= Scroll:GetVerticalScrollRange() - 1;
        Frame:refreshScrollbar();
    end);

    UI:adopt(Frame, Parent, TextArea);
    Frame:restyle();

    return Frame;
end
