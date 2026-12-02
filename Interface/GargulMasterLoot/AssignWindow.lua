local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

--[[ CONSTANTS ]]
local COUNTDOWN_TIMER_ID = "GML.Assign.Countdown";
local POSITION_ID = "GargulMasterLootAssign";
local URGENT_SECONDS = 10;

--- The master looter picks who gets an item set to Assign, before its countdown runs out.
--- One item at a time, the most urgent one first. It can't be closed: closing would be the same as keeping the item.
---@class GargulMasterLootAssignWindow
---@field Window table|nil
---@field Widgets table
---@field rollKey string|nil The roll that's shown
---@field candidatesKey string|nil Who could be picked when the buttons were built
local Assign = {
    Window = nil,
    Widgets = {},
    rollKey = nil,
    candidatesKey = nil,
};

GL.Interface.GargulMasterLoot.Assign = Assign; ---@type GargulMasterLootAssignWindow

---@return GargulMasterLootMonitor
local function Monitor() return GL.GargulMasterLoot.Monitor; end

---@return nil
function Assign:open()
    self:refresh();
end

--- Show what's waiting, close when nothing is
---
---@return nil
function Assign:refresh()
    local Pending = Monitor():pendingAssignments();
    if (#Pending == 0) then
        self:hide();
        return;
    end

    local Window = self:window();
    self:render(Pending[1], #Pending - 1);

    if (not Window:IsShown()) then
        Window:Show();
    end

    self:updateCountdown();

    if (not GL.Timers[COUNTDOWN_TIMER_ID]) then
        GL:interval(.2, COUNTDOWN_TIMER_ID, function () self:updateCountdown(); end);
    end
end

---@return nil
function Assign:hide()
    GL:cancelTimer(COUNTDOWN_TIMER_ID);
    self.rollKey = nil;
    self.candidatesKey = nil;

    if (not self.Window or not self.Window:IsShown()) then
        return;
    end

    GL.Interface:storePosition(self.Window, POSITION_ID);
    self.Window:Hide();
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Assign:window()
    if (self.Window) then
        return self.Window;
    end

    local AceGUI = GL.AceGUI;

    local Window = AceGUI:Create("Frame");
    Window:SetTitle(L["Gargul Master Loot"]);
    Window:SetLayout("Flow");
    Window:SetWidth(390);
    Window:SetHeight(340);
    Window:EnableResize(false);
    Window.statustext:GetParent():Hide();

    -- AceGUI doesn't expose its close button
    for _, Child in ipairs({ Window.frame:GetChildren(), }) do
        if (Child.GetObjectType and Child:GetObjectType() == "Button"
            and Child.GetText and Child:GetText() == _G.CLOSE
        ) then
            Child:Hide();
        end
    end

    GL.Interface:restorePosition(Window, POSITION_ID);

    local ItemIcon = AceGUI:Create("Icon");
    ItemIcon:SetImageSize(30, 30);
    ItemIcon:SetWidth(40);
    ItemIcon:SetCallback("OnEnter", function ()
        local Roll = Monitor().OpenRolls[self.rollKey or ""];
        if (not Roll) then
            return;
        end

        GameTooltip:SetOwner(ItemIcon.frame, "ANCHOR_TOP");
        GameTooltip:SetHyperlink(Roll.itemLink);
        GameTooltip:Show();
    end);
    ItemIcon:SetCallback("OnLeave", function ()
        GameTooltip:Hide();
    end);
    Window:AddChild(ItemIcon);

    local ItemLabel = AceGUI:Create("Label");
    ItemLabel:SetFontObject(_G.GameFontNormalLarge);
    ItemLabel:SetWidth(300);
    Window:AddChild(ItemLabel);

    -- A status bar of our own: this window is never released, so the bar can't end up on a recycled widget
    local CountdownGroup = AceGUI:Create("SimpleGroup");
    CountdownGroup:SetFullWidth(true);
    CountdownGroup:SetHeight(22);
    Window:AddChild(CountdownGroup);

    local Bar = CreateFrame("StatusBar", nil, CountdownGroup.frame);
    Bar:SetPoint("TOPLEFT", CountdownGroup.frame, "TOPLEFT", 0, -2);
    Bar:SetPoint("BOTTOMRIGHT", CountdownGroup.frame, "BOTTOMRIGHT", 0, 2);
    Bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar");

    local BarBackground = Bar:CreateTexture(nil, "BACKGROUND");
    BarBackground:SetAllPoints(Bar);
    BarBackground:SetColorTexture(0, 0, 0, .5);

    local BarText = Bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
    BarText:SetPoint("CENTER", Bar, "CENTER");

    local Hint = AceGUI:Create("Label");
    Hint:SetFullWidth(true);
    Window:AddChild(Hint);

    local PlayersContainer = AceGUI:Create("SimpleGroup");
    PlayersContainer:SetFullWidth(true);
    PlayersContainer:SetHeight(170);
    PlayersContainer:SetLayout("Fill");
    Window:AddChild(PlayersContainer);

    local Players = AceGUI:Create("ScrollFrame");
    Players:SetLayout("Flow");
    PlayersContainer:AddChild(Players);

    local Queue = AceGUI:Create("Label");
    Queue:SetFullWidth(true);
    Queue:SetColor(.8, .8, .8);
    Window:AddChild(Queue);

    self.Widgets = {
        ItemIcon = ItemIcon,
        ItemLabel = ItemLabel,
        Bar = Bar,
        BarText = BarText,
        Hint = Hint,
        Players = Players,
        Queue = Queue,
    };
    self.Window = Window;

    return Window;
end

--- Show this roll and who it can go to
---
---@param Roll table
---@param waiting number Other items waiting after this one
---@return nil
function Assign:render(Roll, waiting)
    local Widgets = self.Widgets;
    local Candidates = Monitor():candidates(Roll);
    local randomPool = #Monitor():randomCandidates(Roll);

    Widgets.Queue:SetText(waiting > 0 and (L["%d more items waiting"]):format(waiting) or "");

    -- Rebuilding the buttons while the master looter aims for one is annoying, only do it when something changed
    local candidatesKey = ("%s:%d:%d"):format(Roll.key, #Candidates, randomPool);
    if (self.candidatesKey == candidatesKey) then
        return;
    end

    self.rollKey = Roll.key;
    self.candidatesKey = candidatesKey;

    Widgets.ItemLabel:SetText(Roll.itemLink);
    GL:onItemLoadDo(Roll.itemLink, function (Details)
        if (self.rollKey == Roll.key and Details and Details.icon) then
            Widgets.ItemIcon:SetImage(Details.icon);
        end
    end);

    Widgets.Hint:SetText(#Candidates > 1
        and L["Click the player who gets this item:"]
        or L["Waiting for players' Gargul to report this roll..."]
    );

    local Players = Widgets.Players;
    Players:ReleaseChildren();

    local AceGUI = GL.AceGUI;
    for _, Candidate in ipairs(Candidates) do
        local Button = AceGUI:Create("Button");
        Button:SetWidth(Candidate.isSelf and 168 or 112);
        Button:SetText(Candidate.isSelf and L["Keep it"] or GL:formatPlayerName(Candidate.fqn or Candidate.name, {
            includeRealm = "auto",
            colorize = true,
        }));
        Button:SetCallback("OnClick", function ()
            Monitor():assign(Roll, Candidate.id);
        end);
        Players:AddChild(Button);

        if (Candidate.isSelf) then
            local RandomButton = AceGUI:Create("Button");
            RandomButton:SetWidth(168);
            RandomButton:SetText(L["Random"]);
            RandomButton:SetDisabled(randomPool < 2);
            RandomButton:SetCallback("OnClick", function ()
                Monitor():assignRandom(Roll);
            end);
            RandomButton:SetCallback("OnEnter", function ()
                GameTooltip:SetOwner(RandomButton.frame, "ANCHOR_TOP");
                GameTooltip:SetText(L["Give the item to a random player with free bag space, you included"], 1, 1, 1, 1, true);
                GameTooltip:Show();
            end);
            RandomButton:SetCallback("OnLeave", function ()
                GameTooltip:Hide();
            end);
            Players:AddChild(RandomButton);
        end
    end

    self.Window:DoLayout();
end

---@return nil
function Assign:updateCountdown()
    local Roll = self.rollKey and Monitor().OpenRolls[self.rollKey];
    if (not Roll or Roll.assignee or Roll.cancelled or not Roll.deadline) then
        self.rollKey = nil;
        self.candidatesKey = nil;
        self:refresh();
        return;
    end

    -- Whatever hid the window, the item still has to be assigned
    if (not self.Window:IsShown()) then
        self.Window:Show();
    end

    local total = math.max(Roll.deadline - Roll.startedAt, 1);
    local left = math.max(Roll.deadline - GetTime(), 0);
    local Bar = self.Widgets.Bar;

    Bar:SetMinMaxValues(0, total);
    Bar:SetValue(left);

    if (left <= URGENT_SECONDS) then
        Bar:SetStatusBarColor(.75, .2, .2);
    else
        Bar:SetStatusBarColor(.65, .62, 1);
    end

    self.Widgets.BarText:SetText((L["%d seconds left, after that you keep it"]):format(math.ceil(left)));
end
