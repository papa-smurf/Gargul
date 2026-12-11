---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UISelect
local Select = {};

--- The choices as an ordered list of { value = 1, text = "Group", }
---
---@param Options table
---@return table
function Select:options(Options)
    self.Options = Options or {};

    -- The menu is rebuilt on the next open
    if (self.Popup) then
        self.Popup:Hide();
        self.Popup = nil;
    end

    return self:refreshLabel();
end

---@param value any
---@return table
function Select:value(value)
    self.selected = value;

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

---@return table
function Select:refreshLabel()
    local text = "";

    for _, Option in ipairs(self.Options) do
        if (Option.value == self.selected) then
            text = Option.text;
            break;
        end
    end

    self.Label:SetText(text);

    return self;
end

---@param value any
---@return nil
function Select:choose(value)
    self:value(value);

    if (self.onChangeHandler) then
        self.onChangeHandler(self, value);
    end
end

---@return table
function Select:menu()
    if (self.Popup) then
        return self.Popup;
    end

    local Popup = UI.Menu();
    local Items = {};
    self.Popup = Popup;

    for _, Option in ipairs(self.Options) do
        Items[Option.value] = Popup:item(Option.text, function ()
            self:choose(Option.value);
        end);
    end

    -- Match the width of the select and mark what's picked
    Popup:onOpen(function ()
        Popup.MinWidth:width(self:GetWidth() - UI:space(UI:theme().Menu.padding) * 2);

        for value, Item in pairs(Items) do
            Item.Label:color(value == self.selected and "accent" or "text");
        end
    end);
    Popup:HookScript("OnHide", function ()
        self.isOpen = false;
        self:restyle();
    end);

    return Popup;
end

---@return nil
function Select:toggle()
    local Popup = self:menu();

    if (Popup:IsShown()) then
        Popup:Hide();
        return;
    end

    self.isOpen = true;
    Popup:open(self);
    self:restyle();
end

---@return string
function Select:state()
    if (self.isOpen) then
        return "open";
    end

    return self.isHovered and "hover" or "normal";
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
    end

    self.Surface:colors(State.fill, State.ring);
    self.Label:SetTextColor(unpack(Style.text));

    for _, Row in ipairs(self.Arrow.Rows) do
        Row:SetColorTexture(unpack(Style.arrow));
    end
end

---@return number, number
function Select:naturalSize()
    local Style = UI:theme().Select;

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
    Frame:onClick(function ()
        Frame:toggle();
    end);
    Frame:restyle();

    return Frame;
end
