local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local Settings = GL.Settings; ---@type Settings
local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPCuts_Window";
local ACTIONS_SIZE = 22;
local ACTIONS_INSET = 6;
local REFRESH_EVENTS = {
    { "GDKPCutsMutatorCreatedListener", "GL.GDKP_MUTATOR_CREATED", },
    { "GDKPCutsMutatorChangedListener", "GL.GDKP_MUTATOR_CHANGED", },
    { "GDKPCutsImportedListener", "GL.GDKP_CUTS_IMPORTED", },
    { "GDKPCutsSessionLockedListener", "GL.GDKP_SESSION_LOCKED", },
    { "GDKPCutsSessionUnlockedListener", "GL.GDKP_SESSION_UNLOCKED", },
    { "GDKPCutsSessionChangedListener", "GL.GDKP_SESSION_CHANGED", },
    { "GDKPCutsAuctionChangedListener", "GL.GDKP_AUCTION_CHANGED", },
    { "GDKPCutsGoldTradedListener", "GL.GDKP_GOLD_TRADED", },
    { "GDKPCutsGoldMailedListener", "GL.GDKP_GOLD_MAILED", },
    { "GDKPCutsGoldTradeCreatedListener", "GL.GDKP_GOLD_TRADE_CREATED", },
    { "GDKPCutsGoldTradeDeletedListener", "GL.GDKP_GOLD_TRADE_DELETED", },
    { "GDKPCutsGoldTradeRestoredListener", "GL.GDKP_GOLD_TRADE_RESTORED", },
    { "GDKPCutsCutMailedListener", "GL.GDKP_CUT_MAILED", },
};

GL.Interface.GDKP.Distribute = GL.Interface.GDKP.Distribute or {};

---@class GDKPDistribute
---@field Window table|nil
---@field sessionID string|nil
---@field Mutators table[] The mutators of the session, in column order
local Overview = {
    isVisible = false,
    openedViaOverview = false,
    sessionID = nil,
    Window = nil,
    Mutators = {},
    MutatorCards = {},
};

GL.Interface.GDKP.Distribute.Overview = Overview; ---@type GDKPDistribute

--[[ HELPERS ]]

---@return GDKPOverview
local function GDKPOverview()
    return GL.Interface.GDKP.Overview;
end

---@return table
local function identifiers()
    return GL.Data.Constants.GDKP;
end

---@param Region Region
---@param Parent Frame
---@param right number Distance from the right edge of Parent to the right edge of the column
---@param width number
---@return nil
local function placeInColumn(Region, Parent, right, width)
    Region:ClearAllPoints();
    Region:SetPoint("RIGHT", Parent, "RIGHT", -(right + math.floor((width - Region:GetWidth()) / 2)), 0);
end

--- A muted column title above the raider rows, the tooltip explains the column
---
---@param Parent Frame
---@param text string
---@param justify? string
---@return table
local function columnLabel(Parent, text, justify)
    local Column = CreateFrame("Frame", nil, Parent);
    UI:adopt(Column, Parent);

    Column.Label = UI.Text(Column):size("sm"):color("muted"):justify(justify or "CENTER");
    Column.Label:SetAllPoints();
    Column.Label:text(text);

    return Column;
end

---@param Column table
---@param tooltip string|table|function
---@return nil
local function columnTooltip(Column, tooltip)
    Column:EnableMouse(true);
    Column:tooltip(tooltip);
end

--- Explains Pot:calculateCuts to players, keep the two in line
---
---@param Owner Frame
---@param Tooltip table
---@return nil
local function explainCuts(Owner, Tooltip)
    local r, g, b = unpack(UI:color("muted"));

    Tooltip:SetOwner(Owner, "ANCHOR_RIGHT");
    Tooltip:SetText(L["How are cuts calculated?"]);
    Tooltip:AddLine(L["Example: there's 1000g left to distribute after all the fees"], 1, 1, 1);
    Tooltip:AddLine(" ");

    -- Keep count of the base cuts, step by step
    for _, Step in ipairs({
        { L["25 raiders each get a base cut"], 25, },
        { L["One raider gets 50% extra"], 25.5, },
        { L["Two raiders get -50%"], 24.5, },
        { L["The raid leader gets 200% extra"], 26.5, },
    }) do
        Tooltip:AddDoubleLine(Step[1], (L["%s base cuts"]):format(Step[2]), 1, 1, 1);
    end

    Tooltip:AddLine(" ");
    Tooltip:AddLine(L["One full cut is worth 1000g / 26.5 = 37.73g"]);
    Tooltip:AddLine(" ");

    for _, Payout in ipairs({
        { L["Normal cut"], 37, },
        { L["50% extra (1.5 cuts)"], 56, },
        { L["-50% (half a cut)"], 18, },
        { L["200% extra (3 cuts)"], 113, },
    }) do
        Tooltip:AddDoubleLine(Payout[1], Payout[2] .. L["g"], 1, 1, 1);
    end

    Tooltip:AddLine(" ");
    Tooltip:AddLine(L["-50% is always half of a normal cut, no matter how many raiders have it"], 1, 1, 1, true);
    Tooltip:AddLine(" ");
    Tooltip:AddLine(L["Fees are the management cut, mutators and adjust [g]"], r, g, b, true);
    Tooltip:AddLine(L["Cuts are rounded down, so a little gold can be left over"], r, g, b, true);
    Tooltip:Show();
end

--- Players can only be renamed or removed when they're not in the group and the session isn't locked
---
---@param Entry table|nil
---@return boolean
function Overview:canEditRaider(Entry)
    local Session = GDKPSession:byID(self.sessionID);

    return Entry ~= nil
        and Session ~= nil
        and not Session.lockedAt
        and (not GL.User.isInGroup or not Entry.inRaid);
end

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Overview:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().GDKP;
    local Window = UI.Window("GDKPDistribute", GLOBAL_NAME):title(L["Cuts"]):width(Style.cutsWidth);
    -- Shared with the GDKP overview, the cuts window takes its place
    Window:scaleSetting("GDKP.overviewScale", function (_, scale)
        if (GDKPOverview().Window) then
            GDKPOverview().Window:rescale(scale);
        end
    end);
    self.Window = Window;

    Window:escape();
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);
    self:buildRaiderMenu();
    self:buildMutatorMenu();

    local Body = Window.Body;

    --[[
        HEADER: THE SESSION AND ITS POT
    ]]
    local Header = UI.Card(Body):padding("md", "lg"):gap("lg");

    local Info = UI.Stack(Header):gap("xs"):grow();
    local TitleRow = UI.Row(Info):gap("sm");
    self.Title = UI.Text(TitleRow):font("bold"):size("xl");
    self.LockedChip = UI.Chip(TitleRow):variant("prio"):text(L["Locked"]);
    self.Meta = UI.Text(Info):size("sm"):color("muted");

    local Stats = UI.Row(Header):gap("lg");
    self.PotStat = self:stat(Stats, L["Pot"]);
    self.ManagementStat = self:stat(Stats, "");
    self.DistributeStat = self:stat(Stats, L["To distribute"]);
    self.PayoutStat = self:stat(Stats, L["Total payout"]);
    self.PayoutStat.Value:color("accent");
    self.PayoutStat:EnableMouse(true);
    self.PayoutStat:tooltip(L["The total payout can differ slightly from the pot because of rounding"]);

    --[[
        MUTATORS: EXTRA (OR LESS) GOLD FOR SOME PLAYERS
    ]]
    local MutatorSection = UI.Stack(Body):gap("sm");
    local MutatorHeader = UI.Row(MutatorSection):gap("sm");
    UI.Text(MutatorHeader):text(L["Mutators"]):font("bold");
    UI.Help(MutatorHeader):tooltip(strtrim(L["\n\nWith mutators you can give more or less gold to players\nExample: giving 2% extra to tanks is what mutators are for!\n\nNote: Editing or deleting mutators here only changes them for this session\n\n"]));
    UI.Spacer(MutatorHeader);
    self.AddMutatorButton = UI.Button(MutatorHeader):text(L["Add Mutator"]):onClick(function ()
        self:closeSubWindows();
        GL.Interface.GDKP.Distribute.CreateMutator:open(self.sessionID);
    end);

    self.MutatorRow = UI.Row(MutatorSection):gap("sm"):wrap();
    self.MutatorsEmpty = UI.Text(MutatorSection):size("sm"):color("muted"):text(L["No mutators in this session"]);

    --[[
        RAIDERS: A ROW PER PLAYER, A COLUMN PER MUTATOR
    ]]
    local RaiderSection = UI.Stack(Body):gap("xs");
    local RaiderHeader = UI.Row(RaiderSection):gap("sm");
    UI.Text(RaiderHeader):text(L["Raiders"]):font("bold");
    self.RaidersMeta = UI.Text(RaiderHeader):size("sm"):color("muted");
    UI.Spacer(RaiderHeader);

    -- The label explains it too, not just the "?"
    local Explanation = UI.Row(RaiderHeader):gap("xs");
    UI.Text(Explanation):text(L["How are cuts calculated?"]):size("sm"):color("muted");
    UI.Help(Explanation):tooltip(explainCuts);
    Explanation:EnableMouse(true);
    Explanation:tooltip(explainCuts);

    self.AddRaiderButton = UI.Button(RaiderHeader):text(L["Add Raider"]):onClick(function ()
        self:closeSubWindows();
        GL.Interface.GDKP.Distribute.AddRaider:open(self.sessionID);
    end);

    local Columns = CreateFrame("Frame", nil, RaiderSection);
    UI:adopt(Columns, RaiderSection):height(Style.cutsHeaderHeight);
    Columns.MutatorLabels = {};
    Columns.Base = columnLabel(Columns, L["Base"]);
    Columns.AdjustGold = columnLabel(Columns, L["adjust [g]"]);
    columnTooltip(Columns.AdjustGold, L["Add or remove gold, -50 takes 50 gold off this player's cut"]);
    Columns.AdjustPercentage = columnLabel(Columns, L["adjust [%]"]);
    columnTooltip(Columns.AdjustPercentage, L["Add or remove a share of the base cut, -50 gives half a cut"]);
    Columns.Cut = columnLabel(Columns, L["Cut"], "RIGHT");

    -- Column sizes come from the theme
    Columns.applyStyle = function ()
        if (Overview.isVisible) then
            Overview:applyColumns();
        end
    end;
    self.Columns = Columns;

    self.RaiderList = UI.List(RaiderSection)
        :rowHeight(Style.cutsRowHeight)
        :maxRows(Style.cutsRows)
        :rowBuilder(function (Row)
            self:buildRaiderRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillRaiderRow(Row, Entry);
        end)
        :onRowClick(function (Row, _, mouseButton)
            if (mouseButton == "RightButton") then
                self:openRaiderActions(Row);
            end
        end);

    --[[
        FOOTER: SESSION ACTIONS
    ]]
    local Footer = UI.Row(Body):gap("sm");

    self.ImportButton = UI.Button(Footer):text(L["Import"]):grow(true, 0):onClick(function ()
        self:closeSubWindows();
        GL.Interface.GDKP.Distribute.Import:open(self.sessionID);
    end);

    self.ClearButton = UI.Button(Footer):text(L["Clear"]):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to reset all players and calculations? Note: all players no longer in the raid will be removed from the list!"],
            OnYes = function ()
                GDKPPot:resetCuts(self.sessionID);
                self:refresh();
            end,
        });
    end);

    UI.Button(Footer):text(L["Announce"]):grow(true, 0):tooltip(L["Announce the base cut in group chat"]):onClick(function ()
        GDKPPot:announce(self.sessionID);
    end);

    UI.Button(Footer):text(L["Export"]):grow(true, 0):onClick(function ()
        GL.Interface.GDKP.Distribute.Export:open(self.sessionID);
    end);

    self.LockButton = UI.Button(Footer):variant("primary"):grow(true, 0):onClick(function ()
        self:toggleLock();
    end);

    return Window;
end

--- A figure in the header: a bold value above a muted label
---
---@param Parent table
---@param label string
---@return table
function Overview:stat(Parent, label)
    local Stat = UI.Stack(Parent):gap("xxs"):align("end");

    Stat.Value = UI.Text(Stat):font("bold"):size(UI:theme().GDKP.statSize):justify("RIGHT");
    Stat.Label = UI.Text(Stat):text(label):size("sm"):color("muted"):justify("RIGHT");

    return Stat;
end

--- The "..." menu in the title bar
---
---@param Window table
---@return nil
function Overview:buildMenu(Window)
    local Menu = UI.Menu();

    Menu:item(L["Settings"], function ()
        local sessionID = self.sessionID;

        self:close();
        GL.Settings:draw("GDKP", function ()
            self:open(sessionID);
        end);
    end);

    Menu:divider();

    Menu:windowScale(self.Window);

    Window:menu(Menu);
end

--- The menu behind every raider row's "..." button (or a right click on the row)
---
---@return nil
function Overview:buildRaiderMenu()
    local Menu = UI.Menu();
    self.RaiderMenu = Menu;

    Menu:item(L["Manage gold trades"], function ()
        local Entry = self.RaiderMenuEntry;

        if (Entry) then
            GL.Interface.GDKP.GoldTrades.Overview:open(self.sessionID, Entry.player);
        end
    end);

    local Edit = Menu:item(L["Edit Raider"], function ()
        local Entry = self.RaiderMenuEntry;

        if (self:canEditRaider(Entry)) then
            self:closeSubWindows();
            GL.Interface.GDKP.Distribute.EditRaider:open(self.sessionID, Entry.player);
        end
    end);

    local Delete = Menu:item(L["Delete Raider"], function ()
        local Entry = self.RaiderMenuEntry;

        if (self:canEditRaider(Entry)) then
            GDKPPot:deletePlayer(self.sessionID, Entry.player);
            self:refresh();
        end
    end);

    Menu:onOpen(function ()
        local editable = self:canEditRaider(self.RaiderMenuEntry);

        Edit:shown(editable);
        Delete:shown(editable);
    end);
end

--- The menu behind every mutator's "..." button
---
---@return nil
function Overview:buildMutatorMenu()
    local Menu = UI.Menu();
    self.MutatorMenu = Menu;

    Menu:item(L["Edit mutator"], function ()
        local Mutator = self.MutatorMenuEntry;

        if (Mutator) then
            self:closeSubWindows();
            GL.Interface.GDKP.Distribute.EditMutator:open(self.sessionID, Mutator.name);
        end
    end);

    Menu:item(L["Delete"], function ()
        local Mutator = self.MutatorMenuEntry;

        if (not Mutator) then
            return;
        end

        local function delete()
            if (GDKPPot:removeMutator(Mutator.name, self.sessionID)) then
                self:refresh();
            else
                GL:error(L["Something went wrong!"]);
            end
        end

        -- Shift skips the confirmation
        if (IsShiftKeyDown()) then
            delete();
            return;
        end

        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure?"],
            OnYes = delete,
        });
    end):tooltip(L["Delete. Hold shift to bypass confirmation"]);
end

--[[ MUTATORS ]]

---@param Mutator table
---@return string
local function describeMutator(Mutator)
    local Parts = {};

    if (tonumber(Mutator.percentage)) then
        table.insert(Parts, ("%s%%"):format(Mutator.percentage));
    end

    if (tonumber(Mutator.flat)) then
        table.insert(Parts, GL:goldToMoney(tonumber(Mutator.flat)));
    end

    return #Parts > 0 and table.concat(Parts, "  ·  ") or "-";
end

---@return table
function Overview:buildMutatorCard()
    local Card = UI.Card(self.MutatorRow):padding("xs", "sm"):gap("sm");

    Card.Name = UI.Text(Card):font("bold");
    Card.Detail = UI.Text(Card):size("sm"):color("muted");
    Card.Actions = UI.Button(Card):variant("ghost"):glyph("menu"):size(20, 20);
    Card.Actions:onClick(function ()
        if (self.MutatorMenu:IsShown() and self.MutatorMenuEntry == Card.Mutator) then
            self.MutatorMenu:Hide();
            return;
        end

        self.MutatorMenuEntry = Card.Mutator;
        self.MutatorMenu:open(Card.Actions);
    end);

    Card:EnableMouse(true);
    Card:tooltip(function (Owner)
        local Mutator = Card.Mutator;

        if (not Mutator) then
            return;
        end

        GameTooltip:SetOwner(Owner, "ANCHOR_TOP");
        GameTooltip:SetText(Mutator.name);
        GameTooltip:AddLine(describeMutator(Mutator), 1, 1, 1);

        if (not GL:empty(Mutator.autoApplyTo)) then
            GameTooltip:AddLine(("%s: %s"):format(L["Auto apply to"], Mutator.autoApplyTo), 1, 1, 1, true);
        end

        GameTooltip:Show();
    end);

    return Card;
end

---@param Session table
---@return nil
function Overview:refreshMutators(Session)
    local locked = Session.lockedAt ~= nil;

    self.AddMutatorButton:enabled(not locked);

    for index, Mutator in ipairs(self.Mutators) do
        local Card = self.MutatorCards[index] or self:buildMutatorCard();
        self.MutatorCards[index] = Card;

        Card.Mutator = Mutator;
        Card.Name:text(GL:capitalize(Mutator.name));
        Card.Detail:text(describeMutator(Mutator));
        Card.Actions:shown(not locked);
        Card:shown(true);
    end

    for index = #self.Mutators + 1, #self.MutatorCards do
        self.MutatorCards[index].Mutator = nil;
        self.MutatorCards[index]:shown(false);
    end

    self.MutatorRow:shown(#self.Mutators > 0);
    self.MutatorsEmpty:shown(#self.Mutators == 0);
end

--[[ RAIDERS ]]

--- Where every column sits, measured from the right edge of a raider row
---
---@return table
function Overview:columnLayout()
    local Style = UI:theme().GDKP;
    local gap = UI:space("sm");
    local Layout = { Mutators = {}, };
    local right = ACTIONS_INSET + ACTIONS_SIZE + gap;

    Layout.cut = right;
    right = right + Style.cutsCutWidth + gap;

    Layout.adjustPercentage = right;
    right = right + Style.cutsInputWidth + gap;

    Layout.adjustGold = right;
    right = right + Style.cutsInputWidth + gap;

    for index = #self.Mutators, 1, -1 do
        Layout.Mutators[index] = right;
        right = right + Style.cutsCheckColumn;
    end

    Layout.base = right;
    Layout.name = right + Style.cutsCheckColumn + gap;

    return Layout;
end

--- Size the window to the number of mutators and line the column titles up with the rows
---
---@return nil
function Overview:applyColumns()
    local Style = UI:theme().GDKP;
    local Columns = self.Columns;
    local Layout = self:columnLayout();
    local inset = self.RaiderList:rowInset();
    local height = Style.cutsHeaderHeight;

    self.Layout = Layout;
    self.Window:width(Style.cutsWidth + math.max(0, #self.Mutators - 2) * Style.cutsCheckColumn);

    local function place(Column, right, width)
        Column:SetSize(width, height);
        Column:ClearAllPoints();
        Column:SetPoint("RIGHT", Columns, "RIGHT", -(inset + right), 0);
        Column:Show();
    end

    place(Columns.Cut, Layout.cut, Style.cutsCutWidth);
    place(Columns.AdjustPercentage, Layout.adjustPercentage, Style.cutsInputWidth);
    place(Columns.AdjustGold, Layout.adjustGold, Style.cutsInputWidth);
    place(Columns.Base, Layout.base, Style.cutsCheckColumn);

    for index, Mutator in ipairs(self.Mutators) do
        local Column = Columns.MutatorLabels[index] or columnLabel(Columns, "");
        Columns.MutatorLabels[index] = Column;

        Column.Label:text(GL:capitalize(Mutator.name));
        columnTooltip(Column, Mutator.name);
        place(Column, Layout.Mutators[index], Style.cutsCheckColumn);
    end

    for index = #self.Mutators + 1, #Columns.MutatorLabels do
        Columns.MutatorLabels[index]:Hide();
    end
end

---@param Row table
---@param key string The mutator (or adjustment) this checkbox toggles
---@return table
function Overview:mutatorCheckbox(Row, key)
    local Checkbox = UI.Checkbox(Row);

    Checkbox.mutator = key;
    Checkbox:onChange(function (_, checked)
        if (Row.Item) then
            GDKPPot:setPlayerMutatorValue(self.sessionID, Row.Item.player, Checkbox.mutator, checked);
            self:updateCuts();
        end
    end);

    return Checkbox;
end

---@param Row table
---@param key string
---@return table
function Overview:adjustInput(Row, key)
    local Input = UI.Input(Row);

    Input:onChange(function (_, text)
        if (Row.Item) then
            GDKPPot:setPlayerMutatorValue(self.sessionID, Row.Item.player, key, strtrim(text));
            self:updateCuts();
        end
    end);
    Input:onSubmit(function ()
        Input:clearFocus();
    end);

    return Input;
end

---@param Row table
---@return nil
function Overview:buildRaiderRow(Row)
    local Constants = identifiers();

    Row:RegisterForClicks("LeftButtonUp", "RightButtonUp");

    Row.Actions = UI.Button(Row):variant("ghost"):glyph("menu"):size(ACTIONS_SIZE, ACTIONS_SIZE);
    Row.Actions:SetPoint("RIGHT", Row, "RIGHT", -ACTIONS_INSET, 0);
    Row.Actions:onClick(function ()
        self:openRaiderActions(Row);
    end);

    Row.Cut = UI.Text(Row):font("bold"):color("accent"):justify("RIGHT");
    Row.Share = UI.Text(Row):size("sm"):color("muted"):justify("RIGHT");

    Row.AdjustGold = self:adjustInput(Row, Constants.adjustMutatorIdentifier);
    Row.AdjustPercentage = self:adjustInput(Row, Constants.adjustPercentageMutatorIdentifier);
    Row.Base = self:mutatorCheckbox(Row, Constants.baseMutatorIdentifier);
    Row.MutatorChecks = {};

    Row.Name = UI.Text(Row);
    Row.Sub = UI.Text(Row):size("sm");
end

---@param Row table
---@param Entry table
---@return nil
function Overview:fillRaiderRow(Row, Entry)
    local Session = GDKPSession:byID(self.sessionID);

    if (not Session) then
        return;
    end

    local Style = UI:theme().GDKP;
    local Constants = identifiers();
    local Layout = self.Layout or self:columnLayout();
    local Details = GL:tableGet(Session, "Pot.DistributionDetails", {})[Entry.player] or {};
    local locked = Session.lockedAt ~= nil;
    local inputHeight = UI:theme().Input.height;

    -- The name, with the balance once locked or why the name is dimmed
    local sub, subColor;
    if (locked) then
        local copper = GDKPSession:copperOwedToPlayer(Entry.player, Session.ID) or 0;

        if (copper > 0) then
            sub, subColor = (L["You owe %s"]):format(GL:copperToMoney(copper)), Style.owed;
        elseif (copper < 0) then
            sub, subColor = (L["Owes you %s"]):format(GL:copperToMoney(-copper)), Style.owes;
        else
            sub, subColor = L["Settled"], Style.settled;
        end
    elseif (not Entry.inRaid) then
        sub, subColor = L["Not in the raid"], "muted";
    end

    Row.Name:text(Entry.name);
    Row.Name:SetAlpha(Entry.inRaid and 1 or Style.deletedAlpha);
    Row.Sub:text(sub or ""):color(subColor or "muted");
    UI:placeLines(Row, sub ~= nil, { right = Layout.name, });

    -- Who gets the base cut and which mutators
    Row.Base:checked(Details[Constants.baseMutatorIdentifier] and true or false):enabled(not locked);
    placeInColumn(Row.Base, Row, Layout.base, Style.cutsCheckColumn);

    for index, Mutator in ipairs(self.Mutators) do
        local Checkbox = Row.MutatorChecks[index] or self:mutatorCheckbox(Row, Mutator.name);
        Row.MutatorChecks[index] = Checkbox;

        Checkbox.mutator = Mutator.name;
        Checkbox:checked(Details[Mutator.name] and true or false):enabled(not locked);
        Checkbox:Show();
        placeInColumn(Checkbox, Row, Layout.Mutators[index], Style.cutsCheckColumn);
    end

    for index = #self.Mutators + 1, #Row.MutatorChecks do
        Row.MutatorChecks[index]:Hide();
    end

    -- Manual adjustments, a scrolled row now shows another player so drop the focus
    for _, Adjustment in ipairs({
        { Row.AdjustGold, Constants.adjustMutatorIdentifier, Layout.adjustGold, },
        { Row.AdjustPercentage, Constants.adjustPercentageMutatorIdentifier, Layout.adjustPercentage, },
    }) do
        local Input, key, right = Adjustment[1], Adjustment[2], Adjustment[3];

        Input:clearFocus();
        Input:text(Details[key] or ""):enabled(not locked);
        Input:size(Style.cutsInputWidth, inputHeight);
        Input:ClearAllPoints();
        Input:SetPoint("RIGHT", Row, "RIGHT", -right, 0);
    end

    Row.Cut:width(Style.cutsCutWidth);
    Row.Share:width(Style.cutsCutWidth);
    self:fillCut(Row);
end

--- Show the row's cut and its share of the gold to distribute
---
---@param Row table
---@return nil
function Overview:fillCut(Row)
    local Entry = Row.Item;

    if (not Entry or not self.Cuts) then
        return;
    end

    local Layout = self.Layout or self:columnLayout();
    local cut = tonumber(self.Cuts[Entry.player]) or 0;
    local share = self.totalToDistribute > 0 and cut / self.totalToDistribute * 100 or 0;

    Row.Cut:text(GL:goldToMoney(cut));
    Row.Share:text(("%s%%"):format(GL:round(share, 2)));
    UI:placeLines(Row, true, { Name = Row.Cut, Sub = Row.Share, left = false, right = Layout.cut, });
end

--- Every player with cut details: the group first, then everyone else, by name
---
---@param Session table
---@return table[]
function Overview:raiderEntries(Session)
    local Members = {};
    for _, Player in pairs(GL.User:groupMembers() or {}) do
        if (Player.fqn) then
            Members[strlower(Player.fqn)] = Player;
        end
    end

    local Entries = {};
    for player in pairs(GL:tableGet(Session, "Pot.DistributionDetails", {})) do
        local Member = Members[player];
        local class = Member and (Member.classFile or Member.class) or GL.Player:classByName(player, false);

        table.insert(Entries, {
            player = player,
            inRaid = Member ~= nil,
            name = GDKPOverview():playerName(player, class),
        });
    end

    table.sort(Entries, function (a, b)
        if (a.inRaid ~= b.inRaid) then
            return a.inRaid;
        end

        return a.player < b.player;
    end);

    return Entries;
end

---@param Row table
---@return nil
function Overview:openRaiderActions(Row)
    if (self.RaiderMenu:IsShown() and self.RaiderMenuEntry == Row.Item) then
        self.RaiderMenu:Hide();
        return;
    end

    self.RaiderMenuEntry = Row.Item;
    self.RaiderMenu:open(Row.Actions);
end

--- Recalculate the cuts and show them, without refilling the rows (that would reset the inputs while typing)
---
---@return nil
function Overview:updateCuts()
    local Session, totalToDistribute, totalDistributed = GDKPPot:calculateCuts(self.sessionID);

    if (type(Session) ~= "table") then
        return;
    end

    self.Cuts = GL:tableGet(Session, "Pot.Cuts", {});
    self.totalToDistribute = tonumber(totalToDistribute) or 0;

    for _, Row in ipairs(self.RaiderList.Rows) do
        if (Row:IsShown() and Row.Item) then
            self:fillCut(Row);
        end
    end

    local raiders, withCut = 0, 0;
    for _, cut in pairs(self.Cuts) do
        raiders = raiders + 1;

        if ((tonumber(cut) or 0) > 0) then
            withCut = withCut + 1;
        end
    end

    self.RaidersMeta:text((L["%s raiders, %s with a cut"]):format(raiders, withCut));
    self.PayoutStat.Value:text(GL:goldToMoney(math.max(0, tonumber(totalDistributed) or 0)));
end

--[[ HEADER AND FOOTER ]]

---@param Session table
---@return nil
function Overview:refreshHeader(Session)
    local CreatedBy = Session.CreatedBy or {};
    local precision = Settings:get("GDKP.precision");
    local pot = GDKPPot:total(Session.ID);
    local managementCutPercentage = tonumber(Session.managementCut) or 0;
    local managementCut = GL:floor(pot * managementCutPercentage / 100, precision);

    self.Title:text(Session.title or "");
    self.LockedChip:shown(Session.lockedAt ~= nil);
    self.Meta:text((L["By %s on %s"]):format(
        GDKPOverview():playerName(CreatedBy.name, CreatedBy.class),
        date(L["%Y-%m-%d"], tonumber(Session.createdAt) or 0)
    ));

    self.PotStat.Value:text(GL:goldToMoney(pot));
    self.ManagementStat.Value:text(GL:goldToMoney(managementCut));
    self.ManagementStat.Label:text((L["Management cut (%s%%)"]):format(managementCutPercentage));
    self.ManagementStat:shown(managementCutPercentage > 0);
    self.DistributeStat.Value:text(GL:goldToMoney(GL:floor(pot - managementCut, precision)));
end

---@param Session table
---@return nil
function Overview:refreshFooter(Session)
    local locked = Session.lockedAt ~= nil;

    self.AddRaiderButton:enabled(not locked);
    self.ImportButton:enabled(not locked);
    self.ClearButton:enabled(not locked);
    self.LockButton:text(locked and L["Unlock"] or L["Lock and Pay"]);
end

--[[ ACTIONS ]]

---@return nil
function Overview:toggleLock()
    local Session = GDKPSession:byID(self.sessionID);

    if (not Session) then
        return;
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = Session.lockedAt
            and L["Unlocking and changing the pot or cuts can get really messy, especially if you've already done payouts. Are you sure?"]
            or L["Locking a session means you can't auction items or otherwise change anything until you unlock it, are you sure?"],
        OnYes = function ()
            GDKPSession:toggleLock(Session.ID);
        end,
    });
end

---@return nil
function Overview:closeSubWindows()
    local Distribute = GL.Interface.GDKP.Distribute;

    Distribute.CreateMutator:close();
    Distribute.EditMutator:close();
    Distribute.AddRaider:close();
    Distribute.EditRaider:close();
    Distribute.Import:close();
end

--[[ PUBLIC ]]

---@return nil
function Overview:queueRefresh()
    GL:after(.1, "GDKPCutsRefresh", function ()
        self:refresh();
    end);
end

--- Kept for older callers
---
---@return nil
function Overview:throttledRefresh()
    self:queueRefresh();
end

---@return nil
function Overview:refresh()
    if (not self.Window or not self.isVisible) then
        return;
    end

    local Session = GDKPSession:byID(self.sessionID);

    if (not Session) then
        self:close();
        return;
    end

    local Mutators = GL:tableValues(GL:tableGet(Session, "Pot.Mutators", {}));
    table.sort(Mutators, function (a, b)
        return tostring(a.name) < tostring(b.name);
    end);
    self.Mutators = Mutators;

    self:refreshHeader(Session);
    self:refreshMutators(Session);
    self:refreshFooter(Session);
    self.Layout = self:columnLayout();

    -- Also adds group members who don't have cut details yet
    self:updateCuts();
    self.RaiderList:items(self:raiderEntries(Session));
    self:applyColumns();
    UI:flush();
end

---@param sessionID string
---@param openedViaOverview? boolean Go back to the GDKP overview when closed
---@return nil
function Overview:open(sessionID, openedViaOverview)
    if (not GDKPSession:byID(sessionID)) then
        return;
    end

    local Window = self:window();

    self.sessionID = sessionID;
    self.openedViaOverview = openedViaOverview and true or false;

    if (not Window:IsShown()) then
        self.isVisible = true;

        GL.Events:register(REFRESH_EVENTS, function ()
            self:queueRefresh();
        end);

        Window:Show();
    end

    self:refresh();
end

---@return nil
function Overview:handleHide()
    self.isVisible = false;

    for _, Event in ipairs(REFRESH_EVENTS) do
        GL.Events:unregister(Event[1]);
    end

    GL:cancelTimer("GDKPCutsRefresh");
    self:closeSubWindows();
    UI:hideTooltip();

    if (self.openedViaOverview) then
        self.openedViaOverview = false;
        GDKPOverview():open();
    end
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
