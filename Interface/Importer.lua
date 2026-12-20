local L = Gargul_L;

---@type GL
local _, GL = ...;

---@type Interface
local Interface = GL.Interface;

---@class ImporterInterface
GL.Interface.Importer = {
    isVisible = false,
    windowName = "Gargul.Interface.Importer.Window",
};

---@type ImporterInterface
local Importer = GL.Interface.Importer;

---@return table
function Importer:open()
    self.isVisible = true;

    local Window = _G[self.windowName] or self:build();

    Window:Show();
    return Window;
end

---@return nil
function Importer:close()
    self.isVisible = false;
    return _G[self.windowName] and _G[self.windowName]:Hide();
end

---@return table
function Importer:build()
    if (_G[self.windowName]) then
        return _G[self.windowName];
    end

    --[[ THE MAIN AUCTIONEER WINDOW ]]
    ---@type Frame
    local Window = Interface:createWindow({
        name = self.windowName,
        width = 300,
        height = 226,
        minWidth = 220,
        minHeight = 216,
        maxWidth = 500,
        maxHeight = 226,
        hideMinimizeButton = true,
    });

    --[[ ADD THE SETTINGS MENU IN THE TOP LEFT OF THE WINDOW ]]
    Interface:addWindowOptions(Window, {
        {text = L["Window"], isTitle = true, notCheckable = true },
        {text = L["Adjust Scale"], notCheckable = true, func = function ()
            Interface:openScaler(Window);
            CloseMenus();
        end},
    });

    ---@type FontString
    local Intro = Interface:createFontString(Window, L["What kind of data would you like to import?"]);
    Intro:SetPoint("TOPLEFT", Window, "TOPLEFT", 20, -30);
    Intro:SetPoint("TOPRIGHT", Window, "TOPRIGHT", -20, 0);
    Intro:SetJustifyH("CENTER");

    ---@type Button
    local ImportSoftRes = Interface:dynamicPanelButton(Window, L["Soft-Reserves"]);
    ImportSoftRes:SetPoint("TOPLEFT", Window, "TOPLEFT", 20, -60);
    ImportSoftRes:SetPoint("TOPRIGHT", Window, "TOPRIGHT", -20, 0);
    ImportSoftRes:SetScript("OnClick", function ()
        GL.Commands:call("softreserves");
    end);

    ---@type Button
    local ImportSRPlus = Interface:dynamicPanelButton(Window, L["SR+"]);
    ImportSRPlus:SetPoint("TOPLEFT", ImportSoftRes, "TOPLEFT", 0, -26);
    ImportSRPlus:SetPoint("TOPRIGHT", ImportSoftRes, "TOPRIGHT", 0, 0);
    ImportSRPlus:SetScript("OnClick", function ()
        GL.Commands:call("srplus");
    end);

    ---@type Button
    local ImportTMB = Interface:dynamicPanelButton(Window, L["TMB, DFT or PRIO3"]);
    ImportTMB:SetPoint("TOPLEFT", ImportSRPlus, "TOPLEFT", 0, -26);
    ImportTMB:SetPoint("TOPRIGHT", ImportSRPlus, "TOPRIGHT", 0, 0);
    ImportTMB:SetScript("OnClick", function ()
        GL.Commands:call("tmb");
    end);

    ---@type Button
    local ImportBoostedRolls = Interface:dynamicPanelButton(Window, L["Boosted Rolls"]);
    ImportBoostedRolls:SetPoint("TOPLEFT", ImportTMB, "TOPLEFT", 0, -26);
    ImportBoostedRolls:SetPoint("TOPRIGHT", ImportTMB, "TOPRIGHT", 0, 0);
    ImportBoostedRolls:SetScript("OnClick", function ()
        GL.Commands:call("boostedrolls");
    end);

    ---@type Button
    local ImportPlusOnes = Interface:dynamicPanelButton(Window, L["Plus Ones"]);
    ImportPlusOnes:SetPoint("TOPLEFT", ImportBoostedRolls, "TOPLEFT", 0, -26);
    ImportPlusOnes:SetPoint("TOPRIGHT", ImportBoostedRolls, "TOPRIGHT", 0, 0);
    ImportPlusOnes:SetScript("OnClick", function ()
        GL.Commands:call("plusones");
    end);

    _G[self.windowName] = Window;
    return Window;
end
