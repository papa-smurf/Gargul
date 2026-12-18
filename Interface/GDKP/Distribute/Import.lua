local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPCutsImport_Window";
local EXAMPLE = "Player,Gold\nPlayer1,4000\nPlayer2,4125\nPlayer3,3998";

GL.Interface.GDKP.Distribute = GL.Interface.GDKP.Distribute or {};

---@class Import
---@field Window table|nil
---@field sessionID string|nil
local Import = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
};

GL.Interface.GDKP.Distribute.Import = Import; ---@type Import

--- The window is built once and reused
---
---@return table
function Import:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = GL.Interface.GDKP.Distribute.CreateMutator:panel("GDKPCutsImport", GLOBAL_NAME, function ()
        self.isVisible = false;
        self.sessionID = nil;
    end):title(L["Import"]);
    self.Window = Window;

    local Body = Window.Body;

    self.Intro = UI.Text(Body):color("muted"):fitHeight(true):text(L["Paste the cuts from your own calculations, a spreadsheet for example. Start with the header line (Player,Gold), it's case-sensitive:"]);
    UI.Text(Body):font("bold"):text("Player,Gold");

    self.Input = UI.TextArea(Body):readOnly(false):stickToEnd(false):height(UI:theme().GDKP.cutsImportHeight):placeholder(EXAMPLE);
    self.Input.EditBox:SetMaxLetters(0);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Import"]):variant("primary"):grow(true, 0):onClick(function ()
        self:confirm();
    end);

    return Window;
end

---@param Cuts table
---@return nil
function Import:import(Cuts)
    if (GDKPPot:importCuts(self.sessionID, Cuts)) then
        self.Input:text("");
        self:close();
    end
end

---@return nil
function Import:confirm()
    GL.Interface.Dialogs.PopupDialog:open({
        question = L["This will override any changes you've made to the cut window, are you sure?"],
        OnYes = function ()
            -- Copied from a spreadsheet the values come with quotes
            local data = self.Input:getText():gsub("\"", "");
            local Cuts, includedRealms = GDKPPot:csvToCuts(data);

            -- Names without a realm can end up with the wrong player on connected realms
            if (not includedRealms and GL:isCrossRealm() and not GL:empty(Cuts)) then
                GL.Interface.Dialogs.PopupDialog:open({
                    question = (L["\n|c00BE3333!! WARNING !!|r\n\nYou're on a connected realm and are importing player names without\na realm suffix, '%s' for example. This can cause you to send\ncuts and cut mails to the wrong player.\n\nWhen on a connected realm always try to include the realm name of players!\n\nContinue importing?\n"]):format(GL:formatPlayerName(GL.User.name, { includeRealm = "always", colorize = true, })),
                    OnYes = function ()
                        self:import(Cuts);
                    end,
                });

                return;
            end

            self:import(Cuts);
        end,
    });
end

---@return nil
function Import:toggle()
    if (self.isVisible) then
        return self:close();
    end

    self:open(GL.Interface.GDKP.Distribute.Overview.sessionID);
end

---@param sessionID string
---@return nil
function Import:open(sessionID)
    if (not GL.Interface.GDKP.Distribute.Overview.isVisible or not GDKPSession:byID(sessionID)) then
        return;
    end

    local Window = self:window();

    self.sessionID = sessionID;
    self.isVisible = true;
    Window:Show();
    UI:remeasureWhenShown(Window, self.Intro);
    self.Input:focus();
end

---@return nil
function Import:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
