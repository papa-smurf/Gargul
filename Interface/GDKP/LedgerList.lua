local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local Settings = GL.Settings; ---@type Settings
local GDKPAuction = GL.GDKP.Auction; ---@type GDKPAuction
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPLedger_Window";
local SCALE_STEP = .05;

-- Scaled text can come out slightly wider than measured, without some slack it ends in an ellipsis
local TEXT_SLACK = 1.06;
local LEGEND_EXAMPLE = 50;
local REFRESH_EVENTS = {
    { "GDKPLedgerAuctionChangedListener", "GL.GDKP_AUCTION_CHANGED", },
    { "GDKPLedgerSessionChangedListener", "GL.GDKP_SESSION_CHANGED", },
    { "GDKPLedgerSessionLockedListener", "GL.GDKP_SESSION_LOCKED", },
    { "GDKPLedgerSessionUnlockedListener", "GL.GDKP_SESSION_UNLOCKED", },
    { "GDKPLedgerCutsImportedListener", "GL.GDKP_CUTS_IMPORTED", },
    { "GDKPLedgerCutMailedListener", "GL.GDKP_CUT_MAILED", },
    { "GDKPLedgerGoldTradedListener", "GL.GDKP_GOLD_TRADED", },
    { "GDKPLedgerGoldMailedListener", "GL.GDKP_GOLD_MAILED", },
    { "GDKPLedgerGoldTradeCreatedListener", "GL.GDKP_GOLD_TRADE_CREATED", },
    { "GDKPLedgerGoldTradeDeletedListener", "GL.GDKP_GOLD_TRADE_DELETED", },
    { "GDKPLedgerGoldTradeRestoredListener", "GL.GDKP_GOLD_TRADE_RESTORED", },
};

--- Everything about a session on one screen: every player's balance next to every sale, made for screenshots.
--- The tables are scaled down until everything fits, and split into pages when even the smallest scale is too big.
---
---@class GDKPLedgerList
---@field Window table|nil
---@field sessionID string|nil
---@field Players table|nil The players table: Columns, Head and Entries
---@field Sales table|nil The sales table: Columns, Head and Entries
local LedgerList = {
    isVisible = false,
    openedViaOverview = false,
    page = 1,
    sessionID = nil,
    Window = nil,
    Players = nil,
    Sales = nil,
    Blocks = {},
    Legend = {},
};

GL.Interface.GDKP.LedgerList = LedgerList; ---@type GDKPLedgerList

--[[ HELPERS ]]

---@return GDKPOverview
local function GDKPOverview()
    return GL.Interface.GDKP.Overview;
end

---@param gold number
---@return string
local function money(gold)
    return ("%s%s"):format(GL:round(gold, 4), L["g"]);
end

--- A dash instead of a zero, so the amounts that matter stand out
---
---@param gold number
---@return table
local function amountCell(gold)
    if (gold == 0) then
        return { text = "-", color = "dim", };
    end

    return { text = money(gold), color = "text", };
end

--- Positive means you owe the player, negative means the player owes you
---
---@param gold number
---@return table
local function balanceCell(gold)
    local Style = UI:theme().GDKP;

    if (gold > 0) then
        return { text = "+" .. money(gold), color = Style.owed, };
    elseif (gold < 0) then
        return { text = "-" .. money(-gold), color = Style.owes, };
    end

    return { text = money(0), color = Style.settled, };
end

--- An item link in its own color, but without the brackets
---
---@param itemLink string
---@return string
local function itemName(itemLink)
    return (gsub(itemLink, "|H.-|h%[(.-)%]|h", "%1"));
end

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function LedgerList:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = CreateFrame("Frame", GLOBAL_NAME, UIParent);
    self.Window = Window;

    Window:Hide();
    Window:SetAllPoints(UIParent);
    Window:SetFrameStrata("FULLSCREEN_DIALOG");
    Window:EnableMouse(true);
    Window:EnableMouseWheel(true);
    Window:SetScript("OnMouseWheel", function (_, delta)
        self:changePage(-delta);
    end);
    Window:SetScript("OnSizeChanged", function ()
        self:queueRefresh();
    end);
    Window:SetScript("OnHide", function ()
        self:handleHide();
    end);
    table.insert(UISpecialFrames, GLOBAL_NAME);

    Window.Fill = Window:CreateTexture(nil, "BACKGROUND");
    Window.Fill:SetAllPoints();

    UI:adopt(Window, UIParent);
    Window.applyStyle = function (_, Theme)
        Window.Fill:SetColorTexture(unpack(Theme.GDKP.boardFill));

        -- Sizes, fonts and colors of the tables come from the theme as well
        self:queueRefresh();
    end;
    Window:restyle();

    -- Never shown, only measures texts
    self.Ruler = Window:CreateFontString(nil, "OVERLAY");
    self.Ruler:Hide();

    self:buildHeader(Window);

    self.Body = CreateFrame("Frame", nil, Window);
    self.Empty = UI.Text(Window):color("muted"):text(L["No players or sales in this session yet"]);
    self.Empty:SetPoint("CENTER");

    self:buildFooter(Window);

    return Window;
end

---@param Window table
---@return nil
function LedgerList:buildHeader(Window)
    local Header = UI.Row(Window):gap("xl");
    Header:point("TOPLEFT", "xl", "-xl");
    self.Header = Header;

    local Info = UI.Stack(Header):gap("xs"):grow();
    local TitleRow = UI.Row(Info):gap("sm");
    self.Title = UI.Text(TitleRow):font("bold"):size("xl");
    self.LockedChip = UI.Chip(TitleRow):variant("prio"):text(L["Locked"]);
    self.Meta = UI.Text(Info):size("sm"):color("muted");

    self.Pager = UI.Row(Header):gap("sm");
    self.PreviousButton = UI.Button(self.Pager):text(L["<"]):onClick(function ()
        self:changePage(-1);
    end);
    self.PageLabel = UI.Text(self.Pager):color("muted");
    self.NextButton = UI.Button(self.Pager):text(L[">"]):onClick(function ()
        self:changePage(1);
    end);

    local Cuts = GL.Interface.GDKP.Distribute.Overview;
    self.PotStat = Cuts:stat(Header, L["Pot"]);
    self.ManagementStat = Cuts:stat(Header, "");
    self.DistributeStat = Cuts:stat(Header, L["To distribute"]);
    self.DistributeStat.Value:color("accent");

    UI.Button(Header):variant("ghost"):glyph("close"):size(22, 22):alignSelf("start"):onClick(function ()
        self:close();
    end);
end

--- What the columns and balance colors mean, from the raiders' point of view: they're the ones reading the screenshot
---
---@param Window table
---@return nil
function LedgerList:buildFooter(Window)
    local Footer = UI.Row(Window):gap("xl"):wrap();
    Footer:point("BOTTOMLEFT", "xl", "xl");
    self.Footer = Footer;

    for _, key in ipairs({ "paid", "given", "mailed", "owes", "owed", "settled", "unlocked", "version", }) do
        self.Legend[key] = UI.Text(Footer):size("sm"):color("muted");
    end
end

--[[ DATA ]]

--- Everyone with a cut, plus everyone who bought something or traded gold (they may have left the raid since)
---
---@param Session table
---@return table[]
function LedgerList:playerEntries(Session)
    local Details = GL:tableGet(Session, "Pot.DistributionDetails", {});
    local Cuts = GL:tableGet(Session, "Pot.Cuts", {});
    local Listed, Candidates, Classes = {}, {}, {};

    for guid in pairs(Cuts) do
        if (Details[guid]) then
            Listed[guid] = true;
            Candidates[guid] = true;
        end
    end

    for guid in pairs(Session.GoldLedger or {}) do
        Candidates[guid] = true;
    end

    for _, Auction in pairs(Session.Auctions or {}) do
        local guid = Auction.price and GL:tableGet(Auction, "Winner.guid");

        if (guid) then
            Candidates[guid] = true;
            Classes[guid] = Auction.Winner.class;
        end
    end

    local Players = {};
    for guid in pairs(Candidates) do
        local _, received, traded, mailed = GDKPSession:goldTradedWithPlayer(guid, Session.ID);
        local Player = {
            guid = guid,
            class = Classes[guid] or GL.Player:classByName(guid, false),
            spent = GDKPSession:goldSpentByPlayer(guid, Session.ID),
            paid = (received or 0) / 10000,
            cut = tonumber(Cuts[guid]) or 0,
            given = (traded or 0) / 10000,
            mailed = (mailed or 0) / 10000,
            balance = (GDKPSession:copperOwedToPlayer(guid, Session.ID) or 0) / 10000,
        };

        for _, key in ipairs({ "spent", "paid", "cut", "given", "mailed", "balance", }) do
            Player.isActive = Player.isActive or Player[key] ~= 0;
        end

        if (Listed[guid] or Player.isActive) then
            table.insert(Players, Player);
        end
    end

    -- Players without any gold to their name go last
    table.sort(Players, function (a, b)
        if (a.isActive ~= b.isActive) then
            return a.isActive == true;
        end

        return a.guid < b.guid;
    end);

    return Players;
end

---@param Session table
---@return table
function LedgerList:playersTable(Session)
    local Style = UI:theme().GDKP;
    local Table = {
        Columns = { { key = "name", label = L["Player"], maxWidth = Style.boardNameWidth, }, },
        Entries = {},
    };
    local Players = self:playerEntries(Session);

    for _, Column in ipairs({
        { key = "spent", label = L["Spent"], isOptional = true, },
        { key = "paid", label = L["Paid"], isOptional = true, },
        { key = "cut", label = L["Cut"], },
        { key = "given", label = L["Given"], isOptional = true, },
        { key = "mailed", label = L["Mailed"], isOptional = true, },
        { key = "balance", label = L["Balance"], font = "bold", },
    }) do
        local isUsed = not Column.isOptional;

        for _, Player in ipairs(Players) do
            isUsed = isUsed or Player[Column.key] ~= 0;
        end

        -- A column without a single amount only takes up room
        if (isUsed) then
            Column.justify = "RIGHT";
            table.insert(Table.Columns, Column);
            Table[Column.key] = true;
        end
    end

    for _, Player in ipairs(Players) do
        table.insert(Table.Entries, {
            name = { text = GDKPOverview():playerName(Player.guid, Player.class), },
            spent = amountCell(Player.spent),
            paid = amountCell(Player.paid),
            cut = amountCell(Player.cut),
            given = amountCell(Player.given),
            mailed = amountCell(Player.mailed),
            balance = balanceCell(Player.balance),
        });
    end

    return self:measureTable(Table);
end

--- Every sale and pot adjustment, oldest first
---
---@param Session table
---@return table
function LedgerList:salesTable(Session)
    local Style = UI:theme().GDKP;
    local Auctions, Names = {}, {};
    local Table = {
        Columns = {
            { key = "item", label = L["Item"], hasIcon = true, minWidth = Style.boardItemMinWidth, maxWidth = Style.boardItemMaxWidth, },
            { key = "winner", label = L["Player"], maxWidth = Style.boardNameWidth, },
            { key = "price", label = L["Price"], font = "bold", justify = "RIGHT", },
        },
        Entries = {},
    };

    -- Deleted entries have no price
    for _, Auction in pairs(Session.Auctions or {}) do
        if (type(Auction) == "table"
            and type(Auction.Winner) == "table"
            and tonumber(Auction.itemID)
            and tonumber(Auction.price)
        ) then
            table.insert(Auctions, Auction);
        end
    end

    table.sort(Auctions, function (a, b)
        return (tonumber(a.createdAt) or 0) < (tonumber(b.createdAt) or 0);
    end);

    for _, Auction in ipairs(Auctions) do
        local Winner = Auction.Winner;
        local price = tonumber(Auction.price);
        local winner = tostring(Winner.name);
        local Entry = {};

        -- Looking up a name goes through the whole group, once per winner is enough
        Names[winner] = Names[winner] or GDKPOverview():playerName(Winner.name, Winner.class);
        Entry.winner = { text = Names[winner], };

        if (GDKPAuction:concernsManualAdjustment(Auction)) then
            Entry.icon = GDKPOverview().potIcon;
            Entry.item = { text = GL:empty(Auction.note) and L["Pot adjustment"] or Auction.note, color = "muted", };
            Entry.price = {
                text = ("%s%s"):format(price < 0 and "-" or "+", money(math.abs(price))),
                color = price < 0 and Style.removed or Style.added,
            };
        else
            Entry.icon = UI:itemIcon(Auction.itemLink or Auction.itemID);
            Entry.itemLink = Auction.itemLink;
            Entry.item = { text = Auction.itemLink and itemName(Auction.itemLink) or ("item:%s"):format(Auction.itemID), };
            Entry.price = { text = money(price), color = Style.price, };
        end

        table.insert(Table.Entries, Entry);
    end

    return self:measureTable(Table);
end

--- Make every column as wide as its widest text, within its limits
---
---@param Table table
---@return table
function LedgerList:measureTable(Table)
    local Style = UI:theme().GDKP;
    local Ruler = self.Ruler;
    local measure = Ruler.GetUnboundedStringWidth or Ruler.GetStringWidth;

    Table.Head = {};
    Table.width = (Style.boardInset + Style.boardPadding) * 2 + (#Table.Columns - 1) * Style.boardCellGap;

    for _, Column in ipairs(Table.Columns) do
        Table.Head[Column.key] = { text = Column.label, color = "muted", };

        UI:applyFont(Ruler, "regular", Style.boardHeadSize);
        Ruler:SetText(Column.label);
        local widest = measure(Ruler);

        UI:applyFont(Ruler, Column.font or "regular", Style.boardTextSize);
        for _, Entry in ipairs(Table.Entries) do
            Ruler:SetText(Entry[Column.key].text);
            widest = math.max(widest, measure(Ruler));
        end

        widest = math.ceil(widest * TEXT_SLACK);
        Column.fullWidth = math.min(widest, Column.maxWidth or widest);
        Column.width = math.min(Column.fullWidth, Column.minWidth or Column.fullWidth);
        Table.width = Table.width + Column.width + (Column.hasIcon and Style.boardIconSize + Style.boardIconGap or 0);
    end

    return Table;
end

--[[ FITTING EVERYTHING ON THE SCREEN ]]

--- The smallest scale we can still read, that depends on how many pixels a letter gets
---
---@return number
function LedgerList:minimumScale()
    local Theme = UI:theme();
    local Style = Theme.GDKP;
    local pixels = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize()) or 0;

    if (pixels <= 0) then
        return Style.boardMinScale;
    end

    local textPixels = Theme.size[Style.boardTextSize] * pixels / UIParent:GetHeight();

    return math.min(1, math.max(Style.boardMinScale, Style.boardMinTextPixels / textPixels));
end

--- Divide the width between the players and the sales so we need as few pages as possible
---
---@param scale number
---@param width number
---@param height number
---@return table { scale, rows, playerColumns, salesColumns, pages, fits }
function LedgerList:arrangeAt(scale, width, height)
    local Style = UI:theme().GDKP;
    local gap = UI:space("lg");
    local room = width / scale + gap;
    local rows = math.max(1, math.floor((height / scale - Style.boardInset * 2 - Style.boardHeadHeight) / Style.boardRowHeight));
    local playersNeeded = math.ceil(#self.Players.Entries / rows);
    local salesNeeded = math.ceil(#self.Sales.Entries / rows);
    local playerWidth, salesWidth = self.Players.width + gap, self.Sales.width + gap;
    local Best;

    for playerColumns = math.min(1, playersNeeded), playersNeeded do
        local salesColumns = math.floor((room - playerColumns * playerWidth) / salesWidth);
        salesColumns = math.min(salesNeeded, math.max(1, salesColumns));

        local Option = {
            scale = scale,
            rows = rows,
            playerColumns = playerColumns,
            salesColumns = salesColumns,
            pages = math.max(
                1,
                playerColumns > 0 and math.ceil(playersNeeded / playerColumns) or 0,
                salesColumns > 0 and math.ceil(salesNeeded / salesColumns) or 0
            ),
            fits = playerColumns * playerWidth + salesColumns * salesWidth <= room,
        };

        if (not Best or (Option.fits and (not Best.fits or Option.pages < Best.pages))) then
            Best = Option;
        end
    end

    return Best;
end

--- The biggest scale that shows everything at once, or as few pages as possible at the smallest one
---
---@param width number
---@param height number
---@return table
function LedgerList:arrange(width, height)
    local minimum = self:minimumScale();
    local scale = UI:theme().GDKP.boardMaxScale;

    while (true) do
        local Arrangement = self:arrangeAt(scale, width, height);

        if ((Arrangement.fits and Arrangement.pages == 1) or scale <= minimum) then
            return Arrangement;
        end

        scale = math.max(minimum, scale - SCALE_STEP);
    end
end

--[[ DRAWING ]]

--- Rows are plain textures and font strings, there can be hundreds of them
---
---@param Block table
---@return table
function LedgerList:buildRow(Block)
    local Row = CreateFrame("Button", nil, Block);

    Row.Cells = {};
    Row.Stripe = Row:CreateTexture(nil, "BACKGROUND");
    Row.Stripe:SetAllPoints();

    -- Not on the HIGHLIGHT layer, that one covers the texts
    Row.Hover = Row:CreateTexture(nil, "BACKGROUND", nil, 1);
    Row.Hover:SetAllPoints();
    Row.Hover:Hide();

    Row.Icon = Row:CreateTexture(nil, "ARTWORK");
    Row.Icon:SetTexCoord(.07, .93, .07, .93);

    Row:SetScript("OnEnter", function ()
        Row.Hover:Show();
        UI:plainItemTooltip(Row, Row.itemLink);
    end);
    Row:SetScript("OnLeave", function ()
        Row.Hover:Hide();
        UI:hideTooltip(Row);
    end);
    Row:SetScript("OnHide", function ()
        Row.Hover:Hide();
    end);
    Row:SetScript("OnClick", function ()
        if (Row.itemLink and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP"))) then
            HandleModifiedItemClick(Row.itemLink);
        end
    end);

    return Row;
end

---@param Row table
---@param Table table
---@param Entry table
---@param sizeKey string
---@return nil
function LedgerList:fillRow(Row, Table, Entry, sizeKey)
    local Style = UI:theme().GDKP;
    local x = Style.boardPadding;

    Row.itemLink = Entry.itemLink;
    Row.Icon:SetShown(Entry.icon ~= nil);

    for index, Column in ipairs(Table.Columns) do
        local Cell = Row.Cells[index];
        local Content = Entry[Column.key];

        if (not Cell) then
            Cell = Row:CreateFontString(nil, "OVERLAY");
            Cell:SetWordWrap(false);
            Row.Cells[index] = Cell;
        end

        if (Column.hasIcon) then
            Row.Icon:SetTexture(Entry.icon);
            Row.Icon:SetSize(Style.boardIconSize, Style.boardIconSize);
            Row.Icon:SetPoint("LEFT", Row, "LEFT", x, 0);
            x = x + Style.boardIconSize + Style.boardIconGap;
        end

        UI:applyFont(Cell, sizeKey == Style.boardTextSize and Column.font or "regular", sizeKey);
        Cell:SetTextColor(unpack(UI:color(Content.color)));
        Cell:SetJustifyH(Column.justify or "LEFT");
        Cell:ClearAllPoints();
        Cell:SetPoint("LEFT", Row, "LEFT", x, 0);
        Cell:SetWidth(Column.width + (Column.growth or 0));
        Cell:SetText(Content.text);
        Cell:Show();

        x = x + Column.width + (Column.growth or 0) + Style.boardCellGap;
    end

    for index = #Table.Columns + 1, #Row.Cells do
        Row.Cells[index]:Hide();
    end
end

--- Draw one column of rows with its own column titles
---
---@param index number
---@param Table table
---@param offset number The number of entries to skip
---@param rows number
---@param x number
---@param width number
---@return nil
function LedgerList:drawBlock(index, Table, offset, rows, x, width)
    local Style, ListStyle = UI:theme().GDKP, UI:theme().List;
    local Block = self.Blocks[index];

    if (not Block) then
        Block = CreateFrame("Frame", nil, self.Body);
        Block.Surface = UI:surface(Block, ListStyle.radius);
        Block.Rows = {};
        self.Blocks[index] = Block;
    end

    local count = math.min(rows, #Table.Entries - offset);
    local inset = Style.boardInset;

    Block.Surface:shape(ListStyle.radius, ListStyle.texture);
    Block.Surface:colors(ListStyle.fill, ListStyle.ring);
    Block:SetSize(width, inset * 2 + Style.boardHeadHeight + count * Style.boardRowHeight);
    Block:ClearAllPoints();
    Block:SetPoint("TOPLEFT", self.Body, "TOPLEFT", x, 0);
    Block:Show();

    -- The first row holds the column titles
    for i = 0, count do
        local Row = Block.Rows[i] or self:buildRow(Block);
        local isHead = i == 0;
        Block.Rows[i] = Row;

        Row:SetSize(width - inset * 2, isHead and Style.boardHeadHeight or Style.boardRowHeight);
        Row:ClearAllPoints();
        Row:SetPoint("TOPLEFT", Block, "TOPLEFT", inset, -inset - (isHead and 0 or Style.boardHeadHeight + (i - 1) * Style.boardRowHeight));
        Row:EnableMouse(not isHead);
        Row.Stripe:SetColorTexture(unpack(Style.boardStripe));
        Row.Stripe:SetShown(i % 2 == 1);
        Row.Hover:SetColorTexture(unpack(Style.boardHover));

        self:fillRow(Row, Table, isHead and Table.Head or Table.Entries[offset + i], isHead and Style.boardHeadSize or Style.boardTextSize);
        Row:Show();
    end

    for i = count + 1, #Block.Rows do
        Block.Rows[i]:Hide();
    end
end

--- Draw the current page
---
---@return nil
function LedgerList:draw()
    -- The header and footer decide how much room is left
    UI:flush();

    local margin, gap = UI:space("xl"), UI:space("lg");
    local top = margin + self.Header:GetHeight() + gap;
    local width = UIParent:GetWidth() - margin * 2;
    local height = UIParent:GetHeight() - top - gap - self.Footer:GetHeight() - margin;
    local Players, Sales = self.Players, self.Sales;
    local Arrangement = self:arrange(width, height);
    local scale, rows = Arrangement.scale, Arrangement.rows;

    self.pages = Arrangement.pages;
    self.page = math.min(self.page, self.pages);

    -- Item names get the room that's left
    local ItemColumn = Sales.Columns[1];
    local columns = Arrangement.playerColumns + Arrangement.salesColumns;
    local used = Arrangement.playerColumns * Players.width + Arrangement.salesColumns * Sales.width + (columns - 1) * gap;
    local spare = math.floor((width / scale - used) / math.max(1, Arrangement.salesColumns));
    ItemColumn.growth = math.max(0, math.min(spare, ItemColumn.fullWidth - ItemColumn.width));

    local x, blocks = 0, 0;
    local function drawTable(Table, tableColumns, blockWidth)
        local perPage = tableColumns * rows;

        if (perPage == 0) then
            return;
        end

        -- The shorter table keeps showing its last page
        local page = math.min(self.page, math.ceil(#Table.Entries / perPage));

        for offset = (page - 1) * perPage, math.min(page * perPage, #Table.Entries) - 1, rows do
            blocks = blocks + 1;
            self:drawBlock(blocks, Table, offset, rows, x, blockWidth);
            x = x + blockWidth + gap;
        end
    end

    drawTable(Players, Arrangement.playerColumns, Players.width);
    drawTable(Sales, Arrangement.salesColumns, Sales.width + ItemColumn.growth);

    for index = blocks + 1, #self.Blocks do
        self.Blocks[index]:Hide();
    end

    -- Offsets of a scaled frame are scaled as well
    self.Body:SetScale(scale);
    self.Body:SetSize(math.max(1, x - gap), 1);
    self.Body:ClearAllPoints();
    self.Body:SetPoint("TOP", self.Window, "TOP", 0, -top / scale);

    self.Empty:SetShown(blocks == 0);
    self.Pager:shown(self.pages > 1);
    self.PageLabel:text((L["Page %s of %s"]):format(self.page, self.pages));
    self.PreviousButton:enabled(self.page > 1);
    self.NextButton:enabled(self.page < self.pages);
    UI:flush();
end

---@param delta number
---@return nil
function LedgerList:changePage(delta)
    local page = math.max(1, math.min(self.pages or 1, self.page + delta));

    if (page == self.page) then
        return;
    end

    self.page = page;
    UI:hideTooltip();
    self:draw();
end

---@param Session table
---@return nil
function LedgerList:refreshHeader(Session)
    local CreatedBy = Session.CreatedBy or {};
    local precision = Settings:get("GDKP.precision");
    local pot = GDKPPot:total(Session.ID);
    local managementCutPercentage = tonumber(Session.managementCut) or 0;
    local managementCut = GL:floor(pot * managementCutPercentage / 100, precision);
    local creator = GDKPOverview():playerName(CreatedBy.name, CreatedBy.class);

    if (not GL:empty(CreatedBy.guild)) then
        creator = ("%s <%s>"):format(creator, CreatedBy.guild);
    end

    self.Header:width(UIParent:GetWidth() - UI:space("xl") * 2);
    self.Title:text(Session.title or "");
    self.LockedChip:shown(Session.lockedAt ~= nil);
    self.Meta:text(("%s  ·  %s"):format(
        (L["By %s on %s"]):format(creator, date(L["%Y-%m-%d"], tonumber(Session.createdAt) or 0)),
        (L["Items: %s"]):format(#self.Sales.Entries)
    ));

    self.PotStat.Value:text(money(pot));
    self.ManagementStat.Value:text(money(managementCut));
    self.ManagementStat.Label:text((L["Management cut (%s%%)"]):format(managementCutPercentage));
    self.ManagementStat:shown(managementCutPercentage > 0);
    self.DistributeStat.Value:text(money(GL:floor(pot - managementCut, precision)));
end

---@param Session table
---@return nil
function LedgerList:refreshFooter(Session)
    local Style = UI:theme().GDKP;
    local Legend = self.Legend;
    local me = GDKPOverview():playerName(GL.User.name, GL.User.class);
    local example = money(LEGEND_EXAMPLE);

    local function explainColumn(key, label, explanation)
        Legend[key]:text(("|c%s%s|r = %s"):format(UI:hex(UI:color("text")), label, explanation:format(me)));
        Legend[key]:shown(self.Players[key] == true);
    end

    explainColumn("paid", L["Paid"], L["Gold paid to %s"]);
    explainColumn("given", L["Given"], L["Gold received from %s"]);
    explainColumn("mailed", L["Mailed"], L["Gold mailed to you by %s"]);

    Legend.owes:text(("-%s = %s"):format(example, (L["You owe %s %s"]):format(me, example))):color(Style.owes);
    Legend.owed:text(("+%s = %s"):format(example, (L["%s owes you %s"]):format(me, example))):color(Style.owed);
    Legend.settled:text(("%s = %s"):format(money(0), L["Settled"])):color(Style.settled);
    Legend.unlocked:text(L["Cuts count towards the balance once the session is locked"]):shown(not Session.lockedAt);
    Legend.version:text(("%s v%s"):format(GL.name, GL.version)):color("dim");

    self.Footer:width(UIParent:GetWidth() - UI:space("xl") * 2);
end

--[[ PUBLIC ]]

---@return nil
function LedgerList:queueRefresh()
    if (not self.isVisible) then
        return;
    end

    GL:after(.1, "GDKPLedgerRefresh", function ()
        self:refresh();
    end);
end

---@return nil
function LedgerList:refresh()
    if (not self.isVisible) then
        return;
    end

    local Session = GDKPSession:byID(self.sessionID);

    if (not Session) then
        self:close();
        return;
    end

    -- The active session's pot can have changed since its cuts were last calculated
    local isRunning = not Session.lockedAt and Session.ID == GDKPSession:activeSessionID();
    if (Session.Pot and (isRunning or GL:empty(Session.Pot.Cuts))) then
        GDKPPot:calculateCuts(Session.ID);
    end

    self.Players = self:playersTable(Session);
    self.Sales = self:salesTable(Session);
    self:refreshHeader(Session);
    self:refreshFooter(Session);
    self:draw();
end

---@param sessionID string
---@param openedViaOverview? boolean Go back to the GDKP overview when closed
---@return nil
function LedgerList:open(sessionID, openedViaOverview)
    if (not GDKPSession:byID(sessionID)) then
        return;
    end

    local Window = self:window();

    self.sessionID = sessionID;
    self.openedViaOverview = openedViaOverview and true or false;
    self.page = 1;

    if (not self.isVisible) then
        self.isVisible = true;

        GL.Events:register(REFRESH_EVENTS, function ()
            self:queueRefresh();
        end);

        Window:Show();
    end

    Window:Raise();
    self:refresh();

    -- Texts can measure too small until their font is loaded
    self:queueRefresh();
end

---@return nil
function LedgerList:handleHide()
    -- Still shown means the whole interface was hidden (Alt-Z), not the ledger
    if (self.Window:IsShown()) then
        return;
    end

    self.isVisible = false;

    for _, Event in ipairs(REFRESH_EVENTS) do
        GL.Events:unregister(Event[1]);
    end

    GL:cancelTimer("GDKPLedgerRefresh");
    UI:hideTooltip();

    if (self.openedViaOverview) then
        self.openedViaOverview = false;
        GDKPOverview():open();
    end
end

---@return nil
function LedgerList:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
