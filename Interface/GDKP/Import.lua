local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local WIDTH = 520;
local GLOBAL_NAME = "GargulUI_GDKPImport_Window";

---@class GDKPImport
---@field Window table|nil
---@field Data table|nil The session that was pasted, when it's valid
local Import = {
    isVisible = false,
    Window = nil,
    Data = nil,
};

GL.Interface.GDKP.Import = Import; ---@type GDKPImport

--- The window is built once and reused
---
---@return table
function Import:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("GDKPImport", GLOBAL_NAME):title(L["Import GDKP Session"]):width(WIDTH);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
    end);

    local Body = Window.Body;

    UI.Text(Body):color("muted"):fitHeight(true):text(L["Here you can import (and continue) a GDKP session. In order to get a GDKP session from someone they need to export it in |c00FFF569/gdkp|r where they select the 'Share (can be imported by other players)' format"]);

    self.Input = UI.TextArea(Body):readOnly(false):stickToEnd(false):height(170):placeholder(L["Paste your GDKP session here"]);
    self.Input:onChange(function (_, text)
        self:update(text);
    end);

    -- What's about to be imported
    local Preview = UI.Card(Body, "vertical"):padding("md", "lg"):gap("sm"):shown(false);
    self.Preview = Preview;

    local TitleRow = UI.Row(Preview):gap("sm");
    self.PreviewTitle = UI.Text(TitleRow):font("bold"):size("lg"):grow();
    self.PreviewDate = UI.Text(TitleRow):size("sm"):color("muted");

    self.PreviewCreator = UI.Text(Preview):size("sm"):color("muted");

    local Chips = UI.Row(Preview):gap("xs");
    self.ItemsChip = UI.Chip(Chips);
    self.LockedChip = UI.Chip(Chips):variant("prio"):text(L["Locked"]);

    self.Status = UI.Text(Body):fitHeight(true):color("danger"):shown(false);

    local Buttons = UI.Row(Body):gap("sm");
    UI.Button(Buttons):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    self.ImportButton = UI.Button(Buttons):text(L["Import"]):variant("primary"):enabled(false):grow(true, 0):onClick(function ()
        self:import();
    end);

    return Window;
end

---@param message? string
---@param color? string A theme color key, danger by default
---@return nil
function Import:setStatus(message, color)
    message = message or "";

    self.Status:color(color or "danger");
    self.Status:text(message);
    self.Status:shown(message ~= "");
    UI:flush();
end

--- Preview what was pasted when it's a valid session, tell what's wrong when it isn't
---
---@param text string
---@return nil
function Import:update(text)
    text = strtrim(text or "");

    self.Data = nil;
    self.Preview:shown(false);
    self.ImportButton:enabled(false);

    if (text == "") then
        self:setStatus("");
        return;
    end

    local Data, errorMessage = self:decode(text);

    if (not Data) then
        self:setStatus(errorMessage);
        return;
    end

    local items = 0;
    for _, Auction in pairs(type(Data.Auctions) == "table" and Data.Auctions or {}) do
        if (type(Auction) == "table" and Auction.price) then
            items = items + 1;
        end
    end

    local createdAt = tonumber(Data.createdAt) or 0;
    local Creator = Data.CreatedBy;

    self.PreviewTitle:text(tostring(Data.title or Data.ID));
    self.PreviewDate:text(createdAt > 0 and date(L["%Y-%m-%d %H:%M"], createdAt) or "");
    self.PreviewCreator:text(("%s %s"):format(L["Created by"], GL.Interface.GDKP.Overview:playerName(Creator.name or GL:formatPlayerName(Creator.guid), Creator.class)));
    self.ItemsChip:text((L["Items: %s"]):format(items));
    self.LockedChip:shown(Data.lockedAt ~= nil);
    self.Preview:shown(true);

    self.Data = Data;
    self:setStatus(L["Ready to import"], "success");
    self.ImportButton:enabled(true);
end

--- Confirm, then add the pasted session to the ledger
---
---@return nil
function Import:import()
    local Data = self.Data;

    if (not Data) then
        return;
    end

    local exists = GL.DB:has("GDKP.Ledger." .. Data.ID);
    local creator = GL:formatPlayerName(Data.CreatedBy.guid);

    GL.Interface.Dialogs.PopupDialog:open({
        question = exists
            and (L["This GDKP session created by %s appears to exist already, do you wish to override it?"]):format(creator)
            or (L["You're about to import a GDKP session created by %s, are you sure?"]):format(creator),
        OnYes = function ()
            GL.DB:set("GDKP.Ledger." .. Data.ID, Data);
            self:close();
            GL.Commands:call("gdkp");
            GL.Events:fire(exists and "GL.GDKP_SESSION_CHANGED" or "GL.GDKP_SESSION_CREATED");
        end,
    });
end

---@return nil
function Import:open()
    local Window = self:window();

    if (self.isVisible) then
        return;
    end

    self.isVisible = true;
    self.Input:text("");
    self:update("");
    Window:Show();
    self.Input:focus();
    UI:flush();
end

---@return nil
function Import:close()
    if (self.Window) then
        self.Window:Hide();
        self.Input:text("");
        self:update("");
    end

    self.isVisible = false;
end

--- Turn a shared session string into a session, returns nil and what went wrong when that fails
---
---@param data string
---@return table|nil, string|nil
function Import:decode(data)
    local succeeded;

    succeeded, data = pcall(function () return GL.Base64.decode(data); end);
    if (not succeeded or type(data) ~= "string") then
        return nil, L["Unable to base64 decode data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"];
    end

    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    succeeded, data = pcall(function () return LibDeflate:DecompressZlib(data); end);
    if (not succeeded or type(data) ~= "string") then
        return nil, L["Unable to zlib decompress the data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"];
    end

    succeeded, data = pcall(function () return GL.JSON:decode(data); end);
    if (not succeeded
        or type(data) ~= "table"
        or not data.ID
        or type(data.CreatedBy) ~= "table"
        or not data.CreatedBy.guid
    ) then
        return nil, L["Unable to JSON decode data. Make sure you copy/paste it as-is without adding any additional characters or whitespaces!"];
    end

    return data;
end
