local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPEditSession_Window";

---@class EditSession
---@field Window table|nil
---@field sessionID string|nil
local EditSession = {
    isVisible = false,
    Window = nil,
    sessionID = nil,
};

GL.Interface.GDKP.EditSession = EditSession; ---@type EditSession

--- The window is built once and reused
---
---@return table
function EditSession:window()
    if (self.Window) then
        return self.Window;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local CreateSession = GL.Interface.GDKP.CreateSession;
    local Window = Overview:panel("GDKPEditSession", GLOBAL_NAME, function ()
        self.isVisible = false;
        self.sessionID = nil;
    end);
    self.Window = Window;

    local Body = Window.Body;
    local save = function ()
        self:save();
    end;

    local Fields = UI.Stack(Body):gap("xs");

    Overview:fieldLabel(Fields, L["Name"]);
    self.Name = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Management Cut %"]);
    self.ManagementCut = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Auction type"], CreateSession:typeHelp());
    self.Type = UI.Select(Fields):options(CreateSession:typeOptions());

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Save"]):variant("primary"):grow(true, 0):onClick(save);

    return Window;
end

---@return nil
function EditSession:save()
    local title, managementCut = GL.Interface.GDKP.CreateSession:validate(self.Name, self.ManagementCut);

    if (not title) then
        return;
    end

    local type = self.Type:getValue();

    if (GL:empty(type)) then
        GL:warning(L["Choose a session type!"]);
        return;
    end

    GDKPSession:edit(self.sessionID, title, managementCut, type);
    self:close();
end

--- Toggle the edit session window that's docked to the right side of the GDKP overview window
---
---@return nil
function EditSession:toggle()
    if (self.isVisible) then
        return self:close();
    end

    self:open();
end

---@return nil
function EditSession:open()
    local Overview = GL.Interface.GDKP.Overview;
    local Session = GDKPSession:byID(Overview.selectedSession);

    if (not Session or not Overview.isVisible) then
        return;
    end

    local Window = self:window();

    Window:title((L["Editing %s"]):format(Session.title));
    self.Name:text(Session.title);
    self.ManagementCut:text(Session.managementCut);
    self.Type:value(Session.type);

    self.sessionID = Session.ID;
    self.isVisible = true;
    Window:Show();
    UI:flush();
end

---@return nil
function EditSession:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
