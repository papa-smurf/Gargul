local _, GL = ...;

local L = Gargul_L;

---@type Settings
local Settings = GL.Settings;

---@class Commands
GL.Commands = GL.Commands or {
    CommandDescriptions = {
        --[[ GDKP commands ]]
            auction = L["Open the Auctioneer UI where you can auction off items for a GDKP session (requires an active GDKP session!)"],
            bid = L["Open the window which lets you bid during a GDKP multi-auction"],
            gdkp = L["Open the GDKP UI where you can manage your GDKP sessions"],
            importprices = L["Open an import window with which you can import per-product minimum and increment settings"],
            multiauction = L["Auction off multiple items at once in your GDKP raids. This requires all participants to have an up-to-date version of Gargul!"],

        awardondate = L["In case you need to award something retroactively you can use this command: /gl awardOnDate [winnerName] [yy-mm-dd] [itemLink]"],
        award = L["Open the award window. Optionally accepts an ItemLink as an argument: /gl award [itemLink?]"],
        awardhistory = L["Open the award history window which shows recently awarded items and their rolls"],
        autoroll = L["Open the Auto roll rules. Automatically roll need, greed or pass on Gargul rolls and group loot, by quality, item or name"],
        boostedrolls = L["Open the Boosted Rolls UI that allows you to easily manage roll boosts."],
        bugreport = L["Include the output of this command when filing a bug report on the Gargul discord server"],
        commtrace = L["Export Gargul's recorded comm traffic for support/debugging (enable the recorder in Settings > Advanced first). Use /gl commtrace, /gl commtrace prev, or /gl commtrace clear"],
        clearplusones = L["Clear all plus one values"],
        cleardisenchanter = L["Clear the disenchanter entry so you can pick a new one the next time around"],
        setdisenchanter = L["Sets the disenchanter entry directly without having to select one: /gl sd [mydisenchanter]"],
        dft = L["Open the DFT importer. Data exported from your DFT sheet can be imported here"],
        cpr = L["Open the classicpr importer. Data exported from https://classicpr.io/ can be imported here"],
        rrobin = L["Open the RRobin importer. Data exported from https://rrobin.net/ can be imported here"],
        export = L["Export dropped loot to a CSV format which is compatible with TMB for example."],
        extras = L["Open the bonus features window, a list of lesser-known Gargul tools like the bag check, raid groups and auto roll"],
        gml = L["Gargul Master Loot (master loot via group loot): /gl gml starts it, /gl gml stop ends it, /gl gml status shows who's protected"],
        gear = L["Open the worn gear window which shows the equipped gear Gargul picked up for everyone in your group during roll offs"],
        groups = L["Open the group window where you can provide a roster from csv/raidhelper/wowhead so that you can: see who's missing and sort groups automatically"],
        import = L["Opens the general import window that includes shortcuts to the TMB, Softres or loot priority importers"],
        inspect = L["Check who brought which items and how many, e.g. consumables (players need Gargul!). Open the window to search by name, or check items right away: /gl inspect itemID1, itemID2 or item links"],
        locale = L["Open the (chat) language selection window"],
        lootpriority = L["Open the loot priority editor where you can edit / clear loot priorities. These are the same priorities as imported by the TMB importer, clearing them here clears them for TMB as well"],
        minimap = L["Open the minimap icon settings"],
        packmule = GL.isRetail
            and L["Open the Auto roll rules. Automatically roll need, greed or pass on Gargul rolls and group loot, by quality, item or name"]
            or L["Open Automatic loot (PackMule), which gives dropped items to specific players while you master loot, very helpful with green items for example"],
        perf = L["Start tracking how much CPU time Gargul's own code uses. Type /gl perf again to stop and see the slowest calls"],
        plusones = L["Open the PlusOnes window that allows you to check and manipulate all plus one values"],
        raidcsv = L["Output everyone currently in the group in a CSV format"],
        rescanitems = L["Scan all items again so the item search finds new and changed items. This takes a few minutes, use the command again to see the progress"],
        resetui = L["Reset Gargul's UI sizes and positions. Useful in case something went out of bounds!"],
        resetsettings = L["Reset the settings of the profile you're using. This can't be undone!"],
        rolloff = L["Open the RollOff UI where you can announce an item for players to roll on: /gl award [itemLink?]"],
        rolls = L["Reopen the roll window of the current (or last) roll off, rolls included. Useful if you closed it by accident or want to check the rolls again"],
        settings = L["Open the settings window. Add a page or words to search for: /gl settings gdkp, /gl settings outbid sound"],
        start = L["Open the quick start guide for GDKP, Softres, loot council, auto looting and auto roll"],
        softreserves = L["Open either the Softres import window if there's no data available or open the Softres overview"],
        thatsmybis = L["Open the TMB importer. Data exported from tmb.com can be imported here"],
        version = L["Compare your Gargul version with everyone in your group and shows you exactly who needs to upgrade or who doesn't have the addon installed"],
    },

    ShorthandDictionary = {
        --[[ GDKP SHORTHANDS ]]
            -- auction
            au = "auction",

            -- gdkp
            gd = "gdkp",

            -- multiauction
            ma = "multiauction",
            ba = "multiauction",
            batchauction = "multiauction",

        -- awardondate
        aod = "awardondate",

        -- award
        a = "award",

        -- awardhistory
        ah = "awardhistory",

        -- autoroll
        ar = "autoroll",

        -- boostedrolls
        boosted = "boostedrolls",
        boostedroll = "boostedrolls",
        br = "boostedrolls",
        points = "boostedrolls",

        -- bugreport
        bug = "bugreport",

        -- clearplusones
        clearplusone = "clearplusones",
        cpo = "clearplusones",

        -- cleardisenchanter
        cd = "cleardisenchanter",

        -- setdisenchanter
        sd = "setdisenchanter",

        -- cpr
        prio3 = "cpr",

        -- export
        ex = "export",

        -- extras
        bonus = "extras",
        extra = "extras",

        -- gear
        ge = "gear",
        worngear = "gear",

        -- groups
        gr = "groups",
        roster = "groups",

        -- import
        im = "import",

        -- importprices
        ip = "importprices",

        -- inspect
        ins = "inspect",

        -- lootpriority
        lo = "lootpriority",
        pr = "lootpriority",
        priority = "lootpriority",

        -- packmule
        pm = "packmule",

        -- plusones
        ["+1"] = "plusones",
        plusone = "plusones",
        po = "plusones",

        -- raidcsv
        rcsv = "raidcsv",

        -- rescanitems
        rescan = "rescanitems",

        -- rolloff
        ro = "rolloff",
        roll = "rolloff",

        -- settings
        co = "settings",
        config = "settings",

        -- start
        go = "start",

        -- softreserves
        so = "softreserves",
        softres = "softreserves",
        sr = "softreserves",

        -- thatsmybis
        tmb = "thatsmybis",
        wl = "thatsmybis",

        -- version
        ve = "version",
    },

    Dictionary = {
        -- Open the window for auctioning off items
        auction = function (...) GL.Interface.GDKP.Auctioneer:open(); end,

        -- Open the multi-auction bid UI
        bid = function ()
            GL.Interface.GDKP.MultiAuction.Client:open();
        end,

        -- Used to get a bnet ID hash for identification purposes
        bnid = function ()
            local bth = GL.User:bth();
            if (GL:empty(bth)) then
                print(L["Try again in a couple seconds!"]);

                return;
            end

            print(bth);
        end,

        -- Open the window for rolling off items
        rolloff = function (...) GL.MasterLooterUI:draw(...); end,

        -- Bring back the roll window of the current (or last) roll off
        rolls = function () GL.RollerUI:reopen(); end,

        -- Open the settings menu
        settings = function (...)
            GL.Interface.SettingsWindow:open(strjoin(" ", ...));
        end,

        -- Open the onboarding / quick start guide
        start = function ()
            GL.Interface.Onboarding:open();
        end,

        -- Award an item. This either awards it directly or opens the UI
        award = function (...)
            local winner, itemLink = ...;

            if (GL:strContains(winner, "Hitem:")) then
                itemLink = winner .. itemLink;
                winner = nil;
            end

            if (not winner or winner == "" or not GL:getItemIDFromLink(itemLink)) then
                if (GL:getItemIDFromLink(winner)) then
                    itemLink = winner;
                end

                return GL.Interface.Award.Award:draw(itemLink);
            end

            GL.AwardedLoot:addWinner({
                winner = winner,
                itemLink = itemLink,
            });
        end,

        -- Toggle the award history window
        awardhistory = function ()
            GL.Interface.Award.Overview:open();
        end,

        -- Award an item on a given date. Useful if you forgot to award an item and want to do it later
        awardondate = function (...) GL.AwardedLoot:addWinnerOnDate(...); end,

        -- Open the Auto Roll rules window
        autoroll = function () GL.Settings:draw("AutoRollRules"); end,

        -- Open the boosted rolls window
        boostedrolls = function () GL.BoostedRolls:draw(); end,

        -- Generate a bug report
        bugreport = function () GL:bugReport(); end,

        -- Show xd output buffer. /gl xda [seconds] also lists interval timers running at least that long.
        xda = function (minSeconds) GL:xda(minSeconds); end,

        -- Export the recorded comm session trace (see Settings > Advanced). Accepts "prev" or "clear".
        commtrace = function (...) GL.CommRecorder:export(...); end,

        -- Dump all globals for API availability tracking. Run in each client.
        dumpglobals = function () GL:dumpGlobals(); end,

        -- Open the GDKP overview
        gdkp = function () GL.Interface.GDKP.Overview:open(); end,

        -- Open the raid groups window
        groups = function () GL.Interface.RaidGroups:open(); end,

        -- Open the GDKP minimum price / increment importer
        importprices = function ()
            GL.Interface.GDKP.ImportPrices:open();
        end,

        -- Open the locale selector
        locale = function (...)
            GL.Interface.Locale:open(...);
        end,

        -- Open the minimap button settings
        minimap = function () GL.Settings:draw("MinimapButton");  end,

        -- Open the soft reserves window
        softreserves = function () GL.SoftRes:draw(); end,

        -- Open the plus ones window
        plusones = function () GL.Interface.PlusOnes.Overview:draw(); end,

        -- Open the window showing everyone's worn gear
        gear = function () GL.Interface.GearOverview:toggle(); end,
        gml = function (action)
            local Mode = GL.GargulMasterLoot.Mode;
            action = strlower(tostring(action or ""));

            if (action == "stop") then
                return Mode:stop();
            end

            if (action == "status") then
                return Mode:printStatus();
            end

            return Mode:start();
        end,

        -- Clear the disenchanter
        cleardisenchanter = function () GL.PackMule:clearDisenchanter(); end,

        -- sets the disenchanter
        setdisenchanter = function (...) GL.PackMule:setDisenchanter(strjoin(" ", ...)); end,

        -- Clear all plus ones
        clearplusones = function () GL.PlusOnes:clearPlusOnes(); end,

        -- Export the current raid roster to csv
        raidcsv = function ()
            GL.RaidGroups:toCSV();
        end,

        -- Scan every item again for the item search
        rescanitems = function () GL.ItemDataManager:rescan(); end,

        resetui = function ()
            Settings:resetUI();
            GL.ReloadUI();
        end,

        resetsettings = function ()
            Settings:resetToDefault();
            GL.ReloadUI();
        end,

        -- Open the TMB window
        thatsmybis = function () GL.TMB:draw(); end,

        -- Open the TMB window with DFT skin
        dft = function () GL.TMB:draw("dft"); end,

        -- Open the TMB window with CPR skin
        cpr = function () GL.TMB:draw("cpr"); end,

        -- Open the TMB window with RRobin skin
        rrobin = function () GL.TMB:draw("rrobin"); end,

        -- Open the pack mule window
        packmule = function () Settings:draw("PackMule"); end,

        -- Start or stop tracking Gargul's CPU usage
        perf = function () GL.Profiler:togglePerformanceTracking(); end,

        -- Open the loot priority window
        lootpriority = function () GL.LootPriority:drawImporter(); end,

        multiauction = function () GL.Interface.GDKP.MultiAuction.Auctioneer:open(); end,

        -- Import data from our website into the addon
        import = function () GL.Interface.Importer:open(); end,

        -- Export data from the addon to use on our website
        export = function () GL.Exporter:draw(); end,

        -- Open the window with Gargul's lesser-known tools
        extras = function () GL.Interface.BonusFeatures:open(); end,

        -- Check if everyone is running the most up-to-date version
        version = function () GL.Interface.GroupVersionCheck:open() end,

        -- Check who brought which items
        inspect = function (...) GL.BagInspector:inspect(...); end,
    }
};

local Commands = GL.Commands; ---@type Commands

--- Split arguments for commands that end in an item link, anchoring on the link itself
--- so player names can contain spaces. Returns nil when there's no link to anchor on.
---
---@param argumentString string
---@param numberOfArguments number
---@return table|nil
local function splitOnItemLink(argumentString, numberOfArguments)
    local linkStart = strfind(argumentString, "|", 1, true);

    -- No link, or no room for a name in front of it
    if (not linkStart or linkStart < 2) then
        return nil;
    end

    local itemLink = strsub(argumentString, linkStart);
    local prefix = strtrim(strsub(argumentString, 1, linkStart - 1));

    if (numberOfArguments < 3) then
        return { prefix, itemLink, };
    end

    -- awardondate expects a date between the name and the link
    local name, awardDate = strmatch(prefix, "^(.-)%s+(%S+)$");

    if (not name) then
        return nil;
    end

    return { name, awardDate, itemLink, };
end

--- Display the command help
---@return nil
function Commands:help () Settings:draw("SlashCommands"); end

--- Helper method to call commands from within the addon
---
---@param str string
---@return any
function Commands:call(str)
    return Commands:_dispatch(str);
end

--- This method dispatches all slash commands to their final destination
---
---@param str string
---@return any
function Commands:_dispatch(str)
    GL.User:refresh();

    local command = str:match("^(%S+)");
    local argumentString = "";

    if (command) then
        argumentString = strsub(str, strlen(command) + 2);
    end

    -- User entered "/gl" with no additional arguments, open localization or the old settings window
    if (not str or #str < 1) then
        if (GL.Settings:get("chatLocale")) then
            return Settings:draw();
        end

        command = "locale";
        argumentString = "1";
    end

    -- Make sure commands are case insensitive (Busmonstret = dumdum)
    command = strlower(command);

    -- Fetch the actual command name in case a shorthand is provided
    command = GL:tableGet(self.ShorthandDictionary, command, command);

    -- Some commands allow itemlinks, some don't. Items can contain spaces
    -- at which point we need to make sure the item itself isn't split up.
    -- We do that by specifying the number of (expected) arguments per command
    local numberOfArguments;

    if (GL:inTable({ "rolloff", "auction", "inspect", }, command)) then
        numberOfArguments = 1;
    elseif (GL:inTable({ "award", }, command)) then
        numberOfArguments = 2;
    elseif (GL:inTable({ "awardondate", }, command)) then
        numberOfArguments = 3;
    end

    local Arguments;
    if (numberOfArguments and numberOfArguments > 1) then
        Arguments = splitOnItemLink(argumentString, numberOfArguments);
    end

    local arguments = Arguments or { strsplit(" ", argumentString, numberOfArguments), };

    if (command and self.Dictionary[command] and type(self.Dictionary[command]) == "function") then
        return self.Dictionary[command](unpack(arguments));
    end

    -- Show the list of commands unless the user disabled this feature
    if (Settings:get("autoOpenCommandHelp")) then
        self:help();
    end
end;

GL.Ace:RegisterChatCommand("gl", function (...)
    GL.Commands:_dispatch(...);
end);

GL.Ace:RegisterChatCommand("gargul", function (...)
    GL.Commands:_dispatch(...);
end);

GL.Ace:RegisterChatCommand("gdkp", function (...)
    GL.Commands:call("gdkp");
end);

--- Complain about commands that have no help text. Dev accounts only.
---@return nil
function Commands:_init()
    if (not GL.User:isDev()) then
        return;
    end

    for command in pairs(self.Dictionary) do
        if (not self.CommandDescriptions[command]) then
            GL:error("Missing description for command: " .. command);
        end
    end
end

GL:registerForInit(Commands, { "User", });
