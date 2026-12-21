local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type GDKPAuction
local Auction = GL.GDKP.Auction;

---@type Settings
local Settings = GL.Settings;

GL.Interface.GDKP = GL.Interface.GDKP or {};

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_BidderQueue_Window";

-- The old window's name, so players keep its position
local IDENTIFIER = "Gargul.BidderQueue.Window";

local ACTION_SIZE = 18;
local MIN_ROWS = 2;

--- The master looter's queue as every raider sees it: upcoming items to prebid on or hide
---
---@class GDKPBidderQueueInterface
---@field Window table|nil Built once, hidden and shown from then on
GL.Interface.GDKP.BidderQueue = {
    isVisible = false,

    ---@type table<string|number, boolean> Queued items the player hid, until the next reload
    deletedIdentifiers = {},

    ---@type table<string, boolean> Whether the player can use an item, by item link
    Usable = {},
};

---@type GDKPBidderQueueInterface
local BidderQueue = GL.Interface.GDKP.BidderQueue;

---@return nil
function BidderQueue:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    -- Every queue update from the master looter brings the window back
    GL.Events:register("GDKPBidderQueueGDKPQueueUpdatedListener", "GL.GDKP_QUEUE_UPDATED", function ()
        self:open();
    end);
end

--[[ PUBLIC API ]]

---@return table|nil
function BidderQueue:open()
    if (not Settings:get("GDKP.enableBidderQueue")) then
        return;
    end

    local Window = self:build();

    if (not self:refreshTable()) then
        return;
    end

    Window:Show();
    UI:flush();

    return Window;
end

---@return nil
function BidderQueue:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end

---@return table|nil
function BidderQueue:getWindow()
    return self.Window;
end

--- The queued items the player didn't hide, in auction order
---
---@return table
function BidderQueue:visibleItems()
    local hideUnusable = Settings:get("GDKP.bidderQueueHideUnusable");
    local Items = {};

    for _, Queued in pairs(Auction.Queue or {}) do
        if (type(Queued) == "table"
            and Queued.identifier
            and type(Queued.itemLink) == "string"
            and not self.deletedIdentifiers[Queued.identifier]
            and not (hideUnusable and self.Usable[Queued.itemLink] == false)
        ) then
            table.insert(Items, Queued);
        end
    end

    table.sort(Items, function (a, b)
        return (a.order or 0) < (b.order or 0);
    end);

    return Items;
end

--- Refresh the rows, the window closes once there's nothing left to show
---
---@return boolean Whether there's anything to show
function BidderQueue:refreshTable()
    if (not Settings:get("GDKP.enableBidderQueue")) then
        self:close();
        return false;
    end

    if (not self.Window) then
        return false;
    end

    -- Whether the player can use an item is only known once it's loaded, refresh when that changes
    for _, Queued in pairs(Auction.Queue or {}) do
        local itemLink = type(Queued) == "table" and Queued.itemLink;

        if (type(itemLink) == "string" and self.Usable[itemLink] == nil) then
            GL:canUserUseItem(itemLink, function (canUse)
                local changed = self.Usable[itemLink] ~= canUse;
                self.Usable[itemLink] = canUse and true or false;

                if (changed and self.Window:IsShown()) then
                    GL:after(.1, "GDKPBidderQueueUsableRefresh", function ()
                        self:refreshTable();
                    end);
                end
            end);
        end
    end

    local Items = self:visibleItems();
    self.List:items(Items);
    self.CompactName:text(("%s (%d)"):format(L["Queue"], #Items));

    if (#Items == 0) then
        self:close();
        return false;
    end

    return true;
end

--[[ ROWS ]]

---@param Row table
---@param shown boolean
---@return nil
local function showActions(Row, shown)
    shown = shown and Row.Item ~= nil;

    Row.Actions:SetShown(shown);
    Row.MaxBid:SetShown(not shown and Row.hasAutoBid);
end

--- Hide the actions once the mouse left the row and its buttons
---
---@param Row table
---@return nil
local function leaveRow(Row)
    if (not Row:IsMouseOver()) then
        showActions(Row, false);
        UI:hideTooltip(Row);
    end
end

---@param Row table
---@return nil
function BidderQueue:buildRow(Row)
    local Style = UI:theme().GDKP;

    Row.Icon = UI.ItemIcon(Row):size(Style.bidderQueueIconSize, Style.bidderQueueIconSize)
        :point("LEFT", Row, "LEFT", 8, 0);

    Row.MaxBid = UI.Text(Row):size("sm"):color("accent"):justify("RIGHT")
        :point("RIGHT", Row, "RIGHT", -8, 0);

    -- Revealed on hover, so the list stays a plain column of items
    Row.Actions = CreateFrame("Frame", nil, Row);
    Row.Actions:SetAllPoints();
    Row.Actions:Hide();

    Row.HideButton = UI.Button(Row.Actions):variant("ghost"):glyph("close"):size(ACTION_SIZE, ACTION_SIZE)
        :point("RIGHT", Row, "RIGHT", -4, 0)
        :tooltip(L["Hide"])
        :onClick(function ()
            if (Row.Item) then
                self.deletedIdentifiers[Row.Item.identifier] = true;
                showActions(Row, false);
                self:refreshTable();
            end
        end);
    Row.Bid = UI.Button(Row.Actions):variant("ghost"):glyph("plus"):size(ACTION_SIZE, ACTION_SIZE)
        :point("RIGHT", Row.HideButton, "LEFT", -2, 0)
        :tooltip(L["Bid"])
        :onClick(function ()
            self:prebid(Row.Item);
        end);
    Row.RemoveBid = UI.Button(Row.Actions):variant("ghost"):glyph("minus"):size(ACTION_SIZE, ACTION_SIZE)
        :point("RIGHT", Row.HideButton, "LEFT", -2, 0)
        :tooltip(L["Remove bid"])
        :onClick(function ()
            if (Row.Item) then
                Auction:removeAutoBid(Row.Item.identifier);
                self:refreshTable();
            end
        end);

    for _, Button in ipairs({ Row.Bid, Row.RemoveBid, Row.HideButton, }) do
        Button:HookScript("OnLeave", function ()
            leaveRow(Row);
        end);
    end

    Row.Name = UI.Text(Row);
    Row.Name:SetPoint("LEFT", Row.Icon, "RIGHT", 6, 0);
    Row.Name:SetPoint("RIGHT", Row, "RIGHT", -8, 0);

    Row:HookScript("OnEnter", function ()
        showActions(Row, true);

        if (Row.Item) then
            Row.tooltipAnchor = "ANCHOR_LEFT";
            UI:itemTooltip(Row, Row.Item.itemLink);
        end
    end);
    Row:HookScript("OnLeave", function ()
        leaveRow(Row);
    end);
end

---@param Row table
---@param Queued table
---@return nil
function BidderQueue:fillRow(Row, Queued)
    local autoBid = tonumber(Auction:getQueuedAutoBid(Queued.itemID)) or 0;

    Row.hasAutoBid = autoBid > 0;
    Row.Icon:item(Queued.itemLink):dimmed(self.Usable[Queued.itemLink] == false);
    Row.MaxBid:text(Row.hasAutoBid and (L["(max %sg)"]):format(autoBid) or "");

    Row.Name:ClearAllPoints();
    Row.Name:SetPoint("LEFT", Row.Icon, "RIGHT", 6, 0);
    Row.Name:SetPoint("RIGHT", Row.hasAutoBid and Row.MaxBid or Row, Row.hasAutoBid and "LEFT" or "RIGHT", -6, 0);
    Row.Name:text(Queued.itemLink);

    Row.Bid:shown(not Row.hasAutoBid);
    Row.RemoveBid:shown(Row.hasAutoBid);
    showActions(Row, Row:IsMouseOver());
end

--- Ask for the maximum the player wants to pay, Gargul bids for them once the item comes up
---
---@param Queued table|nil
---@return nil
function BidderQueue:prebid(Queued)
    if (not Queued) then
        return;
    end

    GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
        question = (L["What's your maximum bid? (Minimum %s|c00FFF569g)"]):format(Queued.minimumBid or 0),
        OnYes = function (max)
            max = tonumber(max);

            if (not max or not Auction.Queue[Queued.identifier]) then
                return;
            end

            Auction:setAutoBid(max, Queued.identifier);
            self:refreshTable();
        end,
        focus = true,
    });
end

--[[ MENU ]]

---@return table
function BidderQueue:menu()
    if (self.Menu) then
        return self.Menu;
    end

    local Menu = UI.Menu();
    self.Menu = Menu;

    Menu:check(L["Hide unusable items"], function ()
        return Settings:get("GDKP.bidderQueueHideUnusable") and true or false;
    end, function (checked)
        Settings:set("GDKP.bidderQueueHideUnusable", checked);
        self:refreshTable();
    end);
    Menu:check(L["Show upcoming items"], function ()
        return Settings:get("GDKP.enableBidderQueue") and true or false;
    end, function (checked)
        if (checked) then
            Settings:set("GDKP.enableBidderQueue", true);
            return;
        end

        Menu:Hide();
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure? You won't be able to see, or bid on, upcoming items!"],
            OnYes = function ()
                Settings:set("GDKP.enableBidderQueue", false);
                self:close();
            end,
        });
    end);
    Menu:divider();
    Menu:scale(L["Window Scale"], function ()
        return Settings:get("GDKP.bidderQueueScale");
    end, function (scale)
        Settings:set("GDKP.bidderQueueScale", scale);
        self.Window:rescale(scale);
    end);

    return Menu;
end

--[[ RESIZING ]]

--- The rows the player sized the window to, nil until they resize it
---
---@return number|nil
function BidderQueue:rows()
    local rows = tonumber(Settings:get("GDKP.bidderQueueRows"));

    return rows and math.max(MIN_ROWS, math.floor(rows)) or nil;
end

--- Until the player resizes it, the window only takes the room its items need
---
---@return nil
function BidderQueue:applyRows()
    local rows = self:rows();

    self.List:maxRows(rows or UI:theme().GDKP.bidderQueueRows):minRows(rows);
end

--- Dragging the bottom edge of the window shows more or fewer items, one row at a time
---
---@param delta number How far the cursor moved down since the drag started
---@param finished boolean
---@return nil
function BidderQueue:resize(delta, finished)
    local List = self.List;
    local rowHeight = List:currentRowHeight();

    -- Grow until the window would leave the screen
    if (not self.ResizeStart) then
        local Window = self.Window;
        local rows = self:rows() or math.max(MIN_ROWS, math.min(#(List.Items or {}), List.maxRowsValue));
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / Window:GetEffectiveScale();

        self.ResizeStart = {
            rows = rows,
            max = math.max(MIN_ROWS, rows + math.floor((screenHeight - Window:GetHeight()) / rowHeight)),
        };
    end

    local Start = self.ResizeStart;
    local rows = math.max(MIN_ROWS, math.min(Start.max, Start.rows + math.floor(delta / rowHeight + .5)));

    List:maxRows(rows):minRows(rows);

    if (finished) then
        self.ResizeStart = nil;
        Settings:set("GDKP.bidderQueueRows", rows);
    end
end

--[[ CONSTRUCTION ]]

---@param compact boolean
---@return nil
function BidderQueue:applyCompact(compact)
    self.CompactHeader:shown(compact);
    self.List:shown(not compact);
    self.Window:resizable(not compact);

    if (compact and self.Menu) then
        self.Menu:Hide();
    end

    Settings:set("GDKP.minimizeBidderQueue", compact);
end

--- Built once, hidden and shown from then on
---
---@return table
function BidderQueue:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().GDKP;

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Queue"])
        :width(Style.bidderQueueWidth, Style.bidderQueueCompactWidth)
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
    Window:SetScale(tonumber(Settings:get("GDKP.bidderQueueScale")) or 1);
    self.Window = Window;

    Window:HookScript("OnShow", function ()
        self.isVisible = true;
    end);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;

        if (self.Menu) then
            self.Menu:Hide();
        end
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        self:menu():toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);

    Window.Actions:add(UI.Help(Window.Actions):tooltip({
        L["Tutorial"],
        strtrim(L["\nThe items you see here are in the master looter's GDKP queue\nYou can remove them, bid on them, and hide unusable items (enable 'Hide unusable items' in the settings in the top-right)\n\nYou can resize the window, move it around, or minimize it. Try it out!\n\nFor loot masters: removing items here will only remove them from your personal queue, not the actual GDKP queue!\n"]),
    }), 1);

    local Body = Window.Body;

    -- Minimized: just the item count and the restore/close buttons
    self.CompactHeader = UI.Row(Body):gap("sm"):shown(false);
    self.CompactName = UI.Text(self.CompactHeader):font("bold"):grow();
    self.CompactHeader:add(Window.CompactActions);
    Window:dragHandle(self.CompactHeader);

    self.List = UI.List(Body)
        :rowHeight(Style.bidderQueueRowHeight)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Queued)
            self:fillRow(Row, Queued);
        end)
        :onRowClick(function (Row, Queued, mouseButton)
            if (Queued and mouseButton ~= "RightButton") then
                HandleModifiedItemClick(Queued.itemLink);
            end
        end);
    self.List:items({});

    -- The default number of rows comes from the theme
    self.CompactHeader.applyStyle = function ()
        self:applyRows();
    end;
    self.CompactHeader:restyle();

    Window:compact(Settings:get("GDKP.minimizeBidderQueue"));

    return Window;
end

GL:registerForInit(BidderQueue);
