local L = Gargul_L;

---@type GL
local _, GL = ...;
GL.Interface.TradeTime = GL.Interface.TradeTime or {};

local UI = GL.UI; ---@type UI

---@type Constants
local Constants = GL.Data.Constants;

---@type DB
local DB = GL.DB;

---@type Settings
local Settings = GL.Settings;

---@type Events
local Events = GL.Events;

---@type TradeTime
local TradeTime = GL.TradeTime;

---@type SoftRes
local SoftRes = GL.SoftRes;

--- Items in your bags that can still be traded, and how long you have left to do so
---@class TradeTimeOverviewInterface
local Overview = {
    _initialized = false,

    ---@type table|nil The window while it's shown
    Window = nil,

    ---@type table<string, boolean> Items the player hid, by item GUID (read by the broadcast window)
    HiddenItems = {},

    ---@type table[] What the list shows, soonest to expire first
    Items = {},

    hintIndex = 1,
};
GL.Interface.TradeTime.Overview = Overview; ---@type TradeTimeOverviewInterface

-- Same identifier as the old window, so players keep its position
local IDENTIFIER = "Gargul.Interface.TradeTime.Overview.Window";
local WIDTH = 300;
local COMPACT_WIDTH = 270;
local TRADE_DURATION = 7200;
local HINT_INTERVAL = 10;
local SCALE_STEP, MINIMUM_SCALE, MAXIMUM_SCALE = .05, .5, 2;
local TROPHY_ICON = "Interface/AddOns/Gargul/Assets/Icons/trophy";
local DISENCHANT_ICON = "Interface/AddOns/Gargul/Assets/Icons/disenchant";
local LONGEST_TIME = "0:00:00";

---@return table<string, string>
local function hotkeyLabels()
    return {
        SHIFT_CLICK = L["Shift + Click"],
        ALT_CLICK = L["Alt + Click"],
        ALT_SHIFT_CLICK = L["Alt + Shift + Click"],
        CTRL_CLICK = L["Control + Click"],
        CTRL_SHIFT_CLICK = L["Control + Shift + Click"],
        CTRL_ALT_CLICK = L["Control + Alt + Click"],
        CTRL_ALT_SHIFT_CLICK = L["Control + Alt + Shift + Click"],
    };
end

--- 1:05:09 or 5:09
---
---@param seconds number
---@return string
local function clock(seconds)
    seconds = math.max(0, math.floor(seconds));
    local hours, minutes = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60);

    if (hours > 0) then
        return ("%d:%02d:%02d"):format(hours, minutes, seconds % 60);
    end

    return ("%d:%02d"):format(minutes, seconds % 60);
end

--- The most important reservation tag: text and chip variant
---
---@param Flags table
---@return string|nil, string|nil
local function reservation(Flags)
    if (Flags.hardReserved) then
        return L["HR"], "hr";
    elseif (Flags.softReserved) then
        return L["SR"], "sr";
    elseif (Flags.prioritized) then
        return L["PL"], "prio";
    elseif (Flags.wishListed) then
        return L["WL"], "tmb";
    end
end

--- Soonest to expire first, then quality (high to low), name and GUID so the order stays put between refreshes
---
---@param a table
---@param b table
---@return boolean
local function sortItems(a, b)
    if (a.sortSeconds ~= b.sortSeconds) then
        return a.sortSeconds < b.sortSeconds;
    end

    if (a.sortQuality ~= b.sortQuality) then
        return a.sortQuality > b.sortQuality;
    end

    if (a.sortName ~= b.sortName) then
        return a.sortName < b.sortName;
    end

    return tostring(a.Details.itemGUID) < tostring(b.Details.itemGUID);
end

---@return nil
function Overview:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    Events:register({
        "GL.USER_LOST_MASTER_LOOTER",
        "GL.USER_OBTAINED_MASTER_LOOTER",
    }, function ()
        GL:after(2, "TradeTimeOverviewMasterLooterChanged", function ()
            self:refresh();
        end);
    end);

    Events:register({
        "GL.ITEM_AWARDED",
        "GL.ITEM_UNAWARDED",
        "GL.TRADE_TIME_DURATIONS_CHANGED",
    }, function ()
        self:refresh();
    end);

    Events:register({
        { "TradeTimeOverviewSoftresImported", "GL.SOFTRES_IMPORTED", },
        { "TradeTimeOverviewSoftresCleared", "GL.SOFTRES_CLEARED", },
        { "TradeTimeOverviewTMBImported", "GL.TMB_IMPORTED", },
        { "TradeTimeOverviewTMBCleared", "GL.TMB_CLEARED", },
    }, function ()
        self:refresh();
    end);

    -- Items only show up once they have less than maximumTradeTimeLeft left
    GL:after(10, "TradeTimeOverviewRefreshInterval", function ()
        GL:interval(60, "TradeTimeOverviewRefreshInterval", function ()
            self:refresh();
        end);
    end);
end

--[[ PUBLIC API ]]

--- Bursts of refresh requests result in a single refresh on the next frame
---
---@return nil
function Overview:refresh()
    GL:after(0, "TradeTimeOverviewRefresh", function ()
        self:refreshNow();
    end);
end

---@return nil
function Overview:refreshNow()
    local State = TradeTime:getState();

    if (type(State) ~= "table" or GL:empty(State) or not self:barsEnabled()) then
        self:close();
        return;
    end

    local Items = {};

    for itemGUID, Details in pairs(State) do
        -- Raid BoEs remember being hidden across reloads
        if (Details.hidden) then
            self.HiddenItems[itemGUID] = true;
        end

        local Item = not self.HiddenItems[itemGUID] and self:describe(Details);
        if (Item) then
            table.insert(Items, Item);
        end
    end

    table.sort(Items, sortItems);
    self.Items = Items;

    if (not Items[1]) then
        self:close();
        return;
    end

    self:open();
end

---@return table
function Overview:open()
    local Window = self:build();
    local wasShown = Window:IsShown();

    self.Window = Window;
    self:draw();

    if (not wasShown) then
        Window:Show();
        self:startTimers();
    end

    UI:flush();

    return Window;
end

---@return nil
function Overview:close()
    GL:cancelTimer("TradeTimeOverviewTick");
    GL:cancelTimer("TradeTimeOverviewHint");

    if (self.Menu) then
        self.Menu:Hide();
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

    self.Window:Hide();
    self.Window = nil;
end

--- Whether the timers should be shown at all
---
---@return boolean
function Overview:barsEnabled()
    return Settings:get("LootTradeTimers.enabled")
        and (GL.User.isMasterLooter or not Settings:get("LootTradeTimers.showOnlyWhenMasterLooting"));
end

--- The trade state is only rebuilt when our bags change, so account for the time that passed since
---
---@param Details table
---@return number
function Overview:secondsRemaining(Details)
    return Details.secondsRemaining - (GetServerTime() - (tonumber(Details.measuredAt) or GetServerTime()));
end

---@return number
function Overview:raidBoEDuration()
    return (tonumber(Settings:get("LootTradeTimers.raidBoEDuration")) or 180) * 60;
end

---@param itemGUID string
---@return nil
function Overview:hideItemRow(itemGUID)
    self.HiddenItems[itemGUID] = true;
    self:refresh();
end

--[[ DATA ]]

--- What the list needs to show an item, nil when the item shouldn't be shown
---
---@param Details table
---@return table|nil
function Overview:describe(Details)
    local Flags = self:itemFlags(Details);
    local secondsRemaining = self:secondsRemaining(Details);
    local maximumTradeTimeLeft = (tonumber(Settings:get("LootTradeTimers.maximumTradeTimeLeft")) or 120) * 60;

    if (secondsRemaining <= 0
        or (not Details.isBoE and secondsRemaining > maximumTradeTimeLeft)
        or (Flags.awarded and Settings:get("LootTradeTimers.hideAwarded"))
        or (Flags.awardedToSelf and Settings:get("LootTradeTimers.hideAwardedToSelf"))
        or (Flags.disenchanted and Settings:get("LootTradeTimers.hideDisenchanted"))
    ) then
        return nil;
    end

    return {
        Details = Details,
        Flags = Flags,
        duration = Details.isBoE and self:raidBoEDuration() or TRADE_DURATION,
        sortSeconds = secondsRemaining,
        sortQuality = tonumber(GL:getItemQualityFromLink(Details.itemLink)) or -1,
        sortName = GL:getItemNameFromLink(Details.itemLink) or "",
    };
end

--- What happened to the item (awarded, disenchanted) and who's after it (reserves, TMB)
---
---@param Details table
---@return table
function Overview:itemFlags(Details)
    local itemLink = Details.itemLink;
    local AwardDetails = DB:get("RecentlyAwardedItems." .. Details.itemGUID);
    local disenchanted = AwardDetails and AwardDetails.awardedTo == GL.Exporter.disenchantedItemIdentifier or false;
    local awarded = AwardDetails and not disenchanted and true or false;
    local hardReserved = SoftRes:linkIsHardReserved(itemLink);
    local prioritized, wishListed = false, false;

    for _, Entry in pairs(GL.TMB:byItemLink(itemLink) or {}) do
        if (Entry.type == Constants.tmbTypePrio) then
            prioritized = true;
        else
            wishListed = true;
        end
    end

    return {
        awarded = awarded,
        awardedToSelf = awarded and GL:playerNamesMatch(AwardDetails.awardedTo, GL.User.fqn),
        disenchanted = disenchanted,
        hardReserved = hardReserved,
        softReserved = not hardReserved and SoftRes:linkIsReserved(itemLink),
        prioritized = prioritized,
        wishListed = not prioritized and wishListed,
    };
end

--[[ DRAWING ]]

---@return nil
function Overview:draw()
    local compact = self.Frame.isCompact;
    local maximumNumberOfRows = math.max(1, tonumber(Settings:get("LootTradeTimers.maximumNumberOfBars")) or 5);

    self.List:maxRows(compact and 1 or maximumNumberOfRows):items(self.Items);
    self.MoreCount:text(("+%d"):format(#self.Items - 1)):shown(#self.Items > 1);
end

--- Switch between the full window and the minimized one (only the item that expires first)
---
---@param compact boolean
---@return nil
function Overview:applyCompact(compact)
    self.CompactHeader:shown(compact);
    self:refreshHint();
    Settings:set("LootTradeTimers.minimize", compact);

    if (compact and self.Menu) then
        self.Menu:Hide();
    end

    self:draw();
end

---@return nil
function Overview:startTimers()
    GL:interval(1, "TradeTimeOverviewTick", function ()
        self:tick();
    end);

    self:refreshHint();
    GL:interval(HINT_INTERVAL, "TradeTimeOverviewHint", function ()
        self.hintIndex = self.hintIndex % 2 + 1;
        self:refreshHint();
    end);
end

--- Update the countdowns of the visible rows, refresh when one of them ran out
---
---@return nil
function Overview:tick()
    if (not self.Window) then
        return;
    end

    local expired = false;

    for _, Row in ipairs(self.List.Rows) do
        if (Row:IsShown() and Row.Item and not self:updateRowTime(Row)) then
            expired = true;
        end
    end

    if (expired) then
        self:refresh();
    end
end

--- How to roll out or award an item, switching between the two. Nil when both shortcuts are disabled
---
---@return string|nil
function Overview:hint()
    if (not Settings:get("LootTradeTimers.showHotkeyReminder")) then
        return nil;
    end

    local Labels = hotkeyLabels();
    local Hints = {
        { Labels[Settings:get("ShortcutKeys.rollOffOrAuction")], L["%s to roll out loot!"], },
        { Labels[Settings:get("ShortcutKeys.award")], L["%s to award loot!"], },
    };

    -- Fall back to the other hint when this shortcut is disabled
    local Hint = Hints[self.hintIndex][1] and Hints[self.hintIndex] or Hints[self.hintIndex % 2 + 1];

    if (not Hint[1]) then
        return nil;
    end

    return Hint[2]:format(("|c%s%s|r"):format(UI:hex(UI:theme().color.accent), Hint[1]));
end

---@return nil
function Overview:refreshHint()
    local hint = self:hint();

    self.Hint:text(hint or ""):shown(hint ~= nil and not self.Frame.isCompact);
end

--[[ ROWS ]]

---@class TradeTimerRow
local TimerRow = {};

---@param Theme table
---@return nil
function TimerRow:applyStyle(Theme)
    local Style = Theme.TradeTimers;
    local padding, gap = UI:space("md"), UI:space("sm");
    local iconTop = (Style.rowHeight - Style.iconSize) / 2;

    self.Icon:size(Style.iconSize, Style.iconSize);
    self.Icon:ClearAllPoints();
    self.Icon:SetPoint("LEFT", self, "LEFT", padding, 0);
    self.Badge:SetSize(Style.badgeSize, Style.badgeSize);
    self.Badge:ClearAllPoints();
    self.Badge:SetPoint("CENTER", self.Icon, "BOTTOMRIGHT", -Style.badgeSize / 4, Style.badgeSize / 4);

    self.Name:size(Style.nameSize);
    self.Time:size(Style.timeSize);

    -- A fixed width keeps the name from shifting as the digits change
    self.Time:SetText(LONGEST_TIME);
    self.Time:width(math.ceil(self.Time:GetStringWidth()) + 1);

    -- The name, tags, time and hide button share a line along the top of the icon, the bar runs along its bottom
    local lineCenter = -(iconTop + self.Name.lineHeight / 2);

    self.HideButton:ClearAllPoints();
    self.HideButton:SetPoint("RIGHT", self, "TOPRIGHT", -UI:space("xs"), lineCenter);
    self.lineCenter = lineCenter;
    self:placeTime();

    self.Chips:ClearAllPoints();
    self.Chips:SetPoint("RIGHT", self.Time, "LEFT", -gap, 0);

    self.nameLeft = padding + Style.iconSize + gap;
    self:placeName();

    self.Bar:ClearAllPoints();
    self.Bar:SetPoint("BOTTOMLEFT", self.Icon, "BOTTOMRIGHT", gap, 1);
    self.Bar:SetPoint("RIGHT", self, "RIGHT", -padding, 0);
    self.Bar:SetHeight(Style.barHeight);

    if (self.Item) then
        Overview:updateRowTime(self);
    end
end

--- The name stops before the tags, or before the time when there are none (an empty tag row has no size to anchor to)
---
---@return nil
function TimerRow:placeName()
    local hasChips = self.ReserveChip:IsShown() or self.BoEChip:IsShown();

    self.Name:ClearAllPoints();
    self.Name:SetPoint("LEFT", self, "TOPLEFT", self.nameLeft, self.lineCenter);

    if (hasChips) then
        self.Name:SetPoint("RIGHT", self.Chips, "LEFT", -UI:space("sm"), 0);
    else
        self.Name:SetPoint("RIGHT", self.Time, "LEFT", -UI:space("sm"), 0);
    end
end

--- The hide button takes the time's spot while the row is hovered
---
---@return nil
function TimerRow:placeTime()
    self.Time:ClearAllPoints();

    if (self.HideButton:IsShown()) then
        self.Time:SetPoint("RIGHT", self.HideButton, "LEFT", -UI:space("xs"), 0);
    else
        self.Time:SetPoint("RIGHT", self, "TOPRIGHT", -UI:space("md"), self.lineCenter);
    end
end

---@param shown boolean
---@return nil
function TimerRow:showActions(shown)
    if (self.HideButton:IsShown() == shown) then
        return;
    end

    self.HideButton:shown(shown);
    self:placeTime();
end

--- Row frames come from the list's pool and show a different item after every refresh
---
---@param Row table
---@return nil
function Overview:buildRow(Row)
    Row:RegisterForClicks("LeftButtonUp", "RightButtonUp");

    Row.Icon = UI.ItemIcon(Row);
    Row.Badge = Row.Icon:CreateTexture(nil, "OVERLAY");
    Row.Name = UI.Text(Row);
    Row.Time = UI.Text(Row):justify("RIGHT");
    Row.Chips = UI.Row(Row):gap("xxs");
    Row.ReserveChip = UI.Chip(Row.Chips);
    Row.BoEChip = UI.Chip(Row.Chips):variant("boe"):text(L["BOE"]);
    Row.Bar = UI.ProgressBar(Row);

    Row.HideButton = UI.Button(Row):variant("ghost"):glyph("close"):size(18, 18):tooltip(L["Hide"]):shown(false);
    Row.HideButton:onClick(function ()
        if (IsModifierKeyDown() or not Row.Item) then
            return;
        end

        local itemGUID = Row.Item.Details.itemGUID;

        if (Row.Item.Details.isBoE) then
            TradeTime:hideRaidBoE(itemGUID);
        end

        self:hideItemRow(itemGUID);
    end);
    Row.HideButton:onLeave(function ()
        if (not Row:IsMouseOver()) then
            Row:showActions(false);
        end
    end);

    Row:HookScript("OnEnter", function ()
        if (Row.Item) then
            UI:itemTooltip(Row, Row.Item.Details.itemLink);
            Row:showActions(true);
        end
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);

        if (not Row.HideButton:IsMouseOver()) then
            Row:showActions(false);
        end
    end);

    UI:adopt(Row, nil, TimerRow);
    Row:restyle();
    self.Frame:dragHandle(Row);
end

---@param Row table
---@param Item table
---@return nil
function Overview:fillRow(Row, Item)
    local Details, Flags = Item.Details, Item.Flags;
    local processed = Flags.awarded or Flags.disenchanted;
    local reserveText, reserveVariant = reservation(Flags);

    if (Row.itemLink ~= Details.itemLink) then
        Row.itemLink = Details.itemLink;
        Row.Icon:item(Details.itemLink);
        Row.Name:text(Details.itemLink);
    end

    Row.Icon:dimmed(processed);
    Row.Name:SetAlpha(processed and UI:theme().ItemIcon.dimmedAlpha or 1);
    Row.Badge:SetTexture(Flags.disenchanted and DISENCHANT_ICON or TROPHY_ICON);
    Row.Badge:SetShown(processed);

    Row.ReserveChip:text(reserveText):variant(reserveVariant):shown(reserveText ~= nil);
    Row.BoEChip:shown(Details.isBoE == true);
    Row:placeName();
    Row.Bar:tone(processed and "dim" or nil);

    self:updateRowTime(Row);

    if (Row.isHovered) then
        UI:itemTooltip(Row, Details.itemLink);
    elseif (not Row.HideButton:IsMouseOver()) then
        Row:showActions(false);
    end
end

--- Update the bar and time left of a row
---
---@param Row table
---@return boolean Whether the item can still be traded
function Overview:updateRowTime(Row)
    local Item = Row.Item;
    local remaining = math.max(0, self:secondsRemaining(Item.Details));
    local fraction = remaining / Item.duration;
    local color = "muted";

    Row.Bar:value(fraction);

    if (Item.Flags.awarded or Item.Flags.disenchanted) then
        color = "dim";
    elseif (fraction <= UI:theme().Bar.warnAt) then
        color = Row.Bar.currentColor;
    end

    Row.Time:text(clock(remaining)):color(color);

    return remaining > 0;
end

---@param Item table
---@param mouseButton string
---@return nil
function Overview:clickRow(Item, mouseButton)
    if (mouseButton ~= "RightButton") then
        HandleModifiedItemClick(Item.Details.itemLink, mouseButton);
        return;
    end

    -- Right clicking sells the item while a vendor is open
    if (GL.merchantIsShown) then
        local bag, slot = GL:getBagAndSlotByGUID(Item.Details.itemGUID);

        if (bag) then
            GL.UseContainerItem(bag, slot);
        end
    end
end

--[[ OPTIONS ]]

---@param delta number
---@return nil
function Overview:changeScale(delta)
    local scale = (tonumber(Settings:get("LootTradeTimers.scale")) or 1) + delta;

    scale = math.floor(math.min(MAXIMUM_SCALE, math.max(MINIMUM_SCALE, scale)) * 100 + .5) / 100;
    Settings:set("LootTradeTimers.scale", scale);
    self.Frame:rescale(scale);

    -- Reopen so the menu follows the new scale
    if (self.Menu:IsShown()) then
        self.Menu:open(self.Menu.Anchor);
    end
end

---@param setting string
---@return function, function
local function toggle(setting)
    return function ()
        return Settings:get(setting) and true or false;
    end, function (checked)
        Settings:set(setting, checked);
        Overview:refresh();
    end;
end

---@return table
function Overview:menu()
    if (self.Menu) then
        return self.Menu;
    end

    local Menu = UI.Menu();
    self.Menu = Menu;

    Menu:item(L["Broadcast"], function ()
        GL.Interface.TradeTime.Broadcast:open();
    end);
    Menu:divider();
    Menu:check(L["Hide all awarded items"], toggle("LootTradeTimers.hideAwarded"));
    Menu:check(L["Hide items awarded to self"], toggle("LootTradeTimers.hideAwardedToSelf"));
    Menu:check(L["Hide disenchanted items"], toggle("LootTradeTimers.hideDisenchanted"));
    Menu:divider();

    local ScaleRow = Menu:row();
    UI.Text(ScaleRow):text(L["Window Scale"]):grow();
    UI.Button(ScaleRow):variant("outline"):glyph("minus"):size(18, 18):onClick(function ()
        self:changeScale(-SCALE_STEP);
    end);
    local ScaleValue = UI.Text(ScaleRow):justify("CENTER"):width(36);
    UI.Button(ScaleRow):variant("outline"):glyph("plus"):size(18, 18):onClick(function ()
        self:changeScale(SCALE_STEP);
    end);
    Menu:onOpen(function ()
        ScaleValue:text(("%d%%"):format(math.floor((tonumber(Settings:get("LootTradeTimers.scale")) or 1) * 100 + .5)));
    end);

    Menu:divider();
    Menu:item(L["All Settings"], function ()
        Settings:draw("LootTradeTimers");
    end);

    return Menu;
end

--[[ CONSTRUCTION ]]

--- The old window kept its scale with its dimensions
---
---@return nil
function Overview:migrateScale()
    local key = ("UI.%s.Dimensions"):format(IDENTIFIER);
    local scale = tonumber(Settings:get(key .. ".scale"));

    if (scale) then
        Settings:set("LootTradeTimers.scale", scale);
        Settings:set(key, nil);
    end
end

--- The window is built once and reused
---
---@return table
function Overview:build()
    if (self.Frame) then
        return self.Frame;
    end

    self:migrateScale();

    local Window = UI.Window(IDENTIFIER, "GargulUI_TradeTimers_Window")
        :title(L["Loot trade timers"])
        :width(WIDTH, COMPACT_WIDTH)
        :minimizable(true)
        :onCompact(function (_, compact)
            self:applyCompact(compact);
        end);
    Window.Close:shown(false);
    Window.CompactClose:shown(false);
    Window.Minimize:tooltip(L["Minimize"]);
    Window.Restore:tooltip(L["Restore"]);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("LootTradeTimers.scale")) or 1);
    self.Frame = Window;

    self.MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    self.MenuButton:onClick(function (Button)
        self:menu():toggle(Button);
    end);
    Window.Actions:add(self.MenuButton, 1);

    -- The minimized header gets its own settings button
    self.CompactMenuButton = UI.Button(Window.CompactActions):variant("ghost"):glyph("menu"):size(18, 18):tooltip(L["Settings"]);
    self.CompactMenuButton:onClick(function (Button)
        self:menu():toggle(Button);
    end);
    Window.CompactActions:add(self.CompactMenuButton, 1);

    local Body = Window.Body;

    -- Minimized header: title, how many more items there are and the restore button
    self.CompactHeader = UI.Row(Body):gap("sm");
    UI.Text(self.CompactHeader):text(L["Loot trade timers"]):font("bold"):grow();
    self.MoreCount = UI.Text(self.CompactHeader):size("sm"):color("muted");
    self.CompactHeader:add(Window.CompactActions);

    self.Hint = UI.Text(Body):size("sm"):color("muted");

    self.List = UI.List(Body)
        :rowHeight(UI:theme().TradeTimers.rowHeight)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Item)
            self:fillRow(Row, Item);
        end)
        :onRowClick(function (_, Item, mouseButton)
            self:clickRow(Item, mouseButton);
        end);

    local minimized = Settings:get("LootTradeTimers.minimize") and true or false;
    self:applyCompact(false);
    Window:compact(minimized);

    return Window;
end
