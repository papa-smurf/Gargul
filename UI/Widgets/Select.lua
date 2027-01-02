---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UISelect
local Select = {};

--- The choices as an ordered list of { value = 1, text = "Group", }, can be set again at any time
---
---@param Options table
---@return table
function Select:options(Options)
    self.Options = Options or {};

    if (self.isOpen) then
        self:fillMenu();
    end

    return self:refreshLabel();
end

--- Let the player pick more than one option, value and getValue then use a set: { [value] = true, }
---
---@param emptyText? string Shown while nothing is picked
---@return table
function Select:multiple(emptyText)
    self.isMultiple = true;
    self.emptyText = emptyText;
    self.selected = type(self.selected) == "table" and self.selected or {};

    return self:refreshLabel();
end

--- Put an input at the top of the menu for values that aren't an option, like player names. Needs multiple().
--- The set from value and getValue holds them as well
---
---@param placeholder string
---@param parse fun(text: string): table The set of values in what's typed, options in there get ticked
---@return table
function Select:customValues(placeholder, parse)
    self.customPlaceholder = placeholder;
    self.parseCustomValues = parse;

    return self:refreshLabel();
end

--- The picked values that aren't an option
---
---@return string
function Select:customText()
    local IsOption, Values = {}, {};

    for _, Option in ipairs(self.Options) do
        IsOption[Option.value] = true;
    end

    for value in pairs(self.selected) do
        if (not IsOption[value]) then
            table.insert(Values, value);
        end
    end

    table.sort(Values);

    return table.concat(Values, ", ");
end

---@param value any
---@return table
function Select:value(value)
    if (self.isMultiple) then
        local Picked = {};

        for key, isPicked in pairs(value or {}) do
            Picked[key] = isPicked and true or nil;
        end

        value = Picked;
    end

    self.selected = value;
    self:refreshCustomInput();

    return self:refreshLabel();
end

---@return any
function Select:getValue()
    return self.selected;
end

--- Called with (Select, value) when the player picks an option
---
---@param handler function|nil
---@return table
function Select:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

---@param enabled boolean
---@return table
function Select:enabled(enabled)
    self:SetEnabled(enabled ~= false);

    if (self.isOpen and not self:IsEnabled()) then
        self.Popup:Hide();
    end

    return self:restyle();
end

---@param value any
---@return boolean
function Select:isSelected(value)
    if (self.isMultiple) then
        return self.selected[value] == true;
    end

    return value == self.selected;
end

---@return table
function Select:refreshLabel()
    local Texts = {};

    for _, Option in ipairs(self.Options) do
        if (self:isSelected(Option.value)) then
            table.insert(Texts, Option.text);

            if (not self.isMultiple) then
                break;
            end
        end
    end

    if (self.parseCustomValues and self:customText() ~= "") then
        table.insert(Texts, self:customText());
    end

    self.Label:SetText(Texts[1] and table.concat(Texts, ", ") or self.emptyText or "");

    return self;
end

---@param value any
---@return nil
function Select:choose(value)
    if (self.isMultiple) then
        -- What's typed can have this option too, the click still does what its checkbox showed
        local isPicked = not self.selected[value] or nil;
        self:saveCustomValues();
        self.selected[value] = isPicked;
        self:refreshLabel();
        self:refreshChecks();
    else
        self:value(value);
    end

    if (self.onChangeHandler) then
        self.onChangeHandler(self, self.selected);
    end
end

--[[ CUSTOM VALUES ]]

---@return nil
function Select:refreshCustomInput()
    if (self.CustomInput) then
        self.CustomInput:text(self:customText());
    end
end

---@return nil
function Select:refreshChecks()
    for index, Item in ipairs(self.Items or {}) do
        local Option = self.Options[index];

        if (Item.Checkbox and Option) then
            Item.Checkbox:checked(self:isSelected(Option.value));
        end
    end
end

--- Replace the values that aren't an option with what's typed
---
---@return nil
function Select:saveCustomValues()
    local Input = self.CustomInput;

    if (not Input or Input:getText() == self:customText()) then
        return;
    end

    local Picked = self.parseCustomValues(Input:getText());
    for _, Option in ipairs(self.Options) do
        if (self:isSelected(Option.value)) then
            Picked[Option.value] = true;
        end
    end

    local hasChanged = false;
    for _, Values in ipairs({ Picked, self.selected, }) do
        for value in pairs(Values) do
            hasChanged = hasChanged or Picked[value] ~= self.selected[value];
        end
    end

    self:value(Picked);
    self:refreshChecks();

    if (hasChanged and self.onChangeHandler) then
        self.onChangeHandler(self, self.selected);
    end
end

---@return nil
function Select:buildCustomInput()
    local Row = self.Popup:row();

    self.CustomInput = UI.Input(Row):height(UI:theme().Menu.itemHeight):grow():placeholder(self.customPlaceholder);
    self.CustomInput:onBlur(function ()
        self:saveCustomValues();
    end):onSubmit(function (Input)
        Input:clearFocus();
    end);

    self.Popup:divider();
    self:refreshCustomInput();
end

--[[ MENU ]]

---@return table
function Select:menu()
    if (self.Popup) then
        return self.Popup;
    end

    local Popup = UI.Menu();
    self.Popup = Popup;
    self.Items = {};

    Popup:HookScript("OnUpdate", function ()
        self:trackHover();
    end);
    Popup:HookScript("OnHide", function ()
        self.isOpen = false;
        self:saveCustomValues();

        if (self.CustomInput) then
            self.CustomInput:clearFocus();
        end

        if (self.isHovered) then
            self:dispatchLeave();
        end

        self:restyle();
    end);

    if (self.parseCustomValues) then
        self:buildCustomInput();
    end

    return Popup;
end

--- An open menu catches the mouse everywhere, so hovering the select itself has to be checked by hand
---
---@return nil
function Select:trackHover()
    if (not self.isOpen) then
        return;
    end

    local isOver = self:IsMouseOver() and not self.Popup:IsMouseOver();

    if (isOver and not self.isHovered) then
        self:dispatchEnter();
    elseif (not isOver and self.isHovered) then
        self:dispatchLeave();
    end
end

---@param index number
---@return table
function Select:item(index)
    if (self.Items[index]) then
        return self.Items[index];
    end

    local Item;
    if (self.isMultiple) then
        Item = self.Popup:check("", function ()
            local Option = self.Options[index];

            return Option ~= nil and self:isSelected(Option.value);
        end, function ()
            self:choose(self.Options[index].value);
        end);
    else
        Item = self.Popup:item("", function ()
            self:choose(self.Options[index].value);
        end);
    end

    self.Items[index] = Item;

    return Item;
end

--- Long lists (like sounds) scroll instead of running off the screen
---
---@return table
function Select:list()
    if (self.List) then
        return self.List;
    end

    local MenuStyle = UI:theme().Menu;

    self.List = UI.List(self.Popup.Body)
        :rowHeight(MenuStyle.itemHeight)
        :rowBuilder(function (Row)
            Row.Label = UI.Text(Row):size(MenuStyle.size):point("LEFT", Row, "LEFT", UI:space(MenuStyle.itemPaddingX), 0);
            Row.Label:SetPoint("RIGHT", Row, "RIGHT", -UI:space(MenuStyle.itemPaddingX), 0);
        end)
        :rowFiller(function (Row, Option)
            Row.Label:text(Option.text):color(self:isSelected(Option.value) and "accent" or "text");
        end)
        :onRowClick(function (_, Option)
            self.Popup:Hide();
            self:choose(Option.value);
        end);

    return self.List;
end

--- Put the current options in the menu, reusing what's there
---
---@return nil
function Select:fillMenu()
    local Popup = self:menu();
    local maxItems = UI:theme().Select.maxItems;
    local scrolls = not self.isMultiple and #self.Options > maxItems;
    local itemCount = scrolls and 0 or #self.Options;

    for index = 1, itemCount do
        local Option = self.Options[index];
        local Item = self:item(index);

        if (self.isMultiple) then
            Item.Checkbox:text(Option.text):checked(self:isSelected(Option.value));
        else
            Item.Label:text(Option.text):color(self:isSelected(Option.value) and "accent" or "text");
        end

        Item:shown(true);
    end

    for index = itemCount + 1, #self.Items do
        self.Items[index]:shown(false);
    end

    if (scrolls) then
        self:list():maxRows(maxItems):items(self.Options);
    end

    if (self.List) then
        self.List:shown(scrolls);
    end

    -- Other options can change what belongs in the input
    if (self.CustomInput and not self.CustomInput.hasFocus) then
        self:refreshCustomInput();
    end

    -- As wide as the select, or wider when the input's placeholder doesn't fit
    local MenuStyle = UI:theme().Menu;
    local inputWidth = self.CustomInput and self.CustomInput:placeholderWidth() + UI:space(MenuStyle.itemPaddingX) * 2 or 0;
    Popup.MinWidth:width(math.max(self:GetWidth() - UI:space(MenuStyle.padding) * 2, inputWidth));
end

--- Scroll the picked option into view
---
---@return nil
function Select:revealSelected()
    if (not self.List or not self.List:IsShown()) then
        return;
    end

    for index, Option in ipairs(self.Options) do
        if (self:isSelected(Option.value)) then
            self.List:reveal(index, true);
            return;
        end
    end
end

---@return nil
function Select:toggle()
    if (self.isOpen) then
        self.Popup:Hide();
        return;
    end

    self:fillMenu();
    self:revealSelected();
    self.isOpen = true;
    self.Popup:open(self);
    self:restyle();
end

--[[ RENDERING ]]

--- Picking several options easily gets too long for the label, then it shows in full on hover
---
---@return nil
function Select:handleEnter()
    local textWidth = (self.Label.GetUnboundedStringWidth or self.Label.GetStringWidth)(self.Label);

    if (not self.tooltipContent and textWidth > self.Label:GetWidth() + .5) then
        self.showsFullText = true;
        UI:showTooltip(self, self.Label:GetText());
    end
end

---@return nil
function Select:handleLeave()
    if (self.showsFullText) then
        self.showsFullText = false;
        UI:hideTooltip(self);
    end
end

---@return string
function Select:state()
    if (not self:IsEnabled()) then
        return "disabled";
    end

    if (self.isOpen) then
        return "open";
    end

    return self.isHovered and "hover" or "normal";
end

--- The game's own arrow button instead of the drawn arrow, when the theme and the client have it
---
---@param Style table
---@return boolean
function Select:applyArrowArt(Style)
    local Art = Style.arrowArt;
    local isShown = Art ~= nil and UI:atlasInfo(Art.normal) ~= nil;

    if (isShown and not self.ArrowArt) then
        self.ArrowArt = self:CreateTexture(nil, "OVERLAY");
    end

    if (self.ArrowArt) then
        self.ArrowArt:SetShown(isShown);
    end

    if (isShown) then
        UI:setAtlas(self.ArrowArt, Art[self:state()] or Art.normal);
        self.ArrowArt:SetSize(Art.size, Art.size);
        self.ArrowArt:ClearAllPoints();
        self.ArrowArt:SetPoint("RIGHT", self, "RIGHT", Art.x, Art.y);
    end

    return isShown;
end

---@param Theme table
---@return nil
function Select:applyStyle(Theme)
    local Style = Theme.Select;
    local State = Style[self:state()];

    -- Textures and fonts only change with the theme, hovering only recolors
    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Surface:shape(Style.radius, Style.texture);
        self.Arrow:SetSize(Style.arrowSize, #self.Arrow.Rows);
        self.Arrow:ClearAllPoints();
        self.Arrow:SetPoint("RIGHT", self, "RIGHT", -Style.paddingX, 0);

        -- A down pointing triangle, one pixel row at a time so it's exactly centered
        for i, Row in ipairs(self.Arrow.Rows) do
            Row:ClearAllPoints();
            Row:SetPoint("TOP", self.Arrow, "TOP", 0, -(i - 1));
            Row:SetSize(math.max(Style.arrowSize - (i - 1) * 2, 2), 1);
        end
        UI:applyFont(self.Label, "regular", Style.size);
        self.Label:ClearAllPoints();
        self.Label:SetPoint("LEFT", self, "LEFT", Style.paddingX, 0);
        self.Label:SetPoint("RIGHT", self.Arrow, "LEFT", -UI:space("sm"), 0);

        -- No container does it for us, e.g. in the row of a list. Without a height it can't be seen
        if (not self.LayoutParent) then
            self:SetSize(self:naturalSize());
        end
    end

    self.Surface:colors(State.fill, State.ring);
    self.Label:SetTextColor(unpack(self:IsEnabled() and Style.text or Style.disabledText));

    local hasArrowArt = self:applyArrowArt(Style);

    for _, Row in ipairs(self.Arrow.Rows) do
        Row:SetShown(not hasArrowArt);
        Row:SetColorTexture(unpack(self:IsEnabled() and Style.arrow or Style.disabledText));
    end
end

---@return number, number
function Select:naturalSize()
    local Style = self:theme().Select;

    return self.fixedWidth or Style.width, self.fixedHeight or Style.height;
end

--- A themed dropdown: UI.Select(Parent):options({ { value = 1, text = "Group", }, }):value(1):onChange(fn)
---
---@param Parent Frame
---@return table
function UI.Select(Parent)
    local Frame = CreateFrame("Button", nil, Parent);

    Frame.Options = {};
    Frame.hoverStyle = true;
    Frame.Surface = UI:surface(Frame, "control");
    Frame.Arrow = CreateFrame("Frame", nil, Frame);
    Frame.Arrow.Rows = {};

    for i = 1, 4 do
        Frame.Arrow.Rows[i] = Frame.Arrow:CreateTexture(nil, "OVERLAY");
    end

    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetJustifyH("LEFT");
    Frame.Label:SetWordWrap(false);

    UI:adopt(Frame, Parent, Select);
    UI:enableWidgetScripts(Frame);
    Frame:SetMotionScriptsWhileDisabled(true);
    Frame:onClick(function ()
        Frame:toggle();
    end);
    Frame:restyle();

    return Frame;
end
