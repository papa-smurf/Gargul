---@type GL
local _, GL = ...;

GL.Interface.Tests = GL.Interface.Tests or {};

--- Pick E2E scenarios (all selected by default) and run the selected ones one after the other
--- Use via GL.Interface.Tests.Launcher:open()
---@class Launcher
local Launcher = {
    --- Scenario keys the player unchecked are false
    Selected = {},
    refreshTimerID = nil,
    pendingQueue = {},
    currentRunningKey = nil,
    queueWaitScheduled = false,
    nextScenarioTimerID = nil,
    runnerOpenedForQueue = false,
};
GL.Interface.Tests.Launcher = Launcher; ---@type Launcher

--- Seconds to wait between finishing one scenario and starting the next, scenarios can ask for more with delayAfter.
local QUEUE_DELAY_SECONDS = .5;

--- GDKP scenarios delete their session 2 seconds after they finish
local GDKP_DELAY_SECONDS = 3;

local REFRESH_TIMER_ID = "GargulTestsLauncher.Refresh";
local NEXT_SCENARIO_TIMER_ID = "GargulTestsLauncher.NextScenario";

--- List of E2E scenarios: key in GL.Tests.E2E, display label. Scenario ref resolved at open.
--- Entries with an available function are only listed when it returns true, unselected ones start unchecked.
local E2E_SCENARIOS = {
    { key = "RollOffGroup", label = "RollOff Virtual Group E2E", unselected = true, available = function ()
        return GL.Tests.Fakes.Group.active;
    end, },
    { key = "PackMule", label = "PackMule Handout & Errors E2E", },
    { key = "PackMuleRules", label = "PackMule Rules E2E", },
    { key = "PackMuleForever", label = "PackMule Forever Names E2E", available = function ()
        return GL.isForever;
    end, },
    { key = "PackMuleAward", label = "PackMule Award E2E", },
    { key = "AutoRollGroupLoot", label = "Auto Roll Group Loot E2E", },
    { key = "GargulMasterLoot", label = "Gargul Master Loot E2E", },
    { key = "RollOffAward", label = "RollOff Stop & Award E2E", },
    { key = "RollOffLootCouncil", label = "RollOff Loot Council E2E", },
    { key = "RollOffTimer", label = "RollOff Timer & Re-roll E2E", },
    { key = "RollOffReminder", label = "RollOff Reminder & Clear E2E", },
    { key = "RollOffReopen", label = "RollOff Reopen Button E2E", },
    { key = "RollOffDisenchant", label = "RollOff Disenchant E2E", },
    { key = "RollOffSoftresBonus", label = "RollOff Softres Bonus Rolls E2E", },
    { key = "GDKPMultiAuction", label = "GDKP Multi-Auction E2E", delayAfter = GDKP_DELAY_SECONDS, },
    { key = "GDKPAuction", label = "GDKP Auction E2E", delayAfter = GDKP_DELAY_SECONDS, },
};

---@param key string
---@return number
local function delayAfter(key)
    for _, entry in ipairs(E2E_SCENARIOS) do
        if (entry.key == key) then
            return entry.delayAfter or QUEUE_DELAY_SECONDS;
        end
    end

    return QUEUE_DELAY_SECONDS;
end

---@return TestsWindow
local function window()
    return GL.Interface.Tests.Window;
end

---@return table
function Launcher:availableScenarios()
    local Scenarios = {};
    for _, entry in ipairs(E2E_SCENARIOS) do
        if (type(entry.available) ~= "function" or entry.available()) then
            tinsert(Scenarios, entry);
        end
    end

    return Scenarios;
end

--[[ SELECTION ]]

---@param key string
---@return boolean
function Launcher:isSelected(key)
    if (self.Selected[key] ~= nil) then
        return self.Selected[key];
    end

    for _, entry in ipairs(E2E_SCENARIOS) do
        if (entry.key == key) then
            return not entry.unselected;
        end
    end

    return true;
end

---@param key string
---@param selected boolean
---@return nil
function Launcher:setSelected(key, selected)
    self.Selected[key] = selected and true or false;
    window():refresh();
end

---@param selected boolean
---@return nil
function Launcher:setAllSelected(selected)
    for _, entry in ipairs(self:availableScenarios()) do
        self.Selected[entry.key] = selected and true or false;
    end

    window():refresh();
end

---@return number
function Launcher:selectedCount()
    local count = 0;
    for _, entry in ipairs(self:availableScenarios()) do
        if (self:isSelected(entry.key)) then
            count = count + 1;
        end
    end

    return count;
end

---@return boolean
function Launcher:allSelected()
    return self:selectedCount() == #self:availableScenarios();
end

--[[ RUNNING ]]

---@return boolean
function Launcher:isAnyRunning()
    local E2E = GL.Tests and GL.Tests.E2E;
    for _, entry in ipairs(E2E_SCENARIOS) do
        local scenario = E2E and E2E[entry.key];
        if (scenario and scenario.isRunning) then
            return true;
        end
    end
    return false;
end

---@return boolean
function Launcher:isQueueInProgress()
    return self.currentRunningKey ~= nil or self.queueWaitScheduled or #self.pendingQueue > 0;
end

--- Moves the queue along and keeps the window up to date, also while it's closed
---
---@return nil
function Launcher:startRefreshTimer()
    if (self.refreshTimerID) then
        return;
    end
    self.refreshTimerID = REFRESH_TIMER_ID;
    GL:interval(1, REFRESH_TIMER_ID, function ()
        self:checkScenarioFinished();
        window():refresh();
        if (not self:isAnyRunning() and not self:isQueueInProgress()) then
            GL:cancelTimer(self.refreshTimerID);
            self.refreshTimerID = nil;
        end
    end);
end

--- If the current queued scenario finished, remove it and schedule the next.
---@return nil
function Launcher:checkScenarioFinished()
    if (not self.currentRunningKey) then
        return;
    end
    local scenario = GL.Tests and GL.Tests.E2E and GL.Tests.E2E[self.currentRunningKey];
    if (scenario and scenario.isRunning) then
        return;
    end

    local delay = delayAfter(self.currentRunningKey);
    tremove(self.pendingQueue, 1);
    self.currentRunningKey = nil;
    self.queueWaitScheduled = true;
    self.nextScenarioTimerID = NEXT_SCENARIO_TIMER_ID;
    GL:after(delay, NEXT_SCENARIO_TIMER_ID, function ()
        self.queueWaitScheduled = false;
        self.nextScenarioTimerID = nil;
        self:startNextInQueue();
    end);
end

--- Build Runner scenario list from pendingQueue (labels + step titles). Used when opening Runner for the queue.
---@return table scenarios Array of { name = string, steps = table, key = string, expanded = boolean }
local function buildRunnerScenariosFromQueue(pendingQueue)
    local scenarios = {};
    for i, key in ipairs(pendingQueue) do
        local entry = nil;
        for _, e in ipairs(E2E_SCENARIOS) do
            if (e.key == key) then
                entry = e;
                break;
            end
        end
        local label = entry and entry.label or key;
        local scenario = GL.Tests and GL.Tests.E2E and GL.Tests.E2E[key];
        local stepTitles = (scenario and type(scenario.getStepTitles) == "function") and scenario:getStepTitles() or {};
        tinsert(scenarios, {
            name = label,
            steps = stepTitles,
            key = key,
            expanded = (i == 1),
        });
    end
    return scenarios;
end

--- Start the next scenario in pendingQueue (called after delay).
---@return nil
function Launcher:startNextInQueue()
    if (#self.pendingQueue == 0) then
        self.runnerOpenedForQueue = false;
        window():refresh();
        return;
    end
    local key = self.pendingQueue[1];
    local scenario = GL.Tests and GL.Tests.E2E and GL.Tests.E2E[key];
    if (not scenario or type(scenario.start) ~= "function") then
        tremove(self.pendingQueue, 1);
        self:startNextInQueue();
        return;
    end

    local Runner = GL.Interface.Tests.Runner;
    if (not self.runnerOpenedForQueue) then
        local runnerScenarios = buildRunnerScenariosFromQueue(self.pendingQueue);
        Runner:open("E2E Tests", runnerScenarios);
        self.runnerOpenedForQueue = true;
    else
        Runner:setActiveScenario(key);
    end

    scenario:start(true);
    self.currentRunningKey = key;
    window():refresh();
end

---@return nil
function Launcher:stop()
    if (self.nextScenarioTimerID) then
        GL:cancelTimer(self.nextScenarioTimerID);
        self.nextScenarioTimerID = nil;
    end
    self.pendingQueue = {};
    self.currentRunningKey = nil;
    self.queueWaitScheduled = false;
    self.runnerOpenedForQueue = false;
    for _, entry in ipairs(E2E_SCENARIOS) do
        local scenario = GL.Tests and GL.Tests.E2E and GL.Tests.E2E[entry.key];
        if (scenario and type(scenario.stop) == "function" and scenario.isRunning) then
            scenario:stop();
        end
    end
    window():refresh();
end

---@return nil
function Launcher:startSelected()
    if (self:isQueueInProgress()) then
        return;
    end
    self:startRefreshTimer();
    self.runnerOpenedForQueue = false;
    self.pendingQueue = {};
    for _, entry in ipairs(self:availableScenarios()) do
        if (self:isSelected(entry.key)) then
            tinsert(self.pendingQueue, entry.key);
        end
    end
    if (#self.pendingQueue == 0) then
        return;
    end
    self:startNextInQueue();
end

--[[ WINDOW ]]

--- Closing only hides the window, a run in progress keeps going
---
---@return nil
function Launcher:close()
    window():hide();
end

---@return nil
function Launcher:open()
    window():show();
end

-- Registered here instead of in Classes/Commands.lua, release zips don't contain the tests
GL.Commands.CommandDescriptions.tests = "Open the test window: E2E scenarios, UI test harnesses and dev tools";
GL.Commands.ShorthandDictionary.t = "tests";
GL.Commands.Dictionary.tests = function ()
    Launcher:open();
end;
