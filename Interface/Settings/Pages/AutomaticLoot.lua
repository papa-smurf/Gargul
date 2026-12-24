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
local WATCH = { "PackMule.Profiles", "PackMule.activeProfile", };
local QUALITY_KEYS = { [0] = "poor", "common", "uncommon", "rare", "epic", };

---@return PackMule
local function PackMule()
    return GL.PackMule;
end

--[[ GIVE TO ]]

---@param withPlayers? boolean
---@param withCustom? boolean
---@return table
local function giveToOptions(withPlayers, withCustom)
    local Mule = PackMule();
    local Result = {
        { value = Mule.IGNORE, text = L["Leave it"], },
        { value = Mule.SELF, text = L["Me"], },
        { value = Mule.DE, text = L["Disenchanter"], },
        { value = Mule.RANDOM, text = L["Random player"], },
        { value = Mule.RR, text = L["Round robin"], },
    };

    if (withPlayers) then
        table.insert(Result, { value = PLAYERS, text = L["Specific players"], });
    end

    if (withCustom) then
        table.insert(Result, { value = CUSTOM, text = L["Custom"], });
    end

    return Result;
end

--- Names as players type them, "Me" and "Disenchanter" stand for SELF and DE
---
---@param Names table
---@return string
local function namesText(Names)
    local Shown = {};

    for _, name in ipairs(Names) do
        table.insert(Shown, (name == PackMule().SELF and L["Me"]) or (name == PackMule().DE and L["Disenchanter"]) or name);
    end

    return table.concat(Shown, ", ");
end

---@param text string
---@return table
local function parseNames(text)
    local Names = {};

    for _, part in ipairs(GL:explode(text or "", ",")) do
        local name = strtrim((part:gsub("!", "")));
        local placeholder = PackMule():placeholder(name);

        if (GL:iEquals(name, L["Me"]) or placeholder == PackMule().SELF) then
            name = PackMule().SELF;
        elseif (GL:iEquals(name, L["Disenchanter"]) or placeholder == PackMule().DE) then
            name = PackMule().DE;
        end

        if (name ~= "") then
            table.insert(Names, name);
        end
    end

    return Names;
end

--- A "Give to" dropdown (on Line) and, for specific players, their names and how one is picked (below it in Parent)
---
---@param Parent table
---@param Line table
---@param Binding table { get = function () return target end, set = function (target) end, leave = target for Leave it, }
---@return table { Players, refresh, force, }
local function targetEditor(Parent, Line, Binding)
    local Style = UI:theme().Settings;
    local Editor = {};
    local Players, NamesInput, Mode, CustomInput;

    local Select = UI.Select(Line):width(Style.controlWidth):options(giveToOptions(true)):onChange(function (_, value)
        if (value == PLAYERS or value == CUSTOM) then
            Editor.force(value);
            NamesInput:focus();
            return;
        end

        Editor.forced = nil;
        Binding.set(value == PackMule().IGNORE and Binding.leave or value);
    end);

    Players = UI.Stack(Parent):gap("xs");

    local PlayersRow = UI.Row(Players):gap("sm");
    NamesInput = UI.Input(PlayersRow):placeholder(L["Player names, separated by commas. Me and Disenchanter work too"]):grow();
    Mode = UI.Select(PlayersRow):width(Style.controlWidth):options({
        { value = "first", text = L["First one available"], },
        { value = "random", text = L["Random one"], },
    }):value("first"):tooltip(L["First one available: the first player in the list who's in the group gets it. Random one: a random player from the list who's in the group gets it"]);

    CustomInput = UI.Input(Players):placeholder(L["Player names and placeholders, separated by commas"]);

    local function savePlayers()
        if (Editor.shown ~= PLAYERS) then
            return;
        end

        local target = PackMule():playersTarget(parseNames(NamesInput:getText()), Mode:getValue());

        if (target) then
            Editor.forced = nil;
            Binding.set(target);
        end
    end

    local function saveCustom()
        local target = strtrim(CustomInput:getText());

        if (Editor.shown == CUSTOM and target ~= "") then
            Binding.set(target);
        end
    end

    NamesInput:onSubmit(savePlayers):onBlur(savePlayers);
    Mode:onChange(savePlayers);
    CustomInput:onSubmit(saveCustom):onBlur(saveCustom);

    ---@param kind string players or custom
    function Editor.force(kind)
        Editor.forced = kind;
        Editor.refresh();
    end

    function Editor.refresh()
        local target = Binding.get();
        local kind, Names, mode = PackMule():parseTarget(target);

        if (Editor.forced == kind) then
            Editor.forced = nil;
        end

        Editor.shown = Editor.forced or kind;
        Select:options(giveToOptions(true, kind == CUSTOM)):value(Editor.shown);
        Players:shown(Editor.shown == PLAYERS or Editor.shown == CUSTOM);
        PlayersRow:shown(Editor.shown == PLAYERS);
        CustomInput:shown(Editor.shown == CUSTOM);

        if (kind == PLAYERS) then
            NamesInput:text(namesText(Names));
            Mode:value(mode);
        elseif (Editor.shown == PLAYERS) then
            NamesInput:text("");
        end

        if (kind == CUSTOM) then
            CustomInput:text(target);
        end
    end

    Editor.Players = Players;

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

            Row.fill = Editor.refresh;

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
---@return table Config fields: afterList and onSelect
local function selectedRuleEditor(setTarget)
    local Editor, Selected, Panel, Title;

    return {
        afterList = function (Box)
            Panel = UI.Stack(Box):gap("xs");
            local Line = UI.Row(Panel):gap("sm");
            Title = UI.Text(Line):font("bold"):grow();

            Editor = targetEditor(Panel, Line, {
                get = function ()
                    return Selected and Selected.Values.raw;
                end,
                set = function (target)
                    if (Selected) then
                        setTarget(Selected, target);
                    end
                end,
                leave = PackMule().IGNORE,
            });
            Panel:shown(false);
        end,
        onSelect = function (Entry)
            local wasSelected = Selected and Entry and (Selected.selectKey or Selected.key) == (Entry.selectKey or Entry.key);
            Selected = Entry;

            if (not Panel) then
                return;
            end

            if (not Entry) then
                Panel:shown(false);
                return;
            end

            if (not wasSelected) then
                Editor.forced = nil;
            end

            if (Entry.forcePlayers) then
                Entry.forcePlayers = nil;
                Editor.forced = PLAYERS;
            end

            Title:text(L["Who gets %s"]:format(Entry.itemID and (Entry.name or ("#" .. Entry.itemID)) or PackMule():describeNamePattern(Entry.name)));
            Editor.refresh();
            Panel:shown(Editor.shown == PLAYERS or Editor.shown == CUSTOM);
        end,
    };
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
            return giveToOptions(Entry ~= nil, Entry ~= nil and Entry.Values.target == CUSTOM);
        end,
        default = function ()
            return PackMule().SELF;
        end,
        tooltip = L["Who gets the item"],
    };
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
        PackMule():setItemTarget(itemIDs, Values.target);
    end,
    change = function (Entry, _, target)
        if (target == PLAYERS or target == CUSTOM) then
            Entry.forcePlayers = target == PLAYERS;
            return;
        end

        PackMule():setItemTarget(Entry.itemIDs, target);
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
        PackMule():setNameTarget(pattern, Values.target);
    end,
    change = function (Entry, _, target)
        if (target == PLAYERS or target == CUSTOM) then
            Entry.forcePlayers = target == PLAYERS;
            return;
        end

        PackMule():setNameTarget(Entry.name, target);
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
    clearQuestion = function ()
        return RuleList.sharedWarning(L["Remove all name rules?"]);
    end,
    emptyText = L["No name rules yet. Add one above."],
    noMatchText = L["No name rules match your filter"],
});

--[[ ITEM CHECKER ]]

---@param Details table
---@return string[]
local function explain(Details)
    local Lines = {};
    local Rule, reason = PackMule():ruleForItem(Details, Details.id);

    if (not Settings:get("PackMule.enabledForMasterLoot")) then
        table.insert(Lines, L["Automatic loot is off, so nothing happens until you turn it on"]);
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
    title = L["Automatic loot"],
    headerTitle = ("%s (PackMule)"):format(L["Automatic loot"]),
    description = L["For master looters: Gargul hands out items the moment you open the loot window, by quality, by item or by name. An item rule beats a name rule, which beats a quality rule."],
    keywords = L["packmule pack mule autoloot auto loot master loot give"],
    seeAlso = { page = "autoRoll", text = L["Want to Need, Greed or Pass automatically on group loot or Gargul rolls instead?"], },
    Groups = {
        {
            title = L["Automatic loot"],
            Settings = {
                {
                    id = "PackMule.enabledForMasterLoot",
                    type = "checkbox",
                    label = L["Give items away automatically"],
                    description = L["Only while you're the master looter. Hold Shift while looting to skip the rules for that loot window"],
                    keywords = L["packmule enable"],
                },
            },
        },
        {
            title = L["Profile"],
            help = L["Automatic loot profiles and their rules are the same in every settings profile: adding, changing or deleting them changes them everywhere. A settings profile only remembers which Automatic loot profile it uses"],
            Settings = {
                {
                    id = "autoLoot.profile",
                    type = "custom",
                    label = L["Rules profile"],
                    description = L["Keep sets of rules for different characters or raids"],
                    keywords = L["profile create copy rename delete"],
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
