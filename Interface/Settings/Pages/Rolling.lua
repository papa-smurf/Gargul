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

--[[ LOOT HIGHLIGHTING ]]

Pages.highlighting = {
    id = "highlighting",
    title = L["Loot highlighting"],
    description = L["Items you or your raid care about get a glowing border in the loot window and on group loot rolls."],
    keywords = L["glow border highlight"],
    Groups = {
        {
            title = L["Loot highlighting"],
            Settings = {
                {
                    id = "highlightsEnabled",
                    type = "checkbox",
                    label = L["Highlight items"],
                    description = L["Turn this off to never highlight anything"],
                    keywords = L["glow border"],
                },
                {
                    id = "highlightMyItemsOnly",
                    type = "checkbox",
                    label = L["Only my own items"],
                    description = L["Only highlight items you reserved or have on your TMB or DFT lists"],
                    parent = "highlightsEnabled",
                },
            },
        },
        {
            title = L["What to highlight"],
            Settings = {
                {
                    id = "highlightSoftReservedItems",
                    type = "checkbox",
                    label = L["Soft-reserved items"],
                    description = L["Yellow glow"],
                    keywords = L["softres sr"],
                    parent = "highlightsEnabled",
                },
                {
                    id = "highlightHardReservedItems",
                    type = "checkbox",
                    label = L["Hard-reserved items"],
                    description = L["Red glow"],
                    keywords = L["softres hr"],
                    parent = "highlightsEnabled",
                },
                {
                    id = "highlightWishlistedItems",
                    type = "checkbox",
                    label = L["Wishlisted items"],
                    description = L["White glow, from TMB or DFT"],
                    keywords = L["tmb dft wishlist"],
                    parent = "highlightsEnabled",
                },
                {
                    id = "highlightPriolistedItems",
                    type = "checkbox",
                    label = L["Items with a loot priority"],
                    description = L["Orange glow, for items with a character priority (LC) in TMB or DFT"],
                    keywords = L["tmb dft prio lc"],
                    parent = "highlightsEnabled",
                },
            },
        },
    },
};
