local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class RollerUI
GL.RollerUI = GL.RollerUI or {
    ---@type table|nil The roll window while it's shown
    Window = nil,
    RollTrackerFrame = nil,
    rollOffEnded = false,
    rollTrackerExpanded = false,
};
local RollerUI = GL.RollerUI; ---@type RollerUI

local WIDTH = 380;
local COMPACT_WIDTH = 340;
local MIN_TRACKER_ROWS = 3;
local DIE_ICON = "Interface\\Buttons\\UI-GroupLoot-Dice-Up";
local NO_ICON = "Interface\\RaidFrame\\ReadyCheck-NotReady";

-- Roll tracker columns: x offset, width and the width without loot council columns.
-- Vote buttons end at 270, gear icons start at 274 on the last row.
local COLUMNS = {
    name = { 14, 108, },
    roll = { 124, 26, },
    plusOnes = { 156, 22, },
    classification = { 184, 32, 84, },
    votes = { 218, 14, },
    voteButtons = { 236, },
};

--[[ PUBLIC API ]]

---@param showRollAccepted? boolean Show "Roll accepted!" when draw completes (e.g. after auto-roll)
---@return boolean
function RollerUI:show(time, itemLink, itemIcon, note, SupportedRolls, bth, boostedRollIdentifier, showRollAccepted)
    self:closeIfRollOffEnded();

    if (self.Window and self.Window:IsShown()) then
        return false;
    end

    -- Make sure we can adjust the roller UI accordingly when a player can't use the item
    GL:canUserUseItem(itemLink, function (userCanUseItem)
        if (not userCanUseItem
            and GL.Settings:get("Rolling.dontShowOnUnusableItems", false)
            and not GL.LootCouncil:userIsMember()
        ) then
            return false;
        end

        self:draw(time, itemLink, itemIcon, note, SupportedRolls, userCanUseItem, bth, boostedRollIdentifier);

        if (showRollAccepted and self.Window) then
            self:showRollAcceptedNotification(self.Window);
        end
    end);

    return true;
end

---@param time number The duration of the RollOff
---@param itemLink string
---@param itemIcon string
---@param note string
---@param SupportedRolls table
---@param userCanUseItem boolean
---@param bth table|nil
---@param boostedRollIdentifier string|nil Identifier of the boosted roll button (e.g. "BR")
---@return nil
function RollerUI:draw(time, itemLink, itemIcon, note, SupportedRolls, userCanUseItem, bth, boostedRollIdentifier)
    local Window = self:build();

    self.Window = Window;
    self.rollOffEnded = false;
    self.itemLink = itemLink;
    self.userCanUseItem = userCanUseItem;
    self.selectedRoll = nil;

    -- Council members need to see every roll to vote on them
    self.showTracker = GL.Settings:get("Rolling.showRollTracker") or GL.LootCouncil:userIsMember();
    if (GL.LootCouncil:userIsMember()) then
        self.rollTrackerExpanded = true;
    end

    Window:SetScale(GL.Settings:get("Rolling.scale", 1));

    self:drawItem(itemLink);
    self:drawButtons(SupportedRolls or {}, userCanUseItem, boostedRollIdentifier);
    self:drawCountdown(time);
    self:drawRollTracker();
    self:drawFooter();
    self:applyCompact(Window.isCompact);

    Window:Show();
    UI:flush();
end

--- Show "Roll accepted!" for a moment, above anchorFrame or in the center of the screen
---
---@param anchorFrame Frame|nil
---@return nil
function RollerUI:showRollAcceptedNotification(anchorFrame)
    if (not self.Toast) then
        self.Toast = UI.Toast():onHide(function ()
            self.RollAcceptedNotification = nil;
        end);
    end

    self.Toast:show(L["Roll accepted!"], anchorFrame);
    self.RollAcceptedNotification = self.Toast;
end

--- Handle a roll off coming to an end
---
--- The window is kept around when the roll tracker is expanded so that the
--- rolls remain visible. It closes on right-click, pass or when a new roll starts
---
---@return nil
function RollerUI:rollOffStopped()
    -- The tracker is hidden while minimized, so check for rolls instead of its visibility
    if (not self.Window
        or not (self.rollTrackerExpanded or GL.LootCouncil:userIsMember())
        or not self.RollTrackerFrame
        or GL:empty(self.Tracker.Items)
    ) then
        self:hide();
        return;
    end

    self:markRollOffEnded();
end

--- Strip the window of everything that only makes sense whilst a roll off is running
---
---@return nil
function RollerUI:markRollOffEnded()
    self.rollOffEnded = true;

    if (not self.Window) then
        return;
    end

    for _, Button in ipairs(self.RollButtons or {}) do
        Button:shown(false);
    end

    self.Pass:text(L["Close"]);
    self.AutoRollHint:shown(false);
    self.Bar:pause():fillShown(false);
    self:refreshCountdownLabels();
end

--- Bring the roller UI back for the current (or last) roll off, rolls included
---
---@return boolean
function RollerUI:reopen()
    if (self.Window and self.Window:IsShown()) then
        return false;
    end

    local RollOff = GL.RollOff;
    local Details = RollOff.CurrentRollOff or {};

    if (GL:empty(Details.itemLink)) then
        GL:warning(L["There are no rolls to show"]);
        return false;
    end

    GL:canUserUseItem(Details.itemLink, function (userCanUseItem)
        -- A roll off started whilst we were waiting on the item, it takes precedence
        if (self.Window) then
            return;
        end

        local secondsLeft = 0;
        if (RollOff.inProgress and RollOff.StopRollOffTimer) then
            secondsLeft = math.max(math.ceil(GL:timeLeft(RollOff.StopRollOffTimer) or 0), 0);
        end

        self:draw(
            secondsLeft,
            Details.itemLink,
            Details.itemIcon,
            Details.note,
            Details.SupportedRolls or {},
            userCanUseItem,
            Details.bth,
            Details.boostedRollIdentifier
        );

        if (not RollOff.inProgress) then
            self:markRollOffEnded();
        end
    end);

    return true;
end

--- Close the window if the only reason it's still around is a roll off that ended
---
---@return nil
function RollerUI:closeIfRollOffEnded()
    if (self.rollOffEnded) then
        self:hide();
    end
end

---@return nil
function RollerUI:hide()
    GL.Events:unregister("RollerUIRollAcceptedListener");
    GL.Events:unregister("RollerUIGearReceivedListener");
    GL:cancelTimer("RollerUIRollTrackerRefresh");
    self.rollOffEnded = false;

    if (self.Toast) then
        self.Toast:dismiss();
    end

    if (self.GearPanel) then
        self.GearPanel:Hide();
    end

    if (not self.Window) then
        return;
    end

    -- Only hide the tooltip when one of our own frames shows it
    local Owner = GameTooltip:GetOwner();
    while (Owner and Owner ~= self.Window) do
        Owner = Owner.GetParent and Owner:GetParent();
    end

    if (Owner) then
        UI:hideTooltip(GameTooltip:GetOwner());
    end

    self.Bar:pause();
    self.Window:Hide();

    self.Window = nil;
    self.RollButtons = nil;
    self.PassButton = nil;
    self.RollTrackerFrame = nil;
    self.RollTrackerTopRow = nil;
end

--- Refresh the roll tracker display with current data
---
---@return nil
function RollerUI:refreshRollTracker()
    if (not self.Window) then
        return;
    end

    local SortedRolls = GL.RollOff:buildSortedRollData();
    local numberOfRolls = #SortedRolls;

    self.RollCount:text(numberOfRolls > 0 and (L["Rolls: %s"]):format(numberOfRolls) or L["No rolls yet"]);

    if (not self.showTracker) then
        self.Window:resizable(false);
        return;
    end

    self.Tracker:shown(numberOfRolls > 0 and not self.Window.isCompact);
    self.Tracker:items(SortedRolls);
    self.RollTrackerTopRow = self.Tracker.Rows[1];
    self:refreshResizeGrip();
end

---@return nil
function RollerUI:toggleRollTracker()
    if (not self.RollTrackerFrame) then
        return;
    end

    self.rollTrackerExpanded = not self.rollTrackerExpanded;
    self.Tracker:collapsed(not self.rollTrackerExpanded);
    self:refreshToggle();
    self:refreshResizeGrip();
end

--- How many rolls (below the winner) the expanded tracker shows at once
---
---@return number
function RollerUI:trackerRows()
    local rows = math.floor(tonumber(GL.Settings:get("Rolling.trackerRows", MIN_TRACKER_ROWS)) or MIN_TRACKER_ROWS);

    return math.max(MIN_TRACKER_ROWS, rows);
end

--- Show this many rolls below the winner. Beyond the minimum the room is kept for future rolls,
--- at the minimum the tracker only takes the room its rolls need
---
---@param rows number
---@return nil
function RollerUI:applyTrackerRows(rows)
    self.Tracker:maxRows(rows):minRows(rows > MIN_TRACKER_ROWS and rows + 1 or nil);
end

---@return nil
function RollerUI:refreshResizeGrip()
    self.Frame:resizable(self.showTracker and self.rollTrackerExpanded and self.Tracker:IsShown());
end

--- Dragging the bottom edge of the window shows more or fewer rolls, one row at a time
---
---@param delta number How far the cursor moved down since the drag started
---@param finished boolean
---@return nil
function RollerUI:resizeRollTracker(delta, finished)
    local rowHeight = self.Tracker:currentRowHeight();

    -- Grow until the window would leave the screen
    if (not self.ResizeStart) then
        local Window = self.Frame;
        local rows = self:trackerRows();
        local rowsOnScreen = rows > MIN_TRACKER_ROWS and rows or math.min(rows, #(self.Tracker.Items or {}) - 1);
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / Window:GetEffectiveScale();

        self.ResizeStart = {
            rows = rows,
            max = math.max(MIN_TRACKER_ROWS, rowsOnScreen + math.floor((screenHeight - Window:GetHeight()) / rowHeight)),
        };
    end

    local Start = self.ResizeStart;
    local rows = math.max(MIN_TRACKER_ROWS, math.min(Start.max, Start.rows + math.floor(delta / rowHeight + .5)));

    self:applyTrackerRows(rows);

    if (finished) then
        self.ResizeStart = nil;
        GL.Settings:set("Rolling.trackerRows", rows);
    end
end

--- Show what the vote buttons do, how many votes are left and the current tallies
---
---@param Button Button
---@param description string
---@return nil
function RollerUI:showVoteTooltip(Button, description)
    local LootCouncil = GL.LootCouncil;

    GameTooltip:SetOwner(Button, "ANCHOR_TOP");
    GameTooltip:SetText(description);
    GameTooltip:AddLine((L["Votes left: %s of %s"]):format(LootCouncil:votesLeft(), LootCouncil:votesPerMember()), 1, 1, 1);

    if (LootCouncil:canSeeVotes()) then
        for _, Tally in ipairs(LootCouncil:tallies()) do
            GameTooltip:AddLine(("%s - %s"):format(Tally.name, Tally.votes), .8, .8, .8);
        end
    end

    GameTooltip:Show();
end

--[[ DRAWING ]]

---@param itemLink string
---@return nil
function RollerUI:drawItem(itemLink)
    self.ItemIcon:item(itemLink);
    self.CompactIcon:item(itemLink);
    self.ItemName:text(itemLink);
    self.CompactName:text(itemLink);
    self.ItemInfo:text("");

    GL:onItemLoadDo(itemLink, function (Details)
        if (not Details or self.itemLink ~= itemLink) then
            return;
        end

        self.ItemInfo:text(UI:itemSummary(Details));
    end);

    local numberOfTMBEntries = GL.TMB:available() and GL:count(GL.TMB:byItemLink(itemLink)) or 0;
    local numberOfReserves = GL.SoftRes:available() and #GL.SoftRes:byItemLink(itemLink) or 0;

    self.TMBChip:text(("%s %d"):format(L["TMB"], numberOfTMBEntries)):shown(numberOfTMBEntries > 0);
    self.SRChip:text(("%s %d"):format(L["SR"], numberOfReserves)):shown(numberOfReserves > 0);
end

---@param Button table
---@return nil
local function truncatedLabelTooltip(Button)
    if (Button.Label:IsTruncated()) then
        UI:showTooltip(Button, Button:getText());
    end
end

---@param SupportedRolls table
---@param userCanUseItem boolean
---@param boostedRollIdentifier string|nil
---@return nil
function RollerUI:drawButtons(SupportedRolls, userCanUseItem, boostedRollIdentifier)
    local RollButtons = {};

    -- Softres bad luck protection can add a shared pool (" S") and combined ("+") button next to the regular one
    local BoostedRollDescriptions = {};
    if (boostedRollIdentifier) then
        for _, RollDetails in pairs(SupportedRolls) do
            if (RollDetails[1] == boostedRollIdentifier .. " S") then
                BoostedRollDescriptions[boostedRollIdentifier] = L["Uses your bad luck protection for this item"];
                BoostedRollDescriptions[boostedRollIdentifier .. " S"] = L["Uses your shared bad luck protection pool, which counts for all your items"];
                BoostedRollDescriptions[boostedRollIdentifier .. "+"] = L["Combines this item's bad luck protection with your shared pool"];
            end
        end
    end

    for i = 1, #SupportedRolls do
        local RollDetails = SupportedRolls[i] or {};
        local identifier = RollDetails[1];

        -- There are no more buttons to display
        if (GL:empty(identifier)) then
            break;
        end

        local Button = self.ButtonPool[i] or self:createRollButton(i);
        local min = math.floor(tonumber(RollDetails[2]) or 0);
        local max = math.floor(tonumber(RollDetails[3]) or 0);
        local boostedRollDescription = boostedRollIdentifier and BoostedRollDescriptions[identifier];
        local isBoosted = boostedRollIdentifier and (GL:iEquals(identifier, boostedRollIdentifier) or boostedRollDescription);
        local tooltip = truncatedLabelTooltip;

        if (isBoosted) then
            tooltip = { (L["%s Roll: %s-%s"]):format(identifier, min, max), boostedRollDescription, };
        end

        Button.identifier, Button.min, Button.max = identifier, min, max;
        Button:text(identifier)
            :enabled(userCanUseItem)
            :enableOnHover(not userCanUseItem)
            :tooltip(tooltip)
            :shown(true);

        table.insert(RollButtons, Button);
    end

    for i = #RollButtons + 1, #self.ButtonPool do
        self.ButtonPool[i]:shown(false);
    end

    self.RollButtons = RollButtons;
    self.PassButton = self.Pass:text(L["Pass"]);
    self:highlightRollButton();

    -- Auto roll discovery hint: only for a simple MS/OS roll, not when BR or other buttons are present
    self.AutoRollHint.Label:text(("%s: |c%s/gl autoroll|r"):format(L["Auto Roll"], UI:hex(UI:theme().color.accent)));
    self.AutoRollHint:shown(not GL.AutoRoll:hasAnyRulesInAnyProfile() and #SupportedRolls == 2);
end

--- Gold marks the roll you picked, nothing is highlighted until you've rolled
---
---@return nil
function RollerUI:highlightRollButton()
    for _, Button in ipairs(self.RollButtons or {}) do
        local selected = self.selectedRoll ~= nil and self.selectedRoll == Button.identifier;

        Button:variant(selected and "primary" or "default");
    end
end

---@param Button table
---@return nil
function RollerUI:roll(Button)
    RandomRoll(Button.min, Button.max);

    self.selectedRoll = Button.identifier;
    self:highlightRollButton();

    if (GL.Settings:get("Rolling.closeAfterRoll") and not GL.LootCouncil:userIsMember()) then
        self:hide();
    else
        self:showRollAcceptedNotification(self.Window);
    end
end

---@param time number
---@return nil
function RollerUI:drawCountdown(time)
    self.Bar:tone(not self.userCanUseItem and "dim" or nil):fillShown(true):start(time, time);
    self:refreshCountdownLabels();
end

---@return nil
function RollerUI:refreshCountdownLabels()
    if (self.rollOffEnded) then
        self.CountLabel:text(L["Roll ended"]):color("dim");
        self.CountValue:text("");
        self.CompactTime:text(L["Ended"]):color("dim");
    elseif (not self.userCanUseItem) then
        self.CountLabel:text(L["You can't use this item!"]):color("danger");
        self.CompactTime:text(L["Can't use"]):color("danger");
    else
        self.CountLabel:text(L["Roll ends in"]):color("muted");
    end
end

---@param Bar table
---@param remaining number
---@return nil
function RollerUI:tick(Bar, remaining)
    if (self.rollOffEnded) then
        return;
    end

    local time = ("%.1fs"):format(remaining);

    self.CountValue:text(time):color(Bar.currentColor);

    if (self.userCanUseItem) then
        self.CompactTime:text(time):color(Bar.currentColor);
    end
end

---@return nil
function RollerUI:drawRollTracker()
    self.RollTrackerFrame = self.showTracker and self.Tracker or nil;
    self.RollTrackerTopRow = nil;
    self.Tracker:shown(false);

    -- Also without the tracker: the footer counts the rolls
    local refresh = function ()
        GL:after(.05, "RollerUIRollTrackerRefresh", function ()
            self:refreshRollTracker();
        end);
    end;

    GL.Events:register("RollerUIRollAcceptedListener", "GL.ROLLOFF_ROLL_ACCEPTED", refresh);
    GL.Events:register("RollerUIGearReceivedListener", "GL.ROLLOFF_GEAR_RECEIVED", refresh);

    if (not self.showTracker) then
        return;
    end

    self.Tracker.offset = 0;
    self:applyTrackerRows(self:trackerRows());
    self.Tracker:collapsed(not self.rollTrackerExpanded);
    self:refreshToggle();
end

---@return nil
function RollerUI:drawFooter()
    local initiator = GL.RollOff.CurrentRollOff.initiator;
    local Initiator = initiator and GL.Player.fromID(initiator);

    if (Initiator and Initiator.name) then
        local name = ("|c%s%s|r"):format(UI:hex(UI:classColor(Initiator.class)), Initiator.name);
        self.StartedBy:text((L["Started by %s"]):format(name)):shown(true);
    else
        self.StartedBy:text(""):shown(false);
    end

    -- Also fills the roll count, catching up on rolls that arrived before the window was drawn
    self:refreshRollTracker();
end

--- Switch between the full window and the minimized one (item, countdown and buttons only)
---
---@param compact boolean
---@return nil
function RollerUI:applyCompact(compact)
    self.CompactHeader:shown(compact);
    self.ItemCard:shown(not compact);
    self.CountRow:shown(not compact);
    self.Footer:shown(not compact);

    -- The compact view keeps the buttons on one line, long names get cut off instead
    self.ButtonRow:wrap(not compact);

    if (compact and self.GearPanel) then
        self.GearPanel:Hide();
    end

    self:refreshRollTracker();
end

--[[ ROLL TRACKER ROWS ]]

---@return nil
function RollerUI:refreshToggle()
    local Toggle = self.Toggle;
    local hovered = Toggle.isHovered;

    Toggle.Badge:SetShown(self.rollTrackerExpanded);
    Toggle.Icon:SetDesaturated(not hovered);
    Toggle.Icon:SetAlpha(hovered and 1 or .55);
    Toggle.Badge:SetAlpha(hovered and 1 or .8);

    if (hovered) then
        UI:showTooltip(Toggle, self.rollTrackerExpanded and L["Hide rolls"] or L["Show rolls (keeps UI open)"]);
    end
end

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

---@param Row table
---@return nil
function RollerUI:buildRow(Row)
    Row.NameText = column(Row, "name");
    Row.RollText = column(Row, "roll", "RIGHT");
    Row.PlusOneText = column(Row, "plusOnes"):size("sm"):color("muted");
    Row.TypeText = column(Row, "classification");
    Row.VoteText = column(Row, "votes", "RIGHT"):size("sm");

    -- Hovering the row reveals names and roll types that were cut off
    Row:HookScript("OnEnter", function ()
        local Lines = {};

        for _, Text in ipairs({ Row.NameText, Row.TypeText, }) do
            if (Text:IsTruncated()) then
                table.insert(Lines, ("|c%s%s|r"):format(UI:hex({ Text:GetTextColor(), }), Text:getText()));
            end
        end

        if (Lines[1]) then
            UI:showTooltip(Row, Lines);
        end
    end);
    Row:HookScript("OnLeave", function ()
        UI:hideTooltip(Row);
    end);

    Row.VotePlus = UI.Button(Row):variant("outline"):glyph("plus"):size(16, 16)
        :point("LEFT", Row, "LEFT", COLUMNS.voteButtons[1], 0)
        :tooltip(function (Owner)
            self:showVoteTooltip(Owner, L["Vote for this player"]);
        end)
        :onClick(function ()
            GL.LootCouncil:toggleVote(Row.Item.player, true);
        end);

    Row.VoteMinus = UI.Button(Row):variant("outline"):glyph("minus"):size(16, 16)
        :point("LEFT", Row.VotePlus, "RIGHT", 2, 0)
        :tooltip(function (Owner)
            self:showVoteTooltip(Owner, L["Take back your vote for this player"]);
        end)
        :onClick(function ()
            GL.LootCouncil:toggleVote(Row.Item.player, false);
        end);

    Row.GearArrow = UI.Button(Row):variant("link"):text(GL.Data.Constants.GearPanelToggle.label)
        :size(16, UI:theme().List.rowHeight)
        :tooltip(L["Show all worn items"])
        :onClick(function ()
            self.GearPanel:toggle(Row.Item.player, self.Frame);
        end);

    Row.GearIcon2 = gearIcon(Row);
    Row.GearIcon2:SetPoint("RIGHT", Row.GearArrow, "LEFT", -2, 0);
    Row.GearIcon1 = gearIcon(Row);
    Row.GearIcon1:SetPoint("RIGHT", Row.GearIcon2, "LEFT", -2, 0);

    self.Frame:dragHandle(Row);
end

---@param Row table
---@param Entry table
---@param index number
---@return nil
function RollerUI:fillRow(Row, Entry, index)
    Row.selected = index == 1;
    Row.NameText:text(Entry.displayName):color(UI:classColor(Entry.class));
    Row.RollText:text(Entry.amount);
    Row.PlusOneText:text(GL:higherThanZero(Entry.plusOnes) and "+" .. Entry.plusOnes or "");
    Row.TypeText:text(Entry.classification or ""):color(UI:theme().roll[Entry.classification] or "muted");

    self:fillVoteWidgets(Row, Entry);
    self:fillGearWidgets(Row, Entry);
end

---@param Row table
---@param Entry table
---@return nil
function RollerUI:fillVoteWidgets(Row, Entry)
    local LootCouncil = GL.LootCouncil;
    local isMember = LootCouncil:userIsMember();

    Row.TypeText:width(COLUMNS.classification[isMember and 2 or 3]);
    Row.VoteText:shown(isMember);
    Row.VotePlus:shown(isMember);
    Row.VoteMinus:shown(isMember);

    if (not isMember) then
        return;
    end

    local voted = LootCouncil:iVotedFor(Entry.player);
    local canVote = not voted and LootCouncil:votesLeft() > 0;

    Row.VoteText:text(LootCouncil:canSeeVotes() and (Entry.votes or 0) > 0 and Entry.votes or "");
    Row.VotePlus:enabled(canVote);
    Row.VoteMinus:enabled(voted);

    -- Keep an open tooltip in sync with the latest votes
    for _, Button in ipairs({ Row.VotePlus, Row.VoteMinus, }) do
        if (Button.isHovered) then
            UI:showTooltip(Button, Button.tooltipContent);
        end
    end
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
---@param Entry table
---@return nil
function RollerUI:fillGearWidgets(Row, Entry)
    local Gear = GL.RollOff:gearDisplayForRollEntry(Entry);

    fillGearIcon(Row.GearIcon1, Gear.leftLink, Gear.leftSlot, false, Gear.alpha);
    fillGearIcon(Row.GearIcon2, Gear.rightLink, Gear.rightSlot, Gear.placeholder, Gear.alpha);
    Row.GearArrow:shown(Gear.hasGear and Gear.playerKey ~= nil);
end

--- The die toggle sits on the last visible row, keep that row's gear widgets clear of it
---
---@param List table
---@param TargetRow table
---@return nil
function RollerUI:placeGearArrows(List, TargetRow)
    for _, Row in ipairs(List.Rows) do
        Row.GearArrow:ClearAllPoints();

        if (Row == TargetRow) then
            Row.GearArrow:SetPoint("RIGHT", List.Controls, "LEFT", -4, 0);
        else
            Row.GearArrow:SetPoint("RIGHT", Row, "RIGHT", -10, 0);
        end
    end
end

--[[ CONSTRUCTION ]]

--- Show the item tooltip on hover, support shift/ctrl clicks and keep dragging and right-click-to-close working
---
---@param Frame table
---@return nil
function RollerUI:makeItemHandle(Frame)
    Frame:EnableMouse(true);
    Frame:tooltip(function (Owner)
        UI:itemTooltip(Owner, self.itemLink);
    end);
    Frame:SetScript("OnMouseDown", function (_, mouseButton)
        if (mouseButton ~= "RightButton" and self.itemLink) then
            HandleModifiedItemClick(self.itemLink);
        end
    end);
    self.Frame:dragHandle(Frame);
end

---@param index number
---@return table
function RollerUI:createRollButton(index)
    local Button = UI.Button(self.ButtonRow):grow(true, 0);

    self.ButtonRow:add(Button, index);
    Button:onClick(function ()
        self:roll(Button);
    end);
    self.ButtonPool[index] = Button;

    return Button;
end

--- The window is built once and reused for every roll off
---
---@return table
function RollerUI:build()
    if (self.Frame) then
        return self.Frame;
    end

    local Window = UI.Window("Roller", "GargulUI_RollerUI_Window")
        :title(L["Roll"])
        :width(WIDTH, COMPACT_WIDTH)
        :minimizable(true)
        :closeOnRightClick(true)
        :tooltip(L["Right click to close"])
        :onClose(function ()
            self:hide();
        end)
        :onCompact(function (_, compact)
            self:applyCompact(compact);
        end)
        :onResize(function (_, delta, finished)
            self:resizeRollTracker(delta, finished);
        end);
    Window.Minimize:tooltip(L["Minimize"]);
    Window.Restore:tooltip(L["Restore"]);
    Window.ownedByGargul = true;
    self.Frame = Window;
    self.ButtonPool = {};

    -- Measured by the layout so a theme with another font still fits, the padding keeps it off the buttons
    self.AutoRollHint = UI.Row(Window.Actions):padding(0, "md", 0, 0);
    self.AutoRollHint.Label = UI.Text(self.AutoRollHint):size("sm"):color("muted");
    Window.Actions:add(self.AutoRollHint, 1);

    local Body = Window.Body;

    -- Minimized header: icon, name, time left and the restore/close buttons
    self.CompactHeader = UI.Row(Body):gap("md");
    self.CompactIcon = UI.ItemIcon(self.CompactHeader):size(28, 28);
    self.CompactName = UI.Text(self.CompactHeader):font("bold"):grow();
    self.CompactTime = UI.Text(self.CompactHeader):font("bold"):color("accent");
    self.CompactHeader:add(Window.CompactActions);
    self:makeItemHandle(self.CompactHeader);

    -- Item card
    self.ItemCard = UI.Card(Body):padding("md"):gap("md");
    self.ItemIcon = UI.ItemIcon(self.ItemCard):size(40, 40);
    local Info = UI.Stack(self.ItemCard):gap("xs"):grow();
    self.ItemName = UI.Text(Info):font("bold"):size("lg");
    local Meta = UI.Row(Info):gap("sm");
    self.ItemInfo = UI.Text(Meta):size("sm"):color("muted");
    self.TMBChip = UI.Chip(Meta):variant("tmb");
    self.SRChip = UI.Chip(Meta):variant("sr");
    self:makeItemHandle(self.ItemCard);

    -- Countdown
    local Countdown = UI.Stack(Body):gap("sm");
    self.CountRow = UI.Row(Countdown);
    self.CountLabel = UI.Text(self.CountRow):size("sm"):color("muted"):grow();
    self.CountValue = UI.Text(self.CountRow):font("bold"):color("accent"):justify("RIGHT");
    self.Bar = UI.ProgressBar(Countdown):onTick(function (Bar, remaining)
        self:tick(Bar, remaining);
    end);

    -- Roll buttons, created on demand in front of the pass button
    self.ButtonRow = UI.Row(Body):gap("sm"):wrap();
    self.Pass = UI.Button(self.ButtonRow, "GargulUI_RollerUI_Pass"):text(L["Pass"]);
    self.Pass:onClick(function ()
        -- Council members keep the window for voting, passing only removes the roll buttons
        if (GL.LootCouncil:userIsMember() and not self.rollOffEnded) then
            self:markRollOffEnded();
            return;
        end

        self:hide();
    end);

    -- Roll tracker: the winner is pinned, the rest scrolls
    self.Tracker = UI.List(Body)
        :pinned(1)
        :maxRows(MIN_TRACKER_ROWS)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Entry, index)
            self:fillRow(Row, Entry, index);
        end)
        :onRowClick(function (Row)
            if (Row.index == 1) then
                self:toggleRollTracker();
            end
        end)
        :onControlsPlaced(function (List, Row)
            self:placeGearArrows(List, Row);
        end);

    local Toggle = CreateFrame("Button", nil, self.Tracker.Controls);
    Toggle:SetSize(16, 16);
    Toggle:SetPoint("RIGHT");
    Toggle.Icon = Toggle:CreateTexture(nil, "OVERLAY");
    Toggle.Icon:SetTexture(DIE_ICON);
    Toggle.Icon:SetAllPoints();
    Toggle.Badge = Toggle:CreateTexture(nil, "OVERLAY", nil, 1);
    Toggle.Badge:SetTexture(NO_ICON);
    Toggle.Badge:SetSize(10, 10);
    Toggle.Badge:SetPoint("BOTTOMRIGHT", Toggle.Icon, "BOTTOMRIGHT", 3, -3);
    UI:adopt(Toggle, nil);
    UI:enableWidgetScripts(Toggle);
    Toggle:onEnter(function ()
        self:refreshToggle();
    end):onLeave(function ()
        UI:hideTooltip(Toggle);
        self:refreshToggle();
    end):onClick(function ()
        self:toggleRollTracker();
    end);
    self.Toggle = Toggle;

    -- Footer
    self.Footer = UI.Row(Body);
    self.StartedBy = UI.Text(self.Footer):size("sm"):color("muted"):grow();
    self.RollCount = UI.Text(self.Footer):size("sm"):color("muted"):justify("RIGHT");

    self.GearPanel = UI.GearPanel();

    return Window;
end
