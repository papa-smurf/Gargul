local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.SoftRes = GL.Interface.SoftRes or {};

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local SoftRes = GL.SoftRes; ---@type SoftRes

--[[ CONSTANTS ]]
local WIDTH = 590;
local GLOBAL_NAME = "GargulUI_SoftRes_Window";
local MODE_PLAYER, MODE_HARD, MODE_ITEMS = "player", "hard", "items";
local FILTER_ALL, FILTER_MISSING, FILTER_PLUSONE = "all", "missing", "plusone";
---@class SoftResOverview
---@field Window table|nil
---@field PlayerList table|nil
---@field DetailList table|nil
---@field Search table|nil
---@field Entries table[] Everyone in the raid and everyone with soft-reserves, sorted by name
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

GL.Interface.SoftRes.Overview = Overview; ---@type SoftResOverview

--[[ HELPERS ]]

--- Give a wrapped text a width and the height its text needs, a layout can't measure wrapped text
---
---@param Text table
---@param width number
---@param value string
---@return nil
local function fitText(Text, width, value)
    Text:width(width);
    Text:text(value);
    Text:height(Text:wrappedHeight());
end

---@return number
local function innerWidth()
    return WIDTH - UI:theme().Window.inset * 2 - UI:space(UI:theme().Window.padding) * 2;
end

---@param idString string
---@return string
local function itemLink(idString)
    local Item = GL:getCachedItem(idString);

    if (Item and Item.link) then
        return Item.link;
    end

    return select(2, GL.GetItemInfo(tonumber(idString))) or ("item:%s"):format(idString);
end

---@param idString string
---@return string
local function itemName(idString)
    local Item = GL:getCachedItem(idString);

    return strlower(Item and Item.name or idString);
end

--[[ DATA ]]

--- Everyone in the group and everyone who reserved something, with their reservations
---
---@return nil
function Overview:buildEntries()
    local ByKey = {};

    if (GL.User.isInGroup) then
        for _, Player in pairs(GL.User:groupMembers()) do
            local key = GL:playerNameKey(Player.name);

            ByKey[key] = {
                key = key,
                class = Player.class,
                inGroup = true,
            };
        end
    end

    for key, Details in pairs(SoftRes.MaterializedData.DetailsByPlayerName or {}) do
        local Entry = ByKey[key] or { key = key, inGroup = false, };

        if (not GL:empty(Details.class)) then
            Entry.class = Details.class;
        end

        Entry.note = Details.note;
        Entry.Items = Details.Items;
        Entry.ItemOrder = Details.ItemOrder;
        Entry.ItemNotes = Details.ItemNotes;
        ByKey[key] = Entry;
    end

    local Entries = {};
    for key, Entry in pairs(ByKey) do
        Entry.name = GL:capitalize(key);
        Entry.class = Entry.class or SoftRes:getPlayerClass(key);
        Entry.note = Entry.note or "";
        Entry.Items = Entry.Items or {};
        Entry.ItemOrder = Entry.ItemOrder or {};
        Entry.ItemNotes = Entry.ItemNotes or {};
        Entry.plusOnes = tonumber(GL.PlusOnes:getPlusOnes(key)) or 0;
        Entry.srCount = SoftRes:reserveCount(Entry);
        Entry.limit = SoftRes:reserveLimitFor(key);

        table.insert(Entries, Entry);
    end

    table.sort(Entries, function (a, b)
        return a.key < b.key;
    end);

    self.Entries = Entries;
    self.EntryByKey = ByKey;
end

---@return number, number, number reservedPlayers, totalPlayers, totalReserves
function Overview:totals()
    local reservedPlayers, totalReserves = 0, 0;

    for _, Entry in ipairs(self.Entries) do
        totalReserves = totalReserves + Entry.srCount;

        if (Entry.srCount > 0) then
            reservedPlayers = reservedPlayers + 1;
        end
    end

    return reservedPlayers, #self.Entries, totalReserves;
end

---@param Entry table
---@return boolean
function Overview:matches(Entry)
    -- Anyone who didn't use all their reserves is missing some
    if (self.filter == FILTER_MISSING and Entry.srCount >= math.max(1, Entry.limit)) then
        return false;
    end

    if (self.filter == FILTER_PLUSONE and Entry.plusOnes < 1) then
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
        self.Search:placeholder(mode == MODE_ITEMS and L["Type item name here"] or L["Type player name here"]);

        for _, Button in pairs(self.FilterButtons) do
            Button:enabled(mode ~= MODE_ITEMS);
        end
    end

    self:refreshPlayers();
    self:refreshDetails();
end

---@return number
function Overview:hardReserveCount()
    local count = 0;

    for _ in pairs(SoftRes.MaterializedData.HardReserveDetailsByID or {}) do
        count = count + 1;
    end

    return count;
end

--- Rows for the items a player reserved, in the order they reserved them
---
---@param Entry table
---@return table[]
function Overview:playerRows(Entry)
    local Rows = {};

    for _, idString in ipairs(Entry.ItemOrder) do
        local amount = Entry.Items[idString] or 1;

        table.insert(Rows, {
            itemID = tonumber(idString),
            link = itemLink(idString),
            sub = Entry.ItemNotes[idString],
            badge = amount > 1 and ("%dx"):format(amount) or nil,
            badgeVariant = "sr",
        });
    end

    return Rows;
end

---@return table[]
function Overview:hardReserveRows()
    local Rows = {};

    for idString, Details in pairs(SoftRes.MaterializedData.HardReserveDetailsByID or {}) do
        local Parts = {};

        if (not GL:empty(Details.reservedFor)) then
            table.insert(Parts, (L["Hard-reserved for %s"]):format(Details.reservedFor));
        end

        if (not GL:empty(Details.note)) then
            table.insert(Parts, Details.note);
        end

        table.insert(Rows, {
            itemID = tonumber(idString),
            link = itemLink(idString),
            sub = table.concat(Parts, "  ·  "),
            sortKey = itemName(idString),
        });
    end

    table.sort(Rows, function (a, b)
        return a.sortKey < b.sortKey;
    end);

    return Rows;
end

--- Rows for every reserved item and who reserved it, the most wanted first
---
---@return table[]
function Overview:itemRows()
    local Rows = {};

    for idString, Names in pairs(SoftRes.MaterializedData.PlayerNamesByItemID or {}) do
        local Amounts, Order = {}, {};

        for _, key in ipairs(Names) do
            if (not Amounts[key]) then
                Amounts[key] = 0;
                table.insert(Order, key);
            end

            Amounts[key] = Amounts[key] + 1;
        end

        table.sort(Order);

        local Reservers = {};
        for _, key in ipairs(Order) do
            local Entry = self.EntryByKey[key];
            local name = ("|c00%s%s|r"):format(GL:classHexColor(Entry and Entry.class), GL:capitalize(key));

            table.insert(Reservers, Amounts[key] > 1 and ("%s %dx"):format(name, Amounts[key]) or name);
        end

        -- Items are found by their name, or by who reserved them
        local sortKey = itemName(idString);
        local searchText = ("%s %s"):format(sortKey, table.concat(Order, " "));

        if (self.phrase == "" or strfind(searchText, self.phrase, 1, true)) then
            table.insert(Rows, {
                itemID = tonumber(idString),
                link = itemLink(idString),
                sub = table.concat(Reservers, ", "),
                badge = tostring(#Names),
                badgeVariant = "sr",
                amount = #Names,
                sortKey = sortKey,
            });
        end
    end

    table.sort(Rows, function (a, b)
        if (a.amount ~= b.amount) then
            return a.amount > b.amount;
        end

        return a.sortKey < b.sortKey;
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

    local Style = UI:theme().SoftRes;
    local Window = UI.Window("SoftReserveOverview", GLOBAL_NAME):title(L["Soft-Reserves"]):icon("Interface\\AddOns\\Gargul\\Assets\\Icons\\softres"):width(WIDTH);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(GL.Settings:get("SoftRes.scale")) or 1);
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
    self.LockedChip = UI.Chip(self.Chips):variant("prio"):text(L["Locked"]);
    self.HiddenChip = UI.Chip(self.Chips):text(L["Hidden"]);
    self.IncompleteChip = UI.Chip(self.Chips):variant("prio");
    self.ReservesChip = UI.Chip(self.Chips):variant("sr");
    self.HardChip = UI.Chip(self.Chips):variant("hr");

    self.Imported = UI.Text(Header):size("sm"):color("muted");
    self.SheetNote = UI.Text(Header):wrap(true):color("muted");
    self.Progress = UI.ProgressBar(Header);
    self.ProgressText = UI.Text(Header):size("sm"):color("muted");

    --[[
        MAIN: PLAYERS LEFT, DETAILS RIGHT
    ]]
    local Main = UI.Row(Body):gap("md"):align("start");

    local listPadding = UI:theme().List.padding;
    local holderHeight = Style.listRows * Style.rowHeight + listPadding * 2;
    self.holderHeight = holderHeight;

    local Left = UI.Stack(Main):gap("sm"):width(Style.listWidth);
    self.Search = UI.Input(Left, "GargulUI_SoftRes_Search"):placeholder(L["Type player name here"]);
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
        { FILTER_PLUSONE, L["+1"], },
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
        { MODE_HARD, L["Hard-reserves"], },
        { MODE_ITEMS, L["Items"], },
    }) do
        self.TabButtons[Definition[1]] = UI.Button(Tabs):text(Definition[2]):grow(true, 0):onClick(function ()
            self:setMode(Definition[1]);
        end);
    end

    local DetailsHeader = UI.Row(Right):gap("sm");
    self.DetailTitle = UI.Text(DetailsHeader):font("bold"):size("lg"):grow();
    self.DetailChips = UI.Row(DetailsHeader):gap("xs");
    self.LimitChip = UI.Chip(self.DetailChips):variant("prio");
    self.PlusOneChip = UI.Chip(self.DetailChips):variant("prio");
    self.BoostedChip = UI.Chip(self.DetailChips):variant("tmb");

    self.DetailNote = UI.Text(Right):wrap(true):color("muted");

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
            HandleModifiedItemClick(Item.link);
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

    self.InviteButton = UI.Button(Footer):grow(true, 0):onClick(function ()
        GL.RaidGroups:invite(SoftRes:playerNames());
    end):tooltip(function (Owner)
        GameTooltip:SetOwner(Owner, "ANCHOR_TOP");
        GameTooltip:SetText(L["Send invites to players on roster"]);

        local Missing = GL.RaidGroups:missing(SoftRes:playerNames());
        if (Missing[1]) then
            GameTooltip:AddLine(table.concat(Missing, ", "), 1, 1, 1, true);
        end

        GameTooltip:Show();
    end);

    self.PostLinkButton = UI.Button(Footer):text(L["Share Softres URL"]):grow(true, 0):onClick(function ()
        SoftRes:postLink();
        self:refreshPostLinkButton();
    end);
    UI.Button(Footer):text(L["Post missing SRs"]):grow(true, 0):onClick(function ()
        SoftRes:postMissingSoftReserves();
    end);

    UI.Button(Footer):text(L["Export"]):grow(true, 0):onClick(function ()
        SoftRes:exportSession();
    end);

    local SecondFooter = UI.Row(Body):gap("sm");
    UI.Button(SecondFooter):text(L["Clear"]):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to clear all existing soft-reserve data?"],
            OnYes = function ()
                self:close();
                SoftRes:clear();
                SoftRes:draw();
            end,
        });
    end);

    self.BoostedButton = UI.Button(SecondFooter):text(L["Boosted Rolls"]):grow(true, 0):onClick(function ()
        self:openBoostedRolls();
    end);

    self.BroadcastButton = UI.Button(SecondFooter):text(L["Broadcast"]):variant("primary"):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to broadcast your softres data to everyone in your party/raid?"],
            OnYes = function ()
                SoftRes:broadcast();
            end,
        });
    end):tooltip(function (Owner)
        if (not SoftRes:userIsAllowedToBroadcast()) then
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

    local rogueColor = GL:classHexColor("rogue");

    -- Every soft-reserve setting lives here, there's no need to go through /gl
    for _, Definition in ipairs({
        { L["Show Softres data on tooltips"], "SoftRes.enableTooltips", L["Show Softres data on tooltips"], },
        { L["Show players in group only"], "SoftRes.hideInfoOfPeopleNotInGroup", L["When in a group you only see players who are there with you on item tooltips and dropped loot announcements"], },
        { L["Announce details of dropped loot"], "SoftRes.announceInfoInChat", L["Softres details of dropped loot are also announced in chat"], },
        { L["Announce details when rolling out loot"], "SoftRes.announceInfoWhenRolling", L["Softres details will also be included whenever you roll out an item"], },
        {
            L["Whisper command"],
            "SoftRes.enableWhisperCommand",
            ("Players can whisper '|cff%s!sr|r' or '|cff%s!softres|r' to you to double-check their soft-reserves"):format(rogueColor, rogueColor),
        },
        { L["Fix character names"], "SoftRes.fixPlayerNames", L["Players tend to misspell their character names on soft-res. Gargul will attempt to fix those when importing soft-reserves"], },
    }) do
        local label, setting, description = unpack(Definition);

        Menu:check(label, function ()
            return GL.Settings:get(setting) and true or false;
        end, function (checked)
            GL.Settings:set(setting, checked);
        end):tooltip(function (Owner)
            -- The menu shares the tooltip strata, so show it beside the menu (wrapped) instead of on top of it
            GameTooltip:SetOwner(Owner, "ANCHOR_LEFT", -8, 0);
            GameTooltip:SetText(description, 1, 1, 1, 1, true);
            GameTooltip:Show();
        end);
    end

    Menu:divider();

    Menu:scale(L["Window Scale"], function ()
        return GL.Settings:get("SoftRes.scale");
    end, function (scale)
        GL.Settings:set("SoftRes.scale", scale);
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
    local Style = UI:theme().SoftRes;

    Row.Count = UI.Text(Row):size(Style.countSize):justify("RIGHT"):width(Style.countColumnWidth);
    Row.Count:SetPoint("RIGHT", Row, "RIGHT", -10, 0);
    Row.Plus = UI.Text(Row):size(Style.countSize):justify("RIGHT"):color("muted"):width(Style.countColumnWidth + 6);
    Row.Plus:SetPoint("RIGHT", Row.Count, "LEFT", -2, 0);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Name:SetPoint("LEFT", Row, "LEFT", 10, 0);
    Row.Name:SetPoint("RIGHT", Row.Plus, "LEFT", -4, 0);
end

---@param Row table
---@param Entry table
---@return nil
function Overview:fillPlayerRow(Row, Entry)
    local Style = UI:theme().SoftRes;
    local reserved = Entry.srCount > 0;
    local partial = reserved and Entry.srCount < Entry.limit;

    Row.Name:text(Entry.name):color(UI:classColor(Entry.class));
    Row.Name:SetAlpha(reserved and 1 or Style.emptyAlpha);
    Row.Count:text(Entry.limit > 1 and ("%d/%d"):format(Entry.srCount, Entry.limit) or Entry.srCount);
    Row.Count:color((partial and Style.partial) or (reserved and Style.reserved) or Style.missing);
    Row.Plus:text(Entry.plusOnes > 0 and (L["+"] .. Entry.plusOnes) or "");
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
    self.PlayersEmpty:text(#Filtered == 0 and (#self.Entries == 0 and L["Nothing has been reserved yet"] or L["No players match your filter"]) or "");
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
    local Style = UI:theme().SoftRes;

    Row.Icon = UI.ItemIcon(Row):size(Style.itemIconSize, Style.itemIconSize);
    Row.Icon:SetPoint("LEFT", Row, "LEFT", 8, 0);
    Row.Chips = UI.Row(Row):gap("xxs");
    Row.Chips:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.Badge = UI.Chip(Row.Chips);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.itemNoteSize):color("muted");

    Row:HookScript("OnEnter", function ()
        if (Row.Item) then
            UI:plainItemTooltip(Row, Row.Item.link);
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

    Row.Icon:item(Item.itemID);
    Row.Name:text(Item.link);
    Row.Sub:text(Item.sub or "");
    Row.Badge:text(Item.badge or ""):variant(Item.badgeVariant or "sr"):shown(Item.badge ~= nil);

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
    local hasHardReserves = self:hardReserveCount() > 0;

    if (self.mode == MODE_HARD and not hasHardReserves) then
        self.mode = MODE_PLAYER;
    end

    for mode, Button in pairs(self.TabButtons) do
        Button:variant(mode == self.mode and "primary" or "default");
    end

    self.TabButtons[MODE_HARD]:shown(hasHardReserves);

    local width = innerWidth() - UI:theme().SoftRes.listWidth - UI:space("md");
    local Header = self.DetailTitle;
    local note = "";

    self.PlusOneChip:shown(false);
    self.BoostedChip:shown(false);
    self.LimitChip:shown(false);

    if (self.mode == MODE_HARD) then
        Header:text(L["Hard-reserves"]):color("text");
        Rows = self:hardReserveRows();
    elseif (self.mode == MODE_ITEMS) then
        Header:text(L["Items"]):color("text");
        Rows = self:itemRows();
        emptyText = self.phrase ~= "" and L["No items match your search"] or L["Nothing has been reserved yet"];
    elseif (Entry) then
        Header:text(Entry.name):color(UI:classColor(Entry.class));
        Rows = self:playerRows(Entry);
        emptyText = L["This player did not reserve anything!"];
        note = Entry.note;

        self.PlusOneChip:text(L["+"] .. Entry.plusOnes):shown(Entry.plusOnes > 0);
        self.LimitChip:text(("%d/%d"):format(Entry.srCount, Entry.limit)):shown(Entry.srCount > 0 and Entry.srCount < Entry.limit);

        if (GL.BoostedRolls:enabled() and GL.BoostedRolls:available() and GL.BoostedRolls:hasPoints(Entry.key)) then
            self.BoostedChip:text(("%s: %s"):format(L["Boosted Rolls"], GL.BoostedRolls:getPoints(Entry.key))):shown(true);
        end
    else
        Header:text(""):color("text");
        Rows = {};
        emptyText = L["Nothing has been reserved yet"];
    end

    fitText(self.DetailNote, width, note);
    local noteHeight = math.min(self.DetailNote.fixedHeight, (self.DetailNote.lineHeight or 14) * 3);
    self.DetailNote:height(noteHeight);
    self.DetailNote:shown(not GL:empty(note));

    -- The note takes space from the list so the window never grows taller than the player column
    local holderHeight = self.holderHeight;
    if (not GL:empty(note)) then
        holderHeight = holderHeight - noteHeight - UI:space("sm");
    end

    local listPadding = UI:theme().List.padding;
    self.DetailHolder:height(holderHeight);
    self.DetailList:maxRows(math.floor((holderHeight - listPadding * 2) / UI:theme().SoftRes.itemRowHeight));
    self.DetailList:minHeight(#Rows == 0 and holderHeight or 0);
    self.DetailList:items(Rows);
    self.DetailList:shown(true);
    self.DetailEmpty:text(#Rows == 0 and (emptyText or L["No items are hard-reserved"]) or "");
end

--[[ HEADER ]]

---@return nil
function Overview:refreshHeader()
    local MetaData = DB:get("SoftRes.MetaData", {});
    local instances = SoftRes:instanceNames(MetaData.instances);
    local reservedPlayers, totalPlayers, totalReserves = self:totals();
    local hardReserves = self:hardReserveCount();
    local importedAt = MetaData.importedAt or GetServerTime();
    local updatedAt = tonumber(MetaData.updatedAt) or 0;

    self.Title:text(GL:empty(instances) and L["Soft-Reserves"] or instances);
    self.LockedChip:shown(GL:higherThanZero(MetaData.lockedAt));
    self.HiddenChip:shown(MetaData.hidden == true);
    local incomplete = 0;
    for _, Entry in ipairs(self.Entries) do
        if (Entry.srCount > 0 and Entry.srCount < Entry.limit) then
            incomplete = incomplete + 1;
        end
    end

    self.IncompleteChip:text((L["Incomplete: %s"]):format(incomplete)):shown(incomplete > 0);
    self.ReservesChip:text((L["Reserves: %s"]):format(totalReserves));
    self.HardChip:text((L["Hard-reserves: %s"]):format(hardReserves)):shown(hardReserves > 0);

    local imported = (L["Imported on |c00A79EFF%s at |c00A79EFF%s"]):format(
        date(L["%Y-%m-%d"], importedAt),
        date(L["%H:%M"], importedAt)
    );

    if (updatedAt > 0) then
        imported = (L["Imported on |c00A79EFF%s at |c00A79EFF%s, Updated on |c00A79EFF%s at |c00A79EFF%s"]):format(
            date(L["%Y-%m-%d"], importedAt),
            date(L["%H:%M"], importedAt),
            date(L["%Y-%m-%d"], updatedAt),
            date(L["%H:%M"], updatedAt)
        );
    end

    self.Imported:text(imported);

    local note = MetaData.note or "";
    fitText(self.SheetNote, innerWidth() - UI:space("lg") * 2, note);
    self.SheetNote:shown(not GL:empty(note));

    self.Progress:value(totalPlayers > 0 and reservedPlayers / totalPlayers or 0):tone("fill");
    self.ProgressText:text((L["%s of %s players reserved"]):format(reservedPlayers, totalPlayers));
end

--[[ PUBLIC ]]

--- Show the overview, or refresh it when it's already open
---
---@return nil
function Overview:draw()
    local Window = self:window();

    self.isVisible = true;

    GL.Events:register("SoftResOverviewRosterUpdatedListener", "GROUP_ROSTER_UPDATE", function ()
        GL:after(1.5, "SoftResOverviewRosterRefresh", function ()
            if (self.isVisible) then
                self:refresh();
            end
        end);
    end);

    -- Boosted rolls can arrive or disappear separately from the soft-reserves
    for listener, event in pairs({
        SoftResOverviewBoostedImportedListener = "GL.BOOSTEDROLLS_IMPORTED",
        SoftResOverviewBoostedClearedListener = "GL.BOOSTEDROLLS_CLEARED",
    }) do
        GL.Events:register(listener, event, function ()
            if (self.isVisible) then
                self:refresh();
            end
        end);
    end

    -- Imports (e.g. a broadcast) can replace the data while we're open
    GL.Events:register("SoftResOverviewImportedListener", "GL.SOFTRES_IMPORTED", function ()
        GL:onItemLoadDo(SoftRes.MaterializedData.ReservedItemIDs or {}, function ()
            if (self.isVisible) then
                self:refresh();
            end
        end);
    end);

    if (not Window:IsShown()) then
        self.phrase = "";
        self.filter = FILTER_ALL;
        self.mode = MODE_ITEMS;
        self:setMode(MODE_PLAYER);
        self.Search:text("");
        Window:Show();
    end

    self:refresh();
    UI:flush();
end

--- Rebuild everything from the current soft-reserve data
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
            if (Entry.srCount > 0) then
                self.selectedKey = Entry.key;
                break;
            end
        end

        self.selectedKey = self.selectedKey or (self.Entries[1] and self.Entries[1].key);
    end

    self:refreshHeader();
    self:refreshPlayers();
    self:refreshDetails();

    local invitable = #GL.RaidGroups:missing(SoftRes:playerNames());
    self.InviteButton:text(invitable > 0 and ("%s (%d)"):format(L["Invite"], invitable) or L["Invite"]):enabled(invitable > 0);
    self.PostLinkButton:shown(SoftRes:userIsAllowedToPostLink());
    self:refreshPostLinkButton();
    self.BroadcastButton:enabled(SoftRes:userIsAllowedToBroadcast());
    self.BoostedButton:shown(GL.BoostedRolls:enabled() and GL.BoostedRolls:available());
    UI:flush();
end

--- Open the Boosted Rolls window, on the player we're looking at if they have points
---
---@return nil
function Overview:openBoostedRolls()
    local key = self.mode == MODE_PLAYER and self.selectedKey;
    local BoostedOverview = GL.Interface.BoostedRolls.Overview;

    BoostedOverview:draw();
    BoostedOverview.Window:Raise(); -- It may already be open behind this window

    key = key and GL.BoostedRolls:normalizedName(key);
    if (key and GL.BoostedRolls:hasPoints(key)) then
        BoostedOverview:select(key);
    end
end

--- Sharing the link has a cooldown, count it down on the button
---
---@return nil
function Overview:refreshPostLinkButton()
    local remaining = SoftRes:postLinkCooldown();

    if (remaining <= 0) then
        GL:cancelTimer("SoftResPostLinkCooldown");
        self.PostLinkButton:text(L["Share Softres URL"]):enabled(true);

        return;
    end

    self.PostLinkButton:text(("%s (%d)"):format(L["Share Softres URL"], remaining)):enabled(false);

    if (not GL.Timers.SoftResPostLinkCooldown) then
        GL:interval(1, "SoftResPostLinkCooldown", function ()
            self:refreshPostLinkButton();
        end);
    end
end

---@return nil
function Overview:handleHide()
    self.isVisible = false;
    GL.Events:unregister("SoftResOverviewRosterUpdatedListener");
    GL.Events:unregister("SoftResOverviewImportedListener");
    GL.Events:unregister("SoftResOverviewBoostedImportedListener");
    GL.Events:unregister("SoftResOverviewBoostedClearedListener");
    self.Menu:Hide();
    UI:hideTooltip();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
