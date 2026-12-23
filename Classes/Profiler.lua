local L = Gargul_L;

---@type GL
local _, GL = ...;

---@class Profiler
GL.Profiler = {
    isVisible = false,
    RefreshTimer = nil,
    Window = nil,

    -- CPU tracking of Gargul's own code, toggled with /gl perf
    tracking = false,
    trackingStartedAt = nil,
    Stats = {},
    Spikes = {},
}

local Profiler = GL.Profiler; ---@type Profiler

local SPIKE_THRESHOLD_IN_MS = 10;
local MAXIMUM_NUMBER_OF_SPIKES = 50;
local NUMBER_OF_REPORT_ROWS = 30;
local REFRESH_RATE_IN_SECONDS = 1;

--- Measuring memory is expensive and shows up in our own CPU usage, so do it less often
local MEMORY_REFRESH_RATE_IN_SECONDS = 10;

--- Start tracking how long Gargul's own code takes, or stop and show the results
---
---@return nil
function Profiler:togglePerformanceTracking()
    if (self.tracking) then
        self.tracking = false;
        self:showPerformanceReport();

        -- Leave the window open when the player turned it on in the settings
        if (not GL.Settings:get("profilerEnabled")) then
            self:close();
        end

        return;
    end

    self.Stats = {};
    self.Spikes = {};
    self.trackingStartedAt = GetTime();
    self.tracking = true;
    self:draw();

    GL:notice(L["Tracking Gargul's CPU usage. Type /gl perf again to stop and see the results"]);
end

---@param label string
---@param startedAt number
---@return any
local function finishMeasurement(label, startedAt, ...)
    Profiler:record(label, debugprofilestop() - startedAt);

    return ...;
end

--- Call func and, while tracking, record how long it took
---
---@param label string
---@param func function
---@return any
function Profiler:measure(label, func, ...)
    if (not self.tracking) then
        return func(...);
    end

    local startedAt = debugprofilestop();

    return finishMeasurement(label, startedAt, func(...));
end

---@param label string
---@param milliseconds number
---@return nil
function Profiler:record(label, milliseconds)
    -- Updating our own window would only clutter the report
    if (label == "Interval Profiler.RefreshTimer") then
        return;
    end

    local Entry = self.Stats[label];

    if (not Entry) then
        Entry = { calls = 0, total = 0, max = 0, };
        self.Stats[label] = Entry;
    end

    Entry.calls = Entry.calls + 1;
    Entry.total = Entry.total + milliseconds;

    if (milliseconds > Entry.max) then
        Entry.max = milliseconds;
        Entry.maxAt = date("%H:%M:%S");
    end

    if (milliseconds >= SPIKE_THRESHOLD_IN_MS) then
        table.insert(self.Spikes, { at = date("%H:%M:%S"), label = label, milliseconds = milliseconds, });

        if (#self.Spikes > MAXIMUM_NUMBER_OF_SPIKES) then
            table.remove(self.Spikes, 1);
        end
    end
end

--- Show the slowest calls recorded since tracking started
---
---@return nil
function Profiler:showPerformanceReport()
    local Rows = {};

    for label, Entry in pairs(self.Stats) do
        table.insert(Rows, { label = label, Entry = Entry, });
    end

    table.sort(Rows, function (a, b)
        return a.Entry.max > b.Entry.max;
    end);

    local Lines = {
        ("Gargul v%s, tracked for %d seconds. Times are in ms, a call's time includes any Gargul calls it made."):format(
            GL.version,
            math.floor(GetTime() - (self.trackingStartedAt or GetTime()))
        ),
        "",
        ("Calls that took %dms or longer (last %d):"):format(SPIKE_THRESHOLD_IN_MS, MAXIMUM_NUMBER_OF_SPIKES),
    };

    if (#self.Spikes == 0) then
        table.insert(Lines, "  None");
    end

    for _, Spike in ipairs(self.Spikes) do
        table.insert(Lines, ("  %s  %.1f  %s"):format(Spike.at, Spike.milliseconds, Spike.label));
    end

    table.insert(Lines, "");
    table.insert(Lines, ("Slowest %d by worst call (max at time | avg | total | calls | label):"):format(NUMBER_OF_REPORT_ROWS));

    for index = 1, math.min(#Rows, NUMBER_OF_REPORT_ROWS) do
        local Row = Rows[index];
        local Entry = Row.Entry;

        table.insert(Lines, ("  %.1f at %s | %.2f | %.1f | %d | %s"):format(
            Entry.max,
            Entry.maxAt or "-",
            Entry.total / Entry.calls,
            Entry.total,
            Entry.calls,
            Row.label
        ));
    end

    GL:frameMessage(table.concat(Lines, "\n"));
end

---@param Parent table
---@param label string
---@return table Cells label, ms, percent and ticks
local function createRow(Parent, label)
    local UI = GL.UI; ---@type UI
    local Row = UI.Row(Parent):gap("sm");

    return {
        label = UI.Text(Row):text(label):color("muted"):grow(true, 0),
        ms = UI.Text(Row):justify("RIGHT"):grow(true, 0),
        percent = UI.Text(Row):justify("RIGHT"):grow(true, 0),
        ticks = UI.Text(Row):justify("RIGHT"):grow(true, 0),
    };
end

--- Build the profiler window, only done once
---
---@return table
function Profiler:build()
    local UI = GL.UI; ---@type UI

    local Window = UI.Window("Profiler", "GargulUI_Profiler_Window"):title((L["Gargul v%s"]):format(GL.version)):width(UI:theme().Windows.profilerWidth);
    Window:SetFrameStrata("MEDIUM"); -- It stays on screen, don't cover the game's own windows
    Window:onClose(function ()
        GL.Settings:set("profilerEnabled", false);
        self:close();
    end);

    local Table = UI.Stack(Window.Body):gap("xxs");

    local Header = createRow(Table, "CPU");
    Header.ms:text(L["ms"]):color("muted");
    Header.percent:text(L["% of frame"]):color("muted");
    Header.ticks:text(L["Ticks"]):color("muted");

    self.Rows = {
        Now = createRow(Table, L["Recent"]),
        Average = createRow(Table, L["Since login"]),
        Peak = createRow(Table, L["Worst frame"]),
    };

    self.AddonShare = UI.Text(Window.Body):color("muted");
    self.Memory = UI.Text(Window.Body):color("muted");

    local Explanation = UI.Row(Window.Body):gap("sm");
    UI.Text(Explanation):text(L["Per frame, measured by the game"]):color("muted"):size("sm");
    UI.Help(Explanation):tooltip(function (Owner, Tooltip)
        Tooltip:SetOwner(Owner, "ANCHOR_RIGHT");
        Tooltip:SetText(L["CPU usage"]);
        Tooltip:AddLine(L["Recent is the average of the last 60 frames. The other rows count from your login or last reload, so the worst frame can be one from while the game was still loading"], 1, 1, 1, true);
        Tooltip:AddLine(L["Ticks are those of the game's profiling clock, the game doesn't tell addons about CPU cycles"], 1, 1, 1, true);
        Tooltip:AddLine(L["Clicks and mouseovers aren't counted"], 1, 1, 1, true);
        Tooltip:Show();
    end);

    self.Window = Window;

    return Window;
end

--- Gargul's CPU time per frame as measured by the game, nil when the client can't tell
---
---@return table|nil
function Profiler:getCpuUsage()
    local AddOnProfiler = _G.C_AddOnProfiler;
    local Metric = Enum and Enum.AddOnProfilerMetric;

    if (not AddOnProfiler or not Metric or not AddOnProfiler.IsEnabled()) then
        return;
    end

    local ticksPerMillisecond = AddOnProfiler.GetTicksPerSecond() / 1000;

    local function sample(metric)
        local milliseconds = AddOnProfiler.GetAddOnMetric("Gargul", metric);

        return {
            milliseconds = milliseconds,
            ticks = milliseconds * ticksPerMillisecond,
        };
    end

    local function share(part, whole)
        return whole > 0 and part / whole * 100 or 0;
    end

    local Usage = {
        Now = sample(Metric.RecentAverageTime),
        Average = sample(Metric.SessionAverageTime),
        Peak = sample(Metric.PeakTime), -- No percentage, the game's slowest frame isn't necessarily ours
    };

    Usage.Now.percent = share(Usage.Now.milliseconds, AddOnProfiler.GetApplicationMetric(Metric.RecentAverageTime));
    Usage.Average.percent = share(Usage.Average.milliseconds, AddOnProfiler.GetApplicationMetric(Metric.SessionAverageTime));
    Usage.shareOfAddons = share(Usage.Now.milliseconds, AddOnProfiler.GetOverallMetric(Metric.RecentAverageTime));

    return Usage;
end

--- Uses SetText on purpose: UI.Text's own setter redoes the layout, which re-anchors the window while it's dragged
---
---@return nil
function Profiler:refreshCpuUsage()
    local Usage = self:getCpuUsage();

    for key, Cells in pairs(self.Rows) do
        local Sample = Usage and Usage[key];

        Cells.ms:SetText(Sample and ("%.3f"):format(Sample.milliseconds) or "-");
        Cells.percent:SetText(Sample and Sample.percent and ("%.2f%%"):format(Sample.percent) or ""); -- A dash reads as a minus
        Cells.ticks:SetText(Sample and self:humanReadableNumber(math.floor(Sample.ticks + .5), 0) or "-");
    end

    self.AddonShare:SetText(Usage
        and (L["Share of all addon CPU: %s"]):format(("%.1f%%"):format(Usage.shareOfAddons))
        or L["CPU usage isn't available on this client"]
    );
end

---@return nil
function Profiler:refreshMemoryUsage()
    self.Memory:SetText((L["Memory: %s MB"]):format(self:humanReadableNumber(self:getMemoryUsage() / 1024)));
end

--- Show the profiler window and keep it updated
---
---@return nil
function Profiler:draw()
    if (self.isVisible) then
        return;
    end

    local Window = self.Window or self:build();
    self.isVisible = true;

    self:refreshCpuUsage();
    self:refreshMemoryUsage();
    Window:Show();
    GL.UI:flush();

    local seconds = 0;
    GL:cancelTimer(self.RefreshTimer); -- Just in case
    self.RefreshTimer = GL:interval(REFRESH_RATE_IN_SECONDS, "Profiler.RefreshTimer", function ()
        seconds = seconds + REFRESH_RATE_IN_SECONDS;
        self:refreshCpuUsage();

        if (seconds % MEMORY_REFRESH_RATE_IN_SECONDS == 0) then
            self:refreshMemoryUsage();
        end
    end);
end

--- Make large numbers human readble
---
---@param number number
---@param decimals? number Defaults to 1
---@return string
function Profiler:humanReadableNumber(number, decimals)
    local pattern = "%." .. (decimals or 1) .. "f";
    local numberString = (pattern):format(number);

    if (number >= 1000) then
        local subCount;
        repeat
            numberString, subCount = numberString:gsub("^(-?%d+)(%d%d%d)","%1,%2");
        until subCount == 0
    end

    return numberString;
end

--- Hide the profiler and stop updating it
---
---@return nil
function Profiler:close()
    if (not self.isVisible) then
        return;
    end

    GL:cancelTimer(self.RefreshTimer);
    self.Window:Hide();
    self.isVisible = false;
end

--- Get the memory usage for Gargul in kilobytes
---
---@return number
function Profiler:getMemoryUsage()
    UpdateAddOnMemoryUsage();

    return GetAddOnMemoryUsage("Gargul");
end
