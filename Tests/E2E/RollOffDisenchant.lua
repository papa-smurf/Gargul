---@type GL
local _, GL = ...;

--- RollOff E2E: stop a roll, press Disenchant, pick yourself as disenchanter, assert the disenchant award.
--- Run with: /run Gargul.Tests.E2E.RollOffDisenchant:start()
--- Stop with: /run Gargul.Tests.E2E.RollOffDisenchant:stop()

assert(GL.Tests.E2E and GL.Tests.E2E.RollOffBase, "GL.Tests.E2E.RollOffBase missing (TOC: Tests/E2E/RollOffBase.lua before this file)");

---@class RollOffDisenchant : RollOffBase
local E2E = {
    scenarioName = "RollOffDisenchant",
    timer = 30,
    STEPS = {
        { title = "Check prerequisites", fn = "stepSetup", },
        { title = "Forget the disenchanter", fn = "stepForgetDisenchanter", },
        { title = "Open Master Looter UI", fn = "stepOpenMasterLooter", },
        { title = "Insert item", fn = "stepInsertItem", },
        { title = "Assert item accepted", fn = "stepAssertItemAccepted", },
        { title = "Set timer", fn = "stepSetTimer", },
        { title = "Click Start", fn = "stepClickStart", },
        { title = "Assert roll started", fn = "stepAssertStarted", },
        { title = "Assert RollerUI shown", fn = "stepAssertRollerShown", },
        { title = "Click MS", fn = "stepClickRoll", },
        { title = "Assert roll rows", fn = "stepAssertRollRows", },
        { title = "Click Stop", fn = "stepClickStop", },
        { title = "Assert roll stopped", fn = "stepAssertStopped", },
        { title = "Click Disenchant", fn = "stepClickDisenchant", },
        { title = "Assert player selector", fn = "stepAssertPlayerSelector", },
        { title = "Click yourself in the player selector", fn = "stepSelectDisenchanter", },
        { title = "Click Yes to set the disenchanter", fn = "stepConfirmDisenchanter", },
        { title = "Assert disenchant award", fn = "stepAssertDisenchantAward", },
        { title = "Clean up", fn = "stepCleanup", },
    },
};

setmetatable(E2E, { __index = GL.Tests.E2E.RollOffBase });
GL.Tests.E2E.RollOffDisenchant = E2E; ---@type RollOffDisenchant

local ML = GL.MasterLooterUI;

---@return nil
function E2E:stop()
    GL.Tests.E2E.RollOffBase.stop(self);

    -- Put the real disenchanter back without announcing anything
    if (self.hadDisenchanter) then
        GL.PackMule.disenchanter = self.savedDisenchanter;
        self.hadDisenchanter = false;
    end
end

---@return nil
function E2E:stepForgetDisenchanter()
    if (not self.isRunning) then return; end

    self.savedDisenchanter = GL.PackMule.disenchanter;
    self.hadDisenchanter = true;
    GL.PackMule:clearDisenchanter();

    self:success("Disenchanter forgotten for the run");
    self:next();
end

---@return nil
function E2E:stepClickDisenchant()
    if (not self.isRunning) then return; end

    if (not self:clickWidget(ML.DisenchantButton, "Disenchant button")) then return; end

    self:success("Disenchant clicked");
    self:next();
end

---@return Button|nil
local function firstPlayerButton()
    local Grid = GL.Interface.PlayerSelector.Grid;

    for _, Tile in ipairs(Grid and Grid.Tiles or {}) do
        if (Tile.Player and Tile:IsShown()) then
            return Tile;
        end
    end
end

---@return nil
function E2E:stepAssertPlayerSelector()
    self:poll(10, .3, function ()
        local Window = GL.Interface.PlayerSelector.Window;

        return Window and Window:IsShown()
            and firstPlayerButton()
            and not ML.Window:IsShown();
    end, "Player selector shown, Master Looter UI closed", "Player selector did not appear");
end

---@return nil
function E2E:stepSelectDisenchanter()
    if (not self.isRunning) then return; end

    local Button = firstPlayerButton();
    if (not Button) then
        self:error("Player selector button not found");
        return;
    end

    GL.Interface.Dialogs.PopupDialog.Current = nil;
    Button:Click("LeftButton");

    self:success("Player picked");
    self:next();
end

---@return nil
function E2E:stepConfirmDisenchanter()
    self:poll(10, .3, function ()
        local Dialog = GL.Interface.Dialogs.PopupDialog.Current;
        if (not Dialog or not Dialog.Yes or not Dialog:IsShown()) then
            return false;
        end

        local itemID = GL:getItemIDFromLink(self.itemLinks[1]);
        if (not strfind(Dialog.Question:getText(), ("item:%s:"):format(itemID), 1, true)) then
            error("The popup doesn't mention the item that will be disenchanted");
        end

        return true;
    end, "Disenchanter confirmed", "Disenchanter popup did not appear", function ()
        GL.Interface.Dialogs.PopupDialog.Current.Yes:Click();
    end);
end

---@return nil
function E2E:stepAssertDisenchantAward()
    self:poll(10, .5, function ()
        local Entry = self.Awards[1];
        if (not Entry) then
            return false;
        end

        if (#self.Awards ~= 1 or Entry.awardedTo ~= GL.Exporter.disenchantedItemIdentifier) then
            error("Expected exactly one disenchant award");
        end

        if (not GL:playerNamesMatch(GL.PackMule.disenchanter, GL.User.name)
            and not GL:playerNamesMatch(GL.PackMule.disenchanter, GL.User.fqn)
            and not GL:playerNamesMatch(GL:stripRealm(GL.PackMule.disenchanter), GL:stripRealm(GL.User.name))
        ) then
            error("You were not set as disenchanter");
        end

        return true;
    end, "Item disenchanted and you are the disenchanter", "Disenchant award was not recorded");
end

return E2E;
