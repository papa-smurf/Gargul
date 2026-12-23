local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

---@type GDKP
local GDKP = GL.GDKP;

---@type GDKPPot
local Pot = GDKP.Pot;

---@type GDKPAuction
local Auction = GDKP.Auction;

---@type GDKPAuctioneer
local Auctioneer = GDKP.Auctioneer;

GL.Interface.GDKP = GL.Interface.GDKP or {};

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPAuctioneer_Window";
local QUEUE_GLOBAL_NAME = "GargulUI_GDKPAuctioneerQueue_Window";
local REOPEN_GLOBAL_NAME = "GargulUI_GDKPAuctioneer_Reopen";

-- The old windows' names, so players keep their positions
local IDENTIFIER = "Gargul.Interface.GDKP.Auctioneer.Window";
local REOPEN_POSITION = "Gargul.Interface.GDKP.Auctioneer.Shortcut";

local DEFAULT_ICON = "Interface/Icons/INV_Misc_QuestionMark";
local BUTTON_ASSETS = "Interface/AddOns/Gargul/Assets/Buttons/";
local BUTTON_COOLDOWN = 2;
local WON_ITEMS_WINDOW = 8 * 60 * 60;

-- Queue rows from the right edge: delete button, increment, minimum
local QUEUE_DELETE_SIZE = 20;
local QUEUE_EDGE = 6;
local QUEUE_GAP = 6;

---@class GDKPAuctioneerInterface
---@field Window table|nil Built once, hidden and shown from then on
---@field Queue table|nil The queue panel docked to the right of the window
---@field ReopenButton table|nil
local AuctioneerUI = {
    isVisible = false,

    --[[ INPUT VALUES, GDKP.Auctioneer starts auctions with these ]]
    antiSnipe = nil,
    increment = nil,
    itemLink = nil,
    minimumBid = nil,
    time = nil,

    ---@type string|nil bidder:bid of the selected bid
    selectedBidKey = nil,
};

GL.Interface.GDKP.Auctioneer = AuctioneerUI; ---@type GDKPAuctioneerInterface

-- Shift-click an item into the item box while it has focus. Must stay a post-hook: replacing the global
-- taints every secure path that calls it (e.g. bag item clicks)
hooksecurefunc("HandleModifiedItemClick", function (link)
    if (not AuctioneerUI.isVisible
        or not AuctioneerUI.ItemBox
        or not IsModifiedClick("CHATLINK")
        or type(link) ~= "string"
        or link == ""
    ) then
        return;
    end

    if (GetCurrentKeyBoardFocus() == AuctioneerUI.ItemBox.EditBox) then
        AuctioneerUI:passItemLink(link);
    end
end);

---@param Entry table A bid from Auction.Current.Bids
---@return string
local function bidKey(Entry)
    return ("%s:%s"):format(tostring(Entry.bidder), tostring(Entry.bid));
end

---@return boolean
local function runningByMe()
    return Auction.inProgress and Auction:startedByMe() and true or false;
end

---@return boolean
local function queuesEnabled()
    return not Settings:get("GDKP.disableQueues");
end

--- The queued items in auction order
---
---@return table
local function sortedQueue()
    local Queue = {};

    for _, Entry in pairs(Auction.Queue or {}) do
        if (type(Entry) == "table" and type(Entry.itemLink) == "string") then
            table.insert(Queue, Entry);
        end
    end

    table.sort(Queue, function (a, b)
        return (a.order or 0) < (b.order or 0);
    end);

    return Queue;
end

--[[ PUBLIC API ]]

---@return table|nil The window, nil when the player isn't allowed to auction
function AuctioneerUI:open()
    if (GL.User.isInGroup
        and not GL.User.isMasterLooter
        and not GL.User.hasAssist
    ) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return;
    end

    local Window = self:build();

    Window:compact(false);
    Window:Show();
    Window:Raise();
    self:refresh();
    UI:flush();

    return Window;
end

---@return nil
function AuctioneerUI:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end

---@return table|nil
function AuctioneerUI:getWindow()
    return self.Window;
end

--- Switch to the compact view, e.g. when an auction starts
---
---@return nil
function AuctioneerUI:minimize()
    if (self.Window and self.Window:IsShown()) then
        self.Window:compact(true);
    end
end

--- Make an item the one to auction, without the per item minimum and increment it uses the stored ones
---
---@param itemLink string
---@param minimum? number
---@param increment? number
---@return nil
function AuctioneerUI:setItemByLink(itemLink, minimum, increment)
    self:build();

    GL:onItemLoadDo(itemLink, function (Details)
        if (not Details) then
            return;
        end

        minimum = tonumber(minimum);
        increment = tonumber(increment);

        if (not minimum or not increment) then
            local PerItemSettings = GDKP:settingsForItemID(Details.id) or {};

            minimum = minimum or PerItemSettings.minimum;
            increment = increment or PerItemSettings.increment;
        end

        self.itemLink = itemLink;
        self.selectedBidKey = nil;
        self.MinInput:text(minimum);
        self.IncInput:text(increment);
        self.minimumBid = tonumber(minimum);
        self.increment = tonumber(increment);
        self.ItemIcon:item(Details.link);
        self.CompactIcon:item(Details.link);
        self.ItemBox:text(Details.link);
        self.CompactName:text(Details.link);

        self:refreshCompactInfo();
        self:updateWidgets();
    end);
end

---@return nil
function AuctioneerUI:clearItem()
    if (not self.Window) then
        return;
    end

    self.itemLink = nil;
    self.selectedBidKey = nil;
    self.MinInput:text("");
    self.IncInput:text("");
    self.ItemIcon:texture(DEFAULT_ICON);
    self.CompactIcon:texture(DEFAULT_ICON);
    self.ItemBox:text("");
    self.CompactName:text(L["Auctioneer"]);

    self:refreshCompactInfo();
    self:updateWidgets();
end

--- Accept a typed, dropped or shift-clicked item (link or ID)
---
---@param itemLink string|number
---@return nil
function AuctioneerUI:passItemLink(itemLink)
    local itemID = tonumber(strtrim(tostring(itemLink)));

    if (itemID) then
        GL:onItemLoadDo(itemID, function (Details)
            if (Details and Details.link) then
                self:passItemLink(Details.link);
            end
        end);

        return;
    end

    if (itemLink == self.itemLink) then
        return;
    end

    Auctioneer:setItemByLink(itemLink);
end

--- Refresh everything that's shown
---
---@return nil
function AuctioneerUI:refresh()
    if (not self.Window) then
        return;
    end

    self:refreshPot();
    self:refreshBids();
    self:refreshQueue();
    self:updateWidgets();
end

---@return nil
function AuctioneerUI:refreshPot()
    if (not self.Window) then
        return;
    end

    self.PotText:text(("%s: |c%s%s%s|r"):format(L["Pot"], UI:hex(UI:color("accent")), Pot:total(), L["g"]));
    self:refreshCompactInfo();
end

--- The bid that gets awarded, the top bid unless the player picked another one
---
---@return table|nil An entry of Auction.Current.Bids
function AuctioneerUI:selectedBid()
    if (not self.selectedBidKey) then
        return;
    end

    for _, Entry in pairs(GL:tableGet(Auction, "Current.Bids", {})) do
        if (type(Entry) == "table" and bidKey(Entry) == self.selectedBidKey) then
            return Entry;
        end
    end
end

---@return nil
function AuctioneerUI:refreshBids()
    if (not self.Window) then
        return;
    end

    local Bids = {};
    for _, Entry in pairs(GL:tableGet(Auction, "Current.Bids", {})) do
        if (type(Entry) == "table" and tonumber(Entry.bid)) then
            table.insert(Bids, Entry);
        end
    end

    table.sort(Bids, function (a, b)
        return tonumber(a.bid) > tonumber(b.bid);
    end);

    -- While bids come in the selection follows the top bid, a manual pick sticks once the auction stops
    if (Bids[1] and (Auction.inProgress or not self:selectedBid())) then
        self.selectedBidKey = bidKey(Bids[1]);
    elseif (not Bids[1]) then
        self.selectedBidKey = nil;
    end

    self.BidList:items(Bids);
    self.NoBids:shown(#Bids == 0);
    self.BidCount:text(#Bids > 0 and #Bids or "");

    self:refreshCompactInfo();
    self:updateWidgets();
end

--- Called when an auction we started begins
---
---@return nil
function AuctioneerUI:auctionStarted()
    if (not self.Window) then
        return;
    end

    local remaining = Auction:timeRemaining() or tonumber(Auction.Current.duration) or 0;
    self.Bar:start(math.max(tonumber(Auction.Current.duration) or 0, remaining), remaining);

    GL:cancelTimer(self.CountdownTimer);
    self.CountdownTimer = GL:interval(.2, "GDKP.Auctioneer.CountdownTimer", function ()
        self:tick();
    end);

    self:refreshBids();

    if (not self.isVisible) then
        self:openAuctioneerShortcut();
    elseif (Settings:get("GDKP.minimizeAuctioneerOnStart")) then
        self:minimize();
    end
end

---@return nil
function AuctioneerUI:auctionStopped()
    GL:cancelTimer(self.CountdownTimer);

    if (not self.Window) then
        return;
    end

    self.Bar:pause();
    self:updateWidgets();
    self:refreshReopenButton();
end

--- Follow the auction's timer, anti snipe and the +10/-10 buttons move it
---
---@return nil
function AuctioneerUI:tick()
    local remaining = Auction:timeRemaining();

    if (not remaining or not Auction.inProgress) then
        GL:cancelTimer(self.CountdownTimer);
        self:updateWidgets();
        return;
    end

    remaining = math.max(remaining, 0);

    if (math.abs(self.Bar:remaining() - remaining) > 1.5) then
        self.Bar:start(math.max(self.Bar.duration or 0, remaining), remaining);
    end

    self:refreshReopenButton();
end

--- Enable, disable, show and hide everything based on the auction state
---
---@return nil
function AuctioneerUI:updateWidgets()
    if (not self.Window) then
        return;
    end

    local running = runningByMe();
    local busy = Auction.inProgress and true or false;
    local hasItem = self.itemLink ~= nil;
    local queued = queuesEnabled() and GL:count(Auction.Queue or {}) > 0;
    local compact = self.Window.isCompact;

    self.StartButton:shown(not running):enabled(not busy and (hasItem or queued));
    self.StopButton:shown(running);
    self.CompactStop:shown(running);
    self.ItemBox:enabled(not busy);
    self.MinInput:enabled(not busy);
    self.IncInput:enabled(not busy);
    self.TimeInput:enabled(not busy);
    self.SnipeInput:enabled(not busy);

    self.Countdown:shown(running);
    self.CountdownActions:shown(running and not compact);

    self.AwardButton:enabled(hasItem and not busy);
    self.DisenchantButton:enabled(hasItem and not busy);
    self.ClearButton:enabled(not busy);
    self.NextButton:enabled(queued and not busy);

    self.QueueButton:shown(queuesEnabled());
    self.QueueButton:text(("%s (%d)"):format(L["Queue"], GL:count(Auction.Queue or {})));

    -- The delete buttons follow the auction state
    self.BidList:refresh();
end

--[[ ACTIONS ]]

--- Lock a button for a moment after it's used, so spam clicks don't send the same announcement twice
---
---@param Button table
---@param action function Returns true when it did something
---@return nil
local function throttled(Button, action)
    if (not action()) then
        return;
    end

    Button:enabled(false);
    GL:after(BUTTON_COOLDOWN, nil, function ()
        Button:enabled(true);
    end);
end

---@param Entry table
---@return nil
function AuctioneerUI:deleteBid(Entry)
    if (not Entry) then
        return;
    end

    if (Auction.inProgress) then
        self.Toast = self.Toast or UI.Toast();
        self.Toast:show(L["Stop the auction first!"], self.Window, "danger");

        return;
    end

    Auctioneer:removePlayerBid(Entry.bidder, Entry.bid);
end

--- Open a settings section, the window comes back when the settings close
---
---@param section string
---@return nil
function AuctioneerUI:openSettings(section)
    self:close();

    Settings:draw(section, function ()
        self:open();
    end);
end

--[[ BIDS ]]

---@param Row table
---@return nil
function AuctioneerUI:buildBidRow(Row)
    Row.Delete = UI.Button(Row):variant("ghost"):glyph("close"):size(20, 20)
        :point("RIGHT", Row, "RIGHT", -6, 0)
        :tooltip(L["Delete bid. Auction must be stopped first!"])
        :onClick(function ()
            self:deleteBid(Row.Item);
        end);

    Row.BidText = UI.Text(Row):font("bold"):color("accent"):justify("RIGHT"):width(110)
        :point("RIGHT", Row.Delete, "LEFT", -8, 0);

    Row.NameText = UI.Text(Row);
    Row.NameText:SetPoint("LEFT", Row, "LEFT", 12, 0);
    Row.NameText:SetPoint("RIGHT", Row.BidText, "LEFT", -8, 0);

    Row:HookScript("OnEnter", function ()
        self:bidTooltip(Row);
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);
    end);
end

---@param Row table
---@param Entry table
---@return nil
function AuctioneerUI:fillBidRow(Row, Entry)
    Row.selected = bidKey(Entry) == self.selectedBidKey;
    Row.NameText:text(GL:formatPlayerName(Entry.bidder)):color(UI:classColor(GL:tableGet(Entry, "Bidder.class")));
    Row.BidText:text(GL:goldToMoney(Entry.bid));
    Row.Delete:enabled(not Auction.inProgress);
end

--- The items the bidder won in the last 8 hours
---
---@param Row table
---@return nil
function AuctioneerUI:bidTooltip(Row)
    local Entry = Row.Item;

    if (not Entry or not Entry.bidder) then
        return;
    end

    local ItemsWon = GL.AwardedLoot:byWinner(Entry.bidder, GetServerTime() - WON_ITEMS_WINDOW);

    if (GL:empty(ItemsWon)) then
        return;
    end

    local Lines = { (L["Items won by %s:"]):format(GL:formatPlayerName(Entry.bidder)), " ", };
    for _, Award in pairs(ItemsWon) do
        table.insert(Lines, Award.itemLink);
    end

    Row.tooltipAnchor = "ANCHOR_RIGHT";
    UI:showTooltip(Row, Lines);
end

--[[ COMPACT VIEW ]]

--- The top bid, or the pot while nobody bid
---
---@return nil
function AuctioneerUI:refreshCompactInfo()
    if (not self.CompactInfo) then
        return;
    end

    local TopBid = GL:tableGet(Auction, "Current.TopBid", {});

    if (Auction.inProgress and TopBid.bid) then
        local Bidder = TopBid.Bidder or {};
        local name = ("|c%s%s|r"):format(UI:hex(UI:classColor(Bidder.class)), GL:formatPlayerName(Bidder.name or "?"));

        self.CompactInfo:text((L["Top bid: %s by %s"]):format(GL:goldToMoney(TopBid.bid), name));
        return;
    end

    self.CompactInfo:text(self.PotText:getText());
end

---@param compact boolean
---@return nil
function AuctioneerUI:applyCompact(compact)
    self.CompactHeader:shown(compact);

    for _, Section in ipairs(self.FullSections) do
        Section:shown(not compact);
    end

    if (compact and self.Menu) then
        self.Menu:Hide();
    end

    self:showQueue(not compact and Settings:get("GDKP.showQueueWindow"));
    self:updateWidgets();
end

--[[ MENU ]]

---@return table
function AuctioneerUI:menu()
    if (self.Menu) then
        return self.Menu;
    end

    local Menu = UI.Menu();
    self.Menu = Menu;

    local function toggle(setting)
        return function ()
            return Settings:get(setting) and true or false;
        end, function (checked)
            Settings:set(setting, checked);
        end;
    end

    Menu:item(L["Open GDKP"], function ()
        GL.Interface.GDKP.Overview:open();
    end);
    Menu:divider();
    Menu:label(L["Settings"]);
    Menu:check(L["Auto award"], toggle("GDKP.autoAwardViaAuctioneer"));
    Menu:check(L["Announce incoming bids"], toggle("GDKP.announceNewBid"));
    Menu:check(L["Add dropped loot to queue"], toggle("GDKP.addDropsToQueue"));
    Menu:check(L["Minimize on start"], toggle("GDKP.minimizeAuctioneerOnStart"));
    Menu:check(L["Minimize on award"], toggle("GDKP.minimizeAuctioneerOnAward"));
    Menu:divider();
    Menu:scale(L["Window Scale"], function ()
        return Settings:get("GDKP.auctioneerScale");
    end, function (scale)
        Settings:set("GDKP.auctioneerScale", scale);
        self.Window:rescale(scale);

        if (self.Queue) then
            self.Queue:SetScale(scale);
            GL.Interface.GDKP.Overview:anchor(self.Queue, false, self.Window);
        end
    end);
    Menu:divider();
    Menu:item(L["All Settings"], function ()
        self:openSettings("GDKP");
    end);

    return Menu;
end

--[[ CONSTRUCTION ]]

---@return nil
function AuctioneerUI:handleShow()
    self.isVisible = true;
    self:closeAuctioneerShortcut();
    self:showQueue(not self.Window.isCompact and Settings:get("GDKP.showQueueWindow"));
end

--- Close the menu and queue along with the window, and offer a way back while our auction runs
---
---@return nil
function AuctioneerUI:handleHide()
    self.isVisible = false;

    if (self.Menu) then
        self.Menu:Hide();
    end

    if (self.Queue) then
        self.Queue:Hide();
    end

    if (self.Toast) then
        self.Toast:dismiss();
    end

    if (runningByMe()) then
        self:openAuctioneerShortcut();
    end
end

--- Minimum, increment, time and anti snipe: a labeled input each, equally wide
---
---@param Parent table
---@param label string
---@param help? string
---@return table
local function field(Parent, label, help)
    local Column = UI.Stack(Parent):gap("xs"):grow(true, 0);
    GL.Interface.GDKP.Overview:fieldLabel(Column, label, help);

    return UI.Input(Column);
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function AuctioneerUI:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().GDKP;

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Auctioneer"])
        :width(Style.auctioneerWidth, Style.auctioneerCompactWidth)
        :minimizable(true)
        :onCompact(function (_, compact)
            self:applyCompact(compact);
        end);
    Window.Minimize:tooltip(L["Minimize"]);
    Window.Restore:tooltip(L["Restore"]);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("GDKP.auctioneerScale")) or 1);
    self.Window = Window;

    table.insert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnShow", function ()
        self:handleShow();
    end);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        self:menu():toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);

    local Help = UI.Help(Window.Actions):tooltip({
        L["Tutorial"],
        strtrim((L["\n|c00A79EFF%s items in bags, loot windows or even on links in your chat to add them to the auction queue.\nWant to directly sell an item without bidding? Use |c00A79EFF%s\n\nYou can open the %s window directly by typing |c00A79EFF/gl auction\n\nGargul tracks |c00FF0000ALL gold traded. Don't want a trade to be a part of this GDKP session? Check the \"Exclude from GDKP\" checkbox when trading!\n\n|c00FFF569Did you know?\nAwarded items will automatically be added to the trade window\nGargul can also handle auto looting for you. Check it out with |c00A79EFF/gl pm\n"]):format(
            Settings:get("ShortcutKeys.rollOffOrAuction"),
            Settings:get("ShortcutKeys.award"),
            L["Auction"]
        )),
    });
    Window.Actions:add(Help, 1);

    local Body = Window.Body;

    --[[
        COMPACT HEADER: item, top bid or pot, stop and the restore/close buttons
    ]]
    self.CompactHeader = UI.Row(Body):gap("sm"):shown(false);
    self.CompactIcon = UI.ItemIcon(self.CompactHeader):size(28, 28):texture(DEFAULT_ICON):interactive();
    local CompactText = UI.Stack(self.CompactHeader):gap("xxs"):grow();
    self.CompactName = UI.Text(CompactText):font("bold"):text(L["Auctioneer"]);
    self.CompactInfo = UI.Text(CompactText):size("sm"):color("muted");
    self.CompactStop = UI.Button(self.CompactHeader):text(L["Stop"]):onClick(function ()
        Auctioneer:stop();
    end);
    self.CompactHeader:add(Window.CompactActions);
    Window:dragHandle(self.CompactHeader);

    --[[
        ITEM, START AND STOP
    ]]
    local ItemRow = UI.Row(Body):gap("sm");

    self.ItemIcon = UI.ItemIcon(ItemRow):size(Style.auctioneerIconSize, Style.auctioneerIconSize):texture(DEFAULT_ICON):interactive():tooltip(function (Owner)
        if (self.itemLink) then
            UI:itemTooltip(Owner, self.itemLink);
            return;
        end

        UI:showTooltip(Owner, L["Drag and drop or shift+click an item in the box on the right"]);
    end);

    self.ItemBox = UI.Input(ItemRow, "GargulUI_GDKPAuctioneer_Item"):placeholder(L["Item"]):grow();
    self.ItemBox.EditBox:SetMaxLetters(0); -- Item links are long
    self.ItemBox.EditBox:HookScript("OnTextChanged", function (_, userInput)
        local text = strtrim(self.ItemBox:getText());

        if (userInput and GL:getItemIDFromLink(text)) then
            self:passItemLink(text);
        end
    end);
    self.ItemBox:onSubmit(function (Input, text)
        text = strtrim(text);

        if (text ~= "") then
            self:passItemLink(text);
        end

        Input:clearFocus();
    end);

    local onDrop = function (itemID, itemLink)
        self:passItemLink(itemLink or itemID);
    end;
    GL.Interface.ItemPicker.acceptDrops(self.ItemBox.EditBox, onDrop);
    GL.Interface.ItemPicker.acceptDrops(self.ItemIcon, onDrop);

    self.StartButton = UI.Button(ItemRow, "GargulUI_GDKPAuctioneer_Start"):text(L["Start"]):variant("primary"):onClick(function ()
        Auctioneer:start(true);
    end);
    self.StopButton = UI.Button(ItemRow, "GargulUI_GDKPAuctioneer_Stop"):text(L["Stop"]):variant("primary"):shown(false):onClick(function ()
        Auctioneer:stop();
    end);

    --[[
        MINIMUM, INCREMENT, TIME AND ANTI SNIPE
    ]]
    local Fields = UI.Row(Body):gap("sm"):align("start");
    local precision = Settings:get("GDKP.precision");

    self.MinInput = field(Fields, L["Minimum"]);
    self.MinInput.EditBox:HookScript("OnTextChanged", function ()
        self.minimumBid = tonumber(self.MinInput:getText());
    end);
    self.IncInput = field(Fields, L["Increment"]);
    self.IncInput.EditBox:HookScript("OnTextChanged", function ()
        self.increment = tonumber(self.IncInput:getText());
    end);

    -- Gold without decimals is a whole number
    if (not GL:higherThanZero(precision)) then
        self.MinInput.EditBox:SetNumeric(true);
        self.IncInput.EditBox:SetNumeric(true);
    end

    self.TimeInput = field(Fields, L["Time"]);
    self.TimeInput.EditBox:SetNumeric(true);
    self.TimeInput.EditBox:HookScript("OnTextChanged", function ()
        self.time = tonumber(self.TimeInput:getText());
    end);
    self.TimeInput:text(Settings:get("GDKP.time"));

    self.SnipeInput = field(Fields, L["Anti Snipe"], strtrim(L["\n\nAn Anti Snipe value of 10 means that any bid that comes in with\nless than 10 seconds left will reset the timer back to 10 seconds\n\nYou can leave this empty or set to 0 to disable Anti Snipe completely.\nAnti Snipe values less than 5 are not supported\n\n"]));
    self.SnipeInput.EditBox:SetNumeric(true);
    self.SnipeInput.EditBox:HookScript("OnTextChanged", function ()
        self.antiSnipe = tonumber(self.SnipeInput:getText());
    end);
    self.SnipeInput:text(Settings:get("GDKP.antiSnipe"));

    --[[
        COUNTDOWN, shown while our auction runs
    ]]
    self.Countdown = UI.Row(Body):gap("sm"):shown(false);
    self.Bar = UI.ProgressBar(self.Countdown):grow():onTick(function (Bar, remaining)
        self.TimeText:text(("%d%s"):format(math.ceil(remaining), L["s"])):color(Bar.currentColor);
    end);
    self.TimeText = UI.Text(self.Countdown):font("bold"):color("accent"):justify("RIGHT"):width(36);

    self.CountdownActions = UI.Row(self.Countdown):gap("xs");
    local Extend = UI.Button(self.CountdownActions):text(L["+10"]);
    Extend:onClick(function ()
        throttled(Extend, function ()
            return Auctioneer:extend();
        end);
    end);
    local Shorten = UI.Button(self.CountdownActions):text(L["-10"]);
    Shorten:onClick(function ()
        throttled(Shorten, function ()
            return Auctioneer:shorten();
        end);
    end);
    local FinalCall = UI.Button(self.CountdownActions):text(L["Final Call"]);
    FinalCall:onClick(function ()
        throttled(FinalCall, function ()
            return Auctioneer:finalCall();
        end);
    end);

    --[[
        BIDS
    ]]
    local BidSection = UI.Stack(Body):gap("xs");

    local BidHeader = UI.Row(BidSection):gap("xs");
    UI.Text(BidHeader):text(L["Bids"]):size("sm"):color("muted");
    self.BidCount = UI.Text(BidHeader):size("sm"):color("dim");
    UI.Spacer(BidHeader);
    self.PotText = UI.Text(BidHeader):size("sm"):color("muted");

    self.BidList = UI.List(BidSection)
        :maxRows(Style.auctioneerBidRows)
        :rowBuilder(function (Row)
            self:buildBidRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillBidRow(Row, Entry);
        end)
        :onRowClick(function (Row)
            if (Row.Item) then
                self.selectedBidKey = bidKey(Row.Item);
                self.BidList:refresh();
            end
        end);
    self.BidList:items({});

    self.NoBids = UI.Text(self.BidList):text(L["No bids"]):color("muted");
    self.NoBids:SetPoint("CENTER");

    -- Room for every visible row, so the window doesn't jump when bids come in
    BidHeader.applyStyle = function (_, Theme)
        self.BidList:minHeight(Theme.List.padding * 2 + Theme.GDKP.auctioneerBidRows * Theme.List.rowHeight);
    end;
    BidHeader:restyle();

    --[[
        AWARDING
    ]]
    local Actions = UI.Row(Body):gap("sm");

    self.AwardButton = UI.Button(Actions, "GargulUI_GDKPAuctioneer_Award"):text(L["Award"]):variant("primary"):grow(true, 0):onClick(function ()
        Auctioneer:award();
    end);
    self.DisenchantButton = UI.Button(Actions):text(L["Disenchant"]):grow(true, 0):onClick(function ()
        Auctioneer:disenchant(self.itemLink);
    end);
    self.ClearButton = UI.Button(Actions):text(L["Clear"]):grow(true, 0):onClick(function ()
        Auctioneer:clear();
    end);
    self.NextButton = UI.Button(Actions):text(L["Next"]):grow(true, 0):onClick(function ()
        Auctioneer:popFromQueue(true);
    end);

    --[[
        MULTI AUCTIONS AND THE QUEUE
    ]]
    local Footer = UI.Row(Body):gap("sm");

    UI.Button(Footer):variant("link"):text(L["Check out Multi Auctions!"])
        :tooltip(strtrim(L["\n\nWith multi auctions (or batch auctions) you can auction off as many items as you want at once!\nThis speeds up your raid nights immensely and makes for a seamless experience for your raiders\n\nAll tradable items still in your inventory can automatically be auctioned with 'Fill from inventory'\nGive it a shot!\n\n|c00808080There is but one con: in order for people to partake in a batch auction raiders will need Gargul!\n\n"]))
        :onClick(function ()
            self:close();
            GL.Commands:call("multiauction");
        end);
    UI.Spacer(Footer);
    self.QueueButton = UI.Button(Footer):tooltip(L["Show/Hide Queue"]):onClick(function ()
        self:toggleQueue();
    end);

    self.FullSections = { ItemRow, Fields, BidSection, Actions, Footer, };

    self:registerEvents();
    self:clearItem();
    self:applyCompact(false);

    return Window;
end

---@return nil
function AuctioneerUI:registerEvents()
    GL.Events:register({
        { "GDKPAuctioneerUIAuctionChanged", "GL.GDKP_AUCTION_CHANGED", },
        { "GDKPAuctioneerUISessionChanged", "GL.GDKP_SESSION_CHANGED", },
        { "GDKPAuctioneerUIActiveSessionChanged", "GL.GDKP_ACTIVE_SESSION_CHANGED", },
    }, function ()
        GL:after(.1, "GDKPAuctioneerUIPotRefresh", function ()
            self:refreshPot();
        end);
    end);

    GL.Events:register("GDKPAuctioneerUIQueueUpdated", "GL.GDKP_QUEUE_UPDATED", function ()
        self:refreshQueue();
    end);

    GL.Events:register({
        { "GDKPAuctioneerUIQueueHalted", "GL.SETTING_CHANGED.GDKP.queueIsHalted", },
        { "GDKPAuctioneerUIQueuesDisabled", "GL.SETTING_CHANGED.GDKP.disableQueues", },
    }, function ()
        self:refreshQueue();
        self:applyCompact(self.Window.isCompact);
    end);
end

--[[ QUEUE ]]

---@return boolean
function AuctioneerUI:queueShown()
    return self.Queue ~= nil and self.Queue:IsShown();
end

--- Show or hide the queue panel next to the window
---
---@param show boolean
---@return nil
function AuctioneerUI:showQueue(show)
    show = show and queuesEnabled() and self.Window and self.Window:IsShown() and not self.Window.isCompact;

    if (not show) then
        if (self.Queue) then
            self.Queue:Hide();
        end

        return;
    end

    self:buildQueue():Show();
    self:refreshQueue();
end

---@return nil
function AuctioneerUI:toggleQueue()
    if (not queuesEnabled()) then
        GL:warning(L["You disabled GDKP queues"]);
        return;
    end

    local show = not self:queueShown();

    Settings:set("GDKP.showQueueWindow", show);
    self:showQueue(show);
end

---@return nil
function AuctioneerUI:refreshQueue()
    if (not self.Window) then
        return;
    end

    self:updateWidgets();

    if (not self.Queue) then
        return;
    end

    local Items = sortedQueue();

    self.QueueList:items(Items);
    self.QueueEmpty:shown(#Items == 0);
    self.HaltButton:text(Settings:get("GDKP.queueIsHalted") and L["Resume"] or L["Halt"]);
    self.NoBidsAction:value(Settings:get("GDKP.queuedAuctionNoBidsAction"));
end

--- SoftRes or TMB data changed, the glows on queued items follow it
---
---@return nil
function AuctioneerUI:refreshIconGlows()
    if (self.QueueList) then
        self.QueueList:refresh();
    end
end

--- Queue rows from right to left: delete, increment, minimum. Returns the right offset of each
---
---@return number, number, number
local function queueColumns()
    local inputWidth = UI:theme().GDKP.queueInputWidth;
    local increment = QUEUE_EDGE + QUEUE_DELETE_SIZE + QUEUE_GAP;
    local minimum = increment + inputWidth + QUEUE_GAP;

    return QUEUE_EDGE, increment, minimum;
end

--- Where the dragged row would go, from the cursor's height over the list
---
---@return number|nil
function AuctioneerUI:queueDropIndex()
    local List = self.QueueList;
    local top = List:GetTop();

    if (not top or #List.Items == 0) then
        return;
    end

    local _, y = GetCursorPosition();
    y = y / List:GetEffectiveScale();

    local slot = math.floor((top - y - UI:theme().List.padding) / List:currentRowHeight()) + 1;
    slot = math.max(1, math.min(slot, List.maxRowsValue));

    return math.max(1, math.min(slot + List.offset, #List.Items));
end

---@param Row table
---@return nil
function AuctioneerUI:startQueueDrag(Row)
    if (not Row.Item) then
        return;
    end

    self.draggedIdentifier = Row.Item.identifier;
    self.QueueList:SetScript("OnUpdate", function ()
        local index = self:queueDropIndex();

        if (index ~= self.dropIndex) then
            self.dropIndex = index;
            self.QueueList:refresh();
        end
    end);
end

---@return nil
function AuctioneerUI:stopQueueDrag()
    local identifier, index = self.draggedIdentifier, self.dropIndex;

    self.QueueList:SetScript("OnUpdate", nil);
    self.draggedIdentifier, self.dropIndex = nil, nil;

    local Target = index and self.QueueList.Items[index];
    if (identifier and Target and Target.identifier ~= identifier) then
        Auction:reorderQueueItem(identifier, Target.identifier);
    end

    self:refreshQueue();
end

--- Store an edited minimum or increment on the queued item, raiders see it when they prebid
---
---@param Row table
---@param key string minimumBid or increment
---@param text string
---@return nil
local function storeQueueValue(Row, key, text)
    local Entry = Row.Item and Auction.Queue[Row.Item.identifier];
    local value = tonumber(text);

    if (not Entry or not value) then
        return;
    end

    Entry[key] = value;
    Auction:broadcastQueue();
end

---@param Row table
---@return nil
function AuctioneerUI:buildQueueRow(Row)
    local Style = UI:theme().GDKP;
    local deleteRight, incrementRight, minimumRight = queueColumns();

    Row.Icon = UI.ItemIcon(Row):size(Style.queueIconSize, Style.queueIconSize):interactive()
        :point("LEFT", Row, "LEFT", 8, 0);
    Row.Boe = UI.Chip(Row):variant("boe"):text(L["BOE"]);
    Row.Boe:SetSize(Row.Boe:naturalSize());

    Row.Delete = UI.Button(Row):variant("ghost"):glyph("close"):size(QUEUE_DELETE_SIZE, QUEUE_DELETE_SIZE)
        :point("RIGHT", Row, "RIGHT", -deleteRight, 0)
        :tooltip(L["Delete"])
        :onClick(function ()
            if (Row.Item) then
                Auction:removeFromQueue(Row.Item.identifier);
                self:refreshQueue();
            end
        end);

    Row.IncInput = UI.Input(Row):size(Style.queueInputWidth, UI:theme().Input.height - 4)
        :point("RIGHT", Row, "RIGHT", -incrementRight, 0);
    Row.IncInput.EditBox:HookScript("OnTextChanged", function (_, userInput)
        if (userInput) then
            storeQueueValue(Row, "increment", Row.IncInput:getText());
        end
    end);

    Row.MinInput = UI.Input(Row):size(Style.queueInputWidth, UI:theme().Input.height - 4)
        :point("RIGHT", Row, "RIGHT", -minimumRight, 0);
    Row.MinInput.EditBox:HookScript("OnTextChanged", function (_, userInput)
        if (userInput) then
            storeQueueValue(Row, "minimumBid", Row.MinInput:getText());
        end
    end);

    Row.Name = UI.Text(Row);
    Row.Name:SetPoint("RIGHT", Row.MinInput, "LEFT", -QUEUE_GAP, 0);

    Row:RegisterForDrag("LeftButton");
    Row:SetScript("OnDragStart", function ()
        self:startQueueDrag(Row);
    end);
    Row:SetScript("OnDragStop", function ()
        self:stopQueueDrag();
    end);
end

---@param Row table
---@param Entry table
---@param index number
---@return nil
function AuctioneerUI:fillQueueRow(Row, Entry, index)
    local bindType = select(14, GL.GetItemInfo(Entry.itemLink));
    local isBOE = bindType ~= nil and not GL:inTable({ Enum.ItemBind.OnAcquire, Enum.ItemBind.Quest, }, bindType);

    -- While dragging, the marker shows where the item goes
    Row.selected = self.dropIndex == index and self.draggedIdentifier ~= nil;
    Row:SetAlpha(self.draggedIdentifier == Entry.identifier and .5 or 1);

    Row.Icon:item(Entry.itemLink);
    Row.Boe:SetShown(isBOE);
    Row.Boe:ClearAllPoints();
    Row.Boe:SetPoint("LEFT", Row.Icon, "RIGHT", 6, 0);
    Row.Name:ClearAllPoints();
    Row.Name:SetPoint("LEFT", isBOE and Row.Boe or Row.Icon, "RIGHT", 6, 0);
    Row.Name:SetPoint("RIGHT", Row.MinInput, "LEFT", -QUEUE_GAP, 0);
    Row.Name:text(Entry.itemLink);

    -- Don't overwrite what the player is typing
    if (not Row.MinInput.hasFocus) then
        Row.MinInput:text(Entry.minimumBid);
    end

    if (not Row.IncInput.hasFocus) then
        Row.IncInput:text(Entry.increment);
    end

    GL:stopHighlight(Row.Icon);
    GL:highlightItem(Row.Icon, Entry.itemLink, { dots = 7, speed = .2, width = 1, length = 5, });
end

--- The queue panel, docked to the right of the window
---
---@return table
function AuctioneerUI:buildQueue()
    if (self.Queue) then
        return self.Queue;
    end

    local Style = UI:theme().GDKP;
    local Overview = GL.Interface.GDKP.Overview;

    local Panel = UI.Window("GDKPAuctioneerQueue", QUEUE_GLOBAL_NAME):title(L["Queue"]):width(Style.queueWidth);
    Panel.ownedByGargul = true;
    Panel:onClose(function ()
        Settings:set("GDKP.showQueueWindow", false);
        Panel:Hide();
    end);
    Overview:dock(Panel, self.Window);
    self.Queue = Panel;

    Panel.Actions:add(UI.Help(Panel.Actions):tooltip({
        ("%s %s"):format(L["Queue"], L["Info"]),
        strtrim((L["\n|c00A79EFF%s items in bags, loot windows or even on links in your chat to add them to this auction queue.\nItems in the queue will automatically be auctioned off once your current auction is done. Click the '%s' button to prevent this.\n\nWant Gargul to automatically award or disenchant auctions for you? Open the settings wheel on the left side!\n\n|c00FFF569Did you know?\nYou can move items around with drag and drop\nItems will be remembered, even when you |c00A79EFF/reload\nQueued items are automatically shown to raiders who have Gargul so they can prebid\nGargul can also handle auto looting for you. Check it out with |c00A79EFF/gl pm\n"]):format(
            Settings:get("ShortcutKeys.rollOffOrAuction"),
            L["Halt"]
        )),
    }), 1);

    local Body = Panel.Body;
    local Section = UI.Stack(Body):gap("xs");

    -- Column labels line up with the row inputs, rows sit 1 pixel inside the list's border
    local Columns = CreateFrame("Frame", nil, Section);
    UI:adopt(Columns, Section):height(16);
    local _, incrementRight, minimumRight = queueColumns();
    UI.Text(Columns):text(L["Item"]):size("sm"):color("muted"):point("LEFT", Columns, "LEFT", 9, 0);
    self.QueueMinLabel = UI.Text(Columns):text(L["Minimum"]):size("sm"):color("muted"):width(Style.queueInputWidth);
    self.QueueIncLabel = UI.Text(Columns):text(L["Increment"]):size("sm"):color("muted"):width(Style.queueInputWidth);

    self.QueueList = UI.List(Section)
        :rowHeight(Style.queueRowHeight)
        :maxRows(Style.queueRows)
        :rowBuilder(function (Row)
            self:buildQueueRow(Row);
        end)
        :rowFiller(function (Row, Entry, index)
            self:fillQueueRow(Row, Entry, index);
        end);
    self.QueueList:items({});

    -- The labels follow the scrollbar, it moves the rows' right edge
    local placeLabels = function ()
        local inset = self.QueueList:rowInset();

        self.QueueMinLabel:ClearAllPoints();
        self.QueueMinLabel:SetPoint("RIGHT", Columns, "RIGHT", -(minimumRight + inset), 0);
        self.QueueIncLabel:ClearAllPoints();
        self.QueueIncLabel:SetPoint("RIGHT", Columns, "RIGHT", -(incrementRight + inset), 0);
    end;
    hooksecurefunc(self.QueueList, "refresh", placeLabels);
    placeLabels();

    self.QueueEmpty = UI.Text(self.QueueList):text(L["Queue is empty"]):color("muted");
    self.QueueEmpty:SetPoint("CENTER");

    Columns.applyStyle = function (_, Theme)
        self.QueueList:minHeight(Theme.List.padding * 2 + 4 * Theme.GDKP.queueRowHeight);
    end;
    Columns:restyle();

    local Actions = GL.Data.Constants.GDKP.QueuedAuctionNoBidsActions;
    local NoBidsRow = UI.Row(Body):gap("sm");
    UI.Text(NoBidsRow):text(L["When no one bids do:"]):size("sm"):color("muted"):grow();
    self.NoBidsAction = UI.Select(NoBidsRow):options({
        { value = Actions.NOTHING, text = L["Nothing"], },
        { value = Actions.SKIP, text = L["Skip"], },
        { value = Actions.DISENCHANT, text = L["Disenchant"], },
    }):onChange(function (_, value)
        Settings:set("GDKP.queuedAuctionNoBidsAction", value);
    end);

    local Buttons = UI.Row(Body):gap("sm");
    self.HaltButton = UI.Button(Buttons):grow(true, 0):onClick(function ()
        Auctioneer:toggleQueueStatus();
        self:refreshQueue();
    end);
    UI.Button(Buttons):text(L["Clear"]):grow(true, 0):onClick(function ()
        Auctioneer:clearQueue();
        self:refreshQueue();
    end);

    return Panel;
end

--[[ REOPEN BUTTON ]]

--- Close the button that reopens the auctioneer
---
---@return table|nil
function AuctioneerUI:closeAuctioneerShortcut()
    if (self.ReopenButton) then
        self.ReopenButton:Hide();
    end

    return self.ReopenButton;
end

--- Offer a way back to the window when it's closed while our auction runs, common in hectic situations
---
---@return table|nil
function AuctioneerUI:openAuctioneerShortcut()
    if (self.isVisible) then
        return;
    end

    if (not self.ReopenButton) then
        self:buildReopenButton();
    end

    self:refreshReopenButton();
    self.ReopenButton:Show();

    return self.ReopenButton;
end

---@return nil
function AuctioneerUI:refreshReopenButton()
    local Button = self.ReopenButton;

    if (not Button) then
        return;
    end

    local itemLink = GL:tableGet(Auction, "Current.itemLink");

    if (GL:empty(itemLink)) then
        Button.Icon:texture(GL:tableGet(Auction, "Current.itemIcon") or DEFAULT_ICON);
    elseif (Button.Icon.itemLink ~= itemLink) then
        Button.Icon:item(itemLink);
    end

    local running = runningByMe();
    local remaining = running and Auction:timeRemaining();

    Button.Time:text(remaining and ("%d%s"):format(math.max(remaining, 0), L["s"]) or "");
    Button.Stop:SetShown(running);
end

---@return nil
function AuctioneerUI:buildReopenButton()
    local Button = CreateFrame("Button", REOPEN_GLOBAL_NAME, UIParent);

    Button:Hide();
    Button:SetSize(40, 40);
    Button:SetMovable(true);
    Button:EnableMouse(true);
    Button:SetClampedToScreen(true);
    Button:SetFrameStrata("FULLSCREEN_DIALOG");
    Button:RegisterForDrag("LeftButton");
    Button:SetScript("OnDragStart", function ()
        Button.isDragging = true;
        Button:StartMoving();
    end);
    Button:SetScript("OnDragStop", function ()
        Button:StopMovingOrSizing();
        UI:savePosition(Button, REOPEN_POSITION);

        -- Cleared a frame later, the mouse up that ends the drag comes in around the same time
        GL:after(0, nil, function ()
            Button.isDragging = false;
        end);
    end);
    UI:restorePosition(Button, REOPEN_POSITION);

    Button.Icon = UI.ItemIcon(Button);
    Button.Icon:SetAllPoints();

    -- The time left sits on top of the icon
    local Overlay = CreateFrame("Frame", nil, Button);
    Overlay:SetAllPoints();
    Overlay:SetFrameLevel(Button.Icon:GetFrameLevel() + 5);
    Button.Time = UI.Text(Overlay):size("xs"):point("BOTTOMLEFT", Overlay, "BOTTOMLEFT", 4, 4);

    UI:adopt(Button, nil);
    Button:tooltip(L["Open Auctioneer"]);
    Button:SetScript("OnMouseUp", function (_, mouseButton)
        -- Letting go after moving the button shouldn't open the window
        if (Button.isDragging) then
            return;
        end

        if (mouseButton == "LeftButton") then
            self:open();
        end
    end);

    local Stop = CreateFrame("Button", nil, Button);
    Stop:SetSize(20, 20);
    Stop:SetPoint("TOPLEFT", Button, "TOPRIGHT", 2, 0);
    Stop:SetNormalTexture(BUTTON_ASSETS .. "stop");
    Stop:SetHighlightTexture(BUTTON_ASSETS .. "stop", "ADD");
    UI:adopt(Stop, nil);
    Stop:tooltip(L["Stop"]):onClick(function ()
        Auctioneer:stop();
    end);
    Button.Stop = Stop;

    self.ReopenButton = Button;
end
