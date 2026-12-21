---@type GL
local _, GL = ...;
local L = Gargul_L;

--- RollOff E2E: SR+ reserves. A plus holder's MS button becomes an SR+ button with a lifted range,
--- a plain reserve keeps MS, hard reserves show on tooltips and the night export lists the awards.
--- Imports a generated sr.plus seed built from items in your bags, then rolls and awards through the real UI.
--- Run with: /run Gargul.Tests.E2E.RollOffSRPlus:start()
--- Stop with: /run Gargul.Tests.E2E.RollOffSRPlus:stop()

assert(GL.Tests.E2E and GL.Tests.E2E.RollOffBase, "GL.Tests.E2E.RollOffBase missing (TOC: Tests/E2E/RollOffBase.lua before this file)");

local RollOffBase = GL.Tests.E2E.RollOffBase;

--- Bag item 1 carries a plus, item 2 is a plain reserve, item 3 is not reserved, item 4 is hard reserved
local SHIFT = 30;
local HARD_RESERVE_NOTE = "Tank prio";

--- item: bag item index to roll on, button: the expected first button, range: its roll range
--- roll: roll with the first button, award: award the item afterwards, note: the tag next to the roll
local CASES = {
    { title = "Plus holder rolls SR+", item = 1, button = "SR+", range = { SHIFT, 100 + SHIFT, }, roll = true, award = true, note = "SR+", },
    { title = "Plain reserve keeps MS", item = 2, button = L["MS"], range = { 1, 100, }, roll = true, award = true, note = "SR", },
    { title = "Unreserved item is a normal roll", item = 3, button = L["MS"], range = { 1, 100, }, roll = true, },
};

local STEPS = {
    { title = "Check prerequisites", fn = "stepSetup", },
    { title = "Import an sr.plus seed", fn = "stepImportSeed", },
    { title = "Check reserve data and tooltips", fn = "stepAssertData", },
};

for index, Case in ipairs(CASES) do
    local prefix = ("%d. %s: "):format(index, Case.title);

    tinsert(STEPS, { title = prefix .. "start roll", fn = "stepCaseStart", case = index, });
    tinsert(STEPS, { title = prefix .. "click Start", fn = "stepCaseClickStart", case = index, });
    tinsert(STEPS, { title = prefix .. "check buttons", fn = "stepCaseAssertButtons", case = index, });

    if (Case.roll) then
        tinsert(STEPS, { title = prefix .. "roll", fn = "stepCaseRoll", case = index, });
        tinsert(STEPS, { title = prefix .. "assert roll", fn = "stepCaseAssertRoll", case = index, });
    end

    if (Case.award) then
        tinsert(STEPS, { title = prefix .. "click Stop", fn = "stepClickStop", case = index, });
        tinsert(STEPS, { title = prefix .. "assert stopped", fn = "stepAssertStopped", case = index, });
        tinsert(STEPS, { title = prefix .. "select row", fn = "stepSelectRow", case = index, });
        tinsert(STEPS, { title = prefix .. "click Award", fn = "stepClickAward", case = index, });
        tinsert(STEPS, { title = prefix .. "click Yes in award dialog", fn = "stepConfirmAward", case = index, });
        tinsert(STEPS, { title = prefix .. "assert award", fn = "stepCaseAssertAwarded", case = index, });
    end
end

tinsert(STEPS, { title = "Check the night export", fn = "stepAssertExport", });
tinsert(STEPS, { title = "Clean up", fn = "stepCleanup", });

local SAVED_SETTINGS = {
    "SRPlus.fixPlayerNames",
    "SRPlus.enableTooltips",
    "RollTracking.sortBySoftRes",
};

---@class RollOffSRPlus : RollOffBase
local E2E = {
    scenarioName = "RollOffSRPlus",
    itemsNeeded = 4,
    timer = 30,
    STEPS = STEPS,
};

setmetatable(E2E, { __index = RollOffBase });
GL.Tests.E2E.RollOffSRPlus = E2E; ---@type RollOffSRPlus

---@param id string
---@return any
local function ml(id)
    return GL.Interface:get(GL.MasterLooterUI, id);
end

---@return table
function E2E:currentCase()
    local Step = self.steps[self.runnerStep] or {};

    return CASES[Step.case] or {};
end

---@param index number
---@return number
function E2E:itemID(index)
    return GL:getItemIDFromLink(self.itemLinks[index]);
end

--- Build an sr.plus Gargul export string
---@return string
function E2E:buildSeed()
    self.raidID = ("e2e-%d"):format(GetServerTime());

    local json = GL.JSON:encode({
        source = "sr.plus",
        version = 1,
        raid = {
            id = self.raidID,
            url = "https://sr.plus/r/" .. self.raidID,
            name = "E2E",
            startsAt = GetServerTime(),
            updatedAt = GetServerTime(),
        },
        reserves = {
            { name = GL.User.name, class = "warrior", items = {
                { id = self:itemID(1), shift = SHIFT, plus = true, },
                { id = self:itemID(2), },
            }, },
        },
        hardReserves = {
            { id = self:itemID(4), note = HARD_RESERVE_NOTE, },
        },
    });

    local LibDeflate = LibStub:GetLibrary("LibDeflate");

    return GL.Base64.encode((LibDeflate:CompressZlib(json)));
end

--- Forget the previous roll so the next one doesn't trigger the "not awarded" reminder
---@return nil
function E2E:resetRoll()
    GL.Dialog:hide("NEW_ROLL_WITHOUT_AWARDING_PREVIOUS");

    if (GL.RollOff.inProgress) then
        GL.RollOff:stop();
    end

    GL.RollOff:reset();
    GL.RollOff.CurrentRollOff.Rolls = {};
    GL.RollerUI:hide();

    if (ml("Window")) then
        GL.MasterLooterUI:reset();
        GL.MasterLooterUI:close();
    end

    GL.MasterLooterUI:closeReopenMasterLooterUIButton();
end

---@return nil
function E2E:stepSetup()
    if (not self.isRunning) then return; end

    self.awardsBefore = 0;

    -- Assigned only once complete so a failed snapshot is never restored over the user's data
    local Snapshot = {
        SRPlus = GL:cloneTable(GL.DB.SRPlus or {}),
        Settings = {},
    };
    for _, key in pairs(SAVED_SETTINGS) do
        Snapshot.Settings[key] = GL.Settings:get(key);
    end
    self.Snapshot = Snapshot;

    GL.Settings:set("SRPlus.fixPlayerNames", true, true);
    GL.Settings:set("SRPlus.enableTooltips", true, true);
    GL.Settings:set("RollTracking.sortBySoftRes", true, true);

    RollOffBase.stepSetup(self);
end

---@return nil
function E2E:stepImportSeed()
    if (not self.isRunning) then return; end

    GL.SRPlus:clear();

    if (not GL.SRPlus:import(self:buildSeed(), false)) then
        self:error("SR+ import of the seed failed");
        return;
    end

    if (not GL.SRPlus:available()) then
        self:error("SR+ data is not available after the import");
        return;
    end

    self:success("Seed imported");
    self:next();
end

--- Shifts, ranges, hard reserves and tooltip lines read back from the import
---@return nil
function E2E:stepAssertData()
    if (not self.isRunning) then return; end

    local SRPlus = GL.SRPlus;
    local me = GL.User.name;

    if (not SRPlus:itemIDIsReservedByPlayer(self:itemID(1), me)
        or not SRPlus:itemIDIsReservedByPlayer(self:itemID(2), me)
        or SRPlus:itemIDIsReservedByPlayer(self:itemID(3), me)
    ) then
        self:error("Reserved items don't match the seed");
        return;
    end

    local low, high = SRPlus:rangeFor(me, self:itemID(1));
    if (low ~= SHIFT or high ~= 100 + SHIFT) then
        self:error(("Range for the plus item is %s-%s, expected %d-%d"):format(tostring(low), tostring(high), SHIFT, 100 + SHIFT));
        return;
    end

    if (SRPlus:rangeFor(me, self:itemID(2)) ~= nil) then
        self:error("A plain reserve should not have a range");
        return;
    end

    if (not SRPlus:isPlusPick(me, self:itemID(1)) or SRPlus:isPlusPick(me, self:itemID(2))) then
        self:error("Plus flag doesn't match the seed");
        return;
    end

    if (not SRPlus:IDIsHardReserved(self:itemID(4))
        or SRPlus:getHardReserveNoteByID(self:itemID(4)) ~= HARD_RESERVE_NOTE
    ) then
        self:error("Hard reserve or its note is missing");
        return;
    end

    local function tooltipContains(index, needle)
        local Lines = SRPlus:tooltipLines(self.itemLinks[index]);
        for _, line in pairs(Lines) do
            if (strfind(line, needle, 1, true)) then
                return true;
            end
        end

        return false;
    end

    if (not tooltipContains(1, "+" .. SHIFT)) then
        self:error("Tooltip of the plus item doesn't show the shift");
        return;
    end

    if (not tooltipContains(4, HARD_RESERVE_NOTE)) then
        self:error("Tooltip of the hard reserved item doesn't show the note");
        return;
    end

    if (not GL:empty(SRPlus:tooltipLines(self.itemLinks[3]))) then
        self:error("Tooltip of the unreserved item should be empty");
        return;
    end

    self:success("Reserve data and tooltips match the seed");
    self:next();
end

--- Pass the case's item to the Master Looter UI
---@return nil
function E2E:stepCaseStart()
    if (not self.isRunning) then return; end

    local Case = self:currentCase();
    self:resetRoll();

    self.expectedRolls = 0;
    self.awardsBefore = #self.Awards;

    self:log("Passing item to the Master Looter UI: " .. self.itemLinks[Case.item]);
    self:passItem(Case.item);

    self:success(("Item %d passed"):format(Case.item));
    self:next();
end

---@return nil
function E2E:stepCaseClickStart()
    self:poll(10, .3, function ()
        local Start = ml("Button.Start");
        return GL.MasterLooterUI.ItemBoxHoldsValidItem and Start and not Start.disabled;
    end, "Roll started", "Master Looter UI did not accept the item", function ()
        ml("EditBox.Duration"):SetText(tostring(self.timer));
        ml("Button.Start").frame:Click();
    end);
end

--- The first button and, through its tooltip, its range
---@return nil
function E2E:stepCaseAssertButtons()
    local Case = self:currentCase();

    self:poll(20, .3, function ()
        local RollerUI = GL.RollerUI;
        if (not GL.RollOff.inProgress
            or not (RollerUI.Window and RollerUI.Window:IsShown())
            or not RollerUI.RollButtons
        ) then
            return false;
        end

        local Button = RollerUI.RollButtons[1];
        if (Button:GetText() ~= Case.button) then
            error(("First button is '%s', expected '%s'"):format(tostring(Button:GetText()), Case.button));
        end

        for _, Other in ipairs(RollerUI.RollButtons) do
            if (Other ~= Button and Other:GetText() == L["MS"]) then
                error("The MS button is still there next to the SR+ button");
            end
        end

        if (Case.button == "SR+") then
            local onEnter, onLeave = Button:GetScript("OnEnter"), Button:GetScript("OnLeave");
            onEnter(Button);
            local tooltip = _G.GameTooltipTextLeft1 and _G.GameTooltipTextLeft1:GetText() or "";
            if (onLeave) then
                onLeave(Button);
            end

            local low, high = strmatch(tooltip, "(%d+)%-(%d+)");
            if (tonumber(low) ~= Case.range[1] or tonumber(high) ~= Case.range[2]) then
                error(("SR+ tooltip says %s-%s, expected %d-%d"):format(tostring(low), tostring(high), Case.range[1], Case.range[2]));
            end
        end

        return true;
    end, ("First button: %s %d-%d"):format(Case.button, Case.range[1], Case.range[2]), "RollerUI did not appear");
end

---@return nil
function E2E:stepCaseRoll()
    if (not self.isRunning) then return; end

    local Button = GL.RollerUI.RollButtons and GL.RollerUI.RollButtons[1];
    if (not Button) then
        self:error("Roll button not found");
        return;
    end

    -- Buttons are disabled for unusable items, hovering enables them
    if (not Button:IsEnabled()) then
        Button:GetScript("OnEnter")(Button);
    end

    Button:Click();
    self.expectedRolls = self.expectedRolls + 1;

    self:success(("%s clicked"):format(Button:GetText()));
    self:next();
end

--- The roll shows up with the right classification, range and tag
---@return nil
function E2E:stepCaseAssertRoll()
    local Case = self:currentCase();

    self:poll(15, .5, function ()
        local Table = ml("Table.Players");
        local Data = Table and Table.data or {};
        if (#Data ~= self.expectedRolls or #GL.RollOff.CurrentRollOff.Rolls ~= self.expectedRolls) then
            return false;
        end

        local Roll = GL.RollOff.CurrentRollOff.Rolls[1];
        if (Roll.classification ~= Case.button
            or Roll.min ~= Case.range[1] or Roll.max ~= Case.range[2]
        ) then
            error(("Unexpected roll: %s %s-%s, expected %s %d-%d"):format(
                tostring(Roll.classification), tostring(Roll.min), tostring(Roll.max), Case.button, Case.range[1], Case.range[2]
            ));
        end

        local Entry = GL.RollOff:buildSortedRollData()[1];
        local notes = table.concat(Entry.rollNotes or {}, " ");
        local hasNote = strfind(notes, "SR+", 1, true) ~= nil;
        local hasPlainNote = not hasNote and strfind(notes, "SR", 1, true) ~= nil;

        if (Case.note == "SR+" and not hasNote) then
            error(("Roll notes '%s' lack the SR+ tag"):format(notes));
        elseif (Case.note == "SR" and not hasPlainNote) then
            error(("Roll notes '%s' lack the SR tag"):format(notes));
        elseif (not Case.note and (hasNote or hasPlainNote)) then
            error(("Roll notes '%s' should be empty"):format(notes));
        end

        if (Case.note and Entry.sortPriority ~= 1) then
            error(("Reserver sorts with priority %s, expected 1"):format(tostring(Entry.sortPriority)));
        end

        return true;
    end, ("%s roll tracked"):format(Case.button), "Roll did not show up");
end

---@return nil
function E2E:stepCaseAssertAwarded()
    local Case = self:currentCase();

    self:poll(10, .5, function ()
        local Entry = self.Awards[self.awardsBefore + 1];
        if (not Entry) then
            return false;
        end

        if (#self.Awards ~= self.awardsBefore + 1) then
            error("More than one award was recorded");
        end

        if (Entry.winningRollType ~= Case.button) then
            error(("Winning roll type is %s, expected %s"):format(tostring(Entry.winningRollType), Case.button));
        end

        if (not Entry.SR) then
            error("Award is not flagged as reserved");
        end

        if (Entry.srplusID ~= self.raidID) then
            error(("Award carries raid %s, expected %s"):format(tostring(Entry.srplusID), self.raidID));
        end

        return true;
    end, ("Awarded with a %s roll"):format(Case.button), "Award was not recorded");
end

--- The night export decodes back into the two awards
---@return nil
function E2E:stepAssertExport()
    if (not self.isRunning) then return; end

    self:resetRoll();

    local encoded = GL.SRPlus:buildNightExport();
    if (GL:empty(encoded)) then
        self:error("Night export is empty");
        return;
    end

    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    local decodeSucceeded, Data = pcall(function ()
        return GL.JSON:decode(LibDeflate:DecompressZlib(GL.Base64.decode(encoded)));
    end);

    if (not decodeSucceeded or type(Data) ~= "table") then
        self:error("Night export does not decode");
        return;
    end

    if (Data.source ~= "gargul-srplus" or GL:tableGet(Data, "raid.id") ~= self.raidID) then
        self:error(("Night export is for %s / %s"):format(tostring(Data.source), tostring(GL:tableGet(Data, "raid.id"))));
        return;
    end

    if (type(Data.present) ~= "table") then
        self:error("Night export has no present list");
        return;
    end

    local Awards = Data.awards or {};
    if (#Awards ~= 2) then
        self:error(("Night export holds %d awards, expected 2"):format(#Awards));
        return;
    end

    if (Awards[1].type ~= "SR+" or tonumber(Awards[1].shift) ~= SHIFT or tonumber(Awards[1].item) ~= self:itemID(1)) then
        self:error(("First award is %s with shift %s on item %s"):format(tostring(Awards[1].type), tostring(Awards[1].shift), tostring(Awards[1].item)));
        return;
    end

    if (Awards[2].type ~= L["MS"] or tonumber(Awards[2].shift) ~= 0 or not Awards[2].reserved) then
        self:error(("Second award is %s with shift %s, reserved %s"):format(tostring(Awards[2].type), tostring(Awards[2].shift), tostring(Awards[2].reserved)));
        return;
    end

    self:success("Night export lists both awards");
    self:next();
end

---@return nil
function E2E:stop()
    RollOffBase.stop(self);

    local Snapshot = self.Snapshot;
    if (not Snapshot) then
        return;
    end
    self.Snapshot = nil;

    GL.DB.SRPlus = Snapshot.SRPlus;
    GL.SRPlus.MaterializedData = {
        ClassByPlayerName = {},
        DetailsByPlayerName = {},
        HardReserveDetailsByID = {},
        PlayerNamesByItemID = {},
        ReservedItemIDs = {},
    };
    GL.SRPlus:materializeData();

    for key, value in pairs(Snapshot.Settings) do
        GL.Settings:set(key, value, true);
    end

    self:log("Restored your SR+ data");
end

return E2E;
