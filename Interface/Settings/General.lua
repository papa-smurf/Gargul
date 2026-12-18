---@type GL
local _, GL = ...;
local L = Gargul_L;

---@type SettingsOverview
local Overview = GL.Interface.Settings.Overview;

---@class GeneralSettings
GL.Interface.Settings.General = {};

---@type GeneralSettings
local General = GL.Interface.Settings.General;

---@return nil
function General:draw(Parent)
    local Spacer = GL.AceGUI:Create("SimpleGroup");
    Spacer:SetLayout("FILL");
    Spacer:SetFullWidth(true);
    Spacer:SetHeight(20);
    Parent:AddChild(Spacer);

    local ChatMessageLanguage = GL.AceGUI:Create("Button");
    ChatMessageLanguage:SetText(L["Change chat message language"]);
    ChatMessageLanguage:SetFullWidth(true);
    ChatMessageLanguage:SetCallback("OnClick", function ()
        GL.Settings:close();
        GL.Interface.Locale:open();
    end);
    Parent:AddChild(ChatMessageLanguage);

    Spacer = GL.AceGUI:Create("SimpleGroup");
    Spacer:SetLayout("FILL");
    Spacer:SetFullWidth(true);
    Spacer:SetHeight(20);
    Parent:AddChild(Spacer);

    Overview:drawCheckboxes({
        {
            label = L["Welcome message"],
            description = L["Show a message when logging in"],
            setting = "welcomeMessage",
        },
    }, Parent);

    --- WotLK only
    if (GL.isClassic) then
        Overview:drawCheckboxes({
            {
                label = L["Link normal and hard mode items in TOGC and ICC"],
                description = L["Enabling this makes sure that TMB/DFT entries on normal mode TOGC/ICC items also show up on their hardmode counterpart (and vice versa!)"],
                setting = "MasterLooting.linkNormalAndHardModeItems",
            },
        }, Parent);
    end

    Overview:drawCheckboxes({
        {
            label = L["Show changelog"],
            description = L["Enable or disable the changelog which displays important update details after updating Gargul"],
            setting = "changeLog",
        },
        {
            label = L["Show update alert"],
            description = L["Show an alert when there's an update. We believe in \"release early, release often\", it allows us to respond to bugs more quickly and limits the severity of issues. Like the add-on? Then updating is the easiest way to support."],
            setting = "showUpdateAlert",
        },
        {
            label = L["Show award alert"],
            description = L["Show an alert when you're awarded an item. Left-click the alert to open this setting"],
            setting = "showAwardAlert",
        },
        {
            label = L["No sounds"],
            setting = "noSounds",
        },
    }, Parent);

    Spacer = GL.AceGUI:Create("SimpleGroup");
    Spacer:SetLayout("FILL");
    Spacer:SetFullWidth(true);
    Spacer:SetHeight(20);
    Parent:AddChild(Spacer);

    local SoundChannelLabel = GL.AceGUI:Create("Label");
    SoundChannelLabel:SetColor(1, .95686, .40784);
    SoundChannelLabel:SetText(L["On which channel should Gargul output its sounds (default SFX)"]);
    SoundChannelLabel:SetHeight(20);
    SoundChannelLabel:SetFullWidth(true);
    Parent:AddChild(SoundChannelLabel);

    local SoundChannels = {
        Master = L["Master"],
        Music = L["Music"],
        SFX = L["SFX"],
        Ambience = L["Ambience"],
        Dialog = L["Dialog"],
    };

    local SoundChannelDropdown = GL.AceGUI:Create("Dropdown");
    SoundChannelDropdown:SetValue(GL.Settings:get("soundChannel"));
    SoundChannelDropdown:SetList(SoundChannels);
    SoundChannelDropdown:SetText(GL.Settings:get("soundChannel"));
    SoundChannelDropdown:SetWidth(250);
    SoundChannelDropdown:SetCallback("OnValueChanged", function ()
        local channel = SoundChannelDropdown:GetValue();
        GL.Settings:set("soundChannel", channel);
    end);
    Parent:AddChild(SoundChannelDropdown);

    Spacer = GL.AceGUI:Create("SimpleGroup");
    Spacer:SetLayout("FILL");
    Spacer:SetFullWidth(true);
    Spacer:SetHeight(20);
    Parent:AddChild(Spacer);

    local ThemeLabel = GL.AceGUI:Create("Label");
    ThemeLabel:SetColor(1, .95686, .40784);
    ThemeLabel:SetText(L["Window theme"]);
    ThemeLabel:SetHeight(20);
    ThemeLabel:SetFullWidth(true);
    Parent:AddChild(ThemeLabel);

    local themeNames = GL.UI:themes();
    local Themes = {};
    for _, name in ipairs(themeNames) do
        Themes[name] = name;
    end

    local ThemeDropdown = GL.AceGUI:Create("Dropdown");
    ThemeDropdown:SetList(Themes, themeNames);
    ThemeDropdown:SetValue(GL.UI:theme().name);
    ThemeDropdown:SetWidth(250);
    ThemeDropdown:SetCallback("OnValueChanged", function (_, _, name)
        GL.UI:activateTheme(name, true);
    end);
    Parent:AddChild(ThemeDropdown);
end
