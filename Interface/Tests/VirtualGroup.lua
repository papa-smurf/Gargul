---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

GL.Interface.Tests = GL.Interface.Tests or {};

--- The virtual group window: the /gl vg commands as buttons, with the roster and whisper counters
---@class VirtualGroupWindow
local VirtualGroupWindow = {
    ---@type table|nil
    Frame = nil,
};
GL.Interface.Tests.VirtualGroup = VirtualGroupWindow; ---@type VirtualGroupWindow

local MEMBER_ROWS = 8;
local REFRESH_TIMER_ID = "GargulTestsVirtualGroup.Refresh";

local RANK_LABELS = { [1] = "Assist", [2] = "Leader", };

---@return VirtualGroupFake, GroupFake
local function fakes()
    return GL.Tests.Fakes.VirtualGroup, GL.Tests.Fakes.Group;
end

--[[ SHOWING ]]

---@return nil
function VirtualGroupWindow:open()
    local Window = self:build();

    Window:Show();
    self:refresh();
    UI:flush();

    -- Rosters, invites and whispers arrive whenever, keep the window up to date while it's open
    GL:interval(1, REFRESH_TIMER_ID, function ()
        self:refresh();
    end);
end

---@return nil
function VirtualGroupWindow:close()
    if (self.Frame) then
        self.Frame:Hide();
    end
end

---@return nil
function VirtualGroupWindow:refresh()
    local Window = self.Frame;

    if (not Window or not Window:IsShown()) then
        return;
    end

    local VirtualGroup, Group = fakes();
    local active = Group.active;
    local leader = active and Group:isLeader();
    local Invite = VirtualGroup.ReceivedInvite;

    if (Invite) then
        self.Status:text(("%s invited you%s"):format(Invite.leaderFqn, active and ", accepting leaves this group" or "")):color("accent");
    elseif (active) then
        self.Status:text(("%s led by %s"):format(Group.isRaid and "Raid" or "Party", Group.leaderFqn)):color("text");
    elseif (VirtualGroup.acceptedLeaderFqn) then
        self.Status:text(("Waiting for %s's roster"):format(VirtualGroup.acceptedLeaderFqn)):color("accent");
    else
        self.Status:text("Not in a virtual group"):color("muted");
    end

    self.isLeader = leader;
    self.List:shown(active):items(active and GL:cloneTable(Group:members()) or {});

    local Transport = GL.Tests.Fakes.WhisperTransport;
    self.Whispers:text(("Whispers: %d queued, %d sent, %d received"):format(
        Transport:queuedLines(),
        Transport.Stats.linesSent,
        Transport.Stats.linesReceived
    ));
    self.Delivery:text(("Last message %ds late, %d outdated messages skipped"):format(
        Transport.Stats.lastLateBy,
        Transport.Stats.messagesSuperseded
    ));

    -- The footer has no room for every button: answer the invite first
    self.Invite:shown(not active or not Invite):enabled(not active or leader);
    self.Accept:shown(Invite ~= nil);
    self.Decline:shown(Invite ~= nil);
    self.Raid:shown(leader and not Invite):text(Group.isRaid and "Make party" or "Make raid");
    self.Leave:shown(active):text(leader and "Disband" or "Leave");
end

--- Ask for a name, your target or whoever whispered you last is filled in
---
---@return nil
function VirtualGroupWindow:askInvite()
    GL.Interface.Dialogs.ConfirmWithSingleInputDialog:open({
        question = "Who do you want to invite? Type their name, with the realm when they're on another one",
        inputValue = GL.Tests.Tools.WhisperCalibration:resolveTarget() or "",
        focus = true,
        OnYes = function (name)
            name = strtrim(name or "");

            if (name ~= "") then
                fakes():invite(name);
            end

            self:refresh();
        end,
    });
end

--[[ ROWS ]]

---@param Row table
---@return nil
function VirtualGroupWindow:buildRow(Row)
    Row.Kick = UI.Button(Row):variant("link"):text("Kick")
        :point("RIGHT", Row, "RIGHT", -10, 0)
        :onClick(function ()
            fakes():kick(Row.Item.fqn);
            self:refresh();
        end);
    Row.Assist = UI.Button(Row):variant("link")
        :point("RIGHT", Row.Kick, "LEFT", -8, 0)
        :onClick(function ()
            fakes():toggleAssist(Row.Item.fqn);
            self:refresh();
        end);
    Row.Rank = UI.Text(Row):size("sm"):color("muted"):justify("RIGHT")
        :point("RIGHT", Row.Assist, "LEFT", -8, 0);
    Row.Label = UI.Text(Row)
        :point("LEFT", Row, "LEFT", 10, 0)
        :point("RIGHT", Row.Rank, "LEFT", -6, 0);
end

---@param Row table
---@param Member table
---@return nil
function VirtualGroupWindow:fillRow(Row, Member)
    local isSelf = GL:playerNamesMatch(Member.fqn, GL.User.fqn);
    local manageable = self.isLeader and not isSelf;

    Row.Label:text(Member.fqn):themeColor("class", strlower(Member.classFile or ""));
    Row.Rank:text(RANK_LABELS[Member.rank] or "");
    Row.Kick:shown(manageable);
    Row.Assist:shown(manageable):text(Member.rank == 1 and "Unassist" or "Assist");
end

--[[ CONSTRUCTION ]]

--- The window is built once and reused
---
---@return table
function VirtualGroupWindow:build()
    if (self.Frame) then
        return self.Frame;
    end

    local Window = UI.Window("TestsVirtualGroup", "GargulUI_TestsVirtualGroup_Window"):title("Virtual group"):width(UI:theme().Windows.virtualGroupWidth);
    Window:escape();
    Window:HookScript("OnHide", function ()
        GL:cancelTimer(REFRESH_TIMER_ID);
    end);
    self.Frame = Window;

    local Body = Window.Body;

    self.Status = UI.Text(Body):wrap(true);

    self.List = UI.List(Body)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Member)
            self:fillRow(Row, Member);
        end)
        :maxRows(MEMBER_ROWS);

    self.Whispers = UI.Text(Body):size("sm"):color("muted");
    self.Delivery = UI.Text(Body):size("sm"):color("muted");

    local Footer = UI.Row(Body):gap("sm");
    self.Leave = UI.Button(Footer):onClick(function ()
        fakes():leave();
        self:refresh();
    end);
    self.Raid = UI.Button(Footer):onClick(function ()
        fakes():toggleRaid();
        self:refresh();
    end);
    UI.Spacer(Footer);
    self.Decline = UI.Button(Footer):text("Decline"):onClick(function ()
        fakes():decline();
        self:refresh();
    end);
    self.Accept = UI.Button(Footer):variant("primary"):text("Accept"):onClick(function ()
        fakes():accept();
        self:refresh();
    end);
    self.Invite = UI.Button(Footer):variant("primary"):text("Invite"):onClick(function ()
        self:askInvite();
    end);

    return Window;
end
