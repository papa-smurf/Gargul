local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIGearPanel
local GearPanel = {};

--- Show what a roller wears, next to the item being rolled off if that goes in the same slot
---
---@param Owner Frame
---@param itemLink string|nil
---@param slot number|nil
---@return nil
function UI:wornItemTooltip(Owner, itemLink, slot)
    if (GL.RollOff:rolledItemFitsSlot(slot)) then
        self:comparedItemTooltip(Owner, GL.RollOff.CurrentRollOff.itemLink, itemLink, L["Currently worn"], "accent");
        return;
    end

    self:plainItemTooltip(Owner, itemLink);
end

--[[ ROWS ]]

local GearRow = {};

---@param Theme table
---@return nil
function GearRow:applyStyle(Theme)
    local List = Theme.List;

    self.Surface.Fill.radiusKey = List.rowRadius;
    self.Surface:apply();
    self.Surface:colors(self.isHovered and List.rowHover or List.rowClear);
end

---@return nil
function GearRow:showItemTooltip()
    UI:wornItemTooltip(self, self.itemLink, self.slot);
end

---@return nil
function GearRow:handleMouseDown()
    if (self.itemLink) then
        HandleModifiedItemClick(self.itemLink);
    end
end

---@param Parent table
---@return table
local function createRow(Parent)
    local Style = UI:theme().GearPanel;
    local Row = UI.Row(Parent):gap("sm"):padding(0, "xs"):height(Style.rowHeight);

    UI:mix(Row, GearRow);
    Row.hoverStyle = true;
    Row.Surface = UI:surface(Row, "sm", { noRing = true, });
    Row.Icon = UI.ItemIcon(Row):size(Style.iconSize, Style.iconSize);
    Row.Name = UI.Text(Row):size("sm"):grow();
    Row:EnableMouse(true);
    Row:tooltip(GearRow.showItemTooltip);
    Row:SetScript("OnMouseDown", GearRow.handleMouseDown);
    Row:restyle();

    return Row;
end

--[[ PANEL ]]

--- Show everything a player wears next to Anchor, or hide the panel if it already shows that player
---
---@param playerFQN string
---@param Anchor? Frame
---@return nil
function GearPanel:toggle(playerFQN, Anchor)
    local playerKey = GL.RollOff:gearPlayerKey(playerFQN);

    if (not playerKey) then
        return;
    end

    if (self.playerKey == playerKey and self:IsShown()) then
        self:Hide();
        return;
    end

    self:showPlayer(playerKey, Anchor);
end

---@param playerKey string
---@return string|nil
local function playerClass(playerKey)
    for _, Roll in pairs(GL.RollOff.CurrentRollOff.Rolls or {}) do
        if (GL.RollOff:gearPlayerKey(Roll.player) == playerKey) then
            return Roll.class;
        end
    end

    for _, Player in pairs(GL.User:groupMembers()) do
        if (GL.RollOff:gearPlayerKey(Player.fqn) == playerKey) then
            return Player.class;
        end
    end
end

---@param playerKey string
---@param Anchor? Frame
---@return nil
function GearPanel:showPlayer(playerKey, Anchor)
    local Gear = GL.RollOff.EquippedGearByPlayer[playerKey];

    if (not Gear or not next(Gear)) then
        self:Hide();
        return;
    end

    self.playerKey = playerKey;
    self.renderID = (self.renderID or 0) + 1;
    local renderID = self.renderID;

    local slots = {};
    for slot in pairs(Gear) do
        table.insert(slots, slot);
    end
    table.sort(slots);

    local name = strsplit("-", playerKey);
    self.Title:text(("%s  ·  |c%s%s|r"):format(L["Worn items"], UI:hex(UI:classColor(playerClass(playerKey))), name));
    self.Warning:shown(GL.RollOff.GearWasInspectedByPlayer[playerKey] and true or false);

    for i, slot in ipairs(slots) do
        local Row = self.Rows[i] or createRow(self.List);
        self.Rows[i] = Row;

        Row.itemLink = nil;
        Row.slot = slot;
        Row.Icon:item(nil);
        Row.Name:text("...");
        Row:shown(true);

        GL:hydrateItemLink(Gear[slot], function (itemLink)
            if (not itemLink or self.renderID ~= renderID) then
                return;
            end

            Row.itemLink = itemLink;
            Row.Icon:item(itemLink);
            Row.Name:text(itemLink);
        end);
    end

    for i = #slots + 1, #self.Rows do
        self.Rows[i]:shown(false);
    end

    self:ClearAllPoints();

    -- Ride along with the window that opened us so we're never buried behind it
    if (Anchor) then
        self:SetScale(Anchor:GetEffectiveScale() / UIParent:GetEffectiveScale());
        self:SetFrameStrata(Anchor:GetFrameStrata());
        self:SetFrameLevel(Anchor:GetFrameLevel() + 10);
        self:SetPoint("TOPLEFT", Anchor, "TOPRIGHT", 6, 0);
    else
        self:SetScale(1);
        self:SetPoint("CENTER", UIParent, "CENTER");
    end

    self:Show();
    UI:flush();
end

---@param Theme table
---@return nil
function GearPanel:applyStyle(Theme)
    local Style, Window = Theme.GearPanel, Theme.Window;

    self.Surface:shape(Window.radius, Window.texture);
    self.Surface:colors(Window.fill, Window.ring);
    self.Warning.Icon:SetVertexColor(unpack(Style.warning));
    self.Header:height(Style.titleHeight - Style.padding);
    self.Body:padding(Style.padding):width(Style.width);
end

--- The list of everything a player wears, create once and call :toggle() / :showPlayer()
---
---@return table
function UI.GearPanel()
    local Frame = CreateFrame("Frame", nil, UIParent);

    Frame:Hide();
    Frame:EnableMouse(true);
    Frame.Rows = {};
    Frame.Surface = UI:surface(Frame, "window");

    Frame.Body = UI.Stack(Frame);
    Frame.Body:SetPoint("TOPLEFT");
    Frame.Body:onLayout(function (_, width, height)
        Frame:SetSize(width, height);
    end);

    Frame.Header = UI.Row(Frame.Body):gap("sm"):padding(0, "xs");

    Frame.Warning = CreateFrame("Frame", nil, Frame.Header);
    Frame.Warning.Icon = Frame.Warning:CreateTexture(nil, "ARTWORK");
    Frame.Warning.Icon:SetAllPoints();
    Frame.Warning.Icon:SetTexture("Interface/DialogFrame/UI-Dialog-Icon-AlertNew");
    UI:adopt(Frame.Warning, Frame.Header);
    Frame.Warning:size(14, 14):tooltip(L["Inspected gear: less reliable because this player doesn't have Gargul"]);

    Frame.Title = UI.Text(Frame.Header):font("bold"):size("lg"):grow();
    Frame.Close = UI.Button(Frame.Header):variant("ghost"):glyph("close"):size(20, 20);
    Frame.Close:onClick(function ()
        Frame:Hide();
    end);

    Frame.List = UI.Stack(Frame.Body);

    UI:adopt(Frame, nil, GearPanel);
    Frame:SetScript("OnHide", function ()
        Frame.playerKey = nil;
    end);
    Frame:restyle();

    return Frame;
end
