--[[
    Offline tests for reading the trade time left from item tooltips, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/TradeTime.lua

    Loads the real Utils/Items.lua and GL:createPattern with the game's own texts (GlobalStrings of Forever 1.60.1).
    Covers every locale, with the singular or plural picked by the game and without (Forever). Not part of the TOC.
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

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ WORLD ]]

local NOT_BOUND = 18000;

local LOCALES = {
    enUS = { hours = "%d |4hour:hrs;", min = "%d min", sec = "%d sec", line = "You may trade this item with players that were also eligible to loot this item for the next %s (including time offline).", },
    deDE = { hours = "%d |4Stunde:Stunden;", min = "%d Min.", sec = "%d Sek.", line = "Ihr könnt diesen Gegenstand innerhalb von %s (inklusive Zeit offline) mit anderen Spielern handeln, die ebenfalls berechtigt waren, diesen Gegenstand zu plündern.", },
    frFR = { hours = "%d |4heure:heures;", min = "%d min", sec = "%d sec", line = "Il vous reste %s (temps réel) pour échanger cet objet avec les personnes qui avaient également la possibilité de le ramasser.", },
    esES = { hours = "%d |4h:h;", min = "%d min", sec = "%d s", line = "Puedes comerciar con este objeto durante %s (incluido el tiempo sin conexión) con jugadores que también reúnan los requisitos para quedárselo.", },
    ptBR = { hours = "%d |4hora:horas;", min = "%d min", sec = "%d s", line = "Você pode negociar este item com jogadores que também podiam saqueá-lo em até: %s (inclusive tempo offline).", },
    ruRU = { hours = "%d ч", min = "%d мин", sec = "%d сек", line = "Вы можете отдать этот предмет другому игроку, если тот тоже имеет право получить его, в течение %1$s (включая время, проведенное вне игры).", },
    koKR = { hours = "%d시간", min = "%d분", sec = "%d초", line = "아이템 획득 자격이 있는 다른 플레이어와 앞으로 %s 동안 거래할 수 있습니다. (오프라인 시간 포함)", },
    zhCN = { hours = "%d小时", min = "%d分钟", sec = "%d秒", line = "你可以在接下来的%s内将这个物品交易给同样拥有资格拾取它的其他玩家（包括离线时间）。", },
    zhTW = { hours = "%d小時", min = "%d分鐘", sec = "%d秒", line = "你可以在接下來的%s內（包含離線時間）與同樣擁有拾取權的玩家交易此物品。", },
};

_G.LibStub = function () return {}; end;
_G.hooksecurefunc = function () end;
_G.ITEM_SOULBOUND = "Soulbound";

--- Utils/Items.lua reads the game's texts while loading, so every locale gets its own
---
---@param Locale table
---@return table
local function start(Locale)
    _G.INT_SPELL_DURATION_HOURS, _G.INT_SPELL_DURATION_MIN, _G.INT_SPELL_DURATION_SEC = Locale.hours, Locale.min, Locale.sec;
    _G.BIND_TRADE_TIME_REMAINING = Locale.line;

    local GL = { Data = { Constants = { itemIsNotBound = NOT_BOUND, tradeTimeInMinutes = 240, }, }, };
    local createPattern = assert(readFile("Utils/Strings.lua"):match("(function GL:createPattern%(.-\nend)\n"));

    assert(loadstring("local _, GL = ...; " .. createPattern, "@Utils/Strings.lua"))("Gargul", GL);
    assert(loadstring(readFile("Utils/Items.lua"), "@Utils/Items.lua"))("Gargul", GL);

    return GL;
end

--- What the game shows: pick the singular or the plural
---
---@param text string
---@return string
local function resolve(text)
    return (text:gsub("(%d+)(%s?)|4([^:;]*):([^;]*);", function (amount, space, singular, plural)
        return amount .. space .. (amount == "1" and singular or plural);
    end));
end

---@param Locale table
---@param hours number
---@param minutes number
---@param seconds number
---@return string
local function tooltipLine(Locale, hours, minutes, seconds)
    local Parts = {};
    for _, Part in ipairs({ { Locale.hours, hours, }, { Locale.min, minutes, }, { Locale.sec, seconds, }, }) do
        if (Part[2] > 0) then
            table.insert(Parts, (Part[1]:format(Part[2])));
        end
    end

    local time = table.concat(Parts, " ");
    return (Locale.line:gsub("%%1?%$?s", function () return time; end));
end

--[[ TESTS ]]

test("The time left is right in every locale", function ()
    for locale, Locale in pairs(LOCALES) do
        local GL = start(Locale);

        for _, Time in ipairs({ { 4, 0, 0, }, { 3, 58, 0, }, { 2, 0, 0, }, { 1, 30, 0, }, { 0, 58, 0, }, { 0, 0, 45, }, }) do
            local line = tooltipLine(Locale, Time[1], Time[2], Time[3]);
            local expected = Time[1] * 3600 + Time[2] * 60 + Time[3];
            local name = ("%s %d:%02d:%02d"):format(locale, Time[1], Time[2], Time[3]);

            equals(GL:tradeTimeRemainingFromTooltipLines({ "Staff", ITEM_SOULBOUND, resolve(line), }), expected, name);
            equals(GL:tradeTimeRemainingFromTooltipLines({ "Staff", ITEM_SOULBOUND, line, }), expected, name .. " on Forever");
        end
    end
end);

test("Items without trade time", function ()
    local GL = start(LOCALES.enUS);

    equals(GL:tradeTimeRemainingFromTooltipLines({ "Staff", ITEM_SOULBOUND, "+24 Intellect", }), 0, "soulbound");
    equals(GL:tradeTimeRemainingFromTooltipLines({ "Staff", "+24 Intellect", }), NOT_BOUND, "not bound");
end);

if (failures > 0) then
    print(("TradeTime: %d failure(s)"):format(failures));
    os.exit(1);
end

print("TradeTime: all tests passed");
