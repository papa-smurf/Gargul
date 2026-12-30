---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local GLYPHS = {
    close = "×",
};

-- Drawn instead of typed, font glyphs sit off-center in their box
local BAR_GLYPHS = {
    menu = "menu",
    minimize = "minus",
    minus = "minus",
    plus = "plus",
};

-- Drawn from a texture in the theme's Button style
local TEXTURE_GLYPHS = {
    settings = "settingsTexture",
    undo = "undoTexture",
};
local LABEL_INSET = 4;

---@class UIButton
local Button = {};

---@param value string|nil
---@return table
function Button:text(value)
    self:SetText(value or "");
    self:fit();

    return self:invalidate();
end

---@return string
function Button:getText()
    return self:GetText() or "";
end

--- default, primary, ghost, outline, link or handle (see the theme's Button styles)
---
---@param name string
---@return table
function Button:variant(name)
    self.variantName = name;
    self:restyle();
    self:fit();

    return self:invalidate();
end

---@return nil
function Button:refreshFont()
    if (UI:refreshFont(self.Label)) then
        self:SetText(self:GetText() or "");
    end
end

--- Refresh the font once more on the first show, the immediate refresh isn't always enough after a cold start
---
---@return nil
function Button:handleShow()
    -- The scale can be different from when the bars were placed
    if (self.GlyphBars) then
        self:restyle();
    end

    if (self.fontRefreshedOnShow) then
        return;
    end

    self.fontRefreshedOnShow = true;
    C_Timer.After(0, function ()
        self:refreshFont();
    end);
end

---@param enabled boolean
---@return table
function Button:enabled(enabled)
    self.enabledByHover = false;
    self:SetEnabled(enabled ~= false);

    return self:restyle();
end

--- Enable a disabled button while it's hovered, so it can still be clicked when we might be wrong
---
---@param enable? boolean
---@return table
function Button:enableOnHover(enable)
    self.enableOnHoverFlag = enable ~= false;

    return self;
end

--- Show a glyph instead of text: close, menu, minimize, restore, plus, minus, settings or undo
---
---@param name string
---@return table
function Button:glyph(name)
    self.glyphName = name;

    if (name == "restore" and not self.GlyphBox) then
        local inset = UI:theme().Button.restoreInset;
        self.GlyphBox = UI:rounded(self, "Ring", "xs", "ARTWORK", 0, { left = inset, right = inset, top = inset, bottom = inset, });
    end

    if (self.GlyphBox) then
        self.GlyphBox:shown(name == "restore");
    end

    if (BAR_GLYPHS[name] and not self.GlyphBars) then
        self.GlyphBars = { self:CreateTexture(nil, "OVERLAY"), self:CreateTexture(nil, "OVERLAY"), self:CreateTexture(nil, "OVERLAY"), };

        for _, Bar in ipairs(self.GlyphBars) do
            Bar:SetColorTexture(1, 1, 1, 1);
        end
    end

    if (TEXTURE_GLYPHS[name] and not self.GlyphTexture) then
        self.GlyphTexture = self:CreateTexture(nil, "OVERLAY");
    end

    return self:restyle();
end

---@return boolean
function Button:isTruncated()
    if (self.glyphName) then
        return false;
    end

    local textWidth = (self.Label.GetUnboundedStringWidth or self.Label.GetStringWidth)(self.Label);

    return textWidth > self:GetWidth() - LABEL_INSET * 2 + .5;
end

---@return nil
function Button:handleEnter()
    if (self.enableOnHoverFlag and not self:IsEnabled()) then
        self.enabledByHover = true;
        self:Enable();
    end

    -- A label cut off with an ellipsis shows in full on hover, unless the button has a tooltip of its own
    if (not self.tooltipContent and self:isTruncated()) then
        self.showsFullText = true;
        UI:showTooltip(self, self:getText());
    end
end

---@return nil
function Button:handleLeave()
    if (self.enabledByHover) then
        self.enabledByHover = false;
        self:Disable();
    end

    if (self.showsFullText) then
        self.showsFullText = false;
        UI:hideTooltip(self);
    end
end

---@return nil
function Button:handleMouseDown()
    if (self:IsEnabled()) then
        self.isPressed = true;
        self:restyle();
    end
end

---@return nil
function Button:handleMouseUp()
    self.isPressed = false;
    self:restyle();
end

--- A click that hides the button (e.g. minimize) arrives before the mouse up, so it would come back pressed
---
---@return nil
function Button:handleHide()
    if (self.isPressed or self.isHovered) then
        self:dispatchLeave();
    end
end

---@return string
function Button:state()
    if (not self:IsEnabled()) then
        return "disabled";
    end

    if (self.isPressed) then
        return "pressed";
    end

    return self.isHovered and "hover" or "normal";
end

--- Draw the theme's button art (a left cap, a stretched middle and a right cap) and its glow
---
---@param Art? table
---@param State table
---@return nil
function Button:applyArt(Art, State)
    local Left, Middle, Right, Glow = self.ArtLeft, self.ArtMiddle, self.ArtRight, self.Glow;

    Left:SetShown(Art ~= nil);
    Middle:SetShown(Art ~= nil);
    Right:SetShown(Art ~= nil);
    Glow:SetShown(Art ~= nil and State.glow ~= nil);

    if (not Art) then
        return;
    end

    local file = Art[self:state()] or Art.normal;
    local capRight, middleRight, width, height = unpack(Art.coords);

    Left:SetTexture(file);
    Middle:SetTexture(file);
    Right:SetTexture(file);
    Left:SetTexCoord(0, capRight, 0, height);
    Middle:SetTexCoord(capRight, middleRight, 0, height);
    Right:SetTexCoord(middleRight, width, 0, height);
    Left:SetWidth(Art.capWidth);
    Right:SetWidth(Art.capWidth);

    if (State.glow) then
        Glow:SetTexture(Art.glow);
        Glow:SetTexCoord(0, width, 0, height);
        Glow:SetBlendMode("ADD");
        Glow:SetVertexColor(unpack(State.glow));
    end
end

--- Draw the glyph with the game's own button (e.g. the red X), which replaces the label, the surface and the bars
---
---@param Variant table
---@return boolean False when the theme or the client doesn't have it
function Button:applyGlyphArt(Variant)
    local Art = Variant.glyphArt and Variant.glyphArt[self.glyphName];
    local state = self:state();
    local isShown = Art ~= nil and (Art.file or UI:atlasInfo(Art.normal)) ~= nil;

    if (isShown and not self.GlyphArt) then
        self.GlyphArt = self:CreateTexture(nil, "ARTWORK", nil, 2);
        self.GlyphGlow = self:CreateTexture(nil, "ARTWORK", nil, 3);
        self.GlyphGlow:SetAllPoints(self.GlyphArt);
        self.GlyphGlow:SetBlendMode("ADD");
    end

    if (self.GlyphArt) then
        self.GlyphArt:SetShown(isShown);
        self.GlyphGlow:SetShown(isShown and state == "hover"
            and (Art.file ~= nil or UI:setAtlas(self.GlyphGlow, Art.glow or Variant.glyphArt.glow)));
    end

    if (isShown) then
        if (Art.file) then
            for _, Texture in ipairs({ self.GlyphArt, self.GlyphGlow, }) do
                Texture:SetTexture(Art.file);
                Texture:SetTexCoord(0, 1, 0, 1);
            end
        elseif (not UI:setAtlas(self.GlyphArt, Art[state])) then
            UI:setAtlas(self.GlyphArt, Art.normal);
        end

        local Color = Art.color or { 1, 1, 1, 1, };
        self.GlyphArt:SetVertexColor(unpack(Color));
        self.GlyphGlow:SetVertexColor(unpack(Color));
        self:placeGlyphArt(Art);
    end

    -- Emptied instead of made see-through: coloring a text also sets its alpha, which brings it back
    if (self.glyphName) then
        self:SetText(not isShown and GLYPHS[self.glyphName] or "");
    end

    return isShown;
end

--- Art with a size is an icon in the middle of the button, without one it's the whole button
---
---@param Art table
---@return nil
function Button:placeGlyphArt(Art)
    self.GlyphArt:ClearAllPoints();
    self.GlyphArt:SetDesaturated(not self:IsEnabled() and Art.disabled == nil);
    self.GlyphGlow:SetAlpha(Art.glowAlpha or 1);

    if (not Art.size) then
        self.GlyphArt:SetAllPoints();
        return;
    end

    local offset = self.isPressed and 1 or 0;
    self.GlyphArt:SetSize(unpack(Art.size));
    self.GlyphArt:SetPoint("CENTER", self, "CENTER", offset, -offset);
end

---@param Theme table
---@return nil
function Button:applyStyle(Theme)
    local Style = Theme.Button;
    local Variant = Style[self.variantName] or Style.default;
    local State = Variant[self:state()];
    local radiusKey = Variant.radius or Style.radius;
    local fontKey, sizeKey = Variant.font or "regular", Variant.size or Style.size;

    -- Textures and fonts only change with the theme or variant, hovering only recolors
    if (self.styledTheme ~= Theme or self.styledVariant ~= self.variantName) then
        self.styledTheme, self.styledVariant = Theme, self.variantName;
        self.Surface:shape(radiusKey, Variant.texture or Style.texture);

        local radius = Theme.radius[radiusKey] or 0;
        self.Sheen:ClearAllPoints();
        self.Sheen:SetPoint("TOPLEFT", self, "TOPLEFT", radius, -1);
        self.Sheen:SetPoint("TOPRIGHT", self, "TOPRIGHT", -radius, -1);

        UI:applyFont(self.Label, fontKey, sizeKey);
        self:refreshFont();

        if (self.GlyphBox) then
            local inset = Style.restoreInset;
            self.GlyphBox.Insets = { left = inset, right = inset, top = inset, bottom = inset, };
            self.GlyphBox:apply();
        end
    end

    local clear = Theme.color.clear;
    local hasGlyphArt = self:applyGlyphArt(Variant);
    local GlyphColor = hasGlyphArt and clear or State.text;

    self:applyArt(Variant.art and Style.art, State);
    self.Surface:colors(not hasGlyphArt and State.fill or clear, not hasGlyphArt and State.ring or nil);
    self.Sheen:SetColorTexture(unpack(not hasGlyphArt and State.sheen or clear));
    self.Label:SetTextColor(unpack(State.text));
    self.Label:ClearAllPoints();

    local yOffset = self.isPressed and -1 or 0;
    if (self.glyphName) then
        self.Label:SetPoint("CENTER", self, "CENTER", 0, yOffset);
    else
        -- Text that doesn't fit is cut off with an ellipsis instead of spilling onto its neighbours
        self.Label:SetPoint("LEFT", self, "LEFT", LABEL_INSET, yOffset);
        self.Label:SetPoint("RIGHT", self, "RIGHT", -LABEL_INSET, yOffset);
    end

    if (self.GlyphBox) then
        self.GlyphBox:color(GlyphColor);
    end

    if (self.GlyphTexture) then
        local texture = Style[TEXTURE_GLYPHS[self.glyphName]];

        self.GlyphTexture:SetShown(texture ~= nil);
        self.GlyphTexture:SetTexture(texture);
        self.GlyphTexture:SetSize(Style.glyphTextureSize, Style.glyphTextureSize);
        self.GlyphTexture:SetVertexColor(unpack(GlyphColor));
        self.GlyphTexture:ClearAllPoints();
        self.GlyphTexture:SetPoint("CENTER", self, "CENTER", 0, yOffset);
    end

    if (self.GlyphBars) then
        self:placeBars(Variant, Style, yOffset);

        for _, Bar in ipairs(self.GlyphBars) do
            Bar:SetVertexColor(unpack(GlyphColor));
        end
    end
end

--- Size and space the bars in whole screen pixels. A bar thinner than a pixel disappears on some spots of the screen
---
---@param Variant table
---@param Style table
---@param yOffset number
---@return nil
function Button:placeBars(Variant, Style, yOffset)
    local pixel = UI:pixel(self);
    local function pixels(size)
        return math.max(1, math.floor(size / pixel + .5));
    end

    local shape = BAR_GLYPHS[self.glyphName];
    local isMenu = shape == "menu";
    local length = pixels(Variant.glyphLength or Style.glyphLength);
    local thickness = pixels(Variant.glyphThickness or Style.glyphThickness);
    local step = pixels(Variant.glyphGap or Style.glyphGap) + thickness;
    local Horizontal, Second, Third = unpack(self.GlyphBars);

    -- Both odd or both even, otherwise the bars of a plus can't share a center
    if ((length - thickness) % 2 == 1) then
        length = length + 1;
    end

    Horizontal:SetShown(shape ~= nil);
    Horizontal:SetSize(length * pixel, thickness * pixel);
    Second:SetShown(shape == "plus" or isMenu);
    Second:SetSize((isMenu and length or thickness) * pixel, (isMenu and thickness or length) * pixel);
    Third:SetShown(isMenu);
    Third:SetSize(length * pixel, thickness * pixel);

    -- The quarter pixel keeps the edges away from the middle of a pixel, where they could round either way
    local shift = pixel / 4;
    local Offsets = { 0, step * pixel, -step * pixel, };

    for i, Bar in ipairs(self.GlyphBars) do
        Bar:ClearAllPoints();
        Bar:SetPoint("CENTER", self, "CENTER", shift, shift + yOffset + (isMenu and Offsets[i] or 0));
    end
end

---@return number, number
function Button:naturalSize()
    local Style = self:theme().Button;
    local width = self.fixedWidth;

    if (not width) then
        local textWidth = (self.Label.GetUnboundedStringWidth or self.Label.GetStringWidth)(self.Label);
        width = math.ceil(textWidth) + Style.paddingX * 2;
    end

    return width, self.fixedHeight or Style.height;
end

--- Size to the content when no container does it for us
---
---@return nil
function Button:fit()
    if (not self.LayoutParent) then
        self:SetSize(self:naturalSize());
    end
end

--- A themed, rounded button: UI.Button(Parent):text("Roll"):variant("primary"):onClick(fn)
---
---@param Parent Frame
---@param globalName? string
---@return table
function UI.Button(Parent, globalName)
    local Frame = CreateFrame("Button", globalName, Parent);

    Frame.variantName = "default";
    Frame.hoverStyle = true;
    Frame.Surface = UI:surface(Frame, "control");
    Frame.Sheen = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Sheen:SetHeight(1);
    Frame.ArtLeft = Frame:CreateTexture(nil, "BACKGROUND", nil, 2);
    Frame.ArtLeft:SetPoint("TOPLEFT");
    Frame.ArtLeft:SetPoint("BOTTOMLEFT");
    Frame.ArtRight = Frame:CreateTexture(nil, "BACKGROUND", nil, 2);
    Frame.ArtRight:SetPoint("TOPRIGHT");
    Frame.ArtRight:SetPoint("BOTTOMRIGHT");
    Frame.ArtMiddle = Frame:CreateTexture(nil, "BACKGROUND", nil, 2);
    Frame.ArtMiddle:SetPoint("TOPLEFT", Frame.ArtLeft, "TOPRIGHT");
    Frame.ArtMiddle:SetPoint("BOTTOMRIGHT", Frame.ArtRight, "BOTTOMLEFT");
    Frame.Glow = Frame:CreateTexture(nil, "ARTWORK", nil, 1);
    Frame.Glow:SetAllPoints();
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetWordWrap(false);
    Frame:SetFontString(Frame.Label);

    -- applyStyle offsets pressed labels itself, the engine's offset sticks when a click hides the button
    Frame:SetPushedTextOffset(0, 0);
    Frame:SetMotionScriptsWhileDisabled(true);

    UI:adopt(Frame, Parent, Button);
    UI:enableWidgetScripts(Frame);
    Frame:SetScript("OnMouseDown", Button.handleMouseDown);
    Frame:SetScript("OnMouseUp", Button.handleMouseUp);
    Frame:SetScript("OnHide", Button.handleHide);
    Frame:SetScript("OnShow", Button.handleShow);
    Frame:restyle();
    Frame:fit();

    return Frame;
end
