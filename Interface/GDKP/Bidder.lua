local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type GDKP
local GDKP = GL.GDKP;

---@type GDKPAuction
local GDKPAuction = GDKP.Auction;

---@class GDKPBidderInterface
local Bidder = {
    ---@type table|nil The bid window while it's shown
    Window = nil,
};
GL.Interface.GDKP.Bidder = Bidder; ---@type GDKPBidderInterface

local WIDTH = 320;
local COMPACT_WIDTH = 300;

--[[ PUBLIC API ]]

---@param time number
---@param itemLink string
---@return boolean
function Bidder:show(time, itemLink)
    if (self.Window and self.Window:IsShown()) then
        return false;
    end

    self:draw(time, itemLink);

    return true;
end

---@param time number The duration of the auction
---@param itemLink string
---@return nil
function Bidder:draw(time, itemLink)
    local Window = self:build();

    self.Window = Window;
    self.itemLink = itemLink;
    self.duration = time;

    Window:SetScale(GL.Settings:get("GDKP.bidderScale", 1));

    self:drawItem(itemLink);
    self.BidInput:text(""):clearFocus();
    self.Bar:start(time, time);
    self:autoBidChanged();
    self:applyCompact(Window.isCompact);

    Window:Show();
    UI:flush();
end

--- Restart the countdown, e.g. when anti snipe kicks in
---
---@param time number
---@return boolean
function Bidder:changeDuration(time)
    if (not self.Window) then
        return false;
    end

    self.duration = math.max(self.duration or 0, time);
    self.Bar:start(self.duration, time);

    return true;
end

--- Show the top bid, or the minimum and increment when no one bid yet
---
---@return nil
function Bidder:refresh()
    if (not self.Window) then
        return;
    end

    local Current = GDKPAuction.Current or {};
    local TopBid = Current.TopBid or {};
    local message, color = "", "muted";

    if (not TopBid.bid) then
        local minimumBid = tonumber(Current.minimumBid) or 0;

        if (minimumBid > 0) then
            message = (L["Min bid: %sg   Increment: %sg"]):format(minimumBid, Current.minimumIncrement or 0);
        end
    elseif (GDKPAuction:userIsTopBidder()) then
        message, color = (L["Top bid: %s by you"]):format(GL:goldToMoney(TopBid.bid)), "success";

        if (GDKPAuction.autoBiddingIsActive and GDKPAuction.maxBid) then
            message = message .. " " .. (L["(max %sg)"]):format(GDKPAuction.maxBid);
        end
    else
        local Top = TopBid.Bidder or {};
        local name = ("|c%s%s|r"):format(UI:hex(UI:classColor(Top.class)), GL:formatPlayerName(Top.name or "?"));

        message, color = (L["Top bid: %s by %s"]):format(GL:goldToMoney(TopBid.bid), name), "danger";
    end

    self.Status:text(message):color(color):shown(message ~= "");
end

--- Auto bid was switched on or off
---
---@return nil
function Bidder:autoBidChanged()
    if (not self.Frame) then
        return;
    end

    if (GDKPAuction.autoBiddingIsActive) then
        self.AutoBid:text(L["Stop Auto Bid"]):tooltip(nil);
    else
        self.AutoBid:text(L["Auto Bid"]):tooltip(L["Keep bidding the minimum for you, up to the amount in the bid box"]);
    end

    self:refresh();
end

---@param Anchor? Frame
---@return nil
function Bidder:showBidDeniedNotification(Anchor)
    self.Toast = self.Toast or UI.Toast();
    self.Toast:show(L["Bid denied!"], Anchor or self.Window, "danger");
end

---@return nil
function Bidder:hide()
    if (self.Toast) then
        self.Toast:dismiss();
    end

    if (not self.Window) then
        return;
    end

    -- Only hide the tooltip when one of our own frames shows it
    local Owner = GameTooltip:GetOwner();
    while (Owner and Owner ~= self.Window) do
        Owner = Owner.GetParent and Owner:GetParent();
    end

    if (Owner) then
        UI:hideTooltip(GameTooltip:GetOwner());
    end

    self.BidInput:clearFocus();
    self.Bar:pause();
    self.Window:Hide();
    self.Window = nil;
end

--[[ DRAWING ]]

---@param itemLink string
---@return nil
function Bidder:drawItem(itemLink)
    self.ItemIcon:item(itemLink);
    self.CompactIcon:item(itemLink);
    self.ItemName:text(itemLink);
    self.CompactName:text(itemLink);
    self.ItemInfo:text("");

    GL:onItemLoadDo(itemLink, function (Details)
        if (not Details or self.itemLink ~= itemLink) then
            return;
        end

        self.ItemInfo:text(UI:itemSummary(Details));
    end);
end

---@param Bar table
---@param remaining number
---@return nil
function Bidder:tick(Bar, remaining)
    local time = ("%.1fs"):format(remaining);

    self.CountValue:text(time):color(Bar.currentColor);
    self.CompactTime:text(time):color(Bar.currentColor);
end

--- Switch between the full window and the minimized one (no title bar, item card or countdown label)
---
---@param compact boolean
---@return nil
function Bidder:applyCompact(compact)
    self.CompactHeader:shown(compact);
    self.ItemCard:shown(not compact);
    self.CountRow:shown(not compact);
end

--[[ ACTIONS ]]

---@return nil
function Bidder:bid()
    local amount = strtrim(self.BidInput:getText());

    if (amount == "") then
        return;
    end

    if (not GDKPAuction:bid(amount)) then
        self:showBidDeniedNotification();
        return;
    end

    self.BidInput:text(""):clearFocus();
end

--- Use the amount in the bid box as the max, or ask for one when it's empty
---
---@return nil
function Bidder:toggleAutoBid()
    if (GDKPAuction.autoBiddingIsActive) then
        GDKPAuction:stopAutoBid();
        return;
    end

    local amount = strtrim(self.BidInput:getText());

    if (amount == "") then
        GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
            question = (L["What's your maximum bid? (Minimum %s|c00FFF569g)"]):format(GDKPAuction:lowestValidBid()),
            OnYes = function (max)
                self:startAutoBid(tostring(max or ""));
            end,
            focus = true,
        });

        return;
    end

    self:startAutoBid(amount);
end

--- Amounts are read like bids, so "1.5k" works too
---
---@param amount string
---@return nil
function Bidder:startAutoBid(amount)
    if (not GDKPAuction:setAutoBid(GDKPAuction:messageToBid(amount, GDKPAuction:lowestValidBid()))) then
        self:showBidDeniedNotification();
        return;
    end

    self.BidInput:text(""):clearFocus();
end

---@return nil
function Bidder:pass()
    if (GDKPAuction.Current.iBid
        and not GDKPAuction:userIsTopBidder()
    ) then
        GL:sendChatMessage(L.CHAT["Pass"], "GROUP", nil, nil, false);
    end

    GDKPAuction:stopAutoBid();
    self:hide();
end

--[[ CONSTRUCTION ]]

--- Show the item tooltip on hover, support shift/ctrl clicks and keep dragging and right-click-to-close working
---
---@param Frame table
---@return nil
function Bidder:makeItemHandle(Frame)
    Frame:EnableMouse(true);
    Frame:tooltip(function (Owner)
        UI:itemTooltip(Owner, self.itemLink);
    end);
    Frame:SetScript("OnMouseDown", function (_, mouseButton)
        if (mouseButton ~= "RightButton" and self.itemLink) then
            HandleModifiedItemClick(self.itemLink);
        end
    end);
    self.Frame:dragHandle(Frame);
end

--- The window is built once and reused for every auction
---
---@return table
function Bidder:build()
    if (self.Frame) then
        return self.Frame;
    end

    local Window = UI.Window("Bidder", "GargulUI_Bidder_Window")
        :title(L["Auction"])
        :width(WIDTH, COMPACT_WIDTH)
        :minimizable(true)
        :closeOnRightClick(true)
        :tooltip(L["Right click to close"])
        :onClose(function ()
            self:hide();
        end)
        :onCompact(function (_, compact)
            self:applyCompact(compact);
        end);
    Window.Minimize:tooltip(L["Minimize"]);
    Window.Restore:tooltip(L["Restore"]);
    Window.ownedByGargul = true;
    self.Frame = Window;

    local Body = Window.Body;

    -- Minimized header: icon, name, time left and the restore/close buttons
    self.CompactHeader = UI.Row(Body):gap("md");
    self.CompactIcon = UI.ItemIcon(self.CompactHeader):size(28, 28);
    self.CompactName = UI.Text(self.CompactHeader):font("bold"):grow();
    self.CompactTime = UI.Text(self.CompactHeader):font("bold"):color("accent");
    self.CompactHeader:add(Window.CompactActions);
    self:makeItemHandle(self.CompactHeader);

    -- Item card
    self.ItemCard = UI.Card(Body):padding("md"):gap("md");
    self.ItemIcon = UI.ItemIcon(self.ItemCard):size(40, 40);
    local Info = UI.Stack(self.ItemCard):gap("xs"):grow();
    self.ItemName = UI.Text(Info):font("bold"):size("lg");
    self.ItemInfo = UI.Text(Info):size("sm"):color("muted");
    self:makeItemHandle(self.ItemCard);

    -- Countdown
    local Countdown = UI.Stack(Body):gap("sm");
    self.CountRow = UI.Row(Countdown);
    UI.Text(self.CountRow):text(L["Auction ends in"]):size("sm"):color("muted"):grow();
    self.CountValue = UI.Text(self.CountRow):font("bold"):color("accent"):justify("RIGHT");
    self.Bar = UI.ProgressBar(Countdown):onTick(function (Bar, remaining)
        self:tick(Bar, remaining);
    end);

    -- Top bid, or the minimum and increment
    self.Status = UI.Text(Body);

    -- Bidding
    local BidRow = UI.Row(Body):gap("sm");
    self.BidInput = UI.Input(BidRow, "GargulUI_Bidder_BidInput"):placeholder(L["New bid"]):grow():onSubmit(function ()
        self:bid();
    end);
    UI.Button(BidRow, "GargulUI_Bidder_Bid"):text(L["Bid"]):variant("primary"):onClick(function ()
        self:bid();
    end);
    UI.Button(BidRow, "GargulUI_Bidder_Minimum"):text(L["Minimum"]):onClick(function ()
        GDKPAuction:minimumBid();
    end);

    local ActionRow = UI.Row(Body):gap("sm");
    self.AutoBid = UI.Button(ActionRow, "GargulUI_Bidder_AutoBid"):grow(true, 0):onClick(function ()
        self:toggleAutoBid();
    end);
    UI.Button(ActionRow, "GargulUI_Bidder_Pass"):text(L["Pass"]):grow(true, 0):onClick(function ()
        self:pass();
    end);

    return Window;
end
