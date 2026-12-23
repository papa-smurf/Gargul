local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.TMB = GL.Interface.TMB or {};

local UI = GL.UI; ---@type UI
local TextImporter = GL.Interface.TextImporter; ---@type TextImporter

--[[ CONSTANTS ]]
local WIDTH = 520;
local GUIDE_URL = "https://github.com/papa-smurf/Gargul/wiki/Gargul-and-ThatsMyBIS";

--- What to tell the player for the kind of data we're about to receive
---
---@param source? string
---@return string title, string description, boolean withGuide
local function textsFor(source)
    if (source == "dft") then
        return L["DFT"], L["Export your DFT data as per the sheet's instructions. Afterwards paste the contents as-is in the box below and click 'Import'. That's it!"], false;
    end

    if (source == "cpr") then
        return L["CPR"], L["On your classicpr.io run click on the 'Gargul Export' button and copy the contents. Afterwards paste the contents as-is in the box below and click 'Import'. That's it!"], false;
    end

    return L["TMB"], L["Paste your TMB export contents as-is in the box below and click 'Import'"], true;
end

---@param Body table
---@return table
local function buildGuide(Body)
    return UI.Button(Body):tooltip(GUIDE_URL):onClick(function ()
        GL.Interface.Dialogs.HyperlinkDialog:open({
            description = GL:printfn(L["How to use Gargul with ${source}"], { source = GL.TMB:source(), }),
            hyperlink = GUIDE_URL,
        });
    end);
end

--- TMB:import tells what's wrong with the data, there's no preview
---@class TMBImporter : TextImporter
---@field source string|nil
local Importer = TextImporter.new({
    identifier = "TMBImport",
    globalName = "GargulUI_TMBImporter_Window",
    title = L["TMB"],
    description = L["Paste your TMB export contents as-is in the box below and click 'Import'"],
    placeholder = L["Paste your TMB export here"],
    width = WIDTH,
    buildIntro = buildGuide,
    import = function (text)
        local TMBImporter = GL.Interface.TMB.Importer;

        TMBImporter:setStatus("");
        GL.TMB:import(text, nil, TMBImporter.source);
    end,
});

GL.Interface.TMB.Importer = Importer; ---@type TMBImporter

---@param source? string dft, cpr or rrobin
---@return nil
function Importer:draw(source)
    local title, description, withGuide = textsFor(source);

    self.source = source;
    self:window():title(title);
    self.Description:text(description);
    self.Intro:text(GL:printfn(L["How to use Gargul with ${source}"], { source = title, })):shown(withGuide);

    TextImporter.draw(self);
end
