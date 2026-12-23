local L = Gargul_L;

---@type GL
local _, GL = ...;

local CommActions = GL.Data.Constants.Comm.Actions;

--[[ CONSTANTS ]]
local STORAGE_KEY = "Utility.BagInspector";
local ASK_TIMER = "BagInspector.ask";
local CHANGED_TIMER = "BagInspector.changed";
local TIMEOUT_TIMER = "BagInspector.timeout";
local ASK_DELAY = .3;
local RESPONSE_TIMEOUT = 5;
local MAX_ITEMS = 12;
local MAX_REQUIRED = 999;

-- Items sharing a name are counted together, some names are used by lots of items
local MAX_IDS_PER_ITEM = 8;
local MAX_REPORTED_ITEMS = 100;
local MAX_CHAT_LENGTH = 255;

--- Asks everyone in the group how many of certain items they have in their bags (/gl inspect)
---
---@class BagInspector
---@field Answers table<string, table<number, number>> Item counts by player key and item ID
---@field WaitingUntil table<string, number> When we give up on a player's answer, by player key
---@field AskedItems table<number, boolean>
---@field AskedPlayers table<string, boolean>
---@field IDsByItem table<number, number[]> Every item ID that counts towards an item on the list
local BagInspector = {
    Answers = {},
    WaitingUntil = {},
    AskedItems = {},
    AskedPlayers = {},
    IDsByItem = {},
    maxItems = MAX_ITEMS,
};
GL.BagInspector = BagInspector; ---@type BagInspector

---@param fqn string
---@return string
local function playerKey(fqn)
    return strlower(GL:formatPlayerName(fqn, { includeRealm = "always", }));
end

--[[ ANSWERING ]]

--- Someone wants to know how many of these items we have
---
---@param CommMessage CommMessage
---@return nil
function BagInspector:report(CommMessage)
    if (type(CommMessage.content) ~= "table") then
        return;
    end

    local Report = {};
    local items = 0;

    for _, requestedID in pairs(CommMessage.content) do
        local itemID = tonumber(requestedID);

        if (itemID and itemID > 0 and items < MAX_REPORTED_ITEMS) then
            items = items + 1;

            -- Older versions expect the exact key they asked for
            Report[requestedID] = GL.GetItemCount(itemID) or 0;
        end
    end

    CommMessage:respond(Report);
end

--[[ ITEM LISTS ]]

--- Items is the unsaved list, Lists holds the named ones and active is the index of the one in use (0 = unsaved)
---
---@return table { Items, Lists, active }
function BagInspector:storage()
    local Storage = GL.DB:get(STORAGE_KEY);

    if (type(Storage) ~= "table") then
        Storage = { Items = {}, Lists = {}, active = 0, };
        GL.DB:set(STORAGE_KEY, Storage);
    end

    return Storage;
end

---@return table[] { name, Items }
function BagInspector:lists()
    return self:storage().Lists;
end

---@return number 0 for the unsaved list
function BagInspector:activeIndex()
    local Storage = self:storage();

    return Storage.Lists[Storage.active] and Storage.active or 0;
end

---@return table[] { id, required }
function BagInspector:items()
    local List = self:lists()[self:activeIndex()];

    return List and List.Items or self:storage().Items;
end

---@param index number 0 for the unsaved list
---@return nil
function BagInspector:activate(index)
    self:storage().active = index;
    self:itemsChanged();
end

--- Keep the current items as a named list and switch to it
---
---@param name? string
---@return nil
function BagInspector:saveList(name)
    name = strtrim(name or "");

    if (name == "") then
        return;
    end

    local Items = {};
    for _, Item in ipairs(self:items()) do
        table.insert(Items, { id = Item.id, required = Item.required, });
    end

    table.insert(self:lists(), { name = name, Items = Items, });
    self:activate(#self:lists());
end

---@param name? string
---@return nil
function BagInspector:renameList(name)
    local List = self:lists()[self:activeIndex()];
    name = strtrim(name or "");

    if (List and name ~= "") then
        List.name = name;
        self:changed();
    end
end

---@return nil
function BagInspector:deleteList()
    local index = self:activeIndex();

    if (index > 0) then
        table.remove(self:lists(), index);
        self:activate(0);
    end
end

--- Start over with an empty unsaved list, named lists stay as they are
---
---@return nil
function BagInspector:clear()
    self:storage().Items = {};
    self:activate(0);
end

--- Add an item and ask the group about it
---
---@param itemID number
---@param required? number How many every player should have, 1 by default
---@return boolean
function BagInspector:add(itemID, required)
    local Items = self:items();
    local name = GL.GetItemInfo(itemID);

    for _, Item in ipairs(Items) do
        if (Item.id == itemID or (name and GL.GetItemInfo(Item.id) == name)) then
            GL:notice(L["That item is already on the list"]);
            return false;
        end
    end

    if (#Items >= MAX_ITEMS) then
        GL:warning((L["You can check up to %d items at once"]):format(MAX_ITEMS));
        return false;
    end

    table.insert(Items, { id = itemID, required = required or 1, });
    self:itemsChanged();

    return true;
end

---@param itemID number
---@return nil
function BagInspector:remove(itemID)
    local Items = self:items();

    for index, Item in ipairs(Items) do
        if (Item.id == itemID) then
            table.remove(Items, index);
            break;
        end
    end

    self:changed();
end

---@param itemID number
---@return number
function BagInspector:required(itemID)
    for _, Item in ipairs(self:items()) do
        if (Item.id == itemID) then
            return Item.required or 1;
        end
    end

    return 1;
end

---@param itemID number
---@param required? number
---@return nil
function BagInspector:setRequired(itemID, required)
    for _, Item in ipairs(self:items()) do
        if (Item.id == itemID) then
            Item.required = math.max(1, math.min(MAX_REQUIRED, math.floor(required or 1)));
        end
    end

    self:changed();
end

--[[ OPENING ]]

--- Everyone may check their own bags, in a group it's up to whoever runs it
---
---@return boolean
function BagInspector:canInspect()
    return not GL.User.isInGroup or GL.User.hasAssist or GL.User.isMasterLooter or false;
end

--- The item IDs in a mix of IDs and item links, whatever separates them
---
---@param input? string
---@return number[]
function BagInspector:parse(input)
    local ItemIDs, Seen = {}, {};

    -- Item names can hold numbers, so only the ID of a link can stay
    input = gsub(input or "", "|c.-|Hitem:(%d+).-|h.-|h|r", " %1 ");

    for number in input:gmatch("%d+") do
        local itemID = GL.Interface.ItemPicker.itemIDFromInput(number);

        if (itemID and not Seen[itemID]) then
            Seen[itemID] = true;
            table.insert(ItemIDs, itemID);
        end
    end

    return ItemIDs;
end

--- Open the window with the last used items, or with the given ones
---
---@param input? string Item IDs and/or links
---@return nil
function BagInspector:inspect(input)
    if (not self:canInspect()) then
        GL:error(L["You need to be the master looter or have an assist / lead role!"]);
        return;
    end

    local ItemIDs = self:parse(input);

    if (ItemIDs[1]) then
        self:clear();

        for index = 1, math.min(#ItemIDs, MAX_ITEMS) do
            self:add(ItemIDs[index]);
        end

        if (#ItemIDs > MAX_ITEMS) then
            GL:warning((L["You can check up to %d items at once"]):format(MAX_ITEMS));
        end
    elseif (strtrim(input or "") ~= "") then
        GL:warning(L["Invalid item link or ID"]);
    end

    GL.Interface.BagInspector:open();
end

--[[ ASKING ]]

--- Answers come in bursts, tell the window once they're in
---
---@return nil
function BagInspector:changed()
    GL:after(.1, CHANGED_TIMER, function ()
        GL.Interface.BagInspector:refresh();
    end);
end

--- Items picked in quick succession go out together
---
---@return nil
function BagInspector:itemsChanged()
    for _, Item in ipairs(self:items()) do
        if (not self.AskedItems[Item.id]) then
            self:expectAnswers();
            break;
        end
    end

    self:changed();

    GL:after(ASK_DELAY, ASK_TIMER, function ()
        self:askAboutNewItems();
    end);
end

--- Forget all answers and ask everyone about every item
---
---@return nil
function BagInspector:refresh()
    self.Answers, self.WaitingUntil = {}, {};
    self.AskedItems, self.AskedPlayers = {}, {};
    self.IDsByItem = {};
    self:askAboutNewItems();
    self:changed();
end

--- Give players a couple of seconds to answer, no answer means no (working) Gargul
---
---@param key? string Only this player
---@return nil
function BagInspector:expectAnswers(key)
    local deadline = GetTime() + RESPONSE_TIMEOUT;

    if (key) then
        self.WaitingUntil[key] = deadline;
    else
        GL:forEachGroupMember(function (Member)
            self.WaitingUntil[playerKey(Member.fqn)] = deadline;
        end);
    end

    GL:after(RESPONSE_TIMEOUT + .1, TIMEOUT_TIMER, function ()
        self:changed();
    end);
end

--- Every item ID that counts as this item: the item itself and those sharing its name
---
---@param itemID number
---@return number[]
function BagInspector:itemIDs(itemID)
    if (self.IDsByItem[itemID]) then
        return self.IDsByItem[itemID];
    end

    local IDs = { itemID, };
    local name = GL.GetItemInfo(itemID);

    -- Try again once the item is loaded
    if (not name) then
        return IDs;
    end

    local Named = GL.ItemDataManager:itemIDsNamed(name, true);
    table.sort(Named);

    for _, namedID in ipairs(Named) do
        if (namedID ~= itemID and #IDs < MAX_IDS_PER_ITEM) then
            table.insert(IDs, namedID);
        end
    end

    self.IDsByItem[itemID] = IDs;

    return IDs;
end

---@return nil
function BagInspector:askAboutNewItems()
    if (not self:canInspect()) then
        return;
    end

    local NewItems = {};
    for _, Item in ipairs(self:items()) do
        if (not self.AskedItems[Item.id]) then
            self.AskedItems[Item.id] = true;
            table.insert(NewItems, Item.id);
        end
    end

    if (not NewItems[1]) then
        return;
    end

    GL:forEachGroupMember(function (Member)
        if (Member.online ~= false) then
            self.AskedPlayers[playerKey(Member.fqn)] = true;
        end
    end);
    self:expectAnswers();

    -- Finding items with the same name takes a loaded item
    GL:onItemLoadDo(NewItems, function ()
        self:ask(NewItems);
    end);
end

---@param ItemIDs number[]
---@param recipient? string Ask one player instead of the whole group
---@return nil
function BagInspector:ask(ItemIDs, recipient)
    local Requested, Content = {}, {};

    for _, itemID in ipairs(ItemIDs) do
        for _, id in ipairs(self:itemIDs(itemID)) do
            if (not Requested[id]) then
                Requested[id] = true;
                table.insert(Content, tostring(id));
            end
        end
    end

    -- No need to wait for our own answer
    if (not recipient) then
        local Own = {};
        for id in pairs(Requested) do
            Own[id] = GL.GetItemCount(id) or 0;
        end

        self:receive(GL.User.fqn, Own, Requested);
    end

    self:send(Content, recipient, function (Response)
        self:receive(Response.senderFqn or Response.Sender.fqn, Response.content, Requested);
    end);
end

---@param Content string[]
---@param recipient? string
---@param onResponse fun(Response: table): nil
---@return nil
function BagInspector:send(Content, recipient, onResponse)
    GL.CommMessage.new({
        action = CommActions.inspectBags,
        content = Content,
        channel = recipient and "WHISPER" or "GROUP",
        recipient = recipient,
        onResponse = onResponse,
    }):send();
end

---@param fqn string
---@param Counts any What the player sent us
---@param Requested table<number, boolean>
---@return nil
function BagInspector:receive(fqn, Counts, Requested)
    if (type(Counts) ~= "table") then
        return;
    end

    local key = playerKey(fqn);
    local Answer = self.Answers[key] or {};

    for id, count in pairs(Counts) do
        local itemID = tonumber(id);
        count = tonumber(count);

        if (itemID and Requested[itemID] and count and count >= 0) then
            Answer[itemID] = math.floor(count);
            self.Answers[key] = Answer;
        end
    end

    self:changed();
end

--- Ask players who joined or came online since we asked the group
---
---@return nil
function BagInspector:rosterChanged()
    -- Not just the current list: we don't ask again when switching between lists
    local ItemIDs = {};
    for itemID in pairs(self.AskedItems) do
        table.insert(ItemIDs, itemID);
    end
    table.sort(ItemIDs);

    if (ItemIDs[1] and self:canInspect()) then
        GL:forEachGroupMember(function (Member)
            local key = playerKey(Member.fqn);

            if (Member.online == false) then
                self.AskedPlayers[key] = nil;
            elseif (not self.AskedPlayers[key]) then
                self.AskedPlayers[key] = true;
                self:expectAnswers(key);
                self:ask(ItemIDs, Member.fqn);
            end
        end);
    end

    self:changed();
end

--[[ RESULTS ]]

--- How many of an item someone has, nil when we don't know
---
---@param key string
---@param itemID number
---@return number|nil
function BagInspector:count(key, itemID)
    local Answer = self.Answers[key];
    local total;

    for _, id in ipairs(Answer and self:itemIDs(itemID) or {}) do
        if (Answer[id]) then
            total = (total or 0) + Answer[id];
        end
    end

    return total;
end

--- Everyone in the group with what they have. Counts and Short are in the order of the item list, Counts has holes
---
---@return table[] { fqn, key, name, class, status, Counts, Short, isShort } status: answered, waiting, noResponse or offline
function BagInspector:players()
    local Items = self:items();
    local Players = {};

    GL:forEachGroupMember(function (Member)
        local key = playerKey(Member.fqn);
        local Player = {
            fqn = Member.fqn,
            key = key,
            name = GL:formatPlayerName(Member.name),
            class = Member.class,
            isOffline = Member.online == false,
            isWaiting = Member.online ~= false and (self.WaitingUntil[key] or 0) > GetTime(),
            isShort = false,
            Counts = {},
            Short = {},
        };
        local answered = false;

        for index, Item in ipairs(Items) do
            local count = self:count(key, Item.id);

            if (count) then
                answered = true;
                Player.Counts[index] = count;
                Player.Short[index] = count < (Item.required or 1);
                Player.isShort = Player.isShort or Player.Short[index];
            end
        end

        Player.status = (answered and "answered")
            or (Player.isOffline and "offline")
            or (Player.isWaiting and "waiting")
            or "noResponse";
        table.insert(Players, Player);
    end);

    table.sort(Players, function (a, b)
        return strlower(a.name) < strlower(b.name);
    end);

    return Players;
end

--[[ REPORTING ]]

--- Spread names over as many chat messages as they need
---
---@param Lines string[]
---@param message string With a %s for the names
---@param Names string[]
---@return nil
local function addLines(Lines, message, Names)
    local names;

    for _, name in ipairs(Names) do
        local longer = names and ("%s, %s"):format(names, name) or name;

        if (names and strlen(message) - 2 + strlen(longer) > MAX_CHAT_LENGTH) then
            table.insert(Lines, (gsub(message, "%%s", (gsub(names, "%%", "%%%%")))));
            longer = name;
        end

        names = longer;
    end

    if (names) then
        table.insert(Lines, (gsub(message, "%%s", (gsub(names, "%%", "%%%%")))));
    end
end

--- Who is missing what, a message per item, and who didn't answer
---
---@return string[]
function BagInspector:reportLines()
    local Lines = {};
    local Players = self:players();

    for index, Item in ipairs(self:items()) do
        local required = Item.required or 1;
        local _, itemLink = GL.GetItemInfo(Item.id);
        local item = itemLink or ("item:%d"):format(Item.id);
        local Names = {};

        for _, Player in ipairs(Players) do
            if (Player.Short[index]) then
                table.insert(Names, required > 1 and ("%s (%d)"):format(Player.name, Player.Counts[index]) or Player.name);
            end
        end

        item = required > 1 and ("%sx%d"):format(item, required) or item;
        addLines(Lines, (L.CHAT["Missing %s: %s"]):format(item, "%s"), Names);
    end

    local Silent = {};
    for _, Player in ipairs(Players) do
        if (Player.status == "noResponse") then
            table.insert(Silent, Player.name);
        end
    end
    addLines(Lines, L.CHAT["No bag check answer from: %s"], Silent);

    return Lines;
end

--- Post who is missing what in group chat
---
---@return nil
function BagInspector:postReport()
    local Lines = self:reportLines();

    if (not Lines[1]) then
        GL:success(L["Nobody is missing anything"]);
        return;
    end

    for _, line in ipairs(Lines) do
        GL:sendChatMessage(line, "GROUP", nil, nil, false);
    end
end
