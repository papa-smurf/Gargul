---@type GL
local _, GL = ...;
local L = Gargul_L;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

---@class MasterLootingSettings
GL.Interface.Settings.MasterLooting = {
    description = "",
};
local MasterLooting = GL.Interface.Settings.MasterLooting; ---@type MasterLootingSettings

---@return nil
function MasterLooting:draw(Parent)
    GL:debug("MasterLootingSettings:draw");

    -- Give classic era users an easy way to change the master looting threshold
    if (GL.isEra) then
        local LootThresholdLabel = GL.AceGUI:Create("Label");
        LootThresholdLabel:SetText(L["Master Loot quality Threshold"]);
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

        local preferredThreshold = GL.Settings:get("MasterLooting.preferredMasterLootingThreshold", 2);
        if (not DropdownItems[preferredThreshold]) then
            preferredThreshold = 2;
        end

        local LootThreshold = GL.AceGUI:Create("Dropdown");
        LootThreshold:SetValue(preferredThreshold);
        LootThreshold:SetList(DropdownItems);
        LootThreshold:SetText(DropdownItems[preferredThreshold]);
        LootThreshold:SetWidth(150);
        LootThreshold:SetCallback("OnValueChanged", function ()
            GL.Settings:set("MasterLooting.preferredMasterLootingThreshold", LootThreshold:GetValue());
        end);
        Parent:AddChild(LootThreshold);

        local VerticalSpacer = GL.AceGUI:Create("SimpleGroup");
        VerticalSpacer:SetLayout("FILL");
        VerticalSpacer:SetWidth(10);
        VerticalSpacer:SetHeight(10);
        Parent:AddChild(VerticalSpacer);

        local ApplyLootThreshold = GL.AceGUI:Create("Button");
        ApplyLootThreshold:SetText(L["Apply"]);
        ApplyLootThreshold:SetWidth("80");
        ApplyLootThreshold:SetCallback("OnClick", function ()
            local Thresholds = {
                [0] = "poor",
                [1] = "common",
                [2] = "uncommon",
                [3] = "rare",
                [4] = "epic",
                [5] = "legendary",
                [6] = "artifact",
                [7] = "heirloom",
                [8] = "wowtoken",
            };
            local threshold = LootThreshold:GetValue();
            GL.SetLootMethod("master", GL.User.name, Thresholds[threshold]);
        end);
        Parent:AddChild(ApplyLootThreshold);

        local HorizontalSpacer = GL.AceGUI:Create("SimpleGroup");
        HorizontalSpacer:SetLayout("FILL");
        HorizontalSpacer:SetFullWidth(true);
        HorizontalSpacer:SetHeight(10);
        Parent:AddChild(HorizontalSpacer);
    end

    local Checkboxes = {
        {
            label = L["Master Looter Popup"],
            description = L["Enable the master looter window that automatically pops up when you are given the role of master looter. It provides easy access to clearing and importing data"],
            setting = "MasterLooting.autoOpenMasterLooterDialog",
        },
        {
            label = L["Announce Master Looter"],
            description = L["Post a message in chat when you are given the role of master looter"],
            setting = "MasterLooting.announceMasterLooter",
        },
        {
            label = L["Announce start of roll"],
            description = L["Post an announcement in /rw when a roll starts"],
            setting = "MasterLooting.announceRollStart",
        },
        {
            label = L["Countdown on rolls"],
            description = L["A countdown will be shown in chat when a roll is coming to an end (e.g: you have 5 seconds to roll)"],
            setting = "MasterLooting.doCountdown",
        },
        {
            label = L["Countdown ONCE"],
            description = L["Announce countdown only once at the desired seconds before end of roll"],
            setting = "MasterLooting.announceCountdownOnce",
        },
    };

    Overview:drawCheckboxes(Checkboxes, Parent);

    local HorizontalSpacer = GL.AceGUI:Create("SimpleGroup");
    HorizontalSpacer:SetLayout("FILL");
    HorizontalSpacer:SetFullWidth(true);
    HorizontalSpacer:SetHeight(20);
    Parent:AddChild(HorizontalSpacer);

    local NumberOfSecondsToCountdown = GL.AceGUI:Create("Slider");
    NumberOfSecondsToCountdown:SetLabel(L["At how many seconds left do you want to start the countdown?"]);
    NumberOfSecondsToCountdown.label:SetTextColor(1, .95686, .40784);
    NumberOfSecondsToCountdown:SetFullWidth(true);
    NumberOfSecondsToCountdown:SetValue(GL.Settings:get("MasterLooting.numberOfSecondsToCountdown", 5));
    NumberOfSecondsToCountdown:SetSliderValues(3, 25, 1);
    NumberOfSecondsToCountdown:SetCallback("OnValueChanged", function (Slider)
        local value = math.floor(tonumber(Slider:GetValue()));

        if (value >= 3) then
            GL.Settings:set("MasterLooting.numberOfSecondsToCountdown", value);
        end
    end);
    Parent:AddChild(NumberOfSecondsToCountdown);

    HorizontalSpacer = GL.AceGUI:Create("SimpleGroup");
    HorizontalSpacer:SetLayout("FILL");
    HorizontalSpacer:SetFullWidth(true);
    HorizontalSpacer:SetHeight(20);
    Parent:AddChild(HorizontalSpacer);

    Overview:drawCheckboxes({
        {
            label = L["Announce end of roll"],
            description = L["When enabled you post an announcement in /rw when a roll has ended"],
            setting = "MasterLooting.announceRollEnd",
        },
    }, Parent);

    HorizontalSpacer = GL.AceGUI:Create("SimpleGroup");
    HorizontalSpacer:SetLayout("FILL");
    HorizontalSpacer:SetFullWidth(true);
    HorizontalSpacer:SetHeight(15);
    Parent:AddChild(HorizontalSpacer);

    local DefaultRollOffNote = GL.AceGUI:Create("EditBox");
    DefaultRollOffNote:DisableButton(true);
    DefaultRollOffNote:SetHeight(20);
    DefaultRollOffNote:SetFullWidth(true);
    DefaultRollOffNote:SetText(GL.Settings:get("MasterLooting.defaultRollOffNote", "/roll 100 for MS or /roll 99 for OS"));
    DefaultRollOffNote:SetLabel(("|cff%sSet a default note that's shown when rolling off items, pipes ( | ) are not allowed!|r"):format(
            GL:classHexColor("rogue")
    ));
    DefaultRollOffNote:SetCallback("OnTextChanged", function (self)
        local value = self:GetText();

        if (type(value) ~= "string"
            or GL:strContains(value, "|")
        ) then
            GL:warning(L["Invalid note provided"]);
            GL.Settings:set("MasterLooting.defaultRollOffNote", "/roll 100 for MS or /roll 99 for OS")
        end

        GL.Settings:set("MasterLooting.defaultRollOffNote", value);
    end);
    Parent:AddChild(DefaultRollOffNote);

    Checkboxes = {
        {
            label = L["Always show default note instead of item priority"],
            description = L["Gargul uses item priorities (if available) when rolling off items. Enabling this means you can use your custom default note instead"],
            setting = "MasterLooting.alwaysUseDefaultNote",
            callback = function ()
                GL.MasterLooterUI:updateItemNote();
            end
        },
    };

    Overview:drawCheckboxes(Checkboxes, Parent);
end
