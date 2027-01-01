---@type GL
local _, GL = ...;
local L = Gargul_L;

---@class UI
local UI = {
    ---@type table|nil Resolved stylesheet of the active theme, use UI:theme()
    Theme = nil,
    themeName = nil,

    --- Every live widget, so a theme switch can restyle them (weak keys, closed windows get collected)
    Widgets = setmetatable({}, { __mode = "k", }),
};
GL.UI = UI; ---@type UI

local SLICE_SIZE = 32;
local DEFAULT_TOOLTIP_ANCHOR = "ANCHOR_TOP";

--[[ VALUES ]]

--- Resolve a spacing value: a number, a theme space key ("md") or a negated key ("-md")
---
---@param value number|string|nil
---@return number
function UI:space(value)
    if (type(value) == "number") then
        return value;
    end

    if (type(value) ~= "string") then
        return 0;
    end

    if (strsub(value, 1, 1) == "-") then
        return -(self:theme().space[strsub(value, 2)] or 0);
    end

    return self:theme().space[value] or 0;
end

--- Resolve a color: a { r, g, b, a } table or a theme color key ("muted")
---
---@param value table|string|nil
---@return table
function UI:color(value)
    if (type(value) == "table") then
        return value;
    end

    return self:theme().color[value] or self:theme().color.text;
end

--- How big one screen pixel is on this frame, for lines that have to stay sharp. Changes with the scale
---
---@param Frame Frame
---@return number
function UI:pixel(Frame)
    local screenHeight = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize()) or 0;

    if (screenHeight <= 0) then
        return 1;
    end

    -- The game's UI is 768 units high at scale 1, whatever the resolution
    return 768 / screenHeight / Frame:GetEffectiveScale();
end

--- Accepts any class notation: "DEATHKNIGHT", "Death Knight", "deathknight"
---
---@param class string|nil
---@return table
function UI:classColor(class)
    local key = strlower(gsub(tostring(class or ""), "[%s_]", ""));

    return self:theme().class[key] or self:theme().color.text;
end

--- "Imported on 2026-01-31 at 20:00", with the dates in the accent color
---
---@param importedAt number
---@param updatedAt? number Adds when it was last updated
---@return string
function UI:importedText(importedAt, updatedAt)
    local text = updatedAt and L["Imported on |c00A79EFF%s at |c00A79EFF%s, Updated on |c00A79EFF%s at |c00A79EFF%s"]
        or L["Imported on |c00A79EFF%s at |c00A79EFF%s"];

    text = gsub(text, "|c%x%x%x%x%x%x%x%x%%s", "|c" .. self:hex(self:color("accent")) .. "%%s|r");
    updatedAt = updatedAt or importedAt;

    return text:format(
        date(L["%Y-%m-%d"], importedAt),
        date(L["%H:%M"], importedAt),
        date(L["%Y-%m-%d"], updatedAt),
        date(L["%H:%M"], updatedAt)
    );
end

---@param itemLinkOrID string|number
---@return string
function UI:itemIcon(itemLinkOrID)
    return select(5, GL.GetItemInfoInstant(itemLinkOrID or 0)) or GL.Data.Constants.gearPlaceholderIcon;
end

--[[ WIDGET BASE ]]

local Widget = {};
UI.Widget = Widget;

--- Copy mixin methods onto a frame or region
---
---@param Target table
---@param ... table
---@return table
function UI:mix(Target, ...)
    for i = 1, select("#", ...) do
        for key, value in pairs((select(i, ...))) do
            Target[key] = value;
        end
    end

    return Target;
end

--- Turn a frame or region into a widget: add methods, track it for restyling and join its parent's layout
---
---@param Object table
---@param Parent table|nil
---@param ... table Mixins
---@return table
function UI:adopt(Object, Parent, ...)
    self:mix(Object, Widget, ...);
    self.Widgets[Object] = true;

    if (Parent and Parent.isContainer) then
        Parent:add(Object);
    end

    return Object;
end

--- Make a frame call the shared widget scripts (hover, tooltip, click callbacks)
---
---@param Frame Frame
---@return nil
function UI:enableWidgetScripts(Frame)
    Frame:SetScript("OnEnter", Widget.dispatchEnter);
    Frame:SetScript("OnLeave", Widget.dispatchLeave);

    if (Frame:HasScript("OnClick")) then
        Frame:SetScript("OnClick", Widget.dispatchClick);
    end
end

---@return nil
function Widget:dispatchEnter()
    self.isHovered = true;

    if (self.handleEnter) then
        self:handleEnter();
    end

    if (self.hoverStyle) then
        self:restyle();
    end

    if (self.tooltipContent) then
        UI:showTooltip(self, self.tooltipContent);
    end

    if (self.onEnterHandler) then
        self.onEnterHandler(self);
    end
end

---@return nil
function Widget:dispatchLeave()
    self.isHovered = false;
    self.isPressed = false;

    if (self.handleLeave) then
        self:handleLeave();
    end

    if (self.hoverStyle) then
        self:restyle();
    end

    if (self.tooltipContent) then
        UI:hideTooltip(self);
    end

    if (self.onLeaveHandler) then
        self.onLeaveHandler(self);
    end
end

---@param mouseButton string
---@return nil
function Widget:dispatchClick(mouseButton)
    if (self.onClickHandler) then
        self.onClickHandler(self, mouseButton);
    end
end

--- Anchor the widget. Accepts (point), (point, x, y) or (point, Relative, relativePoint, x, y).
--- Offsets can be theme space keys, e.g. :point("TOPLEFT", "md", "-md")
---
---@param point string
---@return table
function Widget:point(point, ...)
    local Relative, relativePoint, x, y = ...;

    if (type(Relative) ~= "table") then
        Relative, relativePoint, x, y = self:GetParent(), point, Relative, relativePoint;
    end

    self:SetPoint(point, Relative, relativePoint or point, UI:space(x), UI:space(y));

    return self;
end

---@param width number
---@param height number
---@return table
function Widget:size(width, height)
    self.fixedWidth, self.fixedHeight = width, height;
    self:SetSize(width, height);

    return self:invalidate();
end

---@param width number
---@return table
function Widget:width(width)
    self.fixedWidth = width;
    self:SetWidth(width);

    return self:invalidate();
end

---@param height number
---@return table
function Widget:height(height)
    self.fixedHeight = height;
    self:SetHeight(height);

    return self:invalidate();
end

---@param shown boolean
---@return table
function Widget:shown(shown)
    shown = shown and true or false;

    if (self:IsShown() ~= shown) then
        self:SetShown(shown);
        self:invalidate();
    end

    return self;
end

--- Take up the space that's left in the parent container (along its direction)
---
---@param grow? boolean
---@param basis? number Grow from this size instead of the natural size, 0 makes growing siblings equally big
---@return table
function Widget:grow(grow, basis)
    self.growFactor = grow ~= false and 1 or nil;
    self.growBasis = basis;

    return self:invalidate();
end

--- Override the container's alignment for this widget: start, center, end or stretch
---
---@param align string
---@return table
function Widget:alignSelf(align)
    self.alignSelfValue = align;

    return self:invalidate();
end

--- A string, a list of lines (first one is the title) or a function (Owner, Tooltip)
---
---@param content string|table|function|nil
---@return table
function Widget:tooltip(content)
    self.tooltipContent = content;

    if (content and self.HasScript and not self:GetScript("OnEnter")) then
        UI:enableWidgetScripts(self);
    end

    if (self.isHovered) then
        if (content) then
            UI:showTooltip(self, content);
        else
            UI:hideTooltip(self);
        end
    end

    return self;
end

---@param handler function|nil
---@return table
function Widget:onClick(handler)
    self.onClickHandler = handler;

    return self;
end

---@param handler function|nil
---@return table
function Widget:onEnter(handler)
    self.onEnterHandler = handler;

    return self;
end

---@param handler function|nil
---@return table
function Widget:onLeave(handler)
    self.onLeaveHandler = handler;

    return self;
end

--- This widget's stylesheet: the active theme, unless it or one of its parents has a pinned theme or a density
---
---@return table
function Widget:theme()
    local Active = UI:theme();

    if (not UI.hasOwnThemes) then
        return Active;
    end

    local Node, name, density = self, nil, nil;

    while (Node) do
        name = name or Node.pinnedThemeName;
        density = density or Node.densityName;
        Node = Node.LayoutParent or (Node.GetParent and Node:GetParent());
    end

    return UI:resolvedTheme(name or UI.themeName, density);
end

--- Always show this widget and everything in it in one theme, e.g. a theme preview. Pin before adding children.
---
---@param name string
---@return table
function Widget:pinTheme(name)
    UI.hasOwnThemes = true;
    self.pinnedThemeName = name;
    self:restyle();

    return self:invalidate();
end

--- Re-apply its stylesheet to this widget
---
---@return table
function Widget:restyle()
    if (self.applyStyle) then
        local Theme = self:theme();

        UI:withTheme(Theme, self.applyStyle, self, Theme);
    end

    return self;
end

--- Tell the container this widget lives in that its layout is outdated
---
---@return table
function Widget:invalidate()
    UI:invalidate(self);

    return self;
end

--- Refresh the font again a frame later, right away isn't always enough after a cold start. Call it after a font change
--- and on show: hidden widgets wait until they show, widgets made in a visible window never get an OnShow
---
---@return nil
function Widget:refreshFontSoon()
    self.needsFontRefresh = true;

    if (self.fontRefreshPending or not self:IsVisible()) then
        return;
    end

    self.fontRefreshPending = true;
    C_Timer.After(0, function ()
        self.fontRefreshPending = false;

        if (self:IsVisible()) then
            self.needsFontRefresh = false;
            self:refreshFont();
        end
    end);
end

--- The size this widget wants to be when a container lays it out
---
---@return number, number
function Widget:naturalSize()
    return self.fixedWidth or self:GetWidth(), self.fixedHeight or self:GetHeight();
end

--[[ TEXT ]]

--- After a cold start a text can stay blank in its new font until the font is switched away and back, set the text again
--- afterwards
---
---@param FontString FontString
---@return boolean False while it has no font
function UI:refreshFont(FontString)
    local face, size, flags = FontString:GetFont();

    if (not face) then
        return false;
    end

    FontString:SetFont(STANDARD_TEXT_FONT, size, "");
    FontString:SetFont(face, size, flags or "");

    return true;
end

--- Apply a theme font to a font string, falling back to the game font if the file is missing
---
---@param FontString FontString
---@param fontKey string regular|bold
---@param sizeKey string|number
---@return number The font size in pixels
function UI:applyFont(FontString, fontKey, sizeKey)
    local Theme = self:theme();
    local size = type(sizeKey) == "number" and sizeKey or Theme.size[sizeKey] or Theme.size.md;

    -- A font string without a font errors on SetText, so never leave it empty
    if (not FontString:SetFont(Theme.font[fontKey] or Theme.font.regular, size, Theme.font.flags or "")) then
        FontString:SetFont(STANDARD_TEXT_FONT, size, "");
    end

    local Shadow = Theme.font.shadow;
    if (Shadow) then
        FontString:SetShadowColor(unpack(Shadow.color));
        FontString:SetShadowOffset(Shadow.x, Shadow.y);
    end

    return size;
end

--- The room a font string needs to show its text on one line
---
---@param FontString FontString
---@return number
function UI:textWidth(FontString)
    local width = math.ceil((FontString.GetUnboundedStringWidth or FontString.GetStringWidth)(FontString));

    -- Some room for rounding, a hair too narrow already cuts the text off
    return width > 0 and width + 1 or 0;
end

--[[ ROUNDED SURFACES ]]

local Box = {};

--- What the game says about one of its atlases (named pieces of its own art), nil when this client doesn't have it
---
---@param name string|nil
---@return table|nil
function UI:atlasInfo(name)
    if (not name or not C_Texture or not C_Texture.GetAtlasInfo) then
        return nil;
    end

    return C_Texture.GetAtlasInfo(name);
end

--- Show an atlas on a texture, false when this client doesn't have it
---
---@param Texture Texture
---@param name string|nil
---@return boolean
function UI:setAtlas(Texture, name)
    if (not self:atlasInfo(name)) then
        return false;
    end

    -- The game keeps the old coords and applies them inside the atlas
    Texture:SetTexCoord(0, 1, 0, 1);
    Texture:SetAtlas(name);

    return true;
end

--- Whether the client has every atlas of an art set, by set. Weak keys, a theme can be registered again
local AvailableArt = setmetatable({}, { __mode = "k", });

---@param Art table
---@return boolean
local function hasArt(Art)
    if (AvailableArt[Art] ~= nil) then
        return AvailableArt[Art];
    end

    local available = true;
    for _, kind in ipairs({ "Fill", "Ring", }) do
        local Part = Art[kind] or {};

        for _, name in ipairs(Part.pieces or Part.parts or { Part.atlas, }) do
            available = available and UI:atlasInfo(name) ~= nil;
        end

        if (Part.header) then
            available = available and UI:atlasInfo(Part.header.atlas) ~= nil;
        end
    end

    AvailableArt[Art] = available;

    return available;
end

--- The game art behind a texture set (see `art` in the theme), or the set to use when there is none
---
---@param Theme table
---@param textureSet string|nil
---@return table|nil
---@return string
local function resolveArt(Theme, textureSet)
    local Sets = Theme.art or {};
    local name = textureSet or "Rounded";

    for _ = 1, 5 do
        local Art = Sets[name];

        if (not Art) then
            return nil, name;
        end

        if (hasArt(Art)) then
            return Art, Art.fillSet or "Rounded";
        end

        name = Art.fallback or "Rounded";
    end

    return nil, "Rounded";
end

--- Show a part of an atlas, in pixels from its left and top edge. bottom above top draws it upside down, right before left
--- mirrors it
---
---@param Slice Texture
---@param Info table
---@param left number
---@param right number
---@param top number
---@param bottom number
---@return nil
local function cutAtlas(Slice, Info, left, right, top, bottom)
    local u = (Info.rightTexCoord - Info.leftTexCoord) / Info.width;
    local v = (Info.bottomTexCoord - Info.topTexCoord) / Info.height;

    Slice:SetTexture(Info.file or Info.filename);
    Slice:SetTexCoord(
        Info.leftTexCoord + left * u, Info.leftTexCoord + right * u,
        Info.topTexCoord + top * v, Info.topTexCoord + bottom * v
    );
end

--- Every slice between its neighbours, the corners get their size and place in Box:apply
---
---@param Slices table
---@return nil
local function connectSlices(Slices)
    Slices[5]:SetPoint("TOPLEFT", Slices[1], "TOPRIGHT");
    Slices[5]:SetPoint("BOTTOMRIGHT", Slices[2], "BOTTOMLEFT");
    Slices[6]:SetPoint("TOPLEFT", Slices[3], "TOPRIGHT");
    Slices[6]:SetPoint("BOTTOMRIGHT", Slices[4], "BOTTOMLEFT");
    Slices[7]:SetPoint("TOPLEFT", Slices[1], "BOTTOMLEFT");
    Slices[7]:SetPoint("BOTTOMRIGHT", Slices[3], "TOPRIGHT");
    Slices[8]:SetPoint("TOPLEFT", Slices[2], "BOTTOMLEFT");
    Slices[8]:SetPoint("BOTTOMRIGHT", Slices[4], "TOPRIGHT");

    if (Slices[9]) then
        Slices[9]:SetPoint("TOPLEFT", Slices[1], "BOTTOMRIGHT");
        Slices[9]:SetPoint("BOTTOMRIGHT", Slices[4], "TOPLEFT");
    end
end

---@param Part? table Has the extra insets of the art
---@return number left
---@return number right
---@return number top
---@return number bottom
function Box:edges(Part)
    local Insets, Extra = self.Insets, Part and Part.insets or {};

    return (Insets.left or 0) + (Extra.left or 0), (Insets.right or 0) + (Extra.right or 0),
        (Insets.top or 0) + (Extra.top or 0), (Insets.bottom or 0) + (Extra.bottom or 0);
end

---@param Part? table
---@return nil
function Box:placeCorners(Part)
    local Slices, Anchor = self.Slices, self.Anchor;
    local left, right, top, bottom = self:edges(Part);

    Slices[1]:SetPoint("TOPLEFT", Anchor, "TOPLEFT", left, -top);
    Slices[2]:SetPoint("TOPRIGHT", Anchor, "TOPRIGHT", -right, -top);
    Slices[3]:SetPoint("BOTTOMLEFT", Anchor, "BOTTOMLEFT", left, bottom);
    Slices[4]:SetPoint("BOTTOMRIGHT", Anchor, "BOTTOMRIGHT", -right, bottom);
end

--- A border made of eight atlases: four corners and four repeating edges
---
---@param Part table pieces (same order as the slices), size (draw the corners this big), crop (only their outer part), insets,
--- rightEdge (pixels the right edge sticks out past its corners), header (see Box:applyHeader), mirrored (the top right corner is
--- the top left one mirrored, without this many pixels of its outer side)
---@return nil
function Box:applyPieces(Part)
    local Slices = self.Slices;
    local scale = Part.size and Part.size / UI:atlasInfo(Part.pieces[1]).width or 1;

    for i = 1, 4 do
        local Info = UI:atlasInfo(Part.pieces[i]);
        local width = math.min(Info.width, (Part.crop or Info.width) / scale);
        local height = math.min(Info.height, (Part.crop or Info.height) / scale);
        local left = i % 2 == 0 and Info.width - width or 0;
        local top = i > 2 and Info.height - height or 0;

        cutAtlas(Slices[i], Info, left, left + width, top, top + height);
        Slices[i]:SetSize(width * scale, height * scale);
    end

    for i = 5, 8 do
        local Info = UI:atlasInfo(Part.pieces[i]);

        Slices[i]:SetHorizTile(Info.tilesHorizontally or false);
        Slices[i]:SetVertTile(Info.tilesVertically or false);
        UI:setAtlas(Slices[i], Part.pieces[i]);
        Slices[i]:SetSize(Info.width * scale, Info.height * scale);
    end

    -- The edges can be thicker than the corners, so only their outer sides line up
    Slices[5]:SetPoint("TOPLEFT", Slices[1], "TOPRIGHT");
    Slices[5]:SetPoint("TOPRIGHT", Slices[2], "TOPLEFT");
    Slices[6]:SetPoint("BOTTOMLEFT", Slices[3], "BOTTOMRIGHT");
    Slices[6]:SetPoint("BOTTOMRIGHT", Slices[4], "BOTTOMLEFT");
    Slices[7]:SetPoint("TOPLEFT", Slices[1], "BOTTOMLEFT");
    Slices[7]:SetPoint("BOTTOMLEFT", Slices[3], "TOPLEFT");
    Slices[8]:SetPoint("TOPRIGHT", Slices[2], "BOTTOMRIGHT", Part.rightEdge or 0, 0);
    Slices[8]:SetPoint("BOTTOMRIGHT", Slices[4], "TOPRIGHT", Part.rightEdge or 0, 0);

    if (Part.mirrored) then
        local Info = UI:atlasInfo(Part.pieces[1]);

        cutAtlas(Slices[2], Info, Info.width, Part.mirrored, 0, Info.height);
        Slices[2]:SetSize(Info.width - Part.mirrored, Info.height);
    end

    self:placeCorners(Part);
    self:applyHeader(Part.header);
end

--- The background of the title bar, for borders that don't have it in their top edge
---
---@param Header? table atlas, left, right and top (from the sides of the window)
---@return nil
function Box:applyHeader(Header)
    self.hasHeader = Header ~= nil;

    if (not Header) then
        return;
    end

    if (not self.Header) then
        self.Header = self.Parent:CreateTexture(nil, self.layer, nil, self.subLevel - 1);
    end

    local Texture, Info = self.Header, UI:atlasInfo(Header.atlas);

    Texture:SetHorizTile(Info.tilesHorizontally or false);
    UI:setAtlas(Texture, Header.atlas);
    Texture:SetHeight(Info.height);
    Texture:ClearAllPoints();
    Texture:SetPoint("TOPLEFT", self.Anchor, "TOPLEFT", Header.left, -Header.top);
    Texture:SetPoint("TOPRIGHT", self.Anchor, "TOPRIGHT", -Header.right, -Header.top);
end

--- A left cap, a stretched middle and a right cap: three atlases, or one that's cut up
---
---@param Part table parts or atlas, caps ({ left, right, } in pixels), flip (upside down), insets
---@return nil
function Box:applyBar(Part)
    local Left, Right, Middle = self.Slices[7], self.Slices[8], self.Slices[9];
    local Parts = Part.parts or { Part.atlas, Part.atlas, Part.atlas, };
    local LeftInfo, MiddleInfo, RightInfo = UI:atlasInfo(Parts[1]), UI:atlasInfo(Parts[2]), UI:atlasInfo(Parts[3]);
    local leftCap, rightCap = unpack(Part.caps or { LeftInfo.width, RightInfo.width, });

    local function cut(Slice, Info, from, to)
        cutAtlas(Slice, Info, from, to, Part.flip and Info.height or 0, Part.flip and 0 or Info.height);
    end

    cut(Left, LeftInfo, 0, leftCap);
    cut(Right, RightInfo, RightInfo.width - rightCap, RightInfo.width);
    cut(Middle, MiddleInfo, Part.parts and 0 or leftCap, Part.parts and MiddleInfo.width or MiddleInfo.width - rightCap);

    local Anchor = self.Anchor;
    local left, right, top, bottom = self:edges(Part);

    Left:SetWidth(leftCap);
    Left:SetPoint("TOPLEFT", Anchor, "TOPLEFT", left, -top);
    Left:SetPoint("BOTTOMLEFT", Anchor, "BOTTOMLEFT", left, bottom);
    Right:SetWidth(rightCap);
    Right:SetPoint("TOPRIGHT", Anchor, "TOPRIGHT", -right, -top);
    Right:SetPoint("BOTTOMRIGHT", Anchor, "BOTTOMRIGHT", -right, bottom);
    Middle:SetPoint("TOPLEFT", Left, "TOPRIGHT");
    Middle:SetPoint("BOTTOMRIGHT", Right, "BOTTOMLEFT");
end

--- One atlas: stretched as a whole, or with corners that keep their size
---
---@param Part table atlas, margins ({ left, top, right, bottom, } in pixels), insets
---@return nil
function Box:applyAtlas(Part)
    local Slices, Info = self.Slices, UI:atlasInfo(Part.atlas);

    if (not Part.margins) then
        local left, right, top, bottom = self:edges(Part);

        cutAtlas(Slices[9], Info, 0, Info.width, 0, Info.height);
        Slices[9]:SetPoint("TOPLEFT", self.Anchor, "TOPLEFT", left, -top);
        Slices[9]:SetPoint("BOTTOMRIGHT", self.Anchor, "BOTTOMRIGHT", -right, bottom);
        return;
    end

    local left, top, right, bottom = unpack(Part.margins);
    local X = { 0, left, Info.width - right, Info.width, };
    local Y = { 0, top, Info.height - bottom, Info.height, };
    local Columns, Rows = { 1, 3, 1, 3, 2, 2, 1, 3, 2, }, { 1, 1, 3, 3, 1, 3, 2, 2, 2, };

    for i, Slice in ipairs(Slices) do
        local column, row = Columns[i], Rows[i];

        cutAtlas(Slice, Info, X[column], X[column + 1], Y[row], Y[row + 1]);

        if (i <= 4) then
            Slice:SetSize(X[column + 1] - X[column], Y[row + 1] - Y[row]);
        end
    end

    connectSlices(Slices);
    self:placeCorners(Part);
end

--- The slices that aren't used by a kind of art
local UNUSED_BY_BAR = { true, true, true, true, true, true, };
local UNUSED_BY_ATLAS = { true, true, true, true, true, true, true, true, };

---@param Art table
---@return nil
function Box:applyArt(Art)
    local Part = Art[self.kind];
    self.Art = Part or Art;

    for _, Slice in ipairs(self.Slices) do
        Slice:ClearAllPoints();
    end

    if (not Part) then
        self.Unused = UNUSED_BY_ATLAS; -- Drawn by the fill already
    elseif (Part.pieces) then
        self.Unused = nil;
        self:applyPieces(Part);
    elseif (Part.parts or Part.caps) then
        self.Unused = UNUSED_BY_BAR;
        self:applyBar(Part);
    else
        self.Unused = not Part.margins and UNUSED_BY_ATLAS or nil;
        self:applyAtlas(Part);
    end
end

--- Point the slices at the textures for the current theme: its generated ones, or the game's own art
---
---@return nil
function Box:apply()
    local Theme = UI:theme();
    local Art, textureSet = resolveArt(Theme, self.textureSet);
    local Part = Art and Art[self.kind];
    local hadArt = self.Art ~= nil;

    -- A fill can be generated inside a border of the game
    local isGenerated = not Art or (Part and not (Part.pieces or Part.parts or Part.atlas));
    self.hasHeader = false; -- Only borders made of pieces can have one

    if (isGenerated) then
        self:applyGenerated(Theme, textureSet, Part);
    else
        self:applyArt(Art);
    end

    if (hadArt or not isGenerated) then
        self:shown(not self.isHidden);

        if (self.Color) then
            self:color(self.Color);
        end
    end
end

---@param Theme table
---@param textureSet string
---@param Part? table
---@return nil
function Box:applyGenerated(Theme, textureSet, Part)
    local radius = type(self.radiusKey) == "number" and self.radiusKey or Theme.radius[self.radiusKey] or 4;
    local path = ("%s%s%s%d"):format(Theme.textures, textureSet, self.kind, radius);
    local edge = radius / SLICE_SIZE;
    local Slices = self.Slices;

    if (self.Art) then
        self.Art, self.Unused = nil, nil;

        for _, Slice in ipairs(Slices) do
            Slice:ClearAllPoints();
            Slice:SetHorizTile(false);
            Slice:SetVertTile(false);
        end

        connectSlices(Slices);
    end

    for _, Slice in ipairs(Slices) do
        Slice:SetTexture(path);
    end

    Slices[1]:SetTexCoord(0, edge, 0, edge);
    Slices[2]:SetTexCoord(1 - edge, 1, 0, edge);
    Slices[3]:SetTexCoord(0, edge, 1 - edge, 1);
    Slices[4]:SetTexCoord(1 - edge, 1, 1 - edge, 1);
    Slices[5]:SetTexCoord(edge, 1 - edge, 0, edge);
    Slices[6]:SetTexCoord(edge, 1 - edge, 1 - edge, 1);
    Slices[7]:SetTexCoord(0, edge, edge, 1 - edge);
    Slices[8]:SetTexCoord(1 - edge, 1, edge, 1 - edge);

    if (Slices[9]) then
        Slices[9]:SetTexCoord(edge, 1 - edge, edge, 1 - edge);
    end

    for i = 1, 4 do
        Slices[i]:SetSize(radius, radius);
    end

    self:placeCorners(Part);
end

---@param Color table
---@return nil
function Box:color(Color)
    local r, g, b, a = unpack(Color);
    self.Color = Color;

    -- The game's art has its own colors
    if (self.Art and not self.Art.tint) then
        r, g, b, a = 1, 1, 1, (a or 1) * (self.Art.alpha or 1);
    end

    for _, Slice in ipairs(self.Slices) do
        Slice:SetVertexColor(r, g, b, a);
    end

    if (self.Header) then
        self.Header:SetVertexColor(r, g, b, a);
    end
end

---@param shown boolean
---@return nil
function Box:shown(shown)
    self.isHidden = not shown;

    for i, Slice in ipairs(self.Slices) do
        Slice:SetShown(shown and not (self.Unused and self.Unused[i]));
    end

    if (self.Header) then
        self.Header:SetShown(shown and self.hasHeader);
    end
end

--- A rounded rectangle made of 9 slices (8 for a ring) of the theme's generated textures
---
---@param Parent Frame
---@param kind string Fill|Ring
---@param radiusKey string|number A theme radius key or a pixel value
---@param layer string
---@param subLevel? number
---@param Insets? table left/top/right/bottom, negative values grow outwards
---@param Anchor? table Defaults to Parent
---@return table
function UI:rounded(Parent, kind, radiusKey, layer, subLevel, Insets, Anchor)
    local Rounded = self:mix({
        kind = kind,
        radiusKey = radiusKey,
        layer = layer,
        subLevel = subLevel or 0,
        Insets = Insets or {},
        Parent = Parent,
        Anchor = Anchor or Parent,
        Slices = {},
    }, Box);

    for i = 1, kind == "Fill" and 9 or 8 do
        Rounded.Slices[i] = Parent:CreateTexture(nil, layer, nil, subLevel or 0);
    end

    connectSlices(Rounded.Slices);
    Rounded:apply();

    return Rounded;
end

local Surface = {};

---@return nil
function Surface:apply()
    self.Fill:apply();

    if (self.Ring) then
        self.Ring:apply();
    end
end

--- Switch to another radius and texture set (e.g. "Bevel", nil is the flat "Rounded" set)
---
---@param radiusKey string|number
---@param textureSet? string
---@return nil
function Surface:shape(radiusKey, textureSet)
    self.Fill.radiusKey, self.Fill.textureSet = radiusKey, textureSet;

    if (self.Ring) then
        self.Ring.radiusKey, self.Ring.textureSet = radiusKey, textureSet;
    end

    self:apply();
end

--- Color the surface with a style table ({ fill = Color, ring = Color, }) or two colors
---
---@param FillOrStyle table
---@param Ring? table
---@return nil
function Surface:colors(FillOrStyle, Ring)
    local Fill = FillOrStyle;

    if (FillOrStyle.fill) then
        Fill, Ring = FillOrStyle.fill, FillOrStyle.ring;
    end

    self.Fill:color(Fill);

    if (self.Ring) then
        self.Ring:shown(Ring ~= nil);

        if (Ring) then
            self.Ring:color(Ring);
        end
    end
end

---@param shown boolean
---@return nil
function Surface:shown(shown)
    self.Fill:shown(shown);

    if (self.Ring) then
        self.Ring:shown(shown);
    end
end

--- A rounded fill with an optional 1px ring around it
---
---@param Parent Frame
---@param radiusKey string|number
---@param Options? table noRing, ringLayer, subLevel, Insets
---@return table
function UI:surface(Parent, radiusKey, Options)
    Options = Options or {};
    local subLevel = Options.subLevel == nil and 1 or Options.subLevel;

    local Result = self:mix({
        Fill = self:rounded(Parent, "Fill", radiusKey, "BACKGROUND", subLevel, Options.Insets),
    }, Surface);

    if (not Options.noRing) then
        Result.Ring = self:rounded(Parent, "Ring", radiusKey, Options.ringLayer or "BORDER", 0, Options.Insets);
    end

    return Result;
end

--- Round the corners of an icon (clients without mask support keep square icons)
---
---@param Owner Frame
---@param Texture Texture
---@param mask? string Another shape than the theme's rounded square
---@return nil
function UI:maskIcon(Owner, Texture, mask)
    if (not Owner.CreateMaskTexture) then
        return;
    end

    if (not Owner.IconMask) then
        Owner.IconMask = Owner:CreateMaskTexture();
        Owner.IconMask:SetAllPoints(Texture);
        Texture:AddMaskTexture(Owner.IconMask);
    end

    Owner.IconMask:SetTexture(mask or self:theme().textures .. "IconMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE");
end

--[[ TOOLTIPS ]]

local TooltipWatcher = CreateFrame("Frame");
TooltipWatcher:SetScript("OnEvent", function (_, _, key)
    local Owner = TooltipWatcher.Owner;

    if (key ~= "LSHIFT" and key ~= "RSHIFT") then
        return;
    end

    if (not Owner or not GameTooltip:IsOwned(Owner)) then
        TooltipWatcher:UnregisterEvent("MODIFIER_STATE_CHANGED");
        TooltipWatcher.Owner = nil;
        return;
    end

    -- Shift compares the item with what we're wearing, the tooltip only picks that up when rebuilt
    UI:itemTooltip(Owner, TooltipWatcher.itemLink, TooltipWatcher.note, TooltipWatcher.noteColor);
end);

---@param Owner Frame
---@param content string|table|function
---@return nil
function UI:showTooltip(Owner, content)
    if (type(content) == "function") then
        content(Owner, GameTooltip);
        return;
    end

    GameTooltip:SetOwner(Owner, Owner.tooltipAnchor or DEFAULT_TOOLTIP_ANCHOR, Owner.tooltipOffset or 0, 0);

    if (type(content) == "table") then
        GameTooltip:SetText(content[1]);

        for i = 2, #content do
            GameTooltip:AddLine(content[i], 1, 1, 1);
        end
    elseif (Owner.tooltipWraps) then
        GameTooltip:SetText(content, 1, 1, 1, 1, true);
    else
        GameTooltip:SetText(content);
    end

    GameTooltip:Show();
end

--- An extra line below the item
---
---@param Tooltip table
---@param note? string
---@param noteColor? table|string
---@return nil
local function addTooltipNote(Tooltip, note, noteColor)
    if (GL:empty(note)) then
        return;
    end

    local r, g, b = unpack(UI:color(noteColor));

    Tooltip:AddLine(" ");
    Tooltip:AddLine(note, r, g, b, true);
end

--- Show an item tooltip that refreshes when shift is pressed or released
---
---@param Owner Frame
---@param itemLink string|nil
---@param note? string An extra line below the item
---@param noteColor? table|string See UI:color
---@return nil
function UI:itemTooltip(Owner, itemLink, note, noteColor)
    if (GL:empty(itemLink)) then
        return;
    end

    GameTooltip:SetOwner(Owner, Owner.tooltipAnchor or DEFAULT_TOOLTIP_ANCHOR);
    GameTooltip:SetHyperlink(itemLink);
    addTooltipNote(GameTooltip, note, noteColor);
    GameTooltip:Show();

    TooltipWatcher.Owner = Owner;
    TooltipWatcher.itemLink = itemLink;
    TooltipWatcher.note, TooltipWatcher.noteColor = note, noteColor;
    TooltipWatcher:RegisterEvent("MODIFIER_STATE_CHANGED");
end

local PlainItemTooltip, ComparedItemTooltip;

---@param globalName string
---@return table
local function createPlainTooltip(globalName)
    local Tooltip = CreateFrame("GameTooltip", globalName, UIParent, "GameTooltipTemplate");
    Tooltip:SetFrameStrata("TOOLTIP");
    Tooltip:SetClampedToScreen(true);

    -- Without TooltipDataProcessor our own lines (soft reserves, prio etc) need a hook per tooltip
    if (not (C_TooltipInfo and TooltipDataProcessor)) then
        Tooltip:HookScript("OnTooltipSetItem", function (Self)
            GL.onTooltipSetItemFunc(Self);
        end);
    end

    return Tooltip;
end

---@param Tooltip table
---@param itemLink string
---@param note? string
---@param noteColor? table|string
---@return nil
local function fillPlainTooltip(Tooltip, itemLink, note, noteColor)
    Tooltip:SetHyperlink(itemLink);
    addTooltipNote(Tooltip, note, noteColor);
    Tooltip:Show();
end

--- Show an item tooltip that never compares with what we're wearing. The game only compares on its own GameTooltip
---
---@param Owner Frame
---@param itemLink string|nil
---@param note? string An extra line below the item
---@param noteColor? table|string See UI:color
---@return nil
function UI:plainItemTooltip(Owner, itemLink, note, noteColor)
    if (GL:empty(itemLink)) then
        return;
    end

    if (not PlainItemTooltip) then
        PlainItemTooltip = createPlainTooltip("GargulPlainItemTooltip");
        PlainItemTooltip:HookScript("OnHide", function ()
            if (ComparedItemTooltip) then
                ComparedItemTooltip:Hide();
            end
        end);
    end

    if (ComparedItemTooltip) then
        ComparedItemTooltip:Hide();
    end

    PlainItemTooltip:SetOwner(Owner, Owner.tooltipAnchor or DEFAULT_TOOLTIP_ANCHOR);
    fillPlainTooltip(PlainItemTooltip, itemLink, note, noteColor);
end

--- Show an item tooltip with another item next to it, instead of what we're wearing
---
---@param Owner Frame
---@param itemLink string|nil
---@param comparedLink string|nil
---@param note? string An extra line below the compared item
---@param noteColor? table|string See UI:color
---@return nil
function UI:comparedItemTooltip(Owner, itemLink, comparedLink, note, noteColor)
    if (GL:empty(itemLink) or GL:empty(comparedLink)) then
        return;
    end

    self:plainItemTooltip(Owner, itemLink);

    ComparedItemTooltip = ComparedItemTooltip or createPlainTooltip("GargulComparedItemTooltip");
    ComparedItemTooltip:SetOwner(PlainItemTooltip, "ANCHOR_NONE");
    ComparedItemTooltip:SetPoint("TOPLEFT", PlainItemTooltip, "TOPRIGHT", 2, 0);
    fillPlainTooltip(ComparedItemTooltip, comparedLink, note, noteColor);

    -- No room on the right, use the left side
    if ((PlainItemTooltip:GetRight() or 0) + ComparedItemTooltip:GetWidth() > UIParent:GetRight()) then
        ComparedItemTooltip:ClearAllPoints();
        ComparedItemTooltip:SetPoint("TOPRIGHT", PlainItemTooltip, "TOPLEFT", -2, 0);
    end
end

--- Hide the tooltip, but only when this owner is the one showing it
---
---@param Owner Frame
---@return nil
function UI:hideTooltip(Owner)
    if (PlainItemTooltip and (not Owner or PlainItemTooltip:IsOwned(Owner))) then
        PlainItemTooltip:Hide();
    end

    if (Owner and not GameTooltip:IsOwned(Owner)) then
        return;
    end

    GameTooltip:Hide();

    if (TooltipWatcher.Owner) then
        TooltipWatcher:UnregisterEvent("MODIFIER_STATE_CHANGED");
        TooltipWatcher.Owner = nil;
    end
end

--[[ POSITIONS ]]

--- Save a frame's position under UI.<identifier>.Position, the same keys GL.Interface uses
---
---@param Frame Frame
---@param identifier string
---@return nil
function UI:savePosition(Frame, identifier)
    local point, _, relativePoint, offsetX, offsetY = Frame:GetPoint();
    local key = ("UI.%s.Position"):format(identifier);

    GL.Settings:set(key .. ".point", point);
    GL.Settings:set(key .. ".relativePoint", relativePoint);
    GL.Settings:set(key .. ".offsetX", offsetX);
    GL.Settings:set(key .. ".offsetY", offsetY);
end

--- Put a frame back where the player left it, or in the center of the screen
---
---@param Frame Frame
---@param identifier string
---@return nil
function UI:restorePosition(Frame, identifier)
    local key = ("UI.%s.Position"):format(identifier);

    Frame:ClearAllPoints();
    Frame:SetPoint(
        GL.Settings:get(key .. ".point", "CENTER"),
        UIParent,
        GL.Settings:get(key .. ".relativePoint", "CENTER"),
        GL.Settings:get(key .. ".offsetX", 0),
        GL.Settings:get(key .. ".offsetY", 0)
    );
end

--- Round a distance to whole screen pixels
---
---@param Frame Frame
---@param value number
---@return number
function UI:snap(Frame, value)
    local pixel = self:pixel(Frame);

    return math.floor(value / pixel + .5) * pixel;
end

--- Anchor a frame by its top left corner so height changes grow it downwards instead of from the center. On whole screen
--- pixels, or texts and textures in it each round their own way
---
---@param Frame Frame
---@return nil
function UI:pinTopLeft(Frame)
    local left, top = Frame:GetLeft(), Frame:GetTop();

    if (left and top) then
        left, top = self:snap(Frame, left), self:snap(Frame, top);
        Frame:ClearAllPoints();
        Frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top);
    end
end
