---@type GL
local _, GL = ...;
local L = Gargul_L;

--- RollOff E2E with a second tester: you and another virtual group member roll, the item goes to them.
--- Lead a virtual group with one other member first (/gl t > Virtual group). Their Gargul rolls and reports back by itself.
--- Run with: /run Gargul.Tests.E2E.RollOffGroup:start()
--- Stop with: /run Gargul.Tests.E2E.RollOffGroup:stop()

assert(GL.Tests.E2E and GL.Tests.E2E.RollOffBase, "GL.Tests.E2E.RollOffBase missing (TOC: Tests/E2E/RollOffBase.lua before this file)");

local Group = GL.Tests.Fakes.Group;
local WhisperTransport = GL.Tests.Fakes.WhisperTransport;

---@class RollOffGroup : RollOffBase
local E2E = {
    scenarioName = "RollOffGroup",
    timer = 30,

    ---@type table|nil The virtual group member that rolls with us
    Member = nil,

    ---@type table<string, string> What the member reported: rolled, awarded
    Reports = {},

    STEPS = {
        { title = "Check prerequisites", fn = "stepSetup", },
        { title = "Open Master Looter UI", fn = "stepOpenMasterLooter", },
        { title = "Insert item", fn = "stepInsertItem", },
        { title = "Assert item accepted", fn = "stepAssertItemAccepted", },
        { title = "Set timer", fn = "stepSetTimer", },
        { title = "Ask the other tester to roll", fn = "stepArmMember", },
        { title = "Click Start", fn = "stepClickStart", },
        { title = "Assert roll started", fn = "stepAssertStarted", },
        { title = "Assert RollerUI shown", fn = "stepAssertRollerShown", },
        { title = "Click MS", fn = "stepClickRoll", },
        { title = "Assert both rolls arrived", fn = "stepAssertBothRolls", },
        { title = "Click Stop", fn = "stepClickStop", },
        { title = "Assert roll stopped", fn = "stepAssertStopped", },
        { title = "Select the other tester's row", fn = "stepSelectMemberRow", },
        { title = "Click Award", fn = "stepClickAward", },
        { title = "Click Yes in award dialog", fn = "stepConfirmAward", },
        { title = "Assert item awarded to them", fn = "stepAssertAwardedToMember", },
        { title = "Assert they received the award", fn = "stepAssertMemberReceivedAward", },
        { title = "Clean up", fn = "stepCleanup", },
    },
};

setmetatable(E2E, { __index = GL.Tests.E2E.RollOffBase });
GL.Tests.E2E.RollOffGroup = E2E; ---@type RollOffGroup

---@param name string
---@return string
local function fqn(name)
    return (GL:addRealm(name, nil, false));
end

---@param command string
---@return nil
function E2E:tellMember(command)
    if (self.Member) then
        WhisperTransport:sendControl("E2E", command, { self.Member.fqn, });
    end
end

--- The member's name as it shows in the roll table
---@param name any
---@return boolean
function E2E:isMemberName(name)
    return type(name) == "string" and self.Member ~= nil
        and strfind(strlower(name), strlower(self.Member.name), 1, true) ~= nil;
end

---@return string|nil
function E2E:groupProblem()
    if (IsInGroup()) then
        return "Leave your real group first: this test runs in a virtual group";
    end

    if (not Group.active or not Group:isLeader()) then
        return "Lead a virtual group with one other tester first (/gl t > Virtual group)";
    end

    self.Member = nil;
    for _, Member in ipairs(Group:members()) do
        if (not GL:playerNamesMatch(Member.fqn, GL.User.fqn)) then
            self.Member = Member;
            break;
        end
    end

    if (not self.Member) then
        return "Your virtual group has nobody else in it";
    end
end

---@return nil
function E2E:start(skipRunnerOpen)
    self.Reports = {};
    GL.Tests.E2E.RollOffBase.start(self, skipRunnerOpen);
end

---@return nil
function E2E:stop()
    self:tellMember("done");
    GL.Tests.E2E.RollOffBase.stop(self);
end

---@return nil
function E2E:stepArmMember()
    if (not self.isRunning) then return; end

    self:tellMember("roll");
    self:success(("Asked %s to roll on the next roll window"):format(self.Member.fqn));
    self:next();
end

--- Their roll has to come back over whispers, so this waits a while
---@return nil
function E2E:stepAssertBothRolls()
    self:poll(90, 1, function ()
        local Table = GL.Interface:get(GL.MasterLooterUI, "Table.Players");
        local Data = Table and Table.data or {};
        local Rolls = GL.RollOff.CurrentRollOff.Rolls or {};

        if (#Rolls < 2 or #Data < 2) then
            return false;
        end

        for _, Row in ipairs(Data) do
            if (self:isMemberName(Row.cols[1].value)) then
                return true;
            end
        end

        error("Two rolls, but none from the other tester");
    end, "Both rolls shown in the Master Looter UI", "The other tester's roll never arrived");
end

---@return nil
function E2E:stepSelectMemberRow()
    if (not self.isRunning) then return; end

    local Table = GL.Interface:get(GL.MasterLooterUI, "Table.Players");
    for _, Row in ipairs(Table and Table.rows or {}) do
        local Cell = Row.cols and Row.cols[1];
        if (Cell and Cell:IsShown() and self:isMemberName(Cell.text and Cell.text:GetText())) then
            Cell:Click("LeftButton");

            if (not Table:GetSelection()) then
                self:error("Clicking their row did not select it");
                return;
            end

            self:success("Their row is selected");
            self:next();
            return;
        end
    end

    self:error("The other tester's row is not in the roll table");
end

---@return nil
function E2E:stepAssertAwardedToMember()
    self:poll(10, .5, function ()
        local Entry = self.Awards[1];
        if (not Entry) then
            return false;
        end

        if (not GL:playerNamesMatch(Entry.awardedTo, self.Member.fqn)
            and not GL:playerNamesMatch(GL:stripRealm(Entry.awardedTo), self.Member.name)
        ) then
            error(("Awarded to %s, expected %s"):format(tostring(Entry.awardedTo), self.Member.fqn));
        end

        if (Entry.winningRollType ~= L["MS"]) then
            error(("Winning roll type is %s"):format(tostring(Entry.winningRollType)));
        end

        return true;
    end, "Item awarded to the other tester", "Award was not recorded");
end

---@return nil
function E2E:stepAssertMemberReceivedAward()
    self:poll(60, 1, function ()
        return self.Reports.awarded ~= nil;
    end, "The other tester's Gargul got the award", "The other tester never reported the award");
end

--- The leader's report handler
---@param sender string
---@param data string "<event> <detail>"
---@return nil
function E2E:onReport(sender, data)
    if (not self.isRunning or not self.Member or not GL:playerNamesMatch(fqn(sender), self.Member.fqn)) then
        return;
    end

    local event, detail = strmatch(data, "^(%S+) ?(.*)$");
    if (event == "error") then
        self:error(("%s: %s"):format(self.Member.fqn, detail));
        return;
    end

    if (event) then
        self.Reports[event] = detail or "";
        self:log(("%s reported: %s %s"):format(self.Member.fqn, event, detail or ""));
    end
end

--[[ THE OTHER TESTER'S SIDE

Takes "roll" and "done" from the virtual group leader: click MS on the next roll window, report the roll and the award.
]]

local Helper = {
    ---@type string|nil
    leaderFqn = nil,
    attempts = 0,
    rolled = false,

    ---@type table|nil
    SavedSettings = nil,
};

E2E.Helper = Helper;

local HELPER_TIMER_ID = "E2E.RollOffGroup.Helper.Roll";
local HELPER_LISTENER_ID = "E2E.RollOffGroup.Helper.Awarded";
local HELPER_MAX_ATTEMPTS = 120;

--- Settings that would keep the roll window from showing or roll for us
local HELPER_SETTINGS = {
    ["Rolling.showRollOffWindow"] = true,
    ["Rolling.dontShowOnUnusableItems"] = false,
    ["Rolling.closeAfterRoll"] = false,
    ["AutoRoll.enabled"] = false,
};

---@param event string
---@param detail? string
---@return nil
function Helper:report(event, detail)
    if (self.leaderFqn) then
        WhisperTransport:sendControl("E2ER", ("%s %s"):format(event, detail or ""), { self.leaderFqn, });
    end
end

---@param leaderFqn string
---@return nil
function Helper:arm(leaderFqn)
    self:disarm();
    self.leaderFqn = leaderFqn;
    self.attempts = 0;
    self.rolled = false;

    self.SavedSettings = {};
    for key, value in pairs(HELPER_SETTINGS) do
        self.SavedSettings[key] = GL.Settings:get(key);
        GL.Settings:set(key, value, true);
    end

    GL.Events:register(HELPER_LISTENER_ID, "GL.ITEM_AWARDED", function (_, AwardEntry)
        if (AwardEntry and GL:playerNamesMatch(AwardEntry.awardedTo, GL.User.fqn)) then
            self:report("awarded", AwardEntry.itemLink);

            if (AwardEntry.checksum) then
                GL.AwardedLoot:deleteWinner(AwardEntry.checksum, false, false);
            end

            self:disarm();
        end
    end);

    GL:message(("[E2E] %s asked you to roll, Gargul clicks MS when the roll window shows"):format(leaderFqn));
    GL:interval(.5, HELPER_TIMER_ID, function ()
        self:tryRoll();
    end);
end

---@return nil
function Helper:tryRoll()
    self.attempts = self.attempts + 1;

    local RollerUI = GL.RollerUI;
    local Button = GL.RollOff.inProgress
        and RollerUI.Window and RollerUI.Window:IsShown()
        and RollerUI.RollButtons and RollerUI.RollButtons[1];

    if (not Button) then
        if (self.attempts >= HELPER_MAX_ATTEMPTS) then
            self:report("error", "no roll window showed up");
            self:disarm();
        end

        return;
    end

    GL:cancelTimer(HELPER_TIMER_ID);

    -- Roll buttons of unusable items only enable after hovering
    if (not Button:IsEnabled()) then
        local onEnter = Button:GetScript("OnEnter");
        if (onEnter) then
            onEnter(Button);
        end
    end

    Button:Click();
    self.rolled = true;
    self:report("rolled", Button:GetText());
end

---@return nil
function Helper:disarm()
    GL:cancelTimer(HELPER_TIMER_ID);
    GL.Events:unregister(HELPER_LISTENER_ID);

    if (self.SavedSettings) then
        for key, value in pairs(self.SavedSettings) do
            GL.Settings:set(key, value, true);
        end
        self.SavedSettings = nil;
    end

    self.leaderFqn = nil;
end

---@param sender string
---@param data string
---@return nil
function Helper:onCommand(sender, data)
    local senderFqn = fqn(sender);
    if (not Group.active or not GL:playerNamesMatch(Group.leaderFqn, senderFqn)) then
        return;
    end

    local command = strmatch(data, "^(%S+)");
    if (command == "roll") then
        self:arm(senderFqn);
    elseif (command == "done" and self.leaderFqn) then
        self:disarm();
    end
end

WhisperTransport.ControlHandlers.E2E = function (...) Helper:onCommand(...); end;
WhisperTransport.ControlHandlers.E2ER = function (...) E2E:onReport(...); end;

return E2E;
