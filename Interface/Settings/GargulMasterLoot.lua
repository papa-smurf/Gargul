---@type GL
local _, GL = ...;
local L = Gargul_L;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

--[[ CONSTANTS ]]
local REFRESH_TIMER_ID = "Settings.GargulMasterLoot.Refresh";

---@class GargulMasterLootSettings
local GargulMasterLoot = {
    description = L["Master loot via group loot: everyone opts in and Gargul passes on tradable loot for them, the master looter Needs everything and hands items out via trades. Start it here, from the right-click menu of your own portrait or with |c00A79EFF/gl gml|r."],
};
GL.Interface.Settings.GargulMasterLoot = GargulMasterLoot; ---@type GargulMasterLootSettings

---@return nil
function GargulMasterLoot:draw(Parent)
    local AceGUI = GL.AceGUI;
    local Mode = GL.GargulMasterLoot.Mode;

    local StatusHeading = AceGUI:Create("Heading");
    StatusHeading:SetFullWidth(true);
    StatusHeading:SetText(L["Status"]);
    Parent:AddChild(StatusHeading);

    local Status = AceGUI:Create("Label");
    Status:SetFontObject(_G.GameFontHighlight);
    Status:SetFullWidth(true);
    Parent:AddChild(Status);

    Overview:drawSpacer(Parent, nil, 10);

    local StartStopButton = AceGUI:Create("Button");
    StartStopButton:SetWidth(200);
    Parent:AddChild(StartStopButton);

    local AskAgainButton = AceGUI:Create("Button");
    AskAgainButton:SetText(L["Ask again"]);
    AskAgainButton:SetWidth(120);
    AskAgainButton:SetCallback("OnEnter", function ()
        GameTooltip:SetOwner(AskAgainButton.frame, "ANCHOR_TOP");
        GameTooltip:AddLine("Ask everyone who isn't protected yet to opt in again");
        GameTooltip:Show();
    end);
    AskAgainButton:SetCallback("OnLeave", function ()
        GameTooltip:Hide();
    end);
    Parent:AddChild(AskAgainButton);

    local statusText;
    local refresh;
    refresh = function ()
        local text = table.concat(Mode:statusLines(), "\n");
        local label, action = GL.Interface.GargulMasterLoot.UnitMenu:entry();

        StartStopButton:SetText(label or "Start Gargul Master Loot");
        StartStopButton:SetDisabled(not label);
        StartStopButton:SetCallback("OnClick", function ()
            if (action) then
                action();
            end

            refresh();
        end);

        AskAgainButton:SetDisabled(not Mode.Check and not Mode:isMasterLooter());
        AskAgainButton:SetCallback("OnClick", function ()
            Mode:askAgain();
            refresh();
        end);

        if (text ~= statusText) then
            statusText = text;
            Status:SetText(text);
            Parent:DoLayout();
        end
    end;

    refresh();
    GL:interval(2, REFRESH_TIMER_ID, refresh);

    Overview:drawSpacer(Parent, nil, 15);

    local SettingsHeading = AceGUI:Create("Heading");
    SettingsHeading:SetFullWidth(true);
    SettingsHeading:SetText(L["Settings"]);
    Parent:AddChild(SettingsHeading);

    -- Era and Forever can go all the way down to poor, so give them an easy way to change the group loot threshold
    if (GL.isEra) then
        local LootThresholdLabel = AceGUI:Create("Label");
        LootThresholdLabel:SetText(L["Loot quality Threshold"]);
        LootThresholdLabel:SetColor(1, .95686, .40784);
        LootThresholdLabel:SetHeight(20);
        LootThresholdLabel:SetFullWidth(true);
        Parent:AddChild(LootThresholdLabel);

        local DropdownItems = {
            [0] = L["0 - Poor"],
            [1] = L["1 - Common"],
            [2] = L["2 - Uncommon"],
            [3] = L["3 - Rare"],
            [4] = L["4 - Epic"],
            [5] = L["5 - Legendary"],
        };
        local Thresholds = {
            [0] = "poor",
            [1] = "common",
            [2] = "uncommon",
            [3] = "rare",
            [4] = "epic",
            [5] = "legendary",
        };

        local currentThreshold = GetLootThreshold and tonumber(GetLootThreshold());
        if (not currentThreshold or not DropdownItems[currentThreshold]) then
            currentThreshold = GL.Settings:get("MasterLooting.preferredMasterLootingThreshold", 2);
        end
        if (not DropdownItems[currentThreshold]) then
            currentThreshold = 2;
        end

        local LootThreshold = AceGUI:Create("Dropdown");
        LootThreshold:SetValue(currentThreshold);
        LootThreshold:SetList(DropdownItems);
        LootThreshold:SetText(DropdownItems[currentThreshold]);
        LootThreshold:SetWidth(150);
        Parent:AddChild(LootThreshold);

        Overview:drawSpacer(Parent, 10, 10);

        local ApplyLootThreshold = AceGUI:Create("Button");
        ApplyLootThreshold:SetText(L["Apply"]);
        ApplyLootThreshold:SetWidth(80);
        ApplyLootThreshold:SetCallback("OnClick", function ()
            if (not GL.User.isLead) then
                GL:warning(L["Only the group leader can change the loot threshold"]);
                return;
            end

            GL.SetLootThreshold(Thresholds[LootThreshold:GetValue()]);
        end);
        Parent:AddChild(ApplyLootThreshold);

        Overview:drawSpacer(Parent, nil, 10);
    end

    Overview:drawCheckboxes({
        {
            label = L["Auto roll as master looter"],
            description = L["Automatically Need (or Greed when you can't Need) on every item Gargul Master Loot covers while you're its master looter. When this is off Gargul reminds you to roll before time runs out: everyone else passes, so nobody wins what you don't roll on"],
            setting = "GargulMasterLoot.autoRoll",
        },
        {
            label = L["Announce players who roll instead of passing"],
            description = L["Post a message in group chat when someone who opted in rolls on an item instead of passing"],
            setting = "GargulMasterLoot.announceViolations",
        },
        {
            label = L["Auto accept from guild members"],
            description = L["Skip the opt-in dialog and join Gargul Master Loot right away when the master looter is in your guild"],
            setting = "GargulMasterLoot.autoAcceptFromGuild",
        },
    }, Parent);
end

---@return nil
function GargulMasterLoot:onClose()
    GL:cancelTimer(REFRESH_TIMER_ID);
end
