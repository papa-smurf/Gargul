local L = Gargul_L;

---@type GL
local _, GL = ...;

local DB = GL.DB; ---@type DB
local SoftRes = GL.SoftRes; ---@type SoftRes
local Session = GL.SoftResSession; ---@type SoftResSession
local CommActions = GL.Data.Constants.Comm.Actions; ---@type CommActions

local sameItems = Session.Internals.sameItems;
local toClass = Session.Internals.toClass;
local toPositiveInteger = Session.Internals.toPositiveInteger;

--[[ CONSTANTS ]]
local MAX_ITEMS_PER_PLAYER = Session.Internals.MAX_ITEMS_PER_PLAYER;
local SHARE_DELAY = 3;
local FULL_LIST_DELAY = 20;
local ANSWER_TIMEOUT = 8;
local HANDOVER_TIMEOUT = 60;

--- Sharing soft-reserves and sessions with the group, and what we do with those of others

--[[ HELPERS ]]

--- A stored soft-reserve entry from data someone sent us
---
---@param Raw any
---@return table|nil
local function toEntry(Raw)
    if (type(Raw) ~= "table" or type(Raw.name) ~= "string" or Raw.name == "" or type(Raw.Items) ~= "table") then
        return nil;
    end

    local Items = {};
    for _, itemID in ipairs(Raw.Items) do
        itemID = toPositiveInteger(itemID);

        if (itemID and #Items < MAX_ITEMS_PER_PLAYER) then
            table.insert(Items, itemID);
        end
    end

    local ItemNotes = {};
    for itemID, note in pairs(type(Raw.ItemNotes) == "table" and Raw.ItemNotes or {}) do
        if (type(note) == "string") then
            ItemNotes[tostring(itemID)] = note;
        end
    end

    return {
        name = Raw.name,
        class = toClass(Raw.class),
        note = type(Raw.note) == "string" and Raw.note or "",
        plusOnes = tonumber(Raw.plusOnes) or 0,
        reserveLimit = toPositiveInteger(Raw.reserveLimit),
        Items = Items,
        ItemNotes = next(ItemNotes) and ItemNotes or nil,
    };
end

---@param Raw any
---@return table|nil
local function toChange(Raw)
    if (type(Raw) ~= "table") then
        return nil;
    end

    return {
        by = type(Raw.by) == "string" and Raw.by or "?",
        at = tonumber(Raw.at) or 0,
        Original = toEntry(Raw.Original) or false,
    };
end

---@param Raw any
---@return table|nil
local function toState(Raw)
    if (type(Raw) ~= "table" or type(Raw.host) ~= "string" or Raw.host == "") then
        return nil;
    end

    return {
        id = tostring(Raw.id or ""),
        host = Raw.host,
        maxReserves = toPositiveInteger(Raw.maxReserves, MAX_ITEMS_PER_PLAYER) or 1,
        maxPerItem = toPositiveInteger(Raw.maxPerItem, MAX_ITEMS_PER_PLAYER) or 1,
        endsAt = toPositiveInteger(Raw.endsAt),
        openedAt = tonumber(Raw.openedAt) or 0,
        locked = Raw.locked == true,
        hideReserves = Raw.hideReserves == true,
        note = type(Raw.note) == "string" and Raw.note or "",
    };
end

--- Changes travel as a list, their names keep the original spelling
---
---@param Raw any
---@return table
local function toChanges(Raw)
    local Changes = {};

    for _, Entry in pairs(type(Raw) == "table" and Raw or {}) do
        local Change = toChange(Entry);

        if (Change and type(Entry.name) == "string" and Entry.name ~= "") then
            Changes[GL:playerNameKey(Entry.name)] = Change;
        end
    end

    return Changes;
end

--[[ SHARING ]]

--- The current list as a Gargul export. Older versions read it like any softres.it export
---
---@return string|nil
function Session:shareString()
    local MetaData = DB:get("SoftRes.MetaData", {});

    if (MetaData.partial) then
        return nil;
    end

    if (self:revision() < 1) then
        return MetaData.importString;
    end

    if (self.ShareCache) then
        return self.ShareCache;
    end

    -- The imported export keeps its hard-reserves, bonus rolls and anything else that's in there
    local Data = SoftRes:decodeGargulData(MetaData.importString) or { metadata = {}, };
    local State = self:current();
    local PlayerMap = MetaData.playerMap or {};

    Data.softreserves = {};
    for _, Entry in ipairs(DB:get("SoftRes.SoftReserves", {})) do
        local Items = {};

        for order, itemID in ipairs(Entry.Items or {}) do
            table.insert(Items, { id = itemID, order = order, note = (Entry.ItemNotes or {})[tostring(itemID)], });
        end

        if (#Items > 0) then
            table.insert(Data.softreserves, {
                name = Entry.name,
                class = toClass(Entry.class or GL.Player:classByName(Entry.name, "priest")),
                note = Entry.note or "",
                plusOnes = tonumber(Entry.plusOnes) or 0,
                maxReserves = tonumber(Entry.reserveLimit) or (State and State.maxReserves) or nil,
                items = Items,
            });
        end
    end

    if (type(Data.hardreserves) ~= "table") then
        Data.hardreserves = GL:cloneTable(DB:get("SoftRes.HardReserves", {}));
    end

    -- Reserves have the fixed names, so bonus rolls need them too
    local FixedNames = {};
    for softResName, playerName in pairs(PlayerMap) do
        FixedNames[strlower(softResName)] = playerName;
    end
    for _, Entry in pairs(type(Data.bonusrolls) == "table" and Data.bonusrolls or {}) do
        Entry.name = FixedNames[strlower(tostring(Entry.name or ""))] or Entry.name;
    end

    local Changes = {};
    for key, Change in pairs(MetaData.partial and {} or DB:get("SoftRes.Changes", {})) do
        table.insert(Changes, { name = key, by = Change.by, at = Change.at, Original = Change.Original or nil, });
    end

    local Metadata = Data.metadata;
    Metadata.id = MetaData.id;
    Metadata.url = MetaData.url or ""; -- Older versions make up a softres.it link without this
    Metadata.created_at = MetaData.createdAt or MetaData.importedAt;
    Metadata.updated_at = MetaData.updatedAt;
    Metadata.updatedAt = nil;
    Metadata.lockedAt = tonumber(MetaData.lockedAt) or 0;
    Metadata.hidden = self:isHidden();
    Metadata.note = State and not GL:empty(State.note) and State.note or MetaData.note or "";
    Metadata.gargul = {
        revision = self:revision(),
        changedAt = MetaData.changedAt,
        inGame = MetaData.inGame == true,
        generatedID = MetaData.generatedID == true,
        sheetNote = MetaData.note or "",
        playerMap = PlayerMap,
        Session = State and toState(State) or nil,
        Changes = Changes,
    };

    local LibDeflate = LibStub:GetLibrary("LibDeflate");
    local success, encoded = pcall(function ()
        return GL.Base64.encode((LibDeflate:CompressZlib(GL.JSON:encode(Data))));
    end);

    if (not success or GL:empty(encoded)) then
        return nil;
    end

    self.ShareCache = encoded;

    return encoded;
end

--- Send the full list
---
---@param recipient? string The whole group by default
---@return boolean
function Session:sendList(recipient)
    local content = self:shareString();

    if (GL:empty(content)) then
        return false;
    end

    GL.CommMessage.new({
        action = CommActions.broadcastSoftRes,
        content = content,
        channel = recipient and "WHISPER" or "GROUP",
        recipient = recipient,
    }):send();

    return true;
end

--- Tell others there's a hidden session, without anyone's reserves but their own
---
---@param recipient? string The whole group by default
---@return nil
function Session:sendState(recipient)
    local Own;

    -- Only the host knows everyone's reserves
    if (recipient and self:knowsAllReserves()) then
        Own = self:entryFor(GL:playerNameKey(GL:disambiguateName(recipient))) or false;
    end

    GL.CommMessage.new({
        action = CommActions.broadcastSoftResSession,
        content = {
            id = DB:get("SoftRes.MetaData.id"),
            revision = self:revision(),
            inGame = DB:get("SoftRes.MetaData.inGame") == true,
            generatedID = DB:get("SoftRes.MetaData.generatedID") == true,
            url = DB:get("SoftRes.MetaData.url"),
            empty = self:knowsAllReserves() and GL:empty(DB:get("SoftRes.SoftReserves")),
            Session = toState(self:current()),
            HardReserves = DB:get("SoftRes.HardReserves", {}),
            Own = Own,
        },
        channel = recipient and "WHISPER" or "GROUP",
        recipient = recipient,
    }):send();
end

--- Tell others a session is over because other soft-reserves took its place
---
---@param listID string
---@param sessionID string
---@param recipient? string The whole group by default
---@return nil
function Session:sendReplaced(listID, sessionID, recipient)
    GL.CommMessage.new({
        action = CommActions.broadcastSoftResSession,
        content = { id = listID, session = sessionID, closed = true, replaced = true, },
        channel = recipient and "WHISPER" or "GROUP",
        recipient = recipient,
    }):send();
end

--- Send the whole list, or just the session when it's hidden
---
---@return nil
function Session:shareAll()
    if (not GL.User.isInGroup or not SoftRes:userIsAllowedToBroadcast()) then
        return;
    end

    GL:cancelTimer({ "SoftResSessionShare", "SoftResSessionFullList", });
    DB.SoftRes.Unshared = nil;
    DB.SoftRes.unsharedFrom = nil;
    DB.SoftRes.needsFullShare = nil;

    if (self:isHidden()) then
        self:sendState();
        return;
    end

    self:sendList();
end

--- Changes are sent together, a few seconds after the first one
---
---@param key string
---@param viaAddon? boolean
---@return nil
function Session:queueShare(key, viaAddon)
    if (GL:empty(DB.SoftRes.Unshared)) then
        DB.SoftRes.Unshared = {};
        DB.SoftRes.unsharedFrom = self:revision();
    end

    DB.SoftRes.Unshared[key] = viaAddon and "addon" or "host";

    if (GL.Timers.SoftResSessionShare) then
        return;
    end

    GL:after(SHARE_DELAY, "SoftResSessionShare", function ()
        self:shareChanges();
    end);
end

--- Send only the players whose reserves changed
---
---@return nil
function Session:shareChanges()
    local Unshared = DB:get("SoftRes.Unshared") or {};
    local previous = DB:get("SoftRes.unsharedFrom") or 0;
    local needsFullShare = DB:get("SoftRes.needsFullShare");

    -- Kept until we're allowed to: others don't accept it from us now
    if (GL:empty(Unshared) or (GL.User.isInGroup and not SoftRes:userIsAllowedToBroadcast())) then
        return;
    end

    DB.SoftRes.Unshared = nil;
    DB.SoftRes.unsharedFrom = nil;
    DB.SoftRes.needsFullShare = nil;

    -- Whoever joins later asks for the full list
    if (not GL.User.isInGroup) then
        return;
    end

    if (self:hidesReserves()) then
        local Members = SoftRes:groupMembersByKey();

        for key, source in pairs(Unshared) do
            local fqn = Members[key];

            if (source ~= "addon" and fqn and GL:unitIsConnected(fqn) and not GL:playerNamesMatch(fqn, GL.User.fqn)) then
                self:sendState(fqn);
            end
        end

        return;
    end

    if (not self:isShared()) then
        return;
    end

    if (needsFullShare) then
        self:sendList();
        return;
    end

    local Players = {};
    for key in pairs(Unshared) do
        table.insert(Players, {
            name = key,
            Entry = self:entryFor(key),
            Change = (DB:get("SoftRes.Changes") or {})[key],
        });
    end

    GL.CommMessage.new({
        action = CommActions.broadcastSoftResChanges,
        content = {
            id = DB:get("SoftRes.MetaData.id"),
            session = self:current() and self:current().id or nil,
            previous = previous,
            revision = self:revision(),
            at = DB:get("SoftRes.MetaData.changedAt"),
            Players = Players,
        },
        channel = "GROUP",
    }):send();

    self:queueFullList();
end

--- Older versions only read full lists, so they get one after the last edit. Locking a session sends it already
---
---@return nil
function Session:queueFullList()
    local id = DB:get("SoftRes.MetaData.id");

    GL:after(FULL_LIST_DELAY, "SoftResSessionFullList", function ()
        if (id ~= DB:get("SoftRes.MetaData.id")
            or self:isOpen()
            or self:isMarkedHidden()
            or not self:isShared()
            or not GL:empty(DB:get("SoftRes.Unshared")) -- Sharing those brings us back here
            or not GL.User.isInGroup
            or not SoftRes:userIsAllowedToBroadcast()
        ) then
            return;
        end

        self:sendList();
    end);
end

--- We missed something: ask for the full list, not everyone at the same moment
---
---@param recipient string
---@return nil
function Session:requestList(recipient)
    if (GL.Timers.SoftResSessionRequest) then
        return;
    end

    GL:after(math.random(5, 50) / 10, "SoftResSessionRequest", function ()
        GL.CommMessage.new({
            action = CommActions.requestSoftResData,
            content = SoftRes:requestContent(),
            channel = "WHISPER",
            recipient = recipient,
        }):send();
    end);
end

--- Someone asks for our list
---
---@param sender string
---@param Content table See SoftRes:requestContent
---@return nil
function Session:reply(sender, Content)
    if (self:hidesReserves()) then
        self:sendState(sender);
        return;
    end

    if (not self:isShared()) then
        return;
    end

    if (not GL:empty(Content.currentSoftResID) and Content.currentSoftResID == DB:get("SoftRes.MetaData.id") and not Content.partial) then
        local revision = tonumber(Content.revision);
        local updatedAt = tonumber(Content.softResDataUpdatedAt) or 0;

        -- They already have what we have, or something newer. Older versions only send a date
        if (revision and revision ~= self:revision()) then
            if (revision > self:revision()) then
                return;
            end
        elseif (updatedAt > 0 and updatedAt >= (tonumber(DB:get("SoftRes.MetaData.updatedAt")) or 0)) then
            return;
        end
    end

    self:sendList(sender);
end

--[[ RECEIVING ]]

--- Did we import this list ourselves? Hidden sessions of others don't count
---
---@return boolean
function Session:isOwnImport()
    return SoftRes:available()
        and DB:get("SoftRes.MetaData.importedBySelf") == true
        and not DB:get("SoftRes.MetaData.partial");
end

--- Our soft-reserves win from those of someone we outrank, so whoever took theirs gets ours back
---
---@param sender string
---@return nil
function Session:shareAgain(sender)
    if (self:outranks(GL.User.fqn, sender) and (self:isShared() or self:hidesReserves())) then
        self:shareAll();
    end
end

--- Someone else's list would replace a session of our own, or a list we imported: ask first if we'd lose something
---
---@param id string
---@param CommMessage CommMessage
---@param apply function
---@param isHidden? boolean We'd only get our own reserves
---@return nil
function Session:offer(id, CommMessage, apply, isHidden)
    local sender = CommMessage.senderFqn;
    local isBroadcast = CommMessage.channel ~= nil and CommMessage.channel ~= "WHISPER";
    local isOwn = self:isOwn();
    local isOwnImport = self:isOwnImport();

    -- The whole group uses theirs now. Whispers are answers to a request, those can be an old list
    if (isOwn and isBroadcast and self:outranks(sender, GL.User.fqn)) then
        self.Offer = nil; -- A question that's still open is about what we just lost
        self:loseSession(sender);
        apply();
        return;
    end

    if ((isOwn or isOwnImport) and self.Declined[id]) then
        if (isBroadcast) then
            self:shareAgain(sender);
        end

        return;
    end

    -- The full list of a hidden session we were asked about replaces that question
    local isAsked = self.Offer ~= nil and self.Offer.id == id;
    if (not isOwn and not (isOwnImport and (isHidden or isAsked or self:outranks(GL.User.fqn, sender)))) then
        self.Offer = nil;
        apply();
        return;
    end

    -- Only the latest one matters while we're in combat or haven't answered
    local isWaiting = self.Offer ~= nil;
    self.Offer = { id = id, sender = sender, apply = apply, isHidden = isHidden, };

    if (isWaiting) then
        return;
    end

    GL:afterCombatDo(function ()
        if (not self.Offer) then
            return;
        end

        local question = self:isOwn()
            and L["%s is sharing other soft-reserves. Replace your own session with those?"]
            or self.Offer.isHidden and L["%s started a soft-reserve session. Replace the soft-reserves you imported?"]
            or L["%s is sharing other soft-reserves. Replace the ones you imported?"];

        GL.Interface.Dialogs.PopupDialog:open({
            question = question:format(GL:formatPlayerName(self.Offer.sender, { colorize = true, })),
            OnYes = function ()
                local Offer = self.Offer;
                self.Offer = nil;

                if (Offer) then
                    Offer.apply();
                end
            end,
            OnNo = function ()
                local Offer = self.Offer;
                self.Offer = nil;

                if (Offer) then
                    self.Declined[Offer.id] = true;
                    self:shareAgain(Offer.sender);
                end
            end,
            -- Closed without an answer: ask again next time
            OnClose = function ()
                self.Offer = nil;
            end,
        });
    end);
end

--- A list came in. Handles everything that has to do with sessions and in-game changes
---
---@param Data? table The decoded export, nil when it isn't one
---@param importString string
---@param CommMessage CommMessage
---@return boolean handled
function Session:receiveList(Data, importString, CommMessage)
    local sender = CommMessage.senderFqn;
    local Metadata = Data and Data.metadata or {};
    local Shared = type(Metadata.gargul) == "table" and Metadata.gargul or nil;
    local id = tostring(Metadata.id or "");
    local isSameList = id ~= "" and id == DB:get("SoftRes.MetaData.id");

    if (Shared) then
        if (not self:trusts(sender)) then
            return true;
        end

        local State = toState(Shared.Session);
        if (State and self:wasReplaced(id, State.id, sender)) then
            return true;
        end

        if (not isSameList) then
            self:offer(id, CommMessage, function ()
                self:applyList(Data, importString, sender);
            end);

            return true;
        end

        -- Someone sending us our own session has nothing new
        local isOurs = self:isHost() and State ~= nil and GL:playerNamesMatch(State.host, GL.User.fqn);

        if (not isOurs and (tonumber(Shared.revision) or 0) > self:revision()) then
            local isTakenOver = self:isHost() and State ~= nil and State.id == self:current().id;
            local Entries = isTakenOver and self:entriesByKey() or nil;

            self:applyList(Data, importString, sender);

            if (Entries) then
                self:handOver(Entries);
            end
        end

        return true;
    end

    -- The sender doesn't have the in-game changes we know about
    if (isSameList and self:revision() > 0) then
        local updatedAt = tonumber(Metadata.updated_at or Metadata.updatedAt) or 0;

        if (updatedAt <= (tonumber(DB:get("SoftRes.MetaData.updatedAt")) or 0)) then
            return true;
        end
    end

    if (not self:isOwn() and (isSameList or not self:isOwnImport())) then
        return false;
    end

    self:offer(id, CommMessage, function ()
        SoftRes:import(importString);
    end);

    return true;
end

---@return table<string, table>
function Session:entriesByKey()
    local Entries = {};

    for _, Entry in pairs(DB:get("SoftRes.SoftReserves") or {}) do
        local key = GL:playerNameKey(Entry.name);
        Entries[key] = Entries[key] or self:entryFor(key);
    end

    return Entries;
end

--- Someone took over our session: send them what they didn't know about yet, e.g. a reserve we accepted just before
---
---@param Before table<string, table> What we had, see entriesByKey
---@return nil
function Session:handOver(Before)
    local After = self:entriesByKey();
    local Players = {};

    for key, Entry in pairs(Before) do
        if (not sameItems(Entry.Items, After[key] and After[key].Items)) then
            table.insert(Players, { name = key, Entry = Entry, });
        end
    end
    for key in pairs(After) do
        if (not Before[key]) then
            table.insert(Players, { name = key, });
        end
    end

    if (#Players < 1) then
        return;
    end

    GL.CommMessage.new({
        action = CommActions.broadcastSoftResChanges,
        content = { id = DB:get("SoftRes.MetaData.id"), session = self:current().id, handover = true, Players = Players, },
        channel = "WHISPER",
        recipient = self:current().host,
    }):send();
end

--- The previous host has changes from before we took over. Whatever changed since then is newer
---
---@param Content table
---@param sender string
---@return nil
function Session:receiveHandover(Content, sender)
    local TakenOver = self.TakenOver;

    if (not TakenOver
        or not self:isHost()
        or self:current().id ~= TakenOver.session
        or Content.session ~= TakenOver.session
        or not GL:playerNamesMatch(TakenOver.from, sender)
        or GetServerTime() - TakenOver.at > HANDOVER_TIMEOUT
    ) then
        return;
    end

    for _, Player in pairs(Content.Players) do
        if (type(Player) == "table" and type(Player.name) == "string" and Player.name ~= "") then
            local key = GL:playerNameKey(Player.name);
            local Entry = toEntry(Player.Entry);

            if (not TakenOver.Changed[key]) then
                self:store(Entry and Entry.name or Player.name, Entry and Entry.Items or {}, sender, true);
            end
        end
    end
end

--- What we know before something new comes in, to tell what's worth an alert
---
---@return table
function Session:snapshot()
    local lastChange = 0;

    for _, Change in pairs(DB:get("SoftRes.Changes") or {}) do
        lastChange = math.max(lastChange, tonumber(Change.at) or 0);
    end

    return {
        id = DB:get("SoftRes.MetaData.id"),
        importedAt = DB:get("SoftRes.MetaData.importedAt"),
        importedBySelf = DB:get("SoftRes.MetaData.importedBySelf"),
        State = self:current(),
        isHost = self:isHost(),
        createdBySelf = self:isOwn(),
        isOpen = self:isOpen(),
        lastChange = lastChange,
    };
end

--- Use a list with a session or in-game changes that someone shared
---
---@param Data table
---@param importString string
---@param sender string
---@return nil
function Session:applyList(Data, importString, sender)
    local Before = self:snapshot();
    local Shared = Data.metadata.gargul;
    local List = SoftRes:readGargulData(Data, importString);
    local MetaData = List.MetaData;
    local isSameList = MetaData.id == Before.id;
    local State = toState(Shared.Session);

    MetaData.revision = tonumber(Shared.revision) or 1;
    MetaData.changedAt = tonumber(Shared.changedAt) or GetServerTime();
    MetaData.inGame = Shared.inGame == true or nil;
    MetaData.generatedID = Shared.generatedID == true or nil;
    MetaData.note = type(Shared.sheetNote) == "string" and Shared.sheetNote or MetaData.note;
    MetaData.playerMap = type(Shared.playerMap) == "table" and Shared.playerMap or {};

    if (isSameList) then
        MetaData.importedAt = Before.importedAt or MetaData.importedAt;
        MetaData.importedBySelf = Before.importedBySelf;
    end

    if (State) then
        State.createdBySelf = isSameList and Before.createdBySelf or nil;

        -- The session's limit was sent along for older versions
        for _, Entry in ipairs(List.SoftReserves) do
            if (Entry.reserveLimit == State.maxReserves) then
                Entry.reserveLimit = nil;
            end
        end
    end

    DB:set("SoftRes", {
        SoftReserves = List.SoftReserves,
        HardReserves = List.HardReserves,
        MetaData = MetaData,
        Session = State,
        Changes = toChanges(Shared.Changes),
    });
    SoftRes:rememberPlayerMap();
    self.ShareCache = nil;

    -- Points and bonuses only come from a list we didn't have yet, players may have used some since
    if (not isSameList) then
        for name, plusOnes in pairs(List.PlusOnes) do
            if (plusOnes > 0 and not GL:higherThanZero(GL.PlusOnes:getPlusOnes(name))) then
                GL.PlusOnes:setPlusOnes(name, plusOnes);
            end
        end

        if (GL.Settings:get("SoftRes.BadLuckProtection.importBonusRolls", true)) then
            GL.BoostedRolls:importFromSoftres(Data.bonusrolls, {}, {
                softresID = MetaData.id,
                consumedOnUse = MetaData.bonusRollsConsumedOnUse,
                reservedOnly = MetaData.bonusRollsReservedOnly,
            });
        end
    end

    self:scheduleLock();
    self:applied();
    self:notify(Before, sender);
end

--- Show what's new: a session, a lock or changes to an imported list
---
---@param Before table See snapshot
---@param sender string
---@return nil
function Session:notify(Before, sender)
    local State = self:current();
    local isSameList = Before.id == DB:get("SoftRes.MetaData.id");
    local isOpen = self:isOpen();
    local wasLocked = isSameList and Before.State ~= nil and Before.State.locked;
    local isNewlyLocked = State ~= nil and State.locked and not wasLocked;
    local Now = self:snapshot();
    local hasNewChanges = Now.lastChange > (isSameList and Before.lastChange or 0);

    if (isSameList and Before.isHost and State and not self:isHost()) then
        self:tellHost("showTakenOverAlert", State.host);
    elseif (isOpen and not (isSameList and Before.isOpen)) then
        self:queueAlert("showOpenedAlert");
    elseif (isNewlyLocked) then
        self:queueAlert("showLockedAlert");
    end

    -- Changes made while a session is open are only news to those who weren't there for it
    if (hasNewChanges and (not isSameList or (not isOpen and not isNewlyLocked))) then
        self:queueAlert("showChangedAlert");
        self:printChanges();
    elseif (not State and not isSameList) then
        SoftRes:showImportedAlert();
    end
end

--- Nobody else decides about our own session, until someone took it over
---
---@param sender string
---@return boolean
function Session:ignoresStateOf(sender)
    local State = self:current();

    return self:isHost() or (self:isOwn() and not GL:playerNamesMatch(State.host, sender));
end

--- The state of a hidden session came in, or one was closed
---
---@param CommMessage CommMessage
---@return nil
function Session:receiveState(CommMessage)
    local Content = CommMessage.content;
    local sender = CommMessage.senderFqn;

    if (CommMessage.Sender.isSelf
        or type(Content) ~= "table"
        or type(Content.id) ~= "string"
        or not self:trusts(sender)
    ) then
        return;
    end

    local isSameList = Content.id == DB:get("SoftRes.MetaData.id");

    -- The previous host is back
    if (Content.resumed) then
        if (not self:wasReplaced(Content.id, Content.session, sender)
            and isSameList
            and self:isHost()
            and self:revision() > (tonumber(Content.revision) or 0)
        ) then
            self:sendList(sender);
        end

        return;
    end

    if (Content.closed and Content.replaced and type(Content.session) == "string") then
        self:receiveReplaced(Content.session, sender);
        return;
    end

    if (Content.closed) then
        if (isSameList and self:current() and not self:ignoresStateOf(sender)) then
            self:receiveClose(sender);
        end

        return;
    end

    local State = toState(Content.Session);
    if (not State or self:wasReplaced(Content.id, State.id, sender)) then
        return;
    end

    if (isSameList and (self:ignoresStateOf(sender) or (tonumber(Content.revision) or 0) < self:revision())) then
        return;
    end

    if (isSameList) then
        self:applyState(Content, State, sender);
        return;
    end

    self:offer(Content.id, CommMessage, function ()
        self:applyState(Content, State, sender);
    end, true);
end

--- A hidden session: we only get our own reserves. A full list we already had stays, only our own part is updated
---
---@param Content table
---@param State table
---@param sender string
---@return nil
function Session:applyState(Content, State, sender)
    local Before = self:snapshot();
    local isSameList = Content.id == Before.id;
    local keepsList = isSameList and not DB:get("SoftRes.MetaData.partial");
    local now = GetServerTime();
    local MetaData = isSameList and DB.SoftRes.MetaData or {
        id = Content.id,
        createdAt = now,
        generatedID = Content.generatedID == true or nil,
        hidden = true,
        importedAt = now,
        importString = "",
        inGame = Content.inGame == true or nil,
        url = type(Content.url) == "string" and Content.url or nil,
    };
    local Own;

    if (Content.Own ~= nil) then
        Own = toEntry(Content.Own);
    elseif (isSameList and not Content.empty) then
        Own = self:entryFor(GL:playerNameKey(self:ownName()));
    end

    local HardReserves = {};
    for _, Entry in pairs(type(Content.HardReserves) == "table" and Content.HardReserves or {}) do
        if (type(Entry) == "table" and toPositiveInteger(Entry.id)) then
            table.insert(HardReserves, { id = tonumber(Entry.id), ["for"] = tostring(Entry["for"] or ""), note = tostring(Entry.note or ""), });
        end
    end

    Own = Own and #Own.Items > 0 and Own or nil;
    if (keepsList) then
        self:replaceEntry(GL:playerNameKey(self:ownName()), Own);
    end

    MetaData.partial = not keepsList or nil;
    MetaData.revision = tonumber(Content.revision) or 1;
    MetaData.changedAt = now;
    MetaData.updatedAt = now;
    MetaData.lockedAt = 0;

    DB:set("SoftRes", {
        SoftReserves = keepsList and DB.SoftRes.SoftReserves or { Own, },
        HardReserves = HardReserves,
        MetaData = MetaData,
        Session = State,
        Changes = keepsList and not MetaData.inGame and DB.SoftRes.Changes or {},
    });
    self.ShareCache = nil;

    self:applied();
    self:notify(Before, sender);

    -- We may be on the imported list, only the host can tell
    if (Content.Own == nil and not Content.empty and not self.AskedOwn[State.id]) then
        self.AskedOwn[State.id] = true;
        self:requestList(State.host);
    end
end

--- The host cleared their list
---
---@param sender string
---@return nil
function Session:receiveClose(sender)
    GL:notice((L["%s closed the soft-reserve session"]):format(GL:formatPlayerName(sender, { colorize = true, })));

    -- Without the session there's nothing left of these
    if (DB:get("SoftRes.MetaData.inGame") or DB:get("SoftRes.MetaData.partial")) then
        SoftRes:clear();
        return;
    end

    DB.SoftRes.Session = nil;
    self.ShareCache = nil;
    self:applied();
end

--- Someone imported or started something else over the session
---
---@param sessionID string
---@param sender string
---@return nil
function Session:receiveReplaced(sessionID, sender)
    self:rememberReplaced(sessionID, sender);

    local State = self:current();
    if (not State or State.id ~= sessionID or not self:outranks(sender, State.host)) then
        return;
    end

    if (not self:isHost()) then
        GL:notice((L["%s closed the soft-reserve session"]):format(GL:formatPlayerName(sender, { colorize = true, })));
    end

    self:loseSession(sender);
    SoftRes:clear();
end

--- Someone else's soft-reserves are about to replace our session. Dropped first, so we don't tell the group we closed it
---
---@param sender string
---@return nil
function Session:loseSession(sender)
    local wasHost = self:isHost();

    DB.SoftRes.Session = nil;

    if (wasHost) then
        self:tellHost("showReplacedAlert", sender);
    end
end

--- Let the host know they lost their session
---
---@param method string
---@param name string Who has it now
---@return nil
function Session:tellHost(method, name)
    name = GL:formatPlayerName(name, { colorize = true, });

    GL:afterCombatDo(function ()
        self[method](self, name);
    end);
end

--- Someone's reserves changed
---
---@param CommMessage CommMessage
---@return nil
function Session:receiveChanges(CommMessage)
    local Content = CommMessage.content;
    local sender = CommMessage.senderFqn;

    if (CommMessage.Sender.isSelf
        or type(Content) ~= "table"
        or type(Content.id) ~= "string"
        or type(Content.Players) ~= "table"
        or not self:trusts(sender)
    ) then
        return;
    end

    if (self:wasReplaced(Content.id, Content.session, sender)) then
        return;
    end

    if (Content.handover) then
        self:receiveHandover(Content, sender);
        return;
    end

    local State = self:current();
    local previous, revision = tonumber(Content.previous) or 0, tonumber(Content.revision) or 0;

    if (Content.id ~= DB:get("SoftRes.MetaData.id")) then
        -- We don't have this list yet
        if (not self:isOwn() and not self.Declined[Content.id]) then
            self:requestList(sender);
        end

        return;
    end

    -- Only the host decides during a session
    if (self:isHost() or DB:get("SoftRes.MetaData.partial") or (State and not GL:playerNamesMatch(State.host, sender))) then
        return;
    end

    if (previous > self:revision()) then
        self:requestList(sender);
        return;
    end

    local Changes = DB:get("SoftRes.Changes") or {};
    local ChangedKeys = {};

    for _, Player in pairs(Content.Players) do
        if (type(Player) == "table" and type(Player.name) == "string" and Player.name ~= "") then
            local key = GL:playerNameKey(Player.name);
            local Entry = toEntry(Player.Entry);

            self:replaceEntry(key, Entry and #Entry.Items > 0 and Entry or nil);
            Changes[key] = toChange(Player.Change);
            table.insert(ChangedKeys, key);
        end
    end

    local MetaData = DB.SoftRes.MetaData;
    DB.SoftRes.Changes = Changes;
    MetaData.revision = math.max(self:revision(), revision);
    MetaData.changedAt = tonumber(Content.at) or GetServerTime();
    MetaData.updatedAt = math.max(tonumber(MetaData.updatedAt) or 0, MetaData.changedAt);
    self.ShareCache = nil;
    self:applied();

    -- The sender explains it in group chat, so an alert is enough here
    if (not self:isOpen() and #ChangedKeys > 0) then
        self:queueAlert("showChangedAlert", ChangedKeys);
    end
end

--[[ OWN RESERVES ]]

--- Change our own reserves, the host decides whether that's allowed
---
---@param Items number[] The full list
---@param callback fun(success: boolean, Reason: table|nil): nil
---@return nil
function Session:requestReserves(Items, callback)
    local State = self:current();

    if (not State) then
        callback(false, { code = "locked", });
        return;
    end

    if (not self:isHostHere()) then
        callback(false, { code = "notInGroup", });
        return;
    end

    if (self:isHost()) then
        callback(self:submit(self:ownName(), Items, true, GL.User.fqn));
        return;
    end

    local isAnswered = false;
    local host = State.host;
    local finish = function (success, Reason)
        if (isAnswered) then
            return;
        end

        isAnswered = true;
        GL:cancelTimer("SoftResSessionAnswer");
        callback(success, Reason);
    end;

    GL.CommMessage.new({
        action = CommActions.submitSoftReserves,
        content = { id = DB:get("SoftRes.MetaData.id"), Items = Items, },
        channel = "WHISPER",
        recipient = host,
        onResponse = function (Response)
            local Answer = Response.content;

            if (type(Answer) ~= "table" or not GL:playerNamesMatch(Response.senderFqn, host)) then
                return;
            end

            -- The answer always has what we have now, also when it was refused
            if (Answer.id == DB:get("SoftRes.MetaData.id")) then
                local Entry = toEntry(Answer.Entry);

                self:replaceEntry(GL:playerNameKey(self:ownName()), Entry and #Entry.Items > 0 and Entry or nil);
                self.ShareCache = nil;
                self:applied();
            end

            finish(Answer.success == true, Answer.Reason);
        end,
    }):send();

    GL:after(ANSWER_TIMEOUT, "SoftResSessionAnswer", function ()
        finish(false, { code = "noAnswer", value = GL:formatPlayerName(host), });
    end);
end

--- A player wants to change their reserves
---
---@param CommMessage CommMessage
---@return nil
function Session:receiveSubmission(CommMessage)
    local Content = CommMessage.content;

    if (CommMessage.Sender.isSelf or type(Content) ~= "table") then
        return;
    end

    -- The sender is checked by Comm:listen, a name inside the message wouldn't be
    local name = GL:disambiguateName(CommMessage.senderFqn);
    local id = DB:get("SoftRes.MetaData.id");
    local success, Reason = false, { code = "locked", };

    if (self:isHost() and Content.id == id) then
        success, Reason = self:submit(name, Content.Items, true, CommMessage.senderFqn);
    elseif (self:isOpen() and Content.id == id) then
        -- Someone just took over and they don't know yet, it's not locked
        Reason = { code = "noAnswer", value = GL:formatPlayerName(GL.User.fqn), };
    end

    CommMessage:respond({
        id = self:isHost() and id or nil,
        success = success,
        Reason = Reason,
        Entry = self:isHost() and self:entryFor(GL:playerNameKey(name)) or nil,
    });
end
