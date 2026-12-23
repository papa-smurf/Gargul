---@type GL
local _, GL = ...;

--- RollOff E2E: Softres.it bad luck protection. Players can roll with an item's bonus (BR), the shared pool (BR S)
--- or both combined (BR+). Imports generated Softres seeds built from items in your bags, then rolls and awards
--- through the real UI.
--- Run with: /run Gargul.Tests.E2E.RollOffSoftresBonus:start()
--- Stop with: /run Gargul.Tests.E2E.RollOffSoftresBonus:stop()

assert(GL.Tests.E2E and GL.Tests.E2E.RollOffBase, "GL.Tests.E2E.RollOffBase missing (TOC: Tests/E2E/RollOffBase.lua before this file)");

local RollOffBase = GL.Tests.E2E.RollOffBase;

--- Bag item 1-4 are reserved, item 5 is not. Every seed has a shared pool of 5
local ITEM_BONUS = { [1] = 20, [2] = 0, [4] = 12, [5] = 30, };
local SHARED_BONUS = 5;

--- Seeds: "blp" reserved only, consumed on win / "use" reserved only, consumed on use /
--- "open" not reserved only (no item bonuses) / "legacy" an export from before bonusrolls_reserved_only
local SEEDS = {
    blp = { reservedOnly = true, consumedOnUse = false, itemBonuses = true, },
    use = { reservedOnly = true, consumedOnUse = true, itemBonuses = true, },
    open = { reservedOnly = false, consumedOnUse = false, itemBonuses = false, },
    legacy = { consumedOnUse = false, itemBonuses = false, },
};

--- Bad luck protection settings, every case starts from these defaults
local DEFAULT_SETTINGS = {
    ["SoftRes.BadLuckProtection.importBonusRolls"] = true,
    ["SoftRes.BadLuckProtection.allowCombined"] = true,
    ["SoftRes.BadLuckProtection.allowUnreserved"] = true,
};

--- Buttons are keyed by their suffix: "" = BR, " S" = BR S, "+" = BR+
local ITEM_1 = { [""] = "21-120", [" S"] = "6-105", ["+"] = "26-125", };
local ITEM_4 = { [""] = "13-112", [" S"] = "6-105", ["+"] = "18-117", };

--- seed: import a fresh seed first, settings: overrides of DEFAULT_SETTINGS (applied before the import)
--- item: bag item index to roll on, buttons: the expected boosted roll buttons and their ranges ({} = none)
--- roll: the button suffix to roll with, award: award the item after rolling
--- after: bag item index => the buttons it should offer after this case, removed: the player has no boosted rolls left
--- noBonusRolls: the import shouldn't create boosted rolls at all
local CASES = {
    { title = "Item bonus, shared pool and combined buttons", seed = "blp", item = 1, buttons = ITEM_1, roll = "", award = true,
      after = { [1] = { [""] = "6-105", }, [4] = ITEM_4, }, },
    { title = "Winning with the shared pool keeps bonuses on other items", item = 3, buttons = { [""] = "6-105", }, roll = "", award = true,
      after = { [4] = { [""] = "13-112", }, [3] = {}, }, },
    { title = "No item bonus and no shared pool left", item = 3, buttons = {}, },
    { title = "Item bonus of 0 is no bonus", item = 2, buttons = {}, },
    { title = "Reserved only: unreserved item gets nothing", item = 5, buttons = {}, },
    { title = "Last bonus removes the player", item = 4, buttons = { [""] = "13-112", }, roll = "", award = true, removed = true, },
    { title = "Winning with the shared pool also uses up the item's own bonus", seed = "blp", item = 4, buttons = ITEM_4, roll = " S", award = true,
      after = { [4] = {}, [1] = { [""] = "21-120", }, }, },
    { title = "Consumed on use: combined roll spends both", seed = "use", item = 1, buttons = ITEM_1, roll = "+",
      after = { [1] = {}, [4] = { [""] = "13-112", }, [3] = {}, }, },
    { title = "Setting: no combined button", seed = "blp", settings = { ["SoftRes.BadLuckProtection.allowCombined"] = false, }, item = 1,
      buttons = { [""] = "21-120", [" S"] = "6-105", }, },
    { title = "Not reserved only: shared pool on an unreserved item", seed = "open", item = 5, buttons = { [""] = "6-105", }, },
    { title = "Setting: no bonus on unreserved items", settings = { ["SoftRes.BadLuckProtection.allowUnreserved"] = false, }, item = 5, buttons = {}, },
    { title = "Legacy export: shared pool on reserved items only", seed = "legacy", item = 5, buttons = {},
      after = { [2] = { [""] = "6-105", }, }, },
    { title = "Setting: don't import bad luck protection", seed = "blp", settings = { ["SoftRes.BadLuckProtection.importBonusRolls"] = false, },
      noBonusRolls = true, item = 1, buttons = {}, },
};

local STEPS = {
    { title = "Check prerequisites", fn = "stepSetup", },
};

for index, Case in ipairs(CASES) do
    local prefix = ("%d. %s: "):format(index, Case.title);

    tinsert(STEPS, { title = prefix .. "start roll", fn = "stepCaseStart", case = index, });
    tinsert(STEPS, { title = prefix .. "click Start", fn = "stepCaseClickStart", case = index, });
    tinsert(STEPS, { title = prefix .. "check BR buttons", fn = "stepCaseAssertButtons", case = index, });

    if (Case.roll) then
        tinsert(STEPS, { title = prefix .. "roll", fn = "stepCaseRollBR", case = index, });
        tinsert(STEPS, { title = prefix .. "assert BR roll", fn = "stepCaseAssertRoll", case = index, });
    end

    if (Case.award) then
        tinsert(STEPS, { title = prefix .. "click Stop", fn = "stepClickStop", case = index, });
        tinsert(STEPS, { title = prefix .. "assert stopped", fn = "stepAssertStopped", case = index, });
        tinsert(STEPS, { title = prefix .. "select row", fn = "stepSelectRow", case = index, });
        tinsert(STEPS, { title = prefix .. "click Award", fn = "stepClickAward", case = index, });
        tinsert(STEPS, { title = prefix .. "click Yes in award dialog", fn = "stepConfirmAward", case = index, });
        tinsert(STEPS, { title = prefix .. "assert BR award", fn = "stepCaseAssertAwarded", case = index, });
    end

    tinsert(STEPS, { title = prefix .. "check remaining bonuses", fn = "stepCaseAssertState", case = index, });
end

tinsert(STEPS, { title = "Clean up", fn = "stepCleanup", });

--- Settings the Softres import or this test changes, restored in stop()
local SAVED_SETTINGS = {
    "BoostedRolls.enabled",
    "BoostedRolls.automaticallyShareData",
    "BoostedRolls.reserveThreshold",
    "BoostedRolls.defaultPoints",
    "BoostedRolls.system",
    "SoftRes.fixPlayerNames",
};
for key in pairs(DEFAULT_SETTINGS) do
    tinsert(SAVED_SETTINGS, key);
end

---@class RollOffSoftresBonus : RollOffBase
local E2E = {
    scenarioName = "RollOffSoftresBonus",
    itemsNeeded = 5,
    timer = 30,
    seedCounter = 0,
    STEPS = STEPS,
};

setmetatable(E2E, { __index = RollOffBase });
GL.Tests.E2E.RollOffSoftresBonus = E2E; ---@type RollOffSoftresBonus

local ML = GL.MasterLooterUI;

--- The identifier rolls are classified with
---@return string
local function identifier()
    return GL.Settings:get("BoostedRolls.identifier", "BR");
end

--- The identifier on the roll buttons, the roll start message only carries three characters
---@return string
local function buttonIdentifier()
    return strsub(identifier(), 1, 3);
end

---@param range string e.g. "21-120"
---@return number, number
local function splitRange(range)
    local low, high = strmatch(range, "^(%d+)%-(%d+)$");

    return tonumber(low), tonumber(high);
end

--- Describe a suffix => range map for error messages
---@param Buttons table
---@return string
local function describe(Buttons)
    local Parts = {};
    for suffix, range in pairs(Buttons) do
        tinsert(Parts, ("%s%s %s"):format(buttonIdentifier(), suffix, range));
    end
    table.sort(Parts);

    return GL:empty(Parts) and "none" or table.concat(Parts, ", ");
end

---@param a table
---@param b table
---@return boolean
local function sameButtons(a, b)
    for suffix, range in pairs(a) do
        if (b[suffix] ~= range) then
            return false;
        end
    end

    for suffix in pairs(b) do
        if (a[suffix] == nil) then
            return false;
        end
    end

    return true;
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

--- Build a Softres.it Gargul export string for the given seed
---@param seed string
---@return string
function E2E:buildSeed(seed)
    local Seed = SEEDS[seed];
    self.seedCounter = self.seedCounter + 1;
    local id = ("e2e-%d-%d"):format(GetServerTime(), self.seedCounter);

    local Items = {};
    for index = 1, 4 do
        tinsert(Items, { id = self:itemID(index), });
    end

    local BonusRoll = { name = GL.User.name, bonus = SHARED_BONUS, };
    if (Seed.itemBonuses) then
        BonusRoll.perItemBonus = {};
        for index, bonus in pairs(ITEM_BONUS) do
            BonusRoll.perItemBonus[tostring(self:itemID(index))] = bonus;
        end
    end

    local json = GL.JSON:encode({
        metadata = {
            id = id,
            url = "https://softres.it/raid/" .. id,
            discordUrl = "",
            createdAt = GetServerTime(),
            updatedAt = GetServerTime(),
            raidStartsAt = 0,
            hidden = true,
            bonusrolls_consumed_on_use = Seed.consumedOnUse,
            bonusrolls_reserved_only = Seed.reservedOnly,
        },
        softreserves = {
            -- A different PlusOne value would open the "replace PlusOnes" dialog
            { name = GL.User.name, class = "warrior", note = "E2E", plusOnes = GL.PlusOnes:getPlusOnes(GL.User.name) or 0, items = Items, },
        },
        hardreserves = {},
        bonusrolls = { BonusRoll, },
    });

    local LibDeflate = LibStub:GetLibrary("LibDeflate");

    return GL.Base64.encode((LibDeflate:CompressZlib(json)));
end

--- Clear Softres and boosted roll data, then import a fresh seed
---@param seed string
---@param noBonusRolls? boolean
---@return boolean
function E2E:importSeed(seed, noBonusRolls)
    GL.SoftRes:clear();
    GL.BoostedRolls:clear(false);

    if (not GL.SoftRes:import(self:buildSeed(seed), false)) then
        self:error(("Softres import of the '%s' seed failed"):format(seed));
        return false;
    end

    if (not GL.SoftRes:itemIDIsReservedByPlayer(self:itemID(1), GL.User.name)) then
        self:error(("The '%s' seed did not reserve items for you"):format(seed));
        return false;
    end

    if (GL.BoostedRolls:importedFromSoftres() == GL:toboolean(noBonusRolls)) then
        self:error(noBonusRolls
            and ("The '%s' seed created boosted rolls, expected none"):format(seed)
            or ("The '%s' seed did not create boosted rolls for you"):format(seed)
        );
        return false;
    end

    -- The roll ranges below assume the default system: /rnd (points - 99)-points
    GL.Settings:set("BoostedRolls.system", GL.Data.Constants.BoostedRollSystems.INCREASED_BOTH, true);

    self:log(("Imported the '%s' seed"):format(seed));
    return true;
end

--- Forget the previous roll so the next one doesn't trigger the "not awarded" reminder
---@return nil
function E2E:resetRoll()
    if (ML.Reminder) then
        ML.Reminder:Hide();
    end

    if (GL.RollOff.inProgress) then
        GL.RollOff:stop();
    end

    GL.RollOff:reset();
    GL.RollOff.CurrentRollOff.Rolls = {};
    GL.RollerUI:hide();

    if (ML.Window) then
        ML:reset();
        ML:close();
    end

    ML:closeReopenMasterLooterUIButton();
end

--- The boosted roll buttons in the RollerUI, by suffix
---@return table<string, Button>
function E2E:boostedRollButtons()
    local Buttons = {};

    for _, Button in ipairs(GL.RollerUI.RollButtons or {}) do
        for _, suffix in pairs({ "", " S", "+", }) do
            if (Button:GetText() == buttonIdentifier() .. suffix) then
                Buttons[suffix] = Button;
            end
        end
    end

    return Buttons;
end

--- The buttons the player's bad luck protection offers for an item right now, by suffix
---@param index number Bag item index
---@return table<string, string>
function E2E:expectedButtonsFor(index)
    local Buttons = {};

    for _, Option in ipairs(GL.BoostedRolls:softresRollOptions(GL.User.fqn, self:itemID(index))) do
        Buttons[Option.suffix] = ("%d-%d"):format(
            GL.BoostedRolls:minBoostedRoll(Option.points),
            GL.BoostedRolls:maxBoostedRoll(Option.points)
        );
    end

    return Buttons;
end

---@return nil
function E2E:stepSetup()
    if (not self.isRunning) then return; end

    self.seedCounter = 0;
    self.awardsBefore = 0;

    -- Assigned only once complete so a failed snapshot is never restored over the user's data
    local Snapshot = {
        SoftRes = GL:cloneTable(GL.DB.SoftRes or {}),
        BoostedRolls = GL:cloneTable(GL.DB.BoostedRolls or {}),
        PlusOnes = GL:cloneTable(GL.DB.PlusOnes or {}),
        Settings = {},
    };
    for _, key in pairs(SAVED_SETTINGS) do
        Snapshot.Settings[key] = GL.Settings:get(key);
    end
    self.Snapshot = Snapshot;

    GL.Settings:set("SoftRes.fixPlayerNames", true, true);

    RollOffBase.stepSetup(self);
end

--- Apply the case's settings, import its seed (if any) and pass its item to the Master Looter UI
---@return nil
function E2E:stepCaseStart()
    if (not self.isRunning) then return; end

    local Case = self:currentCase();
    self:resetRoll();

    for key, value in pairs(DEFAULT_SETTINGS) do
        local override = (Case.settings or {})[key];
        GL.Settings:set(key, override == nil and value or override, true);
    end

    if (Case.seed and not self:importSeed(Case.seed, Case.noBonusRolls)) then
        return;
    end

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
        local Start = ML.StartButton;
        return ML.ItemBoxHoldsValidItem and Start and Start:IsEnabled();
    end, "Roll started", "Master Looter UI did not accept the item", function ()
        ML.Duration:text(self.timer);
        ML.StartButton:Click();
    end);
end

--- Check which boosted roll buttons are shown and, through their tooltips, their ranges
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

        local Shown = {};
        for suffix, Button in pairs(self:boostedRollButtons()) do
            local onEnter, onLeave = Button:GetScript("OnEnter"), Button:GetScript("OnLeave");
            onEnter(Button);
            local tooltip = _G.GameTooltipTextLeft1 and _G.GameTooltipTextLeft1:GetText() or "";
            if (onLeave) then
                onLeave(Button);
            end

            local low, high = strmatch(tooltip, "(%d+)%-(%d+)");
            Shown[suffix] = ("%s-%s"):format(tostring(low), tostring(high));
        end

        if (not sameButtons(Shown, Case.buttons)) then
            error(("Buttons shown: %s, expected: %s"):format(describe(Shown), describe(Case.buttons)));
        end

        return true;
    end, ("Buttons: %s"):format(describe(Case.buttons)), "RollerUI did not appear");
end

---@return nil
function E2E:stepCaseRollBR()
    if (not self.isRunning) then return; end

    local Case = self:currentCase();
    local Button = self:boostedRollButtons()[Case.roll];
    if (not Button) then
        self:error(("%s%s button not found"):format(buttonIdentifier(), Case.roll));
        return;
    end

    -- Buttons are disabled for unusable items, hovering enables them
    if (not Button:IsEnabled()) then
        Button:GetScript("OnEnter")(Button);
    end

    Button:Click();
    self.expectedRolls = self.expectedRolls + 1;

    self:success(("%s%s clicked"):format(buttonIdentifier(), Case.roll));
    self:next();
end

--- The roll shows up in the Master Looter UI as a boosted roll within the button's range
---@return nil
function E2E:stepCaseAssertRoll()
    local Case = self:currentCase();
    local low, high = splitRange(Case.buttons[Case.roll]);

    self:poll(15, .5, function ()
        local Entries = ML.RollList and ML.RollList.Items or {};
        if (#Entries ~= self.expectedRolls or #GL.RollOff.CurrentRollOff.Rolls ~= self.expectedRolls) then
            return false;
        end

        local Roll = GL.RollOff.CurrentRollOff.Rolls[1];
        if (not GL:iEquals(Roll.classification, identifier())
            or Roll.min ~= low or Roll.max ~= high
        ) then
            error(("Unexpected roll: %s %s-%s, expected a %s roll of %d-%d"):format(
                tostring(Roll.classification), tostring(Roll.min), tostring(Roll.max), identifier(), low, high
            ));
        end

        return true;
    end, ("%s roll tracked"):format(identifier()), "BR roll did not show up");
end

---@return nil
function E2E:stepCaseAssertAwarded()
    self:poll(10, .5, function ()
        local Entry = self.Awards[self.awardsBefore + 1];
        if (not Entry) then
            return false;
        end

        if (#self.Awards ~= self.awardsBefore + 1) then
            error("More than one award was recorded");
        end

        if (not GL:iEquals(Entry.winningRollType, identifier())) then
            error(("Winning roll type is %s, expected %s"):format(tostring(Entry.winningRollType), identifier()));
        end

        return true;
    end, ("Awarded with a %s roll"):format(identifier()), "Award was not recorded");
end

--- Check which bonuses are left after this case
---@return nil
function E2E:stepCaseAssertState()
    if (not self.isRunning) then return; end

    local Case = self:currentCase();
    self:resetRoll();

    if (Case.removed and GL.BoostedRolls:hasPoints(GL.User.fqn)) then
        self:error("You still have a boosted roll entry, expected it to be removed");
        return;
    end

    for index, Expected in pairs(Case.after or {}) do
        local Actual = self:expectedButtonsFor(index);

        if (not sameButtons(Actual, Expected)) then
            self:error(("Item %d now offers %s, expected %s"):format(index, describe(Actual), describe(Expected)));
            return;
        end
    end

    self:success("Remaining bonuses match");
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

    GL.DB.SoftRes = Snapshot.SoftRes;
    GL.SoftRes.MaterializedData = {
        ClassByPlayerName = {},
        DetailsByPlayerName = {},
        HardReserveDetailsByID = {},
        PlayerNamesByItemID = {},
        ReservedItemIDs = {},
        SoftReservedItemIDs = {},
    };
    GL.SoftRes:materializeData();

    GL.DB.BoostedRolls = Snapshot.BoostedRolls;
    GL.BoostedRolls:materializeData();

    GL.DB.PlusOnes = Snapshot.PlusOnes;
    GL.PlusOnes:materializeData();

    for key, value in pairs(Snapshot.Settings) do
        GL.Settings:set(key, value, true);
    end

    self:log("Restored your Softres, boosted roll and PlusOne data");
end

return E2E;
