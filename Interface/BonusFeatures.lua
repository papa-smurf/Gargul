local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_BonusFeatures_Window";

-- The old window's name, so players keep its position
local IDENTIFIER = "Gargul.Interface.BonusFeatures.Window";
local ICONS = "Interface/Icons/";
local COLUMNS = 2;

--- Gargul's lesser-known tools (/gl extras), also the last slide of /gl start
---
---@class BonusFeaturesInterface
---@field Window table|nil
local BonusFeatures = {
    Window = nil,
};

GL.Interface.BonusFeatures = BonusFeatures; ---@type BonusFeaturesInterface

--[[ FEATURES ]]

---@param enabled boolean
---@return string, string
local function onOrOff(enabled)
    if (enabled) then
        return L["On"], "success";
    end

    return L["Off"], "default";
end

---@return string|nil, string|nil, string|nil
local function gearStatus()
    if (not GL.User.isInGroup) then
        return;
    end

    local RollOff = GL.RollOff;
    local known, total = 0, 0;

    GL:forEachGroupMember(function (Member)
        local key = RollOff:gearPlayerKey(Member.fqn);
        local Gear = key and RollOff.EquippedGearByPlayer[key];

        total = total + 1;

        -- A failed inspect leaves an empty table behind
        if (type(Gear) == "table" and next(Gear)) then
            known = known + 1;
        end
    end);

    if (known < 1) then
        return;
    end

    return ("%d/%d"):format(known, total), "default", (L["Gear known for %s of %s players"]):format(known, total);
end

---@return string|nil, string|nil, string|nil
local function versionStatus()
    if (GL.Version.isOutOfDate) then
        return L["Update"], "danger", L["Update Gargul!"];
    end
end

---@return string|nil, string|nil
local function lootPriorityStatus()
    local items = 0;

    for _ in pairs(GL.DB:get("LootPriority", {}) or {}) do
        items = items + 1;
    end

    if (items > 0) then
        return (L["%d items"]):format(items), "default";
    end
end

--- A feature is { icon, name, description, command?, open?, canOpen?, status? }.
--- Without open its command runs, status returns a text, chip variant and optional explanation (nil hides it)
---
---@return table[]
local function sections()
    return {
        {
            title = L["Your group"],
            Features = {
                {
                    icon = ICONS .. "Ability_Warrior_BattleShout",
                    name = L["Raid groups"],
                    description = L["Build a roster from your raid signup, invite everyone and sort the groups"],
                    command = "groups",
                },
                {
                    icon = ICONS .. "INV_Potion_54",
                    name = L["Bag check"],
                    description = L["See who brought consumables, or any other item"],
                    command = "inspect",
                    canOpen = function ()
                        return GL.BagInspector:canInspect();
                    end,
                },
                {
                    icon = ICONS .. "INV_Chest_Plate03",
                    name = L["Gear"],
                    description = L["See what everyone in your group is wearing"],
                    command = "gear",
                    status = gearStatus,

                    -- The command would close it when it's already open
                    open = function ()
                        GL.Interface.GearOverview:open();
                    end,
                },
                {
                    icon = ICONS .. "INV_Misc_Spyglass_03",
                    name = L["Version check"],
                    description = L["See who still needs to install or update Gargul"],
                    command = "version",
                    status = versionStatus,
                },
            },
        },
        {
            title = L["Handing out loot"],
            Features = {
                {
                    icon = ICONS .. "Spell_Nature_Strength",
                    name = L["Boosted Rolls"],
                    description = L["Reward your regulars with points that boost their rolls"],
                    command = "br",
                    status = function ()
                        return onOrOff(GL.BoostedRolls:enabled());
                    end,
                },
                {
                    icon = ICONS .. "Spell_ChargePositive",
                    name = L["Plus Ones"],
                    description = L["Keep track of who already won something"],
                    command = "po",
                },
                {
                    icon = "Interface/AddOns/Gargul/Assets/Buttons/council",
                    name = L["Loot Council"],
                    description = L["Let a council vote on who gets the loot"],
                    status = function ()
                        return onOrOff(GL.LootCouncil:enabled());
                    end,
                    open = function ()
                        Settings:draw("LootCouncil");
                    end,
                },
                {
                    icon = ICONS .. "INV_Misc_Note_01",
                    name = L["Loot Prio"],
                    description = L["Show your own priority list on item tooltips"],
                    command = "priority",
                    status = lootPriorityStatus,
                },
            },
        },
        {
            title = L["Automation"],
            Features = {
                {
                    icon = ICONS .. "INV_Misc_Dice_02",
                    name = L["Auto Roll"],
                    description = L["Need, greed or pass without lifting a finger"],
                    command = "ar",
                    status = function ()
                        return onOrOff(GL.AutoRoll:enabled());
                    end,
                },
                {
                    icon = ICONS .. "INV_Misc_Bag_10",
                    name = L["Autolooting"],
                    description = L["Funnel loot to the right player without clicking"],
                    command = "pm",
                    status = function ()
                        return onOrOff(Settings:get("PackMule.enabledForMasterLoot") or Settings:get("PackMule.enabledForGroupLoot"));
                    end,
                },
            },
        },
    };
end

---@param Feature table
---@return string|nil text
---@return string|nil variant
---@return string|nil explanation
function BonusFeatures:status(Feature)
    if (Feature.status) then
        return Feature.status();
    end
end

---@param Feature table
---@return nil
function BonusFeatures:openFeature(Feature)
    if (Feature.open) then
        Feature.open();
        return;
    end

    GL.Commands:call(Feature.command);
end

--[[ TILES ]]

---@param Tile table
---@param Theme table
---@return nil
local function styleTile(Tile, Theme)
    local Style = Tile.isHovered and Theme.BonusFeatures.hover or Theme.Card;

    Tile.Surface:shape(Theme.Card.radius, Theme.Card.texture);
    Tile.Surface:colors(Style.fill, Style.ring);
end

--- The window shows everything on the tile itself, compact tiles explain themselves on hover
---
---@param Tile table
---@param compact boolean
---@return nil
local function tileTooltip(Tile, compact)
    local Feature = Tile.Feature;
    local Lines = { Feature.name, };

    if (compact) then
        table.insert(Lines, Feature.description);
    end

    if (Tile.statusExplanation) then
        table.insert(Lines, Tile.statusExplanation);
    end

    if (compact and Feature.command) then
        table.insert(Lines, "/gl " .. Feature.command);
    end

    if (#Lines > 1) then
        UI:showTooltip(Tile, Lines);
    end
end

---@param Parent table
---@param Feature table
---@param Options table See BonusFeatures:buildTiles
---@return table
local function buildTile(Parent, Feature, Options)
    local Style = UI:theme().BonusFeatures;
    local compact = Options.compact and true or false;
    local iconSize = compact and Style.compactIconSize or Style.iconSize;

    local Tile = UI.Card(Parent):padding(compact and "sm" or "md"):gap("md"):grow(true, 0);
    Tile.Feature = Feature;
    Tile.hoverStyle = true;
    Tile.applyStyle = styleTile;

    -- Keeps the names of a row level when only one description wraps
    if (not compact) then
        Tile:align("start");
    end

    UI.ItemIcon(Tile):size(iconSize, iconSize):texture(Feature.icon);

    local Content = UI.Stack(Tile):gap("xxs"):grow();
    local Header = UI.Row(Content):gap("sm");
    UI.Text(Header):text(Feature.name):font("bold"):size(Style.nameSize):grow();
    Tile.Status = UI.Chip(Header):shown(false);

    if (not compact) then
        if (Feature.command) then
            UI.Text(Header):text("/gl " .. Feature.command):size(Style.commandSize):color("accent");
        end

        UI.Text(Content):text(Feature.description):size(Style.descriptionSize):color("muted"):fitHeight();
    end

    Tile:EnableMouse(true);
    Tile:tooltip(function ()
        tileTooltip(Tile, compact);
    end);
    Tile:SetScript("OnMouseUp", function (_, mouseButton)
        if (mouseButton ~= "LeftButton" or not Tile:IsMouseOver()) then
            return;
        end

        -- Without permission the feature only explains why, so nothing should close
        if (Options.onPick and (not Feature.canOpen or Feature.canOpen())) then
            Options.onPick();
        end

        BonusFeatures:openFeature(Feature);
    end);
    Tile:restyle();

    return Tile;
end

---@param Tiles table[]
---@return nil
function BonusFeatures:refreshTiles(Tiles)
    for _, Tile in ipairs(Tiles) do
        local text, variant, explanation = self:status(Tile.Feature);

        Tile.statusExplanation = explanation;
        Tile.Status:text(text or ""):variant(variant or "default"):shown(text ~= nil);
    end
end

--- Two tiles per row below a title per section, their statuses stay up to date while they're visible
---
---@param Parent table
---@param Options table { identifier = string, compact? = boolean (no descriptions), onPick? = function () }
---@return table Grid Grid.Tiles holds every tile
function BonusFeatures:buildTiles(Parent, Options)
    local Grid = UI.Stack(Parent):gap("lg");
    local timerID = ("BonusFeatures.%s.refresh"):format(Options.identifier);
    local Listeners = {};

    Grid.Tiles = {};

    for _, Section in ipairs(sections()) do
        local Group = UI.Stack(Grid):gap("sm");
        local Row;

        UI.Text(Group):text(Section.title):size("sm"):color("muted");

        for index, Feature in ipairs(Section.Features) do
            if ((index - 1) % COLUMNS == 0) then
                Row = UI.Row(Group):gap("sm"):align("stretch");
            end

            table.insert(Grid.Tiles, buildTile(Row, Feature, Options));
        end
    end

    for _, event in ipairs({ "GL.SETTING_CHANGED", "GL.GROUP_ROSTER_UPDATE_THROTTLED", "GL.ROLLOFF_GEAR_RECEIVED", }) do
        table.insert(Listeners, { ("BonusFeatures.%s.%s"):format(Options.identifier, event), event, });
    end

    Grid:HookScript("OnShow", function ()
        self:refreshTiles(Grid.Tiles);

        -- These come in bursts
        GL.Events:register(Listeners, function ()
            GL:after(.2, timerID, function ()
                self:refreshTiles(Grid.Tiles);
            end);
        end);
    end);
    Grid:HookScript("OnHide", function ()
        GL:cancelTimer(timerID);

        for _, Listener in ipairs(Listeners) do
            GL.Events:unregister(Listener[1]);
        end

        -- The clicked tile would still be lit up the next time
        for _, Tile in ipairs(Grid.Tiles) do
            Tile.isHovered = false;
            Tile:restyle();
        end
    end);

    return Grid;
end

--[[ WINDOW ]]

---@param Window table
---@return nil
function BonusFeatures:buildMenu(Window)
    local Menu = UI.Menu();
    self.Menu = Menu;

    Menu:scale(L["Window Scale"], function ()
        return Settings:get("BonusFeatures.scale");
    end, function (scale)
        Settings:set("BonusFeatures.scale", scale);
        Window:rescale(scale);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function BonusFeatures:build()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Bonus Features"])
        :width(UI:theme().BonusFeatures.width);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("BonusFeatures.scale")) or 1);
    self.Window = Window;

    table.insert(UISpecialFrames, GLOBAL_NAME);
    self:buildMenu(Window);
    Window:HookScript("OnHide", function ()
        self.Menu:Hide();
        UI:hideTooltip();
    end);

    UI.Text(Window.Body)
        :text(L["Gargul has a few tricks up its sleeve that you might not be aware of. Have a looksy!"])
        :color("muted")
        :fitHeight();

    self.Grid = self:buildTiles(Window.Body, {
        identifier = "Window",
        onPick = function ()
            self:close();
        end,
    });

    return Window;
end

---@return table
function BonusFeatures:open()
    local Window = self:build();

    Window:Show();
    Window:Raise();
    UI:flush();

    return Window;
end

---@return nil
function BonusFeatures:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return boolean
function BonusFeatures:isVisible()
    return self.Window ~= nil and self.Window:IsShown();
end
