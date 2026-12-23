---@type GL
local _, GL = ...;
local L = Gargul_L;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;
local Format = SettingsWindow.Rows.Format;

--[[ ROLL WINDOW ]]

Pages.rollWindow = {
    id = "rollWindow",
    title = L["Roll window"],
    keywords = L["roller need greed pass ms os"],
    Groups = {
        {
            title = L["Roll window"],
            Settings = {
                {
                    id = "Rolling.showRollOffWindow",
                    type = "checkbox",
                    label = L["Show the roll window"],
                    description = L["Show the roll window with timer roll buttons whenever the master looter starts a roll. This only works if the master looter uses Gargul!"],
                },
                {
                    id = "Rolling.closeAfterRoll",
                    type = "checkbox",
                    label = L["Close after roll"],
                    description = L["Automatically close the window after rolling"],
                    parent = "Rolling.showRollOffWindow",
                },
                {
                    id = "Rolling.dontShowOnUnusableItems",
                    type = "checkbox",
                    label = L["Don't show on unusable items"],
                    description = L["Don't show the window if you can't use the item (lvl / class restriction etc.)"],
                    parent = "Rolling.showRollOffWindow",
                },
                {
                    id = "Rolling.showRollTracker",
                    type = "checkbox",
                    label = L["Show roll tracker"],
                    description = L["Show incoming rolls on the roll window so you can see who rolled what"],
                    parent = "Rolling.showRollOffWindow",
                },
                {
                    id = "Rolling.scale",
                    type = "slider",
                    label = L["Roll window scale"],
                    keywords = L["size magnification"],
                    min = .8,
                    max = 1.8,
                    step = .1,
                    format = Format.percentage,
                    parent = "Rolling.showRollOffWindow",
                    onChange = function (value)
                        local Window = GL.RollerUI.Window;

                        if (Window and Window.rescale) then
                            Window:rescale(value);
                        end
                    end,
                },
            },
        },
        {
            title = L["Items you want"],
            Settings = {
                {
                    id = "Rolling.notifyOnItemOfInterest",
                    type = "checkbox",
                    label = L["Chat message for items you want"],
                    description = L["Print a chat message when an item you reserved or have on prio or wishlist is rolled out"],
                    keywords = L["reserve prio wishlist notify"],
                },
                {
                    id = "Rolling.itemOfInterestSound",
                    type = "sound",
                    label = L["Sound for items you want"],
                    description = L["Plays when an item you reserved or have on prio or wishlist is rolled out"],
                    keywords = L["audio alert"],
                },
            },
        },
        {
            title = L["Auto roll"],
            Settings = {
                {
                    id = "AutoRoll.enabled",
                    type = "checkbox",
                    label = L["Enable Auto Roll"],
                    description = L["Automatically roll need, greed or pass based on your saved rules when a Gargul roll is announced. Does not work with group loot rolls. Manage rules via the Auto Roll Rules section or |c00A79EFF/gl autoroll|r"],
                },
                {
                    id = "rolling.autoRollRules",
                    type = "button",
                    label = L["Auto roll rules"],
                    description = L["Pick per item whether to roll need, greed or pass"],
                    buttonText = L["Open"],
                    action = function ()
                        SettingsWindow:showPage("autoRoll");
                    end,
                },
            },
        },
    },
};
