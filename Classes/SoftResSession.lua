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
local MAX_CHAT_LENGTH = 235; -- 255 minus what GL:sendChatMessage puts in front
local MAX_CHANGES_PRINTED = 10;
local SHARE_DELAY = 3;
local ANNOUNCE_DELAY = 5;
local ANSWER_TIMEOUT = 8;
local TAKEN_OVER_TIMEOUT = 5;
local ICON = "Interface\\AddOns\\Gargul\\Assets\\Icons\\softres";

--- Soft-reserve sessions: players change their reserves in-game, the host's copy is the only one that counts.
--- Reserves stay in DB.SoftRes.SoftReserves. Next to it: Session (state), Changes (per player, what differs from the
--- imported or locked list), Unshared and Unannounced (changes that still have to reach the group)
---
---@class SoftResSession
---@field Declined table<string, boolean> Lists of others we said no to
---@field AskedOwn table<string, boolean> Sessions we already asked our own reserves for
---@field Searches table<string, table> The last whispered item search per player
---@field Offer table|nil Someone else's list, waiting for our answer
---@field ShareCache table|nil
---@field QueuedAlerts table<string, table>
local Session = {
    _initialized = false,
    Declined = {},
    AskedOwn = {},
    Searches = {},
    Offer = nil,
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
            content = { id = DB:get("SoftRes.MetaData.id"), resumed = true, revision = self:revision(), },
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

--- Put a comma behind every part but the last, so it's clear which item an amount like (2x) belongs to
---
---@param Parts string[]
---@return string[]
function Session:withCommas(Parts)
    local Separated = {};

    for index, part in ipairs(Parts) do
        Separated[index] = index < #Parts and part .. "," or part;
    end

    return Separated;
end

--- Join chat parts into as few messages as possible, item links are never cut in half
---
---@param Parts string[]
---@return string[]
function Session:pack(Parts)
    local Lines = {};

    for _, part in ipairs(Parts) do
        local last = Lines[#Lines];

        if (last and strlen(last) + strlen(part) + 1 <= MAX_CHAT_LENGTH) then
            Lines[#Lines] = ("%s %s"):format(last, part);
        else
            table.insert(Lines, part);
        end
    end

    return Lines;
end

--- Item links by ID once they're loaded, items that won't load show their ID. Also calls back without any items
---
---@param ItemIDs number[]
---@param callback fun(Links: table<number, string>): nil
---@return nil
function Session:withLinks(ItemIDs, callback)
    local Links, Unique, Seen = {}, {}, {};

    for _, itemID in pairs(ItemIDs) do
        Links[itemID] = ("item:%s"):format(itemID);

        if (not Seen[itemID]) then
            Seen[itemID] = true;
            table.insert(Unique, itemID);
        end
    end

    if (#Unique == 0) then
        callback(Links);
        return;
    end

    GL:onItemLoadDo(Unique, function (Details)
        for _, Item in pairs(Details or {}) do
            if (Item.id and Item.link) then
                Links[Item.id] = Item.link;
            end
        end

        callback(Links);
    end);
end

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

--- Was the session created on this account? Those are never replaced or cleared without asking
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

--- Take over from a host who left. A hidden session can't be: only the host knows all reserves
---
---@return boolean
function Session:canTakeOver()
    return self:current() ~= nil
        and not self:isHost()
        and not DB:get("SoftRes.MetaData.partial")
        and SoftRes:userIsAllowedToBroadcast();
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

    if (sameItems(BeforeItems, Items)) then
        return false;
    end

    self:ensureID();

    local Changes = DB:get("SoftRes.Changes") or {};
    local Change = Changes[key];
    local Original = Before;

    if (Change) then
        Original = Change.Original or nil;
    end

    local Entry = Before or (Original and GL:cloneTable(Original)) or {
        name = GL:formatPlayerName(name),
        class = toClass(GL.Player:classByName(name, "priest")),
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
---@return nil
function Session:ensureID()
    local MetaData = DB.SoftRes.MetaData;

    if (GL:empty(MetaData.id)) then
        MetaData.id = GENERATED_ID_PREFIX .. GL:uuid();
        MetaData.generatedID = true;
    end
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
---@return table|nil Reason { code, value, itemID, }
function Session:refusal(name, Items)
    if (not self:isOpen()) then
        return { code = "locked", };
    end

    if (not GL.User:unitInGroup(name)) then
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
---@return boolean success
---@return table|nil Reason
function Session:submit(name, Items, viaAddon)
    Items = self:cleanItems(Items);

    if (not Items) then
        return false, { code = "unknownItem", };
    end

    local Reason = self:refusal(name, Items);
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

--- Open the current list for changes, or start with an empty one
---
---@param Options table See applyRules
---@return boolean
function Session:start(Options)
    if (not SoftRes:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return false;
    end

    if (DB:get("SoftRes.MetaData.partial")) then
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

    if (not State or State.locked or not self:isHost()) then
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

    if (not State or not State.locked or not self:isHost()) then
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

    if (not State or not self:isHost()) then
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

--- Run the session from now on, e.g. when the host left
---
---@return boolean
function Session:takeOver()
    if (not self:canTakeOver()) then
        return false;
    end

    local State = self:current();
    State.host = GL.User.fqn;
    State.createdBySelf = true;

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
    GL:cancelTimer({ "SoftResSessionLock", "SoftResSessionShare", "SoftResSessionAnnounce", });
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

--[[ GROUP CHAT ]]

---@return nil
function Session:announceOpen()
    local State = self:current();
    local text = L.CHAT["Soft-reserves are open, %s per player. Type /gl sr to reserve"];

    if (GL.Settings:get("SoftRes.enableWhisperCommand", true)) then
        text = GL.ItemDataManager:isReady()
            and L.CHAT["Soft-reserves are open, %s per player. Type /gl sr or whisper me !sr followed by an item name or link"]
            or L.CHAT["Soft-reserves are open, %s per player. Type /gl sr or whisper me !sr followed by an item link"];
    end

    GL:sendChatMessage(text:format(State.maxReserves), "GROUP");
    self:announceTimer();
end

---@return nil
function Session:announceTimer()
    if (self:current().endsAt) then
        GL:sendChatMessage((L.CHAT["Soft-reserves close in %s minutes"]):format(math.ceil(self:secondsLeft() / 60)), "GROUP");
    end
end

---@return nil
function Session:announceLock()
    local players, items = 0, 0;

    for _, Details in pairs(SoftRes.MaterializedData.DetailsByPlayerName or {}) do
        local reserved = SoftRes:reserveCount(Details);
        players = players + (reserved > 0 and 1 or 0);
        items = items + reserved;
    end

    GL:sendChatMessage((L.CHAT["Soft-reserves are locked: %s items reserved by %s players"]):format(items, players), "GROUP");

    local Changes = self:changes();
    if (#Changes == 0) then
        return;
    end

    local Parts = {};
    for index, Change in ipairs(Changes) do
        table.insert(Parts, index < #Changes and Change.name .. "," or Change.name);
    end

    Parts[1] = (L.CHAT["Changed since the import: %s"]):format(Parts[1]);
    for _, line in ipairs(self:pack(self:withCommas(Parts))) do
        GL:sendChatMessage(line, "GROUP");
    end
end

--- Several edits in a row become one announcement per player
---
---@param key string
---@param BeforeItems number[]
---@return nil
function Session:queueAnnouncement(key, BeforeItems)
    DB.SoftRes.Unannounced = DB.SoftRes.Unannounced or {};
    DB.SoftRes.Unannounced[key] = DB.SoftRes.Unannounced[key] or BeforeItems;

    GL:after(ANNOUNCE_DELAY, "SoftResSessionAnnounce", function ()
        self:announceChanges();
    end);
end

--- What was added and removed, as chat parts
---
---@param Added number[]
---@param Removed number[]
---@param Links table<number, string>
---@param Texts table { added, removed, }
---@return string[]
local function changeParts(Added, Removed, Links, Texts)
    local Parts = {};

    for _, Group in ipairs({ { Removed, Texts.removed, }, { Added, Texts.added, }, }) do
        local Items = {};
        for index, itemID in ipairs(Group[1]) do
            Items[index] = Links[itemID];
        end

        for index, text in ipairs(Session:withCommas(Items)) do
            table.insert(Parts, index == 1 and Group[2]:format(text) or text);
        end
    end

    return Parts;
end

--- Tell the group whose reserves were changed by hand
---
---@return nil
function Session:announceChanges()
    local Unannounced = DB:get("SoftRes.Unannounced") or {};
    DB.SoftRes.Unannounced = nil;

    local Rows, ItemIDs = {}, {};
    for key, BeforeItems in pairs(Unannounced) do
        local Added, Removed = self:difference(BeforeItems, self:itemsOf(key));

        if (#Added > 0 or #Removed > 0) then
            table.insert(Rows, { name = GL:capitalize(key), Added = Added, Removed = Removed, });

            for _, itemID in ipairs(Added) do table.insert(ItemIDs, itemID); end
            for _, itemID in ipairs(Removed) do table.insert(ItemIDs, itemID); end
        end
    end

    table.sort(Rows, function (a, b)
        return a.name < b.name;
    end);

    -- What someone reserved on a hidden list stays hidden
    local isHidden = not self:isShared();
    self:withLinks(isHidden and {} or ItemIDs, function (Links)
        for _, Row in ipairs(Rows) do
            local Parts = isHidden and {} or changeParts(Row.Added, Row.Removed, Links, {
                added = L.CHAT["Added: %s"],
                removed = L.CHAT["Removed: %s"],
            });

            table.insert(Parts, 1, (L.CHAT["I changed the soft-reserves of %s."]):format(Row.name));

            for _, line in ipairs(self:pack(Parts)) do
                GL:sendChatMessage(line, "GROUP");
            end
        end
    end);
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
    if (recipient and not DB:get("SoftRes.MetaData.partial")) then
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
            empty = GL:empty(DB:get("SoftRes.SoftReserves")),
            Session = toState(self:current()),
            HardReserves = DB:get("SoftRes.HardReserves", {}),
            Own = Own,
        },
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

    GL:cancelTimer("SoftResSessionShare");
    DB.SoftRes.Unshared = nil;
    DB.SoftRes.unsharedFrom = nil;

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

    -- Kept until we're allowed to: others don't accept it from us now
    if (GL:empty(Unshared) or (GL.User.isInGroup and not SoftRes:userIsAllowedToBroadcast())) then
        return;
    end

    DB.SoftRes.Unshared = nil;
    DB.SoftRes.unsharedFrom = nil;

    -- Whoever joins later asks for the full list
    if (not GL.User.isInGroup) then
        return;
    end

    if (self:current() and self:isHidden()) then
        for key, source in pairs(Unshared) do
            if (source ~= "addon" and GL.User:unitInGroup(key) and GL:unitIsConnected(key) and key ~= GL:playerNameKey(self:ownName())) then
                self:sendState(GL:capitalize(key));
            end
        end

        return;
    end

    if (not self:isShared()) then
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
            previous = previous,
            revision = self:revision(),
            at = DB:get("SoftRes.MetaData.changedAt"),
            Players = Players,
        },
        channel = "GROUP",
    }):send();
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
    if (self:current() and self:isHidden()) then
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

--- Someone else's list would replace a session of our own: ask first
---
---@param id string
---@param sender string
---@param apply function
---@return nil
function Session:offer(id, sender, apply)
    if (not self:isOwn()) then
        apply();
        return;
    end

    if (self.Declined[id]) then
        return;
    end

    -- Only the latest one matters while we're in combat or haven't answered
    local isWaiting = self.Offer ~= nil;
    self.Offer = { id = id, sender = sender, apply = apply, };

    if (isWaiting) then
        return;
    end

    GL:afterCombatDo(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = (L["%s is sharing other soft-reserves. Replace your own session with those?"]):format(GL:formatPlayerName(self.Offer.sender, { colorize = true, })),
            OnYes = function ()
                local Offer = self.Offer;
                self.Offer = nil;

                if (Offer) then
                    Offer.apply();
                end
            end,
            OnNo = function ()
                if (self.Offer) then
                    self.Declined[self.Offer.id] = true;
                    self.Offer = nil;
                end
            end,
        });
    end);
end

--- A list came in. Handles everything that has to do with sessions and in-game changes
---
---@param Data? table The decoded export, nil when it isn't one
---@param importString string
---@param sender string
---@return boolean handled
function Session:receiveList(Data, importString, sender)
    local Metadata = Data and Data.metadata or {};
    local Shared = type(Metadata.gargul) == "table" and Metadata.gargul or nil;
    local id = tostring(Metadata.id or "");
    local isSameList = id ~= "" and id == DB:get("SoftRes.MetaData.id");

    if (Shared) then
        if (not self:trusts(sender)) then
            return true;
        end

        if (not isSameList) then
            self:offer(id, sender, function ()
                self:applyList(Data, importString, sender);
            end);

            return true;
        end

        -- Someone sending us our own session has nothing new
        local State = toState(Shared.Session);
        local isOurs = self:isHost() and State ~= nil and GL:playerNamesMatch(State.host, GL.User.fqn);

        if (not isOurs and (tonumber(Shared.revision) or 0) > self:revision()) then
            self:applyList(Data, importString, sender);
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

    if (not self:isOwn()) then
        return false;
    end

    self:offer(id, sender, function ()
        SoftRes:import(importString);
    end);

    return true;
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

    if (isOpen and not (isSameList and Before.isOpen)) then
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
        if (isSameList and self:isHost() and self:revision() > (tonumber(Content.revision) or 0)) then
            self:sendList(sender);
        end

        return;
    end

    if (Content.closed) then
        if (isSameList and self:current() and not self:isOwn()) then
            self:receiveClose(sender);
        end

        return;
    end

    local State = toState(Content.Session);
    if (not State or (isSameList and (self:isOwn() or (tonumber(Content.revision) or 0) < self:revision()))) then
        return;
    end

    if (isSameList) then
        self:applyState(Content, State, sender);
        return;
    end

    self:offer(Content.id, sender, function ()
        self:applyState(Content, State, sender);
    end);
end

--- A hidden session: we only keep our own reserves
---
---@param Content table
---@param State table
---@param sender string
---@return nil
function Session:applyState(Content, State, sender)
    local Before = self:snapshot();
    local isSameList = Content.id == Before.id;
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
    elseif (isSameList) then
        Own = self:entryFor(GL:playerNameKey(self:ownName()));
    end

    local HardReserves = {};
    for _, Entry in pairs(type(Content.HardReserves) == "table" and Content.HardReserves or {}) do
        if (type(Entry) == "table" and toPositiveInteger(Entry.id)) then
            table.insert(HardReserves, { id = tonumber(Entry.id), ["for"] = tostring(Entry["for"] or ""), note = tostring(Entry.note or ""), });
        end
    end

    MetaData.partial = true;
    MetaData.revision = tonumber(Content.revision) or 1;
    MetaData.changedAt = now;
    MetaData.updatedAt = now;
    MetaData.lockedAt = 0;

    DB:set("SoftRes", {
        SoftReserves = Own and #Own.Items > 0 and { Own, } or {},
        HardReserves = HardReserves,
        MetaData = MetaData,
        Session = State,
        Changes = {},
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

    if (self:isHost()) then
        callback(self:submit(self:ownName(), Items, true));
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
        success, Reason = self:submit(name, Content.Items, true);
    end

    CommMessage:respond({
        id = self:isHost() and id or nil,
        success = success,
        Reason = Reason,
        Entry = self:isHost() and self:entryFor(GL:playerNameKey(name)) or nil,
    });
end

--[[ ALERTS ]]

--- Alerts wait until we're out of combat and show what's true by then
---
---@param method string
---@param Keys? string[] Players it's about
---@return nil
function Session:queueAlert(method, Keys)
    local isWaiting = next(self.QueuedAlerts) ~= nil;
    local Queued = self.QueuedAlerts[method] or {};

    for _, key in ipairs(Keys or {}) do
        Queued[key] = true;
    end

    self.QueuedAlerts[method] = Queued;

    if (isWaiting) then
        return;
    end

    GL:afterCombatDo(function ()
        local Alerts = self.QueuedAlerts;
        self.QueuedAlerts = {};

        if (Alerts.showOpenedAlert and self:isOpen()) then
            self:showOpenedAlert();
        end

        if (Alerts.showLockedAlert and self:current() and not self:isOpen()) then
            self:showLockedAlert();
        end

        if (Alerts.showChangedAlert) then
            self:showChangedAlert(GL:tableKeys(Alerts.showChangedAlert));
        end
    end);
end

---@return nil
function Session:showOpenedAlert()
    local State = self:current();

    GL.Interface.Alerts:fire("GargulAlert", {
        icon = ICON,
        title = L["Soft-reserves are open"],
        message = (L["Reserve up to %s items"]):format(State and State.maxReserves or 1),
        hint = L["Click to reserve"],
        onClick = function ()
            GL.Interface.SoftRes.Reserve:open();
        end,
    });
end

---@return nil
function Session:showLockedAlert()
    local changes = #self:changes();

    GL.Interface.Alerts:fire("GargulAlert", {
        icon = ICON,
        title = L["Soft-reserves are locked"],
        message = changes > 0 and (L["Changed in-game: %s"]):format(changes) or nil,
        hint = L["Click to see all reserves"],
        onClick = function ()
            GL.Interface.SoftRes.Overview:openChanges();
        end,
    });
end

---@param Keys? string[] Whose reserves changed, everyone's by default
---@return nil
function Session:showChangedAlert(Keys)
    local Names = {};

    if (GL:empty(Keys)) then
        Keys = {};

        for _, Change in ipairs(self:changes()) do
            table.insert(Keys, Change.key);
        end
    end

    table.sort(Keys);
    for _, key in ipairs(Keys) do
        table.insert(Names, GL:capitalize(key));
    end

    GL.Interface.Alerts:fire("GargulAlert", {
        icon = ICON,
        title = L["Soft-reserves changed in-game"],
        message = table.concat(Names, ", "),
        hint = L["Click to see the changes"],
        onClick = function ()
            GL.Interface.SoftRes.Overview:openChanges();
        end,
    });
end

--- List all changes in our own chat, for those who weren't there when they were made
---
---@return nil
function Session:printChanges()
    local Changes, ItemIDs = self:changes(), {};

    for _, Change in ipairs(Changes) do
        for _, itemID in ipairs(Change.Added) do table.insert(ItemIDs, itemID); end
        for _, itemID in ipairs(Change.Removed) do table.insert(ItemIDs, itemID); end
    end

    if (#Changes == 0) then
        return;
    end

    self:withLinks(ItemIDs, function (Links)
        GL:warning(L["These soft-reserves were changed in-game:"]);

        for index, Change in ipairs(Changes) do
            if (index > MAX_CHANGES_PRINTED) then
                GL:message((L["... and %d more"]):format(#Changes - MAX_CHANGES_PRINTED));
                break;
            end

            local Parts = changeParts(Change.Added, Change.Removed, Links, { added = L["Added: %s"], removed = L["Removed: %s"], });
            GL:message(("%s - %s"):format(GL:formatPlayerName(Change.name, { colorize = true, }), table.concat(Parts, " ")));
        end
    end);
end

--[[ CSV ]]

---@param value any
---@return string
local function csvValue(value)
    value = tostring(value == nil and "" or value);

    if (strfind(value, "[\",\n]")) then
        value = ("\"%s\""):format((value:gsub("\"", "\"\"")));
    end

    return value;
end

--- What was used of someone's bonus on an award
---
---@param Award table
---@return number
local function bonusUsed(Award)
    if (type(Award.BRBonus) == "table") then
        return (tonumber(Award.BRBonus.itemBonus) or 0) + (tonumber(Award.BRBonus.sharedBonus) or 0);
    end

    local boost = type(Award.BRBoost) == "table" and tonumber(Award.BRBoost.bonus) or 0;

    return (tonumber(Award.BRCost) or 0) + boost;
end

--- Everyone's reserves and what they won, one line per player and item
---
---@param Names table<number, string> Item names
---@return string
function Session:csv(Names)
    local Won = {};
    local id = DB:get("SoftRes.MetaData.id");

    for _, Award in pairs(DB:get("AwardHistory") or {}) do
        if (Award.softresID == id and Award.awardedTo) then
            local key = GL:playerNameKey(GL:disambiguateName(Award.awardedTo));
            local Details = (SoftRes.MaterializedData.DetailsByPlayerName or {})[key];
            local reservedID = SoftRes:sameItemKeys(Details and Details.Items, Award.itemID)[1] or Award.itemID;
            local wonKey = ("%s:%s"):format(key, tostring(reservedID));

            Won[wonKey] = Won[wonKey] or { amount = 0, bonus = 0, };
            Won[wonKey].amount = Won[wonKey].amount + 1;
            Won[wonKey].bonus = Won[wonKey].bonus + bonusUsed(Award);
        end
    end

    local Lines = {};
    local function add(key, class, itemID, amount, change)
        local Result = Won[("%s:%s"):format(key, itemID)] or { amount = 0, bonus = 0, };

        table.insert(Lines, {
            sortKey = ("%s:%012d"):format(key, itemID),
            text = table.concat({
                csvValue(GL:capitalize(key)), csvValue(class), itemID, csvValue(Names[itemID]), amount, Result.amount, Result.bonus, change,
            }, ","),
        });
    end

    for key, Details in pairs(SoftRes.MaterializedData.DetailsByPlayerName or {}) do
        local _, Added = self:changeFor(key);
        local AddedCounts = countItems(Added);

        for idString, amount in pairs(Details.Items or {}) do
            local itemID = tonumber(idString);
            add(key, Details.class, itemID, amount, AddedCounts[itemID] and "added" or "");
        end
    end

    -- Items someone no longer has at all
    for _, Change in ipairs(self:changes()) do
        local Kept = countItems(self:itemsOf(Change.key));

        for itemID in pairs(countItems(Change.Removed)) do
            if (not Kept[itemID]) then
                add(Change.key, SoftRes:getPlayerClass(Change.key), itemID, 0, "removed");
            end
        end
    end

    table.sort(Lines, function (a, b)
        return a.sortKey < b.sortKey;
    end);

    local Text = { "player,class,itemID,item,reserved,won,bonusUsed,changed", };
    for _, Line in ipairs(Lines) do
        table.insert(Text, Line.text);
    end

    return table.concat(Text, "\n");
end

---@return nil
function Session:exportCSV()
    self:withLinks(self:itemIDs(), function (Links)
        local Names = {};
        for itemID, link in pairs(Links) do
            Names[itemID] = link:match("%[(.-)%]") or link;
        end

        GL.Interface.TextExport:open(L["Soft-Reserves"], self:csv(Names));
    end);
end

GL:registerForInit(Session, { "SoftRes", });
