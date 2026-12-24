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

---@class SettingsWindowPrices
local Prices = {
    tab = "fixed",
    filter = "",
    RequestedNames = {},
};
SettingsWindow.Prices = Prices;

local PRICE_ORDER = L["An item's minimum and increment come from, in this order:\n1: Your price for this exact item (set or imported)\n2: Your price for all versions of the item\n3: The last price used for it (when remembering is on)\n4: Its item level price\n5: The default minimum and increment"];

---@param text string|nil
---@param positive? boolean Above zero instead of zero or more
---@return number|nil
local function amount(text, positive)
    local value = tonumber(strtrim(text or ""));

    if (not value or value < 0 or (positive and value <= 0)) then
        return nil;
    end

    return value;
end

--[[ ITEM LEVEL PRICES ]]

---@return table Sorted { { level, minimum, increment, }, }
function Prices:itemLevels()
    local Levels = {};

    for _, Details in pairs(Settings:get("GDKP.ItemLevelDetails") or {}) do
        if (type(Details) == "table" and tonumber(Details.level)) then
            table.insert(Levels, {
                level = tonumber(Details.level),
                minimum = tonumber(Details.minimum),
                increment = tonumber(Details.increment),
            });
        end
    end

    table.sort(Levels, function (a, b)
        return a.level < b.level;
    end);

    return Levels;
end

---@param Entries table[] { { level, minimum, increment, }, }
---@return nil
function Prices:storeItemLevels(Entries)
    local Levels = {};

    for _, Entry in ipairs(Entries) do
        Levels[tostring(Entry.level)] = { level = Entry.level, minimum = Entry.minimum, increment = Entry.increment, };
    end

    Settings:set("GDKP.ItemLevelDetails", Levels);
end

---@param Parent table
---@param Row table The setting row, its refresh fills this
---@return table
function Prices:buildItemLevels(Parent, Row)
    local width = UI:theme().Settings.numberWidth;
    local hint = L["Fill in an item level, a minimum of 0 or more and an increment above 0"];

    local Table = UI.EditTable(Parent)
        :columns({
            {
                key = "level",
                text = L["Item level"],
                width = width,
                unique = true,
                hint = hint,
                parse = function (text)
                    local level = amount(text, true);

                    return level and level == math.floor(level) and level or nil;
                end,
            },
            { key = "minimum", text = L["Minimum"], width = width, hint = hint, parse = function (text) return amount(text); end, },
            { key = "increment", text = L["Increment"], width = width, hint = hint, parse = function (text) return amount(text, true); end, },
        })
        :addText(L["Add"])
        :onChange(function (_, Entries)
            self:storeItemLevels(Entries);
        end);

    Row.fill = function ()
        Table:items(self:itemLevels());
    end;

    return Table;
end

--[[ ITEM PRICES ]]

--- The entries on the current tab that match the filter, sorted by name
---
---@return table, number, number Entries, fixed count, remembered count
function Prices:entries()
    local Entries, Missing = {}, {};
    local fixedCount, rememberedCount = 0, 0;
    local filter = GL.SettingsSearch:normalize(strtrim(self.filter or ""));

    for key, Entry in pairs(GL.GDKP:itemPrices()) do
        local itemID = tonumber(key);

        if (itemID and type(Entry) == "table") then
            local fixed = Entry.fixed and true or false;

            if (fixed) then
                fixedCount = fixedCount + 1;
            else
                rememberedCount = rememberedCount + 1;
            end

            if (fixed == (self.tab == "fixed")) then
                local name, link, quality = GL.GetItemInfo(itemID);

                if (not name and not self.RequestedNames[itemID]) then
                    self.RequestedNames[itemID] = true;
                    table.insert(Missing, itemID);
                end

                if (filter == ""
                    or tostring(itemID):find(filter, 1, true)
                    or (name and GL.SettingsSearch:normalize(name):find(filter, 1, true))
                ) then
                    table.insert(Entries, {
                        itemID = itemID,
                        name = name,
                        link = link,
                        quality = quality,
                        minimum = Entry.minimum,
                        increment = Entry.increment,
                        fixed = fixed,
                        allVersions = Entry.allVersions,
                    });
                end
            end
        end
    end

    table.sort(Entries, function (a, b)
        if (a.name and b.name and a.name ~= b.name) then
            return a.name < b.name;
        end

        if ((a.name ~= nil) ~= (b.name ~= nil)) then
            return a.name ~= nil;
        end

        return a.itemID < b.itemID;
    end);

    -- Names come in later, show them once they do
    if (#Missing > 0) then
        GL:onItemLoadDo(Missing, function ()
            if (self.Widget and self.Widget:IsVisible()) then
                self.Widget.refresh();
            end
        end);
    end

    return Entries, fixedCount, rememberedCount;
end

---@param Row table A list row
---@return nil
function Prices:saveRow(Row)
    local Entry = Row.Item;
    local minimum, increment = amount(Row.Minimum:getText()), amount(Row.Increment:getText(), true);

    if (not Entry or not minimum or not increment) then
        return;
    end

    Entry.minimum, Entry.increment = minimum, increment;

    -- Typing shouldn't rebuild the list under the cursor
    self.saving = true;
    GL.GDKP:setItemPrice(Entry.itemID, minimum, increment, Entry.allVersions);
    self.saving = false;
end

---@param Row table
---@param Entry table
---@return nil
function Prices:fillRow(Row, Entry)
    Row.Icon:item(Entry.link or Entry.itemID);
    Row.Name:text(Entry.name or ("#" .. Entry.itemID));
    Row.Name:color(UI:qualityColor(Entry.quality) or "text");

    if (not Row.Minimum.hasFocus) then
        Row.Minimum:text(tostring(Entry.minimum or ""));
    end

    if (not Row.Increment.hasFocus) then
        Row.Increment:text(tostring(Entry.increment or ""));
    end

    Row.Minimum:enabled(Entry.fixed);
    Row.Increment:enabled(Entry.fixed);

    local versions = Entry.fixed and Entry.name and GL.GDKP:itemVersions(Entry.itemID);
    Row.Versions:text(versions and Entry.allVersions and L["All versions"] or "");

    if (not Entry.fixed) then
        Row.Action:text(L["Keep"]):tooltip(L["Keep this price, auctions won't change it anymore"]):shown(true);
    elseif (versions and Entry.allVersions) then
        Row.Action:text(L["Split"]):tooltip(L["Set a price per version of this item"]):shown(true);
    elseif (versions) then
        Row.Action:text(L["All versions"]):tooltip(L["Use this price for every version of this item"]):shown(true);
    else
        Row.Action:shown(false);
    end
end

---@param Row table
---@return nil
function Prices:buildRow(Row)
    local Style = UI:theme().Settings;
    local inputHeight = UI:theme().Input.height;

    Row.Icon = UI.ItemIcon(Row):size(inputHeight - 4, inputHeight - 4):interactive();
    Row.Icon:point("LEFT", Row, "LEFT", "md", 0);

    Row.Remove = UI.Button(Row):glyph("close"):variant("ghost"):tooltip(L["Remove"]):onClick(function ()
        GL.GDKP:removeItemPrice(Row.Item.itemID);
    end);
    Row.Remove:point("RIGHT", Row, "RIGHT", "-sm", 0);

    Row.Increment = UI.Input(Row):size(Style.numberWidth, inputHeight);
    Row.Increment:point("RIGHT", Row.Remove, "LEFT", "-sm", 0);
    Row.Minimum = UI.Input(Row):size(Style.numberWidth, inputHeight);
    Row.Minimum:point("RIGHT", Row.Increment, "LEFT", "-sm", 0);

    for _, Input in ipairs({ Row.Minimum, Row.Increment, }) do
        Input:onChange(function ()
            self:saveRow(Row);
        end);
        Input:onSubmit(function ()
            Input:clearFocus();
        end);
        Input:onBlur(function ()
            if (Row.Item) then
                self:fillRow(Row, Row.Item);
            end
        end);
    end

    Row.Action = UI.Button(Row):onClick(function ()
        local Entry = Row.Item;

        if (not Entry.fixed) then
            GL.GDKP:keepItemPrice(Entry.itemID);
        elseif (Entry.allVersions) then
            GL.GDKP:splitItemPrice(Entry.itemID);
        else
            GL.GDKP:mergeItemPrices(Entry.itemID);
        end
    end);
    Row.Action:point("RIGHT", Row.Minimum, "LEFT", "-md", 0);

    Row.Versions = UI.Text(Row):size("sm"):color("muted");
    Row.Versions:point("RIGHT", Row.Action, "LEFT", "-sm", 0);

    Row.Name = UI.Text(Row);
    Row.Name:point("LEFT", Row.Icon, "RIGHT", "sm", 0);
    Row.Name:SetPoint("RIGHT", Row.Versions, "LEFT", -UI:space("sm"), 0);
end

---@param Parent table
---@param SettingRow table
---@return table
function Prices:buildItemPrices(Parent, SettingRow)
    local Style = UI:theme().Settings;
    local Box = UI.Stack(Parent):gap("sm");
    self.Widget = Box;

    -- Tabs and filter
    local Top = UI.Row(Box):gap("xs");
    local Tabs = UI.Tabs(Top):onChange(function (_, tab)
        self.tab = tab;
        Box.refresh();
    end);
    UI.Spacer(Top);
    local Filter = UI.Input(Top):width(Style.controlWidth):placeholder(L["Filter"]);
    Filter:onChange(function (_, text)
        self.filter = text;
        Box.refresh();
    end);

    -- Adding an item, only on your own prices
    local AddRow = UI.Row(Box):gap("sm");
    local AddInput = UI.Input(AddRow):placeholder(L["Add an item: type its name, paste a link or shift-click it"]):grow();
    self.Picker = GL.Interface.ItemPicker:attach(AddInput, {
        autoSelect = true,
        onSelect = function (itemID)
            local Current = GL.GDKP:settingsForItemID(itemID);

            self.tab, self.filter = "fixed", "";
            Filter:text("");
            GL.GDKP:setItemPrice(itemID, Current.minimum, Current.increment, true);
        end,
    });
    SettingsWindow.OnClosed.gdkpPrices = function ()
        self.Picker:release();
        GL.Interface.ItemPicker:hideSuggestions();
    end;
    UI.Button(AddRow):text(L["Import"]):tooltip(L["Import item prices and increments"]):onClick(function ()
        GL.Interface.GDKP.ImportPrices:open();
    end);

    -- Remembered prices explanation and keep all
    local KeepRow = UI.Row(Box):gap("sm");
    UI.Text(KeepRow):text(L["Prices auctions used last. Keep one to make it your own price"]):size("sm"):color("muted"):fitHeight():grow();
    UI.Button(KeepRow):text(L["Keep all"]):onClick(function ()
        local kept = GL.GDKP:keepAllItemPrices();
        GL:success(L["Kept %s prices"]:format(kept));
    end);

    local Header = UI.Row(Box):gap("sm");
    UI.Text(Header):text(L["Item"]):size("sm"):color("muted"):grow();
    UI.Text(Header):text(L["Minimum"]):size("sm"):color("muted"):width(Style.numberWidth);
    UI.Text(Header):text(L["Increment"]):size("sm"):color("muted"):width(Style.numberWidth);
    UI.Spacer(Header):width(UI:theme().Button.height + UI:space("lg")):grow(false);

    local List = UI.List(Box)
        :rowHeight(UI:theme().Input.height + UI:space("xs"))
        :maxRows(10)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillRow(Row, Entry);
        end);

    local Empty = UI.Text(Box):size("sm"):color("muted"):fitHeight();

    function Box.refresh()
        local Entries, fixedCount, rememberedCount = self:entries();
        local fixed = self.tab == "fixed";

        Tabs:value(self.tab):options({
            { value = "fixed", text = L["Your prices (%s)"]:format(fixedCount), },
            { value = "remembered", text = L["Remembered (%s)"]:format(rememberedCount), },
        });
        AddRow:shown(fixed);
        KeepRow:shown(not fixed and rememberedCount > 0);

        List:items(Entries);
        List:shown(#Entries > 0);
        Header:shown(#Entries > 0);

        if (#Entries > 0) then
            Empty:shown(false);
        elseif (not GL:empty(self.filter)) then
            Empty:text(L["No prices match your filter"]):shown(true);
        else
            Empty:text(fixed and L["No prices yet, add an item above or import a list"] or L["Nothing remembered yet"]):shown(true);
        end
    end

    GL.Events:register("SettingsWindowItemPricesListener", "GL.GDKP_ITEM_PRICES_CHANGED", function ()
        if (not self.saving and Box:IsVisible()) then
            Box.refresh();
        end
    end);

    SettingRow.fill = Box.refresh;

    return Box;
end

--[[ PAGE ]]

SettingsWindow.Pages.gdkpPrices = {
    id = "gdkpPrices",
    title = L["Prices"],
    keywords = L["minimum bid increment price"],
    Actions = {
        {
            text = L["Import prices"],
            onClick = function ()
                GL.Interface.GDKP.ImportPrices:open();
            end,
        },
    },
    Groups = {
        {
            title = L["Default price"],
            help = PRICE_ORDER,
            Settings = {
                {
                    id = "GDKP.defaultMinimumBid",
                    type = "number",
                    label = L["Default minimum bid"],
                    min = 0,
                },
                {
                    id = "GDKP.defaultIncrement",
                    type = "number",
                    label = L["Default increment"],
                    min = .0001,
                },
                {
                    id = "GDKP.storeMinimumAndIncrementPerItem",
                    type = "checkbox",
                    label = L["Remember minimum bid and increment for each item"],
                    description = L["Auctions remember the minimum and increment they used for each item. Prices you set or import yourself are always used and never overwritten"],
                },
            },
        },
        {
            title = L["Item level prices"],
            Settings = {
                {
                    id = "GDKP.ItemLevelDetails",
                    type = "custom",
                    label = L["Prices per item level"],
                    description = L["Set a minimum price and increment per item level. Example: 252 -> 5000 -> 500"],
                    build = function (Parent, Row)
                        return Prices:buildItemLevels(Parent, Row);
                    end,
                },
            },
        },
        {
            title = L["Item prices"],
            help = PRICE_ORDER,
            Settings = {
                {
                    id = "gdkp.itemPrices",
                    type = "custom",
                    stores = "GDKP.SettingsPerItem",
                    label = L["Prices per item"],
                    description = L["Your prices are always used for that item. Items with several versions share one price unless you split it"],
                    keywords = L["remembered import split versions"],
                    build = function (Parent, Row)
                        return Prices:buildItemPrices(Parent, Row);
                    end,
                },
            },
        },
    },
};
