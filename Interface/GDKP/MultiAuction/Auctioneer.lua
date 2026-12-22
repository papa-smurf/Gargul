local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

---@type GDKP
local GDKP = GL.GDKP;

---@type GDKPSession
local Session = GL.GDKP.Session;

---@type GroupVersionCheckInterface
local GroupVersionCheck = GL.Interface.GroupVersionCheck;

local MultiAuction = GL.Interface.GDKP.MultiAuction or {};
GL.Interface.GDKP.MultiAuction = MultiAuction;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_MultiAuctionSetup_Window";
local BROADCAST_GLOBAL_NAME = "GargulUI_MultiAuctionBroadcast_Window";

-- The old window's name, so players keep its position
local IDENTIFIER = "Gargul.Interface.GDKP.MultiAuction.Auctioneer.Window";
local BROADCAST_IDENTIFIER = "Gargul.Interface.GDKP.MultiAuction.Broadcast";

local ROW_EDGE = 8;
local ROW_GAP = 6;

--- Search on (part of) a name or on an item level: "252", ">=252", "<252"
---
---@param text string
---@return function|nil (name, itemLevel) true on a match, nil when there's nothing to search for
function MultiAuction.searchMatcher(text)
    text = strtrim(text or "");

    if (text == "") then
        return nil;
    end

    local operator = strmatch(text, "^([<>]=?)");
    local level = tonumber((gsub(operator and strsub(text, #operator + 1) or text, " ", "")));

    if (level and level > 0) then
        return function (_, itemLevel)
            itemLevel = tonumber(itemLevel) or 0;

            if (operator == ">=") then
                return itemLevel >= level;
            elseif (operator == "<=") then
                return itemLevel <= level;
            elseif (operator == ">") then
                return itemLevel > level;
            elseif (operator == "<") then
                return itemLevel < level;
            end

            return itemLevel == level;
        end;
    end

    local needle = strlower(text);

    return function (name)
        return name ~= nil and strfind(strlower(name), needle, 1, true) ~= nil;
    end;
end

--- The multi-auction setup (/gl ma): pick the items, their minimum and increment, the time and anti snipe.
--- Every item is a table in Items, the pooled list only draws the visible ones.
---
---@class GDKPMultiAuctionAuctioneerInterface
---@field Window table|nil Built once, hidden and shown from then on
local AuctioneerUI = {
    Items = {}, -- { key, link, name, level, quality, isBOE, minimum, increment, selected }
    Visible = {},
    Keys = {}, -- Item GUID > true, so filling twice doesn't add the same bag item twice
};

MultiAuction.Auctioneer = AuctioneerUI; ---@type GDKPMultiAuctionAuctioneerInterface

--[[ PUBLIC API ]]

---@param keepPreviousItems? boolean
---@return table|nil
function AuctioneerUI:open(keepPreviousItems)
    if (self:isShown()) then
        return self.Window;
    end

    if (not GL.GDKP.MultiAuction.Auctioneer:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return;
    end

    local ActiveSession = Session:getActive();
    if (not ActiveSession or ActiveSession.lockedAt) then
        GL:warning(L["You need to have an active (unlocked) GDKP session!"]);
        GL.Interface.GDKP.Overview:open();

        return;
    elseif (GL.GDKP.MultiAuction.Auctioneer:hasRunningAuctions()) then
        GL:warning(L["There is an active multi-auction, items you add here will be added to the existing session. Be mindful of duplicate items!"]);
    end

    if (GL.Version.isOutOfDate) then
        GL:warning(L["Your Gargul is outdated, we recommend updating before starting a session to prevent issues!"]);
    end

    return self:show(ActiveSession, keepPreviousItems == true);
end

--- Show the window for a session, open() checks whether we're allowed to first
---
---@param ActiveSession table
---@param keepPreviousItems? boolean Otherwise the list is filled with the last fill settings
---@return table
function AuctioneerUI:show(ActiveSession, keepPreviousItems)
    local Window = self:build();

    if (not keepPreviousItems) then
        self:clearItems();
        self:fillWithLastSettings();
    end

    local CreatedBy = ActiveSession.CreatedBy or {};
    self.SessionTitle:text(ActiveSession.title or "");
    self.SessionInfo:text((L["By %s on %s"]):format(
        ("|c%s%s|r"):format(UI:hex(UI:classColor(CreatedBy.class)), GL:formatPlayerName(CreatedBy.name or "?", { realm = CreatedBy.realm, })),
        date(L["%Y-%m-%d"], ActiveSession.createdAt or GetServerTime())
    ));

    Window:Show();
    Window:Raise();
    self:filterAndSort();
    UI:flush();

    return Window;
end

---@return nil
function AuctioneerUI:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return boolean
function AuctioneerUI:isShown()
    return self.Window ~= nil and self.Window:IsShown();
end

---@return table|nil
function AuctioneerUI:getWindow()
    return self.Window;
end

---@return nil
function AuctioneerUI:fillWithLastSettings()
    GL.GDKP.MultiAuction.Auctioneer:fillFromInventory(
        Settings:get("GDKP.MultiAuction.minimumFillQuality"),
        Settings:get("GDKP.MultiAuction.minimumFillItemLevel"),
        Settings:get("GDKP.MultiAuction.includeBOEs"),
        Settings:get("GDKP.MultiAuction.includeAwarded"),
        Settings:get("GDKP.MultiAuction.includeMaterials")
    );
end

---@param itemLink string
---@param addToSelection? boolean
---@param itemGUID? string The bag item it came from, the same bag item is only added once
---@return boolean|nil
function AuctioneerUI:addItemByLink(itemLink, addToSelection, itemGUID)
    if (not self.Window) then
        return false;
    end

    if (type(itemGUID) == "string") then
        if (self.Keys[itemGUID]) then
            return;
        end

        self.Keys[itemGUID] = true;
    end

    GL:onItemLoadDo(itemLink, function (Details)
        if (not Details) then
            return;
        end

        local PerItemSettings = GDKP:settingsForItemID(Details.id) or {};

        table.insert(self.Items, {
            link = Details.link,
            name = Details.name,
            level = tonumber(Details.level) or 0,
            quality = tonumber(Details.quality) or 0,
            isBOE = GL:inTable({ Enum.ItemBind.OnEquip, Enum.ItemBind.Quest, }, Details.bindType),
            minimum = PerItemSettings.minimum,
            increment = PerItemSettings.increment,
            selected = addToSelection == true,
        });

        self:queueFilter();
    end);
end

---@return nil
function AuctioneerUI:clearItems()
    self.Items = {};
    self.Keys = {};

    if (self.Window) then
        self:filterAndSort();
    end
end

--- Filter and sort once a burst of added items (or typed characters) is over
---
---@param delay? number
---@return nil
function AuctioneerUI:queueFilter(delay)
    GL:after(delay or .05, "GDKP.MultiAuctionSetup.Filter", function ()
        self:filterAndSort();
    end);
end

--- Sort by item level, then quality, then name
---
---@return nil
function AuctioneerUI:filterAndSort()
    if (not self.List) then
        return;
    end

    local matches = MultiAuction.searchMatcher(self.Search:getText());
    local Visible = {};

    for _, Entry in ipairs(self.Items) do
        if (not matches or matches(Entry.name, Entry.level)) then
            table.insert(Visible, Entry);
        end
    end

    table.sort(Visible, function (a, b)
        if (a.level ~= b.level) then
            return a.level > b.level;
        end

        if (a.quality ~= b.quality) then
            return a.quality > b.quality;
        end

        return (a.name or "") < (b.name or "");
    end);

    self.Visible = Visible;
    self.List:items(Visible);
    self.Empty:shown(#self.Items == 0);
    self:refreshSelection();
end

--- The select all box is checked when every visible item is
---
---@return nil
function AuctioneerUI:refreshSelection()
    local selected, allVisible = 0, #self.Visible > 0;

    for _, Entry in ipairs(self.Items) do
        selected = selected + (Entry.selected and 1 or 0);
    end

    for _, Entry in ipairs(self.Visible) do
        allVisible = allVisible and Entry.selected;
    end

    self.SelectAll:checked(allVisible);
    self.SelectedCount:text(("%d / %d"):format(selected, #self.Items));
end

---@param Entry table
---@param selected boolean
---@return nil
function AuctioneerUI:select(Entry, selected)
    Entry.selected = selected;
    self.List:refresh();
    self:refreshSelection();
end

--- Time and anti snipe, nil (after showing why) when they're not valid
---
---@return number|nil, number|nil
function AuctioneerUI:timing()
    local duration = tonumber(strtrim(self.TimeInput:getText())) or 0;
    if (duration < 10) then
        GL:error(L["The auction time in seconds needs to be >= 10"]);
        return;
    end

    local antiSnipe = tonumber(strtrim(self.SnipeInput:getText())) or 0;
    if (antiSnipe < 0 or (antiSnipe > 0 and antiSnipe < 5)) then
        GL:error(L["The anti snipe value needs to be 0 (empty) or >=5"]);
        return;
    end

    return duration, antiSnipe;
end

---@return table
function AuctioneerUI:selectedItems()
    local Selected = {};

    for _, Entry in ipairs(self.Items) do
        if (Entry.selected and GL:getItemIDFromLink(Entry.link)) then
            table.insert(Selected, {
                link = Entry.link,
                minimum = tonumber(Entry.minimum) or 0,
                increment = tonumber(Entry.increment) or 0,
            });
        end
    end

    return Selected;
end

--- Check the selection and timing, then let the version check decide when to start
---
---@return nil
function AuctioneerUI:next()
    if (#self:selectedItems() == 0) then
        GL:error(L["Select at least one item for your auction"]);
        return;
    end

    if (not self:timing()) then
        return;
    end

    -- Raiders already have a session going, there's no reason to check their versions again
    if (GL.GDKP.MultiAuction.Auctioneer:hasRunningAuctions()) then
        self:start();
        self:close();

        return;
    end

    GroupVersionCheck:open({
        {
            text = L["Cancel"],
            onClick = function ()
                GroupVersionCheck:close();
                self:open(true);
            end,
            tooltip = L["Go back to the item selector"],
        },
        {
            text = L["Start"],
            onClick = function (Results)
                -- Everyone is up-to-date on Gargul, start!
                if (GL:empty(Results.Unresponsive)) then
                    self:start();
                    GroupVersionCheck:close();

                    if (not GL:empty(Results.Outdated)) then
                        GL:warning(L["Not everyone is up-to-date. If you're experiencing issues, tell your raiders to update!"]);
                    end

                    return;
                end

                -- Start after double-checking if the user is OK with people missing out
                GL.Interface.Dialogs.PopupDialog:open({
                    question = L["Not everyone is using Gargul, are you sure you want to start the auction?"],
                    OnYes = function ()
                        self:start();
                        GroupVersionCheck:close();
                    end,
                });
            end,
            tooltip = L["Start"],
            primary = true,
        },
    });

    self:close();
end

--- Start the multi-auction with the selected items, or add them to the one that's running
---
---@return nil
function AuctioneerUI:start()
    if (not self.Window) then
        GL:error(L["Something went wrong!"]);
        return;
    end

    local duration, antiSnipe = self:timing();
    if (not duration) then
        return;
    end

    local ItemsUpForAuction = self:selectedItems();
    if (#ItemsUpForAuction == 0) then
        GL:error(L["Select at least one item for your auction"]);
        return;
    end

    Settings:set("GDKP.MultiAuction.time", duration);
    Settings:set("GDKP.MultiAuction.antiSnipe", antiSnipe);

    if (GL.GDKP.MultiAuction.Auctioneer:hasRunningAuctions()) then
        for _, Details in ipairs(ItemsUpForAuction) do
            GL.GDKP.MultiAuction.Client:addToCurrentSession({
                link = Details.link,
                duration = duration,
                minimum = Details.minimum,
                increment = Details.increment,
            });
        end
    else
        -- Make sure we're out of combat before starting the multi-auction
        GL:afterCombatDo(function ()
            GL.GDKP.MultiAuction.Auctioneer:start(ItemsUpForAuction, duration, antiSnipe);
        end, function ()
            GL:notice(L["You are currently in combat, delaying broadcast"]);
        end);
    end

    self:clearItems();
end

--[[ BROADCAST PROGRESS ]]

---@return table
function AuctioneerUI:buildBroadcast()
    if (self.BroadcastWindow) then
        return self.BroadcastWindow;
    end

    local Window = UI.Window(BROADCAST_IDENTIFIER, BROADCAST_GLOBAL_NAME)
        :title(L["Broadcasting..."])
        :width(UI:theme().GDKP.broadcastWidth);
    Window.ownedByGargul = true;
    self.BroadcastWindow = Window;

    local Progress = UI.Row(Window.Body):gap("sm");
    self.BroadcastBar = UI.ProgressBar(Progress):tone("success"):grow();
    self.BroadcastText = UI.Text(Progress):size("sm"):color("muted");

    return Window;
end

--- Starting a multi-auction sends every item to the group, which takes a while for big sessions
---
---@param percentage number
---@return nil
function AuctioneerUI:broadcastProgress(percentage)
    local Window = self:buildBroadcast();

    GL:cancelTimer("GDKP.MultiAuctionSetup.HideBroadcast");
    self.BroadcastBar:value((tonumber(percentage) or 0) / 100);
    self.BroadcastText:text(GL:printfn(L["Broadcast ${percentage}%"], { percentage = percentage, }));
    Window:Show();
end

---@return nil
function AuctioneerUI:broadcastFinished()
    if (not self.BroadcastWindow) then
        return;
    end

    self.BroadcastBar:value(1);
    self.BroadcastText:text(L["Broadcast finished!"]);

    GL:after(2, "GDKP.MultiAuctionSetup.HideBroadcast", function ()
        self.BroadcastWindow:Hide();
    end);
end

--[[ ROWS ]]

--- Rows from right to left: increment, minimum. Returns the right offset of each
---
---@return number, number
local function inputColumns()
    local inputWidth = UI:theme().GDKP.queueInputWidth;

    return ROW_EDGE, ROW_EDGE + inputWidth + ROW_GAP;
end

---@param Row table
---@param Input table
---@param key string minimum or increment
---@return nil
local function storeOnInput(Row, Input, key)
    Input.EditBox:HookScript("OnTextChanged", function (_, userInput)
        if (userInput and Row.Item) then
            Row.Item[key] = tonumber(Input:getText());
        end
    end);
end

---@param Row table
---@return nil
function AuctioneerUI:buildRow(Row)
    local Style = UI:theme().GDKP;
    local inputHeight = UI:theme().Input.height - 4;
    local incrementRight, minimumRight = inputColumns();
    local precision = Settings:get("GDKP.precision");

    Row.Select = UI.Checkbox(Row):point("LEFT", Row, "LEFT", ROW_EDGE, 0):onChange(function (_, checked)
        if (Row.Item) then
            self:select(Row.Item, checked);
        end
    end);

    Row.Icon = UI.ItemIcon(Row):size(Style.multiAuctionSetupIconSize, Style.multiAuctionSetupIconSize):interactive()
        :point("LEFT", Row.Select, "RIGHT", ROW_GAP, 0);
    Row.Boe = UI.Chip(Row):variant("boe"):text(L["BOE"]);
    Row.Boe:SetSize(Row.Boe:naturalSize());
    Row.Boe:SetPoint("LEFT", Row.Icon, "RIGHT", ROW_GAP, 0);

    Row.IncInput = UI.Input(Row):size(Style.queueInputWidth, inputHeight)
        :point("RIGHT", Row, "RIGHT", -incrementRight, 0);
    Row.MinInput = UI.Input(Row):size(Style.queueInputWidth, inputHeight)
        :point("RIGHT", Row, "RIGHT", -minimumRight, 0);
    storeOnInput(Row, Row.MinInput, "minimum");
    storeOnInput(Row, Row.IncInput, "increment");

    -- Gold without decimals is a whole number
    if (not GL:higherThanZero(precision)) then
        Row.MinInput.EditBox:SetNumeric(true);
        Row.IncInput.EditBox:SetNumeric(true);
    end

    Row.Name = UI.Text(Row);
    Row.Name:SetPoint("RIGHT", Row.MinInput, "LEFT", -ROW_GAP, 0);
end

---@param Row table
---@param Entry table
---@return nil
function AuctioneerUI:fillRow(Row, Entry)
    Row.Select:checked(Entry.selected);

    if (Row.link ~= Entry.link) then
        Row.link = Entry.link;
        Row.Icon:item(Entry.link);
        Row.Name:SetText(Entry.link);
    end

    if (Row.isBOE ~= Entry.isBOE) then
        Row.isBOE = Entry.isBOE;
        Row.Boe:SetShown(Entry.isBOE);
        Row.Name:SetPoint("LEFT", Entry.isBOE and Row.Boe or Row.Icon, "RIGHT", ROW_GAP, 0);
    end

    -- Don't overwrite what the player is typing
    if (not Row.MinInput.hasFocus) then
        Row.MinInput:text(Entry.minimum);
    end

    if (not Row.IncInput.hasFocus) then
        Row.IncInput:text(Entry.increment);
    end
end

--[[ CONSTRUCTION ]]

--- Time and anti snipe: a labeled input each, equally wide
---
---@param Parent table
---@param label string
---@param help? string
---@return table
local function field(Parent, label, help)
    local Column = UI.Stack(Parent):gap("xs"):grow(true, 0);
    GL.Interface.GDKP.Overview:fieldLabel(Column, label, help);

    local Input = UI.Input(Column);
    Input.EditBox:SetNumeric(true);

    return Input;
end

---@return table
function AuctioneerUI:menu()
    if (self.Menu) then
        return self.Menu;
    end

    local Menu = UI.Menu();
    self.Menu = Menu;

    Menu:scale(L["Window Scale"], function ()
        return Settings:get("GDKP.MultiAuction.setupScale");
    end, function (scale)
        Settings:set("GDKP.MultiAuction.setupScale", scale);
        self.Window:rescale(scale);

        local Fill = MultiAuction.FillFromInventory;
        if (Fill and Fill.Window and Fill.Window:IsShown()) then
            Fill.Window:SetScale(scale);
            GL.Interface.GDKP.Overview:anchor(Fill.Window, false, self.Window);
        end
    end);

    return Menu;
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
        :title(L["Multi-Auction setup"])
        :width(Style.multiAuctionSetupWidth);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("GDKP.MultiAuction.setupScale")) or 1);
    self.Window = Window;

    table.insert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        if (self.Menu) then
            self.Menu:Hide();
        end

        if (MultiAuction.FillFromInventory) then
            MultiAuction.FillFromInventory:close();
        end
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        self:menu():toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);

    Window.Actions:add(UI.Help(Window.Actions):tooltip({
        L["Info"],
        strtrim((L["\nHere you determine which items to include in your multi-auction session\n\nUse the |c00A79EFFFill from inventory button below to add items that can still be traded to the list\nWhenever you clear and re-open this window, your last fill settings will be used to automatically add items\n\n|c00A79EFF%s items to manually add them to the list\n"]):format(Settings:get("ShortcutKeys.rollOffOrAuction"))),
    }), 1);

    local Body = Window.Body;

    --[[
        THE GDKP SESSION THE ITEMS END UP IN
    ]]
    local SessionCard = UI.Stack(Body):gap("xxs");
    self.SessionTitle = UI.Text(SessionCard):font("bold");
    self.SessionInfo = UI.Text(SessionCard):size("sm"):color("muted");

    --[[
        SELECT ALL AND SEARCH
    ]]
    local Toolbar = UI.Row(Body):gap("sm");

    self.SelectAll = UI.Checkbox(Toolbar):tooltip(L["Select / Disable all"]):onChange(function (_, checked)
        for _, Entry in ipairs(self.Visible) do
            Entry.selected = checked;
        end

        self.List:refresh();
        self:refreshSelection();
    end);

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

    self.SelectedCount = UI.Text(Toolbar):size("sm"):color("muted");

    --[[
        ITEMS
    ]]
    local Section = UI.Stack(Body):gap("xs");

    -- Column labels line up with the row inputs, rows sit 1 pixel inside the list's border
    local Columns = CreateFrame("Frame", nil, Section);
    UI:adopt(Columns, Section):height(16);
    local incrementRight, minimumRight = inputColumns();
    UI.Text(Columns):text(L["Item"]):size("sm"):color("muted"):point("LEFT", Columns, "LEFT", 9, 0);
    local MinLabel = UI.Text(Columns):text(L["Minimum"]):size("sm"):color("muted"):width(Style.queueInputWidth);
    local IncLabel = UI.Text(Columns):text(L["Increment"]):size("sm"):color("muted"):width(Style.queueInputWidth);

    self.List = UI.List(Section)
        :rowHeight(Style.multiAuctionSetupRowHeight)
        :maxRows(Style.multiAuctionSetupRows)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillRow(Row, Entry);
        end)
        :onRowClick(function (_, Entry)
            if (not Entry) then
                return;
            end

            if (IsModifiedClick()) then
                HandleModifiedItemClick(Entry.link);
                return;
            end

            self:select(Entry, not Entry.selected);
        end);
    self.List:items(self.Visible);

    -- The labels follow the scrollbar, it moves the rows' right edge
    local placeLabels = function ()
        local inset = self.List:rowInset();

        MinLabel:ClearAllPoints();
        MinLabel:SetPoint("RIGHT", Columns, "RIGHT", -(minimumRight + inset), 0);
        IncLabel:ClearAllPoints();
        IncLabel:SetPoint("RIGHT", Columns, "RIGHT", -(incrementRight + inset), 0);
    end;
    hooksecurefunc(self.List, "refresh", placeLabels);
    placeLabels();

    self.Empty = UI.Text(self.List):color("muted"):justify("CENTER"):wrap(true);
    self.Empty:text((L["With this window open, %s items to add them to the list or click 'Fill from inventory' below"]):format(Settings:get("ShortcutKeys.rollOffOrAuction")));
    self.Empty:SetPoint("LEFT", self.List, "LEFT", UI:space("xl"), 0);
    self.Empty:SetPoint("RIGHT", self.List, "RIGHT", -UI:space("xl"), 0);

    -- Always room for every row, so the window doesn't jump while items come in
    Columns.applyStyle = function (_, Theme)
        self.List:minHeight(Theme.List.padding * 2 + Theme.GDKP.multiAuctionSetupRows * Theme.GDKP.multiAuctionSetupRowHeight);
    end;
    Columns:restyle();

    --[[
        TIME AND ANTI SNIPE
    ]]
    local Fields = UI.Row(Body):gap("sm"):align("start");

    self.TimeInput = field(Fields, L["Auction time in seconds"]);
    self.TimeInput:text(Settings:get("GDKP.MultiAuction.time"));
    self.SnipeInput = field(Fields, L["Anti snipe in seconds"], strtrim(L["\n\nAn Anti Snipe value of 10 means that any bid that comes in with\nless than 10 seconds left will reset the timer back to 10 seconds\n\nYou can leave this empty or set to 0 to disable Anti Snipe completely.\nAnti Snipe values less than 5 are not supported\n\n"]));
    self.SnipeInput:text(Settings:get("GDKP.MultiAuction.antiSnipe"));

    --[[
        CLEAR, FILL AND NEXT
    ]]
    local Actions = UI.Row(Body):gap("sm");

    UI.Button(Actions):text(L["Clear"]):tooltip(L["Remove all items from the list"]):onClick(function ()
        self:clearItems();
    end);
    UI.Button(Actions):text(L["Fill from inventory"]):tooltip(L["Add tradeable items from your inventory to the list"]):onClick(function ()
        MultiAuction.FillFromInventory:toggle();
    end);
    UI.Spacer(Actions);
    self.NextButton = UI.Button(Actions, "GargulUI_MultiAuctionSetup_Next"):text(L["Next"]):variant("primary")
        :tooltip(L["Next step: check raider's add-on version for compatibility"])
        :onClick(function ()
            self:next();
        end);

    return Window;
end
