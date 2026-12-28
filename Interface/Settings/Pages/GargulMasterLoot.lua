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

local PLAYERS = "players";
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

--- Qualities can go to specific players too, item rules can't
---
---@return table
local function qualityOptions()
    local Result = actionOptions();
    table.insert(Result, { value = PLAYERS, text = L["Specific players"], });

    return Result;
end

--- A dropdown with an action, and the players who get the items when it's set to Specific players
---
---@param key string One of Mode.ActionKeys
---@param Extra table The other fields of the setting
---@return table
local function qualityAction(key, Extra)
    local id = "GargulMasterLoot.QualityActions." .. key;

    ---@return string|nil target Empty when nobody is picked yet, nil when it's another action
    local function players()
        return Mode().actionPlayers(Settings:get(id));
    end

    local Setting;
    Setting = {
        id = id,
        type = "select",
        options = qualityOptions,
        get = function ()
            return players() and PLAYERS or Settings:get(id);
        end,
        set = function (action)
            Settings:set(id, action == PLAYERS and Mode().playersAction(players()) or action);
        end,
        display = function (action)
            local target = Mode().actionPlayers(action);

            return target and (target ~= "" and GL.PackMule:describeTarget(target) or L["Specific players"]);
        end,
        below = function (Parent, Row)
            local PlayersInput = SettingsWindow.RuleList.players(Parent, function (target)
                target = #GL.PackMule:targetPlayers(target) > 0 and target or "";

                -- Leaving the names by picking another action keeps that action
                if (not players()) then
                    return;
                end

                if (players() ~= target) then
                    SettingsWindow.Rows:save(Setting, Mode().playersAction(target));
                else
                    Row.fill();
                end
            end);

            local fill = Row.fill;
            local wasPlayers = true;
            Row.fill = function ()
                fill();

                local target = players();
                PlayersInput.Row:shown(target ~= nil);

                if (not PlayersInput.isTyping()) then
                    PlayersInput.setTarget(target);
                end

                -- Just picked, the names are next
                if (target == "" and not wasPlayers) then
                    PlayersInput.focus();
                end

                wasPlayers = target ~= nil;
            end;
        end,
    };

    for field, value in pairs(Extra) do
        Setting[field] = value;
    end

    return Setting;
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
        {
            id = "gml.players",
            type = "info",
            label = L["Specific players"],
            description = L["Gargul gives the item to someone on your list the moment it drops, like your bank character or disenchanter. Nobody on it nearby, with Gargul and free bag space? Then you assign it yourself"],
        },
    };

    local Keys = { [0] = "poor", "common", "uncommon", "rare", "epic", };

    for quality = 0, 4 do
        table.insert(Rows, qualityAction(Keys[quality], {
            label = _G["ITEM_QUALITY" .. quality .. "_DESC"] or Keys[quality],
            keywords = L["quality"],
            showIf = quality < 2 and function ()
                return GL.isEra;
            end or nil,
        }));
    end

    table.insert(Rows, qualityAction("recipe", {
        label = L["Recipes"],
        keywords = L["pattern plans formula"],
    }));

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

local ItemRules = SettingsWindow.RuleList.new({
    id = "gmlItemRules",
    Selects = {
        {
            key = "action",
            options = actionOptions,
            tooltip = L["The action new rules get"],
            default = function ()
                return GL.Data.Constants.GargulMasterLoot.ItemActions.ASSIGN;
            end,
        },
    },
    entries = function (List)
        return List:itemEntries(Mode():ownItemRules(), function (action)
            return { { action = action, }, };
        end);
    end,
    add = function (itemIDs, Values)
        Mode():setItemRules(itemIDs, Values.action);
    end,
    change = function (Entry, _, action)
        Mode():setItemRules(Entry.itemIDs, action);
    end,
    remove = function (Entry)
        Mode():removeItemRules(Entry.itemIDs);
    end,
    clear = function ()
        Mode():clearItemRules();
    end,
    clearQuestion = L["Remove all item rules?"],
});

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
