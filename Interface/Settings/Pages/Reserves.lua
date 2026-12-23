---@type GL
local _, GL = ...;
local L = Gargul_L;

---@type Settings
local Settings = GL.Settings;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;

--- An action in the page header that opens one of Gargul's windows
---
---@param text string
---@param command string
---@return table
local function openAction(text, command)
    return {
        text = text,
        onClick = function ()
            GL.Settings:close();
            GL.Commands:call(command);
        end,
    };
end

--- A comma separated list of player names, spaces don't matter
---
---@param text string
---@return string
local function nameList(text)
    return (strtrim(text or ""):gsub("%s", ""));
end

--[[ SOFTRES ]]

Pages.softRes = {
    id = "softRes",
    title = L["Softres"],
    description = L["Make a soft reserve on softres.it, then type /gl sr in-game to import it."],
    keywords = L["soft reserve"],
    Actions = {
        openAction(L["Open Softres"], "softreserves"),
    },
    Groups = {
        {
            title = L["Softres"],
            Settings = {
                {
                    id = "SoftRes.enableTooltips",
                    type = "checkbox",
                    label = L["Show Softres data on tooltips"],
                },
                {
                    id = "SoftRes.hideInfoOfPeopleNotInGroup",
                    type = "checkbox",
                    label = L["Show players in group only"],
                    description = L["When in a group you only see players who are there with you on item tooltips and dropped loot announcements"],
                },
                {
                    id = "SoftRes.fixPlayerNames",
                    type = "checkbox",
                    label = L["Fix character names"],
                    description = L["Players tend to misspell their character names on soft-res. Gargul will attempt to fix those when importing soft-reserves"],
                },
                {
                    id = "SoftRes.enableWhisperCommand",
                    type = "checkbox",
                    label = L["Whisper command"],
                    description = L["Players can whisper !sr or !softres to you to check their soft reserves"],
                    keywords = L["!sr !softres"],
                },
            },
        },
        {
            title = L["Announcing"],
            Settings = {
                {
                    id = "SoftRes.announceInfoInChat",
                    type = "checkbox",
                    label = L["Announce details of dropped loot"],
                    description = L["Softres details of dropped loot are also announced in chat"],
                },
                {
                    id = "SoftRes.announceInfoWhenRolling",
                    type = "checkbox",
                    label = L["Announce details when rolling out loot"],
                    description = L["Softres details will also be included whenever you roll out an item"],
                },
            },
        },
        {
            title = L["Bad luck protection"],
            Settings = {
                {
                    id = "SoftRes.BadLuckProtection.importBonusRolls",
                    type = "checkbox",
                    label = L["Import bad luck protection"],
                    description = L["Softres.it bad luck protection is turned into boosted rolls when you import soft-reserves"],
                },
                {
                    id = "SoftRes.BadLuckProtection.allowCombined",
                    type = "checkbox",
                    label = L["Combine item and shared pool"],
                    description = L["Players with bad luck protection for an item and a shared pool get an extra button to roll with both combined"],
                    parent = "SoftRes.BadLuckProtection.importBonusRolls",
                },
                {
                    id = "SoftRes.BadLuckProtection.allowUnreserved",
                    type = "checkbox",
                    label = L["Allow on items that weren't reserved"],
                    description = L["When the softres.it raid allows it, players can use their shared pool on items they didn't reserve"],
                    parent = "SoftRes.BadLuckProtection.importBonusRolls",
                },
            },
        },
    },
};
