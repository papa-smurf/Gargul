local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPAuctionDetails_Window";
local MAX_FACTS = 5;

---@class GDKPAuctionDetails
---@field Window table|nil
---@field sessionID string|nil
---@field auctionID string|nil
local AuctionDetails = {
    Window = nil,
    sessionID = nil,
    auctionID = nil,
};

GL.Interface.GDKP.AuctionDetails = AuctionDetails; ---@type GDKPAuctionDetails

--[[ HELPERS ]]

---@param label string
---@param value string
---@return table
local function fact(label, value)
    return { label = label, value = value, };
end

--- Open the details of an auction, or close them if they're already shown
---
---@param sessionID string
---@param auctionID string
---@return nil
function AuctionDetails:toggle(sessionID, auctionID)
    if (self.Window
        and self.Window:IsShown()
        and self.sessionID == sessionID
        and self.auctionID == auctionID
    ) then
        self:close();
        return;
    end

    self:draw(sessionID, auctionID);
end

---@return table|nil
function AuctionDetails:auction()
    if (not self.sessionID or not self.auctionID) then
        return;
    end

    return GL:tableGet(GDKPSession:byID(self.sessionID) or {}, "Auctions." .. self.auctionID);
end

--[[ CONSTRUCTION ]]

--- The window is built once and reused
---
---@return table
function AuctionDetails:window()
    if (self.Window) then
        return self.Window;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local Style = UI:theme().GDKP;
    local Window = Overview:panel("GDKPAuctionDetails", GLOBAL_NAME, function ()
        self.sessionID = nil;
        self.auctionID = nil;
        GL.Events:unregister("GDKPAuctionDetailsChangedListener");
    end):title(L["Details"]);
    Window:onThemeChange(function ()
        self:refresh();
    end);
    self.Window = Window;

    local Body = Window.Body;

    -- The item (or pot adjustment) with its winner and when it was sold
    local Header = UI.Row(Body):gap("sm");
    self.Icon = UI.ItemIcon(Header):size(Style.panelIconSize, Style.panelIconSize):interactive();

    local Lines = UI.Stack(Header):gap("xxs"):grow(true, 0);
    self.Name = UI.Text(Lines):font("bold"):size(Style.nameSize):fitHeight(true);
    self.Sub = UI.Text(Lines):size(Style.subSize):color("muted"):fitHeight(true);
    self.Date = UI.Text(Lines):size(Style.subSize):color("muted");

    self.Facts = UI.Stack(Body):gap("xs");
    self.FactLines = {};
    for i = 1, MAX_FACTS do
        self.FactLines[i] = UI.Text(self.Facts):fitHeight(true);
    end

    -- Every bid, highest first
    self.Bids = UI.Stack(Body):gap("xs");
    UI.Text(self.Bids):text(L["Bids"]):font("bold");
    self.BidList = UI.List(self.Bids)
        :rowHeight(Style.bidRowHeight)
        :maxRows(Style.bidRows)
        :rowBuilder(function (Row)
            self:buildBidRow(Row);
        end)
        :rowFiller(function (Row, Bid)
            self:fillBidRow(Row, Bid);
        end);
    self.NoBids = UI.Text(self.Bids):text(L["No bids"]):size("sm"):color("muted");

    local Footer = UI.Row(Body):gap("sm");
    self.EditButton = UI.Button(Footer):text(L["Edit"]):grow(true, 0):onClick(function ()
        GL.Interface.GDKP.EditAuction:draw(self.sessionID, self.auctionID);
    end);
    UI.Button(Footer):text(L["Close"]):variant("primary"):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

---@param Row table
---@return nil
function AuctionDetails:buildBidRow(Row)
    Row.Time = UI.Text(Row):size("sm"):color("muted"):justify("RIGHT");
    Row.Time:SetPoint("RIGHT", Row, "RIGHT", -UI:space("sm"), 0);

    Row.Bid = UI.Text(Row):font("bold"):color("accent"):justify("RIGHT");
    Row.Bid:SetPoint("RIGHT", Row.Time, "LEFT", -UI:space("sm"), 0);

    Row.Name = UI.Text(Row);
    Row.Name:SetPoint("LEFT", Row, "LEFT", UI:space("sm"), 0);
    Row.Name:SetPoint("RIGHT", Row.Bid, "LEFT", -UI:space("sm"), 0);
end

---@param Row table
---@param Bid table
---@return nil
function AuctionDetails:fillBidRow(Row, Bid)
    local Bidder = Bid.Bidder or {};

    Row.Name:text(GL.Interface.GDKP.Overview:playerName(Bidder.name or Bid.bidder, Bidder.class));
    Row.Bid:text(GL:goldToMoney(tonumber(Bid.bid) or 0));
    Row.Time:text(Bid.createdAt and date(L["%H:%M"], Bid.createdAt) or "");
end

--[[ CONTENT ]]

---@param Auction table
---@param Description table
---@return table
function AuctionDetails:facts(Auction, Description)
    local Overview = GL.Interface.GDKP.Overview;
    local Facts = {};

    if (not Description.isAdjustment and not Description.isDeleted) then
        table.insert(Facts, fact(L["Price"], GL:goldToMoney(tonumber(Auction.price) or 0)));

        if (tonumber(Auction.paid)) then
            table.insert(Facts, fact(L["Paid"], GL:goldToMoney(tonumber(Auction.paid))));
        end

        local Winner = Auction.Winner or {};
        local winner = Overview:playerName(Winner.name, Winner.class);

        if (not GL:empty(Winner.guild)) then
            winner = ("%s <%s>"):format(winner, Winner.guild);
        end

        table.insert(Facts, fact(L["Won by"], winner));
    end

    local CreatedBy = Auction.CreatedBy or {};
    table.insert(Facts, fact(L["Created by"], Overview:playerName(CreatedBy.name, CreatedBy.class)));

    if (not Description.isAdjustment and not GL:empty(Auction.note)) then
        table.insert(Facts, fact(L["Note"], Auction.note));
    end

    return Facts;
end

---@param Auction table
---@return table
function AuctionDetails:sortedBids(Auction)
    local Bids = {};

    for _, Bid in pairs(Auction.Bids or {}) do
        if (type(Bid) == "table") then
            table.insert(Bids, Bid);
        end
    end

    table.sort(Bids, function (a, b)
        return (tonumber(a.bid) or 0) > (tonumber(b.bid) or 0);
    end);

    return Bids;
end

--- Fill the window with the current auction, closes it when the auction no longer exists
---
---@return nil
function AuctionDetails:refresh()
    local Auction = self:auction();

    if (not Auction) then
        self:close();
        return;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local Session = GDKPSession:byID(self.sessionID) or {};
    local Description = Overview:describeAuction(Auction);
    local muted = UI:hex(UI:color("muted"));

    Overview:showAuctionIcon(self.Icon, Auction);
    self.Name:text(Description.name);
    self.Sub:text(Description.sub);
    self.Date:text(Auction.createdAt and date(L["%Y-%m-%d %H:%M"], Auction.createdAt) or "");

    local Facts = self:facts(Auction, Description);
    for i, Line in ipairs(self.FactLines) do
        local Fact = Facts[i];

        Line:shown(Fact ~= nil);

        if (Fact) then
            Line:text(("|c%s%s|r   %s"):format(muted, Fact.label, Fact.value));
        end
    end

    local Bids = self:sortedBids(Auction);
    self.Bids:shown(not Description.isAdjustment);
    self.BidList:shown(#Bids > 0):items(Bids);
    self.NoBids:shown(#Bids == 0);

    self.EditButton:shown(not Description.isDeleted and not Description.isAdjustment and not Session.lockedAt);
    UI:flush();
end

---@param sessionID string
---@param auctionID string
---@return nil
function AuctionDetails:draw(sessionID, auctionID)
    local Overview = GL.Interface.GDKP.Overview;

    if (not Overview.isVisible
        or not GL:tableGet(GDKPSession:byID(sessionID) or {}, "Auctions." .. tostring(auctionID))
    ) then
        return;
    end

    Overview:closeSubWindows();

    self.sessionID = sessionID;
    self.auctionID = auctionID;

    local Window = self:window();
    Window:Show();
    self:refresh();

    GL.Events:register("GDKPAuctionDetailsChangedListener", "GL.GDKP_AUCTION_CHANGED", function ()
        GL:after(.1, "GDKPAuctionDetailsRefresh", function ()
            if (Window:IsShown()) then
                self:refresh();
            end
        end);
    end);
end

---@return nil
function AuctionDetails:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
