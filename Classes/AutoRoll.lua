local L = Gargul_L;

---@type GL
local _, GL = ...;

--[[ RULES
    An Auto roll profile's data:
    {
        [itemID] = action,                                -- Item rules for Gargul rolls
        GroupLoot = { [itemID] = action, },               -- Item rules for group loot
        Names = { { name = "*text*", action, appliesTo, }, },
        Qualities = { gargul = { [qualityKey] = action, }, group = { [qualityKey] = action, }, },
    }
    Actions are need, greed, pass or none (Do nothing), appliesTo is gargul, group or both.
    Item rules go by name (see ItemDataManager). An item rule beats a name rule, which beats a quality rule.
]]

---@class AutoRoll
---@field _initialized boolean
local AutoRoll = {
    _initialized = false,
    ACTIONS = { "need", "greed", "pass", "none", },
    QUALITIES = { [0] = "poor", "common", "uncommon", "rare", "epic", },
    GARGUL = "gargul",
    GROUP = "group",
    BOTH = "both",
};
GL.AutoRoll = AutoRoll;

local Profiles = GL.Profiles; ---@type Profiles
local NAMESPACE = Profiles.NAMESPACE_AUTOROLL;

---@return boolean
function AutoRoll:_init()
    if (self._initialized) then
        return false;
    end

    -- Ensure a Default profile exists for new users
    local profiles = Profiles:getProfiles(NAMESPACE);
    if (not next(profiles)) then
        Profiles:createProfile(NAMESPACE, L["Default"], {});
    elseif (not Profiles:getActiveProfileID(NAMESPACE)) then
        Profiles:setActiveProfile(NAMESPACE, next(profiles));
    end

    for _, profile in pairs(Profiles:getProfiles(NAMESPACE)) do
        GL.ItemDataManager:preloadNames(profile.data or {});
        GL.ItemDataManager:preloadNames(profile.data and profile.data.GroupLoot or {});
    end

    -- Items won outside of Gargul (master loot, group loot) don't count
    local function onItemWon(_, AwardEntry)
        if (AwardEntry
            and not AwardEntry.automaticallyAwarded
            and GL:playerNamesMatch(AwardEntry.awardedTo, GL.User.fqn)
        ) then
            local itemID = AwardEntry.itemID or GL:getItemIDFromLink(AwardEntry.itemLink);
            if (itemID) then
                self:removeRule(itemID, self.GARGUL);
            end
        end
    end;
    GL.Events:register("AutoRollItemAwardedListener", "GL.ITEM_AWARDED", onItemWon);
    GL.Events:register("AutoRollItemAwardedEditedListener", "GL.ITEM_AWARD_EDITED", onItemWon);

    GL.Events:register("AutoRollStartLootRollListener", "START_LOOT_ROLL", function (_, rollID)
        self:onLootRoll(rollID);
    end);

    GL.Events:register("AutoRollUserLeftGroupListener", "GL.USER_LEFT_GROUP", function ()
        self:leftGroup();
    end);

    GL:after(2, nil, function ()
        if (self:enabled() or self:enabledForGroupLoot()) then
            local profile = Profiles:getActiveProfile(NAMESPACE);
            if (profile and profile.name and self:hasRules(profile.data)) then
                local msg = (L["Auto roll is active ( profile: %s )"]):format(profile.name);
                GL:message(("|c00%s%s|r"):format(GL.Data.Constants.addonHexColor, msg));
            end
        end
    end);

    GL:after(8, "GargulAutoRollMigration", function ()
        if (GL.IsAddOnLoaded("GargulAutoRoll")) then
            local color = GL.Data.Constants.addonHexColor;
            GL:message(("|c00%s%s|r"):format(color, (L["now supports auto rolling: |c00%s/gl ar|r or |c00%s/gl autoroll|r"]):format(GL.Data.Constants.commandHexColor, GL.Data.Constants.commandHexColor)));
        end
    end);

    self._initialized = true;
    return true;
end

--- Whether the rules are used on Gargul rolls
---@return boolean
function AutoRoll:enabled()
    return GL.Settings:get("AutoRoll.enabled", false);
end

---@return boolean
function AutoRoll:enabledForGroupLoot()
    return GL.Settings:get("AutoRoll.groupLoot", false);
end

--[[ RULES ]]

---@return table
function AutoRoll:data()
    return Profiles:getProfileData(NAMESPACE);
end

---@param Data table
---@return nil
function AutoRoll:save(Data)
    Profiles:setProfileData(NAMESPACE, Data);
end

--- The scopes appliesTo covers
---
---@param appliesTo string gargul, group or both
---@return string[]
function AutoRoll:scopes(appliesTo)
    if (appliesTo == self.BOTH) then
        return { self.GARGUL, self.GROUP, };
    end

    return { appliesTo == self.GROUP and self.GROUP or self.GARGUL, };
end

---@param appliesTo string
---@param scope string gargul or group
---@return boolean
function AutoRoll:appliesTo(appliesTo, scope)
    return appliesTo == self.BOTH or appliesTo == scope;
end

--- The item ID keyed table with the item rules of a scope
---
---@param Data table
---@param scope? string gargul (default) or group
---@return table
function AutoRoll:itemTable(Data, scope)
    if (scope == self.GROUP) then
        Data.GroupLoot = Data.GroupLoot or {};
        return Data.GroupLoot;
    end

    return Data;
end

--- The item rule for an item, which may be stored under another item with the same name
---
---@param itemID number|string
---@param scope? string gargul (default) or group
---@return string|nil need, greed, pass or none
function AutoRoll:getRule(itemID, scope)
    local Data = self:data();
    local Table = scope == self.GROUP and (Data.GroupLoot or {}) or Data;
    local action = GL.ItemDataManager:valueByName(Table, itemID);

    return type(action) == "string" and action or nil;
end

--- Set the item rule of every given item, a rule per item name
---
---@param itemIDs table|number
---@param action string need, greed, pass or none
---@param appliesTo? string gargul (default), group or both
---@return boolean
function AutoRoll:setRule(itemIDs, action, appliesTo)
    if (not GL:inTable(self.ACTIONS, action)) then
        return false;
    end

    itemIDs = type(itemIDs) == "table" and itemIDs or { itemIDs, };

    local Data = self:data();
    local changed = false;

    for _, scope in ipairs(self:scopes(appliesTo)) do
        local Table = self:itemTable(Data, scope);

        for _, itemID in ipairs(itemIDs) do
            itemID = tonumber(itemID);

            if (itemID) then
                for _, key in ipairs(GL.ItemDataManager:keysByName(Table, itemID)) do
                    Table[key] = nil;
                end

                Table[itemID] = action;
                changed = true;
            end
        end
    end

    if (changed) then
        self:save(Data);
    end

    return changed;
end

---@param itemIDs table|number
---@param appliesTo? string gargul (default), group or both
---@return nil
function AutoRoll:removeRule(itemIDs, appliesTo)
    itemIDs = type(itemIDs) == "table" and itemIDs or { itemIDs, };

    local Data = self:data();

    for _, scope in ipairs(self:scopes(appliesTo)) do
        local Table = self:itemTable(Data, scope);

        for _, itemID in ipairs(itemIDs) do
            for _, key in ipairs(GL.ItemDataManager:keysByName(Table, itemID)) do
                Table[key] = nil;
            end
        end
    end

    self:save(Data);
end

--- Item rules of both scopes, keyed by item ID: { gargul = action, group = action, }
---
---@return table
function AutoRoll:itemRules()
    local Data = self:data();
    local Rules = {};

    for scope, Table in pairs({ [self.GARGUL] = Data, [self.GROUP] = Data.GroupLoot or {}, }) do
        for key, action in pairs(Table) do
            local itemID = tonumber(key);

            if (itemID and type(action) == "string") then
                Rules[itemID] = Rules[itemID] or {};
                Rules[itemID][scope] = action;
            end
        end
    end

    return Rules;
end

---@return nil
function AutoRoll:clearItemRules()
    local Data = self:data();

    for key in pairs(Data) do
        if (tonumber(key)) then
            Data[key] = nil;
        end
    end

    Data.GroupLoot = {};
    self:save(Data);
end

---@return table[] { name, action, appliesTo, }
function AutoRoll:nameRules()
    return self:data().Names or {};
end

--- Add a name rule, or change the one with the same name
---
---@param name string As stored: *text*, text*, *text or text
---@param action string
---@param appliesTo string
---@return boolean
function AutoRoll:setNameRule(name, action, appliesTo)
    name = tostring(name or "");

    if (strtrim((name:gsub("%*", ""))) == "" or not GL:inTable(self.ACTIONS, action)) then
        return false;
    end

    local Data = self:data();
    Data.Names = Data.Names or {};

    for _, Rule in ipairs(Data.Names) do
        if (GL.PackMule:isSamePattern(Rule.name, name)) then
            Rule.action, Rule.appliesTo = action, appliesTo or self.BOTH;
            self:save(Data);

            return true;
        end
    end

    table.insert(Data.Names, { name = name, action = action, appliesTo = appliesTo or self.BOTH, });
    self:save(Data);

    return true;
end

--- Change the name of a name rule, it keeps its place and action
---
---@param name string
---@param newName string
---@return boolean False when another rule already has that name
function AutoRoll:renameNameRule(name, newName)
    local Data = self:data();
    local Renamed;

    for _, Rule in ipairs(Data.Names or {}) do
        if (GL.PackMule:isSamePattern(Rule.name, name)) then
            Renamed = Rule;
        elseif (GL.PackMule:isSamePattern(Rule.name, newName)) then
            return false;
        end
    end

    if (not Renamed) then
        return false;
    end

    Renamed.name = newName;
    self:save(Data);

    return true;
end

---@param name string
---@return nil
function AutoRoll:removeNameRule(name)
    local Data = self:data();

    for index, Rule in ipairs(Data.Names or {}) do
        if (GL.PackMule:isSamePattern(Rule.name, name)) then
            table.remove(Data.Names, index);
            break;
        end
    end

    self:save(Data);
end

---@return nil
function AutoRoll:clearNameRules()
    local Data = self:data();
    Data.Names = {};
    self:save(Data);
end

---@param quality number|string Quality number or key (poor, common...)
---@return string|nil
function AutoRoll:qualityKey(quality)
    return self.QUALITIES[tonumber(quality) or -1] or (GL:inTable(self.QUALITIES, quality) and quality or nil);
end

---@param quality number|string
---@param scope string gargul or group
---@return string|nil
function AutoRoll:qualityRule(quality, scope)
    local key = self:qualityKey(quality);
    local Qualities = self:data().Qualities or {};

    return key and Qualities[scope] and Qualities[scope][key] or nil;
end

---@param quality number|string
---@param scope string gargul or group
---@param action? string Nothing or none removes it
---@return nil
function AutoRoll:setQualityRule(quality, scope, action)
    local key = self:qualityKey(quality);
    if (not key) then
        return;
    end

    local Data = self:data();
    Data.Qualities = Data.Qualities or {};
    Data.Qualities[scope] = Data.Qualities[scope] or {};
    Data.Qualities[scope][key] = action ~= "none" and GL:inTable(self.ACTIONS, action) and action or nil;
    self:save(Data);
end

--- Whether a profile's data holds any rule
---
---@param Data? table
---@return boolean
function AutoRoll:hasRules(Data)
    Data = Data or {};

    for key in pairs(Data) do
        if (tonumber(key)) then
            return true;
        end
    end

    if (next(Data.GroupLoot or {}) or next(Data.Names or {})) then
        return true;
    end

    for _, Rules in pairs(Data.Qualities or {}) do
        if (next(Rules)) then
            return true;
        end
    end

    return false;
end

---@return boolean True if any profile (not just the active one) has at least one rule
function AutoRoll:hasAnyRulesInAnyProfile()
    for _, profile in pairs(Profiles:getProfiles(NAMESPACE)) do
        if (profile and self:hasRules(profile.data)) then
            return true;
        end
    end

    return false;
end

--[[ DECIDING ]]

--- What to do with an item and why: an item rule beats a name rule, which beats a quality rule.
--- Group loot quality rules skip what PackMule always skipped (pets, recipes, untradable items...)
---
---@param Details table Item details as returned by GL:onItemLoadDo
---@param scope string gargul or group
---@return string|nil action need, greed or pass, nil to do nothing
---@return string|nil reason
function AutoRoll:decide(Details, scope)
    if (type(Details) ~= "table" or not Details.id) then
        return nil, nil;
    end

    local itemRule = self:getRule(Details.id, scope);
    if (itemRule) then
        return itemRule ~= "none" and itemRule or nil, L["Item rule"];
    end

    for _, Rule in ipairs(self:nameRules()) do
        if (self:appliesTo(Rule.appliesTo, scope)
            and GL.PackMule:lootMatchesSpecificRule(Details.name, Rule.name)
        ) then
            return Rule.action ~= "none" and Rule.action or nil, L["Name rule: %s"]:format(GL.PackMule:describeNamePattern(Rule.name));
        end
    end

    local action = self:qualityRule(Details.quality, scope);
    if (not action) then
        return nil, nil;
    end

    local qualityReason = L["%s quality rule"]:format(_G["ITEM_QUALITY" .. Details.quality .. "_DESC"] or self:qualityKey(Details.quality));

    if (scope == self.GROUP) then
        local skipped = GL.PackMule:unpassableReason(Details, Details.id, "group");
        if (skipped) then
            return nil, ("%s: %s"):format(qualityReason, skipped);
        end

        if (action == "need"
            and Details.bindType
            and GL:inTable({ GL.LE_ITEM_BIND_ON_ACQUIRE, GL.LE_ITEM_BIND_QUEST, }, Details.bindType)
            and not GL.User.hasAssist
            and not GL.Settings:get("AutoRoll.needWithoutAssist")
        ) then
            return nil, ("%s: %s"):format(qualityReason, L["Bind on Pickup items are only needed with lead or assist"]);
        end
    end

    return action, qualityReason;
end

--[[ GROUP LOOT ]]

--- Need, Greed or Pass on a group loot roll
---
---@param rollID number
---@return nil
function AutoRoll:onLootRoll(rollID)
    if (not rollID
        or not self:enabledForGroupLoot()
        or GL.GetLootMethod() == "master"
        or (GL.GargulMasterLoot and GL.GargulMasterLoot.Mode:isActive())
    ) then
        return;
    end

    local itemLink = GetLootRollItemLink(rollID);
    if (not itemLink) then
        return;
    end

    GL:onItemLoadDo(itemLink, function (Details)
        local action = self:decide(Details, self.GROUP);
        local roll = action and GL.Data.Constants.GroupLootActions[strupper(action)];

        if (roll) then
            RollOnLoot(rollID, roll);
        end
    end);
end

---@return nil
function AutoRoll:leftGroup()
    if (self:enabledForGroupLoot() and GL.Settings:get("AutoRoll.autoDisableGroupLoot")) then
        GL.Settings:set("AutoRoll.groupLoot", false);
    end
end

--[[ GARGUL ROLLS ]]

--- Find the bracket in SupportedRolls for need (MS) or greed (OS).
--- Need = first bracket with concernsOS false; Greed = first with concernsOS true.
---
---@param SupportedRolls table
---@param action string "need"|"greed"
---@return number|nil min
---@return number|nil max
function AutoRoll:getBracketForAction(SupportedRolls, action)
    if (not SupportedRolls or #SupportedRolls == 0) then
        return nil, nil;
    end

    local wantOS = (action == "greed");

    for _, Bracket in pairs(SupportedRolls) do
        local min = math.floor(tonumber(Bracket[2]) or 0);
        local max = math.floor(tonumber(Bracket[3]) or 0);
        local concernsOS = Bracket[5];

        -- Boosted roll buttons only have a label and a range, and can arrive after the roll started
        if (#Bracket >= 6 and max >= min) then
            if (wantOS and concernsOS) then
                return min, max;
            end
            if (not wantOS and not concernsOS) then
                return min, max;
            end
        end
    end

    -- Fallback: need = first bracket, greed = second
    local first = SupportedRolls[1];
    local second = SupportedRolls[2];

    if (action == "need" and first) then
        return math.floor(tonumber(first[2]) or 1), math.floor(tonumber(first[3]) or 100);
    end
    if (action == "greed" and second) then
        return math.floor(tonumber(second[2]) or 1), math.floor(tonumber(second[3]) or 99);
    end

    return nil, nil;
end

--- Perform the roll based on the rule. Returns true if a roll was performed.
---
---@param itemLink string
---@param itemID number
---@param SupportedRolls table
---@param rule string "need"|"greed"
---@return boolean
function AutoRoll:performAutoRoll(itemLink, itemID, SupportedRolls, rule)
    if (rule ~= "need" and rule ~= "greed") then
        return false;
    end

    local min, max = self:getBracketForAction(SupportedRolls, rule);
    if (not min or not max) then
        return false;
    end

    RandomRoll(min, max);
    return true;
end

--- Check if SupportedRolls has exactly two brackets: 1-100 (no OS) and 1-99 (OS), in any order.
--- Labels are ignored. Only RollTracking-style brackets (6 elements) count; BoostedRolls are excluded.
---
---@param SupportedRolls table
---@return boolean
function AutoRoll:areBracketsDefault(SupportedRolls)
    if (not SupportedRolls or #SupportedRolls ~= 2) then
        return false;
    end

    local rollTrackingBrackets = {};
    for _, b in ipairs(SupportedRolls) do
        if (type(b) == "table" and #b >= 6) then
            tinsert(rollTrackingBrackets, b);
        end
    end

    if (#rollTrackingBrackets ~= 2) then
        return false;
    end

    local first = rollTrackingBrackets[1];
    local second = rollTrackingBrackets[2];

    -- The master looter picks the order of the roll buttons
    if (first[5]) then
        first, second = second, first;
    end

    local firstMin = math.floor(tonumber(first[2]) or 0);
    local firstMax = math.floor(tonumber(first[3]) or 0);
    local firstOS = first[5];
    local secondMin = math.floor(tonumber(second[2]) or 0);
    local secondMax = math.floor(tonumber(second[3]) or 0);
    local secondOS = second[5];

    return firstMin == 1 and firstMax == 100 and not firstOS
        and secondMin == 1 and secondMax == 99 and secondOS;
end

--- Called when a roll starts. Returns handled, action. When handled is true, action is "rolled" or "passed".
---
---@param itemLink string
---@param itemID number
---@param SupportedRolls table
---@param Details? table Item details, for name and quality rules
---@return boolean handled
---@return string|nil action "rolled"|"passed" when handled
function AutoRoll:onRollStart(itemLink, itemID, SupportedRolls, Details)
    if (not self:enabled()) then
        return false;
    end

    if (not self:areBracketsDefault(SupportedRolls)) then
        return false;
    end

    if (type(Details) ~= "table") then
        local name, _, quality = GL.GetItemInfo(itemLink or itemID);
        Details = { id = itemID, name = name, quality = quality, };
    end

    Details.id = Details.id or itemID;

    local rule = self:decide(Details, self.GARGUL);
    if (not rule) then
        return false;
    end

    if (rule == "pass") then
        GL:success((L["You automatically passed on %s"]):format(itemLink));
        return true, "passed";
    end

    -- Delay the actual roll by 0.5 seconds so the automatic roll mesage doesn't preceed the raid leader's roll start message
    GL:after(.5, "AutoRollDelay", function ()
        local ok = self:performAutoRoll(itemLink, itemID, SupportedRolls, rule);
        if (ok) then
            local msg = rule == "need" and L["You automatically needed on %s"] or L["You automatically greeded on %s"];
            GL:success(msg:format(itemLink));
        end
    end);
    return true, "rolled";
end

-- Active profile is stored per character, keyed by User.fqn
GL:registerForInit(AutoRoll, { "User", });
