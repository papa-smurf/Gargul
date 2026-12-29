local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPAddRaider_Window";

---@class AddRaider
---@field Window table|nil
---@field sessionID string|nil
local AddRaider = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
};

GL.Interface.GDKP.Distribute.AddRaider = AddRaider; ---@type AddRaider

--- The window is built once and reused
---
---@return table
function AddRaider:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = GL.Interface.GDKP.Distribute.CreateMutator:panel("GDKPAddRaider", GLOBAL_NAME, function ()
        self.isVisible = false;
        self.sessionID = nil;
    end):title(L["Add a raider to this session"]);
    self.Window = Window;

    self:buildFields(self, Window.Body);

    return Window;
end

--- The name input with Cancel and Save, for this window and "Edit Raider"
---
---@param Panel table AddRaider or EditRaider
---@param Body table
---@return nil
function AddRaider:buildFields(Panel, Body)
    local save = function ()
        Panel:save();
    end;

    local Fields = UI.Stack(Body):gap("xs");
    UI.FieldLabel(Fields, L["Name"]);
    Panel.Name = UI.Input(Fields):onSubmit(save);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        Panel:close();
    end);
    UI.Button(Footer):text(L["Save"]):variant("primary"):grow(true, 0):onClick(save);
end

---@return nil
function AddRaider:save()
    local name = strtrim(self.Name:getText());

    if (GL:empty(name) or not GDKPPot:addPlayer(self.sessionID, name)) then
        GL:warning(L["Invalid data supplied"]);
        return;
    end

    self:close();
    GL.Interface.GDKP.Distribute.Overview:refresh();
end

---@return nil
function AddRaider:toggle()
    if (self.isVisible) then
        return self:close();
    end

    self:open(GL.Interface.GDKP.Distribute.Overview.sessionID);
end

---@param sessionID string
---@return nil
function AddRaider:open(sessionID)
    if (not GL.Interface.GDKP.Distribute.Overview.isVisible or not GDKPSession:byID(sessionID)) then
        return;
    end

    local Window = self:window();

    self.Name:text("");
    self.sessionID = sessionID;
    self.isVisible = true;
    Window:Show();
    UI:flush();
    self.Name:focus();
end

---@return nil
function AddRaider:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
