---@type GL
local _, GL = ...;
local L = Gargul_L;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

---@class LootHighlightingSettings
GL.Interface.Settings.LootHighlighting = {
    description = L["By default Gargul will highlight items by applying an animated border, both in a boss' loot window as well as on items that pop up when group loot is active. The settings below allow you to change this behaviour or disable it entirely."],
    wikiUrl = "https://github.com/papa-smurf/Gargul/wiki/Item-Highlighting",
};
local LootHighlighting = GL.Interface.Settings.LootHighlighting; ---@type LootHighlightingSettings

---@return nil
function LootHighlighting:draw(Parent)
    GL:debug("LootHighlightingSettings:draw");

    local Checkboxes = {
        {
            label = L["Highlight items"],
            description = L["Enable or disable all highlighting, regardless of the settings below"],
            setting = "highlightsEnabled",
        },
        {
            label = L["Highlight only my own items"],
            description = L["Items will only receive a glow if they are reserved by you or on your TMB list(s)"],
            setting = "highlightMyItemsOnly",
        },
        {
            label = L["Softres: Highlight soft-reserved items"],
            description = L["Soft-reserved are highlighted\n(yellow glow)"],
            setting = "highlightSoftReservedItems",
        },
        {
            label = L["Softres: Highlight hard-reserved items"],
            description = L["Hard-reserved are highlighted\n(red glow)"],
            setting = "highlightHardReservedItems",
        },
        {
            label = L["TMB/DFT: Highlight wishlisted items"],
            description = L["Wishlisted items are highlighted\n(white glow)"],
            setting = "highlightWishlistedItems",
        },
        {
            label = L["TMB/DFT: Highlight LC items"],
            description = L["Items that have a character (LC) priority are highlighted\n(orange glow)"],
            setting = "highlightPriolistedItems",
        },
    };

    Overview:drawCheckboxes(Checkboxes, Parent);
end
