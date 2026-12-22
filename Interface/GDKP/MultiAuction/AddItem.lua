local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

---@type GDKP
local GDKP = GL.GDKP;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_MultiAuctionAddItem_Window";
local IDENTIFIER = "Gargul.Interface.GDKP.MultiAuction.AddItem.Window";
local MIN_DURATION = 5;
local LATE_ADDITION = 20;

--- Add an item to the running multi-auction, docked to the right of the bid window
---
---@class GDKPMultiAuctionAddItemInterface
---@field Window table|nil
---@field link string|nil
local AddItem = {};

GL.Interface.GDKP.MultiAuction.AddItem = AddItem; ---@type GDKPMultiAuctionAddItemInterface

--- Opening it again (for a different item) while it's open swaps the item
---
---@param link string
---@return table|nil
function AddItem:open(link)
    local itemID = GL:getItemIDFromLink(link);

    if (not itemID) then
        return;
    end

    local Window = self:build();
    local PerItemSettings = GDKP:settingsForItemID(itemID) or {};

    -- New items end together with the others, unless those are about to end
    local serverTime = GetServerTime();
    local highestEndsAt = 0;
    for _, Details in pairs(GL:tableGet(GDKP, "MultiAuction.Client.AuctionDetails.Auctions", {}) or {}) do
        local endsAt = tonumber(Details.endsAt) or 0;

        if (endsAt > highestEndsAt and endsAt > serverTime + LATE_ADDITION) then
            highestEndsAt = endsAt;
        end
    end

    self.link = link;
    self.Icon:item(link);
    self.Name:text(link);
    self.Minimum:text(PerItemSettings.minimum);
    self.Increment:text(PerItemSettings.increment);
    self.Duration:text(highestEndsAt > 0 and highestEndsAt - serverTime or Settings:get("GDKP.time"));

    Window:Show();
    UI:flush();

    return Window;
end

---@return nil
function AddItem:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return boolean
function AddItem:isShown()
    return self.Window ~= nil and self.Window:IsShown();
end

---@return table|nil
function AddItem:getWindow()
    return self.Window;
end

---@return nil
function AddItem:add()
    if (not self.link or not GL:getItemIDFromLink(self.link)) then
        return;
    end

    GL.GDKP.MultiAuction.Client:addToCurrentSession({
        link = self.link,
        duration = math.max(MIN_DURATION, tonumber(self.Duration:getText()) or 0),
        minimum = tonumber(self.Minimum:getText()) or 0,
        increment = tonumber(self.Increment:getText()) or 0,
    });

    self:close();
end

--- A labeled input that takes a third of the row
---
---@param Parent table
---@param label string
---@return table
local function field(Parent, label)
    local Column = UI.Stack(Parent):gap("xs"):grow(true, 0);
    GL.Interface.GDKP.Overview:fieldLabel(Column, label);

    return UI.Input(Column):onSubmit(function ()
        AddItem:add();
    end);
end

---@return table
function AddItem:build()
    if (self.Window) then
        return self.Window;
    end

    local Window = GL.Interface.GDKP.Overview:panel(IDENTIFIER, GLOBAL_NAME, function ()
        self.link = nil;
    end, GL.Interface.GDKP.MultiAuction.Client:getWindow()):title(L["Add"]);
    self.Window = Window;

    local Body = Window.Body;

    local Item = UI.Row(Body):gap("sm");
    self.Icon = UI.ItemIcon(Item):interactive();
    self.Name = UI.Text(Item):grow();

    local Fields = UI.Row(Body):gap("sm"):align("start");
    self.Minimum = field(Fields, L["Minimum"]);
    self.Increment = field(Fields, L["Increment"]);
    self.Duration = field(Fields, L["Time"]);
    self.Duration.EditBox:SetNumeric(true);

    if (not GL:higherThanZero(Settings:get("GDKP.precision"))) then
        self.Minimum.EditBox:SetNumeric(true);
        self.Increment.EditBox:SetNumeric(true);
    end

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Add"]):variant("primary"):grow(true, 0):onClick(function ()
        self:add();
    end);

    return Window;
end
