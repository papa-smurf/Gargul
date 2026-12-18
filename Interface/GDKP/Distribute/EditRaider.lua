local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPEditRaider_Window";

---@class EditRaider
---@field Window table|nil
---@field sessionID string|nil
---@field player string|nil The GUID of the player being renamed
local EditRaider = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
    player = nil,
};

GL.Interface.GDKP.Distribute.EditRaider = EditRaider; ---@type EditRaider

--- The window is built once and reused
---
---@return table
function EditRaider:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = GL.Interface.GDKP.Distribute.CreateMutator:panel("GDKPEditRaider", GLOBAL_NAME, function ()
        self.isVisible = false;
        self.sessionID = nil;
        self.player = nil;
    end):title(L["Edit Raider"]);
    self.Window = Window;

    local Body = Window.Body;
    local save = function ()
        self:save();
    end;

    local Fields = UI.Stack(Body):gap("xs");
    GL.Interface.GDKP.Overview:fieldLabel(Fields, L["Name"]);
    self.Name = UI.Input(Fields):onSubmit(save);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Save"]):variant("primary"):grow(true, 0):onClick(save);

    return Window;
end

---@return nil
function EditRaider:save()
    local name = strtrim(self.Name:getText());

    if (GL:empty(name) or not GDKPPot:renamePlayer(self.sessionID, self.player, name)) then
        GL:warning(L["Invalid data supplied"]);
        return;
    end

    self:close();
    GL.Interface.GDKP.Distribute.Overview:refresh();
end

---@return nil
function EditRaider:toggle()
    if (self.isVisible) then
        self:close();
    end
end

---@param sessionID string
---@param player string The player's GUID
---@return nil
function EditRaider:open(sessionID, player)
    if (not GL.Interface.GDKP.Distribute.Overview.isVisible or not GDKPSession:byID(sessionID)) then
        return;
    end

    local Window = self:window();

    self.Name:text(GL:disambiguateName(player));
    self.sessionID = sessionID;
    self.player = player;
    self.isVisible = true;
    Window:Show();
    UI:flush();
    self.Name:focus();
end

---@return nil
function EditRaider:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
