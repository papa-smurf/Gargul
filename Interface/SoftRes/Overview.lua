local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.SoftRes = GL.Interface.SoftRes or {};

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local SoftRes = GL.SoftRes; ---@type SoftRes
local Session = GL.SoftResSession; ---@type SoftResSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_SoftRes_Window";
local MODE_PLAYER, MODE_HARD, MODE_ITEMS, MODE_CHANGES = "player", "hard", "items", "changes";
local FILTER_ALL, FILTER_MISSING, FILTER_PLUSONE = "all", "missing", "plusone";
---@class SoftResOverview
---@field Window table|nil
---@field PlayerList table|nil
---@field DetailList table|nil
---@field Search table|nil
---@field Entries table[] Everyone in the raid and everyone with soft-reserves, sorted by name
---@field EntryByKey table<string, table>
---@field AddedNames table<string, string> Players added by hand, they aren't on the list until they have an item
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
    AddedNames = {},
    selectedKey = nil,
    mode = MODE_PLAYER,
    filter = FILTER_ALL,
    phrase = "",
};

GL.Interface.SoftRes.Overview = Overview; ---@type SoftResOverview

--[[ HELPERS ]]

---@return number
local function innerWidth()
    return UI:theme().SoftRes.width - UI:theme().Window.inset * 2 - UI:space(UI:theme().Window.padding) * 2;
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

--- When and by whom a player's reserves were changed
---
---@param Change table { by, at, }
---@return string
local function changedText(Change)
    return (L["Changed by %s on %s at %s"]):format(
        GL:formatPlayerName(Change.by),
        date(L["%Y-%m-%d"], Change.at),
        date(L["%H:%M"], Change.at)
    );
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

    local Changes = {};
    for _, Change in ipairs(Session:changes()) do
        Changes[Change.key] = Change;
        ByKey[Change.key] = ByKey[Change.key] or { key = Change.key, inGroup = false, };
    end

    for key in pairs(self.AddedNames) do
        ByKey[key] = ByKey[key] or { key = key, inGroup = false, };
    end

    local Entries = {};
    for key, Entry in pairs(ByKey) do
        Entry.Change = Changes[key];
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

        self.Filters:enabled(mode ~= MODE_ITEMS);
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

--- Rows for the items a player reserved, in the order they reserved them. Items they lost come last
---
---@param Entry table
---@return table[]
function Overview:playerRows(Entry)
    local Rows = {};
    local canEdit = Session:canEdit();
    local Change = Entry.Change or { Added = {}, Removed = {}, };

    for _, idString in ipairs(Entry.ItemOrder) do
        local amount = Entry.Items[idString] or 1;

        table.insert(Rows, {
            itemID = tonumber(idString),
            link = itemLink(idString),
            sub = Entry.ItemNotes[idString],
            badge = amount > 1 and ("%dx"):format(amount) or nil,
            badgeVariant = "sr",
            state = GL:inTable(Change.Added, tonumber(idString)) and "added" or nil,
            action = canEdit and "remove" or nil,
        });
    end

    for _, itemID in ipairs(Change.Removed) do
        table.insert(Rows, {
            itemID = itemID,
            link = itemLink(tostring(itemID)),
            state = "removed",
            action = canEdit and "restore" or nil,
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

--- Rows for everything that was changed in-game, per player
---
---@return table[]
function Overview:changeRows()
    local Rows = {};

    for _, Entry in ipairs(self.Entries) do
        local Change = Entry.Change;

        for _, Group in ipairs(Change and { { Change.Added, "added", }, { Change.Removed, "removed", }, } or {}) do
            for _, itemID in ipairs(Group[1]) do
                table.insert(Rows, {
                    itemID = itemID,
                    link = itemLink(tostring(itemID)),
                    sub = ("|c00%s%s|r  ·  %s"):format(GL:classHexColor(Entry.class), Entry.name, changedText(Change)),
                    state = Group[2],
                    key = Entry.key,
                });
            end
        end
    end

    return Rows;
end

--- Rows for every reserved item and who reserved it, the most wanted first
---
---@return table[]
function Overview:itemRows()
    local Rows, NamesByItem = {}, {};

    -- Items sharing a name count as the same item, so they share a row
    for idString, Names in pairs(SoftRes.MaterializedData.PlayerNamesByItemID or {}) do
        local name = itemName(idString);
        local Item = NamesByItem[name] or { idString = idString, Names = {}, };
        NamesByItem[name] = Item;

        if (tonumber(idString) < tonumber(Item.idString)) then
            Item.idString = idString;
        end

        for _, key in ipairs(Names) do
            table.insert(Item.Names, key);
        end
    end

    for sortKey, Item in pairs(NamesByItem) do
        local idString, Names = Item.idString, Item.Names;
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
    local Window = UI.Window("SoftReserveOverview", GLOBAL_NAME):title(L["Soft-Reserves"]):icon("Interface\\AddOns\\Gargul\\Assets\\Icons\\softres"):width(Style.width);
    Window:scaleSetting("SoftRes.scale");
    Window:onThemeChange(function ()
        self:refresh();
    end);
    self.Window = Window;

    Window:escape();
    Window:onHidden(function ()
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
    self.Title = UI.Text(TitleRow):font("bold"):size("xl"):grow():tooltipWhenCut();
    self.Chips = UI.Row(TitleRow):gap("xs");
    self.LockedChip = UI.Chip(self.Chips):variant("prio"):text(L["Locked"]);
    self.HiddenChip = UI.Chip(self.Chips):text(L["Hidden"]);
    self.IncompleteChip = UI.Chip(self.Chips):variant("prio");
    self.ReservesChip = UI.Chip(self.Chips):variant("sr");
    self.HardChip = UI.Chip(self.Chips):variant("hr");

    self.OpenChip = UI.Chip(self.Chips):variant("success"):text(L["Open"]);

    self.Imported = UI.Text(Header):size("sm"):color("muted");
    self.SheetNote = UI.Text(Header):wrap(true):color("muted");
    self.Progress = UI.ProgressBar(Header);
    self.ProgressText = UI.Text(Header):size("sm"):color("muted");

    self:buildSession(Body);

    --[[
        MAIN: PLAYERS LEFT, DETAILS RIGHT
    ]]
    local Main = UI.Row(Body):gap("md"):align("start");

    local listPadding = UI:theme().List.padding;
    local holderHeight = Style.listRows * Style.rowHeight + listPadding * 2;
    self.holderHeight = holderHeight;

    local Left = UI.Stack(Main):gap("sm"):width(Style.listWidth);
    self.Search = UI.Input(Left, "GargulUI_SoftRes_Search"):search():placeholder(L["Type player name here"]);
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

    self.Filters = UI.Tabs(Left):fill():options({
        { value = FILTER_ALL, text = L["All"], },
        { value = FILTER_MISSING, text = L["Missing"], },
        { value = FILTER_PLUSONE, text = L["+1"], },
    }):onChange(function (_, filter)
        self.filter = filter;
        self:refreshPlayers();
    end);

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
        end)
        :rowTooltip(function (Row, Entry)
            if (Entry.Change) then
                UI:showTooltip(Row, { L["Changed in-game"], changedText(Entry.Change), });
            end
        end);
    self.PlayerList:SetPoint("TOPLEFT", PlayerHolder, "TOPLEFT");
    self.PlayerList:SetPoint("TOPRIGHT", PlayerHolder, "TOPRIGHT");

    local Right = UI.Stack(Main):gap("sm"):grow(true, 0);

    self.Tabs = UI.Tabs(Right):fill():options({
        { value = MODE_PLAYER, text = L["Player"], },
        { value = MODE_HARD, text = L["Hard-reserves"], },
        { value = MODE_ITEMS, text = L["Items"], },
        { value = MODE_CHANGES, text = L["Changes"], },
    }):onChange(function (_, mode)
        self:setMode(mode);
    end);

    local DetailsHeader = UI.Row(Right):gap("sm");
    self.DetailTitle = UI.Text(DetailsHeader):font("bold"):size("lg"):grow():tooltipWhenCut();
    self.DetailChips = UI.Row(DetailsHeader):gap("xs");
    self.LimitChip = UI.Chip(self.DetailChips):variant("prio");
    self.PlusOneChip = UI.Chip(self.DetailChips):variant("prio");
    self.BoostedChip = UI.Chip(self.DetailChips):variant("tmb");

    self.DetailNote = UI.Text(Right):wrap(true):color("muted");

    local DetailHolder = CreateFrame("Frame", nil, Right);
    UI:adopt(DetailHolder, Right):height(holderHeight);
    self.DetailHolder = DetailHolder;
    self.DetailList = UI.List(DetailHolder)
        :rowHeight(UI:theme().List.itemRowHeight)
        :maxRows(math.floor((holderHeight - listPadding * 2) / UI:theme().List.itemRowHeight))
        :rowBuilder(function (Row)
            self:buildDetailRow(Row);
        end)
        :rowFiller(function (Row, Item)
            self:fillDetailRow(Row, Item);
        end)
        :onRowClick(function (_, Item)
            HandleModifiedItemClick(Item.link);
        end)
        :rowTooltip(function (Row, Item)
            UI:plainItemTooltip(Row, Item.link);
        end);
    self.DetailList:SetPoint("TOPLEFT", DetailHolder, "TOPLEFT");
    self.DetailList:SetPoint("TOPRIGHT", DetailHolder, "TOPRIGHT");

    self.ItemInput = UI.Input(Right):placeholder(L["Add an item: name, ID or shift-click"]);
    self.ItemPicker = GL.Interface.ItemPicker:attach(self.ItemInput, {
        autoSelect = true,
        requireFocus = true,
        onSelect = function (itemID)
            self:addItem(itemID);
        end,
    });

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

--- The warning about in-game changes, and everything that has to do with a session
---
---@param Body table
---@return nil
function Overview:buildSession(Body)
    self.Warning = UI.Card(Body):variant("danger"):padding("md", "lg"):gap("md");
    self.WarningText = UI.Text(self.Warning):font("bold"):color("danger"):grow():wrap(true);
    UI.Button(self.Warning):text(L["Show changes"]):onClick(function ()
        self:setMode(MODE_CHANGES);
    end);

    self.SessionBar = UI.Card(Body):padding("md", "lg"):gap("sm");
    self.SessionText = UI.Text(self.SessionBar):grow():wrap(true);

    self.ReserveButton = UI.Button(self.SessionBar):text(L["My reserves"]):onClick(function ()
        GL.Interface.SoftRes.Reserve:open();
    end);
    self.TakeOverButton = UI.Button(self.SessionBar):text(L["Take over"]):onClick(function ()
        self:askTakeOver();
    end):tooltip(L["Everyone keeps what they reserved, players send their reserves to you from now on"]);
    self.ImportButton = UI.Button(self.SessionBar):text(L["Import"]):onClick(function ()
        self:close();
        GL.Interface.SoftRes.Importer:draw();
    end):tooltip(L["Ends this session: import other soft-reserves or start a new session"]);

    -- Unlocking asks for the rules too: the timer is over, and they may be why it's opened again
    local changeRules = function ()
        GL.Interface.SoftRes.StartSession:open();
    end;
    self.RulesButton = UI.Button(self.SessionBar):text(L["Change rules"]):onClick(changeRules);
    self.UnlockButton = UI.Button(self.SessionBar):text(L["Unlock"]):onClick(changeRules);
    self.LockButton = UI.Button(self.SessionBar):text(L["Lock"]):variant("primary"):onClick(function ()
        Session:lock();
    end):tooltip(L["Players can't change their reserves anymore"]);
    self.StartButton = UI.Button(self.SessionBar):text(L["Start session"]):onClick(function ()
        GL.Interface.SoftRes.StartSession:open();
    end);
end

--- Run someone else's session from now on, after a confirmation
---
---@param callback? function Called once it's ours
---@return nil
function Overview:askTakeOver(callback)
    local Asked = Session:current();
    local id, host = Asked.id, Asked.host;

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Run this session from now on instead of %s?"]):format(GL:formatPlayerName(host, { colorize = true, })),
        OnYes = function ()
            local State = Session:current();

            -- It can be over by now, or someone else has it
            if (not State or State.id ~= id or State.host ~= host or not Session:takeOver()) then
                return;
            end

            if (callback) then
                callback();
            end

            if (Session:isOpen()) then
                GL.ItemDataManager:offerScan();
            end
        end,
    });
end

--- The "..." menu in the title bar
---
---@param Window table
---@return nil
function Overview:buildMenu(Window)
    local Menu = UI.Menu();

    Menu:item(L["Add player"], function ()
        self:addPlayer();
    end);
    Menu:item(L["Export as CSV"], function ()
        Session:exportCSV();
    end);
    Menu:divider();

    -- Every soft-reserve setting lives here, there's no need to go through /gl
    for _, Definition in ipairs({
        { L["Show Softres data on tooltips"], "SoftRes.enableTooltips", L["Show Softres data on tooltips"], },
        { L["Show players in group only"], "SoftRes.hideInfoOfPeopleNotInGroup", L["When in a group you only see players who are there with you on item tooltips and dropped loot announcements"], },
        { L["Announce details of dropped loot"], "SoftRes.announceInfoInChat", L["Softres details of dropped loot are also announced in chat"], },
        { L["Announce details when rolling out loot"], "SoftRes.announceInfoWhenRolling", L["Softres details will also be included whenever you roll out an item"], },
        {
            L["Whisper command"],
            "SoftRes.enableWhisperCommand",
            L["Players can whisper !sr to you to check their soft-reserves, or to reserve items while a session is open"],
        },
        { L["Fix character names"], "SoftRes.fixPlayerNames", L["Players tend to misspell their character names on soft-res. Gargul will attempt to fix those when importing soft-reserves"], },
    }) do
        local label, setting, description = unpack(Definition);

        Menu:check(label, function ()
            return GL.Settings:get(setting) and true or false;
        end, function (checked)
            GL.Settings:set(setting, checked);
        end):tooltip(description);
    end

    Menu:divider();

    Menu:windowScale(self.Window);

    Window:menu(Menu);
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

    local mark = Entry.Change and ("|c%s*|r"):format(UI:hex(UI:color("danger"))) or "";

    Row.Name:text(Entry.name .. mark):color(UI:classColor(Entry.class));
    Row.Name:SetAlpha(reserved and 1 or UI:theme().List.emptyAlpha);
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

    self.Filters:value(self.filter);

    self.PlayerList:minHeight(#Filtered == 0 and self.holderHeight or 0);
    self.PlayerList:items(Filtered);
    self.PlayerList:emptyText(#self.Entries == 0 and L["Nothing has been reserved yet"] or L["No players match your filter"]);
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

    Row.Icon = UI.ItemIcon(Row):size(UI:theme().List.itemIconSize, UI:theme().List.itemIconSize);
    Row.Icon:SetPoint("LEFT", Row, "LEFT", 8, 0);
    Row.Chips = UI.Row(Row):gap("xxs");
    Row.Chips:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.State = UI.Chip(Row.Chips);
    Row.Badge = UI.Chip(Row.Chips);
    Row.Action = UI.Button(Row.Chips):variant("ghost"):size(Style.buttonSize, Style.buttonSize):onClick(function ()
        if (Row.Item.action == "restore") then
            self:addItem(Row.Item.itemID);
        else
            self:removeItem(Row.Item.itemID);
        end
    end);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.itemNoteSize):color("muted");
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
    Row.State:text(Item.state == "added" and L["Added"] or L["Removed"]):variant(Item.state == "added" and "success" or "danger"):shown(Item.state ~= nil);
    Row.Action:glyph(Item.action == "restore" and "undo" or "close"):shown(Item.action ~= nil);
    Row.Action:tooltip(Item.action == "restore" and L["Put this item back"] or L["Remove this item"]);
    Row.Icon:SetAlpha(Item.state == "removed" and UI:theme().List.emptyAlpha or 1);
    Row.Name:SetAlpha(Item.state == "removed" and UI:theme().List.emptyAlpha or 1);

    UI:placeLines(Row, hasSub, { After = Row.Icon, Before = Row.Chips, });
end

---@return nil
function Overview:refreshDetails()
    local Entry = self.EntryByKey[self.selectedKey];
    local Rows, emptyText;
    local hasHardReserves = self:hardReserveCount() > 0;
    local changes = #Session:changes();

    if ((self.mode == MODE_HARD and not hasHardReserves) or (self.mode == MODE_CHANGES and changes == 0)) then
        self.mode = MODE_PLAYER;
    end

    self.Tabs:value(self.mode);
    self.Tabs:tab(MODE_HARD):shown(hasHardReserves);
    self.Tabs:tab(MODE_CHANGES):text(("%s (%d)"):format(L["Changes"], changes)):shown(changes > 0);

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
    elseif (self.mode == MODE_CHANGES) then
        Header:text(L["Changed in-game"]):color("danger");
        Rows = self:changeRows();
    elseif (Entry) then
        Header:text(Entry.name):color(UI:classColor(Entry.class));
        Rows = self:playerRows(Entry);
        emptyText = L["This player did not reserve anything!"];
        note = Entry.note;

        if (Entry.Change) then
            note = strtrim(("|c%s%s|r\n%s"):format(UI:hex(UI:color("danger")), changedText(Entry.Change), note));
        end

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

    -- Three lines at most, measured here because the list gets what's left
    self.DetailNote:width(width):text(note);
    local noteHeight = math.min(self.DetailNote:wrappedHeight(), self.DetailNote.lineHeight * 3);
    self.DetailNote:height(noteHeight):shown(not GL:empty(note));

    -- The note takes space from the list so the window never grows taller than the player column
    local holderHeight = self.holderHeight;
    if (not GL:empty(note)) then
        holderHeight = holderHeight - noteHeight - UI:space("sm");
    end

    -- And so does the item input
    local canAddItems = self.mode == MODE_PLAYER and Entry ~= nil and Session:canEdit();
    self.ItemInput:shown(canAddItems);
    if (canAddItems) then
        holderHeight = holderHeight - select(2, self.ItemInput:naturalSize()) - UI:space("sm");
    end

    local listPadding = UI:theme().List.padding;
    self.DetailHolder:height(holderHeight);
    self.DetailList:maxRows(math.floor((holderHeight - listPadding * 2) / UI:theme().List.itemRowHeight));
    self.DetailList:minHeight(#Rows == 0 and holderHeight or 0);
    self.DetailList:items(Rows);
    self.DetailList:shown(true);
    self.DetailList:emptyText(emptyText or L["No items are hard-reserved"]);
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
    self.HiddenChip:shown(Session:isMarkedHidden());
    self.OpenChip:shown(Session:canReserve());
    local incomplete = 0;
    for _, Entry in ipairs(self.Entries) do
        if (Entry.srCount > 0 and Entry.srCount < Entry.limit) then
            incomplete = incomplete + 1;
        end
    end

    self.IncompleteChip:text((L["Incomplete: %s"]):format(incomplete)):shown(incomplete > 0);
    self.ReservesChip:text((L["Reserves: %s"]):format(totalReserves));
    self.HardChip:text((L["Hard-reserves: %s"]):format(hardReserves)):shown(hardReserves > 0);

    self.Imported:text(UI:importedText(importedAt, updatedAt > 0 and updatedAt or nil)):shown(not MetaData.inGame);

    local State = Session:current();
    local note = State and not GL:empty(State.note) and State.note or MetaData.note or "";
    self.SheetNote:text(note):shown(not GL:empty(note));

    self.Progress:value(totalPlayers > 0 and reservedPlayers / totalPlayers or 0):tone("fill");
    self.ProgressText:text((L["%s of %s players reserved"]):format(reservedPlayers, totalPlayers));
end

--- The warning about changes and the session bar
---
---@return nil
function Overview:refreshSession()
    local State = Session:current();
    local isHost = Session:isHost();
    local canStart = not State and Session:canEdit();
    local changes = #Session:changes();

    self.Warning:shown(changes > 0);
    self.WarningText:text((DB:get("SoftRes.MetaData.inGame")
        and L["Changed after the session was locked, for %s players"]
        or L["Changed in-game after the import, for %s players"]):format(changes));

    self.SessionBar:shown(State ~= nil or canStart);
    self.ReserveButton:shown(Session:canReserve());
    self.RulesButton:shown(State ~= nil and isHost and not State.locked);
    self.LockButton:shown(State ~= nil and isHost and not State.locked);
    self.UnlockButton:shown(State ~= nil and isHost and State.locked);
    self.TakeOverButton:shown(Session:canTakeOver());
    self.ImportButton:shown(Session:canReplace());
    self.StartButton:shown(canStart);
    self:refreshSessionText();
end

--- The state of the session, counts down while it has a timer
---
---@return nil
function Overview:refreshSessionText()
    local State = Session:current();
    local secondsLeft = Session:canReserve() and Session:secondsLeft() or 0;

    self.SessionText:text(State
        and ("%s\n%s"):format(Session:stateText(), (L["Host: %s"]):format(GL:formatPlayerName(State.host, { colorize = true, })))
        or L["Players can change their own reserves during a session"]);

    if (secondsLeft <= 0 or not self.isVisible) then
        GL:cancelTimer("SoftResOverviewSession");
    elseif (not GL.Timers.SoftResOverviewSession) then
        GL:interval(1, "SoftResOverviewSession", function ()
            self:refreshSessionText();
        end);
    end
end

--[[ EDITING ]]

--- Change the selected player's reserves, everyone gets to hear about it
---
---@param Items number[]
---@return nil
function Overview:saveItems(Items)
    local Entry = self.EntryByKey[self.selectedKey];
    if (not Entry) then
        return;
    end

    local success, Reason = Session:edit(Entry.name, Items);
    if (not success) then
        GL:warning(Session:reasonText(Reason));
    end
end

---@param itemID number
---@return nil
function Overview:addItem(itemID)
    local Items = GL:cloneTable(Session:itemsOf(self.selectedKey or ""));

    table.insert(Items, itemID);
    self:saveItems(Items);
end

--- Only one when it's reserved more than once
---
---@param itemID number
---@return nil
function Overview:removeItem(itemID)
    local Items = GL:cloneTable(Session:itemsOf(self.selectedKey or ""));

    for index = #Items, 1, -1 do
        if (Items[index] == itemID) then
            table.remove(Items, index);
            break;
        end
    end

    self:saveItems(Items);
end

--- Someone who isn't in the group, they stay listed once they have an item
---
---@return nil
function Overview:addPlayer()
    if (not Session:canEdit()) then
        local State = Session:current();

        GL:warning(State and SoftRes:userIsAllowedToBroadcast()
            and (L["Only %s can change reserves during this session"]):format(GL:formatPlayerName(State.host))
            or L["You need to be the master looter or have an assist / lead role!"]);
        return;
    end

    GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
        question = L["Type the name of the player to add"],
        focus = true,
        OnYes = function (name)
            name = GL:formatPlayerName(strtrim(name or ""));

            if (name == "") then
                return;
            end

            local key = GL:playerNameKey(name);
            self.AddedNames[key] = name;
            self.filter = FILTER_ALL;
            self:buildEntries();
            self:select(key);
            self:refresh();
        end,
    });
end

--[[ PUBLIC ]]

--- Show the overview with everything that was changed in-game
---
---@return nil
function Overview:openChanges()
    if (not SoftRes:available()) then
        return;
    end

    Session:withLinks(Session:itemIDs(), function ()
        if (not SoftRes:available()) then
            return;
        end

        self:draw();
        self:setMode(#Session:changes() > 0 and MODE_CHANGES or MODE_PLAYER);
        UI:flush();
    end);
end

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

    -- Imports (e.g. a broadcast) and in-game changes can replace the data while we're open
    for listener, event in pairs({
        SoftResOverviewImportedListener = "GL.SOFTRES_IMPORTED",
        SoftResOverviewChangedListener = "GL.SOFTRES_CHANGED",
    }) do
        GL.Events:register(listener, event, function ()
            Session:withLinks(Session:itemIDs(), function ()
                if (self.isVisible) then
                    self:refresh();
                end
            end);
        end);
    end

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
    self:refreshSession();
    self:refreshPlayers();
    self:refreshDetails();

    local invitable = #GL.RaidGroups:missing(SoftRes:playerNames());
    self.InviteButton:text(invitable > 0 and ("%s (%d)"):format(L["Invite"], invitable) or L["Invite"]):enabled(invitable > 0);
    self.PostLinkButton:shown(SoftRes:userIsAllowedToPostLink());
    self:refreshPostLinkButton();
    self.BroadcastButton:enabled(SoftRes:userIsAllowedToBroadcast() and not DB:get("SoftRes.MetaData.partial"));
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
    GL.Events:unregister("SoftResOverviewChangedListener");
    GL:cancelTimer("SoftResOverviewSession");
    self.ItemPicker:release();
    self.AddedNames = {};
    GL.Events:unregister("SoftResOverviewBoostedImportedListener");
    GL.Events:unregister("SoftResOverviewBoostedClearedListener");
    UI:hideTooltip();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
