---@type GL
local _, GL = ...;
local L = Gargul_L;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;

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
                        SettingsWindow:close();
                        GL.Commands:call("start");
                    end,
                },
                {
                    id = "gettingStarted.bonusFeatures",
                    type = "button",
                    label = L["Bonus Features"],
                    description = L["Handy extras like the bag inspector, gear overview and raid groups"],
                    buttonText = L["Open"],
                    action = function ()
                        SettingsWindow:close();
                        GL.Interface.BonusFeatures:open();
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
                        SettingsWindow:close();
                        GL.Interface.Locale:open();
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
                {
                    id = "fontSize",
                    type = "slider",
                    label = L["Font size"],
                    description = L["Text size in the windows that don't have the new look yet"],
                    keywords = L["text scale"],
                    min = 8,
                    max = 16,
                    step = 1,
                    reload = true,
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
                    description = L["Show a message when logging in"],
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
