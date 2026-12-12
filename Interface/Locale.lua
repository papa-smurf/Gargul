local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

--- The chat language and window theme picker, shown the first time a player types /gl
---@class LocaleInterface
local Locale = {
    ---@type table|nil
    Window = nil,
    forwardToSettings = false,
    originalTheme = nil,
    saved = false,
    selectedLocale = "enUS",
    selectedTheme = nil,
};
GL.Interface.Locale = Locale; ---@type LocaleInterface

local WIDTH = 440;
local COLUMNS = 3;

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

---@return table[]
local function themes()
    local Themes = {};

    for _, name in ipairs(UI:themes()) do
        table.insert(Themes, { key = name, label = name, });
    end

    return Themes;
end

---@return string
local function currentLocale()
    return Settings:get("chatLocale") or "enUS";
end

---@param forwardToSettings? any Open the settings after saving
---@return table
function Locale:open(forwardToSettings)
    self.forwardToSettings = forwardToSettings ~= nil;
    self.saved = false;
    self.selectedLocale = currentLocale();
    self.originalTheme = UI:theme().name;
    self.selectedTheme = self.originalTheme;

    local Window = self:build();

    self.PerCharacter:checked(Settings:isPerCharacter("chatLocale"));
    self:refresh();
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
    local perCharacter = self.PerCharacter:isChecked();

    self.saved = true;
    UI:activateTheme(self.selectedTheme, true);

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

--- Mark the picked language and theme, and warn when saving will reload
---
---@return nil
function Locale:refresh()
    for key, Button in pairs(self.LocaleButtons) do
        Button:variant(key == self.selectedLocale and "primary" or "default");
    end

    for key, Button in pairs(self.ThemeButtons) do
        Button:variant(key == self.selectedTheme and "primary" or "default");
    end

    if (self.selectedLocale ~= currentLocale()) then
        self.Notice:text(L["Saving reloads your UI to switch the chat language"]):color("accent");
    else
        self.Notice:text((L["Change this at any time with %s"]):format("/gl locale")):color("muted");
    end
end

--- Equally wide buttons, COLUMNS per row
---
---@param Parent table
---@param Entries table[] { key, label }
---@param onClick function Called with the clicked entry's key
---@return table<string, table> Buttons by key
local function buttonGrid(Parent, Entries, onClick)
    local Grid = UI.Stack(Parent):gap("xs");
    local Buttons, Row = {}, nil;

    for index, Entry in ipairs(Entries) do
        if (index % COLUMNS == 1) then
            Row = UI.Row(Grid):gap("xs");
        end

        Buttons[Entry.key] = UI.Button(Row):text(Entry.label):grow(true, 0):onClick(function ()
            onClick(Entry.key);
        end);
    end

    -- Fill up the last row so its buttons are as wide as the others
    for _ = 1, (COLUMNS - #Entries % COLUMNS) % COLUMNS do
        UI.Spacer(Row):grow(true, 0);
    end

    return Buttons;
end

--- The window is built once and reused
---
---@return table
function Locale:build()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("Locale", "GargulUI_Locale_Window"):title(L["Language and theme"]):width(WIDTH);
    table.insert(UISpecialFrames, "GargulUI_Locale_Window");
    self.Window = Window;

    -- Closing without saving undoes the theme preview
    Window:HookScript("OnHide", function ()
        if (not self.saved and self.originalTheme and UI:theme().name ~= self.originalTheme) then
            UI:activateTheme(self.originalTheme);
        end
    end);

    local Body = Window.Body;

    local Language = UI.Stack(Body):gap("sm");
    UI.Text(Language):text(L["Chat language"]):font("bold");
    UI.Text(Language):text(L["Gargul posts its chat messages in this language"]):size("sm"):color("muted");
    self.LocaleButtons = buttonGrid(Language, locales(), function (key)
        self.selectedLocale = key;
        self:refresh();
    end);
    self.PerCharacter = UI.Checkbox(Language)
        :text(L["Only for this character"])
        :tooltip(L["Other characters keep using the account-wide language"])
        :alignSelf("start");

    local Theme = UI.Stack(Body):gap("sm");
    UI.Text(Theme):text(L["Window theme"]):font("bold");
    UI.Text(Theme):text(L["Changes how Gargul's windows look"]):size("sm"):color("muted");
    self.ThemeButtons = buttonGrid(Theme, themes(), function (key)
        self.selectedTheme = key;
        UI:activateTheme(key);
        self:refresh();
    end);

    self.Notice = UI.Text(Body):size("sm");

    local Footer = UI.Row(Body):gap("sm");
    UI.Spacer(Footer);
    UI.Button(Footer):text(L["Cancel"]):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):variant("primary"):text(L["Save"]):onClick(function ()
        self:save();
    end);

    return Window;
end
