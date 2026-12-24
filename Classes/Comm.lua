local L = Gargul_L;

---@type GL
local _, GL = ...;

---@type Version
local Version = GL.Version;

---@class Comm
GL.Comm = {
    initialized = false,
    channel = "",
    SelfDeliveryQueue = {},
    selfDeliveryScheduled = false,
};

---@type Comm
local Comm = GL.Comm;

---@type Data
local Actions = GL.Data.Constants.Comm.Actions or {};

local WarnedOutdatedSenders = {};
local OutdatedActionLabels = {
    [Actions.startRollOff] = "Roll",
    [Actions.startGDKPAuction] = "GDKP",
    [Actions.startGDKPMultiAuction] = "GDKP",
};

-- Action-specific comm priorities
-- Everything else defaults to "BULK".
local PriorityByAction = {
    [Actions.startRollOff] = "NORMAL",
    [Actions.stopRollOff] = "NORMAL",
    [Actions.broadcastLootCouncilVotes] = "NORMAL",
    [Actions.gmlActivate] = "NORMAL",
    [Actions.gmlOptInRequest] = "NORMAL",
    [Actions.gmlHeartbeat] = "NORMAL",
    [Actions.gmlStateChange] = "NORMAL",
    [Actions.gmlEnd] = "NORMAL",
    [Actions.gmlSyncRequest] = "NORMAL",
    [Actions.gmlAssign] = "ALERT",
    [Actions.gmlRollReceived] = "ALERT",
    [Actions.gmlActions] = "NORMAL",
    [Actions.submitSoftReserves] = "NORMAL",
};

Comm.Actions = {
    [Actions.broadcastAwardMutations] = function (Message)
        GL.AwardedLoot:processAwardMutations(Message);
    end,
    [Actions.response] = function (Message)
        return Message:processResponse();
    end,
    [Actions.inspectBags] = function (Message)
        GL.BagInspector:report(Message);
    end,
    [Actions.broadcastLootPriorities] = function (Message)
        GL.LootPriority:receiveBroadcast(Message);
    end,
    [Actions.broadcastSoftRes] = function (Message)
        GL.SoftRes:receiveSoftRes(Message);
    end,
    [Actions.broadcastTMBData] = function (Message)
        GL.TMB:receiveBroadcast(Message);
    end,
    [Actions.requestAppVersion] = function (Message)
        if (Message.Sender.isSelf) then
            return;
        end

        Message:respond();
    end,
    [Actions.checkForUpdate] = function (Message)
        Version:replyToUpdateCheck(Message);
    end,
    [Actions.requestSoftResData] = function (Message)
        GL.SoftRes:replyToDataRequest(Message);
    end,
    [Actions.shareSoftResURL] = function (Message)
        GL.SoftRes:receiveURL(Message);
    end,
    [Actions.broadcastSoftResSession] = function (Message)
        GL.SoftResSession:receiveState(Message);
    end,
    [Actions.submitSoftReserves] = function (Message)
        GL.SoftResSession:receiveSubmission(Message);
    end,
    [Actions.broadcastSoftResChanges] = function (Message)
        GL.SoftResSession:receiveChanges(Message);
    end,
    [Actions.shareSettings] = function (Message)
        GL.SettingsShare:receive(Message);
    end,
    [Actions.requestTMBData] = function (Message)
        GL.TMB:replyToDataRequest(Message);
    end,
    [Actions.startRollOff] = function (Message)
        GL.RollOff:start(Message);
    end,
    [Actions.stopRollOff] = function (Message)
        GL.RollOff:stop(Message);
    end,
    [Actions.startGDKPAuction] = function (Message)
        GL.GDKP.Auction:start(Message);
    end,
    [Actions.stopGDKPAuction] = function (Message)
        GL.GDKP.Auction:stop(Message);
    end,
    [Actions.rescheduleGDKPAuction] = function (Message)
        GL.GDKP.Auction:reschedule(Message);
    end,
    [Actions.startGDKPMultiAuction] = function (Message)
        GL.GDKP.MultiAuction.Client:start(Message);
    end,
    [Actions.requestRunningGDKPMultiAuctionHash] = function (Message)
        if (Message.Sender.isSelf) then
            return;
        end

        local sessionHash = GL.GDKP.MultiAuction.Client:currentSessionHash();
        if (not sessionHash) then
            return;
        end

        Message:respond(sessionHash);
    end,
    [Actions.requestRunningGDKPMultiAuctionDetails] = function (Message)
        GL.GDKP.MultiAuction.Auctioneer:respondToDetailsRequest(Message);
    end,
    [Actions.bidOnGDKPMultiAuction] = function (Message)
        Message:confirm();
        GL.GDKP.MultiAuction.Auctioneer:processBid(Message);
    end,
    [Actions.announceChangesForGDKPMultiAuction] = function (Message)
        GL.GDKP.MultiAuction.Client:updateBids(Message);
    end,
    [Actions.broadcastGDKPAuctionQueue] = function (Message)
        GL.GDKP.Auction:receiveQueue(Message);
    end,
    [Actions.broadcastBoostedRollsData] = function (Message)
        GL.BoostedRolls:receiveBroadcast(Message);
    end,
    [Actions.requestBoostedRollsData] = function (Message)
        GL.BoostedRolls:replyToDataRequest(Message);
    end,
    [Actions.broadcastBoostedRollsMutation] = function (Message)
        GL.BoostedRolls:receiveUpdate(Message);
    end,
    [Actions.broadcastPlusOnesData] = function (Message)
        GL.PlusOnes:receiveBroadcast(Message);
    end,
    [Actions.requestPlusOnesData] = function (Message)
        GL.PlusOnes:replyToDataRequest(Message);
    end,
    [Actions.broadcastPlusOnesMutation] = function (Message)
        GL.PlusOnes:receiveUpdate(Message);
    end,
    [Actions.broadcastEquippedGear] = function (Message)
        GL.RollOff:receiveEquippedGear(Message);
    end,
    [Actions.shareEquippedGear] = function (Message)
        GL.RollOff:receiveSharedEquippedGear(Message);
    end,
    [Actions.requestRollOffBoostedRanges] = function (Message)
        GL.RollOff:respondToBoostedRangesRequest(Message);
    end,
    [Actions.broadcastLootCouncilVotes] = function (Message)
        GL.LootCouncil:receiveVotes(Message);
    end,
    [Actions.gmlOptInRequest] = function (Message)
        GL.GargulMasterLoot.Mode:onOptInRequest(Message);
    end,
    [Actions.gmlActivate] = function (Message)
        GL.GargulMasterLoot.Mode:onActivate(Message);
    end,
    [Actions.gmlEnd] = function (Message)
        GL.GargulMasterLoot.Mode:onEnd(Message);
    end,
    [Actions.gmlSyncRequest] = function (Message)
        GL.GargulMasterLoot.Mode:onSyncRequest(Message);
    end,
    [Actions.gmlHeartbeat] = function (Message)
        GL.GargulMasterLoot.Monitor:onHeartbeat(Message);
    end,
    [Actions.gmlPassReport] = function (Message)
        GL.GargulMasterLoot.Monitor:onPassReport(Message);
    end,
    [Actions.gmlStateChange] = function (Message)
        GL.GargulMasterLoot.Monitor:onStateChange(Message);
    end,
    [Actions.gmlAssign] = function (Message)
        GL.GargulMasterLoot.Client:onAssign(Message);
    end,
    [Actions.gmlRollReceived] = function (Message)
        GL.GargulMasterLoot.Monitor:onRollReceived(Message);
    end,
    [Actions.gmlActions] = function (Message)
        GL.GargulMasterLoot.Mode:onActions(Message);
    end,
};

function Comm:_init()
    -- No need to initialize this class twice
    if (self._initialized) then
        return;
    end

    self.channel = GL.Data.Constants.Comm.channel;

    -- Register the Ace Comm channel listener
    GL.Ace:RegisterComm(self.channel, function (...)
        return GL.Profiler:measure("Comm receive", Comm.listen, ...);
    end);

    -- Store the default ChatThrottleLib burst and CPS values
    self.defaultBurstValue = _G.ChatThrottleLib.BURST or 4000;
    self.defaultCPSValue = _G.ChatThrottleLib.MAX_CPS or 800;

    self._initialized = true;
end

--- Send a CommMessage object
---
---@param CommMessage CommMessage
---@param broadcastFinishedCallback function
---@param packageSentCallback function
---@return nil
function Comm:send(CommMessage, broadcastFinishedCallback, packageSentCallback)
    local distribution = CommMessage.channel;
    local recipient = CommMessage.recipient;
    local action = CommMessage.action;

    -- Trace ID travels in the payload so a send pairs with its echo/receipt in the log
    if (GL.CommRecorder.enabled) then
        CommMessage.traceID = GL.CommRecorder:nextID();
    end

    local compressedMessage = "";

    -- If this is a fresh message, not a response, then CommMessage will
    -- be an instance of GL.CommMessage and as such will have its own compression method
    if (CommMessage.compress) then
        compressedMessage = CommMessage:compress();
    else
        compressedMessage = GL.CommMessage:compress(CommMessage);
    end

    if (not compressedMessage) then
        return;
    end

    -- We lower the burst value and cps on large payloads to make sure
    -- our messages are not dropped by the server. ChatThrottleLib is not accurate enough sadly
    local stringLength = strlen(compressedMessage);
    -- local throttle = stringLength > 1000;
    local throttle = false;

    local throttleResetTimer;
    -- Stop throttling: reset the burst and max cps values
    local stopThrottling = function ()
        _G.ChatThrottleLib.BURST = self.defaultBurstValue;
        _G.ChatThrottleLib.MAX_CPS = self.defaultCPSValue;
    end;

    if (throttle) then
        _G.ChatThrottleLib.BURST = 1000;
        _G.ChatThrottleLib.MAX_CPS = 200;

        -- Make sure we reset the values even if the message couldn't be sent
        throttleResetTimer = GL:after(20, nil, function ()
            stopThrottling();
        end);
    end

    -- Make sure we can keep an eye on comm behavior
    if (GL.Settings:get("commDebugEnabled", false)) then
        local ActionsByID = GL:tableFlip(Actions);
        if (action == Actions.response) then
            GL:xd(("Respond | B: %s | T: %s"):format(stringLength or 0, throttle and "Y" or "N"));
        else
            GL:xd(("Send: %s | B: %s | T: %s"):format(tostring(ActionsByID[action] or action), stringLength or 0, throttle and "Y" or "N"));
        end
    end

    local priority = PriorityByAction[action] or "BULK";

    local traceID = CommMessage.traceID;
    GL.CommRecorder:recordSend(action, priority, distribution, recipient, stringLength, traceID);
    local sendStartedAt = GetTime();
    local wowRecipient = distribution == "WHISPER" and GL:unitPlayerName(recipient) or recipient;

    self:transmit(compressedMessage, distribution, wowRecipient, priority, function (_, sent, textlen)
        -- Cancel the throttle reset timer if it exists
        if (throttleResetTimer) then
            GL:cancelTimer(throttleResetTimer);
        end

        GL.CommRecorder:recordSent(action, GL.CommRecorder:msSince(sendStartedAt), sent, textlen, traceID);

        -- Execute the package sent calback
        if (type(packageSentCallback) == "function") then
            packageSentCallback(sent, textlen);
        end

        if (sent >= textlen) then
            if (throttle) then
                stopThrottling();
            end

            -- Execute the broadcast finished callback
            if (type(broadcastFinishedCallback) == "function") then
                broadcastFinishedCallback(sent, textlen);
            end
        else
            -- Make sure we reset the values even if the message couldn't be sent in full
            throttleResetTimer = GL:after(5, nil, function ()
                stopThrottling();
            end);
        end
    end);
end

--- Put an encoded payload on the wire. The only place Gargul hands addon messages to AceComm
---
---@param encoded string
---@param distribution string
---@param recipient? string
---@param priority string
---@param callback? function AceComm progress callback: (callbackArg, sent, textlen)
---@return nil
function Comm:transmit(encoded, distribution, recipient, priority, callback)
    -- Trial accounts can't send or receive addon messages (patch 12.1.7, Forever 1.60.1), solo messages go to ourselves
    if (distribution == "WHISPER" and self:isTrialAccount() and self:isSelf(recipient)) then
        self:deliverToSelf(encoded, distribution, callback);
        return;
    end

    GL.Ace:SendCommMessage(self.channel, encoded, distribution, recipient, priority, callback);
end

---@return boolean
function Comm:isTrialAccount()
    return (_G.IsTrialAccount and _G.IsTrialAccount() == true)
        or (_G.IsVeteranTrialAccount and _G.IsVeteranTrialAccount() == true)
        or false;
end

---@param playerName any
---@return boolean
function Comm:isSelf(playerName)
    if (type(playerName) ~= "string" or playerName == "") then
        return false;
    end

    return GL:playerNamesMatch(playerName, GL.User.name) or GL:playerNamesMatch(playerName, GL.User.fqn);
end

--- Hand a message straight to Comm:listen, on a later frame and in send order like the server's echo
---
---@param encoded string
---@param distribution string
---@param callback? function AceComm progress callback: (callbackArg, sent, textlen)
---@return nil
function Comm:deliverToSelf(encoded, distribution, callback)
    tinsert(self.SelfDeliveryQueue, { encoded = encoded, distribution = distribution, callback = callback, });

    if (self.selfDeliveryScheduled) then
        return;
    end

    self.selfDeliveryScheduled = true;
    GL:after(0, "Comm.DeliverToSelf", function ()
        self.selfDeliveryScheduled = false;

        local Queue = self.SelfDeliveryQueue;
        self.SelfDeliveryQueue = {};

        for _, Entry in ipairs(Queue) do
            local ok, err = pcall(self.listen, self, Entry.encoded, Entry.distribution, GL.User.name);
            if (not ok) then
                geterrorhandler()(err);
            end

            if (type(Entry.callback) == "function") then
                Entry.callback(nil, strlen(Entry.encoded), strlen(Entry.encoded));
            end
        end
    end);
end

--- Listen to any and all messages on the self.channel channel
---@param payload string
---@param distribution string
---@return boolean
function Comm:listen(payload, distribution, playerName)
    local stringLength = strlen(payload);
    payload = GL.CommMessage:decompress(payload);

    -- We're missing a payload
    if (not payload) then
        GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.decompressFail, nil, playerName);
        return false;
    end

    -- If the payload is a string then it MUST be a message received confirmation
    if (type(payload) == "string") then
        local correspondenceID = payload;

        -- The correspondenceID doesn't exist or was already confirmed
        if (not GL.CommMessage.Box[correspondenceID]
            or GL.CommMessage.Box[correspondenceID].confirmed
        ) then
            return;
        end

        -- Mark the message as received and cancel any potential timers
        GL.CommMessage.Box[correspondenceID].confirmed = true;
        GL:cancelTimer(("MARK_COMM_%s_AS_UNRECEIVED"):format(correspondenceID));

        return GL.CommMessage.Box[correspondenceID].onConfirm
            and GL.CommMessage.Box[correspondenceID].onConfirm(true);
    end

    if (type(payload) ~= "table"
        -- This message is not meant for us (this can happen when whispers are forcefully sent on raid/group etc
        or (payload.recipient and (
            not GL:playerNamesMatch(payload.recipient, GL.User.fqn)
            and not GL:playerNamesMatch(payload.recipient, GL.User.name)
        ))
    ) then
        GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.notForMe, type(payload) == "table" and payload.action or nil, playerName);
        return false;
    end

    payload.channel = distribution;

    if (not payload.senderFqn and playerName) then
        payload.senderFqn = GL:formatPlayerName(playerName, { includeRealm = "always", });
    elseif (payload.senderFqn) then
        -- On Forever the sender can be "Cline Gloomhaunt" or "Cline-Gloomhaunt"
        local ciSenderFqn = strlower(strtrim(GL:storedPlayerName(payload.senderFqn)));
        local ciPlayerName = strlower(strtrim(GL:storedPlayerName(playerName)));

        -- This indicates potential source code tampering. Bob can't be Bobby either, only a realm or last name may follow
        local remainder = strsub(ciSenderFqn, strlen(ciPlayerName) + 1);
        if (not GL:strStartsWith(ciSenderFqn, ciPlayerName) or (remainder ~= "" and not strfind(remainder, "^[%- ]"))) then
            GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.tamper, payload.action, playerName);
            return false;
        end
    end

    -- Track the sender's version if provided
    if (payload.version and type(payload.version) == "string") then
        Version:addRelease(payload.version, true);
    end

    if (type(payload.senderFqn) ~= "string") then
        return false;
    end

    local Sender = GL.Player:fromName(payload.senderFqn) or {};

    -- Let's find out who sent us this message
    if (not Sender.id) then
        Sender.name = GL:formatPlayerName(payload.senderFqn);
    end

    -- Was this sent by ourself?
    Sender.isSelf = GL:iEquals(Sender.id, GL.User.id)
        or GL:playerNamesMatch(playerName, GL.User.name)
        or GL:playerNamesMatch(Sender.name, GL.User.name);

    -- The person sending us the message has an old version that's not compatible with ours, let him know!
    if (not Sender.isSelf
        and payload.version
        and type(payload.version) == "string"
        and not Version:leftIsNewerThanOrEqualToRight(payload.version, GL.Data.Constants.Comm.minimumAppVersion)
    ) then
        -- This empty message will trigger an out-of-date error on the recipient's side
        GL.CommMessage.new({
            action = Actions.response,
            channel = "WHISPER",
            recipient = playerName,
        }):send();

        GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.senderOutdated, payload.action, playerName);

        -- Warn the recipient once per sender per session for start actions
        local label = OutdatedActionLabels[payload.action];
        if (label and not WarnedOutdatedSenders[playerName]) then
            WarnedOutdatedSenders[playerName] = true;
            GL:warning((L["%s is trying to start a %s action, but their Gargul is too outdated. Ask them to update!"]):format(
                GL:formatPlayerName(playerName, { colorize = true, }),
                label
            ));
        end

        return;
    end

    -- The person sending us the message has a newer version that's not backwards compatible with ours
    -- If that's the case then we'll notify the user that his version is out of date (max once every 5 seconds)
    if (payload.minimumVersion
        and type(payload.minimumVersion) == "string"
        and not Version:leftIsNewerThanOrEqualToRight(Version.current, payload.minimumVersion)
    ) then
        GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.notBackwardsCompatible, payload.action, playerName);
        Version:notBackwardsCompatibleNotice();
        return false;
    end

    if (not payload.action) then
        GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.missingAction, nil, playerName);
        return false;
    end

    -- Actions are numeric, see Constants.Comm.Actions
    if (type(payload.action) ~= "number") then
        return false;
    end

    if (not payload.correspondenceID
        and payload.action == Actions.response
    ) then
        GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.missingID, payload.action, playerName);
        return false;
    end

    -- Add the sender's profile to the payload
    payload.Sender = Sender;

    Comm:dispatch(GL.CommMessage.newFromReceived(payload), stringLength);
end

local WarnedAboutCommAction = {};
local ActionNames;
--- Dispatch incoming messages to their handlers
---
---@param CommMessage CommMessage
---@return any
function Comm:dispatch(CommMessage, stringLength)
    GL.User:refresh();

    local action = CommMessage.action;
    if (not action) then
        return;
    end

    if (Comm.Actions[action]) then
        GL.CommRecorder:recordReceive(action, stringLength, CommMessage.senderFqn, CommMessage.traceID);

        -- Make sure we can keep an eye on comm behavior
        if (GL.Settings:get("commDebugEnabled", false)) then
            local ActionsByID = GL:tableFlip(Actions);
            if (action == Actions.response) then
                local actionID = CommMessage.Box[CommMessage.correspondenceID] and CommMessage.Box[CommMessage.correspondenceID].action or Actions.respond;
                GL:xd(("Response: %s | B: %s"):format(tostring(ActionsByID[actionID] or actionID), stringLength or 0));
            else
                GL:xd(("Received: %s | B: %s"):format(tostring(ActionsByID[action] or action), stringLength or 0));
            end
        end

        if (GL.Profiler.tracking) then
            ActionNames = ActionNames or GL:tableFlip(Actions);

            return GL.Profiler:measure(("Comm %s"):format(tostring(ActionNames[action] or action)), Comm.Actions[action], CommMessage);
        end

        return Comm.Actions[action](CommMessage);
    end

    GL.CommRecorder:recordDrop(GL.CommRecorder.DropReason.unknownAction, action, CommMessage.senderFqn);

    if (WarnedAboutCommAction[action]) then
        return;
    end

    GL:warning((L["Unknown comm action '%s', make sure to update Gargul!"]):format(action));
    WarnedAboutCommAction[action] = true;
end

GL:registerForInit(Comm);
