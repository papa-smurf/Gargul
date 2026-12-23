local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local WIDTH = 340;
local GLOBAL_NAME = "GargulUI_AwardDialog_Window";

--- The confirmation shown before an item is awarded, with the award options (+1, offspec, boosted roll cost, GDKP price)
---@class AwardDialogInterface
---@field Current table|nil The dialog window, kept after it closes so the options of the last award can still be read
---@field Dialog table|nil The details of the last open call
GL:tableSet(GL, "Interface.Dialogs.AwardDialog", {});
local AwardDialog = GL.Interface.Dialogs.AwardDialog; ---@type AwardDialogInterface

--[[ PUBLIC API ]]

--- Ask to confirm an award. Dialog: question, OnYes, OnNo, checkPlusOne, checkOS, isBR, boostedRollCost,
--- itemBoost (the winner's bonus on this item, asks whether to use it up)
---
---@param Dialog table
---@return nil
function AwardDialog:open(Dialog)
    Dialog = Dialog or {};

    local Window = self:build();
    self.Dialog = Dialog;

    self.Question:text(Dialog.question or "");

    self.PlusOne:checked(GL:toboolean(Dialog.checkPlusOne));
    self.OffSpec:checked(GL:toboolean(Dialog.checkOS));

    local showCost = GL.BoostedRolls:enabled() and not GL.BoostedRolls:importedFromSoftres();
    self.CostRow:shown(showCost);

    if (showCost) then
        local cost = 0;

        if (Dialog.isBR) then
            cost = GL.BoostedRolls:toPoints(Dialog.boostedRollCost);
        end

        self.Cost:text(cost);
    end

    local hasBoost = GL:higherThanZero(Dialog.itemBoost);
    self.UseBoost:shown(hasBoost):checked(hasBoost);

    if (hasBoost) then
        self.UseBoost:text((L["Use up item bonus (+%d)"]):format(Dialog.itemBoost));
    end

    local showPrice = GL.GDKP.Session:activeSessionID() and not GL.GDKP.Session:getActive().lockedAt;
    self.PriceRow:shown(showPrice and true or false);

    if (showPrice) then
        self.Price:text("");
    end

    Window:Show();
    Window:Raise();
    UI:flush();

    if (showPrice) then
        self.Price:focus();
    end
end

--- Whether the last dialog had "OS" checked
---
---@return boolean
function AwardDialog:offSpec()
    return self.OffSpec ~= nil and self.OffSpec:isChecked();
end

--- Whether the last dialog had "Add a +1" checked
---
---@return boolean
function AwardDialog:plusOne()
    return self.PlusOne ~= nil and self.PlusOne:isChecked();
end

--- Whether the last dialog asked to use up the winner's item boost and had it checked
---
---@return boolean
function AwardDialog:usesItemBoost()
    return self.UseBoost ~= nil and self.UseBoost:IsShown() and self.UseBoost:isChecked();
end

--- The boosted roll cost as typed, nil when the last dialog didn't ask for one
---
---@return string|nil
function AwardDialog:boostedRollCost()
    if (not self.CostRow or not self.CostRow:IsShown()) then
        return nil;
    end

    return self.Cost:getText();
end

--- The GDKP price as typed, nil when the last dialog didn't ask for one (or it wasn't a number)
---
---@return number|nil
function AwardDialog:gdkpPrice()
    if (not self.PriceRow or not self.PriceRow:IsShown()) then
        return nil;
    end

    return tonumber(self.Price:getText());
end

---@return boolean
function AwardDialog:isOpen()
    return self.Current ~= nil and self.Current:IsShown();
end

---@return nil
function AwardDialog:close()
    if (self.Current) then
        self.Current:Hide();
    end
end

--[[ ACTIONS ]]

--- Close first: the callback reads the options and can open other windows
---
---@return nil
function AwardDialog:yes()
    local Dialog = self.Dialog or {};

    self:close();

    if (type(Dialog.OnYes) == "function") then
        Dialog.OnYes();
    end
end

---@return nil
function AwardDialog:no()
    local Dialog = self.Dialog or {};

    self:close();

    if (type(Dialog.OnNo) == "function") then
        Dialog.OnNo();
    end
end

--[[ CONSTRUCTION ]]

--- A label with an input next to it
---
---@param Parent table
---@param label string
---@param width number
---@return table, table The row and the input
local function inputRow(Parent, label, width)
    local Row = UI.Row(Parent):gap("md");
    UI.Text(Row):text(label):grow();

    return Row, UI.Input(Row):width(width);
end

--- The window is built once and reused
---
---@return table
function AwardDialog:build()
    if (self.Current) then
        return self.Current;
    end

    local Window = UI.Window("AwardDialog", GLOBAL_NAME)
        :title(L["Award"])
        :width(WIDTH)
        :closeOnRightClick(true);
    Window.ownedByGargul = true;
    self.Current = Window;
    tinsert(UISpecialFrames, GLOBAL_NAME);

    local Body = Window.Body;
    self.Question = UI.Text(Body):size("lg"):justify("CENTER"):fitHeight(true):linkTooltips();

    local Options = UI.Card(Body, "vertical"):padding("md"):gap("md");

    local Checks = UI.Row(Options):gap("xl");
    self.PlusOne = UI.Checkbox(Checks):text(L["Add a +1"]);
    self.OffSpec = UI.Checkbox(Checks):text(L["OS"]);
    self.UseBoost = UI.Checkbox(Options):alignSelf("start"):shown(false);

    local submit = function ()
        self:yes();
    end;

    self.CostRow, self.Cost = inputRow(Options, L["Boosted Roll Cost:"], 70);
    self.Cost:onSubmit(submit);

    self.PriceRow, self.Price = inputRow(Options, L["GDKP Price:"], 70);
    self.Price:onSubmit(submit);

    local Buttons = UI.Row(Body):gap("sm");
    self.Yes = UI.Button(Buttons, "GargulUI_AwardDialog_Yes"):text(L["Yes"]):variant("primary"):grow(true, 0):onClick(submit);
    self.No = UI.Button(Buttons, "GargulUI_AwardDialog_No"):text(L["No"]):grow(true, 0):onClick(function ()
        self:no();
    end);

    return Window;
end
