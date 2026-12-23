local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_MultiAuctionFill_Window";
local IDENTIFIER = "Gargul.Interface.GDKP.MultiAuction.FillFromInventory.Window";

--- Which bag items to add to the multi-auction setup, docked to the right of it
---
---@class GDKPMultiAuctionFillFromInventoryInterface
---@field Window table|nil
local FillFromInventory = {};

GL.Interface.GDKP.MultiAuction.FillFromInventory = FillFromInventory; ---@type GDKPMultiAuctionFillFromInventoryInterface

---@return table|nil
function FillFromInventory:open()
    local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;

    if (not Setup:isShown()) then
        return;
    end

    local Window = self:build();

    self.Quality:value(Settings:get("GDKP.MultiAuction.minimumFillQuality"));
    self.ItemLevel:text(Settings:get("GDKP.MultiAuction.minimumFillItemLevel", ""));
    self.IncludeBOE:checked(Settings:get("GDKP.MultiAuction.includeBOEs"));
    self.IncludeAwarded:checked(Settings:get("GDKP.MultiAuction.includeAwarded"));
    self.IncludeMaterials:checked(Settings:get("GDKP.MultiAuction.includeMaterials"));

    Window:Show();
    UI:flush();

    return Window;
end

---@return nil
function FillFromInventory:toggle()
    if (self:isShown()) then
        return self:close();
    end

    self:open();
end

---@return nil
function FillFromInventory:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return boolean
function FillFromInventory:isShown()
    return self.Window ~= nil and self.Window:IsShown();
end

---@return table|nil
function FillFromInventory:getWindow()
    return self.Window;
end

---@return nil
function FillFromInventory:fill()
    local itemLevel = strtrim(self.ItemLevel:getText());

    Settings:set("GDKP.MultiAuction.minimumFillItemLevel", itemLevel);
    GL.GDKP.MultiAuction.Auctioneer:fillFromInventory(
        self.Quality:getValue(),
        itemLevel,
        self.IncludeBOE:isChecked(),
        self.IncludeAwarded:isChecked(),
        self.IncludeMaterials:isChecked()
    );

    self:close();
end

---@return table[]
local function qualityOptions()
    local Colors = UI:theme().quality;
    local Options = {};

    for quality, Details in ipairs({
        { "poor", L["Poor"], },
        { "common", L["Common"], },
        { "uncommon", L["Uncommon"], },
        { "rare", L["Rare"], },
        { "epic", L["Epic"], },
    }) do
        Options[quality] = { value = quality - 1, text = ("|c%s%s|r"):format(UI:hex(Colors[Details[1]]), Details[2]), };
    end

    return Options;
end

---@return table
function FillFromInventory:build()
    if (self.Window) then
        return self.Window;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local Window = Overview:panel(IDENTIFIER, GLOBAL_NAME, nil, GL.Interface.GDKP.MultiAuction.Auctioneer:getWindow())
        :title(L["Fill from inventory"]);
    self.Window = Window;

    local Body = Window.Body;
    local Fields = UI.Stack(Body):gap("xs");

    UI.FieldLabel(Fields, L["Minimum Quality"]);
    self.Quality = UI.Select(Fields):options(qualityOptions()):onChange(function (_, value)
        Settings:set("GDKP.MultiAuction.minimumFillQuality", value);
    end);
    Window:onThemeChange(function ()
        self.Quality:options(qualityOptions());
    end);

    UI.FieldLabel(Fields, L["Minimum item level"]);
    self.ItemLevel = UI.Input(Fields):onSubmit(function ()
        self:fill();
    end);
    self.ItemLevel.EditBox:SetNumeric(true);

    local Options = UI.Stack(Body):gap("xs");
    local function option(label, setting)
        return UI.Checkbox(Options):text(label):onChange(function (_, checked)
            Settings:set(setting, checked);
        end);
    end

    self.IncludeBOE = option(L["Include BOEs"], "GDKP.MultiAuction.includeBOEs");
    self.IncludeAwarded = option(L["Include previously awarded items"], "GDKP.MultiAuction.includeAwarded");
    self.IncludeMaterials = option(L["Include materials (like Abyss Crystals)"], "GDKP.MultiAuction.includeMaterials");

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer, "GargulUI_MultiAuctionFill_Fill"):text(L["Fill"]):variant("primary"):grow(true, 0):onClick(function ()
        self:fill();
    end);

    return Window;
end
