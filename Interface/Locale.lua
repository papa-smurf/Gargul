local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

--- The chat language and window theme picker, shown the first time a player types /gl
--- Its content is also the first slide of the quick start guide (/gl start)
---@class LocaleInterface
local Locale = {
    ---@type table|nil
    Window = nil,
    forwardToSettings = false,
    originalTheme = nil,
    saved = false,
    selectedLocale = "enUS",
};
GL.Interface.Locale = Locale; ---@type LocaleInterface

---@return table[]
local function locales()
    return {
        { key = "enUS", label = L["English"], },
        { key = "deDE", label = L["German"], },
        { key = "frFR", label = L["French"], },
        { key = "esES", label = L["Spanish (Spain)"], },
        { key = "esMX", label = L["Spanish (Mexico)"], },
        { key = "itIT", label = L["Italian"], },
        { key = "ptBR", label = L["Portuguese"], },
        { key = "ruRU", label = L["Russian"], },
        { key = "koKR", label = L["Korean"], },
        { key = "zhCN", label = L["Chinese (China)"], },
        { key = "zhTW", label = L["Chinese (Taiwan)"], },
    };
end

--- The chat languages as { value, text } options for a UI.Select
---
---@return table[]
function Locale:options()
    local Options = {};

    for _, Entry in ipairs(locales()) do
        table.insert(Options, { value = Entry.key, text = Entry.label, });
    end

    return Options;
end

---@return string
function Locale:current()
    return Settings:get("chatLocale") or "enUS";
end

--[[ PICKER ]]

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

--- The animated border of highlighted loot around the active theme's tile
---
---@param Tile table
---@return nil
local function updateTileGlow(Tile)
    local Glow = Tile.Glow;

    if (not Tile.isSelected) then
        GL:stopHighlight(Glow);
        return;
    end

    -- The dashes can't be longer than the tile, so wait until it has a size
    if (Tile:GetWidth() <= 1 or Tile:GetHeight() <= 1) then
        return;
    end

    local pixel = UI:pixel(Tile);
    local function pixels(size)
        return math.floor(size / pixel + .5);
    end

    -- Drawn in whole screen pixels, otherwise some sides end up thinner than others
    Glow:SetScale(pixel);
    Glow:SetSize(pixels(Tile:GetWidth()), pixels(Tile:GetHeight()));

    local Style = Tile:theme().ThemePicker;
    local Details = Style.glow;
    GL:startHighlight(Glow, Style.active, {
        dots = Details.dots,
        speed = Details.speed,
        length = pixels(Details.length),
        width = math.max(1, math.ceil(Details.width / pixel - .01)),
        offsetX = pixels(Details.offsetX),
        offsetY = pixels(Details.offsetY),
    });
end

--- Looks like a small window of its theme, the active one gets a glow around it
---
---@param Tile table
---@param Theme table
---@return nil
local function styleThemeTile(Tile, Theme)
    local Style = Theme.Window;

    Tile.Surface:shape(Style.radius, Style.plainTexture or Style.texture);
    Tile.Surface:colors(Style.fill, Style.ring);
    Tile:padding(Style.inset + UI:space("sm"));
    updateTileGlow(Tile);
end

--- A mini roll window drawn in the given theme, with a button in the active theme below it to pick it
---
---@param Parent table
---@param name string
---@param onPick function Called with the theme name
---@return table
local function themeTile(Parent, name, onPick)
    local Column = UI.Stack(Parent):gap("sm"):grow(true, 0);
    local Tile = UI.Card(Column, "vertical"):gap("sm"):grow();

    Tile.Glow = CreateFrame("Frame", nil, Tile);
    Tile.Glow:SetPoint("TOPLEFT", Tile, "TOPLEFT");
    Tile.applyStyle = styleThemeTile;
    Tile:pinTheme(name);

    local function pick()
        onPick(name);
    end

    Tile:EnableMouse(true);
    Tile:SetScript("OnMouseUp", pick);
    Tile:SetScript("OnSizeChanged", updateTileGlow);

    local Item = UI.Row(Tile):gap("sm");
    UI.ItemIcon(Item):size(28, 28):texture("Interface/Icons/INV_Sword_39");
    UI.Text(Item):text("Betrayer of Humanity"):font("bold"):grow():themeColor("quality", "epic");

    UI.ProgressBar(Tile):value(.65);

    local Rolls = UI.Row(Tile):gap("xs");
    UI.Button(Rolls):text(L["MS"]):variant("primary"):grow(true, 0):onClick(pick);
    UI.Button(Rolls):text(L["OS"]):grow(true, 0):onClick(pick);
    UI.Button(Rolls):text(L["Pass"]):onClick(pick);

    Tile.name = name;
    Tile.Pick = UI.Button(Column):onClick(pick);

    return Tile;
end

--- A preview tile per theme, next to each other
---
---@param Parent table
---@param onPick function Called with the theme name
---@return table<string, table> Tiles By theme name
function Locale:buildThemeTiles(Parent, onPick)
    local Row = UI.Row(Parent):gap("md"):align("stretch");
    local Tiles = {};

    for _, name in ipairs(UI:themes()) do
        Tiles[name] = themeTile(Row, name, onPick);
    end

    return Tiles;
end

--- Mark the active theme
---
---@param Tiles table<string, table>
---@return nil
function Locale:refreshThemeTiles(Tiles)
    local active = UI.themeName or UI:theme().name;

    for name, Tile in pairs(Tiles) do
        Tile.isSelected = name == active;
        Tile.Pick
            :text((L["Use theme: %s"]):format(Tile.name))
            :variant(Tile.isSelected and "primary" or "default");
        Tile:restyle();
    end
end

--- Where to change the language and theme later
---
---@param Parent table
---@return table
function Locale:changeLaterNote(Parent)
    local Card = UI.Card(Parent, "vertical"):padding("md");
    local command = ("|c00%s%s|r"):format(GL.Data.Constants.commandHexColor, "/gl locale");

    UI.Text(Card):text((L["Change the language and theme at any time with %s"]):format(command)):fitHeight();

    return Card;
end

--- Chat language select and a preview tile per theme
---
---@param Parent table
---@param Options table { onLocale = function (locale), onTheme = function (name), notice = string, perCharacter? = boolean, }
---@return table Picker { Select, Notice, PerCharacter?, ThemeTiles, }
function Locale:buildPicker(Parent, Options)
    local Picker = {};
    local Sections = UI.Stack(Parent):gap("xl");

    local Language = section(
        Sections,
        L["Chat language"],
        L["Only for the messages Gargul posts in chat. Gargul's windows use your game language, set in the Battle.net app"]
    );
    Picker.Select = UI.Select(Language)
        :options(self:options())
        :value(self:current())
        :width(220)
        :alignSelf("start")
        :onChange(function (_, locale)
            Options.onLocale(locale);
        end);

    if (Options.perCharacter) then
        Picker.PerCharacter = UI.Checkbox(Language)
            :text(L["Only for this character"])
            :tooltip(L["Other characters keep using the account-wide language"])
            :alignSelf("start");
    end

    Picker.Notice = UI.Text(Language)
        :text(Options.notice)
        :size("sm")
        :color("accent")
        :fitHeight()
        :shown(false);

    local Theme = section(Sections, L["Window theme"], L["Changes how Gargul's windows look"]);
    Picker.ThemeTiles = self:buildThemeTiles(Theme, Options.onTheme);

    self:changeLaterNote(Sections);

    return Picker;
end

--- Show the picked language and mark the active theme
---
---@param Picker table
---@param locale string
---@return nil
function Locale:refreshPicker(Picker, locale)
    Picker.Select:value(locale);
    Picker.Notice:shown(locale ~= self:current());
    self:refreshThemeTiles(Picker.ThemeTiles);
end

--[[ WINDOW ]]

---@param forwardToSettings? any Open the settings after saving
---@return table
function Locale:open(forwardToSettings)
    self.forwardToSettings = forwardToSettings ~= nil;
    self.saved = false;
    self.selectedLocale = self:current();
    self.originalTheme = UI:theme().name;

    local Window = self:build();

    self.Picker.PerCharacter:checked(Settings:isPerCharacter("chatLocale"));
    self:refreshPicker(self.Picker, self.selectedLocale);
    Window:Show();
    UI:flush();

    return Window;
end

---@return nil
function Locale:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return nil
function Locale:save()
    local perCharacter = self.Picker.PerCharacter:isChecked();

    self.saved = true;
    UI:activateTheme(UI.themeName or UI:theme().name, true);

    -- A per-character override starts from the current value, so there has to be one
    if (perCharacter and not Settings:get("chatLocale")) then
        Settings:set("chatLocale", "enUS", true);
    end

    Settings:setPerCharacter("chatLocale", perCharacter, true);
    self:close();

    -- Reloads the UI when the chat language changed
    Settings:set("chatLocale", self.selectedLocale);

    if (self.forwardToSettings) then
        self.forwardToSettings = false;
        Settings:draw();
    end
end

--- The window is built once and reused
---
---@return table
function Locale:build()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("Locale", "GargulUI_Locale_Window"):title(L["Language and theme"]):width(UI:theme().Windows.localeWidth);
    Window:escape();
    self.Window = Window;

    -- Closing without saving undoes the theme preview
    Window:onHidden(function ()
        if (not self.saved and self.originalTheme and UI:theme().name ~= self.originalTheme) then
            UI:activateTheme(self.originalTheme);
        end
    end);

    self.Picker = self:buildPicker(Window.Body, {
        notice = L["Saving reloads your UI to switch the chat language"],
        perCharacter = true,
        onLocale = function (locale)
            self.selectedLocale = locale;
            self:refreshPicker(self.Picker, locale);
        end,
        onTheme = function (name)
            UI:activateTheme(name);
            self:refreshPicker(self.Picker, self.selectedLocale);
        end,
    });

    local Footer = UI.Row(Window.Body):gap("sm");
    UI.Spacer(Footer);
    UI.Button(Footer):text(L["Cancel"]):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):variant("primary"):text(L["Save"]):onClick(function ()
        self:save();
    end);

    return Window;
end
