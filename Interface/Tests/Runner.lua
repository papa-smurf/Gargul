---@type GL
local _, GL = ...;

local L = Gargul_L;

GL.Interface.Tests = GL.Interface.Tests or {};

--- Step progress and logs of E2E scenarios, shown in the tests window
--- Use via GL.Interface.Tests.Runner
---@class Runner
local Runner = {
    --- True while a run is loaded, E2E steps only report to the runner then
    isVisible = false,
    title = nil,
    scenarios = {},
    steps = {},
    activeScenarioKey = nil,

    --- The step that reported last, the log follows it until a step is clicked
    currentStep = nil,
    selectedStep = nil,
};
GL.Interface.Tests.Runner = Runner; ---@type Runner

local STATUS = {
    pending = "pending",
    running = "running",
    success = "success",
    fail = "fail",
};

---@return TestsWindow
local function window()
    return GL.Interface.Tests.Window;
end

--- Normalize input: (title, stepNames) or (title, scenarios)
---@param title string
---@param stepNamesOrScenarios table Array of step names, or array of { name = string, steps = table, key = string?, expanded = boolean? }
---@return table scenarios
local function normalizeScenarios(title, stepNamesOrScenarios)
    local first = stepNamesOrScenarios[1];
    if (type(first) == "string") then
        return { { name = title or "Scenario", steps = stepNamesOrScenarios, expanded = true, key = nil, }, };
    end

    local out = {};
    for i, s in ipairs(stepNamesOrScenarios) do
        local expanded = s.expanded;
        if (expanded == nil) then
            expanded = (i == 1);
        end
        tinsert(out, {
            name = s.name or "?",
            steps = s.steps or {},
            expanded = expanded,
            key = s.key or s.name or "?",
        });
    end
    return out;
end

---@param title string
---@param stepNamesOrScenarios table Array of step names, or array of { name = string, steps = table }
---@return nil
function Runner:open(title, stepNamesOrScenarios)
    self.title = title;
    self.scenarios = normalizeScenarios(title, stepNamesOrScenarios);
    self.steps = {};
    self.activeScenarioKey = (#self.scenarios > 0 and self.scenarios[1].key) or nil;
    self.currentStep = nil;
    self.selectedStep = nil;
    self.isVisible = true;

    for _, scenario in ipairs(self.scenarios) do
        for _, stepName in ipairs(scenario.steps) do
            tinsert(self.steps, {
                name = stepName,
                status = STATUS.pending,
                log = {},
            });
        end
    end

    window():showRun();
    GL.Interface.Tests.Launcher:startRefreshTimer();
end

--- Forget the run, steps stop reporting until the next one opens
---
---@return nil
function Runner:reset()
    self.isVisible = false;
    self.title = nil;
    self.scenarios = {};
    self.steps = {};
    self.activeScenarioKey = nil;
    self.currentStep = nil;
    self.selectedStep = nil;
end

---@return nil
function Runner:close()
    window():hide();
end

--[[ STEPS ]]

---@param scenarioIndex number
---@param stepIndex number
---@return number
function Runner:getFlatStepIndex(scenarioIndex, stepIndex)
    local n = 0;
    for si = 1, scenarioIndex - 1 do
        n = n + #self.scenarios[si].steps;
    end
    return n + stepIndex;
end

--- Given a flat step index, return the scenario index and the 1-based step number within that scenario (for display).
---@param flatIndex number
---@return number|nil scenarioIndex
---@return number|nil stepInScenario
function Runner:getScenarioAndStepFromFlat(flatIndex)
    local count = 0;
    for si, scenario in ipairs(self.scenarios) do
        for stepIdx = 1, #scenario.steps do
            count = count + 1;
            if (count == flatIndex) then
                return si, stepIdx;
            end
        end
    end
    return nil, nil;
end

---@param key string Scenario key (e.g. "GDKPMultiAuction")
---@return number|nil 1-based scenario index or nil
function Runner:getScenarioIndexByKey(key)
    for i, s in ipairs(self.scenarios) do
        if (s.key == key) then
            return i;
        end
    end
    return nil;
end

--- When activeScenarioKey is set, stepIndex is the scenario's local step (1-based); otherwise flat index.
---@param stepIndex number
---@return number
function Runner:toFlatIndex(stepIndex)
    local scenarioIndex = self.activeScenarioKey and self:getScenarioIndexByKey(self.activeScenarioKey);

    if (scenarioIndex) then
        return self:getFlatStepIndex(scenarioIndex, stepIndex);
    end

    return stepIndex;
end

---@param flatIndex number
---@return string "1. Step name"
function Runner:stepTitle(flatIndex)
    local Step = self.steps[flatIndex];
    local _, stepInScenario = self:getScenarioAndStepFromFlat(flatIndex);

    return ("%d. %s"):format(stepInScenario or flatIndex, Step and Step.name or "?");
end

---@param flatIndex number
---@return string
function Runner:logText(flatIndex)
    local Step = self.steps[flatIndex];

    if (not Step) then
        return "";
    end

    if (#Step.log == 0) then
        return L["No log entries for this step"];
    end

    return table.concat(Step.log, "\n");
end

---@param flatIndex number
---@return string "pending"|"running"|"success"|"fail"
function Runner:stepState(flatIndex)
    local Step = self.steps[flatIndex];

    if (not Step) then
        return STATUS.pending;
    end

    if (Step.status ~= STATUS.pending) then
        return Step.status;
    end

    if (flatIndex == self.currentStep and self:isScenarioRunning((self:getScenarioAndStepFromFlat(flatIndex)))) then
        return STATUS.running;
    end

    return STATUS.pending;
end

---@return number|nil
function Runner:displayedStep()
    return self.selectedStep or self.currentStep;
end

---@param flatIndex number
---@return nil
function Runner:track(flatIndex)
    local isNewStep = flatIndex ~= self.currentStep;

    self.currentStep = flatIndex;
    window():refresh();

    if (isNewStep and not self.selectedStep) then
        window():revealStep(flatIndex);
    end
end

---@param stepIndex number Scenario-local step (if activeScenarioKey set) or flat step index
---@param status string "pending"|"success"|"fail"
---@param logLine? string Optional line to append to log
---@return nil
function Runner:setStepStatus(stepIndex, status, logLine)
    local flatIndex = self:toFlatIndex(stepIndex);
    local Step = self.steps[flatIndex];

    if (not Step) then
        return;
    end

    Step.status = status;
    if (logLine and type(logLine) == "string") then
        tinsert(Step.log, logLine);
    end

    self:track(flatIndex);
end

---@param stepIndex number Scenario-local step (if activeScenarioKey set) or flat step index
---@param line string
---@return nil
function Runner:appendStepLog(stepIndex, line)
    local flatIndex = self:toFlatIndex(stepIndex);
    local Step = self.steps[flatIndex];

    if (not Step) then
        return;
    end

    tinsert(Step.log, line);
    self:track(flatIndex);
end

--- Show this step's log, clicking it again goes back to following the running step
---
---@param stepIndex number Flat step index
---@return nil
function Runner:showStepLog(stepIndex)
    if (not self.steps[stepIndex]) then
        return;
    end

    self.selectedStep = self.selectedStep ~= stepIndex and stepIndex or nil;
    window():refresh();
end

--[[ SCENARIOS ]]

---@param scenarioIndex number|nil
---@return boolean
function Runner:isScenarioRunning(scenarioIndex)
    local Scenario = self.scenarios[scenarioIndex or 0];
    local Test = Scenario and Scenario.key and GL.Tests.E2E and GL.Tests.E2E[Scenario.key];

    return type(Test) == "table" and Test.isRunning == true;
end

---@param scenarioIndex number
---@return number
function Runner:passedSteps(scenarioIndex)
    local Scenario = self.scenarios[scenarioIndex];
    local passed = 0;

    for stepIndex = 1, Scenario and #Scenario.steps or 0 do
        local Step = self.steps[self:getFlatStepIndex(scenarioIndex, stepIndex)];

        if (Step and Step.status == STATUS.success) then
            passed = passed + 1;
        end
    end

    return passed;
end

---@param scenarioIndex number
---@return string "pending"|"running"|"success"|"fail"
function Runner:getScenarioStatus(scenarioIndex)
    local Scenario = self.scenarios[scenarioIndex];

    if (not Scenario) then
        return STATUS.pending;
    end

    for stepIndex = 1, #Scenario.steps do
        local Step = self.steps[self:getFlatStepIndex(scenarioIndex, stepIndex)];

        if (Step and Step.status == STATUS.fail) then
            return STATUS.fail;
        end
    end

    if (self:isScenarioRunning(scenarioIndex)) then
        return STATUS.running;
    end

    if (#Scenario.steps > 0 and self:passedSteps(scenarioIndex) == #Scenario.steps) then
        return STATUS.success;
    end

    return STATUS.pending;
end

--- Scenarios that passed, failed and haven't finished (yet)
---
---@return number, number, number
function Runner:summary()
    local passed, failed, unfinished = 0, 0, 0;

    for scenarioIndex in ipairs(self.scenarios) do
        local status = self:getScenarioStatus(scenarioIndex);

        if (status == STATUS.success) then
            passed = passed + 1;
        elseif (status == STATUS.fail) then
            failed = failed + 1;
        else
            unfinished = unfinished + 1;
        end
    end

    return passed, failed, unfinished;
end

--- Collapse all scenarios and expand the one with the given key. Use when switching to the next scenario in a queue.
---@param key string Scenario key (e.g. "GDKPMultiAuction")
---@return nil
function Runner:setActiveScenario(key)
    self.activeScenarioKey = key;
    for _, scenario in ipairs(self.scenarios) do
        scenario.expanded = (scenario.key == key);
    end

    window():refresh();

    local scenarioIndex = self:getScenarioIndexByKey(key);
    if (scenarioIndex) then
        window():revealScenario(scenarioIndex);
    end
end

---@param scenarioIndex number
---@return nil
function Runner:toggleScenario(scenarioIndex)
    local Scenario = self.scenarios[scenarioIndex];

    if (not Scenario) then
        return;
    end

    Scenario.expanded = not Scenario.expanded;
    window():refresh();
end

--- Scenario headers with the steps of expanded scenarios below them, as list items
---
---@return table
function Runner:items()
    local Items = {};

    for scenarioIndex, Scenario in ipairs(self.scenarios) do
        tinsert(Items, { kind = "header", scenarioIndex = scenarioIndex, });

        if (Scenario.expanded) then
            for stepIndex = 1, #Scenario.steps do
                tinsert(Items, { kind = "step", index = self:getFlatStepIndex(scenarioIndex, stepIndex), });
            end
        end
    end

    return Items;
end
