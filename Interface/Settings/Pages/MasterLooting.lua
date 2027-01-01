---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;
SettingsWindow.Pages = SettingsWindow.Pages or {};

local Pages = SettingsWindow.Pages;
local Format = SettingsWindow.Rows.Format;
local Options = SettingsWindow.Rows.Options;

---@param text string
---@return number|nil
local function wholeNumber(text)
    local value = tonumber(text);

    return value and value == math.floor(value) and value or nil;
end

--[[ ROLLING OUT LOOT ]]

local LOOT_THRESHOLDS = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary", };

Pages.rollingOut = {
    id = "rollingOut",
    title = L["Rolling out loot"],
    keywords = L["master looter roll off countdown"],
    Groups = {
        {
            title = L["Master looter"],
            Settings = {
                {
                    id = "MasterLooting.autoOpenMasterLooterDialog",
                    type = "checkbox",
                    label = L["Master looter window"],
                    description = L["Opens when you become master looter, for clearing and importing data"],
                    keywords = L["popup"],
                },
                {
                    id = "MasterLooting.announceMasterLooter",
                    type = "checkbox",
                    label = L["Announce that you're master looter"],
                    description = L["Post a message in chat when you become master looter"],
                },
                {
                    id = "MasterLooting.preferredMasterLootingThreshold",
                    type = "select",
                    label = L["Master loot threshold"],
                    description = L["Items of this quality or better go through master loot"],
                    keywords = L["quality"],
                    options = function ()
                        return Options.quality(0, 5);
                    end,
                    showIf = function ()
                        return GL.isEra;
                    end,
                },
                {
                    id = "masterLooting.applyThreshold",
                    type = "button",
                    label = L["Use master loot"],
                    description = L["Switch your group to master loot with you as looter and the threshold above"],
                    keywords = L["loot method"],
                    buttonText = L["Apply"],
                    showIf = function ()
                        return GL.isEra;
                    end,
                    action = function ()
                        local threshold = Settings:get("MasterLooting.preferredMasterLootingThreshold");

                        GL.SetLootMethod("master", GL.User.name, LOOT_THRESHOLDS[threshold] or "uncommon");
                    end,
                },
            },
        },
        {
            title = L["Roll announcements"],
            Settings = {
                {
                    id = "MasterLooting.announceRollStart",
                    type = "checkbox",
                    label = L["Announce the start of a roll"],
                    description = L["Post the item and roll note in raid warning"],
                    keywords = L["rw raid warning"],
                },
                {
                    id = "MasterLooting.announceRollEnd",
                    type = "checkbox",
                    label = L["Announce the end of a roll"],
                    description = L["Post in raid warning when the roll timer runs out"],
                    keywords = L["rw raid warning"],
                },
                {
                    id = "MasterLooting.doCountdown",
                    type = "checkbox",
                    label = L["Count down in chat"],
                    description = L["Post the seconds left when a roll is about to end"],
                    keywords = L["timer"],
                },
                {
                    id = "MasterLooting.numberOfSecondsToCountdown",
                    type = "slider",
                    label = L["Start the countdown at"],
                    min = 3,
                    max = 25,
                    step = 1,
                    format = Format.seconds,
                    parent = "MasterLooting.doCountdown",
                },
                {
                    id = "MasterLooting.announceCountdownOnce",
                    type = "checkbox",
                    label = L["Only once"],
                    description = L["Post the seconds left once instead of every second"],
                    parent = "MasterLooting.doCountdown",
                },
            },
        },
        {
            title = L["Roll note"],
            Settings = {
                {
                    id = "MasterLooting.defaultRollOffNote",
                    type = "text",
                    label = L["Default roll note"],
                    description = L["Shown when you roll out an item. Pipes ( | ) can't be used"],
                    keywords = L["ms os message"],
                    parse = function (text)
                        return not text:find("|", 1, true) and text or nil;
                    end,
                },
                {
                    id = "MasterLooting.alwaysUseDefaultNote",
                    type = "checkbox",
                    label = L["Always use the default note"],
                    description = L["Use your default note even when the item has a priority from TMB, DFT or softres"],
                    onChange = function ()
                        GL.MasterLooterUI:updateItemNote();
                    end,
                },
            },
        },
        {
            title = L["Roll out window"],
            Settings = {
                {
                    id = "UI.RollOff.closeOnStart",
                    type = "checkbox",
                    label = L["Close when a roll starts"],
                },
                {
                    id = "UI.RollOff.closeOnAward",
                    type = "checkbox",
                    label = L["Close after awarding"],
                },
            },
        },
    },
};

--[[ ROLL TRACKING ]]

---@class SettingsWindowBrackets
local Brackets = {};
SettingsWindow.Brackets = Brackets;

--- RollTracking.Brackets holds { { identifier, min, max, priority, concernsOS, givesPlusOne, }, }
---
---@return table[]
function Brackets:entries()
    local Entries = {};

    for _, Bracket in ipairs(Settings:get("RollTracking.Brackets") or {}) do
        table.insert(Entries, {
            identifier = tostring(Bracket[1] or ""),
            min = tostring(Bracket[2] or ""),
            max = tostring(Bracket[3] or ""),
            priority = tostring(Bracket[4] or ""),
            os = GL:toboolean(Bracket[5]),
            plusOne = GL:toboolean(Bracket[6]),
        });
    end

    -- Not a bracket, but it can be dragged between their buttons
    if (GL.BoostedRolls:enabled()) then
        local index = GL.BoostedRolls:buttonIndex(Settings:get("BoostedRolls.buttonPosition"), #Entries);

        table.insert(Entries, index, {
            locked = {
                text = Settings:get("BoostedRolls.identifier", "BR"),
                buttonText = ("%s  >"):format(L["Boosted rolls"]),
                onClick = function ()
                    SettingsWindow:showSetting("BoostedRolls.identifier");
                end,
            },
        });
    end

    return Entries;
end

--- Save the brackets and where the boosted roll button sits between them
---
---@param Entries table[]
---@return nil
function Brackets:save(Entries)
    local Stored = {};
    local position;

    for _, Entry in ipairs(Entries) do
        if (Entry.locked) then
            position = #Stored + 1;
        else
            table.insert(Stored, { Entry.identifier, Entry.min, Entry.max, Entry.priority, Entry.os == true, Entry.plusOne == true, });
        end
    end

    Settings:set("RollTracking.Brackets", Stored);

    if (position) then
        Settings:set("BoostedRolls.buttonPosition", position <= #Stored and position or 0);
    end
end

---@return nil
function Brackets:refresh()
    if (self.Table) then
        self.Table:items(self:entries());
    end
end

---@param Parent table
---@return table
function Brackets:build(Parent)
    local width = UI:theme().Settings.numberWidth;

    self.Table = UI.EditTable(Parent)
        :columns({
            {
                key = "identifier",
                text = L["Identifier"],
                help = L["Shown on the roll buttons"],
                placeholder = L["MS"],
                grow = true,
                unique = true,
                parse = function (text)
                    return text ~= "" and text or nil;
                end,
            },
            {
                key = "min",
                text = L["Min"],
                width = width,
                hint = L["A whole number, 1 or higher"],
                parse = function (text)
                    local value = wholeNumber(text);

                    return value and value >= 1 and value or nil;
                end,
            },
            {
                key = "max",
                text = L["Max"],
                width = width,
                hint = L["A whole number, at least the minimum"],
                parse = function (text, Line)
                    local value = wholeNumber(text);
                    local min = wholeNumber(strtrim(Line.Controls.min:getText())) or 1;

                    return value and value >= min and value or nil;
                end,
            },
            {
                key = "priority",
                text = L["Priority"],
                help = L["Rolls with priority 1 are sorted on top"],
                width = width,
                hint = L["A whole number, 1 or higher"],
                parse = function (text)
                    local value = wholeNumber(text);

                    return value and value >= 1 and value or nil;
                end,
            },
            { key = "os", type = "checkbox", text = L["OS"], help = L["Rolls in this bracket count as off-spec"], width = width / 2, },
            { key = "plusOne", type = "checkbox", text = L["+1"], help = L["Winning in this bracket gives a +1"], width = width / 2, },
        })
        :sortable(L["Drag to change the order of the roll buttons"])
        :addText(L["Add bracket"])
        :maxLines(10)
        :onChange(function (_, Entries)
            self:save(Entries);
        end);

    return self.Table;
end

Pages.rollTracking = {
    id = "rollTracking",
    title = L["Roll tracking"],
    description = L["Which rolls Gargul counts, and how they're sorted in the roll out window."],
    keywords = L["brackets rnd ms os"],
    error = {
        text = function ()
            return GL.BoostedRolls:identifierError();
        end,
        setting = "BoostedRolls.identifier",
    },
    Groups = {
        {
            title = L["Roll brackets"],
            Settings = {
                {
                    id = "RollTracking.Brackets",
                    type = "custom",
                    label = L["Roll brackets"],
                    description = L["A roll counts when it's in one of these ranges, like /roll 100 for MS and /roll 99 for OS"],
                    keywords = L["rnd range identifier priority plus one"],
                    watch = { "BoostedRolls.enabled", "BoostedRolls.identifier", "BoostedRolls.buttonPosition", },
                    build = function (Parent, Row)
                        Row.fill = function ()
                            Brackets:refresh();
                        end;

                        return Brackets:build(Parent);
                    end,
                },
                {
                    id = "rollTracking.resetBrackets",
                    type = "button",
                    label = L["Default brackets"],
                    description = L["Back to /roll 100 for MS and /roll 99 for OS"],
                    buttonText = L["Reset"],
                    confirm = L["Replace your roll brackets with the default ones?"],
                    action = function ()
                        Settings:set("RollTracking.Brackets", GL:cloneTable(Settings.Defaults.RollTracking.Brackets));
                        Settings:set("BoostedRolls.buttonPosition", Settings.Defaults.BoostedRolls.buttonPosition);
                        Brackets:refresh();
                    end,
                },
            },
        },
        {
            title = L["Tracking"],
            Settings = {
                {
                    id = "RollTracking.trackAll",
                    type = "checkbox",
                    label = L["Track all rolls"],
                    description = L["Also track rolls outside the brackets, with the range they rolled in"],
                },
                {
                    id = "RollTracking.rollOffEndLeeway",
                    type = "slider",
                    label = L["Accept late rolls"],
                    description = L["Rolls still count this long after the timer ends"],
                    keywords = L["leeway delay"],
                    min = 1,
                    max = 20,
                    step = 1,
                    format = Format.seconds,
                },
            },
        },
        {
            title = L["Sorting"],
            help = L["Rolls are sorted by bracket priority first, then by these"],
            Settings = {
                {
                    id = "RollTracking.sortBySoftRes",
                    type = "checkbox",
                    label = L["Soft-reserves first"],
                    keywords = L["softres sr"],
                },
                {
                    id = "RollTracking.sortByTMBWishlist",
                    type = "checkbox",
                    label = L["Wishlists first"],
                    keywords = L["tmb dft wishlist"],
                },
                {
                    id = "RollTracking.sortByTMBPrio",
                    type = "checkbox",
                    label = L["Loot priorities first"],
                    keywords = L["tmb dft prio"],
                },
                {
                    id = "RollTracking.sortByPlusOne",
                    type = "select",
                    label = L["Sort by +1"],
                    keywords = L["plus one"],
                    options = function ()
                        return {
                            { value = 0, text = L["Don't sort"], },
                            { value = "ASC", text = L["Lowest +1 first"], },
                            { value = "DESC", text = L["Highest +1 first"], },
                        };
                    end,
                },
            },
        },
    },
};

--[[ AWARDING ]]

Pages.awarding = {
    id = "awarding",
    title = L["Awarding"],
    description = L["Gargul announces winners and helps you trade items to them."],
    keywords = L["award winner trade"],
    Groups = {
        {
            title = L["Announcements"],
            Settings = {
                {
                    id = "AwardingLoot.awardMessagesEnabled",
                    type = "checkbox",
                    label = L["Announce winners"],
                    description = L["Post who won an item in group or raid chat"],
                    keywords = L["award message"],
                },
                {
                    id = "AwardingLoot.announceAwardMessagesInRW",
                    type = "checkbox",
                    label = L["Use raid warning"],
                    keywords = L["rw"],
                    parent = "AwardingLoot.awardMessagesEnabled",
                },
                {
                    id = "AwardingLoot.announceAwardMessagesInGuildChat",
                    type = "checkbox",
                    label = L["Also in guild chat"],
                    description = L["Announce items won by guild members in guild chat"],
                    parent = "AwardingLoot.awardMessagesEnabled",
                },
                {
                    id = "AwardingLoot.announcePlusOnes",
                    type = "checkbox",
                    label = L["Include the winner's +1"],
                    description = L["Only when it's above 0"],
                    keywords = L["plus one"],
                    parent = "AwardingLoot.awardMessagesEnabled",
                },
                {
                    id = "AwardingLoot.includeRollDetails",
                    type = "checkbox",
                    label = L["Include the winning roll"],
                    description = L["Roll type, amount and range"],
                    parent = "AwardingLoot.awardMessagesEnabled",
                },
                {
                    id = "PackMule.announceDisenchantedItems",
                    type = "checkbox",
                    label = L["Announce disenchanted items"],
                    description = L["Post a message when an item is marked as disenchanted"],
                    keywords = L["de enchanter"],
                },
            },
        },
        {
            title = L["Trading"],
            Settings = {
                {
                    id = "AwardingLoot.autoTradeAfterAwardingAnItem",
                    type = "checkbox",
                    label = L["Trade the winner"],
                    description = L["After awarding an item from your bags, open a trade with the winner when they're close"],
                    keywords = L["auto trade"],
                },
                {
                    id = "AwardingLoot.autoTradeDisenchanter",
                    type = "checkbox",
                    label = L["Trade the disenchanter"],
                    description = L["Same for items you mark as disenchanted"],
                    keywords = L["auto trade de enchanter"],
                },
                {
                    id = "AwardingLoot.autoTradeInCombat",
                    type = "checkbox",
                    label = L["Also during combat"],
                    description = L["Open those trades during combat too"],
                },
                {
                    id = "AwardingLoot.notifyOfFailedTradeStart",
                    type = "checkbox",
                    label = L["Whisper when a trade fails"],
                    description = L["Let the winner know you couldn't open a trade with them"],
                },
            },
        },
        {
            title = L["Awarding"],
            Settings = {
                {
                    id = "AwardingLoot.autoAssignAfterAwardingAnItem",
                    type = "checkbox",
                    label = L["Hand out master loot right away"],
                    description = L["After awarding from the loot window, give the item to the winner while the window is still open"],
                    keywords = L["auto assign"],
                },
                {
                    id = "AwardingLoot.skipAwardConfirmationDialog",
                    type = "checkbox",
                    label = L["Skip the confirmation"],
                    description = L["Award without asking first. Hold shift while clicking award to do the opposite"],
                    keywords = L["dialog confirm"],
                },
                {
                    id = "UI.Award.closeOnAward",
                    type = "checkbox",
                    label = L["Close the award window after awarding"],
                },
                {
                    id = "AwardingLoot.awardBonusLoot",
                    type = "checkbox",
                    label = L["Track bonus loot"],
                    description = L["Log items players win with a bonus roll (Mists of Pandaria and later)"],
                    keywords = L["bonus roll coin"],
                },
            },
        },
        {
            title = L["Loot you hand out without Gargul"],
            Settings = {
                {
                    id = "AwardingLoot.awardOnReceive",
                    type = "checkbox",
                    label = L["Log it as awarded"],
                    description = L["Items handed out with the default master loot window or won with group loot count as awarded, for exports for example. Others only hear about it when you're master looter, or leader with group loot"],
                    keywords = L["group loot export native"],
                },
                {
                    id = "AwardingLoot.awardOnReceiveMinimumQuality",
                    type = "select",
                    label = L["Minimum quality"],
                    parent = "AwardingLoot.awardOnReceive",
                    options = function ()
                        return Options.quality(0, 5);
                    end,
                },
            },
        },
    },
};

--[[ LOOT COUNCIL ]]

---@class SettingsWindowCouncil
local Council = {};
SettingsWindow.Council = Council;

---@return table[]
function Council:entries()
    local Entries = {};

    for _, name in ipairs(Settings:get("LootCouncil.Members") or {}) do
        table.insert(Entries, { name = name, });
    end

    return Entries;
end

---@return nil
function Council:refresh()
    if (self.Table) then
        self.Table:items(self:entries());
    end
end

---@param Parent table
---@return table
function Council:build(Parent)
    self.Table = UI.EditTable(Parent)
        :columns({
            {
                key = "name",
                text = L["Player name"],
                placeholder = L["Player name"],
                grow = true,
                hint = L["Already on the council"],
                parse = function (text, Line)
                    if (text == "") then
                        return nil;
                    end

                    for _, Other in ipairs(self.Table.Lines) do
                        if (Other ~= Line and Other.Saved and GL:playerNamesMatch(Other.Saved.name, text)) then
                            return nil;
                        end
                    end

                    return text;
                end,
            },
        })
        :addText(L["Add member"])
        :onChange(function (_, Entries)
            local Members = {};

            for _, Entry in ipairs(Entries) do
                table.insert(Members, Entry.name);
            end

            Settings:set("LootCouncil.Members", Members);
        end);

    return self.Table;
end

Pages.lootCouncil = {
    id = "lootCouncil",
    title = L["Loot council"],
    description = L["Let a loot council vote on players who roll for an item. Council members get + and - buttons in their roll window, you see the votes in the roll table. Votes can still come in after the timer ends."],
    keywords = L["lc vote council"],
    Groups = {
        {
            title = L["Loot council"],
            Settings = {
                {
                    id = "LootCouncil.enabled",
                    type = "checkbox",
                    label = L["Use a loot council"],
                    description = L["Rolled items are voted on by the council"],
                },
                {
                    id = "LootCouncil.minimumQuality",
                    type = "select",
                    label = L["Minimum quality"],
                    description = L["Only items of this quality or better are voted on"],
                    keywords = L["threshold"],
                    parent = "LootCouncil.enabled",
                    options = function ()
                        return Options.quality(0, 5);
                    end,
                },
            },
        },
        {
            title = L["Council members"],
            Settings = {
                {
                    id = "LootCouncil.Members",
                    type = "custom",
                    label = L["Council members"],
                    description = L["Players who can vote"],
                    keywords = L["member player add"],
                    parent = "LootCouncil.enabled",
                    build = function (Parent, Row)
                        Row.fill = function ()
                            Council:refresh();
                        end;

                        return Council:build(Parent);
                    end,
                },
                {
                    id = "LootCouncil.GuildRanks",
                    type = "select",
                    label = L["Guild ranks"],
                    description = L["Everyone with these ranks can vote too"],
                    keywords = L["guild rank officer"],
                    multiple = L["None"],
                    dynamicOptions = true,
                    parent = "LootCouncil.enabled",
                    showIf = function ()
                        return IsInGuild();
                    end,
                    options = function ()
                        local Ranks = {};

                        for _, Member in pairs(GL.User:guildMembers()) do
                            local Rank = Ranks[Member.rankIndex];

                            if (not Rank) then
                                Rank = { name = Member.rank, total = 0, online = 0, };
                                Ranks[Member.rankIndex] = Rank;
                            end

                            Rank.total = Rank.total + 1;
                            Rank.online = Rank.online + (Member.isOnline and 1 or 0);
                        end

                        local Indexes = {};
                        for rankIndex in pairs(Ranks) do
                            table.insert(Indexes, rankIndex);
                        end
                        table.sort(Indexes);

                        local Result = {};
                        for _, rankIndex in ipairs(Indexes) do
                            local Rank = Ranks[rankIndex];

                            table.insert(Result, {
                                value = rankIndex,
                                text = L["%s (%s, %s online)"]:format(Rank.name, Rank.total, Rank.online),
                            });
                        end

                        return Result;
                    end,
                },
                {
                    id = "lootCouncil.versionCheck",
                    type = "button",
                    label = L["Version check"],
                    description = L["Council members need an up-to-date Gargul to vote"],
                    keywords = L["outdated addon"],
                    buttonText = L["Check"],
                    parent = "LootCouncil.enabled",
                    action = function ()
                        SettingsWindow:handOff(function ()
                            return GL.Interface.GroupVersionCheck:open({
                                {
                                    text = L["Back"],
                                    onClick = function ()
                                        GL.Interface.GroupVersionCheck:close();
                                    end,
                                    tooltip = L["Go back to the loot council settings"],
                                },
                            });
                        end);
                    end,
                },
            },
        },
        {
            title = L["Voting"],
            Settings = {
                {
                    id = "LootCouncil.votesPerMember",
                    type = "number",
                    label = L["Votes per member"],
                    description = L["How many votes each council member can give per item"],
                    min = 1,
                    max = 40,
                    integer = true,
                    parent = "LootCouncil.enabled",
                },
                {
                    id = "LootCouncil.sortByVotes",
                    type = "checkbox",
                    label = L["Sort rolls by votes"],
                    description = L["Players with the most votes show up on top"],
                    parent = "LootCouncil.enabled",
                },
                {
                    id = "LootCouncil.showVotesToMembers",
                    type = "checkbox",
                    label = L["Show votes to council members"],
                    description = L["Council members can see how many votes each player has"],
                    parent = "LootCouncil.enabled",
                },
                {
                    id = "LootCouncil.showVotesOnAward",
                    type = "checkbox",
                    label = L["Show vote details on award"],
                    description = L["Add the number of votes to the award message in chat"],
                    parent = "LootCouncil.enabled",
                },
            },
        },
        {
            title = L["Guild runs"],
            Settings = {
                {
                    id = "LootCouncil.guildRunsOnly",
                    type = "checkbox",
                    label = L["Guild runs only"],
                    description = L["Only use the council when enough of the group is in your guild"],
                    parent = "LootCouncil.enabled",
                },
                {
                    id = "LootCouncil.guildRunThreshold",
                    type = "slider",
                    label = L["Guild members needed"],
                    description = L["The part of the group that has to be in your guild"],
                    keywords = L["threshold percentage"],
                    min = 0,
                    max = 100,
                    step = 5,
                    format = Format.percent,
                    parent = "LootCouncil.guildRunsOnly",
                },
            },
        },
    },
};

--[[ DROPPED LOOT ]]

--- Something you reserved or have on TMB, so the simulated announcement shows your own info
---
---@return string
local function testItems()
    local name = strlower(GL.User.name);
    local ItemIDs = {};

    for itemID in pairs(GL.SoftRes:getDetailsForPlayer(name).Items or {}) do
        table.insert(ItemIDs, itemID);
        break;
    end

    if (GL.TMB:available()) then
        for itemID, Entries in pairs(GL.DB:get("TMB.Items", {})) do
            for _, Entry in pairs(Entries) do
                if (string.gsub(strlower(GL:disambiguateName(Entry.character)), "%(os%)", "") == name) then
                    table.insert(ItemIDs, itemID);

                    return table.concat(ItemIDs, ";");
                end
            end
        end
    end

    return table.concat(ItemIDs, ";");
end

Pages.droppedLoot = {
    id = "droppedLoot",
    title = L["Dropped loot"],
    keywords = L["announce boss drops chat"],
    Groups = {
        {
            title = L["Announcing"],
            help = L["Only while you're master looter in a group"],
            Settings = {
                {
                    id = "DroppedLoot.announceLootToChat",
                    type = "checkbox",
                    label = L["Announce dropped loot"],
                    description = L["Post the loot of a boss in group or raid chat"],
                },
                {
                    id = "DroppedLoot.announceDroppedLootInRW",
                    type = "checkbox",
                    label = L["Use raid warning"],
                    keywords = L["rw"],
                    parent = "DroppedLoot.announceLootToChat",
                },
                {
                    id = "DroppedLoot.minimumQualityOfAnnouncedLoot",
                    type = "select",
                    label = L["Minimum quality"],
                    parent = "DroppedLoot.announceLootToChat",
                    options = function ()
                        return Options.quality(0, 5);
                    end,
                },
                {
                    id = "droppedLoot.simulate",
                    type = "custom",
                    label = L["Simulate a drop"],
                    description = L["Item IDs or links, separated by ;"],
                    keywords = L["test preview"],
                    parent = "DroppedLoot.announceLootToChat",
                    build = function (_, Row)
                        local Input = UI.Input(Row.Line):width(UI:theme().Settings.controlWidth):text(testItems());

                        UI.Button(Row.Line):text(L["Simulate"]):onClick(function ()
                            GL.DroppedLoot:announceTest(GL:explode(Input:getText(), ";"));
                        end);

                        return Input;
                    end,
                },
            },
        },
    },
};
