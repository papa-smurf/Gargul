local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local Settings = GL.Settings; ---@type Settings
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
local GDKPAuction = GL.GDKP.Auction; ---@type GDKPAuction

--[[ CONSTANTS ]]
local WIDTH = 760;
local GLOBAL_NAME = "GargulUI_GDKPOverview_Window";
local POT_ICON = "Interface/AddOns/Gargul/Assets/Icons/achievement_guildperk_cashflow";
local GUIDE_STEPS = 4;
local REFRESH_EVENTS = {
    { "GDKPOverviewAuctionChangedListener", "GL.GDKP_AUCTION_CHANGED", },
    { "GDKPOverviewSessionLockedListener", "GL.GDKP_SESSION_LOCKED", },
    { "GDKPOverviewSessionUnlockedListener", "GL.GDKP_SESSION_UNLOCKED", },
    { "GDKPOverviewActiveSessionChangedListener", "GL.GDKP_ACTIVE_SESSION_CHANGED", },
    { "GDKPOverviewSessionChangedListener", "GL.GDKP_SESSION_CHANGED", },
    { "GDKPOverviewRosterListener", "GROUP_ROSTER_UPDATE", },
};

---@class GDKPOverview
---@field Window table|nil
---@field SessionList table|nil
---@field LedgerList table|nil
---@field Search table|nil
---@field selectedSession string|nil
---@field phrase string
---@field potIcon string The icon of pot adjustments, also used by the full screen ledger
local Overview = {
    isVisible = false,
    potIcon = POT_ICON,
    Window = nil,
    SessionList = nil,
    LedgerList = nil,
    Search = nil,
    selectedSession = nil,
    phrase = "",
};

GL.Interface.GDKP.Overview = Overview; ---@type GDKPOverview

--[[ HELPERS ]]

---@return number
local function innerWidth()
    return WIDTH - UI:theme().Window.inset * 2 - UI:space(UI:theme().Window.padding) * 2;
end

---@return number
local function ledgerWidth()
    return innerWidth() - UI:theme().GDKP.listWidth - UI:space("md");
end

---@param value string|number
---@return string
local function highlight(value)
    return ("|c%s%s|r"):format(UI:hex(UI:color("accent")), tostring(value));
end

---@param name string|nil
---@param class string|nil
---@return string
local function playerName(name, class)
    if (GL:empty(name)) then
        return L["unknown"];
    end

    return ("|c%s%s|r"):format(UI:hex(UI:classColor(class)), GL:disambiguateName(name));
end

--- Place a row's name and sub line between two regions (nil is the row's edge), centered on the row
---
---@param Row table
---@param After Region|nil
---@param Before Region|nil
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

        if (Before) then
            Text:SetPoint("RIGHT", Before, "LEFT", -6, y);
        else
            Text:SetPoint("RIGHT", Row, "RIGHT", -10, y);
        end
    end

    Row.Sub:SetShown(hasSub);
end

--- Players with lead or master loot can change the pot while in a group
---
---@return boolean
local function hasLootRights()
    return not GL.User.isInGroup or GL.User.isLead or GL.User.isMasterLooter;
end

---@param Session table|nil
---@return boolean
local function isEditable(Session)
    return Session ~= nil and not Session.deletedAt and not Session.lockedAt;
end

--[[ DATA ]]

--- Every session in the ledger: the active one first, then the newest, deleted sessions last
---
---@return table[]
function Overview:sessions()
    local Sessions = {};
    local activeID = GDKPSession:activeSessionID();

    for ID, Session in pairs(DB:get("GDKP.Ledger", {})) do
        if (type(Session) == "table") then
            table.insert(Sessions, {
                ID = ID,
                Session = Session,
                isActive = ID == activeID,
                createdAt = tonumber(Session.createdAt) or 0,
            });
        end
    end

    table.sort(Sessions, function (a, b)
        if (a.isActive ~= b.isActive) then
            return a.isActive;
        end

        local aDeleted, bDeleted = a.Session.deletedAt ~= nil, b.Session.deletedAt ~= nil;
        if (aDeleted ~= bDeleted) then
            return bDeleted;
        end

        if (a.createdAt ~= b.createdAt) then
            return a.createdAt > b.createdAt;
        end

        return a.ID < b.ID;
    end);

    return Sessions;
end

---@return table|nil
function Overview:getSelectedSession()
    return GDKPSession:byID(self.selectedSession);
end

--- The ledger of a session, newest first, filtered by the search phrase
---
---@param Session table
---@return table[]
function Overview:ledgerRows(Session)
    local Rows = {};

    for checksum, Auction in pairs(Session.Auctions or {}) do
        if (type(Auction) == "table") then
            local Item = GL:getCachedItem(Auction.itemLink);
            local winner = GL:tableGet(Auction, "Winner.name", "");
            local searchText = strlower(("%s %s %s"):format(Item and Item.name or "", winner, Auction.note or ""));

            if (self.phrase == "" or strfind(searchText, self.phrase, 1, true)) then
                table.insert(Rows, {
                    checksum = checksum,
                    Auction = Auction,
                    isAdjustment = GDKPAuction:concernsManualAdjustment(Auction),
                    isDeleted = not Auction.price,
                    createdAt = tonumber(Auction.createdAt) or 0,
                });
            end
        end
    end

    table.sort(Rows, function (a, b)
        if (a.createdAt ~= b.createdAt) then
            return a.createdAt > b.createdAt;
        end

        return a.checksum < b.checksum;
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

    local Style = UI:theme().GDKP;
    local Window = UI.Window("GDKPOverview", GLOBAL_NAME):title(L["GDKP"]):width(WIDTH);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("GDKP.overviewScale")) or 1);
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);
    self:buildActionsMenu();

    local Body = Window.Body;

    --[[
        HEADER: THE SELECTED SESSION
    ]]
    local Header = UI.Card(Body):padding("md", "lg"):gap("lg");

    local Info = UI.Stack(Header):gap("xs"):grow();
    local TitleRow = UI.Row(Info):gap("sm");
    self.Title = UI.Text(TitleRow):font("bold"):size("xl");
    local Chips = UI.Row(TitleRow):gap("xs");
    self.ActiveChip = UI.Chip(Chips):variant("success"):text(L["Active"]);
    self.LockedChip = UI.Chip(Chips):variant("prio"):text(L["Locked"]);
    self.DeletedChip = UI.Chip(Chips):variant("danger"):text(L["Deleted"]);
    self.TypeChip = UI.Chip(Chips):variant("sr"):text(L["Multi-Auction"]);
    self.CutChip = UI.Chip(Chips);
    self.Meta = UI.Text(Info):size("sm"):color("muted");

    local Pot = UI.Stack(Header):gap("xxs"):align("end");
    self.PotValue = UI.Text(Pot):font("bold"):size(Style.potSize):color("accent"):justify("RIGHT");
    UI.Text(Pot):text(L["Pot"]):size("sm"):color("muted"):justify("RIGHT");
    Pot:EnableMouse(true);
    Pot:tooltip(function (Owner)
        self:showPotTooltip(Owner);
    end);
    Pot:SetScript("OnMouseUp", function ()
        self:openCuts();
    end);
    self.Pot = Pot;

    --[[
        MAIN: SESSIONS LEFT, LEDGER RIGHT
    ]]
    local Main = UI.Row(Body):gap("md"):align("start");
    local listPadding = UI:theme().List.padding;
    local holderHeight = Style.listRows * Style.sessionRowHeight + listPadding * 2;
    self.holderHeight = holderHeight;

    local Left = UI.Stack(Main):gap("sm"):width(Style.listWidth);
    local SessionButtons = UI.Row(Left):gap("xs");
    self.NewButton = UI.Button(SessionButtons):text(L["New"]):grow(true, 0):onClick(function ()
        self:createSession();
    end);
    UI.Button(SessionButtons):text(L["Import"]):grow(true, 0):tooltip(L["Import a session from another player or account"]):onClick(function ()
        GL.Interface.GDKP.Import:open();
    end);

    local SessionHolder = CreateFrame("Frame", nil, Left);
    UI:adopt(SessionHolder, Left):height(holderHeight);
    self.SessionList = UI.List(SessionHolder)
        :rowHeight(Style.sessionRowHeight)
        :maxRows(Style.listRows)
        :rowBuilder(function (Row)
            self:buildSessionRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillSessionRow(Row, Entry);
        end)
        :onRowClick(function (_, Entry)
            self:select(Entry.ID);
        end);
    self.SessionList:SetPoint("TOPLEFT", SessionHolder, "TOPLEFT");
    self.SessionList:SetPoint("TOPRIGHT", SessionHolder, "TOPRIGHT");

    self.SessionsEmpty = UI.Text(self.SessionList):color("muted"):justify("CENTER"):wrap(true);
    self.SessionsEmpty:SetPoint("TOPLEFT", self.SessionList, "TOPLEFT", 12, -24);
    self.SessionsEmpty:SetPoint("TOPRIGHT", self.SessionList, "TOPRIGHT", -12, -24);

    local Right = UI.Stack(Main):gap("sm"):grow(true, 0);
    local Toolbar = UI.Row(Right):gap("xs");
    self.Search = UI.Input(Toolbar, "GargulUI_GDKPOverview_Search"):placeholder(L["Search by item name or player name"]):grow();
    self.Search.EditBox:HookScript("OnTextChanged", function ()
        local phrase = strlower(strtrim(self.Search:getText()));

        if (phrase ~= self.phrase) then
            self.phrase = phrase;
            self:refreshLedger();
        end
    end);
    self.Search:onSubmit(function ()
        self.Search:clearFocus();
    end);

    self.AddGoldButton = UI.Button(Toolbar):text(L["Add/Remove gold"]):onClick(function ()
        self:closeSubWindows();
        GL.Interface.GDKP.AddGold:toggle(self.selectedSession);
    end):tooltip(function (Owner)
        if (not Owner:IsEnabled()) then
            UI:showTooltip(Owner, strtrim(L["\nYou need lead or master loot to adjust gold.\nYou can't adjust gold on locked/deleted sessions"]));
        end
    end);

    UI.Button(Toolbar):text(L["Multi-Auction"]):tooltip(L["Multi-auction: auction multiple items at once!"]):onClick(function ()
        self:close();
        GL.Interface.GDKP.MultiAuction.Auctioneer:open();
    end);

    local LedgerHolder = CreateFrame("Frame", nil, Right);
    UI:adopt(LedgerHolder, Right):height(holderHeight);
    self.LedgerHolder = LedgerHolder;
    self.LedgerList = UI.List(LedgerHolder)
        :rowBuilder(function (Row)
            self:buildLedgerRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillLedgerRow(Row, Entry);
        end)
        :onRowClick(function (Row, Entry, mouseButton)
            self:clickLedgerRow(Row, Entry, mouseButton);
        end);
    self.LedgerList:SetPoint("TOPLEFT", LedgerHolder, "TOPLEFT");
    self.LedgerList:SetPoint("TOPRIGHT", LedgerHolder, "TOPRIGHT");

    self.LedgerEmpty = UI.Text(self.LedgerList):color("muted"):justify("CENTER"):wrap(true);
    self.LedgerEmpty:SetPoint("TOPLEFT", self.LedgerList, "TOPLEFT", 12, -24);
    self.LedgerEmpty:SetPoint("TOPRIGHT", self.LedgerList, "TOPRIGHT", -12, -24);

    self:buildGuide(LedgerHolder);

    --[[
        FOOTER: SESSION ACTIONS
    ]]
    local Footer = UI.Row(Body):gap("sm");

    self.EnableButton = UI.Button(Footer):grow(true, 0):onClick(function ()
        if (self.selectedSession == GDKPSession:activeSessionID()) then
            GDKPSession:clearActive();
        else
            GDKPSession:setActive(self.selectedSession);
        end
    end);

    self.EditButton = UI.Button(Footer):text(L["Edit"]):grow(true, 0):onClick(function ()
        self:closeSubWindows();
        GL.Interface.GDKP.EditSession:toggle(self.selectedSession);
    end);

    self.LockButton = UI.Button(Footer):grow(true, 0):onClick(function ()
        self:toggleLock();
    end):tooltip(function (Owner)
        local Session = self:getSelectedSession();

        UI:showTooltip(Owner, Session and Session.lockedAt and L["Unlock the session"] or L["Lock the session for payout"]);
    end);

    self.DeleteButton = UI.Button(Footer):grow(true, 0):onClick(function ()
        local Session = self:getSelectedSession();

        if (Session and Session.deletedAt) then
            GDKPSession:restore(self.selectedSession);
        else
            GDKPSession:delete(self.selectedSession);
        end
    end):tooltip(L["Sessions with auctions attached to them will be deleted after 48 hours"]);

    self.ExportButton = UI.Button(Footer):text(L["Export"]):grow(true, 0):onClick(function ()
        GL.Interface.GDKP.Export:open(self.selectedSession);
    end):tooltip(L["Export a session so others can view session details or even replace you as a loot master"]);

    self.LedgerButton = UI.Button(Footer):text(L["Ledger"]):grow(true, 0):onClick(function ()
        self.Window:Hide();
        GL.Interface.GDKP.LedgerList:open(self.selectedSession, true);
    end):tooltip(strtrim(L["\nShow a full overview of the ledger,\nideal for screenshotting purposes!"]));

    self.CutsButton = UI.Button(Footer):text(L["Cuts"]):variant("primary"):grow(true, 0):onClick(function ()
        self:openCuts();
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

    Menu:item(L["Settings"], function ()
        self:close();
        GL.Settings:draw("GDKP", function ()
            self:open();
        end);
    end);

    Menu:divider();

    Menu:scale(L["Window Scale"], function ()
        return Settings:get("GDKP.overviewScale");
    end, function (scale)
        Settings:set("GDKP.overviewScale", scale);
        self.Window:rescale(scale);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);
end

--- The menu behind every ledger row's "..." button (or a right click on the row)
---
---@return nil
function Overview:buildActionsMenu()
    local Menu = UI.Menu();
    self.ActionsMenu = Menu;

    local function current()
        return self.ActionsEntry, self:getSelectedSession();
    end

    Menu:item(L["Details"], function ()
        local Entry, Session = current();

        if (Entry and Session) then
            GL.Interface.GDKP.AuctionDetails:toggle(Session.ID, Entry.checksum);
        end
    end);

    local Edit = Menu:item(L["Edit"], function ()
        local Entry, Session = current();

        if (Entry and Session) then
            self:closeSubWindows();
            GL.Interface.GDKP.EditAuction:draw(Session.ID, Entry.checksum);
        end
    end);

    local Delete = Menu:item(L["Delete"], function ()
        local Entry, Session = current();

        if (not Entry or not Session) then
            return;
        end

        -- Shift skips the reason
        if (IsShiftKeyDown()) then
            GDKPAuction:delete(Session.ID, Entry.Auction.ID, "-");
            return;
        end

        GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
            question = L["Provide a reason for deleting this entry"],
            OnYes = function (reason)
                GDKPAuction:delete(Session.ID, Entry.Auction.ID, reason);
            end,
        });
    end):tooltip(function (Owner)
        -- The menu shares the tooltip strata, so show it beside the menu instead of on top of it
        GameTooltip:SetOwner(Owner, "ANCHOR_LEFT", -8, 0);
        GameTooltip:SetText(L["Delete. Hold shift to bypass note"], 1, 1, 1, 1, true);
        GameTooltip:Show();
    end);

    local Restore = Menu:item(L["Restore"], function ()
        local Entry, Session = current();

        if (Entry and Session) then
            GDKPAuction:restore(Session.ID, Entry.Auction.ID);
        end
    end);

    Menu:onOpen(function ()
        local Entry, Session = current();
        local editable = Entry ~= nil and isEditable(Session);

        Edit:shown(editable and not Entry.isDeleted);
        Delete:shown(editable and not Entry.isDeleted);
        Restore:shown(editable and Entry.isDeleted);
    end);
end

--- Steps to get going, shown in place of the ledger until there's something to show
---
---@param Parent Frame
---@return nil
function Overview:buildGuide(Parent)
    local Guide = UI.Stack(Parent):gap("md"):padding("lg");
    Guide:SetPoint("TOPLEFT", Parent, "TOPLEFT");
    Guide:SetFrameLevel(self.LedgerList:GetFrameLevel() + 5);
    self.Guide = Guide;

    self.GuideTitle = UI.Text(Guide):font("bold"):size("lg"):text(L["Getting started"]);
    self.GuideSteps = {};

    for index = 1, GUIDE_STEPS do
        self.GuideSteps[index] = UI.Text(Guide):fitHeight();
    end

    self.GuideButton = UI.Button(Guide):variant("primary"):alignSelf("start"):onClick(function ()
        if (GL:empty(self:sessions())) then
            self:createSession();
        else
            GDKPSession:setActive(self.selectedSession);
        end
    end);
end

--[[ SESSION LIST ]]

---@param Row table
---@return nil
function Overview:buildSessionRow(Row)
    local Style = UI:theme().GDKP;

    Row.Chips = UI.Row(Row);
    Row.Chips:SetPoint("RIGHT", Row, "RIGHT", -10, 0);
    Row.Badge = UI.Chip(Row.Chips);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.subSize):color("muted");
end

---@param Row table
---@param Entry table
---@return nil
function Overview:fillSessionRow(Row, Entry)
    local Session = Entry.Session;
    local badge, variant;

    if (Entry.isActive) then
        badge, variant = L["Active"], "success";
    elseif (Session.deletedAt) then
        badge, variant = L["Deleted"], "danger";
    elseif (Session.lockedAt) then
        badge, variant = L["Locked"], "prio";
    end

    Row.Badge:text(badge or ""):variant(variant or "default"):shown(badge ~= nil);
    Row.Name:text(Session.title or "");
    Row.Sub:text(Entry.createdAt > 0 and date(L["%Y-%m-%d"], Entry.createdAt) or "");
    Row:SetAlpha(Session.deletedAt and UI:theme().GDKP.deletedAlpha or 1);
    placeLines(Row, nil, badge and Row.Chips or nil, Entry.createdAt > 0);
    Row.selected = Entry.ID == self.selectedSession;
end

--- Refill the session list, keeping the selection when that session still exists
---
---@return nil
function Overview:refreshSessions()
    if (not self.Window) then
        return;
    end

    local Sessions = self:sessions();
    local selectedExists = false;

    for _, Entry in ipairs(Sessions) do
        if (Entry.ID == self.selectedSession) then
            selectedExists = true;
            break;
        end
    end

    if (not selectedExists) then
        self.selectedSession = Sessions[1] and Sessions[1].ID or nil;
    end

    self.SessionList:minHeight(#Sessions == 0 and self.holderHeight or 0);
    self.SessionList:items(Sessions);
    self.SessionsEmpty:text(#Sessions == 0 and L["No GDKP sessions yet"] or "");

    for index, Entry in ipairs(Sessions) do
        if (Entry.ID == self.selectedSession) then
            self.SessionList:reveal(index);
            break;
        end
    end
end

---@param sessionID string
---@return nil
function Overview:select(sessionID)
    if (self.selectedSession ~= sessionID) then
        self:closeSubWindows();
    end

    self.selectedSession = sessionID;
    self.SessionList:refresh();
    self:sessionChanged();
end

--[[ LEDGER ]]

---@param Row table
---@return nil
function Overview:buildLedgerRow(Row)
    local Style = UI:theme().GDKP;

    Row:RegisterForClicks("LeftButtonUp", "RightButtonUp");

    Row.Icon = UI.ItemIcon(Row);
    Row.Icon:SetPoint("LEFT", Row, "LEFT", 8, 0);

    Row.Actions = UI.Button(Row):variant("ghost"):glyph("menu"):size(22, 22);
    Row.Actions:SetPoint("RIGHT", Row, "RIGHT", -6, 0);
    Row.Actions:onClick(function ()
        self:openActions(Row);
    end);

    Row.Price = UI.Text(Row):font("bold"):size(Style.priceSize):justify("RIGHT");
    Row.Price:SetPoint("RIGHT", Row.Actions, "LEFT", -6, 0);

    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.subSize):color("muted");

    Row:HookScript("OnEnter", function ()
        local Entry = Row.Item;

        if (Entry and not Entry.isAdjustment) then
            UI:itemTooltip(Row, Entry.Auction.itemLink);
        end
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);
    end);
end

--- How a ledger entry is shown: the ledger rows and the details and edit panels share this
---
---@param Auction table
---@return table { isAdjustment, isDeleted, name, sub, price, priceColor, DeletedBy }
function Overview:describeAuction(Auction)
    local Style = UI:theme().GDKP;
    local price = tonumber(Auction.price) or 0;
    local Description = {
        isAdjustment = GDKPAuction:concernsManualAdjustment(Auction),
        isDeleted = not Auction.price,
    };

    if (Description.isAdjustment) then
        Description.name = GL:empty(Auction.note) and L["Pot adjustment"] or Auction.note;
        Description.sub = (price < 0 and L["Removed by %s"] or L["Added by %s"]):format(playerName(GL:tableGet(Auction, "Winner.name"), GL:tableGet(Auction, "Winner.class")));
        Description.price = ("%s%s"):format(price < 0 and "-" or "+", GL:goldToMoney(math.abs(price)));
        Description.priceColor = price < 0 and Style.removed or Style.added;
    else
        Description.name = Auction.itemLink or ("item:%s"):format(tostring(Auction.itemID));
        Description.sub = playerName(GL:tableGet(Auction, "Winner.name"), GL:tableGet(Auction, "Winner.class"));
        Description.price = GL:goldToMoney(price);
        Description.priceColor = Style.price;
    end

    if (Description.isDeleted) then
        local reason = GL:empty(Auction.reason) and "-" or Auction.reason;
        local States = type(Auction.PreviousStates) == "table" and Auction.PreviousStates or {};

        Description.DeletedBy = GL:tableGet(States[#States] or {}, "CreatedBy") or Auction.CreatedBy or {};
        Description.sub = (L["Deleted by %s: %s"]):format(playerName(Description.DeletedBy.name, Description.DeletedBy.class), reason);
        Description.price = "";
    end

    return Description;
end

--- Show an entry's item (or the pot icon for adjustments) on an item icon
---
---@param Icon table
---@param Auction table
---@return nil
function Overview:showAuctionIcon(Icon, Auction)
    if (GDKPAuction:concernsManualAdjustment(Auction)) then
        Icon:texture(POT_ICON);
    else
        Icon:item(Auction.itemLink or Auction.itemID);
    end

    Icon:dimmed(not Auction.price);
end

---@param name string|nil
---@param class string|nil
---@return string
function Overview:playerName(name, class)
    return playerName(name, class);
end

---@param Row table
---@param Entry table
---@return nil
function Overview:fillLedgerRow(Row, Entry)
    local Description = self:describeAuction(Entry.Auction);
    local iconSize = self.ledgerIconSize;

    Row.Icon:size(iconSize, iconSize);
    self:showAuctionIcon(Row.Icon, Entry.Auction);
    Row.Name:text(Description.name);
    Row.Name:SetAlpha(Entry.isDeleted and UI:theme().GDKP.deletedAlpha or 1);
    Row.Sub:text(Description.sub);
    Row.Price:text(Description.price):color(Description.priceColor);
    placeLines(Row, Row.Icon, Row.Price, true);
end

---@param Row table
---@param Entry table
---@param mouseButton string
---@return nil
function Overview:clickLedgerRow(Row, Entry, mouseButton)
    if (mouseButton == "RightButton") then
        self:openActions(Row);
        return;
    end

    if (not Entry.isAdjustment and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP"))) then
        HandleModifiedItemClick(Entry.Auction.itemLink);
        return;
    end

    GL.Interface.GDKP.AuctionDetails:toggle(self.selectedSession, Entry.checksum);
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

--- Show the ledger of the selected session, or the steps to get there
---
---@return nil
function Overview:refreshLedger()
    if (not self.Window) then
        return;
    end

    local Session = self:getSelectedSession();
    local hasAuctions = Session ~= nil and not GL:empty(Session.Auctions);

    self.Guide:shown(not hasAuctions);
    self.LedgerList:shown(true);

    if (not hasAuctions) then
        self.LedgerEmpty:text("");
        self.LedgerList:minHeight(self.holderHeight):items({});
        self:refreshGuide(Session);

        return;
    end

    local Links = {};
    for _, Auction in pairs(Session.Auctions) do
        if (type(Auction) == "table" and Auction.itemLink) then
            table.insert(Links, Auction.itemLink);
        end
    end

    GL:onItemLoadDo(Links, function ()
        if (not self.Window or self.selectedSession ~= Session.ID) then
            return;
        end

        local Style = UI:theme().GDKP;
        local listPadding = UI:theme().List.padding;
        local iconSize = math.max(16, math.min(50, tonumber(Settings:get("GDKP.ledgerAuctionScale")) or Style.iconSize));
        local rowHeight = math.max(Style.ledgerRowHeight, iconSize + 8);
        local Rows = self:ledgerRows(Session);

        self.ledgerIconSize = iconSize;
        self.LedgerList:rowHeight(rowHeight);
        self.LedgerList:maxRows(math.floor((self.holderHeight - listPadding * 2) / rowHeight));
        self.LedgerList:minHeight(self.holderHeight);
        self.LedgerList:items(Rows);
        self.LedgerEmpty:text(#Rows == 0 and L["No items match your search"] or "");
    end);
end

---@param Session table|nil
---@return nil
function Overview:refreshGuide(Session)
    local Steps, buttonText = {}, nil;

    if (not Session) then
        Steps = { L["Create your first GDKP session, it will show up in the list on the left"], };
        buttonText = L["New"];
    elseif (Session.ID ~= GDKPSession:activeSessionID()) then
        Steps = { L["Enable this session to start selling items"], };
        buttonText = not Session.deletedAt and L["Enable"] or nil;
    else
        Steps = {
            (L["%s an item to auction it or add it to the queue"]):format(highlight(GL.Settings:get("ShortcutKeys.rollOffOrAuction"))),
            (L["%s an item to sell it without bidding: pick a winner and set a price"]):format(highlight(GL.Settings:get("ShortcutKeys.award"))),
            (L["Auction several items at once with %s or the Multi-Auction button above"]):format(highlight("/gl ma")),
            L["Sold items show up here. Test everything by yourself before your first GDKP raid, you don't need a group for that"],
        };
    end

    self.Guide:width(ledgerWidth());

    for index, Text in ipairs(self.GuideSteps) do
        local step = Steps[index];

        Text:text(step and (#Steps > 1 and ("%s  %s"):format(highlight(index .. "."), step) or step) or "");
        Text:shown(step ~= nil);
    end

    self.GuideButton:text(buttonText or ""):shown(buttonText ~= nil);
end

--[[ HEADER AND FOOTER ]]

---@return nil
function Overview:refreshHeader()
    local Session = self:getSelectedSession();

    self.Pot:shown(Session ~= nil);

    if (not Session) then
        self.Title:text(L["GDKP"]);
        self.Meta:text(L["No GDKP sessions yet"]);

        for _, Chip in ipairs({ self.ActiveChip, self.LockedChip, self.DeletedChip, self.TypeChip, self.CutChip, }) do
            Chip:shown(false);
        end

        return;
    end

    local CreatedBy = Session.CreatedBy or {};
    local creator = playerName(CreatedBy.name, CreatedBy.class);
    local managementCut = tonumber(Session.managementCut) or 0;

    if (not GL:empty(CreatedBy.guild)) then
        creator = ("%s <%s>"):format(creator, CreatedBy.guild);
    end

    self.Title:text(Session.title or "");
    self.ActiveChip:shown(Session.ID == GDKPSession:activeSessionID());
    self.LockedChip:shown(Session.lockedAt ~= nil);
    self.DeletedChip:shown(Session.deletedAt ~= nil);
    self.TypeChip:shown(Session.type == "multi");
    self.CutChip:text(("%s %s%%"):format(L["Cut"], managementCut)):shown(managementCut > 0);
    self.Meta:text((L["By %s on %s"]):format(creator, date(L["%Y-%m-%d"], tonumber(Session.createdAt) or 0)));
    self.PotValue:text(GDKPPot:humanTotal(Session.ID));
end

---@param Owner Frame
---@return nil
function Overview:showPotTooltip(Owner)
    local Session = self:getSelectedSession();

    if (not Session) then
        return;
    end

    local pot = GDKPPot:total(Session.ID);
    local raidMembers = math.max(#GL.User:groupMemberNames(), 1);
    local managementCut = tonumber(Session.managementCut) or 0;
    local managementPot = math.ceil(pot * managementCut / 100);

    UI:showTooltip(Owner, strtrim((L["\nPot: %s\nManagement cut (%s%%): %sg\nPer player cut (1/%s): %sg\n"]):format(
        GL:goldToMoney(pot),
        managementCut,
        managementPot,
        raidMembers,
        GL:floor((pot - managementPot) / raidMembers, Settings:get("GDKP.precision"))
    )));
end

---@return nil
function Overview:refreshFooter()
    local Session = self:getSelectedSession();
    local hasSession = Session ~= nil;
    local isDeleted = hasSession and Session.deletedAt ~= nil;
    local hasAuctions = hasSession and not GL:empty(Session.Auctions);
    local isActive = hasSession and Session.ID == GDKPSession:activeSessionID();

    self.EnableButton:text(isActive and L["Disable"] or L["Enable"]):enabled(hasSession and not isDeleted);
    self.EditButton:enabled(hasSession and not isDeleted);
    self.LockButton:text(hasSession and Session.lockedAt and L["Unlock"] or L["Lock"]):enabled(hasAuctions and not isDeleted);
    self.DeleteButton:text(isDeleted and L["Restore"] or L["Delete"]):enabled(hasSession);
    self.ExportButton:enabled(hasSession);
    self.LedgerButton:enabled(hasAuctions);
    self.CutsButton:enabled(hasAuctions);
    self.AddGoldButton:enabled(isEditable(Session) and hasLootRights());
end

--[[ ACTIONS ]]

---@return nil
function Overview:createSession()
    self:closeSubWindows();
    GL.Interface.GDKP.CreateSession:toggle();
end

---@return nil
function Overview:openCuts()
    local Session = self:getSelectedSession();

    if (not Session or GL:empty(Session.Auctions)) then
        return;
    end

    GL.Interface.GDKP.Distribute.Overview:open(Session.ID, true);
    self.Window:Hide();
end

---@return nil
function Overview:toggleLock()
    local Session = self:getSelectedSession();

    if (not Session) then
        return;
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = Session.lockedAt
            and L["Unlocking and changing the pot or cuts can get really messy, especially if you've already done payouts. Are you sure?"]
            or L["Locking a session means you can't auction items or otherwise change anything until you unlock it, are you sure?"],
        OnYes = function ()
            GDKPSession:toggleLock(Session.ID);
        end,
    });
end

--- Dock a sub window (create session, add gold, auction details...) to the right of the overview
---
---@param Frame Frame
---@param stretch? boolean Also line up the bottom edges
---@param Host? Frame Dock to this window instead of the overview
---@return nil
function Overview:anchor(Frame, stretch, Host)
    Host = Host or self.Window;

    if (not Host) then
        return;
    end

    Frame:ClearAllPoints();
    Frame:SetPoint("TOPLEFT", Host, "TOPRIGHT", UI:space("xs"), 0);

    if (stretch) then
        Frame:SetPoint("BOTTOMLEFT", Host, "BOTTOMRIGHT", UI:space("xs"), 0);
    end
end

--- Keep a GL.UI panel docked to the right of the overview: it stays there when its height changes and dragging it
--- drags the overview along
---
---@param Panel table A UI.Window
---@param Host? Frame Dock to this window instead of the overview
---@return nil
function Overview:dock(Panel, Host)
    local fitToBody = Panel.fitToBody;
    local function host()
        return Host or self.Window;
    end

    Panel.fitToBody = function (Target, bodyHeight)
        fitToBody(Target, bodyHeight);
        self:anchor(Target, false, host());
    end;

    Panel:HookScript("OnShow", function ()
        if (host()) then
            Panel:SetScale(host():GetScale());
        end

        self:anchor(Panel, false, host());
    end);

    Panel:SetScript("OnDragStart", function ()
        if (host()) then
            host():StartMoving();
        end
    end);
    Panel:SetScript("OnDragStop", function ()
        local Window = host();

        if (Window) then
            Window:StopMovingOrSizing();
            UI:savePosition(Window, Window.identifier);
        end
    end);
end

--- A GL.UI sub window docked to the right of the overview, closes with Escape
---
---@param identifier string
---@param globalName string
---@param onHide? function Called however the window got hidden
---@param Host? Frame Dock to this window instead of the overview
---@return table
function Overview:panel(identifier, globalName, onHide, Host)
    local Panel = UI.Window(identifier, globalName):width(UI:theme().GDKP.panelWidth);
    Panel.ownedByGargul = true;

    tinsert(UISpecialFrames, globalName);
    self:dock(Panel, Host);

    if (onHide) then
        Panel:HookScript("OnHide", onHide);
    end

    return Panel;
end

--- A muted label above a form field, with a "?" that explains it when help is given
---
---@param Parent table
---@param text string
---@param help? string|function Tooltip content
---@return table The row holding the label
function Overview:fieldLabel(Parent, text, help)
    local Row = UI.Row(Parent):gap("sm");
    UI.Text(Row):text(text):size("sm"):color("muted");

    if (help) then
        UI.Help(Row):tooltip(help);
    end

    return Row;
end

---@return nil
function Overview:closeSubWindows()
    GL.Interface.GDKP.CreateSession:close();
    GL.Interface.GDKP.EditSession:close();
    GL.Interface.GDKP.EditAuction:close();
    GL.Interface.GDKP.AuctionDetails:close();
    GL.Interface.GDKP.AddGold:close();
end

--[[ PUBLIC ]]

--- Refresh everything that depends on the selected session
---
---@return nil
function Overview:sessionChanged()
    if (not self.Window) then
        return;
    end

    self:refreshHeader();
    self:refreshFooter();
    self:refreshLedger();
    UI:flush();
end

---@return nil
function Overview:updatePot()
    if (self.isVisible) then
        self:refreshHeader();
    end
end

---@return nil
function Overview:refresh()
    if (not self.Window) then
        return;
    end

    self:refreshSessions();
    self:sessionChanged();
end

---@return nil
function Overview:open()
    local Window = self:window();

    if (not Window:IsShown()) then
        self.isVisible = true;
        self.phrase = "";
        self.Search:text("");

        GL.Events:register(REFRESH_EVENTS, function ()
            GL:after(.1, "GDKPOverviewRefresh", function ()
                if (self.isVisible) then
                    self:refresh();
                end
            end);
        end);

        -- Select a session as soon as it's created
        GL.Events:register("GDKPOverviewSessionCreatedListener", "GL.GDKP_SESSION_CREATED", function (_, Instance)
            if (type(Instance) == "table" and Instance.ID) then
                self.selectedSession = Instance.ID;
            end

            GL:after(.1, "GDKPOverviewRefresh", function ()
                if (self.isVisible) then
                    self:refresh();
                end
            end);
        end);

        Window:Show();
    end

    self:refresh();
end

---@return nil
function Overview:handleHide()
    self.isVisible = false;

    for _, Event in ipairs(REFRESH_EVENTS) do
        GL.Events:unregister(Event[1]);
    end

    GL.Events:unregister("GDKPOverviewSessionCreatedListener");
    GL:cancelTimer("GDKPOverviewRefresh");
    self.Menu:Hide();
    self.ActionsMenu:Hide();
    self:closeSubWindows();
    UI:hideTooltip();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
