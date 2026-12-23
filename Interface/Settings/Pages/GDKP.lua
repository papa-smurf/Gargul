---@type GL
local _, GL = ...;
local L = Gargul_L;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;
local Format = SettingsWindow.Rows.Format;
local seconds, secondsOrOff, percentage = Format.seconds, Format.secondsOrOff, Format.percentage;

---@return nil
local function refreshBidderQueue()
    local BidderQueue = GL.Interface.GDKP.BidderQueue;

    if (not GL.Settings:get("GDKP.enableBidderQueue")) then
        BidderQueue:close();
        return;
    end

    BidderQueue:open();
    BidderQueue:refreshTable();
end

--[[ BIDDING ]]

Pages.gdkpBidding = {
    id = "gdkpBidding",
    title = L["Bidding"],
    keywords = L["bidder raider"],
    Actions = {
        {
            text = L["Open GDKP"],
            onClick = function ()
                SettingsWindow:close();
                GL.Commands:call("gdkp");
            end,
        },
    },
    Groups = {
        {
            title = L["Bid window"],
            Settings = {
                {
                    id = "GDKP.showBidWindow",
                    type = "checkbox",
                    label = L["Show the bid window"],
                    description = L["Show the bid window whenever the master looter starts an auction. This only works if the master looter uses Gargul!"],
                },
                {
                    id = "GDKP.bidderScale",
                    type = "slider",
                    label = L["Bid window scale"],
                    keywords = L["size magnification"],
                    min = .8,
                    max = 1.8,
                    step = .1,
                    format = percentage,
                    parent = "GDKP.showBidWindow",
                    onChange = function (value)
                        local Window = GL.Interface.GDKP.Bidder.Window;

                        if (Window and type(Window.SetScale) == "function") then
                            Window:SetScale(value);
                        end
                    end,
                },
                {
                    id = "GDKP.outbidSound",
                    type = "sound",
                    label = L["Outbid sound"],
                    description = L["Plays when someone outbids you"],
                    keywords = L["audio alert"],
                },
            },
        },
        {
            title = L["Upcoming items"],
            Settings = {
                {
                    id = "GDKP.enableBidderQueue",
                    type = "checkbox",
                    label = L["Show upcoming items"],
                    description = L["Show the GDKP bid queue that allows you to prebid on queued items"],
                    keywords = L["queue prebid"],
                    onChange = refreshBidderQueue,
                },
                {
                    id = "GDKP.bidderQueueHideUnusable",
                    type = "checkbox",
                    label = L["Hide unusable items"],
                    description = L["Only list items your character can use"],
                    parent = "GDKP.enableBidderQueue",
                    onChange = function ()
                        GL.Interface.GDKP.BidderQueue:refreshTable();
                    end,
                },
            },
        },
        {
            title = L["Multi-auction"],
            Settings = {
                {
                    id = "GDKP.MultiAuction.awardNotice",
                    type = "checkbox",
                    label = L["Announce sales in chat"],
                    description = L["Print a chat message when a multi-auction item is sold"],
                },
            },
        },
    },
};

--[[ AUCTIONS ]]

Pages.gdkpAuctions = {
    id = "gdkpAuctions",
    title = L["Auctions"],
    keywords = L["auctioneer master looter"],
    Groups = {
        {
            title = L["New auctions"],
            help = L["The auctioneer remembers the time and anti snipe you used last"],
            Settings = {
                {
                    id = "GDKP.time",
                    type = "number",
                    label = L["Auction time in seconds"],
                    keywords = L["duration timer"],
                    min = 5,
                    integer = true,
                },
                {
                    id = "GDKP.antiSnipe",
                    type = "number",
                    label = L["Anti snipe in seconds"],
                    description = L["A bid with less time left than this resets the timer to it. 0 turns it off"],
                    min = 0,
                    integer = true,
                },
            },
        },
        {
            title = L["Bids"],
            Settings = {
                {
                    id = "GDKP.acceptBidsLowerThanMinimum",
                    type = "checkbox",
                    label = L["Accept bids lower than minimum"],
                    description = L["Accept bids that don't meet the minimum, useful for identifying off spec bids"],
                },
                {
                    id = "GDKP.invalidBidsTriggerAntiSnipe",
                    type = "checkbox",
                    label = L["Allow invalid bids to trigger anti-snipe"],
                    description = L["Bids that are too low will still trigger the anti-snipe timer"],
                },
                {
                    id = "GDKP.auctionEndLeeway",
                    type = "slider",
                    label = L["Late bid leeway"],
                    description = L["Accept bids till how long after auction an auction ends?"],
                    min = 1,
                    max = 5,
                    step = .5,
                    format = seconds,
                },
            },
        },
        {
            title = L["Auctioneer window"],
            Settings = {
                {
                    id = "GDKP.autoAwardViaAuctioneer",
                    type = "checkbox",
                    label = L["Auto award items"],
                    description = L["Auto award an item to the highest bidder when the timer runs out (clicking \"Stop\" during an auction will not trigger this)"],
                },
                {
                    id = "GDKP.minimizeAuctioneerOnStart",
                    type = "checkbox",
                    label = L["Minimize on start"],
                    description = L["Shrink the auctioneer window while an auction runs"],
                },
                {
                    id = "GDKP.minimizeAuctioneerOnAward",
                    type = "checkbox",
                    label = L["Minimize on award"],
                    description = L["Shrink the auctioneer window after awarding an item"],
                },
            },
        },
        {
            title = L["Gold"],
            Settings = {
                {
                    id = "GDKP.precision",
                    type = "slider",
                    label = L["Decimals in bids"],
                    description = L["2 allows silver, 4 allows copper"],
                    keywords = L["precision silver copper"],
                    min = 0,
                    max = 4,
                    step = 1,
                    reload = true,
                },
            },
        },
    },
};

--[[ QUEUE ]]

Pages.gdkpQueue = {
    id = "gdkpQueue",
    title = L["Queue"],
    Groups = {
        {
            title = L["Queue"],
            Settings = {
                {
                    id = "GDKP.disableQueues",
                    type = "checkbox",
                    invert = true,
                    label = L["Use queues"],
                    description = L["Line up items and auction them one after another"],
                },
                {
                    id = "GDKP.addDropsToQueue",
                    type = "checkbox",
                    label = L["Automatically add drops to queue"],
                    parent = "GDKP.disableQueues",
                },
                {
                    id = "GDKP.addBOEDropsToQueue",
                    type = "checkbox",
                    label = L["Include BOEs"],
                    parent = "GDKP.addDropsToQueue",
                },
                {
                    id = "GDKP.minimumDropQuality",
                    type = "select",
                    label = L["Minimum quality"],
                    description = L["Drops below this quality aren't added"],
                    parent = "GDKP.addDropsToQueue",
                    options = function ()
                        local Options = {};
                        local Colors = GL.Data.Constants.ItemQualityColors;

                        for quality = 0, #Colors do
                            table.insert(Options, {
                                value = quality,
                                text = ("|c00%s%s|r"):format(Colors[quality].hex, _G["ITEM_QUALITY" .. quality .. "_DESC"] or Colors[quality].description),
                            });
                        end

                        return Options;
                    end,
                },
                {
                    id = "GDKP.queuedAuctionNoBidsAction",
                    type = "select",
                    label = L["When no one bids"],
                    description = L["Default action when no one bids on a queued auction"],
                    parent = "GDKP.disableQueues",
                    options = function ()
                        local Actions = GL.Data.Constants.GDKP.QueuedAuctionNoBidsActions;

                        return {
                            { value = Actions.NOTHING, text = L["Do nothing"], },
                            { value = Actions.SKIP, text = L["Skip to the next item"], },
                            { value = Actions.DISENCHANT, text = L["Disenchant"], },
                        };
                    end,
                },
                {
                    id = "GDKP.delayBetweenQueuedAuctions",
                    type = "slider",
                    label = L["Delay in seconds between queued auctions"],
                    parent = "GDKP.disableQueues",
                    min = 1,
                    max = 30,
                    step = 1,
                    format = seconds,
                },
            },
        },
    },
};

--[[ ANNOUNCEMENTS ]]

Pages.gdkpAnnouncements = {
    id = "gdkpAnnouncements",
    title = L["Announcements"],
    keywords = L["chat raid warning"],
    Groups = {
        {
            title = L["During the auction"],
            Settings = {
                {
                    id = "GDKP.announceAuctionStart",
                    type = "checkbox",
                    label = L["Announce auction start"],
                },
                {
                    id = "GDKP.announceNewBid",
                    type = "checkbox",
                    label = L["Announce incoming bids"],
                    description = L["Announce all accepted bids in group chat"],
                },
                {
                    id = "GDKP.announceNewBidInRW",
                    type = "checkbox",
                    label = L["Announce incoming bids in raid warning"],
                    description = L["Announce bids in /rw instead of /ra"],
                    parent = "GDKP.announceNewBid",
                },
                {
                    id = "GDKP.notifyIfBidTooLow",
                    type = "checkbox",
                    label = L["Whisper bidder if bid is too low"],
                },
            },
        },
        {
            title = L["Countdown"],
            Settings = {
                {
                    id = "GDKP.announceCountdownInRW",
                    type = "checkbox",
                    label = L["Announce countdown in raid warning"],
                    description = L["Announce countdown in /rw instead of /ra"],
                },
                {
                    id = "GDKP.numberOfSecondsToCountdown",
                    type = "slider",
                    label = L["Countdown every second starting from (0 to disable)"],
                    min = 0,
                    max = 25,
                    step = 1,
                    format = secondsOrOff,
                },
                {
                    id = "GDKP.numberOfFiveSecondsToCountdown",
                    type = "slider",
                    label = L["Countdown every 5 seconds starting from (0 to disable)"],
                    min = 0,
                    max = 30,
                    step = 5,
                    format = secondsOrOff,
                },
                {
                    id = "GDKP.announceFinalCall",
                    type = "checkbox",
                    label = L["Announce final call"],
                },
                {
                    id = "GDKP.finalCallTime",
                    type = "slider",
                    label = L["Final call jumps to"],
                    parent = "GDKP.announceFinalCall",
                    min = 5,
                    max = 30,
                    step = 1,
                    format = seconds,
                },
            },
        },
        {
            title = L["After the auction"],
            Settings = {
                {
                    id = "GDKP.announceBidsClosed",
                    type = "checkbox",
                    label = L["Announce when bidding closes"],
                },
                {
                    id = "GDKP.announcePotAfterAuction",
                    type = "checkbox",
                    label = L["Announce pot after awarding item"],
                },
            },
        },
    },
};

--[[ CUTS AND TRADING ]]

Pages.gdkpCuts = {
    id = "gdkpCuts",
    title = L["Cuts and trading"],
    keywords = L["pot payout mail"],
    Groups = {
        {
            title = L["Mutators"],
            Settings = {
                {
                    id = "GDKP.Mutators",
                    type = "custom",
                    label = L["Default mutators"],
                    description = L["Bonuses or penalties for raiders, for example for their role. These are added to every new session"],
                    keywords = L["bonus penalty tank healer"],
                    build = function (Parent, Row)
                        Row.fill = function ()
                            SettingsWindow.Mutators:refresh();
                        end;

                        return SettingsWindow.Mutators:build(Parent);
                    end,
                },
            },
        },
        {
            title = L["Trading"],
            Settings = {
                {
                    id = "GDKP.whisperGoldDetails",
                    type = "checkbox",
                    label = L["Whisper a gold to give or receive message"],
                },
                {
                    id = "GDKP.addGoldToTradeWindow",
                    type = "checkbox",
                    label = L["Automatically add gold you owe"],
                },
            },
        },
    },
};

--[[ LEDGER AND HISTORY ]]

Pages.gdkpLedger = {
    id = "gdkpLedger",
    title = L["Ledger and history"],
    Groups = {
        {
            title = L["History"],
            Settings = {
                {
                    id = "GDKP.showHistoryOnTooltip",
                    type = "checkbox",
                    label = L["Loot master only: Show GDKP data on item tooltips"],
                    keywords = L["tooltip"],
                },
                {
                    id = "GDKP.ledgerAuctionScale",
                    type = "slider",
                    label = L["Auction scale"],
                    description = L["How tightly auctions are packed together in the /gdkp overview"],
                    keywords = L["ledger size"],
                    min = 11,
                    max = 50,
                    step = 1,
                    saveOnRelease = true,
                    onChange = function ()
                        if (GL.Interface.GDKP.Overview.isVisible) then
                            GL.Interface.GDKP.Overview:refreshLedger();
                        end
                    end,
                },
            },
        },
        {
            title = L["Danger zone"],
            Settings = {
                {
                    id = "gdkp.resetPrices",
                    type = "button",
                    label = L["Reset all minimum prices and increments"],
                    description = L["Removes every item price, including the ones you imported"],
                    buttonText = L["Reset"],
                    confirm = L["Are you sure you want to reset all individual item settings?"],
                    action = function ()
                        GL.GDKP:resetPerItemSettings();
                    end,
                },
                {
                    id = "gdkp.resetSettings",
                    type = "button",
                    label = L["Reset GDKP settings to default"],
                    description = L["Item prices are kept. Requires a /reload"],
                    buttonText = L["Reset"],
                    confirm = L["Are you sure you want to reset all GDKP settings?"],
                    action = function ()
                        local PerItemSettings = GL.Settings:get("GDKP.SettingsPerItem", {});
                        GL.Settings:set("GDKP", {});
                        GL.Settings:set("GDKP.SettingsPerItem", PerItemSettings);
                        GL.ReloadUI();
                    end,
                },
                {
                    id = "gdkp.deleteSessions",
                    type = "button",
                    label = L["Reset GDKP session data"],
                    description = L["Deletes every session and auction. Item prices are kept"],
                    buttonText = L["Delete"],
                    confirm = L["Are you sure you want to delete all session data? You will lose ALL auction data. Use with extreme caution!"],
                    action = function ()
                        GL.GDKP:deleteAllSessionData();
                    end,
                },
            },
        },
    },
};
