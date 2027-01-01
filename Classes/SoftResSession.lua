local L = Gargul_L;

---@type GL
local _, GL = ...;

local DB = GL.DB; ---@type DB
local SoftRes = GL.SoftRes; ---@type SoftRes
local Constants = GL.Data.Constants; ---@type Constants
local CommActions = Constants.Comm.Actions; ---@type CommActions

--[[ CONSTANTS ]]
local GENERATED_ID_PREFIX = "gargul-"; -- Lists that don't come from softres.it
local MAX_ITEMS_PER_PLAYER = 40;
local TAKEN_OVER_TIMEOUT = 5;
local TAKE_OVER_REVISIONS = 1000; -- More than the previous host can be ahead with changes we didn't get yet
local REPLACED_KEY = "Utility.ReplacedSoftResSessions";
local REPLACED_EXPIRES_AFTER = 604800; -- A week

--- Soft-reserve sessions: players change their reserves in-game, the host's copy is the only one that counts.
--- Reserves stay in DB.SoftRes.SoftReserves. Next to it: Session (state), Changes (per player, what differs from the
--- imported or locked list), Unshared and Unannounced (changes that still have to reach the group)
--- This file has the data, the rules and hosting. SoftResSharing.lua sends and receives, SoftResAnnouncements.lua has chat, alerts and the CSV
---
---@class SoftResSession
---@field Declined table<string, boolean> Lists of others we said no to
---@field AskedOwn table<string, boolean> Sessions we already asked our own reserves for
---@field Searches table<string, table> The last whispered item search per player
---@field Offer table|nil Someone else's list, waiting for our answer
---@field TakenOver table|nil { session, from, at, Changed, } The session we took over, its previous host may still have changes for us
---@field ShareCache table|nil
---@field QueuedAlerts table<string, table>
---@field Internals table What SoftResSharing.lua and SoftResAnnouncements.lua need from here
local Session = {
    _initialized = false,
    Declined = {},
    AskedOwn = {},
    Searches = {},
    Offer = nil,
    TakenOver = nil,
    ShareCache = nil,
    QueuedAlerts = {},
};
GL.SoftResSession = Session; ---@type SoftResSession

---@return nil
function Session:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    -- The group isn't known right after a reload
    GL:after(8, "SoftResSessionResume", function ()
        self:resume();
    end);
end

--- Pick up where we left off after a reload
---
---@return nil
function Session:resume()
    if (self:isHost() and GL.User.isInGroup) then
        -- Someone may have taken over while we were gone, they answer with their list
        GL.CommMessage.new({
            action = CommActions.broadcastSoftResSession,
            content = { id = DB:get("SoftRes.MetaData.id"), session = self:current().id, resumed = true, revision = self:revision(), },
            channel = "GROUP",
        }):send();

        GL:after(TAKEN_OVER_TIMEOUT, "SoftResSessionLock", function ()
            self:scheduleLock();
        end);
    else
        self:scheduleLock();
    end

    if (not GL:empty(DB:get("SoftRes.Unshared"))) then
        self:shareChanges();
    end

    if (not GL:empty(DB:get("SoftRes.Unannounced"))) then
        self:announceChanges();
    end
end

--[[ HELPERS ]]

---@param Items? table
---@return table<number, number> Counts
---@return number total
local function countItems(Items)
    local Counts, total = {}, 0;

    for _, itemID in pairs(Items or {}) do
        Counts[itemID] = (Counts[itemID] or 0) + 1;
        total = total + 1;
    end

    return Counts, total;
end

---@param Left? table
---@param Right? table
---@return boolean
local function sameItems(Left, Right)
    local LeftCounts, leftTotal = countItems(Left);
    local RightCounts, rightTotal = countItems(Right);

    if (leftTotal ~= rightTotal) then
        return false;
    end

    for itemID, count in pairs(LeftCounts) do
        if (RightCounts[itemID] ~= count) then
            return false;
        end
    end

    return true;
end

---@param itemID any
---@return boolean
local function itemExists(itemID)
    return GL:higherThanZero(itemID) and select(2, GL.GetItemInfoInstant(itemID)) ~= nil;
end

---@param value any
---@param maximum? number
---@return number|nil
local function toPositiveInteger(value, maximum)
    value = tonumber(value);

    if (not value or value < 1 or value ~= math.floor(value) or value > (maximum or 2147483647)) then
        return nil;
    end

    return value;
end

--- Class names in soft-reserve data are lowercase with spaces
---
---@param class any
---@return string
local function toClass(class)
    class = strlower(tostring(class or ""));
    class = class == "deathknight" and "death knight" or class == "demonhunter" and "demon hunter" or class;

    return Constants.Classes[class] and class or "priest";
end

-- For the other files of this class
Session.Internals = {
    MAX_ITEMS_PER_PLAYER = MAX_ITEMS_PER_PLAYER,
    countItems = countItems,
    sameItems = sameItems,
    toClass = toClass,
    toPositiveInteger = toPositiveInteger,
};

--[[ STATE ]]

--- The session on the current list, also when it's locked
---
---@return table|nil
function Session:current()
    return SoftRes:available() and DB:get("SoftRes.Session") or nil;
end

--- Can players change their reserves right now?
---
---@return boolean
function Session:isOpen()
    local State = self:current();

    return State ~= nil and not State.locked and (not State.endsAt or State.endsAt > GetServerTime());
end

--- Is this character running the session?
---
---@return boolean
function Session:isHost()
    local State = self:current();

    return State ~= nil and GL:playerNamesMatch(State.host, GL.User.fqn);
end

--- Is the host in our group? Without them nobody can reserve anything. Our own session also counts without a group
---
---@return boolean
function Session:isHostHere()
    local State = self:current();

    return State ~= nil and (self:isHost() or (GL.User.isInGroup and GL.User:unitInGroup(State.host)));
end

--- Can we reserve items right now?
---
---@return boolean
function Session:canReserve()
    return self:isOpen() and self:isHostHere();
end

--- Is this what's left of a hidden session from another group? It only has our own reserves, so there's nothing to show
---
---@return boolean
function Session:isLeftover()
    return DB:get("SoftRes.MetaData.partial") == true and not self:isHostHere();
end

--- Was the session created on this account? Those are only replaced without asking by someone who outranks us
---
---@return boolean
function Session:isOwn()
    local State = self:current();

    return State ~= nil and (State.createdBySelf == true or self:isHost());
end

--- Is anything lost when the current list gets replaced?
---
---@return boolean
function Session:hasInGameData()
    return self:current() ~= nil or not GL:empty(DB:get("SoftRes.Changes"));
end

--- Hidden lists aren't sent to anyone. A session hides reserves until it's locked
---
---@return boolean
function Session:isHidden()
    local State = self:current();

    if (State) then
        return State.hideReserves == true and not State.locked;
    end

    return DB:get("SoftRes.MetaData.hidden", true) == true;
end

--- Is the list marked as hidden, by softres.it or by the session?
---
---@return boolean
function Session:isMarkedHidden()
    if (self:current()) then
        return self:isHidden();
    end

    return DB:get("SoftRes.MetaData.hidden") == true;
end

--- Do group members get this list, and changes to it?
---
---@return boolean
function Session:isShared()
    if (not self:isHidden()) then
        return true;
    end

    -- The host sent a hidden list by hand
    return not self:current() and self:revision() > 0 and DB:get("SoftRes.MetaData.sharedAt") ~= nil;
end

--- Goes up with every in-game change, 0 for a list that's still exactly what was imported
---
---@return number
function Session:revision()
    return tonumber(DB:get("SoftRes.MetaData.revision")) or 0;
end

--- Can we change the reserves of others?
---
---@return boolean
function Session:canEdit()
    if (not SoftRes:available()
        or DB:get("SoftRes.MetaData.partial")
        or not SoftRes:userIsAllowedToBroadcast()
    ) then
        return false;
    end

    return not self:current() or self:isHost();
end

--- Is our list complete and up to date? In a hidden session only the host's is
---
---@return boolean
function Session:knowsAllReserves()
    return not DB:get("SoftRes.MetaData.partial") and (self:isHost() or not self:hidesReserves());
end

--- Is there a session that keeps reserves secret until it's locked?
---
---@return boolean
function Session:hidesReserves()
    return self:current() ~= nil and self:isHidden();
end

--- Can we run someone else's session? Not a hidden one: only the host knows all reserves
---
---@return boolean
function Session:canTakeOver()
    return self:current() ~= nil
        and not self:isHost()
        and self:knowsAllReserves()
        and SoftRes:userIsAllowedToBroadcast();
end

--- Whose soft-reserves win: the leader's, then the master looter's, then an assistant's. 0 for anyone else
---
---@param name string
---@return number
local function rankOf(name)
    if (not GL.User.isInGroup) then
        return 0;
    end

    local isLead, isMasterLooter, hasAssist;
    if (GL:playerNamesMatch(name, GL.User.fqn)) then
        isLead, isMasterLooter, hasAssist = GL.User.isLead, GL.User.isMasterLooter, GL.User.hasAssist;
    else
        name = GL:formatPlayerName(name);
        isLead, isMasterLooter, hasAssist = GL.Player:hasLead(name), GL.Player:isMasterLooter(name), GL.Player:hasAssist(name);
    end

    return isLead and 3 or isMasterLooter and 2 or hasAssist and 1 or 0;
end

---@param name string
---@param otherName string
---@return boolean
function Session:outranks(name, otherName)
    return rankOf(name) > rankOf(otherName);
end

--- Can we import over someone else's session? Only when we outrank the host, or when they're not here
---
---@return boolean
function Session:canReplace()
    local State = self:current();

    return State ~= nil
        and not self:isHost()
        and (not self:isHostHere() or self:outranks(GL.User.fqn, State.host));
end

--- Does a session we start continue with the list we have? If not it starts empty, e.g. in place of someone else's
---
---@return boolean
function Session:startsWithList()
    return SoftRes:available() and not self:isLeftover() and not self:canReplace();
end

--- What to ask before the current list is replaced, nil when nothing is lost
---
---@return string|nil
function Session:replaceQuestion()
    if (not self:hasInGameData() or self:isLeftover()) then
        return;
    end

    if (self:canReplace() and self:isHostHere()) then
        return (L["This ends the session of %s, everything players reserved in it is lost. Do you want to continue?"]):format(GL:formatPlayerName(self:current().host, { colorize = true, }));
    end

    return L["This replaces your current soft-reserves and every change made in-game. Do you want to continue?"];
end

--- Without assist others ignore what we send, so locking or unlocking would only change our own copy
---
---@return boolean
function Session:mayChangeSession()
    if (SoftRes:userIsAllowedToBroadcast()) then
        return true;
    end

    GL:warning(L["You need to be the master looter or have an assist / lead role!"]);

    return false;
end

--- Only the master looter, leader and assistants can change everyone's soft-reserves
---
---@param sender string
---@return boolean
function Session:trusts(sender)
    return not GL.User.isInGroup or GL.Player:isMasterLooter(sender) or GL.Player:hasAssist(sender);
end

--- The name our own reserves are stored under
---
---@return string
function Session:ownName()
    return GL:disambiguateName(GL.User.fqn);
end

--- Everyone's changes count from the import, or from locking when the list was made in-game
---
---@return boolean
function Session:tracksChanges()
    local State = self:current();

    return not DB:get("SoftRes.MetaData.inGame") or (State ~= nil and State.locked == true);
end

---@return number seconds 0 without a timer
function Session:secondsLeft()
    local State = self:current();

    return State and State.endsAt and math.max(0, State.endsAt - GetServerTime()) or 0;
end

--- "Soft-reserves are open, 4:30 left"
---
---@return string
function Session:stateText()
    if (not self:isOpen()) then
        return L["Soft-reserves are locked"];
    end

    if (not self:isHostHere()) then
        return L["You're not in the host's group"];
    end

    local seconds = self:secondsLeft();

    return seconds > 0
        and (L["Soft-reserves are open, %s left"]):format(("%d:%02d"):format(math.floor(seconds / 60), seconds % 60))
        or L["Soft-reserves are open"];
end

--- The limit most players have on an imported list
---
---@return number|nil
function Session:commonLimit()
    local Counts, common = {}, nil;

    for _, Entry in pairs(DB:get("SoftRes.SoftReserves", {})) do
        local limit = tonumber(Entry.reserveLimit);

        if (limit) then
            Counts[limit] = (Counts[limit] or 0) + 1;

            if (not common or Counts[limit] > Counts[common] or (Counts[limit] == Counts[common] and limit < common)) then
                common = limit;
            end
        end
    end

    return common;
end

--[[ CHANGES ]]

--- What someone's list gained and lost
---
---@param Before? number[]
---@param After? number[]
---@return number[] Added
---@return number[] Removed
function Session:difference(Before, After)
    local BeforeCounts, AfterCounts = countItems(Before), countItems(After);
    local Added, Removed = {}, {};

    for itemID, count in pairs(AfterCounts) do
        for _ = 1, count - (BeforeCounts[itemID] or 0) do
            table.insert(Added, itemID);
        end
    end

    for itemID, count in pairs(BeforeCounts) do
        for _ = 1, count - (AfterCounts[itemID] or 0) do
            table.insert(Removed, itemID);
        end
    end

    table.sort(Added);
    table.sort(Removed);

    return Added, Removed;
end

--- Everything that differs from the imported (or locked) list, sorted by name
---
---@return table[] { key, name, by, at, Added, Removed, }
function Session:changes()
    local Rows = {};

    for key, Change in pairs(DB:get("SoftRes.Changes", {})) do
        local Entry = self:entryFor(key);
        local Added, Removed = self:difference(Change.Original and Change.Original.Items, Entry and Entry.Items);

        table.insert(Rows, {
            key = key,
            name = GL:capitalize(key),
            by = Change.by,
            at = Change.at,
            Added = Added,
            Removed = Removed,
        });
    end

    table.sort(Rows, function (a, b)
        return a.key < b.key;
    end);

    return Rows;
end

--- Every item we show somewhere: reserved, hard-reserved or removed by a change
---
---@return number[]
function Session:itemIDs()
    local Seen, ItemIDs = {}, {};

    local function add(itemID)
        itemID = tonumber(itemID);

        if (itemID and not Seen[itemID] and itemExists(itemID)) then
            Seen[itemID] = true;
            table.insert(ItemIDs, itemID);
        end
    end

    for _, idString in pairs(SoftRes.MaterializedData.ReservedItemIDs or {}) do
        add(idString);
    end
    for _, Change in ipairs(self:changes()) do
        for _, itemID in ipairs(Change.Removed) do
            add(itemID);
        end
    end

    return ItemIDs;
end

--- What changed for one player, nil when nothing did
---
---@param name string
---@return table|nil Change { by, at, Original, }
---@return number[]|nil Added
---@return number[]|nil Removed
function Session:changeFor(name)
    local key = GL:playerNameKey(name);
    local Change = (DB:get("SoftRes.Changes") or {})[key];

    if (not Change) then
        return nil;
    end

    local Entry = self:entryFor(key);
    local Added, Removed = self:difference(Change.Original and Change.Original.Items, Entry and Entry.Items);

    return Change, Added, Removed;
end

--[[ ENTRIES ]]

--- A copy of what a player reserved, nil when they aren't on the list
---
---@param key string See GL:playerNameKey
---@return table|nil
function Session:entryFor(key)
    local Found;

    for _, Entry in pairs(DB:get("SoftRes.SoftReserves", {})) do
        if (GL:playerNameKey(Entry.name) == key) then
            if (not Found) then
                Found = GL:cloneTable(Entry);
                Found.Items = Found.Items or {};
            else
                for _, itemID in pairs(Entry.Items or {}) do
                    table.insert(Found.Items, itemID);
                end
            end
        end
    end

    return Found;
end

---@param key string
---@param Entry? table nil removes the player
---@return nil
function Session:replaceEntry(key, Entry)
    local Entries = {};

    for _, Existing in pairs(DB:get("SoftRes.SoftReserves", {})) do
        if (GL:playerNameKey(Existing.name) ~= key) then
            table.insert(Entries, Existing);
        end
    end

    if (Entry) then
        table.insert(Entries, Entry);
    end

    DB.SoftRes.SoftReserves = Entries;
end

---@param name string
---@return number[]
function Session:itemsOf(name)
    local Entry = SoftRes:available() and self:entryFor(GL:playerNameKey(name));

    return Entry and Entry.Items or {};
end

--- Store someone's reserves. Rules are checked by submit and edit
---
---@param name string
---@param Items number[]
---@param by string Who made the change
---@param viaAddon? boolean The player already knows, they changed it with Gargul
---@return boolean changed
function Session:store(name, Items, by, viaAddon)
    local key = GL:playerNameKey(name);
    local Before = self:entryFor(key);
    local BeforeItems = Before and GL:cloneTable(Before.Items) or {};

    if (self.TakenOver) then
        self.TakenOver.Changed[key] = true;
    end

    if (sameItems(BeforeItems, Items)) then
        return false;
    end

    -- Nobody knows the list by this ID yet, changes alone would make everyone ask for the rest
    if (self:ensureID()) then
        DB.SoftRes.needsFullShare = true;
    end

    local Changes = DB:get("SoftRes.Changes") or {};
    local Change = Changes[key];
    local Original = Before;

    if (Change) then
        Original = Change.Original or nil;
    end

    local Entry = Before or (Original and GL:cloneTable(Original)) or {
        name = GL:formatPlayerName(name),
        class = toClass(GL.Player:classByName(SoftRes:groupMembersByKey()[key] or name, "priest")),
        note = "",
        plusOnes = 0,
    };

    -- Notes stay with items that are still reserved
    local ItemNotes = {};
    for _, itemID in ipairs(Items) do
        local idString = tostring(itemID);
        local note = (Entry.ItemNotes or {})[idString] or (Original and Original.ItemNotes or {})[idString];

        ItemNotes[idString] = note;
    end

    Original = Original and GL:cloneTable(Original) or nil;
    Entry.Items = GL:cloneTable(Items);
    Entry.ItemNotes = next(ItemNotes) and ItemNotes or nil;
    self:replaceEntry(key, #Items > 0 and Entry or nil);

    if (self:tracksChanges()) then
        if (sameItems(Original and Original.Items, Items)) then
            Changes[key] = nil;
            self:replaceEntry(key, Original);
        else
            Changes[key] = { by = by, at = GetServerTime(), Original = Original or false, };
        end
    end

    DB.SoftRes.Changes = Changes;
    self:queueShare(key, viaAddon);

    -- Changes during an open session are what it's for, anything else is told to the whole group
    if (not self:isOpen()) then
        self:queueAnnouncement(key, BeforeItems);
    end

    self:touch();
    self:applied();

    return true;
end

--- Lists without a softres.it ID need one as soon as they're shared with changes
---
---@return boolean created
function Session:ensureID()
    local MetaData = DB.SoftRes.MetaData;

    if (not GL:empty(MetaData.id)) then
        return false;
    end

    MetaData.id = GENERATED_ID_PREFIX .. GL:uuid();
    MetaData.generatedID = true;

    return true;
end

---@param id any
---@return boolean
function Session:isGeneratedID(id)
    return type(id) == "string" and GL:strStartsWith(id, GENERATED_ID_PREFIX);
end

---@return nil
function Session:touch()
    local MetaData = DB.SoftRes.MetaData;
    local now = GetServerTime();

    MetaData.revision = self:revision() + 1;
    MetaData.changedAt = now;
    MetaData.updatedAt = math.max(tonumber(MetaData.updatedAt) or 0, now);
    self.ShareCache = nil;
end

--- Reserves or the session changed, update everything that shows them
---
---@return nil
function Session:applied()
    SoftRes:materializeData();
    GL.Events:fire("GL.SOFTRES_CHANGED");
end

--[[ RULES ]]

--- Why a player can't have this list, nil when they can
---
---@param name string
---@param Items number[]
---@param fqn? string Full name, players from other realms aren't found in the group without it
---@return table|nil Reason { code, value, itemID, }
function Session:refusal(name, Items, fqn)
    if (not self:isOpen()) then
        return { code = "locked", };
    end

    if (not self:isHostHere() or not GL.User:unitInGroup(fqn or name)) then
        return { code = "notInGroup", };
    end

    local Before = self:itemsOf(name);
    local BeforeCounts, before = countItems(Before);
    local Counts, total = countItems(Items);
    local limit = SoftRes:reserveLimitFor(name);

    local maxPerItem = self:current().maxPerItem;
    for itemID, count in pairs(Counts) do
        local isNew = count > (BeforeCounts[itemID] or 0);

        if (isNew and not itemExists(itemID)) then
            return { code = "unknownItem", itemID = itemID, };
        end

        if (isNew and SoftRes:IDIsHardReserved(itemID)) then
            return { code = "hardReserved", itemID = itemID, };
        end

        local sameItem = 0;
        for _, sameID in ipairs(SoftRes:sameItemKeys(Counts, itemID)) do
            sameItem = sameItem + Counts[sameID];
        end

        if (isNew and sameItem > maxPerItem) then
            return { code = "perItem", value = maxPerItem, itemID = itemID, };
        end
    end

    -- Checked last: whispers offer to replace something when this is the only problem
    -- Going down is always fine, also when an imported list has more than the limit
    if (limit > 0 and total > limit and total >= before) then
        return { code = "limit", value = limit, };
    end
end

---@param Items any
---@return number[]|nil
function Session:cleanItems(Items)
    if (type(Items) ~= "table") then
        return nil;
    end

    local Clean = {};
    for _, itemID in ipairs(Items) do
        itemID = toPositiveInteger(itemID);

        if (not itemID or #Clean >= MAX_ITEMS_PER_PLAYER) then
            return nil;
        end

        table.insert(Clean, itemID);
    end

    return Clean;
end

--- A player changes their own reserves, only call this on the host's side
---
---@param name string
---@param Items number[] Their full list
---@param viaAddon? boolean
---@param fqn? string See refusal
---@return boolean success
---@return table|nil Reason
function Session:submit(name, Items, viaAddon, fqn)
    Items = self:cleanItems(Items);

    if (not Items) then
        return false, { code = "unknownItem", };
    end

    local Reason = self:refusal(name, Items, fqn);
    if (Reason) then
        return false, Reason;
    end

    self:store(name, Items, name, viaAddon);

    return true;
end

--- Change anyone's reserves, limits and the lock don't apply here
---
---@param name string
---@param Items number[] Their full list
---@return boolean success
---@return table|nil Reason
function Session:edit(name, Items)
    if (not self:canEdit()) then
        return false, { code = "notAllowed", };
    end

    Items = self:cleanItems(Items);
    if (not Items) then
        return false, { code = "unknownItem", };
    end

    for _, itemID in ipairs(Items) do
        if (not itemExists(itemID)) then
            return false, { code = "unknownItem", itemID = itemID, };
        end
    end

    self:store(name, Items, GL.User.fqn);

    return true;
end

---@param Reason? table See refusal
---@param Texts? table L.CHAT when it's for someone else
---@return string
function Session:reasonText(Reason, Texts)
    Texts = Texts or L;

    local code = type(Reason) == "table" and Reason.code or nil;
    local value = type(Reason) == "table" and tostring(Reason.value) or "";

    if (code == "limit") then
        return (Texts["You can reserve %s items at most"]):format(value);
    elseif (code == "perItem") then
        return (Texts["You can reserve the same item %s times at most"]):format(value);
    elseif (code == "hardReserved") then
        return Texts["This item is hard-reserved"];
    elseif (code == "unknownItem") then
        return Texts["This item doesn't exist in this version of the game"];
    elseif (code == "notInGroup") then
        return Texts["You're not in the host's group"];
    elseif (code == "notAllowed") then
        return Texts["You need to be the master looter or have an assist / lead role!"];
    elseif (code == "noAnswer") then
        return (Texts["%s didn't answer, try again"]):format(value);
    end

    return Texts["Soft-reserves are locked"];
end

--[[ HOSTING ]]

---@param State table The session
---@param Options table { maxReserves, maxPerItem, minutes, keepTimer, note, hideReserves, }
---@return nil
local function applyRules(State, Options)
    local minutes = toPositiveInteger(Options.minutes);

    State.maxReserves = toPositiveInteger(Options.maxReserves, MAX_ITEMS_PER_PLAYER) or 1;
    State.maxPerItem = toPositiveInteger(Options.maxPerItem, MAX_ITEMS_PER_PLAYER) or 1;
    State.hideReserves = Options.hideReserves == true;
    State.note = strtrim(Options.note or "");

    if (not Options.keepTimer) then
        State.endsAt = minutes and GetServerTime() + minutes * 60 or nil;
    end
end

--- Open the current list for changes, or start with an empty one. Ends someone else's session if we can replace it
---
---@param Options table See applyRules
---@return boolean
function Session:start(Options)
    if (not SoftRes:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return false;
    end

    local Replaced = self:canReplace() and self:current() or nil;
    local replacedID = DB:get("SoftRes.MetaData.id");

    if (not self:startsWithList()) then
        self:close();
        DB:set("SoftRes", {});
    elseif (DB:get("SoftRes.MetaData.partial")) then
        return false;
    end

    local now = GetServerTime();

    if (not SoftRes:available()) then
        DB:set("SoftRes", {
            SoftReserves = {},
            HardReserves = {},
            MetaData = {
                createdAt = now,
                hidden = false,
                importedAt = now,
                importString = "",
                inGame = true,
            },
        });
    end

    self:ensureID();

    -- Players with the usual limit follow the session's, extra reserves someone got on the sheet stay
    local common = self:commonLimit();
    for _, Entry in pairs(DB.SoftRes.SoftReserves) do
        if (tonumber(Entry.reserveLimit) == common) then
            Entry.reserveLimit = nil;
        end
    end
    for _, Change in pairs(DB.SoftRes.Changes or {}) do
        if (Change.Original and tonumber(Change.Original.reserveLimit) == common) then
            Change.Original.reserveLimit = nil;
        end
    end

    DB.SoftRes.MetaData.lockedAt = 0;
    DB.SoftRes.Changes = DB.SoftRes.Changes or {};
    DB.SoftRes.Session = {
        id = GL:uuid(),
        host = GL.User.fqn,
        createdBySelf = true,
        openedAt = now,
        locked = false,
    };
    applyRules(DB.SoftRes.Session, Options);

    if (Replaced) then
        self:replace(replacedID, Replaced);
    end

    self:opened();

    return true;
end

---@return nil
function Session:opened()
    self:touch();
    self:applied();
    self:scheduleLock();
    self:shareAll();
    self:announceOpen();
end

--- No more changes by players. The full list goes to everyone, also to older versions
---
---@return nil
function Session:lock()
    local State = self:current();

    if (not State or State.locked or not self:isHost() or not self:mayChangeSession()) then
        return;
    end

    State.locked = true;
    State.endsAt = nil;
    DB.SoftRes.MetaData.lockedAt = GetServerTime();
    self.Searches = {};

    self:touch();
    self:applied();
    self:scheduleLock();
    self:shareAll();
    self:announceLock();
end

---@return nil
function Session:unlock()
    local State = self:current();

    if (not State or not State.locked or not self:isHost() or not self:mayChangeSession()) then
        return;
    end

    State.locked = false;
    DB.SoftRes.MetaData.lockedAt = 0;

    -- An in-game list counts its changes from the next lock again
    if (DB.SoftRes.MetaData.inGame) then
        DB.SoftRes.Changes = {};
    end

    self:opened();
end

--- Change the rules of our session, a locked one opens again. Everyone keeps what they reserved
---
---@param Options table See applyRules
---@return boolean
function Session:changeRules(Options)
    local State = self:current();

    if (not State or not self:isHost() or not self:mayChangeSession()) then
        return false;
    end

    local maxReserves, maxPerItem, endsAt = State.maxReserves, State.maxPerItem, State.endsAt;
    applyRules(State, Options);

    if (State.locked) then
        self:unlock();
        return true;
    end

    self:touch();
    self:applied();
    self:scheduleLock();
    self:shareAll();

    if (State.maxReserves ~= maxReserves or State.maxPerItem ~= maxPerItem) then
        GL:sendChatMessage((L.CHAT["I changed the soft-reserve rules: %s per player, max %s of the same item"]):format(State.maxReserves, State.maxPerItem), "GROUP");
    end
    if (State.endsAt ~= endsAt) then
        self:announceTimer();
    end

    return true;
end

--- Run the session from now on, everyone keeps what they reserved
---
---@return boolean
function Session:takeOver()
    if (not self:canTakeOver()) then
        return false;
    end

    local State = self:current();
    self.TakenOver = { session = State.id, from = State.host, at = GetServerTime(), Changed = {}, };
    State.host = GL.User.fqn;
    State.createdBySelf = true;

    DB.SoftRes.MetaData.revision = self:revision() + TAKE_OVER_REVISIONS;
    self:touch();
    self:applied();
    self:scheduleLock();
    self:shareAll();

    return true;
end

--- Lock when the timer runs out
---
---@return nil
function Session:scheduleLock()
    GL:cancelTimer("SoftResSessionLock");

    local State = self:current();
    if (not State or State.locked or not State.endsAt or not self:isHost()) then
        return;
    end

    GL:after(self:secondsLeft(), "SoftResSessionLock", function ()
        self:lock();
    end);
end

--- The list is about to be cleared or replaced: let the group know the session is over
---
---@return nil
function Session:close()
    GL:cancelTimer({ "SoftResSessionLock", "SoftResSessionShare", "SoftResSessionFullList", "SoftResSessionAnnounce", });
    self.Searches = {};
    self.ShareCache = nil;

    if (not self:isHost() or not GL.User.isInGroup or not SoftRes:userIsAllowedToBroadcast()) then
        return;
    end

    GL.CommMessage.new({
        action = CommActions.broadcastSoftResSession,
        content = { id = DB:get("SoftRes.MetaData.id"), closed = true, },
        channel = "GROUP",
    }):send();

    if (self:isOpen()) then
        GL:sendChatMessage(L.CHAT["I closed the soft-reserve session"], "GROUP");
    end
end

--- We imported or started something else over someone's session: it's over for everyone, the host included
---
---@param listID string|nil
---@param State table Their session
---@return nil
function Session:replace(listID, State)
    if (GL:empty(listID) or GL:empty(State.id) or not GL.User.isInGroup or not SoftRes:userIsAllowedToBroadcast()) then
        return;
    end

    self:rememberReplaced(State.id, GL.User.fqn);
    self:sendReplaced(listID, State.id);
end

--- Someone who was offline can still have a replaced session and share it again, so we need to know which ones are over
---
---@param sessionID string
---@param by string Who replaced it
---@return nil
function Session:rememberReplaced(sessionID, by)
    local now = GetServerTime();
    local Replaced = {};

    for id, Entry in pairs(DB:get(REPLACED_KEY) or {}) do
        if (Entry.at > now - REPLACED_EXPIRES_AFTER) then
            Replaced[id] = Entry;
        end
    end

    -- The highest rank counts
    if (not Replaced[sessionID] or not self:outranks(Replaced[sessionID].by, by)) then
        Replaced[sessionID] = { by = by, at = now, };
    end

    DB:set(REPLACED_KEY, Replaced);
end

--- Is this from a session that was replaced? It counts again once whoever replaced it no longer outranks the sender
---
---@param listID any
---@param sessionID any
---@param sender string
---@return boolean
function Session:wasReplaced(listID, sessionID, sender)
    local Entry = (DB:get(REPLACED_KEY) or {})[tostring(sessionID or "")];

    if (not Entry or not self:outranks(Entry.by, sender)) then
        return false;
    end

    -- They missed it, tell them
    if (GL:playerNamesMatch(Entry.by, GL.User.fqn)) then
        self:sendReplaced(listID, sessionID, sender);
    end

    return true;
end

GL:registerForInit(Session, { "SoftRes", });
