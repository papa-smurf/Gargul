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
/script _G.Gargul.Test.PackMule:whoReceivesItem(18608, "group")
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
    itemID = itemID or 19019;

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

--[[ Show all identity elements at once for easy screenshotting
/script _G.Gargul.Test:identity()
]]
function Test:identity(itemLinkOrID)
    itemLinkOrID = itemLinkOrID or 1433;

    GL:onItemLoadDo(itemLinkOrID, function (Item)
        --[[ GDKP LEDGER ]]
        do
            local LedgerList = GL.Interface.GDKP.LedgerList;
            LedgerList.originalOpen = LedgerList.open;

            ---@return table
            LedgerList.open = function (_, sessionID)
                GL:debug("Importer:open");
                LedgerList.sessionID = sessionID;
                local Window = _G[LedgerList.windowName] or LedgerList:build();
                LedgerList:refresh();
                Window:Show();
                return Window;
            end

            UIParent.originalGetWidth = UIParent.GetWidth;
            UIParent.GetWidth = function ()
                return floor(UIParent:originalGetWidth() / 2);
            end
            GL.Interface.GDKP.LedgerList:open(GL.GDKP.Session:activeSessionID());
            UIParent.GetWidth = UIParent.originalGetWidth;
            local Ledger = _G[GL.Interface.GDKP.LedgerList.windowName];
            Ledger:SetFrameLevel(1);
            LedgerList.open = LedgerList.originalOpen;
        end

        --[[ ROLLOFF ]]
        GL.RollOff:announceStart(Item.link, 300);

        --[[ AUCTION ]]
        GL.GDKP.Auction:announceStart(
            Item.link,
            1000,
            500,
            300,
            60
        );

        --[[ MULTI-AUCTION ]]
        GL.GDKP.MultiAuction.Auctioneer:start({
            {
                link = Item.link,
                minimum = 1000,
                increment = 500,
            },
            {
                link = Item.link,
                minimum = 1000,
                increment = 500,
            },
            {
                link = Item.link,
                minimum = 1000,
                increment = 500,
            },
        }, 300, 60);

        -- Clean admin elements
        GL:after(4,nil, function ()
            local Identity = GL.Interface.Identity:build(GL.User:bth());

            ---@type Frame
            local HyperlinkDialog = GL.Interface.Dialogs.HyperlinkDialog:open{
                description = Identity.urlInfo,
                hyperlink = Identity.url,
            }.frame;
            GL.AceGUI:ClearFocus();

            -- Position elements for easy screenshotting
            ---@type Frame
            local MultiAuctionClient = GL.Interface.GDKP.MultiAuction.Client:getWindow();
            MultiAuctionClient:ClearAllPoints();
            MultiAuctionClient:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 580, -180);

            local IdentityWindow = GL.Interface.GDKP.MultiAuction.Client.Identity;
            GameTooltip:SetOwner(IdentityWindow, "ANCHOR_TOP");
            GameTooltip:AddLine(Identity.tooltip);
            GameTooltip:Show();

            ---@type Frame
            local Bidder = _G["GARGUL_GDKP_BIDDER_WINDOW"];
            Bidder:ClearAllPoints();
            Bidder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 200, 150);

            ---@type Frame
            local Roller = _G["GargulUI_RollerUI_Window"];
            Roller:ClearAllPoints();
            Roller:SetPoint("BOTTOMLEFT", Bidder, "TOPLEFT", -48, 50);

            HyperlinkDialog:ClearAllPoints();
            HyperlinkDialog:SetPoint("CENTER", Roller, "CENTER");
            HyperlinkDialog:SetPoint("BOTTOM", Roller, "TOP", 0, 30);

            -- Remove admin elements
            MultiAuctionClient.AdminWindow:Hide();
            MultiAuctionClient.AuctionAdminWindow:Hide();
            GL.MasterLooterUI:closeReopenMasterLooterUIButton();
            GL.Interface.GDKP.Auctioneer:closeAuctioneerShortcut();
        end);
        --Ledger:SetWidth(floor(UIParent:GetWidth() / 2));
        --Ledger:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT");
    end);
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
