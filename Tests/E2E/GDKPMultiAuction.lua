---@type GL
local _, GL = ...;
local L = Gargul_L;

--- End-to-End Test for GDKP MultiAuction: creates a session, opens MultiAuction, fills items, runs version check, final calls an auction, then terminates.
--- Run with: /run Gargul.Tests.E2E.GDKPMultiAuction:start()
--- Stop with: /run Gargul.Tests.E2E.GDKPMultiAuction:stop()

assert(GL.Tests.E2E and GL.Tests.E2E.Base and type(GL.Tests.E2E.Base.startWith) == "function", "GL.Tests.E2E.Base missing (TOC: Tests/E2E/Base.lua before this file)");

---@class GDKPMultiAuction : E2EBase
local E2E = {
    scenarioName = "GDKPMultiAuction",
    isRunning = false,
    runnerStep = 0,
    sessionName = nil,
    sessionID = nil,
    retryCount = 0,

    ---@type number|nil The auction step 12 gave a final call
    finalCallAuctionID = nil,

    ---@type number|nil Cap the number of auctioned items, defaults to 2 over the whisper transport
    maxItems = nil,
};
setmetatable(E2E, { __index = GL.Tests.E2E.Base });
GL.Tests.E2E.GDKPMultiAuction = E2E; ---@type GDKPMultiAuction

local MAX_RETRIES = {
    step10 = 15,   -- Start button (30s)
    step11 = 30,   -- Wait for MultiAuction client (60s)
    step13 = 10,   -- Restarted countdown bar (5s)
    step15 = 20,   -- Confirm dialog (10s)
    step16 = 10,   -- Verify termination (10s)
};

local FINAL_CALL_SECONDS = 60;

local E2E_STEPS = {
    { title = "Open GDKP Overview", fn = "step1_OpenGDKPOverview", },
    { title = "Open Create Session", fn = "step2_OpenCreateSession", },
    { title = "Fill Session Details", fn = "step3_FillSessionDetails", },
    { title = "Create Session", fn = "step4_CreateSession", },
    { title = "Close GDKP Windows", fn = "step5_CloseGDKPWindows", },
    { title = "Open MultiAuction", fn = "step6_OpenMultiAuction", },
    { title = "Fill Items from Inventory", fn = "step7_FillItems", },
    { title = "Select Items", fn = "step8_SelectItems", },
    { title = "Click Next", fn = "step9_ClickNext", },
    { title = "Click Start in Version Check", fn = "step10_ClickStartInVersionCheck", },
    { title = "Wait for MultiAuction Client", fn = "step11_WaitForMultiAuctionClient", },
    { title = "Final Call an Auction", fn = "step12_FinalCallAuction", },
    { title = "Verify Countdown Bar Restarted", fn = "step13_VerifyCountdownBarRestarted", },
    { title = "Click Terminate", fn = "step14_ClickTerminate", },
    { title = "Confirm Terminate", fn = "step15_ClickYesOnConfirmation", },
    { title = "Verify Termination", fn = "step16_VerifyTermination", },
    { title = "Close Windows", fn = "step17_CloseWindows", },
};

--- Whispers carry about one line per second, so keep the auction small when other testers are reached that way
---
---@return number|nil
function E2E:itemLimit()
    if (self.maxItems) then
        return self.maxItems;
    end

    local CommTransport = GL.Tests.Fakes.CommTransport;
    if (CommTransport and CommTransport.installed and CommTransport.Remote) then
        return 2;
    end

    return nil;
end

---@return table Array of step title strings (used when Launcher opens Runner for queue).
function E2E:getStepTitles()
    local t = {};
    for _, s in ipairs(E2E_STEPS) do
        tinsert(t, s.title);
    end
    return t;
end

---@return nil
function E2E:stop()
    self:resetRunnerState();
    self.finalCallAuctionID = nil;

    if (self.sessionID) then
        local sessionID = self.sessionID;
        GL.GDKP.Session:delete(sessionID);
        self:log("Session soft-deleted");
        GL:after(2, "E2E.GDKPMultiAuction.PermanentDelete", function ()
            GL.DB:set("GDKP.Ledger." .. sessionID, nil);
            self:log("Session permanently deleted");
        end);
        self.sessionID = nil;
    end

    GL.Interface.GDKP.Overview:close();
    GL.Interface.GDKP.CreateSession:close();
    GL.Interface.GDKP.MultiAuction.Auctioneer:close();
    GL.Interface.GDKP.MultiAuction.FillFromInventory:close();
    GL.Interface.GroupVersionCheck:close();
    GL.Interface.GDKP.MultiAuction.Client:close();

    self:log("Stopped and cleaned up");
end

---@param skipRunnerOpen boolean|nil If true, Runner was already opened by Launcher; only set active scenario and run.
---@return nil
function E2E:start(skipRunnerOpen)
    self.retryCount = 0;
    self.sessionName = ("E2E Test %s"):format(date("%H:%M:%S"));
    self.steps = E2E_STEPS;

    if (skipRunnerOpen) then
        if (self.isRunning) then
            self:log(("Test already running. Use /run Gargul.Tests.E2E.%s:stop() to stop it first."):format(self.scenarioName or "E2E"));
            return;
        end
        self.isRunning = true;
        self.runnerStep = 0;
        GL.Interface.Tests.Runner:setActiveScenario(self.scenarioName);
        self:log("========== Starting Visual E2E Test ==========");
        self:runStep(1);
        return;
    end

    local titles = {};
    for _, step in ipairs(E2E_STEPS) do
        tinsert(titles, step.title);
    end
    self:startWith("E2E Tests", { { name = "GDKPMultiAuction", steps = titles, } });
    self:runStep(1);
end

--- Step 1: Open GDKP Overview
---@return nil
function E2E:step1_OpenGDKPOverview()
    if (not self.isRunning) then return; end

    self:log("Step 1: Opening GDKP Overview...");

    GL.Interface.GDKP.Overview:open();

    local Window = GL.Interface.GDKP.Overview.Window;
    if (not Window or not Window:IsShown()) then
        self:error("Failed to open GDKP Overview");
        return;
    end

    self:success("GDKP Overview opened");
    self:next();
end

--- Step 2: Open Create Session
---@return nil
function E2E:step2_OpenCreateSession()
    if (not self.isRunning) then return; end

    self:log("Step 2: Opening Create Session...");

    GL.Interface.GDKP.CreateSession:open();

    local CreateSession = GL.Interface.GDKP.CreateSession;
    local Window = CreateSession.Window;
    if (not Window) then
        self:error("Create Session window not found");
        return;
    end

    if (not Window:IsShown()) then
        self:error("Create Session window did not open (Overview must be visible)");
        return;
    end

    self:success("Create Session opened");
    self:next();
end

--- Step 3: Fill Session Details
---@return nil
function E2E:step3_FillSessionDetails()
    if (not self.isRunning) then return; end

    self:log("Step 3: Filling session details...");

    local CreateSession = GL.Interface.GDKP.CreateSession;
    local Window = CreateSession.Window;
    if (not Window) then
        self:error("Create Session window not found");
        return;
    end

    if (not CreateSession.Name or not CreateSession.ManagementCut or not CreateSession.Type or not CreateSession.Switch) then
        self:error("Create Session form widgets not found (Name, ManagementCut, Type, Switch)");
        return;
    end

    CreateSession.Name:text(self.sessionName);
    self:log("  - Name: " .. self.sessionName);
    CreateSession.ManagementCut:text("10");
    self:log("  - Management cut: 10%");
    CreateSession.Type:value("multi");
    self:log("  - Type: Multi-Auction");
    CreateSession.Switch:checked(true);
    self:log("  - Auto-switch: Yes");

    self:success("Session details filled");
    self:next();
end

--- Step 4: Create Session
---@return nil
function E2E:step4_CreateSession()
    if (not self.isRunning) then return; end

    self:log("Step 4: Creating session...");

    local createdSessionID = nil;
    GL.Events:register("E2E.GDKPMultiAuction.Step4", "GL.GDKP_SESSION_CREATED", function (_, Instance)
        createdSessionID = Instance and Instance.ID;
        GL.Events:unregister("E2E.GDKPMultiAuction.Step4");
    end);

    local CreateSession = GL.Interface.GDKP.CreateSession;
    local Window = CreateSession.Window;
    if (not Window or not CreateSession.SaveButton) then
        self:error("Create Session window or SaveButton not found");
        return;
    end

    CreateSession.SaveButton:Click();

    GL:after(.1, "E2E.GDKPMultiAuction.Step4Verify", function ()
        if (not self.isRunning) then return; end

        if (not createdSessionID) then
            self:error("Failed to create session: GL.GDKP_SESSION_CREATED was not fired");
            return;
        end

        local activeSessionID = GL.GDKP.Session:activeSessionID();
        if (activeSessionID ~= createdSessionID) then
            self:error(("Session ID mismatch: created '%s', active is '%s'"):format(tostring(createdSessionID), tostring(activeSessionID)));
            return;
        end

        self.sessionID = activeSessionID;
        self:success("Session created: " .. activeSessionID);
        self:next();
    end);
end

--- Step 5: Close GDKP Windows
---@return nil
function E2E:step5_CloseGDKPWindows()
    if (not self.isRunning) then return; end

    self:log("Step 5: Closing GDKP windows...");

    GL.Interface.GDKP.Overview:close();
    GL.Interface.GDKP.CreateSession:close();

    if (GL.Interface.GDKP.Overview.isVisible) then
        self:error("GDKP Overview remained visible after close");
        return;
    end

    if (GL.Interface.GDKP.CreateSession.isVisible) then
        self:error("Create Session remained visible after close");
        return;
    end

    self:success("GDKP windows closed");
    self:next(0);
end

--- Step 6: Open MultiAuction
---@return nil
function E2E:step6_OpenMultiAuction()
    if (not self.isRunning) then return; end

    self:log("Step 6: Opening MultiAuction (/gl ma)...");

    GL.Interface.GDKP.MultiAuction.Auctioneer:close();

    GL:after(.1, "E2E.GDKPMultiAuction.OpenMA", function ()
        GL.Interface.GDKP.MultiAuction.Auctioneer:open();

        if (not GL.Interface.GDKP.MultiAuction.Auctioneer:isShown()) then
            self:error("Failed to open MultiAuction");
            return;
        end

        self:success("MultiAuction opened");
        self:next();
    end);
end

--- Step 7: Fill Items from Inventory
---@return nil
function E2E:step7_FillItems()
    if (not self.isRunning) then return; end

    self:log("Step 7: Filling items from inventory...");

    local Auctioneer = GL.GDKP.MultiAuction.Auctioneer;
    if (not Auctioneer or not Auctioneer.fillFromInventory) then
        self:error("MultiAuction Auctioneer or fillFromInventory not found");
        return;
    end

    Auctioneer:fillFromInventory(0, 0, true, true, true);

    -- Items load and get sorted in on the next frames
    GL:after(1, "E2E.GDKPMultiAuction.Filled", function ()
        if (not self.isRunning) then return; end

        local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;
        Setup:filterAndSort();

        local itemCount = #Setup.Items;
        self:success(("Filled %d items from inventory"):format(itemCount));

        if (itemCount == 0) then
            self:log("WARNING: No items found in inventory to auction - test may fail");
        end

        self:next();
    end);
end

--- Step 8: Select Items
---@return nil
function E2E:step8_SelectItems()
    if (not self.isRunning) then return; end

    self:log("Step 8: Selecting items...");

    local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;
    local SelectAll = Setup.SelectAll;
    if (not SelectAll) then
        self:error("SelectAll checkbox not found");
        return;
    end

    if (SelectAll:isChecked()) then
        SelectAll:Click();
    end
    SelectAll:Click();

    local limit = self:itemLimit();
    local selected = 0;
    for _, Entry in ipairs(Setup.Visible) do
        if (Entry.selected) then
            if (limit and selected >= limit) then
                Setup:select(Entry, false);
            else
                selected = selected + 1;
            end
        end
    end

    if (limit) then
        self:success(("Selected %d items (whisper transport, capped at %d)"):format(selected, limit));
    else
        self:success(("Selected all %d items"):format(selected));
    end

    self:next();
end

--- Step 9: Click Next Button (Opens Version Check)
---@return nil
function E2E:step9_ClickNext()
    if (not self.isRunning) then return; end

    self:log("Step 9: Clicking Next button...");

    local nextButton = GL.Interface.GDKP.MultiAuction.Auctioneer.NextButton;

    if (nextButton and nextButton:IsShown()) then
        nextButton:Click();
        self:success("Clicked Next button - Version Check should open");
        self:log("Waiting for version check to complete...");
        self:next(5);
    else
        self:error("Next button not found");
    end
end

--- Step 10: Auto-click Start in Version Check
---@return nil
function E2E:step10_ClickStartInVersionCheck()
    if (not self.isRunning) then return; end

    self.retryCount = (self.retryCount or 0) + 1;
    self:log("Step 10: Auto-clicking Start in Version Check... (attempt " .. self.retryCount .. ")");

    local startButton = nil;
    for _, button in pairs(GL.Interface.GroupVersionCheck.ActionButtons or {}) do
        if (button and button:getText() == L["Start"]) then
            startButton = button;
            break;
        end
    end

    if (startButton) then
        self.retryCount = 0;
        startButton:Click();
        self:success("Clicked Start button");
        self:next();
    elseif (self.retryCount >= MAX_RETRIES.step10) then
        self:error(("Start button not found after %d attempts"):format(MAX_RETRIES.step10));
    else
        self:log("Start button not found yet, waiting...");
        self:retry(2);
    end
end

--- Step 11: Wait for MultiAuction Client
---@return nil
function E2E:step11_WaitForMultiAuctionClient()
    if (not self.isRunning) then return; end

    self.retryCount = (self.retryCount or 0) + 1;
    self:log("Step 11: Checking if MultiAuction client is visible... (attempt " .. self.retryCount .. ")");

    if (GL.GDKP.MultiAuction.Auctioneer:hasRunningAuctions()) then
        self.retryCount = 0;
        self:success("MultiAuction client is running");
        self:next(3);
    elseif (self.retryCount >= MAX_RETRIES.step11) then
        self:error(("MultiAuction client did not start after %d attempts"):format(MAX_RETRIES.step11));
    else
        self:log("MultiAuction not started yet, waiting...");
        self:retry(2);
    end
end

--- The bid window row showing the given auction, nil when it's scrolled out of view
---
---@param auctionID number
---@return table|nil
local function rowFor(auctionID)
    local List = GL.Interface.GDKP.MultiAuction.Client.List;

    for _, Row in ipairs(List and List.Rows or {}) do
        if (Row:IsShown() and Row.Item and Row.Item.auctionID == auctionID) then
            return Row;
        end
    end
end

--- Step 12: A final call changes an auction's end, its row has to restart the countdown bar
---@return nil
function E2E:step12_FinalCallAuction()
    if (not self.isRunning) then return; end

    self:log("Step 12: Giving an auction a final call...");

    local ClientInterface = GL.Interface.GDKP.MultiAuction.Client;
    ClientInterface:refresh(true);

    local Auction;
    for _, Row in ipairs(ClientInterface.List and ClientInterface.List.Rows or {}) do
        if (Row:IsShown() and Row.Item and (tonumber(Row.Item.endsAt) or 0) > 0) then
            Auction = Row.Item;
            break;
        end
    end

    if (not Auction) then
        self:error("No running auction in view of the bid window");
        return;
    end

    self.finalCallAuctionID = Auction.auctionID;
    GL.GDKP.MultiAuction.Auctioneer:finalCall(Auction.auctionID, FINAL_CALL_SECONDS);
    ClientInterface:refresh();

    self:success(("Final call given to %s"):format(Auction.link or Auction.auctionID));
    self:next(0);
end

--- Step 13: The row should count down from the final call now
---@return nil
function E2E:step13_VerifyCountdownBarRestarted()
    if (not self.isRunning) then return; end

    self.retryCount = (self.retryCount or 0) + 1;
    self:log("Step 13: Checking the countdown bar... (attempt " .. self.retryCount .. ")");

    local Row = rowFor(self.finalCallAuctionID);
    local remaining = Row and Row.Bar:remaining() or 0;

    if (remaining > FINAL_CALL_SECONDS - 10 and remaining <= FINAL_CALL_SECONDS + 1) then
        self.retryCount = 0;
        self.finalCallAuctionID = nil;
        self:success(("Countdown bar restarted, %d seconds left"):format(remaining));
        self:next();
    elseif (self.retryCount >= MAX_RETRIES.step13) then
        self:error(("Countdown bar did not restart after %d attempts (%.1f seconds left)"):format(MAX_RETRIES.step13, remaining));
    else
        self:retry(.5);
    end
end

--- Step 14: Click Terminate Button
---@return nil
function E2E:step14_ClickTerminate()
    if (not self.isRunning) then return; end

    self:log("Step 14: Clicking Terminate button...");

    local terminateButton = GL.Interface.GDKP.MultiAuction.Client.TerminateButton;

    if (terminateButton and terminateButton:IsVisible()) then
        terminateButton:Click();
        self:success("Clicked Terminate button - waiting for confirmation dialog...");
        self:next();
    else
        self:error("Terminate button not found");
    end
end

--- Step 15: Click Yes on Confirmation
---@return nil
function E2E:step15_ClickYesOnConfirmation()
    if (not self.isRunning) then return; end

    self.retryCount = (self.retryCount or 0) + 1;
    self:log("Step 15: Looking for the confirmation dialog... (attempt " .. self.retryCount .. ")");

    local Dialog = GL.Interface.Dialogs.PopupDialog.Current;
    local question = Dialog and Dialog.Question and Dialog.Question:GetText() or "";

    if (Dialog and Dialog:IsShown() and question == L["Remove all bids and close all auctions?"]) then
        self.retryCount = 0;
        Dialog.Yes:Click();
        self:success("Confirmed termination");
        self:next(.5);
    elseif (self.retryCount >= MAX_RETRIES.step15) then
        self:error(("Confirmation dialog did not appear after %d attempts (last question: '%s')"):format(MAX_RETRIES.step15, strsub(question, 1, 80)));
    else
        self:log("Confirmation dialog not visible yet, waiting...");
        self:retry(.5);
    end
end

--- Step 16: Verify Termination Completed
---@return nil
function E2E:step16_VerifyTermination()
    if (not self.isRunning) then return; end

    self.retryCount = (self.retryCount or 0) + 1;
    self:log("Step 16: Verifying auction terminated... (attempt " .. self.retryCount .. ")");

    if (not GL.GDKP.MultiAuction.Auctioneer:hasRunningAuctions()) then
        self.retryCount = 0;
        self:success("MultiAuction successfully terminated");
        self:next();
    elseif (self.retryCount >= MAX_RETRIES.step16) then
        self:error(("Auction did not terminate after %d attempts"):format(MAX_RETRIES.step16));
    else
        self:log("Auction still running, waiting...");
        self:retry(1);
    end
end

--- Step 17: Close Windows
---@return nil
function E2E:step17_CloseWindows()
    if (not self.isRunning) then return; end

    self:log("Step 17: Closing MultiAuction windows...");

    GL.Interface.GDKP.MultiAuction.Auctioneer:close();
    GL.Interface.GDKP.MultiAuction.Client:close();

    if (GL.Interface.GDKP.MultiAuction.Auctioneer:isShown()) then
        self:error("MultiAuction Auctioneer window remained visible after close");
        return;
    end

    if (GL.Interface.GDKP.MultiAuction.Client:isShown()) then
        self:error("MultiAuction Client window remained visible after close");
        return;
    end

    self:success("MultiAuction windows closed");
    self:log("========== E2E Test Complete ==========");
    self:next();
end

return E2E;
