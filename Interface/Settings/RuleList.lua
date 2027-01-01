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
        add = function (value, Values) end,  -- value is a list of item IDs or a name pattern, return true to select a new rule that needs more
        change = function (Entry, key, value) end, -- Return true when the rule needs more, false when it no longer does
        rename = function (Entry, pattern) end, -- names only: return false when another rule has that name. selectKey (or key) is the name in lower case
        remove = function (Entry) end,
        clear = function () end,
        clearQuestion = L["..."], noMatchText = L["..."],
        onSelect = function (Entry, needsMore) end, -- Optional, clicking a row selects it. needsMore is what add or change returned
        pending = function (Entry) return value end, -- Optional, what the dropdown shows while the rule needs more
        typed = function () return text end, -- Optional, replaces the selected rule's detail while its players are typed
        afterList = function (Box, RuleList) end, -- Optional, add widgets below the list
        editor = function (Panel, RuleList) end, -- Optional, widgets for the selected rule, shown right under its row
        detail = function (Entry) return text end, -- Optional, muted text next to the dropdowns
    });

    RuleList.selectedRule(build) returns the onSelect, typed and editor that show an editor for the selected rule.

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
---@return table[], number, table[] Entries matching the filter, total number of rules, every entry
function RuleList:entries()
    local Entries = self.Config.entries(self);
    local filter = strtrim(self.filter or "");

    -- Spaces at the start or end of a name rule matter, so you can look for them too
    if (self.Config.names and filter ~= "") then
        filter = self.filter:gsub("%s%s+", " ");
    end

    filter = GL.SettingsSearch:normalize(filter);
    local Matching = {};
    local LootTables = GL.LootTables;
    local byInstance = filter ~= "" and LootTables and LootTables:hasLoot();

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

        -- The instance its items drop in, by its translated or English name
        local Instance = not matches and byInstance and self:instanceOf(Entry);
        if (Instance) then
            matches = GL.SettingsSearch:normalize(LootTables:instanceName(Instance)):find(filter, 1, true)
                or GL.SettingsSearch:normalize(Instance.name):find(filter, 1, true);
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

    return Matching, #Entries, Entries;
end

---@return string
function RuleList:filterPlaceholder()
    local byInstance = GL.LootTables and GL.LootTables:hasLoot();

    if (self.Config.names) then
        return byInstance and L["Filter by name or instance"] or L["Filter by name"];
    end

    return byInstance and L["Filter by name, ID or instance"] or L["Filter by name or ID"];
end

--- The curated instance a rule's items drop in, nil when they drop in several or aren't curated
---
---@param Entry table
---@return table|nil
function RuleList:instanceOf(Entry)
    local LootTables = GL.LootTables;

    if (not self.Config.names) then
        -- Items sharing the name that aren't curated, like other difficulties, don't count
        local Found;
        for _, itemID in ipairs(Entry.itemIDs or { Entry.itemID, }) do
            local Instance = LootTables:instanceOf(itemID);

            if (Instance == nil and LootTables:isCurated(itemID)) then
                return nil;
            end

            if (Instance) then
                if (Found and Found ~= Instance) then
                    return nil;
                end

                Found = Instance;
            end
        end

        return Found;
    end

    -- Names only match once the curated names loaded, so the cache starts over then
    local isLoaded = LootTables:isLoaded();
    if (self.InstanceCacheLoaded ~= isLoaded) then
        self.InstanceCacheLoaded = isLoaded;
        self.InstanceByName = {};
    end

    local pattern = Entry.name;
    local Cached = self.InstanceByName[pattern];
    if (Cached ~= nil) then
        return Cached or nil;
    end

    local Found;
    for itemID, itemName in pairs(LootTables:names()) do
        if (GL.PackMule:lootMatchesSpecificRule(itemName, pattern)) then
            local Instance = LootTables:instanceOf(itemID);

            if (not Instance or (Found and Found ~= Instance)) then
                Found = false;
                break;
            end

            Found = Instance;
        end
    end

    self.InstanceByName[pattern] = Found or false;

    return Found or nil;
end

--- Headings per instance with 2 rules or more, everything else under Other. No headings when no instance has 2.
--- Rules are grouped by what they are, the filter only hides them
---
---@param Matching table[] Entries matching the filter
---@param All table[] Every entry
---@return table[]
function RuleList:grouped(Matching, All)
    local LootTables = GL.LootTables;
    if (not LootTables or not LootTables:hasLoot()) then
        return Matching;
    end

    -- Name rules only find their instance once the curated names loaded
    if (self.Config.names and not LootTables:isLoaded() and not self.awaitingNames) then
        self.awaitingNames = true;
        LootTables:whenLoaded(function ()
            self.awaitingNames = false;
            self:refresh();
        end);
    end

    -- Rules, not rows: an Auto roll item with different actions per loot method shows as two
    local InstanceOf, Counts, rules = {}, {}, 0;
    for _, Entry in ipairs(All) do
        local key = Entry.selectKey or Entry.key;

        if (InstanceOf[key] == nil) then
            local Instance = self:instanceOf(Entry);

            rules = rules + 1;
            InstanceOf[key] = Instance or false;
            if (Instance) then
                Counts[Instance] = (Counts[Instance] or 0) + 1;
            end
        end
    end

    local Groups, Other, grouped = {}, {}, 0;
    for Instance, count in pairs(Counts) do
        if (count >= 2) then
            Groups[Instance] = {};
            grouped = grouped + count;
        end
    end

    if (grouped == 0) then
        return Matching;
    end

    for _, Entry in ipairs(Matching) do
        local Group = Groups[InstanceOf[Entry.selectKey or Entry.key]];
        table.insert(Group or Other, Entry);
    end

    local Shown = {};
    local function add(key, label, count, Entries, icon)
        if (#Entries == 0) then
            return;
        end

        table.insert(Shown, { isHeading = true, key = key, label = label, count = count, icon = icon, isFirst = #Shown == 0, });
        for _, Entry in ipairs(Entries) do
            table.insert(Shown, Entry);
        end
    end

    for index, Instance in ipairs(LootTables:instances()) do
        if (Groups[Instance]) then
            add("heading:" .. index, LootTables:instanceName(Instance), Counts[Instance], Groups[Instance], Instance.icon);
        end
    end
    add("heading:other", L["Other"], rules - grouped, Other);

    return Shown;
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
            self:selectAdded(itemID);
        end
    end);
end

--- Select a rule that was just added and needs more, like player names
---
---@param value number|string Item ID or name pattern
---@return nil
function RuleList:selectAdded(value)
    for _, Entry in ipairs(self.Config.entries(self)) do
        if (GL:inTable(Entry.itemIDs or {}, value)
            or (self.Config.names and GL.PackMule:isSamePattern(Entry.name, value))
        ) then
            self:select(Entry, true);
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
    local needsMore = self.Config.add(pattern, self.New);
    self:clearFilter();

    if (needsMore) then
        self:selectAdded(pattern);
    end
end

---@return nil
function RuleList:clearFilter()
    local wasFiltered = (self.filter or "") ~= "";
    self.filter = "";

    if (self.Filter) then
        self.Filter:text("");
    end

    -- The text doesn't run the filter's onChange, a rule that's selected next has to be in the list
    if (wasFiltered) then
        self:refresh();
    end
end

--- How a name rule compares its text with an item's name
---
---@param Parent table
---@return table
local function matchSelect(Parent)
    return UI.Select(Parent):width(UI:theme().Settings.numberWidth * 1.5):options({
        { value = "exact", text = L["Is exactly"], },
        { value = "contains", text = L["Contains"], },
        { value = "starts", text = L["Starts with"], },
        { value = "ends", text = L["Ends with"], },
    });
end

--- Under the selected name rule: its name
---
---@param Panel table
---@return nil
function RuleList:buildNameEditor(Panel)
    local Line = UI.Row(Panel):gap("sm"):shown(false);
    UI.Text(Line):text(L["Name"]):font("bold");

    -- The list shows what's typed, afterwards it shows what's saved
    local function save()
        self:saveName();
        self.List:refresh();
    end

    local Match = matchSelect(Line):onChange(save);
    local Input = UI.Input(Line):grow():blurOnClickAway(Match, self.List):onBlur(save);
    Input:onChange(function ()
        Input:invalid(false);
        self.List:refresh();
    end):onSubmit(function ()
        Input:clearFocus();
    end);

    self.NameEditor = { Line = Line, Match = Match, Input = Input, };
end

--- Show the name of the selected rule, what's being typed for it stays
---
---@param Entry table|nil
---@return nil
function RuleList:showName(Entry)
    local Editor = self.NameEditor;
    if (not Editor) then
        return;
    end

    local isSame = Entry and Editor.Entry and (Entry.selectKey or Entry.key) == (Editor.Entry.selectKey or Editor.Entry.key);

    -- Set first: hiding the box saves it, a removed rule shouldn't come back
    Editor.Entry = Entry;
    Editor.Line:shown(Entry ~= nil);

    if (Entry and not (isSame and (Editor.Input.hasFocus or Editor.Input.isInvalid))) then
        local match, text = GL.PackMule:parseNamePattern(Entry.name);

        Editor.Match:value(match);
        Editor.Input:invalid(false):text(text);
    end
end

--- The name that's being typed for the selected rule
---
---@return string|nil
function RuleList:typedName()
    local Editor = self.NameEditor;

    if (Editor and Editor.Input.hasFocus and not Editor.Input.isInvalid) then
        return GL.PackMule:namePattern(Editor.Match:getValue(), Editor.Input:getText());
    end
end

---@return nil
function RuleList:saveName()
    local Editor = self.NameEditor;
    local Entry = Editor.Entry;

    if (not Entry) then
        return;
    end

    local pattern = GL.PackMule:namePattern(Editor.Match:getValue(), Editor.Input:getText());
    Editor.Input:invalid(false);

    -- Nothing changed, nothing left or an item instead of a name (that would become an item rule): put the name back
    if (not pattern or pattern == Entry.name or GL.PackMule:ruleItemID({ item = pattern, })) then
        self:showName(Entry);
        return;
    end

    -- Set first: renaming refreshes the list, it's still the same rule
    local key = Entry.selectKey or Entry.key;
    Entry.selectKey = strlower(pattern);
    self.selectedKey = Entry.selectKey;

    if (not self.Config.rename(Entry, pattern)) then
        Entry.selectKey, self.selectedKey = key, key;
        Editor.Input:invalid(true);
        GL:warning(L["There's already a rule for this name"]);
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
    Row.iconSize = inputHeight - 4;

    if (not self.Config.names) then
        Row.Icon = UI.ItemIcon(Row):size(inputHeight - 4, inputHeight - 4):interactive();
        Row.Icon:point("LEFT", Row, "LEFT", "md", 0);
    end

    Row.Remove = UI.Button(Row):glyph("close"):variant("ghost"):tooltip(L["Remove"]):onClick(function ()
        self.Config.remove(Row.Item);
    end);
    Row.Remove:point("RIGHT", Row, "RIGHT", "-sm", 0);

    Row.Selects = self:buildSelects(Row, function (key, value)
        local Entry = Row.Item;
        local needsMore = self.Config.change(Entry, key, value);

        -- Look it up again: it has other values now, and the row can show another rule when two became one
        if (self:canSelect()) then
            self:select(self:find(Entry.selectKey or Entry.key, Entry.itemID), needsMore);
        end
    end);

    local Previous = Row.Remove;
    for index = #Row.Selects, 1, -1 do
        Row.Selects[index]:point("RIGHT", Previous, "LEFT", "-sm", 0);
        Previous = Row.Selects[index];
    end

    Row.Count = UI.Text(Row):size("sm"):color("muted");
    Row.CountAnchor = Previous;
    Row.Count:point("RIGHT", Previous, "LEFT", "-md", 0);

    Row.Name = UI.Text(Row);
    if (Row.Icon) then
        Row.Name:point("LEFT", Row.Icon, "RIGHT", "sm", 0);
    else
        Row.Name:point("LEFT", Row, "LEFT", "md", 0);
    end
    Row.Name:SetPoint("RIGHT", Row.Count, "LEFT", -UI:space("sm"), 0);
end

--- Headings can't be hovered, clicked or removed. The editor's row only holds the editor
---
---@param Row table
---@param Entry table
---@return nil
function RuleList:showHeading(Row, Entry)
    local isHeading = Entry.isHeading == true;
    local isRule = not isHeading and not Entry.isEditor;
    local icon = isHeading and Entry.icon or nil;

    Row:EnableMouse(isRule);
    Row.Remove:shown(isRule);
    Row.Name:shown(not Entry.isEditor);
    Row.Count:shown(not Entry.isEditor);
    Row.Name:font(isHeading and "bold" or "regular");

    if (icon and not Row.HeadingIcon) then
        Row.HeadingIcon = UI.ItemIcon(Row):size(Row.iconSize, Row.iconSize):point("LEFT", Row, "LEFT", "md", 0);
    end

    if (Row.HeadingIcon) then
        Row.HeadingIcon:shown(icon ~= nil);
        if (icon) then
            Row.HeadingIcon:texture(icon);
        end
    end

    if (isHeading and not Entry.isFirst and not Row.HeadingLine) then
        Row.HeadingLine = Row:CreateTexture(nil, "ARTWORK");
        Row.HeadingLine:SetHeight(1);
        Row.HeadingLine:SetPoint("TOPLEFT", Row, "TOPLEFT", UI:space("md"), -1);
        Row.HeadingLine:SetPoint("TOPRIGHT", Row, "TOPRIGHT", -UI:space("md"), -1);
    end

    if (Row.HeadingLine) then
        Row.HeadingLine:SetShown(isHeading and not Entry.isFirst);
        Row.HeadingLine:SetColorTexture(unpack(UI:theme().color.divider));
    end

    if (Row.Icon) then
        Row.Icon:shown(isRule);
    end

    local Left = (icon and Row.HeadingIcon) or (not isHeading and Row.Icon) or nil;
    Row.Name:ClearAllPoints();
    if (Left) then
        Row.Name:point("LEFT", Left, "RIGHT", "sm", 0);
    else
        Row.Name:point("LEFT", Row, "LEFT", "md", 0);
    end

    -- A heading's count follows its name, a rule's sits next to its dropdowns
    Row.Count:ClearAllPoints();
    if (isHeading) then
        Row.Count:point("LEFT", Row.Name, "RIGHT", "sm", 0);
    else
        Row.Count:point("RIGHT", Row.CountAnchor, "LEFT", "-md", 0);
        Row.Name:SetPoint("RIGHT", Row.Count, "LEFT", -UI:space("sm"), 0);
    end

    for _, Select in ipairs(Row.Selects) do
        Select:shown(isRule);
    end

    if (not isRule) then
        Row.isHovered = false;
        Row.selected = false;
    end
end

---@param Row table
---@param Entry table
---@return nil
function RuleList:fillRow(Row, Entry)
    self:showHeading(Row, Entry);

    -- Rows are reused while scrolling, the editor only stays in its own
    local Editor = self.Editor;
    if (Entry.isEditor) then
        self.editorRow = Row;
        Editor:SetParent(Row);
        Editor:SetFrameLevel(Row:GetFrameLevel() + 2);
        Editor:ClearAllPoints();
        Editor:SetPoint("TOPLEFT", Row, "TOPLEFT", 0, 0);
        Editor:Show();
        self:fitEditor();
        return;
    elseif (Editor and Editor:GetParent() == Row) then
        -- Hiding it while it moves to a row further down would take the keyboard away from what's typed
        Editor:SetParent(self.List);
        Editor:SetShown(self:editorIndex() ~= nil and self.List:isItemShown(self:editorIndex()));
    end

    if (Entry.isHeading) then
        Row.Name:text(Entry.label):color("text");
        Row.Count:text(Entry.count == 1 and L["1 rule"] or L["%d rules"]:format(Entry.count));
        return;
    end

    Row.selected = self.selectedKey ~= nil and (Entry.selectKey or Entry.key) == self.selectedKey;

    local typed = Row.selected and self.Config.typed and self.Config.typed();
    local detail = typed or (self.Config.detail and self.Config.detail(Entry));
    local pending = self.Config.pending and self.Config.pending(Entry);

    if (self.Config.names) then
        Row.Name:text(GL.PackMule:describeNamePattern(Row.selected and self:typedName() or Entry.name));
        Row.Count:text(detail or "");
    else
        -- The game knows every item right away, only the name has to load
        local exists = Entry.name or select(2, GL.GetItemInfoInstant(Entry.itemID));

        Row.Icon:item(Entry.link or Entry.itemID);
        Row.Name:text(Entry.name or (exists and ("#" .. Entry.itemID) or L["Unknown item ID: %s"]:format(Entry.itemID)));
        Row.Name:color(exists and (UI:qualityColor(Entry.quality) or "text") or "danger");
        Row.Count:text(detail or (#Entry.itemIDs > 1 and L["%d items"]:format(#Entry.itemIDs)) or "");
    end

    for _, Select in ipairs(Row.Selects) do
        if (Select.Config.dynamicOptions) then
            Select:options(Select.Config.options(Entry));
        end

        Select:value(pending or Entry.Values[Select.key]);
    end
end

--- Whether a selected rule has something to edit under it
---@return boolean
function RuleList:canSelect()
    return (self.Config.onSelect or self.Config.rename) ~= nil;
end

---@param Entry table|nil
---@param needsMore? boolean What add or change returned
---@return nil
function RuleList:select(Entry, needsMore)
    local key = Entry and (Entry.selectKey or Entry.key);

    -- A name that's still being typed belongs to the rule that was selected before
    if (self.NameEditor and self.NameEditor.Input.hasFocus and key ~= self.selectedKey) then
        self.NameEditor.Input:clearFocus();
    end

    self.selectedKey = key;
    self.selectedItemID = Entry and Entry.itemID;

    -- Shown first, a hidden input can't take the keyboard. The list puts it under the rule afterwards
    if (Entry and self.Editor) then
        self.List:shown(true);
        self.Editor:SetParent(self.List);
        self.Editor:Show();
    end

    self:showSelected(Entry, needsMore);

    -- Last, the dropdowns show what the editor is waiting for
    if (self.List) then
        self:showItems();
        self:revealEditor();
    end
end

--- Whether the selected rule has anything to edit right now
---@return boolean
function RuleList:editorHasContent()
    for _, Child in ipairs(self.Editor and self.Editor.Children or {}) do
        if (Child:IsShown()) then
            return true;
        end
    end

    return false;
end

--- The list's rows with the editor right under the selected rule
---
---@param Items table[]
---@return table[]
function RuleList:withEditor(Items)
    if (not self.selectedKey or not self:editorHasContent()) then
        return Items;
    end

    local Shown, isPlaced = {}, false;
    for _, Entry in ipairs(Items) do
        table.insert(Shown, Entry);

        if (not isPlaced and not Entry.isHeading and (Entry.selectKey or Entry.key) == self.selectedKey) then
            table.insert(Shown, { isEditor = true, key = "editor", });
            isPlaced = true;
        end
    end

    return Shown;
end

--- Fill the list, the editor hides when its row isn't there or scrolled away
---@return nil
function RuleList:showItems()
    self.editorRow = nil;
    self.List:items(self:withEditor(self.Items or {}));

    if (self.Editor and not self.editorRow) then
        self.Editor:Hide();
    end
end

--- Where the editor is in the list, nil when it isn't
---@return number|nil
function RuleList:editorIndex()
    for index, Entry in ipairs(self.List.Items or {}) do
        if (Entry.isEditor) then
            return index;
        end
    end
end

--- Scroll the editor of a rule that was just selected into view
---@return nil
function RuleList:revealEditor()
    local index = self:editorIndex();

    if (index) then
        self.List:reveal(index);
    end
end

--- The editor is as wide as the rows, wrapping text needs that for its height
---@return nil
function RuleList:fitEditor()
    local width = math.floor(self.List:GetWidth() - 1 - self.List:rowInset());

    if (width > 0 and width ~= self.Editor.fixedWidth) then
        self.Editor.fixedWidth = width;
        self.Editor:invalidate();
    end
end

---@param Entry table|nil
---@param needsMore? boolean
---@return nil
function RuleList:showSelected(Entry, needsMore)
    self:showName(Entry);

    if (self.Config.onSelect) then
        self.Config.onSelect(Entry, needsMore);
    end
end

--- An entry as it is now, nil once it's gone
---
---@param key string Its selectKey or key
---@param itemID? number
---@return table|nil
function RuleList:find(key, itemID)
    local Entries = self.Config.entries(self);

    for _, Entry in ipairs(Entries) do
        if ((Entry.selectKey or Entry.key) == key) then
            return Entry;
        end
    end

    -- It got the same values as another item with its name, they're one entry now
    for _, Entry in ipairs(Entries) do
        if (itemID and GL:inTable(Entry.itemIDs or {}, itemID)) then
            return Entry;
        end
    end
end

--- The selected entry as it is now, nil once it's gone
---@return table|nil
function RuleList:selected()
    local Entry = self.selectedKey and self:find(self.selectedKey, self.selectedItemID) or nil;

    if (Entry) then
        self.selectedKey = Entry.selectKey or Entry.key;
    end

    return Entry;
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
        matchSelect(AddRow):value(self.match):onChange(function (_, match)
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
    self.Filter = UI.Input(Top):search():placeholder(self:filterPlaceholder()):onChange(function (_, text)
        self.filter = text;
        Box.refresh();
    end);
    self.Filter:width(math.max(Style.controlWidth, self.Filter:placeholderWidth()));
    UI.Button(Top):text(L["Clear all"]):onClick(function ()
        local question = self.Config.clearQuestion;

        GL.Interface.Dialogs.PopupDialog:open({
            question = type(question) == "function" and question() or question,
            OnYes = function ()
                self.Config.clear();
            end,
        });
    end);

    local rowHeight = UI:theme().Input.height + UI:space("xs");
    local List = UI.List(Box)
        :rowHeight(rowHeight)
        :rowHeightFor(function (Entry)
            if (Entry.isEditor) then
                return self.editorHeight or rowHeight;
            end

            -- Room above and below headings, so their icon doesn't run into the rules
            return Entry.isHeading and rowHeight + UI:space("lg") or nil;
        end)
        :maxRows(self.Config.maxRows or 10)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillRow(Row, Entry);
        end);
    self.List = List;

    if (self:canSelect()) then
        List:onRowClick(function (_, Entry)
            if (not Entry.isHeading) then
                self:select(Entry);
            end
        end);
    end

    -- The selected rule's editor, the list shows it as a row right under the rule
    if (self.Config.rename or self.Config.editor) then
        local Editor = UI.Stack(List):gap("xs"):padding("xs", "md", "sm");
        Editor:Hide();
        self.Editor = Editor;

        Editor:onLayout(function (_, _, height)
            if (height ~= self.editorHeight) then
                self.editorHeight = height;
                List:refresh();
            end
        end);
        List:HookScript("OnSizeChanged", function ()
            self:fitEditor();
        end);

        -- A box that scrolls away or closes can't keep the keyboard, leaving it saves what's typed
        Editor:HookScript("OnHide", function ()
            local Focused = _G.GetCurrentKeyBoardFocus and _G.GetCurrentKeyBoardFocus();
            local Frame = Focused;

            while (Frame) do
                if (Frame == Editor) then
                    Focused:ClearFocus();
                    return;
                end

                Frame = Frame:GetParent();
            end
        end);

        if (self.Config.rename) then
            List:rowTooltip(function (Row)
                UI:showTooltip(Row, L["Click to change this rule"]);
            end);
            self:buildNameEditor(Editor);
        end

        if (self.Config.editor) then
            self.Config.editor(Editor, self);
        end
    end

    local NoMatch = UI.Text(Box):text(self.Config.noMatchText or L["No item rules match your filter"]):size("sm"):color("muted"):fitHeight();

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
        local Entries, total, All = self:entries();
        local Selected = self:selected();

        Top:shown(total > 0);
        Count:text(L["Your rules (%d)"]:format(total));
        List:shown(#Entries > 0);
        NoMatch:shown(total > 0 and #Entries == 0);

        self:showSelected(Selected);
        self.Items = self:grouped(Entries, All);
        self:showItems();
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

--- Names as players type them, ME and DISENCHANTER stand for SELF and DE
---
---@param Names table
---@return string
local function namesText(Names)
    local Shown = {};

    for _, name in ipairs(Names) do
        table.insert(Shown, GL.PackMule:playerLabel(name));
    end

    return table.concat(Shown, ", ");
end

---@param text string
---@param asTyped? boolean Only for showing them, "De" can still become "Dennis"
---@return table
local function parseNames(text, asTyped)
    local Names = {};

    for _, part in ipairs(GL:explode(text or "", ",")) do
        local name = GL.PackMule:typedName(strtrim((part:gsub("!", ""))));
        local placeholder = GL.PackMule:placeholder(name);

        -- A player called De or Random: saved rules are read in any case, the realm makes it a name
        if (placeholder and name ~= placeholder and not asTyped) then
            name = GL:addRealm(name);
        end

        if (name ~= "") then
            table.insert(Names, name);
        end
    end

    return Names;
end

--- The classes this client has, in the player's language and their class colors
---
---@return table
local function classOptions()
    local Options = {};

    for _, class in ipairs(GL.PackMule:classes()) do
        local name = GL.PackMule:className(class);

        table.insert(Options, {
            value = class,
            text = ("|c%s%s|r"):format(UI:hex(UI:classColor(class)), name),
            name = name,
        });
    end

    table.sort(Options, function (a, b)
        return a.name < b.name;
    end);

    return Options;
end

--- Player names and how one of them is picked
---
---@param Parent table
---@param onSave function (target) A PackMule target, nil without names
---@param List? table The UI.List with the rule they're for, it shows what's typed and saves it when another rule is clicked
---@return table { Row, setTarget = function (target), focus = function (), isTyping = function (), typed = function (), save = function (), }
function RuleList.players(Parent, onSave, List)
    local Players = { Row = UI.Stack(Parent):gap("xs"), };
    local Line = UI.Row(Players.Row):gap("sm");

    -- Not a placeholder, you need it most while typing
    local Hint = UI.Text(Players.Row):size("sm"):color("muted"):fitHeight();
    local applyStyle = Hint.applyStyle;
    Hint.applyStyle = function (Text, Theme)
        local function word(name)
            return ("|c%s%s|r"):format(UI:hex(UI:color("accent")), GL.PackMule:playerLabel(name));
        end

        applyStyle(Text, Theme);
        Text:text(L["Player names or classes like %s, separated by commas. %s is you, %s is your disenchanter"]:format(
            word("HUNTER"),
            word(GL.PackMule.SELF),
            word(GL.PackMule.DE)
        ));
    end;
    Hint:restyle();

    -- The names get the full width, the dropdowns go below them
    local Names = UI.Input(Players.Row):blurOnClickAway(List);
    Players.Row:add(Names, 1);
    Names.EditBox:SetMaxLetters(0); -- Room for a long list, names can have a realm
    local Mode = UI.Select(Line):width(UI:theme().Settings.controlWidth):options({
        { value = "first", text = L["First one available"], },
        { value = "random", text = L["Random one"], },
    }):value("first"):tooltip(L["First one available: the first player in the list who's in the group gets it. Random one: a random player from the list who's in the group gets it"]);

    local Classes = UI.Select(Line):width(UI:theme().Settings.controlWidth):multiple(L["Classes"])
        :tooltip(L["Adds classes to the list. A class takes one spot in it: a random player of that class who's in the group gets it"]);
    Line:add(Classes, 1);

    -- Class colors follow the theme
    local applySelectStyle = Classes.applyStyle;
    Classes.applyStyle = function (Select, Theme)
        applySelectStyle(Select, Theme);
        Select:options(classOptions());
    end;
    Classes:restyle();

    local function save()
        onSave(GL.PackMule:playersTarget(parseNames(Names:getText()), Mode:getValue()));
    end

    local function refreshList()
        if (List) then
            List:refresh();
        end
    end

    --- Tick the classes that are in the names
    local function showClasses()
        local Picked = {};

        for _, name in ipairs(parseNames(Names:getText(), true)) do
            local class = GL.PackMule:classToken(name);

            if (class) then
                Picked[class] = true;
            end
        end

        Classes:value(Picked);
    end

    Names:onChange(function ()
        showClasses();
        refreshList();
    end):onBlur(function ()
        save();
        refreshList();
    end):onSubmit(function ()
        Names:clearFocus();
    end);
    Mode:onChange(save);

    -- Picked classes join the end of the list, unticked ones leave it
    Classes:onChange(function (_, Picked)
        local Kept, Listed = {}, {};

        for _, name in ipairs(parseNames(Names:getText())) do
            local class = GL.PackMule:classToken(name);

            if (not class or Picked[class]) then
                table.insert(Kept, name);
                Listed[name] = true;
            end
        end

        for _, Option in ipairs(Classes.Options) do
            if (Picked[Option.value] and not Listed[Option.value]) then
                table.insert(Kept, Option.value);
            end
        end

        Names:text(namesText(Kept));
        save();
        refreshList();
    end);

    ---@param target string|nil Nothing to empty the names
    function Players.setTarget(target)
        local Saved, mode = GL.PackMule:targetPlayers(target);

        Names:text(namesText(Saved));
        showClasses();

        if (#Saved > 0) then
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

    --- Who gets it according to what's being typed, for people
    ---
    ---@return string|nil
    function Players.typed()
        local Typed = Players.isTyping() and parseNames(Names:getText(), true) or {};

        return #Typed > 0 and GL.PackMule:describePlayers(Typed, Mode:getValue()) or nil;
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

--- Under the selected rule: who gets its items, only shown when the rule needs more than its dropdown
---
---@param build function (Panel, Line, selected, List) Adds the widgets, selected() is the selected entry and
---     List the UI.List it's in. Line is hidden, the rule's own dropdown is right above the editor. Returns
---     { refresh = function (Entry, isNew, needsMore) return needsPanel end, save = function () end, typed = function () return text end, }
---@return table Config fields for RuleList.new: editor, onSelect and typed
function RuleList.selectedRule(build)
    local Editor, Selected, Panel;

    return {
        typed = function ()
            return Editor and Editor.typed();
        end,
        editor = function (Parent, Rules)
            Panel = UI.Stack(Parent):gap("xs");
            local Line = UI.Row(Panel):gap("sm"):shown(false);

            Editor = build(Panel, Line, function ()
                return Selected;
            end, Rules.List);
            Panel:shown(false);
        end,
        onSelect = function (Entry, needsMore)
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

            -- Shown first, a hidden input can't take the keyboard
            Panel:shown(true);
            Panel:shown(Editor.refresh(Entry, isNew, needsMore) and true or false);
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
