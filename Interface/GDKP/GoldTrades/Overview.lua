local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local Constants = GL.Data.Constants; ---@type Constants
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPGoldTrades_Window";
local REFRESH_EVENTS = {
    { "GDKPGoldTradesCreatedListener", "GL.GDKP_GOLD_TRADE_CREATED", },
    { "GDKPGoldTradesDeletedListener", "GL.GDKP_GOLD_TRADE_DELETED", },
    { "GDKPGoldTradesRestoredListener", "GL.GDKP_GOLD_TRADE_RESTORED", },
    { "GDKPGoldTradesTradedListener", "GL.GDKP_GOLD_TRADED", },
    { "GDKPGoldTradesMailedListener", "GL.GDKP_GOLD_MAILED", },
    { "GDKPGoldTradesCutMailedListener", "GL.GDKP_CUT_MAILED", },
    { "GDKPGoldTradesLockedListener", "GL.GDKP_SESSION_LOCKED", },
    { "GDKPGoldTradesUnlockedListener", "GL.GDKP_SESSION_UNLOCKED", },
    { "GDKPGoldTradesChangedListener", "GL.GDKP_SESSION_CHANGED", },
};

GL.Interface.GDKP.GoldTrades = GL.Interface.GDKP.GoldTrades or {};

---@class GDKPGoldTradesOverviewInterface
---@field Window table|nil
---@field sessionID string|nil
---@field playerGUID string|nil
local Overview = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
    playerGUID = nil,
};

GL.Interface.GDKP.GoldTrades.Overview = Overview; ---@type GDKPGoldTradesOverviewInterface

--- The window is built once and reused
---
---@return table
function Overview:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().GDKP;
    local Window = UI.Window("GDKPGoldTrades", GLOBAL_NAME):title(L["Gold Trades"]):width(Style.tradesWidth);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;

        for _, Event in ipairs(REFRESH_EVENTS) do
            GL.Events:unregister(Event[1]);
        end

        GL:cancelTimer("GDKPGoldTradesRefresh");
    end);

    local Body = Window.Body;

    --[[
        HEADER: THE PLAYER AND THE BALANCE
    ]]
    local Header = UI.Card(Body):padding("md", "lg");
    local Info = UI.Stack(Header):gap("xs"):grow();
    self.Player = UI.Text(Info):font("bold"):size("lg");
    self.Balance = UI.Text(Info):size("sm");

    --[[
        TRADES: NEWEST FIRST
    ]]
    self.TradeList = UI.List(Body)
        :rowHeight(Style.tradeRowHeight)
        :maxRows(Style.tradesRows)
        :rowBuilder(function (Row)
            self:buildTradeRow(Row);
        end)
        :rowFiller(function (Row, Trade)
            self:fillTradeRow(Row, Trade);
        end);

    self.TradesEmpty = UI.Text(self.TradeList):color("muted"):justify("CENTER"):wrap(true);
    self.TradesEmpty:SetPoint("LEFT", self.TradeList, "LEFT", 12, 0);
    self.TradesEmpty:SetPoint("RIGHT", self.TradeList, "RIGHT", -12, 0);

    --[[
        ADD A TRADE THAT GARGUL DIDN'T SEE (OR GOT WRONG)
    ]]
    local Form = UI.Row(Body):gap("sm"):align("end");
    local add = function ()
        self:addTrade();
    end;

    local Given = UI.Stack(Form):gap("xs"):grow(true, 0);
    GL.Interface.GDKP.Overview:fieldLabel(Given, L["Gold you gave"]);
    self.Given = UI.Input(Given):onSubmit(add);

    local Received = UI.Stack(Form):gap("xs"):grow(true, 0);
    GL.Interface.GDKP.Overview:fieldLabel(Received, L["Gold you received"]);
    self.Received = UI.Input(Received):onSubmit(add);

    self.AddButton = UI.Button(Form):text(L["Add trade"]):variant("primary"):onClick(add);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Close"]):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

---@param Row table
---@return nil
function Overview:buildTradeRow(Row)
    Row.Action = UI.Button(Row):variant("link");
    Row.Action:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.Action:onClick(function ()
        local Trade = Row.Item;

        if (not Trade) then
            return;
        end

        if (Trade.deletedAt) then
            GDKPSession:restoreGoldTrade(self.sessionID, self.playerGUID, Trade.checksum);
        else
            GDKPSession:deleteGoldTrade(self.sessionID, self.playerGUID, Trade.checksum);
        end

        self:refresh();
    end);

    Row.Chips = UI.Row(Row):gap("xs");
    Row.Chips:SetPoint("RIGHT", Row.Action, "LEFT", -8, 0);
    Row.Manual = UI.Chip(Row.Chips):variant("sr"):text(L["Manual"]);
    Row.Deleted = UI.Chip(Row.Chips):variant("danger"):text(L["Deleted"]);

    Row.Name = UI.Text(Row);
    Row.Name:SetPoint("LEFT", Row, "LEFT", 12, 7);
    Row.Name:SetPoint("RIGHT", Row.Chips, "LEFT", -8, 7);

    Row.Sub = UI.Text(Row):size("sm"):color("muted");
    Row.Sub:SetPoint("LEFT", Row, "LEFT", 12, -7);
    Row.Sub:SetPoint("RIGHT", Row.Chips, "LEFT", -8, -7);
end

---@param Row table
---@param Trade table
---@return nil
function Overview:fillTradeRow(Row, Trade)
    local given = tonumber(Trade.given) or 0;
    local received = tonumber(Trade.received) or 0;
    local description;

    if (given > 0) then
        description = (Trade.type == Constants.GDKP.mailIdentifier and L["Mailed %s"] or L["Traded %s"]):format(GL:copperToMoney(given));
    else
        description = (L["Received %s"]):format(GL:copperToMoney(received));
    end

    local createdAt = tonumber(Trade.createdAt) or 0;
    local isToday = date("%Y-%m-%d", createdAt) == date("%Y-%m-%d");

    Row.Name:text(description);
    Row.Name:SetAlpha(Trade.deletedAt and UI:theme().GDKP.deletedAlpha or 1);
    Row.Sub:text(isToday and date(L["%H:%M"], createdAt) or date(L["%Y-%m-%d %H:%M"], createdAt));
    Row.Manual:shown(Trade.type == Constants.GDKP.mutationIdentifier);
    Row.Deleted:shown(Trade.deletedAt ~= nil);
    Row.Action:text(Trade.deletedAt and L["Restore"] or L["Delete"]);
end

---@return nil
function Overview:addTrade()
    local given = tonumber(strtrim(self.Given:getText())) or 0;
    local received = tonumber(strtrim(self.Received:getText())) or 0;

    if (given > 0 and received > 0) then
        GL:error(L["You can't give AND receive gold from the same player at the same time"]);
        return;
    end

    if (given <= 0 and received <= 0) then
        GL:error(L["Invalid data supplied"]);
        return;
    end

    if (not GDKPSession:addGoldTrade(self.sessionID, self.playerGUID, GL:goldToCopper(given), GL:goldToCopper(received))) then
        GL:error(L["Something went wrong!"]);
        return;
    end

    self.Given:text("");
    self.Received:text("");
    self.Given:clearFocus();
    self.Received:clearFocus();
    self:refresh();
end

---@return nil
function Overview:refresh()
    if (not self.Window or not self.isVisible) then
        return;
    end

    local Session = GDKPSession:byID(self.sessionID);

    if (not Session or GL:empty(self.playerGUID)) then
        self:close();
        return;
    end

    local Style = UI:theme().GDKP;
    local playerName = GL:disambiguateName(self.playerGUID, { colorize = true, });
    local copper = GDKPSession:copperOwedToPlayer(self.playerGUID, Session.ID) or 0;

    self.Player:text(playerName);

    if (copper > 0) then
        self.Balance:text((L["You owe %s %s"]):format(playerName, GL:copperToMoney(copper))):themeColor("GDKP", "owed");
    elseif (copper < 0) then
        self.Balance:text((L["%s owes you %s"]):format(playerName, GL:copperToMoney(-copper))):themeColor("GDKP", "owes");
    else
        self.Balance:text(L["Settled"]):themeColor("GDKP", "settled");
    end

    local Trades = {};
    for _, Trade in pairs(GL:tableGet(Session, "GoldLedger", {})[self.playerGUID] or {}) do
        if (type(Trade) == "table") then
            tinsert(Trades, Trade);
        end
    end

    table.sort(Trades, function (a, b)
        return (tonumber(a.createdAt) or 0) > (tonumber(b.createdAt) or 0);
    end);

    self.TradeList:minHeight(#Trades == 0 and Style.tradeRowHeight * 2 + UI:theme().List.padding * 2 or 0);
    self.TradeList:items(Trades);
    self.TradesEmpty:text(#Trades == 0 and L["No gold trades with this player yet"] or "");
    UI:flush();
end

---@param sessionID string
---@param playerGUID string
---@return nil
function Overview:open(sessionID, playerGUID)
    if (not GDKPSession:byID(sessionID) or GL:empty(playerGUID)) then
        return;
    end

    local Window = self:window();

    self.sessionID = sessionID;
    self.playerGUID = playerGUID;
    self.Given:text("");
    self.Received:text("");

    if (not Window:IsShown()) then
        self.isVisible = true;

        GL.Events:register(REFRESH_EVENTS, function ()
            GL:after(.1, "GDKPGoldTradesRefresh", function ()
                self:refresh();
            end);
        end);

        Window:Show();
    end

    self:refresh();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end

--- Kept for older callers
---
---@return table|nil
function Overview:getWindow()
    return self.Window;
end
