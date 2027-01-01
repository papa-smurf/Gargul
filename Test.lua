---@type GL
local _, GL = ...;

local Events = GL.Events;

---@class Test
local Test = {
    Classes = {"druid","hunter","mage","paladin","priest","rogue","shaman","warlock","warrior","death knight",},
    DroppedLoot = {},
    ForeverFirstNames = { "Aldric", "Bram", "Brena", "Caspian", "Cline", "Corwin", "Dorian", "Edda", "Elowen", "Fennick", "Galen", "Garrow", "Halric", "Harlan", "Ingra", "Isolde", "Jorvik", "Kaela", "Liesel", "Lorne", "Maelis", "Mirel", "Nyssa", "Odric", "Orrin", "Perrin", "Quilla", "Rhosyn", "Rowena", "Sable", "Seren", "Tamsin", "Thane", "Torvald", "Ulric", "Vesna", "Wrenna", "Yorick", "Ysolde", "Zarah", },
    ForeverLastNames = { "Ashgrove", "Barrowind", "Blackthorn", "Briarwood", "Brightwater", "Cindervale", "Coldforge", "Copperkettle", "Dawnmantle", "Deepwell", "Duskwhisper", "Emberfall", "Fairwind", "Frostmantle", "Gloomhaunt", "Greywater", "Grimshaw", "Highcliff", "Hollowbrook", "Ironvale", "Kettleburn", "Longmarch", "Mossfeld", "Nightbloom", "Ravenmoor", "Saltmarsh", "Shadowmere", "Silverleaf", "Stonebridge", "Stormcrest", "Swiftbrook", "Tallowmere", "Thornwood", "Underhill", "Whitlock", "Wintermere", "Wolfsbane", "Yarrowby", },
    Mail = {},
    Names = {"Aiyana","Callum","Virginia","Laylah","Isabell","Javon","Miley","Ian","Isai","Ahmad","Campbell","Bobby","Karter","Brooklynn","Asher","Maci","Gael","Jamal","Zion","Sarahi","Kierra","Perla","Rylie","Lorelei","John","Madeleine","Jadiel","Billy","Jazmin","Keon","Stephany","George","Malcolm","Brenden","Daphne","Dane","Derek","Marcel","Madilynn","Enrique","Cindy","Amir","Melvin","Anya","Ali","Rex","Lewis","Parker","Carl","Arnav","Kamari","Jessie","Madelynn","Heath","Haleigh","Madyson","Jorden","Amya","Elisa","Marques","Ana","Miracle","Abdiel","Dale","Sincere","Marin","Karina","Clay","Caden","Eve","Rubi","Zavier","Megan","Payton","Peyton","Emmett","Diego","Joaquin","German","Tania","Miguel","Malachi","Martin","Richard","Allison","Avah","Kamora","Deborah","Esperanza","Konnor","Isla","Tess","Keely","Margaret","Rory","Jake","Averie","Ally","Craig","Gage","Oswaldo","Kaitlynn","Ashley","Davian","Mauricio","Brandon","Aryana","Douglas","Kyan","Carsen","Mikaela","Regan","Theodore","Maximillian","Luke","Dixie","Makenna","Keagan","Mallory","America",},
    Locale = {},
    TimeLeft = {},
    TradeState = {
        _initialized = false,
        Items = {},
    },
    PackMule = {},
    ItemLinks = {},
    RollOff = {},
};

GL.Test = Test;

---@test /script _G.Gargul.Test.Mail:triggerMailCap()
function Test.Mail:triggerMailCap()
    Events:register("Test.Mail.UI_ERROR_MESSAGE", "UI_ERROR_MESSAGE", function (_, code, message)
        if (message ~= ERR_MAIL_REACHED_CAP) then
            return;
        end
    end);

    local mailsSent = 0;
    for _, player in ipairs(Test.Names) do
        for i = 1, 2 do
            local recipient = player .. i;

            ClearSendMail();
            SendMail(recipient, "GargulTest", "This is just a test mail in order to reach the mail cap");
            mailsSent = mailsSent + 1;

            if (true) then return end
        end
    end

    GL:xd({ mailsSent = mailsSent, });
end

function Test.TradeState:_init(callback)
    if (Test.TradeState._initialized) then
        if (callback and type(callback) == "function") then
            return callback();
        end

        return;
    end

    Test.TradeState._initialized = true;
    local ItemIDs = {};

    local ItemIDSources = {
        GL.Data.Constants.ItemsThatShouldntBeAnnounced,
        GL.Data.Constants.TradableItems,
        GL.Data.Constants.UntradableItems,
    };

    local itemsAdded = 0;
    for _, itemIDSource in pairs(ItemIDSources) do
        for _, itemID in pairs(itemIDSource) do
            itemsAdded = itemsAdded + 1;

            tinsert(ItemIDs, itemID);

            if (itemsAdded >= 15) then
                break;
            end
        end
    end

    -- Preload items
    GL:onItemLoadDo(ItemIDs, function (Details)
        Test.TradeState.Items = Details;

        if (callback and type(callback) == "function") then
            callback();
        end
    end);
end

--- Build a default, fully decked out trade state
---
---@return table
function Test.TradeState:defaultState()
    Test.TradeState:_init();

    local Details = {
        announce = true,
        partner = GL.User.name,
        myGold = math.random(9999999),
        theirGold = math.random(9999999),
        MyItems = {},
        TheirItems = {},
        EnchantedByMe = {},
        EnchantedByThem = {},
    };

    local itemEnchantedByMe = self.Items[math.random(#self.Items)];
    Details.EnchantedByMe = {
        itemID = itemEnchantedByMe.id,
        quantity = 1,
        name = itemEnchantedByMe.name,
        itemLink = itemEnchantedByMe.link,
        enchantment = "Enchant Bracer - Minor Deflection",
        quality = 1,
        isUsable = true,
    };

    local itemEnchantedByThem = self.Items[math.random(#self.Items)];
    Details.EnchantedByThem = {
        itemID = itemEnchantedByThem.id,
        quantity = 1,
        name = itemEnchantedByThem.name,
        itemLink = itemEnchantedByThem.link,
        enchantment = "Enchant Bracer - Minor Deflection",
        quality = 1,
        isUsable = true,
    };

    for i = 1, 7 do
        local ItemEntry = self.Items[math.random(#self.Items)];

        Details.MyItems[i] = {
            quantity = math.random(20),
            name = ItemEntry.name,
            itemID = ItemEntry.id,
            quality = ItemEntry.quality,
            itemLink = ItemEntry.link,
        };
    end

    for i = 1, 7 do
        local ItemEntry = self.Items[math.random(#self.Items)];

        Details.TheirItems[i] = {
            quantity = math.random(20),
            name = ItemEntry.name,
            itemID = ItemEntry.id,
            quality = ItemEntry.quality,
            itemLink = ItemEntry.link,
        };
    end

    return Details;
end

--[[ Announce the default, decked out, trade state
/script _G.Gargul.Test.TradeState:announce()
]]
function Test.TradeState:announce()
    GL:success("Running Test.TradeState:announce() ...");

    self:_init(function ()
        local State = self:defaultState();

        -- It's not possible to trade gold against gold so one has to be disabled
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you give money to a player
/script _G.Gargul.Test.TradeState:iGaveGold()
]]
function Test.TradeState:iGaveGold()
    GL:success("Running Test.TradeState:iGaveGold() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you receive money from a player
/script _G.Gargul.Test.TradeState:iReceivedGold()
]]
function Test.TradeState:iReceivedGold()
    GL:success("Running Test.TradeState:iReceivedGold() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.myGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you give an enchant for free
/script _G.Gargul.Test.TradeState:iEnchantedForFree()
]]
function Test.TradeState:iEnchantedForFree()
    GL:success("Running Test.TradeState:iEnchantedForFree() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByThem = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you receive an enchant for free
/script _G.Gargul.Test.TradeState:theyEnchantedForFree()
]]
function Test.TradeState:theyEnchantedForFree()
    GL:success("Running Test.TradeState:theyEnchantedForFree() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you give an enchant and get a fee
/script _G.Gargul.Test.TradeState:iEnchantedForGold()
]]
function Test.TradeState:iEnchantedForGold(feeInCopper)
    GL:success("Running Test.TradeState:iEnchantedForGold() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByThem = {};
        State.myGold = 0;
        State.theirGold = feeInCopper or State.theirGold;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you give an enchant and get a fee
/script _G.Gargul.Test.TradeState:theyEnchantedForGold()
]]
function Test.TradeState:theyEnchantedForGold(feeInCopper)
    GL:success("Running Test.TradeState:theyEnchantedForGold() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.myGold = feeInCopper or State.myGold;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you give an enchant and give gold
/script _G.Gargul.Test.TradeState:iEnchantedIGaveGold()
]]
function Test.TradeState:iEnchantedIGaveGold(feeInCopper)
    GL:success("Running Test.TradeState:iEnchantedIGaveGold() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByThem = {};
        State.myGold = feeInCopper or State.myGold;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you get an enchant and get gold
/script _G.Gargul.Test.TradeState:theyEnchantedTheyGaveGold()
]]
function Test.TradeState:theyEnchantedTheyGaveGold(feeInCopper)
    GL:success("Running Test.TradeState:theyEnchantedTheyGaveGold() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.theirGold = feeInCopper or State.myGold;
        State.myGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you enchant an item using mats you received in the same trade
/script _G.Gargul.Test.TradeState:iEnchantedTheyTradedItems()
]]
function Test.TradeState:iEnchantedTheyTradedItems()
    GL:success("Running Test.TradeState:iEnchantedTheyTradedItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.EnchantedByThem = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you hand over the mats for an enchant they do for you
/script _G.Gargul.Test.TradeState:theyEnchantedITradedItems()
]]
function Test.TradeState:theyEnchantedITradedItems()
    GL:success("Running Test.TradeState:theyEnchantedITradedItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you give items and enchant something in the same trade
/script _G.Gargul.Test.TradeState:iTradedItemsAndEnchanted()
]]
function Test.TradeState:iTradedItemsAndEnchanted()
    GL:success("Running Test.TradeState:iTradedItemsAndEnchanted() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.TheirItems = {};
        State.EnchantedByThem = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if they give items and enchant something in the same trade
/script _G.Gargul.Test.TradeState:theyTradedItemsAndEnchanted()
]]
function Test.TradeState:theyTradedItemsAndEnchanted()
    GL:success("Running Test.TradeState:theyTradedItemsAndEnchanted() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.EnchantedByMe = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if only you traded items
/script _G.Gargul.Test.TradeState:iTradedItems()
]]
function Test.TradeState:iTradedItems()
    GL:success("Running Test.TradeState:iTradedItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if only you received items
/script _G.Gargul.Test.TradeState:theyTradedItems()
]]
function Test.TradeState:theyTradedItems()
    GL:success("Running Test.TradeState:theyTradedItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you received items you paid for
/script _G.Gargul.Test.TradeState:iGaveGoldTheyTradedItems()
]]
function Test.TradeState:iGaveGoldTheyTradedItems()
    GL:success("Running Test.TradeState:iGaveGoldTheyTradedItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you gave and received items
/script _G.Gargul.Test.TradeState:iTradedItemsTheyTradedItems()
]]
function Test.TradeState:iTradedItemsTheyTradedItems()
    GL:success("Running Test.TradeState:iTradedItemsTheyTradedItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.myGold = 0;
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you get gold for items
/script _G.Gargul.Test.TradeState:theyGaveGoldITradedItems()
]]
function Test.TradeState:theyGaveGoldITradedItems()
    GL:success("Running Test.TradeState:theyGaveGoldITradedItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.myGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you give items and gold
/script _G.Gargul.Test.TradeState:iGaveGoldAndItems()
]]
function Test.TradeState:iGaveGoldAndItems()
    GL:success("Running Test.TradeState:iGaveGoldAndItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.TheirItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.theirGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Show what happens if you receive items and gold
/script _G.Gargul.Test.TradeState:theyGaveGoldAndItems()
]]
function Test.TradeState:theyGaveGoldAndItems()
    GL:success("Running Test.TradeState:theyGaveGoldAndItems() ...");

    self:_init(function ()
        local State = self:defaultState();

        State.MyItems = {};
        State.EnchantedByMe = {};
        State.EnchantedByThem = {};
        State.myGold = 0;

        GL.TradeWindow:announceTradeDetails(State);
    end);
end

--[[ Run every trade scenario, one after the other. Warning: this will get your chat messy!
/script _G.Gargul.Test.TradeState:all()
/script _G.Gargul.Test.TradeState:all(5)
]]
---@param secondsBetweenScenarios? number Bump this if the server starts swallowing messages
---@return nil
function Test.TradeState:all(secondsBetweenScenarios)
    secondsBetweenScenarios = secondsBetweenScenarios == nil and 3 or secondsBetweenScenarios;

    -- Load the items up front, every scenario needs them to build a trade state
    self:_init(function ()
        if (GL:empty(Test.TradeState.Items)) then
            GL:error("Items are still loading, try again in a second");
            return;
        end

        -- Everything else on TradeState is a scenario
        local Skip = {
            _init = true,
            all = true,
            defaultState = true,
        };

        local Names = {};
        for name, Entry in pairs(Test.TradeState) do
            if (type(Entry) == "function"
                and not Skip[name]
            ) then
                tinsert(Names, name);
            end
        end

        -- Always run in the same order so two runs can be compared
        table.sort(Names);

        GL:success(("Running %s trade scenarios, %s seconds apart ..."):format(#Names, secondsBetweenScenarios));

        local delay = 0;
        for _, name in ipairs(Names) do
            delay = delay + secondsBetweenScenarios;

            GL:after(delay, nil, function ()
                Test.TradeState[name](Test.TradeState);
            end);
        end

        GL:after(delay + secondsBetweenScenarios, nil, function ()
            GL:success("Done with Test.TradeState:all()!");
        end);
    end);
end

--[[ Show who's eligible to get an item by it's ID (if any)
/script _G.Gargul.Test.PackMule:whoReceivesItem(18608, "master")
]]
function Test.PackMule:whoReceivesItem(itemID, lootMethod)
    GL:success("Running Test.PackMule:whoReceivesItem() ...");

    local oldGetLootMethod = GL.GetLootMethod;
    local oldIsMasterLooter = GL:toboolean(GL.User.isMasterLooter);
    local oldIsInGroup = GL:toboolean(GL.User.isInGroup);
    local oldIsInParty = GL:toboolean(GL.User.isInParty);
    local oldIsInRaid = GL:toboolean(GL.User.isInRaid);
    GL.GetLootMethod = function () return lootMethod; end;

    if (lootMethod == "master") then
        GL.User.isMasterLooter = true;
        GL.User.isInGroup = true;
        GL.User.isInRaid = true;
        GL.User.isInParty = false;
    elseif (lootMethod == "group") then
        GL.User.isMasterLooter = false;
        GL.User.isInGroup = true;
        GL.User.isInRaid = false;
        GL.User.isInParty = true;
    end

    GL.PackMule:getTargetForItem(itemID, function (target)
        if (not target) then
            return GL:error("No target for item ID: " .. itemID);
        end

        GL.GetLootMethod = oldGetLootMethod;
        GL.User.isMasterLooter = oldIsMasterLooter;
        GL.User.isInGroup = oldIsInGroup;
        GL.User.isInRaid = oldIsInRaid;
        GL.User.isInParty = oldIsInParty;

        return GL:success("Item ID " .. itemID .. " will go to " .. target);
    end);

    -- Just in case the callback fails
    GL:after(1, nil, function ()
        GL.GetLootMethod = oldGetLootMethod;
        GL.User.isMasterLooter = oldIsMasterLooter;
        GL.User.isInGroup = oldIsInGroup;
        GL.User.isInRaid = oldIsInRaid;
        GL.User.isInParty = oldIsInParty;
    end);
end

--[[ Enable a random trade time remaining for a specific item
You have to move an item around in your bags after executing this command

Steam Tonk Controller and Hearthstone
/script _G.Gargul.Test.TimeLeft:testItems(22728, 6948)
]]
function Test.TimeLeft:testItems(...)
    local ItemIDs = {...};

    for _, itemID in pairs(ItemIDs or {}) do
        GL:tableAdd(GL.TradeTime, "TestItems", itemID, true);
    end

    GL.Events:fire("BAG_UPDATE_DELAYED");
end

--[[ Stop item testing
/script _G.Gargul.Test.TimeLeft:stopItemTest()
]]
function Test.TimeLeft:stopItemTest()
    GL:tableSet(GL.TradeTime, "TestItems", nil);
end

--[[ Test PackMule's RR functionality
/script _G.Gargul.Test.PackMule:roundRobin()
]]
function Test.PackMule:roundRobin(itemID)
    itemID = itemID == nil and 6948 or itemID;

    local GroupMembers = GL.User:groupMembers();
    local iterations = GL:count(GroupMembers) * 2;

    local Rule = {
        target = "RR",
        item = itemID,
    };

    for i = 1, iterations do
        local target = GL.PackMule:roundRobinTargetForRule(Rule);
        GL:xd({ [i] = target, });
    end
end

--[[ Simulate being in an X-man group (40 max). Simulated players also accept Gargul Master Loot
and show up in its assign window, start the session from a real group (you plus at least one other player).
/script _G.Gargul.Test:simulateGroup(40)
]]
local SIMULATED_GML_TIMER_ID = "Test.simulateGroup.GargulMasterLoot";
local groupMembersOverridden = false;
local groupMembersFunction = nil;
local SimulatedIdentities = {};

--- Simulated players accept Gargul Master Loot, keep sending heartbeats and hold every roll waiting for an assignment
---
---@return nil
local function syncSimulatedGargulMasterLoot()
    local Mode = GL.GargulMasterLoot.Mode;
    local Monitor = GL.GargulMasterLoot.Monitor;
    local Members = (Mode.Check and Mode.Check.Members) or (Mode:isMasterLooter() and Mode.Members);
    if (not Members) then
        return;
    end

    -- Add them before a roster update does, that would whisper them an opt-in request
    Mode:syncMembers(Members);

    local now = GetTime();
    for id in pairs(SimulatedIdentities) do
        local Entry = Members[id];
        if (Entry) then
            Entry.status = "accepted";
            Entry.version = GL.version;
            Entry.lastSeen = now;
        end
    end

    if (Mode.Check) then
        return;
    end

    local changed = false;
    for _, Roll in ipairs(Monitor:pendingAssignments()) do
        for id in pairs(SimulatedIdentities) do
            local Entry = Members[id];
            if (Entry and Entry.online and not Roll.Received[id]) then
                Roll.Received[id] = { bagSpace = math.random(10) > 1, };
                changed = true;
            end
        end
    end

    if (changed) then
        Monitor:assignmentsChanged();
    end
end

function Test:simulateGroup(numberOfPlayers, includeSelf, includeCurrentGroupMembers)
    local Players = {};
    numberOfPlayers = math.min(numberOfPlayers or 25, _G.MAX_RAID_MEMBERS or 40);

    includeSelf = includeSelf ~= false;
    includeCurrentGroupMembers = includeCurrentGroupMembers ~= false;

    if (not groupMembersOverridden) then
        groupMembersFunction = GL.User.groupMembers;
        groupMembersOverridden = true;
    end

    if (includeSelf and not includeCurrentGroupMembers) then
        tinsert(Players, {
            name = GL.User.name,
            realm = GL.User.realm,
            fqn = GL.User.fqn,
            rank = 2,
            subgroup = 1,
            level = GL.User.level,
            class = strlower(GL.User.class),
            classFile = GL.User.classFile,
            zone = "Development Land",
            online = true,
            isDead = false,
            role = "",
            isML = false,
            isLeader = true,
            hasAssist = false,
            index = 1,
        });
    end

    -- The real roster, not the one of a previous simulation
    if (includeCurrentGroupMembers) then
        Players = groupMembersFunction(GL.User);
    end

    local Names = GL:cloneTable(self.Names);
    local TakenNames = {};
    local nextName = function ()
        if (not GL.isForever) then
            return table.remove(Names, math.random(1, #Names));
        end

        -- Forever characters have a last name, a first name can be taken more than once
        local name;
        repeat
            name = ("%s %s"):format(
                self.ForeverFirstNames[math.random(1, #self.ForeverFirstNames)],
                self.ForeverLastNames[math.random(1, #self.ForeverLastNames)]
            );
        until (not TakenNames[name]);

        TakenNames[name] = true;
        return name;
    end;

    local Classes = {};
    for _, class in ipairs(self.Classes) do
        if (not GL.isEra or class ~= "death knight") then
            tinsert(Classes, class);
        end
    end

    local Simulated = {};
    SimulatedIdentities = {};
    for _ = 1, numberOfPlayers - #Players do
        local name = nextName();
        local class = Classes[math.random(1, #Classes)];

        local Player = {
            name = name,
            realm = GL.User.realm,
            fqn = GL:addRealm(name, GL.User.realm),
            rank = 2,
            subgroup = 1,
            level = GL.User.level,
            class = strlower(class),
            classFile = strupper((class:gsub(" ", ""))),
            zone = "Development Land",
            online = true,
            isDead = false,
            role = "",
            isML = false,
            isLeader = false,
            hasAssist = false,
            index = 1,
        };

        tinsert(Players, Player);
        tinsert(Simulated, Player);
        SimulatedIdentities[GL.GargulMasterLoot.Mode.memberIdentity(Player)] = true;
    end

    for index, Player in ipairs(Players) do
        Player.index = index;
        Player.subgroup = math.ceil(index / 5);
    end

    local masterLooterIndex = math.random(1, #Players);
    Players[masterLooterIndex].isML = true;
    Players[masterLooterIndex].hasAssist = true;
    Players[math.random(1, #Players)].isLeader = not includeSelf;
    Players[math.random(1, #Players)].hasAssist = true;
    Players[math.random(1, #Players)].hasAssist = true;
    Players[math.random(1, #Players)].hasAssist = true;

    if (#Simulated > 1) then
        Simulated[math.random(1, #Simulated)].online = false;
    end

    GL.User.groupMembers = function ()
        return Players;
    end;

    -- Make sure the group member names cache is cleared as well
    GL.User.groupMemberNamesCachedAt = -1;

    syncSimulatedGargulMasterLoot();
    GL:interval(1, SIMULATED_GML_TIMER_ID, syncSimulatedGargulMasterLoot);

    GL:success(("Simulating a group of %d players"):format(#Players));
end

--[[ Stop group simulation
/script _G.Gargul.Test:stopGroupSimulation()
]]
function Test:stopGroupSimulation()
    if (not groupMembersOverridden) then
        return;
    end

    GL:cancelTimer(SIMULATED_GML_TIMER_ID);
    GL.User.groupMembers = groupMembersFunction;
    groupMembersOverridden = false;
    SimulatedIdentities = {};
    GL.User.groupMemberNamesCachedAt = -1;

    -- Drop the simulated players from Gargul Master Loot
    local Mode = GL.GargulMasterLoot.Mode;
    local Members = (Mode.Check and Mode.Check.Members) or (Mode:isMasterLooter() and Mode.Members);
    if (Members) then
        Mode:syncMembers(Members);
        GL.GargulMasterLoot.Monitor:assignmentsChanged();
    end
end

--[[ Award an item to you while other group members share your name, this opens the "name is not unique" player selector.
The copies of you live on fake realms. Forever has no realms, there they share your full name and only differ in class color,
whichever you pick the item goes to you.
Confirming records a real award, in a group it's announced too. Delete it in the awarded loot overview afterwards.
/script _G.Gargul.Test.RollOff:duplicateWinner()
/script _G.Gargul.Test.RollOff:duplicateWinner(19019, 3)
]]
---@param itemID? number
---@param duplicates? number How many other group members share your name
---@return nil
function Test.RollOff:duplicateWinner(itemID, duplicates)
    GL:success("Running Test.RollOff:duplicateWinner() ...");

    itemID = itemID == nil and Test:realItemIDs(1, { 19019, })[1] or itemID;
    duplicates = duplicates == nil and 2 or duplicates;

    local Classes = {};
    for _, class in ipairs(Test.Classes) do
        local classFile = strupper((class:gsub(" ", "")));

        if ((not GL.isEra or class ~= "death knight")
            and classFile ~= GL.User.classFile
        ) then
            tinsert(Classes, classFile);
        end
    end

    GL:onItemLoadDo(itemID, function (Details)
        if (not Details or not Details.link) then
            GL:warning(("Item %s couldn't be loaded"):format(tostring(itemID)));
            return;
        end

        local groupMembers = GL.User.groupMembers;
        local Players = GL:cloneTable(groupMembers(GL.User));

        for i = 1, duplicates do
            local realm = GL.isForever and GL.User.realm or ("Testrealm%s"):format(i);
            local classFile = GL.isForever and Classes[(i - 1) % #Classes + 1] or GL.User.classFile;

            tinsert(Players, {
                name = GL.User.name,
                realm = realm,
                fqn = GL.isForever and GL.User.fqn or ("%s-%s"):format(GL.User.name, realm),
                rank = 0,
                subgroup = 1,
                level = GL.User.level,
                class = strlower(classFile),
                classFile = classFile,
                zone = "Development Land",
                online = true,
                isDead = false,
                role = "",
                isML = false,
                isLeader = false,
                hasAssist = false,
                index = #Players + 1,
            });
        end

        GL.User.groupMembers = function ()
            return Players;
        end;
        GL.User.groupMemberNamesCachedAt = -1;

        -- The selector copies the matching players when it opens, so the real roster can come back right away
        local success, message = pcall(GL.RollOff.award, GL.RollOff, GL.User.name, Details.link);

        GL.User.groupMembers = groupMembers;
        GL.User.groupMemberNamesCachedAt = -1;

        if (not success) then
            error(message, 0);
        end
    end);
end

--[[ Show the Gargul Master Loot assign window solo, with a fake roll and simulated players. Nothing is actually assigned.
/script _G.Gargul.Test:previewGargulMasterLootAssign(25)
/script _G.Gargul.Test:stopGargulMasterLootAssignPreview()
]]
local GML_PREVIEW_TIMER_ID = "Test.previewGargulMasterLootAssign";
local GML_PREVIEW_ROLL_KEY = "Test.preview";
local GMLPreview = nil;

---@param numberOfPlayers? number
---@param seconds? number
---@param itemID? number
---@return nil
function Test:previewGargulMasterLootAssign(numberOfPlayers, seconds, itemID)
    local Mode = GL.GargulMasterLoot.Mode;
    local Monitor = GL.GargulMasterLoot.Monitor;

    if (Mode:isActive() or Mode.Check) then
        GL:warning("Stop Gargul Master Loot first, the preview fakes its players");
        return;
    end

    if (GMLPreview) then
        self:stopGargulMasterLootAssignPreview();
    end

    numberOfPlayers = numberOfPlayers or 25;
    seconds = seconds or 60;
    itemID = itemID or self:realItemIDs(1, { 19019, })[1];

    GL:onItemLoadDo(itemID, function (Details)
        if (not Details or not Details.link) then
            GL:warning(("Item %s couldn't be loaded"):format(tostring(itemID)));
            return;
        end

        local startedSimulation = not groupMembersOverridden;
        if (startedSimulation) then
            self:simulateGroup(numberOfPlayers);
        end

        local Members, Received = {}, {};
        local selfIdentity = Mode.identity(GL.User.name);
        for _, Member in pairs(GL.User:groupMembers()) do
            local id = Mode.memberIdentity(Member);

            if (id ~= selfIdentity and Member.online) then
                Members[id] = { name = Member.name, fqn = Member.fqn, status = "accepted", online = true, };
                Received[id] = { bagSpace = math.random(10) > 1, };
            end
        end

        local now = GetTime();
        local Roll = {
            key = GML_PREVIEW_ROLL_KEY,
            rollID = 0,
            itemID = itemID,
            itemLink = Details.link,
            startedAt = now,
            seconds = seconds,
            deadline = now + seconds,
            action = GL.Data.Constants.GargulMasterLoot.ItemActions.ASSIGN,
            actionKnown = true,
            Received = Received,
        };

        GMLPreview = {
            Members = Mode.Members,
            assign = Monitor.assign,
            startedSimulation = startedSimulation,
        };

        Mode.Members = Members;
        Monitor.OpenRolls[Roll.key] = Roll;

        Monitor.assign = function (Self, AssignedRoll, id, ...)
            if (AssignedRoll ~= Roll) then
                return GMLPreview.assign(Self, AssignedRoll, id, ...);
            end

            local Entry = Members[id];
            GL:success(("Preview: %s would go to %s"):format(Roll.itemLink, Entry and (Entry.fqn or Entry.name) or GL.User.name));
            self:stopGargulMasterLootAssignPreview();

            return true;
        end;

        GL:after(seconds, GML_PREVIEW_TIMER_ID, function ()
            GL:message(("Preview: time's up, you'd keep %s"):format(Roll.itemLink));
            self:stopGargulMasterLootAssignPreview();
        end);

        GL.Interface.GargulMasterLoot.Assign:open();
    end);
end

---@return nil
function Test:stopGargulMasterLootAssignPreview()
    if (not GMLPreview) then
        GL:message("No Gargul Master Loot assign preview is running");
        return;
    end

    local Monitor = GL.GargulMasterLoot.Monitor;
    local Preview = GMLPreview;
    GMLPreview = nil;

    GL:cancelTimer(GML_PREVIEW_TIMER_ID);
    Monitor.OpenRolls[GML_PREVIEW_ROLL_KEY] = nil;
    Monitor.assign = Preview.assign;
    GL.GargulMasterLoot.Mode.Members = Preview.Members;

    if (Preview.startedSimulation) then
        self:stopGroupSimulation();
    end

    GL.Interface.GargulMasterLoot.Assign:refresh();
end

--[[ Test the libcustomglow implementation
/script _G.Gargul.Test:itemGlow()
]]
function Test:itemGlow()
    local LCG = LibStub("LibCustomGlowGargul-1.0");

    local Button = CreateFrame("Button", "TestButton", UIParent, "UIPanelButtonTemplate");
    Button:SetSize(100, 40);
    Button:SetText("Test");
    Button:SetPoint("CENTER", UIParent, "CENTER");

    Button:SetScript("OnClick", function ()
        GL:xd("Click");

        -- Remove any existing highlight
        GL:stopHighlight(Button);

        LCG.PixelGlow_Start(Button,
            {1, 1, 1, 1, },
            10,
            .05,
            5,
            2
        );
    end);
end

--[[
Print every login tip, the next one to show stays the same
/run Gargul.Test:welcomeTips()
]]
---@return nil
function Test:welcomeTips()
    for index, tip in ipairs(GL.WelcomeMessage:tips()) do
        GL:message(("|c00%s%d. %s|r"):format(GL.Data.Constants.addonHexColor, index, tip));
    end
end

--[[
Sort and output all labels, useful for checking if all labels are present in a file
/script _G.Gargul.Test.Locale:labels()
]]
function Test.Locale:labels()
    local Labels = {};
    for label in pairs(Gargul_L) do
        tinsert(Labels, label);
    end

    table.sort(Labels, function (a, b)
        return a < b;
    end);

    GL:frameMessage(Labels);
end

--[[
Sort all translations in L. (except for L.CHAT entries) and output them
/script _G.Gargul.Test.Locale:sortTranslations()
]]
function Test.Locale:sortTranslations()
    local FauxTrans = {};
    for label, trans in pairs(Gargul_L) do
        (function ()
            if (type(trans) ~= "string"
                or GL:empty(trans)
            ) then
                print (("Non string / empty label: %s"):format(label));
                return;
            end

            tinsert(FauxTrans, {
                label = label,
                value = trans,
            });
        end)();
    end

    table.sort(FauxTrans, function (a, b)
        return a.label < b.label;
    end);

    local TranslationNotes = {
        AWARD_UNDO_CONFIRM = "The last %s is the content of L['%s boosted roll points will be refunded!']",
        BY = "As in 'bid BY'",
        CLEAR = "As in clearing a window or data",
        GDKP_LEDGER_MUTATION = "%s = removed or added",
        GDKP_MULTIAUCTION_AUCTIONEER_ADD_ITEM = "%s holds the add item hotkey (default ALT_CLICK)",
        GDKP_OVERVIEW_AUCTION_ENTRY = "Player paid 5000g for [Benediction]",
        GDKP_OVERVIEW_MUTATION_ENTRY = "i.e. 5000g added to pot by winner Note: I made a booboo",
        GDKP_OVERVIEW_SESSION_DETAILS = "By name<guild> on date",
        GDKP_TUTORIAL_STEP_AUCTION = "%s holds the auction item hotkey (default ALT_CLICK)",
        LOCALE_DEDE = "German (Germany)";
        LOCALE_ENUS = "English (United States)";
        LOCALE_ESES = "Spanish (Spain)";
        LOCALE_ESMX = "Spanish (Mexico)";
        LOCALE_FRFR = "French (France)";
        LOCALE_ITIT = "Italian (Italy)";
        LOCALE_KOKR = "Korean (Korea)";
        LOCALE_PTBR = "Portuguese (Brazil)";
        LOCALE_RURU = "Russian (Russia)";
        LOCALE_ZHCN = "Chinese (Simplified, PRC)";
        LOCALE_ZHTW = "Chinese (Traditional, Taiwan)";
        RAIDGROUPS_IN_COMBAT_WARNING = "%s holds a player name",
        TMB_IMPORT_PLAYER_NO_DATA = "%s can be TMB/DFT/CPR",
        TMB_TOOLTIP_PRIO_HEADER = "%s can be TMB/DFT/CPR",
        TYPE = "As in type of roll or type of item",
    };

    local exportString = "";
    for _, Trans in pairs(FauxTrans) do
        -- Make sure to preserve coloring
        local value = Trans.value:gsub("|c00", "\\c00");

        -- Check if string contains newlines
        if (strfind(value, "\n")) then
            value = ("[[\n%s]]"):format(value);
        else
            value = ("\"%s\""):format(value);
        end

        -- Add a note to the translation if applicable
        local note = TranslationNotes[Trans.label] and (" -- %s"):format(TranslationNotes[Trans.label]) or "";

        exportString = ("%s\nL.%s = %s;%s"):format(exportString, Trans.label, value, note);
    end

    GL:frameMessage(exportString);
end

-- /script _G.Gargul.Test.DroppedLoot:bonusLoot()
function Test.DroppedLoot:bonusLoot()
    local trackingIsEnabled = GL.DroppedLootLedger.trackItems;
    local oldIsClassic = GL.isClassic;
    GL.isClassic = true;

    if (not trackingIsEnabled) then
        GL.DroppedLootLedger:startTracking();
    end

    GL.Events:fire("CHAT_MSG_LOOT", "You receive bonus loot: |cffa335ee|Hitem:45613::::::::80:::::|h[Dreambinder]|h|r.");
    GL.Events:fire("CHAT_MSG_LOOT", "Ghyle-Mograine receives bonus loot: |cffff8000|Hitem:19019::::::::80:::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r.");

    if (not trackingIsEnabled) then
        GL.DroppedLootLedger:stopTracking();
    end

    GL.isClassic = oldIsClassic;
end

-- Multiple variants (different upgrade/spec bonus IDs) of the same item IDs
Test.ItemLinks.Links = {
    "|cnIQ4:|Hitem:249343::::::::10:1451::6:1:3524:1:28:3605:::::|h[Gaze of the Alnseer]|h|r",
    "|cnIQ4:|Hitem:249343::::::::10:1451::3:1:3524:1:28:3607:::::|h[Gaze of the Alnseer]|h|r",
    "|cnIQ4:|Hitem:249343::::::::10:1451::5:1:3524:1:28:3606:::::|h[Gaze of the Alnseer]|h|r",
    "|cnIQ4:|Hitem:249343::::::::10:1451::4:1:3524:1:28:3608:::::|h[Gaze of the Alnseer]|h|r",
    "|cnIQ4:|Hitem:249350::::::::10:1451::6:1:3524:1:28:3605:::::|h[Alnforged Riftbloom]|h|r",
    "|cnIQ4:|Hitem:249350::::::::10:1451::3:1:3524:1:28:3607:::::|h[Alnforged Riftbloom]|h|r",
    "|cnIQ4:|Hitem:249350::::::::10:1451::5:1:3524:1:28:3606:::::|h[Alnforged Riftbloom]|h|r",
    "|cnIQ4:|Hitem:249350::::::::10:1451::4:1:3524:1:28:3608:::::|h[Alnforged Riftbloom]|h|r",
    "|cnIQ4:|Hitem:249381::::::::10:1451::5:1:3524:1:28:3606:::::|h[Greaves of the Unformed]|h|r",
    "|cnIQ4:|Hitem:249381::::::::10:1451::4:1:3524:1:28:3608:::::|h[Greaves of the Unformed]|h|r",
    "|cnIQ4:|Hitem:249381::::::::10:1451::3:1:3524:1:28:3607:::::|h[Greaves of the Unformed]|h|r",
    "|cnIQ4:|Hitem:249381::::::::10:1451::6:1:3524:1:28:3605:::::|h[Greaves of the Unformed]|h|r",
    "|cnIQ4:|Hitem:256656::::::::10:1451::6:1:3524:1:28:3605:::::|h[Pattern: World Tender's Barkclasp]|h|r",
    "|cnIQ4:|Hitem:256656::::::::10:1451::4:1:3524:1:28:3608:::::|h[Pattern: World Tender's Barkclasp]|h|r",
    "|cnIQ4:|Hitem:256656::::::::10:1451::5:1:3524:1:28:3606:::::|h[Pattern: World Tender's Barkclasp]|h|r",
    "|cnIQ4:|Hitem:256656::::::::10:1451::3:1:3524:1:28:3607:::::|h[Pattern: World Tender's Barkclasp]|h|r",
    "|cnIQ3:|Hitem:256750::::::::10:1451::5:1:3524:1:28:3606:::::|h[Formula: Enchant Weapon - Worldsoul Cradle]|h|r",
    "|cnIQ3:|Hitem:256750::::::::10:1451::3:1:3524:1:28:3607:::::|h[Formula: Enchant Weapon - Worldsoul Cradle]|h|r",
    "|cnIQ3:|Hitem:256750::::::::10:1451::4:1:3524:1:28:3608:::::|h[Formula: Enchant Weapon - Worldsoul Cradle]|h|r",
    "|cnIQ3:|Hitem:256750::::::::10:1451::6:1:3524:1:28:3605:::::|h[Formula: Enchant Weapon - Worldsoul Cradle]|h|r",
    "|cnIQ3:|Hitem:264246::::::::10:1451::4:1:3524:1:28:3608:::::|h[Eerie Iridescent Riftshroom]|h|r",
    "|cnIQ3:|Hitem:264246::::::::10:1451::5:1:3524:1:28:3606:::::|h[Eerie Iridescent Riftshroom]|h|r",
    "|cnIQ3:|Hitem:264246::::::::10:1451::6:1:3524:1:28:3605:::::|h[Eerie Iridescent Riftshroom]|h|r",
    "|cnIQ3:|Hitem:264246::::::::10:1451::3:1:3524:1:28:3607:::::|h[Eerie Iridescent Riftshroom]|h|r",
    "|cnIQ4:|Hitem:265950::::::::10:1451::6:1:3524:1:28:3605:::::|h[Dreamrift Vanquisher's Aureate Trophy]|h|r",
    "|cnIQ4:|Hitem:265950::::::::10:1451::5:1:3524:1:28:3606:::::|h[Dreamrift Vanquisher's Aureate Trophy]|h|r",
    "|cnIQ4:|Hitem:266886::::::::10:1451::6:1:3524:1:28:3605:::::|h[Dreamrift Vanquisher's Gleaming Trophy]|h|r",
    "|cnIQ4:|Hitem:267645::::::::10:1451::3:1:3524:1:28:3607:::::|h[Dreamrift Vanquisher's Argent Trophy]|h|r",
    "|cnIQ4:|Hitem:267645::::::::10:1451::4:1:3524:1:28:3608:::::|h[Dreamrift Vanquisher's Argent Trophy]|h|r",
    "|cnIQ4:|Hitem:267645::::::::10:1451::6:1:3524:1:28:3605:::::|h[Dreamrift Vanquisher's Argent Trophy]|h|r",
    "|cnIQ4:|Hitem:267645::::::::10:1451::5:1:3524:1:28:3606:::::|h[Dreamrift Vanquisher's Argent Trophy]|h|r",
};

--- Round-trip every test link: dehydrate -> hydrate -> dehydrate must be stable.
---
---@return nil
---@test /script _G.Gargul.Test.ItemLinks:roundTrip()
function Test.ItemLinks:roundTrip()
    local total = #self.Links;
    local completed = 0;
    local failures = 0;

    GL:xd(("[ItemLinks] Running %d round-trips..."):format(total));

    for _, link in pairs(self.Links) do
        local dehydrated = GL:dehydrateItemLink(link);

        GL:hydrateItemLink(dehydrated, function (hydrated)
            completed = completed + 1;

            -- The only stable equivalence is at the item-string layer: WoW normalizes
            -- the full link (drops trailing colons, may reshuffle the color prefix)
            local stable = hydrated and GL:dehydrateItemLink(hydrated) == dehydrated;

            if (not stable) then
                failures = failures + 1;
                GL:xd({
                    event = "Test.ItemLinks:roundTrip.fail",
                    link = link,
                    dehydrated = dehydrated,
                    hydrated = hydrated,
                });
            end

            if (completed >= total) then
                GL:xd(("[ItemLinks] Done: %d/%d passed, %d failed."):format(total - failures, total, failures));
            end
        end);
    end

    -- Safety net in case a hydrate callback never fires (item failed to load)
    GL:after(5, "Test.ItemLinks.timeout", function ()
        if (completed < total) then
            GL:xd(("[ItemLinks] TIMEOUT: only %d/%d resolved."):format(completed, total));
        end
    end);
end

--- Find out how many item links actually survive a single SendChatMessage
---
--- Posts increasingly long messages, each opening with its index and byte count and ending
--- in [END]. Any message that reaches chat without its [END] marker was truncated.
---
---@param maxLinks? number
---@return nil
---@test /script _G.Gargul.Test.ItemLinks:chatLimit()
function Test.ItemLinks:chatLimit(maxLinks)
    maxLinks = maxLinks or 12;

    if (not GL.User.isInGroup) then
        GL:error("Join a group first, this test posts to party/raid chat");
        return;
    end

    local chatType = GL.User.isInRaid and "RAID" or "PARTY";
    local delay = 0;

    for links = 1, maxLinks do
        local Links = {};

        for i = 1, links do
            tinsert(Links, self.Links[(i - 1) % #self.Links + 1]);
        end

        local message = ("#%s %s [END]"):format(links, table.concat(Links, " "));
        delay = delay + 1.5;

        GL:after(delay, nil, function ()
            GL:xd(("[chatLimit] #%s: %s links, %s bytes"):format(links, links, strlen(message)));

            SendChatMessage(message, chatType);
        end);
    end
end

--- Work out what actually caps a chat message: the number of item links, or its length
---
--- The ladder above can't tell those apart, both grow at the same time. These four can.
--- Read the results in chat, every message should end in [END]:
--- - B arrives  -> the cap counts item links and length doesn't matter
--- - B is gone  -> the cap counts characters, with links measured by their visible [Name]
--- - C arrives  -> plain text isn't capped at 255 either
---
---@return nil
---@test /script _G.Gargul.Test.ItemLinks:chatLimitCause()
function Test.ItemLinks:chatLimitCause()
    if (not GL.User.isInGroup) then
        GL:error("Join a group first, this test posts to party/raid chat");
        return;
    end

    local chatType = GL.User.isInRaid and "RAID" or "PARTY";
    local visibleLength = function (link)
        return strlen(GL:getItemNameFromLink(link) or "") + 2; -- +2 for the brackets
    end;

    -- Sort our links by the length of the name they show in chat
    local Sorted = {};
    for _, link in pairs(self.Links) do
        tinsert(Sorted, link);
    end

    table.sort(Sorted, function (a, b)
        return visibleLength(a) > visibleLength(b);
    end);

    local Cases = {};
    local addCase = function (label, Links, padding)
        local body = padding or table.concat(Links, " ");
        local visible = strlen(("#%s  [END]"):format(label)) + strlen(padding or "");

        for _, link in pairs(Links) do
            visible = visible + visibleLength(link) + 1; -- +1 for the space between links
        end

        tinsert(Cases, {
            label = label,
            message = ("#%s %s [END]"):format(label, body),
            links = #Links,
            visible = visible,
        });
    end;

    local Longest, Shortest = {}, {};
    for i = 1, 10 do
        tinsert(Longest, Sorted[i]);
        tinsert(Shortest, Sorted[#Sorted + 1 - i]);
    end

    addCase("A", Shortest);                              -- 10 links, short names: known good
    addCase("B", Longest);                               -- 10 links, long names: way past 255 visible
    addCase("C", {}, strrep("plain text padding ", 21)); -- no links, ~400 characters
    addCase("D", {}, strrep("plain text padding ", 12)); -- no links, ~240 characters

    local delay = 0;
    for _, Case in ipairs(Cases) do
        delay = delay + 1.5;

        GL:after(delay, nil, function ()
            GL:xd(("[chatLimitCause] #%s: %s links, %s visible, %s bytes"):format(
                Case.label,
                Case.links,
                Case.visible,
                strlen(Case.message)
            ));

            SendChatMessage(Case.message, chatType);
        end);
    end
end

--- Populate the active GDKP session with 45 fake players and 90 sales so the
--- LedgerList adaptive layout can be visually tested.
--- @test /run Gargul.Test:gdkpTestFixture()
---@return nil
function Test:gdkpTestFixture()
    local GDKPPot = GL.GDKP.Pot;
    local GDKPSession = GL.GDKP.Session;

    local Session = GDKPSession:getActive();
    if (not Session) then
        GL:error("No active GDKP session — create and activate one first.");
        return;
    end

    local BASE = GL.Data.Constants.GDKP.baseMutatorIdentifier;
    local ADJUST = GL.Data.Constants.GDKP.adjustMutatorIdentifier;
    local realm = GL.User.realm;

    local NAMES = {
        "Aranthon", "Brelindal", "Calmindra", "Draeveth", "Elarion",
        "Falindra", "Galyndros", "Halveth", "Ilyndra", "Jaranthis",
        "Kaelidar", "Lorindra", "Maelveth", "Norindal", "Orvindra",
        "Phaeliveth", "Quindral", "Ralindra", "Selyndros", "Thalindra",
        "Urindros", "Velindra", "Wyndros", "Xalindra", "Yhalindra",
        "Zevindra", "Amindral", "Belyndra", "Cylindral", "Drelveth",
        "Elindros", "Faelveth", "Garyndra", "Halvindra", "Ilindros",
        "Jalyndra", "Kaliveth", "Loryndral", "Mavindra", "Nylindra",
        "Orvindros", "Pelindra", "Qalindros", "Rarindra", "Salyveth",
    };

    local CLASSES = {
        "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
        "SHAMAN", "MAGE", "WARLOCK", "DRUID", "DEATHKNIGHT",
        "MONK", "DEMONHUNTER",
    };

    -- Flat gold adjustments for a handful of players (positive = bonus, negative = dock).
    local FLAT_ADJUSTMENTS = {
        [3] = 500, [7] = 500, [12] = 500,
        [18] = -200, [24] = -200, [30] = -200,
        [35] = 1000, [40] = -500,
    };

    Session.Pot = Session.Pot or {};
    Session.Pot.DistributionDetails = Session.Pot.DistributionDetails or {};

    local playerGUIDs = {};
    for i, name in pairs(NAMES) do
        local guid = strlower(name .. "-" .. realm);
        table.insert(playerGUIDs, guid);
        local Details = { [BASE] = true, };
        if (FLAT_ADJUSTMENTS[i]) then
            Details[ADJUST] = FLAT_ADJUSTMENTS[i];
        end
        Session.Pot.DistributionDetails[guid] = Details;
    end

    -- Collect real item links from NormalModeHardModeLinks.
    -- GetItemInfo only returns a link for items already in the client cache.
    local Items = {};
    local checked = 0;
    for itemID in pairs(GL.Data.NormalModeHardModeLinks or {}) do
        checked = checked + 1;
        if (checked > 2000) then break; end
        local _, itemLink = GL.GetItemInfo(itemID);
        if (itemLink) then
            table.insert(Items, { id = itemID, link = itemLink, });
            if (#Items >= 120) then break; end
        end
    end

    -- Top-fill from ItemLinks for variety if the pool is still thin.
    if (#Items < 90) then
        for itemIDStr in pairs(GL.Data.ItemLinks or {}) do
            local itemID = tonumber(itemIDStr);
            if (itemID) then
                local _, itemLink = GL.GetItemInfo(itemID);
                if (itemLink) then
                    table.insert(Items, { id = itemID, link = itemLink, });
                    if (#Items >= 120) then break; end
                end
            end
        end
    end

    -- Fallback: solid gold coin — ensures the fixture always runs on a cold cache.
    if (#Items == 0) then
        table.insert(Items, { id = 45978, link = nil, });
    end

    Session.Auctions = Session.Auctions or {};
    local now = GetServerTime();
    local createdByClass = GL.User.class or "WARRIOR";
    local createdByRace = GL.User.race or "Human";
    local createdByGuild = (GL.User.Guild and GL.User.Guild.name) or "";

    for i = 1, 90 do
        -- First 45: one item per player (guaranteed spread).
        -- Remaining 45: random extras for a realistic pileup.
        local winnerGUID;
        if (i <= 45) then
            winnerGUID = playerGUIDs[i];
        else
            winnerGUID = playerGUIDs[math.random(#playerGUIDs)];
        end

        local winnerName = winnerGUID:match("^([^-]+)");
        winnerName = winnerName:sub(1, 1):upper() .. winnerName:sub(2);
        local winnerClass = CLASSES[((i - 1) % #CLASSES) + 1];

        local Item = Items[((i - 1) % #Items) + 1];
        local price = 500 + math.random(0, 150) * 100;
        local checksum = "GDKP_TESTFIXTURE_" .. i;

        Session.Auctions[checksum] = {
            ID = checksum,
            price = price,
            itemID = Item.id,
            itemLink = Item.link,
            createdAt = now - 90 + i,
            CreatedBy = {
                class = createdByClass,
                guild = createdByGuild,
                name = GL.User.name,
                race = createdByRace,
                realm = realm,
                uuid = GL.User.id,
            },
            Bids = {},
            Winner = {
                class = winnerClass,
                guild = "",
                name = winnerName,
                race = "Human",
                realm = realm,
                uuid = checksum,
                guid = winnerGUID,
            },
        };
    end

    GDKPPot:calculateCuts(Session.ID);

    GL:success((
        "Test fixture loaded: 45 players, 90 sales (%d unique items) in '%s'."
    ):format(#Items, Session.title));
end

--[[ THEME SELECTOR

Every theme test harness has a theme dropdown in its controls window: add it with Test:themeSelector(Window.Body)
and call Test:themeRestore() when the harness closes. Picking a theme here isn't saved. The /gl t window has one
too, while it's open closing a harness keeps the picked theme.
]]
do
    local UI = GL.UI; ---@type UI

    ---@type string|nil The theme from before the first pick, nil while untouched
    local originalTheme;

    ---@param Parent table
    ---@return table
    function Test:themeSelector(Parent)
        local Select = UI.Select(Parent);

        local function sync()
            local Options = {};

            for _, name in ipairs(UI:themes()) do
                table.insert(Options, { value = name, text = name, });
            end

            UI:theme();
            Select:options(Options):value(UI.themeName);
        end

        Select:onChange(function (_, name)
            originalTheme = originalTheme or UI.themeName;
            UI:activateTheme(name);
        end);

        -- The theme can change while the harness is hidden
        Select:HookScript("OnShow", sync);
        sync();

        return Select;
    end

    --- Back to the theme from before the harness changed it
    ---
    ---@return nil
    function Test:themeRestore()
        local TestsWindow = GL.Interface.Tests.Window;

        -- A theme picked in the /gl t window or the theme overview stays until that closes
        if (not originalTheme or self.overviewIsOpen or (TestsWindow.Frame and TestsWindow.Frame:IsShown())) then
            return;
        end

        local name = originalTheme;
        originalTheme = nil;
        UI:activateTheme(name);
    end

    ---@type table<Frame, boolean>
    local HookedTargets = {};

    --- Keep a harness' controls window to the left of the window it tests, dragging either one moves both
    ---
    ---@param Harness table
    ---@param Target Frame
    ---@return nil
    function Test:linkHarness(Harness, Target)
        -- The theme overview only shows the real windows
        if (not Harness.hidesInOverview) then
            Harness.hidesInOverview = true;
            Harness:HookScript("OnShow", function ()
                if (Test.overviewIsOpen) then
                    Harness:Hide();
                end
            end);
        end

        if (self.overviewIsOpen) then
            Harness:Hide();
        end

        local function follow()
            if (Harness.LinkedTarget == Target and Harness:IsShown()) then
                -- UI:pinTopLeft re-anchors the harness to UIParent whenever its height changes
                Harness:ClearAllPoints();
                Harness:SetPoint("TOPRIGHT", Target, "TOPLEFT", -12, 0);
            end
        end

        Harness.LinkedTarget = Target;
        Harness:ClearAllPoints();
        Harness:SetPoint("TOPRIGHT", Target, "TOPLEFT", -12, 0);

        -- Also catches drag handles, they call StartMoving on the window directly
        if (not HookedTargets[Target]) then
            HookedTargets[Target] = true;
            hooksecurefunc(Target, "StartMoving", follow);
        end

        if (Harness.linksDrag) then
            return;
        end

        Harness.linksDrag = true;
        Harness:SetScript("OnDragStart", function ()
            Harness.LinkedTarget:StartMoving();
        end);
        Harness:SetScript("OnDragStop", function ()
            local Linked = Harness.LinkedTarget;

            Linked:StopMovingOrSizing();

            if (Linked.identifier) then
                UI:savePosition(Linked, Linked.identifier);
            end
        end);
    end
end

--[[ ROLL WINDOW TEST HARNESS

Opens the real roll window (Classes/RollerUI.lua) with fake roll data, next to a panel that adds
rolls, toggles loot council membership, switches roll buttons, marks the item unusable and ends
the roll. Your own roll buttons do a real /roll, but nothing tracks it. Closing restores
everything the harness touched (current roll off, loot council methods, fake gear).

NOTE: WoW only picks up NEW texture and font files after a full client restart, /reload is not enough.

/run Gargul.Test:themeRoller()
/run Gargul.Test:themeRollerClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_ID = 19364;
    local DURATION = 30;
    local VOTES_PER_MEMBER = 2;
    local ROLL_SETS = {
        [2] = { { "MS", 1, 100, }, { "OS", 1, 99, }, },
        [4] = { { "MS", 1, 100, }, { "OS", 1, 99, }, { "TMB", 1, 100, }, { "+1", 1, 98, }, },
        [5] = { { "MS", 1, 100, }, { "OS", 1, 99, }, { "TMB", 1, 100, }, { "+1", 1, 98, }, { "BR", 30, 130, }, },
    };
    local ROLL_PRIORITY = { MS = 1, BR = 2, TMB = 3, ["+1"] = 4, OS = 5, };
    local GEAR_IDS = { 19019, 17182, 19351, 18816, 19346, 17075, };
    local FAKE_PLAYERS = {
        { "Brakkus", "WARRIOR", }, { "Gorrak", "HUNTER", }, { "Rineblade", "DEATHKNIGHT", }, { "Ironvow", "PALADIN", },
        { "Velyssa", "PRIEST", }, { "Kaelith", "MAGE", }, { "Mirelle", "DRUID", }, { "Thornax", "ROGUE", },
        { "Zulmara", "SHAMAN", }, { "Dreadmaw", "WARLOCK", }, { "Sunshard", "MONK", }, { "Vexil", "DEMONHUNTER", },
    };
    local LOOT_COUNCIL_METHODS = {
        "canSeeVotes", "iVotedFor", "sortByVotes", "tallies", "toggleVote", "userIsMember", "votesFor", "votesLeft", "votesPerMember",
    };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    --[[ FAKES ]]

    ---@return number
    local function myVotesLeft()
        return VOTES_PER_MEMBER - GL:count(State.MyVotes);
    end

    --- Swap the loot council methods the roll window uses for ones driven by State
    ---@return nil
    local function fakeLootCouncil()
        local LootCouncil = GL.LootCouncil;
        local Fake = {
            canSeeVotes = function () return State.council; end,
            iVotedFor = function (_, player) return State.MyVotes[player] == true; end,
            sortByVotes = function () return false; end,
            userIsMember = function () return State.council; end,
            votesFor = function (_, player) return State.Votes[player] or 0; end,
            votesLeft = function () return State.council and myVotesLeft() or 0; end,
            votesPerMember = function () return VOTES_PER_MEMBER; end,

            tallies = function ()
                local Tallies = {};

                for player, votes in pairs(State.Votes) do
                    if (votes > 0) then
                        table.insert(Tallies, { name = strsplit("-", player), votes = votes, });
                    end
                end

                table.sort(Tallies, function (a, b)
                    return a.votes > b.votes;
                end);

                return Tallies;
            end,

            toggleVote = function (_, player, cast)
                if (cast and myVotesLeft() > 0 and not State.MyVotes[player]) then
                    State.MyVotes[player] = true;
                    State.Votes[player] = (State.Votes[player] or 0) + 1;
                elseif (not cast and State.MyVotes[player]) then
                    State.MyVotes[player] = nil;
                    State.Votes[player] = math.max(0, (State.Votes[player] or 0) - 1);
                end

                GL.RollerUI:refreshRollTracker();
            end,
        };

        State.LootCouncil = {};
        for _, method in ipairs(LOOT_COUNCIL_METHODS) do
            State.LootCouncil[method] = rawget(LootCouncil, method);
            LootCouncil[method] = Fake[method];
        end
    end

    ---@param name string
    ---@param withGear boolean
    ---@return nil
    local function fakeGear(name, withGear)
        local playerKey = name .. "-Preview";

        State.GearKeys[playerKey] = true;
        GL.RollOff.EquippedGearByPlayer[playerKey] = nil;
        GL.RollOff.GearWasInspectedByPlayer[playerKey] = nil;

        if (not withGear) then
            return;
        end

        local Gear = {};
        for _, slot in ipairs({ 1, 3, 5, 16, 17, }) do
            if (slot >= 16 or math.random(1, 2) == 1) then
                Gear[slot] = "item:" .. GEAR_IDS[math.random(1, #GEAR_IDS)];
            end
        end

        GL.RollOff.EquippedGearByPlayer[playerKey] = Gear;
        GL.RollOff.GearWasInspectedByPlayer[playerKey] = math.random(1, 3) == 1 or nil;
    end

    ---@param Player table { name, class }
    ---@param classification string
    ---@param amount number
    ---@return nil
    local function addRoll(Player, classification, amount)
        table.insert(GL.RollOff.CurrentRollOff.Rolls, {
            player = Player[1] .. "-Preview",
            class = Player[2],
            amount = amount,
            classification = classification,
            priority = ROLL_PRIORITY[classification] or 10,
            time = GetServerTime(),
        });

        fakeGear(Player[1], math.random(1, 4) > 1);
    end

    --- A roll from a player who didn't roll yet, like one coming in from the server
    ---@return nil
    local function addRandomRoll()
        local Rolled = {};
        for _, Roll in ipairs(GL.RollOff.CurrentRollOff.Rolls) do
            Rolled[Roll.player] = true;
        end

        for _, Player in ipairs(FAKE_PLAYERS) do
            if (not Rolled[Player[1] .. "-Preview"]) then
                local Details = ROLL_SETS[4][math.random(1, #ROLL_SETS[4])];
                addRoll(Player, Details[1], math.random(Details[2], Details[3]));

                return;
            end
        end
    end

    --[[ ROLL WINDOW ]]

    --- (Re)draw the real roll window with the current harness state
    ---@param seconds? number Defaults to whatever is left on the current countdown
    ---@return nil
    local function drawRoller(seconds)
        local RollerUI = GL.RollerUI;
        local Current = GL.RollOff.CurrentRollOff;

        if (not seconds) then
            seconds = RollerUI.Window and not RollerUI.rollOffEnded and RollerUI.Bar:remaining() or State.duration;
        end

        Current.SupportedRolls = ROLL_SETS[State.rollSet];
        RollerUI:hide();
        RollerUI:draw(seconds, Current.itemLink, Current.itemIcon, Current.note, Current.SupportedRolls, not State.cantUse, nil, "BR");
        RollerUI.Window:SetScale(State.scale);
    end

    ---@return nil
    local function restart()
        State.council, State.cantUse, State.rollSet, State.scale = false, false, 4, 1;
        State.Votes, State.MyVotes = {}, {};
        GL.RollOff.CurrentRollOff.Rolls = {};

        for i = 1, 5 do
            local Details = ROLL_SETS[4][math.random(1, #ROLL_SETS[4])];
            addRoll(FAKE_PLAYERS[i], Details[1], math.random(Details[2], Details[3]));
        end

        drawRoller(State.duration);
    end

    --[[ CONTROLS ]]

    ---@return table
    local function buildHarness()
        local Window = UI.Window("RollerTestHarness"):title("Roll window test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeRollerClose();
            Window:Hide();
        end);

        local Buttons = {};
        local function button(label, onClick)
            local Button = UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                Window:refreshLabels();
            end);
            table.insert(Buttons, Button);

            return Button;
        end

        local Council = button("", function ()
            State.council = not State.council;
            drawRoller();
        end);
        local CantUse = button("", function ()
            State.cantUse = not State.cantUse;
            drawRoller();
        end);
        local RollSet = button("", function ()
            State.rollSet = State.rollSet == 2 and 4 or (State.rollSet == 4 and 5 or 2);
            drawRoller();
        end);
        button("Add a roll", function ()
            addRandomRoll();
            GL.RollerUI:refreshRollTracker();
        end);
        button("Add 5 rolls (scroll)", function ()
            for _ = 1, 5 do
                addRandomRoll();
            end
            GL.RollerUI:refreshRollTracker();
        end);
        button("Clear rolls", function ()
            GL.RollOff.CurrentRollOff.Rolls = {};
            State.Votes, State.MyVotes = {}, {};
            GL.RollerUI:refreshRollTracker();
        end);
        button("End roll", function ()
            GL.RollerUI:rollOffStopped();
        end);
        local Scale = button("", function ()
            State.scale = State.scale == 1 and 1.25 or (State.scale == 1.25 and 1.5 or 1);

            if (GL.RollerUI.Window) then
                GL.RollerUI.Window:SetScale(State.scale);
            end
        end);
        button("Restart", restart);

        function Window:refreshLabels()
            Council:text(("Loot council: %s"):format(State.council and "on" or "off"));
            CantUse:text(("Can't use item: %s"):format(State.cantUse and "on" or "off"));
            RollSet:text(("Roll buttons: %d"):format(State.rollSet));
            Scale:text(("Scale: %d%%"):format(State.scale * 100));
        end

        return Window;
    end

    --- Open the real roll window with fake data (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeRoller()
    ---@param seconds? number
    ---@return nil
    function Test:themeRoller(seconds)
        self:themeRollerClose();
        State = { GearKeys = {}, duration = seconds or DURATION, };
        fakeLootCouncil();

        local itemID = Test:realItemIDs(1, { ITEM_ID, })[1];
        GL:onItemLoadDo(itemID, function (Details)
            if (not State or not Details) then
                return;
            end

            State.CurrentRollOff = GL.RollOff.CurrentRollOff;
            GL.RollOff.CurrentRollOff = {
                initiator = GL.User.id,
                time = State.duration,
                itemID = itemID,
                itemName = Details.name,
                itemLink = Details.link,
                itemIcon = Details.icon,
                SupportedRolls = ROLL_SETS[4],
                Rolls = {},
                note = "",
            };

            restart();

            Harness = Harness or buildHarness();
            Harness:refreshLabels();
            Harness:Show();
            Test:linkHarness(Harness, GL.RollerUI.Window);
            UI:flush();
        end);
    end

    ---@test /run Gargul.Test:themeRollerClose()
    ---@return nil
    function Test:themeRollerClose()
        if (not State) then
            return;
        end

        GL.RollerUI:hide();

        for _, method in ipairs(LOOT_COUNCIL_METHODS) do
            GL.LootCouncil[method] = State.LootCouncil[method];
        end

        if (State.CurrentRollOff) then
            GL.RollOff.CurrentRollOff = State.CurrentRollOff;
        end

        for playerKey in pairs(State.GearKeys) do
            GL.RollOff.EquippedGearByPlayer[playerKey] = nil;
            GL.RollOff.GearWasInspectedByPlayer[playerKey] = nil;
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
        State = nil;
    end
end

--[[ BID WINDOW TEST HARNESS

Opens the real GDKP bid window (Interface/GDKP/Bidder.lua) with a fake auction, next to a panel that
lets other players outbid you, triggers anti snipe and changes the scale. Bid, Minimum and Auto Bid
work against the fake auction, nothing is sent to chat. Closing restores the real auction state.

/run Gargul.Test:themeBidder()
/run Gargul.Test:themeBidderClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_ID = 19364;
    local DURATION = 30;
    local ANTI_SNIPE = 10;
    local MINIMUM_BID = 500;
    local INCREMENT = 100;
    local FAKE_BIDDERS = {
        { "Brakkus", "WARRIOR", }, { "Velyssa", "PRIEST", }, { "Kaelith", "MAGE", }, { "Thornax", "ROGUE", },
    };
    local AUCTION_FIELDS = { "Current", "inProgress", "autoBiddingIsActive", "maxBid", "lastBidAt", };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    ---@param Player table { name, class, uuid }
    ---@param amount number
    ---@return nil
    local function placeBid(Player, amount)
        local Auction = GL.GDKP.Auction;

        Auction.Current.TopBid = { bid = amount, bidder = Player.name, Bidder = Player, };
        GL.Interface.GDKP.Bidder:refresh();

        -- Like a bid coming in from chat: auto bid answers it
        if (not Auction:userIsTopBidder()) then
            Auction:autoBid();
        end
    end

    --- Stands in for GDKP.Auction:bid, accepts our own bids without sending them to chat
    ---@param Auction table
    ---@param message string|number
    ---@return boolean
    local function fakeBid(Auction, message)
        if (not Auction.inProgress) then
            return false;
        end

        local lowestValidBid = Auction:lowestValidBid();
        local amount = Auction:messageToBid(tostring(message), lowestValidBid);

        if (not GL:higherThanZero(amount)) then
            return false;
        end

        Auction.lastBidAt = GetTime();

        -- The auctioneer ignores bids that are too low, it doesn't tell the bidder either
        if (GL:lt(amount, lowestValidBid)) then
            return true;
        end

        Auction.Current.iBid = true;
        placeBid({ name = GL.User.name, class = GL.User.class, uuid = GL.User.id, }, amount);

        return true;
    end

    ---@return nil
    local function restart()
        local Auction = GL.GDKP.Auction;

        Auction:stopAutoBid();
        Auction.lastBidAt = 0;
        Auction.Current = {
            itemID = State.itemID,
            itemLink = State.itemLink,
            itemIcon = State.itemIcon,
            duration = State.duration,
            minimumBid = MINIMUM_BID,
            minimumIncrement = INCREMENT,
            precision = 0,
            initiatorID = GL.User.id,
            initiatorName = GL.User.name,
            Bids = {},
            TopBid = {},
            Settings = {},
        };

        GL.Interface.GDKP.Bidder:draw(State.duration, State.itemLink);
        GL.Interface.GDKP.Bidder.Window:SetScale(State.scale);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("BidderTestHarness"):title("Bid window test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeBidderClose();
            Window:Hide();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                Window:refreshLabels();
            end);
        end

        button("Outbid me", function ()
            local Player = FAKE_BIDDERS[math.random(1, #FAKE_BIDDERS)];

            placeBid({ name = Player[1], class = Player[2], uuid = "Preview-" .. Player[1], }, GL.GDKP.Auction:lowestValidBid());
        end);
        button("Clear bids", function ()
            GL.GDKP.Auction.Current.TopBid = {};
            GL.GDKP.Auction.Current.iBid = nil;
            GL.Interface.GDKP.Bidder:refresh();
        end);
        button(("Anti snipe (%ds)"):format(ANTI_SNIPE), function ()
            GL.Interface.GDKP.Bidder:changeDuration(ANTI_SNIPE);
        end);
        local Scale = button("", function ()
            State.scale = State.scale == 1 and 1.25 or (State.scale == 1.25 and 1.5 or 1);

            if (GL.Interface.GDKP.Bidder.Window) then
                GL.Interface.GDKP.Bidder.Window:SetScale(State.scale);
            end
        end);
        button("Restart", restart);

        function Window:refreshLabels()
            Scale:text(("Scale: %d%%"):format(State.scale * 100));
        end

        return Window;
    end

    --- Open the real bid window with a fake auction (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeBidder()
    ---@param seconds? number
    ---@param itemID? number
    ---@return nil
    function Test:themeBidder(seconds, itemID)
        self:themeBidderClose();

        local Auction = GL.GDKP.Auction;
        State = { scale = 1, Auction = {}, duration = seconds or DURATION, };

        for _, field in ipairs(AUCTION_FIELDS) do
            State.Auction[field] = Auction[field];
        end
        State.bid = rawget(Auction, "bid");

        State.itemID = itemID or Test:realItemIDs(1, { ITEM_ID, })[1];
        GL:onItemLoadDo(State.itemID, function (Details)
            if (not State or not Details) then
                return;
            end

            State.itemLink, State.itemIcon = Details.link, Details.icon;
            Auction.bid = fakeBid;
            Auction.inProgress = true;
            restart();

            -- Closing the bid window (X, right-click, Pass) ends the harness, so the fakes never outlive it
            local Window = GL.Interface.GDKP.Bidder.Window;
            if (not Window.closesBidderHarness) then
                Window.closesBidderHarness = true;
                Window:HookScript("OnHide", function ()
                    Test:themeBidderClose();
                end);
            end

            Harness = Harness or buildHarness();
            Harness:refreshLabels();
            Test:linkHarness(Harness, GL.Interface.GDKP.Bidder.Window);
            Harness:Show();
            UI:flush();
        end);
    end

    ---@test /run Gargul.Test:themeBidderClose()
    ---@return nil
    function Test:themeBidderClose()
        if (not State) then
            return;
        end

        -- Cleared first: hiding the bid window calls this again
        local Saved = State;
        State = nil;

        local Auction = GL.GDKP.Auction;

        GL.Interface.GDKP.Bidder:hide();
        Auction:stopAutoBid();
        Auction.bid = Saved.bid;

        for _, field in ipairs(AUCTION_FIELDS) do
            Auction[field] = Saved.Auction[field];
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ AUCTIONEER TEST HARNESS

Opens the real GDKP auctioneer (Interface/GDKP/Auctioneer.lua) with an item and a queue of items from your bags,
next to a panel that adds bids, triggers anti snipe and fills the queue. Start, Stop, +10, -10 and Final Call run
a local auction: nothing is sent to chat or the group, nothing is awarded or disenchanted and the auction details
aren't stored. Closing restores your real queue and auction.

/run Gargul.Test:themeAuctioneer()
/run Gargul.Test:themeAuctioneerClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_IDS = { 19364, 19019, 17076, 18814, 19137, 16922, 19347, };
    local FAKE_BIDDERS = {
        { "Brakkus", "WARRIOR", }, { "Velyssa", "PRIEST", }, { "Kaelith", "MAGE", }, { "Thornax", "ROGUE", },
        { "Mirelle", "DRUID", }, { "Zulmara", "SHAMAN", }, { "Dreadmaw", "WARLOCK", }, { "Ironvow", "PALADIN", },
    };
    local AUCTION_FIELDS = { "Current", "inProgress", "Queue", "timerID", "waitingForStart", "waitingForReschedule", "lastBidReceivedAt", };
    local LOGOUT_LISTENER = "GDKPAuctioneerHarnessLogoutListener";

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    --- Replace a method until the harness closes
    ---
    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    ---@param message string
    ---@return nil
    local function preview(message, ...)
        GL:success(("Auctioneer preview: " .. message):format(...));
    end

    ---@return nil
    local function stopFakeAuction()
        local Auction = GL.GDKP.Auction;

        GL:cancelTimer(Auction.timerID);
        Auction.timerID = nil;
        Auction.waitingForReschedule = false;

        if (not Auction.inProgress) then
            return;
        end

        Auction.inProgress = false;
        GL.Events:fire("GL.GDKP_AUCTION_STOPPED");
    end

    ---@param seconds number
    ---@return nil
    local function scheduleFakeEnd(seconds)
        local Auction = GL.GDKP.Auction;

        GL:cancelTimer(Auction.timerID);
        Auction.timerID = GL:after(seconds + GL.Settings:get("GDKP.auctionEndLeeway", 2), nil, function ()
            stopFakeAuction();
            preview("time's up, bids would be closed in chat");
        end);
    end

    ---@return nil
    local function addFakeBid()
        local Auction = GL.GDKP.Auction;
        local AuctioneerUI = GL.Interface.GDKP.Auctioneer;
        local Current = Auction.Current;
        local Player = FAKE_BIDDERS[math.random(1, #FAKE_BIDDERS)];

        local top = tonumber(GL:tableGet(Current, "TopBid.bid")) or 0;
        local minimum = tonumber(Current.minimumBid) or AuctioneerUI.minimumBid or 100;
        local increment = tonumber(Current.minimumIncrement) or AuctioneerUI.increment or 10;

        local Entry = {
            Bidder = { class = Player[2], name = Player[1], realm = GL.User.realm, uuid = "Preview-" .. Player[1], },
            bid = top > 0 and top + increment or minimum,
            bidder = GL.GDKP:playerGUID(Player[1]),
            createdAt = GetServerTime(),
        };

        Current.Bids = Current.Bids or {};
        table.insert(Current.Bids, Entry);
        Current.TopBid = Entry;
        Auction.lastBidReceivedAt = GetTime();

        local antiSnipe = tonumber(Current.antiSnipe) or 0;
        local remaining = Auction:timeRemaining();
        if (Auction.inProgress and antiSnipe > 0 and remaining and remaining < antiSnipe) then
            Auction:announceReschedule(antiSnipe);
        end

        GL.GDKP.Auctioneer:announceBid(Entry);
        AuctioneerUI:refreshBids();
    end

    ---@return nil
    local function installStubs()
        local Auction = GL.GDKP.Auction;
        local Auctioneer = GL.GDKP.Auctioneer;
        local AuctioneerUI = GL.Interface.GDKP.Auctioneer;

        stub(Auction, "announceStart", function (Self, itemLink, minimumBid, minimumIncrement, duration, antiSnipe)
            duration = math.floor(tonumber(duration) or 0);

            if (Self.inProgress or type(itemLink) ~= "string" or duration < 1) then
                return false;
            end

            local sameItem = itemLink == Self.Current.itemLink;
            Self.Current = {
                antiSnipe = math.floor(tonumber(antiSnipe) or 0),
                duration = duration,
                initiatorID = GL.User.id,
                initiatorName = GL.User.name,
                itemID = GL:getItemIDFromLink(itemLink),
                itemLink = itemLink,
                minimumBid = tonumber(minimumBid) or 0,
                minimumIncrement = tonumber(minimumIncrement) or 0,
                precision = 0,
                Bids = sameItem and Self.Current.Bids or {},
                TopBid = sameItem and Self.Current.TopBid or {},
                Settings = {},
            };
            Self.inProgress = true;
            scheduleFakeEnd(duration);
            preview("a %ss auction for %s would start", duration, itemLink);

            GL.Events:fire("GL.GDKP_AUCTION_STARTED");

            -- Not storing the details for future auctions
            return false;
        end);
        stub(Auction, "announceStop", function ()
            stopFakeAuction();
            preview("the auction would stop");
        end);
        stub(Auction, "announceReschedule", function (Self, time)
            time = math.max(tonumber(time) or 0, 5);

            if (not Self.inProgress) then
                return false;
            end

            Self.Current.duration = time;
            Self.waitingForReschedule = false;
            scheduleFakeEnd(time);
            preview("the auction would end in %ss", time);

            return true;
        end);
        stub(Auction, "broadcastQueue", function (Self)
            Self:sanitizeQueue();
        end);
        stub(Auctioneer, "storeDetailsForFutureAuctions", function () end);
        stub(Auctioneer, "announceBid", function (_, Bid)
            preview("%s's bid of %s would be announced", Bid.Bidder.name, GL:goldToMoney(Bid.bid));
        end);
        stub(Auctioneer, "finalCall", function ()
            preview("a final call would be posted");

            return Auction:announceReschedule(GL.Settings:get("GDKP.finalCallTime"));
        end);
        stub(Auctioneer, "award", function (Self)
            local Selected = AuctioneerUI:selectedBid();

            if (Selected) then
                preview("%s would go to %s for %s", tostring(AuctioneerUI.itemLink), GL:formatPlayerName(Selected.bidder), GL:goldToMoney(Selected.bid));
            else
                preview("the award window would open for %s", tostring(AuctioneerUI.itemLink));
            end

            local continues = Self:queueContinues();

            Self:clear();
            Self:start();
            Self:afterItemHandled(continues);
        end);
        stub(Auctioneer, "disenchant", function (Self, itemLink)
            preview("%s would be disenchanted", tostring(itemLink));

            local continues = Self:queueContinues();

            Self:clear();
            Self:start();
            Self:afterItemHandled(continues);
        end);
    end

    ---@return nil
    local function fillQueue()
        for index = 2, #State.Links do
            GL.GDKP.Auctioneer:addToQueue(State.Links[index], nil, false);
        end
    end

    ---@return nil
    local function restart()
        local Auction = GL.GDKP.Auction;
        local AuctioneerUI = GL.Interface.GDKP.Auctioneer;

        stopFakeAuction();
        Auction.Current = { itemLink = "", Bids = {}, TopBid = {}, Settings = {}, };
        Auction.Queue = {};

        if (not AuctioneerUI:open()) then
            return;
        end

        AuctioneerUI:clearItem();
        AuctioneerUI:setItemByLink(State.Links[1]);
        fillQueue();

        for _ = 1, 3 do
            addFakeBid();
        end

        AuctioneerUI:refresh();
    end

    --[[ CONTROLS ]]

    ---@return table
    local function buildHarness()
        local Window = UI.Window("AuctioneerTestHarness"):title("Auctioneer test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeAuctioneerClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                Window:refreshLabels();
            end);
        end

        button("Add a bid", addFakeBid);
        button("Add 8 bids (scroll)", function ()
            for _ = 1, 8 do
                addFakeBid();
            end
        end);
        button("Clear bids", function ()
            local Current = GL.GDKP.Auction.Current;

            Current.Bids, Current.TopBid = {}, {};
            GL.Interface.GDKP.Auctioneer:refreshBids();
        end);
        button("Anti snipe", function ()
            local Auction = GL.GDKP.Auction;

            if (not Auction.inProgress) then
                GL:warning("Start the auction first");
                return;
            end

            Auction:announceReschedule(tonumber(Auction.Current.antiSnipe) or 10);
        end);
        button("Fill the queue", fillQueue);
        button("Clear the queue", function ()
            GL.GDKP.Auction:clearQueue();
            GL.Interface.GDKP.Auctioneer:refreshQueue();
        end);
        local Compact = button("", function ()
            local Window = GL.Interface.GDKP.Auctioneer.Window;

            if (Window and Window:IsShown()) then
                Window:compact(not Window.isCompact);
            end
        end);
        button("Close window (reopen button)", function ()
            GL.Interface.GDKP.Auctioneer:close();
        end);
        button("Restart", restart);

        function Window:refreshLabels()
            local AuctioneerWindow = GL.Interface.GDKP.Auctioneer.Window;

            Compact:text(("Compact: %s"):format(AuctioneerWindow and AuctioneerWindow.isCompact and "on" or "off"));
        end

        return Window;
    end

    --- Open the real auctioneer with a fake auction and queue (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeAuctioneer()
    ---@return nil
    function Test:themeAuctioneer()
        self:themeAuctioneerClose();

        local Auction = GL.GDKP.Auction;
        if (Auction.inProgress) then
            GL:warning("An auction is in progress, try again once it's done");
            return;
        end

        State = { Stubs = {}, Auction = {}, Links = {}, };

        for _, field in ipairs(AUCTION_FIELDS) do
            State.Auction[field] = Auction[field];
        end

        GL.Events:register(LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (not State) then
                return;
            end

            Test:themeAuctioneerClose();

            -- The queue may have been stored before the real one was put back
            if (not GL.GDKP.Session:activeSessionID()) then
                GL.GDKP.Auction.Queue = {};
            end
            GL.DB:set("GDKP.Queue", GL.GDKP.Auction.Queue or {});
        end);

        local ItemIDs = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        local loaded = 0;

        for index, itemID in ipairs(ItemIDs) do
            GL:onItemLoadDo(itemID, function (Details)
                if (not State) then
                    return;
                end

                State.Links[index] = Details and Details.link or false;
                loaded = loaded + 1;

                if (loaded < #ItemIDs) then
                    return;
                end

                local Links = {};
                for i = 1, #ItemIDs do
                    if (State.Links[i]) then
                        table.insert(Links, State.Links[i]);
                    end
                end
                State.Links = Links;

                if (not Links[1]) then
                    GL:warning("No items found to auction");
                    Test:themeAuctioneerClose();
                    return;
                end

                installStubs();
                restart();

                Harness = Harness or buildHarness();
                Harness:refreshLabels();
                Harness:Show();
                Test:linkHarness(Harness, GL.Interface.GDKP.Auctioneer.Window);
                UI:flush();
            end);
        end
    end

    ---@test /run Gargul.Test:themeAuctioneerClose()
    ---@return nil
    function Test:themeAuctioneerClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        GL.Events:unregister(LOGOUT_LISTENER);

        local Auction = GL.GDKP.Auction;
        local AuctioneerUI = GL.Interface.GDKP.Auctioneer;

        -- Not running anymore before the window closes, otherwise closing it shows the reopen button
        GL:cancelTimer(Auction.timerID);
        Auction.inProgress = false;
        AuctioneerUI:auctionStopped();
        AuctioneerUI:close();
        AuctioneerUI:closeAuctioneerShortcut();

        for index = #Saved.Stubs, 1, -1 do
            local Stub = Saved.Stubs[index];
            Stub.Owner[Stub.key] = Stub.original;
        end

        for _, field in ipairs(AUCTION_FIELDS) do
            Auction[field] = Saved.Auction[field];
        end

        AuctioneerUI:clearItem();
        AuctioneerUI:refreshBids();
        AuctioneerUI:refreshQueue();

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ RAIDER QUEUE TEST HARNESS

Opens the real queue every raider sees (Interface/GDKP/BidderQueue.lua) with items from your bags, next to a panel
that adds items, prebids and resets hidden items. Prebids and hidden items are kept locally and nothing is sent.
Closing restores your real queue and prebids.

/run Gargul.Test:themeBidderQueue()
/run Gargul.Test:themeBidderQueueClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_IDS = { 19364, 19019, 17076, 18814, 19137, 16922, 19347, 21126, 18832, };
    local LOGOUT_LISTENER = "GDKPBidderQueueHarnessLogoutListener";

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    ---@param itemLink string
    ---@return nil
    local function queueItem(itemLink)
        local Auction = GL.GDKP.Auction;

        State.counter = State.counter + 1;
        local identifier = "Preview-" .. State.counter;

        Auction.Queue[identifier] = {
            identifier = identifier,
            increment = 100,
            itemID = GL:getItemIDFromLink(itemLink),
            itemLink = itemLink,
            minimumBid = 500,
            order = GL:count(Auction.Queue) + 1,
        };
    end

    ---@return nil
    local function refresh()
        local BidderQueue = GL.Interface.GDKP.BidderQueue;

        if (not BidderQueue:open()) then
            BidderQueue:close();
        end
    end

    ---@return nil
    local function restart()
        local Auction = GL.GDKP.Auction;

        Auction.Queue = {};
        Auction.QueuedItemAutoBids = {};
        GL.Interface.GDKP.BidderQueue.deletedIdentifiers = {};

        for index = 1, math.min(5, #State.Links) do
            queueItem(State.Links[index]);
        end

        refresh();
    end

    --[[ CONTROLS ]]

    ---@return table
    local function buildHarness()
        local Window = UI.Window("BidderQueueTestHarness"):title("Raider queue test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeBidderQueueClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                Window:refreshLabels();
            end);
        end

        button("Add an item", function ()
            queueItem(State.Links[math.random(1, #State.Links)]);
            refresh();
        end);
        button("Add 8 items (scroll)", function ()
            for _ = 1, 8 do
                queueItem(State.Links[math.random(1, #State.Links)]);
            end
            refresh();
        end);
        button("Prebid on the first item", function ()
            local Items = GL.Interface.GDKP.BidderQueue:visibleItems();

            if (Items[1]) then
                GL.GDKP.Auction:setAutoBid(math.random(6, 30) * 100, Items[1].identifier);
                refresh();
            end
        end);
        button("Show hidden items", function ()
            GL.Interface.GDKP.BidderQueue.deletedIdentifiers = {};
            refresh();
        end);
        button("Empty the queue (closes)", function ()
            GL.GDKP.Auction.Queue = {};
            refresh();
        end);
        local Compact = button("", function ()
            local Window = GL.Interface.GDKP.BidderQueue.Window;

            if (Window and Window:IsShown()) then
                Window:compact(not Window.isCompact);
            end
        end);
        button("Restart", restart);

        function Window:refreshLabels()
            local QueueWindow = GL.Interface.GDKP.BidderQueue.Window;

            Compact:text(("Compact: %s"):format(QueueWindow and QueueWindow.isCompact and "on" or "off"));
        end

        return Window;
    end

    --- Open the real raider queue with items from your bags (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeBidderQueue()
    ---@return nil
    function Test:themeBidderQueue()
        self:themeBidderQueueClose();

        if (not GL.Settings:get("GDKP.enableBidderQueue")) then
            GL:warning("Enable 'Show upcoming items' in the GDKP settings first");
            return;
        end

        local Auction = GL.GDKP.Auction;
        local BidderQueue = GL.Interface.GDKP.BidderQueue;

        State = {
            counter = 0,
            Links = {},
            Queue = Auction.Queue,
            QueuedItemAutoBids = Auction.QueuedItemAutoBids,
            deletedIdentifiers = BidderQueue.deletedIdentifiers,
        };

        GL.Events:register(LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (not State) then
                return;
            end

            Test:themeBidderQueueClose();

            -- The queue may have been stored before the real one was put back
            if (not GL.GDKP.Session:activeSessionID()) then
                GL.GDKP.Auction.Queue = {};
            end
            GL.DB:set("GDKP.Queue", GL.GDKP.Auction.Queue or {});
        end);

        local ItemIDs = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        local loaded = 0;

        for index, itemID in ipairs(ItemIDs) do
            GL:onItemLoadDo(itemID, function (Details)
                if (not State) then
                    return;
                end

                State.Links[index] = Details and Details.link or false;
                loaded = loaded + 1;

                if (loaded < #ItemIDs) then
                    return;
                end

                local Links = {};
                for i = 1, #ItemIDs do
                    if (State.Links[i]) then
                        table.insert(Links, State.Links[i]);
                    end
                end
                State.Links = Links;

                if (not Links[1]) then
                    GL:warning("No items found to queue");
                    Test:themeBidderQueueClose();
                    return;
                end

                restart();

                Harness = Harness or buildHarness();
                Harness:refreshLabels();
                Harness:Show();
                Test:linkHarness(Harness, BidderQueue.Window);
                UI:flush();
            end);
        end
    end

    ---@test /run Gargul.Test:themeBidderQueueClose()
    ---@return nil
    function Test:themeBidderQueueClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        GL.Events:unregister(LOGOUT_LISTENER);

        local Auction = GL.GDKP.Auction;
        local BidderQueue = GL.Interface.GDKP.BidderQueue;

        BidderQueue:close();
        Auction.Queue = Saved.Queue;
        Auction.QueuedItemAutoBids = Saved.QueuedItemAutoBids;
        BidderQueue.deletedIdentifiers = Saved.deletedIdentifiers;

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ MULTI-AUCTION TEST HARNESS

Opens the real multi-auction bid window (Interface/GDKP/MultiAuction/Client.lua) with items from your bags, as the
auctioneer or as a raider, next to a panel that simulates bids, adds items and runs out the clock. Bids, closing,
awarding and disenchanting stay on your client: nothing is sent, awarded or stored. Closing restores the real
multi-auction.

/run Gargul.Test:themeMultiAuction()
/run Gargul.Test:themeMultiAuctionClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_IDS = { 19364, 19019, 17076, 18814, 19137, 16922, 19347, 21126, 18832, };
    local TICKER = "MultiAuctionHarnessTicker";
    local RAIDERS = { "Thrall", "Jaina", "Anduin", "Sylvanas", "Valeera", "Chromie", };
    local AUCTIONEER_STUBS = { "closeAuction", "finish", "terminate", "disenchant", "broadcastChanges", "scheduleUpdater", "syncNewItems", };
    local CLIENT_STUBS = { "bid", "autobid", "stopAutobid", };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    ---@return string
    local function raider()
        return strlower(("%s-%s"):format(RAIDERS[math.random(1, #RAIDERS)], GL.User.realm));
    end

    ---@return string
    local function me()
        return strlower(GL.User.fqn);
    end

    ---@param force? boolean
    ---@return nil
    local function refresh(force)
        GL.Interface.GDKP.MultiAuction.Client:refresh(force);
    end

    ---@return table
    local function auctions()
        return GL.GDKP.MultiAuction.Client.AuctionDetails.Auctions;
    end

    ---@param Auction table
    ---@param player string
    ---@param amount number
    ---@return nil
    local function setBid(Auction, player, amount)
        Auction.BidsPerPlayer = Auction.BidsPerPlayer or {};
        Auction.BidsPerPlayer[player] = amount;
        Auction.CurrentBid = { player = player, amount = amount, };
    end

    --- A raider bids the minimum, our auto bid answers when it's high enough
    ---
    ---@param Auction table
    ---@return nil
    local function raiderBids(Auction)
        local Client = GL.GDKP.MultiAuction.Client;
        local wasMine = Auction.CurrentBid and Auction.CurrentBid.player == me();

        setBid(Auction, raider(), Client:minimumBidForAuction(Auction.auctionID));

        local maximum = State.AutoBids[Auction.auctionID];
        local counter = Client:minimumBidForAuction(Auction.auctionID);

        if (maximum and counter <= maximum) then
            setBid(Auction, me(), counter);
        elseif (wasMine) then
            State.AutoBids[Auction.auctionID] = nil;
            Client:outbidNotification();
        end
    end

    ---@param link string
    ---@param duration number
    ---@return table
    local function addAuction(link, duration)
        State.lastID = State.lastID + 1;

        local Auction = {
            auctionID = State.lastID,
            itemID = GL:getItemIDFromLink(link),
            link = link,
            minimum = 500 * math.random(1, 6),
            increment = 100,
            endsAt = GetServerTime() + duration,
        };
        auctions()[State.lastID] = Auction;

        return Auction;
    end

    ---@param asAuctioneer boolean
    ---@param count number
    ---@return nil
    local function restart(asAuctioneer, count)
        local Interface = GL.Interface.GDKP.MultiAuction.Client;

        State.asAuctioneer = asAuctioneer;
        State.count = count;
        State.lastID = 0;
        State.AutoBids = {};
        GL.GDKP.MultiAuction.Client.AuctionDetails = {
            initiator = asAuctioneer and GL.User.fqn or ("%s-%s"):format(RAIDERS[1], GL.User.realm),
            antiSnipe = 10,
            bth = GL.User:bth(),
            precision = 0,
            Auctions = {},
        };

        for index = 1, count do
            local duration = State.minimumSeconds and State.minimumSeconds + math.random(0, 120) or math.random(45, 400);
            local Auction = addAuction(State.Links[(index - 1) % #State.Links + 1], duration);

            if (math.random() < .4) then
                setBid(Auction, raider(), Auction.minimum + 100 * math.random(0, 5));
            end
        end

        Interface:clear();
        Interface:resetView();
        Interface:open();
    end

    ---@return nil
    local function tick()
        local now = GetServerTime();
        local Running = {};

        for _, Auction in pairs(auctions()) do
            if (Auction.endsAt > 0 and Auction.endsAt <= now) then
                Auction.endsAt = 0;
            elseif (Auction.endsAt > 0) then
                table.insert(Running, Auction);
            end
        end

        if (State.liveBids and Running[1] and math.random() < .5) then
            raiderBids(Running[math.random(1, #Running)]);
        end

        refresh();
    end

    --- Bids, closing and awarding happen right here instead of over comms, in the award history or the ledger
    ---
    ---@return nil
    local function stub()
        local Auctioneer = GL.GDKP.MultiAuction.Auctioneer;
        local Client = GL.GDKP.MultiAuction.Client;

        State.Functions = { Auctioneer = {}, Client = {}, };
        for _, name in ipairs(AUCTIONEER_STUBS) do
            State.Functions.Auctioneer[name] = rawget(Auctioneer, name);
        end
        for _, name in ipairs(CLIENT_STUBS) do
            State.Functions.Client[name] = rawget(Client, name);
        end

        Auctioneer.closeAuction = function (Self, auctionID)
            if (not Self:auctionIsFinalized(auctionID)) then
                auctions()[auctionID].endsAt = 0;
            end
        end;
        Auctioneer.finish = function (Self)
            for auctionID in pairs(auctions()) do
                Self:closeAuction(auctionID);
            end
            refresh();
        end;
        Auctioneer.terminate = function (Self)
            for auctionID in pairs(auctions()) do
                Self:clearBid(auctionID);
                Self:closeAuction(auctionID);
            end
            refresh();
        end;
        Auctioneer.disenchant = function (Self)
            for auctionID, Auction in pairs(auctions()) do
                if (Auction.endsAt == 0 and not Auction.CurrentBid) then
                    Self:deleteAuction(auctionID);
                end
            end
            refresh();
        end;
        Auctioneer.broadcastChanges = function () end;
        Auctioneer.scheduleUpdater = function () end;
        Auctioneer.syncNewItems = function ()
            refresh(true);
        end;

        Client.bid = function (Self, auctionID, amount, onConfirm)
            local Auction = auctions()[auctionID];

            if (amount ~= -1 and Auction and Auction.endsAt > 0 and Self:isBidValidForAuction(auctionID, amount)) then
                setBid(Auction, me(), tonumber(amount));
            end

            if (onConfirm) then
                onConfirm(true);
            end
            refresh();
        end;
        Client.stopAutobid = function (Self, auctionID, onConfirm)
            State.AutoBids[auctionID] = nil;
            Self:bid(auctionID, -1, onConfirm);
        end;
        Client.autobid = function (Self, auctionID, amount, onConfirm)
            local Auction = auctions()[auctionID];
            State.AutoBids[auctionID] = tonumber(amount);

            if (Auction and not (Auction.CurrentBid and Auction.CurrentBid.player == me())) then
                local minimum = Self:minimumBidForAuction(auctionID);

                if (minimum <= State.AutoBids[auctionID]) then
                    setBid(Auction, me(), minimum);
                end
            end

            if (onConfirm) then
                onConfirm(true);
            end
            refresh();
        end;
    end

    ---@param Functions table The originals stub() kept
    ---@return nil
    local function unstub(Functions)
        local Auctioneer = GL.GDKP.MultiAuction.Auctioneer;
        local Client = GL.GDKP.MultiAuction.Client;

        for name, Function in pairs(Functions.Auctioneer) do
            Auctioneer[name] = Function;
        end
        for name, Function in pairs(Functions.Client) do
            Client[name] = Function;
        end
    end

    --[[ CONTROLS ]]

    ---@return table
    local function buildHarness()
        local Window = UI.Window("MultiAuctionTestHarness"):title("Multi-auction test"):width(210);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeMultiAuctionClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                Window:refreshLabels();
            end);
        end

        button("Restart as auctioneer", function ()
            restart(true, 40);
        end);
        button("Restart as raider", function ()
            restart(false, 40);
        end);
        button("Restart with 300 items", function ()
            restart(State.asAuctioneer, 300);
        end);
        local LiveBids = button("", function ()
            State.liveBids = not State.liveBids;
        end);
        button("Outbid me", function ()
            for _, Auction in pairs(auctions()) do
                if (Auction.endsAt > 0 and Auction.CurrentBid and Auction.CurrentBid.player == me()) then
                    raiderBids(Auction);
                    refresh();

                    return;
                end
            end

            GL:message("You're not the top bidder anywhere, bid on something first");
        end);
        button("Add an item", function ()
            if (not State.asAuctioneer) then
                GL:message("Only the auctioneer adds items, restart as auctioneer first");
                return;
            end

            GL.Interface.GDKP.MultiAuction.AddItem:open(State.Links[math.random(1, #State.Links)]);
        end);
        button("End 5 auctions now", function ()
            local ended = 0;

            for _, Auction in pairs(auctions()) do
                if (ended < 5 and Auction.endsAt > 0) then
                    Auction.endsAt = 0;
                    ended = ended + 1;
                end
            end

            refresh();
        end);
        local Compact = button("", function ()
            local Window = GL.Interface.GDKP.MultiAuction.Client.Window;

            if (Window and Window:IsShown()) then
                Window:compact(not Window.isCompact);
            end
        end);

        function Window:refreshLabels()
            local BidWindow = GL.Interface.GDKP.MultiAuction.Client.Window;

            LiveBids:text(("Live bids: %s"):format(State and State.liveBids and "on" or "off"));
            Compact:text(("Compact: %s"):format(BidWindow and BidWindow.isCompact and "on" or "off"));
        end

        return Window;
    end

    --- Open the real bid window with items from your bags (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeMultiAuction()
    ---@param minimumSeconds? number No auction ends sooner than this
    ---@return nil
    function Test:themeMultiAuction(minimumSeconds)
        self:themeMultiAuctionClose();

        local Client = GL.GDKP.MultiAuction.Client;
        if (not GL:empty(GL:tableGet(Client, "AuctionDetails.Auctions"))
            and GL.GDKP.MultiAuction.Auctioneer:hasRunningAuctions()
        ) then
            GL:warning("A real multi-auction is running, wait for it to finish first");
            return;
        end

        local Auctioneer = GL.GDKP.MultiAuction.Auctioneer;
        State = {
            Links = {},
            liveBids = false,
            minimumSeconds = minimumSeconds,
            AuctionDetails = Client.AuctionDetails,
            IDsToAnnounce = Auctioneer.IDsToAnnounce,
            IDsChangedSinceLastSync = Auctioneer.IDsChangedSinceLastSync,
            LastBidAt = Auctioneer.LastBidAt,
        };
        Auctioneer.IDsToAnnounce = {};
        Auctioneer.IDsChangedSinceLastSync = {};
        Auctioneer.LastBidAt = {};
        stub();

        local ItemIDs = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        local loaded = 0;

        for index, itemID in ipairs(ItemIDs) do
            GL:onItemLoadDo(itemID, function (Details)
                if (not State) then
                    return;
                end

                State.Links[index] = Details and Details.link or false;
                loaded = loaded + 1;

                if (loaded < #ItemIDs) then
                    return;
                end

                local Links = {};
                for i = 1, #ItemIDs do
                    if (State.Links[i]) then
                        table.insert(Links, State.Links[i]);
                    end
                end
                State.Links = Links;

                if (not Links[1]) then
                    GL:warning("No items found to auction");
                    Test:themeMultiAuctionClose();
                    return;
                end

                restart(true, 40);
                GL:interval(1, TICKER, tick);

                local Interface = GL.Interface.GDKP.MultiAuction.Client;
                Harness = Harness or buildHarness();
                Harness:refreshLabels();
                Harness:Show();
                Test:linkHarness(Harness, Interface.Window);
                UI:flush();
            end);
        end
    end

    ---@test /run Gargul.Test:themeMultiAuctionClose()
    ---@return nil
    function Test:themeMultiAuctionClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        GL:cancelTimer(TICKER);

        local Interface = GL.Interface.GDKP.MultiAuction;
        local Auctioneer = GL.GDKP.MultiAuction.Auctioneer;

        -- The real details go back first, closing with the fake ones running would tell the group
        unstub(Saved.Functions);
        GL.GDKP.MultiAuction.Client.AuctionDetails = Saved.AuctionDetails;
        Auctioneer.IDsToAnnounce = Saved.IDsToAnnounce;
        Auctioneer.IDsChangedSinceLastSync = Saved.IDsChangedSinceLastSync;
        Auctioneer.LastBidAt = Saved.LastBidAt;

        Interface.AddItem:close();
        Interface.Client:close();
        Interface.Client:clear();

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ MULTI-AUCTION SETUP TEST HARNESS

Opens the real multi-auction setup (/gl ma, Interface/GDKP/MultiAuction/Auctioneer.lua) for a fake session, filled
from your bags like it normally is, next to a panel that adds lots of items and plays the broadcast progress.
Starting only prints what would have been auctioned: nothing is sent or stored.

/run Gargul.Test:themeMultiAuctionSetup()
/run Gargul.Test:themeMultiAuctionSetupClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_IDS = { 19364, 19019, 17076, 18814, 19137, 16922, 19347, 21126, 18832, };
    local BROADCAST_TICKER = "MultiAuctionSetupHarnessBroadcast";

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    ---@return nil
    local function restart()
        GL.Interface.GDKP.MultiAuction.Auctioneer:show({
            title = "Test session",
            createdAt = GetServerTime(),
            CreatedBy = {
                name = GL.User.name,
                realm = GL.User.realm,
                class = GL.User.class,
            },
        });
    end

    ---@param count number
    ---@return nil
    local function addItems(count)
        local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;

        for _ = 1, count do
            Setup:addItemByLink(State.Links[math.random(1, #State.Links)], math.random() < .5);
        end
    end

    ---@return nil
    local function broadcast()
        local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;
        local percentage = 0;

        Setup:broadcastProgress(0);
        GL:interval(.1, BROADCAST_TICKER, function ()
            percentage = percentage + math.random(1, 6);

            if (percentage >= 100) then
                GL:cancelTimer(BROADCAST_TICKER);
                Setup:broadcastFinished();

                return;
            end

            Setup:broadcastProgress(percentage);
        end);
    end

    --[[ CONTROLS ]]

    ---@return table
    local function buildHarness()
        local Window = UI.Window("MultiAuctionSetupTestHarness"):title("Multi-auction setup test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeMultiAuctionSetupClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Add 10 items", function ()
            addItems(10);
        end);
        button("Add 300 items", function ()
            addItems(300);
        end);
        button("Fill from inventory", function ()
            GL.Interface.GDKP.MultiAuction.FillFromInventory:open();
        end);
        button("Play broadcast progress", broadcast);
        button("Restart", restart);

        return Window;
    end

    --- Open the real multi-auction setup for a fake session (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeMultiAuctionSetup()
    ---@return nil
    function Test:themeMultiAuctionSetup()
        self:themeMultiAuctionSetupClose();

        local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;
        State = {
            Links = {},
            start = rawget(Setup, "start"),
        };

        Setup.start = function (Self)
            local Items = Self:selectedItems();
            local duration, antiSnipe = Self:timing();

            if (duration) then
                GL:message(("Would start %d item(s) for %ss with %ss anti snipe"):format(#Items, duration, antiSnipe));
                Self:clearItems();
            end
        end;

        local ItemIDs = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        local loaded = 0;

        for index, itemID in ipairs(ItemIDs) do
            GL:onItemLoadDo(itemID, function (Details)
                if (not State) then
                    return;
                end

                State.Links[index] = Details and Details.link or false;
                loaded = loaded + 1;

                if (loaded < #ItemIDs) then
                    return;
                end

                local Links = {};
                for i = 1, #ItemIDs do
                    if (State.Links[i]) then
                        table.insert(Links, State.Links[i]);
                    end
                end
                State.Links = Links;

                if (not Links[1]) then
                    GL:warning("No items found to add");
                    Test:themeMultiAuctionSetupClose();
                    return;
                end

                restart();

                Harness = Harness or buildHarness();
                Harness:Show();
                Test:linkHarness(Harness, Setup.Window);
                UI:flush();
            end);
        end
    end

    ---@test /run Gargul.Test:themeMultiAuctionSetupClose()
    ---@return nil
    function Test:themeMultiAuctionSetupClose()
        if (not State) then
            return;
        end

        local Saved = State;
        State = nil;

        local Setup = GL.Interface.GDKP.MultiAuction.Auctioneer;
        GL:cancelTimer(BROADCAST_TICKER);
        Setup:close();
        Setup:clearItems();
        Setup.start = Saved.start;

        if (Setup.BroadcastWindow) then
            Setup.BroadcastWindow:Hide();
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ VERSION CHECK TEST HARNESS

Opens the real group version check (Interface/GroupVersionCheck.lua) with a fake raid of 25 that answers over a few
seconds: up-to-date, outdated, no Gargul, offline and ignored players. Nobody is whispered, Report posts to group chat.

/run Gargul.Test:themeVersionCheck()
/run Gargul.Test:themeVersionCheckClose()
]]
do
    local UI = GL.UI; ---@type UI

    local RAID = {
        { "Thrall", "SHAMAN", }, { "Jaina", "MAGE", }, { "Anduin", "PRIEST", }, { "Sylvanas", "HUNTER", },
        { "Valeera", "ROGUE", }, { "Varian", "WARRIOR", }, { "Uther", "PALADIN", }, { "Guldan", "WARLOCK", },
        { "Malfurion", "DRUID", }, { "Arthas", "DEATHKNIGHT", }, { "Chen", "MONK", }, { "Illidan", "DEMONHUNTER", },
        { "Wrathion", "EVOKER", }, { "Tyrande", "PRIEST", }, { "Rexxar", "HUNTER", }, { "Garrosh", "WARRIOR", },
        { "Khadgar", "MAGE", }, { "Liadrin", "PALADIN", }, { "Shaw", "ROGUE", }, { "Drekthar", "SHAMAN", },
        { "Hamuul", "DRUID", }, { "Darion", "DEATHKNIGHT", }, { "Wilfred", "WARLOCK", }, { "Taran", "MONK", },
        { "Kalecgos", "EVOKER", },
    };

    ---@type table|nil Timer identifiers of the fake answers, nil while it's closed
    local Timers;

    ---@type table|nil
    local Harness;

    ---@return nil
    local function restart()
        local Check = GL.Interface.GroupVersionCheck;

        GL:cancelTimer(Timers or {});
        Timers = {};

        Check:open({
            {
                text = Gargul_L["Cancel"],
                onClick = function ()
                    Test:themeVersionCheckClose();
                end,
            },
            {
                text = Gargul_L["Start"],
                primary = true,
                onClick = function (Results)
                    GL:message(("Start clicked, %d player(s) without Gargul"):format(#Results.Unresponsive));
                end,
            },
        });

        -- The real check only asked us, the fake raid replaces it
        GL:cancelTimer(Check.Timers);
        Check.Results = { Ignored = {}, UpToDate = {}, Outdated = {}, Unresponsive = {}, Offline = {}, };
        Check.Players = {};

        for index, Details in ipairs(RAID) do
            local Player = {
                fqn = ("%s-%s"):format(Details[1], GL.User.realm),
                name = Details[1],
                class = Details[2],
                isLeader = index == 1,
                isML = index <= 2,
                hasAssist = index > 1 and index <= 4,
            };
            table.insert(Check.Players, Player);

            local roll = math.random();
            if (roll < .1) then
                Check:result(Player, "offline");
            elseif (roll < .14) then
                Check:result(Player, "ignored");
            else
                local timerID = "VersionCheckHarness." .. index;
                Player.status = "checking";
                table.insert(Timers, timerID);

                GL:after(.3 + math.random() * 4, timerID, function ()
                    local answer = math.random();

                    if (answer < .7) then
                        Check:result(Player, "upToDate", GL.version);
                    elseif (answer < .85) then
                        Check:result(Player, "outdated", "7.0.0");
                    else
                        Check:result(Player, "noResponse");
                    end

                    Check:queueRender();
                end);
            end
        end

        table.sort(Check.Players, function (a, b)
            return a.name < b.name;
        end);
        Check:render();
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("VersionCheckTestHarness"):title("Version check test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeVersionCheckClose();
        end);

        UI.Button(Window.Body):text("Ask again"):onClick(restart);

        return Window;
    end

    --- Open the real version check with a fake raid (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeVersionCheck()
    ---@return nil
    function Test:themeVersionCheck()
        self:themeVersionCheckClose();
        restart();

        Harness = Harness or buildHarness();
        Harness:Show();
        Test:linkHarness(Harness, GL.Interface.GroupVersionCheck.Window);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeVersionCheckClose()
    ---@return nil
    function Test:themeVersionCheckClose()
        if (not Timers) then
            return;
        end

        GL:cancelTimer(Timers);
        Timers = nil;
        GL.Interface.GroupVersionCheck:close();

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ TRADE TIMERS TEST HARNESS

Opens the real loot trade timers window (Interface/TradeTime/Overview.lua) with fake items in every state:
hard and soft reserved, prio and wish listed, raid BoE, awarded, disenchanted and almost expired. The panel next
to it adds, expires and removes items. Closing restores the real trade timers.

/run Gargul.Test:themeTradeTimers()
/run Gargul.Test:themeTradeTimersClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_IDS = { 19019, 19364, 17076, 18814, 19137, 16922, 19347, 21126, 18832, 19348, };

    -- Seconds left, flags and whether it's a raid BoE
    local FAKE_ITEMS = {
        { 25, { hardReserved = true, }, },
        { 600, { softReserved = true, }, },
        { 1500, { prioritized = true, }, },
        { 2400, { wishListed = true, }, },
        { 4000, {}, true, },
        { 5200, { awarded = true, }, },
        { 6100, { disenchanted = true, }, },
    };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    ---@param seconds number
    ---@param Flags table
    ---@param isBoE? boolean
    ---@return nil
    local function addItem(seconds, Flags, isBoE)
        State.count = State.count + 1;

        local Item = State.Loaded[(State.count - 1) % #State.Loaded + 1];
        local itemGUID = "Preview-" .. State.count;

        State.Items[itemGUID] = {
            itemGUID = itemGUID,
            itemID = Item.id,
            itemLink = Item.link,
            itemIcon = Item.icon,
            isBoE = isBoE == true,
            secondsRemaining = seconds,
            measuredAt = GetServerTime(),
        };
        State.Flags[itemGUID] = Flags;
    end

    ---@return nil
    local function addRandomItem()
        local Fake = FAKE_ITEMS[math.random(1, #FAKE_ITEMS)];

        addItem(math.random(60, 7000), Fake[2], Fake[3]);
    end

    ---@return nil
    local function forgetHiddenItems()
        local Overview = GL.Interface.TradeTime.Overview;

        for itemGUID in pairs(Overview.HiddenItems) do
            if (strfind(itemGUID, "^Preview%-")) then
                Overview.HiddenItems[itemGUID] = nil;
            end
        end
    end

    ---@return nil
    local function restart()
        State.Items, State.Flags, State.count = {}, {}, 0;
        forgetHiddenItems();

        for _, Fake in ipairs(FAKE_ITEMS) do
            addItem(Fake[1], Fake[2], Fake[3]);
        end

        GL.Interface.TradeTime.Overview:refreshNow();
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("TradeTimersTestHarness"):title("Trade timers test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeTradeTimersClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                GL.Interface.TradeTime.Overview:refresh();
            end);
        end

        button("Add an item", addRandomItem);
        button("Add 5 items (scroll)", function ()
            for _ = 1, 5 do
                addRandomItem();
            end
        end);
        button("Expire the first item", function ()
            local Overview = GL.Interface.TradeTime.Overview;
            local First = Overview.Items[1];

            if (First) then
                First.Details.secondsRemaining = 3;
                First.Details.measuredAt = GetServerTime();
            end
        end);
        button("Show hidden items", forgetHiddenItems);
        button("Remove all items", function ()
            State.Items, State.Flags = {}, {};
        end);
        button("Restart", restart);

        return Window;
    end

    --- Open the real trade timers window with fake items (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeTradeTimers()
    ---@return nil
    function Test:themeTradeTimers()
        self:themeTradeTimersClose();

        local Overview = GL.Interface.TradeTime.Overview;
        State = {
            getState = rawget(GL.TradeTime, "getState"),
            barsEnabled = rawget(Overview, "barsEnabled"),
            itemFlags = rawget(Overview, "itemFlags"),
        };

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);

        GL:onItemLoadDo(ITEM_IDS, function (Loaded)
            if (not State or not Loaded or not Loaded[1]) then
                return;
            end

            State.Loaded = Loaded;
            GL.TradeTime.getState = function ()
                return State.Items;
            end;
            Overview.barsEnabled = function ()
                return true;
            end;
            Overview.itemFlags = function (_, Details)
                return State.Flags[Details.itemGUID] or {};
            end;

            restart();

            Harness = Harness or buildHarness();
            Test:linkHarness(Harness, Overview.Window);
            Harness:Show();
            UI:flush();
        end);
    end

    ---@test /run Gargul.Test:themeTradeTimersClose()
    ---@return nil
    function Test:themeTradeTimersClose()
        if (not State) then
            return;
        end

        local Saved = State;
        State = nil;

        local Overview = GL.Interface.TradeTime.Overview;
        GL.TradeTime.getState = Saved.getState;
        Overview.barsEnabled = Saved.barsEnabled;
        Overview.itemFlags = Saved.itemFlags;
        forgetHiddenItems();

        if (Harness) then
            Harness:Hide();
        end

        Overview:close();
        Overview:refresh();
        Test:themeRestore();
    end
end

--[[ AWARD TEST HARNESS

Opens the real award window (Interface/Award/Award.lua) with a simulated group, so the player grid has players to show.
Picking a player opens the real award dialog. Nothing is really awarded, announced or deducted: confirming only prints
what would have happened. The panel next to the window changes the item and the group size, closing restores everything.

/run Gargul.Test:themeAward()
/run Gargul.Test:themeAwardClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_IDS = { 19019, 19364, 17076, 18814, 19137, };
    local GROUP_SIZES = { 5, 10, 25, 40, };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    --- Replace a method until the harness closes
    ---
    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    ---@return nil
    local function showItem()
        local Details = State.Loaded[State.itemIndex];

        GL.Interface.Award.Award:draw(Details.link);
        UI:flush();
    end

    ---@return nil
    local function simulate()
        Test:simulateGroup(GROUP_SIZES[State.sizeIndex]);
        GL.Interface.Award.Award:populatePlayers();
    end

    ---@return nil
    local function installStubs()
        local Award = GL.Interface.Award.Award;

        stub(GL.AwardedLoot, "addWinner", function (_, Details)
            GL:success(("Award preview: %s would go to %s%s"):format(
                Details.itemLink,
                Details.winner,
                Details.isOS and " (OS)" or ""
            ));
        end);
        stub(GL.PlusOnes, "addPlusOnes", function (_, winner)
            GL:success(("Award preview: %s would get a +1"):format(tostring(winner)));
        end);
        stub(GL.BoostedRolls, "payForAward", function (_, winner, cost)
            GL:success(("Award preview: %s would pay %s boosted roll points"):format(tostring(winner), tostring(cost)));

            return GL.BoostedRolls:toPoints(cost);
        end);
        -- Everyone has a bonus on the item, so the award dialog asks to use it up
        stub(GL.BoostedRolls, "enabled", function () return true; end);
        stub(GL.BoostedRolls, "itemBonusOnWin", function () return 20; end);
        stub(GL.BoostedRolls, "consumeOnWin", function (_, winner, _, usesItemBonus)
            if (usesItemBonus) then
                GL:success(("Award preview: %s's item bonus would be used up"):format(tostring(winner)));
            end

            return {};
        end);
        stub(GL.GDKP.Auction, "create", function (_, itemLink, price, winner)
            GL:success(("Award preview: %s would be sold to %s for %sg"):format(itemLink, tostring(winner), tostring(price)));
        end);
        stub(GL.PackMule, "disenchant", function (_, itemLink, _, callback)
            GL:success(("Award preview: %s would be disenchanted"):format(tostring(itemLink)));

            if (type(callback) == "function") then
                callback(true);
            end
        end);
        -- Dry runs ("pretend") still go through, other code checks what they return
        local sendChatMessage = GL.sendChatMessage;
        stub(GL, "sendChatMessage", function (Self, message, chatType, language, channel, stw, pretend)
            if (pretend) then
                return sendChatMessage(Self, message, chatType, language, channel, stw, pretend);
            end
        end);

        -- A random group member is top prio, so the highlight shows
        stub(Award, "topPrioForItem", function ()
            local Members = GL.User:groupMembers();

            return Members[math.random(1, #Members)].name;
        end);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("AwardTestHarness"):title("Award window test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeAwardClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Open window", showItem);
        button("Next item", function ()
            State.itemIndex = State.itemIndex % #State.Loaded + 1;
            showItem();
        end);
        button("Clear item", function ()
            GL.Interface.Award.Award:draw();
            GL.Interface.Award.Award:reset();
        end);

        local Size = button("", function ()
            State.sizeIndex = State.sizeIndex % #GROUP_SIZES + 1;
            simulate();
            Window:refreshLabels();
        end);
        button("New top prio", function ()
            GL.Interface.Award.Award:populatePlayers();
        end);
        button("Re-simulate group", simulate);

        function Window:refreshLabels()
            Size:text(("Group size: %d"):format(GROUP_SIZES[State.sizeIndex]));
        end

        return Window;
    end

    --- Open the real award window with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeAward()
    ---@return nil
    function Test:themeAward()
        self:themeAwardClose();

        State = { Stubs = {}, itemIndex = 1, sizeIndex = 3, startedSimulation = not groupMembersOverridden, };

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);

        GL:onItemLoadDo(ITEM_IDS, function (Loaded)
            if (not State or not Loaded or not Loaded[1]) then
                return;
            end

            State.Loaded = Loaded;
            installStubs();

            if (State.startedSimulation) then
                self:simulateGroup(GROUP_SIZES[State.sizeIndex]);
            end

            showItem();

            Harness = Harness or buildHarness();
            Harness:refreshLabels();
            Test:linkHarness(Harness, GL.Interface.Award.Award.Window);
            Harness:Show();
            UI:flush();
        end);
    end

    ---@test /run Gargul.Test:themeAwardClose()
    ---@return nil
    function Test:themeAwardClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        for _, Stub in ipairs(Saved.Stubs) do
            Stub.Owner[Stub.key] = Stub.original;
        end

        local Award = GL.Interface.Award.Award;
        if (Award.Window) then
            Award:reset();
            Award:close();
        end

        GL.Interface.Dialogs.AwardDialog:close();

        if (Saved.startedSimulation) then
            self:stopGroupSimulation();
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ ROLL OFF TEST HARNESS

Opens the real roll off window (/gl ro, Classes/MasterLooterUI.lua) with an item from your bags and fake rolls, next to a
panel that adds rolls, turns loot council votes on, pretends a roll is running, shows the reopen button and the "new roll"
reminder. Nothing is announced, awarded or shared: Start, Stop, Award, Disenchant and Share only print what would have
happened. Closing clears the window and restores everything the harness touched (current roll off, stubs, fake gear).

/run Gargul.Test:themeRollOff()
/run Gargul.Test:themeRollOffClose()
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_ID = 19364;
    local ROLL_TYPES = { { "MS", 1, 100, 1, }, { "OS", 1, 99, 5, }, { "TMB", 1, 100, 3, }, { "+1", 1, 98, 4, }, };
    local GEAR_IDS = { 19019, 17182, 19351, 18816, 19346, 17075, };
    local FAKE_PLAYERS = {
        { "Brakkus", "WARRIOR", }, { "Gorrak", "HUNTER", }, { "Rineblade", "DEATHKNIGHT", }, { "Ironvow", "PALADIN", },
        { "Velyssa", "PRIEST", }, { "Kaelith", "MAGE", }, { "Mirelle", "DRUID", }, { "Thornax", "ROGUE", },
        { "Zulmara", "SHAMAN", }, { "Dreadmaw", "WARLOCK", }, { "Sunshard", "MONK", }, { "Vexilia-Stormcrowned", "DEMONHUNTER", },
    };
    local SOFTRES_NOTES = { "", "BiS for my offspec", "Last piece of my set", };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    --- Replace a method until the harness closes
    ---
    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    ---@param playerName string
    ---@return string
    local function fakeKey(playerName)
        return strlower((strsplit("-", playerName)));
    end

    ---@param Player table { name, class }
    ---@return nil
    local function addRoll(Player)
        local Type = ROLL_TYPES[math.random(1, #ROLL_TYPES)];
        local player = strfind(Player[1], "-", 1, true) and Player[1] or Player[1] .. "-Preview";

        table.insert(GL.RollOff.CurrentRollOff.Rolls, {
            player = player,
            class = Player[2],
            amount = math.random(Type[2], Type[3]),
            classification = Type[1],
            priority = Type[4],
            time = GetServerTime(),
        });

        if (State.GearKeys[player]) then
            return;
        end

        State.GearKeys[player] = true;
        State.Reserved[fakeKey(player)] = math.random(1, 3) == 1 and SOFTRES_NOTES[math.random(1, #SOFTRES_NOTES)] or nil;

        if (math.random(1, 4) == 1) then
            return;
        end

        local Gear = {};
        for _, slot in ipairs({ 1, 3, 5, 16, 17, }) do
            if (slot >= 16 or math.random(1, 2) == 1) then
                Gear[slot] = "item:" .. GEAR_IDS[math.random(1, #GEAR_IDS)];
            end
        end

        GL.RollOff.EquippedGearByPlayer[player] = Gear;
        GL.RollOff.GearWasInspectedByPlayer[player] = math.random(1, 3) == 1 or nil;
    end

    --- A roll from the next player who didn't roll yet, once everyone did players roll again ("[2] Name")
    ---
    ---@return nil
    local function addRandomRoll()
        local index = #GL.RollOff.CurrentRollOff.Rolls + 1;

        addRoll(FAKE_PLAYERS[index] or FAKE_PLAYERS[math.random(1, #FAKE_PLAYERS)]);

        if (State.council) then
            local Roll = GL.RollOff.CurrentRollOff.Rolls[index];
            State.Votes[Roll.player] = State.Votes[Roll.player] or math.random(0, 3);
        end
    end

    ---@return nil
    local function refresh()
        GL.RollOff:refreshRollsTable();
        GL.MasterLooterUI:refreshReopenButton();
    end

    ---@return nil
    local function installStubs()
        local preview = function (message, ...)
            GL:success(("Roll off preview: " .. message):format(...));
        end;

        stub(GL.RollOff, "announceStart", function (_, itemLink, time)
            preview("a %ss roll for %s would start", tostring(time), tostring(itemLink));

            return false;
        end);
        stub(GL.RollOff, "announceStop", function ()
            preview("the roll would stop");
        end);
        stub(GL.RollOff, "award", function (_, roller, itemLink, _, identicalRollDetected)
            preview("%s would go to %s%s", tostring(itemLink), tostring(roller), identicalRollDetected and " (identical roll detected)" or "");
        end);
        stub(GL.RollOff, "shareEquippedGear", function ()
            preview("your worn gear would be shared");
        end);
        stub(GL.PackMule, "disenchant", function (_, itemLink)
            preview("%s would be disenchanted", tostring(itemLink));
        end);

        -- Loot council votes and soft-reserve notes for the fake players
        stub(GL.LootCouncil, "active", function ()
            return State.council;
        end);
        stub(GL.LootCouncil, "enabled", function ()
            return State.council;
        end);
        stub(GL.LootCouncil, "sortByVotes", function ()
            return false;
        end);
        stub(GL.LootCouncil, "votesFor", function (_, player)
            return State.council and State.Votes[player] or 0;
        end);
        stub(GL.LootCouncil, "votersFor", function (_, player)
            local Voters = {};
            for i = 1, State.council and State.Votes[player] or 0 do
                table.insert(Voters, FAKE_PLAYERS[i][1]);
            end

            return Voters;
        end);

        local SoftRes = GL.SoftRes;
        local isReserved, reserves, details = SoftRes.itemIDIsReservedByPlayer, SoftRes.playerReservesOnItem, SoftRes.getDetailsForPlayer;
        stub(SoftRes, "itemIDIsReservedByPlayer", function (Self, itemID, playerName)
            return State.Reserved[fakeKey(playerName)] ~= nil or isReserved(Self, itemID, playerName);
        end);
        stub(SoftRes, "playerReservesOnItem", function (Self, idOrLink, playerName)
            return State.Reserved[fakeKey(playerName)] and 1 or reserves(Self, idOrLink, playerName);
        end);
        stub(SoftRes, "getDetailsForPlayer", function (Self, name)
            local note = State.Reserved[fakeKey(name)];

            return note and { note = note, } or details(Self, name);
        end);
    end

    ---@return nil
    local function restart()
        local MasterLooterUI = GL.MasterLooterUI;

        State.council, State.running, State.Votes = false, false, {};
        GL.RollOff.inProgress = false;
        GL.RollOff.CurrentRollOff.Rolls = {};

        MasterLooterUI:draw();
        MasterLooterUI:reset();
        MasterLooterUI:passItemLink(GL.RollOff.CurrentRollOff.itemLink);

        for _ = 1, 5 do
            addRandomRoll();
        end

        refresh();
    end

    --[[ CONTROLS ]]

    ---@return table
    local function buildHarness()
        local Window = UI.Window("RollOffTestHarness"):title("Roll off window test"):width(200);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeRollOffClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                Window:refreshLabels();
            end);
        end

        button("Add a roll", function ()
            addRandomRoll();
            refresh();
        end);
        button("Add 8 rolls (scroll)", function ()
            for _ = 1, 8 do
                addRandomRoll();
            end
            refresh();
        end);
        button("Clear rolls", function ()
            GL.RollOff.CurrentRollOff.Rolls = {};
            refresh();
        end);
        local Council = button("", function ()
            State.council = not State.council;

            for _, Roll in ipairs(GL.RollOff.CurrentRollOff.Rolls) do
                State.Votes[Roll.player] = State.Votes[Roll.player] or math.random(0, 3);
            end

            GL.MasterLooterUI:updateCouncilChip();
            refresh();
        end);
        local Running = button("", function ()
            State.running = not State.running;
            GL.RollOff.inProgress = State.running;
            GL.MasterLooterUI:updateWidgets();
            refresh();
        end);
        button("Close window (reopen button)", function ()
            State.running = true;
            GL.RollOff.inProgress = true;
            GL.MasterLooterUI:close();
        end);
        button("New roll reminder", function ()
            local MasterLooterUI = GL.MasterLooterUI;

            MasterLooterUI:draw();
            MasterLooterUI:showReminder(MasterLooterUI:itemLink(), function ()
                GL:success("Roll off preview: the rolls would be cleared for the new item");
            end);
        end);
        button("Restart", restart);

        function Window:refreshLabels()
            Council:text(("Loot council: %s"):format(State.council and "on" or "off"));
            Running:text(("Roll running: %s"):format(State.running and "on" or "off"));
        end

        return Window;
    end

    --- Open the real roll off window with fake rolls (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeRollOff()
    ---@return nil
    function Test:themeRollOff()
        self:themeRollOffClose();

        if (GL.RollOff.inProgress) then
            GL:warning("A roll off is in progress, try again once it's done");
            return;
        end

        State = { Stubs = {}, GearKeys = {}, Reserved = {}, Votes = {}, };

        local itemID = Test:realItemIDs(1, { ITEM_ID, })[1];
        GL:onItemLoadDo(itemID, function (Details)
            if (not State or not Details) then
                return;
            end

            State.CurrentRollOff = GL.RollOff.CurrentRollOff;
            GL.RollOff.CurrentRollOff = {
                initiator = GL.User.id,
                itemID = itemID,
                itemName = Details.name,
                itemLink = Details.link,
                itemIcon = Details.icon,
                Rolls = {},
                note = "",
            };

            installStubs();
            restart();

            Harness = Harness or buildHarness();
            Harness:refreshLabels();
            Harness:Show();
            Test:linkHarness(Harness, GL.MasterLooterUI.Window);
            UI:flush();
        end);
    end

    ---@test /run Gargul.Test:themeRollOffClose()
    ---@return nil
    function Test:themeRollOffClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        for index = #Saved.Stubs, 1, -1 do
            local Stub = Saved.Stubs[index];
            Stub.Owner[Stub.key] = Stub.original;
        end

        -- Not running anymore before the window closes, otherwise closing it shows the reopen button
        GL.RollOff.inProgress = false;

        local MasterLooterUI = GL.MasterLooterUI;
        if (MasterLooterUI.Reminder) then
            MasterLooterUI.Reminder:Hide();
        end

        if (MasterLooterUI.Window) then
            MasterLooterUI:reset();
            MasterLooterUI:close();
        end
        MasterLooterUI:closeReopenMasterLooterUIButton();

        if (Saved.CurrentRollOff) then
            GL.RollOff.CurrentRollOff = Saved.CurrentRollOff;
        end

        for player in pairs(Saved.GearKeys) do
            GL.RollOff.EquippedGearByPlayer[player] = nil;
            GL.RollOff.GearWasInspectedByPlayer[player] = nil;
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ DIALOGS TEST HARNESS

Opens the real popup dialogs (Interface/Dialogs/) next to a panel with one button per kind: a plain
question, a question with Cancel, a question with an item link (hover it), a question with an input,
a link to copy, the player selector, the incoming +1 and boosted roll data confirmations, incoming shared
settings (your profile with a few fake changes) and the settings share progress. Nothing is applied when you answer.

/run Gargul.Test:themeDialogs()
/run Gargul.Test:themeDialogsClose()
]]
do
    local UI = GL.UI; ---@type UI
    local Dialogs = GL.Interface.Dialogs;

    local Harness;

    local LONG_QUESTION = "Are you sure you want to update your existing data with data from a very enthusiastic raid leader?\n\nYour latest update was on 2026-12-01 18:00, theirs on 2026-12-11 20:00.";

    ---@return table
    local function buildHarness()
        local Window = UI.Window("DialogsTestHarness"):title("Dialogs test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeDialogsClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Question", function ()
            Dialogs.PopupDialog:open({ question = "Do you want to continue?", });
        end);
        button("Question with cancel", function ()
            Dialogs.PopupDialog:open({ question = LONG_QUESTION, withCancel = true, });
        end);
        button("Question, no escape", function ()
            Dialogs.PopupDialog:open({ question = "Answer me!", closeOnEscape = false, });
        end);
        button("Question with item", function ()
            GL:onItemLoadDo(Test:realItemIDs(1)[1], function (Details)
                if (Details and Details.link) then
                    Dialogs.PopupDialog:open({ question = ("Hover the item: send %s to yourself?"):format(Details.link), });
                end
            end);
        end);
        button("Player selector", function ()
            GL.Interface.PlayerSelector:draw("Who is your disenchanter?", GL.User:groupMemberNames(), function (playerName)
                GL:success("Dialog test: picked " .. tostring(playerName));
                GL.Interface.PlayerSelector:close();
            end);
        end);
        button("Question with input", function ()
            Dialogs.ConfirmWithSingleInputDialog:open({
                question = "How much gold?",
                inputValue = "1000",
                focus = true,
                OnYes = function (value)
                    GL:success("Dialog test: yes with " .. tostring(value));
                end,
            });
        end);
        button("Link", function ()
            Dialogs.HyperlinkDialog:open({
                description = "Copy this link:",
                hyperlink = "https://github.com/papa-smurf/Gargul/wiki/This-is-a-fairly-long-link-to-see-how-it-behaves",
            });
        end);
        button("Incoming +1 data", function ()
            Dialogs.IncomingPlusOneDataDialog:open({
                question = LONG_QUESTION,
                sender = UnitName("player"),
            });
        end);
        button("Incoming boosted rolls", function ()
            Dialogs.IncomingBoostedRollDataDialog:open({
                question = LONG_QUESTION,
                sender = UnitName("player"),
            });
        end);
        button("Incoming settings", function ()
            local Data = GL.SettingsShare:collect();
            Data.soundChannel = Data.soundChannel == "Master" and "SFX" or "Master";
            GL:tableSet(Data, "MasterLooting.doCountdown", not GL.Settings:get("MasterLooting.doCountdown"));
            GL:tableSet(Data, "GDKP.SettingsPerItem", { ["19019"] = { minimum = 1000, }, ["19364"] = { minimum = 2000, }, ["18814"] = { minimum = 500, }, });
            GL:tableSet(Data, "PackMule.lootGold", not GL.Settings:get("PackMule.lootGold"));

            local Changes, count = GL.SettingsShare:changes(Data, "all");
            local answer = function (name)
                return function ()
                    GL:success("Dialog test: " .. name .. ", nothing was applied");
                end;
            end;

            GL.Interface.SettingsShare:ask({
                sender = GL.User.fqn,
                Changes = Changes,
                count = count,
                apply = answer("apply"),
                saveAsProfile = answer("save as new profile"),
                decline = answer("decline"),
            });
        end);
        button("Settings share progress", function ()
            local Progress = GL.Interface.SettingsShare;

            for step = 0, 10 do
                GL:after(step * .3, "DialogsTest.ShareProgress" .. step, function ()
                    if (step == 10) then
                        Progress:finished();
                    else
                        Progress:progress(step * 10);
                    end
                end);
            end
        end);
        button("Master looter window", function ()
            GL.Interface.MasterLooterDialog:close();
            GL.Interface.MasterLooterDialog:draw();
        end);

        return Window;
    end

    ---@test /run Gargul.Test:themeDialogs()
    ---@return nil
    function Test:themeDialogs()
        Harness = Harness or buildHarness();
        Harness:Show();
        UI:flush();
    end

    ---@test /run Gargul.Test:themeDialogsClose()
    ---@return nil
    function Test:themeDialogsClose()
        for _, Kind in pairs({ Dialogs.PopupDialog, Dialogs.ConfirmWithSingleInputDialog, Dialogs.HyperlinkDialog, Dialogs.IncomingPlusOneDataDialog, Dialogs.IncomingBoostedRollDataDialog, }) do
            for _, Window in ipairs(Kind.Windows or {}) do
                Window:Hide();
            end
        end

        local SettingsShare = GL.Interface.SettingsShare;
        for _, Window in ipairs(SettingsShare.Dialogs) do
            Window:Hide();
        end

        if (SettingsShare.ProgressWindow) then
            SettingsShare.ProgressWindow:Hide();
        end

        GL.Interface.MasterLooterDialog:close();
        GL.Interface.PlayerSelector:close();

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ ALERTS TEST HARNESS

A panel with a button per alert, each fires the real alert with fake data. Clicking an alert does what it
does for players: open a window or a link to copy.

/run Gargul.Test:themeAlerts()
/run Gargul.Test:themeAlertsClose()
]]
do
    local L = Gargul_L;
    local UI = GL.UI; ---@type UI

    local Harness;

    --- Run callback with an item that exists in this client
    ---
    ---@param callback function
    ---@return nil
    local function withItem(callback)
        GL:onItemLoadDo(Test:realItemIDs(1)[1], function (Details)
            if (Details and Details.link) then
                callback(Details);
            end
        end);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("AlertsTestHarness"):title("Alerts test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeAlertsClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("GDKP active", function ()
            GL.GDKP.Session:showActiveAlert("Molten Core GDKP");
        end);
        button("Outbid", function ()
            withItem(function (Details)
                GL.GDKP.Auction:showOutbidAlert(Details.link, { bid = 1500, Bidder = { name = "Brakkus", class = "WARRIOR", }, });
            end);
        end);
        button("Outbid (multi-auction)", function ()
            GL.GDKP.MultiAuction.Client:showOutbidAlert();
        end);
        button("No bids", function ()
            withItem(function (Details)
                GL.GDKP.Auctioneer:showNoBidsAlert(Details.link);
            end);
        end);
        button("Item of interest", function ()
            withItem(function (Details)
                GL.RollOff:showItemOfInterestAlert(Details.link, (L["You reserved %s!"]):format(Details.link));
            end);
        end);
        button("Soft-reserves imported", function ()
            GL.SoftRes:showImportedAlert();
        end);
        button("Soft-reserves open", function ()
            GL.SoftResSession:showOpenedAlert();
        end);
        button("Soft-reserves locked", function ()
            GL.SoftResSession:showLockedAlert();
        end);
        button("Soft-reserves changed", function ()
            GL.SoftResSession:showChangedAlert({ "brakkus", "zhorax", });
        end);
        button("Soft-reserve session ended", function ()
            GL.SoftResSession:showReplacedAlert("Brakkus");
        end);
        button("Soft-reserve session taken over", function ()
            GL.SoftResSession:showTakenOverAlert("Brakkus");
        end);
        button("Softres link", function ()
            GL.Interface.SoftRes.LinkAlert:show("https://softres.it/raid/abc123", GL.User.fqn);
        end);
        button("Loot error", function ()
            withItem(function (Details)
                GL.PackMule:showLootErrorAlert(Details.link, (L["%s's bags are full (%s)"]):format("Brakkus", Details.link));
            end);
        end);
        button("Virtual group invite", function ()
            GL.Tests.Fakes.VirtualGroup:showInviteAlert("Brakkus");
        end);
        button("Update available", function ()
            GL.Version:showUpdateAlert((L["v%s is available, you have v%s"]):format("99.0.0", GL.version));
        end);
        button("Update required", function ()
            GL.Version:showUpdateAlert((L["Your Gargul is too outdated to work with others. Update via CurseForge/Wago and |c00%s/reload|r!"]):format(GL.Data.Constants.commandHexColor));
        end);

        return Window;
    end

    ---@test /run Gargul.Test:themeAlerts()
    ---@return nil
    function Test:themeAlerts()
        Harness = Harness or buildHarness();
        Harness:Show();
        UI:flush();
    end

    ---@test /run Gargul.Test:themeAlertsClose()
    ---@return nil
    function Test:themeAlertsClose()
        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--- Item IDs that exist in this client: whatever is in your bags first, then Gargul_ItemData, then
--- Gargul's own item lists. Hardcoded IDs are only a last resort since they differ per game version.
---
---@param count number
---@param Fallback? table
---@return table
function Test:realItemIDs(count, Fallback)
    local Result, Seen = {}, {};

    local function add(itemID, equipmentOnly)
        itemID = tonumber(itemID);
        if (not itemID or Seen[itemID] or #Result >= count) then
            return;
        end

        local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID);
        if (not classID or (equipmentOnly and classID ~= 2 and classID ~= 4)) then
            return;
        end

        Seen[itemID] = true;
        tinsert(Result, itemID);
    end

    GL:forEachItemInBags(function (Location)
        add(C_Item.GetItemID(Location), true);

        return #Result < count;
    end);

    if (#Result < count and GL.ItemDataManager:isLoaded()) then
        local ItemData = _G.Gargul_ItemData;
        if (not ItemData.DB) then
            ItemData:_init();
        end

        for itemID in pairs(ItemData._items or {}) do
            add(itemID, true);

            if (#Result >= count) then
                break;
            end
        end
    end

    for _, Source in ipairs({ GL.Data.Constants.TradableItems, GL.Data.Constants.UntradableItems, Fallback or {}, }) do
        for _, itemID in pairs(Source) do
            add(itemID);
        end
    end

    -- Never return fewer than asked for, even if that means unknown IDs
    for _, itemID in ipairs(Fallback or {}) do
        if (#Result >= count) then
            break;
        end

        if (not Seen[itemID]) then
            Seen[itemID] = true;
            tinsert(Result, itemID);
        end
    end

    return Result;
end

--[[ SOFT-RESERVE TEST HARNESS

Opens the real soft-reserve overview (Interface/SoftRes/Overview.lua) with fake soft-reserves for a simulated group,
next to a panel that opens the importer (with a fake softres.it export to paste), the name fix dialog and switches
between imported lists (full raid, nothing reserved, no hard-reserves, changed by hand) and sessions (open, hidden,
locked, changed after the lock), as the host, a player or the raid leader (only sessions, to replace someone else's).
Reserving, editing, locking and starting a session work, but nothing is saved, announced or broadcast. Closing restores
your real soft-reserves.

/run Gargul.Test:themeSoftRes()
/run Gargul.Test:themeSoftResClose()
]]
do
    local UI = GL.UI; ---@type UI
    local SoftRes = GL.SoftRes; ---@type SoftRes

    local ITEM_IDS = { 19019, 19364, 17076, 18814, 19137, 16922, 19347, 21126, 18832, 19348, };
    local GROUP_SIZES = { 10, 25, 40, };
    local SCENARIOS = {
        "Full raid", "Nothing reserved", "No hard-reserves", "Changed after import",
        "Session open", "Session hidden", "Session locked", "Changed after lock",
    };
    local HAS_SESSION = { ["Session open"] = true, ["Session hidden"] = true, ["Session locked"] = true, ["Changed after lock"] = true, };
    local HAS_CHANGES = { ["Changed after import"] = true, ["Changed after lock"] = true, };
    local HOST = "Brakkus";
    local LOGOUT_LISTENER = "SoftResTestHarnessLogout";

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    --- Replace a method until the harness closes
    ---
    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    --- Soft-reserves for most of the group, a few of them forgot and some reserved the same item twice
    ---
    ---@return table
    local function buildEntries()
        local Entries = {};

        if (SCENARIOS[State.scenarioIndex] == "Nothing reserved") then
            return Entries;
        end

        for index, Member in ipairs(GL.User:groupMembers()) do
            if (index % 4 ~= 0) then
                local Items = {};

                for slot = 1, (index % 3) + 1 do
                    table.insert(Items, {
                        id = ITEM_IDS[((index + slot * 3) % #ITEM_IDS) + 1],
                        note = (slot == 2 and index % 2 == 0) and "Only if it's an upgrade" or "",
                        order = slot - 1,
                    });
                end

                if (index % 7 == 0) then
                    table.insert(Items, { id = Items[1].id, note = "", order = #Items, });
                end

                table.insert(Entries, {
                    name = Member.name,
                    class = Member.class,
                    note = index % 5 == 0 and "Raiding late, please roll for me and keep my reserves safe!" or nil,
                    items = Items,
                    maxReserves = 3,
                    plusOnes = index % 6 == 0 and 2 or (index % 9 == 0 and 1 or 0),
                });
            end
        end

        return Entries;
    end

    ---@return table
    local function buildHardReserves()
        if (SCENARIOS[State.scenarioIndex] ~= "Full raid") then
            return {};
        end

        return {
            { id = ITEM_IDS[9], ["for"] = "Zhorax", note = "Promised for tanking", },
            { id = ITEM_IDS[10], ["for"] = "", note = "", },
        };
    end

    --- The data softres.it exports, so the importer has something to paste
    ---
    ---@return string
    local function buildExportString()
        local Entries = buildEntries();
        local Names = {};
        local now = GetServerTime();

        for _, Entry in ipairs(Entries) do
            table.insert(Names, Entry.name);
        end

        local json = GL.JSON:encode({
            metadata = {
                id = "TESTRAID",
                url = "https://softres.it/raid/TESTRAID",
                instances = { "molten_core", "onyxias_lair", },
                hidden = false,
                created_at = now - 86400,
                updated_at = now - 3600,
                lockedAt = now - 1800,
                discordUrl = "",
                note = "Bring flasks and keep your reserves up to date",
                bonusrolls_consumed_on_use = false,
            },
            softreserves = Entries,
            hardreserves = buildHardReserves(),
            bonusrolls = {},
        });

        local compressed = LibStub:GetLibrary("LibDeflate"):CompressZlib(json);

        return GL.Base64.encode(compressed);
    end

    --- Put fake soft-reserves in place and show the overview
    ---
    ---@return nil
    local function applyData()
        local Entries = buildEntries();
        local SoftReserves = {};
        local now = GetServerTime();

        for _, Entry in ipairs(Entries) do
            local Reservation = { name = Entry.name, class = Entry.class, note = Entry.note or "", plusOnes = Entry.plusOnes, reserveLimit = Entry.maxReserves, Items = {}, ItemNotes = {}, };

            for _, Item in ipairs(Entry.items) do
                table.insert(Reservation.Items, Item.id);

                if (Item.note ~= "") then
                    Reservation.ItemNotes[tostring(Item.id)] = Item.note;
                end
            end

            table.insert(SoftReserves, Reservation);
            State.PlusOnes[GL:playerNameKey(Entry.name)] = Entry.plusOnes;
        end

        local scenario = SCENARIOS[State.scenarioIndex];
        local isInGame = HAS_SESSION[scenario];
        local isLocked = scenario == "Session locked" or scenario == "Changed after lock";

        GL.DB:set("SoftRes", {
            SoftReserves = SoftReserves,
            HardReserves = buildHardReserves(),
            Changes = {},
            Session = isInGame and {
                id = "TEST",
                host = State.isPlayer and HOST or GL.User.fqn,
                createdBySelf = not State.isPlayer or nil,
                maxReserves = 3,
                maxPerItem = 2,
                endsAt = scenario == "Session open" and now + 600 or nil,
                openedAt = now - 60,
                locked = isLocked,
                hideReserves = scenario == "Session hidden",
                note = "One weapon each please",
            } or nil,
            MetaData = {
                inGame = isInGame or nil,
                revision = HAS_CHANGES[scenario] and 3 or 0,
                id = "TESTRAID",
                url = "https://softres.it/raid/TESTRAID",
                importedAt = now,
                updatedAt = now - 3600,
                lockedAt = (not isInGame or isLocked) and now - 1800 or 0,
                hidden = not isInGame,
                instances = { "molten_core", "onyxias_lair", },
                note = "Bring flasks and keep your reserves up to date",
                importedBySelf = true, -- The harness stands in for the player who imported
                importString = "",
            },
        });

        SoftRes.MaterializedData = {
            ClassByPlayerName = {},
            DetailsByPlayerName = {},
            HardReserveDetailsByID = {},
            PlayerNamesByItemID = {},
            ReservedItemIDs = {},
            SoftReservedItemIDs = {},
        };
        SoftRes:materializeData();

        -- Two players got something else, one lost everything
        for index = 1, HAS_CHANGES[scenario] and math.min(3, #SoftReserves) or 0 do
            local Reservation = SoftReserves[index];

            GL.DB.SoftRes.Changes[GL:playerNameKey(Reservation.name)] = { by = HOST, at = now - 300 * index, Original = GL:cloneTable(Reservation), };
            GL.SoftResSession:replaceEntry(GL:playerNameKey(Reservation.name), index < 3 and {
                name = Reservation.name,
                class = Reservation.class,
                Items = { Reservation.Items[1], ITEM_IDS[index], },
            } or nil);
        end

        -- Only the host has a hidden list
        if (scenario == "Session hidden" and State.isPlayer) then
            GL.DB.SoftRes.MetaData.partial = true;
            GL.DB.SoftRes.SoftReserves = {};
        end

        SoftRes:materializeData();
    end

    ---@return nil
    local function showOverview()
        GL:onItemLoadDo(ITEM_IDS, function ()
            if (not State) then
                return;
            end

            GL.Interface.SoftRes.Overview:close();
            GL.Interface.SoftRes.Reserve:close();
            applyData();
            SoftRes:draw();
            UI:flush();
        end);
    end

    ---@return nil
    local function simulate()
        Test:simulateGroup(GROUP_SIZES[State.sizeIndex]);
        showOverview();
    end

    ---@return nil
    local function installStubs()
        stub(GL.PlusOnes, "getPlusOnes", function (_, name)
            return State.PlusOnes[GL:playerNameKey(name)] or 0;
        end);
        stub(GL.PlusOnes, "setPlusOnes", function () end);
        stub(GL.PlusOnes, "clearPlusOnes", function () end);
        stub(GL.BoostedRolls, "importFromSoftres", function () end);
        stub(SoftRes, "broadcast", function ()
            GL:success("Soft-reserve preview: the data would be broadcast");
        end);
        stub(SoftRes, "postLink", function ()
            GL:success("Soft-reserve preview: the link would be posted");
        end);
        stub(SoftRes, "postMissingSoftReserves", function ()
            GL:success("Soft-reserve preview: the missing soft-reserves would be posted");
        end);
        -- Sessions run for real, but nothing leaves this client
        for _, method in ipairs({ "shareAll", "sendList", "sendState", "requestList", }) do
            stub(GL.SoftResSession, method, function () end);
        end
        stub(GL.SoftResSession, "queueShare", function () end);
        stub(GL.SoftResSession, "close", function () end);
        stub(GL.SoftResSession, "queueAnnouncement", function () end);
        stub(GL.SoftResSession, "replace", function () end);
        stub(GL.SoftResSession, "outranks", function () return State.isLeader == true; end);
        stub(SoftRes, "userIsAllowedToBroadcast", function () return State.isLeader or not State.isPlayer; end);
        stub(GL.SoftResSession, "requestReserves", function (Self, Items, callback)
            GL:after(.5, nil, function ()
                if (State) then
                    local success, Reason = Self:submit(Self:ownName(), Items, true);
                    callback(success, Reason);
                end
            end);
        end);
        stub(GL.User, "unitInGroup", function () return true; end);
        stub(GL.RaidGroups, "invite", function (Self, Names)
            GL:success("Soft-reserve preview: would invite " .. table.concat(Self:missing(Names), ", "));
        end);

        local sendChatMessage = GL.sendChatMessage;
        stub(GL, "sendChatMessage", function (Self, message, chatType, language, channel, stw, pretend)
            if (pretend) then
                return sendChatMessage(Self, message, chatType, language, channel, stw, pretend);
            end
        end);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("SoftResTestHarness"):title("Soft-reserve test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeSoftResClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        --- The raid leader only gets scenarios with a session of someone else
        ---
        ---@return nil
        local function nextScenario()
            repeat
                State.scenarioIndex = State.scenarioIndex % #SCENARIOS + 1;
            until (not State.isLeader or HAS_SESSION[SCENARIOS[State.scenarioIndex]]);
        end

        button("Open overview", showOverview);

        local Scenario = button("", function ()
            nextScenario();
            showOverview();
            Window:refreshLabels();
        end);
        local Role = button("", function ()
            -- Host, player, leader (a player who can replace the session)
            State.isPlayer, State.isLeader = not State.isLeader, State.isPlayer and not State.isLeader;
            if (State.isLeader and not HAS_SESSION[SCENARIOS[State.scenarioIndex]]) then
                nextScenario();
            end

            GL.Interface.SoftRes.StartSession:close();
            GL.Interface.SoftRes.Importer:close();
            showOverview();
            Window:refreshLabels();
        end);
        local Size = button("", function ()
            State.sizeIndex = State.sizeIndex % #GROUP_SIZES + 1;
            simulate();
            Window:refreshLabels();
        end);

        button("My reserves", function ()
            GL.Interface.SoftRes.Reserve:open();
        end);
        button("Start session dialog", function ()
            GL.Interface.SoftRes.StartSession:open();
        end);
        button("Open importer", function ()
            GL.Interface.SoftRes.Importer:close();
            GL.Interface.SoftRes.Importer:draw();
        end);
        button("Importer with fake export", function ()
            local Importer = GL.Interface.SoftRes.Importer;
            local export = buildExportString();

            Importer:close();
            Importer:draw();
            Importer.Input:text(export);
            Importer:update(export);
        end);
        button("Importer with broken export", function ()
            local Importer = GL.Interface.SoftRes.Importer;

            Importer:close();
            Importer:draw();
            Importer.Input:text("not-a-softres-export");
            Importer:update("not-a-softres-export");
        end);
        button("Name fix dialog", function ()
            local Members = GL.User:groupMembers();
            local Proposals, Classes = {}, {};

            for index = 1, math.min(4, #Members) do
                local misspelled = Members[index].name .. "x";

                Proposals[misspelled] = Members[index].name;
                Classes[misspelled] = Members[index].class;
            end

            GL.Interface.SoftRes.NameFix:open({
                Proposals = Proposals,
                ClassBySoftResName = Classes,
                callback = function (Accepted)
                    GL:success(("Name fix preview: %d names would be linked"):format(GL:count(Accepted)));
                end,
            });
        end);

        function Window:refreshLabels()
            Scenario:text(SCENARIOS[State.scenarioIndex]);
            Role:text(State.isLeader and "As the raid leader" or State.isPlayer and "As a player" or "As the host");
            Size:text(("Group size: %d"):format(GROUP_SIZES[State.sizeIndex]));
        end

        return Window;
    end

    --- Open the real overview with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeSoftRes()
    ---@return nil
    function Test:themeSoftRes()
        self:themeSoftResClose();

        State = {
            Stubs = {},
            PlusOnes = {},
            scenarioIndex = 1,
            sizeIndex = 2,
            startedSimulation = not groupMembersOverridden,
            OriginalSoftRes = GL.DB:get("SoftRes"),
            OriginalPlayerMaps = GL.DB:get("Utility.SoftResPlayerMaps"),
            OriginalMaterializedData = SoftRes.MaterializedData,
            OriginalIsInGroup = GL.User.isInGroup,
            OriginalOptions = GL:cloneTable(GL.Settings:get("SoftRes.Session")),
        };

        -- The fake soft-reserves must never be what gets saved
        GL.Events:register(LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (State) then
                GL.DB.SoftRes = State.OriginalSoftRes;
                GargulDB.SoftRes = State.OriginalSoftRes;
                GL.DB.Utility.SoftResPlayerMaps = State.OriginalPlayerMaps;
                GL.Settings:set("SoftRes.Session", State.OriginalOptions);
            end
        end);

        -- The overview only lists group members (including those without reserves) when you're in a group
        GL.User.isInGroup = true;

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        installStubs();

        if (State.startedSimulation) then
            self:simulateGroup(GROUP_SIZES[State.sizeIndex]);
        end

        Harness = Harness or buildHarness();
        Harness:refreshLabels();
        showOverview();

        Harness:Show();

        if (GL.Interface.SoftRes.Overview.Window) then
            Test:linkHarness(Harness, GL.Interface.SoftRes.Overview.Window);
        end
        UI:flush();
    end

    ---@test /run Gargul.Test:themeSoftResClose()
    ---@return nil
    function Test:themeSoftResClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        for _, Stub in ipairs(Saved.Stubs) do
            Stub.Owner[Stub.key] = Stub.original;
        end

        GL.Events:unregister(LOGOUT_LISTENER);
        GL:cancelTimer("SoftResSessionLock");
        GL.Interface.SoftRes.Overview:close();
        GL.Interface.SoftRes.Importer:close();
        GL.Interface.SoftRes.Reserve:close();
        GL.Interface.SoftRes.StartSession:close();

        if (GL.Interface.SoftRes.NameFix.Window) then
            GL.Interface.SoftRes.NameFix.Window:Hide();
        end

        GL.DB:set("SoftRes", Saved.OriginalSoftRes);
        GL.DB.Utility.SoftResPlayerMaps = Saved.OriginalPlayerMaps;
        GL.Settings:set("SoftRes.Session", Saved.OriginalOptions);
        SoftRes.MaterializedData = Saved.OriginalMaterializedData;
        GL.SoftResSession.ShareCache = nil;
        GL.SoftResSession:scheduleLock();
        GL.User.isInGroup = Saved.OriginalIsInGroup;

        if (Saved.startedSimulation) then
            self:stopGroupSimulation();
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ TMB TEST HARNESS

Opens the real TMB overview (Interface/TMB/Overview.lua) with fake wishlists and prio entries for a simulated group,
next to a panel that opens the importers (TMB, DFT and CPR), the /gl import window and the loot priority editor.
Everything runs on fake data: your own TMB data and loot priorities are put away and come back on close, nothing is
broadcast. Importing the fake export or clearing the data really runs, but only touches the fake data.

/run Gargul.Test:themeTMB()
/run Gargul.Test:themeTMBClose()
]]
do
    local UI = GL.UI; ---@type UI
    local TMB = GL.TMB; ---@type TMB
    local Constants = GL.Data.Constants;

    local ITEM_IDS = { 19019, 19364, 17076, 18814, 19137, 16922, 19347, 21126, 18832, 19348, 19375, 19406, };
    local GROUP_SIZES = { 10, 25, 40, };
    local SCENARIOS = { "TMB data", "DFT data", "Few entries", };
    local OUTSIDERS = { "Zhorax", "Lunaria", "Kaelthos", };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    --- Replace a method until the harness closes
    ---
    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    --- Names of everyone who gets entries: the group first, a few raiders who are not in it
    ---
    ---@return string[]
    local function playerNames()
        local Names = {};

        for _, Member in ipairs(GL.User:groupMembers()) do
            table.insert(Names, Member.name);
        end

        for _, name in ipairs(OUTSIDERS) do
            table.insert(Names, name);
        end

        return Names;
    end

    --- Who wants what: every player gets a handful of items, a few as off spec, the first few items are prio'd
    ---
    ---@return table[] Entries { itemID, name, order, type, }
    local function buildEntries()
        local Entries = {};
        local scenario = SCENARIOS[State.scenarioIndex];
        local Names = playerNames();

        for playerIndex, name in ipairs(Names) do
            if (scenario ~= "Few entries" or playerIndex <= 3) then
                for itemIndex, itemID in ipairs(ITEM_IDS) do
                    if ((playerIndex + itemIndex) % 3 == 0 or (itemIndex == 1 and playerIndex % 2 == 0)) then
                        local isPrio = scenario == "DFT data" or (itemIndex <= 3 and playerIndex % 4 ~= 0);

                        table.insert(Entries, {
                            itemID = itemID,
                            name = (playerIndex % 9 == 0 and itemIndex > 6) and (strlower(name) .. "(os)") or strlower(name),
                            order = ((playerIndex * itemIndex) % 5) + 1,
                            type = isPrio and Constants.tmbTypePrio or Constants.tmbTypeWish,
                        });
                    end
                end
            end
        end

        return Entries;
    end

    --- The data as TMB's website exports it, so the importer has something to paste
    ---
    ---@return string
    local function buildExportString()
        local Wishlists, Notes, Tiers = {}, {}, {};

        for _, Entry in ipairs(buildEntries()) do
            local key = tostring(Entry.itemID);

            Wishlists[key] = Wishlists[key] or {};
            table.insert(Wishlists[key], ("%s|%d|%d|1"):format(Entry.name, Entry.order, Entry.type));
        end

        Notes[tostring(ITEM_IDS[1])] = "Tanks first, then the rest";
        Tiers[tostring(ITEM_IDS[1])] = "S";
        Tiers[tostring(ITEM_IDS[2])] = "A";

        local json = GL.JSON:encode({
            wishlists = Wishlists,
            notes = Notes,
            tiers = Tiers,
            groups = { ["1"] = "Main raid", },
            loot = ("%d > Tanks > Rogues\n%d > Warriors, Rogues > Hunters"):format(ITEM_IDS[1], ITEM_IDS[2]),
        });

        -- CompressZlib also returns a number, encode would take it for its encoder
        local compressed = LibStub:GetLibrary("LibDeflate"):CompressZlib(json);

        return GL.Base64.encode(compressed);
    end

    --- Put fake TMB data in place
    ---
    ---@return nil
    local function applyData()
        local Items, Notes, Tiers, PlayerGroup = {}, {}, {}, {};
        local scenario = SCENARIOS[State.scenarioIndex];

        for _, Entry in ipairs(buildEntries()) do
            local key = tostring(Entry.itemID);

            Items[key] = Items[key] or {};
            table.insert(Items[key], { character = Entry.name, prio = Entry.order, type = Entry.type, });
            PlayerGroup[GL:playerNameKey((Entry.name:gsub("%(os%)", "")))] = 1;
        end

        Notes[tostring(ITEM_IDS[1])] = "Tanks first, then the rest";
        Notes[tostring(ITEM_IDS[3])] = "Only if it's an upgrade\nAsk the raid leader";
        Tiers[tostring(ITEM_IDS[1])] = "S";
        Tiers[tostring(ITEM_IDS[2])] = "A";

        GL.DB.TMB = {
            Items = Items,
            Notes = Notes,
            Tiers = Tiers,
            RaidGroups = { [1] = "Main raid", },
            PlayerGroup = PlayerGroup,
            MetaData = {
                importedFromDFT = scenario == "DFT data",
                importedAt = GetServerTime() - 7200,
                hash = "THEMETEST",
            },
        };

        GL.DB.LootPriority = scenario == "Few entries" and {} or {
            [ITEM_IDS[1]] = { "Tanks", "Rogues", },
            [ITEM_IDS[2]] = { "Warriors, Rogues", "Hunters", },
        };
    end

    ---@return nil
    local function showOverview()
        GL:onItemLoadDo(ITEM_IDS, function ()
            if (not State) then
                return;
            end

            applyData();
            GL.Interface.TMB.Overview:draw();
            UI:flush();
        end);
    end

    ---@return nil
    local function simulate()
        Test:simulateGroup(GROUP_SIZES[State.sizeIndex]);
        showOverview();
    end

    ---@return nil
    local function installStubs()
        stub(TMB, "userIsAllowedToBroadcast", function () return true; end);
        stub(TMB, "broadcast", function (_, sendEmptyPayload)
            GL:success(sendEmptyPayload and "TMB preview: raider data would be cleared" or "TMB preview: the data would be broadcast");

            local Overview = GL.Interface.TMB.Overview;

            Overview:setBroadcastProgress("Broadcasting...");
            GL:after(1.5, nil, function ()
                if (State) then
                    Overview:setBroadcastProgress("Broadcast finished!");
                end
            end);
        end);
        stub(GL.LootPriority, "broadcast", function ()
            GL:success("Loot priority preview: the priorities would be broadcast");
            GL.Interface.LootPriority.Editor:setBroadcastProgress("Broadcast finished!");

            return true;
        end);
    end

    ---@param source? string
    ---@param text? string
    ---@return nil
    local function openImporter(source, text)
        local Importer = GL.Interface.TMB.Importer;

        Importer:close();
        Importer:draw(source);

        if (text) then
            Importer.Input:text(text);
            Importer:update(text);
        end
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("TMBTestHarness"):title("TMB test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeTMBClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Open overview", showOverview);

        local Scenario = button("", function ()
            State.scenarioIndex = State.scenarioIndex % #SCENARIOS + 1;
            showOverview();
            Window:refreshLabels();
        end);
        local Size = button("", function ()
            State.sizeIndex = State.sizeIndex % #GROUP_SIZES + 1;
            simulate();
            Window:refreshLabels();
        end);

        button("Open importer (TMB)", function () openImporter(); end);
        button("Open importer (DFT)", function () openImporter("dft"); end);
        button("Open importer (CPR)", function () openImporter("cpr"); end);
        button("Importer with fake export", function () openImporter(nil, buildExportString()); end);
        button("Importer with broken export", function () openImporter(nil, "not-a-tmb-export"); end);
        button("Open /gl import window", function () GL.Interface.Importer:open(); end);
        button("Open loot priority editor", function () GL.LootPriority:drawImporter(); end);

        function Window:refreshLabels()
            Scenario:text(SCENARIOS[State.scenarioIndex]);
            Size:text(("Group size: %d"):format(GROUP_SIZES[State.sizeIndex]));
        end

        return Window;
    end

    --- Open the real overview with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeTMB()
    ---@return nil
    function Test:themeTMB()
        self:themeTMBClose();

        State = {
            Stubs = {},
            scenarioIndex = 1,
            sizeIndex = 2,
            startedSimulation = not groupMembersOverridden,
            OriginalTMB = GL.DB.TMB,
            OriginalLootPriority = GL.DB.LootPriority,
            OriginalIsInGroup = GL.User.isInGroup,
        };

        -- Players without entries only show up when you're in a group
        GL.User.isInGroup = true;

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        installStubs();

        if (State.startedSimulation) then
            self:simulateGroup(GROUP_SIZES[State.sizeIndex]);
        end

        Harness = Harness or buildHarness();
        Harness:refreshLabels();
        showOverview();

        Harness:Show();

        if (GL.Interface.TMB.Overview.Window) then
            Test:linkHarness(Harness, GL.Interface.TMB.Overview.Window);
        end
        UI:flush();
    end

    ---@test /run Gargul.Test:themeTMBClose()
    ---@return nil
    function Test:themeTMBClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        for _, Stub in ipairs(Saved.Stubs) do
            Stub.Owner[Stub.key] = Stub.original;
        end

        GL.Interface.TMB.Overview:close();
        GL.Interface.TMB.Importer:close();
        GL.Interface.Importer:close();
        GL.Interface.LootPriority.Editor:close();

        GL.DB.TMB = Saved.OriginalTMB;
        GL.DB.LootPriority = Saved.OriginalLootPriority;
        GL.User.isInGroup = Saved.OriginalIsInGroup;

        if (Saved.startedSimulation) then
            self:stopGroupSimulation();
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ BOOSTED ROLLS, PLUS ONES, RAID GROUPS, GEAR AND BAG CHECK TEST HARNESSES

Open the real boosted rolls (Interface/BoostedRolls/Overview.lua), plus ones (Interface/PlusOnes/OverView.lua),
raid groups (Interface/RaidGroups.lua), gear (Interface/GearOverview.lua) and bag check (Interface/BagInspector.lua)
windows with fake data for a simulated group, next to a panel that switches scenarios. Your own data and settings are
put away and come back on close (and on logout), nothing is broadcast, posted, invited, moved or removed.

/run Gargul.Test:themeBagInspector()
/run Gargul.Test:themeBagInspectorClose()
/run Gargul.Test:themeGear()
/run Gargul.Test:themeGearClose()
/run Gargul.Test:themeRaidGroups()
/run Gargul.Test:themeRaidGroupsClose()
/run Gargul.Test:themeBoostedRolls()
/run Gargul.Test:themeBoostedRollsClose()
/run Gargul.Test:themePlusOnes()
/run Gargul.Test:themePlusOnesClose()
]]
do
    local UI = GL.UI; ---@type UI
    local BoostedRolls = GL.BoostedRolls; ---@type BoostedRolls
    local PlusOnes = GL.PlusOnes; ---@type PlusOnes

    local ITEM_IDS = { 19019, 19364, 17076, 18814, 19137, 16922, 19347, 21126, 18832, 19348, };
    local GROUP_SIZES = { 10, 25, 40, };
    local OUTSIDERS = { "Zhorax", "Lunaria", "Kaelthos", };
    local BOOSTED_SCENARIOS = { "Softres, used on win", "Softres, any item, used on roll", "Imported points", "Nothing imported", };
    local PLUSONE_SCENARIOS = { "Plus ones", "Nothing imported", };

    local BOOSTED_SETTINGS = {
        "BoostedRolls.automaticallyShareData",
        "BoostedRolls.defaultPoints",
        "BoostedRolls.enabled",
        "BoostedRolls.enableWhisperCommand",
        "BoostedRolls.reserveThreshold",
    };
    local PLUSONE_SETTINGS = {
        "AwardingLoot.announcePlusOnes",
        "PlusOnes.automaticallyShareData",
        "PlusOnes.blockShareData",
        "PlusOnes.enableWhisperCommand",
        "UI.PlusOnes.showRaidOnly",
    };

    --- Replace a method until the harness closes
    ---
    ---@param State table
    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(State, Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    --- Remember what every harness changes, and put a simulated group in place
    ---
    ---@param settings string[]
    ---@return table State
    local function newState(settings)
        local State = {
            Stubs = {},
            Settings = {},
            settings = settings,
            scenarioIndex = 1,
            sizeIndex = 2,
            startedSimulation = not groupMembersOverridden,
            OriginalIsInGroup = GL.User.isInGroup,
        };

        for _, setting in ipairs(settings) do
            State.Settings[setting] = GL.Settings:get(setting);
        end

        GL.User.isInGroup = true;

        if (State.startedSimulation) then
            Test:simulateGroup(GROUP_SIZES[State.sizeIndex]);
        end

        return State;
    end

    ---@param State table
    ---@return nil
    local function restoreState(State)
        for _, Stub in ipairs(State.Stubs) do
            Stub.Owner[Stub.key] = Stub.original;
        end

        for _, setting in ipairs(State.settings) do
            GL.Settings:set(setting, State.Settings[setting]);
        end

        GL.User.isInGroup = State.OriginalIsInGroup;

        if (State.startedSimulation) then
            Test:stopGroupSimulation();
        end
    end

    ---@return string[] FQNs of the group, then a few players who aren't in it
    local function playerNames()
        local Names = {};

        for _, Member in ipairs(GL.User:groupMembers()) do
            table.insert(Names, Member.fqn);
        end

        for _, name in ipairs(OUTSIDERS) do
            table.insert(Names, (GL:addRealm(name))); -- Parentheses: addRealm returns two values
        end

        return Names;
    end

    ---@param title string
    ---@param Scenarios string[]
    ---@param State function
    ---@param close function
    ---@param show function
    ---@return table Harness
    ---@return function button
    local function buildHarness(title, Scenarios, State, close, show)
        local Window = UI.Window(title:gsub("%s", "") .. "TestHarness"):title(title):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(close);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Open window", function () show(); end);

        local Scenario = button("", function ()
            State().scenarioIndex = State().scenarioIndex % #Scenarios + 1;
            show(true);
            Window:refreshLabels();
        end);
        local Size = button("", function ()
            State().sizeIndex = State().sizeIndex % #GROUP_SIZES + 1;
            Test:simulateGroup(GROUP_SIZES[State().sizeIndex]);
            show(true);
            Window:refreshLabels();
        end);

        function Window:refreshLabels()
            Scenario:text(Scenarios[State().scenarioIndex]);
            Size:text(("Group size: %d"):format(GROUP_SIZES[State().sizeIndex]));
        end

        return Window, button;
    end

    --[[ BOOSTED ROLLS ]]

    ---@type table|nil Everything the harness changed, nil while it's closed
    local Boosted;
    local BoostedHarness;
    local BOOSTED_LOGOUT_LISTENER = "BoostedRollsTestHarnessLogoutListener";

    --- Put fake boosted roll data in place
    ---
    ---@return nil
    local function applyBoostedData()
        local scenario = Boosted.scenarioIndex;
        local softres = scenario <= 2;
        local Points, ItemBonuses, Aliases, Reserved = {}, {}, {}, {};

        if (scenario ~= 4) then
            for index, fqn in ipairs(playerNames()) do
                local key = BoostedRolls:playerGUID(fqn);
                local itemID = ITEM_IDS[(index % #ITEM_IDS) + 1];
                local otherID = ITEM_IDS[((index * 3) % #ITEM_IDS) + 1];

                -- Every fifth player has no data
                if (index % 5 ~= 0) then
                    if (softres) then
                        Points[key] = 100 + (index % 3 == 0 and 0 or (index % 4) * 10 + 5);
                        Reserved[key] = { [itemID] = true, };

                        if (index % 2 == 1) then
                            ItemBonuses[key] = { [itemID] = 15 + (index % 3) * 5, };
                        end

                        -- A bonus on an item that isn't reserved anymore
                        if (index % 7 == 1) then
                            ItemBonuses[key] = ItemBonuses[key] or {};
                            ItemBonuses[key][otherID] = 10;
                        end
                    else
                        Points[key] = 60 + (index * 37) % 200;

                        if (index % 4 == 1) then
                            Aliases[strlower(GL:addRealm("Alt" .. index))] = key;
                        end

                        if (index % 3 == 1) then
                            ItemBonuses[key] = { [itemID] = 10 + (index % 4) * 5, [otherID] = 20, };
                        end
                    end
                end
            end
        end

        Boosted.Reserved = Reserved;

        GL.Settings:set("BoostedRolls.enabled", true);
        GL.Settings:set("BoostedRolls.reserveThreshold", softres and 0 or 180);
        GL.Settings:set("BoostedRolls.defaultPoints", 100);

        local MetaData = {};
        if (scenario ~= 4) then
            MetaData = { importedAt = GetServerTime() - 7200, updatedAt = GetServerTime() - 600, uuid = "THEMETEST", };
        end

        if (softres) then
            MetaData.source = GL.Data.Constants.BoostedRollSources.softres;
            MetaData.softresID = "THEMETEST";
            MetaData.consumedOnUse = scenario == 2;
            MetaData.reservedOnly = scenario == 1;
            MetaData.PreviousSettings = {
                enabled = true,
                automaticallyShareData = false,
                reserveThreshold = 180,
                defaultPoints = 100,
            };
        end

        GL.DB.BoostedRolls = { Points = Points, ItemBonuses = ItemBonuses, Aliases = Aliases, MetaData = MetaData, };
        BoostedRolls:materializeData();
    end

    ---@param reset? boolean Replace the data with that of the current scenario
    ---@return nil
    local function showBoosted(reset)
        GL:onItemLoadDo(ITEM_IDS, function ()
            if (not Boosted) then
                return;
            end

            if (reset) then
                GL.Interface.BoostedRolls.Overview:close();
                applyBoostedData();
            end

            GL.Interface.BoostedRolls.Overview:draw();
            Test:linkHarness(BoostedHarness, GL.Interface.BoostedRolls.Overview.Window);
            UI:flush();
        end);
    end

    ---@param text? string
    ---@return nil
    local function openBoostedImporter(text)
        local Importer = GL.Interface.BoostedRolls.Importer;

        Importer:close();
        Importer:draw();

        if (text) then
            Importer.Input:text(text);
            Importer:update(text);
        end
    end

    --- Open the real window with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeBoostedRolls()
    ---@return nil
    function Test:themeBoostedRolls()
        self:themeBoostedRollsClose();

        Boosted = newState(BOOSTED_SETTINGS);
        Boosted.OriginalData = GL.DB.BoostedRolls;
        Boosted.OriginalQueue = BoostedRolls.QueuedUpdates;
        BoostedRolls.QueuedUpdates = {};

        GL.Events:register(BOOSTED_LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (not Boosted) then
                return;
            end

            GL.DB.BoostedRolls = Boosted.OriginalData;
            GargulDB.BoostedRolls = Boosted.OriginalData;

            for _, setting in ipairs(BOOSTED_SETTINGS) do
                GL.Settings:set(setting, Boosted.Settings[setting]);
            end
        end);

        stub(Boosted, BoostedRolls, "userIsAllowedToBroadcast", function () return true; end);
        stub(Boosted, BoostedRolls, "broadcast", function ()
            GL:success("Boosted rolls preview: the data would be broadcast");
            GL.Interface.BoostedRolls.Overview:setBroadcastProgress("Broadcast finished!");
        end);
        stub(Boosted, BoostedRolls, "broadcastQueuedUpdates", function ()
            GL:success(("Boosted rolls preview: %d changes would be shared in one message"):format(#BoostedRolls.QueuedUpdates));
            BoostedRolls.QueuedUpdates = {};
        end);
        stub(Boosted, BoostedRolls, "replyToDataRequest", function () end);
        stub(Boosted, GL.SoftRes, "itemIDIsReservedByPlayer", function (_, itemID, name)
            local Items = Boosted and Boosted.Reserved[strlower(GL:addRealm(name))];

            return Items and Items[tonumber(itemID)] or false;
        end);

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);

        if (not BoostedHarness) then
            local button;
            BoostedHarness, button = buildHarness("Boosted rolls test", BOOSTED_SCENARIOS, function () return Boosted; end, function ()
                Test:themeBoostedRollsClose();
            end, showBoosted);

            button("Enable / disable boosted rolls", function ()
                GL.Settings:set("BoostedRolls.enabled", not BoostedRolls:enabled());
                GL.Interface.BoostedRolls.Overview:refreshTable();
            end);
            button("Open importer", function () openBoostedImporter(); end);
            button("Importer with fake data", function () openBoostedImporter("Foobar,240,Barfoo\nZhorax,120\nnot a line"); end);
            button("Importer with broken data", function () openBoostedImporter("Name;Points"); end);
        end

        BoostedHarness:refreshLabels();
        BoostedHarness:Show();
        showBoosted(true);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeBoostedRollsClose()
    ---@return nil
    function Test:themeBoostedRollsClose()
        if (not Boosted) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = Boosted;
        Boosted = nil;
        GL.Events:unregister(BOOSTED_LOGOUT_LISTENER);

        -- A queued update must never be sent with fake data in it
        GL:cancelTimer(BoostedRolls.QueuedUpdateBroadcastTimer);
        BoostedRolls.QueuedUpdateFirstQueuedAt = false;
        BoostedRolls.QueuedUpdates = Saved.OriginalQueue;

        GL.Interface.BoostedRolls.Overview:close();
        GL.Interface.BoostedRolls.Importer:close();
        GL.Interface.TextExport:close();

        GL.DB.BoostedRolls = Saved.OriginalData;
        restoreState(Saved);
        BoostedRolls:materializeData();

        if (BoostedHarness) then
            BoostedHarness:Hide();
        end

        Test:themeRestore();
    end

    --[[ PLUS ONES ]]

    ---@type table|nil Everything the harness changed, nil while it's closed
    local Plus;
    local PlusHarness;
    local PLUSONE_LOGOUT_LISTENER = "PlusOnesTestHarnessLogoutListener";

    --- Put fake plus ones and awards in place
    ---
    ---@return nil
    local function applyPlusOneData()
        local Totals, History, MetaData = {}, {}, {};

        if (Plus.scenarioIndex == 1) then
            for index, fqn in ipairs(playerNames()) do
                local total = (index % 3 == 0) and 0 or index % 4;

                if (index % 5 ~= 0) then
                    Totals[PlusOnes:playerGUID(fqn)] = total;
                end

                for award = 1, total do
                    local itemID = ITEM_IDS[((index + award) % #ITEM_IDS) + 1];
                    History["THEMETEST" .. index .. "-" .. award] = {
                        awardedTo = fqn,
                        itemID = itemID,
                        itemLink = select(2, GL.GetItemInfo(itemID)) or ("item:%s"):format(itemID),
                        timestamp = GetServerTime() - award * 86400 - index * 60,
                        OS = award == 3 or nil,
                    };
                end
            end

            MetaData = { importedAt = GetServerTime() - 7200, updatedAt = GetServerTime() - 600, uuid = "THEMETEST", };
        end

        GL.DB.PlusOnes = { Totals = Totals, MetaData = MetaData, };
        GL.DB.AwardHistory = History;
        PlusOnes:materializeData();
    end

    ---@param reset? boolean Replace the data with that of the current scenario
    ---@return nil
    local function showPlusOnes(reset)
        GL:onItemLoadDo(ITEM_IDS, function ()
            if (not Plus) then
                return;
            end

            if (reset) then
                GL.Interface.PlusOnes.Overview:close();
                applyPlusOneData();
            end

            GL.Interface.PlusOnes.Overview:draw();
            Test:linkHarness(PlusHarness, GL.Interface.PlusOnes.Overview.Window);
            UI:flush();
        end);
    end

    ---@param text? string
    ---@return nil
    local function openPlusOneImporter(text)
        local Importer = GL.Interface.PlusOnes.Importer;

        Importer:close();
        Importer:draw();

        if (text) then
            Importer.Input:text(text);
            Importer:update(text);
        end
    end

    --- Open the real window with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themePlusOnes()
    ---@return nil
    function Test:themePlusOnes()
        self:themePlusOnesClose();

        Plus = newState(PLUSONE_SETTINGS);
        Plus.OriginalData = GL.DB.PlusOnes;
        Plus.OriginalHistory = GL.DB.AwardHistory;
        Plus.OriginalQueue = PlusOnes.QueuedUpdates;
        PlusOnes.QueuedUpdates = {};

        GL.Events:register(PLUSONE_LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (not Plus) then
                return;
            end

            GL.DB.PlusOnes, GL.DB.AwardHistory = Plus.OriginalData, Plus.OriginalHistory;
            GargulDB.PlusOnes, GargulDB.AwardHistory = Plus.OriginalData, Plus.OriginalHistory;

            for _, setting in ipairs(PLUSONE_SETTINGS) do
                GL.Settings:set(setting, Plus.Settings[setting]);
            end
        end);

        stub(Plus, PlusOnes, "userIsAllowedToBroadcast", function () return true; end);
        stub(Plus, PlusOnes, "broadcast", function ()
            GL:success("Plus ones preview: the data would be broadcast");
            GL.Interface.PlusOnes.Overview:setBroadcastProgress("Broadcast finished!");
        end);
        stub(Plus, PlusOnes, "broadcastUpdate", function () return true; end);
        stub(Plus, PlusOnes, "broadcastQueuedUpdates", function () PlusOnes.QueuedUpdates = {}; end);
        stub(Plus, PlusOnes, "replyToDataRequest", function () end);

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);

        if (not PlusHarness) then
            local button;
            PlusHarness, button = buildHarness("Plus ones test", PLUSONE_SCENARIOS, function () return Plus; end, function ()
                Test:themePlusOnesClose();
            end, showPlusOnes);

            button("Open importer", function () openPlusOneImporter(); end);
            button("Importer with fake data", function () openPlusOneImporter("Foobar,2\nZhorax,1\nnot a line"); end);
            button("Importer with broken data", function () openPlusOneImporter("Name;Points"); end);
        end

        PlusHarness:refreshLabels();
        PlusHarness:Show();
        showPlusOnes(true);
        UI:flush();
    end

    ---@test /run Gargul.Test:themePlusOnesClose()
    ---@return nil
    function Test:themePlusOnesClose()
        if (not Plus) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = Plus;
        Plus = nil;
        GL.Events:unregister(PLUSONE_LOGOUT_LISTENER);

        -- A queued update must never be sent with fake data in it
        GL:cancelTimer(PlusOnes.QueuedUpdateBroadcastTimer);
        PlusOnes.QueuedUpdates = Saved.OriginalQueue;

        GL.Interface.PlusOnes.Overview:close();
        GL.Interface.PlusOnes.Importer:close();
        GL.Interface.TextExport:close();

        GL.DB.PlusOnes, GL.DB.AwardHistory = Saved.OriginalData, Saved.OriginalHistory;
        restoreState(Saved);
        PlusOnes:materializeData();

        if (PlusHarness) then
            PlusHarness:Hide();
        end

        Test:themeRestore();
    end

    --[[ RAID GROUPS ]]

    local RaidGroups = GL.RaidGroups; ---@type RaidGroups
    local RAID_GROUP_SCENARIOS = { "Missing and extra players", "Without assist", "Not in a group", "Empty roster", };
    local RAID_GROUP_LOGOUT_LISTENER = "RaidGroupsTestHarnessLogoutListener";
    local RAID_GROUP_PASTE = "1:Zhorax,Lunaria\n2:Kaelthos,A,B,C,D,E\n9:Zhorax";

    ---@type table|nil Everything the harness changed, nil while it's closed
    local Raid;
    local RaidHarness;

    --- A roster from the simulated group: some members left out, some on it who aren't here
    ---
    ---@return nil
    local function applyRaidGroupData()
        local scenario = Raid.scenarioIndex;

        GL.User.isInGroup = scenario ~= 3;
        GL.User.isInRaid = scenario ~= 3;
        GL.User.hasAssist = scenario == 1 or scenario == 4;

        local Slots, Tanks, Classes, Filled = {}, {}, {}, {};
        local tanks = 0;

        local function add(group, name, classFile)
            if ((Filled[group] or 0) >= 5) then
                return false;
            end

            Filled[group] = (Filled[group] or 0) + 1;
            Slots[(group - 1) * 5 + Filled[group]] = name;
            Classes[RaidGroups:key(name)] = classFile;

            return true;
        end

        if (scenario ~= 4) then
            for index, Member in ipairs(GL.User:groupMembers()) do
                local name = RaidGroups:unitName(Member);

                if (index % 7 ~= 0 and add(Member.subgroup, name, Member.classFile) and tanks < 2) then
                    Tanks[RaidGroups:key(name)] = true;
                    tanks = tanks + 1;
                end
            end

            local group = 1;
            for _, name in ipairs(OUTSIDERS) do
                while (group <= 8 and not add(group, name, "MAGE")) do
                    group = group + 1;
                end
            end
        end

        GL.DB:set("Utility.RaidRosters", {
            { name = "Tuesday raid", Slots = Slots, Tanks = Tanks, Classes = Classes, },
            { name = "Alt run", Slots = { "Zhorax", "Lunaria", }, Tanks = {}, Classes = {}, },
        });
        GL.DB:set("Utility.RaidRosterActive", 1);
    end

    ---@param reset? boolean Replace the roster with that of the current scenario
    ---@return nil
    local function showRaidGroups(reset)
        if (reset) then
            GL.Interface.RaidGroups:close();
            applyRaidGroupData();
        end

        GL.Interface.RaidGroups:open();
        Test:linkHarness(RaidHarness, GL.Interface.RaidGroups.Window);
        UI:flush();
    end

    ---@param text string
    ---@return nil
    local function openRaidGroupImport(text)
        local Board = GL.Interface.RaidGroups;

        Board:open();
        Board:openImport();
        Board.Import.Input:text(text);
        Board:previewImport(text);
    end

    --- Open the real window with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeRaidGroups()
    ---@return nil
    function Test:themeRaidGroups()
        self:themeRaidGroupsClose();

        local Board = GL.Interface.RaidGroups;

        -- The real window leaves first, its secure button must not stay on top
        Board:close();

        Raid = newState({});
        Raid.OriginalIsInRaid, Raid.OriginalHasAssist = GL.User.isInRaid, GL.User.hasAssist;
        Raid.OriginalRosters = GL.DB:get("Utility.RaidRosters");
        Raid.OriginalActive = GL.DB:get("Utility.RaidRosterActive");

        GL.Events:register(RAID_GROUP_LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (Raid) then
                GL.DB.Utility.RaidRosters = Raid.OriginalRosters;
                GL.DB.Utility.RaidRosterActive = Raid.OriginalActive;
            end
        end);

        stub(Raid, RaidGroups, "invite", function ()
            GL:success("Raid groups preview: would invite " .. table.concat(RaidGroups:missing(), ", "));
        end);
        stub(Raid, RaidGroups, "sort", function () GL:success("Raid groups preview: the raid would be sorted"); end);
        stub(Raid, RaidGroups, "removeExtras", function () GL:success("Raid groups preview: would kick players not on the roster"); end);
        stub(Raid, RaidGroups, "disband", function () GL:success("Raid groups preview: the raid would be disbanded"); end);

        -- A real /mt button could assign a real group member
        stub(Raid, Board, "attachSecureButton", function (_, Tanks)
            Board.TankButton:onClick(function ()
                GL:success("Raid groups preview: would assign " .. table.concat(Tanks, ", "));
            end);
        end);

        if (not RaidHarness) then
            local button;
            RaidHarness, button = buildHarness("Raid groups test", RAID_GROUP_SCENARIOS, function () return Raid; end, function ()
                Test:themeRaidGroupsClose();
            end, showRaidGroups);

            button("Paste panel", function () openRaidGroupImport(""); end);
            button("Paste a roster", function () openRaidGroupImport(RAID_GROUP_PASTE); end);
            button("Paste broken data", function () openRaidGroupImport("this is not a roster: at all"); end);
        end

        RaidHarness:refreshLabels();
        RaidHarness:Show();
        showRaidGroups(true);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeRaidGroupsClose()
    ---@return nil
    function Test:themeRaidGroupsClose()
        if (not Raid) then
            return;
        end

        local Saved = Raid;
        Raid = nil;
        GL.Events:unregister(RAID_GROUP_LOGOUT_LISTENER);

        local Board = GL.Interface.RaidGroups;
        Board:close();
        GL.Interface.TextExport:close();

        if (Board.TankButton) then
            Board.TankButton:onClick(nil);
        end

        GL.DB.Utility.RaidRosters = Saved.OriginalRosters;
        GL.DB.Utility.RaidRosterActive = Saved.OriginalActive;
        GL.User.isInRaid, GL.User.hasAssist = Saved.OriginalIsInRaid, Saved.OriginalHasAssist;
        restoreState(Saved);

        if (RaidHarness) then
            RaidHarness:Hide();
        end

        Test:themeRestore();
    end

    --[[ GEAR ]]

    local RollOff = GL.RollOff; ---@type RollOff
    local GEAR_SCENARIOS = { "Some gear seen", "Everyone's gear seen", "No gear seen", };
    local GEAR_ITEM_COUNT = 60;
    local GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local Gear;
    local GearHarness;

    --- Items that go in the slot, or any item when none of them do
    ---
    ---@return table
    local function randomGear()
        local Worn = {};

        for _, slot in ipairs(GEAR_SLOTS) do
            local Items = Gear.ItemsBySlot[slot] or Gear.Items;

            -- Leave some slots empty
            if (#Items > 0 and math.random(8) > 1) then
                Worn[slot] = "item:" .. Items[math.random(#Items)];
            end
        end

        return Worn;
    end

    ---@param Member table
    ---@param age? number Seconds since we learned about it
    ---@return nil
    local function giveGear(Member, age)
        local key = RollOff:gearPlayerKey(Member.fqn);

        if (key) then
            RollOff:storeGear(key, randomGear(), math.random(3) == 1);
            RollOff.GearReceivedAt[key] = GetServerTime() - (age or 0);
        end
    end

    ---@param reset? boolean Replace the gear with that of the current scenario
    ---@return nil
    local function showGear(reset)
        if (reset) then
            wipe(RollOff.EquippedGearByPlayer);
            wipe(RollOff.GearWasInspectedByPlayer);
            wipe(RollOff.GearReceivedAt);

            for index, Member in ipairs(GL.User:groupMembers()) do
                if (Gear.scenarioIndex == 2 or (Gear.scenarioIndex == 1 and index % 3 ~= 0)) then
                    giveGear(Member, math.random(0, 7200));
                end
            end
        end

        GL.Interface.GearOverview:open();
        Test:linkHarness(GearHarness, GL.Interface.GearOverview.Window);
        UI:flush();
    end

    --- New gear for someone in the group, like it comes in during a roll
    ---
    ---@return nil
    local function receiveGear()
        local Members = GL.User:groupMembers();
        local Member = Members[math.random(#Members)];

        giveGear(Member);
        GL.Events:fire("GL.ROLLOFF_GEAR_RECEIVED", Member.fqn);
        GL:message(("New gear for %s"):format(Member.name));
    end

    --- Open the real window with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeGear()
    ---@return nil
    function Test:themeGear()
        self:themeGearClose();

        Gear = newState({});
        Gear.Items = self:realItemIDs(GEAR_ITEM_COUNT, ITEM_IDS);
        Gear.ItemsBySlot = {};

        for _, itemID in ipairs(Gear.Items) do
            for _, slot in ipairs(RollOff:itemSlots("item:" .. itemID)) do
                Gear.ItemsBySlot[slot] = Gear.ItemsBySlot[slot] or {};
                table.insert(Gear.ItemsBySlot[slot], itemID);
            end
        end

        stub(Gear, RollOff, "EquippedGearByPlayer", {});
        stub(Gear, RollOff, "GearWasInspectedByPlayer", {});
        stub(Gear, RollOff, "GearReceivedAt", {});
        stub(Gear, RollOff, "gearOverviewHinted", true);
        stub(Gear, GL.Interface.GearOverview, "PickedSlots", {});

        if (not GearHarness) then
            local button;
            GearHarness, button = buildHarness("Gear test", GEAR_SCENARIOS, function () return Gear; end, function ()
                Test:themeGearClose();
            end, showGear);

            button("Receive gear", receiveGear);
        end

        GearHarness:refreshLabels();
        GearHarness:Show();
        showGear(true);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeGearClose()
    ---@return nil
    function Test:themeGearClose()
        if (not Gear) then
            return;
        end

        local Saved = Gear;
        Gear = nil;

        GL.Interface.GearOverview:close();
        GL.Interface.TextExport:close();
        restoreState(Saved);

        if (GearHarness) then
            GearHarness:Hide();
        end

        Test:themeRestore();
    end

    --[[ BAG CHECK ]]

    local BagInspector = GL.BagInspector; ---@type BagInspector
    local BAG_SCENARIOS = { "A few items", "Saved lists", "As many items as fit", "Empty list", };
    local BAG_ITEM_IDS = { 13510, 13511, 13512, 13452, 13457, 13461, 12404, 14530, 20007, 18253, 20748, 20749, };
    local BAG_LOGOUT_LISTENER = "BagInspectorTestHarnessLogoutListener";

    ---@type table|nil Everything the harness changed, nil while it's closed
    local Bags;
    local BagsHarness;

    --- Fake item lists, and a second player who's offline
    ---
    ---@return nil
    local function applyBagData()
        local scenario = Bags.scenarioIndex;

        local function itemList(first, last)
            local Items = {};

            for index = first, last do
                table.insert(Items, { id = Bags.Items[index], required = index % 3 == 0 and 5 or 1, });
            end

            return Items;
        end

        local Members = GL.User:groupMembers();
        Members[#Members].online = false;

        GL.DB:set("Utility.BagInspector", {
            Items = scenario == 4 and {} or itemList(1, scenario == 3 and BagInspector.maxItems or 4),
            Lists = scenario == 2 and {
                { name = "Raid consumables", Items = itemList(1, 6), },
                { name = "Resistance potions", Items = itemList(7, 9), },
            } or {},
            active = scenario == 2 and 1 or 0,
        });
    end

    ---@param reset? boolean Replace the lists with those of the current scenario
    ---@return nil
    local function showBags(reset)
        if (reset) then
            GL.Interface.BagInspector:close();
            applyBagData();
        end

        GL.Interface.BagInspector:open();
        Test:linkHarness(BagsHarness, GL.Interface.BagInspector.Window);
        UI:flush();
    end

    --- Everyone answers after a moment, except for a few who don't have Gargul
    ---
    ---@param Content string[] The item IDs we ask about
    ---@param recipient? string
    ---@param onResponse function
    ---@return nil
    local function fakeBagAnswers(Content, recipient, onResponse)
        local Current = Bags;

        for index, Member in ipairs(GL.User:groupMembers()) do
            local isAsked = not recipient or recipient == Member.fqn;

            if (isAsked and Member.online and Member.fqn ~= GL.User.fqn and index % 6 ~= 0) then
                C_Timer.After(math.random(2, 30) / 10, function ()
                    if (Bags ~= Current) then
                        return;
                    end

                    local Counts = {};
                    for _, itemID in ipairs(Content) do
                        Counts[itemID] = math.random(3) > 1 and math.random(20) or 0;
                    end

                    onResponse({ senderFqn = Member.fqn, content = Counts, });
                end);
            end
        end
    end

    --- Someone who was offline comes back and gets asked too
    ---
    ---@return nil
    local function bringPlayerOnline()
        for index, Member in ipairs(GL.User:groupMembers()) do
            if (not Member.online and index % 6 ~= 0) then
                Member.online = true;
                GL:message(("%s came online"):format(Member.name));
                BagInspector:rosterChanged();
                return;
            end
        end

        GL:message("Everyone who has Gargul is online");
    end

    --- Open the real window with a simulated group (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeBagInspector()
    ---@return nil
    function Test:themeBagInspector()
        self:themeBagInspectorClose();
        GL.Interface.BagInspector:close();

        Bags = newState({});
        Bags.OriginalStorage = GL.DB:get("Utility.BagInspector");
        Bags.Items = {};

        for _, Source in ipairs({ BAG_ITEM_IDS, self:realItemIDs(BagInspector.maxItems, ITEM_IDS), }) do
            for _, itemID in ipairs(Source) do
                -- Not every client has the same consumables
                if (#Bags.Items < BagInspector.maxItems and GL.GetItemInfoInstant(itemID)) then
                    table.insert(Bags.Items, itemID);
                end
            end
        end

        GL.Events:register(BAG_LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (Bags) then
                GL.DB.Utility.BagInspector = Bags.OriginalStorage;
            end
        end);

        stub(Bags, BagInspector, "canInspect", function () return true; end);
        stub(Bags, BagInspector, "send", function (_, Content, recipient, onResponse)
            fakeBagAnswers(Content, recipient, onResponse);
        end);

        -- Dry runs ("pretend") still go through, other code checks what they return
        local sendChatMessage = GL.sendChatMessage;
        stub(Bags, GL, "sendChatMessage", function (Self, message, chatType, language, channel, stw, pretend)
            if (pretend) then
                return sendChatMessage(Self, message, chatType, language, channel, stw, pretend);
            end

            GL:message("Bag check preview, would post: " .. message);
        end);

        if (not BagsHarness) then
            local button;
            BagsHarness, button = buildHarness("Bag check test", BAG_SCENARIOS, function () return Bags; end, function ()
                Test:themeBagInspectorClose();
            end, showBags);

            button("Player comes online", bringPlayerOnline);
        end

        BagsHarness:refreshLabels();
        BagsHarness:Show();
        showBags(true);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeBagInspectorClose()
    ---@return nil
    function Test:themeBagInspectorClose()
        if (not Bags) then
            return;
        end

        local Saved = Bags;
        Bags = nil;
        GL.Events:unregister(BAG_LOGOUT_LISTENER);
        GL.Interface.BagInspector:close();

        -- A question that's still waiting must not go out to the real group
        GL:cancelTimer("BagInspector.ask");

        GL.DB.Utility.BagInspector = Saved.OriginalStorage;
        restoreState(Saved);

        if (BagsHarness) then
            BagsHarness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ AWARD HISTORY TEST HARNESS

Opens the real award history (Interface/Award/Overview.lua) and its export (Interface/Award/Export.lua) with fake
awards spread over several raid nights. Your own history is put away and comes back on close (and on logout).
Editing, disenchanting and deleting only touch the fake awards: nothing is broadcast, refunded or disenchanted.

/run Gargul.Test:themeAwardHistory()
/run Gargul.Test:themeAwardHistoryClose()
]]
do
    local UI = GL.UI; ---@type UI
    local Constants = GL.Data.Constants;

    local ITEM_IDS = { 19019, 19364, 17076, 18814, 19137, 16922, 19347, 21126, 18832, 19348, 19375, 19406, };
    local SCENARIOS = { "A few raid nights", "Many raid nights", "Nothing awarded", };
    local NIGHTS = { 3, 14, 0, };
    local ITEMS_PER_NIGHT = { 8, 12, 0, };
    local LOGOUT_LISTENER = "AwardHistoryTestHarnessLogoutListener";
    local PLAYERS = {
        { "Thalric", "WARRIOR", },
        { "Mirelle", "PRIEST", },
        { "Kazgor", "HUNTER", },
        { "Velyra", "MAGE", },
        { "Dornak", "PALADIN", },
        { "Sylwen", "DRUID", },
        { "Grimbo", "ROGUE", },
        { "Nalyssa", "WARLOCK", },
        { "Torvek", "SHAMAN", },
    };

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    --- Replace a method until the harness closes
    ---
    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    --- Raid nights a few days apart, starting yesterday at 20:00
    ---
    ---@param Links table itemID => item link
    ---@return table
    local function buildHistory(Links)
        local History = {};
        local scenarioIndex = State.scenarioIndex;
        local Today = date("*t", GetServerTime());
        Today.hour, Today.min, Today.sec = 20, 0, 0;
        local evening = time(Today);

        for night = 1, NIGHTS[scenarioIndex] do
            local start = evening - (night + (night - 1) * 2 + math.floor((night - 1) / 2)) * 86400;
            local itemCount = ITEMS_PER_NIGHT[scenarioIndex];

            for index = 1, itemCount do
                local itemID = ITEM_IDS[(night + index) % #ITEM_IDS + 1];
                local link = Links[itemID];

                if (link) then
                    local Winner = PLAYERS[(night * 3 + index) % #PLAYERS + 1];
                    local timestamp = start + index * 8 * 60;
                    local isDisenchanted = night % 2 == 1 and index == itemCount;
                    local OS = index % 5 == 0;
                    local SR = index % 4 == 1;
                    local checksum = ("THEMETEST%02d%02d"):format(night, index);

                    local Rolls = {};
                    for offset = 0, 2 do
                        local Roller = PLAYERS[(night * 3 + index + offset) % #PLAYERS + 1];

                        table.insert(Rolls, {
                            player = Roller[1],
                            class = Roller[2],
                            amount = 90 - offset * 17 - index,
                            classification = OS and "OS" or "MS",
                            time = timestamp - 20 + offset * 3,
                        });
                    end

                    History[checksum] = {
                        checksum = checksum,
                        itemLink = link,
                        itemID = itemID,
                        awardedTo = isDisenchanted and GL.Exporter.disenchantedItemIdentifier or Winner[1],
                        awardedBy = GL.User.name,
                        winnerClass = not isDisenchanted and Constants.UnitClasses[Winner[2]] or nil,
                        timestamp = timestamp,
                        softresID = night % 2 == 1 and ("THEMETEST%d"):format(night) or nil,
                        received = true,
                        OS = OS,
                        SR = SR,
                        WL = index % 6 == 2,
                        PL = index % 7 == 3,
                        TMB = false,
                        BRCost = index % 9 == 4 and 40 or 0,
                        GDKPCost = 0,
                        winningRollType = OS and "OS" or SR and "SR" or "MS",
                        Rolls = not isDisenchanted and Rolls or nil,
                    };
                end
            end
        end

        return History;
    end

    --- Put the fake history in place and (re)open the window
    ---
    ---@param withExport? boolean
    ---@return nil
    local function showHistory(withExport)
        GL:onItemLoadDo(ITEM_IDS, function (Result)
            if (not State) then
                return;
            end

            local Links = {};
            for _, Details in pairs(Result or {}) do
                Links[Details.id] = Details.link;
            end

            local Overview = GL.Interface.Award.Overview;

            GL.DB.AwardHistory = buildHistory(Links);
            Overview.Selected = {};
            Overview:open(withExport);

            if (Harness and Overview.Window) then
                Test:linkHarness(Harness, Overview.Window);
            end
            UI:flush();
        end);
    end

    ---@return nil
    local function installStubs()
        stub(GL.AwardedLoot, "deleteWinner", function (_, checksum)
            local Award = GL.DB.AwardHistory[checksum];

            if (not Award) then
                return;
            end

            GL.DB.AwardHistory[checksum] = nil;
            GL:success(("Award history preview: %s would be taken from %s"):format(Award.itemLink, tostring(Award.awardedTo)));
            GL.Events:fire("GL.ITEM_UNAWARDED", Award);
        end);
        stub(GL.AwardedLoot, "editWinner", function (_, checksum, winner, _, Options)
            local Award = GL.DB.AwardHistory[checksum];

            if (not Award) then
                return;
            end

            Award.awardedTo = winner;
            Award.winnerClass = Constants.UnitClasses[Options and Options.classFile or ""];
            GL:success(("Award history preview: %s would go to %s"):format(Award.itemLink, tostring(winner)));
            GL.Events:fire("GL.ITEM_AWARD_EDITED", Award);
        end);
        stub(GL.PackMule, "disenchant", function (_, itemLink, _, callback)
            GL:success(("Award history preview: %s would be disenchanted"):format(tostring(itemLink)));

            if (callback) then
                callback();
            end
        end);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("AwardHistoryTestHarness"):title("Award history test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeAwardHistoryClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Open award history", function () showHistory(); end);
        button("Open with export (/gl export)", function () showHistory(true); end);

        local Scenario = button("", function ()
            State.scenarioIndex = State.scenarioIndex % #SCENARIOS + 1;
            showHistory(GL.Interface.Award.Export.isVisible);
            Window:refreshLabels();
        end);

        function Window:refreshLabels()
            Scenario:text(SCENARIOS[State.scenarioIndex]);
        end

        return Window;
    end

    --- Open the real award history with fake awards (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeAwardHistory()
    ---@return nil
    function Test:themeAwardHistory()
        self:themeAwardHistoryClose();

        State = {
            Stubs = {},
            scenarioIndex = 1,
            OriginalHistory = GL.DB.AwardHistory,
            OriginalSelected = GL.Interface.Award.Overview.Selected,
        };

        -- The fake history must never be what gets saved
        GL.Events:register(LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (State) then
                GL.DB.AwardHistory = State.OriginalHistory;
                GargulDB.AwardHistory = State.OriginalHistory;
            end
        end);

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        installStubs();

        Harness = Harness or buildHarness();
        Harness:refreshLabels();
        Harness:Show();
        showHistory();
        UI:flush();
    end

    ---@test /run Gargul.Test:themeAwardHistoryClose()
    ---@return nil
    function Test:themeAwardHistoryClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        GL.Events:unregister(LOGOUT_LISTENER);

        for _, Stub in ipairs(Saved.Stubs) do
            Stub.Owner[Stub.key] = Stub.original;
        end

        local Overview = GL.Interface.Award.Overview;
        Overview:close();
        GL.DB.AwardHistory = Saved.OriginalHistory;
        Overview.Selected = Saved.OriginalSelected or {};

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end
--[[ GDKP OVERVIEW TEST HARNESS

Opens the real GDKP overview (Interface/GDKP/Overview.lua) with fake sessions: an active multi-auction session with
sales, pot adjustments and deleted entries, a locked session from another player, a deleted session and an empty one.
Your own sessions are hidden and left alone, chat announcements are dropped. Closing (or logging out) removes every
session made while the harness was open, including the ones you create yourself, and puts your active session back.
The fake sessions come with mutators and cut details for the cuts window, the locked one with gold trades as well.

/run Gargul.Test:themeGDKP()
/run Gargul.Test:themeGDKPClose()
/run Gargul.Test:themeGDKPCuts()
/run Gargul.Test:themeGDKPCutsClose()
/run Gargul.Test:themeGDKPLedger()
/run Gargul.Test:themeGDKPLedgerClose()
/run Gargul.Test:themeMailCuts()
/run Gargul.Test:themeMailCutsClose()
]]
do
    local UI = GL.UI; ---@type UI
    local GDKPSession = GL.GDKP.Session; ---@type GDKPSession
    local GDKPPot = GL.GDKP.Pot; ---@type GDKPPot
    local Overview = GL.Interface.GDKP.Overview; ---@type GDKPOverview
    local MailCuts = GL.Interface.GDKP.Distribute.MailCuts; ---@type MailCuts
    local FAKE_MAIL_TIMER = "GDKPHarnessFakeMail";
    local FAKE_MONEY = 100000000000;
    local MAIL_OUTCOMES = {
        { "arrives", "sent", },
        { "fails", "failed", },
        { "hits the mail limit", "cap", },
        { "no answer, gold never left", "silentKept", },
        { "no answer, gold came back", "silentBack", },
        { "no answer, cut gone", "silentGone", },
        { "no answer, other amount gone", "silentOther", },
        { "arrives, another mail too", "ambiguous", },
    };
    local fakeMoney = FAKE_MONEY;
    local mailOutcomeIndex = 1;
    local fakePoor = false;

    local ITEM_IDS = { 19019, 19364, 17076, 18814, 19137, 16922, 19347, 21126, 18832, 19348, 19375, 19406, };
    local SCENARIOS = { "Sessions", "No sessions", "Only an empty session", };
    local WINNERS = {
        { "Zhorax", "WARRIOR", }, { "Lunaria", "PRIEST", }, { "Kaelthos", "MAGE", }, { "Brakka", "SHAMAN", },
        { "Velyndra", "ROGUE", }, { "Thornak", "DRUID", }, { "Isolde", "PALADIN", }, { "Morgrim", "WARLOCK", },
        { "Fenwick", "HUNTER", },
    };
    local LOGOUT_LISTENER = "GDKPOverviewHarnessLogoutListener";

    ---@type table|nil Everything the harness changed, nil while it's closed
    local State;

    ---@type table|nil
    local Harness;

    ---@param Owner table
    ---@param key string
    ---@param replacement function
    ---@return nil
    local function stub(Owner, key, replacement)
        table.insert(State.Stubs, { Owner = Owner, key = key, original = rawget(Owner, key), });
        Owner[key] = replacement;
    end

    --- Remove every session that wasn't there when the harness opened and put the active session back
    ---
    ---@param Saved table
    ---@return nil
    local function restoreLedger(Saved)
        local Ledger = GL.DB.GDKP.Ledger or {};

        for ID in pairs(Ledger) do
            if (not Saved.OriginalIDs[ID]) then
                Ledger[ID] = nil;
            end
        end

        GL.DB.GDKP.activeSession = Saved.originalActive;
        GDKPSession.ItemHistory = {};
    end

    ---@param name string
    ---@param class string
    ---@return table
    local function player(name, class)
        return {
            class = class,
            name = name,
            realm = GL.User.realm,
            guid = GL.GDKP:playerGUID(name),
            uuid = name,
        };
    end

    ---@param Session table
    ---@param index number
    ---@param Details table
    ---@return nil
    local function addAuction(Session, index, Details)
        local ID = ("%s_%d"):format(Session.ID, index);
        local itemID = Details.itemID;
        local Item = GL:getCachedItem(itemID);

        Session.Auctions[ID] = {
            ID = ID,
            itemID = itemID,
            itemLink = Item and Item.link or nil,
            price = Details.price,
            note = Details.note,
            reason = Details.reason,
            manualAdjustment = Details.manualAdjustment,
            createdAt = Session.createdAt + index * 240,
            CreatedBy = Session.CreatedBy,
            Bids = Details.Bids or {},
            paid = Details.paid,
            Winner = Details.Winner,
            PreviousStates = Details.PreviousStates,
        };
    end

    --- A session with a sale for most winners, a couple of pot adjustments and deleted entries
    ---
    ---@param ID string
    ---@param title string
    ---@param createdAt number
    ---@param CreatedBy table
    ---@param Extra? table
    ---@return table
    local function buildSession(ID, title, createdAt, CreatedBy, Extra)
        local Constants = GL.Data.Constants.GDKP;
        local Session = {
            ID = ID,
            title = title,
            createdAt = createdAt,
            managementCut = 10,
            type = "multi",
            Auctions = {},
            CreatedBy = CreatedBy,
            Pot = {
                Mutators = {
                    Tanks = { name = "Tanks", percentage = "2", flat = "", autoApplyTo = "TANK", },
                    Healers = { name = "Healers", percentage = "1", flat = "", autoApplyTo = "HEALER", },
                    ["Raid lead"] = { name = "Raid lead", percentage = "", flat = "500", autoApplyTo = "SELF", },
                },
                DistributionDetails = {},
            },
        };

        -- Everyone gets a base cut, with some mutators and adjustments for the cuts window
        for index, Winner in ipairs(WINNERS) do
            Session.Pot.DistributionDetails[player(Winner[1], Winner[2]).guid] = {
                [Constants.baseMutatorIdentifier] = index ~= #WINNERS,
                Tanks = index == 1 or index == 7,
                Healers = index == 2 or index == 6,
                [Constants.adjustMutatorIdentifier] = index == 3 and "-50" or nil,
                [Constants.adjustPercentageMutatorIdentifier] = index == 5 and "-50" or nil,
            };
        end
        Session.Pot.DistributionDetails[player(GL.User.name, GL.User.class).guid] = {
            [Constants.baseMutatorIdentifier] = true,
            ["Raid lead"] = true,
        };

        for key, value in pairs(Extra or {}) do
            Session[key] = value;
        end

        return Session;
    end

    --- Trades, a mail and a deleted manual entry for the gold trades window
    ---
    ---@param Session table
    ---@return nil
    local function addGoldLedger(Session)
        local Constants = GL.Data.Constants.GDKP;
        local Entries = {
            { WINNERS[1], Constants.tradeIdentifier, 2500000, 0, },
            { WINNERS[1], Constants.tradeIdentifier, 0, 7500000, },
            { WINNERS[2], Constants.mailIdentifier, 1500000, 0, },
            { WINNERS[3], Constants.mutationIdentifier, 1000000, 0, true, },
            { WINNERS[3], Constants.tradeIdentifier, 0, 3000000, },
        };

        Session.GoldLedger = {};
        for index, Entry in ipairs(Entries) do
            local guid = player(Entry[1][1], Entry[1][2]).guid;
            local checksum = ("GargulTestTrade%d"):format(index);

            Session.GoldLedger[guid] = Session.GoldLedger[guid] or {};
            Session.GoldLedger[guid][checksum] = {
                createdAt = (Session.lockedAt or Session.createdAt) + index * 60,
                type = Entry[2],
                given = Entry[3],
                received = Entry[4],
                createdBy = GL.User.fqn,
                checksum = checksum,
                deletedAt = Entry[5] and (Session.lockedAt or Session.createdAt) + 3600 or nil,
            };
        end
    end

    ---@param Session table
    ---@param sales number
    ---@return nil
    local function fillSession(Session, sales)
        local adjustmentItemID = GL.Data.Constants.GDKP.potIncreaseItemID;
        local index = 0;

        for sale = 1, sales do
            local Winner = WINNERS[(sale % #WINNERS) + 1];
            local price = 500 + ((sale * 1337) % 40) * 250;
            local createdAt = Session.createdAt + (index + 1) * 240;
            local Bids = {};

            -- Every third sale went without bids, the others got outbid a few times before the winner's bid
            if (sale % 3 ~= 0) then
                local bidCount = sale == 1 and 12 or 1 + sale % 5;

                for bid = 1, bidCount do
                    local Bidder = bid == bidCount and Winner or WINNERS[((sale + bid) % #WINNERS) + 1];
                    local BidPlayer = player(Bidder[1], Bidder[2]);

                    table.insert(Bids, {
                        Bidder = BidPlayer,
                        bid = math.max(100, price - (bidCount - bid) * 250),
                        bidder = BidPlayer.guid,
                        createdAt = createdAt - (bidCount - bid) * 7,
                    });
                end
            end

            index = index + 1;
            addAuction(Session, index, {
                itemID = ITEM_IDS[(sale % #ITEM_IDS) + 1],
                price = price,
                paid = sale % 4 == 0 and price or nil,
                note = sale == 2 and "Paid by mail from an alt" or nil,
                Bids = Bids,
                Winner = player(Winner[1], Winner[2]),
            });
        end

        index = index + 1;
        addAuction(Session, index, {
            itemID = adjustmentItemID,
            manualAdjustment = true,
            price = 2500,
            note = "Guild bank contribution",
            Winner = player(WINNERS[1][1], WINNERS[1][2]),
        });

        index = index + 1;
        addAuction(Session, index, {
            itemID = adjustmentItemID,
            manualAdjustment = true,
            price = -750,
            Winner = player(WINNERS[2][1], WINNERS[2][2]),
        });

        index = index + 1;
        addAuction(Session, index, {
            itemID = ITEM_IDS[1],
            reason = "Wrong winner, sold again",
            PreviousStates = { { createdAt = Session.createdAt, price = 1200, CreatedBy = player(WINNERS[3][1], WINNERS[3][2]), }, },
        });
    end

    --- A raid of any size with a cut, sales and gold trades for everyone, for the full screen ledger
    ---
    ---@param Session table
    ---@param players number At most 81, the names have to stay unique
    ---@param sales number
    ---@return nil
    local function fillRaidSession(Session, players, sales)
        local Constants = GL.Data.Constants.GDKP;
        local Endings = { "", "dan", "mir", "wyn", "tho", "bel", "rik", "sha", "vex", };
        local Raid = {};

        Session.GoldLedger = {};
        for index = 1, players do
            local Base = WINNERS[(index - 1) % #WINNERS + 1];
            local ending = Endings[math.floor((index - 1) / #WINNERS) % #Endings + 1];
            local Raider = player((ending == "" and Base[1] or strsub(Base[1], 1, 5)) .. ending, Base[2]);
            local checksum = ("GargulTestRaidTrade%d"):format(index);

            Raid[index] = Raider;
            Session.Pot.DistributionDetails[Raider.guid] = { [Constants.baseMutatorIdentifier] = true, };

            -- Some paid for (a part of) their items, some already got (a part of) their cut
            if (index % 3 ~= 0) then
                Session.GoldLedger[Raider.guid] = {
                    [checksum] = {
                        createdAt = Session.createdAt + index * 60,
                        type = index % 5 == 0 and Constants.mailIdentifier or Constants.tradeIdentifier,
                        given = index % 5 == 0 and 12500000 or 0,
                        received = index % 5 == 0 and 0 or 25000000,
                        createdBy = GL.User.fqn,
                        checksum = checksum,
                    },
                };
            end
        end

        for sale = 1, sales do
            addAuction(Session, sale, {
                itemID = ITEM_IDS[(sale % #ITEM_IDS) + 1],
                price = 500 + ((sale * 1337) % 40) * 250,
                Winner = Raid[(sale * 7) % players + 1],
            });
        end

        addAuction(Session, sales + 1, {
            itemID = GL.Data.Constants.GDKP.potIncreaseItemID,
            manualAdjustment = true,
            price = -750,
            note = "Repairs and consumables",
            Winner = Raid[1],
        });
    end

    --- Put the fake sessions of the current scenario in the ledger
    ---
    ---@return nil
    local function applyData()
        restoreLedger(State);

        local scenario = SCENARIOS[State.scenarioIndex];
        local Ledger = GL.DB.GDKP.Ledger;
        local now = GetServerTime();
        local Me = player(GL.User.name, GL.User.class);
        Me.guild = GL:tableGet(GL.User, "Guild.name");

        GL.DB.GDKP.activeSession = nil;

        if (scenario == "No sessions") then
            return;
        end

        local Empty = buildSession("GargulTestEmpty", "Fresh session", now - 600, Me, { managementCut = 0, type = "single", });
        Ledger[Empty.ID] = Empty;

        if (scenario == "Only an empty session") then
            return;
        end

        local Active = buildSession("GargulTestActive", "Molten Core GDKP", now - 7200, Me);
        fillSession(Active, 24);
        Ledger[Active.ID] = Active;
        GL.DB.GDKP.activeSession = Active.ID;

        local Locked = buildSession("GargulTestLocked", "Blackwing Lair GDKP", now - 86400 * 3, player("Lunaria", "PRIEST"), { lockedAt = now - 86400 * 2, managementCut = 5, type = "single", });
        Locked.CreatedBy.guild = "Gold Diggers";
        fillSession(Locked, 9);
        addGoldLedger(Locked);
        Ledger[Locked.ID] = Locked;

        local Deleted = buildSession("GargulTestDeleted", "Onyxia GDKP", now - 86400 * 5, Me, { deletedAt = now - 3600, managementCut = 0, });
        fillSession(Deleted, 3);
        Ledger[Deleted.ID] = Deleted;

        -- The big raid should fit on one ledger page, the huge one needs several
        local Big = buildSession("GargulTestBig", "Naxxramas GDKP", now - 86400 * 7, Me, { lockedAt = now - 86400 * 6, });
        fillRaidSession(Big, 45, 180);
        Ledger[Big.ID] = Big;

        local Huge = buildSession("GargulTestHuge", "Everything GDKP", now - 86400 * 9, Me, { lockedAt = now - 86400 * 8, });
        fillRaidSession(Huge, 80, 900);
        Ledger[Huge.ID] = Huge;
    end

    --- Close the cuts and the ledger without going back to the overview
    ---
    ---@return nil
    local function closeViews()
        local Distribute = GL.Interface.GDKP.Distribute;

        GL.Interface.GDKP.LedgerList.openedViaOverview = false;
        GL.Interface.GDKP.LedgerList:close();

        Distribute.Overview.openedViaOverview = false;
        Distribute.Overview:close();
        Distribute.Export:close();
        GL.Interface.GDKP.GoldTrades.Overview:close();

        -- A fake mail on its way is answered with "failed" right away, nobody listens to its answer anymore
        MailCuts:close();
        GL:cancelTimer(FAKE_MAIL_TIMER);
        if (MailCuts.Current) then
            fakeMoney = MailCuts.Current.moneyBefore;
            MailCuts.Current.callback = function () end;
            MailCuts:resolve("failed");
        end
    end

    ---@param onShown? function Called once the overview is open
    ---@return nil
    local function showOverview(onShown)
        local ItemIDs = { GL.Data.Constants.GDKP.potIncreaseItemID, };
        for _, itemID in ipairs(ITEM_IDS) do
            table.insert(ItemIDs, itemID);
        end

        GL:onItemLoadDo(ItemIDs, function ()
            if (not State) then
                return;
            end

            closeViews();
            applyData();
            GL.Events:fire("GL.GDKP_ACTIVE_SESSION_CHANGED");
            Overview.selectedSession = nil;
            Overview:close();
            Overview:open();
            UI:flush();

            if (Harness and Overview.Window) then
                Test:linkHarness(Harness, Overview.Window);
            end

            if (onShown) then
                onShown();
            end
        end);
    end

    --- Open the cuts of a fake session the way the overview's Cuts button does
    ---
    ---@param sessionID string
    ---@return nil
    local function openCuts(sessionID)
        if (not GL.DB.GDKP.Ledger[sessionID]) then
            return;
        end

        closeViews();
        Overview:select(sessionID);
        Overview:openCuts();

        local Cuts = GL.Interface.GDKP.Distribute.Overview;
        if (Harness and Cuts.Window) then
            Test:linkHarness(Harness, Cuts.Window);
        end
    end

    --- Open the full screen ledger of a fake session the way the overview's Ledger button does
    ---
    ---@param sessionID string
    ---@return nil
    local function openLedger(sessionID)
        if (not GL.DB.GDKP.Ledger[sessionID]) then
            return;
        end

        closeViews();
        Overview:select(sessionID);
        Overview.Window:Hide();
        GL.Interface.GDKP.LedgerList:open(sessionID, true);

        -- There's no room next to a full screen window, so the controls go on top of it and move by themselves
        if (Harness) then
            Harness.LinkedTarget = Harness;
            Harness:ClearAllPoints();
            Harness:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 60);
            Harness:Raise();
        end
    end

    --- Open the mail cuts window of the raid of 45, in the middle of the screen since there's no mailbox
    ---
    ---@return nil
    local function openMailCuts()
        local Session = GL.DB.GDKP.Ledger.GargulTestBig;

        if (not Session) then
            return;
        end

        closeViews();
        Overview.Window:Hide();
        GL.DB.GDKP.activeSession = Session.ID;
        GDKPPot:calculateCuts(Session.ID);

        -- Two players with an earlier mail attempt
        local Players = {};
        for player in pairs(Session.Pot.Cuts) do
            if ((GDKPSession:copperOwedToPlayer(player, Session.ID) or 0) > 0) then
                table.insert(Players, player);
            end
        end
        table.sort(Players);

        Session.MailHistory = {};
        for index = 1, math.min(2, #Players) do
            Session.MailHistory[Players[index]] = {
                { timestamp = GetServerTime() - index * 600, message = ("Failed to send cut to %s"):format(Players[index]), },
            };
        end

        -- And one whose mail we couldn't confirm
        Session.PendingMails = {};
        if (Players[3]) then
            Session.PendingMails[Players[3]] = {
                copper = GDKPSession:copperOwedToPlayer(Players[3], Session.ID),
                createdAt = GetServerTime() - 300,
            };
        end

        fakeMoney = FAKE_MONEY;

        local Window = MailCuts:open();
        Window:ClearAllPoints();
        Window:SetPoint("CENTER", UIParent, "CENTER");

        if (Harness) then
            Test:linkHarness(Harness, Window);
        end
    end

    ---@return nil
    local function installStubs()
        local sessions = Overview.sessions;

        -- Nothing is ever mailed: the game's answer is faked after a second, the "no answer" ones wait for the timeout
        stub(MailCuts, "host", function () end);
        stub(MailCuts, "mailboxOpen", function ()
            return true;
        end);
        stub(MailCuts, "money", function ()
            return fakePoor and 0 or fakeMoney;
        end);
        stub(MailCuts, "dispatch", function (Self, _, copper)
            local outcome = MAIL_OUTCOMES[mailOutcomeIndex][2];
            local moneyBefore = fakeMoney;
            if (outcome == "silentOther") then
                fakeMoney = fakeMoney - math.floor(copper / 2);
            elseif (outcome ~= "silentKept") then
                fakeMoney = fakeMoney - copper - 30;
            end

            if (outcome == "ambiguous") then
                Self:otherMailSent();
            end

            GL:after(1, FAKE_MAIL_TIMER, function ()
                if (outcome == "sent" or outcome == "ambiguous") then
                    Self:mailEvent("MAIL_SUCCESS");

                    -- The game answers the other mail too
                    if (outcome == "ambiguous") then
                        Self:mailEvent("MAIL_SUCCESS");
                    end
                elseif (outcome == "failed" or outcome == "cap") then
                    fakeMoney = moneyBefore;

                    if (outcome == "cap" and Self.Current) then
                        Self.Current.capReached = true;
                        Self.Current.reason = _G.ERR_MAIL_REACHED_CAP or "Mail limit reached";
                    end

                    Self:mailEvent("MAIL_FAILED");
                elseif (outcome == "silentBack") then
                    fakeMoney = moneyBefore;
                end
            end);

            return true;
        end);

        -- Only the fake sessions (and the ones made while testing) show up
        stub(Overview, "sessions", function (Self)
            local Result = {};

            for _, Entry in ipairs(sessions(Self)) do
                if (not State.OriginalIDs[Entry.ID]) then
                    table.insert(Result, Entry);
                end
            end

            return Result;
        end);

        local sendChatMessage = GL.sendChatMessage;
        stub(GL, "sendChatMessage", function (Self, message, chatType, language, channel, stw, pretend)
            if (pretend) then
                return sendChatMessage(Self, message, chatType, language, channel, stw, pretend);
            end
        end);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("GDKPOverviewTestHarness"):title("GDKP overview test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeGDKPClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Reset overview", function ()
            showOverview();
        end);

        local Scenario = button("", function ()
            State.scenarioIndex = State.scenarioIndex % #SCENARIOS + 1;
            showOverview();
            Window:refreshLabels();
        end);

        button("Simulate a group of 25", function ()
            Test:simulateGroup(25);
            Overview:refresh();
            GL.Interface.GDKP.Distribute.Overview:refresh();
        end);

        -- The first sale of the active session has a long bid history
        local function openEntry(Panel)
            if (not Overview.isVisible or not GL.DB.GDKP.Ledger.GargulTestActive) then
                return;
            end

            Overview:select("GargulTestActive");
            Panel:draw("GargulTestActive", "GargulTestActive_1");
        end

        button("Open entry details", function ()
            openEntry(GL.Interface.GDKP.AuctionDetails);
        end);

        button("Edit entry", function ()
            openEntry(GL.Interface.GDKP.EditAuction);
        end);

        button("Import session", function ()
            GL.Interface.GDKP.Import:open();
        end);

        button("Export session", function ()
            if (GL.DB.GDKP.Ledger.GargulTestActive) then
                GL.Interface.GDKP.Export:open("GargulTestActive");
            end
        end);

        button("Open cuts", function ()
            openCuts("GargulTestActive");
        end);

        button("Open cuts of locked session", function ()
            openCuts("GargulTestLocked");
        end);

        button("Mail cuts", openMailCuts);

        local MailOutcome = button("", function ()
            mailOutcomeIndex = mailOutcomeIndex % #MAIL_OUTCOMES + 1;
            Window:refreshLabels();
        end);

        local Poor = button("", function ()
            fakePoor = not fakePoor;
            Window:refreshLabels();
        end);

        button("Ledger: active session", function ()
            openLedger("GargulTestActive");
        end);

        button("Ledger: 45 players, 180 sales", function ()
            openLedger("GargulTestBig");
        end);

        button("Ledger: 80 players, 900 sales", function ()
            openLedger("GargulTestHuge");
        end);

        button("Ledger: empty session", function ()
            openLedger("GargulTestEmpty");
        end);

        button("Gold trades", function ()
            if (GL.DB.GDKP.Ledger.GargulTestLocked) then
                GL.Interface.GDKP.GoldTrades.Overview:open("GargulTestLocked", player(WINNERS[1][1], WINNERS[1][2]).guid);
            end
        end);

        button("Export cuts", function ()
            local sessionID = GL.Interface.GDKP.Distribute.Overview.sessionID or "GargulTestActive";

            if (GL.DB.GDKP.Ledger[sessionID]) then
                GDKPPot:calculateCuts(sessionID);
                GL.Interface.GDKP.Distribute.Export:open(sessionID);
            end
        end);

        function Window:refreshLabels()
            Scenario:text(SCENARIOS[State.scenarioIndex]);
            MailOutcome:text(("Next mail: %s"):format(MAIL_OUTCOMES[mailOutcomeIndex][1]));
            Poor:text(("Gold: %s"):format(fakePoor and "none" or "plenty"));
        end

        return Window;
    end

    --- Open the real overview with fake sessions (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeGDKP()
    ---@param onShown? function Called once the overview is open
    ---@return nil
    function Test:themeGDKP(onShown)
        self:themeGDKPClose();

        GL.DB.GDKP.Ledger = GL.DB.GDKP.Ledger or {};

        State = {
            Stubs = {},
            OriginalIDs = {},
            originalActive = GL.DB.GDKP.activeSession,
            originalSelected = Overview.selectedSession,
            scenarioIndex = 1,
            startedSimulation = not groupMembersOverridden,
        };

        for ID in pairs(GL.DB.GDKP.Ledger) do
            State.OriginalIDs[ID] = true;
        end

        -- A reload while testing must not save the fake sessions
        GL.Events:register(LOGOUT_LISTENER, "PLAYER_LOGOUT", function ()
            if (State) then
                restoreLedger(State);
            end
        end);

        ITEM_IDS = self:realItemIDs(#ITEM_IDS, ITEM_IDS);
        installStubs();

        Harness = Harness or buildHarness();
        Harness:refreshLabels();
        Harness:Show();
        showOverview(onShown);
        UI:flush();
    end

    --- The GDKP harness, opened on the cuts of the active fake session
    ---
    ---@test /run Gargul.Test:themeGDKPCuts()
    ---@return nil
    function Test:themeGDKPCuts()
        self:themeGDKP(function ()
            openCuts("GargulTestActive");
        end);
    end

    ---@test /run Gargul.Test:themeGDKPCutsClose()
    ---@return nil
    function Test:themeGDKPCutsClose()
        self:themeGDKPClose();
    end

    --- The GDKP harness, opened on the full screen ledger of a raid of 45
    ---
    ---@test /run Gargul.Test:themeGDKPLedger()
    ---@return nil
    function Test:themeGDKPLedger()
        self:themeGDKP(function ()
            openLedger("GargulTestBig");
        end);
    end

    ---@test /run Gargul.Test:themeGDKPLedgerClose()
    ---@return nil
    function Test:themeGDKPLedgerClose()
        self:themeGDKPClose();
    end

    --- The GDKP harness, opened on the mail cuts window of the raid of 45
    ---
    ---@test /run Gargul.Test:themeMailCuts()
    ---@return nil
    function Test:themeMailCuts()
        self:themeGDKP(openMailCuts);
    end

    ---@test /run Gargul.Test:themeMailCutsClose()
    ---@return nil
    function Test:themeMailCutsClose()
        self:themeGDKPClose();
    end

    ---@test /run Gargul.Test:themeGDKPClose()
    ---@return nil
    function Test:themeGDKPClose()
        if (not State) then
            return;
        end

        -- Cleared first so a late item load does nothing
        local Saved = State;
        State = nil;

        closeViews();
        Overview:close();
        GL.Interface.GDKP.Import:close();
        GL.Interface.GDKP.Export:close();

        for _, Stub in ipairs(Saved.Stubs) do
            Stub.Owner[Stub.key] = Stub.original;
        end

        restoreLedger(Saved);
        GL.Events:unregister(LOGOUT_LISTENER);
        GL.Events:fire("GL.GDKP_ACTIVE_SESSION_CHANGED");
        Overview.selectedSession = Saved.originalSelected;

        if (Saved.startedSimulation and groupMembersOverridden) then
            self:stopGroupSimulation();
        end

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ GARGUL MASTER LOOT TEST HARNESS

Opens the real Gargul Master Loot windows (Interface/GargulMasterLoot/) with fake data: the assign window
with a simulated group, the opt-in popup, a warning and the roster check. Nothing is assigned, removed or saved.

/run Gargul.Test:themeGargulMasterLoot()
/run Gargul.Test:themeGargulMasterLootClose()
]]
do
    local UI = GL.UI; ---@type UI
    local SESSION_ID = "Test.themeGargulMasterLoot";

    local Harness;

    --- Show the assign window with a fresh fake roll, the harness moves next to it
    ---
    ---@param seconds number
    ---@return nil
    local function previewAssign(seconds)
        Test:previewGargulMasterLootAssign(25, seconds);

        local Window = GL.Interface.GargulMasterLoot.Assign.Window;
        if (Window and Window:IsShown()) then
            Test:linkHarness(Harness, Window);
        end
    end

    ---@param masterLooterInGuild boolean
    ---@return nil
    local function previewOptIn(masterLooterInGuild)
        local setting = "GargulMasterLoot.autoAcceptFromGuild";
        local autoAccept = GL.Settings:get(setting);

        GL.Interface.GargulMasterLoot.OptIn:show({
            sessionID = SESSION_ID,
            masterLooter = GL.User.name,
            masterLooterInGuild = masterLooterInGuild,
        }, function (accepted)
            GL.Settings:set(setting, autoAccept);
            GL:success("Master loot test: " .. (accepted and "accepted" or "declined"));
        end);
    end

    ---@return nil
    local function previewWarnings()
        local Popup = GL.Interface.GargulMasterLoot.ViolationPopup;
        local itemID = Test:realItemIDs(1, { 19019, })[1];

        GL:onItemLoadDo(itemID, function (Details)
            Popup:report({ name = "Brakkus", reason = "rolled Need", itemLink = Details and Details.link, });
            Popup:report({ name = "Velyssa", reason = "left the group", });
        end);
    end

    ---@return nil
    local function previewRosterCheck()
        local NotReady = {
            { name = "Brakkus", classFile = "WARRIOR", online = true, status = "waiting", },
            { name = "Gorrak", classFile = "HUNTER", online = true, status = "prompted", },
            { name = "Velyssa", classFile = "PRIEST", online = true, status = "declined", },
            { name = "Kaelith", classFile = "MAGE", online = true, status = "outdated", },
            { name = "Mirelle", classFile = "DRUID", online = true, status = "mismatch", },
            { name = "Thornax", classFile = "ROGUE", online = true, status = "busy", },
            { name = "Zulmara", classFile = "SHAMAN", online = false, },
        };

        local answer = function (text)
            return function () GL:success("Master loot test: " .. text); end;
        end;

        GL.Interface.GargulMasterLoot.RosterCheck:show(NotReady, {
            remove = answer("remove them"),
            retry = answer("check again"),
            cancel = answer("cancel"),
        });
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("GargulMasterLootTestHarness"):title("Master loot test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeGargulMasterLootClose();
        end);

        local function button(label, onClick)
            return UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Assign window", function () previewAssign(60); end);
        button("Assign, almost out of time", function () previewAssign(14); end);
        button("Opt-in", function () previewOptIn(false); end);
        button("Opt-in from guild member", function () previewOptIn(true); end);
        button("Warnings", previewWarnings);
        button("Roster check", previewRosterCheck);

        return Window;
    end

    ---@test /run Gargul.Test:themeGargulMasterLoot()
    ---@return nil
    function Test:themeGargulMasterLoot()
        if (GL.GargulMasterLoot.Mode:isActive() or GL.GargulMasterLoot.Mode.Check) then
            GL:warning("Stop Gargul Master Loot first, the test fakes its players");
            return;
        end

        Harness = Harness or buildHarness();
        Harness:Show();
        previewAssign(60);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeGargulMasterLootClose()
    ---@return nil
    function Test:themeGargulMasterLootClose()
        if (not Harness or not Harness:IsShown()) then
            return;
        end

        local Interface = GL.Interface.GargulMasterLoot;

        if (GMLPreview) then
            self:stopGargulMasterLootAssignPreview();
        end

        Interface.OptIn:hide(SESSION_ID);
        Interface.RosterCheck:hide();
        Interface.ViolationPopup.Violations = {};
        if (Interface.ViolationPopup.Window) then
            Interface.ViolationPopup.Window:Hide();
        end

        Harness:Hide();
        Test:themeRestore();
    end
end

--[[ QUICK START TEST HARNESS

Opens the real quick start guide (Interface/Onboarding.lua). Switching the language only reports what would
happen (no reload) and picking a theme in the guide isn't saved. Closing restores the theme.

/run Gargul.Test:themeOnboarding()
/run Gargul.Test:themeOnboardingClose()
]]
do
    local UI = GL.UI; ---@type UI
    local Onboarding = GL.Interface.Onboarding; ---@type OnboardingInterface

    ---@type table|nil
    local State;
    local Harness;

    ---@return table
    local function buildHarness()
        local Window = UI.Window("OnboardingTestHarness"):title("Quick start test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeOnboardingClose();
        end);

        UI.Button(Window.Body):text("Previous slide"):onClick(function ()
            Onboarding:showSlide(Onboarding.currentSlide - 1);
        end);
        UI.Button(Window.Body):text("Next slide"):onClick(function ()
            Onboarding:showSlide(Onboarding.currentSlide + 1);
        end);
        UI.Button(Window.Body):text("Restart"):onClick(function ()
            Onboarding:open();
        end);

        return Window;
    end

    --- Open the guide with the language and theme pickers in preview mode
    ---
    ---@test /run Gargul.Test:themeOnboarding()
    ---@return nil
    function Test:themeOnboarding()
        self:themeOnboardingClose();

        State = {
            theme = UI:theme().name,
            applyLocale = Onboarding.applyLocale,
            changeTheme = Onboarding.changeTheme,
        };

        Onboarding.applyLocale = function (Self, locale)
            GL:success(("Quick start preview: the chat language would change to %s and reload"):format(locale));
            Self.pendingLocale = nil;
            Self:refreshControls();
            Self:showSlide(2);
        end;
        Onboarding.changeTheme = function (_, name)
            UI:activateTheme(name);
        end;

        Harness = Harness or buildHarness();
        Onboarding:open();

        Test:linkHarness(Harness, Onboarding.Window);
        Harness:Show();
        UI:flush();
    end

    ---@test /run Gargul.Test:themeOnboardingClose()
    ---@return nil
    function Test:themeOnboardingClose()
        if (not State) then
            return;
        end

        local Saved = State;
        State = nil;

        Onboarding.applyLocale = Saved.applyLocale;
        Onboarding.changeTheme = Saved.changeTheme;
        Onboarding:close();
        UI:activateTheme(Saved.theme);

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ BONUS FEATURES TEST HARNESS

Opens the real bonus features window (Interface/BonusFeatures.lua) with every status on, off or your own.
Clicking a tile opens the real feature. Closing restores the statuses and the theme.

/run Gargul.Test:themeBonusFeatures()
/run Gargul.Test:themeBonusFeaturesClose()
]]
do
    local UI = GL.UI; ---@type UI
    local BonusFeatures = GL.Interface.BonusFeatures; ---@type BonusFeaturesInterface
    local L = Gargul_L;

    ---@type table|nil
    local State;
    local Harness;

    -- What tiles with a status other than on or off show in the "Everything on" scenario
    local FAKE_STATUSES = {
        gear = { "12/25", "default", (L["Gear known for %s of %s players"]):format(12, 25), },
        priority = { (L["%d items"]):format(148), "default", },
        version = { L["Update"], "danger", L["Update Gargul!"], },
    };

    ---@param scenario string on, off or own
    ---@return nil
    local function show(scenario)
        BonusFeatures.status = function (Self, Feature)
            if (scenario == "own" or not Feature.status) then
                return State.status(Self, Feature);
            end

            local Fake = FAKE_STATUSES[Feature.command];
            if (scenario == "on") then
                if (Fake) then
                    return unpack(Fake);
                end

                return L["On"], "success";
            end

            if (not Fake) then
                return L["Off"], "default";
            end
        end;

        BonusFeatures:open();
        BonusFeatures:refreshTiles(BonusFeatures.Grid.Tiles);
        UI:flush();
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("BonusFeaturesTestHarness"):title("Bonus features test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeBonusFeaturesClose();
        end);

        UI.Button(Window.Body):text("Everything on"):onClick(function ()
            show("on");
        end);
        UI.Button(Window.Body):text("Everything off"):onClick(function ()
            show("off");
        end);
        UI.Button(Window.Body):text("Your own"):onClick(function ()
            show("own");
        end);

        return Window;
    end

    --- Open the bonus features with every status shown
    ---
    ---@test /run Gargul.Test:themeBonusFeatures()
    ---@return nil
    function Test:themeBonusFeatures()
        self:themeBonusFeaturesClose();

        State = {
            theme = UI:theme().name,
            status = BonusFeatures.status,
        };

        Harness = Harness or buildHarness();
        show("on");

        Test:linkHarness(Harness, BonusFeatures.Window);
        Harness:Show();
        UI:flush();
    end

    ---@test /run Gargul.Test:themeBonusFeaturesClose()
    ---@return nil
    function Test:themeBonusFeaturesClose()
        if (not State) then
            return;
        end

        local Saved = State;
        State = nil;

        BonusFeatures.status = Saved.status;
        BonusFeatures:close();
        UI:activateTheme(Saved.theme);

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ THEME TUNER

Sliders and dropdowns for the theme's tokens (font sizes, spacing, radii, fonts) and every number or token key
in its component styles. Every open Gargul window restyles live, so open other theme harnesses next to it.
Nothing is saved: closing (or a /reload) restores the theme. "Show changes" lists the edits as Lua.

/run Gargul.Test:themeTuner()
/run Gargul.Test:themeTunerClose()
]]
do
    local UI = GL.UI; ---@type UI

    local TUNER = "Tuner";
    local LABEL_WIDTH = 130;
    local TOKEN_SECTIONS = {
        { value = "size", text = "Font sizes", },
        { value = "space", text = "Spacing", },
        { value = "radius", text = "Radii", },
        { value = "font", text = "Fonts", },
    };
    local FONT_KEYS = { "regular", "bold", "glyph", };
    local FONT_FILES = {
        { value = "Interface\\AddOns\\Gargul\\Assets\\Fonts\\Inter-Regular.ttf", text = "Inter", },
        { value = "Interface\\AddOns\\Gargul\\Assets\\Fonts\\Inter-SemiBold.ttf", text = "Inter SemiBold", },
        { value = "Fonts\\FRIZQT__.TTF", text = "Friz Quadrata", },
        { value = "Fonts\\ARIALN.TTF", text = "Arial Narrow", },
        { value = "Fonts\\MORPHEUS.TTF", text = "Morpheus", },
        { value = "Fonts\\SKURRI.TTF", text = "Skurri", },
    };
    local FONT_FLAGS = {
        { value = "", text = "None", },
        { value = "OUTLINE", text = "Outline", },
        { value = "THICKOUTLINE", text = "Thick outline", },
    };

    ---@type table|nil { original, base, section, Tokens, Components, }, nil while closed
    local State;
    local Harness, Preview, Changes;
    local applyQueued = false;

    --[[ HELPERS ]]

    ---@param Root table
    ---@param Path string[]
    ---@return table|nil
    local function nodeAt(Root, Path)
        local Node = Root;

        for _, key in ipairs(Path) do
            if (type(Node) ~= "table") then
                return nil;
            end

            Node = Node[key];
        end

        return type(Node) == "table" and Node or nil;
    end

    --- The table at Path, created on the way
    ---@param Root table
    ---@param Path string[]
    ---@return table
    local function branch(Root, Path)
        local Node = Root;

        for _, key in ipairs(Path) do
            Node[key] = Node[key] or {};
            Node = Node[key];
        end

        return Node;
    end

    ---@param Source table
    ---@return string[]
    local function sortedKeys(Source)
        local Keys = {};

        for key in pairs(Source) do
            table.insert(Keys, key);
        end

        table.sort(Keys, function (a, b)
            return tostring(a) < tostring(b);
        end);

        return Keys;
    end

    --- Keys of a token group, smallest value first
    ---@param Group table
    ---@return string[]
    local function keysByValue(Group)
        local Keys = sortedKeys(Group);

        table.sort(Keys, function (a, b)
            if (Group[a] == Group[b]) then
                return a < b;
            end

            return Group[a] < Group[b];
        end);

        return Keys;
    end

    --- Options for a field that holds a token key ("md", "card", "bold"), nil when it isn't one
    ---@param Theme table
    ---@param key string
    ---@param value string
    ---@return table|nil
    local function tokenOptions(Theme, key, value)
        local lower = strlower(key);
        local Options = {};

        if (lower == "font") then
            for _, fontKey in ipairs(FONT_KEYS) do
                table.insert(Options, { value = fontKey, text = fontKey, });
            end

            return Theme.font[value] and Options or nil;
        end

        local group = (strfind(lower, "radius") and "radius")
            or (strfind(lower, "size") and "size")
            or ((strfind(lower, "padding") or strfind(lower, "gap") or strfind(lower, "spacing")) and "space");

        if (not group or Theme[group][value] == nil) then
            return nil;
        end

        for _, tokenKey in ipairs(keysByValue(Theme[group])) do
            table.insert(Options, { value = tokenKey, text = ("%s (%d)"):format(tokenKey, Theme[group][tokenKey]), });
        end

        return Options;
    end

    ---@param key string
    ---@param value number
    ---@return number, number, number
    local function numberRange(key, value)
        if (value <= 1 and (value ~= math.floor(value) or strfind(strlower(key), "alpha") or strfind(key, "At$"))) then
            return 0, 1, .01;
        end

        if (value ~= math.floor(value)) then
            return 0, math.max(20, value * 2), .1;
        end

        return 0, math.max(20, value * 2), 1;
    end

    ---@param Node table
    ---@param indent string
    ---@return string
    local function serialize(Node, indent)
        local Lines = {};

        for _, key in ipairs(sortedKeys(Node)) do
            local value = Node[key];

            if (type(value) == "table") then
                local inner = serialize(value, indent .. "    ");

                if (inner ~= "") then
                    table.insert(Lines, ("%s%s = {\n%s%s},"):format(indent, key, inner, indent));
                end
            else
                table.insert(Lines, ("%s%s = %s,"):format(indent, key, type(value) == "string" and ("%q"):format(value) or tostring(value)));
            end
        end

        return #Lines > 0 and table.concat(Lines, "\n") .. "\n" or "";
    end

    --[[ THEME ]]

    ---@return nil
    local function applyEdits()
        applyQueued = false;

        if (not State) then
            return;
        end

        local Definition = {
            extends = State.base,
            components = function ()
                return State.Components;
            end,
        };

        for group, Values in pairs(State.Tokens) do
            Definition[group] = Values;
        end

        UI:registerTheme(TUNER, Definition);
        UI:activateTheme(TUNER);
    end

    --- Restyling everything is heavy, so at most once per frame while dragging
    ---@return nil
    local function queueApply()
        if (applyQueued) then
            return;
        end

        applyQueued = true;
        C_Timer.After(0, applyEdits);
    end

    --[[ CONTROLS ]]

    --- A labeled slider or dropdown bound to one theme value
    ---@param Section table
    ---@param Spec table { label, Path, key, isComponent, min, max, step, Options, }
    ---@return nil
    local function addControl(Section, Spec)
        local Row = UI.Row(Section):gap("sm");
        local Label = UI.Text(Row):text(Spec.label):width(LABEL_WIDTH);
        local Control;

        local function baseValue()
            local Node = nodeAt(UI:resolvedTheme(State.base), Spec.Path);

            return Node and Node[Spec.key];
        end

        local function edits()
            return Spec.isComponent and State.Components or State.Tokens;
        end

        local function change(_, value)
            local isBase = value == baseValue();

            branch(edits(), Spec.Path)[Spec.key] = not isBase and value or nil;
            Label:color(isBase and "text" or "accent");
            queueApply();
        end

        if (Spec.Options) then
            Control = UI.Select(Row):options(Spec.Options):grow():onChange(change);
        else
            Control = UI.Slider(Row):range(Spec.min, Spec.max, Spec.step):grow():onChange(change);
        end

        table.insert(Section.Controls, function ()
            local Node = nodeAt(edits(), Spec.Path);
            local edited = Node and Node[Spec.key];

            Control:value(edited == nil and baseValue() or edited);
            Label:color(edited == nil and "text" or "accent");
        end);
    end

    --- A control for every number and token key in a component style, nested styles (button variants) after
    ---@param Section table
    ---@param Theme table
    ---@param Path string[]
    ---@param prefix string
    ---@return nil
    local function addComponentControls(Section, Theme, Path, prefix)
        local Style = nodeAt(Theme, Path);
        local Keys = sortedKeys(Style);

        for _, key in ipairs(Keys) do
            local value = Style[key];
            local Spec = { label = prefix .. key, Path = Path, key = key, isComponent = true, };

            if (type(value) == "number") then
                Spec.min, Spec.max, Spec.step = numberRange(key, value);
                addControl(Section, Spec);
            elseif (type(value) == "string") then
                Spec.Options = tokenOptions(Theme, key, value);

                if (Spec.Options) then
                    addControl(Section, Spec);
                end
            end
        end

        -- Lists are colors or shadow layers, skip those
        for _, key in ipairs(Keys) do
            local value = Style[key];

            if (type(value) == "table" and value[1] == nil) then
                local Child = { unpack(Path), };
                table.insert(Child, key);
                addComponentControls(Section, Theme, Child, prefix .. key .. ".");
            end
        end
    end

    ---@param name string A token group or component name
    ---@return table
    local function buildSection(name)
        local Theme = UI:resolvedTheme(State.base);
        local Section = UI.Stack(Harness.Sections):gap("xs");
        Section.Controls = {};

        if (name == "size" or name == "space") then
            for _, key in ipairs(keysByValue(Theme[name])) do
                addControl(Section, { label = key, Path = { name, }, key = key, min = name == "size" and 6 or 0, max = 32, step = 1, });
            end
        elseif (name == "radius") then
            -- Only radii the theme already uses have textures
            local Seen, Options = {}, {};
            for _, key in ipairs(keysByValue(Theme.radius)) do
                local radius = Theme.radius[key];

                if (not Seen[radius]) then
                    Seen[radius] = true;
                    table.insert(Options, { value = radius, text = tostring(radius), });
                end
            end

            for _, key in ipairs(keysByValue(Theme.radius)) do
                addControl(Section, { label = key, Path = { "radius", }, key = key, Options = Options, });
            end
        elseif (name == "font") then
            for _, key in ipairs(FONT_KEYS) do
                local Options = { unpack(FONT_FILES), };
                local known = false;

                for _, Option in ipairs(Options) do
                    known = known or Option.value == Theme.font[key];
                end

                if (not known) then
                    table.insert(Options, 1, { value = Theme.font[key], text = "Theme font", });
                end

                addControl(Section, { label = key, Path = { "font", }, key = key, Options = Options, });
            end

            addControl(Section, { label = "flags", Path = { "font", }, key = "flags", Options = FONT_FLAGS, });
        else
            addComponentControls(Section, Theme, { name, }, "");
        end

        if (#Section.Controls == 0) then
            UI.Text(Section):text("Only colors here, nothing to tune"):color("muted");
        end

        return Section;
    end

    --[[ WINDOWS ]]

    ---@return table
    local function buildChanges()
        local Window = UI.Window("ThemeTunerChanges"):title("Theme changes"):width(420);
        Window.Output = UI.TextArea(Window.Body):height(320);

        return Window;
    end

    ---@return nil
    local function showChanges()
        local tokens = serialize(State.Tokens, "");
        local components = serialize(State.Components, "");

        Changes = Changes or buildChanges();
        Changes.Output:text((tokens == "" and components == "") and "No changes" or ("-- Tokens\n%s\n-- components\n%s"):format(tokens, components));
        Changes:ClearAllPoints();
        Changes:SetPoint("TOPLEFT", Preview, "TOPRIGHT", 12, 0);
        Changes:Show();
        UI:flush();
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("ThemeTunerHarness"):title("Theme tuner"):width(340);
        Window.SectionCache = {};
        Window:onClose(function ()
            Test:themeTunerClose();
        end);

        local BaseRow = UI.Row(Window.Body):gap("sm");
        UI.Text(BaseRow):text("Base theme"):font("bold"):width(LABEL_WIDTH);
        Window.Base = UI.Select(BaseRow):grow();

        local SectionRow = UI.Row(Window.Body):gap("sm");
        UI.Text(SectionRow):text("Section"):font("bold"):width(LABEL_WIDTH);
        Window.Section = UI.Select(SectionRow):grow();

        Window.Sections = UI.Stack(Window.Body);

        local Actions = UI.Row(Window.Body):gap("sm");
        UI.Button(Actions):text("Reset section"):grow(true, 0):onClick(function ()
            local Edits = Window.SectionCache[State.base .. "/" .. State.section].isToken and State.Tokens or State.Components;

            Edits[State.section] = nil;
            Window:showSection(State.section);
            applyEdits();
        end);
        UI.Button(Actions):text("Reset all"):grow(true, 0):onClick(function ()
            State.Tokens, State.Components = {}, {};
            Window:showSection(State.section);
            applyEdits();
        end);
        UI.Button(Actions):text("Show changes"):variant("primary"):grow(true, 0):onClick(showChanges);

        ---@param name string
        ---@return nil
        function Window:showSection(name)
            State.section = name;

            for _, Section in pairs(self.SectionCache) do
                Section:shown(false);
            end

            local cacheKey = State.base .. "/" .. name;
            local Section = self.SectionCache[cacheKey];

            if (not Section) then
                Section = buildSection(name);
                Section.isToken = name == strlower(name);
                self.SectionCache[cacheKey] = Section;
            end

            for _, sync in ipairs(Section.Controls) do
                sync();
            end

            Section:shown(true);
            self.Section:value(name);
        end

        --- Start over from another theme, the panel itself stays in that theme so it doesn't move while you drag
        ---@param name string
        ---@return nil
        function Window:setBase(name)
            State.base = name;
            State.Tokens, State.Components = {}, {};

            for _, Part in ipairs({ self, self.Body, self.Actions, self.CompactActions, }) do
                Part:pinTheme(name);
            end

            local Theme = UI:resolvedTheme(name);
            local Options, Known = {}, {};

            for _, Option in ipairs(TOKEN_SECTIONS) do
                table.insert(Options, Option);
                Known[Option.value] = true;
            end

            for _, key in ipairs(sortedKeys(Theme)) do
                if (type(Theme[key]) == "table" and strmatch(key, "^%u")) then
                    table.insert(Options, { value = key, text = key, });
                    Known[key] = true;
                end
            end

            self.Base:value(name);
            self.Section:options(Options);
            self:showSection(Known[State.section] and State.section or "size");
            applyEdits();
        end

        Window.Base:onChange(function (_, name)
            Window:setBase(name);
        end);
        Window.Section:onChange(function (_, name)
            Window:showSection(name);
        end);

        return Window;
    end

    ---@return table
    local function buildPreview()
        local Window = UI.Window("ThemeTunerPreview"):title("Theme preview"):width(360);
        local Body = Window.Body;
        Window:onClose(function ()
            Test:themeTunerClose();
        end);

        for _, key in ipairs({ "xs", "sm", "md", "lg", "xl", }) do
            UI.Text(Body):size(key):text(("%s: The quick brown fox jumps over the lazy dog"):format(key));
        end

        local Buttons = UI.Row(Body):gap("sm");
        UI.Button(Buttons):text("Default");
        UI.Button(Buttons):text("Primary"):variant("primary");
        UI.Button(Buttons):text("Disabled"):enabled(false);
        UI.Button(Buttons):variant("outline"):glyph("plus"):size(22, 22);
        UI.Button(Buttons):variant("ghost"):glyph("menu"):size(22, 22);
        UI.Button(Buttons):variant("link"):text("Link");

        local Toggles = UI.Row(Body):gap("lg");
        UI.Checkbox(Toggles):text("Checked"):checked(true);
        UI.Checkbox(Toggles):text("Unchecked");

        local Fields = UI.Row(Body):gap("sm");
        UI.Input(Fields):placeholder("Input"):grow();
        UI.Select(Fields):options({ { value = 1, text = "Select", }, { value = 2, text = "Another option", }, }):value(1);

        UI.Slider(Body):range(0, 100, 1):value(60);

        local Disabled = UI.Row(Body):gap("sm");
        UI.Select(Disabled):options({ { value = 1, text = "Disabled", }, }):value(1):enabled(false);
        UI.Slider(Disabled):range(0, 100, 1):value(60):grow():enabled(false);

        local Chips = UI.Row(Body):gap("xs");
        for _, Chip in ipairs({ { "Tag", "default", }, { "SR", "sr", }, { "TMB", "tmb", }, { "HR", "hr", }, { "Prio", "prio", }, { "BoE", "boe", }, }) do
            UI.Chip(Chips):text(Chip[1]):variant(Chip[2]);
        end

        UI.ProgressBar(Body):value(.6);

        local Card = UI.Card(Body):padding("md"):gap("md");
        UI.ItemIcon(Card):item(19364):size(36, 36);
        local Info = UI.Stack(Card):gap("xxs"):grow();
        UI.Text(Info):font("bold"):themeColor("quality", "epic"):text("Ashkandi, Greatsword of the Brotherhood");
        UI.Text(Info):size("sm"):color("muted"):text("Two-Hand  ·  Sword  ·  Item level 77");

        UI.List(Body)
            :rowBuilder(function (Row)
                Row.Label = UI.Text(Row);
                Row.Label:SetPoint("LEFT", Row, "LEFT", 12, 0);
            end)
            :rowFiller(function (Row, name)
                Row.Label:text(name);
            end)
            :maxRows(4)
            :items({ "Brakkus", "Velyssa", "Kaelith", "Mirelle", "Thornax", "Zulmara", });

        return Window;
    end

    --- Open the tuner and a preview of every widget (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeTuner()
    ---@return nil
    function Test:themeTuner()
        self:themeTunerClose();
        UI:theme();

        State = { original = UI.themeName, section = "size", Tokens = {}, Components = {}, };

        Preview = Preview or buildPreview();
        Harness = Harness or buildHarness();

        local Themes = {};
        for _, name in ipairs(UI:themes()) do
            if (name ~= TUNER) then
                table.insert(Themes, { value = name, text = name, });
            end
        end

        Harness.Base:options(Themes);
        Harness:setBase(State.original);

        Preview:ClearAllPoints();
        Preview:SetPoint("TOPLEFT", UIParent, "CENTER", 6, 280);
        Preview:Show();
        Test:linkHarness(Harness, Preview);
        Harness:Show();
        UI:flush();
    end

    ---@test /run Gargul.Test:themeTunerClose()
    ---@return nil
    function Test:themeTunerClose()
        if (not State) then
            return;
        end

        local original = State.original;
        State = nil;

        Harness:Hide();
        Preview:Hide();

        if (Changes) then
            Changes:Hide();
        end

        UI:registerTheme(TUNER, nil);
        UI:activateTheme(original);
    end
end

--[[ SIDE PANELS TEST HARNESS

Shows the panels that stick to game windows (GDKP trade details, loot hotkeys, assignment reminder), the
trade gold warning and the Announce Trade checkbox on a stand-in window. Nothing is traded or saved.

/run Gargul.Test:themeSidePanels()
/run Gargul.Test:themeSidePanelsClose()
]]
do
    local UI = GL.UI; ---@type UI

    local Harness, Host, Warning, AnnounceBar, SavedSettings;

    local function hidePanels()
        GL.Interface.GDKP.TradePanel:close();
        GL.Interface.ShortcutKeysLegend:close();
        GL.Interface.ReminderToAssignLootUsingGargul:close();
        Warning:Hide();
    end

    ---@param balance number In copper, positive means we owe them
    local function showTrade(balance)
        hidePanels();
        GL.Interface.GDKP.TradePanel:open({
            balance = balance,
            cut = 12500000,
            spent = 45000000,
            given = 0,
            received = 30000000,
            copyable = true,
            onExclude = function (excluded)
                GL:success("Side panel test: exclude " .. tostring(excluded));
            end,
            onGoldTrades = function ()
                GL:success("Side panel test: gold trades");
            end,
        }, Host);
    end

    local function build()
        Host = UI.Window("SidePanelsTestHost"):title("Stand-in for a game window"):width(340);
        UI.Text(Host.Body):text("The panels stick to the right of the trade and loot windows."):wrap(true):color("muted");
        UI.Spacer(Host.Body):size(1, 160);
        Host:onClose(function ()
            Test:themeSidePanelsClose();
        end);

        Warning = GL.TradeWindow:createGoldWarning(Host);
        Warning:SetPoint("BOTTOM", Host, "BOTTOM", 0, 40);
        Warning:SetFrameLevel(Host:GetFrameLevel() + 10);

        -- Roughly where the game puts its Trade button, the label has to make room for it
        AnnounceBar = GL.TradeWindow:createAnnounceBar(Host);
        UI.Button(Host):text("Trade"):size(85, 22):point("BOTTOMRIGHT", -84, 4);

        Harness = UI.Window("SidePanelsTestHarness"):title("Side panels test"):width(220);
        Test:themeSelector(Harness.Body);
        Harness:onClose(function ()
            Test:themeSidePanelsClose();
        end);

        local function button(label, onClick)
            return UI.Button(Harness.Body):text(label):onClick(onClick);
        end

        button("Trade: you owe them", function ()
            showTrade(8750000);
        end);
        button("Trade: they owe you", function ()
            showTrade(-32500000);
        end);
        button("Trade: settled", function ()
            showTrade(0);
        end);
        button("Gold warning", function ()
            Warning:Show();
            Warning:message(GL:copperToMoneyTexture(8750000));
        end);
        button("Gold warning, long name", function ()
            Warning:Show();
            Warning:message(("You are giving: %s to Averylongname-Some Long Realm"):format(GL:copperToMoneyTexture(1234567890)));
        end);
        button("Announce Trade: long label", function ()
            local short, long = Gargul_L["Announce Trade"], "Announce a very long trade label";
            local isLong = AnnounceBar.CheckBox.Label:GetText() == long;

            AnnounceBar.CheckBox:text(isLong and short or long);
            AnnounceBar:fitWidth();
        end);
        button("Loot hotkeys", function ()
            hidePanels();
            GL.Interface.ShortcutKeysLegend:draw(Host);
        end);
        button("Assignment reminder", function ()
            hidePanels();
            GL.Interface.ReminderToAssignLootUsingGargul:draw(Host);
        end);
    end

    ---@test /run Gargul.Test:themeSidePanels()
    ---@return nil
    function Test:themeSidePanels()
        if (not Harness) then
            build();
        end

        -- Right-clicking a panel turns it off for real, put that back on close
        SavedSettings = SavedSettings or {
            legend = GL.Settings:get("ShortcutKeys.showLegend"),
            reminder = GL.Settings:get("ExportingLoot.showLootAssignmentReminder"),
        };

        Host:Show();
        Harness:Show();
        UI:flush();
        Test:linkHarness(Harness, Host);
        showTrade(8750000);
    end

    ---@test /run Gargul.Test:themeSidePanelsClose()
    ---@return nil
    function Test:themeSidePanelsClose()
        if (not Harness) then
            return;
        end

        hidePanels();
        Host:Hide();
        Harness:Hide();

        if (SavedSettings) then
            GL.Settings:set("ShortcutKeys.showLegend", SavedSettings.legend);
            GL.Settings:set("ExportingLoot.showLootAssignmentReminder", SavedSettings.reminder);
            SavedSettings = nil;
        end

        Test:themeRestore();
    end
end

--[[ PRICE IMPORTER

/run Gargul.Test:themeImportPrices()
/run Gargul.Test:themeImportPricesClose()

The /gl importprices window with a controls window. Importing runs for real, your own prices come back
on close and on logout.
]]
do
    local UI = GL.UI; ---@type UI

    local LOGOUT_LISTENER = "ImportPricesTestHarnessLogoutListener";
    local ITEM_IDS = { 19019, 19364, 18832, 17182, 19137, 18803, 17076, 18814, };

    local Harness;
    local OriginalPrices;

    ---@param text? string
    ---@return nil
    local function openImporter(text)
        local Importer = GL.Interface.GDKP.ImportPrices;

        Importer:close();
        Importer:draw();
        Test:linkHarness(Harness, Importer.Window);

        if (text) then
            Importer.Input:text(text);
            Importer:update(text);
        end
    end

    ---@return string
    local function fakeData()
        local Lines = { "ItemID,Minimum,Increment", };

        for index, itemID in ipairs(Test:realItemIDs(#ITEM_IDS, ITEM_IDS)) do
            tinsert(Lines, ("%s,%s,%s"):format(itemID, index * 500, index * 50));
        end

        tinsert(Lines, "not a line");

        return table.concat(Lines, "\n");
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("ImportPricesTestHarness"):title("Price importer test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeImportPricesClose();
        end);

        local function button(label, onClick)
            UI.Button(Window.Body):text(label):onClick(onClick);
        end

        button("Open importer", function () openImporter(); end);
        button("Importer with fake data", function () openImporter(fakeData()); end);
        button("Importer with broken data", function () openImporter("Item;Price"); end);

        return Window;
    end

    ---@return nil
    local function restorePrices()
        GL.Settings:set("GDKP.SettingsPerItem", OriginalPrices, true);
    end

    ---@test /run Gargul.Test:themeImportPrices()
    ---@return nil
    function Test:themeImportPrices()
        self:themeImportPricesClose();

        OriginalPrices = GL.GDKP:itemPrices();

        -- Something to replace, so the confirmation shows up
        GL.Settings:set("GDKP.SettingsPerItem", { ["19019"] = { minimum = 100, increment = 10, }, }, true);
        GL.Events:register(LOGOUT_LISTENER, "PLAYER_LOGOUT", restorePrices);

        Harness = Harness or buildHarness();
        Harness:Show();
        openImporter(fakeData());
        UI:flush();
    end

    ---@test /run Gargul.Test:themeImportPricesClose()
    ---@return nil
    function Test:themeImportPricesClose()
        if (not OriginalPrices) then
            return;
        end

        -- An unanswered question would otherwise change your own prices
        local Importer = GL.Interface.GDKP.ImportPrices;
        for _, Dialog in ipairs(GL.Interface.Dialogs.PopupDialog.Windows) do
            if (Dialog.Question:getText() == Importer.Definition.confirmation) then
                Dialog:Hide();
            end
        end

        Importer:close();
        restorePrices();
        OriginalPrices = nil;
        GL.Events:unregister(LOGOUT_LISTENER);

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ SETTINGS WINDOW

/run Gargul.Test:themeSettings()
/run Gargul.Test:themeSettingsClose()

The /gl settings window with fake item prices (your own, for all versions and remembered) and buttons that
jump to pages and searches. Every change saves for real while testing, your GDKP settings, item prices,
Gargul Master Loot rules, PackMule rules, Auto roll profiles and highlight colors come back on close and on logout.
]]
do
    local UI = GL.UI; ---@type UI

    local LOGOUT_LISTENER = "SettingsTestHarnessLogoutListener";
    local ITEM_IDS = { 19019, 19364, 18832, 17182, 19137, 18803, 17076, 18814, 19347, 19348, 18816, 17063, };
    local RULE_KEYS = {
        "PackMule.Profiles", "PackMule.activeProfile", "AutoRoll.Profiles", "AutoRoll.activeProfile",
        "GargulMasterLoot.QualityActions", "GargulMasterLoot.ItemRules", "HighlightColors",
    };

    local Harness;
    local OriginalSettings, OriginalPrices, OriginalRules;

    ---@param count number Extra remembered prices
    ---@return table
    local function fakePrices(count)
        local Prices = {};

        for index, itemID in ipairs(Test:realItemIDs(#ITEM_IDS, ITEM_IDS)) do
            Prices[tostring(itemID)] = {
                minimum = index * 500,
                increment = index * 50,
                fixed = index <= 6 or nil,
                allVersions = index <= 2 or nil,
            };
        end

        -- Item IDs that don't need to exist, names load in (or show as #ID)
        for index = 1, count or 0 do
            Prices[tostring(40000 + index)] = { minimum = index * 10, increment = 5, };
        end

        return Prices;
    end

    ---@return nil
    local function restore()
        if (not OriginalSettings) then
            return;
        end

        GL.Settings.Active.GDKP = OriginalSettings;
        GL.Settings:set("GDKP.SettingsPerItem", OriginalPrices, true);
        GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");

        for _, key in ipairs(RULE_KEYS) do
            local value = OriginalRules[key];
            GL.Settings:set(key, type(value) == "table" and GL:cloneTable(value) or value);
        end
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("SettingsTestHarness"):title("Settings window test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeSettingsClose();
        end);

        local SettingsWindow = GL.Interface.SettingsWindow;
        local function button(label, onClick)
            UI.Button(Window.Body):text(label):onClick(function ()
                onClick();
                Test:linkHarness(Window, SettingsWindow.Window);
            end);
        end

        button("Bidding page", function () SettingsWindow:open("gdkpBidding"); end);
        button("Queue page", function () SettingsWindow:open("gdkpQueue"); end);
        button("Prices page", function () SettingsWindow:open("gdkpPrices"); end);
        button("Cuts page (mutators)", function () SettingsWindow:open("gdkpCuts"); end);
        button("Jump to outbid sound", function () SettingsWindow:open("GDKP.outbidSound"); end);
        button("Search: outbid", function () SettingsWindow:open("outbid"); end);
        button("Search: BOE (hidden option)", function () SettingsWindow:open("boe"); end);
        button("Search: hotkeys", function () SettingsWindow:open("hotkeys"); end);
        button("Search: packmule", function () SettingsWindow:open("packmule"); end);
        button("Search: autoloot", function () SettingsWindow:open("autoloot"); end);
        button("Which one do I need page", function () SettingsWindow:open("lootGuide"); end);
        button("Gargul Master Loot page", function () SettingsWindow:open("gmlSettings"); end);
        button("PackMule page", function () SettingsWindow:open("autoLoot"); end);
        button("Auto roll page", function () SettingsWindow:open("autoRoll"); end);
        button("Loot highlighting page", function () SettingsWindow:open("highlighting"); end);
        button("Looting page", function () SettingsWindow:open("looting"); end);
        button("Language and theme page", function () SettingsWindow:open("language"); end);
        button("Search: nothing found", function () SettingsWindow:open("qwertyuiop"); end);
        button("300 remembered prices", function ()
            GL.Settings:set("GDKP.SettingsPerItem", fakePrices(300), true);
            GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
            SettingsWindow:open("gdkpPrices");
        end);
        button("No prices", function ()
            GL.Settings:set("GDKP.SettingsPerItem", {}, true);
            GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
            SettingsWindow:open("gdkpPrices");
        end);
        button("Needs a reload notice", function () SettingsWindow:needsReload(); end);

        return Window;
    end

    ---@test /run Gargul.Test:themeSettings()
    ---@return nil
    function Test:themeSettings()
        self:themeSettingsClose();

        OriginalSettings = GL:cloneTable(GL.Settings.Active.GDKP or {});
        OriginalPrices = GL.GDKP:itemPrices();
        OriginalRules = {};
        for _, key in ipairs(RULE_KEYS) do
            local value = GL.Settings:get(key);
            OriginalRules[key] = type(value) == "table" and GL:cloneTable(value) or value;
        end
        GL.Settings.Active.GDKP = GL:cloneTable(OriginalSettings);
        GL.Settings:set("GDKP.SettingsPerItem", fakePrices(0), true);
        GL.Events:register(LOGOUT_LISTENER, "PLAYER_LOGOUT", restore);

        Harness = Harness or buildHarness();
        Harness:Show();
        GL.Interface.SettingsWindow:open("gdkpPrices");
        Test:linkHarness(Harness, GL.Interface.SettingsWindow.Window);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeSettingsClose()
    ---@return nil
    function Test:themeSettingsClose()
        if (not OriginalSettings) then
            return;
        end

        GL.Interface.SettingsWindow:close();
        restore();
        OriginalSettings, OriginalPrices, OriginalRules = nil, nil, nil;
        GL.Events:unregister(LOGOUT_LISTENER);

        if (Harness) then
            Harness:Hide();
        end

        Test:themeRestore();
    end
end

--[[ PROFILER

/run Gargul.Test:themeProfiler()
/run Gargul.Test:themeProfilerClose()

The real profiler window with a controls window, it shows your actual CPU and memory usage.
]]
do
    local UI = GL.UI; ---@type UI

    local Harness, wasEnabled;

    ---@return nil
    local function showProfiler()
        GL.Profiler:draw();
        Test:linkHarness(Harness, GL.Profiler.Window);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("ProfilerTestHarness"):title("Profiler test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeProfilerClose();
        end);

        UI.Button(Window.Body):text("Show profiler"):onClick(showProfiler);

        return Window;
    end

    ---@test /run Gargul.Test:themeProfiler()
    ---@return nil
    function Test:themeProfiler()
        Harness = Harness or buildHarness();

        -- Closing the profiler turns its setting off, put that back on close
        if (wasEnabled == nil) then
            wasEnabled = GL.Settings:get("profilerEnabled") and true or false;
        end

        Harness:Show();
        showProfiler();
        UI:flush();
    end

    ---@test /run Gargul.Test:themeProfilerClose()
    ---@return nil
    function Test:themeProfilerClose()
        if (wasEnabled == nil) then
            return;
        end

        Harness:Hide();
        GL.Settings:set("profilerEnabled", wasEnabled);

        if (wasEnabled) then
            GL.Profiler:draw();
        else
            GL.Profiler:close();
        end

        wasEnabled = nil;
        Test:themeRestore();
    end
end

--[[ ITEM TOOLTIPS

/run Gargul.Test:themeItemTooltips()
/run Gargul.Test:themeItemTooltipsClose()

Runs the real item tooltip providers on fake data. The fakes only exist while the tooltip is being built.
]]
do
    local UI = GL.UI; ---@type UI

    local ITEM_ID = 19019;
    local ITEM_LINK = ("|cffff8000|Hitem:%d::::::::|h[Thunderfury]|h|r"):format(ITEM_ID);
    local CLASSES = { aldric = "warrior", mira = "priest", thessa = "mage", borin = "paladin", kessa = "rogue", };

    local Harness, Preview;

    ---@param Scenario table
    ---@return table Sections
    local function buildWithFakes(Scenario)
        local Originals = {};
        local function fake(Object, key, value)
            table.insert(Originals, { Object, key, rawget(Object, key), });
            rawset(Object, key, value);
        end

        local function returns(value)
            return function () return value; end;
        end

        local Forced = {
            ["SoftRes.enableTooltips"] = true,
            ["GDKP.showHistoryOnTooltip"] = true,
            ["TMB.showItemInfoOnTooltips"] = true,
            ["TMB.showPrioListInfoOnTooltips"] = true,
            ["TMB.showWishListInfoOnTooltips"] = true,
            ["TMB.hideWishListInfoIfPriorityIsPresent"] = false,
            ["TMB.showEntriesWhenSolo"] = true,
            ["TMB.showRaidGroup"] = true,
            ["TMB.maximumNumberOfTooltipEntries"] = Scenario.limit or 10,
        };
        local getSetting = GL.Settings.get;
        fake(GL.Settings, "get", function (Self, key, default)
            if (Forced[key] ~= nil) then
                return Forced[key];
            end

            return getSetting(Self, key, default);
        end);

        local now = GetServerTime();
        local getFromDB = GL.DB.get;
        fake(GL.DB, "get", function (Self, key, default)
            if (key == "AwardHistory") then
                return Scenario.Awards and {
                    { itemID = ITEM_ID, timestamp = now - 60, awardedTo = "Aldric", received = true, OS = true, GDKPCost = 1200, GDKPSession = "fake", checksum = "fake", },
                    { itemID = ITEM_ID, timestamp = now - 30, awardedTo = "Mira", received = false, BRCost = 10, },
                } or {};
            elseif (key == "GDKP.Ledger.fake.Auctions") then
                return { { awardChecksum = "fake", Bids = { { bid = 1200, bidder = "Aldric", }, { bid = 1100, bidder = "Thessa", }, }, }, };
            elseif (key == "TMB.RaidGroups") then
                return { "Team A", "Team B", };
            end

            return getFromDB(Self, key, default);
        end);

        fake(GL.Player, "classByName", function (_, name, default)
            return CLASSES[strlower(tostring(name))] or default;
        end);

        fake(GL.SoftRes, "IDIsHardReserved", returns(Scenario.hardReserved or false));
        fake(GL.SoftRes, "getHardReserveDetailsByID", function ()
            return "Borin", "Reserved for the raid's main tank, don't roll on this one";
        end);
        fake(GL.SoftRes, "byItemLink", returns(Scenario.Reserves or {}));
        fake(GL.SoftRes, "getPlayerClass", function (_, name)
            return CLASSES[strlower(name)] or 0;
        end);

        local Entries = Scenario.Entries or {};
        fake(GL.TMB, "available", returns(Scenario.Entries ~= nil));
        fake(GL.TMB, "byItemID", returns(CopyTable(Entries)));
        fake(GL.TMB, "tierByItemID", returns(Scenario.tier or ""));
        fake(GL.TMB, "noteByItemID", returns(Scenario.note or ""));
        fake(GL.TMB, "source", returns(Scenario.source or "TMB"));
        fake(GL.TMB, "shouldOnlyIncludeRaiders", returns(false));
        fake(GL.TMB, "wasImportedFromDFT", returns(Scenario.source == "DFT"));
        fake(GL.TMB, "wasImportedFromCPR", returns(false));
        fake(GL.TMB, "wasImportedFromRRobin", returns(Scenario.source == "RRobin"));
        fake(GL.TMB, "groupByPlayerName", function (_, name)
            return 1, strlower(name):find("aldric") and "Team A" or "Team B";
        end);

        local Boosts = Scenario.Boosts or {};
        local Details = {};
        for name in pairs(Boosts) do
            Details[name] = {};
        end
        fake(GL.BoostedRolls, "enabled", returns(true));
        fake(GL.BoostedRolls, "available", returns(true));
        fake(GL.BoostedRolls, "importedFromSoftres", returns(Scenario.softresBoosts or false));
        fake(GL.BoostedRolls, "MaterializedData", { DetailsByPlayerName = Details, });
        fake(GL.BoostedRolls, "itemBonusOnWin", function (_, name)
            return Boosts[strlower(name)] or 0;
        end);
        fake(GL.BoostedRolls, "pointsForItem", function (_, name)
            return 100 + (Boosts[strlower(name)] or 0);
        end);

        fake(GL.LootPriority, "getPriority", returns(Scenario.Priority));

        fake(GL.GDKP.Session, "itemHistory", returns(Scenario.sold and { timesSold = 4, lastSoldPrice = 1200, averageSaleValue = 950, }));
        fake(GL.GDKP, "settingsForItemID", returns({ minimum = 500, increment = 50, }));
        fake(GL.GDKP.Auction, "concernsManualAdjustment", returns(false));

        local success, result = pcall(GL.ItemTooltip.build, GL.ItemTooltip, ITEM_LINK);

        for index = #Originals, 1, -1 do
            local Object, key, value = unpack(Originals[index], 1, 3);
            rawset(Object, key, value);
        end

        assert(success, result);
        return result;
    end

    local Wishes = {
        { character = "aldric", prio = 1, type = GL.Data.Constants.tmbTypePrio, },
        { character = "kessa(os)", prio = 2, type = GL.Data.Constants.tmbTypePrio, },
        { character = "mira", prio = 1, type = GL.Data.Constants.tmbTypeWish, },
        { character = "thessa", prio = 3, type = GL.Data.Constants.tmbTypeWish, },
    };

    local SCENARIOS = {
        {
            label = "Everything",
            Awards = true,
            Reserves = { "aldric", "aldric", "mira", },
            softresBoosts = true,
            Boosts = { aldric = 20, },
            Entries = Wishes,
            tier = "S",
            note = "Main tanks first",
            Priority = { "Aldric", "Holy Paladin, Rogue", },
            sold = true,
        },
        { label = "Hard-reserved", hardReserved = true, },
        { label = "Boosted rolls", Boosts = { aldric = 40, mira = 20, thessa = 10, }, },
        {
            label = "DFT prio list",
            source = "DFT",
            Entries = { { character = "aldric", prio = 80, }, { character = "kessa(os)", prio = 40, }, },
        },
        {
            label = "RRobin",
            source = "RRobin",
            Entries = { { character = "aldric", prio = 12, }, { character = "mira", prio = 11, }, { character = "thessa", prio = 5, }, },
        },
        {
            label = "Long lists",
            limit = 2,
            Reserves = { "aldric", "mira", "thessa", "borin", "kessa", },
            Entries = Wishes,
        },
    };

    ---@param Scenario table
    ---@return nil
    local function show(Scenario)
        local Sections = buildWithFakes(Scenario);

        Preview:SetOwner(UIParent, "ANCHOR_NONE");
        Preview:ClearAllPoints();
        Preview:SetPoint("TOPLEFT", UIParent, "CENTER", 0, 200);
        Preview:ClearLines();
        Preview:SetText("Thunderfury (preview)", unpack(UI:theme().quality.legendary));
        GL.ItemTooltip:render(Preview, Sections);
        Preview:Show();

        Test:linkHarness(Harness, Preview);
    end

    ---@return table
    local function buildHarness()
        local Window = UI.Window("ItemTooltipTestHarness"):title("Tooltip test"):width(220);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeItemTooltipsClose();
        end);

        for _, Scenario in ipairs(SCENARIOS) do
            UI.Button(Window.Body):text(Scenario.label):onClick(function () show(Scenario); end);
        end

        return Window;
    end

    ---@test /run Gargul.Test:themeItemTooltips()
    ---@return nil
    function Test:themeItemTooltips()
        Harness = Harness or buildHarness();

        if (not Preview) then
            Preview = CreateFrame("GameTooltip", "GargulUI_ItemTooltipPreview", UIParent, "GameTooltipTemplate");
            Preview:SetMovable(true);
        end

        Harness:Show();
        show(SCENARIOS[1]);
        UI:flush();
    end

    ---@test /run Gargul.Test:themeItemTooltipsClose()
    ---@return nil
    function Test:themeItemTooltipsClose()
        if (not Harness or not Harness:IsShown()) then
            return;
        end

        Harness:Hide();
        Preview:Hide();
        Test:themeRestore();
    end
end

--[[ THEME OVERVIEW

Opens the settings and a set of windows from the harnesses above at once, spread out over the screen without their
controls, to see what a theme looks like or to take screenshots. The roll and the auctions run for 5 minutes.
Your own data, window positions and scales come back on close.

/run Gargul.Test:themeOverview()
/run Gargul.Test:themeOverviewClose()
]]
do
    local UI = GL.UI; ---@type UI

    local SECONDS = 300;
    local GAP = 24; -- At least this much between windows, they get smaller when it doesn't fit
    local TIMER = "ThemeOverviewArrange";
    local MAX_ATTEMPTS = 25;

    local Panel, LinkAlert;
    local trackerWasExpanded;
    local fittedScale = 1;

    -- Left to right, top to bottom
    local COLUMNS = {
        {
            function () return GL.Interface.SettingsWindow.Window; end,
            function () return GL.Interface.RaidGroups.Window; end,
        },
        {
            function () return GL.Interface.GDKP.MultiAuction.Client.Window; end,
            function () return GL.Interface.Award.Overview.Window; end,
        },
        {
            function () return GL.RollerUI.Frame; end,
            function () return GL.Interface.GDKP.Bidder.Frame; end,
            function () return GL.Interface.TradeTime.Overview.Frame; end,
            function () return LinkAlert; end,
            function () return Panel; end,
        },
    };

    ---@param callback function
    ---@return nil
    local function forEachWindow(callback)
        for _, Column in ipairs(COLUMNS) do
            for _, getWindow in ipairs(Column) do
                local Window = getWindow();

                if (Window) then
                    callback(Window);
                end
            end
        end
    end

    --- Spread the windows that are open over the screen
    ---
    ---@return string layout Changes when a window opened or got another size
    local function arrange()
        local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight();
        local Columns, Sizes = {}, {};
        local totalWidth, scale = 0, 1;

        for _, Windows in ipairs(COLUMNS) do
            local Column = { width = 0, height = 0, };

            for _, getWindow in ipairs(Windows) do
                local Window = getWindow();

                if (Window and Window:IsShown()) then
                    table.insert(Column, Window);
                    Column.width = math.max(Column.width, Window:GetWidth());
                    Column.height = Column.height + Window:GetHeight();
                end
            end

            if (Column[1]) then
                table.insert(Columns, Column);
                table.insert(Sizes, ("%d:%d:%d"):format(#Column, Column.width, Column.height));
                totalWidth = totalWidth + Column.width;
                scale = math.min(scale, (screenHeight - GAP * (#Column + 1)) / Column.height);
            end
        end

        if (not Columns[1]) then
            return "";
        end

        scale = math.min(scale, (screenWidth - GAP * (#Columns + 1)) / totalWidth);

        -- Texts are measured again at the new scale, which can change the sizes it was based on: only ever go down, in steps,
        -- or the windows keep resizing back and forth
        fittedScale = math.min(fittedScale, math.floor(scale * 50) / 50);
        scale = fittedScale;

        local columnGap = (screenWidth - totalWidth * scale) / (#Columns + 1);
        local left = columnGap;

        for _, Column in ipairs(Columns) do
            local gap = (screenHeight - Column.height * scale) / (#Column + 1);
            local top = screenHeight - gap;

            for _, Window in ipairs(Column) do
                local x = left + (Column.width - Window:GetWidth()) * scale / 2;

                -- Our windows do this themselves, the alert is a plain frame
                if (Window == LinkAlert and math.abs(Window:GetScale() - scale) > .001) then
                    UI:remeasure(Window);
                end

                Window:SetScale(scale);
                Window:ClearAllPoints();
                Window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, top / scale);
                top = top - Window:GetHeight() * scale - gap;
            end

            left = left + Column.width * scale + columnGap;
        end

        -- Drawn glyphs are sized in screen pixels
        for Widget in pairs(UI.Widgets) do
            if (Widget.GlyphBars and Widget:IsVisible()) then
                Widget:restyle();
            end
        end

        return table.concat(Sizes, " ");
    end

    --- Items load one by one and texts get their height a frame later, so keep going until every window is there
    --- and nothing changes anymore
    ---
    ---@return nil
    local function arrangeWhenReady()
        local attempts = 0;
        local previous;
        fittedScale = 1;

        GL:interval(.2, TIMER, function ()
            local allShown = true;
            attempts = attempts + 1;

            forEachWindow(function (Window)
                if (Window.isCompact) then
                    Window:compact(false);
                end
            end);

            local layout = arrange();

            for _, Column in ipairs(COLUMNS) do
                for _, getWindow in ipairs(Column) do
                    local Window = getWindow();
                    allShown = allShown and Window ~= nil and Window:IsShown();
                end
            end

            if (attempts >= MAX_ATTEMPTS or (allShown and layout == previous)) then
                GL:cancelTimer(TIMER);
            end

            previous = layout;
        end);
    end

    --- The real softres link alert, in a frame of our own: the game fades and places its own alerts
    ---
    ---@return nil
    local function showLinkAlert()
        local Alerts = GL.Interface.Alerts;
        local fire = Alerts.fire;
        local Details;

        Alerts.fire = function (_, _, Captured)
            Details = Captured;
        end;
        GL.Interface.SoftRes.LinkAlert:show("https://softres.it/raid/abc123", GL.User.fqn);
        Alerts.fire = fire;

        if (not LinkAlert) then
            LinkAlert = CreateFrame("Button", nil, UIParent);
            LinkAlert:Hide();
            LinkAlert:SetFrameStrata("FULLSCREEN_DIALOG");
            LinkAlert:SetMovable(true);
            LinkAlert:RegisterForDrag("LeftButton");
            LinkAlert:SetScript("OnDragStart", LinkAlert.StartMoving);
            LinkAlert:SetScript("OnDragStop", LinkAlert.StopMovingOrSizing);
            LinkAlert.Content = UI.Alert(LinkAlert);
            LinkAlert:SetScript("OnEnter", function () LinkAlert.Content:highlight(true); end);
            LinkAlert:SetScript("OnLeave", function () LinkAlert.Content:highlight(false); end);
        end

        LinkAlert:SetScript("OnClick", Details.onClick);
        LinkAlert.Content:icon(Details.icon):title(Details.title):message(Details.message):hint(Details.hint);
        LinkAlert:Show();
    end

    ---@return table
    local function buildPanel()
        local Window = UI.Window("ThemeOverviewTestHarness"):title("Theme overview"):width(300);
        Test:themeSelector(Window.Body);
        Window:onClose(function ()
            Test:themeOverviewClose();
        end);

        -- Windows don't have the same size in every theme
        Window:onThemeChange(arrangeWhenReady);

        UI.Button(Window.Body):text("Start over"):tooltip("New rolls, bids and 5 minutes on the clock"):onClick(function ()
            Test:themeOverview();
        end);
        UI.Button(Window.Body):text("Hide this panel")
            :tooltip("For screenshots. Open or close the theme overview in /gl t to get it back or to stop")
            :onClick(function ()
                Window:Hide();
                arrange();
            end);

        return Window;
    end

    --- Open every window with fake data (re-run to start over)
    ---
    ---@test /run Gargul.Test:themeOverview()
    ---@return nil
    function Test:themeOverview()
        if (not self.overviewIsOpen) then
            self.overviewIsOpen = true;
            trackerWasExpanded = GL.RollerUI.rollTrackerExpanded;
        end

        GL.Interface.Tests.Window:hide();
        GL.RollerUI.rollTrackerExpanded = true;

        GL.Interface.SettingsWindow:open("rollWindow");
        self:themeRaidGroups();
        self:themeMultiAuction(SECONDS);
        self:themeAwardHistory();
        self:themeRoller(SECONDS);
        self:themeBidder(SECONDS, self:realItemIDs(2, { 19364, 19019, })[2]); -- Not the item that's rolled for
        self:themeTradeTimers();
        showLinkAlert();

        Panel = Panel or buildPanel();
        Panel:Show();
        UI:flush();
        arrangeWhenReady();
    end

    ---@test /run Gargul.Test:themeOverviewClose()
    ---@return nil
    function Test:themeOverviewClose()
        if (not self.overviewIsOpen) then
            return;
        end

        self.overviewIsOpen = false;
        GL:cancelTimer(TIMER);

        GL.Interface.SettingsWindow:close();
        self:themeRaidGroupsClose();
        self:themeMultiAuctionClose();
        self:themeAwardHistoryClose();
        self:themeRollerClose();
        self:themeBidderClose();
        self:themeTradeTimersClose();
        GL.RollerUI.rollTrackerExpanded = trackerWasExpanded;

        forEachWindow(function (Window)
            if (Window == LinkAlert or Window == Panel) then
                Window:Hide();
                return;
            end

            Window:SetScale(Window:savedScale());
            UI:restorePosition(Window, Window.identifier);

            if (Window.minimizedKey) then
                Window:compact(GL.Settings:get(Window.minimizedKey));
            end
        end);

        self:themeRestore();
    end
end

--[[ TEST WINDOW ENTRIES

Everything the /gl t window lists below the E2E scenarios. Every UI test harness and every test or tool that
runs without arguments gets an entry here: label, description, open and (if it has one) close.
]]
Test.Harnesses = {
    { label = "Theme overview", description = "Settings, raid groups, multi-auction, award history, roll, bid and trade timer windows and an alert, spread out for screenshots. Fake data only, but settings you change are saved and roll buttons do a real /roll", open = function () Test:themeOverview(); end, close = function () Test:themeOverviewClose(); end, },
    { label = "Dialogs", description = "Every popup dialog with fake data, nothing is applied when you answer", open = function () Test:themeDialogs(); end, close = function () Test:themeDialogsClose(); end, },
    { label = "Alerts", description = "Every Gargul alert with fake data, nothing is sent or saved. Clicking an alert opens the real window or link", open = function () Test:themeAlerts(); end, close = function () Test:themeAlertsClose(); end, },
    { label = "Roll window", description = "The roll window with fake rolls, loot council votes and roll buttons", open = function () Test:themeRoller(); end, close = function () Test:themeRollerClose(); end, },
    { label = "Bid window", description = "The GDKP bid window with a fake auction, nothing is sent to chat", open = function () Test:themeBidder(); end, close = function () Test:themeBidderClose(); end, },
    { label = "Auctioneer", description = "The GDKP auctioneer and its queue with items from your bags and fake bids. Auctions run locally: nothing is sent to chat, awarded or stored, your queue comes back on close", open = function () Test:themeAuctioneer(); end, close = function () Test:themeAuctioneerClose(); end, },
    { label = "Raider queue", description = "The GDKP queue raiders see, with items from your bags. Prebids and hidden items stay local, your queue comes back on close", open = function () Test:themeBidderQueue(); end, close = function () Test:themeBidderQueueClose(); end, },
    { label = "Multi-auction", description = "The multi-auction bid window (/gl bid) as auctioneer or raider, with items from your bags and simulated bids. Bids, closing and awarding stay local: nothing is sent, awarded or stored", open = function () Test:themeMultiAuction(); end, close = function () Test:themeMultiAuctionClose(); end, },
    { label = "Multi-auction setup", description = "The multi-auction setup (/gl ma) for a fake session, filled from your bags, plus the broadcast progress. Starting only prints what would be auctioned, nothing is sent or stored", open = function () Test:themeMultiAuctionSetup(); end, close = function () Test:themeMultiAuctionSetupClose(); end, },
    { label = "Version check", description = "The group version check with a fake raid of 25 that answers over a few seconds. Nobody is whispered, Report posts to group chat", open = function () Test:themeVersionCheck(); end, close = function () Test:themeVersionCheckClose(); end, },
    { label = "Trade timers", description = "The trade timers window with fake items in every state (reserved, awarded, almost expired)", open = function () Test:themeTradeTimers(); end, close = function () Test:themeTradeTimersClose(); end, },
    { label = "Award", description = "The award window and dialog with a simulated group, nothing is really awarded", open = function () Test:themeAward(); end, close = function () Test:themeAwardClose(); end, },
    { label = "Roll off", description = "The /gl ro window with an item from your bags and fake rolls, votes and gear. Nothing is announced, awarded or shared", open = function () Test:themeRollOff(); end, close = function () Test:themeRollOffClose(); end, },
    { label = "Soft-reserves", description = "The soft-reserve overview, importer and name fix dialog with fake reserves, nothing is saved", open = function () Test:themeSoftRes(); end, close = function () Test:themeSoftResClose(); end, },
    { label = "TMB", description = "The TMB overview, importers, /gl import window and loot priority editor with fake wishlists and prio entries. Your own data comes back on close, nothing is broadcast", open = function () Test:themeTMB(); end, close = function () Test:themeTMBClose(); end, },
    { label = "Boosted rolls", description = "The boosted rolls window and importer with fake points and softres.it bonuses. Your own data comes back on close, nothing is broadcast", open = function () Test:themeBoostedRolls(); end, close = function () Test:themeBoostedRollsClose(); end, },
    { label = "Plus ones", description = "The plus ones window and importer with fake totals and awards. Your own data comes back on close, nothing is broadcast", open = function () Test:themePlusOnes(); end, close = function () Test:themePlusOnesClose(); end, },
    { label = "Raid groups", description = "The /gl groups board and paste panel with a fake roster. Nobody is invited, moved or removed, your own rosters come back on close", open = function () Test:themeRaidGroups(); end, close = function () Test:themeRaidGroupsClose(); end, },
    { label = "Gear", description = "The worn gear window (/gl gear) with fake gear for a simulated group. The gear you really saw comes back on close", open = function () Test:themeGear(); end, close = function () Test:themeGearClose(); end, },
    { label = "Bag check", description = "The /gl inspect window with fake item lists and answers from a simulated group. Nobody is asked and nothing is posted, your own lists come back on close", open = function () Test:themeBagInspector(); end, close = function () Test:themeBagInspectorClose(); end, },
    { label = "Award history", description = "The award history (/gl ah) and its export with fake awards over several raid nights. Editing, disenchanting and deleting only touch the fake awards, your own history comes back on close", open = function () Test:themeAwardHistory(); end, close = function () Test:themeAwardHistoryClose(); end, },
    { label = "GDKP overview", description = "The /gdkp window with fake sessions, sales and pot adjustments. Your own sessions are hidden, chat posts are dropped and every session made while testing is removed on close", open = function () Test:themeGDKP(); end, close = function () Test:themeGDKPClose(); end, },
    { label = "GDKP cuts", description = "The GDKP cuts window with fake mutators and raiders, plus its panels, export and gold trades. Chat posts are dropped and every session made while testing is removed on close", open = function () Test:themeGDKPCuts(); end, close = function () Test:themeGDKPCutsClose(); end, },
    { label = "Price importer", description = "The /gl importprices window with fake prices. Importing runs for real, your own prices come back on close", open = function () Test:themeImportPrices(); end, close = function () Test:themeImportPricesClose(); end, },
    { label = "Settings window", description = "The /gl settings window with fake item prices and buttons for pages and searches. Changes save while testing, your GDKP settings and item prices come back on close", open = function () Test:themeSettings(); end, close = function () Test:themeSettingsClose(); end, },
    { label = "GDKP ledger", description = "The full screen GDKP ledger with a fake raid of 45 and 180 sales, or one so big it needs pages. Every session made while testing is removed on close", open = function () Test:themeGDKPLedger(); end, close = function () Test:themeGDKPLedgerClose(); end, },
    { label = "Mail cuts", description = "The window for mailing cuts, with a fake raid of 45. Nothing is mailed, the game's answer is faked after a second (pick it with Next mail). Every session made while testing is removed on close", open = function () Test:themeMailCuts(); end, close = function () Test:themeMailCutsClose(); end, },
    { label = "Side panels", description = "The GDKP trade panel, gold warning, Announce Trade checkbox, loot hotkeys and assignment reminder on a stand-in window. Nothing is traded or saved", open = function () Test:themeSidePanels(); end, close = function () Test:themeSidePanelsClose(); end, },
    { label = "Quick start", description = "The quick start guide, language and theme picks aren't saved", open = function () Test:themeOnboarding(); end, close = function () Test:themeOnboardingClose(); end, },
    { label = "Bonus features", description = "The /gl extras window with every status on, off or your own. Clicking a tile opens the real feature", open = function () Test:themeBonusFeatures(); end, close = function () Test:themeBonusFeaturesClose(); end, },
    { label = "Master loot", description = "The Gargul Master Loot assign window, opt-in, warnings and roster check with fake data, nothing is assigned or saved", open = function () Test:themeGargulMasterLoot(); end, close = function () Test:themeGargulMasterLootClose(); end, },
    { label = "Profiler", description = "The CPU and memory window with your real usage, your profiler setting comes back on close", open = function () Test:themeProfiler(); end, close = function () Test:themeProfilerClose(); end, },
    { label = "Item tooltips", description = "What Gargul adds to item tooltips, with fake awards, reserves, TMB lists, priorities and GDKP history. Nothing is saved", open = function () Test:themeItemTooltips(); end, close = function () Test:themeItemTooltipsClose(); end, },
    { label = "Theme tuner", description = "Tweak theme tokens live on a preview of every widget", open = function () Test:themeTuner(); end, close = function () Test:themeTunerClose(); end, },
};

Test.Tools = {
    { label = "Simulate a group", description = "Pretend to be in a group of 25, simulated players accept Gargul Master Loot", open = function () Test:simulateGroup(); end, close = function () Test:stopGroupSimulation(); end, },
    { label = "Duplicate winner", description = "Award an item to you while others share your name, opens the player selector. Records a real award", open = function () Test.RollOff:duplicateWinner(); end, },
    { label = "GDKP ledger fixture", description = "Fill the active GDKP session with 45 players and 90 sales. Changes that session for real", open = function () Test:gdkpTestFixture(); end, },
    { label = "Item glow", description = "A test button that glows when clicked", open = function () Test:itemGlow(); end, },
    { label = "All trade states", description = "Announce every trade scenario, a few seconds apart. Spams your chat", open = function () Test.TradeState:all(); end, },
    { label = "Bonus loot", description = "Feed two bonus loot messages to the dropped loot ledger", open = function () Test.DroppedLoot:bonusLoot(); end, },
    { label = "PackMule round robin", description = "Print the round robin targets for two rounds of your group", open = function () Test.PackMule:roundRobin(); end, },
    { label = "Item link round trip", description = "Dehydrate and hydrate every test link, the result goes to /gl xda", open = function () Test.ItemLinks:roundTrip(); end, },
    { label = "Chat link limit", description = "Post more and more item links to group chat to find the cap", open = function () Test.ItemLinks:chatLimit(); end, },
    { label = "Chat link limit cause", description = "Post four messages to group chat to see whether links or length cap a message", open = function () Test.ItemLinks:chatLimitCause(); end, },
    { label = "Comm loopback", description = "Hand addon messages to yourself straight to Gargul instead of the wire, like trial accounts always do", open = function () GL.Tests.Fakes.CommTransport:toggle(); end, },
    { label = "Virtual group", description = "Group up without a real group: invite, accept, kick, assist and leave. Comm messages go over whispers", open = function () GL.Interface.Tests.VirtualGroup:open(); end, close = function () GL.Interface.Tests.VirtualGroup:close(); end, },
    { label = "Whisper rate calibration", description = "Whispers your target, or whoever whispered you last. Sends 80 hidden whispers at rising rates, both sides print what arrived to /gl xda", open = function () GL.Tests.Tools.WhisperCalibration:start(); end, close = function () GL.Tests.Tools.WhisperCalibration:stop(); end, },
    { label = "Import bug report", description = "Use someone's settings from their /gl bug output in a new settings profile. Close removes it and brings your own settings back", open = function () GL.Tests.Tools.BugReportImport:open(); end, close = function () GL.Tests.Tools.BugReportImport:close(); end, },
    { label = "Login tips", description = "Print every tip from the login message, nothing is saved", open = function () Test:welcomeTips(); end, },
    { label = "Locale labels", description = "List every locale label", open = function () Test.Locale:labels(); end, },
    { label = "Sort translations", description = "Output every translation sorted by label", open = function () Test.Locale:sortTranslations(); end, },
};

---@type table|nil The harness that's open, harnesses share state so only one is open at a time
local OpenHarness;

---@param Entry table
---@return nil
function Test:openEntry(Entry)
    local isHarness = tContains(Test.Harnesses, Entry);

    if (isHarness and OpenHarness and OpenHarness ~= Entry) then
        OpenHarness.close();
    end

    if (isHarness) then
        OpenHarness = Entry;
    end

    Entry.open();
end

---@param Entry table
---@return nil
function Test:closeEntry(Entry)
    if (OpenHarness == Entry) then
        OpenHarness = nil;
    end

    Entry.close();
end
