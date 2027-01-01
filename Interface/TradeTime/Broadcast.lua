local L = Gargul_L;

---@type GL
local _, GL = ...;
GL.Interface.TradeTime = GL.Interface and GL.Interface.TradeTime or {};

---@type Constants
local Constants = GL.Data.Constants;

---@type DB
local DB = GL.DB;

---@type Settings
local Settings = GL.Settings;

---@type TradeTime
local TradeTime = GL.TradeTime;

---@type UI
local UI = GL.UI;

---@type TradeTimeOverviewInterface
local TradeTimeOverview = GL.Interface.TradeTime.Overview;

---@class TradeTimeBroadcastInterface
GL.Interface.TradeTime.Broadcast = {
    ---@type string
    windowName = "Gargul.Interface.TradeTime.Broadcast.Window",
};

---@type TradeTimeBroadcastInterface
local Broadcast = GL.Interface.TradeTime.Broadcast;

--[[ CONSTANTS ]]
local CHANNEL_GROUP = 1;
local CHANNEL_RAID_WARNING = 2;
local CHANNEL_WHISPER = 3;
local CHANNEL_OFFICER = 4;
local INTERVAL_IDENTIFIER = "TRADETIME_BROADCAST";
local IDENTIFIER = "TradeTimeBroadcast";

---@return table
function Broadcast:open()
    local Window = self.Window or self:build();

    Window:Show();
    UI:flush();

    return Window;
end

---@return nil
function Broadcast:close()
    return self.Window and self.Window:Hide();
end

--- Send the items that match the current settings to the chosen channel
---
---@return nil
function Broadcast:send()
    local target;
    local channel = Settings:get("LootTradeTimers.Broadcast.channel");

    if (channel == CHANNEL_WHISPER) then
        channel = "WHISPER";
        target = Settings:get("LootTradeTimers.Broadcast.target");

        if (GL:empty(target)) then
            GL:error(L["Whisper requires a target player"]);
            return;
        end
    elseif (channel == CHANNEL_GROUP) then
        channel = "GROUP";
    elseif (channel == CHANNEL_RAID_WARNING) then
        channel = "RAID_WARNING";
    elseif (channel == CHANNEL_OFFICER) then
        if (not C_GuildInfo.CanEditOfficerNote()) then
            GL:error(L["You don't have officer privileges"]);
            return;
        end

        channel = "OFFICER";
    end

    local includeTimeLeft = Settings:get("LootTradeTimers.Broadcast.includeTimeLeft");
    local maximumTradeTime = tonumber(Settings:get("LootTradeTimers.Broadcast.maximumTradeTimeLeft")) or Constants.tradeTimeInMinutes;

    -- Max trade time is provided in minutes, we need seconds
    maximumTradeTime = maximumTradeTime * 60;

    local State = self:getTradeTimeDetails(
        Settings:get("LootTradeTimers.Broadcast.includeAwardedItems"),
        Settings:get("LootTradeTimers.Broadcast.includeDisenchantedItems"),
        Settings:get("LootTradeTimers.Broadcast.includeHiddenItems"),
        maximumTradeTime
    );
    if (GL:empty(State)) then
        GL:notice(L["There is nothing to broadcast"]);
        return;
    end

    GL:sendChatMessage(L.CHAT["I have the following items left to trade"], channel, nil, target);

    table.sort(State, function (a, b)
        if (a.secondsRemaining and b.secondsRemaining) then
            return a.secondsRemaining < b.secondsRemaining;
        end

        return false;
    end);

    local i = 1;
    local numberOfItems = tonumber(Settings:get("LootTradeTimers.Broadcast.numberOfItems")) or #State;
    GL:interval(.25, INTERVAL_IDENTIFIER, function ()
        local Details = State[i];

        if (i > numberOfItems or GL:empty(Details)) then
            return GL:cancelTimer(INTERVAL_IDENTIFIER)
        end

        local message;
        if (Details.isBoE) then
            message = (L.CHAT["%s [BoE]"]):format(Details.itemLink);
        else
            local timeString = includeTimeLeft and (" [%s]"):format(GL:secondsToReadable(Details.secondsRemaining)) or "";
            message = ("%s%s"):format(Details.itemLink, timeString);
        end

        GL:sendChatMessage(message, channel, nil, target, false);

        i = i + 1;
    end);
end

--- A muted label above a control
---
---@param Parent table
---@param label string
---@return table
local function field(Parent, label)
    local Field = UI.Stack(Parent):gap("xs");
    UI.Text(Field):text(label):size("sm"):color("muted");

    return Field;
end

--- A checkbox bound to a boolean setting
---
---@param Parent table
---@param label string
---@param setting string
---@return table
local function settingCheckbox(Parent, label, setting)
    return UI.Checkbox(Parent)
        :text(label)
        :checked(Settings:get(setting))
        :onChange(function (_, checked)
            Settings:set(setting, checked);
        end);
end

---@return table[]
local function qualityOptions()
    return {
        { value = 3, text = ("|c%s%s|r"):format(UI:hex(UI:qualityColor(3)), L["Rare"]), },
        { value = 4, text = ("|c%s%s|r"):format(UI:hex(UI:qualityColor(4)), L["Epic"]), },
    };
end

--- The window is built once and reused
---
---@return table
function Broadcast:build()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window(IDENTIFIER, self.windowName)
        :title(L["Broadcast"])
        :width(UI:theme().TradeTimers.broadcastWidth);
    self.Window = Window;

    local Body = Window.Body;

    -- Whisper is the only channel that needs a target
    local ChannelField = field(Body, L["Channel"]);
    local TargetField = field(Body, L["Target player (whisper only)"]);

    UI.Select(ChannelField)
        :options({
            { value = CHANNEL_GROUP, text = L["Group"], },
            { value = CHANNEL_RAID_WARNING, text = L["Raid Warning"], },
            { value = CHANNEL_WHISPER, text = L["Whisper"], },
            { value = CHANNEL_OFFICER, text = L["Officer"], },
        })
        :value(Settings:get("LootTradeTimers.Broadcast.channel"))
        :onChange(function (_, value)
            Settings:set("LootTradeTimers.Broadcast.channel", value);
            TargetField:shown(value == CHANNEL_WHISPER);
        end);

    local TargetPlayer = UI.Input(TargetField)
        :text(Settings:get("LootTradeTimers.Broadcast.target", ""));
    TargetPlayer:onChange(function (_, text)
        Settings:set("LootTradeTimers.Broadcast.target", text);
    end);
    TargetField:shown(Settings:get("LootTradeTimers.Broadcast.channel") == CHANNEL_WHISPER);

    local Quality = UI.Select(field(Body, L["Minimum Quality"]))
        :options(qualityOptions())
        :value(Settings:get("LootTradeTimers.Broadcast.minimumQuality"))
        :onChange(function (_, value)
            Settings:set("LootTradeTimers.Broadcast.minimumQuality", value);
        end);
    Window:onThemeChange(function ()
        Quality:options(qualityOptions());
    end);

    UI.Slider(field(Body, L["Max trade time left (in minutes)"]))
        :range(0, Constants.tradeTimeInMinutes, 1)
        :value(Settings:get("LootTradeTimers.Broadcast.maximumTradeTimeLeft"))
        :onChange(function (_, value)
            Settings:set("LootTradeTimers.Broadcast.maximumTradeTimeLeft", value);
        end);

    UI.Slider(field(Body, L["Number of items"]))
        :range(1, 50, 1)
        :value(Settings:get("LootTradeTimers.Broadcast.numberOfItems"))
        :onChange(function (_, value)
            Settings:set("LootTradeTimers.Broadcast.numberOfItems", value);
        end);

    local Options = UI.Stack(Body):gap("sm");
    settingCheckbox(Options, L["Include time left"], "LootTradeTimers.Broadcast.includeTimeLeft");
    settingCheckbox(Options, L["Include awarded items"], "LootTradeTimers.Broadcast.includeAwardedItems");
    settingCheckbox(Options, L["Include disenchanted items"], "LootTradeTimers.Broadcast.includeDisenchantedItems");
    settingCheckbox(Options, L["Include hidden items"], "LootTradeTimers.Broadcast.includeHiddenItems");

    UI.Button(Body)
        :variant("primary")
        :text(L["Broadcast"])
        :onClick(function ()
            self:send();
        end);

    return Window;
end

---@param includeAwarded boolean
---@param includeDisenchanted boolean
---@param includeHidden boolean
---@param maximumTradeTime number
---@return table
function Broadcast:getTradeTimeDetails(includeAwarded, includeDisenchanted, includeHidden, maximumTradeTime)
    local State = TradeTime:getState();
    local Filtered = {};
    local now = GetServerTime();

    for _, Details in pairs(State or {}) do
        local secondsRemaining = (now - (Details.measuredAt + Details.secondsRemaining)) * -1;

        (function ()
            -- This item is "too fresh", don't broadcast
            if (maximumTradeTime and not Details.isBoE) then
                if (secondsRemaining > maximumTradeTime) then
                    return;
                end
            end

            -- The player hid this item and doesn't want to broadcast it
            if (not includeHidden
                and (Details.hidden or GL:tableGet(TradeTimeOverview, "HiddenItems." .. Details.itemGUID))
            ) then
                return;
            end

            local AwardDetails = DB:get("RecentlyAwardedItems." .. Details.itemGUID);
            if (AwardDetails) then
                if (AwardDetails.awardedTo == GL.Exporter.disenchantedItemIdentifier) then
                    if (not includeDisenchanted) then
                        return;
                    end
                else
                    if (not includeAwarded) then
                        return;
                    end
                end
            end

            table.insert(Filtered, {
                isBoE = Details.isBoE,
                itemLink = Details.itemLink,
                secondsRemaining = secondsRemaining,
            });
        end)();
    end

    return Filtered;
end
