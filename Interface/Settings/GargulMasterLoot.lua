---@type GL
local _, GL = ...;
local L = Gargul_L;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

--[[ CONSTANTS ]]
local REFRESH_TIMER_ID = "Settings.GargulMasterLoot.Refresh";
local MEMBER_BOX_THRESHOLD = 10;
local MEMBER_BOX_HEIGHT = 160;

---@class GargulMasterLootSettings
local GargulMasterLoot = {
    description = ("%s %s"):format(
        L["Master loot via group loot: everyone opts in and Gargul rolls for them. For each item quality the master looter picks who gets the loot: a random player, the master looter, or a player they assign."],
        L["Start it here, from the right-click menu of your own portrait or with |c00A79EFF/gl gml|r."]
    ),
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

    local MemberHolder = AceGUI:Create("SimpleGroup");
    MemberHolder:SetFullWidth(true);
    MemberHolder:SetLayout("Flow");
    Parent:AddChild(MemberHolder);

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

    local statusText, memberText, membersBoxed, MemberList, MemberScroll;
    local refresh;
    refresh = function ()
        local Lines, MemberLines = Mode:status();
        local text = table.concat(Lines, "\n");
        local newMemberText = table.concat(MemberLines, "\n");
        local boxed = #MemberLines > MEMBER_BOX_THRESHOLD;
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

        if (text == statusText and newMemberText == memberText) then
            return;
        end

        if (boxed ~= membersBoxed) then
            membersBoxed = boxed;
            MemberList, MemberScroll = self:drawMemberList(MemberHolder, boxed);
        end

        statusText = text;
        memberText = newMemberText;
        Status:SetText(text);
        MemberList:SetText(newMemberText);

        if (MemberScroll) then
            MemberScroll:DoLayout();
        end

        MemberHolder:DoLayout();
        Parent:DoLayout();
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

    self:drawQualityActions(Parent);

    Overview:drawCheckboxes({
        {
            label = L["Auto roll as master looter"],
            description = L["Automatically Need (or Greed when you can't Need) on items set to Self while you're the master looter. When this is off Gargul reminds you to roll before time runs out: everyone else passes, so nobody wins what you don't roll on"],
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

--- The member list goes under the status, or in its own scroll box once it gets long
---
---@param Holder table
---@param boxed boolean
---@return table MemberList
---@return table? MemberScroll
function GargulMasterLoot:drawMemberList(Holder, boxed)
    local AceGUI = GL.AceGUI;

    Holder:ReleaseChildren();

    local MemberList = AceGUI:Create("Label");
    MemberList:SetFontObject(_G.GameFontHighlight);
    MemberList:SetFullWidth(true);

    if (not boxed) then
        Holder:AddChild(MemberList);

        return MemberList;
    end

    local Box = AceGUI:Create("SimpleGroup");
    Box:SetFullWidth(true);
    Box:SetHeight(MEMBER_BOX_HEIGHT);
    Box:SetLayout("Fill");
    Holder:AddChild(Box);

    local MemberScroll = AceGUI:Create("ScrollFrame");
    MemberScroll:SetLayout("Flow");
    Box:AddChild(MemberScroll);
    MemberScroll:AddChild(MemberList);

    return MemberList, MemberScroll;
end

--- One dropdown per item quality and one for recipes: what happens to those items
---
---@param Parent table
---@return nil
function GargulMasterLoot:drawQualityActions(Parent)
    local AceGUI = GL.AceGUI;
    local Mode = GL.GargulMasterLoot.Mode;
    local ItemActions = GL.Data.Constants.GargulMasterLoot.ItemActions;
    local ItemQualityColors = GL.Data.Constants.ItemQualityColors;

    local Explanation = AceGUI:Create("Label");
    Explanation:SetFullWidth(true);
    Explanation:SetText(L["What happens to items of each quality:\n|c00A79EFFRandom|r everyone with free bag space Greeds\n|c00A79EFFSelf|r everyone passes, you Need\n|c00A79EFFAssign|r nobody sees roll buttons, you pick who gets the item before time runs out (you keep it otherwise)\n\nLegendary and untradable items are always assigned. Changes apply to a running session right away."]);
    Parent:AddChild(Explanation);

    Overview:drawSpacer(Parent, nil, 6);

    local Options = {
        [ItemActions.RANDOM] = L["Random"],
        [ItemActions.SELF] = L["Self"],
        [ItemActions.ASSIGN] = L["Assign"],
    };
    local Order = { ItemActions.RANDOM, ItemActions.SELF, ItemActions.ASSIGN, };

    local function drawDropdown(label, key)
        local setting = "GargulMasterLoot.QualityActions." .. key;

        local Dropdown = AceGUI:Create("Dropdown");
        Dropdown:SetLabel(label);
        Dropdown:SetList(Options, Order);
        Dropdown:SetValue(GL.Settings:get(setting));
        Dropdown:SetWidth(100);
        Dropdown:SetCallback("OnValueChanged", function (_, _, value)
            GL.Settings:set(setting, value);
        end);
        Parent:AddChild(Dropdown);
    end

    -- Only Era and Forever let the loot threshold go below uncommon
    for quality = GL.isEra and 0 or 2, 4 do
        local Color = ItemQualityColors[quality];
        drawDropdown(("|c00%s%s|r"):format(Color.hex, L[Color.description]), Mode.QualityKeys[quality]);
    end

    drawDropdown(L["Recipes"], Mode.RECIPE_KEY);

    Overview:drawSpacer(Parent, nil, 10);

    local ItemRulesButton = AceGUI:Create("Button");
    ItemRulesButton:SetText((L["Item rules (%d)"]):format(GL:count(Mode:ownItemRules())));
    ItemRulesButton:SetWidth(180);
    ItemRulesButton:SetCallback("OnClick", function ()
        Overview:showSection("GargulMasterLootItemRules");
    end);
    ItemRulesButton:SetCallback("OnEnter", function ()
        GameTooltip:SetOwner(ItemRulesButton.frame, "ANCHOR_TOP");
        GameTooltip:AddLine(L["Pick an action for specific items, it beats the action of their quality"]);
        GameTooltip:Show();
    end);
    ItemRulesButton:SetCallback("OnLeave", function ()
        GameTooltip:Hide();
    end);
    Parent:AddChild(ItemRulesButton);

    Overview:drawSpacer(Parent, nil, 15);
end

---@return nil
function GargulMasterLoot:onClose()
    GL:cancelTimer(REFRESH_TIMER_ID);
end
