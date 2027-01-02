local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPEditMutator_Window";

---@class EditMutator
---@field Window table|nil
---@field sessionID string|nil
---@field originalMutatorName string|nil
local EditMutator = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
    originalMutatorName = nil,
};

GL.Interface.GDKP.Distribute.EditMutator = EditMutator; ---@type EditMutator

--- The window is built once and reused
---
---@return table
function EditMutator:window()
    if (self.Window) then
        return self.Window;
    end

    local CreateMutator = GL.Interface.GDKP.Distribute.CreateMutator;
    local Window = CreateMutator:panel("GDKPEditMutator", GLOBAL_NAME, function ()
        self.isVisible = false;
        self.sessionID = nil;
        self.originalMutatorName = nil;
    end):title(L["Edit mutator"]);
    self.Window = Window;

    local Body = Window.Body;
    local save = function ()
        self:save();
    end;

    self.Fields = CreateMutator:buildFields(Body, save);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Save"]):variant("primary"):grow(true, 0):onClick(save);

    return Window;
end

---@return nil
function EditMutator:save()
    local Mutator = GL.Interface.GDKP.Distribute.CreateMutator:read(self.Fields);

    if (not Mutator) then
        return;
    end

    if (not GDKPPot:editMutator(self.originalMutatorName, Mutator, self.sessionID)) then
        GL:error(L["Something went wrong!"]);
        return;
    end

    GL.Events:fire("GL.GDKP_MUTATOR_CHANGED", Mutator);
    self:close();
end

---@return nil
function EditMutator:toggle()
    if (self.isVisible) then
        self:close();
    end
end

---@param sessionID string
---@param mutator string The name of the mutator to edit
---@return nil
function EditMutator:open(sessionID, mutator)
    local Session = GDKPSession:byID(sessionID);

    if (not Session or not GL.Interface.GDKP.Distribute.Overview.isVisible) then
        return;
    end

    local Mutator = GL:tableGet(Session, "Pot.Mutators", {})[mutator];
    if (not Mutator) then
        GL:error((L["Unknown mutator: %s"]):format(tostring(mutator)));
        return;
    end

    local Window = self:window();

    self.Fields.Name:text(Mutator.name or mutator);
    self.Fields.Percentage:text(Mutator.percentage or "");
    self.Fields.Flat:text(Mutator.flat or "");
    self.Fields.AutoApplyTo:value(GDKPPot:parseAutoApplyTo(Mutator.autoApplyTo));

    self.sessionID = sessionID;
    self.originalMutatorName = mutator;
    self.isVisible = true;
    Window:Show();
    UI:flush();
    self.Fields.Name:focus();
end

---@return nil
function EditMutator:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
