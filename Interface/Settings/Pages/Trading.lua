---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;
local Format = SettingsWindow.Rows.Format;
local Options = SettingsWindow.Rows.Options;

--[[ TRADE TIMERS ]]

--- Bars that are already showing have to go away first to pick up visibility changes
---
---@return nil
local function rebuildBars()
    GL.Interface.TradeTime.Overview:close();
    GL.Interface.TradeTime.Overview:refresh();
end

---@return nil
local function refreshBars()
    GL.Interface.TradeTime.Overview:refresh();
end

--- An inline icon at text height
---
---@param name string
---@return string
local function icon(name)
    return ("|TInterface\\AddOns\\Gargul\\Assets\\Icons\\%s:0|t"):format(name);
end

Pages.tradeTimers = {
    id = "tradeTimers",
    title = L["Trade timers"],
    description = L["When obtaining items that have time left to trade, Gargul can show timer to let you know when an item's trade window is coming to an end. You can use these bars to directly roll out or award loot!"],
    keywords = L["bars countdown tradable"],
    Groups = {
        {
            title = L["Timer bars"],
            Settings = {
                {
                    id = "LootTradeTimers.enabled",
                    type = "checkbox",
                    label = L["Timer bars"],
                    description = L["Show timer bars for BoP items that can still be traded for a limited time"],
                    onChange = rebuildBars,
                },
                {
                    id = "LootTradeTimers.showOnlyWhenMasterLooting",
                    type = "checkbox",
                    label = L["Only show bars when I'm the master looter"],
                    parent = "LootTradeTimers.enabled",
                    onChange = rebuildBars,
                },
                {
                    id = "LootTradeTimers.maximumNumberOfBars",
                    type = "slider",
                    label = L["Maximum number of active countdown bars"],
                    parent = "LootTradeTimers.enabled",
                    min = 1,
                    max = 50,
                    step = 1,
                    onChange = refreshBars,
                },
                {
                    id = "LootTradeTimers.maximumTradeTimeLeft",
                    type = "slider",
                    label = L["Show bars with less time left than"],
                    keywords = L["minutes"],
                    parent = "LootTradeTimers.enabled",
                    min = 1,
                    max = 120,
                    step = 1,
                    format = Format.minutes,
                    onChange = refreshBars,
                },
                {
                    id = "LootTradeTimers.hideAwarded",
                    type = "checkbox",
                    label = L["Hide all awarded items"],
                    parent = "LootTradeTimers.enabled",
                    onChange = rebuildBars,
                },
                {
                    id = "LootTradeTimers.hideAwardedToSelf",
                    type = "checkbox",
                    label = L["Hide items awarded to self"],
                    parent = "LootTradeTimers.enabled",
                    showIf = function ()
                        return not Settings:get("LootTradeTimers.hideAwarded");
                    end,
                    onChange = rebuildBars,
                },
                {
                    id = "LootTradeTimers.hideDisenchanted",
                    type = "checkbox",
                    label = L["Hide disenchanted items"],
                    parent = "LootTradeTimers.enabled",
                    onChange = rebuildBars,
                },
                {
                    id = "tradeTimers.icons",
                    type = "info",
                    label = L["Handled items"],
                    description = L["Bars turn black once an item is handled. %s means it was awarded, %s means it was marked for disenchanting"]:format(icon("trophy"), icon("disenchant")),
                },
                {
                    id = "tradeTimers.demo",
                    type = "custom",
                    label = L["Demo"],
                    description = L["Give every item in your bags a fake trade time, to see what the bars look like"],
                    keywords = L["test preview"],
                    build = function (_, Row)
                        local Button = UI.Button(Row.Line);

                        Button:onClick(function ()
                            GL.TradeTime.testEnabled = not GL.TradeTime.testEnabled;
                            refreshBars();

                            if (GL.TradeTime.testEnabled) then
                                GL.Events:fire("BAG_UPDATE_DELAYED");
                            end

                            Row.fill();
                        end);

                        Row.fill = function ()
                            Button:text(GL.TradeTime.testEnabled and L["Stop"] or L["Demo"]);
                        end;

                        return Button;
                    end,
                },
            },
        },
        {
            title = L["Raid BoE items"],
            Settings = {
                {
                    id = "LootTradeTimers.includeRaidBoEs",
                    type = "checkbox",
                    label = L["Include BoE items obtained in raids"],
                    description = L["Show BoE items that enter your bags in a raid instance, so you don't forget to hand them out"],
                    parent = "LootTradeTimers.enabled",
                    onChange = rebuildBars,
                },
                {
                    id = "LootTradeTimers.raidBoEDuration",
                    type = "slider",
                    label = L["Show raid BoE items for (minutes)"],
                    parent = "LootTradeTimers.includeRaidBoEs",
                    min = 30,
                    max = 240,
                    step = 5,
                    format = Format.minutes,
                    onChange = rebuildBars,
                },
                {
                    id = "LootTradeTimers.raidBoEMinimumQuality",
                    type = "select",
                    label = L["Minimum quality of raid BoE items"],
                    parent = "LootTradeTimers.includeRaidBoEs",
                    options = function ()
                        return Options.quality(3, 4);
                    end,
                    onChange = rebuildBars,
                },
            },
        },
    },
};

--[[ TRADE ANNOUNCEMENTS ]]

Pages.tradeAnnouncements = {
    id = "tradeAnnouncements",
    title = L["Trade announcements"],
    description = L["Announce what you trade in group chat. Gold trades are always announced while you run a GDKP session."],
    keywords = L["gold enchant chat"],
    Groups = {
        {
            title = L["Announcing"],
            Settings = {
                {
                    id = "TradeAnnouncements.mode",
                    type = "select",
                    label = L["Announce trades"],
                    options = function ()
                        return {
                            { value = "NEVER", text = L["Never"], },
                            { value = "ALWAYS", text = L["Always"], },
                            { value = "WHEN_IN_GROUP", text = L["When in a group/raid"], },
                            { value = "WHEN_ASSIST", text = L["When I have lead/assist"], },
                            { value = "WHEN_MASTERLOOTER", text = L["Only when I'm the master looter"], },
                        };
                    end,
                },
                {
                    id = "TradeAnnouncements.minimumQualityOfAnnouncedLoot",
                    type = "select",
                    label = L["Minimum quality"],
                    description = L["The minimum quality an item should have in order to be announced in chat"],
                    options = function ()
                        return Options.quality(0, 5);
                    end,
                },
                {
                    id = "TradeAnnouncements.alwaysAnnounceEnchantments",
                    type = "checkbox",
                    label = L["Always announce enchantments"],
                    description = L["Announce trades that include enchants regardless of the setting above"],
                },
            },
        },
        {
            title = L["What to announce"],
            Settings = {
                {
                    id = "TradeAnnouncements.itemsGiven",
                    type = "checkbox",
                    label = L["Items given"],
                    description = L["Announce items given in a trade"],
                },
                {
                    id = "TradeAnnouncements.itemsReceived",
                    type = "checkbox",
                    label = L["Items received"],
                    description = L["Announce items received in a trade"],
                },
                {
                    id = "TradeAnnouncements.goldGiven",
                    type = "checkbox",
                    label = L["Gold given"],
                    description = L["Announce gold given in a trade"],
                },
                {
                    id = "TradeAnnouncements.goldReceived",
                    type = "checkbox",
                    label = L["Gold received"],
                    description = L["Announce gold received in a trade"],
                },
                {
                    id = "TradeAnnouncements.enchantmentGiven",
                    type = "checkbox",
                    label = L["Enchantment given"],
                    description = L["Announce enchantment given in a trade"],
                },
                {
                    id = "TradeAnnouncements.enchantmentReceived",
                    type = "checkbox",
                    label = L["Enchantment received"],
                    description = L["Announce enchantment received in a trade"],
                },
            },
        },
    },
};
