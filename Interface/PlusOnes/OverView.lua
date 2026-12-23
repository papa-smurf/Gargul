local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.PlusOnes = GL.Interface.PlusOnes or {};

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB

--[[ CONSTANTS ]]
local WIDTH = 380;
local GLOBAL_NAME = "GargulUI_PlusOnes_Window";
local FILTER_ALL, FILTER_GROUP, FILTER_COUNTED = "all", "group", "counted";
local SORT_NAME, SORT_COUNT = "name", "count";
local RAID_ONLY_SETTING = "UI.PlusOnes.showRaidOnly";
local AWARD_LISTENERS = {
    PlusOnesOverviewAwardedListener = "GL.ITEM_AWARDED",
    PlusOnesOverviewAwardEditedListener = "GL.ITEM_AWARD_EDITED",
    PlusOnesOverviewUnawardedListener = "GL.ITEM_UNAWARDED",
};

---@class PlusOnesOverview
---@field Window table|nil
---@field Entries table[] Everyone in the group and everyone with a plus one
---@field EntryByKey table<string, table>
local Overview = {
    isVisible = false,
    Window = nil,
    Entries = {},
    EntryByKey = {},
    filter = nil,
    sort = SORT_NAME,
    phrase = "",
};

GL.Interface.PlusOnes.Overview = Overview; ---@type PlusOnesOverview

--[[ DATA ]]

---@return nil
function Overview:buildEntries()
    local ByKey = {};

    local add = function (key, class, inGroup)
        ByKey[key] = ByKey[key] or {
            key = key,
            name = GL:formatPlayerName(key),
            search = strlower(GL:formatPlayerName(key)),
            class = class or GL.SoftRes:getPlayerClass(key),
            inGroup = inGroup,
        };
    end

    if (GL.User.isInGroup) then
        for _, Player in pairs(GL.User:groupMembers()) do
            add(GL.PlusOnes:playerGUID(Player.fqn), Player.class, true);
        end
    end

    for key in pairs(GL.PlusOnes:all()) do
        add(key, nil, false);
    end

    local Entries = {};
    for _, Entry in pairs(ByKey) do
        Entry.total = GL.PlusOnes:getPlusOnes(Entry.key);
        table.insert(Entries, Entry);
    end

    self.Entries = Entries;
    self.EntryByKey = ByKey;
    self.AwardsByPlayer = nil;
end

--- "In group" means nothing while solo
---
---@return string
function Overview:activeFilter()
    local filter = self.filter or (GL.Settings:get(RAID_ONLY_SETTING, true) and FILTER_GROUP or FILTER_ALL);

    if (filter == FILTER_GROUP and not GL.User.isInGroup) then
        return FILTER_ALL;
    end

    return filter;
end

---@return table[]
function Overview:filteredEntries()
    local filter = self:activeFilter();
    local Filtered = {};

    for _, Entry in ipairs(self.Entries) do
        if (not (filter == FILTER_GROUP and not Entry.inGroup)
            and not (filter == FILTER_COUNTED and Entry.total < 1)
            and (self.phrase == "" or strfind(Entry.search, self.phrase, 1, true))
        ) then
            table.insert(Filtered, Entry);
        end
    end

    table.sort(Filtered, function (a, b)
        if (self.sort == SORT_COUNT and a.total ~= b.total) then
            return a.total > b.total;
        end

        return a.key < b.key;
    end);

    return Filtered;
end

--- The latest items each player was awarded, to check where their plus ones come from
---
---@return table<string, table[]>
function Overview:awardsByPlayer()
    if (self.AwardsByPlayer) then
        return self.AwardsByPlayer;
    end

    local ByPlayer = {};
    for _, Award in pairs(DB:get("AwardHistory", {})) do
        if (Award.awardedTo and Award.itemLink) then
            local key = GL.PlusOnes:playerGUID(Award.awardedTo);
            ByPlayer[key] = ByPlayer[key] or {};
            table.insert(ByPlayer[key], Award);
        end
    end

    for _, Awards in pairs(ByPlayer) do
        table.sort(Awards, function (a, b)
            return (a.timestamp or 0) > (b.timestamp or 0);
        end);
    end

    self.AwardsByPlayer = ByPlayer;

    return ByPlayer;
end

--- Change a player's plus one, the list follows through GL.PLUSONES_CHANGED
---
---@param Entry table
---@param delta number
---@return nil
function Overview:adjust(Entry, delta)
    local total = math.max(0, GL.PlusOnes:getPlusOnes(Entry.key) + delta);

    if (total ~= Entry.total) then
        GL.PlusOnes:queueUpdate(Entry.key, total);
    end
end

--[[ ROWS ]]

---@param Row table
---@return nil
function Overview:buildRow(Row)
    local Style = UI:theme().PlusOnes;

    Row.Plus = UI.Button(Row):variant("ghost"):glyph("plus"):size(Style.stepSize, Style.stepSize):onClick(function ()
        self:adjust(Row.Item, 1);
    end);
    Row.Plus:SetPoint("RIGHT", Row, "RIGHT", -8, 0);

    Row.Count = UI.Text(Row):size(Style.countSize):font("bold"):justify("CENTER"):width(Style.countWidth);
    Row.Count:SetPoint("RIGHT", Row.Plus, "LEFT", -2, 0);

    Row.Minus = UI.Button(Row):variant("ghost"):glyph("minus"):size(Style.stepSize, Style.stepSize):onClick(function ()
        self:adjust(Row.Item, -1);
    end);
    Row.Minus:SetPoint("RIGHT", Row.Count, "LEFT", -2, 0);

    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Name:SetPoint("LEFT", Row, "LEFT", 10, 0);
    Row.Name:SetPoint("RIGHT", Row.Minus, "LEFT", -6, 0);

    Row:HookScript("OnEnter", function ()
        self:showAwards(Row);
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);
    end);
end

---@param Row table
---@param Entry table
---@return nil
function Overview:fillRow(Row, Entry)
    local Style = UI:theme().PlusOnes;
    local counted = Entry.total > 0;

    Row.Name:text(Entry.name):color(UI:classColor(Entry.class));
    Row.Count:text(Entry.total):color(counted and Style.counted or "muted");
    Row.Count:SetAlpha(counted and 1 or Style.emptyAlpha);
    Row.Minus:enabled(counted);
end

---@param Row table
---@return nil
function Overview:showAwards(Row)
    local Awards = Row.Item and self:awardsByPlayer()[Row.Item.key];

    if (not Awards) then
        return;
    end

    local Lines = { L["Latest awards"], };
    for index = 1, math.min(#Awards, UI:theme().PlusOnes.latestAwards) do
        local Award = Awards[index];
        local offSpec = Award.OS and (" (%s)"):format(L["OS"]) or "";

        table.insert(Lines, ("%s%s  |cff999999%s|r"):format(Award.itemLink, offSpec, date(L["%Y-%m-%d"], Award.timestamp)));
    end

    UI:showTooltip(Row, Lines);
end

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Overview:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().PlusOnes;
    local Window = UI.Window("PlusOnesOverview", GLOBAL_NAME):title(L["Plus Ones"]):width(WIDTH);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(GL.Settings:get("PlusOnes.scale")) or 1);
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self:handleHide();
    end);

    self:buildMenu(Window);

    local Body = Window.Body;

    self.Updated = UI.Text(Body):size("sm"):color("muted");
    self.BroadcastProgress = UI.Text(Body):size("sm"):color("muted"):shown(false);

    self.Search = UI.Input(Body, "GargulUI_PlusOnes_Search"):placeholder(L["Type player name here"]);
    self.Search.EditBox:HookScript("OnTextChanged", function ()
        self.phrase = strlower(strtrim(self.Search:getText()));
        self:refreshList();
    end);

    local Filters = UI.Row(Body):gap("xs");
    self.FilterButtons = {};
    for _, Definition in ipairs({
        { FILTER_ALL, L["All"], },
        { FILTER_GROUP, L["In Group"], },
        { FILTER_COUNTED, L["+1"], },
    }) do
        local filter, label = unpack(Definition);

        self.FilterButtons[filter] = UI.Button(Filters):text(label):grow(true, 0):onClick(function ()
            self.filter = filter;

            if (filter ~= FILTER_COUNTED) then
                GL.Settings:set(RAID_ONLY_SETTING, filter == FILTER_GROUP);
            end

            self:refreshList();
        end);
    end

    -- Column headers, clicking one sorts by it
    local Header = UI.Row(Body):gap("xs"):padding(0, Style.stepSize + 10, 0, 10);
    self.SortButtons = {};
    self.SortButtons[SORT_NAME] = UI.Button(Header):variant("link"):text(L["Player"]):onClick(function ()
        self.sort = SORT_NAME;
        self:refreshList();
    end);
    UI.Spacer(Header);
    self.SortButtons[SORT_COUNT] = UI.Button(Header):variant("link"):text(L["+1"]):width(Style.countWidth):onClick(function ()
        self.sort = SORT_COUNT;
        self:refreshList();
    end);

    local holderHeight = Style.rows * Style.rowHeight + UI:theme().List.padding * 2;
    self.holderHeight = holderHeight;

    local Holder = CreateFrame("Frame", nil, Body);
    UI:adopt(Holder, Body):height(holderHeight);
    self.List = UI.List(Holder)
        :rowHeight(Style.rowHeight)
        :maxRows(Style.rows)
        :minHeight(holderHeight)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillRow(Row, Entry);
        end);
    self.List:SetPoint("TOPLEFT", Holder, "TOPLEFT");
    self.List:SetPoint("TOPRIGHT", Holder, "TOPRIGHT");

    self.Empty = UI.Text(Holder):color("muted"):justify("CENTER"):wrap(true);
    self.Empty:SetPoint("TOPLEFT", Holder, "TOPLEFT", 12, -24);
    self.Empty:SetPoint("TOPRIGHT", Holder, "TOPRIGHT", -12, -24);

    local Footer = UI.Row(Body):gap("sm");

    UI.Button(Footer):text(L["Import"]):grow(true, 0):onClick(function ()
        GL.Interface.PlusOnes.Importer:draw();
    end);
    UI.Button(Footer):text(L["Export"]):grow(true, 0):onClick(function ()
        GL.Interface.TextExport:open(L["Plus Ones"], GL.PlusOnes:export(false));
    end);
    UI.Button(Footer):text(L["Clear"]):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["This will clear all your +1 data. Continue?"],
            OnYes = function ()
                GL.PlusOnes:clearPlusOnes();
            end,
        });
    end);

    self.BroadcastButton = UI.Button(Footer):text(L["Broadcast"]):variant("primary"):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to broadcast your plus one data to everyone in your party/raid?"],
            OnYes = function ()
                GL.PlusOnes:broadcast();
            end,
        });
    end):tooltip(function (Owner)
        if (not GL.PlusOnes:userIsAllowedToBroadcast()) then
            UI:showTooltip(Owner, L["You need to be the master looter or have an assist / lead role!"]);
        end
    end);

    return Window;
end

--- The "..." menu in the title bar
---
---@param Window table
---@return nil
function Overview:buildMenu(Window)
    local Menu = UI.Menu();
    self.Menu = Menu;

    for _, Definition in ipairs({
        { L["Whisper command"], "PlusOnes.enableWhisperCommand", },
        { L["Automatically share data"], "PlusOnes.automaticallyShareData", L["Automatically share PlusOnes data with players who join your raid."], },
        { L["Block shared data"], "PlusOnes.blockShareData", L["Block shared +1s data from other players in your raid.\nEnabling this also blocks players on your allowed list."], },
        { L["Announce winner's +1"], "AwardingLoot.announcePlusOnes", L["Announce the winner's +1 total in award messages (only when above 0)"], },
    }) do
        local label, setting, description = unpack(Definition);

        local Row = Menu:check(label, function ()
            return GL.Settings:get(setting) and true or false;
        end, function (checked)
            GL.Settings:set(setting, checked);
        end);

        if (description) then
            Row:tooltip(function (Owner)
                -- The menu shares the tooltip strata, so show it beside the menu (wrapped) instead of on top of it
                GameTooltip:SetOwner(Owner, "ANCHOR_LEFT", -8, 0);
                GameTooltip:SetText(description, 1, 1, 1, 1, true);
                GameTooltip:Show();
            end);
        end
    end

    Menu:divider();

    Menu:item(L["All Settings"], function ()
        GL.Settings:draw("PlusOnes");
    end);

    Menu:scale(L["Window Scale"], function ()
        return GL.Settings:get("PlusOnes.scale");
    end, function (scale)
        GL.Settings:set("PlusOnes.scale", scale);
        self.Window:rescale(scale);
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        Menu:toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);
end

--[[ REFRESHING ]]

---@return nil
function Overview:refreshHeader()
    local importedAt = DB:get("PlusOnes.MetaData.importedAt");
    local updatedAt = DB:get("PlusOnes.MetaData.updatedAt");
    local text = "";

    if (importedAt) then
        text = (L["Imported on |c00A79EFF%s at |c00A79EFF%s, Updated on |c00A79EFF%s at |c00A79EFF%s"]):format(
            date(L["%Y-%m-%d"], importedAt),
            date(L["%H:%M"], importedAt),
            date(L["%Y-%m-%d"], updatedAt or importedAt),
            date(L["%H:%M"], updatedAt or importedAt)
        );
    end

    self.Updated:text(text):shown(text ~= "");
end

---@return nil
function Overview:refreshList()
    local Filtered = self:filteredEntries();
    local filter = self:activeFilter();

    for key, Button in pairs(self.FilterButtons) do
        Button:variant(key == filter and "primary" or "default");
    end

    self.FilterButtons[FILTER_GROUP]:enabled(GL.User.isInGroup);

    self.List:items(Filtered);
    self.Empty:text(#Filtered == 0 and (#self.Entries == 0 and L["Nothing has been imported yet"] or L["No players match your filter"]) or "");
end

---@return nil
function Overview:refreshBroadcastButton()
    self.BroadcastButton:enabled(not GL.PlusOnes.broadcastInProgress and GL.PlusOnes:userIsAllowedToBroadcast());
end

--- Update the numbers without reordering, so rows don't jump while you're clicking
---
---@return nil
function Overview:refreshValues()
    if (not self.isVisible) then
        return;
    end

    local All = GL.PlusOnes:all();

    -- Everything was cleared
    if (GL:empty(All)) then
        return self:refresh();
    end

    for key in pairs(All) do
        if (not self.EntryByKey[key]) then
            return self:refresh();
        end
    end

    for _, Entry in ipairs(self.Entries) do
        if (not Entry.inGroup and not All[Entry.key]) then
            return self:refresh();
        end
    end

    for _, Entry in ipairs(self.Entries) do
        Entry.total = GL.PlusOnes:getPlusOnes(Entry.key);
    end

    self.List:refresh();
    self:refreshHeader();
    UI:flush();
end

--- Rebuild everything from the current data
---
---@return nil
function Overview:refresh()
    if (not self.isVisible) then
        return;
    end

    self:buildEntries();
    self:refreshHeader();
    self:refreshList();
    self:refreshBroadcastButton();
    UI:flush();
end

---@param text string
---@return nil
function Overview:setBroadcastProgress(text)
    if (not self.Window) then
        return;
    end

    self.BroadcastProgress:text(text):shown(not GL:empty(text));
    UI:flush();
end

--[[ PUBLIC ]]

---@return nil
function Overview:draw()
    local Window = self:window();

    if (not self.isVisible) then
        self.isVisible = true;
        self.phrase = "";
        self.filter = nil;
        self.Search:text("");
        self.BroadcastProgress:shown(false);

        GL.Events:register("PlusOnesOverviewChangedListener", "GL.PLUSONES_CHANGED", function () self:refreshValues(); end);

        for identifier, event in pairs(AWARD_LISTENERS) do
            GL.Events:register(identifier, event, function () self.AwardsByPlayer = nil; end);
        end

        GL.Events:register("PlusOnesOverviewRosterListener", "GROUP_ROSTER_UPDATE", function ()
            GL:after(1.5, "PlusOnesOverviewRosterRefresh", function ()
                self:refresh();
            end);
        end);
        GL.Events:register("PlusOnesOverviewBroadcastStartedListener", "GL.PLUSONES_BROADCAST_STARTED", function () self:refreshBroadcastButton(); end);
        GL.Events:register("PlusOnesOverviewBroadcastEndedListener", "GL.PLUSONES_BROADCAST_ENDED", function () self:refreshBroadcastButton(); end);

        Window:Show();
    end

    self:refresh();
end

---@return nil
function Overview:handleHide()
    self.isVisible = false;
    GL.Events:unregister("PlusOnesOverviewChangedListener");

    for identifier in pairs(AWARD_LISTENERS) do
        GL.Events:unregister(identifier);
    end

    GL.Events:unregister("PlusOnesOverviewRosterListener");
    GL.Events:unregister("PlusOnesOverviewBroadcastStartedListener");
    GL.Events:unregister("PlusOnesOverviewBroadcastEndedListener");
    self.Menu:Hide();
    UI:hideTooltip();
end

---@return nil
function Overview:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
