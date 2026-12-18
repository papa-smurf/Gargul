local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPCreateMutator_Window";

---@class CreateMutator
---@field Window table|nil
---@field sessionID string|nil
local CreateMutator = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
};

GL.Interface.GDKP.Distribute.CreateMutator = CreateMutator; ---@type CreateMutator

--- A docked panel next to the cuts window, shared by the create and edit mutator panels
---
---@param identifier string
---@param globalName string
---@param onHide function
---@return table
function CreateMutator:panel(identifier, globalName, onHide)
    return GL.Interface.GDKP.Overview:panel(identifier, globalName, onHide, GL.Interface.GDKP.Distribute.Overview.Window);
end

--- The mutator fields, shared by the create and edit mutator panels
---
---@param Parent table
---@param save function Called when enter is pressed in any of the fields
---@return table { Name, Percentage, Flat, AutoApplyTo }
function CreateMutator:buildFields(Parent, save)
    local Overview = GL.Interface.GDKP.Overview;
    local Fields = UI.Stack(Parent):gap("xs");
    local Inputs = {};

    Overview:fieldLabel(Fields, L["Name [example: Tanks]"]);
    Inputs.Name = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Percentage [example: 10]"]);
    Inputs.Percentage = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Flat gold rate [example: 250]"]);
    Inputs.Flat = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Auto apply to"], function (Owner)
        local color = UI:hex(UI:color("accent"));

        GameTooltip:SetOwner(Owner, "ANCHOR_RIGHT");
        GameTooltip:SetText(L["You can automatically apply this mutator to raiders using keywords:"], 1, 1, 1, 1, true);

        for _, placeholder in pairs(GDKPPot.ValidAutoApplyPlaceholders) do
            GameTooltip:AddLine(("|c%s%s|r"):format(color, placeholder));
        end

        local example = (L["\nExample:\n|c00967FD2SELF,RL,HEALER"]):gsub("|c%x%x%x%x%x%x%x%x", "|c" .. color);
        GameTooltip:AddLine(" ");
        GameTooltip:AddLine(strtrim(example), 1, 1, 1);
        GameTooltip:Show();
    end);
    Inputs.AutoApplyTo = UI.Input(Fields):onSubmit(save);

    return Inputs;
end

--- Validate the fields, warns and returns nil when something's off
---
---@param Inputs table
---@return table|nil
function CreateMutator:read(Inputs)
    local name = strtrim(Inputs.Name:getText());

    if (GL:empty(name)) then
        GL:warning(L["Invalid data supplied"]);
        return;
    end

    if (name:match("%.")) then
        GL:warning(L["Mutator names can not contains dots (.)"]);
        return;
    end

    local percentage = strtrim(Inputs.Percentage:getText());
    if (not GL:empty(percentage) and GL:empty(tonumber(percentage))) then
        GL:warning(L["The percentage needs to be a number"]);
        return;
    end

    local flat = strtrim(Inputs.Flat:getText());
    if (not GL:empty(flat) and GL:empty(tonumber(flat))) then
        GL:warning(L["The flat rate needs to be a number"]);
        return;
    end

    return {
        autoApplyTo = strtrim(Inputs.AutoApplyTo:getText()),
        flat = flat,
        name = name,
        percentage = percentage,
    };
end

--- The window is built once and reused
---
---@return table
function CreateMutator:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = self:panel("GDKPCreateMutator", GLOBAL_NAME, function ()
        self.isVisible = false;
        self.sessionID = nil;
    end):title(L["Create a new GDKP mutator"]);
    self.Window = Window;

    local Body = Window.Body;
    local save = function ()
        self:save();
    end;

    self.Fields = self:buildFields(Body, save);
    self.StorePermanently = UI.Checkbox(Body):text(L["Store for future sessions"]);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Save"]):variant("primary"):grow(true, 0):onClick(save);

    return Window;
end

---@return nil
function CreateMutator:save()
    local Mutator = self:read(self.Fields);

    if (not Mutator) then
        return;
    end

    if (not GDKPSession:byID(self.sessionID) or not GDKPPot:addMutator(self.sessionID, Mutator)) then
        GL:error(L["Something went wrong!"]);
        return;
    end

    -- Store the mutator so it's added to future sessions as well
    if (self.StorePermanently:isChecked()) then
        GL.Settings:set("GDKP.Mutators." .. Mutator.name, Mutator);
    end

    GL.Events:fire("GL.GDKP_MUTATOR_CREATED", Mutator);
    self:close();
end

---@return nil
function CreateMutator:toggle()
    if (self.isVisible) then
        return self:close();
    end

    self:open(GL.Interface.GDKP.Distribute.Overview.sessionID);
end

---@param sessionID string
---@return nil
function CreateMutator:open(sessionID)
    if (not GL.Interface.GDKP.Distribute.Overview.isVisible or not GDKPSession:byID(sessionID)) then
        return;
    end

    local Window = self:window();

    for _, Input in pairs(self.Fields) do
        Input:text("");
    end
    self.StorePermanently:checked(false);

    self.sessionID = sessionID;
    self.isVisible = true;
    Window:Show();
    UI:flush();
    self.Fields.Name:focus();
end

---@return nil
function CreateMutator:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
