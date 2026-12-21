local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local WIDTH = 380;
local GLOBAL_NAME = "GargulUI_Importer_Window";

--- The window behind /gl import, a shortcut to every importer
---@class ImporterInterface
---@field Window table|nil
local Importer = {
    isVisible = false,
    Window = nil,
};

GL.Interface.Importer = Importer; ---@type ImporterInterface

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Importer:build()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("ImportOverview", GLOBAL_NAME):title(L["Import"]):width(WIDTH);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
    end);

    local Body = Window.Body;

    UI.Text(Body):text(L["What kind of data would you like to import?"]):color("muted"):justify("CENTER");

    for _, Definition in ipairs({
        { L["Soft-Reserves"], "softreserves", },
        { L["TMB, DFT or PRIO3"], "tmb", },
        { L["Boosted Rolls"], "boostedrolls", },
        { L["Plus Ones"], "plusones", },
    }) do
        local text, command = unpack(Definition);

        UI.Button(Body):text(text):onClick(function ()
            self:close();
            GL.Commands:call(command);
        end);
    end

    return Window;
end

---@return table
function Importer:open()
    local Window = self:build();

    self.isVisible = true;
    Window:Show();
    UI:flush();

    return Window;
end

---@return nil
function Importer:close()
    self.isVisible = false;

    if (self.Window) then
        self.Window:Hide();
    end
end
