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
            Pages.language,
            Pages.alerts,
            Pages.minimap,
            Pages.hotkeys,
            Pages.slashCommands,
            Pages.troubleshooting,
        },
    },
    {
        id = "rolling",
        title = L["Rolling"],
        Pages = {
            Pages.rollWindow,
            legacy("autoRoll", L["Auto roll rules"], "AutoRollRules", L["pass need greed"]),
            Pages.highlighting,
        },
    },
    {
        id = "masterLooting",
        title = L["Master looting"],
        Pages = {
            Pages.rollingOut,
            Pages.rollTracking,
            Pages.awarding,
            Pages.lootCouncil,
            Pages.droppedLoot,
        },
    },
    {
        id = "gargulMasterLoot",
        title = L["Gargul Master Loot"],
        Pages = {
            Pages.gmlSettings,
            Pages.gmlItemRules,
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
            Pages.softRes,
            Pages.tmb,
            Pages.boostedRolls,
            Pages.plusOnes,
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
            Pages.tradeTimers,
            Pages.tradeAnnouncements,
            Pages.exporting,
        },
    },
};

--[[ OLD SECTION NAMES

    Settings:draw("<old section>") opens these pages. Sections that aren't listed open the old window
]]
SettingsWindow.SectionRoutes = {
    Advanced = "troubleshooting",
    AwardingLoot = "awarding",
    BoostedRolls = "boostedRolls",
    DroppedLoot = "droppedLoot",
    ExportingLoot = "exporting",
    GDKP = "gdkpBidding",
    GDKPCommunication = "gdkpAnnouncements",
    GDKPMutators = "gdkpCuts",
    GDKPPrices = "gdkpPrices",
    GDKPQueues = "gdkpQueue",
    GargulMasterLoot = "gmlSettings",
    GargulMasterLootItemRules = "gmlItemRules",
    General = "alerts",
    LootCouncil = "lootCouncil",
    LootHighlighting = "highlighting",
    LootTradeTimers = "tradeTimers",
    MasterLooting = "rollingOut",
    MinimapButton = "minimap",
    PlusOnes = "plusOnes",
    RollTracking = "rollTracking",
    Rolling = "rollWindow",
    ShortcutKeys = "hotkeys",
    SlashCommands = "slashCommands",
    SoftRes = "softRes",
    TMB = "tmb",
    TradeAnnouncements = "tradeAnnouncements",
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

--- Every setting on a page in order, whatever card it's on
---
---@param Page table
---@return table[]
function SettingsWindow:pageSettings(Page)
    local Result = {};

    for _, Group in ipairs(Page.Groups or {}) do
        for _, Setting in ipairs(Group.Settings or {}) do
            tinsert(Result, Setting);
        end
    end

    return Result;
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
