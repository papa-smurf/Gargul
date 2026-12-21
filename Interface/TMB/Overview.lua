local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.TMB = GL.Interface.TMB or {};

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local Constants = GL.Data.Constants; ---@type Data

--[[ CONSTANTS ]]
local WIDTH = 590;
local GLOBAL_NAME = "GargulUI_TMBOverview_Window";
local MODE_PLAYER, MODE_ITEMS = "player", "items";
local FILTER_ALL, FILTER_MISSING, FILTER_PRIO = "all", "missing", "prio";
local OFFSPEC_PATTERN = "%s*%(os%)";
local MAX_NAMES_PER_ITEM = 8;
local GUIDE_URL = "https://github.com/papa-smurf/Gargul/wiki/Gargul-and-ThatsMyBIS";

---@class TMBOverview
---@field Window table|nil
---@field PlayerList table|nil
---@field DetailList table|nil
---@field Search table|nil
---@field Entries table[] Everyone in the raid and everyone with TMB entries, sorted by name
---@field EntryByKey table<string, table>
---@field selectedKey string|nil
---@field mode string
---@field filter string
---@field phrase string
local Overview = {
    isVisible = false,
    Window = nil,
    PlayerList = nil,
    DetailList = nil,
    Search = nil,
    Entries = {},
    EntryByKey = {},
    selectedKey = nil,
    mode = MODE_PLAYER,
    filter = FILTER_ALL,
    phrase = "",
};

GL.Interface.TMB.Overview = Overview; ---@type TMBOverview

--[[ HELPERS ]]

--- Give a wrapped text a width and the height its text needs, a layout can't measure wrapped text
---
---@param Text table
---@param width number
---@param value string
---@return nil
local function fitText(Text, width, value)
    Text:width(width);
    Text:SetHeight(0); -- A previous height would cut the text off and make it measure as that height
    Text:text(value);
    Text:height(math.max(Text.lineHeight or 0, math.ceil(Text:GetStringHeight())));
end

---@return number
local function innerWidth()
    return WIDTH - UI:theme().Window.inset * 2 - UI:space(UI:theme().Window.padding) * 2;
end

---@param idString string
---@return string, boolean The link (or a dehydrated one) and whether the item is cached
local function itemLink(idString)
    local Item = GL:getCachedItem(idString);

    if (Item and Item.link) then
        return Item.link, true;
    end

    return ("item:%s"):format(idString), false;
end

---@param idString string
---@return string
local function itemName(idString)
    local Item = GL:getCachedItem(idString);

    return strlower(Item and Item.name or idString);
end

---@param Entry table
---@return number
local function orderOf(Entry)
    return tonumber(Entry.prio) or 1000;
end

--- Prio entries first, then by the order TMB gave them
---
---@param a table
---@param b table
---@return boolean
local function byTypeAndOrder(a, b)
    if (a.isPrio ~= b.isPrio) then
        return a.isPrio;
    end

    if (a.order ~= b.order) then
        return a.order < b.order;
    end

    return a.key < b.key;
end

--[[ DATA ]]

--- Everyone in the group and everyone with TMB entries, with those entries
---
---@return nil
function Overview:buildEntries()
    local ByKey = {};

    local function entryFor(key)
        local Entry = ByKey[key];

        if (not Entry) then
            Entry = { key = key, name = GL:capitalize(key), inGroup = false, Rows = {}, prioCount = 0, wishCount = 0, };
            ByKey[key] = Entry;
        end

        return Entry;
    end

    if (GL.User.isInGroup) then
        for _, Player in pairs(GL.User:groupMembers()) do
            local Entry = entryFor(GL:playerNameKey(Player.name));

            Entry.inGroup = true;
            Entry.class = Player.class;
        end
    end

    self.ItemEntries = {};

    for idString, Entries in pairs(DB:get("TMB.Items", {})) do
        local ItemEntries = {};

        for _, Raw in pairs(Entries or {}) do
            if (Raw.character and Raw.prio ~= nil) then
                local isOffSpec = strfind(strlower(Raw.character), "%(os%)") ~= nil;
                local key = GL:playerNameKey(strtrim((Raw.character:gsub(OFFSPEC_PATTERN, ""))));
                local Entry = entryFor(key);
                local isPrio = Raw.type == Constants.tmbTypePrio;
                local Row = {
                    key = key,
                    itemID = tonumber(idString) or 0,
                    idString = idString,
                    isPrio = isPrio,
                    isOffSpec = isOffSpec,
                    order = orderOf(Raw),
                    prio = Raw.prio,
                };

                table.insert(Entry.Rows, Row);
                table.insert(ItemEntries, Row);

                if (isPrio) then
                    Entry.prioCount = Entry.prioCount + 1;
                else
                    Entry.wishCount = Entry.wishCount + 1;
                end
            end
        end

        if (#ItemEntries > 0) then
            table.sort(ItemEntries, byTypeAndOrder);
            self.ItemEntries[idString] = ItemEntries;
        end
    end

    local Entries = {};
    for key, Entry in pairs(ByKey) do
        Entry.class = Entry.class or GL.Player:classByName(key, "");
        Entry.total = Entry.prioCount + Entry.wishCount;
        Entry.groupName = select(2, GL.TMB:groupByPlayerName(key));
        table.sort(Entry.Rows, function (a, b)
            if (a.isPrio ~= b.isPrio) then
                return a.isPrio;
            end

            if (a.order ~= b.order) then
                return a.order < b.order;
            end

            return a.itemID < b.itemID;
        end);

        table.insert(Entries, Entry);
    end

    table.sort(Entries, function (a, b)
        return a.key < b.key;
    end);

    self.Entries = Entries;
    self.EntryByKey = ByKey;
end

---@return number players, number items, number entries
function Overview:totals()
    local players, items, entries = 0, 0, 0;

    for _, Entry in ipairs(self.Entries) do
        if (Entry.total > 0) then
            players = players + 1;
            entries = entries + Entry.total;
        end
    end

    for _ in pairs(self.ItemEntries) do
        items = items + 1;
    end

    return players, items, entries;
end

---@param Entry table
---@return boolean
function Overview:matches(Entry)
    -- Group members without any entries
    if (self.filter == FILTER_MISSING and (Entry.total > 0 or not Entry.inGroup)) then
        return false;
    end

    if (self.filter == FILTER_PRIO and Entry.prioCount < 1) then
        return false;
    end

    -- Searching in the items tab is about items, not players
    if (self.mode == MODE_ITEMS) then
        return true;
    end

    return self.phrase == "" or strfind(Entry.key, self.phrase, 1, true) ~= nil;
end

--- Switch tab. Items have nothing to do with the player filters, so those start over and the search box becomes an item search
---
---@param mode string
---@return nil
function Overview:setMode(mode)
    local wasItems = self.mode == MODE_ITEMS;
    self.mode = mode;

    if (wasItems ~= (mode == MODE_ITEMS)) then
        self.filter = FILTER_ALL;
        self.phrase = "";
        self.Search:text("");
        self.Search:placeholder(mode == MODE_ITEMS and L["Search by item name or player name"] or L["Type player name here"]);

        for _, Button in pairs(self.FilterButtons) do
            Button:enabled(mode ~= MODE_ITEMS);
        end
    end

    self:refreshPlayers();
    self:refreshDetails();
end

--- Rows for a player's entries: prio first, then wishlist, in TMB's order
---
---@param Entry table
---@return table[]
function Overview:playerRows(Entry)
    local Rows = {};

    for _, Row in ipairs(Entry.Rows) do
        local Parts = {};
        local tier = GL.TMB:tierByItemID(Row.idString);
        local note = GL.TMB:noteByItemID(Row.idString);

        if (not GL:empty(tier)) then
            table.insert(Parts, (L["Tier: %s"]):format(tier));
        end

        if (not GL:empty(note)) then
            table.insert(Parts, (note:gsub("%s*[\r\n]+%s*", "  ")));
        end

        table.insert(Rows, {
            itemID = Row.itemID,
            idString = Row.idString,
            sub = table.concat(Parts, "  ·  "),
            isPrio = Row.isPrio,
            isOffSpec = Row.isOffSpec,
            order = Row.prio,
        });
    end

    return Rows;
end

--- Rows for every item and who wants it, the most wanted first
---
---@return table[]
function Overview:itemRows()
    local Rows = {};

    for idString, ItemEntries in pairs(self.ItemEntries) do
        local Names = {};
        local searchText = itemName(idString);

        for index, Row in ipairs(ItemEntries) do
            local Player = self.EntryByKey[Row.key];

            searchText = ("%s %s"):format(searchText, Row.key);

            if (index <= MAX_NAMES_PER_ITEM) then
                table.insert(Names, ("|c00%s%s|r"):format(GL:classHexColor(Player and Player.class, Constants.disabledTextColor), GL:capitalize(Row.key)));
            end
        end

        if (#ItemEntries > MAX_NAMES_PER_ITEM) then
            table.insert(Names, ("+%d"):format(#ItemEntries - MAX_NAMES_PER_ITEM));
        end

        if (self.phrase == "" or strfind(searchText, self.phrase, 1, true)) then
            table.insert(Rows, {
                itemID = tonumber(idString) or 0,
                idString = idString,
                sub = table.concat(Names, ", "),
                badge = tostring(#ItemEntries),
                badgeVariant = ItemEntries[1].isPrio and "prio" or "tmb",
                amount = #ItemEntries,
            });
        end
    end

    table.sort(Rows, function (a, b)
        if (a.amount ~= b.amount) then
            return a.amount > b.amount;
        end

        return a.itemID < b.itemID;
    end);

    return Rows;
end

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Overview:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().TMB;
    local Window = UI.Window("TMBOverview", GLOBAL_NAME):title(L["TMB Data"]):width(WIDTH);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(GL.Settings:get("TMB.scale")) or 1);
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);

    local Body = Window.Body;

    --[[
        HEADER
    ]]
    local Header = UI.Card(Body, "vertical"):padding("md", "lg"):gap("sm");
    self.Header = Header;

    local TitleRow = UI.Row(Header):gap("sm");
    self.Title = UI.Text(TitleRow):font("bold"):size("xl"):grow();
    self.Chips = UI.Row(TitleRow):gap("xs");
    self.PlayersChip = UI.Chip(self.Chips):variant("tmb");
    self.ItemsChip = UI.Chip(self.Chips):variant("tmb");
    self.NotesChip = UI.Chip(self.Chips):variant("prio"):text(L["Priority notes"]);
    self.ShareChip = UI.Chip(self.Chips):variant("success"):text(L["Auto-sharing"]);

    self.Imported = UI.Text(Header):size("sm"):color("muted");
    self.BroadcastProgress = UI.Text(Header):size("sm"):color("muted"):shown(false);

    --[[
        MAIN: PLAYERS LEFT, DETAILS RIGHT
    ]]
    local Main = UI.Row(Body):gap("md"):align("start");

    local listPadding = UI:theme().List.padding;
    local holderHeight = Style.listRows * Style.rowHeight + listPadding * 2;
    self.holderHeight = holderHeight;

    local Left = UI.Stack(Main):gap("sm"):width(Style.listWidth);
    self.Search = UI.Input(Left, "GargulUI_TMBOverview_Search"):placeholder(L["Type player name here"]);
    self.Search.EditBox:HookScript("OnTextChanged", function ()
        self.phrase = strlower(strtrim(self.Search:getText()));

        if (self.mode == MODE_ITEMS) then
            self:refreshDetails();
        else
            self:refreshPlayers();
        end
    end);
    self.Search:onSubmit(function ()
        local Match = self.mode ~= MODE_ITEMS and self:firstMatch();

        if (Match) then
            self.Search:clearFocus();
            self:select(Match.key);
        end
    end);

    local Filters = UI.Row(Left):gap("xs");
    self.FilterButtons = {};
    for _, Definition in ipairs({
        { FILTER_ALL, L["All"], },
        { FILTER_MISSING, L["Missing"], },
        { FILTER_PRIO, L["Prio"], },
    }) do
        self.FilterButtons[Definition[1]] = UI.Button(Filters):text(Definition[2]):grow(true, 0):onClick(function ()
            self.filter = Definition[1];
            self:refreshPlayers();
        end);
    end

    local PlayerHolder = CreateFrame("Frame", nil, Left);
    UI:adopt(PlayerHolder, Left):height(holderHeight);
    self.PlayerList = UI.List(PlayerHolder)
        :rowHeight(Style.rowHeight)
        :maxRows(Style.listRows)
        :rowBuilder(function (Row)
            self:buildPlayerRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillPlayerRow(Row, Entry);
        end)
        :onRowClick(function (_, Entry)
            self:select(Entry.key);
        end);
    self.PlayerList:SetPoint("TOPLEFT", PlayerHolder, "TOPLEFT");
    self.PlayerList:SetPoint("TOPRIGHT", PlayerHolder, "TOPRIGHT");

    self.PlayersEmpty = UI.Text(PlayerHolder):color("muted"):justify("CENTER"):wrap(true);
    self.PlayersEmpty:SetPoint("TOPLEFT", PlayerHolder, "TOPLEFT", 12, -24);
    self.PlayersEmpty:SetPoint("TOPRIGHT", PlayerHolder, "TOPRIGHT", -12, -24);

    local Right = UI.Stack(Main):gap("sm"):grow(true, 0);

    local Tabs = UI.Row(Right):gap("xs");
    self.TabButtons = {};
    for _, Definition in ipairs({
        { MODE_PLAYER, L["Player"], },
        { MODE_ITEMS, L["Items"], },
    }) do
        self.TabButtons[Definition[1]] = UI.Button(Tabs):text(Definition[2]):grow(true, 0):onClick(function ()
            self:setMode(Definition[1]);
        end);
    end

    local DetailsHeader = UI.Row(Right):gap("sm");
    self.DetailTitle = UI.Text(DetailsHeader):font("bold"):size("lg"):grow();
    self.DetailChips = UI.Row(DetailsHeader):gap("xs");
    self.PrioChip = UI.Chip(self.DetailChips):variant("prio");
    self.WishChip = UI.Chip(self.DetailChips):variant("tmb");
    self.GroupChip = UI.Chip(self.DetailChips);

    local DetailHolder = CreateFrame("Frame", nil, Right);
    UI:adopt(DetailHolder, Right):height(holderHeight);
    self.DetailHolder = DetailHolder;
    self.DetailList = UI.List(DetailHolder)
        :rowHeight(Style.itemRowHeight)
        :maxRows(math.floor((holderHeight - listPadding * 2) / Style.itemRowHeight))
        :rowBuilder(function (Row)
            self:buildDetailRow(Row);
        end)
        :rowFiller(function (Row, Item)
            self:fillDetailRow(Row, Item);
        end)
        :onRowClick(function (_, Item)
            HandleModifiedItemClick((itemLink(Item.idString)));
        end);
    self.DetailList:SetPoint("TOPLEFT", DetailHolder, "TOPLEFT");
    self.DetailList:SetPoint("TOPRIGHT", DetailHolder, "TOPRIGHT");

    self.DetailEmpty = UI.Text(DetailHolder):color("muted"):justify("CENTER"):wrap(true);
    self.DetailEmpty:SetPoint("TOPLEFT", DetailHolder, "TOPLEFT", 12, -24);
    self.DetailEmpty:SetPoint("TOPRIGHT", DetailHolder, "TOPRIGHT", -12, -24);

    --[[
        FOOTER
    ]]
    local Footer = UI.Row(Body):gap("sm");

    UI.Button(Footer):text(L["Guide"]):grow(true, 0):tooltip(GUIDE_URL):onClick(function ()
        GL.Interface.Dialogs.HyperlinkDialog:open({
            description = GL:printfn(L["How to use Gargul with ${source}"], { source = GL.TMB:source(), }),
            hyperlink = GUIDE_URL,
        });
    end);

    UI.Button(Footer):text(L["Settings"]):grow(true, 0):onClick(function ()
        GL.Settings:draw("TMB");
    end);

    UI.Button(Footer):text(L["Clear Raider Data"]):grow(true, 0):tooltip(L["Remove TMB / DFT data on your raider's machines, useful if you broadcasted data accidentally"]):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Clear TMB data for all raiders?"],
            OnYes = function ()
                GL.TMB:broadcast(true);
            end,
        });
    end);

    local SecondFooter = UI.Row(Body):gap("sm");
    UI.Button(SecondFooter):text(L["Clear"]):grow(true, 0):tooltip(L["Clear TMB / DFT data. This doesn't affect any data on your raider's machines"]):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure?"],
            OnYes = function ()
                local source = GL.TMB:source();

                self:close();
                GL.TMB:clear();
                GL.TMB:draw(strlower(source));
            end,
        });
    end);

    self.BroadcastButton = UI.Button(SecondFooter):text(L["Broadcast"]):variant("primary"):grow(true, 0):onClick(function ()
        if (not GL:empty(GL.Settings:get("TMB.shareWhitelist", ""))) then
            GL.TMB:broadcast();
            return;
        end

        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to broadcast your TMB data to everyone in your party/raid? NB: EVERYONE can see your TMB data regardless of their permissions on the TMB website!"],
            OnYes = function ()
                GL.TMB:broadcast();
            end,
        });
    end):tooltip(function (Owner)
        if (not GL.TMB:userIsAllowedToBroadcast()) then
            UI:showTooltip(Owner, L["You need to be the master looter or have an assist / lead role!"]);
        end
    end);

    return Window;
end

--- The "..." menu in the title bar
---
---@param Window table
---@return nil
function Overview:buildMenu(Window)
    local Menu = UI.Menu();
    self.Menu = Menu;

    for _, Definition in ipairs({
        { L["Show wishlist details"], "TMB.showWishListInfoOnTooltips", L["See the names of those who have an item on their list on tooltips"], },
        { L["Show item priority details"], "TMB.showPrioListInfoOnTooltips", L["See the names of those who have an item prioritized to them (LC) on tooltips"], },
        { L["Show item tier and note"], "TMB.showItemInfoOnTooltips", L["An item's guild note and item tier are shown on its tooltip"], },
        { L["Show players in group only"], "TMB.hideInfoOfPeopleNotInGroup", L["Makes sure you only see the names of players who are actually in your group"], },
        { L["Show everything when solo"], "TMB.showEntriesWhenSolo", L["Make sure that you see all TMB/DFT data when not in a group, perfect for testing!"], },
        { L["Automatically share data"], "TMB.automaticallyShareData", L["Automatically share data with players (all players or if specified, those listed below) who join your raid or when you import new data"], },
    }) do
        local label, setting, description = unpack(Definition);

        Menu:check(label, function ()
            return GL.Settings:get(setting) and true or false;
        end, function (checked)
            GL.Settings:set(setting, checked);
            self:refreshHeader();
        end):tooltip(function (Owner)
            -- The menu shares the tooltip strata, so show it beside the menu (wrapped) instead of on top of it
            GameTooltip:SetOwner(Owner, "ANCHOR_LEFT", -8, 0);
            GameTooltip:SetText(description, 1, 1, 1, 1, true);
            GameTooltip:Show();
        end);
    end

    Menu:divider();

    Menu:item(L["All Settings"], function ()
        GL.Settings:draw("TMB");
    end);

    Menu:scale(L["Window Scale"], function ()
        return GL.Settings:get("TMB.scale");
    end, function (scale)
        GL.Settings:set("TMB.scale", scale);
        self.Window:rescale(scale);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);
end

--[[ PLAYER LIST ]]

---@param Row table
---@return nil
function Overview:buildPlayerRow(Row)
    local Style = UI:theme().TMB;

    Row.Wish = UI.Text(Row):size(Style.countSize):justify("RIGHT"):width(Style.countColumnWidth);
    Row.Wish:SetPoint("RIGHT", Row, "RIGHT", -10, 0);
    Row.Prio = UI.Text(Row):size(Style.countSize):justify("RIGHT"):width(Style.countColumnWidth);
    Row.Prio:SetPoint("RIGHT", Row.Wish, "LEFT", -2, 0);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Name:SetPoint("LEFT", Row, "LEFT", 10, 0);
    Row.Name:SetPoint("RIGHT", Row.Prio, "LEFT", -4, 0);
end

---@param Row table
---@param Entry table
---@return nil
function Overview:fillPlayerRow(Row, Entry)
    local Style = UI:theme().TMB;
    local hasEntries = Entry.total > 0;

    Row.Name:text(Entry.name):color(UI:classColor(Entry.class));
    Row.Name:SetAlpha(hasEntries and 1 or Style.emptyAlpha);

    -- A player without entries gets a single dash instead of two zeros
    Row.Prio:text(Entry.prioCount > 0 and Entry.prioCount or ""):color(Style.prio);
    Row.Wish:text(hasEntries and Entry.wishCount or "-"):color(hasEntries and Style.wish or Style.missing);
    Row.selected = Entry.key == self.selectedKey;
end

---@return table|nil
function Overview:firstMatch()
    for _, Entry in ipairs(self.Entries) do
        if (self:matches(Entry)) then
            return Entry;
        end
    end
end

---@return nil
function Overview:refreshPlayers()
    local Filtered = {};

    for _, Entry in ipairs(self.Entries) do
        if (self:matches(Entry)) then
            table.insert(Filtered, Entry);
        end
    end

    for filter, Button in pairs(self.FilterButtons) do
        Button:variant(filter == self.filter and "primary" or "default");
    end

    self.PlayerList:minHeight(#Filtered == 0 and self.holderHeight or 0);
    self.PlayerList:items(Filtered);
    self.PlayersEmpty:text(#Filtered == 0 and (#self.Entries == 0 and L["Nothing has been imported yet"] or L["No players match your filter"]) or "");
end

---@param key string
---@return nil
function Overview:select(key)
    self.selectedKey = key;
    self:setMode(MODE_PLAYER);
    self.PlayerList:refresh();
end

--[[ DETAILS ]]

---@param Row table
---@return nil
function Overview:buildDetailRow(Row)
    local Style = UI:theme().TMB;

    Row.Icon = UI.ItemIcon(Row):size(Style.itemIconSize, Style.itemIconSize);
    Row.Icon:SetPoint("LEFT", Row, "LEFT", 8, 0);
    Row.Chips = UI.Row(Row):gap("xxs");
    Row.Chips:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.OffSpec = UI.Chip(Row.Chips):text(L["OS"]);
    Row.Order = UI.Chip(Row.Chips);
    Row.Badge = UI.Chip(Row.Chips);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.itemNoteSize):color("muted");

    Row:HookScript("OnEnter", function ()
        if (Row.Item) then
            UI:itemTooltip(Row, (itemLink(Row.Item.idString)));
        end
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);
    end);
end

---@param Row table
---@param Item table
---@return nil
function Overview:fillDetailRow(Row, Item)
    local hasSub = not GL:empty(Item.sub);
    local link, cached = itemLink(Item.idString);

    -- Items load while you browse, show them once they're known
    if (not cached and not Item.loadRequested) then
        Item.loadRequested = true;

        GL:onItemLoadDo(Item.itemID, function ()
            if (self.isVisible and Row.Item == Item) then
                self:fillDetailRow(Row, Item);
            end
        end);
    end

    Row.Icon:item(Item.itemID);
    Row.Name:text(link);
    Row.Sub:text(Item.sub or "");

    local hasType = Item.isPrio ~= nil;
    Row.Badge:shown(Item.badge ~= nil or hasType);

    if (Item.badge) then
        Row.Badge:text(Item.badge):variant(Item.badgeVariant or "tmb");
    elseif (hasType) then
        Row.Badge:text(Item.isPrio and L["Prio"] or L["Wish"]):variant(Item.isPrio and "prio" or "tmb");
    end

    Row.Order:text("#" .. tostring(Item.order)):shown(Item.order ~= nil);
    Row.OffSpec:shown(Item.isOffSpec == true);

    Row.Name:ClearAllPoints();
    Row.Sub:ClearAllPoints();

    -- Both lines are centered on the row, shifted apart when there's a second line
    local shift = hasSub and 7 or 0;
    Row.Name:SetPoint("LEFT", Row.Icon, "RIGHT", 8, shift);
    Row.Name:SetPoint("RIGHT", Row.Chips, "LEFT", -6, shift);
    Row.Sub:SetPoint("LEFT", Row.Icon, "RIGHT", 8, -shift);
    Row.Sub:SetPoint("RIGHT", Row.Chips, "LEFT", -6, -shift);
    Row.Sub:SetShown(hasSub);
end

---@return nil
function Overview:refreshDetails()
    local Entry = self.EntryByKey[self.selectedKey];
    local Rows, emptyText;

    for mode, Button in pairs(self.TabButtons) do
        Button:variant(mode == self.mode and "primary" or "default");
    end

    self.PrioChip:shown(false);
    self.WishChip:shown(false);
    self.GroupChip:shown(false);

    if (self.mode == MODE_ITEMS) then
        self.DetailTitle:text(L["Items"]):color("text");
        Rows = self:itemRows();
        emptyText = self.phrase ~= "" and L["No items match your search"] or L["Nothing has been imported yet"];
    elseif (Entry) then
        self.DetailTitle:text(Entry.name):color(UI:classColor(Entry.class));
        Rows = self:playerRows(Entry);
        emptyText = L["This player has no entries"];

        self.PrioChip:text((L["Prio: %s"]):format(Entry.prioCount)):shown(Entry.prioCount > 0);
        self.WishChip:text((L["Wish: %s"]):format(Entry.wishCount)):shown(Entry.wishCount > 0);
        self.GroupChip:text(Entry.groupName or ""):shown(not GL:empty(Entry.groupName));
    else
        self.DetailTitle:text(""):color("text");
        Rows = {};
        emptyText = L["Nothing has been imported yet"];
    end

    self.DetailList:minHeight(#Rows == 0 and self.holderHeight or 0);
    self.DetailList:items(Rows);
    self.DetailList:shown(true);
    self.DetailEmpty:text(#Rows == 0 and emptyText or "");
end

--[[ HEADER ]]

---@return nil
function Overview:refreshHeader()
    local players, items = self:totals();
    local importedAt = DB:get("TMB.MetaData.importedAt", GetServerTime());

    self.Title:text(GL.TMB:source());
    self.PlayersChip:text((L["Players: %s"]):format(players));
    self.ItemsChip:text((L["Items: %s"]):format(items));
    self.NotesChip:shown(not GL:empty(DB.LootPriority));
    self.ShareChip:shown(GL.Settings:get("TMB.automaticallyShareData", false) and true or false);

    self.Imported:text((L["Imported on |c00A79EFF%s at |c00A79EFF%s"]):format(
        date(L["%Y-%m-%d"], importedAt),
        date(L["%H:%M"], importedAt)
    ));
end

--- Called while broadcasting (see TMB:broadcast)
---
---@param text? string
---@return nil
function Overview:setBroadcastProgress(text)
    if (not self.Window) then
        return;
    end

    text = text or "";

    self.BroadcastProgress:text(text):shown(text ~= "");
    UI:flush();
end

--[[ PUBLIC ]]

--- Show the overview, or refresh it when it's already open
---
---@return nil
function Overview:draw()
    local Window = self:window();

    self.isVisible = true;

    GL.Events:register("TMBOverviewRosterUpdatedListener", "GROUP_ROSTER_UPDATE", function ()
        GL:after(1.5, "TMBOverviewRosterRefresh", function ()
            if (self.isVisible) then
                self:refresh();
            end
        end);
    end);

    -- Imports (e.g. a broadcast) can replace the data while we're open
    GL.Events:register("TMBOverviewImportedListener", "GL.TMB_IMPORTED", function ()
        if (self.isVisible and GL.TMB:available()) then
            self:refresh();
        end
    end);

    GL.Events:register("TMBBroadcastStartedListener", "GL.TMB_BROADCAST_STARTED", function () self:updateShareButton(); end);
    GL.Events:register("TMBBroadcastEndedListener", "GL.TMB_BROADCAST_ENDED", function () self:updateShareButton(); end);

    if (not Window:IsShown()) then
        self.phrase = "";
        self.filter = FILTER_ALL;
        self.mode = MODE_ITEMS;
        self:setMode(MODE_PLAYER);
        self.Search:text("");
        self.BroadcastProgress:text(""):shown(false);
        Window:Show();
    end

    self:refresh();
end

--- Rebuild everything from the current TMB data
---
---@return nil
function Overview:refresh()
    if (not self.Window) then
        return;
    end

    self:buildEntries();

    if (not self.EntryByKey[self.selectedKey]) then
        self.selectedKey = nil;

        for _, Entry in ipairs(self.Entries) do
            if (Entry.total > 0) then
                self.selectedKey = Entry.key;
                break;
            end
        end

        self.selectedKey = self.selectedKey or (self.Entries[1] and self.Entries[1].key);
    end

    self:refreshHeader();
    self:refreshPlayers();
    self:refreshDetails();
    self:updateShareButton();
    UI:flush();
end

--- Only players who may broadcast can, and only one broadcast at a time
---
---@return nil
function Overview:updateShareButton()
    if (not self.BroadcastButton) then
        return;
    end

    self.BroadcastButton:enabled(not GL.TMB.broadcastInProgress and GL.TMB:userIsAllowedToBroadcast());
end

---@return nil
function Overview:handleHide()
    self.isVisible = false;
    GL.Events:unregister("TMBOverviewRosterUpdatedListener");
    GL.Events:unregister("TMBOverviewImportedListener");
    GL.Events:unregister("TMBBroadcastStartedListener");
    GL.Events:unregister("TMBBroadcastEndedListener");
    self.Menu:Hide();
    UI:hideTooltip();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
