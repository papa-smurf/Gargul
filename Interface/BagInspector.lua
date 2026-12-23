local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local BagInspector = GL.BagInspector; ---@type BagInspector

---@type Settings
local Settings = GL.Settings;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_BagInspector_Window";
local IDENTIFIER = "BagInspector";
local ROSTER_LISTENER = "BagInspectorRosterUpdatedListener";
local FOCUS_TIMER = "BagInspector.focus";
local MIN_ROWS = 3;
local ROW_EDGE = 10;
local UNSAVED = 0;

--- Who brought what: a row per group member and a column per item, see Classes/BagInspector.lua for the data
---
---@class BagInspectorInterface
---@field Window table|nil
---@field Players table[] See BagInspector:players
---@field Headers table[] The item icons above the columns, reused for whatever item is in that column
---@field sortedBy number|nil Item ID, nil sorts by name
---@field sortDescending boolean
---@field menuItemID number|nil The item the right-click menu is about
local Overview = {
    Window = nil,
    Players = {},
    Headers = {},
    sortedBy = nil,
    sortDescending = false,
    menuItemID = nil,
};

GL.Interface.BagInspector = Overview; ---@type BagInspectorInterface

--[[ PUBLIC ]]

--- Open the window and ask the group about the items on the list
---
---@return nil
function Overview:open()
    local Window = self:build();

    self:registerListeners();
    Window:Show();
    Window:Raise();
    BagInspector:refresh();
    self:refresh();

    -- Nothing to look at yet, so typing an item name comes first. The chat box still has the focus right now
    if (not BagInspector:items()[1]) then
        GL:after(.1, FOCUS_TIMER, function ()
            if (self:isVisible()) then
                self.ItemInput:focus();
            end
        end);
    end
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return boolean
function Overview:isVisible()
    return self.Window ~= nil and self.Window:IsShown();
end

---@return nil
function Overview:refresh()
    if (not self:isVisible()) then
        return;
    end

    self.Players = BagInspector:players();
    self:sortPlayers();
    self:refreshLists();
    self:refreshHeaders();
    self:refreshSummary();
    self.List:items(self.Players);
    UI:flush();
end

--[[ SORTING ]]

--- The column of the item we sort by, nil when sorting by name
---
---@return number|nil
function Overview:sortedColumn()
    for index, Item in ipairs(BagInspector:items()) do
        if (Item.id == self.sortedBy) then
            return index;
        end
    end
end

--- Players come in sorted by name, that stays the order among equals. Whoever didn't answer goes last
---
---@return nil
function Overview:sortPlayers()
    local column = self:sortedColumn();
    local Position = {};

    for index, Player in ipairs(self.Players) do
        Position[Player] = index;
    end

    table.sort(self.Players, function (a, b)
        local left, right = column and a.Counts[column], column and b.Counts[column];

        if (left ~= right) then
            if (not left or not right) then
                return left ~= nil;
            end

            if (self.sortDescending) then
                return left > right;
            end

            return left < right;
        end

        -- The item we sorted by can be on another list, names go back to A-Z then
        if (not self.sortedBy and self.sortDescending) then
            return Position[a] > Position[b];
        end

        return Position[a] < Position[b];
    end);
end

--- Sort by an item (whoever has the fewest first) or by name, doing it again turns the order around
---
---@param itemID? number
---@return nil
function Overview:sortBy(itemID)
    self.sortDescending = self.sortedBy == itemID and not self.sortDescending;
    self.sortedBy = itemID;
    self:refresh();
end

--[[ LISTS AND SUMMARY ]]

---@return nil
function Overview:refreshLists()
    local Options = { { value = UNSAVED, text = L["Unsaved list"], }, };
    local Names = {};

    for index, List in ipairs(BagInspector:lists()) do
        table.insert(Options, { value = index, text = List.name, });
        table.insert(Names, List.name);
    end

    -- New options rebuild the dropdown, only do that when they changed
    local signature = table.concat(Names, "\n");
    if (signature ~= self.listSignature) then
        self.listSignature = signature;
        self.ListSelect:options(Options);
    end

    self.ListSelect:value(BagInspector:activeIndex()):shown(Names[1] ~= nil);
end

---@return nil
function Overview:refreshSummary()
    local hasItems = BagInspector:items()[1] ~= nil;
    local answered, short, noResponse, offline, waiting = 0, 0, 0, 0, 0;

    for _, Player in ipairs(self.Players) do
        answered = answered + (Player.status == "answered" and 1 or 0);
        noResponse = noResponse + (Player.status == "noResponse" and 1 or 0);
        offline = offline + (Player.isOffline and 1 or 0);
        waiting = waiting + (Player.status == "waiting" and 1 or 0);
        short = short + (Player.isShort and 1 or 0);
    end

    if (hasItems) then
        self.Summary:text(table.concat({
            (L["%d of %d answered"]):format(answered, #self.Players),
            (L["%d missing something"]):format(short),
            (L["%d without a response"]):format(noResponse),
            (L["%d offline"]):format(offline),
        }, "  ·  "));
    else
        self.Summary:text(L["Add the items you want to check, everyone with Gargul reports how many they have in their bags"]);
    end

    self.RefreshButton:enabled(hasItems);
    self.ReportButton:enabled(hasItems and waiting == 0);
    self.ClearButton:enabled(hasItems);
    self.SaveButton:shown(hasItems and BagInspector:activeIndex() == UNSAVED);
end

--[[ COLUMNS ]]

--- Where an item's column starts
---
---@param index number
---@return number
local function columnLeft(index)
    local Style = UI:theme().BagInspector;

    return ROW_EDGE + Style.nameWidth + (index - 1) * Style.columnWidth;
end

--- Wide enough for every item column plus the scrollbar
---
---@param Theme table
---@return number
local function windowWidth(Theme)
    local Style = Theme.BagInspector;
    local columns = math.max(Style.columns, #BagInspector:items());
    local frame = (UI:space(Theme.Window.padding) + Theme.Window.inset) * 2;

    return ROW_EDGE * 2 + Style.nameWidth + columns * Style.columnWidth + Theme.List.scrollWidth + 8 + frame;
end

---@param index number
---@return table
function Overview:header(index)
    if (self.Headers[index]) then
        return self.Headers[index];
    end

    local Style = UI:theme().BagInspector;
    local Header = CreateFrame("Frame", nil, self.Columns);

    Header:EnableMouse(true);
    UI:adopt(Header, nil, {}):size(Style.columnWidth, Style.headerHeight):tooltip(function (Owner)
        local _, itemLink = GL.GetItemInfo(Owner.itemID);

        UI:plainItemTooltip(Owner, itemLink or ("item:%d"):format(Owner.itemID), L["Click to sort, right-click for options"], "muted");
    end);

    -- The list places its rows one pixel in
    Header:SetPoint("LEFT", self.Columns, "LEFT", columnLeft(index) + 1, 0);
    Header.Icon = UI.ItemIcon(Header):size(Style.iconSize, Style.iconSize);
    Header.Icon:SetPoint("TOP", Header, "TOP", 0, 0);
    Header.Amount = UI.Text(Header):size("sm"):justify("CENTER"):width(Style.columnWidth);
    Header.Amount:SetPoint("BOTTOM", Header, "BOTTOM", 0, 0);

    Header:SetScript("OnMouseUp", function (_, mouseButton)
        if (not Header:IsMouseOver()) then
            return;
        end

        if (mouseButton == "LeftButton") then
            self:sortBy(Header.itemID);
        elseif (mouseButton == "RightButton") then
            UI:hideTooltip(Header);
            self.menuItemID = Header.itemID;
            self:itemMenu():open(Header);
        end
    end);
    self.Headers[index] = Header;

    return Header;
end

---@return nil
function Overview:refreshHeaders()
    local Style = UI:theme().BagInspector;
    local Items = BagInspector:items();
    local sortedColumn = self:sortedColumn();

    for index, Item in ipairs(Items) do
        local Header = self:header(index);

        -- Setting the same item again would make its quality border flicker
        if (Header.itemID ~= Item.id) then
            Header.itemID = Item.id;
            Header.Icon:item(Item.id);
        end

        Header.Amount:text(("x%d"):format(Item.required or 1)):color(sortedColumn == index and Style.sorted or "muted");
        Header:Show();
    end

    for index = #Items + 1, #self.Headers do
        self.Headers[index]:Hide();
    end

    self.NameHeader.Label:color(sortedColumn and "muted" or Style.sorted);
    self.Window:width(windowWidth(UI:theme()));
end

--- Right-click options of the item in self.menuItemID
---
---@return table
function Overview:itemMenu()
    if (self.ItemMenu) then
        return self.ItemMenu;
    end

    local Style = UI:theme().BagInspector;
    local Menu = UI.Menu();
    self.ItemMenu = Menu;

    local Row = Menu:row();
    local Amount;

    local function step(change)
        BagInspector:setRequired(self.menuItemID, BagInspector:required(self.menuItemID) + change);
        Amount:text(BagInspector:required(self.menuItemID));
    end

    UI.Text(Row):text(L["Needed per player"]):grow();
    UI.Button(Row):variant("ghost"):glyph("minus"):size(20, 20):onClick(function () step(-1); end);
    Amount = UI.Input(Row):size(Style.amountWidth, UI:theme().Menu.itemHeight):onSubmit(function ()
        Menu:Hide();
    end);
    UI.Button(Row):variant("ghost"):glyph("plus"):size(20, 20):onClick(function () step(1); end);

    Amount.EditBox:SetNumeric(true);
    Amount.EditBox:SetMaxLetters(3);
    Amount.EditBox:SetJustifyH("CENTER");
    Amount.EditBox:HookScript("OnTextChanged", function (EditBox, isUserInput)
        local required = tonumber(EditBox:GetText());

        if (isUserInput and required) then
            BagInspector:setRequired(self.menuItemID, required);
        end
    end);

    Menu:divider();
    Menu:item(L["Remove"], function ()
        BagInspector:remove(self.menuItemID);
    end);
    Menu:onOpen(function ()
        Amount:text(BagInspector:required(self.menuItemID));
    end);
    Menu:HookScript("OnHide", function ()
        Amount:clearFocus();
    end);

    return Menu;
end

--[[ ROWS ]]

---@param Row table
---@return nil
local function buildRow(Row)
    Row.Cells = {};
    Row.Name = UI.Text(Row):width(UI:theme().BagInspector.nameWidth - ROW_EDGE);
    Row.Name:SetPoint("LEFT", Row, "LEFT", ROW_EDGE, 0);
    Row.Status = UI.Text(Row):size("sm");
    Row.Status:SetPoint("LEFT", Row, "LEFT", columnLeft(1) + ROW_EDGE, 0);
end

---@param Row table
---@param index number
---@return table
local function rowCell(Row, index)
    if (not Row.Cells[index]) then
        Row.Cells[index] = UI.Text(Row):justify("CENTER"):width(UI:theme().BagInspector.columnWidth);
        Row.Cells[index]:SetPoint("LEFT", Row, "LEFT", columnLeft(index), 0);
    end

    return Row.Cells[index];
end

---@param Row table
---@param Player table See BagInspector:players
---@return nil
local function fillRow(Row, Player)
    local Style = UI:theme().BagInspector;
    local items = #BagInspector:items();
    local hasAnswered = Player.status == "answered";
    local alpha = Player.isOffline and Style.staleAlpha or 1;
    local Statuses = {
        waiting = { "...", Style.waiting, },
        noResponse = { L["No response"], Style.noResponse, },
        offline = { L["Offline"], Style.offline, },
    };
    local Status = Statuses[Player.status];

    Row.Name:text(Player.name):color(UI:classColor(Player.class));
    Row.Name:SetAlpha(alpha);
    Row.Status:SetShown(items > 0 and not hasAnswered);

    if (Status) then
        Row.Status:text(Status[1]):color(Status[2]);
    end

    for index = 1, items do
        local Cell = rowCell(Row, index);
        local count = Player.Counts[index];

        Cell:SetShown(hasAnswered);
        Cell:SetAlpha(alpha);

        if (count) then
            Cell:text(count):color(Player.Short[index] and Style.short or Style.enough);
        else
            Cell:text(Player.isWaiting and "..." or "?"):color(Style.waiting);
        end
    end

    for index = items + 1, #Row.Cells do
        Row.Cells[index]:Hide();
    end
end

--[[ RESIZING ]]

--- The rows the player sized the window to, nil until they resize it
---
---@return number|nil
function Overview:rows()
    local rows = tonumber(Settings:get("BagInspector.rows"));

    return rows and math.max(MIN_ROWS, math.floor(rows)) or nil;
end

--- Dragging the bottom edge of the window shows more or fewer players, one row at a time
---
---@param delta number How far the cursor moved down since the drag started
---@param finished boolean
---@return nil
function Overview:resize(delta, finished)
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
        Settings:set("BagInspector.rows", rows);
    end
end

--[[ CONSTRUCTION ]]

---@param Window table
---@return nil
function Overview:buildMenu(Window)
    local Dialogs = GL.Interface.Dialogs;
    local Menu = UI.Menu();
    self.Menu = Menu;

    local function listName()
        local List = BagInspector:lists()[BagInspector:activeIndex()];

        return List and List.name or "";
    end

    local Rename = Menu:item(L["Rename list"], function ()
        Dialogs.ConfirmWithSingleInputDialog:open({
            question = L["Rename list"],
            inputValue = listName(),
            focus = true,
            OnYes = function (name)
                BagInspector:renameList(name);
            end,
        });
    end);
    local Delete = Menu:item(L["Delete list"], function ()
        Dialogs.PopupDialog:open({
            question = (L["Delete the list \"%s\"?"]):format(listName()),
            OnYes = function ()
                BagInspector:deleteList();
            end,
        });
    end);
    local Divider = Menu:divider();
    Menu:scale(L["Window Scale"], function ()
        return Settings:get("BagInspector.scale");
    end, function (scale)
        Settings:set("BagInspector.scale", scale);
        self.Window:rescale(scale);
    end);
    Menu:onOpen(function ()
        local isNamed = BagInspector:activeIndex() ~= UNSAVED;

        Rename:shown(isNamed);
        Delete:shown(isNamed);
        Divider:shown(isNamed);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);
end

--- The item input and the saved lists
---
---@param Parent table
---@return nil
function Overview:buildToolbar(Parent)
    local Toolbar = UI.Row(Parent):gap("sm");

    self.ItemInput = UI.Input(Toolbar):placeholder(L["Add an item: name, ID or shift-click"]):grow();
    self.ItemPicker = GL.Interface.ItemPicker:attach(self.ItemInput, {
        autoSelect = true,
        requireFocus = true,
        includeConsumables = true,
        onSelect = function (itemID)
            BagInspector:add(itemID);
        end,
    });

    self.ListSelect = UI.Select(Toolbar):width(UI:theme().BagInspector.listWidth):onChange(function (_, index)
        BagInspector:activate(index);
    end);
end

---@param Parent table
---@return nil
function Overview:buildColumns(Parent)
    local Style = UI:theme().BagInspector;
    local Columns = CreateFrame("Frame", nil, Parent);
    UI:adopt(Columns, Parent):height(Style.headerHeight);
    self.Columns = Columns;

    local NameHeader = CreateFrame("Frame", nil, Columns);
    NameHeader:EnableMouse(true);
    UI:adopt(NameHeader, nil, {}):size(Style.nameWidth - ROW_EDGE, Style.headerHeight);
    NameHeader:SetPoint("LEFT", Columns, "LEFT", ROW_EDGE + 1, 0);
    NameHeader.Label = UI.Text(NameHeader):text(L["Player"]):size("sm"):color("muted");
    NameHeader.Label:SetPoint("BOTTOMLEFT", NameHeader, "BOTTOMLEFT", 0, 0);
    NameHeader:SetScript("OnMouseUp", function ()
        if (NameHeader:IsMouseOver()) then
            self:sortBy(nil);
        end
    end);
    self.NameHeader = NameHeader;

    -- Borders and padding differ per theme
    Columns.applyStyle = function (_, Theme)
        self.Window:width(windowWidth(Theme));
    end;
    Columns:restyle();
end

---@param Parent table
---@return nil
function Overview:buildFooter(Parent)
    local Footer = UI.Row(Parent):gap("sm");

    self.RefreshButton = UI.Button(Footer):text(L["Check again"]):onClick(function ()
        BagInspector:refresh();
    end);
    self.ReportButton = UI.Button(Footer):text(L["Report"]):tooltip(L["Post who is missing what in group chat"]):onClick(function ()
        BagInspector:postReport();
    end);
    self.SaveButton = UI.Button(Footer):text(L["Save as list"]):onClick(function ()
        GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
            question = L["Name this list, for example: Raid consumables"],
            focus = true,
            OnYes = function (name)
                BagInspector:saveList(name);
            end,
        });
    end);
    UI.Spacer(Footer);
    self.ClearButton = UI.Button(Footer):text(L["Clear"]):tooltip(L["Start with an empty list, your saved lists stay as they are"]):onClick(function ()
        BagInspector:clear();
    end);
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Overview:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().BagInspector;
    local rows = self:rows();

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Bag check"])
        :onResize(function (_, delta, finished)
            self:resize(delta, finished);
        end)
        :resizable(true);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("BagInspector.scale")) or 1);
    self.Window = Window;

    table.insert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);
    self:buildToolbar(Window.Body);

    local Section = UI.Stack(Window.Body):gap("xs");
    self:buildColumns(Section);
    self.List = UI.List(Section)
        :rowHeight(Style.rowHeight)
        :maxRows(rows or Style.rows)
        :minRows(rows)
        :rowBuilder(buildRow)
        :rowFiller(fillRow);

    self.Summary = UI.Text(Window.Body):size("sm"):color("muted"):fitHeight();
    self:buildFooter(Window.Body);

    return Window;
end

--[[ EVENTS ]]

---@return nil
function Overview:registerListeners()
    GL.Events:register(ROSTER_LISTENER, "GL.GROUP_ROSTER_UPDATE_THROTTLED", function ()
        BagInspector:rosterChanged();
    end);
end

---@return nil
function Overview:handleHide()
    GL.Events:unregister(ROSTER_LISTENER);
    self.ItemPicker:release();
    self.Menu:Hide();

    if (self.ItemMenu) then
        self.ItemMenu:Hide();
    end

    UI:hideTooltip();
end
