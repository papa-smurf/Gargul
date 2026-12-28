---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;

---@param enabled boolean
---@return string text
---@return boolean enabled
local function onOrOff(enabled)
    return enabled and L["On"] or L["Off"], enabled;
end

--- A situation with the status of the feature that fits it, clicking it opens that feature's page
---
---@param Choice table { id, page, label, description, watch, Events, status = function () return text, isOn end, }
---@return table
local function choice(Choice)
    return {
        id = Choice.id,
        type = "custom",
        label = Choice.label,
        description = Choice.description,
        watch = Choice.watch,
        build = function (_, Row)
            local Status = UI.Chip(Row.Line);
            local Button = UI.Button(Row.Line):text(L["Set up"]);

            Row:clickable(Button, function ()
                SettingsWindow:showPage(Choice.page);
            end);

            Row.fill = function ()
                local text, isOn = Choice.status();

                Status:text(text):variant(isOn and "success" or "default");
            end;

            for _, event in ipairs(Choice.Events or {}) do
                GL.Events:register("SettingsWindow." .. Choice.id .. "." .. event, event, function ()
                    Row.fill();
                end);
            end

            return Button;
        end,
    };
end

---@return table
local function choices()
    local Choices = {
        choice({
            id = "lootGuide.groupLoot",
            page = "gmlSettings",
            label = L["We use group loot, but I decide who gets what"],
            description = L["Gargul Master Loot rolls for everyone, so items go where you want. You need lead or assist, and everyone needs Gargul and has to accept"],
            Events = { "GL.GML_STARTED", "GL.GML_ENDED", },
            status = function ()
                local isActive = GL.GargulMasterLoot.Mode:isActive();

                return isActive and L["Running"] or L["Not running"], isActive;
            end,
        }),
        choice({
            id = "lootGuide.autoRoll",
            page = "autoRoll",
            label = L["I just want Gargul to roll for me"],
            description = L["Auto roll picks Need, Greed or Pass for you on group loot and Gargul rolls"],
            watch = { "AutoRoll.enabled", "AutoRoll.groupLoot", },
            status = function ()
                return onOrOff(GL.AutoRoll:enabled() or GL.AutoRoll:enabledForGroupLoot());
            end,
        }),
    };

    -- Retail has no master loot
    if (not GL.isRetail) then
        table.insert(Choices, 1, choice({
            id = "lootGuide.masterLoot",
            page = "autoLoot",
            label = L["I'm the master looter"],
            description = L["PackMule hands out items the moment you open the loot window. For groups that use master loot"],
            watch = { "PackMule.enabledForMasterLoot", },
            status = function ()
                return onOrOff(Settings:get("PackMule.enabledForMasterLoot"));
            end,
        }));
    end

    return Choices;
end

--[[ PAGE ]]

Pages.lootGuide = {
    id = "lootGuide",
    title = L["Which one do I need?"],
    description = L["There's more than one way to let Gargul handle loot. Pick the situation that fits you."],
    keywords = L["autoloot packmule gml autoroll help"],
    Groups = {
        { Settings = choices(), },
    },
};
