local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_MasterLooterUI_Window";
local VISIBLE_ROWS = 8;
local DEFAULT_ICON = "Interface/Icons/INV_Misc_QuestionMark";
local BUTTON_ASSETS = "Interface/AddOns/Gargul/Assets/Buttons/";
local REOPEN_POSITION = "ReopenMasterLooterUIButton";

-- Roll list columns: x offset from the row's left edge and width. The note fills the room up to the votes
local COLUMNS = {
    name = { 12, 116, },
    roll = { 132, 30, },
    plusOnes = { 168, 26, },
    classification = { 198, 58, },
    note = { 262, },
};

-- The votes column ends this far from the row's right edge: gear toggle (10 + 16), two gear icons (2 + 16 + 2 + 16) and a gap
local VOTES_RIGHT = 70;
local VOTES_WIDTH = 34;

---@class MasterLooterUI
---@field Window table|nil Built once, hidden and shown from then on
---@field ItemBox table|nil
---@field RollList table|nil
---@field ReopenButton table|nil
local MasterLooterUI = {
    ItemBoxHoldsValidItem = false,
    awardedCurrentItem = true,

    ---@type string|nil displayName of the selected roll
    selectedName = nil,
    showVotes = false,
};

GL.MasterLooterUI = MasterLooterUI; ---@type MasterLooterUI

-- Shift-click an item into the item box while it has focus. Must stay a post-hook: replacing the global
-- taints every secure path that calls it (e.g. bag item clicks)
hooksecurefunc("HandleModifiedItemClick", function (link)
    if (not MasterLooterUI.Window
        or not MasterLooterUI.Window:IsVisible()
        or not IsModifiedClick("CHATLINK")
        or type(link) ~= "string"
        or link == ""
    ) then
        return;
    end

    if (GetCurrentKeyBoardFocus() == MasterLooterUI.ItemBox.EditBox) then
        MasterLooterUI:passItemLink(link);
    end
end);

--[[ PUBLIC API ]]

--- This is the UI the person who rolls off an item uses to prepare everything e.g:
--- Select an item
--- Set the duration of the roll off
--- Award the item to the winner
---
---@param itemLink? string
---@return nil
function MasterLooterUI:draw(itemLink)
    if (GL.User.isInGroup
        and not GL.User.isMasterLooter
        and not GL.User.hasAssist
    ) then
        return GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
    end

    self:closeReopenMasterLooterUIButton();

    local Window = self:window();
    self.CloseOnStart:checked(Settings:get("UI.RollOff.closeOnStart", true));
    self.CloseOnAward:checked(Settings:get("UI.RollOff.closeOnAward", true));
    self:updateCouncilChip();

    if (not Window:IsShown()) then
        Window:Show();
    end

    if (type(itemLink) == "string") then
        self:passItemLink(itemLink);
    end

    self:refreshRolls();
    self:updateWidgets();
    UI:flush();
end

---@return nil
function MasterLooterUI:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return string
function MasterLooterUI:itemLink()
    return self.ItemBox and self.ItemBox:getText() or "";
end

--- The roll that's selected in the roll list
---
---@return table|nil An entry of RollOff:buildSortedRollData
function MasterLooterUI:selectedRoll()
    if (not self.selectedName or not self.RollList) then
        return;
    end

    for _, Entry in ipairs(self.RollList.Items or {}) do
        if (Entry.displayName == self.selectedName) then
            return Entry;
        end
    end
end

--- Pass an item link to the master looter UI
--- This method is used when alt clicking an item
--- in a loot window or when executing /gl roll [itemlink]
---
---@param itemLink string
---@return nil
function MasterLooterUI:passItemLink(itemLink)
    if (not self.Window) then
        return;
    end

    if (GL.RollOff.inProgress) then
        return GL:warning(L["A roll is currently in progress"]);
    end

    local itemID = type(itemLink) == "string" and tonumber(strtrim(itemLink));
    if (itemID) then
        GL:onItemLoadDo(itemID, function (Details)
            if (Details and Details.link) then
                self:passItemLink(Details.link);
            end
        end);

        return;
    end

    local currentItemLink = self:itemLink();
    if (currentItemLink == itemLink) then
        return;
    end

    local setItem = function ()
        self.awardedCurrentItem = false;
        self.ItemBox:text(itemLink);
        self:update();
    end;

    -- Show a warning when a player forgets to award an item
    if (not GL:empty(GL.RollOff.CurrentRollOff.Rolls)
        and not self.awardedCurrentItem
        and Settings:get("UI.RollOff.warnWhenNotAwarded", true)
    ) then
        -- The box can be empty or hold half an item by now
        local unawarded = self.ItemBoxHoldsValidItem and currentItemLink or GL.RollOff.CurrentRollOff.itemLink or currentItemLink;

        self:showReminder(unawarded, function ()
            GL.RollOff.CurrentRollOff.Rolls = {};
            self:reset();
            setItem();
        end);

        return;
    end

    setItem();
end

--- Update the window based on the value of the item box
---
---@return nil
function MasterLooterUI:update()
    if (not self.Window) then
        return;
    end

    local itemLink = self:itemLink();

    -- The item's icon is in the 10th position. Item IDs still have to turn into their item, they can't be rolled off
    local icon = itemLink ~= "" and not self.ItemBox:itemID() and select(10, GL.GetItemInfo(itemLink));

    if (icon) then
        self.selectedName = nil;
        self.ItemIcon:item(itemLink);
        self.ItemBoxHoldsValidItem = true;
        self.RollList:refresh();
    else
        self.ItemIcon:texture(DEFAULT_ICON);
        self.ItemBoxHoldsValidItem = false;
    end

    self:updateItemNote();
    self:updateWidgets();
end

--- The player changed the item box by hand
---
---@return nil
function MasterLooterUI:itemBoxChanged()
    self:update();

    -- Emptying the box or picking the same item again doesn't mean there's something left to award
    if (self.ItemBoxHoldsValidItem and GL.GetItemInfoInstant(self:itemLink()) ~= GL.RollOff.CurrentRollOff.itemID) then
        self.awardedCurrentItem = false;
    end
end

--- Fill the note with the item's loot priority, or the default note
---
---@return nil
function MasterLooterUI:updateItemNote()
    if (not self.Window) then
        return;
    end

    local defaultNote = Settings:get("MasterLooting.defaultRollOffNote", "");

    if (not self.ItemBoxHoldsValidItem) then
        self.Note:text(defaultNote);
        return;
    end

    local itemPriority = GL.LootPriority:getPriority(self:itemLink());

    if (not itemPriority
        or Settings:get("MasterLooting.alwaysUseDefaultNote", false)
    ) then
        self.Note:text(defaultNote);
        return;
    end

    self.Note:text(table.concat(itemPriority, " > "));
end

--- Reset the roll off UI to its defaults
---
---@param keepItem? boolean
---@return nil
function MasterLooterUI:reset(keepItem)
    if (not self.Window) then
        return;
    end

    if (not keepItem) then
        self.awardedCurrentItem = true;
        self.ItemIcon:texture(DEFAULT_ICON);
        self.ItemBox:text("");
        self.Duration:text(Settings:get("UI.RollOff.timer"));
        self.Note:text("");
        self.ItemBoxHoldsValidItem = false;
    end

    self.selectedName = nil;
    self.RollList:items({});

    self:updateWidgets();
end

--- Update the widgets based on the current state of the roll off
---
---@return nil
function MasterLooterUI:updateWidgets()
    if (not self.Window) then
        return;
    end

    local RollOff = GL.RollOff;
    local validItem = self.ItemBoxHoldsValidItem;
    local idle = validItem and not RollOff.inProgress;

    -- Start was clicked but the comm echo hasn't landed yet: keep Stop locked
    -- so the user can't send a spurious stopRollOff before the roll is live.
    local rolling = validItem and RollOff.inProgress and not RollOff.pendingStart;
    local reminderOpen = self.Reminder and self.Reminder:IsShown();

    self.StartButton:enabled(idle and not reminderOpen);
    self.StopButton:enabled(rolling);
    self.AwardButton:enabled(idle);
    self.DisenchantButton:enabled(idle);
    self.ClearButton:enabled(not validItem or idle);
    self.ItemBox:enabled(not validItem or not RollOff.inProgress);
end

--- Show the rolls of the current roll off, the selected roll stays selected
---
---@return nil
function MasterLooterUI:refreshRolls()
    if (not self.Window) then
        return;
    end

    local Entries = GL.RollOff:buildSortedRollData();
    local selectionFound = false;

    for _, Entry in ipairs(Entries) do
        if (Entry.displayName == self.selectedName) then
            selectionFound = true;
            break;
        end
    end

    if (not selectionFound) then
        self.selectedName = nil;
    end

    self.showVotes = GL.LootCouncil:active();
    self.RollList:items(Entries);

    self.VotesHeader:shown(self.showVotes);
    self.VotesHeader:ClearAllPoints();
    self.VotesHeader:SetPoint("RIGHT", self.Columns, "RIGHT", -(VOTES_RIGHT + self.RollList:rowInset()), 0);
end

--[[ ACTIONS ]]

---@return nil
function MasterLooterUI:start()
    if (GL.RollOff:announceStart(self:itemLink(), self.Duration:getText(), self.Note:getText())) then
        GL.RollOff.inProgress = true;

        if (Settings:get("UI.RollOff.closeOnStart")) then
            self:close();
        end
    end

    self:updateWidgets();
end

---@return nil
function MasterLooterUI:clear()
    self:reset();
    GL.RollOff:reset();
    GL.RollOff.CurrentRollOff.Rolls = {};
    GL.LootCouncil:endSession();
end

--- Award the item to the player of the selected roll
---
---@return nil
function MasterLooterUI:award()
    local Entry = self:selectedRoll();

    if (not Entry
        or not Entry.amount
        or not Entry.classification
    ) then
        return GL:warning(L["You need to select a player first"]);
    end

    -- If the roller has a roll number prefixed to his name
    -- e.g. "[2] playerName" then make sure to remove that number
    local selectedPlayer = (gsub(Entry.displayName, "^%[%d+%] ", ""));
    local rollType = Entry.classification;

    local RollBracket = (function ()
        -- Boosted rolls don't have a defined bracket (roll ranges are dynamic!)
        if (rollType == Settings:get("BoostedRolls.identifier", "BR")) then
            return { rollType, false, false, false, false, };
        end

        for _, Bracket in pairs(Settings:get("RollTracking.Brackets", {})) do
            if (Bracket[1] == rollType) then
                return Bracket;
            end
        end

        return {};
    end)();

    local identicalRollDetected = false;
    for _, Roll in pairs(GL.RollOff.CurrentRollOff.Rolls or {}) do
        if (Roll
            and Roll.player
            and not GL:playerNamesMatch(GL:stripRealm(Roll.player), selectedPlayer)
            and Roll.amount == Entry.amount
            and Roll.classification == rollType
        ) then
            identicalRollDetected = true;
        end
    end

    self.awardedCurrentItem = true;
    GL.RollOff:award(selectedPlayer, self:itemLink(), RollBracket, identicalRollDetected);
end

---@return nil
function MasterLooterUI:disenchant()
    GL.PackMule:disenchant(self:itemLink(), true);
    self:close();
end

---@return nil
function MasterLooterUI:shareGear()
    if (not GL.RollOff:userCanShareEquippedGear()
        or GL.RollOff:sharableGearPayload() == nil
    ) then
        return GL:warning(L["No worn gear available to share"]);
    end

    GL.RollOff:shareEquippedGear();
end

--- Open a settings section, the window comes back when the settings close
---
---@param section string
---@return nil
function MasterLooterUI:openSettings(section)
    self:close();

    Settings:draw(section, function ()
        self:draw();
    end);
end

---@return nil
function MasterLooterUI:updateCouncilChip()
    if (self.CouncilChip) then
        self.CouncilChip:shown(GL.LootCouncil:enabled());
    end
end

--- Ask before rolling off a new item while the last one wasn't awarded yet
---
---@param itemLink string The item that wasn't awarded
---@param onAccept function
---@return nil
function MasterLooterUI:showReminder(itemLink, onAccept)
    local Dialog = self.Reminder;

    if (not Dialog) then
        Dialog = UI.Dialog("PopupDialog", "GargulUI_MasterLooterUI_Reminder");
        Dialog.Content:shown(true);
        Dialog.RemindMe = UI.Checkbox(Dialog.Content):text(L["Remind me to award"]):alignSelf("start");
        Dialog.Yes:text(L["New roll"]);
        Dialog.No:text(L["Cancel"]);
        self.Reminder = Dialog;
    end

    local question = (L["Are you sure you want to start a new roll?\n\nYou still need to award ${item} by selecting a roll and clicking the 'Award' button."]):gsub("%${item}", function ()
        return itemLink;
    end);

    Dialog:question(question);
    Dialog.RemindMe:checked(true);
    Dialog:handlers({
        OnYes = onAccept,
        OnClose = function ()
            Settings:set("UI.RollOff.warnWhenNotAwarded", Dialog.RemindMe:isChecked());
            self:updateWidgets();
        end,
    });
    Dialog:open();

    self:updateWidgets();
end

--[[ ROLL LIST ]]

---@param Row table
---@param name string
---@param justify? string
---@return table
local function column(Row, name, justify)
    local Column = COLUMNS[name];

    return UI.Text(Row)
        :width(Column[2])
        :justify(justify or "LEFT")
        :point("LEFT", Row, "LEFT", Column[1], 0);
end

---@param Row table
---@return table
local function gearIcon(Row)
    local Icon = CreateFrame("Frame", nil, Row);

    Icon:SetSize(16, 16);
    Icon.Texture = Icon:CreateTexture(nil, "ARTWORK");
    Icon.Texture:SetAllPoints();
    Icon.Texture:SetTexCoord(.07, .93, .07, .93);
    UI:maskIcon(Icon, Icon.Texture);
    Icon:EnableMouse(true);
    UI:adopt(Icon, nil);
    Icon:tooltip(function (Owner)
        if (not Owner.dehydratedLink) then
            UI:showTooltip(Owner, L["No worn gear to compare with this item"]);
            return;
        end

        GL:hydrateItemLink(Owner.dehydratedLink, function (itemLink)
            if (itemLink and Owner.isHovered) then
                UI:wornItemTooltip(Owner, itemLink, Owner.slot);
            end
        end);
    end);

    return Icon;
end

---@param Icon table
---@param dehydratedLink string|nil
---@param slot number|nil
---@param placeholder boolean
---@param alpha number
---@return nil
local function fillGearIcon(Icon, dehydratedLink, slot, placeholder, alpha)
    Icon.dehydratedLink = dehydratedLink;
    Icon.slot = slot;
    Icon:SetShown(dehydratedLink ~= nil or placeholder);

    if (not Icon:IsShown()) then
        return;
    end

    -- The placeholder only says "nothing to compare", keep it in the background
    Icon:SetAlpha(dehydratedLink and alpha or .35);
    Icon.Texture:SetDesaturated(not dehydratedLink);
    Icon.Texture:SetTexture(dehydratedLink and UI:itemIcon(GL:itemIDFromDehydratedLink(dehydratedLink)) or GL.Data.Constants.gearPlaceholderIcon);
end

---@param Row table
---@return nil
function MasterLooterUI:buildRow(Row)
    Row.NameText = column(Row, "name");
    Row.RollText = column(Row, "roll", "RIGHT");
    Row.PlusOneText = column(Row, "plusOnes"):size("sm"):color("muted");
    Row.TypeText = column(Row, "classification");

    Row.GearArrow = UI.Button(Row):variant("link"):text(GL.Data.Constants.GearPanelToggle.label)
        :size(16, UI:theme().List.rowHeight)
        :point("RIGHT", Row, "RIGHT", -10, 0)
        :tooltip(L["Show all worn items"])
        :onClick(function ()
            if (Row.Item) then
                self.GearPanel:toggle(Row.Item.player, self.Window);
            end
        end);

    Row.GearIcon2 = gearIcon(Row);
    Row.GearIcon2:SetPoint("RIGHT", Row.GearArrow, "LEFT", -2, 0);
    Row.GearIcon1 = gearIcon(Row);
    Row.GearIcon1:SetPoint("RIGHT", Row.GearIcon2, "LEFT", -2, 0);

    Row.VoteText = UI.Text(Row):size("sm"):justify("RIGHT"):width(VOTES_WIDTH)
        :point("RIGHT", Row.GearIcon1, "LEFT", -8, 0);

    Row.NoteText = UI.Text(Row):size("sm");
    Row.NoteText:SetPoint("LEFT", Row, "LEFT", COLUMNS.note[1], 0);
end

---@param Row table
---@param Entry table
---@return nil
function MasterLooterUI:fillRow(Row, Entry)
    local showVotes = self.showVotes;
    local Gear = GL.RollOff:gearDisplayForRollEntry(Entry);

    Row.selected = Entry.displayName == self.selectedName;
    Row.NameText:text(Entry.displayName):color(UI:classColor(Entry.class));
    Row.RollText:text(Entry.amount);
    Row.PlusOneText:text(GL:higherThanZero(Entry.plusOnes) and L["+"] .. Entry.plusOnes or "");
    Row.TypeText:text(Entry.classification or ""):color(UI:theme().roll[Entry.classification] or "muted");
    Row.NoteText:text(GL.RollOff:formatRollNotes(Entry.rollNotes or {}));
    Row.NoteText:SetPoint("RIGHT", showVotes and Row.VoteText or Row.GearIcon1, "LEFT", -6, 0);
    Row.VoteText:text(showVotes and (Entry.votes or 0) > 0 and Entry.votes or ""):shown(showVotes);

    fillGearIcon(Row.GearIcon1, Gear.leftLink, Gear.leftSlot, false, Gear.alpha);
    fillGearIcon(Row.GearIcon2, Gear.rightLink, Gear.rightSlot, Gear.placeholder, Gear.alpha);
    Row.GearArrow:shown(Gear.hasGear and Gear.playerKey ~= nil);
end

--- Who voted for the player, their soft-reserve note, boosted roll points, raid group and the items they won
---
---@param Row table
---@return nil
function MasterLooterUI:rollTooltip(Row)
    local Entry = Row.Item;

    if (not Entry) then
        return;
    end

    local Lines = {};
    local function section(...)
        if (Lines[1] and select("#", ...) > 0) then
            tinsert(Lines, " ");
        end

        for i = 1, select("#", ...) do
            tinsert(Lines, (select(i, ...)));
        end
    end

    local roller = (gsub(Entry.displayName, "^%[%d+%] ", ""));
    local normalizedRoller = strlower(roller);
    local itemID = GL.RollOff.CurrentRollOff.itemID;

    -- Long names get cut off in the list
    if (Row.NameText:IsTruncated()) then
        section(("|c%s%s|r"):format(UI:hex(UI:classColor(Entry.class)), Entry.displayName));
    end

    if (self.showVotes) then
        local Voters = GL.LootCouncil:votersFor(Entry.player);

        if (not GL:empty(Voters)) then
            section(L["Voted for this player by:"], unpack(Voters));
        end
    end

    if (GL.SoftRes:itemIDIsReservedByPlayer(itemID, normalizedRoller)) then
        local note = GL.SoftRes:getDetailsForPlayer(normalizedRoller).note or "";

        if (not GL:empty(note)) then
            section(("|cFFDDDDDD%s|r"):format(strsub(note, 1, 20)));
        end
    end

    if (GL.BoostedRolls:enabled()) then
        local identifier = Settings:get("BoostedRolls.identifier", "BR");

        if (GL.BoostedRolls:importedFromSoftres()) then
            local Points = {};
            for _, Option in ipairs(GL.BoostedRolls:softresRollOptions(normalizedRoller, itemID)) do
                tinsert(Points, (L["%s points: %d"]):format(identifier .. Option.suffix, Option.points));
            end

            section(unpack(Points));
        else
            section((L["%s points: %d"]):format(identifier, GL.BoostedRolls:pointsForItem(normalizedRoller, itemID)));
        end
    end

    if (GL:count(GL.DB:get("TMB.RaidGroups", {})) > 1 and Settings:get("TMB.showRaidGroup")) then
        local _, playerGroup = GL.TMB:groupByPlayerName(normalizedRoller);

        if (playerGroup) then
            section(playerGroup);
        end
    end

    local ItemsWon = GL.AwardedLoot:byWinner(GL:addRealm(roller), GetServerTime() - (8 * 60 * 60)) or {};
    if (not GL:empty(ItemsWon)) then
        local WonLines = { (L["Items won by %s:"]):format(roller), " ", };

        for _, Award in pairs(ItemsWon) do
            tinsert(WonLines, ("%s%s%s %s"):format(
                Award.itemLink,
                Award.OS and " " .. L["(OS)"] or "",
                GL:higherThanZero(Award.BRCost) and (" " .. L["(BR: %s)"]):format(Award.BRCost) or "",
                Award.received and L["(item given: yes)"] or L["(item given: no)"]
            ));
        end

        section(unpack(WonLines));
    end

    if (Lines[1]) then
        Row.tooltipAnchor = "ANCHOR_RIGHT";
        UI:showTooltip(Row, Lines);
    end
end

--[[ CONSTRUCTION ]]

--- Close the gear panel and menu along with the window, and offer a way back while a roll is running
---
---@return nil
function MasterLooterUI:handleHide()
    self.GearPanel:Hide();

    if (GL.RollOff.inProgress) then
        self:drawReopenMasterLooterUIButton();
    end
end

---@return table
function MasterLooterUI:menu()
    if (self.Menu) then
        return self.Menu;
    end

    local Menu = UI.Menu();

    Menu:item(L["Award history"], function ()
        GL.Interface.Award.Overview:open();
    end);
    Menu:item(L["Share worn gear with the group"], function ()
        self:shareGear();
    end);
    Menu:divider();
    Menu:label(L["Settings"]);
    Menu:item(L["Master looting"], function ()
        self:openSettings("MasterLooting");
    end);
    Menu:item(L["Roll tracking"], function ()
        self:openSettings("RollTracking");
    end);
    Menu:item(L["Loot council"], function ()
        self:openSettings("LootCouncil");
    end);

    self.Menu = Menu;

    return Menu;
end

---@param Parent table
---@param text string
---@param x number
---@param justify? string
---@return table
local function columnLabel(Parent, text, x, justify)
    local Label = UI.Text(Parent):text(text):size("sm"):color("muted"):justify(justify or "LEFT");

    -- Rows sit 1 pixel inside the list's border
    Label:SetPoint("LEFT", Parent, "LEFT", x + 1, 0);

    return Label;
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function MasterLooterUI:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("MasterLooterUI", GLOBAL_NAME):title(L["Master Looter"]):width(UI:theme().Windows.rollOffWidth);
    self.Window = Window;

    Window:escape();
    Window:onHidden(function ()
        self:handleHide();
    end);

    Window:menu(function ()
        return self:menu();
    end);

    local Body = Window.Body;

    --[[
        ITEM, START AND STOP
    ]]
    local ItemRow = UI.Row(Body):gap("sm");

    self.ItemIcon = UI.ItemIcon(ItemRow):size(32, 32):texture(DEFAULT_ICON):interactive():tooltip(function (Owner)
        if (self.ItemBoxHoldsValidItem) then
            UI:itemTooltip(Owner, self:itemLink());
            return;
        end

        UI:showTooltip(Owner, L["Drag and drop or shift+click an item in the box on the right"]);
    end);

    self.ItemBox = UI.Input(ItemRow, "GargulUI_MasterLooterUI_Item"):placeholder(L["Item"]):grow();
    self.ItemBox.EditBox:SetMaxLetters(0); -- Item links are long
    self.ItemBox:onChange(function ()
        self:itemBoxChanged();
    end);
    self.ItemBox:onSubmit(function ()
        self:update();
    end);
    self.ItemBox:resolveItemIDs(function (itemLink)
        self:passItemLink(itemLink);
    end);

    -- Dragging an item onto the box or its icon fills in the link
    local onDrop = function (itemID, itemLink)
        self:passItemLink(itemLink or select(2, GL.GetItemInfo(itemID)) or ("item:%d"):format(itemID));
    end;
    GL.Interface.ItemPicker.acceptDrops(self.ItemBox.EditBox, onDrop);
    GL.Interface.ItemPicker.acceptDrops(self.ItemIcon, onDrop);

    self.StartButton = UI.Button(ItemRow):text(L["Start"]):variant("primary"):enabled(false):onClick(function ()
        self:start();
    end);
    self.StopButton = UI.Button(ItemRow):text(L["Stop"]):enabled(false):onClick(function ()
        GL.RollOff:announceStop();
    end);

    --[[
        NOTE AND TIMER
    ]]
    local NoteRow = UI.Row(Body):gap("sm");

    self.Note = UI.Input(NoteRow):placeholder(L["Note"]):grow();
    self.Note.EditBox:SetMaxLetters(0);
    UI.Text(NoteRow):text(L["TIMER (s)"]):size("sm"):color("muted");
    self.Duration = UI.Input(NoteRow):width(56):text(Settings:get("UI.RollOff.timer", 15));
    self.Duration.EditBox:SetNumeric(true);

    --[[
        ROLLS
    ]]
    local RollSection = UI.Stack(Body):gap("xs");

    local Columns = CreateFrame("Frame", nil, RollSection);
    UI:adopt(Columns, RollSection):height(16);
    columnLabel(Columns, L["Player"], COLUMNS.name[1]);
    columnLabel(Columns, L["Roll"], COLUMNS.roll[1], "RIGHT"):width(COLUMNS.roll[2]);
    columnLabel(Columns, L["+1"], COLUMNS.plusOnes[1]);
    columnLabel(Columns, L["Type"], COLUMNS.classification[1]);
    columnLabel(Columns, L["Note"], COLUMNS.note[1]);
    self.VotesHeader = UI.Text(Columns):text(L["Votes"]):size("sm"):color("muted"):justify("RIGHT"):width(VOTES_WIDTH):shown(false);
    self.Columns = Columns;

    self.RollList = UI.List(RollSection)
        :maxRows(VISIBLE_ROWS)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Entry)
            self:fillRow(Row, Entry);
        end)
        :onRowClick(function (Row)
            self.selectedName = Row.Item and Row.Item.displayName;
            self.RollList:refresh();
        end)
        :rowTooltip(function (Row)
            self:rollTooltip(Row);
        end)
        :emptyText(L["No rolls yet"]);
    self.RollList:items({});

    -- Room for every visible row, so the window doesn't jump when rolls come in
    Columns.applyStyle = function (_, Theme)
        self.RollList:minHeight(Theme.List.padding * 2 + VISIBLE_ROWS * Theme.List.rowHeight);
    end;
    Columns:restyle();

    --[[
        AWARDING
    ]]
    local Actions = UI.Row(Body):gap("sm");

    self.AwardButton = UI.Button(Actions):text(L["Award"]):variant("primary"):enabled(false):grow(true, 0)
        :tooltip(function (Owner)
            UI:showTooltip(Owner, Settings:get("AwardingLoot.skipAwardConfirmationDialog")
                and L["Hold shift to show the award confirmation"]
                or L["Hold shift to bypass the award confirmation"]
            );
        end)
        :onClick(function ()
            self:award();
        end);

    self.DisenchantButton = UI.Button(Actions):text(L["Disenchant"]):enabled(false):grow(true, 0):onClick(function ()
        self:disenchant();
    end);

    self.ClearButton = UI.Button(Actions):text(L["Clear"]):grow(true, 0):onClick(function ()
        self:clear();
    end);

    UI.Button(Actions):text(L["+1"]):tooltip(L["Plus Ones"]):onClick(function ()
        GL.Commands:call("+1");
    end);

    --[[
        OPTIONS
    ]]
    local Options = UI.Row(Body):gap("lg");

    self.CloseOnStart = UI.Checkbox(Options):text(L["Close on start"]):onChange(function (_, checked)
        Settings:set("UI.RollOff.closeOnStart", checked);
    end);
    self.CloseOnAward = UI.Checkbox(Options):text(L["Close on award"]):onChange(function (_, checked)
        Settings:set("UI.RollOff.closeOnAward", checked);
    end);
    UI.Spacer(Options);
    self.CouncilChip = UI.Chip(Options):variant("success"):text(L["Loot council"]);
    self.CouncilChip:EnableMouse(true);
    self.CouncilChip:tooltip(L["Loot council (enabled)"]);

    self.GearPanel = UI.GearPanel();

    self:registerEvents();

    return Window;
end

---@return nil
function MasterLooterUI:registerEvents()
    GL.Events:register("MasterLooterUISortByPlusOneChanged", "GL.SETTING_CHANGED.RollTracking.sortByPlusOne", function ()
        self:refreshRolls();
    end);

    GL.Events:register("MasterLooterUICouncilChangedListener", "GL.SETTING_CHANGED.LootCouncil.enabled", function ()
        self:updateCouncilChip();
    end);

    GL.Events:register("MasterLooterUIGearReceivedListener", "GL.ROLLOFF_GEAR_RECEIVED", function (_, playerFQN)
        -- Gear tends to arrive in bursts (inspect sweeps, shared gear), one rebuild is enough
        GL:after(.05, "MasterLooterUIGearRefresh", function ()
            self:refreshRolls();
        end);

        local playerKey = GL.RollOff:gearPlayerKey(playerFQN);
        if (playerKey and self.GearPanel:IsShown() and self.GearPanel.playerKey == playerKey) then
            self.GearPanel:showPlayer(playerKey, self.Window);
        end
    end);

    GL.Events:register("MasterLooterUIRollStartedListener", "GL.ROLLOFF_STARTED", function ()
        self.GearPanel:Hide();
        self:updateWidgets();
    end);

    GL.Events:register("MasterLooterUIRollStartFailedListener", "GL.ROLLOFF_START_FAILED", function ()
        GL:warning(L["Couldn't start the roll, please try again"]);
        self:updateWidgets();
    end);
end

--[[ REOPEN BUTTON ]]

--- Close the reopen master looter button
---
---@return nil
function MasterLooterUI:closeReopenMasterLooterUIButton()
    if (self.ReopenButton) then
        self.ReopenButton:Hide();
    end
end

--- This button allows the master looter to easily reopen the
--- master looter window when it's closed with a roll in progress
--- This is very common in hectic situations where the master looter has to participate in combat f.e.
---
---@return nil
function MasterLooterUI:drawReopenMasterLooterUIButton()
    -- Only draw the button if the master looter window is closed
    if (self.Window and self.Window:IsShown()) then
        return;
    end

    if (not self.ReopenButton) then
        self:buildReopenButton();
    end

    self:refreshReopenButton();
    self.ReopenButton:Show();
end

---@return nil
function MasterLooterUI:refreshReopenButton()
    local Button = self.ReopenButton;

    if (not Button) then
        return;
    end

    local Current = GL.RollOff.CurrentRollOff;
    local state = GL.RollOff.inProgress and "stop" or "play";

    if (GL:empty(Current.itemLink)) then
        Button.Icon:texture(Current.itemIcon or DEFAULT_ICON);
    else
        Button.Icon:item(Current.itemLink);
    end

    Button.RollCount:text((L["rolls: %s"]):format(#(Current.Rolls or {})));
    Button.PlayStop:SetNormalTexture(BUTTON_ASSETS .. state);
    Button.PlayStop:SetHighlightTexture(BUTTON_ASSETS .. state, "ADD");
    Button.Disenchant:SetEnabled(not GL.RollOff.inProgress);
end

---@param Parent Frame
---@param texture string
---@param tooltip string
---@param onClick function
---@return Button
local function reopenIconButton(Parent, texture, tooltip, onClick)
    local Button = CreateFrame("Button", nil, Parent);

    Button:SetSize(20, 20);
    Button:SetNormalTexture(BUTTON_ASSETS .. texture);
    Button:SetHighlightTexture(BUTTON_ASSETS .. texture, "ADD");
    Button:SetMotionScriptsWhileDisabled(true); -- Keep the tooltip while disabled
    UI:adopt(Button, nil);
    Button:tooltip(tooltip):onClick(onClick);

    return Button;
end

---@return nil
function MasterLooterUI:buildReopenButton()
    local Button = CreateFrame("Button", "GargulUI_MasterLooterUI_Reopen", UIParent);

    Button:Hide();
    Button:SetSize(40, 40);
    Button:SetMovable(true);
    Button:EnableMouse(true);
    Button:SetClampedToScreen(true);
    Button:SetFrameStrata("FULLSCREEN_DIALOG");
    Button:RegisterForDrag("LeftButton");
    Button:SetScript("OnDragStart", Button.StartMoving);
    Button:SetScript("OnDragStop", function ()
        Button:StopMovingOrSizing();
        UI:savePosition(Button, REOPEN_POSITION);
    end);
    UI:restorePosition(Button, REOPEN_POSITION);

    Button.Icon = UI.ItemIcon(Button);
    Button.Icon:SetAllPoints();

    -- The roll count sits on top of the icon
    local Overlay = CreateFrame("Frame", nil, Button);
    Overlay:SetAllPoints();
    Overlay:SetFrameLevel(Button.Icon:GetFrameLevel() + 5);
    Button.RollCount = UI.Text(Overlay):size("xs"):point("BOTTOMLEFT", Overlay, "BOTTOMLEFT", 4, 4);

    UI:adopt(Button, nil);
    Button:tooltip(L["Open master looter window"]);
    Button:SetScript("OnMouseUp", function (_, mouseButton)
        if (mouseButton == "LeftButton") then
            self:draw();
        end
    end);

    Button.PlayStop = reopenIconButton(Button, "stop", ("%s / %s"):format(L["Start"], L["Stop"]), function ()
        if (not self.Window) then
            return;
        end

        if (GL.RollOff.inProgress) then
            self.StopButton:Click();
        else
            self.StartButton:Click();
        end
    end);
    Button.PlayStop:SetPoint("TOPLEFT", Button, "TOPRIGHT", 2, 0);

    Button.Disenchant = reopenIconButton(Button, "disenchant", L["Disenchant"], function ()
        if (self.DisenchantButton and self.DisenchantButton:IsEnabled()) then
            self.DisenchantButton:Click();
            self:closeReopenMasterLooterUIButton();
        end
    end);
    Button.Disenchant:SetDisabledTexture(BUTTON_ASSETS .. "disenchant-disabled");
    Button.Disenchant:SetPoint("TOPLEFT", Button.PlayStop, "BOTTOMLEFT", 0, -2);

    self.ReopenButton = Button;

    GL.Events:register({
        { "MasterLooterUIReopenRollAcceptedListener", "GL.ROLLOFF_ROLL_ACCEPTED", },
        { "MasterLooterUIReopenRollStartedListener", "GL.ROLLOFF_STARTED", },
        { "MasterLooterUIReopenRollStoppedListener", "GL.ROLLOFF_STOPPED", },
    }, function ()
        self:refreshReopenButton();
    end);
end
