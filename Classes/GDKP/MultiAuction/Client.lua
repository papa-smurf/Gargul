local L = Gargul_L;

---@type GL
local _, GL = ...;

---@type Settings
local Settings = GL.Settings;

---@class GDKPMultiAuctionClient
GL:tableSet(GL, "GDKP.MultiAuction.Client", {
    _initialized = false,
    detailsChanged = false,

    AuctionDetails = {},
});

---@type GDKPMultiAuctionClient
local Client = GL.GDKP.MultiAuction.Client;

---@type GDKPMultiAuctionAuctioneer
local Auctioneer = GL.GDKP.MultiAuction.Auctioneer;

---@type GDKPMultiAuctionClientInterface
local UI;

--[[ CONSTANTS ]]
local ENDS_AT_OFFSET = 1697932800;

---@return nil
function Client:_init()
    if (self._initialized) then
        return;
    end

    UI = GL.Interface.GDKP.MultiAuction.Client;

    self._initialized = true;

    -- Clear any running multi auctions when leaving a group
    GL.Events:register("GDKPMultiAuctionClientUserLeftGroupListener", "GL.USER_LEFT_GROUP", function ()
        if (Auctioneer:auctionStartedByMe()) then
            return;
        end

        -- The details go first, closing with auctions still running tells the player how to reopen the window
        self.AuctionDetails = {};
        UI:clear();
        UI:close();
    end);
end

--- This is used to determine which session to take over / participate in
--- when joining a group or logging (back) into the game
---
---@return string
---@test /dump _G.Gargul.GDKP.MultiAuction.Client:currentSessionHash();
function Client:currentSessionHash()
    if (type(self.AuctionDetails.Auctions) ~= "table"
        or GL:empty(self.AuctionDetails.Auctions)
    ) then
        return;
    end

    local BidDetails = (function ()
        local Result = {};

        for id, Details in pairs(self.AuctionDetails.Auctions or {}) do
            Result[id] = GL:implode({
                Details.link,
                GL:tableGet(Details, "CurrentBid.amount"),
                GL:tableGet(Details, "CurrentBid.player"),
            }, "-");
        end

        return Result;
    end)();

    return GL:implode({
        tonumber(self.AuctionDetails.antiSnipe) or 0,
        strlower(self.AuctionDetails.initiator),
        GL:stringHash(BidDetails)
    }, ".");
end

--- Drop anything that isn't a player with a numeric bid, we don't control what's sent to us
---
---@param BidsPerPlayer table
---@return table
local sanitizeBidsPerPlayer = function (BidsPerPlayer)
    local Sanitized = {};

    for player, bid in pairs(BidsPerPlayer) do
        bid = tonumber(bid);

        if (type(player) == "string" and bid) then
            Sanitized[player] = bid;
        end
    end

    return Sanitized;
end;

--- The default when it's 0 or lower, otherwise bidders could take over the top bid at the same price
---
---@param increment number|string|nil
---@return number
function Client:validIncrement(increment)
    for _, value in ipairs({ tonumber(increment) or 0, tonumber(Settings:get("GDKP.defaultIncrement")) or 0, }) do
        if (GL:gte(value, .0001)) then
            return value;
        end
    end

    return 1;
end

---@param Auctions table Auction objects with link, auctionID, minimum, increment, endsAt and optionally CurrentBid and BidsPerPlayer
---@return table
function Client:encodeAuctionsForComm(Auctions)
    local CommItems = {};

    for _, Details in pairs(Auctions or {}) do
        local dehydratedLink = GL:dehydrateItemLink(Details.link);

        if (dehydratedLink) then
            local CurrentBid;
            if (type(Details.CurrentBid) == "table") then
                CurrentBid = { Details.CurrentBid.player, Details.CurrentBid.amount, };
            end

            table.insert(CommItems, {
                Details.auctionID,
                dehydratedLink,
                Details.minimum,
                Details.increment,
                Details.endsAt,
                CurrentBid,
                not GL:empty(Details.BidsPerPlayer) and Details.BidsPerPlayer or nil,
            });
        end
    end

    return CommItems;
end

---@param CommItems table Positional array produced by Client:encodeAuctionsForComm
---@param callback function Receives auctions keyed by auctionID
---@return nil
function Client:decodeAuctionsFromComm(CommItems, callback)
    callback = type(callback) == "function" and callback or function () end;

    local Auctions = {};
    local pending = GL:count(CommItems);

    if (pending < 1) then
        callback(Auctions);
        return;
    end

    for _, CommItem in pairs(CommItems) do
        local auctionID, dehydratedLink, minimum, increment, endsAt, CurrentBid, BidsPerPlayer
            = CommItem[1], CommItem[2], CommItem[3], CommItem[4], CommItem[5], CommItem[6], CommItem[7];

        GL:hydrateItemLink(dehydratedLink, function (itemLink)
            pending = pending - 1;

            -- Don't store the dehydrated string as link if hydration failed
            if (itemLink) then
                Auctions[auctionID] = {
                    auctionID = auctionID,
                    itemID = GL:itemIDFromDehydratedLink(dehydratedLink),
                    link = itemLink,
                    minimum = minimum,
                    increment = self:validIncrement(increment), -- Older versions allow 0
                    endsAt = endsAt,
                    CurrentBid = type(CurrentBid) == "table" and {
                        player = CurrentBid[1],
                        amount = CurrentBid[2],
                    } or nil,
                    BidsPerPlayer = type(BidsPerPlayer) == "table" and sanitizeBidsPerPlayer(BidsPerPlayer) or nil,
                };
            end

            if (pending < 1) then
                callback(Auctions);
            end
        end);
    end
end

---@return nil
function Client:start(Message)
    -- Make sure that whoever sent us this message is actually allowed to start a multi-auction
    if (not Auctioneer:userIsAllowedToBroadcast(GL:tableGet(Message, "Sender.id", Message.Sender.name))) then
        return;
    end

    if (not GL.Version:leftIsNewerThanOrEqualToRight(Message.version, "7.2.2")) then
        GL:error((L["The loot master (%s) is outdated, this can cause bids to fail!"]):format(GL:formatPlayerName(Message.Sender.fqn)));
    end

    self:decodeAuctionsFromComm(GL:tableGet(Message, "content.ItemDetails", {}), function (Auctions)
        self.AuctionDetails = {
            initiator = Message.Sender.fqn,
            antiSnipe = Message.content.antiSnipe,
            bth = Message.content.bth,
            precision = Message.content.precision or 0,
            Auctions = Auctions,
        };

        local runningAuctions = false;
        local serverTime = GetServerTime();
        for _, Item in pairs(Auctions) do
            if (serverTime < Item.endsAt) then
                runningAuctions = true;
            end
        end

        UI:clear();
        UI:resetView();
        UI:open();

        -- Looks like there are no active auctions, this can happen when joining a new group with expired data
        if (not runningAuctions) then
            UI:close();
        end
    end);
end

---@param link table|string item link
---@param duration number
---@param minimum number
---@param increment number
---@return nil
function Client:addToCurrentSession(link, duration, minimum, increment)
    if (duration ~= nil or type(link) ~= "table") then
        GL:error("Pass a table instead of multiple arguments")
        return;
    end

    if (not Auctioneer:auctionStartedByMe()
        or GL:empty(self.AuctionDetails.Auctions)
    ) then
        return;
    end

    duration = link.duration;
    minimum = link.minimum;
    increment = self:validIncrement(GL:floor(link.increment, self.AuctionDetails.precision));

    link = link.link;

    local lastAuctionID = 0;
    for id in pairs(GL:tableColumn(self.AuctionDetails.Auctions, "auctionID") or {}) do
        if (id > lastAuctionID) then
            lastAuctionID = lastAuctionID + 1;
        end
    end
    lastAuctionID = lastAuctionID + 1;

    GL:onItemLoadDo(link, function (Item)
        if (not Item) then
            return;
        end

        self.AuctionDetails.Auctions[lastAuctionID] = {
            auctionID = lastAuctionID,
            isBOE = GL:inTable({ Enum.ItemBind.OnEquip, Enum.ItemBind.Quest }, Item.bindType),
            itemLevel = Item.level,
            name = Item.name,
            quality = Item.quality,
            link = Item.link,
            minimum = minimum,
            increment = increment,
            endsAt = GetServerTime() + duration,
        };

        Auctioneer.IDsToAnnounce[lastAuctionID] = true;
        Auctioneer.detailsChanged = true;

        GL:after(1.15, "GDKP.MultiAuction.syncNewItems", function ()
            Auctioneer:syncNewItems();
        end);
    end);
end

---@param auctionID number
---@param amount number
---@param onConfirm function|nil
---
---@return nil
function Client:autobid(auctionID, amount, onConfirm)
    if (Auctioneer:auctionStartedByMe(auctionID)) then
        Auctioneer:processBid({
            Sender = {
                fqn = GL.User.fqn,
                isSelf = true,
            },
            content = GL:implode({ auctionID, amount, 1, }, "|"),
        });

        return onConfirm and onConfirm(true) or nil;
    end

    GL.CommMessage.new({
        action = GL.Data.Constants.Comm.Actions.bidOnGDKPMultiAuction,
        content = GL:implode({ auctionID, amount, 1, }, "|"),
        channel = "WHISPER",
        recipient = self.AuctionDetails.initiator,
        onConfirm = onConfirm,
    }):send();
end

---@param auctionID number
---@param onConfirm function|nil
---
---@return nil
function Client:stopAutobid(auctionID, onConfirm)
    return self:bid(auctionID, -1, onConfirm);
end

---@param auctionID number
---@param amount number
---@param onConfirm function|nil
---
---@return nil
function Client:bid(auctionID, amount, onConfirm)

    if (Auctioneer:auctionStartedByMe(auctionID)) then
        Auctioneer:processBid({
            Sender = {
                fqn = GL.User.fqn,
                isSelf = true,
            },
            content = GL:implode({ auctionID, amount, }, "|"),
        });

        return onConfirm and onConfirm(true) or nil;
    end

    GL.CommMessage.new({
        action = GL.Data.Constants.Comm.Actions.bidOnGDKPMultiAuction,
        content = GL:implode ({ auctionID, amount, }, "|"),
        channel = "WHISPER",
        recipient = self.AuctionDetails.initiator,
        onConfirm = onConfirm,
    }):send();
end

--- The loot master sent us an update of all top bids, refresh our UI
---
---@param Message CommMessage
---@return nil
function Client:updateBids(Message)
    if (not self.AuctionDetails
        or self.AuctionDetails.initiator ~= Message.Sender.fqn
    ) then
        return;
    end

    for auctionID, Change in pairs(Message.content or {}) do
        (function ()
            if (type(Change) ~= "table") then
                return;
            end

            local amount, endsAt, bidder, BidsPerPlayer, NewItemDetails
                = tonumber(Change[1]) or 0, Change[2], Change[3], Change[4], Change[5];

            -- This is a new item, add it to the auction
            if (not Message.Sender.isSelf and NewItemDetails) then
                NewItemDetails.increment = self:validIncrement(NewItemDetails.increment);
                self.AuctionDetails.Auctions[auctionID] = NewItemDetails;

                GL:after(.2, "GDKP.MultiAuction.refreshUI", function ()
                    UI:refresh(true);
                end);
            end

            if (not GL:tableGet(self.AuctionDetails, "Auctions." .. auctionID)) then
                return;
            end

            local bidderIsMe = GL:playerNamesMatch(bidder, GL.User.fqn);

            -- The auctioneer already did this on his end before sending it to us
            if (not Message.Sender.isSelf) then
                -- Bid history, used for the bids tooltip
                if (type(BidsPerPlayer) == "table") then
                    self.AuctionDetails.Auctions[auctionID].BidsPerPlayer = sanitizeBidsPerPlayer(BidsPerPlayer);
                end

                -- There are no bids
                if (GL:lt(amount, .0001)) then
                    Client.AuctionDetails.Auctions[auctionID].iWasOutBid = false;

                -- We're top bidder again
                elseif (Client.AuctionDetails.Auctions[auctionID].iWasOutBid
                    and bidderIsMe
                ) then
                    Client.AuctionDetails.Auctions[auctionID].iWasOutBid = false;

                -- We were top bidder but not anymore
                elseif (not Client.AuctionDetails.Auctions[auctionID].iWasOutBid
                    and not bidderIsMe
                    and GL:playerNamesMatch(GL:tableGet(Client.AuctionDetails.Auctions[auctionID], "CurrentBid.player", ""), GL.User.fqn)
                ) then
                    Client:outbidNotification();

                    Client.AuctionDetails.Auctions[auctionID].iWasOutBid = true;
                end
            end

            if (GL:gt(amount, 0)) then
                self.AuctionDetails.Auctions[auctionID].CurrentBid = {
                    amount = amount,
                    player = bidder,
                };
            else
                self.AuctionDetails.Auctions[auctionID].CurrentBid = nil;
            end

            if (endsAt) then
                self.AuctionDetails.Auctions[auctionID].endsAt = endsAt > 0 and endsAt + ENDS_AT_OFFSET or endsAt;

                if (self.AuctionDetails.Auctions[auctionID].endsAt == 0
                    and GL:gt(amount, 0)
                    and GL.Settings:get("GDKP.MultiAuction.awardNotice")
                ) then
                    print(("|c00FFF569" .. L["%s bought %s for %s"] .. "|r"):format(
                        GL:formatPlayerName(bidder, { colorize = true, }),
                        self.AuctionDetails.Auctions[auctionID].link,
                        GL:goldToMoneyTexture(amount)
                    ));
                end
            end
        end)();
    end

    UI:refresh();
end

--- The session's precision is used, not our own setting, so we round the same way the auctioneer does
---
---@param auctionID number
---@param bid number
---@return number
---@test /dump _G.Gargul.GDKP.MultiAuction.Client:roundBidToClosestIncrement(1, 1399);
function Client:roundBidToClosestIncrement(auctionID, bid)
    bid = tonumber(bid) or 0;
    local Auction = GL:tableGet(self.AuctionDetails, "Auctions." .. auctionID);

    if (not Auction
        or GL:lt(bid, Auction.minimum)
    ) then
        return bid;
    end

    return bid == Auction.minimum and bid
        or Auction.minimum + GL:floor((bid - Auction.minimum) / Auction.increment, self.AuctionDetails.precision or 0) * Auction.increment;
end

--- Check if the given bid is valid for the given auction ID
---
---@param auctionID string
---@param bid number
---@return boolean
function Client:isBidValidForAuction(auctionID, bid)
    bid = tonumber(bid) or 0;
    if (GL:lt(bid, .0001)) then
        return false;
    end

    local Auction = GL:tableGet(self.AuctionDetails, "Auctions." .. auctionID);
    if (not Auction) then
        return false;
    end

    local currentBid = GL:tableGet(Auction, "CurrentBid.amount", 0);
    local hasCurrentBid = not GL:e(currentBid, 0);

    -- We accept bids lower than minimum, but never lower than the minimum increment
    -- The client does not know about the auctioneer's setup so for clients we assume that lowballing is allowed
    -- If it's not then they'll get a whisper from the auctioneer telling them it's not ok to bid lower
    if (Settings:get("GDKP.acceptBidsLowerThanMinimum") or not Auctioneer:auctionStartedByMe()) then
        return (not hasCurrentBid and GL:gte(bid, Auction.minimum)) or GL:gte(bid, currentBid + Auction.increment);
    end

    return (not hasCurrentBid and GL:gte(bid, Auction.minimum)) or (hasCurrentBid and GL:gte(bid, currentBid + Auction.increment));
end

--- Return the minimum bid for the give auction
---
---@param auctionID number
---@return number
function Client:minimumBidForAuction(auctionID)
    local Auction = GL:tableGet(self.AuctionDetails, "Auctions." .. auctionID);
    if (not Auction) then
        return 0;
    end

    local currentBid = GL:tableGet(Auction, "CurrentBid.amount");
    return currentBid and currentBid + Auction.increment or Auction.minimum;
end

--- Let the user know that he was outbid
---
---@return nil
function Client:outbidNotification()
    -- Flash the game icon in case the player alt-tabbed
    FlashClientIcon();

    GL:after(2, "GDKP.MultiAuction.OutbidNotification", function ()
        -- Play a sound if the user enabled it
        local outbidSound = GL.Settings:get("GDKP.outbidSound");
        if (not GL:empty(outbidSound)) then
            local sound = LibStub("LibSharedMedia-3.0"):Fetch("sound", outbidSound);
            GL:playSound(sound);
        end

        -- Provide visual feedback when you are outbid and the bidding window is closed
        if (not UI:isShown()) then
            if (UnitAffectingCombat("player")) then
                GL:info(L["You were outbid!"]);
            else
                self:showOutbidAlert();
            end
        end
    end);
end

---@return nil
function Client:showOutbidAlert()
    GL.Interface.Alerts:fire("GargulAlert", {
        title = L["You were outbid!"],
        hint = L["Click to open the bid window"],
        onClick = function () UI:open(); end,
    });
end

GL:registerForInit(Client);