local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local QUALITY_KEYS = {
    [0] = "poor",
    [1] = "common",
    [2] = "uncommon",
    [3] = "rare",
    [4] = "epic",
    [5] = "legendary",
    [6] = "artifact",
    [7] = "heirloom",
};

---@param quality number|nil
---@return table|nil
function UI:qualityColor(quality)
    return quality and self:theme().quality[QUALITY_KEYS[quality]];
end

--- Slot, type and item level of a loaded item, e.g. "Head  ·  Plate  ·  Item level 76"
---
---@param Details table From GL:onItemLoadDo
---@return string
function UI:itemSummary(Details)
    local Parts = {};
    local inventoryType = Details.inventoryType;
    local equipLocation = inventoryType and not strfind(inventoryType, "NON_EQUIP") and _G[inventoryType];
    local subType = select(7, GL.GetItemInfo(Details.link));

    if (not GL:empty(equipLocation)) then
        table.insert(Parts, equipLocation);
    end

    if (not GL:empty(subType) and subType ~= equipLocation) then
        table.insert(Parts, subType);
    end

    -- Quest items, recipes and the like all report item level 1
    if (not GL:empty(equipLocation) and GL:higherThanZero(Details.level)) then
        table.insert(Parts, (L["Item level %s"]):format(Details.level));
    end

    return table.concat(Parts, "  ·  ");
end

---@class UIItemIcon
local ItemIcon = {};

-- Item icons have a border baked in
local ICON_COORDS = { .07, .93, .07, .93, };

--- Show an item by link or ID, its quality colors the frame once the item is loaded
---
---@param itemLinkOrID string|number|nil
---@return table
function ItemIcon:item(itemLinkOrID)
    self.itemLink = type(itemLinkOrID) == "string" and itemLinkOrID or nil;
    self.quality = nil;
    self.Icon:SetTexture(UI:itemIcon(itemLinkOrID));
    self.Icon:SetTexCoord(unpack(ICON_COORDS));
    self:restyle();

    -- Also without an item, the previous one can still be loading
    local token = (self.itemToken or 0) + 1;
    self.itemToken = token;

    if (not itemLinkOrID) then
        return self;
    end

    GL:onItemLoadDo(itemLinkOrID, function (Details)
        if (self.itemToken ~= token or not Details) then
            return;
        end

        self.itemLink = self.itemLink or Details.link;
        self.quality = Details.quality;
        self:restyle();
    end);

    return self;
end

--- Show a plain texture instead of an item (no quality, no tooltip)
---
---@param texture string|number
---@param Coords? table { left, right, top, bottom, }, the part of a texture that isn't an icon, e.g. a portrait
---@return table
function ItemIcon:texture(texture, Coords)
    self.itemToken = (self.itemToken or 0) + 1;
    self.itemLink, self.quality = nil, nil;
    self.Icon:SetTexture(texture);
    self.Icon:SetTexCoord(unpack(Coords or ICON_COORDS));

    return self:restyle();
end

---@param dimmed boolean
---@return table
function ItemIcon:dimmed(dimmed)
    self.isDimmed = dimmed;

    return self:restyle();
end

--- Show the item tooltip on hover and support shift/ctrl clicks
---
---@param interactive? boolean
---@return table
function ItemIcon:interactive(interactive)
    interactive = interactive ~= false;
    self:EnableMouse(interactive);
    self.tooltipContent = interactive and ItemIcon.showItemTooltip or nil;

    if (interactive) then
        UI:enableWidgetScripts(self);
        self:SetScript("OnMouseDown", ItemIcon.handleMouseDown);
    end

    return self;
end

---@return nil
function ItemIcon:showItemTooltip()
    UI:itemTooltip(self, self.itemLink);
end

---@return nil
function ItemIcon:handleMouseDown()
    if (self.itemLink) then
        HandleModifiedItemClick(self.itemLink);
    end
end

---@param Theme table
---@return nil
function ItemIcon:applyStyle(Theme)
    local Style = Theme.ItemIcon;
    local QualityColor = UI:qualityColor(self.quality);

    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Surface:shape(Style.radius, Style.texture);
        self.Icon:ClearAllPoints();
        self.Icon:SetPoint("TOPLEFT", self, "TOPLEFT", Style.inset, -Style.inset);
        self.Icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -Style.inset, Style.inset);
        UI:maskIcon(self, self.Icon);
    end

    if (QualityColor) then
        self.Surface:colors(UI:fade(QualityColor, Style.fillAlpha), QualityColor);
    else
        self.Surface:colors(Theme.color.well, Style.ring);
    end

    self.Icon:SetDesaturated(self.isDimmed and true or false);
    self:SetAlpha(self.isDimmed and Style.dimmedAlpha or 1);
end

--- A rounded, quality-framed item icon: UI.ItemIcon(Parent):size(40, 40):item(link):interactive()
---
---@param Parent Frame
---@return table
function UI.ItemIcon(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.Surface = UI:surface(Frame, "card");
    Frame.Icon = Frame:CreateTexture(nil, "ARTWORK");
    Frame.Icon:SetTexCoord(unpack(ICON_COORDS));

    UI:adopt(Frame, Parent, ItemIcon);
    Frame:EnableMouse(false);
    Frame:restyle();

    return Frame;
end
