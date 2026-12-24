--[[
    Offline tests for item tooltips, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/ItemTooltip.lua

    Loads the real Classes/ItemTooltip.lua and every provider's buildTooltip with stubbed data.
    Also fails when a file adds to item tooltips without going through GL.ItemTooltip. Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

local failures = 0;
local function check(condition, message)
    if (not condition) then
        failures = failures + 1;
        print("FAIL: " .. message);
    end
end

local function readFile(path)
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();

    return source;
end

--[[ WORLD ]]

local now = 1000000;
_G.GetTime = function () return now; end;
_G.GetServerTime = function () return now; end;
_G.strfind, _G.strlower = string.find, string.lower;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

local Values = {};
local GL = {
    loadedOn = now,
    User = { isInGroup = true, realm = "Firemaw", },
    Data = { Constants = { disabledTextColor = "5F5F5F", tmbTypePrio = 1, tmbTypeWish = 2, TMBTierHexColors = { S = "FF7F7F", }, }, },
    Interface = { Colors = { POOR = "9D9D9D", UNCOMMON = "1EFF00", RARE = "0070DD", }, },
    Settings = { get = function (_, key, default) if (Values[key] == nil) then return default; end return Values[key]; end, },
    DB = { get = function (_, key, default) return Values[key] or default; end, },
    Player = { classByName = function (_, name, default) return strlower(name) == "aldric" and "warrior" or default; end, },
    UI = {
        theme = function ()
            local Style = { indent = "  ", };
            for _, key in ipairs({ "title", "value", "label", "dim", "note", "warn", "danger", }) do
                Style[key] = { 1, 1, 1, };
            end

            return { ItemTooltip = Style, };
        end,
        hex = function () return "FFFFFFFF"; end,
    },
};

local HEX = { warrior = "C79C6E", paladin = "F58CBA", ["death knight"] = "C41E3A", mage = "69CCF0", };
GL.Data.Constants.ClassHexColors = HEX;
function GL:classHexColor(class, default) return type(class) == "string" and HEX[class] or default or "FFFFFF"; end
function GL:playerNameKey(name) return strlower(name); end
function GL:stripRealm(name) local short, realm = name:match("^(.-)%-(.+)$"); return short or name, realm; end
function GL:iEquals(a, b) return strlower(a) == strlower(b); end
function GL:formatPlayerName(name) return (name:gsub("^%l", string.upper)); end
function GL:disambiguateName(name) return name; end
function GL:goldToMoneyTexture(gold) return gold .. "g"; end
function GL:getItemIDFromLink() return 19019; end
function GL:higherThanZero(value) return (tonumber(value) or 0) > 0; end
function GL:empty(value) return value == nil or value == "" or (type(value) == "table" and not next(value)); end
function GL:strContains(value, pattern) return string.find(value, pattern) ~= nil; end
function GL:count(Table) local total = 0; for _ in pairs(Table) do total = total + 1; end return total; end
function GL:tableValues(Table) local List = {}; for _, value in pairs(Table) do table.insert(List, value); end return List; end

assert(loadstring(readFile("Classes/ItemTooltip.lua"), "@ItemTooltip"))("Gargul", GL);

--- Load one function from a file whose other code needs far more of the client
local function extract(path, signature)
    local body = readFile(path):match("\n(" .. signature:gsub("%p", "%%%0") .. ".-\nend)\n");
    assert(body, ("%s not found in %s"):format(signature, path));

    return body;
end

local function load(prelude, ...)
    local source = "local _, GL = ...; local L = Gargul_L; " .. prelude .. "\n" .. table.concat({ ... }, "\n");
    assert(loadstring(source))("Gargul", GL);
end

GL.AwardedLoot, GL.SoftRes, GL.TMB, GL.LootPriority, GL.GDKP = {}, {}, {}, {}, { Session = {}, Auction = {}, };
GL.BoostedRolls = { MaterializedData = { DetailsByPlayerName = {}, }, };
GL.SoftRes.MaterializedData = { ClassByPlayerName = { mira = "mage", }, };
function GL.User:guildMembers() return Values.guild or {}; end

load("local AwardedLoot, DB = GL.AwardedLoot, GL.DB;",
    extract("Classes/AwardedLoot.lua", "function AwardedLoot:buildTooltip"));
load("local SoftRes, Settings = GL.SoftRes, GL.Settings;",
    extract("Classes/SoftRes.lua", "function SoftRes:buildTooltip"));
load("local BoostedRolls, SOFTRES_BASE_POINTS = GL.BoostedRolls, 100;",
    extract("Classes/BoostedRolls.lua", "function BoostedRolls:buildTooltip"));
load("local TMB, Settings, Constants, OFFSPEC_IDENTIFIER = GL.TMB, GL.Settings, GL.Data.Constants, '%(os%)';",
    extract("Classes/TMB.lua", "local function addEntry"),
    extract("Classes/TMB.lua", "function TMB:RRobinTooltip"),
    extract("Classes/TMB.lua", "function TMB:buildTooltip"));
load("local LootPriority = GL.LootPriority;",
    extract("Classes/LootPriority.lua", "function LootPriority:buildTooltip"));
load("local Session, Settings, GDKP = GL.GDKP.Session, GL.Settings, GL.GDKP;",
    extract("Classes/GDKP/Session.lua", "function Session:buildTooltip"));

for order, Feature in ipairs({ GL.AwardedLoot, GL.SoftRes, GL.BoostedRolls, GL.TMB, GL.LootPriority, GL.GDKP.Session, }) do
    GL.ItemTooltip:register(tostring(order), order, function (Tooltip, itemLink)
        Feature:buildTooltip(Tooltip, itemLink);
    end);
end

--[[ FAKE DATA ]]

local Entries, Reserves, hardReserved, source = {}, {}, false, "TMB";
local Boosts, fromSoftres = {}, false;
local Added, Lost = {}, {}; -- Soft-reserves changed in-game

function GL.BoostedRolls:enabled() return true; end
function GL.BoostedRolls:available() return true; end
function GL.BoostedRolls:importedFromSoftres() return fromSoftres; end
function GL.BoostedRolls:itemBonusOnWin(name) return Boosts[name] or 0; end
function GL.BoostedRolls:pointsForItem(name) return 100 + (Boosts[name] or 0); end

function GL.SoftRes:IDIsHardReserved() return hardReserved; end
function GL.SoftRes:getHardReserveDetailsByID() end
function GL.SoftRes:byItemLink() return Reserves; end
function GL.SoftRes:getPlayerClass() return 0; end
function GL.SoftRes:itemWasAdded(_, name) return Added[name] == true; end
function GL.SoftRes:playersWhoLostItem() return Lost; end
function GL.TMB:available() return true; end
function GL.TMB:byItemID() local Copy = {}; for i, Entry in ipairs(Entries) do Copy[i] = Entry; end return Copy; end
function GL.TMB:shouldOnlyIncludeRaiders() return false; end
function GL.TMB:tierByItemID() return ""; end
function GL.TMB:noteByItemID() return ""; end
function GL.TMB:source() return source; end
function GL.TMB:wasImportedFromDFT() return source == "DFT"; end
function GL.TMB:wasImportedFromCPR() return false; end
function GL.TMB:wasImportedFromRRobin() return source == "RRobin"; end
function GL.TMB:sortEntries(List, key)
    key = key or "prio";
    List = GL:tableValues(List);
    table.sort(List, function (a, b) return a[key] < b[key]; end);
    return List;
end
function GL.LootPriority:getPriority() return Values.priority; end
function GL.GDKP.Session:itemHistory() return Values.history; end
function GL.GDKP:settingsForItemID() return { minimum = 500, increment = 50, }; end
function GL.GDKP.Auction:concernsManualAdjustment() return false; end

--- Render into a fake GameTooltip, one string per line
local function render()
    local Lines = {};
    GL.ItemTooltip:render({
        AddLine = function (_, text) table.insert(Lines, text); end,
        AddDoubleLine = function (_, left, right) table.insert(Lines, left .. " = " .. right); end,
    }, GL.ItemTooltip:build("item"));

    return table.concat(Lines, "\n");
end

local function has(text, needle)
    return string.find(text, needle, 1, true) ~= nil;
end

--[[ TESTS ]]

Values.AwardHistory = {};
check(render() == "", "no data adds no lines");

Values.AwardHistory = { { itemID = 19019, timestamp = now, awardedTo = "aldric", received = false, OS = true, }, };
Values["SoftRes.enableTooltips"] = true;
Reserves = { "mira", "mira", "borin", };
Values["TMB.showPrioListInfoOnTooltips"] = true;
Values["TMB.showWishListInfoOnTooltips"] = true;
Values["TMB.maximumNumberOfTooltipEntries"] = 1;
Entries = { { character = "kessa(os)", prio = 1, type = 1, }, { character = "thessa", prio = 2, }, { character = "mira", prio = 3, }, };
Values.priority = { "Warrior", };
Values["GDKP.showHistoryOnTooltip"] = true;
Values.history = { timesSold = 4, lastSoldPrice = 1200, averageSaleValue = 950, };

local output = render();
print(output);

check(has(output, "|c00C79C6EAldric|r = OS"), "award with its details");
check(has(output, "Given: no"), "untraded award is flagged");
check(has(output, "|c0069CCF0Mira|r = 2x"), "double reserve");
check(has(output, "Kessa|r |cFFFFFFFF(OS)|r = 1"), "off spec marker");
check(has(output, "... and 1 more"), "lists say how many entries are left out");
check(has(output, "1 = |c00C79C6EWarrior|r"), "loot priority with class colors");
check(has(output, "GDKP = Sold 4x"), "GDKP header");
check(select(1, output:find("Awarded To", 1, true)) < select(1, output:find("Reserved by", 1, true)), "providers keep their order");

Added, Lost = { mira = true, }, { "borin", };
output = render();
check(has(output, "Mira|r") and has(output, "(added in-game)"), "reserves added in-game are marked");
check(has(output, "Removed in-game"), "and so are removed ones");
Reserves = {};
check(has(render(), "Removed in-game"), "also when nobody else reserved it");
Added, Lost, Reserves = {}, {}, { "mira", "mira", "borin", };

hardReserved = true;
check(has(render(), "This item is hard-reserved"), "hard reserve without details still shows");
hardReserved = false;

for _, name in ipairs({ "DFT", "RRobin", }) do
    source = name;
    Entries = { { character = "aldric", prio = 9, }, };
    check(has(render(), "Aldric|r = "), name .. " list");
end

Values.guild = { { fqn = "borin", name = "borin", classFile = "paladin", }, };
Reserves, source = { "borin", }, "TMB";
check(has(render(), "|c00F58CBABorin|r"), "guild members are class colored");

check(GL.ItemTooltip:classOf("mira-firemaw") == "mage", "softres class with our own realm behind the name");
check(GL.ItemTooltip:classOf("mira-gehennas") == nil, "same name on another realm is someone else");

Entries = { { character = "aLDRIC(OS)", prio = 1, type = 1, }, };
check(has(render(), "|c00C79C6EAldric|r |cFFFFFFFF(OS)|r = 1"), "TMB names in any casing");

check(GL.ItemTooltip:colorNames("Aldric, Holy Paladin > Death Knight")
    == "|c00C79C6EAldric|r, |c00F58CBAHoly Paladin|r > |c00C41E3ADeath Knight|r", "names and classes in free text");
check(GL.ItemTooltip:colorNames("Tanks first") == "Tanks first", "other text stays as is");

Boosts = { aldric = 20, };
GL.BoostedRolls.MaterializedData.DetailsByPlayerName = { aldric = {}, mira = {}, };
check(has(render(), "|c00C79C6EAldric|r = 120 (+20)"), "manual item boost");

fromSoftres, Reserves = true, { "aldric", };
output = render();
check(has(output, "Aldric|r = BR +20"), "softres bonus next to the reservation");
check(not has(output, "Boosted Rolls"), "softres bonus isn't listed twice");
Values["SoftRes.enableTooltips"] = false;
check(has(render(), "Aldric|r = 120 (+20)"), "softres bonus still shows with reserves hidden");

--[[ NOBODY BYPASSES THE SHARED BUILDER ]]

local ALLOWED = { ["bootstrap.lua"] = true, ["Utils/Misc.lua"] = true, ["UI/UI.lua"] = true, ["Classes/ItemTooltip.lua"] = true, };
for line in readFile("Gargul.toc"):gmatch("[^\n]+") do
    local path = line:match("^([%w_/\\%.%-]+%.lua)%s*$");
    path = path and path:gsub("\\", "/");

    if (path and not path:match("^Libs/") and not path:match("^Data/") and not ALLOWED[path]) then
        local contents = readFile(path);

        for _, needle in ipairs({ "onTooltipSetItem", "OnTooltipSetItem", "TooltipDataProcessor", }) do
            check(not has(contents, needle), ("%s hooks item tooltips itself, use GL.ItemTooltip:register"):format(path));
        end
    end
end

print(failures == 0 and "All item tooltip tests passed" or (failures .. " test(s) failed"));
os.exit(failures == 0 and 0 or 1);
