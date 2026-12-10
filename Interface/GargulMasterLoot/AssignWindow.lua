local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

local PlayerGrid = GL.Interface.PlayerGrid; ---@type PlayerGrid

--[[ CONSTANTS ]]
local COUNTDOWN_TIMER_ID = "GML.Assign.Countdown";
local WINDOW_NAME = "Gargul.Interface.GargulMasterLoot.Assign.Window";
local URGENT_SECONDS = 10;
local PADDING = 20;
local TILE_SPACING = PlayerGrid.TILE_SPACING;
local TILE_WIDTH = PlayerGrid.TILE_WIDTH;
local TILE_HEIGHT = PlayerGrid.TILE_HEIGHT;
local WINDOW_WIDTH = PADDING * 2 + PlayerGrid.WIDTH;
local GRID_TOP = 144;

--- The master looter picks who gets an item set to Assign, before its countdown runs out.
--- One item at a time, the most urgent one first. It can't be closed: closing would be the same as keeping the item.
---@class GargulMasterLootAssignWindow
---@field Window table|nil
---@field Widgets table
---@field Grid PlayerGrid|nil
---@field rollKey string|nil The roll that's shown
---@field candidatesKey string|nil Who could be picked when the buttons were built
---@field waiting number Other items waiting after the one that's shown
---@field Confirm table|nil The "bags are full" dialog that's open
local Assign = {
    Window = nil,
    Widgets = {},
    Grid = nil,
    rollKey = nil,
    candidatesKey = nil,
    waiting = 0,
    Confirm = nil,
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

--- Assign right away, or ask first when the player's bags are full
---
---@param Roll table
---@param id string Identity of the player
---@param bagSpace boolean
---@param name? string Who gets it, nil when that's us
---@return nil
function Assign:assignTo(Roll, id, bagSpace, name)
    self:closeConfirm();

    if (bagSpace) then
        Monitor():assign(Roll, id);
        return;
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = name
            and (L["%s's bags are full. Give them %s anyway?"]):format(name, Roll.itemLink)
            or (L["Your bags are full. Keep %s anyway?"]):format(Roll.itemLink),
        OnYes = function ()
            Monitor():assign(Roll, id);
        end,
    });

    -- Same strata as the assign window, make sure it's not hidden behind it
    self.Confirm = GL.Interface.Dialogs.PopupDialog.Current;
    self.Confirm.frame:Raise();
end

---@return nil
function Assign:closeConfirm()
    if (self.Confirm) then
        self.Confirm.frame:Hide();
        self.Confirm = nil;
    end
end

---@return nil
function Assign:hide()
    GL:cancelTimer(COUNTDOWN_TIMER_ID);
    self:closeConfirm();
    self.rollKey = nil;
    self.candidatesKey = nil;

    if (not self.Window or not self.Window:IsShown()) then
        return;
    end

    self.Widgets.Search:Clear();
    GL.Interface:storePosition(self.Window);
    self.Window:Hide();
end

--- Build the window once, it's hidden and shown from then on
---
---@return Frame
function Assign:window()
    if (self.Window) then
        return self.Window;
    end

    local Interface = GL.Interface;

    local Window = Interface:createWindow({
        name = WINDOW_NAME,
        width = WINDOW_WIDTH,
        height = GRID_TOP + TILE_HEIGHT + PADDING,
        closeWithEscape = false,
        hideCloseButton = true,
        hideMinimizeButton = true,
        hideResizeButton = true,
        hideWatermark = true,
    });
    Window:Hide();
    Window:SetWidth(WINDOW_WIDTH);

    -- Drag anywhere, not just by the move button
    Window:RegisterForDrag("LeftButton");
    Window:SetScript("OnDragStart", function () Window:StartMoving(); end);
    Window:SetScript("OnDragStop", function ()
        Window:StopMovingOrSizing();
        Interface:storePosition(Window);
    end);

    Interface:addWindowOptions(Window, {
        { text = L["Adjust Scale"], notCheckable = true, func = function ()
            Interface:openScaler(Window);
            CloseMenus();
        end, },
    }, 100);

    local Title = Interface:createFontString(Window, ("|c00%s%s|r"):format(GL.Data.Constants.addonHexColor, L["Gargul Master Loot"]));
    Title:SetFont(1.25, "OUTLINE");
    Title:SetPoint("TOP", Window, "TOP", 0, -18);

    --[[ ITEM ]]
    local Item = CreateFrame("Frame", nil, Window);
    Item:SetPoint("TOPLEFT", Window, "TOPLEFT", PADDING, -42);
    Item:SetPoint("TOPRIGHT", Window, "TOPRIGHT", -PADDING, -42);
    Item:SetHeight(32);
    Item:EnableMouse(true);
    Item:SetScript("OnEnter", function ()
        local Roll = Monitor().OpenRolls[self.rollKey or ""];
        if (not Roll) then
            return;
        end

        GameTooltip:SetOwner(Item, "ANCHOR_TOP");
        GameTooltip:SetHyperlink(Roll.itemLink);
        GameTooltip:Show();
    end);
    Item:SetScript("OnLeave", function ()
        GameTooltip:Hide();
    end);

    local ItemIcon = Item:CreateTexture(nil, "ARTWORK");
    ItemIcon:SetSize(32, 32);
    ItemIcon:SetPoint("LEFT", Item, "LEFT");

    local ItemLabel = Interface:createFontString(Item, "");
    ItemLabel:SetFont(1.1, "OUTLINE");
    ItemLabel:SetWidth(WINDOW_WIDTH - PADDING * 2 - 40);
    ItemLabel:SetWordWrap(false);
    ItemLabel:SetPoint("LEFT", ItemIcon, "RIGHT", 8, 0);

    --[[ COUNTDOWN ]]
    local Bar = CreateFrame("StatusBar", nil, Window);
    Bar:SetPoint("TOPLEFT", Window, "TOPLEFT", PADDING, -84);
    Bar:SetPoint("TOPRIGHT", Window, "TOPRIGHT", -PADDING, -84);
    Bar:SetHeight(20);
    Bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar");

    local BarBackground = Bar:CreateTexture(nil, "BACKGROUND");
    BarBackground:SetAllPoints(Bar);
    BarBackground:SetColorTexture(0, 0, 0, .5);

    local BarText = Bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
    BarText:SetPoint("CENTER", Bar, "CENTER");

    --[[ ACTIONS ]]
    local KeepIt = CreateFrame("Button", nil, Window, "UIPanelButtonTemplate");
    KeepIt:SetSize(TILE_WIDTH, TILE_HEIGHT);
    KeepIt:SetPoint("TOPLEFT", Window, "TOPLEFT", PADDING, -112);
    KeepIt:SetText(L["Keep it"]);
    KeepIt:SetScript("OnClick", function ()
        local Roll = Monitor().OpenRolls[self.rollKey or ""];
        if (Roll) then
            local Own = Monitor():candidates(Roll)[1];
            self:assignTo(Roll, Own.id, Own.bagSpace);
        end
    end);
    KeepIt:HookScript("OnEnter", function ()
        if (not KeepIt.BagsFull:IsShown()) then
            return;
        end

        GameTooltip:SetOwner(KeepIt, "ANCHOR_TOP");
        GameTooltip:SetText(L["Bags full"], 1, .3, .3);
        GameTooltip:Show();
    end);
    KeepIt:HookScript("OnLeave", function ()
        GameTooltip:Hide();
    end);
    KeepIt.BagsFull = PlayerGrid.bagsFullIcon(KeepIt, 6);

    local Random = CreateFrame("Button", nil, Window, "UIPanelButtonTemplate");
    Random:SetSize(TILE_WIDTH, TILE_HEIGHT);
    Random:SetPoint("LEFT", KeepIt, "RIGHT", TILE_SPACING, 0);
    Random:SetText(L["Random"]);
    Random:SetMotionScriptsWhileDisabled(true);
    Random:SetScript("OnClick", function ()
        local Roll = Monitor().OpenRolls[self.rollKey or ""];
        if (Roll) then
            Monitor():assignRandom(Roll);
        end
    end);
    Interface:addTooltip(Random, L["Give the item to a random player with free bag space, you included"]);

    local Hint = Interface:createFontString(Window, "");
    Hint:SetFont(.9, "OUTLINE");
    Hint:SetTextColor(.7, .7, .7);
    Hint:SetJustifyH("RIGHT");
    Hint:SetPoint("LEFT", Random, "RIGHT", 10, 0);
    Hint:SetWidth(WINDOW_WIDTH - PADDING * 2 - TILE_WIDTH * 2 - TILE_SPACING - 10);

    --[[ SEARCH ]]
    -- The template's border sticks out on the left, shift it so it lines up with the third column
    ---@type EditBox
    local Search = Interface:inputBox(Window, nil, L["Type a name, press Enter to assign"]);
    Search:SetPoint("LEFT", Random, "RIGHT", TILE_SPACING + 6, 0);
    Search:SetWidth(TILE_WIDTH * 2 + TILE_SPACING - 6);

    --[[ PLAYERS ]]
    local Grid = PlayerGrid.new(Window, function (Player)
        local Roll = Monitor().OpenRolls[self.rollKey or ""];
        if (Roll) then
            self:assignTo(Roll, Player.id, not Player.bagsFull, GL:formatPlayerName(Player.name, { includeRealm = "always", }));
        end
    end);
    Grid.Frame:SetPoint("TOPLEFT", Window, "TOPLEFT", PADDING, -GRID_TOP);
    Grid:attachSearch(Search);
    self.Grid = Grid;

    self.Widgets = {
        ItemIcon = ItemIcon,
        ItemLabel = ItemLabel,
        Bar = Bar,
        BarText = BarText,
        KeepIt = KeepIt,
        Random = Random,
        Hint = Hint,
        Search = Search,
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

    self.waiting = waiting;

    -- Moving the buttons while the master looter aims for one is annoying, only do it when something changed
    local candidatesKey = ("%s:%d:%d"):format(Roll.key, #Candidates, randomPool);
    if (self.candidatesKey == candidatesKey) then
        return;
    end

    local newRoll = self.rollKey ~= Roll.key;
    self.rollKey = Roll.key;
    self.candidatesKey = candidatesKey;

    if (newRoll) then
        self:closeConfirm();
        Widgets.Search:Clear();
        Widgets.ItemLabel:SetText(Roll.itemLink);
        Widgets.ItemIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark");
        GL:onItemLoadDo(Roll.itemLink, function (Details)
            if (self.rollKey == Roll.key and Details and Details.icon) then
                Widgets.ItemIcon:SetTexture(Details.icon);
            end
        end);
    end

    Widgets.KeepIt.BagsFull:SetShown(not Candidates[1].bagSpace);
    Widgets.Random:SetEnabled(randomPool >= 2);
    Widgets.Hint:SetText(L["Waiting for players' Gargul to report this roll..."]);
    Widgets.Hint:SetShown(#Candidates <= 1);
    Widgets.Search:SetShown(#Candidates > 1);

    local Classes = {};
    for _, Member in pairs(GL.User:groupMembers()) do
        Classes[GL.GargulMasterLoot.Mode.memberIdentity(Member)] = Member.classFile;
    end

    local Players = {};
    for _, Candidate in ipairs(Candidates) do
        if (not Candidate.isSelf) then
            table.insert(Players, {
                id = Candidate.id,
                name = Candidate.fqn or Candidate.name,
                classFile = Classes[Candidate.id],
                bagsFull = not Candidate.bagSpace,
            });
        end
    end

    self.Grid:setPlayers(Players);
    PlayerGrid.setHeightKeepingTop(self.Window, GRID_TOP + self.Grid:height() + PADDING);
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

    -- Items that drop together share the clock, the master looter has to get through all of them in this time
    if (self.waiting > 0) then
        self.Widgets.BarText:SetText((L["%d seconds left for %s items, after that you keep them"]):format(math.ceil(left), ("|cffff3333%d|r"):format(self.waiting + 1)));
    else
        self.Widgets.BarText:SetText((L["%d seconds left, after that you keep it"]):format(math.ceil(left)));
    end
end
