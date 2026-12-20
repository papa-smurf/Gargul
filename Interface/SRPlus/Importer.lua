local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.AceGUI = GL.AceGUI or LibStub("AceGUI-3.0");

local AceGUI = GL.AceGUI;

GL:tableSet(GL, "Interface.SRPlus.Importer", {
    isVisible = false,

    InterfaceItems = {
        Icons = {},
        Frames = {},
        Labels = {},
        Tables = {},
    },
});

---@class SRPlusImporter
local Importer = GL.Interface.SRPlus.Importer;

---@return nil
function Importer:draw()
    if (self.isVisible) then
        return;
    end

    self.isVisible = true;

    local Window = AceGUI:Create("Frame");
    Window:SetTitle((L["Gargul v%s"]):format(GL.version));
    Window:SetLayout("Flow");
    Window:SetWidth(600);
    Window:SetHeight(480);
    Window:EnableResize(false);
    Window.statustext:GetParent():Hide();
    Window:SetCallback("OnClose", function ()
        self:close();
    end);
    GL.Interface:set(self, "Window", Window);

    Window:SetPoint(GL.Interface:getPosition("SRPlusImport"));

    -- Make sure the window can be closed by pressing the escape button
    _G.GARGUL_SRPLUS_IMPORTER_WINDOW = Window.frame;
    tinsert(UISpecialFrames, "GARGUL_SRPLUS_IMPORTER_WINDOW");

    local Description = AceGUI:Create("Label");
    Description:SetFontObject(_G.GameFontNormal);
    Description:SetFullWidth(true);
    Description:SetText(L["Create your raid on sr.plus and open it on the night. Click 'Gargul export', copy the data and paste it in the form below."]);
    Window:AddChild(Description);

    local boxContent = "";
    local ImportBox = AceGUI:Create("MultiLineEditBox");
    ImportBox:SetFullWidth(true);
    ImportBox:DisableButton(true);
    ImportBox:SetFocus();
    ImportBox:SetLabel("");
    ImportBox:SetNumLines(20);
    ImportBox:SetMaxLetters(999999999);
    Window:AddChild(ImportBox);

    ImportBox:SetCallback("OnTextChanged", function (_, _, text)
        boxContent = text;
    end);

    local StatusMessageFrame = AceGUI:Create("SimpleGroup");
    StatusMessageFrame:SetLayout("FILL");
    StatusMessageFrame:SetWidth(570);
    StatusMessageFrame:SetHeight(56);
    Window:AddChild(StatusMessageFrame);

    local StatusMessageLabel = AceGUI:Create("Label");
    StatusMessageLabel:SetFontObject(_G.GameFontNormal);
    StatusMessageLabel:SetFullWidth(true);
    StatusMessageLabel:SetColor(1, 0, 0);
    StatusMessageFrame:AddChild(StatusMessageLabel);
    GL.Interface:set(self, "StatusMessage", StatusMessageLabel);

    local ImportButton = AceGUI:Create("Button");
    ImportButton:SetText(L["Import"]);
    ImportButton:SetWidth(140);
    ImportButton:SetCallback("OnClick", function ()
        GL.SRPlus:import(boxContent, true);
    end);
    Window:AddChild(ImportButton);
end

--- Close the import frame and clean up after ourselves
---
---@return nil
function Importer:close()
    local Window = GL.Interface:get(self, "Window");

    if (not self.isVisible
        or not Window
    ) then
        return;
    end

    GL.Interface:storePosition(Window, "SRPlusImport");

    GL.Interface:release(Window);
    self.isVisible = false;
end
