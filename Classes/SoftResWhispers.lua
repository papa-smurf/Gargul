local L = Gargul_L;

---@type GL
local _, GL = ...;

local DB = GL.DB; ---@type DB
local SoftRes = GL.SoftRes; ---@type SoftRes
local Session = GL.SoftResSession; ---@type SoftResSession

--[[ CONSTANTS ]]
local MAX_CHOICES = 5; -- Search results we list
local MAX_AMOUNT = 40; -- The most reserves a session allows
local MAX_SEARCH_RESULTS = 30; -- More than we list: test items and duplicate names get dropped
local SEARCH_EXPIRES_AFTER = 300;

--- The !sr whisper, for players without Gargul:
---   !sr                 what you reserved
---   !sr [item][item]    adds to your reserves
---   !sr item name       same, or lists the matches
---   !sr [item] x3       reserves it 3 times in total, x0 removes it
---   !sr 2               picks from the list we sent: a search result, or what to replace when all reserves are used
---   !sr clear           removes all your reserves

---@param message string
---@param recipient string
---@return nil
local function whisper(message, recipient)
    GL:sendChatMessage(message, "WHISPER", nil, recipient);
end

---@param amount any
---@return number|nil
local function toAmount(amount)
    amount = tonumber(amount);

    return amount and math.min(amount, MAX_AMOUNT);
end

--- "Benediction x3" is "Benediction" and 3. "3x" and brackets work too, that's how we list reserves ourselves
---
---@param text string
---@return string, number|nil
local function splitAmount(text)
    local rest, amount = text:match("^(.-)%s+%(?[xX]%s?(%d+)%)?$");

    if (not rest) then
        rest, amount = text:match("^(.-)%s+%(?(%d+)[xX]%)?$");
    end
    if (not rest) then
        amount, rest = text:match("^(%d+)[xX]%s+(.+)$");
    end

    return rest or text, toAmount(amount);
end

--- The item links in a whisper, each with its own amount
---
---@param text string
---@return table[] { itemID, amount, }
local function linkedItems(text)
    -- Shorten every link to \1ID\2 first, then to \1ID*amount\2 when there's an amount next to it
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "");
    text = text:gsub("|Hitem:(%d+)[^|]*|h%[.-%]|h", "\1%1\2"):gsub("item:(%d+)[%d:%-]*", "\1%1\2");
    text = text:gsub("(\1%d+)\2%s*%(?[xX]%s?(%d+)%)?", "%1*%2\2")
        :gsub("(%d+)[xX]%s*(\1%d+)\2", "%2*%1\2")
        :gsub("(\1%d+)\2%s*%(?(%d+)[xX]%)?", "%1*%2\2");

    local Items = {};
    for itemID, amount in text:gmatch("\1(%d+)%*?(%d*)\2") do
        table.insert(Items, { itemID = tonumber(itemID), amount = toAmount(amount), });
    end

    return Items;
end

--- What comes after the command, nil when the message isn't for us
---
---@param message any
---@return string|nil
function Session:whisperArguments(message)
    -- Chat can't be read by addons during some fights
    if (type(message) ~= "string" or (type(issecretvalue) == "function" and issecretvalue(message))) then
        return nil;
    end

    local Prefixes = GL:explode(L["!sr|!softres|!softreserve"], "|") or {};
    table.sort(Prefixes, function (a, b)
        return strlen(a) > strlen(b);
    end);

    message = strtrim(message);
    for _, prefix in ipairs(Prefixes) do
        if (prefix ~= "" and GL:strStartsWith(strlower(message), strlower(prefix))) then
            local rest = strsub(message, strlen(prefix) + 1);

            -- Anything glued to the command (!sr?) isn't an item, but they do want to see their reserves
            return strfind(rest, "^[%s%[|]") and strtrim(rest) or "";
        end
    end
end

---@param message string
---@param sender string
---@return nil
function Session:handleWhisper(message, sender)
    local arguments = self:whisperArguments(message);
    if (not arguments) then
        return;
    end

    local State = self:current();
    local name = GL:disambiguateName(sender);
    local wantsChange = arguments ~= "";

    -- Only the host has everyone's reserves or can change them
    if (not self:knowsAllReserves() or (wantsChange and self:isOpen() and not self:isHost())) then
        whisper((L.CHAT["Whisper %s to see or change your soft-reserves"]):format(GL:formatPlayerName(State and State.host or "", { colorize = false, })), sender);
        return;
    end

    if (not wantsChange or not State) then
        self:whisperReserves(name, sender);
        return;
    end

    if (not self:isOpen()) then
        whisper(L.CHAT["Soft-reserves are locked"], sender);
        self:whisperReserves(name, sender);
        return;
    end

    self:changeByWhisper(name, sender, arguments);
end

---@param name string
---@param sender string
---@param arguments string
---@return nil
function Session:changeByWhisper(name, sender, arguments)
    local key = GL:playerNameKey(name);

    if (strlower(arguments) == "clear") then
        self:reserveByWhisper(name, sender, {}, self:itemsOf(name));
        return;
    end

    -- Links are always right, whatever else is in there
    local Items = linkedItems(arguments);
    if (#Items > 0) then
        self:reserveByWhisper(name, sender, Items);
        return;
    end

    local text, amount = splitAmount(arguments);
    local number = text:match("^%d+$") and tonumber(text);

    if (not number) then
        self:searchByWhisper(name, sender, text, amount);
        return;
    end

    local List = self.Searches[key];
    local pickedID = List and List.expiresAt >= GetTime() and List.ItemIDs[number];

    if (pickedID and List.Wanted) then
        table.insert(List.Dropped, pickedID);
        self:reserveByWhisper(name, sender, List.Wanted, List.Dropped);
    elseif (pickedID) then
        self:reserveByWhisper(name, sender, { { itemID = pickedID, amount = amount or List.amount, }, });
    elseif (number <= MAX_CHOICES) then
        whisper(L.CHAT["That number isn't on a list I sent you. Whisper me !sr followed by an item link or name"], sender);
    else
        self:reserveByWhisper(name, sender, { { itemID = number, amount = amount, }, });
    end
end

---@param name string
---@param sender string
---@param query string
---@param amount? number
---@return nil
function Session:searchByWhisper(name, sender, query, amount)
    local key = GL:playerNameKey(name);
    self.Searches[key] = nil;

    if (not GL.ItemDataManager:isReady()) then
        whisper(L.CHAT["I can't search by name. Whisper me !sr followed by an item link"], sender);
        return;
    end

    if (not GL.Interface.ItemPicker.isSearchable(query)) then
        whisper(L.CHAT["Type more of the name, or whisper me !sr followed by an item link"], sender);
        return;
    end

    GL.ItemDataManager:search(query, MAX_SEARCH_RESULTS, function (Results)
        local Matches = GL.Interface.ItemPicker.filterResults(Results);

        -- The full name was typed, longer names that happen to include it don't matter
        for _, Match in ipairs(Matches) do
            if (strlower(Match.itemName or "") == strlower(query)) then
                Matches = { Match, };
                break;
            end
        end

        if (#Matches == 0) then
            whisper(L.CHAT["I can't find that item. Whisper me !sr followed by an item link"], sender);
            return;
        end

        if (#Matches == 1) then
            self:reserveByWhisper(name, sender, { { itemID = Matches[1].itemID, amount = amount, }, });
            return;
        end

        -- Nothing is reserved until the player picks one
        local ItemIDs, Texts = {}, {};
        for index = 1, math.min(#Matches, MAX_CHOICES) do
            table.insert(ItemIDs, Matches[index].itemID);
            table.insert(Texts, Matches[index].itemLink);
        end

        self:whisperChoices(name, sender, { ItemIDs = ItemIDs, amount = amount, }, Texts, #Matches > MAX_CHOICES
            and L.CHAT["Whisper me !sr and a number, e.g. !sr 2. Not listed? Type more of the name or send an item link"]
            or L.CHAT["Whisper me !sr and a number, e.g. !sr 2"]);
    end);
end

--- Send a numbered list, the player answers with one of the numbers
---
---@param name string
---@param sender string
---@param List table { ItemIDs, amount, Wanted, Dropped, } Wanted is set when the answer is what to replace
---@param Texts string[] What to show for each item
---@param question string
---@return nil
function Session:whisperChoices(name, sender, List, Texts, question)
    List.expiresAt = GetTime() + SEARCH_EXPIRES_AFTER;
    self.Searches[GL:playerNameKey(name)] = List;

    local Parts = {};
    for index, text in ipairs(Texts) do
        table.insert(Parts, ("%s: %s"):format(index, text));
    end

    for _, line in ipairs(self:pack(self:withCommas(Parts))) do
        whisper(line, sender);
    end

    whisper(question, sender);
end

--- Add items to what a player has. An amount is how many they want in total, without one they get one more
---
---@param name string
---@param sender string
---@param Wanted table[] { itemID, amount, }
---@param Dropped? number[] Reserves to give up, one of each
---@return nil
function Session:reserveByWhisper(name, sender, Wanted, Dropped)
    local Items = GL:cloneTable(self:itemsOf(name));
    Dropped = Dropped or {};

    for _, itemID in ipairs(Dropped) do
        for index, reservedID in ipairs(Items) do
            if (reservedID == itemID) then
                table.remove(Items, index);
                break;
            end
        end
    end

    for _, Item in ipairs(Wanted) do
        local missing = 1;

        if (Item.amount) then
            local Same = GL:tableFlip(SoftRes:sameItemKeys(GL:tableFlip(Items), Item.itemID));
            local Kept = {};
            missing = Item.amount;

            for _, reservedID in ipairs(Items) do
                if (not Same[reservedID]) then
                    table.insert(Kept, reservedID);
                elseif (missing > 0) then
                    missing = missing - 1;
                    table.insert(Kept, reservedID);
                end
            end

            Items = Kept;
        end

        for _ = 1, missing do
            table.insert(Items, Item.itemID);
        end
    end

    local success, Reason = self:submit(name, Items, nil, sender);
    if (success) then
        self.Searches[GL:playerNameKey(name)] = nil;
        self:whisperReserves(name, sender);
    elseif (Reason.code ~= "limit" or not self:replaceByWhisper(name, sender, Items, Reason.value, Wanted, Dropped)) then
        whisper(self:reasonText(Reason, L.CHAT), sender);
    end
end

--- All reserves are used: ask what to give up, unless there's only one answer
---
---@param name string
---@param sender string
---@param Items number[] What they'd have, more than the limit
---@param limit number
---@param Wanted table[]
---@param Dropped number[]
---@return boolean handled False when the new items don't fit whatever they give up
function Session:replaceByWhisper(name, sender, Items, limit, Wanted, Dropped)
    local Counts, NewIDs = {}, {};
    for _, itemID in ipairs(Items) do
        Counts[itemID] = (Counts[itemID] or 0) + 1;
    end
    for _, Item in ipairs(Wanted) do
        for _, itemID in ipairs(SoftRes:sameItemKeys(Counts, Item.itemID)) do
            NewIDs[itemID] = true;
        end
    end

    local Others, Choices, Seen = {}, {}, {};
    for _, itemID in ipairs(Items) do
        if (not NewIDs[itemID]) then
            table.insert(Others, itemID);

            if (not Seen[itemID]) then
                Seen[itemID] = true;
                table.insert(Choices, itemID);
            end
        end
    end

    local excess = #Items - limit;
    if (excess > #Others) then
        return false;
    end

    if (excess == #Others or #Choices == 1) then
        for index = 1, excess do
            table.insert(Dropped, Others[index]);
        end

        self:reserveByWhisper(name, sender, Wanted, Dropped);
        return true;
    end

    self:withLinks(Choices, function (Links)
        local Texts = {};
        for _, itemID in ipairs(Choices) do
            table.insert(Texts, Counts[itemID] > 1 and (L.CHAT["%s (%sx)"]):format(Links[itemID], Counts[itemID]) or Links[itemID]);
        end

        self:whisperChoices(name, sender, { ItemIDs = Choices, Wanted = Wanted, Dropped = Dropped, }, Texts,
            (L.CHAT["You used all %s reserves. Whisper me !sr and a number to replace that item, e.g. !sr 2"]):format(limit));
    end);

    return true;
end

--- Tell a player what they reserved
---
---@param name string
---@param sender string
---@return nil
function Session:whisperReserves(name, sender)
    local Details = SoftRes:getDetailsForPlayer(name);
    local reserved = type(Details) == "table" and SoftRes:reserveCount(Details) or 0;
    local isOpen = self:isOpen();
    local isInGame = self:current() ~= nil or DB:get("SoftRes.MetaData.inGame");

    if (reserved == 0) then
        whisper(isOpen and (GL.ItemDataManager:isReady()
                and L.CHAT["You didn't reserve anything yet. Whisper me !sr followed by an item name or link"]
                or L.CHAT["You didn't reserve anything yet. Whisper me !sr followed by an item link"])
            or isInGame and L.CHAT["You didn't reserve anything"]
            or L.CHAT["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"], sender);
        return;
    end

    local ItemIDs = {};
    for _, idString in ipairs(Details.ItemOrder) do
        table.insert(ItemIDs, tonumber(idString));
    end

    self:withLinks(ItemIDs, function (Links)
        local Parts = {};

        for _, itemID in ipairs(ItemIDs) do
            local amount = Details.Items[tostring(itemID)] or 1;
            table.insert(Parts, amount > 1 and (L.CHAT["%s (%sx)"]):format(Links[itemID], amount) or Links[itemID]);
        end

        Parts[1] = (L.CHAT["You reserved %s"]):format(Parts[1]);
        for _, line in ipairs(self:pack(self:withCommas(Parts))) do
            whisper(line, sender);
        end

        -- Nudge players who didn't use all their reserves
        local limit = SoftRes:reserveLimitFor(name);
        if (reserved >= limit) then
            return;
        end

        if (isOpen) then
            local Hints = { (L.CHAT["You used %s of %s reserves. Whisper me !sr followed by an item to add more"]):format(reserved, limit), };
            if (self:current().maxPerItem > 1) then
                table.insert(Hints, L.CHAT["Put x2 behind an item to reserve it twice"]);
            end

            for _, line in ipairs(self:pack(Hints)) do
                whisper(line, sender);
            end
        elseif (not isInGame) then
            whisper((L.CHAT["You only reserved %s of %s items, add the rest on softres.it"]):format(reserved, limit), sender);
        end
    end);
end
