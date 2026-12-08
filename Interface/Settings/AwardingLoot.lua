---@type GL
local _, GL = ...;
local L = Gargul_L;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

---@class AwardingLootSettings
GL.Interface.Settings.AwardingLoot = {
    description = ("By default, Gargul will attempt to aid in trading items to the winner and post congratulatory messages in the appropriate group channel.\n\nTo award items you can %s an item from your inventory, enemy loot window or trade timer bar."):format(GL.Settings:get("ShortcutKeys.award")),
    wikiUrl = "https://github.com/papa-smurf/Gargul/wiki/Awarding-Items",
};
local AwardingLoot = GL.Interface.Settings.AwardingLoot; ---@type AwardingLootSettings

---@return nil
function AwardingLoot:draw(Parent)
    GL:debug("AwardingLootSettings:draw");

    local Checkboxes = {
        {
            label = L["Award messages"],
            description = L["Gargul will anounce items awarded in raid/party chat"],
            setting = "AwardingLoot.awardMessagesEnabled",
        },
        {
            label = L["Use raid warning"],
            description = L["Announce winners in /rw instead of /ra"],
            setting = "AwardingLoot.announceAwardMessagesInRW",
        },
        {
            label = L["Announce in Guild chat"],
            description = L["Announce items awarded to guildies in your guild chat"],
            setting = "AwardingLoot.announceAwardMessagesInGuildChat",
        },
        {
            label = L["Announce winner's +1"],
            description = L["Announce the winner's +1 total in award messages (only when above 0)"],
            setting = "AwardingLoot.announcePlusOnes",
        },
        {
            label = L["Announce disenchanted items"],
            description = L["Post a message whenever an item is marked as disenchanted"],
            setting = "PackMule.announceDisenchantedItems",
        },
        {
            label = L["Track bonus loot (MoP+)"],
            description = L["Track items won by players using their bonus roll"],
            setting = "AwardingLoot.awardBonusLoot",
        },
        {
            label = L["Auto assign master loot items"],
            description = L["Auto assign an item to the winner after awarding it through master loot (with boss window still open)"],
            setting = "AwardingLoot.autoAssignAfterAwardingAnItem",
        },
        {
            label = L["Auto trade winner"],
            description = L["If you award an item from your inventory then automatically trade the winner if he's within reach"],
            setting = "AwardingLoot.autoTradeAfterAwardingAnItem",
        },
        {
            label = L["Notify in case trade fails"],
            description = L["Send a whisper to the winner if you couldn't open a trade window with them"],
            setting = "AwardingLoot.notifyOfFailedTradeStart",
        },
        {
            label = L["Skip award confirmation dialog"],
            setting = "AwardingLoot.skipAwardConfirmationDialog",
            description = L["Disable the award confirmation. Hold shift while clicking award to temporarily enable/disable skipping this confirmation"],
        },
        {
            label = L["Auto trade disenchanter"],
            setting = "AwardingLoot.autoTradeDisenchanter",
        },
        {
            label = L["Auto trade during combat"],
            setting = "AwardingLoot.autoTradeInCombat",
        },
    };

    Overview:drawCheckboxes(Checkboxes, Parent);
end
