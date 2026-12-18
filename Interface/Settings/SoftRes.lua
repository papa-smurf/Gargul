---@type GL
local _, GL = ...;
local L = Gargul_L;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

---@class SoftResSettings
GL.Interface.Settings.SoftRes = {
    description = L["Make a softreserve on softres.it and type |c00A79EFF/gl sr|r in-game to get started!"],
    wikiUrl = "https://github.com/papa-smurf/Gargul/wiki/Importing-Soft-Reserves",
};
local SoftRes = GL.Interface.Settings.SoftRes; ---@type SoftResSettings

---@return nil
function SoftRes:draw(Parent)
    GL:debug("SoftResSettings:draw");

    local Checkboxes = {
        {
            label = L["Enable"],
            description = L["Show Softres data on tooltips"],
            setting = "SoftRes.enableTooltips",
        },
        {
            label = L["Show players in group only"],
            description = L["When in a group you only see players who are there with you on item tooltips and dropped loot announcements"],
            setting = "SoftRes.hideInfoOfPeopleNotInGroup",
        },
        {
            label = L["Announce details of dropped loot"],
            description = L["Softres details of dropped loot are also announced in chat"],
            setting = "SoftRes.announceInfoInChat",
        },
        {
            label = L["Announce details when rolling out loot"],
            description = L["Softres details will also be included whenever you roll out an item"],
            setting = "SoftRes.announceInfoWhenRolling",
        },
        {
            label = L["Whisper command"],
            description = ("Players can whisper '|cff%s!sr|r' or '|cff%s!softres|r' to you to double-check their soft-reserves"):format(
                GL:classHexColor("rogue"),
                GL:classHexColor("rogue")
            ),
            setting = "SoftRes.enableWhisperCommand",
        },
        {
            label = L["Fix character names"],
            description = L["Players tend to misspell their character names on soft-res. Gargul will attempt to fix those when importing soft-reserves"],
            setting = "SoftRes.fixPlayerNames",
        },
    };

    Overview:drawCheckboxes(Checkboxes, Parent);

    Overview:drawHeader(L["Bad luck protection"], Parent);

    Overview:drawCheckboxes({
        {
            label = L["Import bad luck protection"],
            description = L["Softres.it bad luck protection is turned into boosted rolls when you import soft-reserves"],
            setting = "SoftRes.BadLuckProtection.importBonusRolls",
        },
        {
            label = L["Combine item and shared pool"],
            description = L["Players with bad luck protection for an item and a shared pool get an extra button to roll with both combined"],
            setting = "SoftRes.BadLuckProtection.allowCombined",
        },
        {
            label = L["Allow on items that weren't reserved"],
            description = L["When the softres.it raid allows it, players can use their shared pool on items they didn't reserve"],
            setting = "SoftRes.BadLuckProtection.allowUnreserved",
        },
    }, Parent);

    local HorizontalSpacer = GL.AceGUI:Create("SimpleGroup");
    HorizontalSpacer:SetLayout("FILL");
    HorizontalSpacer:SetFullWidth(true);
    HorizontalSpacer:SetHeight(20);
    Parent:AddChild(HorizontalSpacer);

    local OpenSoftRes = GL.AceGUI:Create("Button");
    OpenSoftRes:SetText(L["Softres"]);
    OpenSoftRes:SetCallback("OnClick", function ()
        GL.Settings:close();
        GL.Commands:call("softreserves");
    end);
    Parent:AddChild(OpenSoftRes);
end
