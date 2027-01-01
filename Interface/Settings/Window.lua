---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

--[[ SETTINGS WINDOW (/gl settings)

    Search on top, sections and pages on the left, one scrolling page on the right. Pages are built once
    from their definitions (Interface/Settings/Pages/*.lua) and every change saves right away. Pages that
    aren't rebuilt yet open the old settings window (Settings:draw), closing that comes back here.
]]

---@class SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.defaultPageID = "gettingStarted";
SettingsWindow.Views = {};
SettingsWindow.NavItems = {};
SettingsWindow.SearchRows = {};
SettingsWindow.SearchGroups = {};

-- Cleanup per page that has to run whenever the window hides (item pickers, timers), keyed by page
SettingsWindow.OnClosed = {};

local LISTENER = "SettingsWindowSettingChangedListener";
local PROFILES_LISTENER = "SettingsWindowProfilesChangedListener";
local MINIMUM_SEARCH_LENGTH = 3; -- Characters, fewer shows the page you were on

--[[ SIDEBAR ITEMS ]]

---@class SettingsNavItem
local NavItem = {};

---@param selected boolean
---@return table
function NavItem:selected(selected)
    self.isSelected = selected;

    return self:restyle();
end

---@param Theme table
---@return nil
function NavItem:applyStyle(Theme)
    local Style = Theme.Settings;

    UI:styleRow(self, self.isSelected);

    UI:applyFont(self.Label, "regular", Style.navSize);
    local color = Style.navText;

    if (self.isSelected) then
        color = Style.navSelectedText;
    end

    self.Label:SetTextColor(unpack(color));
    self.Label:ClearAllPoints();
    self.Label:SetPoint("LEFT", self, "LEFT", UI:space(Style.navPaddingX), 0);
    self.Label:SetPoint("RIGHT", self, "RIGHT", -UI:space("xs"), 0);
end

---@return number, number
function NavItem:naturalSize()
    return self.fixedWidth or 1, self.fixedHeight or UI:theme().Settings.navItemHeight;
end

---@param Parent table
---@param Page table
---@return table
local function createNavItem(Parent, Page)
    local Frame = CreateFrame("Button", nil, Parent);

    Frame.hoverStyle = true;
    UI:rowBackground(Frame, 2);
    Frame.Label = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Label:SetJustifyH("LEFT");
    Frame.Label:SetWordWrap(false);

    UI:adopt(Frame, Parent, NavItem);
    UI:enableWidgetScripts(Frame);

    Frame:restyle();
    Frame.Label:SetText(Page.title);

    return Frame;
end

--[[ OPEN AND CLOSE ]]

---@return boolean
function SettingsWindow:isOpen()
    return self.Window ~= nil and self.Window:IsShown();
end

--- Open the window. A page id, setting id or section name opens that, anything else is searched for
---
---@param argument? string
---@param onClose? function Runs once after the window closes, e.g. to reopen the window it was opened from
---@return nil
function SettingsWindow:open(argument, onClose)
    -- A closed window can't have a callback waiting, unless it closed while the interface was hidden
    if (onClose or not self:isOpen()) then
        self.onClose = onClose;
    end

    self.ReturnWindow = nil;

    local Window = self:build();
    Window:Show();
    Window:Raise();

    argument = strtrim(argument or "");
    if (argument ~= "") then
        local Page, Setting = self:resolve(argument);

        if (Page) then
            self:showPage(Page.id, Setting and Setting.id);
        else
            self.Search:text(argument);
            self:openSearch(argument);
        end
    elseif (not GL:empty(self.Search:getText())) then
        self:openSearch(self.Search:getText());
    else
        self:showPage(self.currentPageID or self.defaultPageID);
    end

    UI:flush();
end

---@return nil
function SettingsWindow:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

--- Close the settings for another window, they come back on the same page once that window hides
---
---@param open function Opens the other window and returns it
---@return nil
function SettingsWindow:handOff(open)
    self:close();

    local Window = open();

    if (not Window or not Window:IsShown()) then
        return;
    end

    self.ReturnWindow = Window;

    if (Window.returnsToSettings) then
        return;
    end

    -- Hooks can't be removed, the hook stays and only acts while this window is the one to return from
    Window.returnsToSettings = true;
    Window:HookScript("OnHide", function (Hidden)
        if (self.ReturnWindow == Hidden and not Hidden:IsShown()) then
            self:open();
        end
    end);
end

--- Also runs when the whole interface comes back after Alt-Z
---
---@return nil
function SettingsWindow:shown()
    GL.Events:register(LISTENER, "GL.SETTING_CHANGED", function (_, key)
        -- Switching profiles changes many settings at once, the view refreshes once afterwards
        if (not GL.Settings.switchingProfile) then
            self:refreshView(key);
        end
    end);
    GL.Events:register(PROFILES_LISTENER, "GL.SETTINGS_PROFILES_CHANGED", function ()
        self:refreshProfiles();
        self:refreshView();
    end);

    self:refreshProfiles();
    self:refreshView();
end

--- Runs however the window got hidden (close button, escape, the old settings opening)
---
---@return nil
function SettingsWindow:closed()
    GL.Events:unregister(LISTENER);
    GL.Events:unregister(PROFILES_LISTENER);

    -- Still shown means the whole interface was hidden (Alt-Z)
    if (self.Window:IsShown()) then
        return;
    end

    for _, release in pairs(self.OnClosed) do
        release();
    end

    local onClose = self.onClose;
    self.onClose = nil;

    if (onClose) then
        onClose();
    end
end

--[[ BUILD ]]

---@return table
function SettingsWindow:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().Settings;

    local Window = UI.Window("SettingsWindow", "GargulUI_Settings_Window")
        :title(L["Gargul settings"])
        :width(Style.width);
    self.Window = Window;
    Window:escape();
    Window:HookScript("OnShow", function ()
        self:shown();
    end);
    Window:HookScript("OnHide", function ()
        self:closed();
    end);

    -- Search and the reload notice
    local Top = UI.Row(Window.Body):gap("sm");
    self.Search = UI.Input(Top):search():width(Style.searchWidth):placeholder(L["Search settings"]);
    self.Search:onChange(function (_, text)
        self:search(text);
    end);
    self.Search:onSubmit(function ()
        self.Search:clearFocus();
    end);
    self.ClearSearch = UI.Button(Top):glyph("close"):tooltip(L["Clear"]):shown(false):onClick(function ()
        self.Search:text(""):clearFocus();
        self:search("");
    end);

    local applyClearStyle = self.ClearSearch.applyStyle;
    self.ClearSearch.applyStyle = function (Button, Theme)
        Button.variantName = Theme.Settings.clearVariant;
        applyClearStyle(Button, Theme);
    end;
    self.ClearSearch:restyle();
    UI.Spacer(Top);

    self.Notice = UI.Card(Top):padding("xs", "sm"):gap("sm"):shown(false);
    self.Notice.applyStyle = function (Notice, Theme)
        Notice.Surface:shape(Theme.Card.radius, Theme.Card.texture);
        Notice.Surface:colors(Theme.Settings.notice, Theme.Settings.noticeRing);
    end;
    self.Notice:restyle();
    UI.Text(self.Notice):text(L["Some changes need a /reload"]):size("sm");
    UI.Button(self.Notice):text(L["Reload"]):variant("primary"):onClick(function ()
        GL.ReloadUI();
    end);

    self:buildProfiles(Top);

    -- Sidebar and page
    local Main = UI.Row(Window.Body):gap("lg"):align("start");
    self.Nav = UI.Scroll(Main):width(Style.navWidth):height(Style.height);
    self.Nav.Content:gap("xxs");
    self.Page = UI.Scroll(Main):height(Style.height):grow();
    self.Page.Content:gap(Style.pageGap);

    for index, Section in ipairs(self.Sections) do
        if (index > 1) then
            UI.Spacer(self.Nav.Content):height(UI:space(Style.sectionGap)):grow(false);
        end

        local SectionTitle = UI.Row(self.Nav.Content):gap("sm");
        UI.ItemIcon(SectionTitle):size(Style.sectionIconSize, Style.sectionIconSize):texture(Section.icon);
        UI.Text(SectionTitle):text(Section.title):font("bold"):size(Style.sectionSize):themeColor("Settings", "sectionColor"):grow():tooltipWhenCut();

        for _, Page in ipairs(Section.Pages) do
            local Item = createNavItem(self.Nav.Content, Page);
            Item.SectionTitle = SectionTitle;
            Item:onClick(function ()
                self.Search:text("");
                self.ClearSearch:shown(false);
                self:showPage(Page.id);
            end);
            self.NavItems[Page.id] = Item;
        end
    end

    self.SearchView = UI.Stack(self.Page.Content):gap(Style.pageGap):shown(false);
    self.NoResults = UI.Text(self.SearchView):color("muted"):fitHeight();

    return Window;
end

--[[ PROFILES ]]

---@param Parent table
---@return nil
function SettingsWindow:buildProfiles(Parent)
    local Settings = GL.Settings;

    UI.Text(Parent):text(("%s:"):format(L["Profile"])):color("muted");
    self.ProfileSelect = UI.Select(Parent):width(UI:theme().Settings.profileWidth):onChange(function (_, id)
        if (id ~= Settings:activeProfileID()) then
            self:changeProfiles(function ()
                Settings:switchProfile(id);
            end);
        end
    end):tooltip({
        L["Settings profile"],
        L["A profile holds all of your settings, every character can use any profile. Window positions and scales, the theme and Auto roll profiles are the same in every profile"],
    });

    local Menu = UI.Menu();
    local MenuButton = UI.Button(Parent):glyph("menu"):variant("outline"):tooltip(L["Manage profiles"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);

    Menu:item(L["Create profile"], function ()
        self:askProfileName(L["Create profile"], "", function (name)
            return self:changeProfiles(function ()
                return Settings:createProfile(name);
            end);
        end);
    end):tooltip(L["Starts with every setting at its default"]);

    Menu:item(L["Copy profile"], function ()
        self:askProfileName(L["Copy profile"], ("%s %s"):format(Settings:activeProfile().name, L["(copy)"]), function (name)
            return self:changeProfiles(function ()
                return Settings:createProfile(name, Settings:activeProfileID());
            end);
        end);
    end);

    Menu:item(L["Rename profile"], function ()
        self:askProfileName(L["Rename profile"], Settings:activeProfile().name, function (name)
            return Settings:renameProfile(Settings:activeProfileID(), name);
        end);
    end);

    Menu:item(L["Share profile"], function ()
        GL.SettingsShare:share();
    end):tooltip(L["Send the settings of this profile to another player. Hotkeys, minimap button clicks, the chat language and troubleshooting options stay out"]);

    local Delete = Menu:item(L["Delete profile"], function ()
        local id, Profile = Settings:activeProfileID(), Settings:activeProfile();

        GL.Interface.Dialogs.PopupDialog:open({
            question = ("%s %s"):format(L["Delete profile \"%s\"?"]:format(Profile.name), L["Characters that use it go back to the Default profile"]),
            OnYes = function ()
                self:changeProfiles(function ()
                    Settings:deleteProfile(id);
                end);
            end,
        });
    end);

    Menu:onOpen(function ()
        Delete:shown(Settings:activeProfileID() ~= "default");
    end);
end

--- A profile name, a taken name keeps the dialog's question and warns
---
---@param question string
---@param value string
---@param save function (name) Returns something truthy when it worked
---@return nil
function SettingsWindow:askProfileName(question, value, save)
    GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
        question = question,
        inputValue = value,
        focus = true,
        selected = true,
        OnYes = function (name)
            name = strtrim(name or "");

            if (name ~= "" and not save(name)) then
                GL:warning(L["A profile with that name already exists."]);
            end
        end,
    });
end

--- Run a change that may switch profiles, the reload notice shows when a setting that needs one changed
---
---@param change function
---@return any What change returned
function SettingsWindow:changeProfiles(change)
    local Rows = SettingsWindow.Rows;
    local ReloadSettings = {};

    for _, Section in ipairs(self.Sections) do
        for _, Page in ipairs(Section.Pages) do
            for _, Setting in ipairs(self:pageSettings(Page)) do
                if (Setting.reload and Rows:hasValue(Setting)) then
                    ReloadSettings[Setting] = Rows:value(Setting);
                end
            end
        end
    end

    local chatLocale = GL.Settings:get("chatLocale") or "enUS";
    local result = change();

    if ((GL.Settings:get("chatLocale") or "enUS") ~= chatLocale) then
        self:needsReload();
    end

    for Setting, before in pairs(ReloadSettings) do
        if (not Rows:sameValue(before, Rows:value(Setting))) then
            self:needsReload();
            break;
        end
    end

    return result;
end

---@return nil
function SettingsWindow:refreshProfiles()
    if (not self.ProfileSelect) then
        return;
    end

    local Options = {};
    for _, Profile in ipairs(GL.Settings:profiles()) do
        tinsert(Options, { value = Profile.id, text = Profile.name, });
    end

    self.ProfileSelect:options(Options):value(GL.Settings:activeProfileID());
end

--[[ PAGES ]]

--- The title, a card per group and a row per setting, built the first time the page shows
---
---@param Page table
---@return table
function SettingsWindow:view(Page)
    if (self.Views[Page.id]) then
        return self.Views[Page.id];
    end

    local Style = UI:theme().Settings;
    local View = UI.Stack(self.Page.Content):gap(Style.pageGap);
    View.Rows = {};

    local Header = UI.Row(View):gap("sm");
    -- As tall as its buttons, so the title sits at the same height on pages without any
    Header.applyStyle = function (Row, Theme)
        Row:height(Theme.Button.height);
    end;
    Header:restyle();
    UI.Text(Header):text(Page.headerTitle or Page.title):font("bold"):size(Style.pageTitleSize):themeColor("Settings", "pageTitleColor"):grow();

    if (Page.description) then
        UI.Text(View):text(Page.description):themeColor("Settings", "descriptionColor"):fitHeight();
    end

    local Related = Page.seeAlso and self:findPage(Page.seeAlso.page);
    if (Related) then
        local SeeAlso = UI.Card(View):padding("sm", "md"):gap("sm");
        SeeAlso.applyStyle = function (Card, Theme)
            Card.Surface:shape(Theme.Card.radius, Theme.Card.texture);
            Card.Surface:colors(Theme.Settings.notice, Theme.Settings.noticeRing);
        end;
        SeeAlso:restyle();
        UI.Text(SeeAlso):text(Page.seeAlso.text):font("bold"):wrap(true):fitHeight():grow();
        UI.Button(SeeAlso):text(("%s  >"):format(Related.title)):variant("primary"):onClick(function ()
            self:showPage(Related.id);
        end);
    end

    if (Page.error) then
        View.Error = self:buildError(View, Page.error);
    end

    for _, Action in ipairs(Page.Actions or {}) do
        UI.Button(Header):text(Action.text):onClick(Action.onClick);
    end

    local hasValues = false;

    for _, Group in ipairs(Page.Groups or {}) do
        for _, Setting in ipairs(Group.Settings or {}) do
            hasValues = hasValues or (SettingsWindow.Rows:hasValue(Setting) and not Setting.noReset);
        end
    end

    if (GL.SettingsShare:pageKeys(Page)[1]) then
        UI.Button(Header):text(L["Share this page"]):tooltip(L["Send the settings on this page to another player"]):onClick(function ()
            GL.SettingsShare:share(Page.id);
        end);
    end

    if (hasValues) then
        UI.Button(Header):text(L["Reset this page"]):onClick(function ()
            GL.Interface.Dialogs.PopupDialog:open({
                question = L["Set everything on \"%s\" back to its default?"]:format(Page.title),
                OnYes = function ()
                    self:resetPage(Page);
                end,
            });
        end);
    end

    for _, Group in ipairs(Page.Groups or {}) do
        local Card = UI.Card(View, "vertical"):padding(Style.cardPadding):gap(Style.rowGap);

        if (Group.title) then
            local Title = UI.Row(Card):gap("xs");
            UI.Text(Title):text(Group.title):font("bold"):size(Style.cardTitleSize):themeColor("Settings", "cardTitleColor");

            if (Group.help) then
                UI.Help(Title):tooltip(Group.help);
            end
        end

        for _, Setting in ipairs(Group.Settings or {}) do
            local Row = SettingsWindow.Rows:build(Card, Setting);
            Row.Card = Card;
            table.insert(View.Rows, Row);
        end
    end

    self.Views[Page.id] = View;

    return View;
end

--- A red card that shows while something on the page is wrong, with a button to the setting it clashes with
---
---@param Parent table
---@param Definition table { text = function () return string|nil end, setting = string }
---@return table
function SettingsWindow:buildError(Parent, Definition)
    local Card = UI.Card(Parent):variant("danger"):padding("md", "lg"):gap("md"):shown(false);
    local Text = UI.Text(Card):font("bold"):color("danger"):wrap(true):fitHeight():grow();
    local _, Page = self:findSetting(Definition.setting);

    if (Page) then
        UI.Button(Card):text(("%s  >"):format(Page.title)):onClick(function ()
            self:showSetting(Definition.setting);
        end);
    end

    Card.refresh = function ()
        local message = Definition.text();

        Text:text(message or "");
        Card:shown(message ~= nil);
    end;

    return Card;
end

---@param Page table
---@return nil
function SettingsWindow:resetPage(Page)
    for _, Group in ipairs(Page.Groups or {}) do
        for _, Setting in ipairs(Group.Settings or {}) do
            SettingsWindow.Rows:reset(Setting);
        end
    end
end

--- Show a page, scrolled to (and highlighting) a setting when given, or what turns it on when it's hidden
---
---@param pageID string
---@param settingID? string
---@return nil
function SettingsWindow:showPage(pageID, settingID)
    local Page = self:findPage(pageID) or self:findPage(self.defaultPageID);

    self:build();
    self.currentPageID = Page.id;
    self.SearchView:shown(false);

    for id, View in pairs(self.Views) do
        View:shown(id == Page.id);
    end

    local View = self:view(Page);
    View:shown(true);
    self.CurrentRows = View.Rows;
    self:refreshView();
    self:selectNavItem(Page.id);

    self.Page:scrollToTop();

    if (settingID) then
        local Setting = self:findSetting(settingID);
        settingID = Setting and SettingsWindow.Rows:reachable(Setting).id or settingID;

        for _, Row in ipairs(View.Rows) do
            if (Row.Setting.id == settingID) then
                self.Page:reveal(Row);
                Row:highlight();
                break;
            end
        end
    end
end

---@param settingID string
---@return nil
function SettingsWindow:showSetting(settingID)
    local _, Page = self:findSetting(settingID);

    if (Page) then
        self.Search:text("");
        self.ClearSearch:shown(false);
        self:showPage(Page.id, settingID);
    end
end

---@param pageID string|nil
---@return nil
function SettingsWindow:selectNavItem(pageID)
    for id, Item in pairs(self.NavItems) do
        Item:selected(id == pageID);
    end

    local Item = pageID and self.NavItems[pageID];
    if (not Item) then
        return;
    end

    -- Nothing has a position yet the first time the window opens
    UI:flush();

    if (not self:isInNavView(Item)) then
        self.Nav:reveal(Item.SectionTitle);
    end

    -- Too far below its section title
    if (not self:isInNavView(Item)) then
        self.Nav:reveal(Item);
    end
end

---@param Item table
---@return boolean
function SettingsWindow:isInNavView(Item)
    local top, bottom = Item:GetTop(), Item:GetBottom();
    local viewTop, viewBottom = self.Nav:GetTop(), self.Nav:GetBottom();

    return top ~= nil and viewTop ~= nil and top <= viewTop and bottom >= viewBottom;
end

--- Read every shown row again, custom rows only when their own setting changed
---
---@param key? string The setting that changed
---@return nil
function SettingsWindow:refreshView(key)
    if (not self:isOpen() or not self.CurrentRows) then
        return;
    end

    local CardHasRows = {};

    for _, Row in ipairs(self.CurrentRows) do
        if (Row.Setting.type ~= "custom" or not key or Row.Setting.id == key or self:watches(Row.Setting, key)) then
            Row:refresh();
        end

        if (Row.Card) then
            CardHasRows[Row.Card] = CardHasRows[Row.Card] or Row:IsShown();
        end
    end

    -- Don't leave a title behind when everything below it is hidden
    for Card, hasRows in pairs(CardHasRows) do
        Card:shown(hasRows);
    end

    local View = self.Views[self.currentPageID];
    if (View and View.Error) then
        View.Error:refresh();
    end
end

--- Whether a custom row shows the setting key (or something inside it), see watch in Rows.lua
---
---@param Setting table
---@param key string
---@return boolean
function SettingsWindow:watches(Setting, key)
    for _, watched in ipairs(Setting.watch or {}) do
        if (key == watched or strsub(key, 1, #watched + 1) == watched .. ".") then
            return true;
        end
    end

    return false;
end

--- Called after a row saved, settings with their own setter don't fire GL.SETTING_CHANGED
---
---@param Setting table
---@return nil
function SettingsWindow:settingChanged(Setting)
    if (Setting.set) then
        self:refreshView();
    end
end

---@return nil
function SettingsWindow:needsReload()
    if (self.Notice) then
        self.Notice:shown(true);
    end
end

--[[ SEARCH ]]

---@param Result table
---@return table
function SettingsWindow:searchGroup(Result)
    local Page = Result.Page;
    local Group = self.SearchGroups[Page.id];

    if (Group) then
        return Group;
    end

    local Style = UI:theme().Settings;
    Group = UI.Stack(self.SearchView):gap("xs");

    local Header = UI.Row(Group):gap("xs");
    Group.Link = UI.Button(Header):text(("%s  /  %s"):format(Page.Section.title, Page.title)):variant("link"):onClick(function ()
        self.Search:text("");
        self.ClearSearch:shown(false);
        self:showPage(Page.id, Group.firstSettingID);
    end);

    Group.Card = UI.Card(Group, "vertical"):padding(Style.cardPadding):gap(Style.rowGap);
    self.SearchGroups[Page.id] = Group;

    return Group;
end

--- While opening the window: a search too short to run still needs a page to show
---
---@param query string
---@return nil
function SettingsWindow:openSearch(query)
    if (strlenutf8(strtrim(query or "")) < MINIMUM_SEARCH_LENGTH) then
        self:build();
        self.ClearSearch:shown(true);
        return self:showPage(self.currentPageID or self.defaultPageID);
    end

    self:search(query);
end

---@param query string
---@return nil
function SettingsWindow:search(query)
    self:build();
    query = strtrim(query or "");
    self.ClearSearch:shown(query ~= "");

    if (strlenutf8(query) < MINIMUM_SEARCH_LENGTH) then
        -- Typing the first characters shouldn't rebuild the page you're on
        if (query == "" or self.SearchView:IsShown()) then
            self:showPage(self.currentPageID or self.defaultPageID);
        end

        return;
    end

    for _, View in pairs(self.Views) do
        View:shown(false);
    end
    self:selectNavItem(nil);

    -- Put the cached groups and rows back in the order of the results
    for _, Child in ipairs({ unpack(self.SearchView.Children) }) do
        if (Child ~= self.NoResults) then
            self.SearchView:remove(Child);
            Child:Hide();
        end
    end

    local Results = GL.SettingsSearch:search(self.Sections, query);
    self.CurrentRows = {};

    for _, Result in ipairs(Results) do
        local Group = self:searchGroup(Result);
        local Card = Group.Card;

        for _, Child in ipairs({ unpack(Card.Children) }) do
            Card:remove(Child);
            Child:Hide();
        end

        Group.firstSettingID = Result.Matches[1] and Result.Matches[1].Setting.id;

        for _, Match in ipairs(Result.Matches) do
            local Row = self.SearchRows[Match.Setting.id];

            if (not Row) then
                Row = SettingsWindow.Rows:build(Card, Match.Setting, { inSearch = true, });
                self.SearchRows[Match.Setting.id] = Row;
            else
                Card:add(Row);
            end

            Row:Show();
            table.insert(self.CurrentRows, Row);
        end

        Card:shown(#Result.Matches > 0);
        self.SearchView:add(Group);
        Group:Show();
    end

    self.NoResults:text(L["Nothing found for \"%s\""]:format(query)):shown(#Results == 0);
    self.SearchView:shown(true);
    self:refreshView();
    self.Page:scrollToTop();
end
