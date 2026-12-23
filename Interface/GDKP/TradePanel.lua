local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

GL.Interface.GDKP = GL.Interface.GDKP or {};

---@class GDKPTradePanel
local TradePanel = {
    Panel = nil,
    Details = {},
};
GL.Interface.GDKP.TradePanel = TradePanel; ---@type GDKPTradePanel

---@param Parent table
---@param label string
---@return table The value's text
local function statRow(Parent, label)
    local Row = UI.Row(Parent):gap("sm");
    UI.Text(Row):text(label):size("sm"):color("muted"):grow();

    return UI.Text(Row):size("sm"):justify("RIGHT");
end

---@return table
function TradePanel:build()
    if (self.Panel) then
        return self.Panel;
    end

    local Panel = UI.SidePanel(_G.TradeFrame, "GargulUI_GDKPTrade_Window"):title(L["GDKP Session"]);
    local Body = Panel.Body;
    self.Panel = Panel;

    local Balance = UI.Card(Body, "vertical"):padding("md"):gap("xs");
    self.BalanceLabel = UI.Text(Balance):size("sm"):color("muted"):justify("CENTER");
    self.Amount = UI.Text(Balance):font("bold"):size("xl"):justify("CENTER");

    self.CopyBox = UI.Input(Balance);
    self.CopyBox.EditBox:SetMaxLetters(10);
    self.CopyBox.EditBox:SetJustifyH("CENTER");
    local Coin = self.CopyBox.EditBox:CreateTexture(nil, "OVERLAY");
    Coin:SetTexture("Interface/MoneyFrame/UI-GoldIcon");
    Coin:SetPoint("RIGHT", -8, 0);
    Coin:SetSize(11, 11);
    self.CopyHint = UI.Text(Balance):text(L["Press Ctrl+C to copy"]):size("xs"):color("dim"):justify("CENTER");

    local Stats = UI.Stack(Body):gap("xxs");
    self.Cut = statRow(Stats, L["Cut"]);
    self.Spent = statRow(Stats, L["Spent"]);
    self.Given = statRow(Stats, L["Given"]);
    self.Received = statRow(Stats, L["Received"]);

    self.Exclude = UI.Checkbox(Body):text(L["Exclude from GDKP"]);
    self.Exclude:tooltip(L["Gold traded will not be added to amount given or received"]);
    self.Exclude:onChange(function (_, checked)
        if (self.Details.onExclude) then
            self.Details.onExclude(checked);
        end
    end);

    self.GoldTrades = UI.Button(Body):text(L["Gold Trades"]):onClick(function ()
        if (self.Details.onGoldTrades) then
            self.Details.onGoldTrades();
        end
    end);

    return Panel;
end

--- Show what's owed next to the trade window. Amounts are in copper, a positive balance is what we owe them
---
---@param Details table balance, cut, spent, given, received, copyable, onExclude(excluded), onGoldTrades()
---@param Host? Frame Defaults to the trade window
---@return nil
function TradePanel:open(Details, Host)
    local Panel = self:build();
    local balance = Details.balance;
    self.Details = Details;

    local label, color = L["Settled"], "settled";
    if (balance > 0) then
        label, color = L["To give"], "owed";
    elseif (balance < 0) then
        label, color = L["To receive"], "owes";
    end

    self.BalanceLabel:text(label):shown(balance ~= 0);
    self.Amount:text(balance == 0 and label or GL:copperToMoneyTexture(math.abs(balance))):themeColor("GDKP", color);

    local copyable = Details.copyable and balance > 0;
    self.CopyBox:shown(copyable);
    self.CopyHint:shown(copyable);

    self.Cut:text(GL:copperToMoneyTexture(Details.cut or 0));
    self.Spent:text(GL:copperToMoneyTexture(Details.spent or 0));
    self.Given:text(GL:copperToMoneyTexture(Details.given or 0));
    self.Received:text(GL:copperToMoneyTexture(Details.received or 0));
    self.Exclude:checked(false);

    Panel:dock(Host or _G.TradeFrame):open();

    -- Selected and focused, so the amount can be copied into the gold box right away
    if (copyable) then
        self.CopyBox:text(balance / 10000):focus();
        self.CopyBox.EditBox:HighlightText();
    else
        self.CopyBox:clearFocus();
    end
end

---@return nil
function TradePanel:close()
    if (self.Panel) then
        self.Panel:Hide();
    end
end
