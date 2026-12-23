local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local RaidGroups = GL.RaidGroups; ---@type RaidGroups

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_RaidGroups_Window";
local IDENTIFIER = "RaidGroups";
local SCALE_SETTING = "UI.RaidGroups.scale";
local GROUPS, GROUP_SIZE = 8, 5;
local ROSTER_LISTENER = "RaidGroupsWindowRosterListener";
local COMBAT_START_LISTENER = "RaidGroupsWindowCombatStartListener";
local COMBAT_END_LISTENER = "RaidGroupsWindowCombatEndListener";

---@class RaidGroupsBoard
---@field Window table|nil
---@field Slots table[] The 40 places on the board, group by group
local Board = {
    Window = nil,
    Slots = {},
    Dragging = nil,
    Picking = nil, -- The empty slot the player selector is open for
    inCombat = false,
};

GL.Interface.RaidGroups = Board; ---@type RaidGroupsBoard

--[[ SLOTS ]]

local Slot = {};

---@param Theme table
---@return nil
function Slot:applyStyle(Theme)
    local Style = Theme.RaidGroups;
    local state = self.slotState or "empty";
    local ring = (state == "empty" and Style.emptyRing) or (state == "missing" and Style.missingRing) or nil;

    if (self.isHovered or self.isDropTarget) then
        ring = Style.hoverRing;
    end

    self.Surface:shape(Style.slotRadius);
    self.Surface:colors((state == "here" or state == "offline" or state == "plain") and Style.fill or Theme.color.clear, ring);

    UI:applyFont(self.Name, "regular", Style.nameSize);
    UI:applyFont(self.Tag, "regular", Style.tagSize);

    self.Name:SetText(self.playerName and GL:formatPlayerName(self.playerName) or L["Empty"]);
    self.Name:SetTextColor(unpack(self.playerName and (self.classFile and UI:classColor(self.classFile) or Theme.color.text) or Theme.color.dim));
    self.Name:SetAlpha((state == "missing" or state == "offline") and Style.dimAlpha or 1);

    local Tags = {};
    if (self.isTank) then
        table.insert(Tags, L["Tank"]);
    end

    if (state == "missing") then
        table.insert(Tags, L["Missing"]);
    elseif (state == "offline") then
        table.insert(Tags, L["Offline"]);
    end

    self.Tag:SetText(table.concat(Tags, " · "));
    self.Tag:SetTextColor(unpack(self.isTank and Style.tank or Style.tag));
end

---@return number, number
function Slot:naturalSize()
    return 100, UI:theme().RaidGroups.slotHeight;
end

--- state: empty, plain (we're not in a group), here, offline or missing
---
---@param name? string
---@param state string
---@param classFile? string
---@param isTank? boolean
---@return nil
function Slot:fill(name, state, classFile, isTank)
    self.playerName, self.slotState, self.classFile, self.isTank = name, state, classFile, isTank;
    self:restyle();
end

---@param Parent table
---@param index number
---@return table
function Board:createSlot(Parent, index)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.index = index;
    Frame.hoverStyle = true;
    Frame.Surface = UI:surface(Frame, "sm");
    Frame.Tag = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Tag:SetPoint("RIGHT", Frame, "RIGHT", -6, 0);
    Frame.Name = Frame:CreateFontString(nil, "OVERLAY");
    Frame.Name:SetPoint("LEFT", Frame, "LEFT", 6, 0);
    Frame.Name:SetPoint("RIGHT", Frame.Tag, "LEFT", -4, 0);
    Frame.Name:SetJustifyH("LEFT");
    Frame.Name:SetWordWrap(false);

    UI:adopt(Frame, Parent, Slot);
    UI:enableWidgetScripts(Frame);
    Frame:EnableMouse(true);
    Frame:RegisterForDrag("LeftButton");
    Frame:SetScript("OnDragStart", function ()
        Frame.wasDragged = true;

        if (Frame.playerName) then
            self:startDrag(Frame.playerName, index);
        end
    end);
    Frame:SetScript("OnDragStop", function ()
        self:stopDrag();
    end);
    Frame:SetScript("OnMouseDown", function ()
        Frame.wasDragged = false;
    end);
    Frame:SetScript("OnMouseUp", function (_, mouseButton)
        -- Letting go after a drag is not a click
        if (not Frame.wasDragged) then
            self:clickSlot(Frame, mouseButton);
        end
    end);
    Frame:restyle();

    return Frame;
end

---@param Widget table
---@param mouseButton string
---@return nil
function Board:clickSlot(Widget, mouseButton)
    if (Widget.playerName) then
        if (mouseButton == "RightButton") then
            self.menuSlot = Widget.index;
            self:slotMenu():open(Widget);
        end

        return;
    end

    if (mouseButton == "LeftButton") then
        self:pickPlayer(Widget.index);
    end
end

--- Ask who goes in an empty slot. Players in another group are gray, picking one moves them
---
---@param slot number
---@return nil
function Board:pickPlayer(slot)
    local Players = {};

    for _, Candidate in ipairs(RaidGroups:candidates(slot)) do
        table.insert(Players, {
            id = Candidate.name,
            name = Candidate.name,
            classFile = Candidate.classFile,
            inactive = Candidate.group ~= nil,
            note = Candidate.group and (L["Assigned to group %d"]):format(Candidate.group) or nil,
        });
    end

    -- The refresh closes the selector once the slot is taken
    local function place(name)
        RaidGroups:place(slot, name);
        self:refresh();
    end

    self.Picking = {
        slot = slot,
        Roster = RaidGroups:roster(),
        description = L["Who goes in this slot?"],
        Players = Players,
        onPick = function (Player)
            place(Player.name);
        end,
        onOther = place,
    };
    GL.Interface.PlayerSelector:open(self.Picking);
end

--- Close the player selector, unless something else is using it by now
---
---@return nil
function Board:stopPicking()
    local Selector = GL.Interface.PlayerSelector;

    if (self.Picking and Selector.Details == self.Picking) then
        Selector:close();
    end

    self.Picking = nil;
end

--- Right click options of the player in self.menuSlot
---
---@return table
function Board:slotMenu()
    if (self.SlotMenu) then
        return self.SlotMenu;
    end

    local function player()
        return RaidGroups:roster().Slots[self.menuSlot];
    end

    local Menu = UI.Menu();
    self.SlotMenu = Menu;

    Menu:check(L["Main tank"], function ()
        return RaidGroups:isTank(player());
    end, function (checked)
        RaidGroups:setTank(player(), checked);
        self:refresh();
    end);
    Menu:item(L["Rename"], function ()
        local slot = self.menuSlot;

        GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
            question = L["Rename"],
            inputValue = player(),
            focus = true,
            OnYes = function (name)
                RaidGroups:rename(slot, name);
                self:refresh();
            end,
        });
    end);
    Menu:item(L["Remove from roster"], function ()
        RaidGroups:clearSlot(self.menuSlot);
        self:refresh();
    end);

    return Menu;
end

--[[ DRAGGING ]]

--- The name following the cursor while dragging
---
---@return Frame
function Board:ghost()
    if (self.Ghost) then
        return self.Ghost;
    end

    local Ghost = CreateFrame("Frame", nil, UIParent);
    Ghost:SetFrameStrata("TOOLTIP");
    Ghost:SetSize(130, 22);
    Ghost.Surface = UI:surface(Ghost, "sm");
    Ghost.Name = UI.Text(Ghost);
    Ghost.Name:SetPoint("CENTER");
    Ghost:SetScript("OnUpdate", function ()
        self:followCursor();
    end);
    Ghost:Hide();
    self.Ghost = Ghost;

    return Ghost;
end

--- Keep the ghost at the cursor and light up the slot under it
---
---@return nil
function Board:followCursor()
    local x, y = GetCursorPosition();
    local scale = self.Ghost:GetEffectiveScale();

    self.Ghost:ClearAllPoints();
    self.Ghost:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + 10, y / scale - 10);

    for _, Widget in ipairs(self.Slots) do
        local isDropTarget = Widget:IsMouseOver();

        if (Widget.isDropTarget ~= isDropTarget) then
            Widget.isDropTarget = isDropTarget;
            Widget:restyle();
        end
    end
end

---@param name string
---@param from? number The slot it's dragged from, nil from the "Not on roster" list
---@return nil
function Board:startDrag(name, from)
    local Ghost = self:ghost();
    local Theme = UI:theme();

    self.Dragging = { name = name, from = from, };
    Ghost:SetScale(self.Window:GetEffectiveScale() / UIParent:GetEffectiveScale());
    Ghost.Surface:shape(Theme.RaidGroups.slotRadius);
    Ghost.Surface:colors(Theme.color.toast, Theme.RaidGroups.hoverRing);
    Ghost.Name:text(GL:formatPlayerName(name));
    self:followCursor();
    Ghost:Show();
end

---@param cancel? boolean
---@return nil
function Board:stopDrag(cancel)
    local Dragging = self.Dragging;

    if (not Dragging) then
        return;
    end

    self.Dragging = nil;
    self.Ghost:Hide();

    local Target;
    for _, Widget in ipairs(self.Slots) do
        if (Widget:IsMouseOver()) then
            Target = Widget;
        end

        Widget.isDropTarget = false;
    end

    if (not cancel) then
        if (Target and Dragging.from) then
            RaidGroups:swapSlots(Dragging.from, Target.index);
        elseif (Target) then
            RaidGroups:place(Target.index, Dragging.name);
        elseif (Dragging.from and self.Side:IsMouseOver()) then
            RaidGroups:clearSlot(Dragging.from);
        end
    end

    self:refresh();
end

--[[ ASSIGNING TANKS ]]

--- Only a secure button may set main tanks. It sits on top of TankButton and leaves before combat,
--- a protected child would otherwise lock the whole window.
---
---@return Button
function Board:secureButton()
    if (self.Secure) then
        return self.Secure;
    end

    local Secure = CreateFrame("Button", "GargulUI_RaidGroups_AssignTanks", UIParent, "SecureActionButtonTemplate");
    Secure:Hide();
    Secure:SetAttribute("type", "macro");
    -- Retail only runs secure clicks on the half that matches this cvar, registering both would run twice elsewhere
    Secure:RegisterForClicks(GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp");
    Secure:HookScript("OnEnter", function ()
        self.TankButton:dispatchEnter();
    end);
    Secure:HookScript("OnLeave", function ()
        self.TankButton:dispatchLeave();
    end);
    self.Secure = Secure;

    return Secure;
end

---@return nil
function Board:detachSecureButton()
    if (not self.Secure or InCombatLockdown()) then
        return;
    end

    self.Secure:Hide();
    self.Secure:ClearAllPoints();
    self.Secure:SetParent(UIParent);
end

---@param Tanks string[]
---@return nil
function Board:attachSecureButton(Tanks)
    if (InCombatLockdown()) then
        return;
    end

    local Secure = self:secureButton();
    local macro = "";

    for _, name in ipairs(Tanks) do
        macro = ("%s/mt %s\n"):format(macro, name);
    end

    Secure:SetAttribute("macrotext", macro);
    Secure:SetParent(self.TankButton);
    Secure:ClearAllPoints();
    Secure:SetAllPoints(self.TankButton);
    Secure:SetFrameLevel(self.TankButton:GetFrameLevel() + 5);
    Secure:Show();
end

--[[ THE WINDOW ]]

---@return nil
function Board:confirmCopy()
    local function copy()
        RaidGroups:copyGroup();
        self:refresh();
    end

    if (not RaidGroups:names()[1]) then
        return copy();
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Replace \"%s\" with your current group?"]):format(RaidGroups:roster().name),
        OnYes = copy,
    });
end

--- Ask for a name, then add the roster
---
---@param Parsed? table A pasted roster
---@return nil
function Board:createRoster(Parsed)
    GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
        question = L["New roster"],
        inputValue = RaidGroups:defaultName(),
        focus = true,
        selected = true,
        OnYes = function (name)
            RaidGroups:createRoster(name, Parsed);

            if (Parsed) then
                self.Import:Hide();
            end

            self:refresh();
        end,
    });
end

---@return table
function Board:rosterMenu()
    if (self.RosterMenu) then
        return self.RosterMenu;
    end

    local Menu = UI.Menu();
    self.RosterMenu = Menu;

    Menu:item(L["Rename roster"], function ()
        GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
            question = L["Rename roster"],
            inputValue = RaidGroups:roster().name,
            focus = true,
            OnYes = function (name)
                RaidGroups:renameRoster(name);
                self:refresh();
            end,
        });
    end);
    Menu:item(L["Export roster"], function ()
        GL.Interface.TextExport:open(L["Export roster"], RaidGroups:exportRoster());
    end);
    Menu:item(L["Delete roster"], function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = (L["Delete the roster \"%s\"?"]):format(RaidGroups:roster().name),
            OnYes = function ()
                RaidGroups:deleteRoster();
                self:refresh();
            end,
        });
    end);
    Menu:divider();
    Menu:windowScale(self.Window);

    return Menu;
end

---@return table
function Board:moreMenu()
    if (self.MoreMenu) then
        return self.MoreMenu;
    end

    local Menu = UI.Menu();
    self.MoreMenu = Menu;

    Menu:item(L["Kick unwanted players"], function ()
        RaidGroups:removeExtras();
    end);
    Menu:item(L["Disband raid"], function ()
        RaidGroups:disband();
    end);

    return Menu;
end

---@param Parent table
---@return nil
function Board:buildGrid(Parent)
    local Grid = UI.Stack(Parent):gap("md"):grow(true, 0);
    local Line;

    self.Slots = {};
    for group = 1, GROUPS do
        if (group % 4 == 1) then
            Line = UI.Row(Grid):gap("md"):align("start");
        end

        local Card = UI.Card(Line, "vertical"):padding("xs"):gap("xxs"):grow(true, 0);
        UI.Text(Card):text((L["Group %d"]):format(group)):size("sm"):color("muted");

        for position = 1, GROUP_SIZE do
            local index = (group - 1) * GROUP_SIZE + position;
            self.Slots[index] = self:createSlot(Card, index);
        end
    end
end

---@param Parent table
---@return nil
function Board:buildSide(Parent)
    local Style = UI:theme().RaidGroups;

    self.Side = UI.Card(Parent, "vertical"):padding("xs"):gap("xs"):width(Style.listWidth);
    self.SideTitle = UI.Text(self.Side):size("sm"):color("muted");

    self.ExtraList = UI.List(self.Side)
        :rowHeight(Style.slotHeight)
        :maxRows(Style.listRows)
        :minRows(Style.listRows)
        :rowBuilder(function (Row)
            Row.Name = UI.Text(Row);
            Row.Name:SetPoint("LEFT", Row, "LEFT", 10, 0);
            Row.Name:SetPoint("RIGHT", Row, "RIGHT", -4, 0);
            Row:RegisterForDrag("LeftButton");
            Row:SetScript("OnDragStart", function ()
                self:startDrag(RaidGroups:unitName(Row.Item), nil);
            end);
            Row:SetScript("OnDragStop", function ()
                self:stopDrag();
            end);
        end)
        :rowFiller(function (Row, Member)
            Row.Name:text(GL:formatPlayerName(RaidGroups:unitName(Member))):color(UI:classColor(Member.classFile));
        end);
    self.ExtraList:items({});
end

---@return table
function Board:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().RaidGroups;
    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME):title(L["Raid groups"]):width(Style.width);
    Window:scaleSetting(SCALE_SETTING);
    self.Window = Window;
    Window:escape();

    local Body = Window.Body;

    local Toolbar = UI.Row(Body):gap("sm");
    self.RosterSelect = UI.Select(Toolbar):width(190):onChange(function (_, index)
        RaidGroups:activate(index);
        self:refresh();
    end);
    UI.Button(Toolbar):text(L["New roster"]):onClick(function ()
        self:createRoster();
    end);
    UI.Button(Toolbar):text(L["Paste roster"]):onClick(function ()
        self:openImport();
    end);
    self.CopyButton = UI.Button(Toolbar):text(L["Copy current raid"]):onClick(function ()
        self:confirmCopy();
    end);
    UI.Spacer(Toolbar);
    self.MenuButton = UI.Button(Toolbar):variant("ghost"):glyph("menu"):size(24, 24):onClick(function (Button)
        self:rosterMenu():toggle(Button);
    end);

    self.Status = UI.Text(Body):wrap(true):color("muted");

    local Content = UI.Row(Body):gap("lg"):align("start");
    self:buildGrid(Content);
    self:buildSide(Content);

    local Footer = UI.Row(Body):gap("sm");
    self.InviteButton = UI.Button(Footer):variant("primary"):tooltip(L["Send invites to players on roster"]):onClick(function ()
        RaidGroups:invite();
    end);
    self.SortButton = UI.Button(Footer):text(L["Sort groups"]):tooltip(L["Sort groups based on roster"]):onClick(function ()
        RaidGroups:sort();
    end);
    self.TankButton = UI.Button(Footer):tooltip(L["Right-click a player to mark them as main tank"]);
    UI.Spacer(Footer);
    self.MoreButton = UI.Button(Footer):text(L["More"]):onClick(function (Button)
        self:moreMenu():toggle(Button);
    end);

    Window:HookScript("OnShow", function ()
        self.inCombat = InCombatLockdown() and true or false;

        GL.Events:register(ROSTER_LISTENER, "GL.GROUP_ROSTER_UPDATE_THROTTLED", function ()
            self:refresh();
        end);
        GL.Events:register(COMBAT_START_LISTENER, "PLAYER_REGEN_DISABLED", function ()
            self.inCombat = true;
            self:detachSecureButton();
            self:refresh();
        end);
        GL.Events:register(COMBAT_END_LISTENER, "PLAYER_REGEN_ENABLED", function ()
            self.inCombat = false;
            self:refresh();
        end);
    end);
    Window:HookScript("OnHide", function ()
        GL.Events:unregister(ROSTER_LISTENER);
        GL.Events:unregister(COMBAT_START_LISTENER);
        GL.Events:unregister(COMBAT_END_LISTENER);
        self:stopDrag(true);
        self:stopPicking();
        self:detachSecureButton();
    end);

    return Window;
end

---@return nil
function Board:refresh()
    if (not self.Window or not self.Window:IsShown()) then
        return;
    end

    local Roster = RaidGroups:roster();

    if (self.Picking and (self.Picking.Roster ~= Roster or Roster.Slots[self.Picking.slot])) then
        self:stopPicking();
    end

    local inGroup = RaidGroups:inGroup();
    local Lookup = RaidGroups:memberLookup(RaidGroups:members());

    local Options = {};
    for index, Entry in ipairs(RaidGroups:rosters()) do
        table.insert(Options, { value = index, text = Entry.name, });
    end
    self.RosterSelect:options(Options):value(RaidGroups:activeIndex());

    local total, here, missing, offline = 0, 0, 0, 0;
    for index, Widget in ipairs(self.Slots) do
        local name = Roster.Slots[index];

        if (not name) then
            Widget:fill(nil, "empty");
        else
            local key = RaidGroups:key(name);
            local Member = Lookup[key];
            local state = "plain";
            total = total + 1;

            if (Member) then
                -- Remembered so they keep their color while they're not around
                Roster.Classes[key] = Member.classFile;
                state = Member.online == false and "offline" or "here";
                here = here + 1;
                offline = offline + (state == "offline" and 1 or 0);
            elseif (inGroup) then
                state = "missing";
                missing = missing + 1;
            end

            Widget:fill(name, state, Roster.Classes[key], RaidGroups:isTank(name));
        end
    end

    local Extras = RaidGroups:extras();
    self.SideTitle:text(("%s (%d)"):format(L["Not on roster"], #Extras));
    self.ExtraList:items(Extras);

    local status;
    if (total == 0) then
        status = L["This roster is empty: paste one, copy your raid or click a slot"];
    elseif (not inGroup) then
        status = (L["%d players on the roster, you're not in a group"]):format(total);
    else
        status = table.concat({
            (L["%d of %d here"]):format(here, total),
            (L["%d missing"]):format(missing),
            (L["%d offline"]):format(offline),
            (L["%d not on roster"]):format(#Extras),
        }, "  ·  ");
    end
    self.Status:text(status);

    local invitable = #RaidGroups:missing();
    self.InviteButton:text(invitable > 0 and ("%s (%d)"):format(L["Invite"], invitable) or L["Invite"]):enabled(invitable > 0);
    self.CopyButton:enabled(inGroup);

    local canManage = GL.User.isInRaid and GL.User.hasAssist and true or false;
    self.SortButton:enabled(canManage and total > 0);
    self.MoreButton:enabled(inGroup and RaidGroups:canManage());

    local Tanks = RaidGroups:unassignedTanks();
    local canAssign = canManage and not self.inCombat and #Tanks > 0;
    self.TankButton:text(#Tanks > 0 and ("%s (%d)"):format(L["Assign Tanks"], #Tanks) or L["Assign Tanks"]):enabled(canAssign);

    UI:flush();

    if (canAssign) then
        self:attachSecureButton(Tanks);
    else
        self:detachSecureButton();
    end
end

---@return nil
function Board:open()
    local Window = self:build();

    Window:Show();
    self:refresh();
    Window:Raise();
end

---@return nil
function Board:close()
    if (self.Window) then
        self.Window:Hide();
    end

    if (self.Import) then
        self.Import:Hide();
    end
end

--[[ PASTING A ROSTER ]]

--- Show what the pasted text holds before anything changes
---
---@param text string
---@return nil
function Board:previewImport(text)
    local Import = self.Import;
    local Parsed, problem;

    if (strtrim(text or "") ~= "") then
        Parsed, problem = RaidGroups:parse(text);
    end

    Import.Parsed = Parsed;
    Import.Replace:enabled(Parsed ~= nil);
    Import.SaveNew:enabled(Parsed ~= nil);

    local Lines = {};
    for group = 1, Parsed and GROUPS or 0 do
        local Names = {};

        for position = 1, GROUP_SIZE do
            local name = Parsed.Slots[(group - 1) * GROUP_SIZE + position];

            if (name) then
                table.insert(Names, Parsed.Tanks[RaidGroups:key(name)] and ("%s (%s)"):format(name, L["Tank"]) or name);
            end
        end

        if (Names[1]) then
            table.insert(Lines, ("%s: %s"):format((L["Group %d"]):format(group), table.concat(Names, ", ")));
        end
    end

    if (Parsed and Parsed.Skipped[1]) then
        table.insert(Lines, (L["Skipped because the group is full: %s"]):format(table.concat(Parsed.Skipped, ", ")));
    end

    Import.Preview:color(problem and "danger" or "text");
    Import.Preview:text(problem or table.concat(Lines, "\n"));
    Import.Preview:shown(problem ~= nil or Lines[1] ~= nil);
    UI:flush();
end

---@return table
function Board:buildImport()
    if (self.Import) then
        return self.Import;
    end

    local Import = UI.Window("RaidGroupsImport", "GargulUI_RaidGroupsImport_Window"):title(L["Paste roster"]):width(UI:theme().RaidGroups.importWidth);
    self.Import = Import;
    Import:escape();

    local Body = Import.Body;
    UI.Text(Body):wrap(true):color("muted"):text(L["Paste a Wowhead raid composition link, a Raid-Helper export (groups sorted vertically) or a Gargul group CSV"]);

    local Links = UI.Row(Body):gap("sm");
    UI.Button(Links):text(L["Wowhead Comp Tool"]):grow(true, 0):onClick(function ()
        local section = (GL.isEra and "classic/") or (GL.isClassic and "wotlk/") or "";
        local url = ("https://wowhead.com/%sraid-composition"):format(section);

        GL.Interface.Dialogs.HyperlinkDialog:open({
            description = L["You can visit the wowhead comp tool using the URL down below. After creating your comp you can paste it here or in the large edit field of the Gargul group window"],
            hyperlink = url,
            OnConfirm = function (value)
                if (value ~= url) then
                    Import.Input:text(value);
                    self:previewImport(value);
                end

                return true;
            end,
            closeOnConfirm = true,
        });
    end);
    UI.Button(Links):text(L["Gargul Group Wiki"]):grow(true, 0):onClick(function ()
        GL.Interface.Dialogs.HyperlinkDialog:open({
            description = L["Visit the Gargul group wiki for more info on the raid group format"],
            hyperlink = "https://github.com/papa-smurf/Gargul/wiki/Sort-Groups-&-Tanks",
        });
    end);

    Import.Input = UI.TextArea(Body):readOnly(false):stickToEnd(false):height(UI:theme().RaidGroups.importHeight);
    Import.Input.EditBox:SetMaxLetters(0);
    Import.Input:onChange(function (_, text)
        self:previewImport(text);
    end);

    Import.Preview = UI.Text(Body):wrap(true):shown(false);

    local Buttons = UI.Row(Body):gap("sm");
    Import.Replace = UI.Button(Buttons):text(L["Replace roster"]):variant("primary"):grow(true, 0):onClick(function ()
        RaidGroups:replaceRoster(Import.Parsed);
        Import:Hide();
        self:refresh();
    end);
    Import.SaveNew = UI.Button(Buttons):text(L["Save as new roster"]):grow(true, 0):onClick(function ()
        self:createRoster(Import.Parsed);
    end);
    UI.Button(Buttons):text(L["Cancel"]):grow(true, 0):onClick(function ()
        Import:Hide();
    end);

    return Import;
end

---@return nil
function Board:openImport()
    local Import = self:buildImport();

    Import.Input:text("");
    self:previewImport("");
    Import:Show();
    Import:Raise();
    Import.Input:focus();
    UI:flush();
end
