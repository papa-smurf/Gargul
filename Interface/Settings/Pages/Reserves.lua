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

--- A comma separated list of player names. Spaces don't matter, except inside the names Forever has (Cline Gloomhaunt)
---
---@param text string
---@return string
local function nameList(text)
    text = strtrim(text or "");

    if (GL.isForever) then
        return (text:gsub("%s*,%s*", ","));
    end

    return (text:gsub("%s", ""));
end

--[[ SOFTRES ]]

Pages.softRes = {
    id = "softRes",
    title = L["Softres"],
    description = L["Type /gl sr to import soft-reserves from softres.it, or to start a session where players reserve in-game."],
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
                    description = L["Players can whisper !sr to you to check their soft-reserves, or to reserve items while a session is open"],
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
                {
                    id = "SoftRes.BadLuckProtection.applyToNormalRoll",
                    type = "checkbox",
                    label = L["Apply to normal /roll"],
                    description = L["Automatically apply a player's item bad luck protection bonus to standard 1-100 rolls, which then count as boosted rolls"],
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

--[[ BOOSTED ROLLS ]]

--- Whole points, 0 or more
---
---@param text string
---@return number|nil
local function points(text)
    local value = tonumber(text);

    if (not value or value < 0 or value ~= math.floor(value)) then
        return nil;
    end

    return value;
end

Pages.boostedRolls = {
    id = "boostedRolls",
    title = L["Boosted rolls"],
    description = L["With boosted rolls you can modify the individual rolling range of the players in your raid by giving them points. Giving a player 140 points for example will make them roll 40-140 instead of 1-100, increasing their odds of winning an item.\n\nThis is a perfect tool for those who'd like to take attendance, items soft-reserved in the past, or any other form of \"effort\" into account when rolling out items!"],
    keywords = L["points"],
    Actions = {
        openAction(L["Open boosted rolls"], "points"),
    },
    error = {
        text = function ()
            return GL.BoostedRolls:identifierError();
        end,
        setting = "RollTracking.Brackets",
    },
    Groups = {
        {
            title = L["Boosted rolls"],
            Settings = {
                {
                    id = "BoostedRolls.enabled",
                    type = "checkbox",
                    label = L["Enable boosted rolls"],
                    description = L["When enabled, the boosted roll button will be displayed in the rolling window and boosted rolls will be tracked"],
                },
                {
                    id = "BoostedRolls.system",
                    type = "select",
                    label = L["How points affect a roll"],
                    parent = "BoostedRolls.enabled",
                    options = function ()
                        local Systems = GL.Data.Constants.BoostedRollSystems;

                        return {
                            { value = Systems.INCREASED_BOTH, text = L["Increased: A player with 140 points rolls 41-140"], },
                            { value = Systems.INCREASED_MAX, text = L["Increased max: A player with 140 points rolls 1-140"], },
                            { value = Systems.FIXED, text = L["Fixed: A player with 140 points rolls 140"], },
                        };
                    end,
                },
                {
                    id = "BoostedRolls.identifier",
                    type = "text",
                    label = L["Button text"],
                    description = L["The text on the boosted roll button"],
                    keywords = L["identifier"],
                    parent = "BoostedRolls.enabled",
                    parse = function (text)
                        text = strtrim(text or "");

                        return text ~= "" and text or nil;
                    end,
                },
                {
                    id = "boostedRolls.changeButtonPosition",
                    type = "button",
                    label = L["Button position"],
                    description = L["Drag the boosted roll button to its spot between your roll brackets"],
                    keywords = L["order move reorder"],
                    parent = "BoostedRolls.enabled",
                    stores = "BoostedRolls.buttonPosition",
                    buttonText = L["Change"],
                    action = function ()
                        SettingsWindow:showSetting("RollTracking.Brackets");
                    end,
                },
                {
                    id = "BoostedRolls.priority",
                    type = "number",
                    label = L["Sorting priority"],
                    description = L["Where boosted rolls sort in the roll tracking table, 1 sorts highest"],
                    parent = "BoostedRolls.enabled",
                    min = 1,
                    integer = true,
                },
            },
        },
        {
            title = L["Points"],
            Settings = {
                {
                    id = "BoostedRolls.defaultPoints",
                    type = "number",
                    label = L["Starting points"],
                    description = L["The points players start with"],
                    keywords = L["default"],
                    parse = points,
                },
                {
                    id = "BoostedRolls.maxmimumPoints",
                    type = "number",
                    label = L["Maximum points"],
                    description = L["Points above this are discarded. Leave empty for no maximum"],
                    keywords = L["cap limit"],
                    get = function ()
                        return Settings:get("BoostedRolls.maxmimumPoints") or false;
                    end,
                    set = function (value)
                        Settings:set("BoostedRolls.maxmimumPoints", value or nil);
                    end,
                    default = false,
                    parse = function (text)
                        if (text == "") then
                            return false;
                        end

                        return points(text);
                    end,
                    display = function (value)
                        return value and tostring(value) or "";
                    end,
                },
                {
                    id = "BoostedRolls.reserveThreshold",
                    type = "number",
                    label = L["Reserve threshold"],
                    description = L["Rolls above this count as a reserve. 0 means no limit"],
                    parse = points,
                },
                {
                    id = "BoostedRolls.defaultCost",
                    type = "number",
                    label = L["Default cost"],
                    description = L["The points an awarded item costs, you can change it when awarding"],
                    parse = points,
                },
                {
                    id = "BoostedRolls.defaultStep",
                    type = "number",
                    label = L["Default step"],
                    description = L["How many points the + and - buttons add or remove"],
                    min = 1,
                    integer = true,
                },
            },
        },
        {
            title = L["Sharing"],
            Settings = {
                {
                    id = "BoostedRolls.automaticallyShareData",
                    type = "checkbox",
                    label = L["Automatically share data"],
                    description = L["Automatically share BoostedRolls data with players who join your raid, when you import new data and when you make changes"],
                },
                {
                    id = "BoostedRolls.automaticallyAcceptDataFrom",
                    type = "text",
                    label = L["Accept data from"],
                    description = L["Player names separated by commas. They can overwrite your data without asking"],
                    keywords = L["allowed whitelist"],
                    parse = nameList,
                },
                {
                    id = "BoostedRolls.enableWhisperCommand",
                    type = "checkbox",
                    label = L["Whisper command"],
                    description = L["Players can whisper !bonus, !rb or !br to you to get their boosted roll. Add a name to ask for someone else's"],
                    keywords = L["!bonus !rb !br"],
                },
            },
        },
    },
};

--[[ PLUS ONES ]]

Pages.plusOnes = {
    id = "plusOnes",
    title = L["Plus ones"],
    description = L["With plus ones you can keep track of how many items have been awarded to each player. Players with a lower plus one value can be given a higher priority on rolls to help equalize loot distribution amongst players"],
    keywords = L["+1"],
    Actions = {
        openAction(L["Open plus ones"], "plusone"),
    },
    Groups = {
        {
            title = L["Sharing"],
            Settings = {
                {
                    id = "PlusOnes.automaticallyShareData",
                    type = "checkbox",
                    label = L["Automatically share data"],
                    description = L["Automatically share PlusOnes data with players who join your raid."],
                },
                {
                    id = "PlusOnes.blockShareData",
                    type = "checkbox",
                    label = L["Block shared data"],
                    description = L["Block shared +1s data from other players in your raid.\nEnabling this also blocks players on your allowed list."],
                },
                {
                    id = "PlusOnes.automaticallyAcceptDataFrom",
                    type = "text",
                    label = L["Accept data from"],
                    description = L["Player names separated by commas. They can overwrite your data without asking"],
                    keywords = L["allowed whitelist"],
                    parse = nameList,
                    showIf = function ()
                        return not Settings:get("PlusOnes.blockShareData");
                    end,
                },
                {
                    id = "PlusOnes.enableWhisperCommand",
                    type = "checkbox",
                    label = L["Whisper command"],
                    description = L["Players can whisper !plusone, !po or !+1 to you to get their plus ones. Add a name to ask for someone else's"],
                    keywords = L["!plusone !po !+1"],
                },
            },
        },
    },
};
