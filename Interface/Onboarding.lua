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

local ICON_PATH = "Interface/AddOns/Gargul/Assets/Icons/";
local BUTTON_ICON_PATH = "Interface/AddOns/Gargul/Assets/Buttons/";

local Locale = GL.Interface.Locale; ---@type LocaleInterface

--- Remember the picked chat language, Next applies it
---
---@param locale string
---@return nil
function Onboarding:changeLocale(locale)
    self.pendingLocale = locale ~= Locale:current() and locale or nil;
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
    if (not self.Picker) then
        return;
    end

    Locale:refreshPicker(self.Picker, self.pendingLocale or Locale:current());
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
    UI.Text(Row):text(name):grow():themeColor("quality", quality);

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

    UI.Text(Header):text("[Betrayer of Humanity]"):font("bold"):themeColor("quality", "epic");
    UI.Chip(Header):text("SR"):variant("sr");

    UI.Text(Card):text(L["Soft reserved by:"]):color("muted");

    local Players = UI.Row(Card):gap("md");
    UI.Text(Players):text("WarriorGuy"):themeColor("class", "warrior");
    UI.Text(Players):text("HunterBob"):themeColor("class", "hunter");
    UI.Text(Players):text("PaladinJane"):themeColor("class", "paladin");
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

        UI.Text(Row):text(Entry.name):grow():themeColor("class", Entry.class);
        UI.Text(Row):text(Entry.roll):font("bold");
        UI.Text(Row):text(L["MS"]):color("muted");
        UI.Text(Row):text((L["%s votes"]):format(Entry.votes)):color("accent");
        UI.Button(Row):variant("outline"):glyph("plus"):size(16, 16);
        UI.Button(Row):variant("outline"):glyph("minus"):size(16, 16):enabled(Entry.votes > 0);
    end
end

--- A line per item quality with what happens to it
---
---@param Card table
---@param Rules table[] { quality, label, target, }
---@return nil
local function rulesPreview(Card, Rules)
    for _, Entry in ipairs(Rules) do
        local Row = UI.Row(Card):gap("md");

        UI.Text(Row):text(Entry.label):font("bold"):width(90):themeColor("quality", Entry.quality);
        UI.Text(Row):text("-->"):color("muted");
        UI.Text(Row):text(Entry.target);
    end
end

---@param Card table
---@return nil
local function packMulePreview(Card)
    rulesPreview(Card, {
        { quality = "uncommon", label = L["Uncommon"], target = L["Disenchanter"], },
        { quality = "rare", label = L["Rare"], target = "SELF", },
        { quality = "epic", label = L["Epic"], target = L["Master Looter"], },
    });
end

---@param Card table
---@return nil
local function gargulMasterLootPreview(Card)
    rulesPreview(Card, {
        { quality = "uncommon", label = L["Uncommon"], target = L["Random"], },
        { quality = "rare", label = L["Rare"], target = L["Self"], },
        { quality = "epic", label = L["Epic"], target = L["Assign"], },
    });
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

--- How to open the settings, then the /gl locale content: chat language and a preview tile per theme
---
---@param Slide table
---@return nil
local function themeSlide(Slide)
    local command = ("|c00%s%s|r"):format(GL.Data.Constants.commandHexColor, "/gl");

    UI.Text(UI.Card(Slide, "vertical"):padding("md"))
        :text((L["Type %s at any time to open Gargul's settings"]):format(command))
        :font("bold")
        :fitHeight();

    Onboarding.Picker = Locale:buildPicker(Slide, {
        notice = L["Clicking Next reloads your UI to switch the chat language"],
        onLocale = function (locale)
            Onboarding:changeLocale(locale);
        end,
        onTheme = function (name)
            Onboarding:changeTheme(name);
        end,
    });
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
            title = L["PackMule (master loot)"],
            subtitle = L["Funnel loot to the right player without clicking"],
            icon = "Interface/Icons/INV_Misc_Bag_10",
            preview = packMulePreview,
            -- Retail has no master loot
            hidden = GL.isRetail,
            steps = {
                L["Set rules by quality, item or name (e.g. greens to disenchanter)"],
                L["Hold |c00FFF569Shift|r while looting to temporarily skip rules"],
                L["Works while you master loot, group loot rolls are set up in Auto Roll"],
            },
            buttonText = L["Set up PackMule"],
            action = function ()
                GL.Settings:draw("PackMule");
            end,
        },
        {
            title = L["Gargul Master Loot"],
            subtitle = L["Decide who gets what while your group uses group loot"],
            icon = "Interface/Icons/INV_Misc_Coin_01",
            preview = gargulMasterLootPreview,
            steps = {
                L["Pick what happens by quality or item: random, to you or assigned by hand"],
                L["Start it with |c00FFF569/gl gml|r, you need lead or assist"],
                L["Everyone in the group needs Gargul and has to accept."],
            },
            buttonText = L["Set up Gargul Master Loot"],
            action = function ()
                GL.Settings:draw("GargulMasterLoot");
            end,
        },
        {
            title = L["Auto Roll"],
            subtitle = L["Need, greed or pass without lifting a finger"],
            icon = "Interface/Icons/INV_Misc_Dice_02",
            preview = autoRollPreview,
            steps = {
                L["Pick need, greed or pass by quality, item or name"],
                L["Works on Gargul rolls and group loot, each can be turned on separately"],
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
            build = function (Slide)
                Locale:changeLaterNote(Slide);
            end,
        },
        {
            title = L["Bonus Features"],
            subtitle = L["Gargul has a few tricks up its sleeve that you might not be aware of. Have a looksy!"],
            icon = ICON_PATH .. "gargul",
            build = function (Slide)
                GL.Interface.BonusFeatures:buildTiles(Slide, { identifier = "QuickStart", compact = true, });
            end,
        },
    };
end

--- One slide: header, subtitle, preview card, steps and an optional action button
---
---@param Body table
---@param Config table
---@return table
local function buildSlide(Body, Config)
    local Slide = UI.Stack(Body):gap("md"):height(UI:theme().Windows.onboardingSlideHeight):shown(false);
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

    local Window = UI.Window("Onboarding", self.windowName):title(L["Quick start"]):width(UI:theme().Windows.onboardingWidth);
    Window:escape();

    -- The guide stays open while its buttons open other windows, keep it below them
    Window:SetFrameStrata("DIALOG");
    self.Window = Window;
    self.Slides = {};

    Window:onHidden(function ()
        self.isVisible = false;
    end);

    -- The theme can also change in the settings while the guide is open
    Window:onThemeChange(function ()
        self:refreshControls();
    end);

    for _, Config in ipairs(slideConfigs()) do
        if (not Config.hidden) then
            table.insert(self.Slides, buildSlide(Window.Body, Config));
        end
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
