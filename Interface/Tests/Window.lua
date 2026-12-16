---@type GL
local _, GL = ...;

local L = Gargul_L;
local UI = GL.UI; ---@type UI

GL.Interface.Tests = GL.Interface.Tests or {};
local Tests = GL.Interface.Tests;

--- The /gl t window: pick E2E scenarios, follow their steps and read each step's log
--- Launcher fills the scenario checklist, Runner the steps and logs
---@class TestsWindow
local TestsWindow = {
    ---@type table|nil
    Frame = nil,

    --- pick (scenario checklist) or run (steps and logs)
    mode = "pick",
    loggedStep = nil,
};
Tests.Window = TestsWindow; ---@type TestsWindow

local WIDTH = 420;
local RUN_ROWS = 10;
local SCENARIO_ROWS = 6;
local ENTRY_ROWS = 6;
local LOG_HEIGHT = 130;

-- Row columns: checkbox or expand toggle, step status icon, labels and the info on the right
local COLUMNS = {
    lead = 10,
    stepIcon = 30,
    label = 34,
    stepLabel = 50,
    info = 10,
};

local STATUS_ICONS = {
    pending = "Interface\\RaidFrame\\ReadyCheck-Waiting",
    running = "Interface\\RaidFrame\\ReadyCheck-Waiting",
    success = "Interface\\RaidFrame\\ReadyCheck-Ready",
    fail = "Interface\\RaidFrame\\ReadyCheck-NotReady",
};

local STATUS_COLORS = {
    pending = "dim",
    running = "accent",
    success = "success",
    fail = "danger",
};

---@return boolean
local function isBusy()
    return Tests.Launcher:isAnyRunning() or Tests.Launcher:isQueueInProgress();
end

--[[ SHOWING ]]

---@return nil
function TestsWindow:show()
    local Window = self:build();

    Window:Show();
    self:refresh();
    UI:flush();
end

---@return nil
function TestsWindow:hide()
    if (self.Frame) then
        self.Frame:Hide();
    end
end

---@return nil
function TestsWindow:showPick()
    self.mode = "pick";
    self:show();
end

---@return nil
function TestsWindow:showRun()
    self.mode = "run";
    self.loggedStep = nil;
    self:show();
end

--- Redraw everything from the Launcher and Runner state
---
---@return nil
function TestsWindow:refresh()
    local Window = self.Frame;

    if (not Window or not Window:IsShown()) then
        return;
    end

    local Launcher, Runner = Tests.Launcher, Tests.Runner;
    local running = self.mode == "run";
    local busy = isBusy();

    Window:title(running and (Runner.title or L["Test Runner"]) or "E2E Tests");
    self.SelectToggle:text(Launcher:allSelected() and "Select none" or "Select all"):shown(not running);
    -- Items first: maxRows redraws, and the old rows may point at scenarios that were reset
    self.List:items(running and Runner:items() or self:scenarioItems());
    self.List:maxRows(running and RUN_ROWS or SCENARIO_ROWS);
    self.LogPanel:shown(running);
    self.Search:shown(not running);
    self.Entries:shown(not running);
    self.Back:shown(running):enabled(not busy);
    self.ShowLogs:shown(running and not busy);
    self.Stop:shown(running):enabled(busy);
    self.Start:shown(not running):enabled(not busy and Launcher:selectedCount() > 0);
    self:refreshStatus(running, busy);

    if (running) then
        self:refreshLog();
    end
end

---@param running boolean
---@param busy boolean
---@return nil
function TestsWindow:refreshStatus(running, busy)
    local Launcher = Tests.Launcher;

    if (not running) then
        self.Status:text(("%d of %d scenarios selected"):format(Launcher:selectedCount(), #Launcher:availableScenarios())):color("muted");
        return;
    end

    local passed, failed, unfinished = Tests.Runner:summary();

    if (busy) then
        self.Status:text(("Running: %d passed, %d failed, %d to go"):format(passed, failed, unfinished)):color(failed > 0 and "danger" or "accent");
    elseif (unfinished > 0) then
        self.Status:text(("Stopped: %d passed, %d failed, %d not finished"):format(passed, failed, unfinished)):color("danger");
    else
        self.Status:text(("Done: %d passed, %d failed"):format(passed, failed)):color(failed > 0 and "danger" or "success");
    end
end

--- Show the clicked step's log, or the log of the step that's running
---
---@return nil
function TestsWindow:refreshLog()
    local Runner = Tests.Runner;
    local index = Runner:displayedStep();

    if (not index) then
        self.LogTitle:text("Click a step to see its log");
        self.Log:text("");
        return;
    end

    local scenarioIndex = Runner:getScenarioAndStepFromFlat(index);
    local Scenario = Runner.scenarios[scenarioIndex] or {};
    local text = Runner:logText(index);

    self.LogTitle:text(("%s  ·  %s"):format(Scenario.name or "?", Runner:stepTitle(index)));

    if (text ~= self.Log:getText()) then
        self.Log:text(text);
    end

    if (index ~= self.loggedStep) then
        self.loggedStep = index;
        self.Log:scrollToBottom();
    end
end

---@param flatIndex number
---@return nil
function TestsWindow:revealStep(flatIndex)
    if (not self.Frame or not self.Frame:IsShown()) then
        return;
    end

    for itemIndex, Item in ipairs(self.List.Items or {}) do
        if (Item.kind == "step" and Item.index == flatIndex) then
            self.List:reveal(itemIndex);
            return;
        end
    end
end

---@param scenarioIndex number
---@return nil
function TestsWindow:revealScenario(scenarioIndex)
    if (not self.Frame or not self.Frame:IsShown()) then
        return;
    end

    for itemIndex, Item in ipairs(self.List.Items or {}) do
        if (Item.kind == "header" and Item.scenarioIndex == scenarioIndex) then
            self.List:reveal(itemIndex, true);
            return;
        end
    end
end

--[[ ROWS ]]

---@return table
function TestsWindow:scenarioItems()
    local Items = {};

    for _, Entry in ipairs(Tests.Launcher:availableScenarios()) do
        tinsert(Items, { kind = "scenario", key = Entry.key, label = Entry.label, });
    end

    return Items;
end

---@param Row table
---@return nil
function TestsWindow:buildRow(Row)
    Row.Checkbox = UI.Checkbox(Row)
        :point("LEFT", Row, "LEFT", COLUMNS.lead, 0)
        :onChange(function (_, checked)
            Tests.Launcher:setSelected(Row.Item.key, checked);
        end);

    Row.Toggle = UI.Button(Row):variant("link"):glyph("plus"):size(16, 16)
        :point("LEFT", Row, "LEFT", COLUMNS.lead - 1, 0)
        :onClick(function ()
            Tests.Runner:toggleScenario(Row.Item.scenarioIndex);
        end);

    Row.Icon = Row:CreateTexture(nil, "ARTWORK");
    Row.Icon:SetSize(14, 14);
    Row.Icon:SetPoint("LEFT", Row, "LEFT", COLUMNS.stepIcon, 0);

    Row.Info = UI.Text(Row):size("sm"):color("muted"):justify("RIGHT")
        :point("RIGHT", Row, "RIGHT", -COLUMNS.info, 0);
    Row.Label = UI.Text(Row);
end

---@param Row table
---@param Item table
---@return nil
function TestsWindow:fillRow(Row, Item)
    local Launcher, Runner = Tests.Launcher, Tests.Runner;
    local kind = Item.kind;

    Row.Checkbox:shown(kind == "scenario");
    Row.Toggle:shown(kind == "header");
    Row.Icon:SetShown(kind == "step");
    Row.Info:text("");
    Row.Label:font(kind == "header" and "bold" or "regular");
    Row.Label:ClearAllPoints();
    Row.Label:SetPoint("LEFT", Row, "LEFT", kind == "step" and COLUMNS.stepLabel or COLUMNS.label, 0);
    Row.Label:SetPoint("RIGHT", Row.Info, "LEFT", -6, 0);

    if (kind == "scenario") then
        local selected = Launcher:isSelected(Item.key);

        Row.Checkbox:checked(selected);
        Row.Label:text(Item.label):color(selected and "text" or "muted");
        return;
    end

    if (kind == "header") then
        local Scenario = Runner.scenarios[Item.scenarioIndex];
        local status = Runner:getScenarioStatus(Item.scenarioIndex);

        Row.Toggle:glyph(Scenario.expanded and "minus" or "plus");
        Row.Label:text(Scenario.name):color(status == "pending" and "text" or STATUS_COLORS[status]);
        Row.Info:text(("%d/%d"):format(Runner:passedSteps(Item.scenarioIndex), #Scenario.steps));
        return;
    end

    local status = Runner:stepState(Item.index);

    Row.selected = Item.index == Runner:displayedStep();
    Row.Icon:SetTexture(STATUS_ICONS[status]);
    Row.Icon:SetDesaturated(status == "pending");
    Row.Icon:SetAlpha(status == "pending" and .4 or 1);
    Row.Label:text(Runner:stepTitle(Item.index)):color(status == "success" and "text" or STATUS_COLORS[status]);
end

---@param Item table
---@return nil
function TestsWindow:clickRow(Item)
    if (Item.kind == "scenario") then
        Tests.Launcher:setSelected(Item.key, not Tests.Launcher:isSelected(Item.key));
    elseif (Item.kind == "header") then
        Tests.Runner:toggleScenario(Item.scenarioIndex);
    else
        Tests.Runner:showStepLog(Item.index);
    end
end

--[[ UI HARNESSES AND TOOLS ]]

--- Entries whose label or description contains the search text, sections without a match are left out
---
---@return table
function TestsWindow:entryItems()
    local Items = {};
    local phrase = strlower(strtrim(self.Search and self.Search:getText() or ""));

    for _, Section in ipairs({ { "UI harnesses", GL.Test.Harnesses, }, { "Dev tools", GL.Test.Tools, }, }) do
        local Matches = {};

        for _, Entry in ipairs(Section[2]) do
            local haystack = strlower(Entry.label .. " " .. (Entry.description or ""));

            if (phrase == "" or haystack:find(phrase, 1, true)) then
                tinsert(Matches, { label = Entry.label, Entry = Entry, isTool = Section[2] == GL.Test.Tools, });
            end
        end

        if (#Matches > 0) then
            tinsert(Items, { label = Section[1], });

            for _, Item in ipairs(Matches) do
                tinsert(Items, Item);
            end
        end
    end

    if (#Items == 0) then
        tinsert(Items, { label = "Nothing matches your search", });
    end

    return Items;
end

---@param Row table
---@return nil
function TestsWindow:buildEntryRow(Row)
    Row.Open = UI.Button(Row):variant("link")
        :point("RIGHT", Row, "RIGHT", -COLUMNS.info, 0)
        :onClick(function ()
            GL.Test:openEntry(Row.Item.Entry);
        end);
    Row.Close = UI.Button(Row):variant("link"):text("Close")
        :point("RIGHT", Row.Open, "LEFT", -8, 0)
        :onClick(function ()
            GL.Test:closeEntry(Row.Item.Entry);
        end);
    Row.Label = UI.Text(Row)
        :point("LEFT", Row, "LEFT", COLUMNS.lead, 0)
        :point("RIGHT", Row.Close, "LEFT", -6, 0);
end

---@param Row table
---@param Item table
---@return nil
function TestsWindow:fillEntryRow(Row, Item)
    local Entry = Item.Entry;

    Row.Label:text(Item.label):font(Entry and "regular" or "bold"):color(Entry and "text" or "muted");
    Row.Open:shown(Entry ~= nil);
    Row.Close:shown(Entry ~= nil and Entry.close ~= nil);

    if (Entry) then
        Row.Open:text(Item.isTool and "Run" or "Open"):tooltip({ Entry.label, Entry.description, });
    end
end

--[[ CONSTRUCTION ]]

--- The window is built once and reused
---
---@return table
function TestsWindow:build()
    if (self.Frame) then
        return self.Frame;
    end

    local Window = UI.Window("Tests", "GargulUI_Tests_Window"):width(WIDTH);
    tinsert(UISpecialFrames, "GargulUI_Tests_Window");

    -- Stay below the windows the tests open and the /gl xda output
    Window:SetFrameStrata("DIALOG");
    self.Frame = Window;

    local Body = Window.Body;

    GL.Test:themeSelector(Body);
    Window:HookScript("OnHide", function ()
        GL.Test:themeRestore();
    end);

    local Header = UI.Row(Body):gap("sm");
    self.Status = UI.Text(Header):size("sm"):color("muted"):grow();
    self.SelectToggle = UI.Button(Header):variant("link"):onClick(function ()
        Tests.Launcher:setAllSelected(not Tests.Launcher:allSelected());
    end);

    self.List = UI.List(Body)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Item)
            self:fillRow(Row, Item);
        end)
        :onRowClick(function (Row)
            self:clickRow(Row.Item);
        end);

    self.LogPanel = UI.Stack(Body):gap("xs");
    self.LogTitle = UI.Text(self.LogPanel):size("sm"):color("muted");
    self.Log = UI.TextArea(self.LogPanel):height(LOG_HEIGHT);

    self.Search = UI.Input(Body, "GargulUI_Tests_Search"):placeholder("Search UI harnesses and dev tools");
    self.Search.EditBox:HookScript("OnTextChanged", function ()
        self.Entries:items(self:entryItems());
    end);
    self.Search.EditBox:HookScript("OnEscapePressed", function ()
        self.Search:text("");
    end);

    self.Entries = UI.List(Body)
        :rowBuilder(function (Row)
            self:buildEntryRow(Row);
        end)
        :rowFiller(function (Row, Item)
            self:fillEntryRow(Row, Item);
        end)
        :onRowClick(function (Row)
            if (Row.Item.Entry) then
                GL.Test:openEntry(Row.Item.Entry);
            end
        end)
        :maxRows(ENTRY_ROWS)
        :items(self:entryItems());

    local Footer = UI.Row(Body):gap("sm");
    self.Back = UI.Button(Footer):text("Back"):tooltip("Pick other scenarios"):onClick(function ()
        Tests.Runner:reset();
        self:showPick();
    end);
    UI.Spacer(Footer);
    self.ShowLogs = UI.Button(Footer):text("Show logs"):tooltip("Open the debug output (/gl xda)"):onClick(function ()
        GL:xda();
    end);
    self.Stop = UI.Button(Footer):text("Stop"):onClick(function ()
        Tests.Launcher:stop();
    end);
    self.Start = UI.Button(Footer):variant("primary"):text("Start"):onClick(function ()
        Tests.Launcher:startSelected();
    end);

    return Window;
end
