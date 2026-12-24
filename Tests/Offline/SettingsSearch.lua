--[[
    Offline tests for the settings window's definitions and search, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/SettingsSearch.lua

    Loads the real Classes/SettingsSearch.lua, Interface/Settings/Rows.lua, the page definitions and
    Interface/Settings/Sections.lua (no frames are made while loading). Covers case folding, matching and
    ordering, dependent settings, old pages, resolving /gl settings arguments and the definitions themselves.
    Not part of the TOC.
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

_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

local Stored = {};
local GL = {
    Data = {},
    Interface = {},
    UI = {},
};
function GL:tableGet(Table, key)
    local value = Table;
    for part in key:gmatch("[^.]+") do
        if (type(value) ~= "table") then return nil; end
        value = value[part];
    end
    return value;
end
function GL:empty(value) return value == nil or value == "" or (type(value) == "table" and not next(value)); end

local function load(path)
    assert(loadstring(readFile(path), "@" .. path))("Gargul", GL);
end

load("Data/DefaultSettings.lua");
GL.Settings = {
    Defaults = GL.Data.DefaultSettings,
    get = function (_, key)
        if (Stored[key] ~= nil) then return Stored[key]; end
        return GL:tableGet(GL.Data.DefaultSettings, key);
    end,
    isShared = function () return false; end,
};

load("Classes/SettingsSearch.lua");
load("Interface/Settings/Rows.lua");
load("Interface/Settings/Pages/General.lua");
load("Interface/Settings/Pages/GDKP.lua");
load("Interface/Settings/Pages/GDKPPrices.lua");
load("Interface/Settings/Pages/GDKPMutators.lua");
load("Interface/Settings/Pages/Rolling.lua");
load("Interface/Settings/Pages/MasterLooting.lua");
load("Interface/Settings/Pages/GargulMasterLoot.lua");
load("Interface/Settings/Pages/Reserves.lua");
load("Interface/Settings/Pages/Trading.lua");
load("Interface/Settings/Sections.lua");

local Search = GL.SettingsSearch;
local Window = GL.Interface.SettingsWindow;
local Rows = Window.Rows;

local function search(query)
    return Search:search(Window.Sections, query);
end

local function resultFor(Results, pageID)
    for index, Result in ipairs(Results) do
        if (Result.Page.id == pageID) then
            return Result, index;
        end
    end
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ TESTS ]]

test("Case folding handles accents, Cyrillic and color codes", function ()
    equals(Search:normalize("ÉCLAIR Ärger"), "éclair ärger", "Latin-1 letters");
    equals(Search:normalize("ПРИВЕТ Ёж"), "привет ёж", "Cyrillic letters");
    equals(Search:normalize("|cffFF0000Red|r Text"), "red text", "color codes");
    equals(Search:normalize("×"), "×", "the multiplication sign stays");
    equals(#Search:words("  outbid   SOUND "), 2, "words split on spaces");
end);

test("A label match finds the setting on its page", function ()
    local Results = search("outbid");
    local Result = resultFor(Results, "gdkpBidding");

    check(Result ~= nil, "bidding page found");
    equals(Result and Result.Matches[1].Setting.id, "GDKP.outbidSound", "outbid sound first");
    equals(Result and Result.Matches[1].score, 3, "label score");
end);

test("Every word has to match, the section name counts as one", function ()
    local Result = resultFor(search("gdkp outbid"), "gdkpBidding");
    equals(Result and Result.Matches[1].Setting.id, "GDKP.outbidSound", "section plus label");

    equals(#search("outbid zzzz"), 0, "a word that matches nothing hides everything");
end);

test("A word only in the page or section name doesn't list every setting", function ()
    local Result = resultFor(search("gdkp"), "gdkpBidding");

    check(Result and Result.pageMatched, "page matched by its section");
    for _, Match in ipairs(Result and Result.Matches or {}) do
        check(Match.Setting.label:lower():find("gdkp") or (Match.Setting.description or ""):lower():find("gdkp")
            or (Match.Setting.keywords or ""):lower():find("gdkp"), "only settings that mention gdkp: " .. Match.Setting.id);
    end
end);

test("Label matches come before description matches", function ()
    local Result = resultFor(search("minimum"), "gdkpPrices");

    check(Result and #Result.Matches > 1, "several matches");
    local lastScore = 99;
    for _, Match in ipairs(Result and Result.Matches or {}) do
        check(Match.score <= lastScore, "sorted by score");
        lastScore = Match.score;
    end
    equals(Result and Result.Matches[1].score, 3, "a label match first");
end);

test("Keywords find settings", function ()
    local Result = resultFor(search("magnification"), "gdkpBidding");
    equals(Result and Result.Matches[1].Setting.id, "GDKP.bidderScale", "bid window scale by keyword");
end);

test("A dependent setting says what turns it on", function ()
    local Result = resultFor(search("BOE"), "gdkpQueue");
    local Match = Result and Result.Matches[1];

    equals(Match and Match.Setting.id, "GDKP.addBOEDropsToQueue", "include BOEs found");
    equals(Match and Match.HiddenBy and Match.HiddenBy.id, "GDKP.addDropsToQueue", "parent given");
end);

test("Old pages are only found by their name", function ()
    local Result = resultFor(search("autoloot"), "autoLoot");
    check(Result and Result.pageMatched, "autoloot page found");
    equals(Result and #Result.Matches, 0, "no settings listed for an old page");

    check(resultFor(search("greed"), "autoRoll") ~= nil, "found by its keywords");
end);

test("Results with label matches come before page name matches", function ()
    local Results = search("queue");
    local _, queuePage = resultFor(Results, "gdkpQueue");
    local _, bidding = resultFor(Results, "gdkpBidding");

    check(queuePage and bidding, "both pages found");
    equals(Results[1].score, 3, "a label match leads");
end);

test("Arguments of /gl settings resolve to pages and settings", function ()
    equals(Window:resolve("gdkp").id, "gdkpBidding", "a section opens its first page");
    equals(Window:resolve("GDKPPRICES").id, "gdkpPrices", "page ids ignore case");

    local Page, Setting = Window:resolve("gdkp.outbidsound");
    equals(Page and Page.id, "gdkpBidding", "page of a setting");
    equals(Setting and Setting.id, "GDKP.outbidSound", "the setting");

    equals(Window:resolve("outbid sound"), nil, "anything else is searched for");
end);

test("Dependent settings follow their parents, inverted ones included", function ()
    local AddDrops = Window:findSetting("GDKP.addDropsToQueue");
    local BOE = Window:findSetting("GDKP.addBOEDropsToQueue");
    local UseQueues = Window:findSetting("GDKP.disableQueues");

    Stored["GDKP.disableQueues"], Stored["GDKP.addDropsToQueue"] = false, true;
    equals(Rows:value(UseQueues), true, "use queues shows the opposite of disableQueues");
    check(Rows:isAvailable(AddDrops) and Rows:isAvailable(BOE), "shown while queues are on");

    Stored["GDKP.disableQueues"] = true;
    check(not Rows:isAvailable(AddDrops), "hidden while queues are off");
    check(not Rows:isAvailable(BOE), "a grandchild is hidden too");

    Stored["GDKP.disableQueues"], Stored["GDKP.addDropsToQueue"] = nil, nil;
end);

test("Back to default compares like the control shows it", function ()
    local Precision = Window:findSetting("GDKP.precision");
    local Minimize = Window:findSetting("GDKP.minimizeAuctioneerOnAward");

    check(Rows:isDefault(Precision), "default precision");
    Stored["GDKP.precision"] = 2;
    check(not Rows:isDefault(Precision), "changed precision");
    Stored["GDKP.precision"] = nil;

    check(Rows:isDefault(Minimize), "a checkbox without a default counts as off");

    local Ranks = { id = "Test.ranks", type = "select", multiple = "none", default = { [1] = true, [3] = true, }, };
    Stored["Test.ranks"] = { [3] = true, [1] = true, };
    check(Rows:isDefault(Ranks), "a set with the same picks is the default");
    Stored["Test.ranks"] = { [1] = true, };
    check(not Rows:isDefault(Ranks), "a set with fewer picks isn't");
    Stored["Test.ranks"] = nil;
end);

test("Old section names open their new page", function ()
    equals(Window:routeSection("GDKPPrices"), "gdkpPrices", "an old GDKP section");
    equals(Window:routeSection("Rolling"), "rollWindow", "the old roll section");
    equals(Window:routeSection("PackMule"), nil, "PackMule stays in the old window");
    equals(Window:routeSection("AutoRollRules"), nil, "Auto roll stays in the old window");
    equals(Window:routeSection(nil), "", "no section opens the new window where you left it");

    for section, pageID in pairs(Window.SectionRoutes) do
        local Page = Window:findPage(pageID);
        check(Page and not Page.legacy, section .. " routes to a rebuilt page");
    end
end);

test("Definitions are complete", function ()
    local Seen, PageIDs = {}, {};

    for _, Section in ipairs(Window.Sections) do
        check(Section.id and Section.title, "section has an id and title");

        for _, Page in ipairs(Section.Pages) do
            check(Page.id and Page.title, "page has an id and title in " .. tostring(Section.id));
            check(not PageIDs[Page.id], "unique page id " .. tostring(Page.id));
            PageIDs[Page.id] = true;
            check(Page.legacy or Page.Groups, "page is rebuilt or old: " .. tostring(Page.id));

            for _, Group in ipairs(Page.Groups or {}) do
                for _, Setting in ipairs(Group.Settings or {}) do
                    local id = tostring(Setting.id);

                    check(Setting.id and Setting.type and Setting.label, "setting has id, type and label: " .. id);
                    check(not Seen[id], "unique setting id " .. id);
                    Seen[id] = true;

                    if (Setting.parent) then
                        local Parent = Window:findSetting(Setting.parent);
                        check(Parent and Parent.type == "checkbox", "parent is a checkbox: " .. id);
                    end

                    if (Setting.type == "slider") then
                        check(Setting.min and Setting.max and Setting.min < Setting.max, "slider range: " .. id);
                    elseif (Setting.type == "select") then
                        check(type(Setting.options) == "function", "select options: " .. id);
                    elseif (Setting.type == "button") then
                        check(type(Setting.action) == "function", "button action: " .. id);
                    elseif (Setting.type == "custom") then
                        check(type(Setting.build) == "function", "custom build: " .. id);
                    end

                    if (Rows:hasValue(Setting) and id ~= "GDKP.minimizeAuctioneerOnAward") then
                        check(Setting.default ~= nil or GL:tableGet(GL.Data.DefaultSettings, id) ~= nil, "has a default: " .. id);
                    end
                end
            end
        end
    end
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("SettingsSearch: all tests passed");
