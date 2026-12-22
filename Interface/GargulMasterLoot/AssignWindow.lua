local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

--[[ CONSTANTS ]]
local COUNTDOWN_TIMER_ID = "GML.Assign.Countdown";
local GLOBAL_NAME = "GargulUI_GargulMasterLootAssign_Window";
-- The old window name, so players keep their position
local IDENTIFIER = "Gargul.Interface.GargulMasterLoot.Assign.Window";
local URGENT_SECONDS = 10;

--- The master looter picks who gets an item set to Assign, before its countdown runs out.
--- One item at a time, the most urgent one first. It can't be closed: closing would be the same as keeping the item.
---@class GargulMasterLootAssignWindow
---@field Window table|nil
---@field Widgets table
---@field Grid table|nil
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
    UI:flush();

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
    self.Confirm:Raise();
end

---@return nil
function Assign:closeConfirm()
    if (self.Confirm) then
        self.Confirm:Hide();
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

    self.Widgets.Search:text(""):clearFocus();
    self.Widgets.Menu:Hide();
    self.Window:Hide();
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Assign:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().MasterLoot;

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Gargul Master Loot"])
        :width(Style.assignWidth);
    Window.Close:shown(false);
    Window.CompactClose:shown(false);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(GL.Settings:get("GargulMasterLoot.assignScale")) or 1);

    local Menu = UI.Menu();
    Menu:scale(L["Window Scale"], function ()
        return GL.Settings:get("GargulMasterLoot.assignScale");
    end, function (scale)
        GL.Settings:set("GargulMasterLoot.assignScale", scale);
        Window:rescale(scale);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function (Button)
        Menu:toggle(Button);
    end);
    Window.Actions:add(MenuButton, 1);

    local Body = Window.Body;

    --[[ ITEM ]]
    local Header = UI.Row(Body):gap("md");
    local Icon = UI.ItemIcon(Header):size(Style.assignIconSize, Style.assignIconSize):interactive();
    local Item = UI.Stack(Header):gap("xxs"):grow();
    local ItemName = UI.Text(Item):size("lg"):font("bold"):linkTooltips();
    local ItemSummary = UI.Text(Item):size("sm"):color("muted");

    --[[ COUNTDOWN ]]
    local Countdown = UI.Stack(Body):gap("xs");
    local Bar = UI.ProgressBar(Countdown);
    local BarText = UI.Text(Countdown):size("sm"):justify("CENTER"):fitHeight(true);

    --[[ ACTIONS ]]
    local Actions = UI.Row(Body):gap("sm");

    local KeepIt = UI.Button(Actions):text(L["Keep it"]):width(Style.actionWidth):onClick(function ()
        local Roll = Monitor().OpenRolls[self.rollKey or ""];
        if (Roll) then
            local Own = Monitor():candidates(Roll)[1];
            self:assignTo(Roll, Own.id, Own.bagSpace);
        end
    end);

    local Random = UI.Button(Actions):text(L["Random"]):width(Style.actionWidth)
        :tooltip(L["Give the item to a random player with free bag space, you included"])
        :onClick(function ()
            local Roll = Monitor().OpenRolls[self.rollKey or ""];
            if (Roll) then
                Monitor():assignRandom(Roll);
            end
        end);

    local Search = UI.Input(Actions, "GargulUI_GargulMasterLootAssign_Search")
        :placeholder(L["Type a name, press Enter to assign"])
        :grow();

    local Hint = UI.Text(Body):size("sm"):color("muted"):justify("CENTER"):fitHeight(true)
        :text(L["Waiting for players' Gargul to report this roll..."]);

    --[[ PLAYERS ]]
    self.Grid = UI.PlayerGrid(Body)
        :onPick(function (Player)
            local Roll = Monitor().OpenRolls[self.rollKey or ""];
            if (Roll) then
                self:assignTo(Roll, Player.id, not Player.bagsFull, GL:formatPlayerName(Player.name, { includeRealm = "always", }));
            end
        end)
        :attachSearch(Search);

    self.Widgets = {
        Menu = Menu,
        Icon = Icon,
        ItemName = ItemName,
        ItemSummary = ItemSummary,
        Bar = Bar,
        BarText = BarText,
        KeepIt = KeepIt,
        BagsFull = UI.FullBagsIcon(KeepIt),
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
        Widgets.Search:text("");
        Widgets.Icon:item(Roll.itemLink);
        Widgets.ItemName:text(Roll.itemLink);
        Widgets.ItemSummary:text("");
        GL:onItemLoadDo(Roll.itemLink, function (Details)
            if (self.rollKey == Roll.key and Details) then
                Widgets.ItemSummary:text(UI:itemSummary(Details));
            end
        end);
    end

    local ownBagsFull = not Candidates[1].bagSpace;
    Widgets.BagsFull:SetShown(ownBagsFull);
    Widgets.KeepIt:tooltip(ownBagsFull and L["Bags full"] or nil);
    Widgets.Random:enabled(randomPool >= 2);
    Widgets.Hint:shown(#Candidates <= 1);
    Widgets.Search:shown(#Candidates > 1);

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

    self.Grid:players(Players):shown(#Players > 0);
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
    local urgent = left <= URGENT_SECONDS;
    local Widgets = self.Widgets;

    Widgets.Bar:tone(urgent and "crit" or "fill"):value(left / total);

    -- Items that drop together share the clock, the master looter has to get through all of them in this time
    local text;
    if (self.waiting > 0) then
        local items = ("|c%s%d|r"):format(UI:hex(UI:color("danger")), self.waiting + 1);
        text = (L["%d seconds left for %s items, after that you keep them"]):format(math.ceil(left), items);
    else
        text = (L["%d seconds left, after that you keep it"]):format(math.ceil(left));
    end

    Widgets.BarText:color(urgent and "danger" or "text");

    if (Widgets.BarText:getText() ~= text) then
        Widgets.BarText:text(text);
    end
end
