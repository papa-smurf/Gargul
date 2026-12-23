local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.Award = GL.Interface.Award or {};

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local Settings = GL.Settings; ---@type Settings
local Constants = GL.Data.Constants; ---@type Data

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_AwardHistory_Window";
local POSITION_IDENTIFIER = "Gargul.Interface.Award.Overview.Window";
local REFRESH_TIMER = "AwardHistoryRefresh";
local WEEKDAYS = { "SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY", };
local REFRESH_EVENTS = {
    { "AwardHistoryAwardedListener", "GL.ITEM_AWARDED", },
    { "AwardHistoryUnawardedListener", "GL.ITEM_UNAWARDED", },
    { "AwardHistoryEditedListener", "GL.ITEM_AWARD_EDITED", },
};

---@class AwardHistoryOverview
---@field Window table|nil
---@field Entries table[] Every award, newest first
---@field Dates table[] Every date something was awarded on, newest first
---@field DateByKey table<string, table>
---@field Selected table<string, boolean> The ticked dates, keyed like the date list ("%Y-%m-%d" in the player's locale)
---@field anchorDate string|nil Where a shift-click range starts
---@field OtherDates table<string, number> Search matches on dates that aren't ticked
local Overview = {
    isVisible = false,
    Window = nil,
    Entries = {},
    Dates = {},
    DateByKey = {},
    Selected = {},
    anchorDate = nil,
    OtherDates = {},
    phrase = "",
    rows = nil,
};

GL.Interface.Award.Overview = Overview; ---@type AwardHistoryOverview

--[[ HELPERS ]]

---@param timestamp number
---@return string
local function dateKey(timestamp)
    return date(L["%Y-%m-%d"], timestamp);
end

---@param timestamp number
---@return string
local function weekday(timestamp)
    return _G["WEEKDAY_" .. WEEKDAYS[tonumber(date("%w", timestamp)) + 1]] or date("%A", timestamp);
end

local ClassFileByID;

---@param classID number|nil
---@return string|nil
local function classFile(classID)
    ClassFileByID = ClassFileByID or GL:tableFlip(Constants.UnitClasses);

    return classID and ClassFileByID[classID];
end

---@param name string|nil
---@param class string|nil
---@return string
local function playerName(name, class)
    return ("|c%s%s|r"):format(UI:hex(UI:classColor(class)), GL:disambiguateName(name or ""));
end

--- Place a row's name and sub line between two regions, centered on the row
---
---@param Row table
---@param After Region|nil
---@param Before Region
---@param hasSub boolean
---@return nil
local function placeLines(Row, After, Before, hasSub)
    local shift = hasSub and 7 or 0;

    for _, Line in ipairs({ { Row.Name, shift, }, { Row.Sub, -shift, }, }) do
        local Text, y = Line[1], Line[2];

        Text:ClearAllPoints();

        if (After) then
            Text:SetPoint("LEFT", After, "RIGHT", 8, y);
        else
            Text:SetPoint("LEFT", Row, "LEFT", 12, y);
        end

        Text:SetPoint("RIGHT", Before, "LEFT", -6, y);
    end

    Row.Sub:SetShown(hasSub);
end

--- In a group only the master looter, lead or assist may change awards
---
---@return boolean
local function mayChangeAwards()
    if (GL.User.isInGroup
        and not GL.User.isMasterLooter
        and not GL.User.hasAssist
        and not GL.User.isLead
    ) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);

        return false;
    end

    return true;
end

--[[ DATA ]]

--- Read every award and group them by date
---
---@return nil
function Overview:buildData()
    local Entries, ByDate = {}, {};

    for key, Award in pairs(DB:get("AwardHistory") or {}) do
        local timestamp = type(Award) == "table" and tonumber(Award.timestamp);

        if (timestamp and not GL:empty(Award.itemLink)) then
            local day = dateKey(timestamp);
            local itemName = strmatch(Award.itemLink, "%[(.-)%]") or Award.itemLink;

            table.insert(Entries, {
                key = key,
                day = day,
                Award = Award,
                isDisenchanted = Award.awardedTo == GL.Exporter.disenchantedItemIdentifier,
                searchText = strlower(("%s %s"):format(itemName, tostring(Award.awardedTo or ""))),
            });

            local Date = ByDate[day];
            if (not Date) then
                Date = { key = day, first = timestamp, last = timestamp, count = 0, };
                ByDate[day] = Date;
            end

            Date.count = Date.count + 1;
            Date.first = math.min(Date.first, timestamp);
            Date.last = math.max(Date.last, timestamp);
        end
    end

    table.sort(Entries, function (a, b)
        return a.Award.timestamp > b.Award.timestamp;
    end);

    local Dates = {};
    for _, Date in pairs(ByDate) do
        table.insert(Dates, Date);
    end

    table.sort(Dates, function (a, b)
        return a.last > b.last;
    end);

    self.Entries, self.Dates, self.DateByKey = Entries, Dates, ByDate;

    for day in pairs(self.Selected) do
        if (not ByDate[day]) then
            self.Selected[day] = nil;
        end
    end
end

---@return number
function Overview:selectedCount()
    local count = 0;

    for _ in pairs(self.Selected) do
        count = count + 1;
    end

    return count;
end

--- The rows of the item list: the awards on the ticked dates that match the search, under a header per date when
--- more than one date is ticked. Also counts the matches on other dates
---
---@return table[], number Rows, itemCount
function Overview:itemRows()
    local Rows, OtherDates = {}, {};
    local grouped = self:selectedCount() > 1;
    local Header, itemCount = nil, 0;

    for _, Entry in ipairs(self.Entries) do
        local matches = self.phrase == "" or strfind(Entry.searchText, self.phrase, 1, true) ~= nil;

        if (matches and self.Selected[Entry.day]) then
            if (grouped and (not Header or Header.Date.key ~= Entry.day)) then
                Header = { isHeader = true, Date = self.DateByKey[Entry.day], count = 0, };
                table.insert(Rows, Header);
            end

            if (Header) then
                Header.count = Header.count + 1;
            end

            table.insert(Rows, Entry);
            itemCount = itemCount + 1;
        elseif (matches and self.phrase ~= "") then
            OtherDates[Entry.day] = (OtherDates[Entry.day] or 0) + 1;
        end
    end

    self.OtherDates = OtherDates;

    return Rows, itemCount;
end

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Overview:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().AwardHistory;
    local Window = UI.Window(POSITION_IDENTIFIER, GLOBAL_NAME):title(L["Award history"]):width(Style.width);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("AwardHistory.scale")) or 1);
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);
    self:buildActionsMenu();

    local Body = Window.Body;

    --[[
        TOOLBAR: ALL DATES, SEARCH AND WHAT'S SHOWN
    ]]
    local Toolbar = UI.Row(Body):gap("md");

    -- Lined up with the checkboxes in the date rows
    local AllHolder = UI.Row(Toolbar):width(Style.dateWidth):padding(0, 0, 0, Style.checkInset + 1);
    self.AllDates = UI.Checkbox(AllHolder):text(L["All dates"]):onChange(function (_, checked)
        self:selectAll(checked);
    end);

    self.Search = UI.Input(Toolbar, "GargulUI_AwardHistory_Search"):placeholder(L["Search by item name or player name"]):grow();
    self.Search.EditBox:HookScript("OnTextChanged", function ()
        local phrase = strlower(strtrim(self.Search:getText()));

        if (phrase ~= self.phrase) then
            self.phrase = phrase;
            self:refreshItems();
        end
    end);
    self.Search:onSubmit(function ()
        self.Search:clearFocus();
    end);

    local Chips = UI.Row(Toolbar):gap("xs");
    self.DatesChip = UI.Chip(Chips);
    self.ItemsChip = UI.Chip(Chips):variant("sr");

    --[[
        MAIN: DATES LEFT, AWARDS RIGHT
    ]]
    local Main = UI.Row(Body):gap("md"):align("start");

    local DateHolder = CreateFrame("Frame", nil, Main);
    UI:adopt(DateHolder, Main):width(Style.dateWidth);
    self.DateHolder = DateHolder;
    self.DateList = UI.List(DateHolder)
        :rowHeight(Style.dateRowHeight)
        :rowBuilder(function (Row)
            self:buildDateRow(Row);
        end)
        :rowFiller(function (Row, Date)
            self:fillDateRow(Row, Date);
        end)
        :onRowClick(function (_, Date)
            self:clickDate(Date);
        end);
    self.DateList:SetPoint("TOPLEFT", DateHolder, "TOPLEFT");
    self.DateList:SetPoint("TOPRIGHT", DateHolder, "TOPRIGHT");

    self.DatesEmpty = UI.Text(self.DateList):color("muted"):justify("CENTER"):wrap(true);
    self.DatesEmpty:SetPoint("TOPLEFT", self.DateList, "TOPLEFT", 12, -24);
    self.DatesEmpty:SetPoint("TOPRIGHT", self.DateList, "TOPRIGHT", -12, -24);

    local ItemHolder = CreateFrame("Frame", nil, Main);
    UI:adopt(ItemHolder, Main):grow(true, 0);
    self.ItemHolder = ItemHolder;
    self.ItemList = UI.List(ItemHolder)
        :rowHeight(Style.itemRowHeight)
        :rowBuilder(function (Row)
            self:buildItemRow(Row);
        end)
        :rowFiller(function (Row, Item)
            self:fillItemRow(Row, Item);
        end)
        :onRowClick(function (Row, Item, mouseButton)
            self:clickItem(Row, Item, mouseButton);
        end);
    self.ItemList:SetPoint("TOPLEFT", ItemHolder, "TOPLEFT");
    self.ItemList:SetPoint("TOPRIGHT", ItemHolder, "TOPRIGHT");

    self.ItemsEmpty = UI.Text(self.ItemList):color("muted"):justify("CENTER"):wrap(true);
    self.ItemsEmpty:SetPoint("TOPLEFT", self.ItemList, "TOPLEFT", 12, -24);
    self.ItemsEmpty:SetPoint("TOPRIGHT", self.ItemList, "TOPRIGHT", -12, -24);

    --[[
        FOOTER
    ]]
    local Footer = UI.Row(Body):gap("sm");
    local FooterLeft = UI.Row(Footer):gap("xs"):grow();

    self.Hint = UI.Row(FooterLeft):gap("xs"):grow();
    UI.Text(self.Hint):size("sm"):color("muted"):text(L["Click a date to show it, tick more dates to combine them"]):grow();
    UI.Help(self.Hint):tooltip(L["Shift-click a date to select a range, Ctrl-click to add or remove one"]);

    -- Takes the hint's place while a search has matches on dates that aren't ticked
    self.OtherDatesButton = UI.Button(FooterLeft):variant("link"):shown(false):onClick(function ()
        for day in pairs(self.OtherDates) do
            self.Selected[day] = true;
        end

        self:selectionChanged();
    end);

    self.DeleteButton = UI.Button(Footer):onClick(function ()
        self:deleteSelectedDates();
    end);
    self.ExportButton = UI.Button(Footer):variant("primary"):onClick(function ()
        GL.Interface.Award.Export:toggle();
    end);

    Window:onResize(function (_, delta, finished)
        self:resizeRows(delta, finished);
    end):resizable(true);

    self:applyRows(tonumber(Settings:get("AwardHistory.rows")) or Style.rows);

    return Window;
end

--- The "..." menu in the title bar, and a "?" that explains the tags
---
---@param Window table
---@return nil
function Overview:buildMenu(Window)
    local Menu = UI.Menu();
    self.Menu = Menu;

    Menu:item(L["Delete all history"], function ()
        self:deleteAll();
    end);

    Menu:divider();

    Menu:scale(L["Window Scale"], function ()
        return Settings:get("AwardHistory.scale");
    end, function (scale)
        Settings:set("AwardHistory.scale", scale);
        self.Window:rescale(scale);

        local Export = GL.Interface.Award.Export;
        if (Export.Window) then
            Export.Window:SetScale(scale);
        end
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);

    local Help = UI.Help(Window.Actions):tooltip(strtrim(L["\nThis window shows all the items that have been awarded on any given date (select one or more dates on the left).\n\nItems can contain the following tags:\n\n|c00A79EFFOS: Awarded for offspec\n|c00A79EFFSR: This item was soft-reserved\n|c00A79EFFWL: This item was wishlisted (Thatsmybis)\n|c00A79EFFPL: This item was priolisted (Thatsmybis, DFT, prio3)\n"]));
    Window.Actions:add(Help, 1);
end

--- The menu behind every award's "..." button (or a right click on the row)
---
---@return nil
function Overview:buildActionsMenu()
    local Menu = UI.Menu();
    self.ActionsMenu = Menu;

    Menu:item(L["Edit"], function ()
        self:reassign(self.ActionsEntry);
    end);

    local Disenchant = Menu:item(L["Disenchant"], function ()
        self:disenchant(self.ActionsEntry);
    end);

    local SoftRes = Menu:item(L["Softres raid"], function ()
        local Entry = self.ActionsEntry;

        if (Entry) then
            GL.Interface.Dialogs.HyperlinkDialog:open({
                description = L["This item was awarded during the following Softres raid"],
                hyperlink = ("https://softres.it/raid/%s"):format(Entry.Award.softresID),
            });
        end
    end);

    Menu:divider();

    Menu:item(L["Delete"], function ()
        self:delete(self.ActionsEntry);
    end);

    Menu:onOpen(function ()
        local Entry = self.ActionsEntry;

        Disenchant:shown(Entry ~= nil and not Entry.isDisenchanted);
        SoftRes:shown(Entry ~= nil and not GL:empty(Entry.Award.softresID));
    end);
end

--- Size both lists to this many award rows
---
---@param rows number
---@return nil
function Overview:applyRows(rows)
    local Style = UI:theme().AwardHistory;
    local padding = UI:theme().List.padding;

    rows = math.max(Style.minRows, math.min(Style.maxRows, math.floor(rows)));

    local height = rows * Style.itemRowHeight + padding * 2;

    self.rows = rows;
    self.DateHolder:height(height);
    self.ItemHolder:height(height);
    self.DateList:maxRows(math.floor((height - padding * 2) / Style.dateRowHeight)):minHeight(height);
    self.ItemList:maxRows(rows):minHeight(height);
end

--- The bottom grip shows more or fewer awards
---
---@param delta number
---@param finished boolean
---@return nil
function Overview:resizeRows(delta, finished)
    self.resizeStartRows = self.resizeStartRows or self.rows;

    local rows = self.resizeStartRows + math.floor(delta / UI:theme().AwardHistory.itemRowHeight + .5);
    self:applyRows(rows);

    if (finished) then
        Settings:set("AwardHistory.rows", self.rows);
        self.resizeStartRows = nil;
    end
end

--[[ DATES ]]

---@param Row table
---@return nil
function Overview:buildDateRow(Row)
    local Style = UI:theme().AwardHistory;

    Row.Check = UI.Checkbox(Row);
    Row.Check:SetPoint("LEFT", Row, "LEFT", Style.checkInset, 0);
    Row.Check:onChange(function (_, checked)
        if (Row.Item) then
            self:toggleDate(Row.Item.key, checked);
        end
    end);

    Row.Count = UI.Text(Row):size(Style.countSize):color("muted"):justify("RIGHT");
    Row.Count:SetPoint("RIGHT", Row, "RIGHT", -10, 0);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.subSize):color("muted");
    placeLines(Row, Row.Check, Row.Count, true);
end

---@param Row table
---@param Date table
---@return nil
function Overview:fillDateRow(Row, Date)
    local selected = self.Selected[Date.key] == true;

    Row.Check:checked(selected);
    Row.Name:text(Date.key);
    Row.Sub:text(("%s  ·  %s - %s"):format(weekday(Date.last), date(L["%H:%M"], Date.first), date(L["%H:%M"], Date.last)));
    Row.Count:text(Date.count);
    Row.selected = selected;
end

--- A click shows only that date, ctrl adds or removes it, shift adds everything since the last date clicked
---
---@param Date table
---@return nil
function Overview:clickDate(Date)
    if (IsShiftKeyDown() and self.anchorDate and self.DateByKey[self.anchorDate]) then
        self:selectRange(self.anchorDate, Date.key);
    elseif (IsControlKeyDown()) then
        self.Selected[Date.key] = not self.Selected[Date.key] or nil;
    else
        self.Selected = { [Date.key] = true, };
    end

    self.anchorDate = Date.key;
    self:selectionChanged();
end

---@param day string
---@param checked boolean
---@return nil
function Overview:toggleDate(day, checked)
    self.Selected[day] = checked or nil;
    self.anchorDate = day;
    self:selectionChanged();
end

---@param from string
---@param to string
---@return nil
function Overview:selectRange(from, to)
    local inRange = false;

    for _, Date in ipairs(self.Dates) do
        local isEdge = Date.key == from or Date.key == to;

        if (isEdge or inRange) then
            self.Selected[Date.key] = true;
        end

        if (isEdge and from ~= to) then
            inRange = not inRange;
        end
    end
end

---@param checked boolean
---@return nil
function Overview:selectAll(checked)
    self.Selected = {};

    if (checked) then
        for _, Date in ipairs(self.Dates) do
            self.Selected[Date.key] = true;
        end
    end

    self:selectionChanged();
end

---@return nil
function Overview:selectionChanged()
    self:refreshDates();
    self:refreshItems();
    GL.Interface.Award.Export:refresh();
end

---@return nil
function Overview:refreshDates()
    local count = #self.Dates;

    self.DateList:items(self.Dates);
    self.DatesEmpty:text(count == 0 and L["Nothing has been awarded yet"] or "");
    self.AllDates:enabled(count > 0);
    self.AllDates:checked(count > 0 and self:selectedCount() == count);
end

--[[ AWARDS ]]

---@param Row table
---@return nil
function Overview:buildItemRow(Row)
    local Style = UI:theme().AwardHistory;

    Row:RegisterForClicks("LeftButtonUp", "RightButtonUp");

    Row.Icon = UI.ItemIcon(Row):size(Style.itemIconSize, Style.itemIconSize):interactive();
    Row.Icon:SetPoint("LEFT", Row, "LEFT", 8, 0);

    Row.Actions = UI.Button(Row):variant("ghost"):glyph("menu"):size(22, 22);
    Row.Actions:SetPoint("RIGHT", Row, "RIGHT", -6, 0);
    Row.Actions:onClick(function ()
        self:openActions(Row);
    end);

    -- Header rows show how many awards are below them
    Row.Count = UI.Text(Row):size(Style.countSize):color("muted"):justify("RIGHT");
    Row.Count:SetPoint("RIGHT", Row, "RIGHT", -10, 0);

    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.subSize):color("muted");

    Row:HookScript("OnEnter", function ()
        if (Row.Item and not Row.Item.isHeader) then
            self:showDetails(Row, Row.Item);
        end
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);
    end);
end

---@param Row table
---@param Item table
---@return nil
function Overview:fillItemRow(Row, Item)
    local isHeader = Item.isHeader == true;

    Row.Icon:SetShown(not isHeader);
    Row.Actions:SetShown(not isHeader);
    Row.Count:SetShown(isHeader);

    if (isHeader) then
        Row.Name:font("bold"):text(("%s  ·  %s"):format(Item.Date.key, weekday(Item.Date.last)));
        Row.Count:text(Item.count);
        placeLines(Row, nil, Row.Count, false);

        return;
    end

    Row.Icon:item(Item.Award.itemLink);
    Row.Name:font("regular"):text(Item.Award.itemLink);
    Row.Sub:text(self:describe(Item));
    placeLines(Row, Row.Icon, Row.Actions, true);
end

--- Who got it, why and when: "Player  ·  SR  ·  MS  ·  21:14"
---
---@param Entry table
---@return string
function Overview:describe(Entry)
    local Award = Entry.Award;
    local Parts = {};

    if (Entry.isDisenchanted) then
        table.insert(Parts, L["Disenchanted"]);
    else
        table.insert(Parts, playerName(Award.awardedTo, classFile(Award.winnerClass)));
    end

    for _, Tag in ipairs({
        { Award.OS, L["OS"], },
        { Award.SR, L["SR"], },
        { Award.WL, L["WL"], },
        { Award.PL, L["PL"], },
    }) do
        if (Tag[1]) then
            table.insert(Parts, Tag[2]);
        end
    end

    if (Award.winningRollType) then
        table.insert(Parts, Award.winningRollType);
    elseif (not Award.OS) then
        table.insert(Parts, L["MS"]);
    end

    if (GL:higherThanZero(Award.BRCost)) then
        table.insert(Parts, (L["(BR: %s)"]):format(Award.BRCost));
    end

    table.insert(Parts, date(L["%H:%M"], Award.timestamp));

    return table.concat(Parts, "  ·  ");
end

--- The rolls and what else the winner got that day, or the item when there's neither
---
---@param Row table
---@param Entry table
---@return nil
function Overview:showDetails(Row, Entry)
    local Award = Entry.Award;
    local Lines = {};

    if (not GL:empty(Award.Rolls)) then
        local Rolls = {};
        for _, Roll in pairs(Award.Rolls) do
            table.insert(Rolls, Roll);
        end

        table.sort(Rolls, function (a, b)
            return (tonumber(a.time) or 0) < (tonumber(b.time) or 0);
        end);

        table.insert(Lines, L["Rolls"]);

        local RollsPerPlayer = {};
        for _, Roll in ipairs(Rolls) do
            local rollCount = "";

            RollsPerPlayer[Roll.player] = (RollsPerPlayer[Roll.player] or 0) + 1;
            if (RollsPerPlayer[Roll.player] > 1) then
                rollCount = ("[%s]"):format(RollsPerPlayer[Roll.player]);
            end

            table.insert(Lines, ("|c00%s%s|r: %s%s (%s%s)"):format(
                GL:classHexColor(Roll.class),
                tostring(Roll.player),
                tostring(Roll.amount),
                rollCount,
                tostring(Roll.classification),
                Roll.plusOneState and " +" .. Roll.plusOneState or ""
            ));
        end
    end

    local Won = {};
    for _, Other in ipairs(self.Entries) do
        if (Other.day == Entry.day and Other.Award.awardedTo == Award.awardedTo) then
            table.insert(Won, Other.Award);
        end
    end

    if (#Won > 1) then
        if (#Lines > 0) then
            table.insert(Lines, " ");
        end

        table.insert(Lines, Entry.isDisenchanted and L["Disenchanted items:"] or (L["Items won by %s:"]):format(GL:disambiguateName(Award.awardedTo)));

        for _, Other in ipairs(Won) do
            table.insert(Lines, ("%s%s%s %s"):format(
                Other.itemLink,
                Other.OS and " " .. L["(OS)"] or "",
                GL:higherThanZero(Other.BRCost) and " " .. (L["(BR: %s)"]):format(Other.BRCost) or "",
                Other.received and L["(Given: yes)"] or L["(Given: no)"]
            ));
        end
    end

    if (#Lines == 0) then
        UI:itemTooltip(Row, Award.itemLink);

        return;
    end

    GameTooltip:SetOwner(Row, "ANCHOR_RIGHT");
    GameTooltip:ClearLines();

    for index, line in ipairs(Lines) do
        if (index == 1) then
            GameTooltip:SetText(line);
        else
            GameTooltip:AddLine(line, 1, 1, 1);
        end
    end

    GameTooltip:Show();
end

---@param Row table
---@param Item table
---@param mouseButton string
---@return nil
function Overview:clickItem(Row, Item, mouseButton)
    if (Item.isHeader) then
        return;
    end

    if (mouseButton == "RightButton") then
        self:openActions(Row);

        return;
    end

    HandleModifiedItemClick(Item.Award.itemLink);
end

---@param Row table
---@return nil
function Overview:openActions(Row)
    if (self.ActionsMenu:IsShown() and self.ActionsEntry == Row.Item) then
        self.ActionsMenu:Hide();

        return;
    end

    self.ActionsEntry = Row.Item;
    self.ActionsMenu:open(Row.Actions);
end

---@return nil
function Overview:refreshItems()
    local Rows, itemCount = self:itemRows();
    local selected = self:selectedCount();
    local emptyText = "";

    if (#self.Dates > 0 and selected == 0) then
        emptyText = L["Tick a date to see what was awarded on it"];
    elseif (itemCount == 0 and self.phrase ~= "") then
        emptyText = L["No items match your search"];
    end

    self.ItemList:items(Rows);
    self.ItemsEmpty:text(emptyText);
    self.DatesChip:text((L["Dates: %s"]):format(selected));
    self.ItemsChip:text((L["Items: %s"]):format(itemCount));

    local otherMatches = 0;
    for _, count in pairs(self.OtherDates) do
        otherMatches = otherMatches + count;
    end

    self.OtherDatesButton:text((L["Show matches on other dates (%d)"]):format(otherMatches)):shown(otherMatches > 0);
    self.Hint:shown(otherMatches == 0);
    self:refreshFooter();
end

--- The footer buttons say exactly what they'll do
---
---@return nil
function Overview:refreshFooter()
    if (not self.Window) then
        return;
    end

    local selected = self:selectedCount();
    local exportCount = selected > 0 and #GL.Exporter:getLootEntries(false, self.Selected) or 0;

    if (selected == 0) then
        self.DeleteButton:text(L["Delete"]);
    elseif (selected == 1) then
        self.DeleteButton:text(L["Delete 1 date"]);
    else
        self.DeleteButton:text((L["Delete %d dates"]):format(selected));
    end

    if (exportCount == 0) then
        self.ExportButton:text(L["Export"]);
    elseif (exportCount == 1) then
        self.ExportButton:text(L["Export 1 item"]);
    else
        self.ExportButton:text((L["Export %d items"]):format(exportCount));
    end

    self.DeleteButton:enabled(selected > 0);
    self.ExportButton:enabled(selected > 0);
end

--[[ CHANGING AWARDS ]]

---@param Entry table|nil
---@return nil
function Overview:reassign(Entry)
    if (not Entry or not mayChangeAwards()) then
        return;
    end

    local Award = Entry.Award;
    local question = (L["Who should %s go to instead?"]):format(Award.itemLink);

    GL.Interface.PlayerSelector:draw(question, GL.User:groupMemberNames(), function (name)
        GL.Interface.Dialogs.PopupDialog:open({
            question = (L["Award %s to %s?"]):format(Award.itemLink, GL:formatPlayerName(name, { colorize = true, })),
            OnYes = function ()
                if (type(name) ~= "string") then
                    return;
                end

                GL.AwardedLoot:editWinner(Award.checksum or Entry.key, GL:capitalize(strtrim(strlower(GL:stripRealm(name)))));
                GL.Interface.PlayerSelector:close();
            end,
        });
    end);
end

---@param Entry table|nil
---@return nil
function Overview:disenchant(Entry)
    if (not Entry or not mayChangeAwards()) then
        return;
    end

    local Award = Entry.Award;
    local checksum = Award.checksum or Entry.key;

    local refund = GL.BoostedRolls:refundFor(Award);

    if (refund > 0) then
        GL.Interface.Dialogs.PopupDialog:open({
            question = (L["Are you sure you want to disenchant %s? %s boosted roll points will be refunded!"]):format(Award.itemLink, refund),
            OnYes = function ()
                GL.AwardedLoot:deleteWinner(checksum);
                GL.PackMule:disenchant(Award.itemLink, true);
            end,
        });

        return;
    end

    GL.PackMule:disenchant(Award.itemLink, false, function ()
        GL.AwardedLoot:deleteWinner(checksum);
    end);
end

---@param Entry table|nil
---@return nil
function Overview:delete(Entry)
    if (not Entry or not mayChangeAwards()) then
        return;
    end

    local Award = Entry.Award;
    local refundedPoints = GL.BoostedRolls:refundFor(Award);
    local refund = "";

    if (refundedPoints > 0) then
        refund = " " .. (L["%s boosted roll points will be refunded!"]):format(refundedPoints);
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Are you sure you want to undo %s awarded to %s?%s"]):format(Award.itemLink, tostring(Award.awardedTo), refund),
        OnYes = function ()
            GL.AwardedLoot:deleteWinner(Award.checksum or Entry.key);
        end,
    });
end

---@return nil
function Overview:deleteSelectedDates()
    local Days = {};
    for day in pairs(self.Selected) do
        table.insert(Days, day);
    end

    if (#Days == 0) then
        return;
    end

    table.sort(Days);

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Are you sure you want to remove all data for %s? This cannot be undone!"]):format(table.concat(Days, ", ")),
        OnYes = function ()
            local Selected = GL:tableFlip(Days);

            for key, Award in pairs(DB:get("AwardHistory") or {}) do
                if (type(Award) == "table" and tonumber(Award.timestamp) and Selected[dateKey(Award.timestamp)]) then
                    DB:set("AwardHistory." .. key, nil);
                end
            end

            self.Selected = {};
            GL.Events:fire("GL.ITEM_UNAWARDED");
            self:refresh();
        end,
    });
end

---@return nil
function Overview:deleteAll()
    GL.Interface.Dialogs.PopupDialog:open({
        question = L["Are you sure you want to remove your complete reward history table? This deletes ALL loot data and cannot be undone!"],
        OnYes = function ()
            DB:set("AwardHistory", {});
            self.Selected = {};
            GL.Events:fire("GL.ITEM_UNAWARDED");
            self:refresh();
        end,
    });
end

--[[ PUBLIC ]]

--- Open the history, with the export next to it when asked
---
---@param withExport? boolean
---@return table
function Overview:open(withExport)
    local Window = self:window();

    if (not Window:IsShown()) then
        self.isVisible = true;
        self.phrase = "";
        self.Search:text("");

        GL.Events:register(REFRESH_EVENTS, function ()
            GL:after(.3, REFRESH_TIMER, function ()
                if (self.isVisible) then
                    self:refresh();
                end
            end);
        end);

        Window:Show();
    end

    self:buildData();

    -- Start on the latest raid
    if (GL:empty(self.Selected) and self.Dates[1]) then
        self.Selected = { [self.Dates[1].key] = true, };
        self.anchorDate = self.Dates[1].key;
    end

    self:selectionChanged();

    if (withExport) then
        GL.Interface.Award.Export:open();
    end

    UI:flush();

    return Window;
end

--- Reread the history, e.g. after something was awarded or deleted
---
---@return nil
function Overview:refresh()
    if (not self.Window) then
        return;
    end

    self:buildData();
    self:selectionChanged();
end

---@return boolean
function Overview:isOpen()
    return self.Window ~= nil and self.Window:IsShown();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return nil
function Overview:handleHide()
    self.isVisible = false;
    GL:cancelTimer(REFRESH_TIMER);
    GL.Events:unregister({ "AwardHistoryAwardedListener", "AwardHistoryUnawardedListener", "AwardHistoryEditedListener", });
    self.Menu:Hide();
    self.ActionsMenu:Hide();
    GL.Interface.Award.Export:close();
    UI:hideTooltip();
end
