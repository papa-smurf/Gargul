local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPAddGold_Window";

---@class AddGold
---@field Window table|nil
---@field sessionID string|nil
local AddGold = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
};

GL.Interface.GDKP.AddGold = AddGold; ---@type AddGold

--- The window is built once and reused
---
---@return table
function AddGold:window()
    if (self.Window) then
        return self.Window;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local Window = Overview:panel("GDKPAddGold", GLOBAL_NAME, function ()
        self.isVisible = false;
        self.sessionID = nil;
    end);
    self.Window = Window;

    local Body = Window.Body;
    local save = function ()
        self:save();
    end;

    local Fields = UI.Stack(Body):gap("xs");

    Overview:fieldLabel(Fields, L["Gold (- for removing gold)"]);
    self.Gold = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Paid for by"]);
    self.PaidForBy = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Note"]);
    self.Note = UI.Input(Fields):onSubmit(save);
    self.Note.EditBox:SetMaxLetters(0);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Save"]):variant("primary"):grow(true, 0):onClick(save);

    return Window;
end

---@return nil
function AddGold:save()
    local gold = tonumber(strtrim(self.Gold:getText())) or 0;

    if (gold == 0) then
        GL:warning(L["Gold needs to be lower/higher than 0"]);
        return;
    end

    local paidForBy = strtrim(self.PaidForBy:getText());

    if (GL:empty(paidForBy)) then
        GL:warning(L["Who pays for this?"]);
        return;
    end

    GDKPPot:addGold(self.sessionID, gold, paidForBy, self.Note:getText());
    self:close();
end

--- Toggle the gold window that's docked to the right side of the GDKP overview window
---
---@return nil
function AddGold:toggle()
    if (self.isVisible) then
        return self:close();
    end

    self:open();
end

---@return nil
function AddGold:open()
    local Overview = GL.Interface.GDKP.Overview;
    local Session = GDKPSession:byID(Overview.selectedSession);

    if (not Session or not Overview.isVisible) then
        return;
    end

    local Window = self:window();

    Window:title((L["Adjust gold in %s"]):format(Session.title));
    self.Gold:text("");
    self.PaidForBy:text(GL.User.name);
    self.Note:text("");

    self.sessionID = Session.ID;
    self.isVisible = true;
    Window:Show();
    UI:flush();
    self.Gold:focus();
end

---@return nil
function AddGold:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
