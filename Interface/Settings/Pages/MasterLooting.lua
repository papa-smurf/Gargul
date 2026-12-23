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
local Format = SettingsWindow.Rows.Format;
local Options = SettingsWindow.Rows.Options;

---@param text string
---@return number|nil
local function wholeNumber(text)
    local value = tonumber(text);

    return value and value == math.floor(value) and value or nil;
end

--[[ ROLLING OUT LOOT ]]

local LOOT_THRESHOLDS = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary", };

Pages.rollingOut = {
    id = "rollingOut",
    title = L["Rolling out loot"],
    keywords = L["master looter roll off countdown"],
    Groups = {
        {
            title = L["Master looter"],
            Settings = {
                {
                    id = "MasterLooting.autoOpenMasterLooterDialog",
                    type = "checkbox",
                    label = L["Master looter window"],
                    description = L["Opens when you become master looter, for clearing and importing data"],
                    keywords = L["popup"],
                },
                {
                    id = "MasterLooting.announceMasterLooter",
                    type = "checkbox",
                    label = L["Announce that you're master looter"],
                    description = L["Post a message in chat when you become master looter"],
                },
                {
                    id = "MasterLooting.preferredMasterLootingThreshold",
                    type = "select",
                    label = L["Master loot threshold"],
                    description = L["Items of this quality or better go through master loot"],
                    keywords = L["quality"],
                    options = function ()
                        return Options.quality(0, 5);
                    end,
                    showIf = function ()
                        return GL.isEra;
                    end,
                },
                {
                    id = "masterLooting.applyThreshold",
                    type = "button",
                    label = L["Use master loot"],
                    description = L["Switch your group to master loot with you as looter and the threshold above"],
                    keywords = L["loot method"],
                    buttonText = L["Apply"],
                    showIf = function ()
                        return GL.isEra;
                    end,
                    action = function ()
                        local threshold = Settings:get("MasterLooting.preferredMasterLootingThreshold");

                        GL.SetLootMethod("master", GL.User.name, LOOT_THRESHOLDS[threshold] or "uncommon");
                    end,
                },
            },
        },
        {
            title = L["Roll announcements"],
            Settings = {
                {
                    id = "MasterLooting.announceRollStart",
                    type = "checkbox",
                    label = L["Announce the start of a roll"],
                    description = L["Post the item and roll note in raid warning"],
                    keywords = L["rw raid warning"],
                },
                {
                    id = "MasterLooting.announceRollEnd",
                    type = "checkbox",
                    label = L["Announce the end of a roll"],
                    description = L["Post in raid warning when the roll timer runs out"],
                    keywords = L["rw raid warning"],
                },
                {
                    id = "MasterLooting.doCountdown",
                    type = "checkbox",
                    label = L["Count down in chat"],
                    description = L["Post the seconds left when a roll is about to end"],
                    keywords = L["timer"],
                },
                {
                    id = "MasterLooting.numberOfSecondsToCountdown",
                    type = "slider",
                    label = L["Start the countdown at"],
                    min = 3,
                    max = 25,
                    step = 1,
                    format = Format.seconds,
                    parent = "MasterLooting.doCountdown",
                },
                {
                    id = "MasterLooting.announceCountdownOnce",
                    type = "checkbox",
                    label = L["Only once"],
                    description = L["Post the seconds left once instead of every second"],
                    parent = "MasterLooting.doCountdown",
                },
            },
        },
        {
            title = L["Roll note"],
            Settings = {
                {
                    id = "MasterLooting.defaultRollOffNote",
                    type = "text",
                    label = L["Default roll note"],
                    description = L["Shown when you roll out an item. Pipes ( | ) can't be used"],
                    keywords = L["ms os message"],
                    parse = function (text)
                        return not text:find("|", 1, true) and text or nil;
                    end,
                },
                {
                    id = "MasterLooting.alwaysUseDefaultNote",
                    type = "checkbox",
                    label = L["Always use the default note"],
                    description = L["Use your default note even when the item has a priority from TMB, DFT or softres"],
                    onChange = function ()
                        GL.MasterLooterUI:updateItemNote();
                    end,
                },
            },
        },
        {
            title = L["Roll out window"],
            Settings = {
                {
                    id = "UI.RollOff.closeOnStart",
                    type = "checkbox",
                    label = L["Close when a roll starts"],
                },
                {
                    id = "UI.RollOff.closeOnAward",
                    type = "checkbox",
                    label = L["Close after awarding"],
                },
            },
        },
    },
};
