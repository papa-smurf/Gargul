local L = Gargul_L;

---@type GL
local _, GL = ...;

---@type TMB
local TMB = GL.TMB;

local ROLL_START_WATCHDOG_SECONDS = 5;
local BOOSTED_RANGE_CACHE_LIMIT = 5; -- Boosted-roll range maps we keep around, newest first

---@class RollOff
GL.RollOff = GL.RollOff or {
    inProgress = false,
    pendingStart = false,
    listeningForRolls = false,
    rollPattern = GL:createPattern(RANDOM_ROLL_RESULT), -- This pattern is used to validate incoming rules
    CountDownTimer = nil,
    CurrentRollOff = {
        initiator = nil, -- The player who started the roll off
        time = nil, -- The amount of time players get to roll
        itemID = nil, -- The ID of the item we're rolling for
        itemName = nil, -- The name of the item we're rolling for
        itemLink = nil, -- The item link of the item we're rolling for
        itemIcon = nil, -- The icon of the item we're rolling for
        note = nil, -- The note displayed on the progress bar
        bth = nil, -- The identity (branding) of the player who started the roll off
        boostedRollIdentifier = nil, -- The identifier of the boosted roll button (e.g. "BR")
        Rolls = {}, -- Player rolls
    },
    EquippedGearByPlayer = {},
    GearWasInspectedByPlayer = {},
    GearReceivedAt = {},
    gearOverviewHinted = false,
    gearSessionID = math.random(1, 2147483647),
    initiatorSessionIDs = {},
    GearCache = {
        hash = nil,
        initiator = nil,
        sessionID = nil,
    },
    lastGearShareAt = nil,
    BoostedRangeCache = { -- Last boosted-roll range map we (as initiator) broadcast
        identifier = nil,
        hash = nil,
        RangePerPlayer = nil,
    },
    pendingBoostedRangeRequests = {},
    inspectQueue = {},
    inspecting = nil,
    inspectUnit = nil,
    inspectingPlayerFQN = nil,
    inspectTimerID = nil,
    inspectDelayTimerByPlayerKey = {},
    inspectListenerRegistered = false,
    InitiateCountDownTimer = nil;
    StopRollOffTimer = nil,
    rollListenerCancelTimerID = nil,
};
local RollOff = GL.RollOff; ---@type RollOff

local CommActions = GL.Data.Constants.Comm.Actions;
local Events = GL.Events; ---@type Events
local DB = GL.DB; ---@type DB

--- Range map keys of the extra Softres bad luck protection buttons, by button suffix
local BOOSTED_RANGE_KEY_SUFFIXES = {
    [" S"] = "#s",
    ["+"] = "#c",
};

-- Add the current player's boosted-roll bracket(s) to SupportedRolls, if any
---@param SupportedRolls table
---@param identifier string|nil
---@param RangePerPlayer table|nil
---@return boolean added
local function appendBoostedRollBracket(SupportedRolls, identifier, RangePerPlayer)
    if (type(SupportedRolls) ~= "table"
        or GL:empty(identifier)
        or GL:empty(RangePerPlayer)
    ) then
        return false;
    end

    -- Never hand out two buttons for the same identifier
    for _, Bracket in pairs(SupportedRolls) do
        if (type(Bracket) == "table" and Bracket[1] == identifier) then
            return false;
        end
    end

    -- Ranges arrive over comm and out of the DB, don't trust their shape
    local myName = GL.BoostedRolls:normalizedName(GL.User.fqn);
    local function bracket(label, range)
        if (type(range) ~= "string") then
            return false;
        end

        local low, high = range:match("^(%d+)-(%d+)$");
        if (low) then
            table.insert(SupportedRolls, { label, low, high, });
        end

        return low ~= nil;
    end

    if (not bracket(identifier, RangePerPlayer[myName])) then
        return false;
    end

    bracket(identifier .. " S", RangePerPlayer[myName .. BOOSTED_RANGE_KEY_SUFFIXES[" S"]]);
    bracket(identifier .. "+", RangePerPlayer[myName .. BOOSTED_RANGE_KEY_SUFFIXES["+"]]);

    return true;
end

--- Announce to everyone in the raid that a roll off is starting
---
---@param itemLink string
---@param time number
---@param note string|nil
---@return boolean
function RollOff:announceStart(itemLink, time, note)
    if (GL.Version.lastNotBackwardsCompatibleNotice > 0) then
        GL:error((L["Your Gargul is too outdated to work with others. Update via CurseForge/Wago and |c00%s/reload|r!"]):format(GL.Data.Constants.commandHexColor));
        return false;
    end

    time = tonumber(time);

    if (not GL:isValidItemLink(itemLink)) then
        GL:warning(L["Invalid data provided for roll start!"]);
        return false;
    end

    -- Receivers can't start a roll without a usable item string
    local dehydratedLink = GL:dehydrateItemLink(itemLink);
    if (not dehydratedLink) then
        GL:warning(L["Invalid data provided for roll start!"]);
        return false;
    end

    if (not GL:gte(time, 5)) then
        GL:warning(L["Timer needs to be 5 seconds or more"]);
        return false;
    end

    -- Hard reserves are handed out, not rolled off
    if (GL.SRPlus:available()
        and GL.SRPlus:linkIsHardReserved(itemLink)
    ) then
        GL:warning((L["%s is hard-reserved: %s"]):format(itemLink, GL.SRPlus:getHardReserveNoteByItemLink(itemLink) or ""));
    end

    -- Clear the rolls table whenever a new item is rolled off
    if (not GL:empty(self.CurrentRollOff.itemLink)
        and self.CurrentRollOff.itemLink ~= itemLink
    ) then
        self:reset();
        GL.MasterLooterUI:reset(true);

        -- This is a new item so make sure to
        -- override all previously set properties
        self.CurrentRollOff = self.CurrentRollOff or {};
        self.CurrentRollOff.Rolls = {};
    end

    self:stopListeningForRolls();
    self:listenForRolls();

    --- If boosted rolls are enabled, sending additional data is required
    local b; -- Boosted-roll payload: identifier + range hash, range map only when it changed

    if (GL.BoostedRolls:enabled()
        and GL.BoostedRolls:available()
    ) then
        local identifier = strsub(GL.Settings:get("BoostedRolls.identifier", "BR"), 1, 3);
        local RangePerPlayer = {};

        -- Softres bad luck protection depends on the item, players can have up to three ranges for it
        local softresItemID = GL.BoostedRolls:importedFromSoftres() and GL:getItemIDFromLink(itemLink) or nil;

        for _, Player in pairs(GL.User:groupMembers()) do
            (function ()
                local normalizedName = GL.BoostedRolls:normalizedName(Player.fqn);
                if (not GL.BoostedRolls:hasPoints(normalizedName)) then
                    return;
                end

                local Options = { { suffix = "", points = GL.BoostedRolls:getPoints(normalizedName), }, };
                if (softresItemID) then
                    Options = GL.BoostedRolls:softresRollOptions(Player.fqn, softresItemID);
                end

                -- Older clients only read the player's own key, extra options get their own key
                for _, Option in ipairs(Options) do
                    RangePerPlayer[normalizedName .. (BOOSTED_RANGE_KEY_SUFFIXES[Option.suffix] or "")] = ("%d-%d"):format(
                        GL.BoostedRolls:minBoostedRoll(Option.points),
                        GL.BoostedRolls:maxBoostedRoll(Option.points)
                    );
                end
            end)();
        end

        local hash = self:boostedRangeHash(RangePerPlayer);
        b = {
            i = identifier,
            h = hash,
            R = hash ~= self.BoostedRangeCache.hash and RangePerPlayer or nil,
        };

        self.BoostedRangeCache.identifier = identifier;
        self.BoostedRangeCache.hash = hash;
        self.BoostedRangeCache.RangePerPlayer = RangePerPlayer;
    end

    GL.CommMessage.new({
        action = CommActions.startRollOff,
        content = {
            item = dehydratedLink,
            time = time,
            note = note,
            bth = GL.User:bth(),
            g = self.gearSessionID,
            SupportedRolls = GL.Settings:get("RollTracking.Brackets", {}) or {},
            b = b,
            sp = GL.SRPlus:payloadForStart(),
            lc = GL.LootCouncil:payloadForStart(itemLink),
        },
        channel = "GROUP",
    }):send();

    -- Timestamp used to measure our own echo round-trip (the SEND itself is auto-logged)
    GL.CommRecorder.rollAnnounceAt = GetTime();

    GL.Settings:set("UI.RollOff.timer", time);

    self:armStartWatchdog();

    return true;
end

--- Arm a watchdog that fires GL.ROLLOFF_START_FAILED if GL.ROLLOFF_STARTED
--- doesn't arrive within a few seconds. Prevents the UI from getting stuck in
--- a permanently-greyed state when the comm echo is dropped or delayed.
---@return nil
function RollOff:armStartWatchdog()
    local timerID = "RollOff.startWatchdog";

    self.pendingStart = true;

    GL:after(ROLL_START_WATCHDOG_SECONDS, timerID, function ()
        if (self.StopRollOffTimer) then
            self.pendingStart = false;
            return;
        end

        self.inProgress = false;
        self.pendingStart = false;
        GL.Events:fire("GL.ROLLOFF_START_FAILED");
    end);
end

---@param itemLink string
---@param time number
---@param note string|nil
function RollOff:postStartMessage(itemLink, time, note)
    -- The user doesn't want to announce anything in chat
    if (not GL.Settings:get("MasterLooting.announceRollStart")) then
        return true;
    end

    local announceMessage = (L.CHAT["You have %s seconds to roll on %s"]):format(
        time,
        itemLink
    );
    local eligiblePlayersMessage = false;

    -- SR+ reads like soft reserves, an SR+ night takes precedence
    local ReserveSource, reserveSettings = GL.SoftRes, "SoftRes";
    if (GL.SRPlus:available()) then
        ReserveSource, reserveSettings = GL.SRPlus, "SRPlus";
    end

    local Reserves = ReserveSource:playerReserveAmountsByItemLink(itemLink);
    local TMBDetails = TMB:byItemLink(itemLink);

    if (type(note) == "string"
        and not GL:empty(note)
    ) then
        announceMessage = (L.CHAT["You have %s seconds to roll on %s"] .. " - " .. note):format(
            time,
            itemLink
        );
    end

    -- Check if this item was reserved, if so: mentioned the players who reserved it!
    if (GL.Settings:get(reserveSettings .. ".announceInfoWhenRolling")
        and not GL:empty(Reserves)
    ) then
        Reserves = table.concat(Reserves, ", ");
        eligiblePlayersMessage = (L.CHAT["This item was reserved by: %s"]):format(Reserves);

    -- Check if this item is on someone's TMB wish/prio list, if so: mention the player(s) first in line!
    elseif ((GL.Settings:get("TMB.announceWishlistInfoWhenRolling")
            or GL.Settings:get("TMB.announcePriolistInfoWhenRolling")
        )
        and not GL:empty(TMBDetails)
    ) then
        local WishListEntries = {};
        local PrioListEntries = {};

        for _, Entry in pairs(TMBDetails) do
            -- Priolist entry
            if (Entry.type == 1) then
                tinsert(PrioListEntries, Entry);

            -- Wishlist entry
            elseif (Entry.type == 2) then
                tinsert(WishListEntries, Entry);
            end
        end

        local EligiblePlayers = {};
        local wasImportedFromRRobin = TMB:wasImportedFromRRobin();
        if (not GL:empty(PrioListEntries)
            and GL.Settings:get("TMB.announcePriolistInfoWhenRolling")
        ) then
            PrioListEntries = TMB:sortEntries(PrioListEntries);
            local topPrio = PrioListEntries[1].prio;

            for _, Entry in pairs(PrioListEntries) do
                -- This is the first player in the list, add him
                if (not EligiblePlayers[1]) then
                    tinsert(EligiblePlayers, Entry);
                else
                    -- RRobin works slightly differently from normal TMB-compatible loot systems
                    if (wasImportedFromRRobin and topPrio - Entry.prio > 1) then
                        break;
                    end

                    -- This player's prio is worse than the number one, break!
                    if (not wasImportedFromRRobin and Entry.prio ~= topPrio) then
                        break;
                    end

                    -- This player's prio is the same, add it.
                    tinsert(EligiblePlayers, Entry);
                end
            end
        elseif (not GL:empty(WishListEntries)
            and GL.Settings:get("TMB.announceWishlistInfoWhenRolling")
        ) then
            WishListEntries = TMB:sortEntries(WishListEntries);
            local topPrio = WishListEntries[1].prio;

            for _, Entry in pairs(WishListEntries) do
                -- This is the first player in the list, add him
                if (not EligiblePlayers[1]) then
                    tinsert(EligiblePlayers, Entry);
                else
                    -- This players position is worse than the number one, break!
                    if (Entry.prio ~= topPrio) then
                        break;
                    end

                    -- This player's prio is the same, add it.
                    tinsert(EligiblePlayers, Entry);
                end
            end
        end

        if (not GL:empty(EligiblePlayers)) then
            local PlayerNames = GL:tableColumn(EligiblePlayers, "character");
            local source = TMB:source();

            local EligiblePlayerNames = GL:tableUnique(PlayerNames);
            for key, name in pairs(EligiblePlayerNames or {}) do
                EligiblePlayerNames[key] = GL:disambiguateName(name);
            end

            EligiblePlayerNames = table.concat(EligiblePlayerNames, ", ");
            eligiblePlayersMessage = (L.CHAT["These players have the highest %s prio: %s"]):format(source, EligiblePlayerNames);
        end
    end

    if (GL.User.isInRaid) then
        GL:sendChatMessage(
            announceMessage,
            "RAID_WARNING"
        );
    else
        GL:sendChatMessage(
            announceMessage,
            "PARTY"
        );
    end

    if (not GL:empty(eligiblePlayersMessage)) then
        GL:sendChatMessage(
            eligiblePlayersMessage,
            "GROUP"
        );
    end
end

--- Anounce to everyone in the raid that a roll off has ended
function RollOff:announceStop()
    GL.CommMessage.new({
        action = CommActions.stopRollOff,
        channel = "GROUP",
    }):send();
end

--- Start a roll off
--- This is done via a CommMessage even for the masterlooter to make
--- sure that the roll off starts simultaneously for everyone
---
---@param CommMessage CommMessage
function RollOff:start(CommMessage)
    local content = CommMessage.content;

    --[[
        MAKE SURE THE PAYLOAD IS VALID
        PROVIDE VERY SPECIFIC ERROR MESSAGE IF IT'S NOT
    ]]
    if (not content) then
        return GL:debug("Missing content in RollOff:start");
    end

    if (type(content) ~= "table") then
        return GL:debug("Content is not a table in RollOff:start");
    end

    if (not content.time
        or type(content.time) ~= "number"
    ) then
        return GL:debug("No time provided in RollOff:start");
    end

    if (not content.item) then
        return GL:debug("No item provided in RollOff:start");
    end

    -- content.item is a dehydrated item string, hydrate it into a real link first
    GL:hydrateItemLink(content.item, function (itemLink)
        if (not itemLink) then
            return;
        end

        -- Hydrating loaded the item already, this just hands us its ID, name and icon
        GL:onItemLoadDo(itemLink, function (Details)
            if (not Details) then
                return;
            end

            local time = math.floor(tonumber(content.time));
            local SupportedRolls = content.SupportedRolls or {};
            local gearSessionID = tonumber(content.g);
            if (gearSessionID) then
                if (CommMessage.Sender.id) then
                    self.initiatorSessionIDs[CommMessage.Sender.id] = gearSessionID;
                end

                if (CommMessage.Sender.fqn) then
                    self.initiatorSessionIDs[CommMessage.Sender.fqn] = gearSessionID;
                end
            end

            -- Resolve the boosted-roll identifier/range map, fetching a fresh copy if ours is stale
            local boostedRollIdentifier, boostedRollRangePerPlayer;
            if (type(content.b) == "table"
                and not GL:empty(content.b.i)
            ) then
                boostedRollIdentifier = content.b.i;

                if (type(content.b.R) == "table") then
                    boostedRollRangePerPlayer = content.b.R;
                    self:storeBoostedRanges(CommMessage, content.b.i, content.b.h, boostedRollRangePerPlayer);
                else
                    boostedRollRangePerPlayer = self:cachedBoostedRanges(CommMessage, content.b.h);

                    if (not boostedRollRangePerPlayer) then
                        self:requestBoostedRanges(CommMessage, content.b.h);
                    end
                end
            end

            appendBoostedRollBracket(SupportedRolls, boostedRollIdentifier, boostedRollRangePerPlayer);

            -- A plus on this item turns the MS button into an SR+ button with a lifted range
            GL.SRPlus:syncFromStart(content.sp);
            local srplusShift = GL.SRPlus:applyToSupportedRolls(SupportedRolls, Details.id);

            -- This is a new roll off so clean everything
            if (Details.link ~= self.CurrentRollOff.itemLink
                or CommMessage.Sender.id ~= self.CurrentRollOff.initiator
            ) then
                local KnownRolls = self.CurrentRollOff.Rolls or {};

                -- This is a new item so make sure to
                -- override all previously set properties
                self.CurrentRollOff = {
                    initiator = CommMessage.Sender.id,
                    time = time,
                    itemID = Details.id,
                    itemName = Details.name,
                    itemLink = Details.link,
                    itemIcon = Details.icon,
                    SupportedRolls = SupportedRolls,
                    note = content.note,
                };

                self:resetInspectState();

                -- Note: the auctioneer already did this on his end
                if (not CommMessage.Sender.isSelf) then
                    self.CurrentRollOff.Rolls = {};
                else
                    self.CurrentRollOff.Rolls = KnownRolls;
                end
            else
                -- Same item re-roll: update timer and inspect state, keep rolls until reset/new item
                self.CurrentRollOff.time = time;
                self:resetInspectState();
            end

            -- Stored so that the roller UI can be redrawn later on (see /gl rolls)
            self.CurrentRollOff.bth = content.bth;
            self.CurrentRollOff.boostedRollIdentifier = boostedRollIdentifier;
            self.CurrentRollOff.srplusShift = srplusShift;

            GL.LootCouncil:beginSession(content.lc, CommMessage.Sender, Details.link);

            self.inProgress = true;
            self.pendingStart = false;
            GL:cancelTimer("RollOff.startWatchdog");
            self:listenForRolls();

            if (self:startedByMe()) then
                self:postStartMessage(Details.link, time, content.note);
                GL.MasterLooterUI:drawReopenMasterLooterUIButton();
            end

            -- A roller UI that's still up belongs to the previous roll off and is stale now
            GL.RollerUI:closeIfRollOffEnded();

            -- Auto Roll: if we have a rule, perform the roll (or pass) and optionally skip the UI
            local autoRollHandled, autoRollAction = GL.AutoRoll:onRollStart(Details.link, Details.id, SupportedRolls);

            -- Don't show the roll UI if the user disabled it, or if Auto Roll handled it (pass always hides; roll hides when closeAfterRoll)
            if (GL.LootCouncil:userIsMember()
                or (GL.Settings:get("Rolling.showRollOffWindow")
                    and not (autoRollHandled and (autoRollAction == "passed" or GL.Settings:get("Rolling.closeAfterRoll")))
                )
            ) then
                GL.RollerUI:show(time, Details.link, Details.icon, content.note, SupportedRolls, content.bth, self.CurrentRollOff.boostedRollIdentifier, autoRollHandled and autoRollAction == "rolled");
            elseif (autoRollHandled and autoRollAction == "rolled") then
                GL.RollerUI:showRollAcceptedNotification();
            end

            -- Make sure the rolloff stops when time is up
            self.StopRollOffTimer = GL:after(time, nil, function ()
                self:stop();
            end);

            -- Send a countdown in chat when enabled
            local numberOfSecondsToCountdown = GL.Settings:get("MasterLooting.numberOfSecondsToCountdown", 5);
            if (self:startedByMe() -- Only post a countdown if this user initiated the roll
                and time - numberOfSecondsToCountdown > 2-- No point in counting down if there's hardly enough time anyways
                and GL.Settings:get("MasterLooting.doCountdown")
            ) then
                local SecondsAnnounced = {};

                self.InitiateCountDownTimer = GL:after(time - numberOfSecondsToCountdown - 2, nil, function ()
                    self.CountDownTimer = GL:interval(.2, "RollOff.CountDownTimer", function ()
                        GL:debug("Run RollOff.CountDownTimer");

                        local secondsLeft = math.ceil(GL:timeLeft(self.StopRollOffTimer));
                        if (secondsLeft <= numberOfSecondsToCountdown
                            and secondsLeft > 0
                            and not SecondsAnnounced[secondsLeft]
                        ) then
                            SecondsAnnounced[secondsLeft] = true;

                            GL:sendChatMessage((L.CHAT["%s seconds to roll"]):format(secondsLeft), "GROUP");

                            if (GL.Settings:get("MasterLooting.announceCountdownOnce")) then
                                GL:debug("Cancel RollOff.CountDownTimer");

                                GL:cancelTimer(self.CountDownTimer);
                                self.CountDownTimer = nil;
                            end
                        end
                    end);
                end);
            end

            local notifyOnItemOfInterest = GL.Settings:get("Rolling.notifyOnItemOfInterest");
            local itemOfInterestSound = GL.Settings:get("Rolling.itemOfInterestSound");

            -- Play a raid warning sound
            GL:playSound(SOUNDKIT.RAID_WARNING);

            -- If this is an item of interest, play a different sound and post a message
            local isItemOfInterest, reason = GL:isItemOfInterest(Details.id);
            if (isItemOfInterest) then
                local message = "";
                local ItemOfInterestReasons = GL.Data.Constants.ItemOfInterestReasons;
                local sound = LibStub("LibSharedMedia-3.0"):Fetch("sound", itemOfInterestSound);

                -- We reserved there item
                if (reason == ItemOfInterestReasons.RESERVE) then
                    message = L["You reserved %s!"];
                end

                -- We have the item on prio
                if (reason == ItemOfInterestReasons.PRIOLIST) then
                    message = L["You have %s on prio!"];
                end

                -- We have the item on wishlist
                if (reason == ItemOfInterestReasons.WISHLIST) then
                    message = L["You have %s on wishlist!"];
                end

                if (notifyOnItemOfInterest) then
                    GL:success((message):format(Details.link));
                end

                -- Play the notification sound after the raid warning has ended
                GL:after(.8, nil, function ()
                    GL:playSound(sound);
                end);

                GL.Interface.Alerts:fire("GargulNotification", {
                    message = ("|c00BE3333%s|r"):format(L["Item of interest!"]),
                });
            end

            -- Flash the game icon in case the player alt-tabbed
            FlashClientIcon();

            -- Flash the game icon in case the player alt-tabbed
            FlashClientIcon();

            self:refreshRollsTable();

            -- Let the application know that a rolloff has started
            GL.Events:fire("GL.ROLLOFF_STARTED");

            -- Items should only contain 1 item but lets add a return just in case
            return;
        end);
    end);
end

--- Hash a boosted-roll range map so senders/receivers can detect changes and dedupe resends
---
---@param RangePerPlayer table
---@return number
function RollOff:boostedRangeHash(RangePerPlayer)
    local Parts = {};

    for player, range in pairs(RangePerPlayer or {}) do
        tinsert(Parts, player .. "=" .. range);
    end

    table.sort(Parts);

    return GL:stringHash(table.concat(Parts, ";"));
end

--- Persist a boosted-roll range map from an initiator so a reload can reuse it
---
---@param CommMessage CommMessage
---@param identifier string
---@param hash number
---@param RangePerPlayer table
---@return nil
function RollOff:storeBoostedRanges(CommMessage, identifier, hash, RangePerPlayer)
    local initiatorFqn = CommMessage.senderFqn;
    if (GL:empty(initiatorFqn)) then
        return;
    end

    DB:set(("RollOff.BoostedRanges.%s"):format(initiatorFqn), {
        identifier = identifier,
        hash = hash,
        RangePerPlayer = RangePerPlayer,
        at = GetServerTime(),
    });

    -- Don't keep a map for every loot master we ever rolled with
    local Cached = DB:get("RollOff.BoostedRanges", {});
    local Entries = {};
    for fqn, Entry in pairs(Cached) do
        tinsert(Entries, { fqn, type(Entry) == "table" and tonumber(Entry.at) or 0, });
    end

    if (#Entries <= BOOSTED_RANGE_CACHE_LIMIT) then
        return;
    end

    table.sort(Entries, function (a, b)
        return a[2] > b[2];
    end);

    for i = BOOSTED_RANGE_CACHE_LIMIT + 1, #Entries do
        Cached[Entries[i][1]] = nil;
    end
end

--- Return a cached range map for the given initiator if its hash still matches
---
---@param CommMessage CommMessage
---@param hash number
---@return table|nil
function RollOff:cachedBoostedRanges(CommMessage, hash)
    local initiatorFqn = CommMessage.senderFqn;
    if (GL:empty(initiatorFqn)) then
        return;
    end

    local Cached = DB:get(("RollOff.BoostedRanges.%s"):format(initiatorFqn));
    if (type(Cached) == "table" and Cached.hash == hash) then
        return Cached.RangePerPlayer;
    end
end

--- Ask the roll's initiator for a boosted-roll range map we don't have cached, throttled per initiator+hash.
--- The roll still starts and runs on schedule; a late reply just redraws the roller UI if needed.
---
---@param CommMessage CommMessage
---@param hash number
---@return nil
function RollOff:requestBoostedRanges(CommMessage, hash)
    local initiatorFqn = CommMessage.senderFqn;
    local initiatorID = CommMessage.Sender and CommMessage.Sender.id;
    if (GL:empty(initiatorFqn)) then
        return;
    end

    local requestKey = ("%s:%s"):format(initiatorFqn, hash);
    if (self.pendingBoostedRangeRequests[requestKey]) then
        return;
    end
    self.pendingBoostedRangeRequests[requestKey] = true;

    GL.CommMessage.new({
        action = CommActions.requestRollOffBoostedRanges,
        channel = "WHISPER",
        recipient = initiatorFqn,
        acceptsResponse = true,
        onResponse = function (Response)
            self.pendingBoostedRangeRequests[requestKey] = nil;

            Response = Response.content;
            if (type(Response) ~= "table"
                or GL:empty(Response.identifier)
                or type(Response.RangePerPlayer) ~= "table"
            ) then
                return;
            end

            self:storeBoostedRanges(CommMessage, Response.identifier, Response.hash, Response.RangePerPlayer);

            -- Roll off already ended or belongs to someone else, nothing to redraw
            if (not self.inProgress
                or self.CurrentRollOff.initiator ~= initiatorID
            ) then
                return;
            end

            if (appendBoostedRollBracket(self.CurrentRollOff.SupportedRolls, Response.identifier, Response.RangePerPlayer)) then
                GL.RollerUI:hide();
                GL.RollerUI:reopen();
            end
        end,
    }):send();

    GL:after(10, nil, function ()
        self.pendingBoostedRangeRequests[requestKey] = nil;
    end);
end

--- Reply to a whispered request for our currently cached boosted-roll range map
---
---@param Message CommMessage
---@return nil
function RollOff:respondToBoostedRangesRequest(Message)
    if (Message.Sender.isSelf) then
        return;
    end

    -- Answer even when the map is empty, otherwise the requester keeps asking
    local Cache = self.BoostedRangeCache;
    if (not Cache.hash or type(Cache.RangePerPlayer) ~= "table") then
        return;
    end

    Message:respond({
        identifier = Cache.identifier,
        hash = Cache.hash,
        RangePerPlayer = Cache.RangePerPlayer,
    });
end

--- Check whether the current rolloff was started by me (the user)
---
---@return boolean
function RollOff:startedByMe()
    return self.CurrentRollOff.initiator == GL.User.id;
end

--- Stop a roll off. This method can be invoked internally when the roll
--- off time is over or when announced by the initiation of the roll off.
---
---@param CommMessage string|nil
---@return boolean
function RollOff:stop(CommMessage)
    if (not RollOff.inProgress) then
        return GL:warning(L["Can't stop roll off, no roll off in progress"]);
    end

    if (CommMessage
        and self.CurrentRollOff.initiator ~= GL.User.id
        and CommMessage.Sender.id ~= self.CurrentRollOff.initiator
    ) then
        if (self.CurrentRollOff.initiator) then
            GL:debug(CommMessage.Sender.name .. " is not allowed to stop roll off");
        else
            GL:debug(CommMessage.Sender.name .. " is not allowed to stop current roll off: roll off is invalid");
        end

        return false;
    end

    -- If this user started the roll then we need to cancel some timers and post a message
    if (self:startedByMe()) then
        -- Announce that the roll has ended
        if (GL.Settings:get("MasterLooting.announceRollEnd", true)) then
            GL:sendChatMessage(L.CHAT["Stop your rolls!"], "RAID_WARNING");
        end
    end

    -- We stop listening for rolls one second after the rolloff ends just in case there is server lag/jitter
    self.rollListenerCancelTimerID = GL:after(GL.Settings:get("RollTracking.rollOffEndLeeway", 1), nil, function ()
        self:stopListeningForRolls();
    end);

    if (self.InitiateCountDownTimer) then
        GL:cancelTimer(self.InitiateCountDownTimer);
        self.InitiateCountDownTimer = nil;
    end

    if (self.CountDownTimer) then
        GL:debug("Cancel RollOff.CountDownTimer");

        GL:cancelTimer(self.CountDownTimer);
        self.CountDownTimer = nil;
    end

    -- Play raid warning sound
    GL:playSound(SOUNDKIT.RAID_WARNING, "SFX");

    RollOff.inProgress = false;
    GL:cancelTimer(RollOff.StopRollOffTimer);

    GL.RollerUI:rollOffStopped();

    -- If we're the initiator then we need to update our initiator UI
    if (self:startedByMe()) then
        GL.MasterLooterUI:updateWidgets();
    end

    -- Let the application know that a rolloff has ended
    GL.Events:fire("GL.ROLLOFF_STOPPED");

    return true;
end

--- Award the item to one of the rollers
---
---@param roller string Name of the player
---@param itemLink string
---@param RollBracket table See DefaultSettings.lua -> RollTracking.Brackets. Can be empty when allowing all rolls!
---@param identicalRollDetected boolean Was there another roll identical to the winning one?
---@return nil
function RollOff:award(roller, itemLink, RollBracket, identicalRollDetected)
    identicalRollDetected = GL:toboolean(identicalRollDetected);
    itemLink = itemLink or GL:tableGet(self.CurrentRollOff, "itemLink");

    if (GL:empty(roller)
        or GL:empty(itemLink)
    ) then
        return;
    end

    if (GL:empty(RollBracket)) then
        RollBracket = {
            [1] = "",
            [5] = false,
            [6] = false,
        };
    end

    local rollIdentifier = RollBracket[1];
    local isBR = rollIdentifier == GL.Settings:get("BoostedRolls.identifier", "BR");
    local softresBR = isBR and GL.BoostedRolls:importedFromSoftres();
    local BRCost = (isBR and not softresBR) and GL.Settings:get("BoostedRolls.defaultCost", 0) or nil;
    local isOS, addPlusOne = GL:toboolean(RollBracket[5]), GL:toboolean(RollBracket[6]);
    local Rolls = type(RollOff.CurrentRollOff.Rolls) == "table" and GL:cloneTable(RollOff.CurrentRollOff.Rolls) or {};

    -- The winner's boosted roll range tells which Softres bad luck protection they used
    local consumeSoftresBonus = function (player)
        for i = #Rolls, 1, -1 do
            local Roll = Rolls[i];

            if (GL:iEquals(Roll.classification, rollIdentifier)
                and GL:playerNamesMatch(Roll.player, player)
            ) then
                return GL.BoostedRolls:consumeSoftresBonus(player, GL:getItemIDFromLink(itemLink), Roll.min, Roll.max);
            end
        end
    end;

    local identicalRollDetectedString = "";
    if (identicalRollDetected) then
        identicalRollDetectedString = ("|c00BE3333\n%s\n\n|r"):format(L["Warning: another identical roll was found which can point to a tie"]);
    end

    if (GL:nameIsUnique(roller)) then
        roller = GL:addRealm(roller);

        -- Bypass the award confirmation based on shift key status and the skipAwardConfirmationDialog setting
        if ((IsShiftKeyDown() and not GL.Settings:get("AwardingLoot.skipAwardConfirmationDialog"))
            or (not IsShiftKeyDown() and GL.Settings:get("AwardingLoot.skipAwardConfirmationDialog"))
        ) then
            -- A Softres bonus roll consumes whatever's left of the player's reservation bonus, no manual cost involved
            if (softresBR) then
                BRCost = consumeSoftresBonus(roller);
            end

            -- Add a +1 if that's expected for this roll bracket
            if (addPlusOne) then
                GL.PlusOnes:addPlusOnes(roller);
            end

            -- Add the player we awarded the item to to the item's tooltip
            GL.AwardedLoot:addWinner({
                winner = roller,
                itemLink = itemLink,
                isOS = isOS,
                BRCost = BRCost,
                Rolls = Rolls,
                RollBracket = RollBracket,
                LootCouncil = GL.LootCouncil:awardDetails(roller),
            });
            GL.LootCouncil:endSession();

            -- Deduct Boosted Roll points if needed
            if (softresBR) then
                if (BRCost) then
                    GL.Interface.BoostedRolls.Overview:refreshTable();
                end
            else
                BRCost = tonumber(BRCost);
                if (BRCost and GL:gt(BRCost, 0)) then
                    GL.BoostedRolls:modifyPoints(roller, -BRCost);
                    GL.Interface.BoostedRolls.Overview:refreshTable();
                end
            end

            if (GL.Settings:get("UI.RollOff.closeOnAward")) then
                GL.MasterLooterUI:close();
            end

            return;
        end

        -- Make sure the initiator has to confirm his choices
        GL.Interface.Dialogs.AwardDialog:open({
            question = ("%s" .. L["Award %s to %s?"]):format(
                identicalRollDetectedString,
                itemLink,
                GL:formatPlayerName(roller, { colorize = true, })
            ),
            OnYes = function ()
                local OSCheckBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "CheckBox.OffSpec");
                if (OSCheckBox) then
                    isOS = GL:toboolean(OSCheckBox:GetValue());
                end

                local addPlusOneCheckBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "CheckBox.PlusOne");
                if (addPlusOneCheckBox) then
                    addPlusOne = GL:toboolean(addPlusOneCheckBox:GetValue());

                    if (addPlusOne) then
                        GL.PlusOnes:addPlusOnes(roller);
                    end
                end

                if (softresBR) then
                    BRCost = consumeSoftresBonus(roller);

                    if (BRCost) then
                        GL.Interface.BoostedRolls.Overview:refreshTable();
                    end
                else
                    local BoostedRollCostEditBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "EditBox.Cost");
                    if (BoostedRollCostEditBox) then
                        BRCost = GL.BoostedRolls:toPoints(BoostedRollCostEditBox:GetText());

                        if (BRCost) then
                            GL.BoostedRolls:modifyPoints(roller, -BRCost);
                            GL.Interface.BoostedRolls.Overview:refreshTable();
                        end
                    end
                end

                -- Add the player we awarded the item to to the item's tooltip
                GL.AwardedLoot:addWinner({
                    winner = roller,
                    itemLink = itemLink,
                    isOS = isOS,
                    BRCost = BRCost,
                    Rolls = Rolls,
                    RollBracket = RollBracket,
                    LootCouncil = GL.LootCouncil:awardDetails(roller),
                });
                GL.LootCouncil:endSession();

                GL.MasterLooterUI:closeReopenMasterLooterUIButton();

                if (GL.Settings:get("UI.RollOff.closeOnAward")) then
                    GL.MasterLooterUI:close();
                end
            end,
            checkOS = isOS,
            checkPlusOne = addPlusOne,
            isBR = isBR,
            boostedRollCost = BRCost,
        });

        return;
    end

    local description = (L["Several players share this name, who gets %s?"]):format(itemLink);

    GL.Interface.PlayerSelector:draw(description, roller, function (player)
        -- Make sure the initiator has to confirm his choices
        GL.Interface.Dialogs.AwardDialog:open({
            question = ("%s" .. L["Award %s to %s?"]):format(
                identicalRollDetectedString,
                itemLink,
                GL:formatPlayerName(player, { colorize = true, })
            ),
            OnYes = function ()
                player = GL:addRealm(player);

                local OSCheckBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "CheckBox.OffSpec");
                if (OSCheckBox) then
                    isOS = GL:toboolean(OSCheckBox:GetValue());
                end

                local addPlusOneCheckBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "CheckBox.PlusOne");
                if (addPlusOneCheckBox) then
                    addPlusOne = GL:toboolean(addPlusOneCheckBox:GetValue());

                    if (addPlusOne) then
                        GL.PlusOnes:addPlusOnes(player);
                    end
                end

                if (softresBR) then
                    BRCost = consumeSoftresBonus(player);

                    if (BRCost) then
                        GL.Interface.BoostedRolls.Overview:refreshTable();
                    end
                else
                    local boostedRollCostEditBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "EditBox.Cost");
                    if (boostedRollCostEditBox) then
                        BRCost = GL.BoostedRolls:toPoints(boostedRollCostEditBox:GetText());

                        if (BRCost) then
                            GL.BoostedRolls:modifyPoints(player, -BRCost);
                            GL.Interface.BoostedRolls.Overview:refreshTable();
                        end
                    end
                end

                -- Add the player we awarded the item to to the item's tooltip
                GL.AwardedLoot:addWinner({
                    winner = player,
                    itemLink = itemLink,
                    isOS = isOS,
                    BRCost = BRCost,
                    Rolls = Rolls,
                    RollBracket = RollBracket,
                    LootCouncil = GL.LootCouncil:awardDetails(player),
                });
                GL.LootCouncil:endSession();

                GL.MasterLooterUI:closeReopenMasterLooterUIButton();

                if (GL.Settings:get("UI.RollOff.closeOnAward")) then
                    GL.MasterLooterUI:close();
                end

                GL.Interface.PlayerSelector:close();
            end,
            checkOS = isOS,
            checkPlusOne = addPlusOne,
            isBR = isBR,
            boostedRollCost = BRCost,
        });
    end);
end

--- Start listening for rolls
---
---@return nil
function RollOff:listenForRolls()
    -- Make sure the timer to cancel listening for rolls is cancelled
    if (self.rollListenerCancelTimerID) then
        GL:cancelTimer(self.rollListenerCancelTimerID);
    end

    if (self.listeningForRolls) then
        return;
    end

    self.listeningForRolls = true;

    Events:register("RollOffChatMsgSystemListener", "CHAT_MSG_SYSTEM", function (_, message)
        self:processRoll(message);
    end);
end

--- Unregister the CHAT_MSG_SYSTEM to stop listening for rolls
---
---@return nil
function RollOff:stopListeningForRolls()
    if (self.rollListenerCancelTimerID) then
        GL:cancelTimer(self.rollListenerCancelTimerID);
    end

    self.listeningForRolls = false;
    Events:unregister("RollOffChatMsgSystemListener");
end

--- Process an incoming roll (if it's valid!)
---
---@param message string
---@return nil
function RollOff:processRoll(message)
    -- We only track rolls when a rollof is actually in progress
    if (not RollOff.listeningForRolls) then
        return;
    end

    local Roll = false;
    for roller, roll, low, high in string.gmatch(message, GL.RollOff.rollPattern) do
        GL:debug(("Roll detected: %s rolls %s (%s-%s)"):format(roller, roll, low, high));

        roll = tonumber(roll) or 0;
        low = tonumber(low) or 0;
        high = tonumber(high) or 0;

        local rollerName = GL:groupMemberIdentity(GL:formatPlayerName(roller));

        local RollType = (function ()
            for _, RollType in pairs(GL.Settings:get("RollTracking.Brackets", {})) do
                if (low == RollType[2]
                    and high == RollType[3]
                ) then
                    return RollType;
                end
            end

            return false;
        end)();

        --- Check for boosted rolls
        if (not RollType
            and GL.BoostedRolls:enabled()
            and GL.BoostedRolls:available()
            and GL.BoostedRolls:isBoostedRoll(low, high)
        ) then
            local isAllowedRange;
            if (GL.BoostedRolls:importedFromSoftres()) then
                isAllowedRange = GL.BoostedRolls:softresRollOptionForRange(rollerName, self.CurrentRollOff.itemID, low, high) ~= nil;
            else
                local points = GL.BoostedRolls:getPoints(rollerName);
                isAllowedRange = low == GL.BoostedRolls:minBoostedRoll(points) and high == GL.BoostedRolls:maxBoostedRoll(points);
            end

            if (isAllowedRange) then
                RollType = {
                    [1] = GL.Settings:get("BoostedRolls.identifier", "BR"),
                    [4] = GL.Settings:get("BoostedRolls.priority", 1),
                };
            end
        end

        --- Check for SR+ rolls, the range depends on the player's plus on this item
        if (not RollType) then
            RollType = GL.SRPlus:classifyRoll(rollerName, self.CurrentRollOff.itemID, low, high) or false;
        end

        --- Invalid roll range provided
        if (not RollType
            and not GL.Settings:get("RollTracking.trackAll")
        ) then
            return;

        --- The roll type is not officially supported by any of the brackets, but since
        --- the master looter allows any kind of roll we need to make sure he can tell what range was used
        elseif (not RollType) then
            RollType = {};
            RollType[1] = ("%s-%s"):format(low, high);
            RollType[4] = 10;
        end

        --- Make sure the person who rolled is in our group
        for _, Player in pairs(GL.User:groupMembers()) do
            -- Rolls don't include a realm reference of any sort sadly
            if (GL:playerNamesMatch(rollerName, Player.name)) then
                Roll = {
                    player = GL:nameIsUnique(Player.name) and GL:formatPlayerName(Player.fqn) or roller, -- Make sure to not assume the wrong realm-specific name!
                    class = Player.class,
                    amount = roll,
                    min = low,
                    max = high,
                    time = GetServerTime(),
                    classification = RollType[1],
                    priority = RollType[4],
                };

                break;
            end
        end
    end

    if (not Roll) then
        return;
    end

    tinsert(self.CurrentRollOff.Rolls, Roll);

    -- The roll owner is authoritative: consume the Softres bad luck protection the roll's range belongs to
    if (self:startedByMe()
        and GL.BoostedRolls:consumedOnUse()
        and GL:iEquals(Roll.classification, GL.Settings:get("BoostedRolls.identifier", "BR"))
    ) then
        GL.BoostedRolls:consumeSoftresBonus(Roll.player, self.CurrentRollOff.itemID, Roll.min, Roll.max);
    end

    if (GL:playerNamesMatch(Roll.player, GL.User.fqn)
        or GL:playerNamesMatch(Roll.player, GL.User.name)
    ) then
        self:sendEquippedGearIfNeeded(self.CurrentRollOff.initiator);
    end

    local playerKey = self:gearPlayerKey(Roll.player);
    if (playerKey and self.EquippedGearByPlayer[playerKey] == nil) then
        self:queueInspectIfNeeded(Roll.player);
    end

    GL.Events:fire("GL.ROLLOFF_ROLL_ACCEPTED");

    self:refreshRollsTable();
end

--- Format roller name to display in the rolls table
---
---@param playerName string
---@param numberOfTimesRolledByPlayer int
---@return string
function RollOff:formatRollerName(playerName, numberOfTimesRolledByPlayer)
    -- If this isn't the player's first roll for the current item then we prefix
    -- the players name with the roll number like so: [#] PlayerName
    -- Prefixed so that long names being truncated can't hide the number
    if (numberOfTimesRolledByPlayer > 1) then
        playerName = ("[%s] %s"):format(numberOfTimesRolledByPlayer, playerName);
    end

    return playerName;
end

--- Format roll notes for the rolls table
---
---@param rollNotes table
---@return string
function RollOff:formatRollNotes(rollNotes)
    return table.concat(rollNotes, ", ");
end

--- Hash equipped gear (slot + dehydrated link) for comm deduplication.
---
---@param gear table<number, string>
---@return string
function RollOff:gearHash(gear)
    local Parts = {};

    for slot, link in pairs(gear) do
        table.insert(Parts, slot .. "=" .. link);
    end

    table.sort(Parts);

    return table.concat(Parts, ";");
end

--- Player key for EquippedGearByPlayer; nil when name-only and not unique in group.
---
---@param player string
---@return string|nil
function RollOff:gearPlayerKey(player)
    if (GL:empty(player)) then
        return nil;
    end

    if (not strfind(player, "-")
        and not GL:nameIsUnique(player)
    ) then
        return nil;
    end

    return GL:formatPlayerName(player, { includeRealm = "always", });
end

--- Send worn gear when it changed or the roll initiator changed.
---
---@param initiatorID string
---@return nil
function RollOff:sendEquippedGearIfNeeded(initiatorID)
    if (not initiatorID) then
        return;
    end

    local gear = GL:getEquippedGear(true, true);
    local hash = self:gearHash(gear);
    local knownSessionID = self.initiatorSessionIDs[initiatorID];

    -- Re-send when gear, initiator, or initiator's session changed
    local sessionChanged = knownSessionID ~= nil and knownSessionID ~= self.GearCache.sessionID;
    if (not sessionChanged
        and self.GearCache.hash == hash
        and self.GearCache.initiator == initiatorID
    ) then
        return;
    end

    GL.CommMessage.new({
        action = CommActions.broadcastEquippedGear,
        content = { s = gear, },
        channel = "GROUP",
    }):send();

    self.GearCache.hash = hash;
    self.GearCache.initiator = initiatorID;
    self.GearCache.sessionID = knownSessionID;
end

--- Store a player's worn gear along with the moment we learned about it.
---
---@param playerKey string
---@param Gear table
---@param wasInspected boolean|nil
---@return nil
function RollOff:storeGear(playerKey, Gear, wasInspected)
    self.EquippedGearByPlayer[playerKey] = Gear;
    self.GearWasInspectedByPlayer[playerKey] = wasInspected or nil;
    self.GearReceivedAt[playerKey] = GetServerTime();

    self:hintAtGearOverview(Gear);
end

--- Point people at the worn gear window, once per session, the first time gear rolls in.
---
---@param Gear table
---@return nil
function RollOff:hintAtGearOverview(Gear)
    if (self.gearOverviewHinted
        or type(Gear) ~= "table"
        or not next(Gear)
    ) then
        return;
    end

    self.gearOverviewHinted = true;

    GL:notice((L["Worn gear is coming in, type %s to see who's wearing what"]):format("|c00A79EFF/gl gear|r"));
end

--- Store a player's worn gear from addon comm.
---
---@param CommMessage CommMessage
---@return nil
function RollOff:receiveEquippedGear(CommMessage)
    local gear = CommMessage.content and CommMessage.content.s;

    if (type(gear) ~= "table") then
        return;
    end

    local playerKey = self:gearPlayerKey(CommMessage.Sender.fqn);
    if (not playerKey) then
        return;
    end

    self:storeGear(playerKey, gear);
    self:cancelInspectDelay(playerKey);
    self:abortInspect(playerKey);

    GL.Events:fire("GL.ROLLOFF_GEAR_RECEIVED", CommMessage.Sender.fqn);
end

--- Abort the inspect that's currently running for a player and move the queue along.
---
---@param playerKey string
---@return nil
function RollOff:abortInspect(playerKey)
    if (self.inspecting ~= playerKey) then
        return;
    end

    if (self.inspectTimerID) then
        GL:cancelTimer(self.inspectTimerID);
        self.inspectTimerID = nil;
    end

    if (ClearInspectPlayer) then
        ClearInspectPlayer();
    end

    self.inspecting = nil;
    self.inspectUnit = nil;
    self.inspectingPlayerFQN = nil;
    self:processInspectQueue();
end

--- Whether the user is allowed to share gear for the current roll.
---
---@return boolean
function RollOff:userCanShareEquippedGear()
    return GL.User.isInGroup
        and (self:startedByMe() or GL.User.isMasterLooter or GL.User.hasAssist);
end

--- Collect the gear we know for everyone who rolled, keyed by player.
---
---@return table|nil Nil when nothing is worth sharing
function RollOff:sharableGearPayload()
    local Payload = {};
    local hasAny = false;

    for _, Roll in pairs(self.CurrentRollOff.Rolls or {}) do
        local playerKey = self:gearPlayerKey(Roll.player);

        if (playerKey) then
            local gear = self.EquippedGearByPlayer[playerKey];

            if (type(gear) == "table" and next(gear)) then
                Payload[playerKey] = {
                    s = gear,
                    i = self.GearWasInspectedByPlayer[playerKey] or nil,
                };
                hasAny = true;
            end
        end
    end

    return hasAny and Payload or nil;
end

--- Broadcast known gear for all current rollers to the group (roll owner / ML / assist only).
---@return nil
function RollOff:shareEquippedGear()
    if (not GL.User.isInGroup) then
        return;
    end

    if (not self:userCanShareEquippedGear()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return;
    end

    local now = GetTime();
    if (self.lastGearShareAt and now - self.lastGearShareAt < 5) then
        GL:warning(L["Please wait a moment before sharing again"]);
        return;
    end

    local Payload = self:sharableGearPayload();
    if (not Payload) then
        GL:warning(L["No worn gear available to share"]);
        return;
    end

    GL.CommMessage.new({
        action = CommActions.shareEquippedGear,
        content = Payload,
        channel = "GROUP",
    }):send();

    self.lastGearShareAt = now;
end

--- Receive and merge gear shared by the roll owner; ignore senders without ML/assist.
---@param CommMessage CommMessage
---@return nil
function RollOff:receiveSharedEquippedGear(CommMessage)
    if (CommMessage.Sender.isSelf) then
        return;
    end

    -- GetRaidRosterInfo (used by the ML/assist checks) is raid-only, so the roll
    -- owner is our fallback: they're already the authority for this roll
    local senderStartedTheRoll = CommMessage.Sender.id ~= nil
        and CommMessage.Sender.id == self.CurrentRollOff.initiator;

    if (not senderStartedTheRoll) then
        local senderFQN = CommMessage.Sender.fqn or CommMessage.Sender.id;
        if (not GL.Player:isMasterLooter(senderFQN) and not GL.Player:hasAssist(senderFQN)) then
            return;
        end
    end

    local Payload = CommMessage.content;
    if (type(Payload) ~= "table") then
        return;
    end

    for playerKey, Data in pairs(Payload) do
        if (type(playerKey) == "string"
            and type(Data) == "table"
            and type(Data.s) == "table"
        ) then
            local existing = self.EquippedGearByPlayer[playerKey];
            -- Keep first-hand comm gear (non-nil, non-empty, not inspect-sourced)
            local isFirstHand = existing ~= nil
                and next(existing) ~= nil
                and not self.GearWasInspectedByPlayer[playerKey];

            if (not isFirstHand) then
                self:storeGear(playerKey, Data.s, Data.i);
                self:cancelInspectDelay(playerKey);
                self:abortInspect(playerKey);
                GL.Events:fire("GL.ROLLOFF_GEAR_RECEIVED", playerKey);
            end
        end
    end
end

--- Wipe inspect queue state (e.g. on rolloff start).
---@return nil
function RollOff:resetInspectState()
    if (self.inspectTimerID) then
        GL:cancelTimer(self.inspectTimerID);
        self.inspectTimerID = nil;
    end

    if (self.inspecting and ClearInspectPlayer) then
        ClearInspectPlayer();
    end

    self.inspectQueue = {};
    self.inspecting = nil;
    self.inspectUnit = nil;
    self.inspectingPlayerFQN = nil;

    for _, timerID in pairs(self.inspectDelayTimerByPlayerKey) do
        GL:cancelTimer(timerID);
    end
    self.inspectDelayTimerByPlayerKey = {};
end

--- Cancel a pending inspect delay for a player (comm arrived first).
---
---@param playerKey string
---@return nil
function RollOff:cancelInspectDelay(playerKey)
    local timerID = self.inspectDelayTimerByPlayerKey[playerKey];
    if (not timerID) then
        return;
    end

    GL:cancelTimer(timerID);
    self.inspectDelayTimerByPlayerKey[playerKey] = nil;
end

--- Register INSPECT_READY once.
---@return nil
function RollOff:registerInspectListener()
    if (self.inspectListenerRegistered) then
        return;
    end

    self.inspectListenerRegistered = GL.Events:register("RollOffInspectReady", "INSPECT_READY", function (_, guid)
        GL.RollOff:onInspectReady(guid);
    end);
end

--- Read worn gear from a unit into dehydrated slot links (skips shirt, tabard, ammo).
---
---@param unit string
---@return table<number, string>
function RollOff:readGearFromUnit(unit)
    local cosmeticSlots = { [4] = true, [19] = true, };
    local gear = {};

    if (not unit
        or (UnitExists and not UnitExists(unit))
    ) then
        return gear;
    end

    for slot = 0, 19 do
        if (slot ~= 0 and not cosmeticSlots[slot]) then
            local itemLink = GetInventoryItemLink(unit, slot);
            if (itemLink) then
                local dehydrated = GL:dehydrateItemLink(itemLink);
                if (dehydrated) then
                    gear[slot] = dehydrated;
                end
            end
        end
    end

    return gear;
end

--- Resolve a group unit token for inspect, or "player" for self.
---
---@param playerFQN string
---@return string|nil
function RollOff:inspectUnitForPlayer(playerFQN)
    if (GL:playerNamesMatch(playerFQN, GL.User.fqn)
        or GL:playerNamesMatch(playerFQN, GL.User.name)
    ) then
        return "player";
    end

    local playerKey = self:gearPlayerKey(playerFQN);
    if (not playerKey) then
        return nil;
    end

    if (IsInRaid()) then
        for i = 1, GetNumGroupMembers() do
            local unit = "raid" .. i;
            local name, realm = UnitName(unit);

            if (name) then
                local fqn = GL:addRealm(name, realm);
                if (self:gearPlayerKey(fqn) == playerKey) then
                    if (UnitIsVisible(unit) and UnitIsConnected(unit)) then
                        return unit;
                    end

                    return nil;
                end
            end
        end
    else
        for i = 1, GetNumGroupMembers() - 1 do
            local unit = "party" .. i;
            local name, realm = UnitName(unit);

            if (name) then
                local fqn = GL:addRealm(name, realm);
                if (self:gearPlayerKey(fqn) == playerKey) then
                    if (UnitIsVisible(unit) and UnitIsConnected(unit)) then
                        return unit;
                    end

                    return nil;
                end
            end
        end
    end

    return nil;
end

--- Queue inspect when comm gear is missing (non-Gargul rollers).
--- Waits briefly so Gargul comm can arrive first.
---
---@param playerFQN string
---@return nil
function RollOff:queueInspectIfNeeded(playerFQN)
    self:registerInspectListener();

    local playerKey = self:gearPlayerKey(playerFQN);
    if (not playerKey or self.EquippedGearByPlayer[playerKey] ~= nil) then
        return;
    end

    if (self.inspecting == playerKey) then
        return;
    end

    for _, queuedFQN in ipairs(self.inspectQueue) do
        if (self:gearPlayerKey(queuedFQN) == playerKey) then
            return;
        end
    end

    if (self.inspectDelayTimerByPlayerKey[playerKey]) then
        return;
    end

    local timerID = ("RollOff.inspectDelay.%s"):format(playerKey);
    self.inspectDelayTimerByPlayerKey[playerKey] = timerID;

    GL:after(2, timerID, function ()
        self.inspectDelayTimerByPlayerKey[playerKey] = nil;

        if (self.EquippedGearByPlayer[playerKey] ~= nil) then
            return;
        end

        for _, queuedFQN in ipairs(self.inspectQueue) do
            if (self:gearPlayerKey(queuedFQN) == playerKey) then
                return;
            end
        end

        table.insert(self.inspectQueue, playerFQN);
        self:processInspectQueue();
    end);
end

--- Mark inspect failed and continue the queue.
---
---@param playerKey string
---@param playerFQN string
---@return nil
function RollOff:finishInspectUnavailable(playerKey, playerFQN)
    self:storeGear(playerKey, {});

    if (self.inspecting == playerKey) then
        if (self.inspectTimerID) then
            GL:cancelTimer(self.inspectTimerID);
            self.inspectTimerID = nil;
        end

        if (ClearInspectPlayer) then
            ClearInspectPlayer();
        end
        self.inspecting = nil;
        self.inspectUnit = nil;
        self.inspectingPlayerFQN = nil;
    end

    GL.Events:fire("GL.ROLLOFF_GEAR_RECEIVED", playerFQN);
    self:processInspectQueue();
end

--- Process the next player in the inspect queue.
---@return nil
function RollOff:processInspectQueue()
    if (self.inspecting) then
        return;
    end

    local playerFQN = table.remove(self.inspectQueue, 1);
    if (not playerFQN) then
        return;
    end

    local playerKey = self:gearPlayerKey(playerFQN);
    if (not playerKey or self.EquippedGearByPlayer[playerKey] ~= nil) then
        self:processInspectQueue();
        return;
    end

    local unit = self:inspectUnitForPlayer(playerFQN);
    if (not unit) then
        self:finishInspectUnavailable(playerKey, playerFQN);
        return;
    end

    -- Own gear: read directly, no inspect API
    if (unit == "player") then
        self:storeGear(playerKey, self:readGearFromUnit("player"), true);
        GL.Events:fire("GL.ROLLOFF_GEAR_RECEIVED", playerFQN);
        self:processInspectQueue();
        return;
    end

    if (not CanInspect
        or not NotifyInspect
        or not ClearInspectPlayer
        or not CanInspect(unit)
    ) then
        self:finishInspectUnavailable(playerKey, playerFQN);
        return;
    end

    self.inspecting = playerKey;
    self.inspectUnit = unit;
    self.inspectingPlayerFQN = playerFQN;
    self.inspectTimerID = ("RollOff.inspectTimeout.%s"):format(playerKey);

    NotifyInspect(unit);

    GL:after(3, self.inspectTimerID, function ()
        if (self.inspecting ~= playerKey) then
            return;
        end

        self:finishInspectUnavailable(playerKey, playerFQN);
    end);
end

--- Store gear from a completed inspect.
---
---@param guid string
---@return nil
function RollOff:onInspectReady(guid)
    if (not self.inspecting or not self.inspectUnit) then
        return;
    end

    if (UnitGUID(self.inspectUnit) ~= guid) then
        return;
    end

    local playerKey = self.inspecting;
    local playerFQN = self.inspectingPlayerFQN;

    if (self.inspectTimerID) then
        GL:cancelTimer(self.inspectTimerID);
        self.inspectTimerID = nil;
    end

    if (self.EquippedGearByPlayer[playerKey] == nil) then
        self:storeGear(playerKey, self:readGearFromUnit(self.inspectUnit), true);
        GL.Events:fire("GL.ROLLOFF_GEAR_RECEIVED", playerFQN);
    end

    if (ClearInspectPlayer) then
        ClearInspectPlayer();
    end
    self.inspecting = nil;
    self.inspectUnit = nil;
    self.inspectingPlayerFQN = nil;

    self:processInspectQueue();
end

--- Up to two worn items relevant to the item being rolled off.
---
---@param player string
---@param itemLink string
---@return table<number, string|nil>
function RollOff:getRelevantGearForPlayer(player, itemLink)
    local relevantGear = {};
    local playerKey = self:gearPlayerKey(player);
    local gear = playerKey and self.EquippedGearByPlayer[playerKey];

    if (not gear) then
        return relevantGear;
    end

    local itemID = GL:getItemIDFromLink(itemLink) or GL:itemIDFromDehydratedLink(itemLink);
    if (not itemID) then
        return relevantGear;
    end

    local _, _, _, inventoryType = GL.GetItemInfoInstant(itemID);
    if (not inventoryType) then
        return relevantGear;
    end

    local slots = GL.Data.Constants.ItemSlotTable[inventoryType];
    if (not slots) then
        return relevantGear;
    end

    -- For any weapon-slot item always show both mainhand and offhand
    for _, s in ipairs(slots) do
        if (s == 16 or s == 17) then
            slots = { 16, 17, };
            break;
        end
    end

    for i = 1, math.min(2, #slots) do
        relevantGear[i] = gear[slots[i]];
    end

    return relevantGear;
end

--- Resolve the gear widgets for a roll entry: the two relevant item slots, whether
--- we know anything at all about this player's gear, and the icon alpha.
--- Used by both the MasterLooterUI table and the RollerUI roll tracker so the two stay in sync.
---
---@param Entry table An entry produced by buildSortedRollData
---@return table { leftLink, rightLink, placeholder, hasGear, alpha, playerKey }
function RollOff:gearDisplayForRollEntry(Entry)
    local RelevantGear = Entry.relevantGear or {};
    local leftLink, rightLink = RelevantGear[1], RelevantGear[2];

    -- Single item: show it in the right slot so it sits next to the "..." toggle
    if (leftLink and not rightLink) then
        leftLink, rightLink = nil, leftLink;
    end

    local playerKey = self:gearPlayerKey(Entry.player);
    local gear = playerKey and self.EquippedGearByPlayer[playerKey];
    local hasGear = false;

    if (type(gear) == "table") then
        for _, link in pairs(gear) do
            if (not GL:empty(link)) then
                hasGear = true;
                break;
            end
        end
    end

    return {
        leftLink = leftLink,
        rightLink = rightLink,

        -- We know what they're wearing, the rolled item just has nothing to compare
        -- against (crafting patterns, recipes, or an empty slot on their end)
        placeholder = hasGear and not rightLink,

        hasGear = hasGear,
        alpha = (playerKey and self.GearWasInspectedByPlayer[playerKey]) and .6 or 1,
        playerKey = playerKey,
    };
end

--- Build an enriched, priority-sorted array of roll entries.
--- Used by both the MasterLooterUI table and the RollerUI roll tracker.
---
---@return table[] Array of { player, displayName, class, amount, plusOnes, plusOnesRaw, classification, sortPriority, rollNotes }
function RollOff:buildSortedRollData()
    local Rolls = self.CurrentRollOff.Rolls;
    local NumberOfRollsPerPlayer = {};
    local EnrichedRolls = {};

    local importedFromDFTOrRRobin = GL.TMB:wasImportedFromDFT() or GL.TMB:wasImportedFromRRobin();
    local sortByTMBWishlist = GL.Settings:get("RollTracking.sortByTMBWishlist");
    local sortByTMBPrio = GL.Settings:get("RollTracking.sortByTMBPrio");
    local sortByPlusOne = GL.Settings:get("RollTracking.sortByPlusOne");

    for _, Roll in pairs(Rolls) do
        local playerName = GL:disambiguateName(Roll.player);

        NumberOfRollsPerPlayer[playerName] = NumberOfRollsPerPlayer[playerName] or 0;
        NumberOfRollsPerPlayer[playerName] = NumberOfRollsPerPlayer[playerName] + 1;

        local numberOfTimesRolledByPlayer = NumberOfRollsPerPlayer[playerName];
        local rollPriority = (Roll.priority or 1) + 10000;

        local rollNotes = {};
        local normalizedPlayerName = strlower(GL:disambiguateName(playerName));

        if (GL.SoftRes:itemIDIsReservedByPlayer(self.CurrentRollOff.itemID, normalizedPlayerName)) then
            if (GL.Settings:get("RollTracking.sortBySoftRes")) then
                rollPriority = 1;
            end

            local numberOfReserves = GL.SoftRes:playerReservesOnItem(self.CurrentRollOff.itemID, normalizedPlayerName) or 0;

            if (numberOfReserves > 0) then
                if (numberOfReserves > 1) then
                    tinsert(rollNotes, ("|c00F48CBA" .. L["SR [%sx]"] .. "|r"):format(numberOfReserves));
                else
                    tinsert(rollNotes, ("|c00F48CBA%s|r"):format(L["SR"]));
                end
            end

            local Details = GL.SoftRes:getDetailsForPlayer(normalizedPlayerName);
            local softResNote = Details.note or "";
            if (not GL:empty(softResNote)) then
                tinsert(rollNotes, ("|cFFDDDDDD%s|r"):format(strsub(softResNote, 1, 20)));
            end
        end

        local srplusNote = GL.SRPlus:rollNoteFor(normalizedPlayerName, self.CurrentRollOff.itemID);
        if (srplusNote) then
            if (GL.Settings:get("RollTracking.sortBySoftRes")) then
                rollPriority = 1;
            end

            tinsert(rollNotes, srplusNote);
        end

        local TMBData = TMB:byItemIDAndPlayer(self.CurrentRollOff.itemID, GL:formatPlayerName(playerName, { includeRealm = "always", decorator = strlower, }));

        if (TMBData) then
            local TopEntry = false;

            for _, Entry in pairs(TMBData) do
                (function ()
                    if (not TopEntry) then
                        TopEntry = Entry;
                        return;
                    end

                    if (TopEntry.type == GL.Data.Constants.tmbTypePrio
                        and Entry.type == GL.Data.Constants.tmbTypeWish
                    ) then
                        return;
                    end

                    if (TopEntry.type == GL.Data.Constants.tmbTypeWish
                        and Entry.type == GL.Data.Constants.tmbTypePrio
                    ) then
                        TopEntry = Entry;
                        return;
                    end

                    if ((importedFromDFTOrRRobin and Entry.prio > TopEntry.prio)
                        or (not importedFromDFTOrRRobin and Entry.prio < TopEntry.prio)
                    ) then
                        TopEntry = Entry;
                        return;
                    end
                end)();
            end

            if (TopEntry) then
                if (TopEntry.type == GL.Data.Constants.tmbTypePrio) then
                    if (sortByTMBPrio) then
                        rollPriority = 2;

                        if (importedFromDFTOrRRobin) then
                            rollPriority = rollPriority - TopEntry.prio;
                        else
                            rollPriority = rollPriority + TopEntry.prio;
                        end
                    end

                    tinsert(rollNotes, ("|c00FF7C0A" .. L["Prio [%s]"] .. "|r"):format(TopEntry.prio));
                else
                    if (sortByTMBWishlist) then
                        rollPriority = 3;
                        rollPriority = rollPriority + TopEntry.prio;
                    end

                    tinsert(rollNotes, ("|c00FFFFFF" .. L["Wish [%s]"] .. "|r"):format(TopEntry.prio));
                end
            end
        end

        local class = Roll.class;
        local plusOnes = GL.PlusOnes:getPlusOnes(playerName);

        table.insert(EnrichedRolls, {
            player = Roll.player,
            displayName = self:formatRollerName(playerName, numberOfTimesRolledByPlayer),
            class = class,
            amount = Roll.amount,
            plusOnes = plusOnes,
            plusOnesRaw = plusOnes or 0,
            votes = GL.LootCouncil:votesFor(Roll.player),
            classification = Roll.classification,
            sortPriority = rollPriority,
            rollNotes = rollNotes,
            relevantGear = self:getRelevantGearForPlayer(Roll.player, self.CurrentRollOff.itemLink),
        });
    end

    local sortByVotes = GL.LootCouncil:sortByVotes();

    table.sort(EnrichedRolls, function (a, b)
        if (sortByVotes and a.votes ~= b.votes) then
            return a.votes > b.votes;
        end

        if (a.sortPriority ~= b.sortPriority) then
            return a.sortPriority < b.sortPriority;
        end

        if (sortByPlusOne and sortByPlusOne ~= 0) then
            if (a.plusOnesRaw ~= b.plusOnesRaw) then
                if (sortByPlusOne == "ASC") then
                    return a.plusOnesRaw < b.plusOnesRaw;
                else
                    return a.plusOnesRaw > b.plusOnesRaw;
                end
            end
        end

        return a.amount > b.amount;
    end);

    return EnrichedRolls;
end

-- Whenever a new roll comes in we need to refresh
-- the rolls table to make sure it actually shows up
function RollOff:refreshRollsTable()
    local RollsTable = GL.Interface:get(GL.MasterLooterUI, "Table.Players");

    if (not RollsTable) then
        return;
    end

    -- The votes column and sort order depend on the loot council session
    local columnsKey = ("%s%s"):format(tostring(GL.LootCouncil:active()), tostring(GL.LootCouncil:sortByVotes()));
    if (GL.MasterLooterUI.columnsKey ~= columnsKey) then
        RollsTable:SetDisplayCols(GL.MasterLooterUI:tableColumns());
    end

    -- Remember the selected player, a late vote can change the order
    local selectedPlayer;
    local selectedRow = RollsTable:GetSelection();
    if (selectedRow) then
        local SelectedData = RollsTable:GetRow(selectedRow);
        selectedPlayer = SelectedData and SelectedData.cols and SelectedData.cols[1] and SelectedData.cols[1].value;
    end

    local EnrichedRolls = self:buildSortedRollData();
    local RollTableData = {};

    for _, Entry in pairs(EnrichedRolls) do
        local Gear = self:gearDisplayForRollEntry(Entry);

        local Row = {
            cols = {
                {
                    value = Entry.displayName,
                    color = GL:classRGBAColor(Entry.class),
                },
                {
                    value = Entry.amount,
                    color = GL:classRGBAColor(Entry.class),
                },
                {
                    value = GL:higherThanZero(Entry.plusOnes) and L["+"] .. Entry.plusOnes or "",
                    color = GL:classRGBAColor(Entry.class),
                },
                {
                    value = Entry.classification,
                    color = GL:classRGBAColor(Entry.class),
                },
                {
                    value = self:formatRollNotes(Entry.rollNotes),
                    color = GL:classRGBAColor(Entry.class),
                },
                {
                    value = Entry.votes > 0 and Entry.votes or "",
                    color = GL:classRGBAColor(Entry.class),
                    _player = Entry.player,
                },
                {
                    value = Entry.sortPriority,
                },
                {
                    value = Entry.plusOnesRaw,
                },
                {
                    value = Entry.votes,
                },
                {
                    value = Gear.leftLink,
                    _alpha = Gear.alpha,
                },
                {
                    value = Gear.rightLink,
                    _alpha = Gear.alpha,
                    _placeholder = Gear.placeholder or nil,
                },
                {
                    value = Gear.hasGear and GL.Data.Constants.GearPanelToggle.label or "",
                    _tooltip = L["Show all worn items"],
                    _playerFQN = Gear.hasGear and Entry.player or nil,
                },
            },
        };
        tinsert(RollTableData, Row);
    end

    RollsTable:SetData(RollTableData);
    RollsTable:SortData();

    if (selectedPlayer) then
        local selection;
        for realrow, rowData in ipairs(RollTableData) do
            if (rowData.cols[1].value == selectedPlayer) then
                selection = realrow;
                break;
            end
        end

        RollsTable:SetSelection(selection);
    end
end

-- Reset the last rolloff. This happens when the master looter
-- awards an item or when he clicks the "clear" button in the UI
function RollOff:reset()
    -- All we need to do is reset the itemLink and let self:start() take care of the rest
    self.CurrentRollOff.itemLink = "";
end
