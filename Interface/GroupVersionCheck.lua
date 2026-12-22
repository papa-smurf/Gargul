local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

---@type Version
local Version = GL.Version;

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GroupVersionCheck_Window";

-- The old window's name, so players keep its position
local IDENTIFIER = "Gargul.Interface.GroupVersionCheck";
local RESPONSE_TIMEOUT = 5;
local ROW_EDGE = 8;

local ROLE_ICONS = {
    isLeader = { texture = "Interface/GroupFrame/UI-Group-LeaderIcon", text = LEADER, },
    isML = { texture = "Interface/GroupFrame/UI-Group-MasterLooter", text = L["Master Looter"], },
    hasAssist = { texture = "Interface/GroupFrame/UI-Group-AssistantIcon", text = RAID_ASSISTANT, },
};
local ROLE_ORDER = { "isLeader", "isML", "hasAssist", };

--- Asks everyone in the group which Gargul they run, every player is a table in Players and only the visible ones
--- get a (pooled) row
---
---@class GroupVersionCheckInterface
---@field Window table|nil
local GroupVersionCheck = {
    ActionButtons = {},
    Players = {}, -- { fqn, name, class, isLeader, isML, hasAssist, status, version }
    Results = {
        Ignored = {},
        UpToDate = {},
        Outdated = {},
        Unresponsive = {},
        Offline = {},
    },
    Timers = {},
};

---@type GroupVersionCheckInterface
GL.Interface.GroupVersionCheck = GroupVersionCheck;

---@param Buttons? table { text, onClick(Results), tooltip, primary }
---@return table
function GroupVersionCheck:open(Buttons)
    local Window = self:build();

    self:setActionButtons(Buttons);
    Window:Show();
    Window:Raise();
    self:refresh();

    return Window;
end

---@return nil
function GroupVersionCheck:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return table|nil
function GroupVersionCheck:getWindow()
    return self.Window;
end

--- Ask everyone (again)
---
---@return nil
function GroupVersionCheck:refresh()
    self:build();

    self.Results = {
        Ignored = {},
        UpToDate = {},
        Outdated = {},
        Unresponsive = {},
        Offline = {},
    };

    GL:cancelTimer(self.Timers);
    self.Timers = {};
    self.Players = {};

    -- No point checking anyone else if we're negligent ourselves
    if (Version.lastNotBackwardsCompatibleNotice > 0) then
        GL.Interface.Alerts:fire("GargulNotification", {
            message = ("|c00BE3333%s|r"):format(L["Update Gargul!"]),
            onClick = function ()
                GL.Interface.Dialogs.HyperlinkDialog:open({
                    description = L["Download on CurseForge"],
                    hyperlink = L["https://addons.wago.io/addons/gargul/versions?stability=stable"],
                });
            end,
        });

        self:render();
        return;
    end

    -- Players on our ignore list can't answer us
    if (GL.User.isInGroup) then
        for i = 1, C_FriendList.GetNumIgnores() or 0 do
            local player = C_FriendList.GetIgnoreName(i);

            if (player and GL.User:unitInGroup(player)) then
                table.insert(self.Results.Ignored, GL:formatPlayerName(player, { includeRealm = "always", decorator = strlower, }));
            end
        end
    end

    GL:forEachGroupMember(function (Member)
        local Player = {
            fqn = Member.fqn,
            name = GL:formatPlayerName(Member.name),
            class = Member.class,
            isLeader = Member.isLeader,
            isML = Member.isML,
            hasAssist = Member.hasAssist and not Member.isLeader,
        };
        table.insert(self.Players, Player);

        if (not Member.online) then
            self:result(Player, "offline");
        elseif (GL:inTable(self.Results.Ignored, Member.fqn)) then
            self:result(Player, "ignored");
        elseif (GL:playerNamesMatch(Member.name, GL.User.name)) then
            self:result(Player, Version.isOutOfDate and "outdated" or "upToDate", GL.version);
        else
            self:ask(Player);
        end
    end);

    table.sort(self.Players, function (a, b)
        return a.name < b.name;
    end);

    self:render();
end

--- Whisper the player for their version, no answer within a couple of seconds means no (working) Gargul
---
---@param Player table
---@return nil
function GroupVersionCheck:ask(Player)
    local timerIdentifier = ("GroupVersionCheck.%s"):format(Player.fqn);
    Player.status = "checking";

    GL:after(RESPONSE_TIMEOUT, timerIdentifier, function ()
        self:result(Player, "noResponse");
        self:queueRender();
    end);
    table.insert(self.Timers, timerIdentifier);

    GL.CommMessage.new({
        action = GL.Data.Constants.Comm.Actions.requestAppVersion,
        channel = "WHISPER",
        recipient = Player.fqn,
        onResponse = function (Response)
            GL:cancelTimer(timerIdentifier);

            if (Player.status ~= "checking") then
                return;
            end

            if (not Response.version or not Version:validateAndSplit(Response.version)) then
                self:result(Player, "noResponse");
            else
                self:result(Player, Version:isUpToDate(Response.version) and "upToDate" or "outdated", Response.version);
            end

            self:queueRender();
        end,
    }):send();
end

---@param Player table
---@param status string upToDate, outdated, noResponse, offline or ignored
---@param version? string
---@return nil
function GroupVersionCheck:result(Player, status, version)
    local Lists = {
        upToDate = self.Results.UpToDate,
        outdated = self.Results.Outdated,
        noResponse = self.Results.Unresponsive,
        ignored = self.Results.Unresponsive,
        offline = self.Results.Offline,
    };

    Player.status = status;
    Player.version = version;
    table.insert(Lists[status], Player.name);
end

--- Responses come in all at once in big groups, redraw once they're in
---
---@return nil
function GroupVersionCheck:queueRender()
    GL:after(.1, "GroupVersionCheck.Render", function ()
        self:render();
    end);
end

---@return nil
function GroupVersionCheck:render()
    if (not self.Window or not self.Window:IsShown()) then
        return;
    end

    local Style = UI:theme().VersionCheck;
    local count = function (label, Color, Players)
        return ("|c%s%s|r %d"):format(UI:hex(Color), label, #Players);
    end;

    self.List:items(self.Players);
    self.Counts:text(table.concat({
        count(L["Up-to-date:"], Style.upToDate, self.Results.UpToDate),
        count(L["Outdated:"], Style.outdated, self.Results.Outdated),
        count(L["No response:"], Style.noResponse, self.Results.Unresponsive),
        count(L["Offline:"], Style.offline, self.Results.Offline),
    }, "   "));
end

---@return nil
function GroupVersionCheck:report()
    local function post(heading, Players)
        if (GL:empty(Players)) then
            return;
        end

        GL:sendChatMessage(heading, "GROUP", nil, nil, false);
        for _, player in pairs(Players) do
            GL:sendChatMessage(player, "GROUP", nil, nil, false);
        end
    end

    post(L.CHAT["Gargul missing for:"], self.Results.Unresponsive);
    post(L.CHAT["Gargul outdated for:"], self.Results.Outdated);
    post(L.CHAT["The following players were offline:"], self.Results.Offline);
end

--- The buttons next to Report, they're reused between opens
---
---@param Buttons? table { text, onClick(Results), tooltip, primary }
---@return nil
function GroupVersionCheck:setActionButtons(Buttons)
    Buttons = Buttons or {};
    self.ActionButtons = {};

    for index, Pooled in ipairs(self.ButtonPool) do
        Pooled:shown(Buttons[index] ~= nil);
    end

    for index, Details in ipairs(Buttons) do
        local Button = self.ButtonPool[index];

        if (not Button) then
            Button = UI.Button(self.Footer);
            self.ButtonPool[index] = Button;
        end

        Button:text(Details.text)
            :variant(Details.primary and "primary" or "default")
            :tooltip(Details.tooltip)
            :onClick(function ()
                Details.onClick(self.Results);
            end)
            :shown(true);
        table.insert(self.ActionButtons, Button);
    end
end

--[[ ROWS ]]

---@param Row table
---@return nil
local function buildRow(Row)
    local Style = UI:theme().VersionCheck;

    Row.Roles = CreateFrame("Frame", nil, Row);
    Row.Roles:SetPoint("LEFT", Row, "LEFT", ROW_EDGE, 0);
    Row.Roles:SetHeight(Style.roleIconSize);
    Row.Roles.Icons = {};

    for index = 1, #ROLE_ORDER do
        local Icon = Row.Roles:CreateTexture(nil, "ARTWORK");
        Icon:SetSize(Style.roleIconSize, Style.roleIconSize);
        Row.Roles.Icons[index] = Icon;
    end

    Row.Roles:EnableMouse(true);
    UI:adopt(Row.Roles, nil, {}):tooltip(function (Owner)
        if (Row.Item) then
            local Roles = {};

            for _, role in ipairs(ROLE_ORDER) do
                if (Row.Item[role]) then
                    table.insert(Roles, ROLE_ICONS[role].text);
                end
            end

            UI:showTooltip(Owner, table.concat(Roles, "\n"));
        end
    end);

    Row.Status = UI.Text(Row):justify("RIGHT");
    Row.Status:SetPoint("RIGHT", Row, "RIGHT", -ROW_EDGE, 0);

    Row.Name = UI.Text(Row);
    Row.Name:SetPoint("RIGHT", Row.Status, "LEFT", -ROW_EDGE, 0);
end

---@param Row table
---@param Player table
---@return nil
local function fillRow(Row, Player)
    local Style = UI:theme().VersionCheck;
    local roles, Anchor = 0, nil;

    for _, role in ipairs(ROLE_ORDER) do
        if (Player[role]) then
            roles = roles + 1;

            local Icon = Row.Roles.Icons[roles];
            Icon:SetTexture(ROLE_ICONS[role].texture);
            Icon:ClearAllPoints();
            Icon:SetPoint("LEFT", Anchor or Row.Roles, Anchor and "RIGHT" or "LEFT", Anchor and 2 or 0, 0);
            Icon:Show();
            Anchor = Icon;
        end
    end

    for index = roles + 1, #ROLE_ORDER do
        Row.Roles.Icons[index]:Hide();
    end

    Row.Roles:SetWidth(math.max(1, roles * (Style.roleIconSize + 2)));
    Row.Roles:SetShown(roles > 0);
    Row.Name:SetPoint("LEFT", roles > 0 and Row.Roles or Row, roles > 0 and "RIGHT" or "LEFT", roles > 0 and 4 or ROW_EDGE, 0);
    Row.Name:SetText(Player.name);
    Row.Name:color(UI:classColor(Player.class));

    local Statuses = {
        upToDate = { Player.version and L["v"] .. Player.version, Style.upToDate, },
        outdated = { Player.version and L["v"] .. Player.version, Style.outdated, },
        noResponse = { L["No response"], Style.noResponse, },
        offline = { L["Offline"], Style.offline, },
        ignored = { L["PLAYER IGNORED!"], Style.ignored, },
        checking = { L["Checking version ..."], Style.checking, },
    };
    local Status = Statuses[Player.status] or Statuses.checking;

    Row.Status:SetText(Status[1] or "");
    Row.Status:color(Status[2]);
end

--[[ CONSTRUCTION ]]

---@return table
function GroupVersionCheck:menu()
    if (self.Menu) then
        return self.Menu;
    end

    self.Menu = UI.Menu();
    self.Menu:scale(L["Window Scale"], function ()
        return Settings:get("versionCheckScale");
    end, function (scale)
        Settings:set("versionCheckScale", scale);
        self.Window:rescale(scale);
    end);

    return self.Menu;
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function GroupVersionCheck:build()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().VersionCheck;
    local legend = strtrim((L["\n|c0092FF00v%s: the player is up-to-date\n|c00F7922Ev%s: the player needs to update his add-ons\n|c00BE3333%s: the player doesn't have Gargul or is on an unsupported version\n|c00808080%s: the player is offline or is ignoring us!\n|c0000FFFF%s: the player is on our ignore list!\n\n"]):format(GL.version, GL.version, L["No response"], L["Offline"], L["PLAYER IGNORED!"]));

    local Window = UI.Window(IDENTIFIER, GLOBAL_NAME)
        :title(L["Version check"])
        :width(Style.width);
    Window.ownedByGargul = true;
    Window:SetScale(tonumber(Settings:get("versionCheckScale")) or 1);
    self.Window = Window;
    self.ButtonPool = {};

    table.insert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        if (self.Menu) then
            self.Menu:Hide();
        end
    end);

    local MenuButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    MenuButton:onClick(function ()
        self:menu():toggle(MenuButton);
    end);
    Window.Actions:add(MenuButton, 1);

    local Body = Window.Body;
    local Section = UI.Stack(Body):gap("xs");

    -- Column labels, the status one follows the scrollbar like the row statuses do
    local Columns = CreateFrame("Frame", nil, Section);
    UI:adopt(Columns, Section):height(16);
    UI.Text(Columns):text(L["Player"]):size("sm"):color("muted"):point("LEFT", Columns, "LEFT", ROW_EDGE + 1, 0);

    local helpSize = UI:theme().Help.size;
    local StatusHelp = UI.Help(Columns):size(helpSize, helpSize):tooltip(legend);
    UI.Text(Columns):text(L["Gargul status"]):size("sm"):color("muted")
        :point("RIGHT", StatusHelp, "LEFT", -UI:space("xs"), 0);

    self.List = UI.List(Section)
        :rowHeight(Style.rowHeight)
        :maxRows(Style.rows)
        :rowBuilder(buildRow)
        :rowFiller(fillRow);
    self.List:items(self.Players);

    local placeLabel = function ()
        StatusHelp:ClearAllPoints();
        StatusHelp:SetPoint("RIGHT", Columns, "RIGHT", -(ROW_EDGE + self.List:rowInset()), 0);
    end;
    hooksecurefunc(self.List, "refresh", placeLabel);
    placeLabel();

    -- A full raid fits without the window jumping while players answer
    Columns.applyStyle = function (_, Theme)
        self.List:minHeight(Theme.List.padding * 2 + Theme.VersionCheck.rows * Theme.VersionCheck.rowHeight);
    end;
    Columns:restyle();

    self.Counts = UI.Text(Body):size("sm");

    self.Footer = UI.Row(Body):gap("sm");
    UI.Button(self.Footer):text(L["Report"]):tooltip(L["Report outdated results in group chat"]):onClick(function ()
        self:report();
    end);
    UI.Spacer(self.Footer);

    return Window;
end
