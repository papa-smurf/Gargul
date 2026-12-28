---@type GL
local _, GL = ...;
local L = Gargul_L;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;

local Pages = SettingsWindow.Pages or {};

--[[ SECTIONS

    The sidebar, in order. Pages come from Interface/Settings/Pages/*.lua
]]
SettingsWindow.Sections = {
    {
        id = "general",
        title = L["General"],
        icon = "Interface/Icons/INV_Misc_Gear_01",
        Pages = {
            Pages.gettingStarted,
            Pages.language,
            Pages.alerts,
            Pages.looting,
            Pages.minimap,
            Pages.hotkeys,
            Pages.slashCommands,
            Pages.troubleshooting,
        },
    },
    {
        id = "automaticLoot",
        title = L["Auto Loot"],
        icon = "Interface/Icons/INV_Misc_Bag_10",
        Pages = GL.isRetail and { -- Retail has no master loot
            Pages.lootGuide,
            Pages.gmlSettings,
            Pages.autoRoll,
        } or {
            Pages.lootGuide,
            Pages.autoLoot,
            Pages.gmlSettings,
            Pages.autoRoll,
        },
    },
    {
        id = "rolling",
        title = L["Rolling"],
        icon = "Interface/Icons/INV_Misc_Dice_02",
        Pages = {
            Pages.rollWindow,
            Pages.highlighting,
        },
    },
    {
        id = "masterLooting",
        title = L["Master looting"],
        icon = "Interface/Icons/INV_Crown_01",
        Pages = {
            Pages.rollingOut,
            Pages.rollTracking,
            Pages.awarding,
            Pages.lootCouncil,
            Pages.droppedLoot,
        },
    },
    {
        id = "gdkp",
        title = L["GDKP"],
        icon = "Interface/Icons/INV_Misc_Coin_01",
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
        icon = "Interface/Icons/INV_Misc_Note_01",
        Pages = {
            Pages.softRes,
            Pages.tmb,
            Pages.boostedRolls,
            Pages.plusOnes,
        },
    },
    {
        id = "trading",
        title = L["Trading and export"],
        icon = "Interface/Icons/INV_Misc_Gift_01",
        Pages = {
            Pages.tradeTimers,
            Pages.tradeAnnouncements,
            Pages.exporting,
        },
    },
};

--[[ OLD SECTION NAMES

    Settings:draw("<old section>") opens these pages. Sections that aren't listed open the page you had open last
]]
SettingsWindow.SectionRoutes = {
    Advanced = "troubleshooting",
    AutoRollRules = "autoRoll",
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
    GargulMasterLootItemRules = "gmlSettings",
    General = "alerts",
    LootCouncil = "lootCouncil",
    LootHighlighting = "highlighting",
    LootTradeTimers = "tradeTimers",
    MasterLooting = "rollingOut",
    MinimapButton = "minimap",
    PackMule = GL.isRetail and "autoRoll" or "autoLoot",
    PackMuleIgnores = GL.isRetail and "autoRoll" or "autoLoot",
    PackMuleRules = GL.isRetail and "autoRoll" or "autoLoot",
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

--- The page that replaces an old settings section
---
---@param section? string
---@return string Empty when no (known) section was given: the window opens on the page you had open last
function SettingsWindow:routeSection(section)
    return self.SectionRoutes[strtrim(section or "")] or "";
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

    for _, Section in ipairs(self.Sections) do
        for _, Page in ipairs(Section.Pages) do
            if (GL.SettingsSearch:normalize(Page.title) == text) then
                return Page;
            end
        end
    end
end
