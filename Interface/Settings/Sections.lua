---@type GL
local _, GL = ...;
local L = Gargul_L;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;

local Pages = SettingsWindow.Pages or {};

--- A page that isn't rebuilt yet: it opens the old settings window on that section
---
---@param id string
---@param title string
---@param legacy string Section name in Interface/Settings/Overview.lua
---@param keywords? string
---@return table
local function legacy(id, title, legacy, keywords)
    return { id = id, title = title, legacy = legacy, keywords = keywords, };
end

--[[ SECTIONS

    The sidebar, in order. Rebuilt pages come from Interface/Settings/Pages/*.lua
]]
SettingsWindow.Sections = {
    {
        id = "general",
        title = L["General"],
        Pages = {
            Pages.gettingStarted,
            legacy("language", L["Language and theme"], "General", L["locale translation style"]),
            legacy("alerts", L["Sounds and alerts"], "General", L["sound notification"]),
            legacy("minimap", L["Minimap icon"], "MinimapButton"),
            legacy("hotkeys", L["Hotkeys"], "ShortcutKeys", L["shortcut keybind modifier"]),
            legacy("slashCommands", L["Slash commands"], "SlashCommands"),
            legacy("troubleshooting", L["Troubleshooting"], "Advanced", L["debug reset"]),
        },
    },
    {
        id = "rolling",
        title = L["Rolling"],
        Pages = {
            Pages.rollWindow,
            legacy("autoRoll", L["Auto roll rules"], "AutoRollRules", L["pass need greed"]),
            legacy("highlighting", L["Loot highlighting"], "LootHighlighting"),
        },
    },
    {
        id = "masterLooting",
        title = L["Master looting"],
        Pages = {
            legacy("rollingOut", L["Rolling out loot"], "MasterLooting"),
            legacy("rollTracking", L["Roll tracking"], "RollTracking", L["brackets"]),
            legacy("awarding", L["Awarding"], "AwardingLoot"),
            legacy("lootCouncil", L["Loot council"], "LootCouncil", L["vote"]),
            legacy("droppedLoot", L["Dropped loot"], "DroppedLoot"),
        },
    },
    {
        id = "gargulMasterLoot",
        title = L["Gargul Master Loot"],
        Pages = {
            legacy("gmlSettings", L["Settings"], "GargulMasterLoot"),
            legacy("gmlItemRules", L["Item rules"], "GargulMasterLootItemRules"),
        },
    },
    {
        id = "gdkp",
        title = L["GDKP"],
        Pages = {
            Pages.gdkpBidding,
            Pages.gdkpAuctions,
            Pages.gdkpQueue,
            Pages.gdkpPrices,
            Pages.gdkpAnnouncements,
            Pages.gdkpCuts,
            Pages.gdkpLedger,
        },
    },
    {
        id = "reserves",
        title = L["Reserves and priorities"],
        Pages = {
            legacy("softRes", L["Softres"], "SoftRes", L["soft reserve"]),
            legacy("tmb", L["TMB and DFT"], "TMB", L["thatsmybis wishlist priority"]),
            legacy("boostedRolls", L["Boosted rolls"], "BoostedRolls", L["points"]),
            legacy("plusOnes", L["Plus ones"], "PlusOnes", L["+1"]),
        },
    },
    {
        id = "packMule",
        title = L["PackMule"],
        Pages = {
            legacy("autoLoot", L["Autoloot"], "PackMule"),
            legacy("packMuleRules", L["Item rules"], "PackMuleRules"),
            legacy("packMuleIgnores", L["Ignored items"], "PackMuleIgnores"),
        },
    },
    {
        id = "trading",
        title = L["Trading and export"],
        Pages = {
            legacy("tradeTimers", L["Trade timers"], "LootTradeTimers"),
            legacy("tradeAnnouncements", L["Trade announcements"], "TradeAnnouncements"),
            legacy("exporting", L["Exporting loot"], "ExportingLoot", L["csv award history"]),
        },
    },
};

--[[ OLD SECTION NAMES

    Settings:draw("<old section>") opens these pages. Sections that aren't listed open the old window
]]
SettingsWindow.SectionRoutes = {
    GDKP = "gdkpBidding",
    GDKPCommunication = "gdkpAnnouncements",
    GDKPMutators = "gdkpCuts",
    GDKPPrices = "gdkpPrices",
    GDKPQueues = "gdkpQueue",
    Rolling = "rollWindow",
    Welcome = "gettingStarted",
};

--- The page that replaces an old settings section, nil when the old window still shows it
---
---@param section? string
---@return string|nil Empty when no section was given: the new window opens on the page you had open last
function SettingsWindow:routeSection(section)
    section = strtrim(section or "");

    if (section == "") then
        return "";
    end

    return self.SectionRoutes[section];
end

--[[ LOOKUPS ]]

local PagesByID, SettingsByID, PageBySettingID;

---@return nil
local function index()
    PagesByID, SettingsByID, PageBySettingID = {}, {}, {};

    for _, Section in ipairs(SettingsWindow.Sections) do
        for _, Page in ipairs(Section.Pages) do
            Page.Section = Section;
            PagesByID[Page.id] = Page;

            for _, Group in ipairs(Page.Groups or {}) do
                for _, Setting in ipairs(Group.Settings or {}) do
                    SettingsByID[Setting.id] = Setting;
                    PageBySettingID[Setting.id] = Page;
                end
            end
        end
    end
end

---@param id string
---@return table|nil
function SettingsWindow:findPage(id)
    if (not PagesByID) then
        index();
    end

    return PagesByID[id];
end

---@param id string
---@return table|nil Setting, table|nil Page
function SettingsWindow:findSetting(id)
    if (not SettingsByID) then
        index();
    end

    return SettingsByID[id], PageBySettingID[id];
end

--- The page id or setting id that matches what's typed after /gl settings, nil when nothing does
---
---@param text string
---@return table|nil Page, table|nil Setting
function SettingsWindow:resolve(text)
    if (not PagesByID) then
        index();
    end

    text = GL.SettingsSearch:normalize(strtrim(text or ""));
    if (text == "") then
        return nil;
    end

    for id, Page in pairs(PagesByID) do
        if (string.lower(id) == text) then
            return Page;
        end
    end

    for id, Setting in pairs(SettingsByID) do
        if (string.lower(id) == text) then
            return PageBySettingID[id], Setting;
        end
    end

    -- A section name opens its first page
    for _, Section in ipairs(self.Sections) do
        if (string.lower(Section.id) == text or GL.SettingsSearch:normalize(Section.title) == text) then
            return Section.Pages[1];
        end
    end
end
