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
