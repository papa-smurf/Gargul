local L = Gargul_L;

---@type GL
local _, GL = ...;

local DB = GL.DB; ---@type DB
local SoftRes = GL.SoftRes; ---@type SoftRes
local Session = GL.SoftResSession; ---@type SoftResSession
local countItems = Session.Internals.countItems;

--[[ CONSTANTS ]]
local MAX_CHAT_LENGTH = 235; -- 255 minus what GL:sendChatMessage puts in front
local MAX_CHANGES_PRINTED = 10;
local ANNOUNCE_DELAY = 5;
local ICON = "Interface\\AddOns\\Gargul\\Assets\\Icons\\softres";

--- What the group and we ourselves get to see of a session: chat messages, alerts and the CSV

--[[ HELPERS ]]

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
    for _, Change in ipairs(Changes) do
        table.insert(Parts, Change.name);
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

        if (Alerts.showOpenedAlert and self:canReserve()) then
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

--- Our session is gone, someone who outranks us uses other soft-reserves
---
---@param name string
---@return nil
function Session:showReplacedAlert(name)
    local title, message = L["Your soft-reserve session was ended"], (L["%s replaced it with other soft-reserves"]):format(name);

    GL:warning(("%s: %s"):format(title, message));
    GL.Interface.Alerts:fire("GargulAlert", {
        icon = ICON,
        title = title,
        message = message,
        duration = 15,
    });
end

--- Someone else runs our session now
---
---@param name string
---@return nil
function Session:showTakenOverAlert(name)
    local title, message = L["Your soft-reserve session was taken over"], (L["%s runs it from now on"]):format(name);

    GL:warning(("%s: %s"):format(title, message));
    GL.Interface.Alerts:fire("GargulAlert", {
        icon = ICON,
        title = title,
        message = message,
        hint = L["Click to see all reserves"],
        onClick = function ()
            SoftRes:drawOverview();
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
