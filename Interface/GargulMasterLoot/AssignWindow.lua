local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

--[[ CONSTANTS ]]
local COUNTDOWN_TIMER_ID = "GML.Assign.Countdown";
local WINDOW_NAME = "Gargul.Interface.GargulMasterLoot.Assign.Window";
local URGENT_SECONDS = 10;
local PADDING = 20;
local COLUMNS = 4;
local TILE_SPACING = 4;
local TILE_WIDTH = 127;
local TILE_HEIGHT = 22;
local WINDOW_WIDTH = PADDING * 2 + COLUMNS * TILE_WIDTH + (COLUMNS - 1) * TILE_SPACING;
local GRID_TOP = 144;
local BAGS_FULL_ICON = "Interface\\Icons\\INV_Misc_Bag_08";
local BAGS_FULL_ICON_SIZE = 14;

--- The master looter picks who gets an item set to Assign, before its countdown runs out.
--- One item at a time, the most urgent one first. It can't be closed: closing would be the same as keeping the item.
---@class GargulMasterLootAssignWindow
---@field Window table|nil
---@field Widgets table
---@field Tiles table Player buttons, reused between items
---@field rollKey string|nil The roll that's shown
---@field candidatesKey string|nil Who could be picked when the buttons were built
---@field waiting number Other items waiting after the one that's shown
---@field Confirm table|nil The "bags are full" dialog that's open
local Assign = {
    Window = nil,
    Widgets = {},
    Tiles = {},
    rollKey = nil,
    candidatesKey = nil,
    waiting = 0,
    Confirm = nil,
};

GL.Interface.GargulMasterLoot.Assign = Assign; ---@type GargulMasterLootAssignWindow

---@return GargulMasterLootMonitor
local function Monitor() return GL.GargulMasterLoot.Monitor; end

--- Resize downwards, so the item and countdown stay where the master looter is looking
---
---@param Window Frame
---@param height number
---@return nil
local function setHeightKeepingTop(Window, height)
    local left, top = Window:GetLeft(), Window:GetTop();

    if (left and top) then
        Window:ClearAllPoints();
        Window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top);
    end

    Window:SetHeight(height);
end

---@param classFile? string
---@return number, number, number
local function classColor(classFile)
    if (type(classFile) ~= "string" or classFile == "") then
        return .6, .6, .6;
    end

    local r, g, b = GetClassColor(strupper(classFile));
    if (not r) then
        return .6, .6, .6;
    end

    return r, g, b;
end

--- A red bag on the right of a button, shown when that player's bags are full
---
---@param Parent Button
---@param inset number Distance from the right edge
---@return Texture
local function createBagsFullIcon(Parent, inset)
    local Icon = Parent:CreateTexture(nil, "OVERLAY");
    Icon:SetSize(BAGS_FULL_ICON_SIZE, BAGS_FULL_ICON_SIZE);
    Icon:SetPoint("RIGHT", Parent, "RIGHT", -inset, 0);
    Icon:SetTexture(BAGS_FULL_ICON);
    Icon:SetTexCoord(.08, .92, .08, .92);
    Icon:SetVertexColor(1, .35, .35);
    Icon:Hide();

    return Icon;
end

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
    KeepIt.BagsFull = createBagsFullIcon(KeepIt, 6);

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
    Search:SetScript("OnTextChanged", function ()
        self:applySearch();
    end);
    Search:SetScript("OnEnterPressed", function ()
        self:assignSearchMatch();
    end);
    Search:SetScript("OnEscapePressed", function ()
        Search:Clear();
    end);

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

--- A player button, created on first use
---
---@param index number
---@return Button
function Assign:tile(index)
    if (self.Tiles[index]) then
        return self.Tiles[index];
    end

    local Tile = CreateFrame("Button", nil, self.Window);
    Tile:SetSize(TILE_WIDTH, TILE_HEIGHT);
    Tile:RegisterForClicks("LeftButtonUp");

    Tile.Background = Tile:CreateTexture(nil, "BACKGROUND");
    Tile.Background:SetAllPoints(Tile);

    Tile.Stripe = Tile:CreateTexture(nil, "ARTWORK");
    Tile.Stripe:SetPoint("TOPLEFT", Tile, "TOPLEFT");
    Tile.Stripe:SetPoint("BOTTOMLEFT", Tile, "BOTTOMLEFT");
    Tile.Stripe:SetWidth(3);

    local Highlight = Tile:CreateTexture(nil, "HIGHLIGHT");
    Highlight:SetAllPoints(Tile);
    Highlight:SetColorTexture(1, 1, 1, .15);

    Tile.Name = Tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
    Tile.BagsFull = createBagsFullIcon(Tile, 4);

    Tile.Name:SetPoint("LEFT", Tile, "LEFT", 8, 0);
    Tile.Name:SetPoint("RIGHT", Tile, "RIGHT", -4, 0);
    Tile.Name:SetJustifyH("LEFT");
    Tile.Name:SetWordWrap(false);

    Tile:SetScript("OnClick", function ()
        local Roll = Monitor().OpenRolls[self.rollKey or ""];
        if (Roll and Tile.candidateID) then
            self:assignTo(Roll, Tile.candidateID, Tile.bagSpace, Tile.fullName);
        end
    end);
    Tile:SetScript("OnEnter", function ()
        GameTooltip:SetOwner(Tile, "ANCHOR_TOP");
        GameTooltip:SetText(Tile.fullName or "", Tile.r, Tile.g, Tile.b);

        if (not Tile.bagSpace) then
            GameTooltip:AddLine(L["Bags full"], 1, .3, .3);
        end

        GameTooltip:Show();
    end);
    Tile:SetScript("OnLeave", function ()
        GameTooltip:Hide();
    end);

    self.Tiles[index] = Tile;

    return Tile;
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

    local Others = {};
    for _, Candidate in ipairs(Candidates) do
        if (not Candidate.isSelf) then
            table.insert(Others, Candidate);
        end
    end

    local Classes = {};
    for _, Member in pairs(GL.User:groupMembers()) do
        Classes[GL.GargulMasterLoot.Mode.memberIdentity(Member)] = Member.classFile;
    end

    -- Only show realms when two players share a name
    local ShortNames, NameCount = {}, {};
    for _, Candidate in ipairs(Others) do
        local shortName = GL:formatPlayerName(Candidate.fqn or Candidate.name, { includeRealm = "never", });
        ShortNames[Candidate.id] = shortName;
        NameCount[strlower(shortName)] = (NameCount[strlower(shortName)] or 0) + 1;
    end

    -- Fill top to bottom, then left to right: the alphabetical order reads down each column
    local rows = math.max(1, math.ceil(#Others / COLUMNS));
    for index, Candidate in ipairs(Others) do
        local Tile = self:tile(index);
        local column = math.floor((index - 1) / rows);
        local row = (index - 1) % rows;
        local r, g, b = classColor(Classes[Candidate.id]);
        local shortName = ShortNames[Candidate.id];
        local fullName = GL:formatPlayerName(Candidate.fqn or Candidate.name, { includeRealm = "always", });
        local opacity = Candidate.bagSpace and 1 or .4;

        Tile.candidateID = Candidate.id;
        Tile.fullName = fullName;
        Tile.searchName = strlower(shortName);
        Tile.bagSpace = Candidate.bagSpace;
        Tile.r, Tile.g, Tile.b = r, g, b;

        Tile.Background:SetColorTexture(r * .2, g * .2, b * .2, .9);
        Tile.Stripe:SetColorTexture(r, g, b, opacity);
        Tile.Name:SetText(NameCount[strlower(shortName)] > 1 and fullName or shortName);
        Tile.Name:SetTextColor(r, g, b, opacity);
        Tile.BagsFull:SetShown(not Candidate.bagSpace);
        Tile.Name:SetPoint("RIGHT", Tile, "RIGHT", Candidate.bagSpace and -4 or -(BAGS_FULL_ICON_SIZE + 8), 0);

        Tile:ClearAllPoints();
        Tile:SetPoint("TOPLEFT", self.Window, "TOPLEFT",
            PADDING + column * (TILE_WIDTH + TILE_SPACING),
            -(GRID_TOP + row * (TILE_HEIGHT + TILE_SPACING))
        );
        Tile:Show();
    end

    for index = #Others + 1, #self.Tiles do
        self.Tiles[index].candidateID = nil;
        self.Tiles[index]:Hide();
    end

    self:applySearch();
    setHeightKeepingTop(self.Window, GRID_TOP + rows * (TILE_HEIGHT + TILE_SPACING) - TILE_SPACING + PADDING);
end

--- The player buttons whose name contains what's typed in the search box
---
---@return table
function Assign:searchMatches()
    local Matches = {};
    local Search = self.Widgets.Search;
    local phrase = Search and strlower(strtrim(Search:GetText())) or "";

    for _, Tile in ipairs(self.Tiles) do
        if (Tile.candidateID
            and (phrase == "" or strfind(Tile.searchName, phrase, 1, true))
        ) then
            table.insert(Matches, Tile);
        end
    end

    return Matches;
end

--- Fade the buttons that don't match the search, without moving them
---
---@return nil
function Assign:applySearch()
    local Matching = {};
    for _, Tile in ipairs(self:searchMatches()) do
        Matching[Tile] = true;
    end

    for _, Tile in ipairs(self.Tiles) do
        Tile:SetAlpha(Matching[Tile] and 1 or .2);
    end
end

--- Enter in the search box: assign to the only match, or the only exact name match
---
---@return nil
function Assign:assignSearchMatch()
    local Roll = Monitor().OpenRolls[self.rollKey or ""];
    local Matches = self:searchMatches();
    local phrase = strlower(strtrim(self.Widgets.Search:GetText()));

    if (not Roll or phrase == "") then
        return;
    end

    local Match = #Matches == 1 and Matches[1] or nil;
    if (not Match) then
        for _, Tile in ipairs(Matches) do
            if (Tile.searchName == phrase) then
                if (Match) then
                    return;
                end

                Match = Tile;
            end
        end
    end

    if (Match) then
        self.Widgets.Search:ClearFocus();
        self:assignTo(Roll, Match.candidateID, Match.bagSpace, Match.fullName);
    end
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
