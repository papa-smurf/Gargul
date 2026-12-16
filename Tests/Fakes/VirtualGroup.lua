---@type GL
local _, GL = ...;

GL.Tests = GL.Tests or {};
GL.Tests.Fakes = GL.Tests.Fakes or {};

--- Group up with other testers without a real group: /gl vg invite, accept, decline, leave, kick, disband, raid, assist, status.
--- The leader owns the roster and whispers it to everyone after every change, members apply it as-is.
--- While grouped, comm messages for the others go over whispers (WhisperTransport), /roll results and party, raid and raid warning messages are forwarded.
---@class VirtualGroupFake
local VirtualGroup = {
    PendingInvites = {},

    ---@type table|nil { leaderFqn, classFile } of the last invite we got
    ReceivedInvite = nil,
};

GL.Tests.Fakes.VirtualGroup = VirtualGroup; ---@type VirtualGroupFake

local Group = GL.Tests.Fakes.Group;
local CommTransport = GL.Tests.Fakes.CommTransport;
local WhisperTransport = GL.Tests.Fakes.WhisperTransport;

local FIELD_SEPARATOR = ";";
local VALUE_SEPARATOR = ",";

---@param name string
---@return string
local function fqn(name)
    return (GL:addRealm(name, nil, false));
end

---@return string[]
local function otherMemberFqns()
    local Targets = {};
    for _, Member in ipairs(Group:members()) do
        if (not GL:playerNamesMatch(Member.fqn, GL.User.fqn)) then
            tinsert(Targets, Member.fqn);
        end
    end

    return Targets;
end

---@param message string
---@return nil
local function say(message)
    GL:message(("[Virtual group] %s"):format(message));
end

--[[ TRANSPORT ]]

--- Paid accounts can't hear trial accounts either, so everyone in a virtual group uses the whisper transport
---@return nil
function VirtualGroup:useWhisperTransport()
    CommTransport:install();
    CommTransport.Remote = WhisperTransport;
end

---@return nil
function VirtualGroup:stopWhisperTransport()
    CommTransport.Remote = nil;
    WhisperTransport:clearQueues();

    if (not CommTransport:isTrialAccount()) then
        CommTransport:uninstall();
    end
end

--[[ ROSTER ]]

---@param Member table
---@return string fqn,classFile,rank,guid,raceFile,gender
local function serializeMember(Member)
    return table.concat({
        Member.fqn,
        Member.classFile,
        Member.rank or 0,
        Member.guid or "",
        Member.raceFile or "",
        Member.gender or 2,
    }, VALUE_SEPARATOR);
end

---@param value string
---@return table|nil
local function deserializeMember(value)
    local memberFqn, classFile, rank, guid, raceFile, gender = strsplit(VALUE_SEPARATOR, value or "");
    if (not memberFqn or memberFqn == "") then
        return nil;
    end

    return Group:newMember(memberFqn, classFile, tonumber(rank) or 0, {
        guid = guid,
        raceFile = raceFile,
        gender = gender,
    });
end

--- isRaid;leaderFqn;member;member;... (see serializeMember)
---
---@return string
function VirtualGroup:serializeRoster()
    local Fields = { Group.isRaid and "1" or "0", Group.leaderFqn, };
    for _, Member in ipairs(Group:members()) do
        tinsert(Fields, serializeMember(Member));
    end

    return table.concat(Fields, FIELD_SEPARATOR);
end

---@param data string
---@return table|nil
function VirtualGroup:deserializeRoster(data)
    local Fields = { strsplit(FIELD_SEPARATOR, data), };
    if (#Fields < 3) then
        return nil;
    end

    local Roster = { isRaid = Fields[1] == "1", leaderFqn = Fields[2], Members = {}, };
    for index = 3, #Fields do
        local Member = deserializeMember(Fields[index]);
        if (Member) then
            tinsert(Roster.Members, Member);
        end
    end

    return Roster;
end

---@return nil
function VirtualGroup:broadcastRoster()
    local Targets = otherMemberFqns();
    if (#Targets > 0) then
        WhisperTransport:sendControl("ROS", self:serializeRoster(), Targets);
    end
end

--- Leader only: apply a roster change locally and tell everyone
---
---@param Members table[]
---@param isRaid boolean
---@return nil
function VirtualGroup:updateRoster(Members, isRaid)
    Group:set(Members, GL.User.fqn, isRaid);
    self:broadcastRoster();
end

---@return boolean
function VirtualGroup:requireLeader()
    if (not Group.active) then
        say("You're not in a virtual group");
        return false;
    end

    if (not Group:isLeader()) then
        say("Only the leader can do that");
        return false;
    end

    return true;
end

--[[ COMMANDS ]]

---@param name string
---@return nil
function VirtualGroup:invite(name)
    if (not name or name == "") then
        say("Usage: /gl vg invite <name>");
        return;
    end

    if (Group.active and not Group:isLeader()) then
        say("Only the leader can invite");
        return;
    end

    if (not Group.active) then
        if (not Group:set({}, GL.User.fqn, false)) then
            return;
        end

        self:useWhisperTransport();
    end

    local target = fqn(name);
    self.PendingInvites[strlower(target)] = true;
    WhisperTransport:sendControl("INV", serializeMember(Group:selfMember()), { target, });
    say(("Invited %s, waiting for them to accept"):format(target));
end

---@return nil
function VirtualGroup:accept()
    local Invite = self.ReceivedInvite;
    if (not Invite) then
        say("Nobody invited you");
        return;
    end

    self.ReceivedInvite = nil;
    self.acceptedLeaderFqn = Invite.leaderFqn;
    self:useWhisperTransport();
    WhisperTransport:sendControl("ACC", serializeMember(Group:selfMember()), { Invite.leaderFqn, });
    say(("Accepted %s's invite, waiting for the roster"):format(Invite.leaderFqn));
end

---@return nil
function VirtualGroup:decline()
    local Invite = self.ReceivedInvite;
    if (not Invite) then
        say("Nobody invited you");
        return;
    end

    self.ReceivedInvite = nil;
    WhisperTransport:sendControl("DEC", nil, { Invite.leaderFqn, });
    say(("Declined %s's invite"):format(Invite.leaderFqn));
end

--- Ask whether to join, from the invite alert
---
---@return nil
function VirtualGroup:promptInvite()
    local Invite = self.ReceivedInvite;
    if (not Invite) then
        say("That invite is no longer open");
        return;
    end

    GL.Interface.Dialogs.PopupDialog:open({
        question = ("%s invited you to a virtual group. Join?"):format(GL:formatPlayerName(Invite.leaderFqn, { colorize = true, })),
        OnYes = function ()
            self:accept();
        end,
        OnNo = function ()
            self:decline();
        end,
    });
end

---@return nil
function VirtualGroup:leave()
    if (not Group.active) then
        say("You're not in a virtual group");
        return;
    end

    if (Group:isLeader()) then
        self:disband();
        return;
    end

    WhisperTransport:sendControl("LEAVE", nil, { Group.leaderFqn, });
    self:reset();
    say("You left the virtual group");
end

---@param name string
---@return nil
function VirtualGroup:kick(name)
    if (not self:requireLeader()) then
        return;
    end

    local Member = Group:memberByName(name or "");
    if (not Member or GL:playerNamesMatch(Member.fqn, GL.User.fqn)) then
        say(("%s isn't in your virtual group"):format(tostring(name)));
        return;
    end

    self:removeMember(Member.fqn);
    WhisperTransport:sendControl("DISBAND", nil, { Member.fqn, });
    say(("Removed %s"):format(Member.fqn));
end

---@return nil
function VirtualGroup:disband()
    if (not self:requireLeader()) then
        return;
    end

    local Targets = otherMemberFqns();
    if (#Targets > 0) then
        WhisperTransport:sendControl("DISBAND", nil, Targets);
    end

    -- Let the disband go out before the transport stops
    local Transport = WhisperTransport;
    Group:clear();
    self.PendingInvites = {};
    GL:after(#Targets * Transport.interval + 1, "Tests.Fakes.VirtualGroup.StopTransport", function ()
        if (not Group.active) then
            self:stopWhisperTransport();
        end
    end);

    say("Virtual group disbanded");
end

---@return nil
function VirtualGroup:toggleRaid()
    if (not self:requireLeader()) then
        return;
    end

    self:updateRoster(Group:members(), not Group.isRaid);
    say(Group.isRaid and "Converted to a raid" or "Converted to a party");
end

---@param name string
---@return nil
function VirtualGroup:toggleAssist(name)
    if (not self:requireLeader()) then
        return;
    end

    local Member = Group:memberByName(name or "");
    if (not Member) then
        say(("%s isn't in your virtual group"):format(tostring(name)));
        return;
    end

    Member.rank = Member.rank == 1 and 0 or 1;
    self:updateRoster(Group:members(), Group.isRaid);
    say(("%s %s assist"):format(Member.fqn, Member.rank == 1 and "has" or "no longer has"));
end

---@return nil
function VirtualGroup:status()
    if (not Group.active) then
        say("Not in a virtual group");
        return;
    end

    local Lines = { ("%s led by %s"):format(Group.isRaid and "Raid" or "Party", Group.leaderFqn), };
    for _, Member in ipairs(Group:members()) do
        tinsert(Lines, ("  %s (%s)%s"):format(
            Member.fqn,
            Member.classFile,
            Member.rank == 2 and " leader" or (Member.rank == 1 and " assist" or "")
        ));
    end

    local Stats = WhisperTransport.Stats;
    tinsert(Lines, ("Whispers: %s queued, %s sent, %s received (%s messages)"):format(
        WhisperTransport:queuedLines(),
        Stats.linesSent,
        Stats.linesReceived,
        Stats.messagesReceived
    ));

    say(table.concat(Lines, "\n"));
end

---@param memberFqn string
---@return nil
function VirtualGroup:removeMember(memberFqn)
    local Members = {};
    for _, Member in ipairs(Group:members()) do
        if (not GL:playerNamesMatch(Member.fqn, memberFqn)) then
            tinsert(Members, Member);
        end
    end

    self:updateRoster(Members, Group.isRaid);
end

---@return nil
function VirtualGroup:reset()
    Group:clear();
    self.PendingInvites = {};
    self.ReceivedInvite = nil;
    self.acceptedLeaderFqn = nil;
    self:stopWhisperTransport();
end

--[[ CONTROL MESSAGES ]]

---@param sender string
---@return nil
function VirtualGroup:onInvite(sender)
    if (Group.active) then
        say(("%s invited you, leave your virtual group first (/gl vg leave)"):format(sender));
        return;
    end

    self.ReceivedInvite = { leaderFqn = fqn(sender), };
    say(("%s invited you to a virtual group, click the alert or use /gl vg accept or decline"):format(sender));

    GL.Interface.Alerts:fire("GargulAlert", {
        icon = "Interface\\AddOns\\Gargul\\Assets\\Icons\\gargul",
        title = ("%s invited you"):format(GL:formatPlayerName(sender, { colorize = true, })),
        message = "Join their virtual group?",
        hint = "Click to accept or decline",
        duration = 60,
        onClick = function ()
            self:promptInvite();
        end,
    });
end

---@param sender string
---@return nil
function VirtualGroup:onDecline(sender)
    local senderFqn = fqn(sender);
    if (not self.PendingInvites[strlower(senderFqn)]) then
        return;
    end

    self.PendingInvites[strlower(senderFqn)] = nil;
    say(("%s declined your invite"):format(senderFqn));
end

---@param sender string
---@param data string The new member, see serializeMember
---@return nil
function VirtualGroup:onAccept(sender, data)
    local senderFqn = fqn(sender);
    if (not Group:isLeader() or not self.PendingInvites[strlower(senderFqn)]) then
        return;
    end

    self.PendingInvites[strlower(senderFqn)] = nil;

    local NewMember = deserializeMember(data) or Group:newMember(senderFqn);

    -- Trust the whisper's sender for the name, the rest is what they told us about themselves
    NewMember.fqn = senderFqn;
    NewMember.name, NewMember.realm = GL:stripRealm(senderFqn);
    NewMember.realm = NewMember.realm or GL.User.realm;

    local Members = GL:cloneTable(Group:members());
    tinsert(Members, NewMember);
    self:updateRoster(Members, Group.isRaid);
    say(("%s joined"):format(senderFqn));
end

---@param sender string
---@param data string
---@return nil
function VirtualGroup:onRoster(sender, data)
    local senderFqn = fqn(sender);
    local Roster = self:deserializeRoster(data);
    if (not Roster or not GL:playerNamesMatch(Roster.leaderFqn, senderFqn)) then
        return;
    end

    -- Only rosters from the group we're in, or the one we just accepted
    local expectedLeader = Group.active and Group.leaderFqn or self.acceptedLeaderFqn;
    if (not expectedLeader or not GL:playerNamesMatch(expectedLeader, senderFqn)) then
        return;
    end

    local includesUs = false;
    for _, Member in ipairs(Roster.Members) do
        includesUs = includesUs or GL:playerNamesMatch(Member.fqn, GL.User.fqn);
    end

    if (not includesUs) then
        self:reset();
        say("You were removed from the virtual group");
        return;
    end

    local joined = not Group.active;
    self.acceptedLeaderFqn = nil;
    Group:set(Roster.Members, Roster.leaderFqn, Roster.isRaid);

    if (joined) then
        say(("Joined %s's virtual group"):format(Roster.leaderFqn));
    end
end

---@param sender string
---@return nil
function VirtualGroup:onLeave(sender)
    local Member = Group:memberByName(fqn(sender));
    if (not Group:isLeader() or not Member) then
        return;
    end

    self:removeMember(Member.fqn);
    say(("%s left"):format(Member.fqn));
end

---@param sender string
---@return nil
function VirtualGroup:onDisband(sender)
    if (not Group.active or not GL:playerNamesMatch(Group.leaderFqn, fqn(sender))) then
        return;
    end

    self:reset();
    say("The virtual group was disbanded");
end

--- Real /roll results only reach real group members
---
---@param sender string
---@param message string
---@return nil
function VirtualGroup:onRoll(sender, message)
    if (Group.active and Group:memberByName(fqn(sender))) then
        GL.Events:fire("CHAT_MSG_SYSTEM", message);
    end
end

--[[ GROUP CHAT ]]

local CHAT_EVENTS = { PARTY = "CHAT_MSG_PARTY", RAID = "CHAT_MSG_RAID", RAID_WARNING = "CHAT_MSG_RAID_WARNING", };
local LEADER_CHAT_EVENTS = { PARTY = "CHAT_MSG_PARTY_LEADER", RAID = "CHAT_MSG_RAID_LEADER", };

--- Show a group chat line and fire its chat event, like the real one would for every member
---
---@param senderName string
---@param chatType string PARTY|RAID|RAID_WARNING
---@param message string
---@return nil
function VirtualGroup:replayChat(senderName, chatType, message)
    local Member = Group:memberByName(fqn(senderName));
    if (not Member) then
        return;
    end

    local Color = ChatTypeInfo and ChatTypeInfo[chatType] or { r = 1, g = .5, b = 0, };
    DEFAULT_CHAT_FRAME:AddMessage(("[Virtual %s] %s: %s"):format((strlower(chatType):gsub("_", " ")), Member.name, message), Color.r, Color.g, Color.b);

    GL.Events:fire((Member.rank == 2 and LEADER_CHAT_EVENTS[chatType]) or CHAT_EVENTS[chatType], message, senderName);
end

--- Real group chat doesn't reach anyone in a virtual group: replay it for ourselves and whisper it to the others
---
---@param message any
---@param chatType any
---@return nil
function VirtualGroup:onOutgoingChat(message, chatType)
    chatType = type(chatType) == "string" and strupper(chatType) or "";

    if (not Group.active
        or not CHAT_EVENTS[chatType]
        or IsInGroup()
        or type(message) ~= "string"
        or (_G.issecretvalue and _G.issecretvalue(message))
    ) then
        return;
    end

    -- SendChatMessage and C_ChatInfo.SendChatMessage can both fire for one message
    local key = ("%s|%s|%s"):format(GetTime(), chatType, message);
    if (key == self.lastOutgoingChat) then
        return;
    end
    self.lastOutgoingChat = key;

    self:replayChat(GL.User.fqn, chatType, message);

    local Targets = otherMemberFqns();
    if (#Targets > 0) then
        WhisperTransport:sendControl("CHAT", ("%s %s"):format(chatType, message), Targets);
    end
end

---@param sender string
---@param data string "<chatType> <message>"
---@return nil
function VirtualGroup:onChat(sender, data)
    local chatType, message = strmatch(data, "^(%S+) (.*)$");

    if (Group.active and chatType and CHAT_EVENTS[chatType]) then
        self:replayChat(sender, chatType, message);
    end
end

--[[ SETUP ]]

---@return nil
function VirtualGroup:_init()
    WhisperTransport.ControlHandlers.INV = function (...) self:onInvite(...); end;
    WhisperTransport.ControlHandlers.ACC = function (...) self:onAccept(...); end;
    WhisperTransport.ControlHandlers.DEC = function (...) self:onDecline(...); end;
    WhisperTransport.ControlHandlers.ROS = function (...) self:onRoster(...); end;
    WhisperTransport.ControlHandlers.LEAVE = function (...) self:onLeave(...); end;
    WhisperTransport.ControlHandlers.DISBAND = function (...) self:onDisband(...); end;
    WhisperTransport.ControlHandlers.ROLL = function (...) self:onRoll(...); end;
    WhisperTransport.ControlHandlers.CHAT = function (...) self:onChat(...); end;

    local onOutgoingChat = function (message, chatType)
        self:onOutgoingChat(message, chatType);
    end;
    hooksecurefunc("SendChatMessage", onOutgoingChat);
    if (C_ChatInfo and C_ChatInfo.SendChatMessage) then
        hooksecurefunc(C_ChatInfo, "SendChatMessage", onOutgoingChat);
    end

    -- Sending to a group we're not really in makes the game complain
    local notInGroupErrors = { [_G.ERR_NOT_IN_GROUP or ""] = true, [_G.ERR_NOT_IN_RAID or ""] = true, };
    local filter = (_G.ChatFrameUtil and _G.ChatFrameUtil.AddMessageEventFilter) or _G.ChatFrame_AddMessageEventFilter;
    if (type(filter) == "function") then
        filter("CHAT_MSG_SYSTEM", function (_, _, message)
            return Group.active and type(message) == "string" and not (_G.issecretvalue and _G.issecretvalue(message)) and notInGroupErrors[message] == true;
        end);
    end

    local rollPattern = GL:createPattern(RANDOM_ROLL_RESULT);
    GL.Events:register("TestsVirtualGroupRollListener", "CHAT_MSG_SYSTEM", function (_, message)
        if (not Group.active or type(message) ~= "string" or (_G.issecretvalue and _G.issecretvalue(message))) then
            return;
        end

        local roller = strmatch(message, rollPattern);
        if (roller and GL:playerNamesMatch(GL:formatPlayerName(roller), GL.User.name)) then
            local Targets = otherMemberFqns();
            if (#Targets > 0) then
                WhisperTransport:sendControl("ROLL", message, Targets);
            end
        end
    end);
end

GL:registerForInit(VirtualGroup);

local SUBCOMMANDS = {
    invite = function (name) VirtualGroup:invite(name); end,
    accept = function () VirtualGroup:accept(); end,
    decline = function () VirtualGroup:decline(); end,
    leave = function () VirtualGroup:leave(); end,
    kick = function (name) VirtualGroup:kick(name); end,
    disband = function () VirtualGroup:disband(); end,
    raid = function () VirtualGroup:toggleRaid(); end,
    assist = function (name) VirtualGroup:toggleAssist(name); end,
    status = function () VirtualGroup:status(); end,
};

-- Registered here instead of in Classes/Commands.lua, release zips don't contain the tests
GL.Commands.CommandDescriptions.virtualgroup = "Test without a real group: invite <name>, accept, decline, leave, kick <name>, disband, raid, assist <name>, status";
GL.Commands.ShorthandDictionary.vg = "virtualgroup";
GL.Commands.Dictionary.virtualgroup = function (subcommand, ...)
    -- Forever names have a space in them
    local argument = strtrim(table.concat({ ... }, " "));
    local handler = SUBCOMMANDS[strlower(subcommand or "")];

    if (not handler) then
        say("Usage: /gl vg invite <name> | accept | decline | leave | kick <name> | disband | raid | assist <name> | status");
        return;
    end

    handler(argument ~= "" and argument or nil);
end;

return VirtualGroup;
