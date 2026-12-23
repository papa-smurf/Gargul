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

--[[ TMB ]]

Pages.tmb = {
    id = "tmb",
    title = L["TMB and DFT"],
    description = L["These settings apply to everything imported from TMB and DFT. Type /gl tmb or /gl dft to import."],
    keywords = L["thatsmybis wishlist priority"],
    Actions = {
        openAction(L["Open TMB"], "thatsmybis"),
    },
    Groups = {
        {
            title = L["Who you see"],
            Settings = {
                {
                    id = "TMB.hideInfoOfPeopleNotInGroup",
                    type = "checkbox",
                    label = L["Show players in group only"],
                    description = L["Makes sure you only see the names of players who are actually in your group"],
                },
                {
                    id = "TMB.showEntriesWhenSolo",
                    type = "checkbox",
                    label = L["Show everything when solo"],
                    description = L["Make sure that you see all TMB/DFT data when not in a group, perfect for testing!"],
                    parent = "TMB.hideInfoOfPeopleNotInGroup",
                },
                {
                    id = "TMB.showEntriesWhenUsingPrio3",
                    type = "checkbox",
                    label = L["Show everything when using prio3/classicpr.io"],
                    description = L["Show all entries when you're in a group and have prio3 or classicpr.io data (/gl prio3 or /gl cpr)"],
                    parent = "TMB.hideInfoOfPeopleNotInGroup",
                },
                {
                    id = "TMB.hideWishListInfoIfPriorityIsPresent",
                    type = "checkbox",
                    label = L["Hide wishlist info when priority is set"],
                    description = L["You will only see an item's wishlist details if no priority (LC) is set for it"],
                },
                {
                    id = "TMB.OSHasLowerPriority",
                    type = "checkbox",
                    label = L["Give OS items a lower priority"],
                    description = L["Items marked as OS on wishlist or priolist will be put at the bottom of the list"],
                },
                {
                    id = "MasterLooting.linkNormalAndHardModeItems",
                    type = "checkbox",
                    label = L["Link normal and hard mode ( Heroic ) items"],
                    description = L["Enabling this makes sure that TMB/DFT entries on normal mode TOGC/ICC items also show up on their hardmode counterpart (and vice versa!)"],
                    showIf = function ()
                        return GL.isClassic;
                    end,
                },
            },
        },
        {
            title = L["Tooltips"],
            Settings = {
                {
                    id = "TMB.showWishListInfoOnTooltips",
                    type = "checkbox",
                    label = L["Show wishlist details"],
                    description = L["See the names of those who have an item on their list on tooltips"],
                },
                {
                    id = "TMB.showPrioListInfoOnTooltips",
                    type = "checkbox",
                    label = L["Show item priority details"],
                    description = L["See the names of those who have an item prioritized to them (LC) on tooltips"],
                },
                {
                    id = "TMB.showItemInfoOnTooltips",
                    type = "checkbox",
                    label = L["Show item tier and note"],
                    description = L["An item's guild note and item tier are shown on its tooltip"],
                },
                {
                    id = "TMB.showRaidGroup",
                    type = "checkbox",
                    label = L["Show raid group"],
                    description = L["When more than one raid group is present, show a player's raid group on tooltips"],
                },
                {
                    id = "TMB.maximumNumberOfTooltipEntries",
                    type = "slider",
                    label = L["Maximum number of tooltip entries"],
                    min = 1,
                    max = 50,
                    step = 1,
                },
            },
        },
        {
            title = L["Announcing"],
            Settings = {
                {
                    id = "TMB.includeWishListInfoInLootAnnouncement",
                    type = "checkbox",
                    label = L["Announce wishlist details of dropped loot"],
                    description = L["Wishlist details of dropped loot are announced in the chat"],
                },
                {
                    id = "TMB.includePrioListInfoInLootAnnouncement",
                    type = "checkbox",
                    label = L["Announce priolist details of dropped loot"],
                    description = L["Item priolist details (LC) of dropped loot are announced in the chat"],
                },
                {
                    id = "TMB.maximumNumberOfAnnouncementEntries",
                    type = "slider",
                    label = L["Maximum number of dropped loot announcement entries"],
                    min = 1,
                    max = 50,
                    step = 1,
                },
                {
                    id = "TMB.announceWishlistInfoWhenRolling",
                    type = "checkbox",
                    label = L["Announce wishlist details when rolling out loot"],
                    description = L["TMB wishlist details will also be included whenever you roll out an item"],
                },
                {
                    id = "TMB.announcePriolistInfoWhenRolling",
                    type = "checkbox",
                    label = L["Announce priolist details when rolling out loot"],
                    description = L["TMB/DFT priolist details will also be included whenever you roll out an item"],
                },
            },
        },
        {
            title = L["Sharing"],
            Settings = {
                {
                    id = "TMB.automaticallyShareData",
                    type = "checkbox",
                    label = L["Automatically share data"],
                    description = L["Automatically share data with players (all players or if specified, those listed below) who join your raid or when you import new data"],
                },
                {
                    id = "TMB.shareWhitelist",
                    type = "text",
                    label = L["Only share with"],
                    description = L["Player names separated by commas. Leave empty to share with everyone"],
                    keywords = L["whitelist"],
                    parent = "TMB.automaticallyShareData",
                    parse = nameList,
                },
            },
        },
    },
};
