local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local Settings = GL.Settings; ---@type Settings

---@type Events
local Events = GL.Events;

---@type GDKPSession
local GDKPSession = GL.GDKP.Session;

---@class MailCuts
---@field Current table|nil The mail on its way: player, copper, sessionID, moneyBefore, callback
---@field MailAll table|nil The running "Mail All": Queue, index, Skipped, failures
---@field foreignMails number Other mails and inbox actions the game still has to answer, until foreignMailUntil
---@field foreignInbox boolean One of those was an inbox action, which can get several answers
local MailCuts = {
    _initialized = false,
    isVisible = false,
    sendingMail = false,
    dispatching = false,
    foreignMails = 0,
    foreignInbox = false,
    foreignMailUntil = nil,
    Current = nil,
    MailAll = nil,
    Window = nil,
};

GL.Interface.GDKP.Distribute.MailCuts = MailCuts; ---@type MailCuts

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPMailCuts_Window";
local MAIL_SEND_WAIT_TIMEOUT = 15;
local INBOX_ANSWER_WAIT = 2; -- Seconds without a new answer before an inbox action counts as done
local MAIL_COST = 30; -- Sending a mail costs 30 copper
local MAIL_ALL_INTERVAL = 1.5; -- Pause between mails, sending too fast gets mails rejected
local MAIL_ALL_MAX_FAILURES = 3; -- Failed mails in a row before "Mail All" gives up
local TIMEOUT_TIMER = "GDKP.Distribute.MailCuts.Timeout";
local DISABLE_SEND_TIMER = "GDKP.Distribute.MailCuts.MailDisableTimer";
local MAIL_ALL_TIMER = "GDKP.Distribute.MailCuts.MailAll";

--- Show the cut mailer window when certain events are triggered
---@return nil
function MailCuts:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    -- Era uses MAIL_SHOW/CLOSED; other clients use PLAYER_INTERACTION_MANAGER_FRAME_* (type 17).
    -- Don't register both or the mailer opens twice.
    -- Forever gets both: we don't know which it fires and opening twice is harmless.
    if (not GL.isEra or GL.isForever) then
        Events:register("MailCutsPlayerInteractionShow", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function (_, type)
            if (type == 17) then
                self:openIfCutsToMail();
            end
        end);

        Events:register("MailCutsPlayerInteractionHide", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function (_, type)
            if (type == 17) then
                self:close();
            end
        end);
    end

    if (GL.isEra) then
        Events:register("MailCutsMailShowListener", "MAIL_SHOW", function ()
            self:openIfCutsToMail();
        end);

        Events:register("MailCutsMailClosedListener", "MAIL_CLOSED", function ()
            self:close();
        end);
    end

    Events:register({
        { "MailCutsMailSentListener", "MAIL_SUCCESS", },
        { "MailCutsMailFailedListener", "MAIL_FAILED", },
    }, function (event, itemID)
        self:mailEvent(event, itemID);
    end);

    -- These events don't say which mail they're about, so we need to know about every other mail
    if (type(_G.SendMail) == "function") then
        hooksecurefunc("SendMail", function ()
            self:otherMailSent();
        end);
    end

    -- Taking gold or items from the inbox gets the same answers
    for _, name in ipairs({ "TakeInboxItem", "TakeInboxMoney", "AutoLootMailItem", }) do
        if (type(_G[name]) == "function") then
            hooksecurefunc(name, function ()
                self:otherMailSent(true);
            end);
        end
    end
end

---@return nil
function MailCuts:openIfCutsToMail()
    local Instance = GDKPSession:getActive();

    -- Check if the GDKP session exists and is locked for payout
    if (not Instance or not Instance.lockedAt) then
        return;
    end

    self:open();
end

---@return table
function MailCuts:open()
    self.isVisible = true;

    local Window = self:window();
    Window:SetScale(tonumber(Settings:get("GDKP.overviewScale")) or 1);

    if (self:refreshPlayerCuts()) then
        Window:Show();
    else
        Window:Hide();
    end

    return Window;
end

--- A mail on its way still gets its answer, a running "Mail All" stops
---
---@return nil
function MailCuts:close()
    self.isVisible = false;
    self:stopMailAll();

    if (self.Window) then
        self.Window:Hide();
    end
end

--[[ SEAMS (the test harness replaces these) ]]

--- The frame the window docks to
---
---@return Frame|nil
function MailCuts:host()
    return _G.MailFrame;
end

---@return boolean
function MailCuts:mailboxOpen()
    return GL.mailIsShown;
end

---@return number
function MailCuts:money()
    return GetMoney();
end

--- Hand the mail to the game
---
---@param recipient string
---@param copper number
---@param subject string
---@param body string
---@return boolean, string|nil
function MailCuts:dispatch(recipient, copper, subject, body)
    self.dispatching = true;
    ClearSendMail();
    SetSendMailMoney(copper);
    local success, err = pcall(SendMail, recipient, subject, body);
    self.dispatching = false;

    return success, err;
end

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function MailCuts:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().GDKP;
    local Window = UI.Window("GDKPMailCuts", GLOBAL_NAME):title(L["Mail cuts"]):width(Style.mailWidth);
    self.Window = Window;

    -- Stays put next to the mailbox
    Window:dock(function ()
        return self:host();
    end, true);
    Window:onHidden(function ()
        self.isVisible = false;
        self:stopMailAll();
        UI:hideTooltip();
    end);

    local Body = Window.Body;

    local Header = UI.Card(Body, "vertical"):padding("md", "lg"):gap("xs");
    self.Total = UI.Text(Header):font("bold"):size("xl"):color("accent");
    self.PlayersLeft = UI.Text(Header):size("sm"):color("muted");

    self.PlayerList = UI.List(Body)
        :rowHeight(Style.mailRowHeight)
        :maxRows(Style.mailRows)
        :rowBuilder(function (Row)
            self:buildPlayerRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillPlayerRow(Row, Entry);
        end)
        :rowTooltip(function (Row, Entry)
            if (Entry.History) then
                UI:showTooltip(Row, Entry.History);
            end
        end);

    local Footer = UI.Row(Body):gap("sm");
    self.MailAllButton = UI.Button(Footer):text(L["Mail All"]):variant("primary"):grow():onClick(function ()
        self:mailAllCuts();
    end);

    return Window;
end

---@param Row table
---@return nil
function MailCuts:buildPlayerRow(Row)
    Row.Mail = UI.Button(Row):text(L["Mail"]);
    Row.Mail:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.Mail:onClick(function ()
        local Entry = Row.Item;

        if (not Entry) then
            return;
        end

        if (Entry.Pending) then
            self:confirmPending(Entry.player);
        else
            self:mailSingleCut(Entry.player);
        end
    end);

    Row.Amount = UI.Text(Row):justify("RIGHT");
    Row.Amount:SetPoint("RIGHT", Row.Mail, "LEFT", -8, 0);

    -- Earlier mail attempts or a mail we couldn't confirm, hovering the row lists them
    Row.Chips = UI.Row(Row):gap("xs");
    Row.Chips:SetPoint("RIGHT", Row.Amount, "LEFT", -8, 0);
    Row.History = UI.Chip(Row.Chips):variant("prio"):text(L["History"]);
    Row.Unconfirmed = UI.Chip(Row.Chips):variant("danger"):text(L["Unconfirmed"]);

    Row.Name = UI.Text(Row);
    Row.Name:SetPoint("LEFT", Row, "LEFT", 12, 0);
    Row.Name:SetPoint("RIGHT", Row.Chips, "LEFT", -8, 0);
end

---@param Row table
---@param Entry table
---@return nil
function MailCuts:fillPlayerRow(Row, Entry)
    Row.Name:text(Entry.name);
    Row.Amount:text(GL:copperToMoney(Entry.copper));
    Row.History:shown(Entry.History ~= nil and not Entry.Pending);
    Row.Unconfirmed:shown(Entry.Pending ~= nil);
    Row.Mail:text(Entry.Pending and L["Check"] or L["Mail"]);
    Row.Mail:enabled(not self:isBusy());
end

--- Tooltip lines for earlier mail attempts, nil when there were none
---
---@param Session table
---@param player string
---@return table|nil
function MailCuts:historyLines(Session, player)
    local MailHistory = GL:tableGet(Session, "MailHistory." .. player);

    if (GL:empty(MailHistory)) then
        return;
    end

    table.sort(MailHistory, function (a, b)
        return (a.timestamp or 0) > (b.timestamp or 0);
    end);

    local Lines = { (L["Mail History for |c00967FD2%s"]):format(GL:formatPlayerName(player)), " ", };
    for _, Entry in ipairs(MailHistory) do
        table.insert(Lines, ("%s: %s"):format(date(L["%d-%m %H:%M"], Entry.timestamp), Entry.message));
    end

    return Lines;
end

--- Everyone the active session still owes gold, sorted by name
---
---@return table[]
function MailCuts:owedEntries()
    local Session = GDKPSession:getActive() or {};
    local Members = {};
    for _, Player in pairs(GL.User:groupMembers() or {}) do
        if (Player.fqn) then
            Members[strlower(Player.fqn)] = Player;
        end
    end

    local Entries = {};
    for player in pairs(GL:tableGet(Session, "Pot.Cuts", {})) do
        local outstanding = tonumber(GDKPSession:copperOwedToPlayer(player, Session.ID) or 0);

        if (outstanding and outstanding > 0) then
            local Member = Members[player];
            local class = Member and (Member.classFile or Member.class) or GL.Player:classByName(player, false);
            local inFlight = self.Current and self.Current.player == player;

            table.insert(Entries, {
                player = player,
                name = GL.Interface.GDKP.Overview:playerName(player, class),
                copper = outstanding,
                History = self:historyLines(Session, player),
                Pending = not inFlight and self:pendingMail(Session, player) or nil,
            });
        end
    end

    table.sort(Entries, function (a, b)
        return a.player < b.player;
    end);

    return Entries;
end

---@return boolean Any players left to pay?
function MailCuts:refreshPlayerCuts()
    self:window();

    local Entries = self:owedEntries();
    local total = 0;
    for _, Entry in ipairs(Entries) do
        total = total + Entry.copper;
    end

    self.Total:text(GL:copperToMoney(total));
    self.PlayersLeft:text((L["Players left to pay: %d"]):format(#Entries));
    self.PlayerList:items(Entries);
    self:updateButtons();
    UI:flush();

    return #Entries > 0;
end

--- No clicking while a mail is on its way or "Mail All" runs
---
---@return nil
function MailCuts:updateButtons()
    if (not self.Window) then
        return;
    end

    local enabled = not self:isBusy();
    self.MailAllButton:enabled(enabled);

    for _, Row in ipairs(self.PlayerList.Rows) do
        Row.Mail:enabled(enabled);
    end
end

---@param sending boolean
---@return nil
function MailCuts:setSending(sending)
    self.sendingMail = sending;
    self:updateButtons();
end

---@return boolean
function MailCuts:isBusy()
    return self.sendingMail or self.MailAll ~= nil;
end

--[[ BOOKKEEPING ]]

--- A mail that left before we knew whether it arrived, saved before sending so a reload or crash can't lose it
---
---@param Session table
---@param player string
---@return table|nil { copper, createdAt, reason? }
function MailCuts:pendingMail(Session, player)
    return GL:tableGet(Session, "PendingMails." .. player);
end

---@param Session table
---@param player string
---@param Pending table|nil
---@return nil
function MailCuts:setPendingMail(Session, player, Pending)
    Session.PendingMails = Session.PendingMails or {};
    Session.PendingMails[player] = Pending;
end

---@param Session table
---@param player string
---@param message string
---@return nil
function MailCuts:addHistory(Session, player, message)
    GL:tableAdd(Session, "MailHistory." .. player, {
        timestamp = GetServerTime(),
        message = message,
    });
end

---@param copper number
---@return number
local function wholeGold(copper)
    return GL:round(copper / 10000, 2);
end

--- Record a cut as paid and forget its pending mail
---
---@param Session table
---@param player string
---@param copper number
---@return nil
function MailCuts:recordSent(Session, player, copper)
    self:setPendingMail(Session, player, nil);
    self:addHistory(Session, player, (L["Sent %sg to %s"]):format(wholeGold(copper), GL:formatPlayerName(player)));
    GDKPSession:registerGoldMail(player, copper, Session.ID);
    Events:fire("GL.GDKP_CUT_MAILED");
end

--- Ask whether a mail we couldn't confirm was sent, only the player can check that
---
---@param player string
---@return nil
function MailCuts:confirmPending(player)
    local Session = GDKPSession:getActive();
    local Pending = Session and self:pendingMail(Session, player);

    if (not Pending) then
        self:refreshPlayerCuts();
        return;
    end

    local sessionID = Session.ID;
    local question = (L["Gargul couldn't confirm whether your mail of %s to %s was sent. Check your gold and any mail you got back first.\n\nYes: it was sent, mark it as paid\nNo: it wasn't sent, mail it again"]):format(
        GL:copperToMoney(Pending.copper),
        GL:formatPlayerName(player)
    );

    if (Pending.reason) then
        question = ("%s\n\n%s"):format(Pending.reason, question);
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = question,
        OnYes = function ()
            local Instance = GDKPSession:byID(sessionID);

            if (Instance and self:pendingMail(Instance, player)) then
                self:recordSent(Instance, player, Pending.copper);
            end

            self:refreshAfterChange();
        end,
        OnNo = function ()
            local Instance = GDKPSession:byID(sessionID);

            if (Instance) then
                self:setPendingMail(Instance, player, nil);
            end

            self:refreshAfterChange();
        end,
    });
end

--- Refresh, and close the window once everyone is paid
---
---@return boolean Any players left to pay?
function MailCuts:refreshAfterChange()
    if (self:refreshPlayerCuts()) then
        return true;
    end

    -- Unlocking the session empties the list too, that doesn't mean everyone is paid
    local Session = GDKPSession:getActive();
    if (Session and Session.lockedAt) then
        GL:success(L["All cuts were mailed!"]);
    end

    self:close();

    return false;
end

--[[ SENDING ]]

--- Another addon or the player sent a mail or emptied one. Until it's answered we can't tell its answer apart from ours
---
---@param fromInbox? boolean
---@return nil
function MailCuts:otherMailSent(fromInbox)
    if (self.dispatching) then
        return;
    end

    if (not self:otherMailInFlight()) then
        self.foreignMails = 0;
        self.foreignInbox = false;
    end

    self.foreignMails = self.foreignMails + 1;
    self.foreignInbox = self.foreignInbox or fromInbox == true;
    self.foreignMailUntil = GetTime() + MAIL_SEND_WAIT_TIMEOUT;

    if (self.Current) then
        self.Current.ambiguous = true;
        self.Current.inboxUsed = self.Current.inboxUsed or fromInbox == true;
    end
end

---@return boolean
function MailCuts:otherMailInFlight()
    return self.foreignMailUntil ~= nil and GetTime() < self.foreignMailUntil;
end

---@param event string MAIL_SUCCESS or MAIL_FAILED
---@param itemID? number The item that was taken from the inbox, our mails never hold one
---@return nil
function MailCuts:mailEvent(event, itemID)
    if (self.Current and not itemID) then
        -- When this was the answer to another mail, ours is still to come
        if (self.Current.ambiguous and self.foreignMails > 0) then
            self.foreignMailUntil = GetTime() + MAIL_SEND_WAIT_TIMEOUT;
        end

        self:resolve(event == "MAIL_SUCCESS" and "sent" or "failed");
        return;
    end

    if (not self:otherMailInFlight()) then
        return;
    end

    self.foreignMails = math.max(self.foreignMails - 1, 0);
    if (self.foreignMails == 0) then
        self.foreignMailUntil = self.foreignInbox and GetTime() + INBOX_ANSWER_WAIT or nil;
    end
end

---@param message string
---@return nil
function MailCuts:uiError(message)
    if (not self.Current or type(message) ~= "string") then
        return;
    end

    self.Current.reason = message;

    if (_G.ERR_MAIL_REACHED_CAP and message == _G.ERR_MAIL_REACHED_CAP) then
        self.Current.capReached = true;
    end
end

--- Mail a player's cut. Calls back with one of:
--- sent, failed, poor (not enough gold), settled (nothing owed), pending (unconfirmed mail first),
--- and the ones that should stop "Mail All": busy, closed, session, cap, unconfirmed
---
---@param player string
---@param callback? function (status)
---@return nil
function MailCuts:mailPlayerCut(player, callback)
    callback = callback or function () end;

    if (self.Current or self:otherMailInFlight()) then
        GL:error(L["Wait a bit, we're still processing the previous mail"]);
        return callback("busy");
    end

    if (not self:mailboxOpen()) then
        GL:error(L["Can't send mail when the mailbox is closed"]);
        return callback("closed");
    end

    local Session = GDKPSession:getActive();
    if (not Session or not Session.lockedAt) then
        GL:warning(L["No active GDKP session detected or session is not locked for payout!"]);
        return callback("session");
    end

    if (self:pendingMail(Session, player)) then
        return callback("pending");
    end

    local copper = tonumber(GDKPSession:copperOwedToPlayer(player, Session.ID));
    if (not copper or copper < 1) then
        return callback("settled");
    end

    local moneyBefore = self:money();
    if (moneyBefore - copper - MAIL_COST < 0) then
        GL:warning((L["You don't have enough gold to pay %s"]):format(GL:formatPlayerName(player)));
        return callback("poor");
    end

    self.Current = {
        player = player,
        copper = copper,
        sessionID = Session.ID,
        moneyBefore = moneyBefore,
        lowestMoney = moneyBefore,
        callback = callback,
    };
    self:setPendingMail(Session, player, { copper = copper, createdAt = GetServerTime(), });
    self:setSending(true);

    Events:register("MailCutsUIErrorListener", "UI_ERROR_MESSAGE", function (_, _, message)
        self:uiError(message);
    end);

    Events:register("MailCutsMoneyListener", "PLAYER_MONEY", function ()
        self:trackMoney();
    end);

    GL:interval(.2, DISABLE_SEND_TIMER, function ()
        self:disableSendButton();
    end);

    GL:after(MAIL_SEND_WAIT_TIMEOUT, TIMEOUT_TIMER, function ()
        self:resolve("timeout");
    end);

    local name = GL:formatPlayerName(player);
    local gold = wholeGold(copper);

    -- Assumed, not verified: Forever mail wants "Cline-Gloomhaunt" like whispers do
    local dispatched, err = self:dispatch(
        GL:unitPlayerName(name),
        copper,
        (L["Gargul GDKP: %sg"]):format(gold),
        GL:printfn(L.CHAT["Hi ${player}, your ${cut} cut has arrived! - Gargul"], {
            cut = strtrim(GL:copperToMoney(copper)),
            player = name,
        })
    );

    if (not dispatched and self.Current) then
        self.Current.reason = tostring(err);
        self:resolve("failed");
        return;
    end

    self:trackMoney();
end

--- Gold leaves the moment a mail is sent, remember whether it did
---
---@return nil
function MailCuts:trackMoney()
    if (self.Current) then
        self.Current.lowestMoney = math.min(self.Current.lowestMoney, self:money());
    end
end

--- Settle the mail on its way. Gold leaves the moment a mail is sent and comes back when it fails,
--- so gold alone never proves a mail arrived or failed: only the game's MAIL_SUCCESS and MAIL_FAILED do
---
---@param outcome string sent, failed or timeout
---@return nil
function MailCuts:resolve(outcome)
    local Mail = self.Current;

    if (not Mail) then
        return;
    end

    self:trackMoney();
    self.Current = nil;
    GL:cancelTimer(TIMEOUT_TIMER);
    GL:cancelTimer(DISABLE_SEND_TIMER);
    Events:unregister({ "MailCutsUIErrorListener", "MailCutsMoneyListener", });

    local Session = GDKPSession:byID(Mail.sessionID) or {};
    local name = GL:formatPlayerName(Mail.player);

    -- Gold that left and came back looks the same as a sent mail plus gold from elsewhere (loot, trades)
    -- and gold taken from the inbox can hide that ours left
    local goldNeverLeft = not Mail.inboxUsed and Mail.lowestMoney >= Mail.moneyBefore;
    local status;

    if (outcome == "timeout") then
        Mail.timedOut = true;
        outcome = goldNeverLeft and "failed" or "unconfirmed";
    end

    -- Another mail went out or was emptied at the same time, its answer could have been this one
    if (Mail.ambiguous and not (outcome == "failed" and goldNeverLeft)) then
        outcome = "unconfirmed";
    end

    if (outcome == "sent") then
        status = "sent";
        self:recordSent(Session, Mail.player, Mail.copper);
        GL:success((L["Sent %sg to %s"]):format(wholeGold(Mail.copper), name));
    elseif (outcome == "failed") then
        status = Mail.capReached and "cap" or "failed";
        self:setPendingMail(Session, Mail.player, nil);

        local message = (L["Failed to send cut to %s"]):format(name);
        if (Mail.reason) then
            message = ("%s: %s"):format(message, Mail.reason);
        elseif (Mail.timedOut) then
            message = (L["No answer from the game about your mail to %s, but your gold never left: it wasn't sent"]):format(name);
        end

        self:addHistory(Session, Mail.player, message);
        GL:error(message);

        if (status == "cap") then
            GL:error(L["You've reached the mail limit, trade the remaining cuts or mail them later"]);
        end
    else
        status = "unconfirmed";

        local message = self:unconfirmedReason(Mail, name);
        local Pending = self:pendingMail(Session, Mail.player);
        if (Pending) then
            Pending.reason = message;
        end

        self:addHistory(Session, Mail.player, message);
        GL:error(("%s %s"):format(message, L["Click Check on their row once you know"]));
    end

    self:setSending(false);
    self:enableSendButton();
    Mail.callback(status);
end

--- What the gold says about a mail without a clear answer. It's a hint, never proof
---
---@param Mail table
---@param name string
---@return string
function MailCuts:unconfirmedReason(Mail, name)
    if (Mail.inboxUsed) then
        return (L["You collected mail while Gargul mailed %s, so Gargul can't tell which one the game answered"]):format(name);
    end

    if (Mail.ambiguous) then
        return (L["Another mail was sent while Gargul mailed %s, so Gargul can't tell which one the game answered"]):format(name);
    end

    local money = self:money();
    local gone = Mail.moneyBefore - money;

    if (gone == Mail.copper + MAIL_COST) then
        return (L["No answer from the game about your mail to %s, but exactly %s left your bags: it was most likely sent"]):format(name, GL:copperToMoney(gone));
    end

    if (gone <= 0) then
        return (L["No answer from the game about your mail to %s and your gold came back: it was most likely not sent"]):format(name);
    end

    return (L["No answer from the game about your mail to %s and %s left your bags instead of %s, so Gargul can't tell whether it was sent"]):format(
        name,
        GL:copperToMoney(gone),
        GL:copperToMoney(Mail.copper + MAIL_COST)
    );
end

---@param player string
---@return nil
function MailCuts:mailSingleCut(player)
    if (self:isBusy()) then
        GL:error(L["Wait a bit, we're still processing the previous mail"]);
        return;
    end

    self:mailPlayerCut(player, function ()
        self:refreshAfterChange();
    end);
end

--[[ MAIL ALL ]]

--- Mail everyone in the order shown. Players that can't be mailed are skipped and listed at the end
---
---@return nil
function MailCuts:mailAllCuts()
    if (self:isBusy() or self:otherMailInFlight()) then
        GL:error(L["Wait a bit, we're still processing the previous mail"]);
        return;
    end

    local Run = { Queue = {}, Skipped = {}, index = 0, failures = 0, };
    for _, Entry in ipairs(self:owedEntries()) do
        if (Entry.Pending) then
            table.insert(Run.Skipped, Entry.player);
        else
            table.insert(Run.Queue, Entry.player);
        end
    end

    self.MailAll = Run;
    self:updateButtons();
    self:mailNext();
end

---@return nil
function MailCuts:mailNext()
    local Run = self.MailAll;

    if (not Run) then
        return;
    end

    -- The player sent or emptied a mail in between, wait for its answer
    if (self:otherMailInFlight()) then
        GL:after(MAIL_ALL_INTERVAL, MAIL_ALL_TIMER, function ()
            self:mailNext();
        end);
        return;
    end

    Run.index = Run.index + 1;
    local player = Run.Queue[Run.index];

    if (not player) then
        self:finishMailAll();
        return;
    end

    self:mailPlayerCut(player, function (status)
        if (self.MailAll ~= Run) then
            return;
        end

        local mailed = status == "sent" or status == "failed";

        if (status == "sent" or status == "settled") then
            Run.failures = 0;
        elseif (status == "failed" or status == "poor" or status == "pending") then
            table.insert(Run.Skipped, player);
            Run.failures = status == "failed" and Run.failures + 1 or Run.failures;
        else
            table.insert(Run.Skipped, player);
            self:finishMailAll(status);
            return;
        end

        self:refreshPlayerCuts();

        if (Run.failures >= MAIL_ALL_MAX_FAILURES) then
            GL:error(L["Multiple mail errors detected, aborting cut distribution"]);
            self:finishMailAll("failures");
            return;
        end

        if (not mailed) then
            self:mailNext();
            return;
        end

        GL:after(MAIL_ALL_INTERVAL, MAIL_ALL_TIMER, function ()
            self:mailNext();
        end);
    end);
end

--- End the run and say who still needs their cut
---
---@param reason? string Why it stopped early
---@return nil
function MailCuts:finishMailAll(reason)
    local Run = self.MailAll;

    self:stopMailAll();

    if (not Run or not self:refreshAfterChange()) then
        return;
    end

    -- Stopped early: everyone after this point still needs their cut too
    if (reason) then
        for index = Run.index + 1, #Run.Queue do
            table.insert(Run.Skipped, Run.Queue[index]);
        end
    end

    local Names = {};
    for _, player in ipairs(Run.Skipped) do
        table.insert(Names, GL:formatPlayerName(player));
    end

    if (#Names > 0) then
        GL:warning((L["Still waiting for their cut: %s"]):format(table.concat(Names, ", ")));
    end
end

---@return nil
function MailCuts:stopMailAll()
    if (not self.MailAll) then
        return;
    end

    self.MailAll = nil;
    GL:cancelTimer(MAIL_ALL_TIMER);
    self:updateButtons();
end

--[[ BLIZZARD SEND BUTTON ]]

---@return nil
function MailCuts:disableSendButton()
    if (not _G.SendMailMailButton or not _G.SendMailMailButton.SetEnabled) then
        return;
    end

    _G.SendMailMailButton:SetEnabled(false);
end

--- Let the mail frame decide again, it knows whether there's anything to send
---
---@return nil
function MailCuts:enableSendButton()
    if (type(_G.SendMailFrame_Update) == "function") then
        pcall(_G.SendMailFrame_Update);
        return;
    end

    if (_G.SendMailMailButton and _G.SendMailMailButton.SetEnabled) then
        _G.SendMailMailButton:SetEnabled(true);
    end
end

GL:registerForInit(MailCuts);
