local L = Gargul_L;

---@type GL
local _, GL = ...;

--[[ CONSTANTS ]]
local DEFAULT = "default";

--- The branding of a GDKP organizer: shown next to the multi-auction bid window and used for the cut mails.
--- The logo lives in Assets/Identities/<id>, the caption is shown under it.
---
---@class IdentityInterface
local Identity = {

    --[[ ================== DEFAULT ================== ]]
    [DEFAULT] = {
        id = DEFAULT,
        caption = "Gargul GDKP",
        cutMailSubject = L["Gargul GDKP: %sg"],
    },

    --[[ ================== GARGUL  ================== ]]
    ["54402906-2451533554"] = {
        id = "gargul",
        caption = "Gargul",
        url = "https://discord.com/invite/5Nvcrt4u",
        urlInfo = "Join our Discord server to learn more about our guild and joining our ranks!",
        tooltip = L["Gargul is recruiting, click for more info!"],
        cutMailSubject = L["Gargul GDKP: %sg"],
        Realms = { "firemaw", },
    },

    --[[ ================== GG GDKP ================== ]]
    ["2118133100-1868759167"] = {
        id = "gggdkp",
        url = "https://discord.gg/gg-gdkp",
        urlInfo = "Join our Discord server to learn more about GG GDKP!",
        tooltip = L["GG GDKP discord"],
        cutMailSubject = L["Gargul GDKP: %sg"],
        cutMailBody = "Hey Bigbuyer,\n\nThanks for pumping so hard in the GDKP last night.\n\nHere is your ${cut} cut from the run!\n\nPlease sign-up for the next run at https://discord.gg/gg-gdkp\n\nLot's of Love,\nYour Friends at <GG>",
    },

    --[[ ================== UNHINGED  ================== ]]
    ["4120152845-1402702386"] = {
        id = "unhinged",
        caption = "Unhinged",
        url = "https://unhinged.gg/",
        urlInfo = "Visit us to learn more about Unhinged!",
        tooltip = nil,
        cutMailSubject = L["Gargul GDKP: %sg"],
    },
};

GL.Interface.Identity = Identity; ---@type IdentityInterface

--[[ GARGUL ALIASES ]]
Identity["126782309-4184359051"] = Identity["54402906-2451533554"];
Identity["4091637282-1561179"] = Identity["54402906-2451533554"];
Identity["3046712350-2962835883"] = Identity["54402906-2451533554"];
Identity["2644832658-2651387317"] = Identity["54402906-2451533554"];

--[[ GG GDKP ]]
Identity["1890643919-4143577729"] = Identity["2118133100-1868759167"];
Identity["3628029066-969996875"] = Identity["2118133100-1868759167"];

--[[ UNHINGED ]]
Identity["524810767-3114103717"] = Identity["4120152845-1402702386"];
Identity["2261728042-2605682897"] = Identity["4120152845-1402702386"];
Identity["106568130-2547934016"] = Identity["4120152845-1402702386"];
Identity["2738699027-911884178"] = Identity["4120152845-1402702386"];
Identity["329719560-4149689853"] = Identity["4120152845-1402702386"];

--- The identity of a battle tag hash, the default one when it's unknown or limited to other realms
---
---@param identifier? string
---@return table
function Identity:build(identifier)
    identifier = identifier or DEFAULT;

    local Instance = type(self[identifier]) == "table" and self[identifier] or self[DEFAULT];
    if (Instance.Realms
        and not GL:inTable(Instance.Realms, GL.User.realm)
    ) then
        Instance = self[DEFAULT];
    end

    return Instance;
end

--- Show where to learn more about an identity, the default one has no link
---
---@param Instance table From Identity:build
---@return nil
function Identity:openLink(Instance)
    if (not Instance.url) then
        return;
    end

    GL.Interface.Dialogs.HyperlinkDialog:open({
        description = Instance.urlInfo,
        hyperlink = Instance.url,
    });
end
