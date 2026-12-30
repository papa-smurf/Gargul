---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;

--[[ RULE LISTS

    The item and name rule lists of Gargul Master Loot, PackMule and Auto roll: an add row, a filter,
    Clear all and a list with a dropdown per value. Use it in a custom setting row:

    local Rules = SettingsWindow.RuleList.new({
        id = "autoLootItemRules",            -- Unique, for SettingsWindow.OnClosed
        names = true,                        -- Optional, name rules (is / contains / starts with / ends with) instead of items
        Selects = { { key = "action", options = function () return { { value, text, }, } end, default = value, tooltip, }, },
        entries = function (RuleList) end,   -- Every rule: { key, name, Values = { [select key] = value, }, ... }, see itemEntries
        add = function (value, Values) end,  -- value is a list of item IDs or a name pattern, return true to select a new item rule
        change = function (Entry, key, value) end,
        remove = function (Entry) end,
        clear = function () end,
        clearQuestion = L["..."], emptyText = L["..."], noMatchText = L["..."],
        onSelect = function (Entry) end,     -- Optional, clicking a row selects it
        afterList = function (Box, RuleList) end, -- Optional, add widgets below the list (e.g. an editor for the selected rule)
        detail = function (Entry) return text end, -- Optional, muted text next to the dropdowns
    });

    RuleList.selectedRule(build) returns the onSelect and afterList that show an editor for the selected rule.

    build = function (Parent, Row) return Rules:build(Parent, Row); end,
]]

---@class SettingsWindowRuleList
local RuleList = {};
RuleList.__index = RuleList;
SettingsWindow.RuleList = RuleList;

---@param Config table
---@return SettingsWindowRuleList
function RuleList.new(Config)
    return setmetatable({
        Config = Config,
        filter = "",
        New = {},
        RequestedNames = {},
        match = "contains",
    }, RuleList);
end

--- The same values always give the same text
---
---@param Values table
---@return string
local function valuesKey(Values)
    local Parts = {};

    for key, value in pairs(Values) do
        table.insert(Parts, ("%s=%s"):format(tostring(key), tostring(value)));
    end

    table.sort(Parts);
    return table.concat(Parts, "|");
end

--- One entry per item name and values: Rules is keyed by item ID, valuesOf turns a rule into the rows it shows as
---
---@param Rules table [itemID] = rule
---@param valuesOf function (rule) returns a list of { [select key] = value, }, usually one
---@return table[]
function RuleList:itemEntries(Rules, valuesOf)
    local Entries, ByKey, Missing = {}, {}, {};
    local itemIDs = {};

    for itemID in pairs(Rules) do
        if (tonumber(itemID)) then
            table.insert(itemIDs, itemID);
        end
    end
    table.sort(itemIDs, function (a, b)
        return tonumber(a) < tonumber(b);
    end);

    for _, itemID in ipairs(itemIDs) do
        local name, link, quality = GL.GetItemInfo(itemID);

        if (not name and not self.RequestedNames[itemID]) then
            self.RequestedNames[itemID] = true;
            table.insert(Missing, itemID);
        end

        for _, Values in ipairs(valuesOf(Rules[itemID])) do
            local key = ("%s|%s"):format(name or ("#" .. itemID), valuesKey(Values));
            local Entry = ByKey[key];

            if (not Entry) then
                Entry = {
                    key = key,
                    selectKey = "#" .. itemID, -- Not the name, items sharing one can have different values
                    itemID = tonumber(itemID),
                    itemIDs = {},
                    name = name,
                    link = link,
                    quality = quality,
                    Values = Values,
                };
                ByKey[key] = Entry;
                table.insert(Entries, Entry);
            end

            table.insert(Entry.itemIDs, tonumber(itemID));
        end
    end

    if (#Missing > 0) then
        GL:onItemLoadDo(Missing, function ()
            self:refresh();
        end);
    end

    return Entries;
end

--- The entries matching the filter, sorted by name
---
---@return table[], number Entries matching the filter, total number of rules
function RuleList:entries()
    local Entries = self.Config.entries(self);
    local filter = strtrim(self.filter or "");

    -- Spaces at the start or end of a name rule matter, so you can look for them too
    if (self.Config.names and filter ~= "") then
        filter = self.filter:gsub("%s%s+", " ");
    end

    filter = GL.SettingsSearch:normalize(filter);
    local Matching = {};

    for _, Entry in ipairs(Entries) do
        local text = Entry.name;
        if (self.Config.names) then
            local _, nameText = GL.PackMule:parseNamePattern(Entry.name);
            text = nameText;
        end

        local matches = filter == "" or (text and GL.SettingsSearch:normalize(text):find(filter, 1, true));

        for _, itemID in ipairs(Entry.itemIDs or {}) do
            matches = matches or tostring(itemID):find(filter, 1, true);
        end

        if (matches) then
            table.insert(Matching, Entry);
        end
    end

    table.sort(Matching, function (a, b)
        if (a.name and b.name and a.name ~= b.name) then
            return strlower(a.name) < strlower(b.name);
        end

        if ((a.name ~= nil) ~= (b.name ~= nil)) then
            return a.name ~= nil;
        end

        return (a.itemID or 0) < (b.itemID or 0) or ((a.itemID or 0) == (b.itemID or 0) and a.key < b.key);
    end);

    return Matching, #Entries;
end

---@param Select table
---@return any
function RuleList:default(Select)
    if (type(Select.default) == "function") then
        return Select.default();
    end

    return Select.default;
end

--- Add an item, every item in the item database with the same name gets the rule too
---
---@param itemID number
---@return nil
function RuleList:addItem(itemID)
    GL:onItemLoadDo({ itemID, }, function (Details)
        local Item = Details and Details[1];
        local itemIDs = GL.ItemDataManager:itemIDsNamed(Item and Item.name);

        if (not GL:inTable(itemIDs, itemID)) then
            table.insert(itemIDs, itemID);
        end

        local needsMore = self.Config.add(itemIDs, self.New);
        self:clearFilter();

        if (needsMore) then
            self:selectItem(itemID);
        end
    end);
end

---@param itemID number
---@return nil
function RuleList:selectItem(itemID)
    for _, Entry in ipairs(self.Config.entries(self)) do
        if (GL:inTable(Entry.itemIDs, itemID)) then
            self:select(Entry);
            return;
        end
    end
end

---@return nil
function RuleList:addName()
    local pattern = GL.PackMule:namePattern(self.match, self.NameInput:getText());

    if (not pattern) then
        self.NameInput:invalid(true);
        return;
    end

    self.NameInput:invalid(false):text("");
    self.Config.add(pattern, self.New);
    self:clearFilter();
end

---@return nil
function RuleList:clearFilter()
    self.filter = "";

    if (self.Filter) then
        self.Filter:text("");
    end
end

---@param Parent table
---@return table[] Selects, left to right
function RuleList:buildSelects(Parent, onChange)
    local Style = UI:theme().Settings;
    local Selects = {};

    for _, Config in ipairs(self.Config.Selects) do
        local Select = UI.Select(Parent):width(Config.width or Style.numberWidth * 1.5):options(Config.options()):onChange(function (_, value)
            onChange(Config.key, value);
        end);

        if (Config.tooltip) then
            Select:tooltip(Config.tooltip);
        end

        Select.key = Config.key;
        Select.Config = Config;
        table.insert(Selects, Select);
    end

    return Selects;
end

---@param Row table
---@return nil
function RuleList:buildRow(Row)
    local inputHeight = UI:theme().Input.height;

    if (not self.Config.names) then
        Row.Icon = UI.ItemIcon(Row):size(inputHeight - 4, inputHeight - 4):interactive();
        Row.Icon:point("LEFT", Row, "LEFT", "md", 0);
    end

    Row.Remove = UI.Button(Row):glyph("close"):variant("ghost"):tooltip(L["Remove"]):onClick(function ()
        self.Config.remove(Row.Item);
    end);
    Row.Remove:point("RIGHT", Row, "RIGHT", "-sm", 0);

    Row.Selects = self:buildSelects(Row, function (key, value)
        self.Config.change(Row.Item, key, value);

        if (self.Config.onSelect) then
            self:select(Row.Item);
        end
    end);

    local Previous = Row.Remove;
    for index = #Row.Selects, 1, -1 do
        Row.Selects[index]:point("RIGHT", Previous, "LEFT", "-sm", 0);
        Previous = Row.Selects[index];
    end

    Row.Count = UI.Text(Row):size("sm"):color("muted");
    Row.Count:point("RIGHT", Previous, "LEFT", "-md", 0);

    Row.Name = UI.Text(Row);
    if (Row.Icon) then
        Row.Name:point("LEFT", Row.Icon, "RIGHT", "sm", 0);
    else
        Row.Name:point("LEFT", Row, "LEFT", "md", 0);
    end
    Row.Name:SetPoint("RIGHT", Row.Count, "LEFT", -UI:space("sm"), 0);
end

---@param Row table
---@param Entry table
---@return nil
function RuleList:fillRow(Row, Entry)
    local detail = self.Config.detail and self.Config.detail(Entry);

    if (self.Config.names) then
        Row.Name:text(GL.PackMule:describeNamePattern(Entry.name));
        Row.Count:text(detail or "");
    else
        Row.Icon:item(Entry.link or Entry.itemID);
        Row.Name:text(Entry.name or ("#" .. Entry.itemID));
        Row.Name:color(UI:qualityColor(Entry.quality) or "text");
        Row.Count:text(detail or (#Entry.itemIDs > 1 and L["%d items"]:format(#Entry.itemIDs)) or "");
    end

    for _, Select in ipairs(Row.Selects) do
        if (Select.Config.dynamicOptions) then
            Select:options(Select.Config.options(Entry));
        end

        Select:value(Entry.Values[Select.key]);
    end

    Row.selected = self.selectedKey ~= nil and (Entry.selectKey or Entry.key) == self.selectedKey;
end

---@param Entry table|nil
---@return nil
function RuleList:select(Entry)
    self.selectedKey = Entry and (Entry.selectKey or Entry.key);
    self.selectedItemID = Entry and Entry.itemID;

    if (self.List) then
        self.List:refresh();
    end

    self.Config.onSelect(Entry);
end

--- The selected entry as it is now, nil once it's gone
---@return table|nil
function RuleList:selected()
    if (not self.selectedKey) then
        return nil;
    end

    local Entries = self.Config.entries(self);

    for _, Entry in ipairs(Entries) do
        if ((Entry.selectKey or Entry.key) == self.selectedKey) then
            return Entry;
        end
    end

    -- It got the same values as another item with its name, they're one entry now
    for _, Entry in ipairs(Entries) do
        if (self.selectedItemID and GL:inTable(Entry.itemIDs or {}, self.selectedItemID)) then
            self.selectedKey = Entry.selectKey;
            return Entry;
        end
    end
end

---@return nil
function RuleList:refresh()
    if (self.Widget and self.Widget:IsVisible()) then
        self.Widget.refresh();
    end
end

---@param Parent table
---@param SettingRow table
---@return table
function RuleList:build(Parent, SettingRow)
    local Style = UI:theme().Settings;
    local Box = UI.Stack(Parent):gap("sm");
    self.Widget = Box;

    for _, Select in ipairs(self.Config.Selects) do
        if (self.New[Select.key] == nil) then
            self.New[Select.key] = self:default(Select);
        end
    end

    local AddRow = UI.Row(Box):gap("sm");

    for _, Select in ipairs(self:buildSelects(AddRow, function (key, value)
        self.New[key] = value;
    end)) do
        Select:value(self.New[Select.key]);
    end

    if (self.Config.names) then
        UI.Select(AddRow):width(Style.numberWidth * 1.5):options({
            { value = "exact", text = L["Is exactly"], },
            { value = "contains", text = L["Contains"], },
            { value = "starts", text = L["Starts with"], },
            { value = "ends", text = L["Ends with"], },
        }):value(self.match):onChange(function (_, match)
            self.match = match;
        end);

        self.NameInput = UI.Input(AddRow):placeholder(L["Part of an item name"]):grow():onSubmit(function ()
            self:addName();
        end);
        UI.Button(AddRow):text(L["Add"]):onClick(function ()
            self:addName();
        end);
    else
        local AddInput = UI.Input(AddRow):placeholder(L["Add an item: type its name, paste a link or shift-click it"]):grow();
        self.Picker = GL.Interface.ItemPicker:attach(AddInput, {
            autoSelect = true,
            onSelect = function (itemID)
                self:addItem(itemID);
            end,
        });
    end

    local Top = UI.Row(Box):gap("sm");
    local Count = UI.Text(Top):font("bold"):grow();
    self.Filter = UI.Input(Top):search():width(Style.controlWidth):placeholder(self.Config.names and L["Filter by name"] or L["Filter by name or ID"]):onChange(function (_, text)
        self.filter = text;
        Box.refresh();
    end);
    local ClearAll = UI.Button(Top):text(L["Clear all"]):onClick(function ()
        local question = self.Config.clearQuestion;

        GL.Interface.Dialogs.PopupDialog:open({
            question = type(question) == "function" and question() or question,
            OnYes = function ()
                self.Config.clear();
            end,
        });
    end);

    local List = UI.List(Box)
        :rowHeight(UI:theme().Input.height + UI:space("xs"))
        :maxRows(self.Config.maxRows or 10)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillRow(Row, Entry);
        end);
    self.List = List;

    if (self.Config.onSelect) then
        List:onRowClick(function (_, Entry)
            self:select(Entry);
        end);
    end

    local Empty = UI.Text(Box):size("sm"):color("muted"):fitHeight();

    if (self.Config.afterList) then
        self.Config.afterList(Box, self);
    end

    if (not self.Config.names) then
        GL.Interface.ItemPicker.acceptDrops(Box, function (itemID)
            self:addItem(itemID);
        end);
    end

    SettingsWindow.OnClosed[self.Config.id] = function ()
        if (self.Picker) then
            self.Picker:release();
            GL.Interface.ItemPicker:hideSuggestions();
        end
    end;

    function Box.refresh()
        local Entries, total = self:entries();
        local Selected = self:selected();

        Count:text(L["Your rules (%d)"]:format(total));
        ClearAll:enabled(total > 0);
        List:items(Entries);
        List:shown(#Entries > 0);

        if (#Entries > 0) then
            Empty:shown(false);
        elseif (total > 0) then
            Empty:text(self.Config.noMatchText or L["No item rules match your filter"]):shown(true);
        else
            Empty:text(self.Config.emptyText or L["No item rules yet. Drop an item here or add one above."]):shown(true);
        end

        if (self.Config.onSelect) then
            self.Config.onSelect(Selected);
        end
    end

    SettingRow.fill = Box.refresh;

    return Box;
end

--[[ ITEM CHECKER ]]

--- "What happens to this item?": pick or drop an item, explain(Details) returns the lines that answer it
---
---@param Parent table
---@param SettingRow table
---@param Config table { id, explain = function (Details) return string[] end, }
---@return table
function RuleList.checker(Parent, SettingRow, Config)
    local inputHeight = UI:theme().Input.height;
    local Box = UI.Stack(Parent):gap("sm");
    local Top = UI.Row(Box):gap("sm");
    local Icon = UI.ItemIcon(Top):size(inputHeight, inputHeight):interactive();
    local Input = UI.Input(Top):placeholder(L["Check an item: type its name, paste a link or drop it here"]):grow();
    local Result = UI.Text(Box):wrap(true):fitHeight();
    local itemID;

    local function show()
        Icon:shown(itemID ~= nil);
        Result:shown(itemID ~= nil);

        if (not itemID) then
            return;
        end

        local checking = itemID;
        GL:onItemLoadDo(checking, function (Details)
            if (checking ~= itemID or not Details) then
                return;
            end

            Icon:item(Details.link);
            Result:text(table.concat(Config.explain(Details), "\n"));
        end);
    end

    local function check(id)
        itemID = tonumber(id);
        show();
    end

    local Picker = GL.Interface.ItemPicker:attach(Input, {
        autoSelect = true,
        onSelect = check,
    });

    GL.Interface.ItemPicker.acceptDrops(Box, check);

    SettingsWindow.OnClosed[Config.id] = function ()
        Picker:release();
        GL.Interface.ItemPicker:hideSuggestions();
    end;

    SettingRow.fill = show;

    return Box;
end

--[[ SPECIFIC PLAYERS ]]

--- Names as players type them, "Me" and "Disenchanter" stand for SELF and DE
---
---@param Names table
---@return string
local function namesText(Names)
    local Shown = {};

    for _, name in ipairs(Names) do
        table.insert(Shown, (name == GL.PackMule.SELF and L["Me"]) or (name == GL.PackMule.DE and L["Disenchanter"]) or name);
    end

    return table.concat(Shown, ", ");
end

---@param text string
---@return table
local function parseNames(text)
    local PackMule = GL.PackMule;
    local Names = {};

    for _, part in ipairs(GL:explode(text or "", ",")) do
        local name = strtrim((part:gsub("!", "")));
        local placeholder = PackMule:placeholder(name);

        if (GL:iEquals(name, L["Me"]) or placeholder == PackMule.SELF) then
            name = PackMule.SELF;
        elseif (GL:iEquals(name, L["Disenchanter"]) or placeholder == PackMule.DE) then
            name = PackMule.DE;
        end

        if (name ~= "") then
            table.insert(Names, name);
        end
    end

    return Names;
end

--- Player names and how one of them is picked
---
---@param Parent table
---@param onSave function (target) A PackMule target, nil without names
---@return table { Row, setTarget = function (target), focus = function (), isTyping = function (), save = function (), }
function RuleList.players(Parent, onSave)
    local Players = { Row = UI.Row(Parent):gap("sm"), };

    local Names = UI.Input(Players.Row):placeholder(L["Player names, separated by commas. Me and Disenchanter work too"]):grow();
    Names.EditBox:SetMaxLetters(0); -- Room for a long list, names can have a realm
    local Mode = UI.Select(Players.Row):width(UI:theme().Settings.controlWidth):options({
        { value = "first", text = L["First one available"], },
        { value = "random", text = L["Random one"], },
    }):value("first"):tooltip(L["First one available: the first player in the list who's in the group gets it. Random one: a random player from the list who's in the group gets it"]);

    local function save()
        onSave(GL.PackMule:playersTarget(parseNames(Names:getText()), Mode:getValue()));
    end

    Names:onBlur(save):onSubmit(function ()
        Names:clearFocus();
    end);
    Mode:onChange(save);

    ---@param target string|nil Nothing to empty the names
    function Players.setTarget(target)
        local List, mode = GL.PackMule:targetPlayers(target);

        Names:text(namesText(List));

        if (#List > 0) then
            Mode:value(mode);
        end
    end

    function Players.focus()
        Names:focus();
    end

    ---@return boolean
    function Players.isTyping()
        return Names.hasFocus == true;
    end

    --- Save names that are still being typed
    function Players.save()
        if (Players.isTyping()) then
            Names:clearFocus();
        end
    end

    return Players;
end

--[[ SELECTED RULE ]]

--- Below a rule list: who gets the selected rule's items, only shown when the rule needs more than its dropdown
---
---@param build function (Panel, Line, selected) Adds the widgets, selected() is the selected entry. Returns
---     { refresh = function (Entry, isNew) return needsPanel end, save = function () end, }
---@return table Config fields for RuleList.new: afterList and onSelect
function RuleList.selectedRule(build)
    local Editor, Selected, Panel, Title;

    return {
        afterList = function (Box)
            Panel = UI.Stack(Box):gap("xs");
            local Line = UI.Row(Panel):gap("sm");
            Title = UI.Text(Line):font("bold"):grow();

            Editor = build(Panel, Line, function ()
                return Selected;
            end);
            Panel:shown(false);
        end,
        onSelect = function (Entry)
            local isNew = not (Selected and Entry and (Selected.selectKey or Selected.key) == (Entry.selectKey or Entry.key));

            if (not Panel or not Entry) then
                Selected = Entry;

                if (Panel) then
                    Panel:shown(false);
                end

                return;
            end

            -- Names that are still being typed belong to the rule that was selected before
            if (isNew) then
                Editor.save();
            end

            Selected = Entry;
            Title:text(L["Who gets %s"]:format(Entry.itemID and (Entry.name or ("#" .. Entry.itemID)) or GL.PackMule:describeNamePattern(Entry.name)));

            -- Shown first, a hidden input can't take the keyboard
            Panel:shown(true);
            Panel:shown(Editor.refresh(Entry, isNew) and true or false);
        end,
    };
end

--[[ PROFILES ]]

--- Rule profiles are shared by every settings profile, say so where it matters
---
---@param question string
---@return string
function RuleList.sharedWarning(question)
    if (#GL.Settings:profiles() < 2) then
        return question;
    end

    return ("%s %s"):format(question, L["This changes it in every settings profile"]);
end

--- Pick, create, copy, rename and delete the rule profiles of a GL.Profiles namespace
---
---@param Parent table
---@param SettingRow table
---@param namespace string
---@return table
function RuleList.profile(Parent, SettingRow, namespace)
    local Profiles = GL.Profiles;
    local Style = UI:theme().Settings;

    local Select = UI.Select(SettingRow.Line):width(Style.controlWidth):onChange(function (_, profileID)
        Profiles:setActiveProfile(namespace, profileID);
    end);

    local Buttons = UI.Row(Parent):gap("sm");

    UI.Button(Buttons):text(L["New"]):tooltip(L["Create profile"]):onClick(function ()
        SettingsWindow:askProfileName(L["Profile name"], "", function (name)
            return Profiles:createProfile(namespace, name, {});
        end);
    end);

    UI.Button(Buttons):text(L["Copy"]):tooltip(L["Copy profile"]):onClick(function ()
        local Active = Profiles:getActiveProfile(namespace);

        if (Active) then
            SettingsWindow:askProfileName(L["Copy profile"], ("%s %s"):format(Active.name, L["(copy)"]), function (name)
                return Profiles:copyProfile(namespace, Profiles:getActiveProfileID(namespace), name);
            end);
        end
    end);

    UI.Button(Buttons):text(L["Rename"]):tooltip(L["Rename profile"]):onClick(function ()
        local Active = Profiles:getActiveProfile(namespace);

        if (Active) then
            SettingsWindow:askProfileName(L["Rename profile"], Active.name, function (name)
                return Profiles:renameProfile(namespace, Profiles:getActiveProfileID(namespace), name);
            end);
        end
    end);

    local Delete = UI.Button(Buttons):text(L["Delete"]):tooltip(L["Delete profile"]):onClick(function ()
        local id, Active = Profiles:getActiveProfileID(namespace), Profiles:getActiveProfile(namespace);

        if (Active) then
            GL.Interface.Dialogs.PopupDialog:open({
                question = RuleList.sharedWarning(L["Delete profile \"%s\"?"]:format(Active.name)),
                OnYes = function ()
                    Profiles:deleteProfile(namespace, id);
                end,
            });
        end
    end);

    SettingRow.fill = function ()
        local Options = {};

        for id, Profile in pairs(Profiles:getProfiles(namespace)) do
            table.insert(Options, { value = id, text = Profile.name or id, });
        end

        table.sort(Options, function (a, b)
            return strlower(a.text) < strlower(b.text);
        end);

        local Active = Profiles:getActiveProfile(namespace);
        Select:options(Options):value(Profiles:getActiveProfileID(namespace));
        Delete:enabled(Active ~= nil and #Options > 1 and not GL:iEquals(Active.name, L["Default"]));
    end;

    return Buttons;
end
