---@type GL
local _, GL = ...;
local L = Gargul_L;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

---@class SRPlusSettings
GL.Interface.Settings.SRPlus = {
    description = L["Reserve on sr.plus and type |c00A79EFF/gl sr+|r in-game to get started. A plus lifts a raider's whole roll on their item, 1-100 becomes 30-130, and Gargul handles the range for them."],
};
local SRPlus = GL.Interface.Settings.SRPlus; ---@type SRPlusSettings

---@param Parent table
---@return nil
function SRPlus:draw(Parent)
    local Checkboxes = {
        {
            label = L["Enable"],
            description = L["Show SR+ data on tooltips"],
            setting = "SRPlus.enableTooltips",
        },
        {
            label = L["Show players in group only"],
            description = L["When in a group you only see players who are there with you on item tooltips and dropped loot announcements"],
            setting = "SRPlus.hideInfoOfPeopleNotInGroup",
        },
        {
            label = L["Announce details of dropped loot"],
            description = L["SR+ details of dropped loot are also announced in chat"],
            setting = "SRPlus.announceInfoInChat",
        },
        {
            label = L["Announce details when rolling out loot"],
            description = L["SR+ details will also be included whenever you roll out an item"],
            setting = "SRPlus.announceInfoWhenRolling",
        },
        {
            label = L["Whisper command"],
            description = (L["Players can whisper '%s' to you to double-check their reserves and roll ranges"]):format(
                ("|cff%s!sr+|r"):format(GL:classHexColor("rogue"))
            ),
            setting = "SRPlus.enableWhisperCommand",
        },
        {
            label = L["Fix character names"],
            description = L["Players tend to misspell their character names when reserving. Gargul will attempt to fix those when importing SR+ reserves"],
            setting = "SRPlus.fixPlayerNames",
        },
    };

    Overview:drawCheckboxes(Checkboxes, Parent);

    local HorizontalSpacer = GL.AceGUI:Create("SimpleGroup");
    HorizontalSpacer:SetLayout("FILL");
    HorizontalSpacer:SetFullWidth(true);
    HorizontalSpacer:SetHeight(20);
    Parent:AddChild(HorizontalSpacer);

    local OpenSRPlus = GL.AceGUI:Create("Button");
    OpenSRPlus:SetText(L["SR+"]);
    OpenSRPlus:SetCallback("OnClick", function ()
        GL.Settings:close();
        GL.Commands:call("srplus");
    end);
    Parent:AddChild(OpenSRPlus);
end
