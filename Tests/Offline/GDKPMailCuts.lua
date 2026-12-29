--[[
    Offline tests for mailing GDKP cuts, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/GDKPMailCuts.lua

    Loads the real Interface/GDKP/Distribute/MailCuts.lua with fake frames, a fake mailbox and a fake clock. Covers which
    mail the game's answers belong to, so nobody is paid twice or marked as paid too early. Not part of the TOC.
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

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");

local function nothing() end

local now, gold, Timers = 0, 0, {};
local Session, Paid, Messages, Mails, Hooks, Listeners = {}, {}, {}, {}, {}, {};

_G.strlen, _G.strjoin = string.len, function (separator, ...) return table.concat({ ... }, separator); end;
_G.tremove = table.remove;
_G.Gargul_L.CHAT = _G.Gargul_L;
_G.GetTime = function () return now; end;
_G.GetServerTime = function () return now; end;
_G.GetMoney = function () return gold; end;
_G.date = function () return "now"; end;
_G.ClearSendMail, _G.SetSendMailMoney = nothing, nothing;
_G.hooksecurefunc = function (name, fn) Hooks[name] = fn; end;

--- Mailing takes the gold right away, the answer comes later
_G.SendMail = function (recipient)
    table.insert(Mails, recipient);
    gold = gold - Session.Pot.Cuts[recipient] - 30;
    Hooks.SendMail();
end;
_G.TakeInboxItem, _G.TakeInboxMoney = nothing, nothing; -- AutoLootMailItem doesn't exist here

local function say(_, message)
    table.insert(Messages, message);
end

local GL = Frames.start(ROOT, {
    Events = {
        register = function (_, identifier, event, fn)
            if (type(identifier) == "table") then
                for _, Event in ipairs(identifier) do
                    Listeners[Event[1]] = { event = Event[2], fn = event, };
                end
                return;
            end

            Listeners[identifier] = { event = event, fn = fn, };
        end,
        unregister = function (_, Identifiers)
            for _, identifier in ipairs(Identifiers) do
                Listeners[identifier] = nil;
            end
        end,
        fire = nothing,
    },
    GDKP = { Session = {
        byID = function () return Session; end,
        getActive = function () return Session; end,
        copperOwedToPlayer = function (_, player)
            return Session.lockedAt and not Paid[player] and Session.Pot.Cuts[player] or 0;
        end,
        registerGoldMail = function (_, player) Paid[player] = (Paid[player] or 0) + 1; end,
    }, },
    Interface = { GDKP = { Distribute = {}, Overview = { playerName = function (_, player) return player; end, }, }, },
    Player = { classByName = nothing, },
    User = { groupMembers = function () return {}; end, },
    after = function (_, seconds, identifier, fn) Timers[identifier] = { at = now + seconds, fn = fn, }; end,
    interval = nothing,
    cancelTimer = function (_, identifier) Timers[identifier] = nil; end,
    copperToMoney = function (_, copper) return tostring(copper); end,
    error = say,
    explode = function (_, text)
        local Parts = {};
        for part in text:gmatch("[^.]+") do
            table.insert(Parts, part);
        end

        return Parts;
    end,
    formatPlayerName = function (_, player) return player; end,
    mailIsShown = true,
    printfn = function () return ""; end,
    registerForInit = nothing,
    round = function (_, value) return value; end,
    success = say,
    toboolean = function (_, value) return value and true or false; end,
    unitPlayerName = function (_, player) return player; end,
    warning = say,
});

--- Load the real table helpers
Frames.load(ROOT, "Utils/Tables.lua", GL);
Frames.load(ROOT, "UI/Widgets/Chip.lua", GL);
Frames.load(ROOT, "UI/Widgets/Card.lua", GL);
Frames.load(ROOT, "Interface/GDKP/Distribute/MailCuts.lua", GL);

local MailCuts = GL.Interface.GDKP.Distribute.MailCuts;
MailCuts:_init();

--- Let time pass, timers run in order
local function pass(seconds)
    local target = now + seconds;

    while (true) do
        local nextID;
        for identifier, Timer in pairs(Timers) do
            if (Timer.at <= target and (not nextID or Timer.at < Timers[nextID].at)) then
                nextID = identifier;
            end
        end

        if (not nextID) then
            break;
        end

        local Timer = Timers[nextID];
        Timers[nextID] = nil;
        now = math.max(now, Timer.at);
        Timer.fn();
    end

    now = target;
end

--- An answer from the game
local function answer(event, itemID)
    for _, Listener in pairs(Listeners) do
        if (Listener.event == event) then
            Listener.fn(event, itemID);
            break;
        end
    end
end

local function moneyChanged(amount)
    gold = gold + amount;

    if (Listeners.MailCutsMoneyListener) then
        Listeners.MailCutsMoneyListener.fn("PLAYER_MONEY");
    end
end

local function said(message)
    for _, text in ipairs(Messages) do
        if (text:find(message, 1, true)) then
            return true;
        end
    end

    return false;
end

--- A locked session that owes ann, bob and cat 100 copper each
local function start()
    pass(60);
    MailCuts:close();
    MailCuts.Current, MailCuts.foreignMailUntil = nil, nil;
    MailCuts:setSending(false);
    Timers, Paid, Messages, Mails, gold = {}, {}, {}, {}, 100000;
    Session = { ID = "1", lockedAt = 1, Pot = { Cuts = { ann = 100, bob = 100, cat = 100, }, }, };
    MailCuts:open();
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ TESTS ]]

test("A mail that's answered is paid", function ()
    start();
    MailCuts:mailSingleCut("ann");
    equals(Paid.ann, nil, "not before the answer");
    answer("MAIL_SUCCESS");

    equals(Paid.ann, 1, "paid once");
    check(not MailCuts:pendingMail(Session, "ann"), "nothing left to check");
end);

test("An answer about an item from the inbox isn't about a cut", function ()
    for _, event in ipairs({ "MAIL_SUCCESS", "MAIL_FAILED", }) do
        start();
        MailCuts:mailSingleCut("ann");
        answer(event, 19019);

        check(MailCuts.Current ~= nil, event .. ": still waiting for our own answer");
        equals(Paid.ann, nil, event .. ": not paid yet");
        answer("MAIL_SUCCESS");
        equals(Paid.ann, 1, event .. ": paid by its own answer");
    end
end);

test("Taking gold from the inbox while a cut is on its way leaves it to the player", function ()
    for _, event in ipairs({ "MAIL_SUCCESS", "MAIL_FAILED", }) do
        start();
        MailCuts:mailSingleCut("ann");
        Hooks.TakeInboxMoney();
        answer(event);

        equals(Paid.ann, nil, event .. ": not marked as paid");
        check(MailCuts:pendingMail(Session, "ann") ~= nil, event .. ": unconfirmed");

        MailCuts:mailPlayerCut("ann");
        equals(#Mails, 1, event .. ": not mailed again");
    end
end);

test("Gold from the inbox can't make a sent mail look unsent", function ()
    start();
    _G.SendMail, MailCuts.realSendMail = function (recipient) table.insert(Mails, recipient); end, _G.SendMail;
    MailCuts:mailSingleCut("ann");
    _G.SendMail, MailCuts.realSendMail = MailCuts.realSendMail, nil;

    Hooks.TakeInboxMoney();
    moneyChanged(5000); -- The inbox gold comes in before ours leaves
    moneyChanged(-130);
    pass(16);

    check(MailCuts:pendingMail(Session, "ann") ~= nil, "unconfirmed, not offered again");
    equals(Paid.ann, nil, "nor marked as paid");
end);

test("A cut waits until collected mail is answered", function ()
    start();
    Hooks.TakeInboxMoney();
    MailCuts:mailSingleCut("ann");
    equals(#Mails, 0, "not while it's unanswered");

    answer("MAIL_SUCCESS");
    MailCuts:mailSingleCut("ann");
    equals(#Mails, 0, "nor right after, one mail can get several answers");

    pass(3);
    MailCuts:mailSingleCut("ann");
    equals(#Mails, 1, "a moment later it works");
end);

test("Collecting several mails needs every answer", function ()
    start();
    Hooks.TakeInboxItem();
    Hooks.TakeInboxItem();
    answer("MAIL_SUCCESS", 1);
    pass(3);
    check(MailCuts:otherMailInFlight(), "one to go");
    answer("MAIL_SUCCESS", 2);
    pass(3);
    check(not MailCuts:otherMailInFlight(), "done");
end);

test("Collected mail that's never answered doesn't block mailing", function ()
    start();
    Hooks.TakeInboxItem();
    pass(16);
    MailCuts:mailSingleCut("ann");
    answer("MAIL_SUCCESS");

    equals(Paid.ann, 1, "paid");
end);

test("A late answer doesn't pay the next cut", function ()
    start();
    MailCuts:mailSingleCut("ann");
    Hooks.TakeInboxMoney();
    answer("MAIL_SUCCESS");

    MailCuts:mailSingleCut("bob");
    equals(#Mails, 1, "the other answer is still due");
    answer("MAIL_SUCCESS");
    equals(Paid.bob, nil, "bob isn't paid by it");

    pass(3);
    MailCuts:mailSingleCut("bob");
    answer("MAIL_SUCCESS");
    equals(Paid.bob, 1, "bob gets paid after that");
end);

test("Another mail from the player still counts as one answer", function ()
    start();
    MailCuts:otherMailSent();
    answer("MAIL_SUCCESS");
    MailCuts:mailSingleCut("ann");

    equals(#Mails, 1, "no extra wait");
end);

test("Mail All waits for collected mail and pays everyone once", function ()
    start();
    MailCuts:mailAllCuts();
    answer("MAIL_SUCCESS");
    Hooks.TakeInboxMoney();
    pass(5);
    equals(#Mails, 1, "waits");
    check(MailCuts.MailAll ~= nil, "still running");

    answer("MAIL_SUCCESS");
    pass(5);
    answer("MAIL_SUCCESS");
    pass(5);
    answer("MAIL_SUCCESS");
    pass(5);

    equals(#Mails, 3, "three mails");
    check(Paid.ann == 1 and Paid.bob == 1 and Paid.cat == 1, "everyone once");
    check(said("All cuts were mailed!"), "and says so");
end);

test("Unlocking the session during Mail All doesn't claim everyone is paid", function ()
    start();
    MailCuts:mailAllCuts();
    Session.lockedAt = nil;
    answer("MAIL_SUCCESS");
    pass(5);

    equals(#Mails, 1, "it stopped");
    check(not said("All cuts were mailed!"), "no false claim");
    check(not MailCuts.Window:IsShown(), "the window is closed");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("GDKPMailCuts: all tests passed");
