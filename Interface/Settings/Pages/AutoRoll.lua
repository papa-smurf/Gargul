---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;
local RuleList = SettingsWindow.RuleList;

local WATCH = { "AutoRoll.Profiles", "AutoRoll.activeProfile", };
local QUALITY_KEYS = { [0] = "poor", "common", "uncommon", "rare", "epic", };

---@return AutoRoll
local function AutoRoll()
    return GL.AutoRoll;
end

---@return table
local function actionOptions()
    return {
        { value = "none", text = L["Do nothing"], },
        { value = "need", text = L["Need"], },
        { value = "greed", text = L["Greed"], },
        { value = "pass", text = L["Pass"], },
    };
end

---@return table
local function appliesToOptions()
    return {
        { value = "gargul", text = L["Gargul rolls"], },
        { value = "group", text = L["Group loot"], },
        { value = "both", text = L["Both"], },
    };
end

---@param action string|nil
---@return string
local function actionText(action)
    for _, Option in ipairs(actionOptions()) do
        if (Option.value == (action or "none")) then
            return Option.text;
        end
    end

    return tostring(action);
end

--[[ BY QUALITY ]]

---@param _ table
---@param Row table
---@return nil
local function buildQualityColumns(_, Row)
    local width = UI:theme().Settings.numberWidth * 1.5;

    UI.Text(Row.Line):text(L["Gargul rolls"]):font("bold"):width(width);
    UI.Text(Row.Line):text(L["Group loot"]):font("bold"):width(width);
end

---@param quality number
---@return table
local function qualityRow(quality)
    return {
        id = "autoRoll.quality." .. quality,
        type = "custom",
        label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or QUALITY_KEYS[quality],
        keywords = L["quality"],
        watch = WATCH,
        showIf = quality < 2 and function ()
            return GL.isEra;
        end or nil,
        build = function (_, Row)
            local width = UI:theme().Settings.numberWidth * 1.5;
            local Selects = {};

            for _, scope in ipairs({ AutoRoll().GARGUL, AutoRoll().GROUP, }) do
                Selects[scope] = UI.Select(Row.Line):width(width):options(actionOptions()):onChange(function (_, action)
                    AutoRoll():setQualityRule(quality, scope, action);
                end):tooltip(scope == AutoRoll().GARGUL and L["What to do on Gargul rolls"] or L["What to do on group loot rolls"]);
            end

            Row.fill = function ()
                for scope, Select in pairs(Selects) do
                    Select:value(AutoRoll():qualityRule(quality, scope) or "none");
                end
            end;

            return Selects[AutoRoll().GARGUL];
        end,
    };
end

---@return table
local function qualityRows()
    local Rows = {
        {
            id = "autoRoll.qualityColumns",
            type = "custom",
            label = L["Quality"],
            keywords = L["gargul rolls group loot"],
            build = buildQualityColumns,
        },
    };

    for quality = 0, 4 do
        table.insert(Rows, qualityRow(quality));
    end

    return Rows;
end

--[[ BY ITEM AND BY NAME ]]

---@return table
local function selects()
    return {
        {
            key = "action",
            options = actionOptions,
            default = "need",
            tooltip = L["What to do with the item"],
        },
        {
            key = "appliesTo",
            options = appliesToOptions,
            default = "both",
            tooltip = L["Where the rule applies"],
        },
    };
end

local ItemRules = RuleList.new({
    id = "autoRollItemRules",
    Selects = selects(),
    entries = function (List)
        return List:itemEntries(AutoRoll():itemRules(), function (Rule)
            if (Rule.gargul and Rule.gargul == Rule.group) then
                return { { action = Rule.gargul, appliesTo = "both", }, };
            end

            local Result = {};
            for _, scope in ipairs({ "gargul", "group", }) do
                if (Rule[scope]) then
                    table.insert(Result, { action = Rule[scope], appliesTo = scope, });
                end
            end

            return Result;
        end);
    end,
    add = function (itemIDs, Values)
        AutoRoll():setRule(itemIDs, Values.action, Values.appliesTo);
    end,
    change = function (Entry, key, value)
        if (key == "appliesTo") then
            AutoRoll():removeRule(Entry.itemIDs, Entry.Values.appliesTo);
            AutoRoll():setRule(Entry.itemIDs, Entry.Values.action, value);
        else
            AutoRoll():setRule(Entry.itemIDs, value, Entry.Values.appliesTo);
        end
    end,
    remove = function (Entry)
        AutoRoll():removeRule(Entry.itemIDs, Entry.Values.appliesTo);
    end,
    clear = function ()
        AutoRoll():clearItemRules();
    end,
    clearQuestion = function ()
        return RuleList.sharedWarning(L["Remove all item rules?"]);
    end,
});

local NameRules = RuleList.new({
    id = "autoRollNameRules",
    names = true,
    Selects = selects(),
    entries = function ()
        local Entries = {};

        for _, Rule in ipairs(AutoRoll():nameRules()) do
            table.insert(Entries, {
                key = strlower(Rule.name),
                name = Rule.name,
                Values = { action = Rule.action, appliesTo = Rule.appliesTo or "both", },
            });
        end

        return Entries;
    end,
    add = function (pattern, Values)
        AutoRoll():setNameRule(pattern, Values.action, Values.appliesTo);
    end,
    change = function (Entry, key, value)
        local action = key == "action" and value or Entry.Values.action;
        local appliesTo = key == "appliesTo" and value or Entry.Values.appliesTo;

        AutoRoll():setNameRule(Entry.name, action, appliesTo);
    end,
    rename = function (Entry, pattern)
        return AutoRoll():renameNameRule(Entry.name, pattern);
    end,
    remove = function (Entry)
        AutoRoll():removeNameRule(Entry.name);
    end,
    clear = function ()
        AutoRoll():clearNameRules();
    end,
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
    local Scopes = {
        { AutoRoll().GARGUL, L["Gargul rolls"], AutoRoll():enabled(), },
        { AutoRoll().GROUP, L["Group loot"], AutoRoll():enabledForGroupLoot(), },
    };

    for _, Scope in ipairs(Scopes) do
        local action, reason = AutoRoll():decide(Details, Scope[1]);
        local line = ("%s: %s"):format(Scope[2], actionText(action));

        if (reason) then
            line = ("%s (%s)"):format(line, reason);
        end

        if (not Scope[3]) then
            line = ("%s, %s"):format(line, L["but this is turned off"]);
        end

        table.insert(Lines, line);
    end

    return Lines;
end

--[[ PAGE ]]

Pages.autoRoll = {
    id = "autoRoll",
    title = L["Auto roll"],
    description = L["For when you're the one rolling: Gargul picks Need, Greed or Pass for you on Gargul rolls, on the game's group loot or both. An item rule beats a name rule, which beats a quality rule. Do nothing on an item or name rule keeps its quality rule from rolling."],
    keywords = L["pass need greed autoroll packmule group loot"],
    seeAlso = { page = "lootGuide", text = L["Use this when you only want Gargul to roll for you."], },
    Groups = {
        {
            title = L["Auto roll"],
            Settings = {
                {
                    id = "AutoRoll.enabled",
                    type = "checkbox",
                    label = L["Use on Gargul rolls"],
                    description = L["Roll for you when someone starts a Gargul roll. Only works on rolls with the default MS and OS brackets. Items you win this way lose their item rule"],
                },
                {
                    id = "AutoRoll.groupLoot",
                    type = "checkbox",
                    label = L["Use on group loot"],
                    description = L["Need, Greed or Pass on the game's own group loot rolls. Never while master looting or during Gargul Master Loot"],
                },
                {
                    id = "AutoRoll.needWithoutAssist",
                    type = "checkbox",
                    label = L["Need without lead or assist"],
                    description = L["Quality rules only Need on Bind on Pickup items while you have lead or assist, so you don't take gear from others by accident. Turn this on to Need anyway"],
                    parent = "AutoRoll.groupLoot",
                },
                {
                    id = "AutoRoll.autoDisableGroupLoot",
                    type = "checkbox",
                    label = L["Turn off when leaving the group"],
                    description = L["Turn Use on group loot off whenever you leave a group, so your rules don't roll in the next group by accident"],
                    parent = "AutoRoll.groupLoot",
                },
            },
        },
        {
            title = L["Profile"],
            help = L["Auto roll profiles and their rules are the same in every settings profile: adding, changing or deleting them changes them everywhere. A settings profile only remembers which Auto roll profile it uses"],
            Settings = {
                {
                    id = "autoRoll.profile",
                    type = "custom",
                    label = L["Rules profile"],
                    description = L["Keep sets of rules for different characters or raids"],
                    keywords = L["profile create copy rename delete"],
                    watch = WATCH,
                    build = function (Parent, Row)
                        return RuleList.profile(Parent, Row, GL.Profiles.NAMESPACE_AUTOROLL);
                    end,
                },
            },
        },
        {
            title = L["By quality"],
            help = L["Group loot quality rules skip legendary items, companion pets, recipes, quest items, items that can't be traded and Bind on Pickup items outside raids and heroic dungeons"],
            Settings = qualityRows(),
        },
        {
            title = L["By item"],
            Settings = {
                {
                    id = "autoRoll.itemRules",
                    type = "custom",
                    label = L["Item rules"],
                    description = L["Rules go by item name: every item with that name gets the rule"],
                    keywords = L["need greed pass item"],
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
                    id = "autoRoll.nameRules",
                    type = "custom",
                    label = L["Name rules"],
                    description = L["For items you don't want to add one by one, like every item that contains \"Formula\""],
                    keywords = L["wildcard contains starts ends"],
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
                    id = "autoRoll.checker",
                    type = "custom",
                    label = L["Check an item"],
                    description = L["Shows what Auto roll does with an item and which rule or safety check decided that"],
                    keywords = L["test"],
                    watch = { "AutoRoll", },
                    build = function (Parent, Row)
                        return RuleList.checker(Parent, Row, { id = "autoRollChecker", explain = explain, });
                    end,
                },
            },
        },
    },
};
