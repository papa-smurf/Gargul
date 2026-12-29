---@type GL
local _, GL = ...;
local L = Gargul_L;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;
local ICON_PATH = "Interface/AddOns/Gargul/Assets/Icons/";

---@param description string
---@param hyperlink string
---@return nil
local function showLink(description, hyperlink)
    GL.Interface.Dialogs.HyperlinkDialog:open({
        description = description,
        hyperlink = hyperlink,
    });
end

--[[ GETTING STARTED ]]

Pages.gettingStarted = {
    id = "gettingStarted",
    title = L["Getting started"],
    description = L["Welcome to Gargul! New here? Take the quick tour of GDKP, softres, autolooting and more. Everything can be tested without being in a raid."],
    keywords = L["welcome tour help start discord donate"],
    Groups = {
        {
            title = L["Getting started"],
            Settings = {
                {
                    id = "gettingStarted.tour",
                    type = "button",
                    label = L["Quick tour"],
                    description = L["A short walkthrough of what Gargul can do for you"],
                    keywords = L["start here onboarding"],
                    buttonText = L["Start"],
                    action = function ()
                        SettingsWindow:handOff(function ()
                            return GL.Interface.Onboarding:open();
                        end);
                    end,
                },
                {
                    id = "gettingStarted.lootGuide",
                    type = "button",
                    label = L["Auto Loot"],
                    description = L["Let Gargul hand out loot or roll for you. This page helps you pick what you need"],
                    keywords = L["autoloot packmule gml autoroll help"],
                    buttonText = L["Open"],
                    action = function ()
                        SettingsWindow:showPage("lootGuide");
                    end,
                },
                {
                    id = "gettingStarted.bonusFeatures",
                    type = "button",
                    label = L["Bonus Features"],
                    description = L["Handy extras like the bag inspector, gear overview and raid groups"],
                    buttonText = L["Open"],
                    action = function ()
                        SettingsWindow:handOff(function ()
                            return GL.Interface.BonusFeatures:open();
                        end);
                    end,
                },
            },
        },
        {
            title = L["Community and support"],
            Settings = {
                {
                    id = "gettingStarted.discord",
                    type = "button",
                    label = L["Discord"],
                    icon = ICON_PATH .. "discord",
                    description = L["Questions, ideas or bugs? Come say hi"],
                    keywords = L["community help bug support"],
                    buttonText = L["Join"],
                    action = function ()
                        showLink(L["Join the Gargul community on Discord!"], "discord.gg/D3mDhYPVzf");
                    end,
                },
                {
                    id = "gettingStarted.kofi",
                    type = "button",
                    label = L["Ko-fi"],
                    icon = ICON_PATH .. "kofi",
                    description = L["Like Gargul? Buy us a coffee"],
                    keywords = L["donate support"],
                    buttonText = L["Support"],
                    action = function ()
                        showLink(L["Thanks for considering supporting Gargul on Ko-fi!"], "ko-fi.com/gargul");
                    end,
                },
                {
                    id = "gettingStarted.patreon",
                    type = "button",
                    label = L["Patreon"],
                    icon = ICON_PATH .. "patreon",
                    description = L["Support Gargul every month"],
                    keywords = L["donate support patron"],
                    buttonText = L["Support"],
                    action = function ()
                        showLink(L["Thanks for considering becoming a Patron of Gargul!"], "patreon.com/gargul");
                    end,
                },
            },
        },
    },
};

--[[ LANGUAGE AND THEME ]]

Pages.language = {
    id = "language",
    title = L["Language and theme"],
    keywords = L["locale translation style"],
    Groups = {
        {
            title = L["Language"],
            Settings = {
                {
                    id = "language.chatLocale",
                    type = "button",
                    label = L["Chat message language"],
                    description = L["The language of the messages Gargul sends to group and raid chat"],
                    keywords = L["locale translation"],
                    buttonText = L["Change"],
                    action = function ()
                        SettingsWindow:handOff(function ()
                            return GL.Interface.Locale:open();
                        end);
                    end,
                },
            },
        },
        {
            title = L["Look"],
            Settings = {
                {
                    id = "UI.theme",
                    type = "select",
                    label = L["Window theme"],
                    description = L["The look of Gargul's windows"],
                    keywords = L["style skin color"],
                    default = "Obsidian",
                    get = function ()
                        return GL.UI:theme().name;
                    end,
                    set = function (name)
                        GL.UI:activateTheme(name, true);
                    end,
                    options = function ()
                        local Options = {};

                        for _, name in ipairs(GL.UI:themes()) do
                            table.insert(Options, { value = name, text = name, });
                        end

                        return Options;
                    end,
                },
            },
        },
    },
};

--[[ SOUNDS AND ALERTS ]]

Pages.alerts = {
    id = "alerts",
    title = L["Sounds and alerts"],
    keywords = L["sound notification"],
    Groups = {
        {
            title = L["Alerts"],
            Settings = {
                {
                    id = "welcomeMessage",
                    type = "checkbox",
                    label = L["Welcome message"],
                    description = L["Show a tip about Gargul when logging in"],
                },
                {
                    id = "showUpdateAlert",
                    type = "checkbox",
                    label = L["Show update alert"],
                    description = L["Show an alert when a new version is out. Updates fix bugs quickly, and updating is the easiest way to support Gargul"],
                    keywords = L["version"],
                },
                {
                    id = "showAwardAlert",
                    type = "checkbox",
                    label = L["Show award alert"],
                    description = L["Show an alert when you're awarded an item"],
                    keywords = L["won winner"],
                },
            },
        },
        {
            title = L["Sounds"],
            Settings = {
                {
                    id = "noSounds",
                    type = "checkbox",
                    label = L["Play sounds"],
                    description = L["Turn this off to mute every Gargul sound"],
                    keywords = L["mute audio"],
                    invert = true,
                },
                {
                    id = "soundChannel",
                    type = "select",
                    label = L["Sound channel"],
                    description = L["Gargul's sounds follow the volume of this channel"],
                    keywords = L["volume audio"],
                    parent = "noSounds",
                    options = function ()
                        return {
                            { value = "Master", text = L["Master"], },
                            { value = "SFX", text = L["SFX"], },
                            { value = "Music", text = L["Music"], },
                            { value = "Ambience", text = L["Ambience"], },
                            { value = "Dialog", text = L["Dialog"], },
                        };
                    end,
                },
            },
        },
    },
};

--[[ LOOTING ]]

Pages.looting = {
    id = "looting",
    title = L["Looting"],
    description = L["Small helpers for your own looting. Hold Shift while looting to skip them."],
    keywords = L["gold money bind confirm"],
    Groups = {
        {
            title = L["Looting"],
            Settings = {
                {
                    id = "PackMule.lootGold",
                    type = "checkbox",
                    label = L["Loot gold automatically"],
                    description = L["Take the gold from corpses as soon as you open them. Gold in lockboxes and other containers stays"],
                    keywords = L["money coins"],
                },
                {
                    id = "PackMule.autoConfirmSolo",
                    type = "checkbox",
                    label = L["Skip bind confirmations when solo"],
                    description = L["Loot Bind on Pickup items without the \"Looting this item will bind it to you\" question while you're not in a group"],
                    keywords = L["bop confirm"],
                },
                {
                    id = "PackMule.autoConfirmGroup",
                    type = "checkbox",
                    label = L["Skip bind confirmations in a group"],
                    description = L["Loot Bind on Pickup items below the loot threshold and confirm Bind on Pickup group loot rolls without asking while you're in a group"],
                    keywords = L["bop confirm roll"],
                },
            },
        },
    },
};

--[[ MINIMAP ICON ]]

local MINIMAP_ACTIONS = {
    "DISABLED",
    "GARGUL",
    "SOFTRES",
    "GDKP",
    "GDKP_LEDGER",
    "GDKP_CUTS",
    "MULTIAUCTION",
    "IMPORT",
    "EXPORT",
    "AWARDHISTORY",
    "PLUS_ONE",
    "BOOSTED_ROLLS",
    "BONUS_FEATURES",
};

---@return table
local function minimapActions()
    local Names = {
        DISABLED = L["Do nothing"],
        GARGUL = L["Open Gargul"],
        SOFTRES = L["Softres"],
        GDKP = L["GDKP"],
        GDKP_LEDGER = L["GDKP Ledger"],
        GDKP_CUTS = L["GDKP Cuts"],
        MULTIAUCTION = L["GDKP Multiauction"],
        IMPORT = L["Import data"],
        EXPORT = L["Export data"],
        AWARDHISTORY = L["Loot history"],
        PLUS_ONE = L["Manage +1"],
        BOOSTED_ROLLS = L["Boosted rolls"],
        BONUS_FEATURES = L["Bonus Features"],
    };

    local Options = {};
    for _, action in ipairs(MINIMAP_ACTIONS) do
        table.insert(Options, { value = action, text = Names[action], });
    end

    return Options;
end

--- A card per mouse button, a dropdown per modifier key
---
---@return table
local function minimapGroups()
    local Groups = {
        {
            title = L["Minimap icon"],
            Settings = {
                {
                    id = "MinimapButton.enabled",
                    type = "checkbox",
                    label = L["Show the minimap icon"],
                    onChange = function ()
                        GL.MinimapButton:drawOrHide();
                    end,
                },
            },
        },
    };

    local Modifiers = {
        { "", nil, },
        { "SHIFT_", L["Shift"], },
        { "ALT_", L["Alt"], },
        { "CTRL_", L["Ctrl"], },
        { "ALT_SHIFT_", L["Alt + Shift"], },
        { "CTRL_SHIFT_", L["Ctrl + Shift"], },
    };

    for _, Button in ipairs({
        { "CLICK", L["Left-click"], },
        { "RIGHTCLICK", L["Right-click"], },
        { "MIDDLECLICK", L["Middle-click"], },
    }) do
        local Settings = {};

        for _, Modifier in ipairs(Modifiers) do
            table.insert(Settings, {
                id = "MinimapButton.Actions." .. Modifier[1] .. Button[1],
                type = "select",
                label = Modifier[2] and ("%s + %s"):format(Modifier[2], Button[2]) or Button[2],
                keywords = L["mouse modifier shortcut"],
                parent = "MinimapButton.enabled",
                options = minimapActions,
            });
        end

        table.insert(Groups, { title = Button[2], Settings = Settings, });
    end

    return Groups;
end

Pages.minimap = {
    id = "minimap",
    title = L["Minimap icon"],
    keywords = L["minimap button click"],
    Groups = minimapGroups(),
};

--[[ HOTKEYS ]]

---@return table
local function hotkeyOptions()
    return {
        { value = "DISABLED", text = L["Disable"], },
        { value = "SHIFT_CLICK", text = L["Shift + Click"], },
        { value = "ALT_CLICK", text = L["Alt + Click"], },
        { value = "ALT_SHIFT_CLICK", text = L["Alt + Shift + Click"], },
        { value = "CTRL_CLICK", text = L["Control + Click"], },
        { value = "CTRL_SHIFT_CLICK", text = L["Control + Shift + Click"], },
        { value = "CTRL_ALT_CLICK", text = L["Control + Alt + Click"], },
        { value = "CTRL_ALT_SHIFT_CLICK", text = L["Control + Alt + Shift + Click"], },
    };
end

Pages.hotkeys = {
    id = "hotkeys",
    title = L["Hotkeys"],
    description = L["Click an item in your bags or the loot window with these keys held. Hotkeys don't work while the auction house, mail, shop or bank is open."],
    keywords = L["shortcut keybind modifier"],
    Groups = {
        {
            title = L["Hotkeys"],
            Settings = {
                {
                    id = "ShortcutKeys.rollOffOrAuction",
                    type = "select",
                    label = L["Roll out or auction"],
                    description = L["Opens the auctioneer when you run a GDKP session, the roll out window otherwise"],
                    keywords = L["roll off gdkp"],
                    options = hotkeyOptions,
                },
                {
                    id = "ShortcutKeys.award",
                    type = "select",
                    label = L["Award"],
                    description = L["Opens the award window for the item"],
                    options = hotkeyOptions,
                },
                {
                    id = "ShortcutKeys.disenchant",
                    type = "select",
                    label = L["Disenchant"],
                    description = L["Awards the item to your disenchanter"],
                    keywords = L["de enchanter"],
                    options = hotkeyOptions,
                },
                {
                    id = "ShortcutKeys.rollOff",
                    type = "select",
                    label = L["Roll out only"],
                    description = L["Always opens the roll out window, also during a GDKP session"],
                    keywords = L["roll off"],
                    options = hotkeyOptions,
                },
                {
                    id = "ShortcutKeys.auction",
                    type = "select",
                    label = L["Auction only"],
                    description = L["Always opens the auctioneer"],
                    keywords = L["gdkp"],
                    options = hotkeyOptions,
                },
            },
        },
        {
            title = L["Options"],
            Settings = {
                {
                    id = "ShortcutKeys.onlyInGroup",
                    type = "checkbox",
                    label = L["Only in a group"],
                    description = L["Hotkeys do nothing while you're solo"],
                    keywords = L["party raid solo"],
                },
                {
                    id = "ShortcutKeys.showLegend",
                    type = "checkbox",
                    label = L["Hotkey reminder"],
                    description = L["Show your hotkeys when you loot an enemy"],
                    keywords = L["legend"],
                },
                {
                    id = "ShortcutKeys.doubleClickToTrade",
                    type = "checkbox",
                    label = L["Double-click to trade"],
                    description = L["Double-click an item on the trade timers to trade it to your target, or add it to the open trade window"],
                    keywords = L["trade timers"],
                },
                {
                    id = "ShortcutKeys.disableWhenCLMIsActive",
                    type = "checkbox",
                    label = L["Disable when CLM raid is active"],
                    description = L["Leave the hotkeys to Classic Loot Manager while its raid is running"],
                    keywords = L["classic loot manager"],
                    showIf = function ()
                        local ok, CLM = pcall(LibStub, "ClassicLootManager", true);

                        return ok and CLM ~= nil;
                    end,
                },
            },
        },
    },
};

--[[ SLASH COMMANDS ]]

local HIDDEN_COMMANDS = {
    test = true,
};

local commandFilter = "";

--- Every word of the filter has to be in the command or its description
---
---@param text string
---@return boolean
local function matchesFilter(text)
    local Search = GL.SettingsSearch;
    text = Search:normalize(text);

    for word in Search:normalize(commandFilter):gmatch("%S+") do
        if (not text:find(word, 1, true)) then
            return false;
        end
    end

    return true;
end

--- Above the commands: filters them as you type
---
---@param Parent table
---@param Row table
---@return table
local function buildCommandFilter(Parent, Row)
    local UI = GL.UI;
    local Box = UI.Stack(Parent):gap("xs");
    local Input = UI.Input(Box):placeholder(L["Search by command or description"]):text(commandFilter);
    local Empty = UI.Text(Box):size("sm"):color("muted"):text(L["No commands match your search"]):fitHeight();

    Input:onChange(function (_, text)
        commandFilter = text or "";
        SettingsWindow:refreshView();
    end);

    SettingsWindow.OnClosed.slashCommands = function ()
        commandFilter = "";
        Input:text("");
    end;

    Row.fill = function ()
        local anyMatch = false;

        for _, Setting in ipairs(Row.CommandRows or {}) do
            anyMatch = anyMatch or Setting.showIf();
        end

        Empty:shown(not anyMatch);
    end;

    return Box;
end

--- Every command that has a description, alphabetical, with its shorthands
---
---@return table
local function commandRows()
    local Commands = GL.Commands;
    local Rows = {};

    if (not Commands or not Commands.CommandDescriptions) then
        return Rows;
    end

    local Shorthands = {};
    for shorthand, command in pairs(Commands.ShorthandDictionary or {}) do
        Shorthands[command] = Shorthands[command] or {};
        table.insert(Shorthands[command], "/gl " .. shorthand);
    end

    local Names = {};
    for command in pairs(Commands.CommandDescriptions) do
        if (not HIDDEN_COMMANDS[command]) then
            table.insert(Names, command);
        end
    end
    table.sort(Names);

    for _, command in ipairs(Names) do
        local description = Commands.CommandDescriptions[command] or "";
        local Short = Shorthands[command];

        if (Short) then
            table.sort(Short);
            description = description .. "\n" .. L["Shorthands: %s"]:format(table.concat(Short, ", "));
        end

        local label = "/gl " .. command;

        table.insert(Rows, {
            id = "slashCommands." .. command,
            type = "info",
            label = label,
            description = description,
            keywords = Short and table.concat(Short, " ") or nil,
            showIf = function ()
                return matchesFilter(label .. " " .. description);
            end,
        });
    end

    return Rows;
end

Pages.slashCommands = {
    id = "slashCommands",
    title = L["Slash commands"],
    description = L["Shortcuts to Gargul's windows and features. Both /gl and /gargul work as a prefix."],
    keywords = L["command chat macro"],
    Groups = {
        {
            title = L["Options"],
            Settings = {
                {
                    id = "autoOpenCommandHelp",
                    type = "checkbox",
                    label = L["Open on faulty command"],
                    description = L["Open this page when you type a command that doesn't exist"],
                    keywords = L["typo help"],
                },
            },
        },
        {
            title = L["Commands"],
            Settings = (function ()
                local CommandRows = commandRows();

                table.insert(CommandRows, 1, {
                    id = "slashCommands.search",
                    type = "custom",
                    label = L["Find a command"],
                    keywords = L["search filter"],
                    build = function (Parent, Row)
                        Row.CommandRows = { unpack(CommandRows, 2), };

                        return buildCommandFilter(Parent, Row);
                    end,
                });

                return CommandRows;
            end)(),
        },
    },
};

--[[ TROUBLESHOOTING ]]

Pages.troubleshooting = {
    id = "troubleshooting",
    title = L["Troubleshooting"],
    keywords = L["debug reset problem bug"],
    Groups = {
        {
            title = L["Reset"],
            Settings = {
                {
                    id = "troubleshooting.resetUI",
                    type = "button",
                    label = L["Reset Gargul UI"],
                    description = L["Puts every window back in its default size, position and scale. Reloads your UI"],
                    keywords = L["window position size scale offscreen"],
                    buttonText = L["Reset"],
                    confirm = L["Are you sure you want to reset all of Gargul's window sizes, positions and scale? This can't be undone!"],
                    action = function ()
                        GL.Commands:call("resetui");
                    end,
                },
                {
                    id = "troubleshooting.resetSettings",
                    type = "button",
                    label = L["Reset all settings"],
                    description = L["Every setting in the profile you're using goes back to its default, item prices and item rules included. Other profiles, Auto roll profiles and window positions stay. Reloads your UI"],
                    keywords = L["default profile"],
                    buttonText = L["Reset"],
                    confirm = L["Are you sure you want to reset every setting in the profile you're using? This can't be undone!"],
                    action = function ()
                        GL.Commands:call("resetsettings");
                    end,
                },
            },
        },
        {
            title = L["Reporting a problem"],
            help = L["Only turn these on when you're looking into a problem, or when we ask you to on Discord"],
            Settings = {
                {
                    id = "troubleshooting.bugReport",
                    type = "button",
                    label = L["Bug report"],
                    description = L["Creates a report you can share on Discord. You can also type /gl bug"],
                    keywords = L["community help bug support"],
                    buttonText = L["Create"],
                    action = function ()
                        SettingsWindow:handOff(function ()
                            GL.Commands:call("bugreport");

                            return GL.Interface.TextExport.Window;
                        end);
                    end,
                },
                {
                    id = "commTraceEnabled",
                    type = "checkbox",
                    label = L["Record add-on communication"],
                    description = L["Records Gargul's messages this session. Reproduce your issue, then type /gl commtrace to get a report you can share on Discord. Turns itself off after a while"],
                    keywords = L["comm trace recorder support"],
                    onChange = function (enabled)
                        GL.CommRecorder:setEnabled(enabled);
                    end,
                },
                {
                    id = "profilerEnabled",
                    type = "checkbox",
                    label = L["Show add-on usage"],
                    description = L["Shows Gargul's CPU and memory usage. This can lower your FPS"],
                    keywords = L["cpu memory profiler performance fps"],
                    onChange = function (enabled)
                        if (enabled) then
                            GL.Profiler:draw();
                        else
                            GL.Profiler:close();
                        end
                    end,
                },
                {
                    id = "commDebugEnabled",
                    type = "checkbox",
                    label = L["Comm debug messages"],
                    description = L["Prints add-on message traffic in your chat"],
                    keywords = L["communication"],
                },
                {
                    id = "debugModeEnabled",
                    type = "checkbox",
                    label = L["Debug mode"],
                    description = L["Prints debug info in your chat. Meant for people working on Gargul"],
                    keywords = L["developer"],
                },
            },
        },
        {
            title = L["Shared settings"],
            Settings = {
                {
                    id = "SettingsShare.blockIncoming",
                    type = "checkbox",
                    label = L["Block all incoming settings"],
                    description = L["Settings that other players share with you are ignored, you won't be asked whether you want them"],
                    keywords = L["share profile block"],
                },
            },
        },
    },
};
