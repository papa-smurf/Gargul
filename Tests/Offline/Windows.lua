--[[
    Offline tests for windows that keep their state, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/Windows.lua

    Draws the real windows against fake frames. Covers hiding the whole interface (Alt-Z, cinematics) and bringing it
    back, the item boxes of the roll off and award windows, what closing the settings does which theme tile glows and
    when the login message mentions themes.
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

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local run = Frames.run;

local function nothing() end
local function no() return false; end
local function none() return {}; end

--- Anything that isn't listed does nothing
local function stub(Known)
    return setmetatable(Known or {}, { __index = function () return nothing; end, });
end

local Items = { [100] = "Sword", [190] = "Shield", [19019] = "Thunderfury", };
local function link(itemID) return ("|cffa335ee|Hitem:%d|h[%s]|h|r"):format(itemID, Items[itemID]); end

local function itemIDOf(value)
    local itemID = tonumber(value) or tonumber(tostring(value):match("item:(%d+)"));

    return Items[itemID] and itemID;
end

--- Listeners per event, so a test can tell who still listens
local Listeners = {};
local Events = {
    register = function (_, identifier, event, callback)
        if (type(identifier) == "table") then return; end
        Listeners[identifier] = { event = event, callback = callback, };
    end,
    unregister = function (_, identifier) Listeners[identifier] = nil; end,
};
local function fire(event, ...)
    local Due = {};
    for _, Listener in pairs(Listeners) do
        if (Listener.event == event) then table.insert(Due, Listener.callback); end
    end
    for _, callback in ipairs(Due) do callback(event, ...); end

    return #Due;
end

local Timers = {};
local function pause()
    local Due = Timers;
    Timers = {};
    for _, fn in pairs(Due) do fn(); end
end

local GL = Frames.start(ROOT, {
    AwardedLoot = stub(),
    BagInspector = stub({ items = none, lists = none, players = none, }),
    BoostedRolls = stub({ MaterializedData = { DetailsByPlayerName = {}, }, enabled = no, }),
    Data = { Constants = { GearPanelToggle = { label = ">", }, Comm = { Actions = {}, }, }, },
    DB = stub({ get = function (_, _, default) return default; end, LootPriority = {}, }),
    Events = Events,
    GDKP = stub({ Auction = stub(), Session = stub(), }),
    Interface = { Award = {}, Dialogs = {}, ItemPicker = stub({
        attach = function () return stub(); end,
        acceptDrops = function () return nothing; end,
    }), },
    LootCouncil = stub({ enabled = no, active = no, }),
    LootPriority = stub(),
    PlusOnes = stub({ all = none, getPlusOnes = function () return 0; end, }),
    RollOff = stub({ CurrentRollOff = { Rolls = {}, }, inProgress = false, buildSortedRollData = none, }),
    SoftRes = stub({ byItemID = none, }),
    TMB = stub({ byItemID = none, available = function () return true; end, source = function () return "TMB"; end, }),
    User = stub({ groupMembers = none, isInGroup = false, isMasterLooter = true, fqn = "me-realm", name = "Me", }),
    after = function (_, _, id, fn) Timers[id] = fn; end,
    cancelTimer = function (_, id) Timers[id] = nil; end,
    debug = nothing,
    interval = nothing,
    formatPlayerName = function (_, name) return name; end,
    getItemIDFromLink = function (_, value) return tonumber(tostring(value):match("item:(%d+)")) or false; end,
    GetItemInfo = function (value)
        local itemID = itemIDOf(value);
        if (itemID) then return Items[itemID], link(itemID), 4, 1, 1, "", "", 1, "", 134400; end
    end,
    GetItemInfoInstant = itemIDOf,
    higherThanZero = function (_, value) return (tonumber(value) or 0) > 0; end,
    onItemLoadDo = function (_, value, callback)
        local itemID = itemIDOf(value);
        if (itemID) then callback({ id = itemID, link = link(itemID), quality = 4, icon = 134400, }); end
    end,
    registerForInit = nothing,
    warning = nothing,
    addRealm = function (_, name) return name; end,
    capitalize = function (_, name) return name; end,
    count = function (_, Table) local total = 0; for _ in pairs(Table or {}) do total = total + 1; end return total; end,
    forEachGroupMember = nothing,
    getCachedItem = nothing,
    Player = stub(),
    playerNameKey = function (_, name) return name:lower(); end,
    stripRealm = function (_, name) return name; end,
    tocVersion = 11507,
});
GL.Settings.draw = nothing;
_G.hooksecurefunc = nothing;
_G.GetInventorySlotInfo = function () return 1, 136516; end;
_G.GetServerTime = function () return 0; end;
_G.date = os.date;
_G.strlenutf8 = function (value) return #value; end;

for _, path in ipairs({
    "UI/Widgets/Chip.lua", "UI/Widgets/Card.lua", "UI/Widgets/ItemIcon.lua", "UI/Widgets/PlayerGrid.lua", "UI/Widgets/GearPanel.lua",
    "Interface/PlayerSelector.lua", "Interface/GearOverview.lua", "Interface/BagInspector.lua",
    "Interface/PlusOnes/OverView.lua", "Interface/BoostedRolls/Overview.lua", "Interface/TMB/Overview.lua",
    "Interface/Dialogs/MasterLooterDialog.lua", "Interface/Award/Award.lua", "Interface/Settings/Rows.lua",
    "Interface/Settings/Window.lua", "Classes/MasterLooterUI.lua",
}) do
    Frames.load(ROOT, path, GL);
end

local UI = GL.UI;
local Interface = GL.Interface;
local MasterLooterUI = GL.MasterLooterUI;

local SettingsWindow = Interface.SettingsWindow;
SettingsWindow.Sections = {};
SettingsWindow.refreshProfiles = nothing;
SettingsWindow.showPage = nothing;

local function count(Table)
    local total = 0;
    for _ in pairs(Table) do total = total + 1; end

    return total;
end

--[[ ALT-Z ]]

--- Every window that listens to events while it's open
local Windows = {
    { name = "Gear overview", Window = Interface.GearOverview, open = "open", },
    { name = "Bag check", Window = Interface.BagInspector, open = "open", },
    { name = "Plus ones", Window = Interface.PlusOnes.Overview, open = "draw", },
    { name = "Boosted rolls", Window = Interface.BoostedRolls.Overview, open = "draw", },
    { name = "TMB", Window = Interface.TMB.Overview, open = "draw", },
    { name = "Settings", Window = SettingsWindow, open = "open", },
};

for _, Entry in ipairs(Windows) do
    test(Entry.name .. " keeps listening after the interface was hidden", function ()
        local Overview = Entry.Window;
        Listeners = {};
        Overview[Entry.open](Overview);
        local listening = count(Listeners);
        check(listening > 0, Entry.name .. " listens while it's open");

        Overview[Entry.open](Overview);
        equals(count(Listeners), listening, Entry.name .. " doesn't listen twice");

        Frames.hideUI();
        equals(count(Listeners), 0, Entry.name .. " doesn't work while it can't be seen");
        Frames.showUI();
        equals(count(Listeners), listening, Entry.name .. " listens again");

        Overview:close();
        equals(count(Listeners), 0, Entry.name .. " stops once it's closed");
    end);
end

test("onHidden only runs when the window itself is hidden", function ()
    local hidden = 0;
    local Window = UI.Window("Hidden"):onHidden(function () hidden = hidden + 1; end);
    Window:Show();

    Frames.hideUI();
    Frames.showUI();
    equals(hidden, 0, "not when the interface was hidden");

    Window:Hide();
    equals(hidden, 1, "once it's closed");
end);

test("A search survives hiding the interface", function ()
    local Overview = Interface.PlusOnes.Overview;
    Overview:draw();
    Overview.Search:text("bob");
    Frames.hideUI();
    Frames.showUI();
    Overview:draw();
    equals(Overview.Search:getText(), "bob", "still there");

    Overview:close();
    Overview:draw();
    equals(Overview.Search:getText(), "", "gone after closing");
    Overview:close();
end);

test("Players can still be picked after the interface was hidden", function ()
    local picked;
    local Selector = Interface.PlayerSelector;
    Selector:open({ Players = { { id = "bob", name = "Bob", }, }, onPick = function (Player) picked = Player.name; end, });

    Frames.hideUI();
    Frames.showUI();
    check(Selector.isVisible and Selector.Details ~= nil, "still open");
    Selector.Grid.onPickHandler({ name = "Bob", });
    equals(picked, "Bob", "picked");

    Selector:close();
    check(not Selector.isVisible and Selector.Details == nil, "closed");
end);

--[[ SETTINGS ]]

test("What waits for the settings to close only runs on a real close", function ()
    local closed, released = 0, 0;
    SettingsWindow.OnClosed.test = function () released = released + 1; end;
    SettingsWindow:open(nil, function () closed = closed + 1; end);

    Frames.hideUI();
    Frames.showUI();
    equals(closed + released, 0, "not when the interface was hidden");

    SettingsWindow:close();
    equals(closed, 1, "the callback");
    equals(released, 1, "the cleanup");

    SettingsWindow:open();
    SettingsWindow:close();
    equals(closed, 1, "the callback only runs once");

    -- Closed while the interface is hidden, the game doesn't tell us
    SettingsWindow:open(nil, function () closed = closed + 1; end);
    Frames.hideUI();
    SettingsWindow:close();
    Frames.showUI();
    SettingsWindow:open();
    SettingsWindow:close();
    equals(closed, 1, "an old callback doesn't run later");
    SettingsWindow.OnClosed.test = nil;
end);

test("The settings come back when the other window closes, not when the interface was hidden", function ()
    local Other = UI.Window("Other");
    SettingsWindow:open();
    SettingsWindow:handOff(function () Other:Show(); return Other; end);
    check(not SettingsWindow:isOpen(), "closed for the other window");

    Frames.hideUI();
    Frames.showUI();
    check(not SettingsWindow:isOpen(), "still closed");

    Other:Hide();
    check(SettingsWindow:isOpen(), "back");
    SettingsWindow:close();
end);

--[[ ITEM BOXES ]]

local function openMasterLooter()
    GL.RollOff.CurrentRollOff = { Rolls = {}, };
    MasterLooterUI:draw();
    MasterLooterUI:reset();
end

test("Typed item IDs become items in the roll off window", function ()
    openMasterLooter();
    local Box = MasterLooterUI.ItemBox;

    Frames.type(Box, "190");
    check(not MasterLooterUI.ItemBoxHoldsValidItem, "a number can't be rolled off");
    Frames.type(Box, "19019");
    equals(Box:getText(), "19019", "left alone while typing");
    pause();
    equals(Box:getText(), link(19019), "the item after a pause");
    check(MasterLooterUI.ItemBoxHoldsValidItem, "ready to roll off");

    Frames.type(Box, "100");
    run(Box.EditBox, "OnEnterPressed");
    equals(Box:getText(), link(100), "right away on enter");
    MasterLooterUI:close();
end);

test("Typed item IDs become items in the award window", function ()
    local Award = Interface.Award.Award;
    Award:draw();

    Frames.type(Award.ItemBox, "19019");
    check(not Award.ItemBoxHoldsValidItem, "a number can't be awarded");
    pause();
    equals(Award.ItemBox:getText(), link(19019), "the item after a pause");
    check(Award.ItemBoxHoldsValidItem, "ready to award");
    Award:close();
end);

test("The reminder to award only shows while something wasn't awarded", function ()
    local reminded;
    local showReminder = MasterLooterUI.showReminder;
    MasterLooterUI.showReminder = function (_, itemLink) reminded = itemLink; end;

    openMasterLooter();
    MasterLooterUI:passItemLink(link(100));
    GL.RollOff.CurrentRollOff = { itemID = 100, itemLink = link(100), Rolls = { { player = "Bob", }, }, };
    MasterLooterUI.awardedCurrentItem = true;

    Frames.type(MasterLooterUI.ItemBox, "");
    MasterLooterUI:passItemLink(link(190));
    equals(reminded, nil, "not after emptying the box by hand");
    equals(MasterLooterUI:itemLink(), link(190), "the new item");

    -- This one wasn't awarded
    GL.RollOff.CurrentRollOff = { itemID = 190, itemLink = link(190), Rolls = { { player = "Bob", }, }, };
    Frames.type(MasterLooterUI.ItemBox, "");
    MasterLooterUI:passItemLink(link(100));
    equals(reminded, link(190), "names the item that was rolled off");

    MasterLooterUI.showReminder = showReminder;
    MasterLooterUI:close();
end);

test("The gear panel stays open when the interface was hidden", function ()
    openMasterLooter();
    MasterLooterUI.GearPanel:Show();
    MasterLooterUI.GearPanel.playerKey = "bob";

    Frames.hideUI();
    Frames.showUI();
    check(MasterLooterUI.GearPanel:IsShown(), "open");
    equals(MasterLooterUI.GearPanel.playerKey, "bob", "for the same player");

    MasterLooterUI:close();
    check(not MasterLooterUI.GearPanel:IsShown(), "closes along with the window");
end);

--[[ THEME PICKER ]]

test("The first login tip says where to change the theme", function ()
    local Messages, lastTip = {}, nil;
    local message, DB, registerForInit = rawget(GL, "message"), GL.DB, rawget(GL, "registerForInit");
    GL.message = function (_, text) table.insert(Messages, text); end;
    GL.registerForInit = nothing;
    GL.DB = stub({
        get = function () return lastTip; end,
        set = function (_, _, index) lastTip = index; end,
    });
    GL.Data.Constants.commandHexColor, GL.Data.Constants.addonHexColor = "FFFFFF", "FFFFFF";
    Frames.load(ROOT, "Classes/WelcomeMessage.lua", GL);

    GL.WelcomeMessage:show();
    equals(#Messages, 2, "a tip and the guide");
    check(Messages[1]:find("/gl locale", 1, true), "with the command");

    Messages = {};
    GL.WelcomeMessage:show();
    check(not Messages[1]:find("/gl locale", 1, true), "another tip the next time");

    GL.message, GL.DB, GL.registerForInit = message, DB, registerForInit;
end);

test("Only the active theme's tile glows", function ()
    local Glowing = {};
    GL.Data.Constants.commandHexColor = "FFFFFF";
    GL.startHighlight = function (_, Glow, Color, Details)
        check(Color ~= nil, "has a color");
        for _, size in ipairs({ Glow.w, Glow.h, Details.width, Details.length, Details.offsetX, Details.offsetY, }) do
            check(size > 0 and size == math.floor(size), "whole screen pixels, so every side is as thick");
        end
        Glowing[Glow] = true;
    end;
    GL.stopHighlight = function (_, Glow) Glowing[Glow] = nil; end;
    _G.GetPhysicalScreenSize = function () return 1920, 1080; end;
    GL.Settings.isPerCharacter = no;

    Frames.load(ROOT, "UI/Widgets/ProgressBar.lua", GL);
    Frames.load(ROOT, "Interface/Locale.lua", GL);

    local Locale = Interface.Locale;
    local original = UI:theme().name;
    Locale:open();
    local Tiles = Locale.Picker.ThemeTiles;

    -- The game runs this once the layout gave the tiles their size
    local function resized()
        for _, Tile in pairs(Tiles) do run(Tile, "OnSizeChanged"); end
    end

    resized();
    check(Glowing[Tiles[original].Glow], "the active theme");
    equals(count(Glowing), 1, "one tile");

    for name, Tile in pairs(Tiles) do
        Tile.Pick:Click();
        resized();
        check(Glowing[Tile.Glow], name .. " after picking it");
        equals(count(Glowing), 1, "still one tile");
    end

    Locale:close();
    equals(UI:theme().name, original, "closing undoes the preview");

    -- The same tiles on the settings page, picking one there saves it
    local Theme;
    SettingsWindow.Pages = nil;
    Frames.load(ROOT, "Interface/Settings/Pages/General.lua", GL);
    for _, Group in ipairs(SettingsWindow.Pages.language.Groups) do
        for _, Setting in ipairs(Group.Settings) do
            if (Setting.id == "UI.theme") then Theme = Setting; end
        end
    end

    local saved;
    local set, isShared = GL.Settings.set, GL.Settings.isShared;
    GL.Settings.set = function (_, key, value) if (key == "UI.theme") then saved = value; end end;
    GL.Settings.isShared = function (_, key) return key == "UI.theme"; end;

    Glowing = {};
    local Row = SettingsWindow.Rows:build(UI.Stack(UI.Window("ThemeSetting")), Theme);
    Tiles = Row.Control;
    check(Row.Shared ~= nil, "says every profile uses the same theme");

    for name, Tile in pairs(Tiles) do
        Tile.Pick:Click();
        Row:refresh();
        resized();
        equals(saved, name, "saved right away");
        -- The closed /gl locale window has tiles too, only look at these
        for other, Other in pairs(Tiles) do
            equals(Glowing[Other.Glow] or false, other == name, other .. " after picking " .. name .. " in the settings");
        end
        equals(Row.ResetButton:IsShown(), name ~= Theme.default, "undo shows for " .. name);
    end

    SettingsWindow.Rows:reset(Theme);
    equals(saved, Theme.default, "undo goes back to the default");

    -- The guide stays open while its buttons open the settings
    Interface.BonusFeatures = stub();
    Frames.load(ROOT, "Interface/Onboarding.lua", GL);
    Interface.Onboarding:open();
    for name, Tile in pairs(Tiles) do
        Tile.Pick:Click();
        for other, Other in pairs(Interface.Onboarding.Picker.ThemeTiles) do
            equals(Other.isSelected, other == name, "the guide follows " .. name .. " picked in the settings: " .. other);
        end
    end
    for name, Tile in pairs(Interface.Onboarding.Picker.ThemeTiles) do
        Tile.Pick:Click();
        check(Tile.isSelected, name .. " picked in the guide");
    end
    Interface.Onboarding:close();

    GL.Settings.set, GL.Settings.isShared = set, isShared;
    UI:activateTheme(original);
    _G.GetPhysicalScreenSize = nil;
end);

--[[ SETTINGS PAGES ]]

test("Player lists keep the spaces inside names on Forever only", function ()
    local Definitions = {};

    local function find(Table)
        for _, Value in pairs(Table) do
            if (type(Value) == "table") then
                if (Value.id and Value.parse) then Definitions[Value.id] = Value; end
                find(Value);
            end
        end
    end

    SettingsWindow.Pages = nil;
    Frames.load(ROOT, "Interface/Settings/Pages/Reserves.lua", GL);
    find(SettingsWindow.Pages);

    local lists = 0;
    for id, Setting in pairs(Definitions) do
        if (Setting.parse(" a , b ") == "a,b") then
            lists = lists + 1;

            GL.isForever = true;
            equals(Setting.parse(" Cline Gloomhaunt , Bob "), "Cline Gloomhaunt,Bob", id .. " on Forever");
            GL.isForever = nil;
            equals(Setting.parse("Bob - Living Flame, Al"), "Bob-LivingFlame,Al", id .. " elsewhere");
        end
    end
    equals(lists, 3, "every list of names");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("Windows: all tests passed");
