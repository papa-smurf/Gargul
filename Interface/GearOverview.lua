local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GearOverview_Window";

-- The old window's name, so players keep its position
local IDENTIFIER = "Gargul.Interface.GearOverview";
local MIN_ROWS = 3;
local ROW_EDGE = 10;
local COLUMN_GAP = 6;
local AGE_TIMER = "GearOverview.Ages";
local GEAR_LISTENER = "GearOverviewGearReceivedListener";
local ROSTER_LISTENER = "GearOverviewRosterUpdatedListener";

-- In the order of the character window
local SLOTS = {
    { id = 1, name = "HeadSlot", },
    { id = 2, name = "NeckSlot", },
    { id = 3, name = "ShoulderSlot", },
    { id = 15, name = "BackSlot", },
    { id = 5, name = "ChestSlot", },
    { id = 9, name = "WristSlot", },
    { id = 10, name = "HandsSlot", },
    { id = 6, name = "WaistSlot", },
    { id = 7, name = "LegsSlot", },
    { id = 8, name = "FeetSlot", },
    { id = 11, name = "Finger0Slot", number = 1, },
    { id = 12, name = "Finger1Slot", number = 2, },
    { id = 13, name = "Trinket0Slot", number = 1, },
    { id = 14, name = "Trinket1Slot", number = 2, },
    { id = 16, name = "MainHandSlot", },
    { id = 17, name = "SecondaryHandSlot", },
};

-- Mists removed the ranged slot
if (GL.tocVersion < 50000) then
    table.insert(SLOTS, { id = 18, name = "RangedSlot", });
end

--- What everyone in the group wears, a row per player and a column per slot
---
---@class GearOverviewInterface
---@field Window table|nil
---@field Players table[] { fqn, key, name, class, Gear, wasInspected, receivedAt }
---@field PickedSlots table[] The slots to show in the order they were clicked, empty shows all of them
---@field Labels table<table, Frame> The column header of each slot
local GearOverview = {
    Window = nil,
    Players = {},
    PickedSlots = {},
    Labels = {},
};

GL.Interface.GearOverview = GearOverview; ---@type GearOverviewInterface

--[[ PUBLIC ]]

--- Open the window, or close it when it's already open
---
---@return nil
function GearOverview:toggle()
    if (self:isVisible()) then
        self:close();
        return;
    end

    self:open();
end

---@return nil
function GearOverview:open()
    local Window = self:build();

    self:registerListeners();
    Window:Show();
    Window:Raise();
    self:refresh();
end

---@return nil
function GearOverview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return boolean
function GearOverview:isVisible()
    return self.Window ~= nil and self.Window:IsShown();
end

--- Redraw everything from the gear we currently know about
---
---@return nil
function GearOverview:refresh()
    if (not self:isVisible()) then
        return;
    end

    self:collectPlayers();

    local knownFor = 0;
    for _, Player in ipairs(self.Players) do
        if (Player.Gear) then
            knownFor = knownFor + 1;
        end
    end

    if (knownFor < 1) then
        self.Summary:text(L["Gear shows up here as soon as players roll on an item"]);
    else
        self.Summary:text((L["Gear known for %s of %s players"]):format(knownFor, #self.Players));
    end

    -- The player in the side panel may have swapped gear
    if (self.GearPanel:IsShown() and self.GearPanel.playerKey) then
        self.GearPanel:showPlayer(self.GearPanel.playerKey, self.Window);
    end

    self:layoutColumns();
    self.List:items(self.Players);
    UI:flush();
end

--[[ DATA ]]

---@return nil
function GearOverview:collectPlayers()
    local RollOff = GL.RollOff;
    self.Players = {};

    GL:forEachGroupMember(function (Member)
        local key = RollOff:gearPlayerKey(Member.fqn);
        local Gear = key and RollOff.EquippedGearByPlayer[key];

        -- A failed inspect leaves an empty table behind
        if (type(Gear) ~= "table" or not next(Gear)) then
            Gear = nil;
        end

        table.insert(self.Players, {
            fqn = Member.fqn,
            key = key,
            name = GL:formatPlayerName(Member.name),
            class = Member.class,
            Gear = Gear,
            wasInspected = Gear and RollOff.GearWasInspectedByPlayer[key] or false,
            receivedAt = Gear and RollOff.GearReceivedAt[key],
        });
    end);

    table.sort(self.Players, function (a, b)
        return strlower(a.name) < strlower(b.name);
    end);
end

--- How long ago we learned what someone wears, short enough for its column
---
---@param timestamp? number
---@return string
local function ageLabel(timestamp)
    if (not timestamp) then
        return "";
    end

    local seconds = math.max(GetServerTime() - timestamp, 0);

    if (seconds < 60) then
        return L["now"];
    end

    if (seconds < 3600) then
        return ("%dm"):format(math.floor(seconds / 60));
    end

    return ("%dh"):format(math.floor(seconds / 3600));
end

---@param Slot table
---@return string
local function slotLabel(Slot)
    local label = _G[strupper(Slot.name)] or "";

    return Slot.number and ("%s %d"):format(label, Slot.number) or label;
end

--[[ SLOT FILTER ]]

---@return table[]
function GearOverview:visibleSlots()
    return self.PickedSlots[1] and self.PickedSlots or SLOTS;
end

--- Add a slot to the filter, or take it out when it's already in there
---
---@param Slot table
---@return nil
function GearOverview:toggleSlot(Slot)
    local isPicked = false;

    for index, Picked in ipairs(self.PickedSlots) do
        if (Picked == Slot) then
            isPicked = true;
            table.remove(self.PickedSlots, index);
            break;
        end
    end

    if (not isPicked) then
        table.insert(self.PickedSlots, Slot);
    end

    self:refreshSlots();
end

---@return nil
function GearOverview:showAllSlots()
    self.PickedSlots = {};
    self:refreshSlots();
end

---@return nil
function GearOverview:refreshSlots()
    -- The header under the mouse can be another one now
    UI:hideTooltip();
    self:layoutColumns();
    self.List:refresh();
end

--[[ EXPORT ]]

---@param value string|number
---@return string
local function csvCell(value)
    value = tostring(value);

    if (strfind(value, "[\",\n]")) then
        return "\"" .. gsub(value, "\"", "\"\"") .. "\"";
    end

    return value;
end

--- A line per player with the name and ID of each item, only for the slots that are showing
---
---@return string
function GearOverview:csv()
    local Slots = self:visibleSlots();
    local Lines = {};

    local function addLine(Cells)
        for index, value in ipairs(Cells) do
            Cells[index] = csvCell(value);
        end

        table.insert(Lines, table.concat(Cells, ","));
    end

    local Header = { L["Player"], L["Seen"], L["Inspected"], };
    for _, Slot in ipairs(Slots) do
        table.insert(Header, slotLabel(Slot));
        table.insert(Header, ("%s ID"):format(slotLabel(Slot)));
    end
    addLine(Header);

    for _, Player in ipairs(self.Players) do
        local Gear = Player.Gear;
        local Cells = {
            Player.name,
            Player.receivedAt and date("%Y-%m-%d %H:%M", Player.receivedAt) or "",
            Gear and (Player.wasInspected and L["Yes"] or L["No"]) or "",
        };

        for _, Slot in ipairs(Slots) do
            local gearLink = Gear and Gear[Slot.id];

            table.insert(Cells, gearLink and GL.GetItemInfo(gearLink) or "");
            table.insert(Cells, gearLink and GL:itemIDFromDehydratedLink(gearLink) or "");
        end

        addLine(Cells);
    end

    return table.concat(Lines, "\n");
end

--- Show the gear as CSV, ready to copy
---
---@return nil
function GearOverview:export()
    local ItemIDs = {};

    for _, Player in ipairs(self.Players) do
        for _, Slot in ipairs(self:visibleSlots()) do
            local itemID = Player.Gear and GL:itemIDFromDehydratedLink(Player.Gear[Slot.id]);

            if (itemID) then
                ItemIDs[itemID] = itemID;
            end
        end
    end

    local function show()
        GL.Interface.TextExport:open(L["Gear"], self:csv());
    end

    -- GL:onItemLoadDo never calls back without items
    if (not next(ItemIDs)) then
        show();
        return;
    end

    -- Item names are only known once the items are loaded
    GL:onItemLoadDo(ItemIDs, show);
end

--[[ ROWS ]]

--- Show all items of a player next to the window, or hide them if they're already shown
---
---@param Player? table
---@return nil
function GearOverview:togglePanel(Player)
    if (not Player or not Player.Gear) then
        return;
    end

    self.GearPanel:toggle(Player.fqn, self.Window);
    self.List:refresh();
end

--- Where the first slot column starts
---
---@return number
local function slotsLeft()
    local Style = UI:theme().GearOverview;

    return ROW_EDGE + Style.nameWidth + COLUMN_GAP + Style.warningSize + COLUMN_GAP + Style.seenWidth;
end

--- Keep the row highlighted and clickable while the mouse is on something inside it
---
---@param Row table
---@param Widget table
---@return nil
function GearOverview:partOfRow(Row, Widget)
    Widget:EnableMouse(true);
    Widget:onEnter(function ()
        Row:GetScript("OnEnter")(Row);
    end);
    Widget:onLeave(function ()
        Row:GetScript("OnLeave")(Row);
    end);
    Widget:SetScript("OnMouseUp", function ()
        if (Widget.itemLink and HandleModifiedItemClick(Widget.itemLink)) then
            return;
        end

        self:togglePanel(Row.Item);
    end);
end

---@param Row table
---@return nil
function GearOverview:buildRow(Row)
    local Style = UI:theme().GearOverview;

    Row.Name = UI.Text(Row):width(Style.nameWidth);
    Row.Name:SetPoint("LEFT", Row, "LEFT", ROW_EDGE, 0);

    Row.Warning = CreateFrame("Frame", nil, Row);
    Row.Warning.Icon = Row.Warning:CreateTexture(nil, "ARTWORK");
    Row.Warning.Icon:SetAllPoints();
    Row.Warning.Icon:SetTexture("Interface/DialogFrame/UI-Dialog-Icon-AlertNew");
    Row.Warning.applyStyle = function (_, Theme)
        Row.Warning.Icon:SetVertexColor(unpack(Theme.GearOverview.warning));
    end;
    UI:adopt(Row.Warning, nil, {})
        :size(Style.warningSize, Style.warningSize)
        :tooltip(L["Inspected gear: less reliable because this player doesn't have Gargul"])
        :restyle();
    Row.Warning:SetPoint("LEFT", Row.Name, "RIGHT", COLUMN_GAP, 0);
    self:partOfRow(Row, Row.Warning);

    Row.Seen = UI.Text(Row):size("sm"):color("muted"):width(Style.seenWidth);
    Row.Seen:SetPoint("LEFT", Row.Warning, "RIGHT", COLUMN_GAP, 0);

    Row.Status = UI.Text(Row):size("sm"):color("dim"):text(L["No gear seen yet"]);
    Row.Status:SetPoint("LEFT", Row, "LEFT", slotsLeft(), 0);

    -- Holds the icons so they can fade together
    Row.Slots = CreateFrame("Frame", nil, Row);
    Row.Slots:SetPoint("LEFT", Row, "LEFT", slotsLeft(), 0);
    Row.Slots:SetSize(#SLOTS * (Style.iconSize + Style.iconGap), Style.iconSize);
    Row.Slots.Icons = {};

    -- fillRow decides which slot each icon shows
    for index = 1, #SLOTS do
        local Icon = UI.ItemIcon(Row.Slots):size(Style.iconSize, Style.iconSize):texture(nil);
        Icon:SetPoint("LEFT", Row.Slots, "LEFT", (index - 1) * (Style.iconSize + Style.iconGap), 0);
        Icon:tooltip(function (Owner)
            if (Owner.itemLink) then
                UI:wornItemTooltip(Owner, Owner.itemLink, Owner.Slot.id);
            else
                UI:showTooltip(Owner, slotLabel(Owner.Slot));
            end
        end);
        self:partOfRow(Row, Icon);
        Row.Slots.Icons[index] = Icon;
    end
end

--- Rows are reused while scrolling, so only touch icons that change
---
---@param Icon table
---@param gearLink? string
---@return nil
local function fillIcon(Icon, gearLink)
    if (Icon.gearLink == gearLink) then
        return;
    end

    Icon.gearLink = gearLink;

    if (not gearLink) then
        Icon:texture(nil);
        return;
    end

    Icon:item(nil);

    GL:hydrateItemLink(gearLink, function (itemLink)
        if (Icon.gearLink ~= gearLink) then
            return;
        end

        -- Couldn't load, false makes the next refresh try again
        if (not itemLink) then
            Icon.gearLink = false;
            return;
        end

        Icon:item(itemLink);
    end);
end

---@param Row table
---@param Player table
---@return nil
function GearOverview:fillRow(Row, Player)
    local Style = UI:theme().GearOverview;
    local isKnown = Player.Gear ~= nil;

    Row.selected = isKnown and self.GearPanel:IsShown() and self.GearPanel.playerKey == Player.key;
    Row.Name:text(Player.name):color(UI:classColor(Player.class));
    Row.Name:SetAlpha(isKnown and 1 or Style.emptyAlpha);
    Row.Warning:SetShown(Player.wasInspected and true or false);
    Row.Seen:text(ageLabel(Player.receivedAt));
    Row.Status:SetShown(not isKnown);
    Row.Slots:SetShown(isKnown);

    if (not isKnown) then
        return;
    end

    -- Inspected gear is a best guess rather than something the player told us
    Row.Slots:SetAlpha(Player.wasInspected and Style.inspectedAlpha or 1);

    local Slots = self:visibleSlots();

    for index, Icon in ipairs(Row.Slots.Icons) do
        local Slot = Slots[index];
        Icon.Slot = Slot;
        Icon:SetShown(Slot ~= nil);

        if (Slot) then
            fillIcon(Icon, Player.Gear[Slot.id]);
        end
    end
end

--[[ RESIZING ]]

--- The rows the player sized the window to, nil until they resize it
---
---@return number|nil
function GearOverview:rows()
    local rows = tonumber(Settings:get("GearOverview.rows"));

    return rows and math.max(MIN_ROWS, math.floor(rows)) or nil;
end

--- Dragging the bottom edge of the window shows more or fewer players, one row at a time
---
---@param delta number How far the cursor moved down since the drag started
---@param finished boolean
---@return nil
function GearOverview:resize(delta, finished)
    local List = self.List;
    local rowHeight = List:currentRowHeight();

    -- Grow until the window would leave the screen
    if (not self.ResizeStart) then
        local Window = self.Window;
        local rows = self:rows() or math.max(MIN_ROWS, math.min(#self.Players, List.maxRowsValue));
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / Window:GetEffectiveScale();

        self.ResizeStart = {
            rows = rows,
            max = math.max(MIN_ROWS, rows + math.floor((screenHeight - Window:GetHeight()) / rowHeight)),
        };
    end

    local Start = self.ResizeStart;
    local rows = math.max(MIN_ROWS, math.min(Start.max, Start.rows + math.floor(delta / rowHeight + .5)));

    List:maxRows(rows):minRows(rows);

    if (finished) then
        self.ResizeStart = nil;
        Settings:set("GearOverview.rows", rows);
    end
end

--[[ CONSTRUCTION ]]

--- Wide enough for every slot column plus the scrollbar
---
---@param Theme table
---@return number
local function windowWidth(Theme)
    local Style = Theme.GearOverview;
    local slots = #SLOTS * (Style.iconSize + Style.iconGap) - Style.iconGap;
    local frame = (UI:space(Theme.Window.padding) + Theme.Window.inset) * 2;

    return slotsLeft() + slots + ROW_EDGE + Theme.List.scrollWidth + 8 + frame;
end

--- Picked slots get a border, the space for it is always there so the icon keeps its size
---
---@param Label table
---@param Theme table
---@return nil
local function styleLabel(Label, Theme)
    local Style = Theme.GearOverview;
    local inset = Style.slotInset;

    Label.Surface:shape(Theme.ItemIcon.radius, Theme.ItemIcon.texture);
    Label.Surface:colors(Label.isPicked and Style.pickedSlot or Theme.color.clear);
    Label.Icon:ClearAllPoints();
    Label.Icon:SetPoint("TOPLEFT", Label, "TOPLEFT", inset, -inset);
    Label.Icon:SetPoint("BOTTOMRIGHT", Label, "BOTTOMRIGHT", -inset, inset);
    UI:maskIcon(Label, Label.Icon);
end

--- The column labels, slots are shown as the empty slot icons of the character window
---
---@param Parent table
---@return nil
function GearOverview:buildColumns(Parent)
    local Style = UI:theme().GearOverview;
    local Columns = CreateFrame("Frame", nil, Parent);
    UI:adopt(Columns, Parent):height(Style.iconSize);

    -- The list places its rows one pixel in
    local edge = ROW_EDGE + 1;
    local seenLeft = edge + Style.nameWidth + COLUMN_GAP + Style.warningSize + COLUMN_GAP;

    UI.Text(Columns):text(L["Player"]):size("sm"):color("muted"):width(Style.nameWidth):point("LEFT", Columns, "LEFT", edge, 0);
    UI.Text(Columns):text(L["Seen"]):size("sm"):color("muted"):width(Style.seenWidth):point("LEFT", Columns, "LEFT", seenLeft, 0);

    self.Columns = Columns;

    for _, Slot in ipairs(SLOTS) do
        local _, texture = GetInventorySlotInfo(Slot.name);
        local Label = CreateFrame("Frame", nil, Columns);

        Label.Surface = UI:surface(Label, "card");
        Label.Icon = Label:CreateTexture(nil, "ARTWORK");
        Label.Icon:SetTexture(texture);
        Label:EnableMouse(true);
        UI:adopt(Label, nil, {}):size(Style.iconSize, Style.iconSize):tooltip(function (Owner)
            UI:showTooltip(Owner, {
                slotLabel(Slot),
                L["Click to only show the slots you pick"],
                self.PickedSlots[1] and L["Right-click to show all slots"] or nil,
            });
        end);
        Label:SetScript("OnMouseUp", function (_, mouseButton)
            if (not Label:IsMouseOver()) then
                return;
            end

            if (mouseButton == "LeftButton") then
                self:toggleSlot(Slot);
            elseif (mouseButton == "RightButton") then
                self:showAllSlots();
            end
        end);
        Label.applyStyle = styleLabel;
        self.Labels[Slot] = Label;
    end

    self:layoutColumns();

    -- Borders and padding differ per theme
    Columns.applyStyle = function (_, Theme)
        self.Window:width(windowWidth(Theme));
    end;
    Columns:restyle();
end

--- Picked slots go first, the others stay behind them so they can still be picked
---
---@return nil
function GearOverview:layoutColumns()
    local Style = UI:theme().GearOverview;
    local IsPicked = {};
    local position = 0;

    local function place(Slot, alpha)
        local Label = self.Labels[Slot];
        local left = slotsLeft() + 1 + position * (Style.iconSize + Style.iconGap);

        Label:ClearAllPoints();
        Label:SetPoint("LEFT", self.Columns, "LEFT", left, 0);
        Label:SetAlpha(alpha);
        Label.isPicked = IsPicked[Slot] or false;
        Label:restyle();
        position = position + 1;
    end

    for _, Slot in ipairs(self.PickedSlots) do
        IsPicked[Slot] = true;
        place(Slot, 1);
    end

    for _, Slot in ipairs(SLOTS) do
        if (not IsPicked[Slot]) then
            place(Slot, self.PickedSlots[1] and Style.unpickedSlotAlpha or Style.slotAlpha);
        end
    end
end

---@param Window table
---@return nil
function GearOverview:buildMenu(Window)
    local Menu = UI.Menu();
    self.Menu = Menu;

    Menu:item(L["Export"], function ()
        self:export();
    end);
    Menu:divider();
    Menu:scale(L["Window Scale"], function ()
        return Settings:get("GearOverview.scale");
    end, function (scale)
        Settings:set("GearOverview.scale", scale);
        self.Window:rescale(scale);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function GearOverview:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().GearOverview;
    local rows = self:rows();

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Gear"])
        :onResize(function (_, delta, finished)
            self:resize(delta, finished);
        end)
        :resizable(true);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("GearOverview.scale")) or 1);
    self.Window = Window;

    table.insert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);

    self.GearPanel = UI.GearPanel();

    local Section = UI.Stack(Window.Body):gap("xs");
    self:buildColumns(Section);

    self.List = UI.List(Section)
        :rowHeight(Style.rowHeight)
        :maxRows(rows or Style.rows)
        :minRows(rows)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Player)
            self:fillRow(Row, Player);
        end)
        :onRowClick(function (_, Player)
            self:togglePanel(Player);
        end);

    self.Summary = UI.Text(Window.Body):size("sm"):color("muted"):fitHeight();

    -- The panel has its own close button, drop the row's selection with it
    self.GearPanel:HookScript("OnHide", function ()
        self.List:refresh();
    end);

    return Window;
end

--[[ EVENTS ]]

---@return nil
function GearOverview:registerListeners()
    -- Gear comes in bursts when a roll starts
    GL.Events:register(GEAR_LISTENER, "GL.ROLLOFF_GEAR_RECEIVED", function ()
        GL:after(.5, "GearOverview.refresh", function ()
            self:refresh();
        end);
    end);

    GL.Events:register(ROSTER_LISTENER, "GL.GROUP_ROSTER_UPDATE_THROTTLED", function ()
        self:refresh();
    end);

    GL:interval(30, AGE_TIMER, function ()
        self.List:refresh();
    end);
end

---@return nil
function GearOverview:handleHide()
    GL.Events:unregister(GEAR_LISTENER);
    GL.Events:unregister(ROSTER_LISTENER);
    GL:cancelTimer(AGE_TIMER);

    self.GearPanel:Hide();
    self.Menu:Hide();
    UI:hideTooltip();
end
