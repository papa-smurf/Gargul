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
local Options = SettingsWindow.Rows.Options;

local STATUS_TIMER_ID = "SettingsWindow.GargulMasterLoot.Status";
local LOOT_THRESHOLDS = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary", };

---@return table
local function Mode()
    return GL.GargulMasterLoot.Mode;
end

---@return table
local function actionOptions()
    local ItemActions = GL.Data.Constants.GargulMasterLoot.ItemActions;

    return {
        { value = ItemActions.RANDOM, text = L["Random"], },
        { value = ItemActions.SELF, text = L["Self"], },
        { value = ItemActions.ASSIGN, text = L["Assign"], },
    };
end

--[[ STATUS ]]

---@param Parent table
---@param Row table
---@return table
local function buildStatus(Parent, Row)
    local Box = UI.Stack(Parent):gap("sm");
    local Status = UI.Text(Box):fitHeight();
    local Members = UI.Text(Box):size("sm"):fitHeight();

    local Buttons = UI.Row(Box):gap("sm");
    local StartStop = UI.Button(Buttons);
    local AskAgain = UI.Button(Buttons):text(L["Ask again"]):tooltip(L["Ask everyone who hasn't accepted yet to opt in again"]);

    local function refresh()
        if (not Box:IsVisible()) then
            return;
        end

        local Lines, MemberLines = Mode():status();
        local _, action, tooltip = GL.Interface.GargulMasterLoot.UnitMenu:entry();
        local running = Mode():isActive() or Mode().Check ~= nil;

        Status:text(table.concat(Lines, "\n"));
        Members:text(table.concat(MemberLines, "\n")):shown(#MemberLines > 0);

        StartStop:text(running and L["Stop Gargul Master Loot"] or L["Start Gargul Master Loot"]):tooltip(tooltip):shown(action ~= nil):onClick(function ()
            if (action) then
                action();
            end

            refresh();
        end);

        AskAgain:enabled(Mode().Check ~= nil or Mode():isMasterLooter()):onClick(function ()
            Mode():askAgain();
            refresh();
        end);
    end

    GL:interval(2, STATUS_TIMER_ID, refresh);
    SettingsWindow.OnClosed.gmlSettings = function ()
        GL:cancelTimer(STATUS_TIMER_ID);
    end;

    Row.fill = refresh;

    return Box;
end

--- Era and Forever can go all the way down to poor, the group's threshold decides what rolls at all
---
---@param _ table
---@param Row table
---@return table
local function buildThreshold(_, Row)
    local Select = UI.Select(Row.Line):width(UI:theme().Settings.controlWidth):options(Options.quality(0, 5));

    UI.Button(Row.Line):text(L["Apply"]):onClick(function ()
        if (not GL.User.isLead) then
            GL:warning(L["Only the group leader can change the loot threshold"]);
            return;
        end

        GL.SetLootThreshold(LOOT_THRESHOLDS[Select:getValue()]);
    end);

    Row.fill = function ()
        local threshold = GetLootThreshold and tonumber(GetLootThreshold());

        if (not threshold or not LOOT_THRESHOLDS[threshold]) then
            threshold = Settings:get("MasterLooting.preferredMasterLootingThreshold");
        end

        Select:value(LOOT_THRESHOLDS[threshold] and threshold or 2);
    end;

    return Select;
end

--- A dropdown per quality the master looter picks an action for, poor and common only where the threshold goes that low
---
---@return table
local function qualityActionRows()
    local Rows = {
        {
            id = "gml.actions",
            type = "info",
            label = L["Random, Self or Assign"],
            description = L["Random: everyone with free bag space Greeds\nSelf: everyone passes, you Need\nAssign: nobody sees roll buttons, you pick who gets the item before time runs out (you keep it otherwise)\n\nLegendary and untradable items are always assigned. Changes apply to a running session right away."],
        },
    };

    local Keys = { [0] = "poor", "common", "uncommon", "rare", "epic", };

    for quality = 0, 4 do
        table.insert(Rows, {
            id = "GargulMasterLoot.QualityActions." .. Keys[quality],
            type = "select",
            label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or Keys[quality],
            keywords = L["quality"],
            options = actionOptions,
            showIf = quality < 2 and function ()
                return GL.isEra;
            end or nil,
        });
    end

    table.insert(Rows, {
        id = "GargulMasterLoot.QualityActions.recipe",
        type = "select",
        label = L["Recipes"],
        keywords = L["pattern plans formula"],
        options = actionOptions,
    });

    table.insert(Rows, {
        id = "gml.itemRules",
        type = "button",
        label = L["Item rules"],
        description = L["Pick an action for specific items, it beats the action of their quality"],
        buttonText = L["Open"],
        action = function ()
            SettingsWindow:showPage("gmlItemRules");
        end,
    });

    return Rows;
end

Pages.gmlSettings = {
    id = "gmlSettings",
    title = L["Settings"],
    description = GL.GargulMasterLoot and ("%s\n\n%s %s"):format(
        GL.GargulMasterLoot.Mode.PITCH,
        L["Set your rules below, then start it here, from the right-click menu of your own portrait or with /gl gml."],
        GL.GargulMasterLoot.Mode.REQUIREMENT
    ) or nil,
    keywords = L["gml group loot auto pass"],
    Groups = {
        {
            title = L["Status"],
            Settings = {
                {
                    id = "gml.status",
                    type = "custom",
                    label = L["Status"],
                    keywords = L["start stop members"],
                    build = buildStatus,
                },
                {
                    id = "gml.lootThreshold",
                    type = "custom",
                    label = L["Loot threshold"],
                    description = L["Items below this quality don't roll at all. Only the group leader can change it"],
                    keywords = L["quality"],
                    showIf = function ()
                        return GL.isEra;
                    end,
                    build = buildThreshold,
                },
            },
        },
        {
            title = L["What happens to items"],
            Settings = qualityActionRows(),
        },
        {
            title = L["Options"],
            Settings = {
                {
                    id = "GargulMasterLoot.autoRoll",
                    type = "checkbox",
                    label = L["Auto roll as master looter"],
                    description = L["Automatically Need (or Greed when you can't Need) on items set to Self while you're the master looter. When this is off Gargul reminds you to roll before time runs out: everyone else passes, so nobody wins what you don't roll on"],
                },
                {
                    id = "GargulMasterLoot.announceViolations",
                    type = "checkbox",
                    label = L["Announce players who roll instead of passing"],
                    description = L["Post a message in group chat when someone who opted in rolls on an item instead of passing"],
                },
                {
                    id = "GargulMasterLoot.autoAcceptFromGuild",
                    type = "checkbox",
                    label = L["Auto accept from guild members"],
                    description = L["Skip the opt-in dialog and join Gargul Master Loot right away when the master looter is in your guild"],
                },
            },
        },
    },
};

--[[ ITEM RULES ]]

---@class SettingsWindowItemRules
local ItemRules = {
    filter = "",
    action = nil,
    RequestedNames = {},
};
SettingsWindow.ItemRules = ItemRules;

--- One entry per item name: a rule covers every item with that name
---
---@return table[], number Entries matching the filter, total number of rules
function ItemRules:entries()
    local Rules = Mode():ownItemRules();
    local Entries, ByName, Missing = {}, {}, {};
    local filter = GL.SettingsSearch:normalize(strtrim(self.filter or ""));

    local itemIDs = {};
    for itemID in pairs(Rules) do
        table.insert(itemIDs, itemID);
    end
    table.sort(itemIDs);

    for _, itemID in ipairs(itemIDs) do
        local name, link, quality = GL.GetItemInfo(itemID);

        if (not name and not self.RequestedNames[itemID]) then
            self.RequestedNames[itemID] = true;
            table.insert(Missing, itemID);
        end

        local key = name or ("#" .. itemID);
        local Entry = ByName[key];

        if (not Entry) then
            Entry = { itemID = itemID, itemIDs = {}, name = name, link = link, quality = quality, action = Rules[itemID], };
            ByName[key] = Entry;
            table.insert(Entries, Entry);
        end

        table.insert(Entry.itemIDs, itemID);
    end

    local total = #Entries;
    local Matching = {};

    for _, Entry in ipairs(Entries) do
        local matches = filter == "" or (Entry.name and GL.SettingsSearch:normalize(Entry.name):find(filter, 1, true));

        for _, itemID in ipairs(Entry.itemIDs) do
            matches = matches or tostring(itemID):find(filter, 1, true);
        end

        if (matches) then
            table.insert(Matching, Entry);
        end
    end

    table.sort(Matching, function (a, b)
        if (a.name and b.name and a.name ~= b.name) then
            return a.name < b.name;
        end

        if ((a.name ~= nil) ~= (b.name ~= nil)) then
            return a.name ~= nil;
        end

        return a.itemID < b.itemID;
    end);

    if (#Missing > 0) then
        GL:onItemLoadDo(Missing, function ()
            if (self.Widget and self.Widget:IsVisible()) then
                self.Widget.refresh();
            end
        end);
    end

    return Matching, total;
end

--- Rules go by name: every item in the item database with the same name gets the action too
---
---@param itemID number
---@return nil
function ItemRules:add(itemID)
    local action = self.action;

    GL:onItemLoadDo({ itemID, }, function (Details)
        local Item = Details and Details[1];
        local itemIDs = GL.ItemDataManager:itemIDsNamed(Item and Item.name);
        table.insert(itemIDs, itemID);

        if (Mode():setItemRules(itemIDs, action)) then
            self.filter = "";

            if (self.Filter) then
                self.Filter:text("");
            end
        end
    end);
end

---@param Row table
---@return nil
function ItemRules:buildRow(Row)
    local Style = UI:theme().Settings;
    local inputHeight = UI:theme().Input.height;

    Row.Icon = UI.ItemIcon(Row):size(inputHeight - 4, inputHeight - 4):interactive();
    Row.Icon:point("LEFT", Row, "LEFT", "md", 0);

    Row.Remove = UI.Button(Row):glyph("close"):variant("ghost"):tooltip(L["Remove"]):onClick(function ()
        Mode():removeItemRules(Row.Item.itemIDs);
    end);
    Row.Remove:point("RIGHT", Row, "RIGHT", "-sm", 0);

    Row.Action = UI.Select(Row):width(Style.numberWidth * 1.5):options(actionOptions()):onChange(function (_, action)
        Mode():setItemRules(Row.Item.itemIDs, action);
    end);
    Row.Action:point("RIGHT", Row.Remove, "LEFT", "-sm", 0);

    Row.Count = UI.Text(Row):size("sm"):color("muted");
    Row.Count:point("RIGHT", Row.Action, "LEFT", "-md", 0);

    Row.Name = UI.Text(Row);
    Row.Name:point("LEFT", Row.Icon, "RIGHT", "sm", 0);
    Row.Name:SetPoint("RIGHT", Row.Count, "LEFT", -UI:space("sm"), 0);
end

---@param Row table
---@param Entry table
---@return nil
function ItemRules:fillRow(Row, Entry)
    Row.Icon:item(Entry.link or Entry.itemID);
    Row.Name:text(Entry.name or ("#" .. Entry.itemID));
    Row.Name:color(UI:qualityColor(Entry.quality) or "text");
    Row.Count:text(#Entry.itemIDs > 1 and L["%d items"]:format(#Entry.itemIDs) or "");
    Row.Action:value(Entry.action);
end

---@param Parent table
---@param SettingRow table
---@return table
function ItemRules:build(Parent, SettingRow)
    local Style = UI:theme().Settings;
    local Box = UI.Stack(Parent):gap("sm");
    self.Widget = Box;
    self.action = self.action or GL.Data.Constants.GargulMasterLoot.ItemActions.ASSIGN;

    local AddRow = UI.Row(Box):gap("sm");
    local Action = UI.Select(AddRow):width(Style.numberWidth * 1.5):options(actionOptions()):value(self.action):onChange(function (_, action)
        self.action = action;
    end);
    Action:tooltip(L["The action new rules get"]);

    local AddInput = UI.Input(AddRow):placeholder(L["Add an item: type its name, paste a link or shift-click it"]):grow();
    self.Picker = GL.Interface.ItemPicker:attach(AddInput, {
        autoSelect = true,
        onSelect = function (itemID)
            self:add(itemID);
        end,
    });

    local Top = UI.Row(Box):gap("sm");
    local Count = UI.Text(Top):font("bold"):grow();
    self.Filter = UI.Input(Top):width(Style.controlWidth):placeholder(L["Filter by name or ID"]):onChange(function (_, text)
        self.filter = text;
        Box.refresh();
    end);
    local ClearAll = UI.Button(Top):text(L["Clear all"]):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Remove all item rules?"],
            OnYes = function ()
                Mode():clearItemRules();
            end,
        });
    end);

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

    local releaseDrops = GL.Interface.ItemPicker.acceptDrops(Box, function (itemID)
        self:add(itemID);
    end);

    SettingsWindow.OnClosed.gmlItemRules = function ()
        self.Picker:release();
        GL.Interface.ItemPicker:hideSuggestions();
        releaseDrops();
    end;

    function Box.refresh()
        local Entries, total = self:entries();

        Count:text(L["Your rules (%d)"]:format(total));
        ClearAll:enabled(total > 0);
        List:items(Entries);
        List:shown(#Entries > 0);

        if (#Entries > 0) then
            Empty:shown(false);
        elseif (total > 0) then
            Empty:text(L["No item rules match your filter"]):shown(true);
        else
            Empty:text(L["No item rules yet. Drop an item here or add one above."]):shown(true);
        end
    end

    SettingRow.fill = Box.refresh;

    return Box;
end

Pages.gmlItemRules = {
    id = "gmlItemRules",
    title = L["Item rules"],
    description = L["Pick what happens to specific items. This beats the action of their quality and the Recipes action. Legendary and untradable items are always assigned, and items below your loot threshold don't roll at all."],
    keywords = L["gml random self assign item"],
    Groups = {
        {
            title = L["Item rules"],
            Settings = {
                {
                    id = "GargulMasterLoot.ItemRules",
                    type = "custom",
                    label = L["Your item rules"],
                    description = L["Rules go by item name: every item with that name gets the action"],
                    keywords = L["random self assign"],
                    build = function (Parent, Row)
                        return ItemRules:build(Parent, Row);
                    end,
                },
            },
        },
    },
};
