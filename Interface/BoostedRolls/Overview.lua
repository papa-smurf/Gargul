local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.BoostedRolls = GL.Interface.BoostedRolls or {};

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local BoostedRolls = GL.BoostedRolls; ---@type BoostedRolls

--[[ CONSTANTS ]]
local WIDTH = 620;
local GLOBAL_NAME = "GargulUI_BoostedRolls_Window";
local MODE_PLAYER, MODE_ITEMS = "player", "items";
local FILTER_ALL, FILTER_GROUP = "all", "group";
local SOFTRES_BASE_POINTS = 100;

---@class BoostedRollsOverview
---@field Window table|nil
---@field Entries table[] Everyone in the group and everyone with boosted roll data
---@field EntryByKey table<string, table>
---@field selectedKey string|nil
local Overview = {
    isVisible = false,
    Window = nil,
    Entries = {},
    EntryByKey = {},
    selectedKey = nil,
    mode = MODE_PLAYER,
    filter = FILTER_ALL,
    phrase = "",
};

GL.Interface.BoostedRolls.Overview = Overview; ---@type BoostedRollsOverview

--[[ HELPERS ]]

---@param itemID number
---@return string
local function itemLink(itemID)
    local Item = GL:getCachedItem(itemID);

    if (Item and Item.link) then
        return Item.link;
    end

    return select(2, GL.GetItemInfo(itemID)) or ("item:%s"):format(itemID);
end

---@param itemID number
---@return string
local function itemName(itemID)
    local Item = GL:getCachedItem(itemID);

    return strlower(Item and Item.name or tostring(itemID));
end

---@param points number
---@return number
local function sharedBonus(points)
    return math.max(0, (points or 0) - SOFTRES_BASE_POINTS);
end

--- Softres bonuses only count on items the player reserved, bonuses you add yourself always do
---
---@param itemID number
---@param key string
---@return boolean
local function canUse(itemID, key)
    return not BoostedRolls:importedFromSoftres() or GL.SoftRes:itemIDIsReservedByPlayer(itemID, key);
end

---@param Entry table
---@return number
local function itemBonusCount(Entry)
    local count = 0;

    for itemID, bonus in pairs(Entry.Details and Entry.Details.ItemBonuses or {}) do
        if (bonus > 0 and canUse(itemID, Entry.key)) then
            count = count + 1;
        end
    end

    return count;
end

--[[ DATA ]]

---@return nil
function Overview:buildEntries()
    local Data = BoostedRolls.MaterializedData.DetailsByPlayerName;
    local ByKey = {};

    local add = function (key, class, inGroup)
        ByKey[key] = ByKey[key] or {
            key = key,
            name = GL:formatPlayerName(key),
            search = strlower(GL:formatPlayerName(key)),
            class = class,
            inGroup = inGroup,
            Details = Data[key],
        };
    end

    if (GL.User.isInGroup) then
        for _, Player in pairs(GL.User:groupMembers()) do
            add(BoostedRolls:normalizedName(Player.fqn), Player.class, true);
        end
    end

    for key in pairs(Data) do
        add(key, nil, false); -- Details.class says priest for anyone the game doesn't know
    end

    local Entries = {};
    for _, Entry in pairs(ByKey) do
        Entry.class = Entry.class or GL.SoftRes:getPlayerClass(Entry.key);
        table.insert(Entries, Entry);
    end

    table.sort(Entries, function (a, b)
        return a.key < b.key;
    end);

    self.Entries = Entries;
    self.EntryByKey = ByKey;
end

---@return table[]
function Overview:filteredEntries()
    local groupOnly = self.filter == FILTER_GROUP and GL.User.isInGroup;
    local Filtered = {};

    for _, Entry in ipairs(self.Entries) do
        if (not (groupOnly and not Entry.inGroup)
            and (self.mode == MODE_ITEMS or self.phrase == "" or strfind(Entry.search, self.phrase, 1, true))
        ) then
            table.insert(Filtered, Entry);
        end
    end

    return Filtered;
end

--- The selected player's item bonuses, the ones they can use first
---
---@return table[]
function Overview:playerItemRows()
    local Entry = self.EntryByKey[self.selectedKey];
    local Rows = {};

    for itemID, bonus in pairs(Entry and Entry.Details and Entry.Details.ItemBonuses or {}) do
        table.insert(Rows, {
            key = Entry.key,
            itemID = itemID,
            bonus = bonus,
            reserved = canUse(itemID, Entry.key),
        });
    end

    table.sort(Rows, function (a, b)
        if (a.reserved ~= b.reserved) then
            return a.reserved;
        end

        return itemName(a.itemID) < itemName(b.itemID);
    end);

    return Rows;
end

--- Every item with a usable bonus and who has one, to check when it drops
---
---@return table[]
function Overview:itemRows()
    local Items = {};
    local softres = BoostedRolls:importedFromSoftres();

    for _, Entry in ipairs(self.Entries) do
        for itemID, bonus in pairs(Entry.Details and Entry.Details.ItemBonuses or {}) do
            if (bonus > 0 and canUse(itemID, Entry.key)) then
                -- Your own boosts cover every item with the name, so those share a row. Softres reserves are per ID
                local group = softres and itemID or itemName(itemID);
                Items[group] = Items[group] or { itemID = itemID, Holders = {}, };
                table.insert(Items[group].Holders, { Entry = Entry, bonus = bonus, });
            end
        end
    end

    local Rows = {};
    for _, Item in pairs(Items) do
        local itemID, Holders = Item.itemID, Item.Holders;

        table.sort(Holders, function (a, b)
            if (a.bonus ~= b.bonus) then
                return a.bonus > b.bonus;
            end

            return a.Entry.key < b.Entry.key;
        end);

        local Names = {};
        local searchText = itemName(itemID);
        for _, Holder in ipairs(Holders) do
            searchText = ("%s %s"):format(searchText, Holder.Entry.search);
            table.insert(Names, ("|c00%s%s|r +%d"):format(GL:classHexColor(Holder.Entry.class), Holder.Entry.name, Holder.bonus));
        end

        if (self.phrase == "" or strfind(searchText, self.phrase, 1, true)) then
            table.insert(Rows, {
                itemID = itemID,
                names = table.concat(Names, ", "),
                amount = #Holders,
            });
        end
    end

    table.sort(Rows, function (a, b)
        if (a.amount ~= b.amount) then
            return a.amount > b.amount;
        end

        return itemName(a.itemID) < itemName(b.itemID);
    end);

    return Rows;
end

--- Whether there's anything to show in the items tab
---
---@return boolean
function Overview:hasItemBonuses()
    for _, Entry in ipairs(self.Entries) do
        if (itemBonusCount(Entry) > 0) then
            return true;
        end
    end

    return false;
end

--- The buttons a player gets for an item, with their roll ranges
---
---@param key string
---@param itemID number
---@return string
function Overview:rangesText(key, itemID)
    local identifier = strsub(GL.Settings:get("BoostedRolls.identifier", "BR"), 1, 3);
    local Parts = {};

    for _, Option in ipairs(BoostedRolls:rollOptions(key, itemID)) do
        table.insert(Parts, ("%s%s: %d-%d"):format(
            identifier,
            Option.suffix,
            BoostedRolls:minBoostedRoll(Option.points),
            BoostedRolls:maxBoostedRoll(Option.points)
        ));
    end

    return table.concat(Parts, "  ·  ");
end

--[[ CHANGES ]]

---@param key string
---@param points number
---@return nil
function Overview:setPoints(key, points)
    BoostedRolls:setPoints(key, points);
    self:refresh();
end

---@param key string
---@param itemID number
---@param bonus number
---@return nil
function Overview:setItemBonus(key, itemID, bonus)
    BoostedRolls:setItemBonus(key, itemID, bonus);
    self:refresh();
end

--- An item was picked for the selected player, give it a first step to adjust from
---
---@param itemID number
---@return nil
function Overview:addItemBonus(itemID)
    local Entry = self.EntryByKey[self.selectedKey];

    if (not Entry or not Entry.Details) then
        return;
    end

    -- The name has to be loaded to know whether they already have a boost for this item
    GL:onItemLoadDo(itemID, function ()
        if (not BoostedRolls:boostedItemID(Entry.key, itemID)) then
            self:setItemBonus(Entry.key, itemID, GL.Settings:get("BoostedRolls.defaultStep", 10));
            return;
        end

        self:refresh();
    end);
end

--- Softres players edit their shared bonus, everyone else their points
---
---@param key string
---@return number
function Overview:editableValue(key)
    local points = BoostedRolls:getPoints(key);

    return BoostedRolls:importedFromSoftres() and sharedBonus(points) or points;
end

---@param key string
---@param value number
---@return nil
function Overview:setEditableValue(key, value)
    value = math.max(0, value);
    self:setPoints(key, BoostedRolls:importedFromSoftres() and SOFTRES_BASE_POINTS + value or value);
end

---@param direction number 1 or -1
---@return nil
function Overview:step(direction)
    self.ValueInput:clearFocus(); -- Saves what was typed first

    local key = self.selectedKey;
    self:setEditableValue(key, self:editableValue(key) + direction * GL.Settings:get("BoostedRolls.defaultStep", 10));
end

---@param key string
---@param text string
---@return nil
function Overview:setAliases(key, text)
    local _, mainRealm = GL:stripRealm(key);
    local Aliases = {};

    for _, alias in ipairs(GL:separateValues(text)) do
        alias = GL:addRealm(alias, mainRealm);

        if (not GL:empty(alias)) then
            table.insert(Aliases, strlower(alias));
        end
    end

    BoostedRolls:setAliases(key, Aliases);
    self:refresh();
end

---@return nil
function Overview:addRaidPoints()
    GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
        question = L["\nAdd how many points for everyone currently in the raid?\n\n|c00BE3333Use the 'Add missing raiders' button first if you want everyone to get points, even those without a boosted roll entry!"],
        inputValue = GL.Settings:get("BoostedRolls.defaultStep", 10),
        OnYes = function (value)
            value = tonumber(value) or 0;

            if (value < 1) then
                GL:error(L["No point value provided!"]);
                return;
            end

            local add = function (key)
                if (BoostedRolls:hasPoints(key)) then
                    BoostedRolls:setPoints(key, BoostedRolls:getPoints(key) + value);
                end
            end;

            -- Not in a group, only add points to ourselves (mirrors 'Add missing raiders')
            if (not GL.User.isInGroup) then
                add(BoostedRolls:myGUID());
            else
                GL:forEachGroupMember(function (Member)
                    add(BoostedRolls:playerGUID(Member.name, Member.realm));
                end);
            end

            self:refresh();
        end,
        focus = true,
    });
end

--- Text boxes save when you leave them or press enter, escape undoes
---
---@param Input table
---@param save function (key, text)
---@return nil
function Overview:bindInput(Input, save)
    local Editing;

    Input.EditBox:HookScript("OnEditFocusGained", function ()
        Editing = { key = self.selectedKey, text = Input:getText(), };
    end);
    Input.EditBox:HookScript("OnEditFocusLost", function ()
        local Before = Editing;
        Editing = nil;

        if (Before and Before.key and Input:getText() ~= Before.text) then
            save(Before.key, Input:getText());
        end
    end);
    Input.EditBox:SetScript("OnEscapePressed", function (EditBox)
        Editing = nil;
        EditBox:ClearFocus();
        self:refresh();
    end);
    Input:onSubmit(function ()
        Input:clearFocus();
    end);
end

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Overview:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("BoostedRollsOverview", GLOBAL_NAME):title(L["Boosted Rolls"]):width(WIDTH);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(GL.Settings:get("BoostedRolls.scale")) or 1);
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);

    local Body = Window.Body;

    self:buildHeader(Body);

    local Main = UI.Row(Body):gap("md"):align("start");
    self:buildPlayerColumn(Main);
    self:buildDetailColumn(Main);
    self:buildFooter(Body);

    return Window;
end

--- How the points work right now
---
---@param Body table
---@return nil
function Overview:buildHeader(Body)
    local Header = UI.Card(Body, "vertical"):padding("md", "lg"):gap("sm");
    self.Header = Header;

    local Chips = UI.Row(Header):gap("xs");
    self.Chips = Chips;
    self.SourceChip = UI.Chip(Chips):variant("sr"):text("softres.it");
    self.ConsumeChip = UI.Chip(Chips):variant("prio");
    self.ScopeChip = UI.Chip(Chips);
    self.MaxChip = UI.Chip(Chips);

    self.Explanation = UI.Text(Header):fitHeight();
    self.Imported = UI.Text(Header):size("sm"):color("muted"):fitHeight();
    self.BroadcastProgress = UI.Text(Header):size("sm"):color("muted"):shown(false);

    self.Disabled = UI.Stack(Header):gap("sm");
    UI.Text(self.Disabled):text(L["Boosted rolls are off, raiders don't get a button for them"]):color("danger"):fitHeight();
    local Enable = UI.Row(self.Disabled);
    UI.Button(Enable):text(L["Enable boosted rolls"]):variant("primary"):onClick(function ()
        GL.Settings:set("BoostedRolls.enabled", true);
        self:refresh();
    end);
end

---@param Main table
---@return nil
function Overview:buildPlayerColumn(Main)
    local Style = UI:theme().BoostedRolls;
    local listPadding = UI:theme().List.padding;
    local holderHeight = Style.listRows * Style.rowHeight + listPadding * 2;
    self.holderHeight = holderHeight;

    local Left = UI.Stack(Main):gap("sm"):width(Style.listWidth);
    self.Search = UI.Input(Left, "GargulUI_BoostedRolls_Search"):placeholder(L["Type player name here"]);
    self.Search.EditBox:HookScript("OnTextChanged", function ()
        self.phrase = strlower(strtrim(self.Search:getText()));

        if (self.mode == MODE_ITEMS) then
            self:refreshDetails();
        else
            self:refreshPlayers();
        end
    end);

    local Filters = UI.Row(Left):gap("xs");
    self.FilterButtons = {};
    for _, Definition in ipairs({
        { FILTER_ALL, L["All"], },
        { FILTER_GROUP, L["In Group"], },
    }) do
        local filter, label = unpack(Definition);

        self.FilterButtons[filter] = UI.Button(Filters):text(label):grow(true, 0):onClick(function ()
            self.filter = filter;
            self:refreshPlayers();
        end);
    end

    local Columns = CreateFrame("Frame", nil, Left);
    UI:adopt(Columns, Left):height(14);
    self.ValueColumn = UI.Text(Columns):size("sm"):color("muted"):justify("RIGHT"):width(Style.countColumnWidth);
    self.ValueColumn:SetPoint("RIGHT", Columns, "RIGHT", -10, 0);
    self.ExtraColumn = UI.Text(Columns):size("sm"):color("muted"):justify("RIGHT"):width(Style.countColumnWidth);
    self.ExtraColumn:SetPoint("RIGHT", self.ValueColumn, "LEFT", -2, 0);
    local PlayerColumn = UI.Text(Columns):text(L["Player"]):size("sm"):color("muted");
    PlayerColumn:SetPoint("LEFT", Columns, "LEFT", 10, 0);

    local Holder = CreateFrame("Frame", nil, Left);
    UI:adopt(Holder, Left):height(holderHeight);
    self.PlayerList = UI.List(Holder)
        :rowHeight(Style.rowHeight)
        :maxRows(Style.listRows)
        :minHeight(holderHeight)
        :rowBuilder(function (Row)
            self:buildPlayerRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillPlayerRow(Row, Entry);
        end)
        :onRowClick(function (_, Entry)
            self:select(Entry.key);
        end);
    self.PlayerList:SetPoint("TOPLEFT", Holder, "TOPLEFT");
    self.PlayerList:SetPoint("TOPRIGHT", Holder, "TOPRIGHT");

    self.PlayersEmpty = UI.Text(Holder):color("muted"):justify("CENTER"):wrap(true);
    self.PlayersEmpty:SetPoint("TOPLEFT", Holder, "TOPLEFT", 12, -24);
    self.PlayersEmpty:SetPoint("TOPRIGHT", Holder, "TOPRIGHT", -12, -24);
end

---@param Main table
---@return nil
function Overview:buildDetailColumn(Main)
    local Style = UI:theme().BoostedRolls;
    local listPadding = UI:theme().List.padding;
    local Right = UI.Stack(Main):gap("sm"):grow(true, 0);

    self.Tabs = UI.Row(Right):gap("xs");
    self.TabButtons = {};
    for _, Definition in ipairs({
        { MODE_PLAYER, L["Player"], },
        { MODE_ITEMS, L["Items"], },
    }) do
        local mode, label = unpack(Definition);

        self.TabButtons[mode] = UI.Button(self.Tabs):text(label):grow(true, 0):onClick(function ()
            self:setMode(mode);
        end);
    end

    self.DetailTitle = UI.Text(Right):font("bold"):size("lg");

    -- Someone in the group without an entry
    self.Missing = UI.Stack(Right):gap("sm");
    UI.Text(self.Missing):text(L["No boosted roll data for this player"]):color("muted"):fitHeight();
    UI.Button(self.Missing):text(L["Add player"]):onClick(function ()
        BoostedRolls:addPlayer(self.selectedKey);
        self:refresh();
    end);

    self.Editor = UI.Stack(Right):gap("sm");
    self.ValueLabel = UI.Text(self.Editor):size("sm"):color("muted");

    local ValueRow = UI.Row(self.Editor):gap("xs");
    self.DownButton = UI.Button(ValueRow):width(Style.stepButtonWidth):onClick(function ()
        self:step(-1);
    end);
    self.ValueInput = UI.Input(ValueRow):grow(true, 0);
    self.ValueInput.EditBox:SetNumeric(true);
    self.ValueInput.EditBox:SetJustifyH("CENTER");
    self:bindInput(self.ValueInput, function (key, text)
        local value = BoostedRolls:toPoints(text);

        if (value) then
            self:setEditableValue(key, value);
        end
    end);
    self.UpButton = UI.Button(ValueRow):width(Style.stepButtonWidth):onClick(function ()
        self:step(1);
    end);

    self.RollText = UI.Text(self.Editor):size("sm"):fitHeight();

    -- The bonuses per item, Softres brings its own
    self.ItemBonuses = UI.Stack(self.Editor):gap("sm");
    UI.Text(self.ItemBonuses):text(L["Item bonuses"]):size("sm"):color("muted");
    local itemHeight = Style.itemRows * Style.itemRowHeight + listPadding * 2;
    self.ItemHolder, self.ItemList, self.ItemEmpty = self:itemList(self.ItemBonuses, itemHeight, Style.itemRows, function (Row)
        self:buildBonusRow(Row);
    end, function (Row, Item)
        self:fillBonusRow(Row, Item);
    end);

    self.ItemInput = UI.Input(self.ItemBonuses):placeholder(L["Add an item: name, ID or shift-click"]);
    self.ItemPicker = GL.Interface.ItemPicker:attach(self.ItemInput, {
        autoSelect = true,
        requireFocus = true,
        onSelect = function (itemID)
            self:addItemBonus(itemID);
        end,
    });

    -- Manual data: alts share the main's points
    self.Aliases = UI.Stack(self.Editor):gap("sm");
    UI.Text(self.Aliases):text(L["Aliases"]):size("sm"):color("muted");
    self.AliasInput = UI.Input(self.Aliases):placeholder(L["Alt names, separated by commas"]);
    self.AliasInput.EditBox:SetMaxLetters(0);
    self:bindInput(self.AliasInput, function (key, text)
        self:setAliases(key, text);
    end);

    local DeleteRow = UI.Row(self.Editor):gap("sm");
    UI.Spacer(DeleteRow);
    UI.Button(DeleteRow):text(L["Delete"]):onClick(function ()
        local key = self.selectedKey;

        GL.Interface.Dialogs.PopupDialog:open({
            question = (L["Delete %s?"]):format(GL:formatPlayerName(key, { colorize = true, })),
            OnYes = function ()
                BoostedRolls:deletePoints(key);
                self:refresh();
            end,
        });
    end);

    local allHeight = self.holderHeight;
    self.AllHolder, self.AllList, self.AllEmpty = self:itemList(Right, allHeight, math.floor((allHeight - listPadding * 2) / Style.itemRowHeight), function (Row)
        self:buildItemRow(Row);
    end, function (Row, Item)
        self:fillItemRow(Row, Item);
    end);
end

--- A list of items in a fixed height box with a message for when it's empty
---
---@param Parent table
---@param height number
---@param rows number
---@param builder function
---@param filler function
---@return table Holder
---@return table List
---@return table Empty
function Overview:itemList(Parent, height, rows, builder, filler)
    local Holder = CreateFrame("Frame", nil, Parent);
    UI:adopt(Holder, Parent):height(height);

    local List = UI.List(Holder)
        :rowHeight(UI:theme().BoostedRolls.itemRowHeight)
        :maxRows(rows)
        :minHeight(height)
        :rowBuilder(builder)
        :rowFiller(filler)
        :onRowClick(function (_, Item)
            HandleModifiedItemClick(itemLink(Item.itemID));
        end);
    List:SetPoint("TOPLEFT", Holder, "TOPLEFT");
    List:SetPoint("TOPRIGHT", Holder, "TOPRIGHT");

    local Empty = UI.Text(Holder):color("muted"):justify("CENTER"):wrap(true);
    Empty:SetPoint("TOPLEFT", Holder, "TOPLEFT", 12, -24);
    Empty:SetPoint("TOPRIGHT", Holder, "TOPRIGHT", -12, -24);

    return Holder, List, Empty;
end

---@param Body table
---@return nil
function Overview:buildFooter(Body)
    self.RaidRow = UI.Row(Body):gap("sm");
    UI.Button(self.RaidRow):text(L["Add missing raiders"]):grow(true, 0):onClick(function ()
        BoostedRolls:addMissingRaiders();
        self:refresh();
    end);
    UI.Button(self.RaidRow):text(L["Add points to raid"]):grow(true, 0):onClick(function ()
        self:addRaidPoints();
    end);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Import"]):grow(true, 0):onClick(function ()
        GL.Interface.BoostedRolls.Importer:draw();
    end);
    self.ExportButton = UI.Button(Footer):text(L["Export"]):grow(true, 0):onClick(function ()
        GL.Interface.TextExport:open(L["Boosted Rolls"], BoostedRolls:export(false));
    end);
    UI.Button(Footer):text(L["Clear"]):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to clear all boosted roll data?"],
            OnYes = function ()
                BoostedRolls:clear();
            end,
        });
    end);

    self.BroadcastButton = UI.Button(Footer):text(L["Broadcast"]):variant("primary"):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to broadcast your boosted roll data to everyone in your party/raid?"],
            OnYes = function ()
                BoostedRolls:broadcast();
            end,
        });
    end):tooltip(function (Owner)
        if (not BoostedRolls:userIsAllowedToBroadcast()) then
            UI:showTooltip(Owner, L["You need to be the master looter or have an assist / lead role!"]);
        end
    end);
end

--- The "..." menu in the title bar
---
---@param Window table
---@return nil
function Overview:buildMenu(Window)
    local Menu = UI.Menu();
    self.Menu = Menu;

    local ShareRow;
    for _, Definition in ipairs({
        { L["Enable boosted rolls"], "BoostedRolls.enabled", L["When enabled, the boosted roll button will be displayed in the rolling window and boosted rolls will be tracked"], },
        { L["Whisper command"], "BoostedRolls.enableWhisperCommand", },
        { L["Automatically share data"], "BoostedRolls.automaticallyShareData", L["Automatically share BoostedRolls data with players who join your raid, when you import new data and when you make changes"], },
    }) do
        local label, setting, description = unpack(Definition);

        local Row = Menu:check(label, function ()
            return GL.Settings:get(setting) and true or false;
        end, function (checked)
            GL.Settings:set(setting, checked);
            self:refresh();
        end);

        if (description) then
            Row:tooltip(function (Owner)
                -- The menu shares the tooltip strata, so show it beside the menu (wrapped) instead of on top of it
                GameTooltip:SetOwner(Owner, "ANCHOR_LEFT", -8, 0);
                GameTooltip:SetText(description, 1, 1, 1, 1, true);
                GameTooltip:Show();
            end);
        end

        if (setting == "BoostedRolls.automaticallyShareData") then
            ShareRow = Row;
        end
    end

    Menu:onOpen(function ()
        ShareRow:shown(not BoostedRolls:importedFromSoftres());
    end);

    Menu:divider();

    Menu:item(L["All Settings"], function ()
        GL.Settings:draw("BoostedRolls");
    end);

    Menu:scale(L["Window Scale"], function ()
        return GL.Settings:get("BoostedRolls.scale");
    end, function (scale)
        GL.Settings:set("BoostedRolls.scale", scale);
        self.Window:rescale(scale);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);
end

--[[ ROWS ]]

---@param Row table
---@return nil
function Overview:buildPlayerRow(Row)
    local Style = UI:theme().BoostedRolls;

    Row.Value = UI.Text(Row):size(Style.countSize):justify("RIGHT"):width(Style.countColumnWidth);
    Row.Value:SetPoint("RIGHT", Row, "RIGHT", -10, 0);
    Row.Extra = UI.Text(Row):size(Style.countSize):justify("RIGHT"):width(Style.countColumnWidth);
    Row.Extra:SetPoint("RIGHT", Row.Value, "LEFT", -2, 0);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Name:SetPoint("LEFT", Row, "LEFT", 10, 0);
    Row.Name:SetPoint("RIGHT", Row.Extra, "LEFT", -4, 0);
end

---@param Row table
---@param Entry table
---@return nil
function Overview:fillPlayerRow(Row, Entry)
    local Style = UI:theme().BoostedRolls;
    local Details = Entry.Details;
    local value, extra = "-", "";

    if (Details and BoostedRolls:importedFromSoftres()) then
        local shared, items = sharedBonus(Details.points), itemBonusCount(Entry);
        value = items > 0 and items or "-";
        extra = shared > 0 and ("+%d"):format(shared) or "-";
    elseif (Details) then
        local reserve = BoostedRolls:reserve(Details.points);
        value = BoostedRolls:rollPoints(Details.points);
        extra = reserve > 0 and ("+%d"):format(reserve) or "";
    end

    Row.Name:text(Entry.name):color(UI:classColor(Entry.class));
    Row.Name:SetAlpha(Details and 1 or Style.emptyAlpha);
    Row.Value:text(value):color(Details and Style.bonus or "muted");
    Row.Extra:text(extra):color("muted");
    Row.selected = Entry.key == self.selectedKey;
end

--- Icon and two lines of text, shared by both item lists
---
---@param Row table
---@param rightInset number Room for the controls on the right
---@return nil
function Overview:buildItemLines(Row, rightInset)
    local Style = UI:theme().BoostedRolls;

    Row.Icon = UI.ItemIcon(Row):size(Style.itemIconSize, Style.itemIconSize);
    Row.Icon:SetPoint("LEFT", Row, "LEFT", 8, 0);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Name:SetPoint("LEFT", Row.Icon, "RIGHT", 8, 7);
    Row.Name:SetPoint("RIGHT", Row, "RIGHT", -rightInset, 7);
    Row.Sub = UI.Text(Row):size(Style.itemNoteSize);
    Row.Sub:SetPoint("LEFT", Row.Icon, "RIGHT", 8, -7);
    Row.Sub:SetPoint("RIGHT", Row, "RIGHT", -rightInset, -7);

    Row:HookScript("OnEnter", function ()
        if (not Row.Item) then
            return;
        end

        local note, color;
        if (Row.Item.reserved == false) then
            note, color = L["Not reserved, so this bonus can't be used"], "danger";
        elseif (Row.Sub:IsTruncated()) then
            note = Row.Sub:getText();
        end

        UI:plainItemTooltip(Row, itemLink(Row.Item.itemID), note, color);
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);
    end);
end

---@param Row table
---@return nil
function Overview:buildBonusRow(Row)
    local Style = UI:theme().BoostedRolls;

    self:buildItemLines(Row, Style.stepSize * 2 + Style.valueWidth + 18);

    local change = function (direction)
        local Item = Row.Item;
        self:setItemBonus(Item.key, Item.itemID, Item.bonus + direction * GL.Settings:get("BoostedRolls.defaultStep", 10));
    end;

    Row.Plus = UI.Button(Row):variant("ghost"):glyph("plus"):size(Style.stepSize, Style.stepSize):onClick(function ()
        change(1);
    end);
    Row.Plus:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.Value = UI.Text(Row):font("bold"):justify("CENTER"):width(Style.valueWidth);
    Row.Value:SetPoint("RIGHT", Row.Plus, "LEFT", -1, 0);
    Row.Minus = UI.Button(Row):variant("ghost"):glyph("minus"):size(Style.stepSize, Style.stepSize):onClick(function ()
        change(-1);
    end);
    Row.Minus:SetPoint("RIGHT", Row.Value, "LEFT", -1, 0);
end

---@param Row table
---@param Item table
---@return nil
function Overview:fillBonusRow(Row, Item)
    local usable = Item.reserved and Item.bonus > 0;

    Row.Icon:item(Item.itemID);
    Row.Name:text(itemLink(Item.itemID));
    Row.Sub:text(not Item.reserved and L["Not reserved"] or self:rangesText(Item.key, Item.itemID));
    Row.Sub:color(Item.reserved and "muted" or "danger");
    Row.Value:text(("+%d"):format(Item.bonus)):color(usable and UI:theme().BoostedRolls.bonus or "muted");
    Row.Minus:enabled(Item.bonus > 0);
end

---@param Row table
---@return nil
function Overview:buildItemRow(Row)
    self:buildItemLines(Row, 8);
end

---@param Row table
---@param Item table
---@return nil
function Overview:fillItemRow(Row, Item)
    Row.Icon:item(Item.itemID);
    Row.Name:text(itemLink(Item.itemID));
    Row.Sub:text(Item.names);
end

--[[ REFRESHING ]]

---@param mode string
---@return nil
function Overview:setMode(mode)
    if (self.mode == mode) then
        return;
    end

    self.mode = mode;
    self.phrase = "";
    self.Search:text("");
    self.Search:placeholder(mode == MODE_ITEMS and L["Search by item name or player name"] or L["Type player name here"]);
    self:refreshPlayers();
    self:refreshDetails();
    UI:flush();
end

---@param key string
---@return nil
function Overview:select(key)
    -- Leaving the text boxes saves them for the player they belong to
    self.ValueInput:clearFocus();
    self.AliasInput:clearFocus();

    -- A half typed item was meant for the previous player
    self.ItemInput:clearFocus();
    self.ItemPicker:setText("");

    self.selectedKey = key;
    self:setMode(MODE_PLAYER);
    self.PlayerList:refresh();
    self:refreshDetails();
    UI:flush();
end

---@return nil
function Overview:refreshHeader()
    local softres = BoostedRolls:importedFromSoftres();
    local available = BoostedRolls:available();
    local threshold = not softres and BoostedRolls:threshold();
    local importedAt = DB:get("BoostedRolls.MetaData.importedAt");
    local updatedAt = DB:get("BoostedRolls.MetaData.updatedAt") or importedAt;

    self.SourceChip:shown(softres);
    self.ConsumeChip:shown(softres);
    self.ScopeChip:shown(softres);
    self.MaxChip:shown(available and threshold and true or false);

    if (softres) then
        local anyItem = DB:get("BoostedRolls.MetaData.reservedOnly") == false
            and GL.Settings:get("SoftRes.BadLuckProtection.allowUnreserved", true);

        self.ConsumeChip:text(BoostedRolls:consumedOnUse() and L["Used up on roll"] or L["Used up on win"]);
        self.ScopeChip:text(anyItem and L["Shared bonus works on any item"] or L["Reserved items only"]);
    end

    if (threshold) then
        self.MaxChip:text((L["Max: %s"]):format(threshold));
    end

    self.Chips:shown(softres or (available and threshold and true or false));

    local explanation = "";
    if (softres) then
        explanation = L["Bonuses come with your soft-reserves, importing those again replaces your changes here"];
    elseif (available) then
        local Systems = GL.Data.Constants.BoostedRollSystems;
        local system = GL.Settings:get("BoostedRolls.system", Systems.INCREASED_BOTH);

        explanation = ({
            [Systems.FIXED] = L["Fixed: A player with 140 points rolls 140"],
            [Systems.INCREASED_MAX] = L["Increased max: A player with 140 points rolls 1-140"],
            [Systems.INCREASED_BOTH] = L["(default) Increased: A player with 140 points rolls 41-140"],
        })[system] or "";
    end
    self.Explanation:text(explanation):shown(explanation ~= "");

    local imported = "";
    if (available) then
        imported = (L["Imported on |c00A79EFF%s at |c00A79EFF%s, Updated on |c00A79EFF%s at |c00A79EFF%s"]):format(
            date(L["%Y-%m-%d"], importedAt),
            date(L["%H:%M"], importedAt),
            date(L["%Y-%m-%d"], updatedAt),
            date(L["%H:%M"], updatedAt)
        );
    end
    self.Imported:text(imported):shown(imported ~= "");

    self.Disabled:shown(not BoostedRolls:enabled());
    self.Header:shown(available or not BoostedRolls:enabled());
end

---@return nil
function Overview:refreshPlayers()
    local softres = BoostedRolls:importedFromSoftres();
    local filter = GL.User.isInGroup and self.filter or FILTER_ALL;
    local Filtered = self:filteredEntries();

    for key, Button in pairs(self.FilterButtons) do
        Button:variant(key == filter and "primary" or "default");
    end
    self.FilterButtons[FILTER_GROUP]:enabled(GL.User.isInGroup);

    self.ValueColumn:text(softres and L["Items"] or L["Points"]);
    self.ExtraColumn:text(softres and L["Shared"] or "");
    self.PlayerList:items(Filtered);
    self.PlayersEmpty:text(#Filtered == 0 and (#self.Entries == 0 and L["Nothing has been imported yet"] or L["No players match your filter"]) or "");
end

---@return nil
function Overview:refreshDetails()
    local softres = BoostedRolls:importedFromSoftres();
    local hasItems = self:hasItemBonuses();

    -- The last bonus is gone, setMode refreshes the details again
    if (not hasItems and self.mode == MODE_ITEMS) then
        return self:setMode(MODE_PLAYER);
    end

    self.Tabs:shown(hasItems);
    for mode, Button in pairs(self.TabButtons) do
        Button:variant(mode == self.mode and "primary" or "default");
    end

    local showItems = self.mode == MODE_ITEMS;
    local Entry = self.EntryByKey[self.selectedKey];
    local Details = Entry and Entry.Details;

    self.AllHolder:shown(showItems);
    self.DetailTitle:shown(not showItems and Entry ~= nil);
    self.Missing:shown(not showItems and Entry ~= nil and Details == nil);
    self.Editor:shown(not showItems and Details ~= nil);

    if (showItems) then
        local Rows = self:itemRows();
        self.AllList:items(Rows);
        self.AllEmpty:text(#Rows == 0 and L["No items match your search"] or "");
        return;
    end

    if (not Entry) then
        return;
    end

    self.DetailTitle:text(Entry.name):color(UI:classColor(Entry.class));

    if (not Details) then
        return;
    end

    local identifier = GL.Settings:get("BoostedRolls.identifier", "BR");
    local points = Details.points;

    self.ValueLabel:text(softres and L["Shared bonus"] or L["Points"]);
    self.DownButton:text(("-%d"):format(GL.Settings:get("BoostedRolls.defaultStep", 10)));
    self.UpButton:text(("+%d"):format(GL.Settings:get("BoostedRolls.defaultStep", 10)));

    if (not self.ValueInput.hasFocus) then
        self.ValueInput:text(softres and sharedBonus(points) or points);
    end

    if (softres) then
        local shared = sharedBonus(points);
        self.RollText:text(shared > 0 and (L["With only the shared bonus: %s-%s"]):format(
            BoostedRolls:minBoostedRoll(points),
            BoostedRolls:maxBoostedRoll(points)
        ) or ""):shown(shared > 0);
    else
        self.RollText:text((L["%s Roll: %s-%s"]):format(identifier, BoostedRolls:minBoostedRoll(points), BoostedRolls:maxBoostedRoll(points))):shown(true);
    end

    self.ItemInput:shown(not softres);
    self.Aliases:shown(not softres);

    -- Fewer rows when the item input and aliases need the room
    local Style = UI:theme().BoostedRolls;
    local itemRows = softres and Style.itemRows or Style.manualItemRows;
    local itemHeight = itemRows * Style.itemRowHeight + UI:theme().List.padding * 2;
    self.ItemHolder:height(itemHeight);
    self.ItemList:maxRows(itemRows);
    self.ItemList:minHeight(itemHeight);

    local Rows = self:playerItemRows();
    self.ItemList:items(Rows);
    self.ItemEmpty:text(#Rows == 0 and L["No item bonuses"] or "");

    if (not softres and not self.AliasInput.hasFocus) then
        local Names = {};
        for _, alias in pairs(Details.Aliases) do
            table.insert(Names, GL:formatPlayerName(alias));
        end

        self.AliasInput:text(table.concat(Names, ", "));
    end
end

---@return nil
function Overview:refreshButtons()
    local softres = BoostedRolls:importedFromSoftres();

    self.RaidRow:shown(not softres);
    self.ExportButton:shown(not softres);
    self.BroadcastButton:shown(not softres);
    self.BroadcastButton:enabled(not BoostedRolls.broadcastInProgress and BoostedRolls:userIsAllowedToBroadcast());
end

--- Rebuild everything from the current data
---
---@return nil
function Overview:refresh()
    if (not self.isVisible) then
        return;
    end

    self:buildEntries();

    if (not self.EntryByKey[self.selectedKey]) then
        self.selectedKey = nil;

        for _, Entry in ipairs(self.Entries) do
            if (Entry.Details) then
                self.selectedKey = Entry.key;
                break;
            end
        end

        self.selectedKey = self.selectedKey or (self.Entries[1] and self.Entries[1].key);
    end

    self:refreshHeader();
    self:refreshPlayers();
    self:refreshDetails();
    self:refreshButtons();
    UI:flush();
end

--- Other classes call this after they changed points
---
---@return nil
function Overview:refreshTable()
    self:refresh();
end

---@param text string
---@return nil
function Overview:setBroadcastProgress(text)
    if (not self.Window) then
        return;
    end

    self.BroadcastProgress:text(text):shown(not GL:empty(text));
    UI:flush();
end

--- Item names and links need the game to load the items first
---
---@return nil
function Overview:loadItems()
    local ItemIDs = {};

    for _, Details in pairs(BoostedRolls.MaterializedData.DetailsByPlayerName) do
        for itemID in pairs(Details.ItemBonuses or {}) do
            table.insert(ItemIDs, itemID);
        end
    end

    if (GL:empty(ItemIDs)) then
        return;
    end

    GL:onItemLoadDo(ItemIDs, function ()
        self:refresh();
    end);
end

--[[ PUBLIC ]]

---@return nil
function Overview:draw()
    local Window = self:window();

    if (not self.isVisible) then
        self.isVisible = true;
        self.mode = MODE_PLAYER;
        self.filter = FILTER_ALL;
        self.phrase = "";
        self.Search:text("");
        self.Search:placeholder(L["Type player name here"]);
        self.BroadcastProgress:shown(false);

        GL.Events:register("BoostedRollsOverviewImportedListener", "GL.BOOSTEDROLLS_IMPORTED", function ()
            self:loadItems();
            self:refresh();
        end);
        GL.Events:register("BoostedRollsOverviewSoftResListener", "GL.SOFTRES_IMPORTED", function () self:refresh(); end);
        GL.Events:register("BoostedRollsOverviewRosterListener", "GROUP_ROSTER_UPDATE", function ()
            GL:after(1.5, "BoostedRollsOverviewRosterRefresh", function ()
                self:refresh();
            end);
        end);
        GL.Events:register("BoostedRollsOverviewBroadcastStartedListener", "GL.BOOSTEDROLLS_BROADCAST_STARTED", function () self:refreshButtons(); end);
        GL.Events:register("BoostedRollsOverviewBroadcastEndedListener", "GL.BOOSTEDROLLS_BROADCAST_ENDED", function () self:refreshButtons(); end);

        Window:Show();
        self:loadItems();
    end

    self:refresh();
    UI:flush();
end

---@return nil
function Overview:handleHide()
    self.isVisible = false;
    GL.Events:unregister("BoostedRollsOverviewImportedListener");
    GL.Events:unregister("BoostedRollsOverviewSoftResListener");
    GL.Events:unregister("BoostedRollsOverviewRosterListener");
    GL.Events:unregister("BoostedRollsOverviewBroadcastStartedListener");
    GL.Events:unregister("BoostedRollsOverviewBroadcastEndedListener");
    self.ItemPicker:release();
    self.Menu:Hide();
    UI:hideTooltip();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
