---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local ITEM_ID_DELAY = .8; -- Seconds without typing before an item ID counts as finished

---@class UIInput
local Input = {};

---@param value? string|number
---@return table
function Input:text(value)
    self.EditBox:SetText(value == nil and "" or tostring(value));
    self.cursorAtStart = false;
    self:refreshPlaceholder();

    return self;
end

---@return string
function Input:getText()
    return self.EditBox:GetText() or "";
end

--- Shown in the empty box while it doesn't have focus
---
---@param value? string
---@return table
function Input:placeholder(value)
    self.Placeholder:SetText(value or "");
    self:refreshPlaceholder();

    return self;
end

--- The width that shows the whole placeholder, with the search icon and trailing button
---
---@return number
function Input:placeholderWidth()
    return UI:textWidth(self.Placeholder) + (self.textInsets or 0);
end

--- This box searches or filters something, themes with a search icon show it in front of the text
---
---@return table
function Input:search()
    self.isSearch = true;
    self.styledTheme = nil;

    return self:restyle();
end

--- A small icon button inside the right edge, the text and placeholder stop before it. Hidden while disabled
---
---@param getStyle fun(Theme: table): table Returns { texture, size, iconSize, } from the theme
---@param onClick function Called with (Input)
---@param tooltip? string
---@return table
function Input:trailingButton(getStyle, onClick, tooltip)
    local Button = self.TrailingButton;

    if (not Button) then
        Button = CreateFrame("Button", nil, self);
        Button:SetFrameLevel(self.EditBox:GetFrameLevel() + 2);
        Button.Icon = Button:CreateTexture(nil, "OVERLAY");
        Button.Icon:SetPoint("CENTER");

        Button:SetScript("OnClick", function ()
            if (Button.onClick) then
                Button.onClick(self);
            end
        end);
        Button:SetScript("OnEnter", function ()
            Button.isHovered = true;
            self:refreshPlaceholder();

            if (Button.tooltip) then
                UI:showTooltip(Button, Button.tooltip);
            end
        end);
        Button:SetScript("OnLeave", function ()
            Button.isHovered = false;
            self:refreshPlaceholder();
            UI:hideTooltip(Button);
        end);

        self.TrailingButton = Button;
    end

    Button.getStyle = getStyle;
    Button.onClick = onClick;
    Button.tooltip = tooltip;
    self.styledTheme = nil;

    return self:restyle();
end

--- Show or hide the trailing button, e.g. when there's nothing for it to do
---
---@param shown boolean
---@return table
function Input:trailingButtonShown(shown)
    self.trailingHidden = not shown;
    self.styledTheme = nil;

    return self:restyle();
end

--- Place the trailing button
---
---@param Style table The Input style
---@return number Padding right of the text
function Input:applyTrailingButton(Style)
    local Button = self.TrailingButton;
    local isShown = Button ~= nil and not self.trailingHidden and self.EditBox:IsEnabled();

    if (Button) then
        Button:SetShown(isShown);
    end

    if (not isShown) then
        return Style.paddingX;
    end

    -- The icon sits as far from the right edge as the search icon from the left, the button around it is bigger to click
    local ButtonStyle = Button.getStyle(self:theme());
    local offset = math.max(0, Style.searchIconX - (ButtonStyle.size - ButtonStyle.iconSize) / 2);
    Button:SetSize(ButtonStyle.size, ButtonStyle.size);
    Button:ClearAllPoints();
    Button:SetPoint("RIGHT", self, "RIGHT", -offset, 0);
    Button.Icon:SetTexture(ButtonStyle.texture);
    Button.Icon:SetSize(ButtonStyle.iconSize, ButtonStyle.iconSize);
    Button.Icon:SetDesaturated(ButtonStyle.desaturated == true);
    Button.Style = ButtonStyle;

    return offset + ButtonStyle.size + Style.searchIconGap;
end

--- Called with (Input, text) when the player presses enter
---
---@param handler function|nil
---@return table
function Input:onSubmit(handler)
    self.onSubmitHandler = handler;

    return self;
end

--- Called with (Input, text) while the player types or pastes, not when text() changes it
---
---@param handler function|nil
---@return table
function Input:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

--- Called with (Input) when the box loses focus, e.g. to save or correct what was typed
---
---@param handler function|nil
---@return table
function Input:onBlur(handler)
    self.onBlurHandler = handler;

    return self;
end

--- Lose focus when the player clicks anywhere else, the game only does that for another text box
---
---@param ... table Widgets that belong to the text, clicking those keeps the focus (e.g. a UI.Select, or a list that saves by itself)
---@return table
function Input:blurOnClickAway(...)
    local EditBox = self.EditBox;
    local Keep = { ..., };
    local wasDown, isAway;

    ---@return boolean
    local function isMouseAway()
        if (self:IsMouseOver()) then
            return false;
        end

        for _, Widget in ipairs(Keep) do
            if (Widget.isOpen or (Widget:IsVisible() and Widget:IsMouseOver())) then
                return false;
            end
        end

        return true;
    end

    -- Not GLOBAL_MOUSE_DOWN, not every client may have it. Waits for the release: saving can move things around,
    -- whatever was clicked has to get its click first
    local function checkMouse()
        local isDown = IsMouseButtonDown("LeftButton");
        local isPressed, isReleased = isDown and not wasDown, wasDown and not isDown;
        wasDown = isDown;

        if (isPressed) then
            isAway = isMouseAway();
        elseif (isReleased and isAway) then
            self:clearFocus();
        end
    end

    EditBox:HookScript("OnEditFocusGained", function ()
        wasDown, isAway = IsMouseButtonDown("LeftButton"), false;
        EditBox:SetScript("OnUpdate", checkMouse);
    end);
    EditBox:HookScript("OnEditFocusLost", function ()
        EditBox:SetScript("OnUpdate", nil);
    end);

    return self;
end

--- The item ID, when a number is all that's typed
---
---@return number|nil
function Input:itemID()
    return tonumber(strmatch(self:getText(), "^%s*(%d+)%s*$"));
end

--- Turn a typed item ID into its item, on enter or after a pause: the player can be halfway a longer number
---
---@param handler function Gets the item link
---@return table
function Input:resolveItemIDs(handler)
    local timerID = "UI.Input.itemID." .. tostring(self);

    local function resolve()
        local text, itemID = self:getText(), self:itemID();

        if (not itemID) then
            return;
        end

        GL:onItemLoadDo(itemID, function (Details)
            if (Details and Details.link and self:getText() == text) then
                handler(Details.link);
            end
        end);
    end

    self.EditBox:HookScript("OnTextChanged", function (_, userInput)
        GL:cancelTimer(timerID);

        if (userInput and self:itemID()) then
            GL:after(ITEM_ID_DELAY, timerID, resolve);
        end
    end);
    self.EditBox:HookScript("OnEnterPressed", function ()
        GL:cancelTimer(timerID);
        resolve();
    end);

    return self;
end

---@param enabled boolean
---@return table
function Input:enabled(enabled)
    if (enabled ~= false) then
        self.EditBox:Enable();
    else
        self.EditBox:ClearFocus();
        self.EditBox:Disable();
    end

    -- The trailing button hides along with it
    if (self.TrailingButton) then
        self.styledTheme = nil;
    end

    return self:restyle();
end

--- Mark what's typed as wrong
---
---@param invalid boolean
---@return table
function Input:invalid(invalid)
    self.isInvalid = invalid and true or false;

    return self:restyle();
end

---@return table
function Input:focus()
    self.EditBox:SetFocus();

    if (self.cursorAtStart) then
        self.cursorAtStart = false;
        self.EditBox:SetCursorPosition(#self:getText());
    end

    return self;
end

---@return table
function Input:clearFocus()
    self.EditBox:ClearFocus();

    return self;
end

--- Text set before the box has a size stays scrolled out of view, moving the cursor to the start brings it back
---
---@return nil
function Input:handleSizeChanged()
    local text = self:getText();

    if (self.hasFocus or text == "") then
        return;
    end

    self.EditBox:SetCursorPosition(#text);
    self.EditBox:SetCursorPosition(0);
    self.cursorAtStart = true;
end

---@return nil
function Input:refreshPlaceholder()
    local isIdle = not self.hasFocus and self:getText() == "";
    self.Placeholder:SetShown(isIdle);

    local Style = self:theme().Input;
    if (self.Magnifier) then
        self.Magnifier:SetVertexColor(unpack(isIdle and Style.placeholder or Style.text));
    end

    local Button = self.TrailingButton;
    if (Button) then
        local ButtonStyle = Button.Style or {};
        local Color = Button.isHovered and (ButtonStyle.hoverColor or Style.text) or (ButtonStyle.color or Style.placeholder);
        Button.Icon:SetVertexColor(unpack(Color));
    end
end

--- Show the search icon, when the theme and the client have it
---
---@param Style table
---@return number Where the text starts
function Input:applySearchIcon(Style)
    local isShown = self.isSearch and UI:atlasInfo(Style.searchIcon) ~= nil;

    if (isShown and not self.Magnifier) then
        self.Magnifier = self:CreateTexture(nil, "OVERLAY");
    end

    if (self.Magnifier) then
        self.Magnifier:SetShown(isShown);
    end

    if (not isShown) then
        return Style.paddingX;
    end

    UI:setAtlas(self.Magnifier, Style.searchIcon);
    self.Magnifier:SetSize(Style.searchIconSize, Style.searchIconSize);
    self.Magnifier:ClearAllPoints();
    self.Magnifier:SetPoint("LEFT", self, "LEFT", Style.searchIconX, 0);
    self:refreshPlaceholder();

    return Style.searchIconX + Style.searchIconSize + Style.searchIconGap;
end

---@return string
function Input:state()
    if (not self.EditBox:IsEnabled()) then
        return "disabled";
    end

    if (self.isInvalid) then
        return "invalid";
    end

    if (self.hasFocus) then
        return "focus";
    end

    return self.isHovered and "hover" or "normal";
end

---@param Theme table
---@return nil
function Input:applyStyle(Theme)
    local Style = Theme.Input;
    local State = Style[self:state()];

    -- Textures and fonts only change with the theme, hovering and focus only recolor
    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Surface:shape(Style.radius, Style.texture);

        local left = self:applySearchIcon(Style);
        local right = self:applyTrailingButton(Style);
        self.EditBox:SetTextInsets(left, right, 0, 0);
        self.textInsets = left + right;
        UI:applyFont(self.EditBox, "regular", Style.size);
        UI:applyFont(self.Placeholder, "regular", Style.size);
        self.Placeholder:ClearAllPoints();
        self.Placeholder:SetPoint("LEFT", self, "LEFT", left, 0);
        self.Placeholder:SetPoint("RIGHT", self, "RIGHT", -right, 0);
    end

    self.Surface:colors(State.fill, State.ring);
    self.EditBox:SetTextColor(unpack(self.EditBox:IsEnabled() and Style.text or Style.disabledText));
    self.Placeholder:SetTextColor(unpack(Style.placeholder));
end

---@return number, number
function Input:naturalSize()
    local Style = self:theme().Input;

    return self.fixedWidth or Style.width, self.fixedHeight or Style.height;
end

--- A themed single line text box: UI.Input(Parent):placeholder("Amount"):onSubmit(fn)
---
---@param Parent Frame
---@param globalName? string Name of the edit box, the part that takes the text
---@return table
function UI.Input(Parent, globalName)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.hoverStyle = true;
    Frame.Surface = UI:surface(Frame, "control");

    local EditBox = CreateFrame("EditBox", globalName, Frame);
    EditBox:SetAllPoints();
    EditBox:SetAutoFocus(false);
    EditBox:SetMaxLetters(0); -- No limit
    Frame.EditBox = EditBox;

    Frame.Placeholder = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Placeholder:SetJustifyH("LEFT");
    Frame.Placeholder:SetWordWrap(false);

    UI:adopt(Frame, Parent, Input);

    -- The edit box covers the frame, so it takes the hover for it
    EditBox:SetScript("OnEnter", function ()
        Frame:dispatchEnter();
    end);
    EditBox:SetScript("OnLeave", function ()
        Frame:dispatchLeave();
    end);
    EditBox:SetScript("OnEditFocusGained", function ()
        Frame.hasFocus = true;
        Frame:refreshPlaceholder();
        Frame:restyle();
    end);
    EditBox:SetScript("OnEditFocusLost", function ()
        Frame.hasFocus = false;
        Frame:refreshPlaceholder();
        Frame:restyle();

        if (Frame.onBlurHandler) then
            Frame.onBlurHandler(Frame);
        end
    end);
    EditBox:SetScript("OnTextChanged", function (_, userInput)
        Frame:refreshPlaceholder();

        if (userInput and Frame.onChangeHandler) then
            Frame.onChangeHandler(Frame, Frame:getText());
        end
    end);
    EditBox:SetScript("OnSizeChanged", function ()
        Frame:handleSizeChanged();
    end);
    EditBox:SetScript("OnEscapePressed", EditBox.ClearFocus);
    EditBox:SetScript("OnEnterPressed", function ()
        if (Frame.onSubmitHandler) then
            Frame.onSubmitHandler(Frame, Frame:getText());
        end
    end);

    Frame:restyle();

    return Frame;
end
