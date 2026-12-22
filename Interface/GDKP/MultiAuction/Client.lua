local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

---@type GDKPMultiAuctionAuctioneer
local Auctioneer = GL.GDKP.MultiAuction.Auctioneer;

---@type GDKPMultiAuctionClient
local Client = GL.GDKP.MultiAuction.Client;

local MultiAuction = GL.Interface.GDKP.MultiAuction;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_MultiAuction_Window";

-- The old window's name, so players keep its position
local IDENTIFIER = "Gargul.Interface.GDKP.MultiAuction.Client.Window";

local HEART = "Interface/common/friendship-heart";
local IDENTITY_ASSETS = "Interface/AddOns/Gargul/Assets/Identities/";
local OUTBID_SOUND = "Gargul: uh-oh";
local NO_SOUND = "None";
local BID_COOLDOWN = 2;
local MANAGE_SIZE = 22;
local ROW_EDGE = 8;
local ROW_GAP = 6;
local CONTROL_GAP = 4;
local NO_TINT = { 1, 1, 1, 1, };

-- The armor types and stats players can hide (the keys are part of the stored filter settings)
local ARMOR_FILTERS = {
    { key = ("%s-%s"):format(Enum.ItemClass.Armor, Enum.ItemArmorSubclass.Cloth), text = L["Cloth"], },
    { key = ("%s-%s"):format(Enum.ItemClass.Armor, Enum.ItemArmorSubclass.Leather), text = L["Leather"], },
    { key = ("%s-%s"):format(Enum.ItemClass.Armor, Enum.ItemArmorSubclass.Mail), text = L["Mail"], },
    { key = ("%s-%s"):format(Enum.ItemClass.Armor, Enum.ItemArmorSubclass.Plate), text = L["Plate"], },
    { key = ("%s-%s"):format(Enum.ItemClass.Armor, Enum.ItemArmorSubclass.Shield), text = L["Shields"], },
};
local MOD_FILTERS = {
    { key = "agility", text = ITEM_MOD_AGILITY_SHORT, },
    { key = "intellect", text = ITEM_MOD_INTELLECT_SHORT, },
    { key = "spirit", text = ITEM_MOD_SPIRIT_SHORT, },
    { key = "strength", text = ITEM_MOD_STRENGTH_SHORT, },
};

--- The bid window (/gl bid): every item of the multi-auction in one pooled list, so even sessions with hundreds of
--- items only ever have the visible rows on screen. Per auction state lives in tables keyed by auction ID, never in rows.
---
---@class GDKPMultiAuctionClientInterface
---@field Window table|nil Built once, hidden and shown from then on
local ClientInterface = {
    enableFilters = true,
    showFavorites = false,
    showInactive = true,

    Visible = {},
    Favorites = {}, -- Item link > true
    AutoBids = {}, -- Auction ID > the maximum we auto bid up to
    Drafts = {}, -- Auction ID > what the player typed in the bid box
    Pending = {}, -- Auction ID > true while a bid waits for the auctioneer's confirmation
    LastBidAt = {}, -- Auction ID > GetTime() of our last bid
    Durations = {}, -- Auction ID > the longest time left we saw since its end last moved, the full length of its bar
    EndsAt = {}, -- Auction ID > the end its duration belongs to, a new end (anti snipe, final call) refills the bar
    States = {}, -- Auction ID > -1 deleted, 0 finished, 1 running
    ItemInfo = {}, -- Item link > GL:onItemLoadDo details, false while loading
    Usable = {}, -- Item link > whether we can use it
    Mods = {}, -- Item link > GL:itemModifiers
    auctionCount = 0,
    isAuctioneer = false,
};

MultiAuction.Client = ClientInterface; ---@type GDKPMultiAuctionClientInterface

--[[ HELPERS ]]

---@return table
local function auctions()
    return (Client.AuctionDetails or {}).Auctions or {};
end

---@param player string|nil
---@return boolean
local function isMe(player)
    return player ~= nil and GL:playerNamesMatch(player, GL.User.fqn) or false;
end

---@param Auction table
---@return boolean
local function hasBid(Auction)
    return Auction.CurrentBid ~= nil and GL:gt(tonumber(Auction.CurrentBid.amount) or 0, 0);
end

---@param Auction table
---@return boolean
local function topBidIsMine(Auction)
    return hasBid(Auction) and isMe(Auction.CurrentBid.player);
end

---@param Auction table
---@return boolean
local function iBidOn(Auction)
    for player, amount in pairs(Auction.BidsPerPlayer or {}) do
        if (isMe(player) and GL:gt(tonumber(amount) or 0, 0)) then
            return true;
        end
    end

    return false;
end

---@return boolean
local function hasRunningAuctions()
    for _, Auction in pairs(auctions()) do
        if ((tonumber(Auction.endsAt) or 0) > 0) then
            return true;
        end
    end

    return false;
end

---@param key string
---@return string
local function filterSetting(key)
    return ("GDKP.MultiAuction.%s.Filters.%s"):format(GL.User.id, key);
end

---@param bindType number|nil
---@return boolean
local function isBOEBindType(bindType)
    return bindType ~= nil
        and bindType ~= GL.LE_ITEM_BIND_NONE
        and bindType ~= GL.LE_ITEM_BIND_ON_ACQUIRE
        and bindType ~= GL.LE_ITEM_BIND_QUEST;
end

--- A class colored, realm-when-needed name
---
---@param player string
---@return string
local function playerName(player)
    local name = GL:disambiguateName(player);
    local class = UnitClassBase(name) or UnitClassBase((GL:stripRealm(name)));

    return ("|c%s%s|r"):format(UI:hex(UI:classColor(class)), name);
end

---@param seconds number
---@return string
local function formatTime(seconds)
    seconds = math.max(0, math.ceil(seconds));

    if (seconds >= 60) then
        return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60);
    end

    return ("%d%s"):format(seconds, L["s"]);
end

--- The organizer's logo docked to the left of the window
---
---@class GDKPMultiAuctionIdentityTile
local IdentityTile = {};

---@param Theme table
---@return nil
function IdentityTile:applyStyle(Theme)
    local Style, WindowStyle = Theme.GDKP, Theme.Window;
    local hasCaption = not GL:empty(self.Caption:getText());

    self:SetSize(Style.identitySize, Style.identitySize);
    self.Surface:shape(WindowStyle.radius, WindowStyle.texture);
    self.Surface:colors(WindowStyle.fill, WindowStyle.ring);
    self.Logo:SetSize(Style.identityLogoSize, Style.identityLogoSize);
    self.Logo:ClearAllPoints();
    self.Logo:SetPoint("CENTER", self, "CENTER", 0, hasCaption and UI:space("sm") or 0);
    self.Caption:ClearAllPoints();
    self.Caption:SetPoint("BOTTOM", self, "BOTTOM", 0, UI:space("md"));
end

--- The favorite toggle in front of every row
---
---@class GDKPMultiAuctionHeart
local Heart = {};

---@param Theme table
---@return nil
function Heart:applyStyle(Theme)
    self.Texture:SetVertexColor(unpack(self.isActive and Theme.GDKP.favorite or Theme.GDKP.favoriteOff));
end

---@param active boolean
---@return table
function Heart:active(active)
    active = active and true or false;

    if (self.isActive == active) then
        return self;
    end

    self.isActive = active;

    return self:restyle();
end

--[[ PUBLIC API ]]

---@return table
function ClientInterface:open()
    local Window = self:build();

    Window:Show();
    Window:Raise();
    self:refresh(true);
    UI:flush();

    return Window;
end

---@return nil
function ClientInterface:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return boolean
function ClientInterface:isShown()
    return self.Window ~= nil and self.Window:IsShown();
end

---@return table|nil
function ClientInterface:getWindow()
    return self.Window;
end

--- A new session starts with every item in view
---
---@return nil
function ClientInterface:resetView()
    self.showFavorites = false;
    self.showInactive = true;

    if (not self.Window) then
        return;
    end

    self.Search:text("");
    self.Window:compact(false);
    self:refreshToolbar();
    self:filterAndSort();
    self:resetScroll();
end

--- Forget everything about the previous session
---
---@return nil
function ClientInterface:clear()
    self.Visible = {};
    self.Favorites = {};
    self.AutoBids = {};
    self.Drafts = {};
    self.Pending = {};
    self.LastBidAt = {};
    self.Durations = {};
    self.EndsAt = {};
    self.States = {};
    self.auctionCount = 0;

    if (self.List) then
        self.List.offset = 0;
        self.List:items(self.Visible);
    end

    if (self.ManageMenu) then
        self.ManageMenu:Hide();
    end
end

---@return nil
function ClientInterface:resetScroll()
    if (self.List) then
        self.List.offset = 0;
        self.List:refresh();
    end
end

--- Pick up new, closed and deleted auctions and redraw the visible rows. Cheap enough to run on every bid update:
--- only the visible rows are drawn and the list is only filtered and sorted again when an auction changed state
---
---@param forceFilterAndSort? boolean
---@return nil
function ClientInterface:refresh(forceFilterAndSort)
    if (not self:isShown()) then
        return;
    end

    self.isAuctioneer = Auctioneer:auctionStartedByMe() and true or false;

    local changed = forceFilterAndSort == true;
    local count = 0;

    for auctionID, Auction in pairs(auctions()) do
        if (type(Auction) == "table") then
            local endsAt = tonumber(Auction.endsAt) or -1;
            local state = (endsAt < 0 and -1) or (endsAt == 0 and 0) or 1;

            count = count + 1;

            if (self.States[auctionID] ~= state) then
                self.States[auctionID] = state;
                changed = true;
            end

            -- Someone outbid our auto bid, it's no longer active
            if (self.AutoBids[auctionID] and not self.Pending[auctionID] and not topBidIsMine(Auction)) then
                self.AutoBids[auctionID] = nil;
            end

            self:loadItem(Auction.link);
        end
    end

    if (count ~= self.auctionCount) then
        self.auctionCount = count;
        changed = true;
    end

    if (changed) then
        self:filterAndSort();
    else
        self.List:refresh();
    end

    self:updateBidDetails();
    self:refreshAdmin();
    self:refreshIdentity();

    if (self.ManageMenu and self.ManageMenu:IsShown()) then
        self:refreshManageMenu();
    end
end

--- Redraw the visible rows without filtering again, e.g. after a bid was confirmed
---
---@return nil
function ClientInterface:refreshRows()
    if (self:isShown()) then
        self.List:refresh();
    end
end

--- Load an item once, its details are used for sorting, filtering and the BOE tag
---
---@param link string
---@return nil
function ClientInterface:loadItem(link)
    if (type(link) ~= "string" or self.ItemInfo[link] ~= nil) then
        return;
    end

    self.ItemInfo[link] = false;
    GL:onItemLoadDo(link, function (Details)
        self.ItemInfo[link] = Details or false;

        if (Details) then
            GL:canUserUseItem(Details.link, function (canUse)
                self.Usable[link] = canUse ~= false;
                self:queueFilter();
            end);
        end

        self:queueFilter();
    end);
end

--- Filter and sort once a burst of item loads (or typed characters) is over
---
---@param delay? number
---@return nil
function ClientInterface:queueFilter(delay)
    GL:after(delay or .1, "GDKP.MultiAuctionClient.Filter", function ()
        if (self:isShown()) then
            self:filterAndSort();
        end
    end);
end

--- Sort by item level, then quality, then name, after filtering out what the player doesn't want to see
---
---@return nil
function ClientInterface:filterAndSort()
    if (not self.List) then
        return;
    end

    local matches = MultiAuction.searchMatcher(self.Search:getText());
    local useFilters = self.enableFilters;
    local hideUnusable = useFilters and Settings:get(filterSetting("unusable")) == true;
    local hideBOE = useFilters and Settings:get(filterSetting("BOE")) == true;
    local HiddenArmor, HiddenMods = {}, {};

    if (useFilters) then
        for _, Filter in ipairs(ARMOR_FILTERS) do
            HiddenArmor[Filter.key] = Settings:get(filterSetting(Filter.key)) == true;
        end

        for _, Filter in ipairs(MOD_FILTERS) do
            HiddenMods[Filter.key] = Settings:get(filterSetting("Mods." .. Filter.key)) and true or nil;
        end
    end

    local Visible, Keys = {}, {};

    for _, Auction in pairs(auctions()) do
        local endsAt = type(Auction) == "table" and tonumber(Auction.endsAt) or -1;
        local link = endsAt > -1 and Auction.link;
        local Info = link and self.ItemInfo[link] or {};
        local level = tonumber(Auction.itemLevel or Info.level) or 0;
        local name = Auction.name or Info.name or link;
        local show = link
            and (self.showInactive or endsAt > 0)
            and (not self.showFavorites or self.Favorites[link])
            and (not matches or matches(name, level));

        if (show and useFilters) then
            local isBOE = Auction.isBOE;
            if (isBOE == nil) then
                isBOE = isBOEBindType(Info.bindType);
            end

            if ((hideUnusable and self.Usable[link] == false)
                or (hideBOE and isBOE)
                or (Info.classID == Enum.ItemClass.Armor
                    and Info.inventoryType ~= "INVTYPE_CLOAK"
                    and HiddenArmor[("%s-%s"):format(Info.classID, tostring(Info.subclassID))])
            ) then
                show = false;
            end

            if (show and next(HiddenMods)) then
                if (self.Mods[link] == nil and Info.link) then
                    self.Mods[link] = GL:itemModifiers(link) or false;
                end

                for mod in pairs(HiddenMods) do
                    if (self.Mods[link] and self.Mods[link][mod]) then
                        show = false;
                        break;
                    end
                end
            end
        end

        if (show) then
            table.insert(Visible, Auction);
            Keys[Auction] = { level, tonumber(Auction.quality or Info.quality) or 0, name, tonumber(Auction.auctionID) or 0, };
        end
    end

    table.sort(Visible, function (a, b)
        local A, B = Keys[a], Keys[b];

        if (A[1] ~= B[1]) then
            return A[1] > B[1];
        end

        if (A[2] ~= B[2]) then
            return A[2] > B[2];
        end

        if (A[3] ~= B[3]) then
            return A[3] < B[3];
        end

        return A[4] < B[4];
    end);

    self.Visible = Visible;
    self.List:items(Visible);
    self.Empty:shown(#Visible == 0);
    self:refreshToolbar();
end

--- The footer: how many items there are, what sold and what we pledged
---
---@return nil
function ClientInterface:updateBidDetails()
    if (not self.Window) then
        return;
    end

    local items, noBids, totalBid, totalSold, bidByMe, boughtByMe = 0, 0, 0, 0, 0, 0;

    for _, Auction in pairs(auctions()) do
        local endsAt = tonumber(Auction.endsAt) or -1;

        if (endsAt > -1) then
            items = items + 1;

            if (not hasBid(Auction)) then
                noBids = noBids + 1;
            else
                local amount = tonumber(Auction.CurrentBid.amount) or 0;
                local byMe = isMe(Auction.CurrentBid.player);

                if (endsAt == 0) then
                    totalSold = totalSold + amount;
                    boughtByMe = boughtByMe + (byMe and amount or 0);
                else
                    totalBid = totalBid + amount;
                    bidByMe = bidByMe + (byMe and amount or 0);
                end
            end
        end
    end

    self.SummaryText:SetText((L["Items: %s  -  Total sold: %sg  -  Pledged by me: %sg"]):format(items, totalSold, boughtByMe + bidByMe));
    self.CompactInfo:SetText((L["Items: %s"]):format(items));
    self.SummaryTooltip = (L["Items with bids: %s/%s\nTotal sold: %s\nBought by me: %s\nTotal bid (does not include sold): %s\nBid by me (does not include sold): %s\n"]):format(
        items - noBids,
        items,
        GL:goldToMoneyTexture(totalSold),
        GL:goldToMoneyTexture(boughtByMe),
        GL:goldToMoneyTexture(totalBid),
        GL:goldToMoneyTexture(bidByMe)
    );
end

--- Show the organizer's logo, it comes with the session
---
---@return nil
function ClientInterface:refreshIdentity()
    if (not self.IdentityTile) then
        return;
    end

    local Identity = GL.Interface.Identity:build((Client.AuctionDetails or {}).bth);
    self.IdentityTile:SetShown(not self.Window.isCompact);

    if (self.CurrentIdentity == Identity) then
        return;
    end

    self.CurrentIdentity = Identity;
    self.IdentityTile.Logo:SetTexture(IDENTITY_ASSETS .. Identity.id);
    self.IdentityTile.Caption:text(Identity.caption or "");
    self.IdentityTile:restyle();
end

--[[ FAVORITES AND BIDDING ]]

---@param link string
---@param favorite boolean
---@return nil
function ClientInterface:setFavorite(link, favorite)
    favorite = favorite and true or nil;

    if (self.Favorites[link] == favorite) then
        return;
    end

    self.Favorites[link] = favorite;

    if (self.showFavorites) then
        self:filterAndSort();
    else
        self:refreshRows();
    end
end

--- The typed bid snapped to the auction's increment, false when it's not a valid bid
---
---@param auctionID number
---@return number|boolean
function ClientInterface:draftedBid(auctionID)
    local bid = tonumber(self.Drafts[auctionID]) or 0;
    local snappedBid = Client:roundBidToClosestIncrement(auctionID, bid);

    if (not Client:isBidValidForAuction(auctionID, snappedBid)) then
        GL:error((L["Invalid bid or bid is too low! The minimum is %sg"]):format(Client:minimumBidForAuction(auctionID)));
        return false;
    end

    if (not GL:e(bid, snappedBid)) then
        GL:notice((L["Your bid was lowered to %sg to match the auction's increment"]):format(snappedBid));
    end

    return snappedBid;
end

--- Lock the row's buttons until the auctioneer confirms, bidding on an item also makes it a favorite
---
---@param Row table
---@param Auction table
---@return nil
function ClientInterface:lockRow(Row, Auction)
    local auctionID = Auction.auctionID;

    self.Pending[auctionID] = true;
    self.LastBidAt[auctionID] = GetTime();
    self.Drafts[auctionID] = nil;
    Row.BidInput:clearFocus();
    Row.BidInput:text("");
    self:setFavorite(Auction.link, true);
    self:refreshRows();
end

---@param auctionID number
---@return nil
function ClientInterface:unlockRow(auctionID)
    self.Pending[auctionID] = nil;
    self.LastBidAt[auctionID] = GetTime();
    self:refreshRows();
end

---@param Row table
---@param minimum? boolean Bid the minimum instead of what was typed
---@return nil
function ClientInterface:placeBid(Row, minimum)
    local Auction = Row.Item;

    if (not Auction) then
        return;
    end

    local auctionID = Auction.auctionID;

    if (minimum and topBidIsMine(Auction)) then
        GL:notice((L["You're already the top bidder on %s"]):format(Auction.link));
        return;
    end

    if (GL:lt(GetTime() - (self.LastBidAt[auctionID] or 0), BID_COOLDOWN)) then
        GL:notice(L["You need to wait two seconds between bids on the same item"]);
        return;
    end

    local bid = minimum and Client:minimumBidForAuction(auctionID) or self:draftedBid(auctionID);
    if (not bid) then
        return;
    end

    self:lockRow(Row, Auction);
    Client:bid(auctionID, bid, function (success)
        self:unlockRow(auctionID);

        if (not success) then
            GL:notice((L["Bid on %s could not be confirmed"]):format(Auction.link));
            return;
        end

        -- An auto bid below what we just bid is no longer of any use
        if (self.AutoBids[auctionID] and GL:lte(self.AutoBids[auctionID], bid)) then
            self.AutoBids[auctionID] = nil;
            self:refreshRows();
        end
    end);
end

---@param Row table
---@return nil
function ClientInterface:toggleAutoBid(Row)
    local Auction = Row.Item;

    if (not Auction) then
        return;
    end

    local auctionID = Auction.auctionID;

    if (self.AutoBids[auctionID]) then
        self:lockRow(Row, Auction);
        Client:stopAutobid(auctionID, function (confirmed)
            self:unlockRow(auctionID);

            if (not confirmed) then
                GL:notice((L["Could not stop auto bidding on %s, try again or /reload!"]):format(Auction.link));
                return;
            end

            self.AutoBids[auctionID] = nil;
            self:refreshRows();
        end);

        return;
    end

    local bid = self:draftedBid(auctionID);
    if (not bid) then
        return;
    end

    self.AutoBids[auctionID] = bid;
    self:lockRow(Row, Auction);
    Client:autobid(auctionID, bid, function (success)
        self:unlockRow(auctionID);

        if (not success) then
            GL:notice((L["Bid on %s could not be confirmed"]):format(Auction.link));
        end
    end);
end

--[[ ROWS ]]

---@param Row table
---@return nil
function ClientInterface:buildRow(Row)
    local Style = UI:theme().GDKP;
    local controlHeight = UI:theme().Input.height - 4;
    local buttonWidth, inputWidth = Style.multiAuctionButtonWidth, Style.multiAuctionInputWidth;

    Row:RegisterForClicks("LeftButtonUp", "RightButtonUp");

    -- Winning or outbid tints the row and marks its left edge, above the list's own hover background
    Row.StandingTint = UI:surface(Row, UI:theme().List.rowRadius, {
        noRing = true,
        subLevel = 2,
        Insets = { left = 3, right = 3, top = 1, bottom = 1, },
    });
    Row.StandingStripe = Row:CreateTexture(nil, "ARTWORK");
    Row.StandingStripe:SetPoint("TOPLEFT", Row, "TOPLEFT", 3, -1);
    Row.StandingStripe:SetPoint("BOTTOMLEFT", Row, "BOTTOMLEFT", 3, 1);

    -- Rows aren't widgets, this empty one restyles the tint and stripe when the theme changes
    UI:adopt(CreateFrame("Frame", nil, Row), nil, {
        applyStyle = function ()
            self:styleStanding(Row);
        end,
    });
    self:styleStanding(Row);

    local Favorite = CreateFrame("Button", nil, Row);
    Favorite.Texture = Favorite:CreateTexture(nil, "ARTWORK");
    Favorite.Texture:SetAllPoints();
    Favorite.Texture:SetTexture(HEART);
    UI:adopt(Favorite, nil, Heart);
    Favorite:size(Style.favoriteSize, Style.favoriteSize)
        :point("LEFT", Row, "LEFT", ROW_EDGE, 0)
        :tooltip(L["Favorite this item"])
        :onClick(function ()
            if (Row.Item) then
                self:setFavorite(Row.Item.link, not self.Favorites[Row.Item.link]);
            end
        end);
    Favorite:restyle();
    Row.Favorite = Favorite;

    Row.Icon = UI.ItemIcon(Row):size(Style.multiAuctionIconSize, Style.multiAuctionIconSize):interactive()
        :point("LEFT", Favorite, "RIGHT", ROW_GAP, 0);
    Row.Boe = UI.Chip(Row):variant("boe"):text(L["BOE"]);
    Row.Boe:SetSize(Row.Boe:naturalSize());
    Row.Boe:Hide();

    Row.Manage = UI.Button(Row):variant("ghost"):glyph("menu"):size(MANAGE_SIZE, MANAGE_SIZE)
        :point("RIGHT", Row, "RIGHT", -ROW_EDGE, 0)
        :tooltip(L["Manage Auction"]);
    Row.Manage:onClick(function ()
        self:openManageMenu(Row.Item, Row.Manage);
    end);

    -- Min, bid box, Bid and Auto, hidden once the auction is over
    Row.Controls = CreateFrame("Frame", nil, Row);
    Row.Controls:SetSize(buttonWidth * 3 + inputWidth + CONTROL_GAP * 3, controlHeight);

    Row.Auto = UI.Button(Row.Controls):text(L["Auto"]):size(buttonWidth, controlHeight)
        :point("RIGHT", Row.Controls, "RIGHT", 0, 0)
        :tooltip(function (Owner)
            local auctionID = Row.Item and Row.Item.auctionID;
            local bid = tonumber(self.Drafts[auctionID or -1]) or 0;
            local text = L["Auto bid up to the bid you fill in on the left"];

            if (self.AutoBids[auctionID or -1]) then
                text = (L["Stop your auto bid (%sg)"]):format(self.AutoBids[auctionID]);
            elseif (GL:gt(bid, 0)) then
                text = (L["Auto bid up to a maximum of %sg"]):format(bid);
            end

            UI:showTooltip(Owner, text);
        end)
        :onClick(function ()
            self:toggleAutoBid(Row);
        end);
    Row.Bid = UI.Button(Row.Controls):text(L["Bid"]):variant("primary"):size(buttonWidth, controlHeight)
        :point("RIGHT", Row.Auto, "LEFT", -CONTROL_GAP, 0)
        :onClick(function ()
            self:placeBid(Row);
        end);

    Row.BidInput = UI.Input(Row.Controls):size(inputWidth, controlHeight)
        :point("RIGHT", Row.Bid, "LEFT", -CONTROL_GAP, 0)
        :onSubmit(function ()
            self:placeBid(Row);
        end);
    Row.BidInput.EditBox:SetMaxLetters(10);
    Row.BidInput.EditBox:SetJustifyH("CENTER");
    Row.BidInput.Placeholder:SetJustifyH("CENTER");
    Row.BidInput.EditBox:HookScript("OnTextChanged", function (EditBox, userInput)
        if (userInput and Row.Item) then
            local text = strtrim(EditBox:GetText() or "");
            self.Drafts[Row.Item.auctionID] = text ~= "" and text or nil;
        end
    end);

    Row.Min = UI.Button(Row.Controls):text(L["Min"]):size(buttonWidth, controlHeight)
        :point("RIGHT", Row.BidInput, "LEFT", -CONTROL_GAP, 0)
        :tooltip(L["Bid the minimum required amount"])
        :onClick(function ()
            self:placeBid(Row, true);
        end);

    Row.Time = UI.Text(Row):font("bold"):justify("RIGHT"):width(Style.multiAuctionTimeWidth);
    Row.Time:SetPoint("RIGHT", Row.Controls, "LEFT", -ROW_GAP, 0);

    -- Name, status and countdown, between the icon (or BOE tag) and the time left
    Row.Text = CreateFrame("Frame", nil, Row);
    Row.Text:SetHeight(Style.multiAuctionRowHeight);
    Row.Text:SetPoint("RIGHT", Row.Time, "LEFT", -ROW_GAP, 0);

    Row.Name = UI.Text(Row.Text);
    Row.Name:SetPoint("TOPLEFT", Row.Text, "TOPLEFT", 0, -UI:space("sm"));
    Row.Name:SetPoint("TOPRIGHT", Row.Text, "TOPRIGHT", 0, -UI:space("sm"));

    Row.Status = UI.Text(Row.Text):size("sm"):color("muted");
    Row.Status:SetPoint("TOPLEFT", Row.Name, "BOTTOMLEFT", 0, -UI:space("xxs"));
    Row.Status:SetPoint("TOPRIGHT", Row.Name, "BOTTOMRIGHT", 0, -UI:space("xxs"));

    -- The status shows every player's highest bid when hovered, clicks still go to the row
    Row.StatusHover = CreateFrame("Frame", nil, Row);
    Row.StatusHover:SetAllPoints(Row.Status);
    Row.StatusHover:EnableMouse(true);
    UI:adopt(Row.StatusHover, nil);
    Row.StatusHover:tooltip(function (Owner)
        self:bidsTooltip(Owner, Row.Item);
    end);
    Row.StatusHover:SetScript("OnMouseUp", function (_, mouseButton)
        self:handleRowClick(Row, Row.Item, mouseButton);
    end);

    Row.Bar = UI.ProgressBar(Row.Text):height(Style.multiAuctionBarHeight):onTick(function (Bar, remaining)
        Row.Time:SetText(formatTime(remaining));
        Row.Time:SetTextColor(unpack(Bar.currentColor));
    end);
    Row.Bar:SetPoint("BOTTOMLEFT", Row.Text, "BOTTOMLEFT", 0, UI:space("sm"));
    Row.Bar:SetPoint("BOTTOMRIGHT", Row.Text, "BOTTOMRIGHT", 0, UI:space("sm"));
end

--- Right-click manages the auction, modified clicks link or preview the item
---
---@param Row table
---@param Auction table|nil
---@param mouseButton string
---@return nil
function ClientInterface:handleRowClick(Row, Auction, mouseButton)
    if (not Auction) then
        return;
    end

    if (mouseButton == "RightButton") then
        self:openManageMenu(Auction, Row.Manage:IsShown() and Row.Manage or Row);
    elseif (IsModifiedClick()) then
        HandleModifiedItemClick(Auction.link);
    end
end

---@param Owner Frame
---@param Auction table|nil
---@return nil
function ClientInterface:bidsTooltip(Owner, Auction)
    local Bids = {};

    for player, amount in pairs(Auction and Auction.BidsPerPlayer or {}) do
        table.insert(Bids, { player = player, amount = tonumber(amount) or 0, });
    end

    if (#Bids == 0) then
        return;
    end

    table.sort(Bids, function (a, b)
        return a.amount > b.amount;
    end);

    local Lines = { L["Bids"], };
    for _, Bid in ipairs(Bids) do
        table.insert(Lines, ("%s - %s"):format(playerName(Bid.player), GL:goldToMoneyTexture(Bid.amount)));
    end

    UI:showTooltip(Owner, Lines);
end

--- Where the player stands on an auction: "winning" while on top (or after winning it), "outbid" once someone beat their bid
---
---@param Auction table
---@param running boolean
---@return string|nil
function ClientInterface:standingOf(Auction, running)
    if (topBidIsMine(Auction)) then
        return "winning";
    end

    if (running and hasBid(Auction) and (Auction.iWasOutBid or iBidOn(Auction))) then
        return "outbid";
    end

    return nil;
end

--- What a row says under the item name: who bought it, who's on top or what the minimum is
---
---@param Auction table
---@param running boolean
---@param standing string|nil
---@return string, string Text and color
function ClientInterface:statusOf(Auction, running, standing)
    local bid = hasBid(Auction) and GL:goldToMoney(Auction.CurrentBid.amount);

    if (not running) then
        if (bid) then
            return (L["Sold to %s for %s"]):format(playerName(Auction.CurrentBid.player), bid), standing == "winning" and "success" or "muted";
        end

        return L["Closed without bids"], "dim";
    end

    if (not bid) then
        local precision = (Client.AuctionDetails or {}).precision or 0;

        return (L["Min bid: %sg   Increment: %sg"]):format(
            GL:floor(tonumber(Auction.minimum) or 0, precision),
            GL:floor(tonumber(Auction.increment) or 0, precision)
        ), "muted";
    end

    if (standing == "winning") then
        local text = (L["Top bid: %s by you"]):format(bid);
        local autoBid = self.AutoBids[Auction.auctionID];

        return autoBid and ("%s %s"):format(text, (L["(max %sg)"]):format(autoBid)) or text, "success";
    end

    if (standing == "outbid") then
        return (L["Outbid! Top bid: %s by %s"]):format(bid, playerName(Auction.CurrentBid.player)), "danger";
    end

    return (L["Top bid: %s by %s"]):format(bid, playerName(Auction.CurrentBid.player)), "text";
end

---@param Row table
---@return nil
function ClientInterface:styleStanding(Row)
    local Style = UI:theme().GDKP;
    local standing = Row.standing;

    Row.StandingTint.Fill.radiusKey = UI:theme().List.rowRadius;
    Row.StandingTint:apply();
    Row.StandingTint:shown(standing ~= nil);
    Row.StandingStripe:SetShown(standing ~= nil);
    Row.StandingStripe:SetWidth(Style.standingStripeWidth);

    if (standing) then
        Row.StandingTint:colors(Style[standing .. "Tint"]);
        Row.StandingStripe:SetColorTexture(unpack(Style[standing]));
    end
end

---@param Row table
---@param Auction table
---@return nil
function ClientInterface:fillRow(Row, Auction)
    local auctionID, link = Auction.auctionID, Auction.link;
    local Info = self.ItemInfo[link] or {};
    local endsAt = tonumber(Auction.endsAt) or 0;
    local running = endsAt > 0;
    local mine = topBidIsMine(Auction);

    if (Row.link ~= link) then
        Row.link = link;
        Row.Icon:item(link);
        Row.Name:SetText(link);
    end

    Row.Favorite:active(self.Favorites[link]);

    if (Row.isDimmed ~= not running) then
        Row.isDimmed = not running;
        Row.Icon:dimmed(not running);
    end

    local unusable = self.Usable[link] == false;
    if (Row.isUnusable ~= unusable) then
        Row.isUnusable = unusable;
        Row.Icon.Icon:SetVertexColor(unpack(unusable and UI:theme().GDKP.unusable or NO_TINT));
    end

    local isBOE = Auction.isBOE;
    if (isBOE == nil) then
        isBOE = isBOEBindType(Info.bindType);
    end

    if (Row.isBOE ~= isBOE) then
        Row.isBOE = isBOE;
        Row.Boe:SetShown(isBOE);
        Row.Boe:ClearAllPoints();
        Row.Boe:SetPoint("LEFT", Row.Icon, "RIGHT", ROW_GAP, 0);
        Row.Text:SetPoint("LEFT", isBOE and Row.Boe or Row.Icon, "RIGHT", ROW_GAP, 0);
    end

    -- Only the auctioneer manages auctions, everyone else gets the room for their controls
    if (Row.showsManage ~= self.isAuctioneer) then
        Row.showsManage = self.isAuctioneer;
        Row.Manage:SetShown(self.isAuctioneer);
        Row.Controls:ClearAllPoints();
        Row.Controls:SetPoint("RIGHT", self.isAuctioneer and Row.Manage or Row, self.isAuctioneer and "LEFT" or "RIGHT", self.isAuctioneer and -ROW_GAP or -ROW_EDGE, 0);
    end

    local standing = self:standingOf(Auction, running);
    if (Row.standing ~= standing) then
        Row.standing = standing;
        self:styleStanding(Row);
    end

    local status, color = self:statusOf(Auction, running, standing);
    Row.Status:SetText(status);
    Row.Status:color(color);

    if (running) then
        local remaining = math.max(endsAt - GetServerTime(), 0);
        local barKey = ("%s:%s"):format(auctionID, endsAt);

        if (self.EndsAt[auctionID] ~= endsAt) then
            self.EndsAt[auctionID] = endsAt;
            self.Durations[auctionID] = nil;
        end

        local duration = math.max(self.Durations[auctionID] or 0, remaining);
        self.Durations[auctionID] = duration;

        -- Only restart the bar when the auction's end changed, e.g. after an anti snipe or a final call
        if (Row.barKey ~= barKey) then
            Row.barKey = barKey;
            Row.Bar:start(duration, remaining);
        end

        local tone = (standing == "winning" and "success") or (standing == "outbid" and "danger") or nil;
        if (Row.Bar.toneName ~= tone) then
            Row.Bar:tone(tone);
        end
    elseif (Row.barKey) then
        Row.barKey = nil;
        Row.Bar:pause();
        Row.Time:SetText("");
    end

    Row.Bar:SetShown(running);
    Row.Controls:SetShown(running);

    if (not running) then
        return;
    end

    local pending = self.Pending[auctionID] and true or false;
    local autoText = self.AutoBids[auctionID] and L["Stop"] or L["Auto"];

    if (Row.Auto:getText() ~= autoText) then
        Row.Auto:text(autoText);
    end

    if (Row.isPending ~= pending or Row.wasMine ~= mine) then
        Row.isPending, Row.wasMine = pending, mine;
        Row.Bid:enabled(not pending);
        Row.Auto:enabled(not pending);
        Row.Min:enabled(not pending and not mine);
    end

    local minimumBid = tostring(Client:minimumBidForAuction(auctionID));
    if (Row.minimumBid ~= minimumBid) then
        Row.minimumBid = minimumBid;
        Row.BidInput:placeholder(minimumBid);
    end

    -- Gold without decimals is a whole number
    local numeric = not GL:higherThanZero((Client.AuctionDetails or {}).precision);
    if (Row.isNumeric ~= numeric) then
        Row.isNumeric = numeric;
        Row.BidInput.EditBox:SetNumeric(numeric);
    end

    -- Don't overwrite what the player is typing
    local draft = self.Drafts[auctionID] or "";
    if (not Row.BidInput.hasFocus and Row.BidInput:getText() ~= draft) then
        Row.BidInput:text(draft);
    end
end

--[[ MANAGING AUCTIONS (AUCTIONEER ONLY) ]]

---@param question string
---@param onYes function
---@return nil
local function confirm(question, onYes)
    GL.Interface.Dialogs.PopupDialog:open({
        question = question,
        OnYes = onYes,
    });
end

--- Ask for the final call timer, at least 5 seconds
---
---@param onSeconds function (seconds)
---@return nil
local function askFinalCallTime(onSeconds)
    GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
        question = L["Give a final call timer of how many seconds?"],
        inputValue = Settings:get("GDKP.finalCallTime"),
        OnYes = function (seconds)
            seconds = math.floor(tonumber(strtrim(seconds or "")) or 0);

            if (seconds < 5) then
                GL:error(L["The minimum amount of seconds is 5"]);
                return;
            end

            Settings:set("GDKP.finalCallTime", seconds);
            onSeconds(seconds);
        end,
        focus = true,
    });
end

---@return table
function ClientInterface:manageMenu()
    if (self.ManageMenu) then
        return self.ManageMenu;
    end

    local Menu = UI.Menu();
    self.ManageMenu = Menu;

    local function selected()
        return auctions()[self.manageAuctionID or -1];
    end

    self.ManageTitle = UI.Text(Menu:row()):grow();
    Menu:divider();

    self.ManageFinalCall = Menu:item(L["Final Call"], function ()
        local auctionID = self.manageAuctionID;

        askFinalCallTime(function (seconds)
            Auctioneer:finalCall(auctionID, seconds);
        end);
    end):tooltip(L["Start a final call for this auction by giving a (usually shorter) bid timer"]);

    self.ManageClose = Menu:item(L["Close Auction"], function ()
        local Auction = selected();

        if (Auction) then
            confirm(("%s\n\n%s"):format(Auction.link, L["Are you sure?"]), function ()
                Auctioneer:closeAuction(Auction.auctionID);
            end);
        end
    end):tooltip(L["Close the auction. Players can no longer bid but the highest bid remains active"]);

    self.ManageClear = Menu:item(L["Clear bids"], function ()
        local Auction = selected();

        if (Auction) then
            confirm(("%s\n\n%s"):format(Auction.link, L["Remove all bids from the auction"]), function ()
                Auctioneer:clearBid(Auction.auctionID);
            end);
        end
    end):tooltip(L["Remove all bids from the auction"]);

    self.ManageDelete = Menu:item(L["Delete"], function ()
        local Auction = selected();

        if (Auction) then
            confirm(("%s\n\n%s"):format(Auction.link, L["Remove the item from the auction including its bid details. THIS CAN'T BE UNDONE!"]), function ()
                Auctioneer:deleteAuction(Auction.auctionID);
            end);
        end
    end):tooltip(L["Remove the item from the auction including its bid details. THIS CAN'T BE UNDONE!"]);

    self.ManageLedger = Menu:item(L["Ledger"], function ()
        GL.Interface.GDKP.Overview:open();
    end):tooltip(function (Owner)
        UI:showTooltip(Owner, (L["This item was sold. Use ledger (|c00%s/gdkp) to make changes!"]):format(strsub(UI:hex(UI:color("accent")), 3)));
    end);

    return Menu;
end

--- Sold auctions are changed in the ledger, the others can still be managed here
---
---@return nil
function ClientInterface:refreshManageMenu()
    local Auction = auctions()[self.manageAuctionID or -1];

    if (not Auction or (tonumber(Auction.endsAt) or -1) < 0 or not self.isAuctioneer) then
        self.ManageMenu:Hide();
        return;
    end

    local finalized = Auctioneer:auctionIsFinalized(Auction.auctionID);

    self.ManageTitle:text(Auction.link);
    self.ManageFinalCall:shown(not finalized);
    self.ManageClose:shown(not finalized);
    self.ManageClear:shown(not finalized);
    self.ManageDelete:shown(not finalized);
    self.ManageLedger:shown(finalized);
end

---@param Auction table|nil
---@param Anchor Frame
---@return nil
function ClientInterface:openManageMenu(Auction, Anchor)
    if (not Auction or not Auctioneer:auctionStartedByMe(Auction.auctionID)) then
        return;
    end

    local Menu = self:manageMenu();

    if (Menu:IsShown() and self.manageAuctionID == Auction.auctionID) then
        Menu:Hide();
        return;
    end

    self.manageAuctionID = Auction.auctionID;
    self:refreshManageMenu();
    Menu:open(Anchor);
end

--- The buttons that manage every auction at once
---
---@return nil
function ClientInterface:refreshAdmin()
    if (self.AdminSection) then
        self.AdminSection:shown(self.isAuctioneer and not self.Window.isCompact);
    end
end

---@return nil
function ClientInterface:closeAll()
    confirm(L["Close ALL auctions?"], function ()
        for auctionID in pairs(auctions()) do
            Auctioneer:closeAuction(auctionID);
        end
    end);
end

---@return nil
function ClientInterface:finalCallAll()
    askFinalCallTime(function (seconds)
        for auctionID in pairs(auctions()) do
            Auctioneer:finalCall(auctionID, seconds);
        end
    end);
end

---@return nil
function ClientInterface:finish()
    local finish = function ()
        Auctioneer:finish();
        self:close();
    end;

    -- Everything was finalized already, nothing to ask
    if (not hasRunningAuctions()) then
        finish();
        return;
    end

    confirm(L["Close ALL auctions and wrap up this multi-auction session?"], finish);
end

---@return nil
function ClientInterface:terminate()
    confirm(L["Remove all bids and close all auctions?"], function ()
        Auctioneer:terminate();
    end);
end

---@return nil
function ClientInterface:disenchant()
    confirm(L["Disenchant all finished but unsold items?"], function ()
        Auctioneer:disenchant();
    end);
end

--[[ TOOLBAR, MENUS AND VIEWS ]]

--- How many of the hide-items filters are on
---
---@return number
local function activeFilterCount()
    local count = 0;

    for _, key in ipairs({ "unusable", "BOE", }) do
        count = count + (Settings:get(filterSetting(key)) == true and 1 or 0);
    end

    for _, Filter in ipairs(ARMOR_FILTERS) do
        count = count + (Settings:get(filterSetting(Filter.key)) == true and 1 or 0);
    end

    for _, Filter in ipairs(MOD_FILTERS) do
        count = count + (Settings:get(filterSetting("Mods." .. Filter.key)) and 1 or 0);
    end

    return count;
end

---@return nil
function ClientInterface:refreshToolbar()
    if (not self.FavoritesButton) then
        return;
    end

    local filters = self.enableFilters and activeFilterCount() or 0;
    local Labels = {
        [self.FavoritesButton] = self.showFavorites and L["Show all"] or L["Show favorites"],
        [self.InactiveButton] = self.showInactive and L["Hide inactive"] or L["Show inactive"],
        [self.FiltersButton] = filters > 0 and ("%s (%d)"):format(L["Hide items"], filters) or L["Hide items"],
    };

    -- A new label means a new width and a new layout, so only change what changed
    for Button, label in pairs(Labels) do
        if (Button:getText() ~= label) then
            Button:text(label);
        end
    end
end

---@return table
function ClientInterface:filterMenu()
    if (self.FilterMenu) then
        return self.FilterMenu;
    end

    local Menu = UI.Menu();
    self.FilterMenu = Menu;

    local function setting(key)
        return function ()
            return Settings:get(filterSetting(key)) and true or false;
        end, function (checked)
            Settings:set(filterSetting(key), checked or nil);
            self:filterAndSort();
        end;
    end

    Menu:check(L["Hide items"], function ()
        return self.enableFilters;
    end, function (checked)
        self.enableFilters = checked;
        self:filterAndSort();
    end):tooltip(L["Enable / Disable the hidden items filter"]);
    Menu:divider();
    Menu:check(L["Unusable"], setting("unusable"));
    Menu:check(L["BOE"], setting("BOE"));
    Menu:label(ARMOR);

    for _, Filter in ipairs(ARMOR_FILTERS) do
        Menu:check(Filter.text, setting(Filter.key));
    end

    Menu:label(L["Stats"]);

    for _, Filter in ipairs(MOD_FILTERS) do
        Menu:check(Filter.text, setting("Mods." .. Filter.key));
    end

    return Menu;
end

---@return table
function ClientInterface:menu()
    if (self.Menu) then
        return self.Menu;
    end

    local Menu = UI.Menu();
    self.Menu = Menu;

    Menu:check(L["Announce sales in chat"], function ()
        return Settings:get("GDKP.MultiAuction.awardNotice") and true or false;
    end, function (checked)
        Settings:set("GDKP.MultiAuction.awardNotice", checked);
    end);
    Menu:check(L["Play sound when outbid"], function ()
        local sound = Settings:get("GDKP.outbidSound");

        return not GL:empty(sound) and sound ~= NO_SOUND;
    end, function (checked)
        Settings:set("GDKP.outbidSound", checked and OUTBID_SOUND or NO_SOUND);
    end);
    Menu:item(L["More sound options..."], function ()
        self.isOpeningSettings = true;
        self:close();
        self.isOpeningSettings = false;

        Settings:draw("GDKP", function ()
            self:open();
        end);
    end);
    Menu:divider();
    Menu:scale(L["Window Scale"], function ()
        return Settings:get("GDKP.MultiAuction.scale");
    end, function (scale)
        Settings:set("GDKP.MultiAuction.scale", scale);
        self.Window:rescale(scale);

        local AddItem = MultiAuction.AddItem;
        if (AddItem and AddItem.Window and AddItem.Window:IsShown()) then
            AddItem.Window:SetScale(scale);
            GL.Interface.GDKP.Overview:anchor(AddItem.Window, false, self.Window);
        end
    end);

    return Menu;
end

---@param compact boolean
---@return nil
function ClientInterface:applyCompact(compact)
    self.CompactHeader:shown(compact);

    for _, Section in ipairs(self.FullSections) do
        Section:shown(not compact);
    end

    self.Window:resizable(not compact);
    self:hideMenus();
    self:refreshAdmin();
    self:refreshIdentity();
end

---@return number|nil
function ClientInterface:rows()
    local rows = tonumber(Settings:get("GDKP.MultiAuction.rows"));

    return rows and math.max(UI:theme().GDKP.multiAuctionMinRows, math.floor(rows)) or nil;
end

--- Always the same height, so the window doesn't jump while filtering or when auctions finish
---
---@param rows number
---@return nil
function ClientInterface:applyRows(rows)
    local Theme = UI:theme();

    self.List:maxRows(rows):minHeight(Theme.List.padding * 2 + rows * Theme.GDKP.multiAuctionRowHeight);
end

--- Dragging the bottom edge of the window shows more or fewer items, one row at a time
---
---@param delta number How far the cursor moved down since the drag started
---@param finished boolean
---@return nil
function ClientInterface:resize(delta, finished)
    local Style = UI:theme().GDKP;
    local rowHeight = self.List:currentRowHeight();

    -- Grow until the window would leave the screen
    if (not self.ResizeStart) then
        local Window = self.Window;
        local rows = self.List.maxRowsValue;
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / Window:GetEffectiveScale();

        self.ResizeStart = {
            rows = rows,
            max = math.max(Style.multiAuctionMinRows, rows + math.floor((screenHeight - Window:GetHeight()) / rowHeight)),
        };
    end

    local Start = self.ResizeStart;
    local rows = math.max(Style.multiAuctionMinRows, math.min(Start.max, Start.rows + math.floor(delta / rowHeight + .5)));

    self:applyRows(rows);

    if (finished) then
        self.ResizeStart = nil;
        Settings:set("GDKP.MultiAuction.rows", rows);
    end
end

--[[ CONSTRUCTION ]]

---@return nil
function ClientInterface:hideMenus()
    for _, key in ipairs({ "Menu", "FilterMenu", "ManageMenu", }) do
        if (self[key]) then
            self[key]:Hide();
        end
    end
end

---@return nil
function ClientInterface:handleHide()
    self:hideMenus();

    if (MultiAuction.AddItem) then
        MultiAuction.AddItem:close();
    end

    if (not self.isOpeningSettings and GL.User.isInGroup and hasRunningAuctions()) then
        GL:notice(L["Bidding window closed, use |c00A79EFF/gl bid to reopen it!"]);
    end
end

---@return table
function ClientInterface:buildIdentityTile()
    local Tile = CreateFrame("Button", nil, self.Window);

    Tile.Surface = UI:surface(Tile, "window");
    Tile.Logo = Tile:CreateTexture(nil, "ARTWORK");
    Tile.Caption = UI.Text(Tile):font("bold"):justify("CENTER");
    Tile:SetPoint("TOPRIGHT", self.Window, "TOPLEFT", -UI:space("xs"), 0);

    UI:adopt(Tile, nil, IdentityTile);
    Tile:tooltip(function (Owner)
        if (self.CurrentIdentity and self.CurrentIdentity.tooltip) then
            UI:showTooltip(Owner, self.CurrentIdentity.tooltip);
        end
    end);
    Tile:onClick(function ()
        if (self.CurrentIdentity) then
            GL.Interface.Identity:openLink(self.CurrentIdentity);
        end
    end);
    self.Window:dragHandle(Tile);
    Tile:restyle();

    return Tile;
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function ClientInterface:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().GDKP;

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Place your bids"])
        :width(Style.multiAuctionWidth, Style.multiAuctionCompactWidth)
        :minimizable(true)
        :onCompact(function (_, compact)
            self:applyCompact(compact);
        end)
        :onResize(function (_, delta, finished)
            self:resize(delta, finished);
        end)
        :resizable(true);
    Window.Minimize:tooltip(L["Minimize"]);
    Window.Restore:tooltip(L["Restore"]);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("GDKP.MultiAuction.scale")) or 1);
    self.Window = Window;

    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        self:menu():toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);

    local Body = Window.Body;

    -- Minimized: the item count and the restore/close buttons
    self.CompactHeader = UI.Row(Body):gap("sm"):shown(false);
    local CompactText = UI.Stack(self.CompactHeader):gap("xxs"):grow();
    UI.Text(CompactText):font("bold"):text(L["Place your bids"]);
    self.CompactInfo = UI.Text(CompactText):size("sm"):color("muted");
    self.CompactHeader:add(Window.CompactActions);
    Window:dragHandle(self.CompactHeader);

    --[[
        SEARCH AND FILTERS
    ]]
    local Toolbar = UI.Row(Body):gap("sm");

    self.Search = UI.Input(Toolbar):placeholder(L["Search name or iLVL"]):grow()
        :tooltip(L["Supports item names and iLVL e.g. '252', '<252' etc"]);
    self.Search.EditBox:HookScript("OnTextChanged", function (_, userInput)
        if (userInput) then
            self:queueFilter(.3);
        end
    end);
    self.Search:onSubmit(function (Input)
        Input:clearFocus();
    end);

    self.FavoritesButton = UI.Button(Toolbar):onClick(function ()
        self.showFavorites = not self.showFavorites;
        self:filterAndSort();
        self:resetScroll();
    end);
    self.InactiveButton = UI.Button(Toolbar):tooltip(L["Show/Hide finished auctions"]):onClick(function ()
        self.showInactive = not self.showInactive;
        self:filterAndSort();
        self:resetScroll();
    end);
    self.FiltersButton = UI.Button(Toolbar);
    self.FiltersButton:onClick(function ()
        self:filterMenu():toggle(self.FiltersButton);
    end);

    --[[
        AUCTIONS
    ]]
    self.List = UI.List(Body)
        :rowHeight(Style.multiAuctionRowHeight)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Auction)
            self:fillRow(Row, Auction);
        end)
        :onRowClick(function (Row, Auction, mouseButton)
            self:handleRowClick(Row, Auction, mouseButton);
        end);
    self.List:items(self.Visible);

    self.Empty = UI.Text(self.List):text(L["No items match your search"]):color("muted");
    self.Empty:SetPoint("CENTER");

    -- The default number of rows comes from the theme
    Toolbar.applyStyle = function (_, Theme)
        self:applyRows(self:rows() or Theme.GDKP.multiAuctionRows);
    end;
    Toolbar:restyle();

    --[[
        TOTALS
    ]]
    local Summary = UI.Row(Body):gap("sm");
    self.SummaryText = UI.Text(Summary):size("sm"):color("muted"):grow();
    Summary:tooltip(function (Owner)
        if (self.SummaryTooltip) then
            UI:showTooltip(Owner, self.SummaryTooltip);
        end
    end);
    Window:dragHandle(Summary);

    --[[
        AUCTIONEER ONLY: MANAGE EVERY AUCTION AT ONCE
    ]]
    self.AdminSection = UI.Stack(Body):gap("xs"):shown(false);
    local AdminButtons = UI.Row(self.AdminSection):gap("sm");

    UI.Button(AdminButtons):text(L["Close all"]):grow(true, 0)
        :tooltip(L["Close ALL auctions\n\nAuctions with active bids on them will be sold and can not receive new bids!"])
        :onClick(function ()
            self:closeAll();
        end);
    UI.Button(AdminButtons):text(L["Final Call"]):grow(true, 0)
        :tooltip(L["Start a final call for this auction by giving a (usually shorter) bid timer"])
        :onClick(function ()
            self:finalCallAll();
        end);
    UI.Button(AdminButtons):text(L["Finish"]):grow(true, 0)
        :tooltip(L["Finish Multi-Auction session\n\nThis will close all auctions and announce the total pot in chat\nAuctions with active bids on them will be sold and can not receive new bids!"])
        :onClick(function ()
            self:finish();
        end);
    self.TerminateButton = UI.Button(AdminButtons):text(L["Terminate"]):grow(true, 0)
        :tooltip(L["Terminate Multi-Auction session\n\nThis will delete all bids on items that haven't sold yet and close all auctions!"])
        :onClick(function ()
            self:terminate();
        end);
    Window.TerminateButton = self.TerminateButton;
    UI.Button(AdminButtons):text(L["Disenchant"]):grow(true, 0)
        :tooltip(L["Disenchant unsold items\n\nThis will mark all unsold items as disenchanted and they will not show up in a new multi-auction session"])
        :onClick(function ()
            self:disenchant();
        end);

    self.AdminHint = UI.Text(self.AdminSection):size("sm"):color("dim"):fitHeight();
    self.AdminHint:text((L["With this window open, %s items to add them to the list"]):format(Settings:get("ShortcutKeys.rollOffOrAuction")));

    self.FullSections = { Toolbar, self.List, Summary, };
    self.IdentityTile = self:buildIdentityTile();

    self:refreshToolbar();
    self:applyCompact(false);

    return Window;
end
