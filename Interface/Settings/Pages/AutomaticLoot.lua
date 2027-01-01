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
local RuleList = SettingsWindow.RuleList;

local PLAYERS, CUSTOM = "players", "custom";
local ENABLED = "PackMule.enabledForMasterLoot";
local WATCH = { "PackMule.Profiles", "PackMule.activeProfile", ENABLED, };
local QUALITY_KEYS = { [0] = "poor", "common", "uncommon", "rare", "epic", };

---@return PackMule
local function PackMule()
    return GL.PackMule;
end

--[[ GIVE TO ]]

---@param withCustom? boolean
---@return table
local function giveToOptions(withCustom)
    local Mule = PackMule();
    local Result = {
        { value = Mule.IGNORE, text = L["Leave it"], },
        { value = Mule.SELF, text = L["Me"], },
        { value = Mule.DE, text = L["Disenchanter"], },
        { value = Mule.RANDOM, text = L["Random player"], },
        { value = Mule.RR, text = L["Round robin"], },
        { value = PLAYERS, text = L["Specific players"], },
    };

    if (withCustom) then
        table.insert(Result, { value = CUSTOM, text = L["Custom"], });
    end

    return Result;
end

--- A "Give to" dropdown (on Line) and, for specific players, their names and how one is picked (below it in Parent)
---
---@param Parent table
---@param Line table
---@param Binding table { get = function () return target end, set = function (target) end, leave = target for Leave it, List = the rule's UI.List, }
---@return table { Players, refresh = function (isNew), force, focus, save, typed, }
local function targetEditor(Parent, Line, Binding)
    local Style = UI:theme().Settings;
    local Editor = {};
    local Players, PlayersInput, CustomInput, profileID;

    local Select = UI.Select(Line):width(Style.controlWidth):options(giveToOptions()):onChange(function (_, value)
        if (value == PLAYERS or value == CUSTOM) then
            Editor.force(value);
            PlayersInput.focus();
            return;
        end

        Editor.forced = nil;
        Binding.set(value == PackMule().IGNORE and Binding.leave or value);
    end);

    Players = UI.Stack(Parent):gap("xs");

    PlayersInput = RuleList.players(Players, function (target)
        if (Editor.shown == PLAYERS and target) then
            Editor.forced = nil;
            Binding.set(target);
        end
    end, Binding.List);

    CustomInput = UI.Input(Players):blurOnClickAway(Binding.List);
    local CustomHint = UI.Text(Players):text(L["Player names and placeholders, separated by commas"]):size("sm"):color("muted"):fitHeight();

    local function refreshList()
        if (Binding.List) then
            Binding.List:refresh();
        end
    end

    local function saveCustom()
        local target = PackMule():storedTarget(strtrim(CustomInput:getText()));

        if (Editor.shown == CUSTOM and target ~= "") then
            Binding.set(target);
        end

        refreshList();
    end

    CustomInput:onChange(refreshList):onSubmit(saveCustom):onBlur(saveCustom);

    ---@param kind string players or custom
    function Editor.force(kind)
        Editor.forced = kind;
        Editor.refresh();
    end

    ---@param isNew? boolean True when it's about another rule than before
    function Editor.refresh(isNew)
        local target = Binding.get();
        local kind = PackMule():parseTarget(target);
        local activeID = GL.Profiles:getActiveProfileID(GL.Profiles.NAMESPACE_PACKMULE);

        -- What's being typed stays, unless it was meant for another rule or profile
        local replace = isNew or profileID ~= activeID;
        profileID = activeID;

        if (Editor.forced == kind) then
            Editor.forced = nil;
        end

        Editor.shown = Editor.forced or kind;
        Select:options(giveToOptions(kind == CUSTOM)):value(Editor.shown);
        Players:shown(Editor.shown == PLAYERS or Editor.shown == CUSTOM);
        PlayersInput.Row:shown(Editor.shown == PLAYERS);
        CustomInput:shown(Editor.shown == CUSTOM);
        CustomHint:shown(Editor.shown == CUSTOM);

        if (Editor.shown == PLAYERS and (replace or not PlayersInput.isTyping())) then
            PlayersInput.setTarget(kind == PLAYERS and target or nil);
        end

        if (kind == CUSTOM and (replace or not CustomInput.hasFocus)) then
            CustomInput:text(PackMule():typedTarget(target));
        end
    end

    --- Who gets it according to what's being typed, for people
    ---
    ---@return string|nil
    function Editor.typed()
        if (Editor.shown == CUSTOM and CustomInput.hasFocus) then
            local text = strtrim(CustomInput:getText());

            return text ~= "" and text or nil;
        end

        return Editor.shown == PLAYERS and PlayersInput.typed() or nil;
    end

    Editor.Players = Players;
    Editor.focus = PlayersInput.focus;

    --- Save what's still being typed
    function Editor.save()
        PlayersInput.save();

        if (CustomInput.hasFocus) then
            CustomInput:clearFocus();
        end
    end

    return Editor;
end

--[[ BY QUALITY ]]

---@param quality number
---@return table
local function qualityRow(quality)
    return {
        id = "autoLoot.quality." .. quality,
        type = "custom",
        label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or QUALITY_KEYS[quality],
        keywords = L["quality"],
        parent = ENABLED,
        watch = WATCH,
        showIf = quality < 2 and function ()
            return GL.isEra;
        end or nil,
        build = function (Parent, Row)
            local Editor = targetEditor(Parent, Row.Line, {
                get = function ()
                    return PackMule():qualityTarget(quality);
                end,
                set = function (target)
                    PackMule():setQualityTarget(quality, target);
                end,
            });

            Row.fill = function ()
                Editor.refresh();
            end;

            return Editor.Players;
        end,
    };
end

---@return table
local function qualityRows()
    local Rows = {};

    for quality = 0, 4 do
        table.insert(Rows, qualityRow(quality));
    end

    return Rows;
end

--[[ BY ITEM AND BY NAME ]]

--- Below a rule list: who gets the selected rule's items, when that's a list of players
---
---@param setTarget function (Entry, target)
---@return table Config fields: afterList, onSelect, typed and pending
local function selectedRuleEditor(setTarget)
    local Editor, getSelected;

    local Config = RuleList.selectedRule(function (Panel, Line, selected, List)
        getSelected = selected;
        Editor = targetEditor(Panel, Line, {
            get = function ()
                return selected() and selected().Values.raw;
            end,
            set = function (target)
                if (selected()) then
                    setTarget(selected(), target);
                end
            end,
            leave = PackMule().IGNORE,
            List = List,
        });

        return {
            save = Editor.save,
            typed = Editor.typed,
            refresh = function (_, isNew, needsPlayers)
                if (isNew or needsPlayers ~= nil) then
                    Editor.forced = needsPlayers and PLAYERS or nil;
                end

                Editor.refresh(isNew);

                -- Just picked, the names are next
                if (needsPlayers) then
                    Editor.focus();
                end

                return Editor.shown == PLAYERS or Editor.shown == CUSTOM;
            end,
        };
    end);

    --- Specific players, for the selected rule while it has no names yet
    ---
    ---@param Entry table
    ---@return string|nil
    function Config.pending(Entry)
        local Selected = getSelected and getSelected();

        return Selected and Selected.selectKey == Entry.selectKey and Editor.forced or nil;
    end

    return Config;
end

---@param target string
---@return table
local function targetValues(target)
    return { target = (PackMule():parseTarget(target)), raw = target, };
end

---@param Entry table
---@return string|nil
local function targetDetail(Entry)
    if (Entry.Values.target == PLAYERS or Entry.Values.target == CUSTOM) then
        return PackMule():describeTarget(Entry.Values.raw);
    end
end

--- Rule lists share their dropdown, Specific players opens the editor below the list
---
---@return table
local function targetSelect()
    return {
        key = "target",
        dynamicOptions = true,
        options = function (Entry)
            return giveToOptions(Entry ~= nil and Entry.Values.target == CUSTOM);
        end,
        default = function ()
            return PackMule().SELF;
        end,
        tooltip = L["Who gets the item"],
    };
end

--- What a new rule for specific players gets until it has names: the target it already had, or else nobody
---
---@param itemIDs table
---@return string
local function currentItemTarget(itemIDs)
    for _, Item in ipairs((PackMule():itemAndNameRules())) do
        if (GL:inTable(itemIDs, Item.itemID)) then
            return Item.Rule.target;
        end
    end

    return PackMule().IGNORE;
end

--- The same for a name rule
---
---@param pattern string
---@return string
local function currentNameTarget(pattern)
    for _, Rule in ipairs(select(2, PackMule():itemAndNameRules())) do
        if (PackMule():isSamePattern(Rule.item, pattern)) then
            return Rule.target;
        end
    end

    return PackMule().IGNORE;
end

local ItemEditor = selectedRuleEditor(function (Entry, target)
    PackMule():setItemTarget(Entry.itemIDs, target);
end);

local ItemRules = RuleList.new({
    id = "autoLootItemRules",
    Selects = { targetSelect(), },
    entries = function (List)
        local Rules = {};

        for _, Item in ipairs((PackMule():itemAndNameRules())) do
            Rules[Item.itemID] = Item.Rule.target;
        end

        return List:itemEntries(Rules, function (target)
            return { targetValues(target), };
        end);
    end,
    add = function (itemIDs, Values)
        local needsPlayers = Values.target == PLAYERS;
        PackMule():setItemTarget(itemIDs, needsPlayers and currentItemTarget(itemIDs) or Values.target);

        return needsPlayers;
    end,
    change = function (Entry, _, target)
        if (target ~= PLAYERS and target ~= CUSTOM) then
            PackMule():setItemTarget(Entry.itemIDs, target);
        end

        return target == PLAYERS;
    end,
    remove = function (Entry)
        PackMule():removeItemRules(Entry.itemIDs);
    end,
    clear = function ()
        PackMule():clearRules(false);
    end,
    detail = targetDetail,
    afterList = ItemEditor.afterList,
    onSelect = ItemEditor.onSelect,
    typed = ItemEditor.typed,
    pending = ItemEditor.pending,
    clearQuestion = function ()
        return RuleList.sharedWarning(L["Remove all item rules?"]);
    end,
});

local NameEditor = selectedRuleEditor(function (Entry, target)
    PackMule():setNameTarget(Entry.name, target);
end);

local NameRules = RuleList.new({
    id = "autoLootNameRules",
    names = true,
    Selects = { targetSelect(), },
    entries = function ()
        local Entries = {};

        for _, Rule in ipairs(select(2, PackMule():itemAndNameRules())) do
            local Values = targetValues(Rule.target);

            table.insert(Entries, {
                key = strlower(Rule.item) .. "|" .. tostring(Rule.target),
                selectKey = strlower(Rule.item),
                name = Rule.item,
                Values = Values,
            });
        end

        return Entries;
    end,
    add = function (pattern, Values)
        local needsPlayers = Values.target == PLAYERS;
        PackMule():setNameTarget(pattern, needsPlayers and currentNameTarget(pattern) or Values.target);

        return needsPlayers;
    end,
    change = function (Entry, _, target)
        if (target ~= PLAYERS and target ~= CUSTOM) then
            PackMule():setNameTarget(Entry.name, target);
        end

        return target == PLAYERS;
    end,
    rename = function (Entry, pattern)
        return PackMule():renameNameRule(Entry.name, pattern);
    end,
    remove = function (Entry)
        PackMule():removeNameRule(Entry.name);
    end,
    clear = function ()
        PackMule():clearRules(true);
    end,
    detail = targetDetail,
    afterList = NameEditor.afterList,
    onSelect = NameEditor.onSelect,
    typed = NameEditor.typed,
    pending = NameEditor.pending,
    clearQuestion = function ()
        return RuleList.sharedWarning(L["Remove all name rules?"]);
    end,
    noMatchText = L["No name rules match your filter"],
});

--[[ ITEM CHECKER ]]

---@param Details table
---@return string[]
local function explain(Details)
    local Lines = {};
    local Rule, reason = PackMule():ruleForItem(Details, Details.id);

    if (not Settings:get(ENABLED)) then
        table.insert(Lines, L["PackMule is off, so nothing happens until you turn it on"]);
    end

    if (Rule and PackMule():placeholder(Rule.target) ~= PackMule().IGNORE) then
        table.insert(Lines, L["Goes to: %s"]:format(PackMule():describeTarget(Rule.target)));
    else
        table.insert(Lines, L["Nobody: it stays in the loot window"]);
    end

    table.insert(Lines, L["Decided by: %s"]:format(reason or L["no rule matches this item"]));

    return Lines;
end

--[[ PAGE ]]

Pages.autoLoot = {
    id = "autoLoot",
    title = L["PackMule (master loot)"],
    description = L["For master looters: Gargul hands out items the moment you open the loot window, by quality, by item or by name. An item rule beats a name rule, which beats a quality rule."],
    keywords = L["packmule pack mule autoloot auto loot master loot give"],
    seeAlso = { page = "lootGuide", text = L["Use this when your group uses master loot and you're the master looter."], },
    Groups = {
        {
            title = L["PackMule (master loot)"],
            Settings = {
                {
                    id = ENABLED,
                    type = "checkbox",
                    label = L["Enable master loot rules"],
                    description = L["Turn this on to set up and use your rules. They only work while you're the master looter. Hold Shift while looting to skip them for that loot window"],
                    keywords = L["packmule enable"],
                },
            },
        },
        {
            title = L["Profile"],
            help = L["PackMule profiles and their rules are the same in every settings profile: adding, changing or deleting them changes them everywhere. A settings profile only remembers which PackMule profile it uses"],
            Settings = {
                {
                    id = "autoLoot.profile",
                    type = "custom",
                    label = L["Rules profile"],
                    description = L["Keep sets of rules for different characters or raids"],
                    keywords = L["profile create copy rename delete"],
                    parent = ENABLED,
                    watch = WATCH,
                    build = function (Parent, Row)
                        return RuleList.profile(Parent, Row, GL.Profiles.NAMESPACE_PACKMULE);
                    end,
                },
            },
        },
        {
            title = L["By quality"],
            help = L["Quality rules leave legendary items, items that can't be traded, and Bind on Pickup items outside raids and heroic dungeons alone. The lowest row also covers the qualities below it."],
            Settings = qualityRows(),
        },
        {
            title = L["By item"],
            Settings = {
                {
                    id = "autoLoot.itemRules",
                    type = "custom",
                    label = L["Item rules"],
                    description = L["Rules go by item name: every item with that name goes to the same place. Pick Specific players to name who gets it"],
                    keywords = L["packmule item"],
                    parent = ENABLED,
                    watch = WATCH,
                    build = function (Parent, Row)
                        return ItemRules:build(Parent, Row);
                    end,
                },
            },
        },
        {
            title = L["By name"],
            Settings = {
                {
                    id = "autoLoot.nameRules",
                    type = "custom",
                    label = L["Name rules"],
                    description = L["For items you don't want to add one by one, like every item that contains \"Formula\""],
                    keywords = L["packmule wildcard contains starts ends"],
                    parent = ENABLED,
                    watch = WATCH,
                    build = function (Parent, Row)
                        return NameRules:build(Parent, Row);
                    end,
                },
            },
        },
        {
            title = L["What happens to this item?"],
            Settings = {
                {
                    id = "autoLoot.checker",
                    type = "custom",
                    label = L["Check an item"],
                    description = L["Shows who gets an item and which rule or safety check decided that"],
                    keywords = L["packmule ignored test"],
                    watch = { "PackMule", },
                    build = function (Parent, Row)
                        return RuleList.checker(Parent, Row, { id = "autoLootChecker", explain = explain, });
                    end,
                },
            },
        },
    },
};
