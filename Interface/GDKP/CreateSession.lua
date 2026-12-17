local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPCreateSession_Window";

---@class CreateSession
---@field Window table|nil
---@field Name table|nil
---@field ManagementCut table|nil
---@field Type table|nil
---@field Switch table|nil
---@field SaveButton table|nil
local CreateSession = {
    isVisible = false,
    Window = nil,
};

GL.Interface.GDKP.CreateSession = CreateSession; ---@type CreateSession

--[[ SHARED WITH THE EDIT SESSION PANEL ]]

---@return table
function CreateSession:typeOptions()
    return {
        { value = "multi", text = L["Multi-Auction"], },
        { value = "single", text = L["Single-Auction"], },
    };
end

---@return string
function CreateSession:typeHelp()
    return strtrim(L["\n\n|c00A79EFFMulti-Auction allows you to start bids on multiple items at once, speeding things up!\nFollow the instructions after creating this session to get started\n\nWith |c00A79EFFSingle-Auction you choose to auction off single items instead or use the queue\n\nSelecting |c00A79EFFMulti-Auction prevents dropped items from being added to the queue\nYou can mix |c00A79EFFMulti-Auction with |c00A79EFFSingle-Auction and the queue but we strongly advise against it\n\n"]);
end

--- Check the name and management cut fields, warns and returns nil when something's off
---
---@param Name table
---@param ManagementCut table
---@return string|nil, number|nil
function CreateSession:validate(Name, ManagementCut)
    local title = strtrim(Name:getText());

    if (GL:empty(title)) then
        GL:warning(L["Invalid data supplied"]);
        return;
    end

    local managementCut = strtrim(ManagementCut:getText());

    if (GL:empty(managementCut)) then
        return title, nil;
    end

    managementCut = tonumber(managementCut);

    if (not managementCut or managementCut < 0) then
        GL:warning(L["Management Cut needs to be empty or between 0 and 99 (no % sign!)"]);
        return;
    end

    return title, managementCut;
end

--[[ CONSTRUCTION ]]

--- The window is built once and reused
---
---@return table
function CreateSession:window()
    if (self.Window) then
        return self.Window;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local Window = Overview:panel("GDKPCreateSession", GLOBAL_NAME, function ()
        self.isVisible = false;
    end):title(L["Create a new GDKP session"]);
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

    Overview:fieldLabel(Fields, L["Auction type"], self:typeHelp());
    self.Type = UI.Select(Fields):options(self:typeOptions());

    self.Switch = UI.Checkbox(Body):text(L["Switch to this session"]);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    self.SaveButton = UI.Button(Footer):text(L["Create"]):variant("primary"):grow(true, 0):onClick(save);

    return Window;
end

--[[ ACTIONS ]]

---@return nil
function CreateSession:save()
    local title, managementCut = self:validate(self.Name, self.ManagementCut);

    if (not title) then
        return;
    end

    local type = self.Type:getValue();

    if (GL:empty(type)) then
        GL:warning(L["Choose a session type!"]);
        return;
    end

    local Session = GDKPSession:create(title, managementCut, type);

    if (not Session) then
        GL:warning(L["Something went wrong!"]);
        return;
    end

    -- Prefilled next time
    GL.Settings:set("UI.GDKP.Create.managementCut", managementCut);
    GL.Settings:set("UI.GDKP.Create.sessionType", type);

    if (self.Switch:isChecked()) then
        GDKPSession:setActive(Session.ID);
    end

    self:close();

    GL:notice(L["Session created. We advise you to /reload regularly so that it's stored properly in case your game crashes!"]);
end

--- Toggle the create session window that's docked to the right side of the GDKP overview window
---
---@return nil
function CreateSession:toggle()
    if (self.isVisible) then
        return self:close();
    end

    self:open();
end

---@return nil
function CreateSession:open()
    if (not GL.Interface.GDKP.Overview.isVisible) then
        return;
    end

    local Window = self:window();

    self.Name:text("");
    self.ManagementCut:text(GL.Settings:get("UI.GDKP.Create.managementCut", ""));
    self.Type:value(GL.Settings:get("UI.GDKP.Create.sessionType"));
    self.Switch:checked(GDKPSession:getActive() == false);

    self.isVisible = true;
    Window:Show();
    UI:flush();
    self.Name:focus();
end

---@return nil
function CreateSession:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
