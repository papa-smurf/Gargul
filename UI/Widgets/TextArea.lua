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
    self.cursorX = nil; -- The cursor moves along with new text, don't scroll to it
    self.EditBox:SetText(self.value);
    self:refreshPlaceholder();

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

--- Shown in the empty box while it doesn't have focus
---
---@param value? string
---@return table
function TextArea:placeholder(value)
    self.Placeholder:SetText(value or "");
    self:refreshPlaceholder();

    return self;
end

--- Called with (TextArea, text) when the player types or pastes (editable text areas only)
---
---@param handler function|nil
---@return table
function TextArea:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

---@return table
function TextArea:focus()
    self.EditBox:SetFocus();

    return self;
end

--- Whether the view jumps to the end when text is added (default), turn off for text people type or paste
---
---@param stick boolean
---@return table
function TextArea:stickToEnd(stick)
    self.sticksToEnd = stick and true or false;
    self.followEnd = self.sticksToEnd;

    return self;
end

---@return nil
function TextArea:refreshPlaceholder()
    self.Placeholder:SetShown(not self.hasFocus and self.value == "");
end

--- Jump to the end and stay there while text is added, until the player scrolls up
---
---@return table
function TextArea:scrollToBottom()
    self.followEnd = self.sticksToEnd;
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

--- Keep the cursor in view while the player types or moves it
---
---@param x number
---@param y number Below the top of the text, negative
---@param height number
---@return nil
function TextArea:followCursor(x, y, height)
    local moved = self.cursorX ~= nil and (x ~= self.cursorX or y ~= self.cursorY);
    self.cursorX, self.cursorY = x, y;

    -- Not after text(), and not when the player only scrolled
    if (not moved or self.isReadOnly or not self.hasFocus) then
        return;
    end

    local Scroll = self.Scroll;
    local top, offset, visible = -y, Scroll:GetVerticalScroll(), Scroll:GetHeight();

    if (top < offset) then
        Scroll:SetVerticalScroll(math.max(0, top));
    elseif (top + height > offset + visible) then
        -- A new line isn't part of the scroll range yet
        Scroll:UpdateScrollChildRect();
        Scroll:SetVerticalScroll(top + height - visible);
    end
end

---@return nil
function TextArea:refreshScrollbar()
    local range = self.Scroll:GetVerticalScrollRange();
    local visible = self.Scroll:GetHeight();

    self.ScrollBar:update(visible, visible + range, range > 0 and self.Scroll:GetVerticalScroll() / range or 0);
end

---@param Theme table
---@return nil
function TextArea:applyStyle(Theme)
    local Style = Theme.TextArea;
    local padding = Style.padding;
    local right = padding + Theme.ScrollBar.width;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);
    self.lineHeight = math.ceil(UI:applyFont(self.EditBox, "regular", Style.size) * 1.3);
    self.EditBox:SetTextColor(unpack(Style.color));
    UI:applyFont(self.Placeholder, "regular", Style.size);
    self.Placeholder:SetTextColor(unpack(Style.placeholder or Style.color));
    self.Placeholder:ClearAllPoints();
    self.Placeholder:SetPoint("TOPLEFT", self, "TOPLEFT", padding, -padding);
    self.Placeholder:SetPoint("TOPRIGHT", self, "TOPRIGHT", -right, -padding);
    self.Scroll:ClearAllPoints();
    self.Scroll:SetPoint("TOPLEFT", self, "TOPLEFT", padding, -padding);
    self.Scroll:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -right, padding);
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
    Frame.sticksToEnd = true;
    Frame.followEnd = true;
    Frame.lineHeight = 14;
    Frame.Surface = UI:surface(Frame, "card");
    Frame.Placeholder = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Placeholder:SetJustifyH("LEFT");
    Frame.Placeholder:SetJustifyV("TOP");

    local Scroll = CreateFrame("ScrollFrame", nil, Frame);
    local EditBox = CreateFrame("EditBox", nil, Scroll);
    EditBox:SetMultiLine(true);
    EditBox:SetAutoFocus(false);
    EditBox:SetMaxLetters(0);
    EditBox:SetTextInsets(0, 0, 0, 0);
    EditBox:SetSize(1, 1);
    Scroll:SetScrollChild(EditBox);
    Frame.Scroll, Frame.EditBox = Scroll, EditBox;

    Frame.ScrollBar = UI.ScrollBar(Frame):onScroll(function (_, position)
        Scroll:SetVerticalScroll(Scroll:GetVerticalScrollRange() * position);
    end);
    Frame.ScrollBar:SetPoint("TOPRIGHT", Frame, "TOPRIGHT", 0, -6);
    Frame.ScrollBar:SetPoint("BOTTOMRIGHT", Frame, "BOTTOMRIGHT", 0, 6);

    EditBox:SetScript("OnEscapePressed", EditBox.ClearFocus);
    EditBox:SetScript("OnEditFocusGained", function ()
        Frame.hasFocus = true;
        Frame:refreshPlaceholder();
    end);
    EditBox:SetScript("OnEditFocusLost", function ()
        Frame.hasFocus = false;
        Frame:refreshPlaceholder();
    end);
    EditBox:SetScript("OnTextChanged", function (_, userInput)
        if (userInput and Frame.isReadOnly) then
            EditBox:SetText(Frame.value);
        elseif (userInput) then
            Frame.value = EditBox:GetText() or "";
            Frame:refreshPlaceholder();

            if (Frame.onChangeHandler) then
                Frame.onChangeHandler(Frame, Frame.value);
            end
        end

        Scroll:UpdateScrollChildRect();
    end);

    EditBox:SetScript("OnCursorChanged", function (_, x, y, _, height)
        Frame:followCursor(x, y, height);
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
        Frame.followEnd = Frame.sticksToEnd and offset >= Scroll:GetVerticalScrollRange() - 1;
        Frame:refreshScrollbar();
    end);

    UI:adopt(Frame, Parent, TextArea);
    Frame:restyle();

    return Frame;
end
