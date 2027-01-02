# Gargul Test Suite

This directory contains automated tests for Gargul. New tests go in `Tests/Offline/`, which needs no game: logic, timers, messages between simulated players, and windows and clicks on fake frames. E2E scenarios are only for what fakes can't prove: Blizzard's own APIs, events and frames, and real chat and comms. While working on something, run the offline tests and the scenarios that touch it, and the full E2E suite before a release.

## Directory structure

```
Tests/
  Base.lua              -- Shared base for all tests: Assert helpers, generic log (GL.Tests.Assert, GL.Tests.log)
  Fakes/
    Env.lua             -- Private global environment for Gargul code, so fakes never write to _G
    CommTransport.lua   -- Replaces Comm:transmit in a virtual group: loopback for yourself, whispers for others
    Group.lua           -- Virtual group: fakes the raw WoW group APIs
    WhisperTransport.lua -- Comm and control messages over hidden whispers
    VirtualGroup.lua    -- /gl vg commands, roster sync and the roll bridge
    Loot.lua            -- Loot harness for E2E scenarios
    GroupLoot.lua       -- Group-loot roll harness (START_LOOT_ROLL, RollOnLoot, ConfirmLootRoll)
  Tools/
    WhisperCalibration.lua -- Measures how many whispers per second reach another player
    BugReportImport.lua -- Uses the settings from a /gl bug output, in profiles of their own
  E2E/
    Base.lua            -- E2E-specific base: Runner integration, startWith, next, retry, runStep, success, error
    PackMuleBase.lua    -- Table-driven case runner shared by the PackMule scenarios
    PackMule.lua        -- PackMule handout & error reporting (GL.Tests.E2E.PackMule)
    PackMuleRules.lua   -- PackMule rule matching, targets and guards (GL.Tests.E2E.PackMuleRules)
    PackMuleForever.lua -- PackMule Forever name handling (GL.Tests.E2E.PackMuleForever)
    PackMuleAward.lua   -- Award-driven assignLootToPlayer and disenchant (GL.Tests.E2E.PackMuleAward)
    AutoRollGroupLoot.lua -- Auto roll on group loot and PackMule's auto confirm (GL.Tests.E2E.AutoRollGroupLoot)
    RollOffBase.lua     -- Shared steps for the RollOff scenarios (real Master Looter UI, RollerUI and dialog clicks)
    RollOffAward.lua    -- Roll, stop, award via the award dialog (GL.Tests.E2E.RollOffAward)
    RollOffLootCouncil.lua -- Vote after the timer, retract, award with votes (GL.Tests.E2E.RollOffLootCouncil)
    RollOffTimer.lua    -- Re-roll the same item, timer expiry, "Name [2]" row (GL.Tests.E2E.RollOffTimer)
    RollOffReminder.lua -- "New roll without awarding" reminder and Clear (GL.Tests.E2E.RollOffReminder)
    RollOffReopen.lua   -- Reopen master looter button mid-roll (GL.Tests.E2E.RollOffReopen)
    RollOffDisenchant.lua -- Disenchant button, player selector, disenchanter popup (GL.Tests.E2E.RollOffDisenchant)
    RollOffGroup.lua    -- Roll with a virtual group member and award to them, their Gargul rolls by itself (GL.Tests.E2E.RollOffGroup)
    RollOffSoftresBonus.lua -- Softres bad luck protection: BR / BR S / BR+ buttons, consumption on win/use, reserved-only, settings, legacy exports (GL.Tests.E2E.RollOffSoftresBonus)
    GDKPAuction.lua     -- Single-item GDKP auction E2E (GL.Tests.E2E.GDKPAuction)
    GDKPMultiAuction.lua -- MultiAuction E2E (GL.Tests.E2E.GDKPMultiAuction)
  Offline/
    GargulMasterLoot.lua -- Gargul Master Loot tests that run outside the game (not in the TOC)
    BagInspector.lua -- /gl inspect asking, answers, lists and the consumable scan, outside the game (not in the TOC)
    RaidGroups.lua -- /gl groups sorting, invites, kicks and pasted rosters, outside the game (not in the TOC)
    WhisperTransport.lua -- Whisper transport chunking and reassembly, outside the game (not in the TOC)
    VirtualGroup.lua -- /gl vg invites, switching groups, leaving and reloading between simulated players, outside the game (not in the TOC)
    ItemTooltip.lua -- Item tooltip sections and every provider, outside the game (not in the TOC)
    GDKPPrices.lua -- GDKP item prices: the price order, all versions, split/merge and remembering, outside the game (not in the TOC)
    GDKPCuts.lua -- Who keeps their GDKP cut when the raid changes, outside the game (not in the TOC)
    GDKPAuctions.lua -- When the auctioneer window closes and multi-auction increments, outside the game (not in the TOC)
    GDKPRowInputs.lua -- Typing in GDKP lists while their rows change, outside the game (not in the TOC)
    GDKPMailCuts.lua -- Which mail the game's answers belong to, outside the game (not in the TOC)
    SettingsSearch.lua -- /gl settings definitions, search and case folding, outside the game (not in the TOC)
    SettingsPlayers.lua -- Settings that give items to specific players, outside the game (not in the TOC)
    AutoRoll.lua -- Auto roll rules: which rule decides, where it applies and group loot, outside the game (not in the TOC)
    PackMuleRules.lua -- Every case of the PackMule Rules E2E, outside the game (not in the TOC)
    SoftResSession.lua -- In-game soft-reserves: sessions, changes, sharing, whispers and windows, outside the game (not in the TOC)
    TradeReceived.lua -- Traded items are marked as received, outside the game (not in the TOC)
    SecretNames.lua -- Looking up raid members the game keeps secret in instances, outside the game (not in the TOC)
    AwardHistory.lua -- Giving an award to someone else, outside the game (not in the TOC)
    TradeTime.lua -- Reading the trade time left from tooltips in every locale, outside the game (not in the TOC)
    BugReportImport.lua -- Importing settings from a /gl bug output and going back, outside the game (not in the TOC)
    LootTables.lua -- Curated raid loot, item search, the scan question and the loot browser, outside the game (not in the TOC)
```

- **Tests/Base.lua** – Loaded first (TOC). Provides `GL.Tests.Assert` (assert, assertEquals, isNil) and `GL.Tests.log(message)` for any test type.
- **Tests/Fakes/Env.lua** – While a fake is installed, Gargul's functions (root, PackMule, AutoRoll, DroppedLoot, AwardedLoot, User, Events and all event listeners) run with a proxy environment via `setfenv`. Fakes register API overrides there with `Env:set(name, value)`. Never assign fakes to `_G`: an addon write to a Blizzard global taints it for the whole session, even after restoring it, and tainted Blizzard UI errors on secret values on Forever.
- **Tests/Fakes/Loot.lua** – Scoped loot harness that fakes master-loot server responses, group membership, error/warning output and (opt-in) `UnitName` for E2E tests. It shows its own `GargulTestsLootFrame` instead of Blizzard's loot frame. Fires `LOOT_READY`/`LOOT_OPENED` so PackMule runs through its real `GL.LOOT_ANNOUNCED` timer. Set `Loot.verbose = true` to dump every harness call.
- **Tests/Fakes/GroupLoot.lua** – Requires the Loot fake. Starts fake group-loot rolls and records `RollOnLoot`, `ConfirmLootRoll` and the confirm popup hide.
- **Tests/E2E/Base.lua** – Base for E2E scenarios: step runner, Runner UI integration, `startWith`, `next`, `retry`, `success`, `error`. Scenarios set metatable to `GL.Tests.E2E.Base`.
- **Tests/E2E/PackMuleBase.lua** – Builds Setup, one Runner step per case, and Cleanup from a `CASES` table. Saves and restores every touched setting, the PackMule rules and the active Auto roll profile's rules, resets PackMule and harness state between cases, and asserts both what should happen and what shouldn't (no extra handouts, errors, messages or rolls).
- **Tests/E2E/PackMule*.lua** and **Tests/E2E/AutoRollGroupLoot.lua** – The PackMule scenarios, see [PackMule scenarios](#packmule-scenarios).
- **Tests/Offline/AutoRoll.lua** – Loads the real Auto roll, PackMule and ItemDataManager code. Covers which rule decides (item, name, quality), Do nothing, Gargul rolls versus group loot, items sharing a name, name rules with spaces or special characters, the group loot safety checks and the roll values sent to the game. For PackMule: overlapping name rules, items sharing a name and rules sharing a round robin.
- **Tests/Offline/PackMuleRules.lua** – Runs every case in `Tests/E2E/PackMuleRules.lua` with the same step runner and fake loot window as the game, the real PackMule, DroppedLoot, User, Events and Timers code and a fake clock. Every case gets its own run, so one failure doesn't hide the rest, and Lua errors in event listeners fail the test.
- **Tests/E2E/GDKPAuction.lua** – GDKP single-item auction E2E (create session, open Auctioneer via item, start auction, bid minimum, assert award, cleanup).
- **Tests/E2E/GDKPMultiAuction.lua** – GDKP MultiAuction E2E (create session, open MultiAuction, fill items, version check, expired countdown bar, terminate, cleanup).
- **Tests/Offline/GargulMasterLoot.lua** – Loads the real Gargul Master Loot, GroupLoot, Shims, Timers and version comparison code with stubbed WoW APIs and a fake clock. Covers what the E2E suite stubs out: hiding roll frames, the loot method switch and its timeouts, guild checks, the opt-in dialog's guild checkbox and `GL.SetLootMethod` in combat. Also covers one session per group, coverage fingerprints, cross-realm names, missing pass grouping, boss fights that block addon messages (silent players, items assigned or rolled during one and reloading halfway), other addons hooking RollOnLoot, auto roll reminders, bag space, cleaned up text, removing players, status lines, the violation popup, item rules (precedence, the cap and how they reach everyone in the session), qualities and items that go to specific players and what decides an item's action.
- **Tests/Offline/BagInspector.lua** – Loads the real bag check, ItemDataManager and Gargul_ItemData with a simulated raid and a fake clock. Covers answering older versions, asking only about new items, late and missing answers, players who join, items sharing a name, lists, needed amounts, splitting the chat report, the one-time scan for consumables, an outdated Gargul_ItemData folder and item scans after a game update (new, slow, renamed and changed items, logging out early or halfway).
- **Tests/Offline/SettingsPlayers.lua** – Loads PackMule and the real Gargul Master Loot and PackMule quality rows and item rule lists with fake frames. Covers picking Specific players, typing and saving names, switching back, resetting, picking or removing a rule while typing, how shared settings describe them, what "Check an item" says for Gargul Master Loot and every rule list grouped by the instance its items drop in (headings, Other, the filter).
- **Tests/Offline/BoostedRollButton.lua** – Loads the real boosted roll and roll bracket settings with fake frames, and the part of RollOff that adds the button. Covers dragging the boosted roll button between the roll brackets, what gets saved, broken positions, older versions and the extra Softres buttons.
- **Tests/Offline/GDKPMutators.lua** – Loads the real default mutators editor with fake frames. Covers that a mutator is never lost while its name or numbers are invalid, and that player names in "Apply to" survive.
- **Tests/Offline/GDKPCuts.lua** – Loads the real GDKP pot code with a fake raid. Covers players added by hand, raiders who leave and return, raiders without a base cut, renaming, deleting, clearing, importing and who "Auto apply to" matches.
- **Tests/Offline/GDKPAuctions.lua** – Loads the real auctioneer and multi-auction classes with a fake client. Covers when the auctioneer window closes after an item and multi-auctions without an increment, also from older versions.
- **Tests/Offline/GDKPRowInputs.lua** – Loads the real multi-auction, setup and queue rows with fake frames. Covers that what's typed for one item never ends up on another when the rows shift.
- **Tests/Offline/GDKPMailCuts.lua** – Loads the real mail cuts window with a fake mailbox and clock. Covers collecting or sending other mail in between, late answers, "Mail All" and unlocking the session halfway.
- **Tests/Offline/SoftResSession.lua** – Gives every simulated player their own copy of the real SoftRes and session code, and passes their messages around with a fake clock. Covers the rules, hidden sessions, changes to imported lists, late joiners, two people editing at once, taking over, a host who lost assist, players from other realms, forged senders, whispers, loot and roll messages, the CSV, the softres.it export (also from `/gl export` once the list is cleared), what older versions read, the real windows on fake frames, when the host is asked to scan their item data (start, unlock, take over) and whispered names found in the curated loot alone.
- **Tests/Offline/LootTables.lua** – Loads the real `Data/Loot` files, LootTables, ItemDataManager, ItemPicker and loot browser with fake frames. Covers which loot file each client loads, instance and boss order, translated names, loading item names in batches (unknown items, retries, combat), which instance an item belongs to, searching curated and scanned items, when the scan question shows, the scan after Enable & Reload, the browse button and the raid > boss > item browser (raids or dungeons first when there are both, instance icons and boss portraits, picking, going back, starting at the current instance, closing it).
- **Tests/Offline/TradeReceived.lua** – Loads the real event, trade window, award and player name code with a fake trade window. Covers partner names the game drops or shortens, trades wiped right before they complete, swapped items, trades that fell through, how old an award can be and the disenchanter.
- **Tests/Offline/SecretNames.lua** – Loads the real player name, color and Player code in a raid instance on Forever, where the game returns secret values for a player's name. Covers the sender of a message, recognizing yourself, class colors, raid units that are secret too and clients without secret values.
- **Tests/Offline/AwardHistory.lua** – Loads the real award history, player selector, award and player name code with fake frames. Covers who an award can go to instead (the group, who left, who rolled or won something that raid, typed names), realms, classes and Forever's last names, and that changing an item that's too old to trade isn't announced, broadcast or traded.
- **Tests/Offline/TradeTime.lua** – Loads the real tooltip reading code with the game's own texts. Covers the trade time left in every locale, also when the client doesn't pick the singular or plural itself (Forever), and items without trade time.
- **Tests/Offline/BugReportImport.lua** – Makes a real `/gl bug` output for one simulated player and imports it for another. Covers what a report holds, the preview, which settings, rules and scales change, going back (also after a reload or on another character), older reports and broken ones.
- **Tests/Offline/UIWidgets.lua** – Loads the real UI library with fake frames. Covers dragging scrollbars, tabs, dropdowns (refilling, long lists and picking several options), color swatches, the editable table, what windows share (Escape, saved scale, menu button) and the error on a settings page. The fake frames are in `Tests/Offline/Fakes/Frames.lua`, use those for other tests that need real widgets (`Frames.hideUI()` and `showUI()` are Alt-Z, set `Frames.onError` to expect an error).
- **Tests/Offline/ThemeOverview.lua** – Loads the real `Test.lua` and UI library with fake frames and stand-in windows. Covers that the theme overview in `/gl t` never overlaps or leaves the screen, its 5 minute timers, hidden controls and what comes back on close.
- **Tests/Offline/Windows.lua** – Draws the real windows with fake frames. Covers hiding the whole interface (Alt-Z, cinematics) and bringing it back, the item boxes of the roll off and award windows, what closing the settings does, which theme tile glows and player lists on Forever.

## Quick start

### Offline tests

Run from the addon folder with the bundled Lua 5.1, no game needed. Exits non-zero when a test fails.

```bash
Scripts/bin/lua5.1 Tests/Offline/GargulMasterLoot.lua      # macOS
Scripts\bin\lua5.1.exe Tests\Offline\GargulMasterLoot.lua  # Windows
Scripts\bin\lua5.1.exe Tests\Offline\BagInspector.lua      # Windows, bag check
Scripts\bin\lua5.1.exe Tests\Offline\RaidGroups.lua        # Windows, raid groups
Scripts\bin\lua5.1.exe Tests\Offline\WhisperTransport.lua  # Windows, whisper transport
Scripts\bin\lua5.1.exe Tests\Offline\VirtualGroup.lua      # Windows, virtual groups
Scripts\bin\lua5.1.exe Tests\Offline\ItemTooltip.lua       # Windows, item tooltips
Scripts\bin\lua5.1.exe Tests\Offline\GDKPPrices.lua        # Windows, GDKP item prices
Scripts\bin\lua5.1.exe Tests\Offline\GDKPCuts.lua          # Windows, GDKP cuts when the raid changes
Scripts\bin\lua5.1.exe Tests\Offline\GDKPAuctions.lua      # Windows, GDKP auctioneer and increments
Scripts\bin\lua5.1.exe Tests\Offline\GDKPRowInputs.lua     # Windows, typing in GDKP lists
Scripts\bin\lua5.1.exe Tests\Offline\GDKPMailCuts.lua      # Windows, mailing GDKP cuts
Scripts\bin\lua5.1.exe Tests\Offline\SettingsSearch.lua    # Windows, settings window search
Scripts\bin\lua5.1.exe Tests\Offline\SettingsPlayers.lua   # Windows, settings with specific players
Scripts\bin\lua5.1.exe Tests\Offline\BoostedRollButton.lua # Windows, spot of the boosted roll button
Scripts\bin\lua5.1.exe Tests\Offline\AutoRoll.lua          # Windows, Auto roll rules
Scripts\bin\lua5.1.exe Tests\Offline\PackMuleRules.lua     # Windows, PackMule rules
Scripts\bin\lua5.1.exe Tests\Offline\SoftResSession.lua    # Windows, in-game soft-reserves
Scripts\bin\lua5.1.exe Tests\Offline\TradeReceived.lua     # Windows, traded items marked as received
Scripts\bin\lua5.1.exe Tests\Offline\SecretNames.lua       # Windows, secret player lookups in instances
Scripts\bin\lua5.1.exe Tests\Offline\AwardHistory.lua      # Windows, giving an award to someone else
Scripts\bin\lua5.1.exe Tests\Offline\TradeTime.lua         # Windows, trade time left in tooltips
Scripts\bin\lua5.1.exe Tests\Offline\BugReportImport.lua   # Windows, settings from a bug report
Scripts\bin\lua5.1.exe Tests\Offline\LootTables.lua        # Windows, curated raid loot and the loot browser
```

### E2E tests (Launcher)

Type `/gl t`, select scenarios (all are checked by default) and click **Start**. The same window then shows step progress: the active scenario is expanded and the previous one collapses when the next starts. The log below follows the running step, click a step to pin its log (click again to follow again). Closing the window doesn't stop the run, `/gl t` brings it back. When everything is done, **Show logs** opens `/gl xda` and **Back** returns to the scenario list. The Forever names scenario is only listed on the Forever client.

### UI test harnesses and dev tools

Below the scenarios, `/gl t` lists every UI test harness (Open/Close) and every test or tool that runs without arguments (Run/Close), hover the button for what it does. The search box above them filters on label and description. They're registered in `Test.Harnesses` and `Test.Tools` at the bottom of `Test.lua`.

### Release zips

Test code isn't packaged: the TOC test block sits between `#@do-not-package@` markers and `.pkgmeta` ignores `Test.lua`, `Tests/` and `Interface/Tests/`. `/gl tests` is registered from `Interface/Tests/Launcher.lua`, so it only exists in a dev checkout.

### E2E tests (manual)

```lua
-- Single-item GDKP auction E2E
/run Gargul.Tests.E2E.GDKPAuction:start()
/run Gargul.Tests.E2E.GDKPAuction:stop()

-- RollOff E2Es (swap RollOffAward for RollOffLootCouncil, RollOffTimer, RollOffReminder, RollOffReopen, RollOffDisenchant or RollOffSoftresBonus)
/run Gargul.Tests.E2E.RollOffAward:start()
/run Gargul.Tests.E2E.RollOffAward:stop()

-- MultiAuction E2E
/run Gargul.Tests.E2E.GDKPMultiAuction:start()
/run Gargul.Tests.E2E.GDKPMultiAuction:stop()

-- PackMule E2Es (swap PackMule for PackMuleRules, PackMuleForever, PackMuleAward or AutoRollGroupLoot)
/run Gargul.Tests.E2E.PackMule:start()
/run Gargul.Tests.E2E.PackMule:stop()

-- Dump every loot harness call while a PackMule E2E runs
/run Gargul.Tests.Fakes.Loot.verbose = true
```

## Trial accounts

Since patch 12.1.7 (Forever 1.60.1) trial accounts can't send or receive addon messages, invite or be invited. Testing still works:

- **Solo:** on a trial account `Comm:transmit` (shipped code) hands messages to yourself straight to `Comm:listen`, so solo roll-offs and every solo E2E work, in releases too. Try the same on other accounts with "Comm loopback" in `/gl t`.
- **With other testers:** group up with `/gl vg invite <name>`, the other side gets an alert: click it to accept or decline (or run `/gl vg accept`). Accepting leaves the virtual group they were in. Gargul then believes you're grouped (only the raw WoW group APIs are faked) and comm messages for the others go over hidden whispers. Paid accounts in a virtual group use whispers too, they can't hear trial accounts either. Your `/roll` results are forwarded to the group, and so is everything you or Gargul send to party, raid or raid warning (shown as `[Virtual raid]` lines), so GDKP chat bids work. Roll windows are shortened by the time the start message spent in the whisper queue.
- **Commands:** "Virtual group" in `/gl t` opens a window (`Interface/Tests/VirtualGroup.lua`) with the roster, whisper counters and buttons for all of these. Or type `/gl vg invite <name>`, `accept`, `decline`, `leave`, `kick <name>`, `disband`, `raid`, `assist <name>`, `status`. The group survives a `/reload` (or a relog within 10 minutes): Gargul restores it and asks the others whether they're still in it. Whoever doesn't answer within about 30 seconds is dropped.
- **Throughput:** the server queues whispers and delivers about 1.4 per second, bursts lose lines. The transport sends one 255 character line per second (about 170 bytes of payload), so keep tests small: two items in a multi-auction, a handful of players. Messages that hold the full current state (master loot heartbeat, equipped gear, GDKP queue, loot council votes) replace an older copy that hasn't started going out yet. Measure again with "Whisper rate calibration" in `/gl t`.
- **Two-player E2E:** "RollOff Virtual Group E2E" is only listed while you're in a virtual group and starts unchecked (the solo roll-off scenarios refuse to run in a group). Run it as the leader: it whispers the other member a hidden command, their Gargul clicks MS on the roll window and reports back once the award reached them.
- **Not covered:** real loot windows, master loot candidates, and trading. Whisper bids only count while solo, like in a real group. The PackMule E2Es fake the group themselves, starting one leaves the virtual group.

## Prerequisites

- **RollOff E2Es:** Be solo (not in a group), have no unlocked GDKP session, and carry at least one item in your bags (two different items for Reminder). They pin and restore the roll settings, delete the awards they create, and use real clicks. Alt-click can't be faked, so they pass items through `MasterLooterUI:draw(link)`, the same path alt-click takes.
- **RollOff Softres Bonus E2E:** Same as the other RollOff E2Es, plus 5 different items in your bags. It imports its own Softres seeds built from those items and restores your Softres, Boosted Roll and PlusOne data afterwards.
- **GDKP Auction E2E:** Tradeable item in bags, active GDKP session (test creates one).
- **GDKP MultiAuction E2E:** Be in a real or virtual group (2+ players), tradeable items in bags. Over the whisper transport only 2 items are auctioned (`maxItems` overrides that).
- **PackMule E2Es:** No real group or loot required. They temporarily replace loot and group APIs until cleanup, so don't queue them with scenarios that need real state. Item data is warmed in the Setup step; the Award scenario adds and removes its own award history entries.

## E2E scenario flow (examples)

### GDKPAuction

1. Open GDKP Overview → Create Session → fill details → Create session  
2. Close GDKP windows  
3. Open single Auctioneer via item (addItemLink)  
4. Set Min 500, Inc 100, Time 10, Anti Snipe 5  
5. Click Start → assert auction started  
6. Assert Bidder visible, click Minimum → assert bid 500  
7. Wait for auction end → assert item awarded to self at 500  
8. Remove from award history, force-delete session, close windows  

### GDKPMultiAuction

1. Open GDKP Overview → Create Session → fill details → Create session  
2. Close GDKP windows  
3. Open MultiAuction → fill from inventory → select items → Next  
4. Version check → click Start → wait for client  
5. Expire a countdown bar and hand it to another owner → stop, recolor and refresh its old row without errors → assert the row gets a new bar  
6. Terminate → confirm → verify termination → close windows → delete session  

## PackMule scenarios

Every PackMule scenario runs Setup (install harness, save settings, warm item cache), one step per case, then Cleanup (restore settings and shimmed APIs).

- **PackMule Handout & Errors** – multi-page windows, slow successes, every error category, batching, retries reported once, delayed errors matched in order, silent failures, unrelated UI errors, closing with pending handouts or errors.
- **PackMule Rules** – item ID, name and wildcard rules, every quality operator, priorities, `IGNORE`, any-of and `!` targets, `SELF`/`DE`/`RR`/`RANDOM`, ineligible and absent players, BoP, legendary, (un)tradable lists, recipes, disabled/Shift/not master looter, locked slots, gold, timer lifecycle and window changes. All of it runs offline, the game only runs the cases marked with `inGame`. To run everything in the game: `/run Gargul.Tests.E2E.PackMuleRules.allCases = true` and start it again.
- **PackMule Forever Names** (Forever only) – multi-word names, comma separation, placeholders, hyphenated and first-name-only candidates, ambiguous first names.
- **PackMule Award** – `addWinner` auto-assign (and marking the award received), auto-assign off, items outside the window, non-candidate winners, disenchant, failed handouts.
- **Auto Roll Group Loot** – Need/Greed/Pass quality rules, item and name rules beating them, Do nothing, Gargul-only rules, off and master-loot guards, BoP assist rules, pet/recipe/quest filters, item rule bypass, PackMule's roll confirmation, solo and group container auto loot, turning off after leaving the group. Cases set Auto roll rules with `autoRoll` (the active profile's data).

### Adding a PackMule case

Add a table to the scenario's `CASES`. The field reference lives at the top of `Tests/E2E/PackMuleBase.lua`.

```lua
{
    title = "Quality rule hands uncommon items to the target",
    rules = { { operator = ">=", quality = 2, target = "PackMuleTarget", }, },
    items = { { id = 25, quality = 2, }, { id = 35, quality = 1, }, },
    expect = {
        handouts = { [25] = "PackMuleTarget", }, -- itemID = player or { players }, "SELF" for the master looter
        untouched = { 35, },                     -- never attempted, still in the window
    },
},
```

Anything not listed in `expect` fails the case: unexpected handouts, loot errors, error/warning messages and group-loot rolls. Use `arrange` to shape the harness (fail a handout, lock a slot, mark a player ineligible) and `check` for custom assertions.

PackMule Rules has `coveredOffline` set: new cases only run in `Tests/Offline/PackMuleRules.lua`. Add `inGame = true` when a case proves something the offline test can't, every one of them adds at least 1.5 seconds to the suite.

## Adding a new E2E scenario

Check first whether an offline test or an extra step in an existing scenario can cover it, every scenario makes the suite longer.

1. Add **Tests/E2E/YourScenario.lua**.
2. Set `GL.Tests.E2E.YourScenario` and metatable `__index = GL.Tests.E2E.Base`.
3. Define `scenarioName = "YourScenario"`, `E2E_STEPS`, and implement `stop()`, `start(skipRunnerOpen)`, and step functions (`step1_...`, etc.).
4. Implement `getStepTitles()` for the Launcher (return step title strings from your steps table).
5. Register in **Interface/Tests/Launcher.lua**: add `{ key = "YourScenario", label = "Your Label" }` to `E2E_SCENARIOS`. The next scenario starts half a second after yours finishes, add `delayAfter` (seconds) when it still cleans up after that.

## Shared assertions (Tests/Base.lua)

For any test that uses `GL.Tests`:

- `GL.Tests.Assert:assert(condition, message)` – condition is truthy  
- `GL.Tests.Assert:assertEquals(expected, actual, message)`  
- `GL.Tests.Assert:isNil(value, message)`  
- `GL.Tests.Assert:reset()` – clear failures  
- `GL.Tests.log(message)` – generic log (Gargul:xd). E2E steps use the E2E Base `self:log()` which also appends to the Runner.

## Troubleshooting

- **E2E test stuck:** `/run Gargul.Tests.E2E.GDKPAuction:stop()` or `GDKPMultiAuction:stop()` to cleanup.
- **PackMule E2E interrupted:** `/run Gargul.Tests.E2E.PackMule:stop()` (or the scenario you ran) restores settings and shimmed APIs. If a script error interrupts teardown, `/reload` restores the native client state.
- **PackMule E2E queueing:** The queue runs one scenario at a time and PackMule restores its shimmed loot/group globals in Cleanup, so the GDKP E2Es after it see real state. If a PackMule scenario errors before Cleanup, `/reload` before running the GDKP ones.
- **PackMule case failed:** The failure dumps the harness log, captured messages and PackMule state via `Gargul:xd`. Rerun with `Gargul.Tests.Fakes.Loot.verbose = true` for a call-by-call trace.
- **Item not cached:** Setup retries item info for a while; if it still fails, mouse over the item once or rerun.
- **Runner not updating:** Ensure TOC order is Base.lua → E2E/Base.lua → E2E scenario files.
- **Check state:** `/run print(Gargul.Tests.E2E.GDKPAuction.isRunning)` (or the scenario you ran).
- **Script errors:** `/console scriptErrors 1` and run again.
- **Clean run:** `/reload` between runs to reset UI/state.

## Best practices

1. **Cleanup** – Scenarios should close windows, soft-delete sessions, and schedule permanent ledger cleanup where needed.
2. **Step isolation** – Each step checks `if (not self.isRunning) then return; end` and uses `self:success()` / `self:error()` so the Runner shows status.
3. **Retries** – Use `self:retry(delay)` for async or flaky UI; define `MAX_RETRIES` per step where appropriate.
4. **Prerequisites** – Document and assert what each scenario needs (group, items, etc.).
