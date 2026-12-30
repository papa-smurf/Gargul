--[[
    Offline tests for Auto roll rules and PackMule's master loot rules, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/AutoRoll.lua

    Loads the real Utils/Tables.lua, Classes/ItemDataManager.lua, Classes/PackMule.lua and Classes/AutoRoll.lua.
    Covers which rule decides (item, name, quality), Do nothing, where a rule applies (Gargul rolls, group loot
    or both), rules shared by items with the same name, name rules with spaces or special characters, the group loot
    safety checks and rolling on group loot. For PackMule: overlapping name rules, items with the same name and rules
    that share a round robin. Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

local failures = 0;
local function check(condition, message)
    if (not condition) then
        failures = failures + 1;
        print("FAIL: " .. message);
    end
end

local function equals(actual, expected, message)
    check(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
end

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

--[[ WORLD ]]

local Items = {
    [1001] = { name = "Bolt of Linen", quality = 1, },
    [1002] = { name = "Bolt of Linen", quality = 1, },
    [2001] = { name = "Formula: Enchant Boots", quality = 2, },
    [3001] = { name = "Helm of Valor", quality = 3, bindType = 1, },
    [4001] = { name = "Cloak of Ages", quality = 4, },
    [5001] = { name = "Thunderfury", quality = 5, },
};

local Stored = {};
local ProfileData = {};
local MuleData = {};
local Rolled = {};
local lootMethod = "group";

_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.strmatch, _G.strsub, _G.strfind, _G.strlower, _G.strupper = string.match, string.sub, string.find, string.lower, string.upper;
_G.tinsert, _G.tremove = table.insert, table.remove;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });
_G.ITEM_QUALITY1_DESC, _G.ITEM_QUALITY3_DESC = "Common", "Rare";
_G.GetLootRollItemLink = function (rollID) return "item:" .. rollID; end;
_G.RollOnLoot = function (rollID, roll) table.insert(Rolled, { rollID, roll, }); end;

local GL = {
    Data = { Constants = {
        GroupLootActions = { PASS = 0, NEED = 1, GREED = 2, TRANSMOG = 4, },
        TradableItems = {},
        UntradableItems = {},
    }, },
    Interface = {},
    User = { fqn = "Me-Realm", isInRaid = false, hasAssist = false, },
    LE_ITEM_BIND_NONE = 0,
    LE_ITEM_BIND_ON_ACQUIRE = 1,
    LE_ITEM_BIND_QUEST = 4,
    LE_ITEM_CLASS_MISCELLANEOUS = 15,
    LE_ITEM_MISCELLANEOUS_SUBCLASS_COMPANION_PET = 2,
};
function GL:iEquals(a, b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower(); end
function GL:registerForInit() end
function GL:explode(s, delimiter)
    local Result = {};
    for match in (s .. delimiter):gmatch("(.-)%" .. delimiter) do
        table.insert(Result, match);
    end
    return Result;
end
function GL:higherThanZero(value) return type(value) == "number" and value > 0; end
function GL:strStartsWith(value, part) return value:sub(1, #part) == part; end
function GL:strEndsWith(value, part) return part == "" or value:sub(-#part) == part; end
function GL:strContains(value, part) return value:find(part) ~= nil; end -- Like the real one, it takes patterns
function GL:getItemIDFromLink(link) return tonumber(tostring(link or ""):match("item:(%d+)")); end
function GL.GetItemInfo(itemID)
    local Item = Items[tonumber(itemID)];
    if (Item) then
        return Item.name, nil, Item.quality;
    end
end
function GL.GetLootMethod() return lootMethod; end
function GL:onItemLoadDo(link, callback)
    local itemID = self:getItemIDFromLink(link);
    local Item = Items[itemID];
    callback({ id = itemID, name = Item.name, quality = Item.quality, bindType = Item.bindType, });
end

GL.Settings = {
    get = function (_, key, default)
        if (Stored[key] ~= nil) then return Stored[key]; end
        return default;
    end,
    set = function (_, key, value)
        Stored[key] = value;

        if (key == "PackMule.Profiles.p.data.Rules") then
            MuleData.Rules = value;
        end
    end,
};

GL.Profiles = {
    NAMESPACE_AUTOROLL = "AutoRoll",
    NAMESPACE_PACKMULE = "PackMule",
    getProfileData = function (_, namespace) return namespace == "PackMule" and MuleData or ProfileData; end,
    getActiveProfileID = function () return "p"; end,
    setProfileData = function (_, _, Data) ProfileData = Data; end,
};

local function load(path)
    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

load("Utils/Tables.lua");
load("Classes/ItemDataManager.lua");
load("Classes/PackMule.lua");
load("Classes/AutoRoll.lua");

local AutoRoll = GL.AutoRoll;
local GARGUL, GROUP, BOTH = AutoRoll.GARGUL, AutoRoll.GROUP, AutoRoll.BOTH;

local function details(itemID)
    local Item = Items[itemID];
    return { id = itemID, name = Item.name, quality = Item.quality, bindType = Item.bindType, };
end

local function reset()
    ProfileData = {};
    MuleData = { Rules = {}, };
    Stored = {};
    Rolled = {};
    lootMethod = "group";
    GL.User.isInRaid, GL.User.hasAssist = false, false;
end

local function test(name, fn)
    reset();
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ TESTS ]]

test("An item rule beats a name rule, which beats a quality rule", function ()
    AutoRoll:setQualityRule(1, GARGUL, "greed");
    equals(AutoRoll:decide(details(1001), GARGUL), "greed", "quality rule");

    AutoRoll:setNameRule("*Linen", "pass", BOTH);
    local action, reason = AutoRoll:decide(details(1001), GARGUL);
    equals(action, "pass", "name rule");
    equals(reason, "Name rule: ends with \"Linen\"", "name rule reason");

    AutoRoll:setRule(1001, "need", GARGUL);
    action, reason = AutoRoll:decide(details(1001), GARGUL);
    equals(action, "need", "item rule");
    equals(reason, "Item rule", "item rule reason");
end);

test("Do nothing keeps lower rules from rolling", function ()
    AutoRoll:setQualityRule(1, GARGUL, "greed");
    AutoRoll:setRule(1001, "none", GARGUL);

    local action, reason = AutoRoll:decide(details(1001), GARGUL);
    equals(action, nil, "no roll");
    equals(reason, "Item rule", "because of the item rule");

    AutoRoll:setQualityRule(1, GARGUL, "none");
    equals(AutoRoll:qualityRule(1, GARGUL), nil, "Do nothing removes a quality rule");
end);

test("Rules only apply where they're meant to", function ()
    AutoRoll:setRule(4001, "need", GROUP);
    equals(AutoRoll:decide(details(4001), GARGUL), nil, "a group loot item rule skips Gargul rolls");
    equals(AutoRoll:decide(details(4001), GROUP), "need", "and works on group loot");

    AutoRoll:setNameRule("Formula*", "greed", GARGUL);
    equals(AutoRoll:decide(details(2001), GARGUL), "greed", "a Gargul name rule");
    equals(AutoRoll:decide(details(2001), GROUP), nil, "skips group loot");

    AutoRoll:setRule(3001, "pass", BOTH);
    equals(AutoRoll:getRule(3001, GARGUL), "pass", "both sets the Gargul rule");
    equals(AutoRoll:getRule(3001, GROUP), "pass", "and the group loot rule");

    AutoRoll:removeRule(3001);
    equals(AutoRoll:getRule(3001, GARGUL), nil, "removing defaults to Gargul rolls");
    equals(AutoRoll:getRule(3001, GROUP), "pass", "the group loot rule stays");
end);

test("Items with the same name share a rule", function ()
    AutoRoll:setRule(1001, "greed", GARGUL);
    equals(AutoRoll:getRule(1002, GARGUL), "greed", "found through the name");

    AutoRoll:setRule(1002, "pass", GARGUL);
    equals(ProfileData[1001], nil, "the old key is replaced");
    equals(AutoRoll:getRule(1001, GARGUL), "pass", "one rule per name");
end);

test("A name rule with the same name replaces the old one", function ()
    AutoRoll:setNameRule("*Bolt*", "greed", BOTH);
    AutoRoll:setNameRule("*bolt*", "pass", GROUP);

    equals(#AutoRoll:nameRules(), 1, "one rule");
    equals(AutoRoll:nameRules()[1].action, "pass", "with the new action");
    check(not AutoRoll:setNameRule("**", "need", BOTH), "a pattern without text is refused");
end);

test("Name rules keep single spaces at the start and end", function ()
    local PackMule = GL.PackMule;

    equals(PackMule:namePattern("contains", "Zandalarian "), "*Zandalarian *", "at the end");
    equals(PackMule:namePattern("contains", " Zandalarian "), "* Zandalarian *", "at both ends");
    equals(PackMule:namePattern("starts", "Zandalarian  "), "Zandalarian *", "two at the end become one");
    equals(PackMule:namePattern("ends", "   Hero's   Charm"), "* Hero's Charm", "at the start and in between");
    equals(PackMule:namePattern("exact", "Zandalarian "), "Zandalarian ", "exact names too");
    equals(PackMule:namePattern("contains", "  "), nil, "only spaces is still nothing");
    equals(PackMule:describeNamePattern("*Zandalarian *"), "contains \"Zandalarian \"", "the list shows them");

    check(PackMule:lootMatchesSpecificRule("Zandalarian Hero Charm", "*Zandalarian *"), "a whole word matches");
    check(not PackMule:lootMatchesSpecificRule("Zandalarians", "*Zandalarian *"), "part of a word doesn't");
    check(not PackMule:lootMatchesSpecificRule("Zandalarian Hero Charm", "* Zandalarian *"), "nothing before it");
end);

test("Hyphens, brackets and other special characters in a name are just text", function ()
    local function matches(name, pattern) return GL.PackMule:lootMatchesSpecificRule(name, pattern); end

    check(matches("Two-Handed Sword", "*two-handed*"), "contains a hyphen");
    check(matches("Tome (Rank 2)", "*(rank 2)*"), "contains brackets");
    check(matches("Relic [Old]", "*[old]*"), "contains square brackets");
    check(matches("100% Wool", "*100%*"), "contains a percent sign");
    check(matches("Mr. Pinchy", "*mr.*"), "contains a dot");
    check(not matches("Mrs Pinchy", "*mr.*"), "a dot isn't any character");
    check(matches("Two-Handed Sword", "two-*") and matches("Two-Handed Sword", "*-handed sword"), "starts and ends with");
end);

test("Name rules that only differ in outer spaces are different rules", function ()
    AutoRoll:setNameRule("*Bolt", "greed", BOTH);
    AutoRoll:setNameRule("*Bolt ", "pass", BOTH);
    equals(#AutoRoll:nameRules(), 2, "Auto roll keeps both");
    AutoRoll:removeNameRule("*bolt ");
    equals(#AutoRoll:nameRules(), 1, "removes one");
    equals(AutoRoll:nameRules()[1].name, "*Bolt", "the right one");
    check(not AutoRoll:setNameRule("* *", "need", BOTH), "only spaces is refused");

    local PackMule = GL.PackMule;
    PackMule:setNameTarget("Bolt*", "SELF");
    PackMule:setNameTarget(" Bolt*", "DE");
    equals(#MuleData.Rules, 2, "PackMule keeps both");
    PackMule:setNameTarget("bolt*", "RR");
    equals(MuleData.Rules[1].target, "RR", "changes the right one");
    PackMule:removeNameRule(" bolt*");
    equals(#MuleData.Rules, 1, "removes one");
    equals(MuleData.Rules[1].item, "Bolt*", "the right one");
    check(not PackMule:setNameTarget("* *", "SELF"), "only spaces is refused");
end);

test("A name rule can get another name, it keeps its place and what it does", function ()
    AutoRoll:setNameRule("*Bolt*", "greed", GROUP);
    AutoRoll:setNameRule("*Linen*", "pass", BOTH);
    check(AutoRoll:renameNameRule("*bolt*", "Formula*"), "Auto roll renames it");

    local First = AutoRoll:nameRules()[1];
    equals(#AutoRoll:nameRules(), 2, "no extra rule");
    equals(("%s %s %s"):format(First.name, First.action, First.appliesTo), "Formula* greed group", "still the first one");
    check(AutoRoll:renameNameRule("Formula*", "FORMULA*"), "only other capitals is fine");
    check(not AutoRoll:renameNameRule("FORMULA*", "*linen*"), "a name that's taken is refused");
    equals(AutoRoll:nameRules()[1].name, "FORMULA*", "and changes nothing");
    check(not AutoRoll:renameNameRule("*Gone*", "*New*"), "a rule that's gone doesn't come back");
    equals(#AutoRoll:nameRules(), 2, "still two rules");

    local PackMule = GL.PackMule;
    PackMule:setNameTarget("*Bolt*", "!Bob");
    PackMule:setNameTarget("*Linen*", "DE");
    check(PackMule:renameNameRule("*bolt*", "Formula*"), "PackMule renames it");
    equals(#MuleData.Rules, 2, "no extra PackMule rule");
    equals(MuleData.Rules[1].item .. " " .. MuleData.Rules[1].target, "Formula* !Bob", "still the first PackMule rule");
    check(not PackMule:renameNameRule("Formula*", "*linen*"), "PackMule refuses a name that's taken");
    check(not PackMule:renameNameRule("*Gone*", "*New*"), "PackMule doesn't bring back a rule that's gone");
    equals(#MuleData.Rules, 2, "still two PackMule rules");
end);

--- Who PackMule's rules give an item to when master looting
local function muleTarget(itemID)
    local Rule = GL.PackMule:ruleForItem(details(itemID), itemID);
    return Rule and Rule.target;
end

test("The first of several matching PackMule name rules wins", function ()
    -- Enough rules for table.sort to shuffle equal ones
    for i = 1, 40 do
        MuleData.Rules = {};
        for position = 1, 40 do
            local item = position >= i and "*Linen" or "*Wool";
            table.insert(MuleData.Rules, { item = item, target = "Player" .. position, });
        end

        equals(muleTarget(1001), "Player" .. i, "the first match");
    end
end);

test("PackMule's item rules cover items with the same name", function ()
    MuleData.Rules = { { item = "*Linen", target = "Name", }, { item = "1002", target = "Item", }, { quality = 1, operator = "<=", target = "Quality", }, };
    equals(muleTarget(1002), "Item", "its own rule");
    equals(muleTarget(1001), "Item", "the same name, before name rules");

    table.insert(MuleData.Rules, { item = "1001", target = "Own", });
    equals(muleTarget(1001), "Own", "its own rule comes first");
    equals(muleTarget(1002), "Item", "for the other one too");
    equals(muleTarget(2001), nil, "not items with another name");
end);

test("PackMule quality rules made from one rule share its round robin", function ()
    local PackMule = GL.PackMule;
    GL.debug = function () end;
    GL.User.groupMembers = function () return { { fqn = "Ann-Realm", online = true, }, { fqn = "Bob-Realm", online = true, }, }; end;

    local function next(quality)
        for _, Rule in ipairs(MuleData.Rules) do
            if (Rule.quality == quality) then
                return PackMule:roundRobinTargetForRule(Rule);
            end
        end
    end

    MuleData.Rules = PackMule:splitRules({ { quality = 3, operator = ">=", target = "RR", }, { quality = 2, operator = "=", target = "RR", }, });
    for _ = 1, 10 do
        PackMule.RoundRobinItems = {};
        check(next(3) ~= next(4), "rare and epic take turns together");
    end
    equals(MuleData.Rules[1].rotation, nil, "a rule for one quality has its own turns");

    PackMule:setQualityTarget(2, "SELF");
    check(MuleData.Rules[2].rotation and MuleData.Rules[2].rotation == MuleData.Rules[3].rotation, "changing another quality keeps it");
    PackMule:setQualityTarget(4, "SELF");
    PackMule:setQualityTarget(4, "RR");
    equals(MuleData.Rules[3].rotation, nil, "a quality that was changed has its own turns");
end);

test("Group loot quality rules keep the safety checks", function ()
    AutoRoll:setQualityRule(3, GROUP, "need");
    AutoRoll:setQualityRule(5, GROUP, "need");
    AutoRoll:setQualityRule(3, GARGUL, "need");

    local action, reason = AutoRoll:decide(details(3001), GROUP);
    equals(action, nil, "no BoP outside raids");
    check(reason and reason:find("raids and heroic dungeons", 1, true), "says why: " .. tostring(reason));
    equals(AutoRoll:decide(details(3001), GARGUL), "need", "Gargul rolls don't have those checks");

    GL.User.isInRaid = true;
    action, reason = AutoRoll:decide(details(3001), GROUP);
    equals(action, nil, "no need on BoP without assist");
    check(reason and reason:find("lead or assist", 1, true), "says why: " .. tostring(reason));

    Stored["AutoRoll.needWithoutAssist"] = true;
    equals(AutoRoll:decide(details(3001), GROUP), "need", "unless allowed");

    Stored["AutoRoll.needWithoutAssist"] = nil;
    GL.User.hasAssist = true;
    equals(AutoRoll:decide(details(3001), GROUP), "need", "or you have assist");

    equals(AutoRoll:decide({ id = 5001, name = "Thunderfury", quality = 5, }, GROUP), nil, "never legendaries");
end);

test("Group loot rolls use the game's roll values", function ()
    AutoRoll:setQualityRule(1, GROUP, "greed");
    AutoRoll:setRule(4001, "pass", GROUP);

    AutoRoll:onLootRoll(1001);
    equals(#Rolled, 0, "nothing while group loot is off");

    Stored["AutoRoll.groupLoot"] = true;
    AutoRoll:onLootRoll(1001);
    AutoRoll:onLootRoll(4001);
    AutoRoll:onLootRoll(2001);
    equals(#Rolled, 2, "rolled twice, no rule for the third item");
    equals(Rolled[1] and Rolled[1][2], 2, "greed");
    equals(Rolled[2] and Rolled[2][2], 0, "pass");

    Rolled = {};
    lootMethod = "master";
    AutoRoll:onLootRoll(1001);
    equals(#Rolled, 0, "never while master looting");
end);

test("Leaving the group turns group loot off when asked to", function ()
    Stored["AutoRoll.groupLoot"] = true;
    AutoRoll:leftGroup();
    equals(Stored["AutoRoll.groupLoot"], true, "stays on by default");

    Stored["AutoRoll.autoDisableGroupLoot"] = true;
    AutoRoll:leftGroup();
    equals(Stored["AutoRoll.groupLoot"], false, "turned off");
end);

test("The default brackets count in any order", function ()
    local MS, OS = { "MS", 1, 100, 1, false, true, }, { "OS", 1, 99, 2, true, false, };

    check(AutoRoll:areBracketsDefault({ MS, OS, }), "MS first");
    check(AutoRoll:areBracketsDefault({ OS, MS, }), "OS first");
    equals(select(2, AutoRoll:getBracketForAction({ OS, MS, }, "need")), 100, "need still rolls MS");
    equals(select(2, AutoRoll:getBracketForAction({ OS, MS, }, "greed")), 99, "greed still rolls OS");

    check(not AutoRoll:areBracketsDefault({ MS, MS, }), "two MS brackets");
    check(not AutoRoll:areBracketsDefault({ OS, OS, }), "two OS brackets");
    check(not AutoRoll:areBracketsDefault({ { "OS", 1, 100, 1, true, false, }, { "MS", 1, 99, 2, false, false, }, }), "swapped ranges");
end);

test("A boosted roll button that arrives late is never rolled on", function ()
    local SupportedRolls = { { "MS", 1, 100, 1, false, true, }, { "OS", 1, 99, 2, true, false, }, };
    local roll, low, high;

    GL.after = function (_, _, _, callback) roll = callback; end;
    GL.success = function () end;
    _G.RandomRoll = function (min, max) low, high = min, max; end;

    AutoRoll:setRule(1001, "need", GARGUL);
    Stored["AutoRoll.enabled"] = true;
    equals(select(2, AutoRoll:onRollStart("item:1001", 1001, SupportedRolls, details(1001))), "rolled", "rolls shortly after the start");

    -- The master looter put it in front
    table.insert(SupportedRolls, 1, { "BR", "41", "140", });
    roll();
    equals(low, 1, "minimum of MS");
    equals(high, 100, "maximum of MS");
end);

test("Any rule counts as having rules", function ()
    check(not AutoRoll:hasRules({}), "empty");
    check(AutoRoll:hasRules({ [1001] = "need", }), "an item rule");
    check(AutoRoll:hasRules({ GroupLoot = { [1001] = "need", }, }), "a group loot item rule");
    check(AutoRoll:hasRules({ Names = { { name = "x", action = "pass", }, }, }), "a name rule");
    check(AutoRoll:hasRules({ Qualities = { group = { rare = "need", }, }, }), "a quality rule");
    check(not AutoRoll:hasRules({ Qualities = { group = {}, }, }), "an empty quality table");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("AutoRoll: all tests passed");
