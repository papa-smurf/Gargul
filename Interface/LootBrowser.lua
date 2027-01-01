local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local GLOBAL_NAME = "GargulLootBrowser";

-- Encounter journal portraits are 128x64 with the boss a bit left of the middle
local PORTRAIT_COORDS = { .1875, .6875, 0, 1, };

--- Browse the curated loot raid > boss > item below an item input, opened by the button inside it. With loot for
--- raids and dungeons it starts with a choice between the two.
--- Picking an item does what picking a search result does and closes it, so the window shows what changed.
--- Opening it again for the same picker goes back to where it was.
---
---@class LootBrowser
---@field _Frame table|nil
---@field _Picker ItemPicker|nil The picker it's open for
---@field _LastPicker ItemPicker|nil The picker _isRaid, _Instance, _Boss and _all belong to
---@field _isRaid boolean|nil The instances shown are raids or dungeons, nil for all of them or the choice
---@field _Instance table|nil The instance shown, nil for the list of instances
---@field _Boss table|nil The boss shown, nil for the list of bosses
---@field _all boolean Showing every item of _Instance
local LootBrowser = {
    _Frame = nil,
    _Picker = nil,
    _LastPicker = nil,
    _isRaid = nil,
    _Instance = nil,
    _Boss = nil,
    _all = false,
    _Preloaded = setmetatable({}, { __mode = "k", }),
};
GL.Interface.LootBrowser = LootBrowser; ---@type LootBrowser

---@param Picker ItemPicker
---@return boolean
function LootBrowser:isOpenFor(Picker)
    return self._Frame ~= nil and self._Frame:IsShown() and self._Picker == Picker;
end

---@param Picker ItemPicker
---@return nil
function LootBrowser:toggle(Picker)
    if (self:isOpenFor(Picker)) then
        self:close();
        return;
    end

    self:open(Picker);
end

--- Open below the picker's input, where it was for this picker or else at the instance the player is in
---
---@param Picker ItemPicker
---@return nil
function LootBrowser:open(Picker)
    local LootTables = GL.LootTables;
    if (not LootTables or not LootTables:hasLoot()) then
        return;
    end

    local ItemPicker = GL.Interface.ItemPicker;
    Picker:activate();
    ItemPicker:hideSuggestions();
    ItemPicker:browserUsed();

    self._Picker = Picker;
    local Frame = self:frame();
    local Anchor = Picker.Input;

    Frame:SetScale(Anchor:GetEffectiveScale() / UIParent:GetEffectiveScale());
    Frame:SetWidth(math.max(UI:theme().ItemSearch.width, Anchor:GetWidth()));
    Frame:Show();

    local Current = LootTables:currentInstance();
    if (self._LastPicker == Picker) then
        if (not self._Instance) then
            self:showInstances(self._isRaid);
        elseif (self._Boss or self._all) then
            self:showItems(self._Instance, self._Boss);
        else
            self:showBosses(self._Instance);
        end
    elseif (Current) then
        self:showBosses(Current);
    else
        self:showInstances();
    end
    self._LastPicker = Picker;
end

--- Start loading the 3D models of an instance's bosses out of sight. The first time in a session the game asks
--- the server for each creature and reads its files, the rows would stay black for a moment
---
---@param Instance table
---@return nil
function LootBrowser:preload(Instance)
    local Frame = self._Frame;
    if (not Frame or self._Preloaded[Instance]) then
        return;
    end

    self._Preloaded[Instance] = true;
    Frame.Preload = Frame.Preload or {};

    local index = 0;
    for _, Boss in ipairs(Instance.Bosses or {}) do
        if (Boss.npc and not Boss.icon) then
            index = index + 1;

            local Model = Frame.Preload[index];
            if (not Model) then
                Model = CreateFrame("PlayerModel", nil, Frame);
                Model:SetSize(1, 1);
                Model:SetPoint("TOPLEFT", Frame, "TOPLEFT", 0, 0);
                Model:SetAlpha(0);
                Frame.Preload[index] = Model;
            end

            Model:SetCreature(Boss.npc);
        end
    end
end

--- Close, or only when it's open for this picker
---
---@param Picker? ItemPicker
---@return nil
function LootBrowser:close(Picker)
    local Frame = self._Frame;
    if (not Frame or (Picker and self._Picker ~= Picker)) then
        return;
    end

    Frame:Hide();
    UI:hideTooltip(Frame);
    self._Picker = nil;
end

--- Raids or dungeons, when there's loot for both
---
---@return nil
function LootBrowser:showKinds()
    local LootTables = GL.LootTables;
    self._isRaid, self._Instance, self._Boss, self._all = nil, nil, nil, false;

    self:show({
        { kind = "kind", label = L["Raids"], isRaid = true, icon = LootTables.RAID_ICON, },
        { kind = "kind", label = L["Dungeons"], isRaid = false, icon = LootTables.DUNGEON_ICON, },
    });
end

--- The raids or the dungeons. Without a choice it's every instance, or the choice when there are both
---
---@param isRaid? boolean
---@return nil
function LootBrowser:showInstances(isRaid)
    local LootTables = GL.LootTables;
    if (not LootTables:hasRaidsAndDungeons()) then
        isRaid = nil;
    elseif (isRaid == nil) then
        self:showKinds();
        return;
    end

    self._isRaid, self._Instance, self._Boss, self._all = isRaid, nil, nil, false;

    local Entries = {};
    if (isRaid ~= nil) then
        table.insert(Entries, { kind = "back", label = isRaid and L["Raids"] or L["Dungeons"], });
    end

    for _, Instance in ipairs(LootTables:instances()) do
        if (isRaid == nil or (Instance.isRaid == true) == isRaid) then
            table.insert(Entries, {
                kind = "instance",
                label = LootTables:instanceName(Instance),
                Instance = Instance,
                icon = Instance.icon,
            });
        end
    end

    self:show(Entries);
end

---@param Instance table
---@return nil
function LootBrowser:showBosses(Instance)
    self._Instance, self._Boss, self._all = Instance, nil, false;

    local LootTables = GL.LootTables;
    local Entries = {
        { kind = "back", label = LootTables:instanceName(Instance), },
        { kind = "all", label = L["All items"], Instance = Instance, icon = Instance.icon, },
    };

    -- Bosses without a portrait, trash and other loot show the instance's icon
    for _, Boss in ipairs(Instance.Bosses or {}) do
        table.insert(Entries, {
            kind = "boss",
            label = LootTables:bossName(Boss),
            Instance = Instance,
            Boss = Boss,
            icon = Boss.icon or Instance.icon,
            Coords = Boss.icon and PORTRAIT_COORDS or nil,
            npc = not Boss.icon and Boss.npc or nil,
        });
    end

    self:show(Entries);
end

--- The items of one boss, or of the whole instance without a boss. Names may still be loading
---
---@param Instance table
---@param Boss? table
---@return nil
function LootBrowser:showItems(Instance, Boss)
    self._Instance, self._Boss, self._all = Instance, Boss, Boss == nil;

    local LootTables = GL.LootTables;
    local location = LootTables:instanceName(Instance) .. " - " .. (Boss and LootTables:bossName(Boss) or L["All items"]);
    local Back = { kind = "back", label = location, };

    self:show({ Back, });

    LootTables:whenLoaded(function ()
        -- The player went somewhere else in the meantime
        if (self._Instance ~= Instance or self._Boss ~= Boss or not self._Frame:IsShown()) then
            return;
        end

        local Entries = { Back, };
        for _, Result in ipairs(self:itemsOf(Instance, Boss)) do
            Result.kind = "item";
            table.insert(Entries, Result);
        end

        self:show(Entries);
    end);
end

--- Items as search results, one per name and without placeholders. Items this client doesn't know are left out
---
---@param Instance table
---@param Boss? table Every boss when nil
---@return table
function LootBrowser:itemsOf(Instance, Boss)
    local Names, Results = GL.LootTables:names(), {};

    for _, Group in ipairs(Boss and { Boss, } or Instance.Bosses or {}) do
        for _, itemID in ipairs(Group.Items or {}) do
            local name, link = GL.GetItemInfo(itemID);
            name = Names[itemID] or name;

            if (name) then
                table.insert(Results, {
                    itemID = itemID,
                    itemName = name,
                    itemLink = link or GL.ItemDataManager.fallbackLink(itemID, name),
                });
            end
        end
    end

    return GL.Interface.ItemPicker.filterResults(Results, false);
end

--- One level up
---
---@return nil
function LootBrowser:back()
    if (self._Instance and (self._Boss or self._all)) then
        self:showBosses(self._Instance);
    elseif (self._Instance) then
        self:showInstances(self._Instance.isRaid == true);
    else
        self:showKinds();
    end
end

---@param Entry table
---@return nil
function LootBrowser:click(Entry)
    if (Entry.kind == "back") then
        self:back();
    elseif (Entry.kind == "kind") then
        self:showInstances(Entry.isRaid);
    elseif (Entry.kind == "instance") then
        self:showBosses(Entry.Instance);
    elseif (Entry.kind == "all") then
        self:showItems(Entry.Instance);
    elseif (Entry.kind == "boss") then
        self:showItems(Entry.Instance, Entry.Boss);
    elseif (Entry.kind == "item" and self._Picker) then
        local Picker = self._Picker;
        self:close();
        Picker:receive(Entry.itemLink);
    end
end

---@param Entries table
---@return nil
function LootBrowser:show(Entries)
    local Frame = self:frame();

    Frame.selectedIndex = 0;
    Frame.Entries = Entries;
    UI:hideTooltip(Frame);

    for _, Row in ipairs(Frame.List.Rows) do
        Row.isHovered = false;
    end

    Frame.List:items(Entries):reveal(1, true);
    Frame:SetHeight(Frame.List.contentHeight + UI:space(UI:theme().Menu.padding) * 2);
    self:place();

    -- The row under the mouse gets new content without the game firing OnEnter again
    for _, Row in ipairs(Frame.List.Rows) do
        if (Row:IsShown() and Row:IsMouseOver()) then
            Row:GetScript("OnEnter")(Row);
            break;
        end
    end
end

--- Below the input, or above it when the screen has no room below: clamped to the screen it would cover the input
---
---@return nil
function LootBrowser:place()
    local Frame, Picker = self._Frame, self._Picker;
    if (not Frame or not Picker) then
        return;
    end

    local Anchor, gap = Picker.Input, UI:space("xs");
    local bottom, top = Anchor:GetBottom(), Anchor:GetTop();
    local screenTop = UIParent:GetTop() * UIParent:GetEffectiveScale() / Anchor:GetEffectiveScale();
    local height = Frame:GetHeight();
    local above = bottom and top and bottom - gap < height and top + gap + height <= screenTop;

    Frame:ClearAllPoints();
    if (above) then
        Frame:SetPoint("BOTTOMLEFT", Anchor, "TOPLEFT", 0, gap);
    else
        Frame:SetPoint("TOPLEFT", Anchor, "BOTTOMLEFT", 0, -gap);
    end
end

--[[ ROWS ]]

local MODEL_TRIES = 5;

--- Head and shoulders, standing still. Loading a model resets its camera, so this runs again once it's loaded
---
---@param Model PlayerModel
---@return nil
local function framePortrait(Model)
    Model:SetPortraitZoom(1);
    if (Model.FreezeAnimation) then
        Model:FreezeAnimation(0, 0, 0);
    end
end

---@param Model PlayerModel
---@return boolean
local function modelLoaded(Model)
    if (Model.loaded) then
        return true;
    end

    if (Model.GetModelFileID) then
        return (Model:GetModelFileID() or 0) > 0;
    end

    -- No way to tell, trust it loaded
    return not Model.reportsLoading;
end

--- A still 3D portrait of a boss without a journal portrait, in the icon's place. The game asks the server for
--- creatures it hasn't seen yet, so it asks again for a few seconds and then shows the icon below it
---
---@param Row table
---@param npc number|nil
---@return nil
local function showModel(Row, npc)
    local Model = Row.Model;
    if (not npc) then
        if (Model) then
            Model.npc = nil;
            Model:Hide();
        end
        return;
    end

    if (not Model) then
        Model = CreateFrame("PlayerModel", nil, Row.InstanceIcon);
        Model:SetPoint("TOPLEFT", Row.InstanceIcon, "TOPLEFT", 1, -1);
        Model:SetPoint("BOTTOMRIGHT", Row.InstanceIcon, "BOTTOMRIGHT", -1, 1);
        if (Model.HasScript and Model:HasScript("OnModelLoaded")) then
            Model.reportsLoading = true;
            Model:SetScript("OnModelLoaded", function ()
                Model.loaded = true;
                framePortrait(Model);

                -- Late, after the icon took over
                if (Model.failed and Model.npc) then
                    Model.failed = false;
                    Model:Show();
                    Row.InstanceIcon.Icon:Hide();
                end
            end);
        end
        Row.Model = Model;
    end

    if (Model.npc == npc) then
        Model:SetShown(not Model.failed);
        Row.InstanceIcon.Icon:SetShown(Model.failed);
        return;
    end

    Model.npc, Model.failed = npc, false;
    Model:Show();
    Row.InstanceIcon.Icon:Hide();

    local tries = 0;
    local function load()
        tries = tries + 1;
        Model.loaded = false;

        -- Rows are reused, the previous boss shouldn't count as loaded
        Model:ClearModel();
        Model:SetCreature(npc);
        framePortrait(Model);

        GL:after(1, nil, function ()
            if (Model.npc ~= npc or modelLoaded(Model)) then
                return;
            end

            if (tries < MODEL_TRIES) then
                load();
                return;
            end

            Model.failed = true;
            Model:Hide();
            Row.InstanceIcon.Icon:Show();
        end);
    end

    load();
end

---@param Row table
---@param Frame table
---@return nil
local function buildRow(Row, Frame)
    GL.Interface.ItemPicker.buildItemRow(Row, Frame);

    local size = UI:theme().ItemSearch.iconSize;
    Row.InstanceIcon = UI.ItemIcon(Row):size(size, size):point("LEFT", Row, "LEFT", 10, 0);

    Row.Label = UI.Text(Row);
    Row.Hint = UI.Text(Row):size("sm"):color("muted"):point("RIGHT", Row, "RIGHT", -10, 0);
    Row.Label:SetWordWrap(false);

    -- Hovering an instance gives its bosses' models a head start
    Row:HookScript("OnEnter", function ()
        local Entry = Row.Item;
        if (Entry and Entry.kind == "instance") then
            LootBrowser:preload(Entry.Instance);
        end
    end);
end

---@param Row table
---@param Entry table
---@param index number
---@return nil
local function fillRow(Row, Entry, index)
    local isItem = Entry.kind == "item";
    local icon = not isItem and Entry.icon or nil;

    Row.Icon:SetShown(isItem);
    Row.Name:SetShown(isItem);
    Row.Summary:SetShown(isItem);
    Row.Label:SetShown(not isItem);
    Row.Hint:SetShown(not isItem);
    Row.InstanceIcon:SetShown(icon ~= nil);
    Row.InstanceIcon.Icon:Show();

    if (isItem) then
        showModel(Row, nil);
        GL.Interface.ItemPicker.fillItemRow(Row, Entry, index);
        return;
    end

    if (icon) then
        Row.InstanceIcon:texture(icon, Entry.Coords);
    end
    showModel(Row, icon and Entry.npc or nil);

    Row.Label:ClearAllPoints();
    if (icon) then
        Row.Label:SetPoint("LEFT", Row.InstanceIcon, "RIGHT", 8, 0);
    else
        Row.Label:SetPoint("LEFT", Row, "LEFT", 10, 0);
    end
    Row.Label:SetPoint("RIGHT", Row.Hint, "LEFT", -8, 0);

    Row.itemIndex = index;
    Row.selected = index == Row.Popup.selectedIndex;
    Row.Label:text(Entry.kind == "back" and "< " .. Entry.label or Entry.label):color(Entry.kind == "back" and "muted" or "text");
    Row.Hint:text(Entry.kind == "back" and L["Back"] or ">");
end

--[[ FRAME ]]

--- Close on a click anywhere but the panel and its input, like a menu
---
---@param Frame table
---@return nil
local function watchClicks(Frame)
    local wasDown, isAway;

    Frame:HookScript("OnShow", function ()
        wasDown, isAway = IsMouseButtonDown("LeftButton"), false;
    end);

    Frame:SetScript("OnUpdate", function ()
        local Picker = LootBrowser._Picker;
        if (not Picker or not Picker.Input:IsVisible()) then
            LootBrowser:close();
            return;
        end

        local isDown = IsMouseButtonDown("LeftButton");
        local isPressed, isReleased = isDown and not wasDown, wasDown and not isDown;
        wasDown = isDown;

        if (isPressed) then
            isAway = not Frame:IsMouseOver() and not Picker.Input:IsMouseOver();
        elseif (isReleased and isAway) then
            LootBrowser:close();
        end
    end);
end

---@return table
function LootBrowser:frame()
    if (self._Frame) then
        return self._Frame;
    end

    local Style = UI:theme().ItemSearch;
    local Frame = GL.Interface.ItemPicker.createPopup(GLOBAL_NAME, 100);
    local inset = UI:space(UI:theme().Menu.padding);

    Frame.Entries = {};
    Frame.selectedIndex = 0;
    Frame.List = UI.List(Frame)
        :rowHeight(Style.rowHeight)
        :maxRows(Style.browseRows)
        :rowBuilder(function (Row)
            buildRow(Row, Frame);
        end)
        :rowFiller(fillRow)
        :onRowClick(function (_, Entry)
            self:click(Entry);
        end);
    Frame.List:SetPoint("TOPLEFT", Frame, "TOPLEFT", inset, -inset);
    Frame.List:SetPoint("TOPRIGHT", Frame, "TOPRIGHT", -inset, -inset);

    -- Scrolling puts another entry under the mouse without the game firing OnEnter
    Frame.List:HookScript("OnMouseWheel", function (List)
        for _, Row in ipairs(List.Rows) do
            if (Row:IsShown() and Row.isHovered) then
                Row:GetScript("OnEnter")(Row);
                return;
            end
        end
    end);

    -- Escape closes it
    table.insert(UISpecialFrames, GLOBAL_NAME);
    Frame:HookScript("OnHide", function ()
        UI:hideTooltip(Frame);
        self._Picker = nil;
    end);
    watchClicks(Frame);

    self._Frame = Frame;

    return Frame;
end
