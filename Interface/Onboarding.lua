local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

--- The quick start guide (/gl start): a carousel of slides with live previews
---@class OnboardingInterface
local Onboarding = {
    isVisible = false,
    currentSlide = 1,
    windowName = "GargulUI_Onboarding_Window",
};
GL.Interface.Onboarding = Onboarding; ---@type OnboardingInterface

local WIDTH = 580;
local SLIDE_HEIGHT = 420;
local ICON_PATH = "Interface/AddOns/Gargul/Assets/Icons/";
local BUTTON_ICON_PATH = "Interface/AddOns/Gargul/Assets/Buttons/";

--- Color a text with a theme color group (quality, class, roll) so it follows theme switches
---
---@param Text table
---@param group string
---@param key string
---@return table
local function tint(Text, group, key)
    local applyStyle = Text.applyStyle;

    function Text:applyStyle(Theme)
        applyStyle(self, Theme);
        self:SetTextColor(unpack(Theme[group][key]));
    end

    Text:restyle();

    return Text;
end

---@param key string
---@return string
local function command(key)
    return ("|c00%s%s|r"):format(GL.Data.Constants.commandHexColor, key);
end

---@return string
local function currentLocale()
    return Settings:get("chatLocale") or "enUS";
end

--- Remember the picked chat language, Next applies it
---
---@param locale string
---@return nil
function Onboarding:changeLocale(locale)
    self.pendingLocale = locale ~= currentLocale() and locale or nil;
    self:refreshControls();
end

--- Save the chat language (reloads the UI) and reopen the guide afterwards
---
---@param locale string
---@return nil
function Onboarding:applyLocale(locale)
    GL.DB:set("Utility.reopenQuickStart", 2);
    Settings:set("chatLocale", locale);
end

---@param name string
---@return nil
function Onboarding:changeTheme(name)
    UI:activateTheme(name, true);
end

--- Mark the active language and theme
---
---@return nil
function Onboarding:refreshControls()
    if (not self.LocaleSelect) then
        return;
    end

    self.LocaleSelect:value(self.pendingLocale or currentLocale());
    self.LocaleNotice:shown(self.pendingLocale ~= nil);

    local active = UI.themeName or UI:theme().name;
    for name, Tile in pairs(self.ThemeTiles) do
        Tile.isSelected = name == active;
        Tile.Pick
            :text((L["Use theme: %s"]):format(Tile.name))
            :variant(Tile.isSelected and "primary" or "default");
        Tile:restyle();
    end
end

--[[ PREVIEWS ]]

--- Icon, quality colored name and an optional value on the right
---
---@param Parent table
---@param icon string
---@param quality string
---@param name string
---@param value? string
---@return table
local function itemRow(Parent, icon, quality, name, value)
    local Row = UI.Row(Parent):gap("sm");

    UI.ItemIcon(Row):size(22, 22):texture(icon);
    tint(UI.Text(Row):text(name):grow(), "quality", quality);

    if (value) then
        UI.Text(Row):text(value):color("accent");
    end

    return Row;
end

---@param Card table
---@return nil
local function hotkeysPreview(Card)
    local Keys = {
        { key = Settings:get("ShortcutKeys.rollOffOrAuction") or "ALT_CLICK", label = L["Roll / Auction"], },
        { key = Settings:get("ShortcutKeys.award") or "ALT_SHIFT_CLICK", label = L["Award loot"], },
        { key = Settings:get("ShortcutKeys.disenchant") or "CTRL_SHIFT_CLICK", label = L["Disenchant"], },
    };

    for _, Entry in ipairs(Keys) do
        local Row = UI.Row(Card):gap("md");

        UI.Chip(Row):text(Entry.key);
        UI.Text(Row):text(Entry.label);
    end
end

---@param Card table
---@return nil
local function gdkpPreview(Card)
    local Header = UI.Row(Card):gap("sm");

    UI.Text(Header):text(L["Total Pot"]):font("bold"):grow();
    UI.Text(Header):text("247g 50s"):font("bold"):color("accent");

    itemRow(Card, "Interface/Icons/INV_Sword_39", "epic", "Betrayer of Humanity", "125g");
    itemRow(Card, "Interface/Icons/INV_Spear_07", "rare", "Wraith Spear", "62g");
    itemRow(Card, "Interface/Icons/INV_Misc_Cape_18", "epic", "Drape of the Deadly Foe", "60g");
end

---@param Card table
---@return nil
local function softResPreview(Card)
    local Header = UI.Row(Card):gap("sm");

    tint(UI.Text(Header):text("[Betrayer of Humanity]"):font("bold"), "quality", "epic");
    UI.Chip(Header):text("SR"):variant("sr");

    UI.Text(Card):text(L["Soft reserved by:"]):color("muted");

    local Players = UI.Row(Card):gap("md");
    tint(UI.Text(Players):text("WarriorGuy"), "class", "warrior");
    tint(UI.Text(Players):text("HunterBob"), "class", "hunter");
    tint(UI.Text(Players):text("PaladinJane"), "class", "paladin");
end

---@param Card table
---@return nil
local function lootCouncilPreview(Card)
    local Rolls = {
        { class = "warrior", name = "WarriorGuy", roll = 87, votes = 2, },
        { class = "paladin", name = "PaladinJane", roll = 95, votes = 1, },
        { class = "hunter", name = "HunterBob", roll = 42, votes = 0, },
    };

    for _, Entry in ipairs(Rolls) do
        local Row = UI.Row(Card):gap("md");

        tint(UI.Text(Row):text(Entry.name):grow(), "class", Entry.class);
        UI.Text(Row):text(Entry.roll):font("bold");
        UI.Text(Row):text(L["MS"]):color("muted");
        UI.Text(Row):text((L["%s votes"]):format(Entry.votes)):color("accent");
        UI.Button(Row):variant("outline"):glyph("plus"):size(16, 16);
        UI.Button(Row):variant("outline"):glyph("minus"):size(16, 16):enabled(Entry.votes > 0);
    end
end

---@param Card table
---@return nil
local function packMulePreview(Card)
    local Rules = {
        { quality = "uncommon", label = L["Uncommon"], target = L["Disenchanter"], },
        { quality = "rare", label = L["Rare"], target = "SELF", },
        { quality = "epic", label = L["Epic"], target = L["Master Looter"], },
    };

    for _, Entry in ipairs(Rules) do
        local Row = UI.Row(Card):gap("md");

        tint(UI.Text(Row):text(Entry.label):font("bold"):width(90), "quality", Entry.quality);
        UI.Text(Row):text("-->"):color("muted");
        UI.Text(Row):text(Entry.target);
    end
end

---@param Card table
---@return nil
local function autoRollPreview(Card)
    itemRow(Card, "Interface/Icons/INV_Sword_39", "epic", "Betrayer of Humanity", L["Need"]);
    itemRow(Card, "Interface/Icons/INV_Spear_07", "rare", "Wraith Spear", L["Greed"]);
    itemRow(Card, "Interface/Icons/INV_Misc_Cape_18", "epic", "Drape of the Deadly Foe", L["Pass"]);
end

---@param Card table
---@return nil
local function sponsorPreview(Card)
    local Platforms = {
        { icon = "kofi", url = "ko-fi.com/gargul", description = L["Thanks for considering supporting Gargul on Ko-fi!"], },
        { icon = "patreon", url = "patreon.com/gargul", description = L["Thanks for considering becoming a Patron of Gargul!"], },
        { icon = "discord", url = "discord.gg/D3mDhYPVzf", description = L["Join the Gargul community on Discord!"], },
    };

    for _, Entry in ipairs(Platforms) do
        local Row = UI.Row(Card):gap("md");

        local function open()
            GL.Interface.Dialogs.HyperlinkDialog:open({
                description = Entry.description,
                hyperlink = Entry.url,
            });
        end

        UI.ItemIcon(Row):size(24, 24):texture(ICON_PATH .. Entry.icon);
        local Link = UI.Button(Row):variant("link"):text(Entry.url):onClick(open);
        UI.Spacer(Row);

        -- The whole row is clickable and lights up the link while hovered
        local function hover(isHovered)
            Link.isHovered = isHovered;
            Link:restyle();
        end

        Row:EnableMouse(true);
        UI:enableWidgetScripts(Row);
        Row:SetScript("OnMouseUp", function (_, mouseButton)
            if (mouseButton == "LeftButton") then
                open();
            end
        end);
        Row:onEnter(function ()
            hover(true);
        end);
        Row:onLeave(function ()
            hover(false);
        end);
    end
end

--[[ SLIDES ]]

--- Where to change the language and theme later
---
---@param Parent table
---@return table
local function changeLaterNote(Parent)
    local Card = UI.Card(Parent, "vertical"):padding("md");

    UI.Text(Card):text((L["Change the language and theme at any time with %s"]):format(command("/gl locale"))):fitHeight();

    return Card;
end

--- Looks like a small window of its theme, the picked one gets an accent ring
---
---@param Tile table
---@param Theme table
---@return nil
local function styleThemeTile(Tile, Theme)
    local Style = Theme.Window;

    Tile.Surface:shape(Style.radius, Style.texture);
    Tile.Surface:colors(Style.fill, Tile.isSelected and Theme.color.accent or Style.ring);
    Tile:padding(Style.inset + UI:space("md"));
end

--- A mini roll window drawn in the given theme, with a button in the active theme below it to pick it
---
---@param Parent table
---@param name string
---@return table
local function themeTile(Parent, name)
    local Column = UI.Stack(Parent):gap("sm"):grow(true, 0);
    local Tile = UI.Card(Column, "vertical"):gap("sm"):grow();

    Tile.applyStyle = styleThemeTile;
    Tile:pinTheme(name);

    local function pick()
        Onboarding:changeTheme(name);
        Onboarding:refreshControls();
    end

    Tile:EnableMouse(true);
    Tile:SetScript("OnMouseUp", pick);

    local Item = UI.Row(Tile):gap("sm");
    UI.ItemIcon(Item):size(28, 28):texture("Interface/Icons/INV_Sword_39");
    tint(UI.Text(Item):text("Betrayer of Humanity"):font("bold"):grow(), "quality", "epic");

    UI.ProgressBar(Tile):value(.65);

    local Rolls = UI.Row(Tile):gap("xs");
    UI.Button(Rolls):text(L["MS"]):variant("primary"):grow(true, 0):onClick(pick);
    UI.Button(Rolls):text(L["OS"]):grow(true, 0):onClick(pick);
    UI.Button(Rolls):text(L["Pass"]):onClick(pick);

    Tile.name = name;
    Tile.Pick = UI.Button(Column):onClick(pick);

    return Tile;
end

--- A bold title with a muted explanation below it
---
---@param Parent table
---@param title string
---@param description string
---@return table
local function section(Parent, title, description)
    local Section = UI.Stack(Parent):gap("xs");

    UI.Text(Section):text(title):font("bold");
    UI.Text(Section):text(description):size("sm"):color("muted"):fitHeight();

    return Section;
end

--- Chat language, and a preview tile per theme to pick from
---
---@param Slide table
---@return nil
local function themeSlide(Slide)
    local Sections = UI.Stack(Slide):gap("xl");

    local Language = section(
        Sections,
        L["Chat language"],
        L["Only for the messages Gargul posts in chat. Gargul's windows use your game language, set in the Battle.net app"]
    );
    Onboarding.LocaleSelect = UI.Select(Language)
        :options(GL.Interface.Locale:options())
        :value(currentLocale())
        :width(220)
        :alignSelf("start")
        :onChange(function (_, locale)
            Onboarding:changeLocale(locale);
        end);
    Onboarding.LocaleNotice = UI.Text(Language)
        :text(L["Clicking Next reloads your UI to switch the chat language"])
        :size("sm")
        :color("accent")
        :fitHeight()
        :shown(false);

    local Theme = section(Sections, L["Window theme"], L["Changes how Gargul's windows look"]);
    local Tiles = UI.Row(Theme):gap("md"):align("stretch");
    Onboarding.ThemeTiles = {};

    for _, name in ipairs(UI:themes()) do
        Onboarding.ThemeTiles[name] = themeTile(Tiles, name);
    end

    changeLaterNote(Sections);
end

---@return table[]
local function slideConfigs()
    return {
        {
            title = L["Make Gargul yours"],
            subtitle = L["Pick a chat language and window theme"],
            icon = ICON_PATH .. "gargul",
            build = themeSlide,
        },
        {
            title = L["Hotkeys"],
            subtitle = L["Use these on items in your bags or item links in chat"],
            icon = ICON_PATH .. "gargul",
            preview = hotkeysPreview,
            steps = {
                L["Works on items in your bags, loot windows, and chat links"],
                L["You can change these hotkeys in |c00FFF569/gl|r -> Shortcut Keys"],
                L["Try it right now -- no need to be in a raid!"],
            },
            buttonText = L["Shortcut Keys"],
            action = function ()
                GL.Settings:draw("ShortcutKeys");
            end,
        },
        {
            title = L["GDKP"],
            subtitle = L["Auction loot, split the gold"],
            icon = ICON_PATH .. "achievement_guildperk_cashflow",
            preview = gdkpPreview,
            steps = {
                L["Create a session with |c00FFF569/gdkp|r"],
                L["Loot drops, you auction it -- gold goes into the pot"],
                L["Type |c00FFF569/gl ma|r or use the multi-auction icon in the GDKP window"],
                L["Recommended: auction your entire loot table in one go"],
                L["At the end the pot is split among all raiders"],
            },
            buttonText = L["Open GDKP"],
            action = function ()
                GL.Commands:call("gdkp");
            end,
        },
        {
            title = L["Soft Reserves"],
            subtitle = L["Players reserve items before the raid"],
            icon = ICON_PATH .. "softres",
            preview = softResPreview,
            steps = {
                L["Create a raid on |c00FFF569softres.it|r"],
                L["Import with |c00FFF569/gl sr|r -- data shows on all item tooltips"],
                L["Reserved items are highlighted when they drop"],
                L["Reservation details are displayed when you hover over an item"],
            },
            buttonText = L["Open Softres"],
            action = function ()
                GL.Commands:call("softreserves");
            end,
        },
        {
            title = L["Loot Council"],
            subtitle = L["Let a council vote on who gets the loot"],
            icon = BUTTON_ICON_PATH .. "council",
            preview = lootCouncilPreview,
            steps = {
                L["Add council members by name or guild rank in |c00FFF569/gl|r -> Loot Council"],
                L["Members vote with |c00FFF569+|r and |c00FFF569-|r in the roll window, even after the timer ends"],
                L["Rolls are sorted by votes, award messages and exports show them"],
            },
            buttonText = L["Set up Loot Council"],
            action = function ()
                GL.Settings:draw("LootCouncil");
            end,
        },
        {
            title = L["Autolooting"],
            subtitle = L["Funnel loot to the right player without clicking"],
            icon = "Interface/Icons/INV_Misc_Bag_10",
            preview = packMulePreview,
            steps = {
                L["Set rules by quality, name or type (e.g. greens to disenchanter)"],
                L["Hold |c00FFF569Shift|r while looting to temporarily skip rules"],
                L["Works with master loot and group loot"],
            },
            buttonText = L["Set up PackMule"],
            action = function ()
                GL.Settings:draw("PackMule");
            end,
        },
        {
            title = L["Auto Roll"],
            subtitle = L["Need, greed or pass without lifting a finger"],
            icon = "Interface/Icons/INV_Misc_Dice_02",
            preview = autoRollPreview,
            steps = {
                L["Search for items and assign need, greed or pass per item"],
                L["When a Gargul roll is announced, your roll happens automatically"],
                L["Only works with Gargul rolls, not group loot"],
            },
            buttonText = L["Set up Auto Roll"],
            action = function ()
                GL.Settings:draw("AutoRollRules");
            end,
        },
        {
            title = L["Thank You"],
            subtitle = L["Gargul is free thanks to our amazing community.\nConsider joining them if you like what it has to offer."],
            icon = "Interface/Icons/INV_Misc_Gift_01",
            preview = sponsorPreview,
            steps = {},
            build = changeLaterNote,
        },
    };
end

--- One slide: header, subtitle, preview card, steps and an optional action button
---
---@param Body table
---@param Config table
---@return table
local function buildSlide(Body, Config)
    local Slide = UI.Stack(Body):gap("md"):height(SLIDE_HEIGHT):shown(false);
    local Header = UI.Row(Slide):gap("md");

    UI.ItemIcon(Header):size(32, 32):texture(Config.icon);
    UI.Text(Header):text(Config.title):font("bold"):size("xl"):color("accent");
    UI.Text(Slide):text(Config.subtitle):color("muted"):fitHeight();

    if (Config.preview) then
        Config.preview(UI.Card(Slide, "vertical"):padding("md"):gap("sm"));
    end

    for _, step in ipairs(Config.steps or {}) do
        UI.Text(Slide):text("·  " .. step):fitHeight();
    end

    if (Config.buttonText) then
        UI.Button(Slide):text(Config.buttonText):variant("primary"):alignSelf("start"):onClick(Config.action);
    end

    if (Config.build) then
        Config.build(Slide);
    end

    return Slide;
end

--- Built once and reused
---
---@return table
function Onboarding:build()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("Onboarding", self.windowName):title(L["Quick start"]):width(WIDTH);
    table.insert(UISpecialFrames, self.windowName);

    -- The guide stays open while its buttons open other windows, keep it below them
    Window:SetFrameStrata("DIALOG");
    self.Window = Window;
    self.Slides = {};

    Window:HookScript("OnHide", function ()
        self.isVisible = false;
    end);

    for _, Config in ipairs(slideConfigs()) do
        table.insert(self.Slides, buildSlide(Window.Body, Config));
    end

    local Navigation = UI.Row(Window.Body):gap("sm");
    self.Back = UI.Button(Navigation):text(L["Back"]):onClick(function ()
        self:showSlide(self.currentSlide - 1);
    end);
    UI.Spacer(Navigation);
    self.Next = UI.Button(Navigation):text(L["Next"]):variant("primary"):onClick(function ()
        -- The reload has to come from a button click
        if (self.currentSlide == 1 and self.pendingLocale) then
            self:applyLocale(self.pendingLocale);
            return;
        end

        if (self.currentSlide >= #self.Slides) then
            self:close();
            return;
        end

        self:showSlide(self.currentSlide + 1);
    end);

    return Window;
end

--- Open the guide, on the first slide by default
---
---@param slide? number
---@return table
function Onboarding:open(slide)
    local Window = self:build();

    self.isVisible = true;
    self.pendingLocale = nil;
    self:refreshControls();
    self:showSlide(slide or 1);
    Window:Show();
    UI:flush();

    return Window;
end

---@return nil
function Onboarding:close()
    self.isVisible = false;

    if (self.Window) then
        self.Window:Hide();
    end
end

---@param index number
---@return nil
function Onboarding:showSlide(index)
    if (not self.Window) then
        return;
    end

    local total = #self.Slides;
    index = math.max(1, math.min(index, total));
    self.currentSlide = index;

    for i, Slide in ipairs(self.Slides) do
        Slide:shown(i == index);
    end

    self.Back:enabled(index > 1);
    self.Next:text(index == total and L["Done"] or L["Next"]);
    self.Window:title(("%s %d/%d"):format(L["Quick start"], index, total));
    UI:flush();
end

--- Reopen the guide after changing the chat language reloaded the UI
---
---@return nil
function Onboarding:_init()
    local reopen = GL.DB:get("Utility.reopenQuickStart");

    if (not reopen) then
        return;
    end

    local slide = tonumber(reopen) or 1;
    GL.DB:set("Utility.reopenQuickStart", nil);
    GL:after(2, nil, function ()
        self:open(slide);
    end);
end

GL:registerForInit(Onboarding, { "User", });
