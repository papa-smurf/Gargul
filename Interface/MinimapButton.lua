local L = Gargul_L;

---@type GL
local _, GL = ...;

local LibDataBroker = LibStub("LibDataBroker-1.1");

---@class MinimapButton
GL.MinimapButton = LibStub("LibDBIcon-1.0");
local MinimapButton = GL.MinimapButton; ---@type MinimapButton

--[[ CONSTANTS ]]
local ACTIONS = {
    DISABLED = function () return; end,
    GARGUL = function () GL.Commands:call("settings"); end,
    SOFTRES = function () GL.Commands:call("softres"); end,
    GDKP = function () GL.Commands:call("gdkp"); end,
    MULTIAUCTION = function () GL.Commands:call("multiauction"); end,
    GDKP_LEDGER = function ()
        local sessionID = GL.GDKP.Session:activeSessionID();
        if (not sessionID) then
            return;
        end

        GL.Interface.GDKP.LedgerList:open(sessionID);
    end,
    GDKP_CUTS = function ()
        local sessionID = GL.GDKP.Session:activeSessionID();
        if (not sessionID) then
            return;
        end

        GL.Interface.GDKP.Distribute.Overview:open(sessionID);
    end,
    IMPORT = function () GL.Commands:call("import"); end,
    EXPORT = function () GL.Commands:call("export"); end,
    AWARDHISTORY = function () GL.Commands:call("awardhistory"); end,
    PLUS_ONE = function () GL.Commands:call("plusones"); end,
    BOOSTED_ROLLS = function () GL.Commands:call("boostedrolls"); end,
    BONUS_FEATURES = function () GL.Commands:call("extras"); end,
};

local MODIFIERS = {
    CTRL = L["Ctrl"],
    ALT = L["Alt"],
    SHIFT = L["Shift"],
    CLICK = L["Click"],
    RIGHTCLICK = L["Right-click"],
    MIDDLECLICK = L["Middle-click"],
};

local SHORTCUT_ORDER = {
    "CLICK",
    "RIGHTCLICK",
    "MIDDLECLICK",
    "SHIFT_CLICK",
    "SHIFT_RIGHTCLICK",
    "SHIFT_MIDDLECLICK",
    "ALT_CLICK",
    "ALT_RIGHTCLICK",
    "ALT_MIDDLECLICK",
    "CTRL_CLICK",
    "CTRL_RIGHTCLICK",
    "CTRL_MIDDLECLICK",
    "ALT_SHIFT_CLICK",
    "ALT_SHIFT_RIGHTCLICK",
    "ALT_SHIFT_MIDDLECLICK",
    "CTRL_SHIFT_CLICK",
    "CTRL_SHIFT_RIGHTCLICK",
    "CTRL_SHIFT_MIDDLECLICK",
}

local EXPLANATIONS = {
    DISABLED = "--",
    GARGUL = L["Open Gargul"],
    SOFTRES = L["Soft-Reserves"],
    GDKP = L["GDKP"],
    MULTIAUCTION = L["Multiauction"],
    GDKP_LEDGER = L["GDKP Ledger"],
    GDKP_CUTS = L["GDKP Cuts"],
    IMPORT = L["Import data"],
    EXPORT = L["Export data"],
    AWARDHISTORY = L["Awarded loot history"],
    PLUS_ONE = L["+1"],
    BOOSTED_ROLLS = L["Boosted Rolls"],
    BONUS_FEATURES = L["Bonus Features"],
};

--- "SHIFT_RIGHTCLICK" reads as "Shift + Right-click"
---
---@param shortcut string
---@return string
local function shortcutName(shortcut)
    local Parts = {};

    for part in shortcut:gmatch("[^_]+") do
        table.insert(Parts, MODIFIERS[part]);
    end

    return table.concat(Parts, " + ");
end

--- Tell LibDBIcon, and addons that group minimap icons, whether ours is turned off
---@return boolean enabled
local function syncHideFlag()
    local enabled = GL.Settings:get("MinimapButton.enabled") and true or false;
    GL.DB.MinimapButton.hide = not enabled;

    return enabled;
end

---@return nil
function MinimapButton:_init()
    local GLDataBroker = LibDataBroker:NewDataObject("Gargul", {
        type = "data source",
        text = L["Gargul"],
        icon = "Interface/AddOns/Gargul/Assets/Buttons/minimap",
        OnClick = function (_, mouseButtonPressed)
            local ButtonActions = GL.Settings:get("MinimapButton.Actions");
            local clickCombination = GL.Events:getClickCombination(mouseButtonPressed);
            ACTIONS[ButtonActions[clickCombination]]();
        end,
        OnTooltipShow = function (tooltip)
            local ButtonActions = GL.Settings:get("MinimapButton.Actions");

            tooltip:AddLine(("|cff%s%s %s%s|r"):format(GL.Data.Constants.addonHexColor, L["Gargul"], L["v"], GL.version));

            tooltip:AddLine(" ");

            local mutedR, mutedG, mutedB = unpack(GL.UI:color("muted"));
            for _, shortcut in ipairs(SHORTCUT_ORDER) do
                local action = ButtonActions[shortcut];

                if (action ~= "DISABLED") then
                    tooltip:AddDoubleLine(shortcutName(shortcut), EXPLANATIONS[action], mutedR, mutedG, mutedB, 1, 1, 1);
                end
            end

            tooltip:AddLine(" ");
            tooltip:AddLine(L["Change settings in /gl minimap"], mutedR, mutedG, mutedB);
        end,
    });

    -- LibDBIcon shows or hides the icon on login based on this
    syncHideFlag();
    MinimapButton:Register("Gargul", GLDataBroker, GL.DB.MinimapButton);
end

--- Apply the player's minimap icon setting
---@return nil
function MinimapButton:drawOrHide()
    if (syncHideFlag()) then
        MinimapButton:Show("Gargul");
    else
        MinimapButton:Hide("Gargul");
    end
end