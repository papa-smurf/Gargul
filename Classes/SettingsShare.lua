local L = Gargul_L;

---@type GL
local _, GL = ...;

---@type Settings
local Settings = GL.Settings;

--[[ CONSTANTS ]]
local ALL = "all";
local VERSION_TIMEOUT = 5;
local VERSION_TIMER = "SettingsShare.VersionCheck";
local MAX_VALUE_LENGTH = 40;

--- Personal settings that stay out of a shared profile, sharing a page still includes them
local PERSONAL = {
    "ShortcutKeys",
    "MinimapButton",
    "chatLocale",
    "commDebugEnabled",
    "commTraceEnabled",
    "commTraceEnabledAt",
    "debugModeEnabled",
    "profilerEnabled",
};

--- Never shared, also not with a page: whether someone blocks shares, who they accept data from and the PackMule
--- rules from before the update (which module profile someone uses isn't either, see isNeverShared)
local NEVER = {
    "SettingsShare.blockIncoming",
    "BoostedRolls.automaticallyAcceptDataFrom",
    "PlusOnes.automaticallyAcceptDataFrom",
    "TMB.shareWhitelist",
    "PackMule.RulesBackup",
};

--- Settings that can hold more than the type of their default
local OTHER_TYPES = {
    ["RollTracking.sortByPlusOne"] = { number = true, boolean = true, }, -- 0 and false don't sort
};

--- Share the settings of a page or the whole active profile with one player
---@class SettingsShare
---@field sending boolean
---@field Attempt table|nil The version check that's waiting for an answer
---@field Asking table [sender] = true while we still have to answer them
GL.SettingsShare = {
    sending = false,
    Attempt = nil,
    Asking = {},
};

---@type SettingsShare
local SettingsShare = GL.SettingsShare;

---@param keyString string
---@return boolean
local function isNeverShared(keyString)
    if (GL:inTable(NEVER, keyString) or strmatch(keyString, "^[^.]+%.activeProfile$")) then
        return true;
    end

    return false;
end

--- Whether path is key or something inside it
---
---@param path string
---@param key string
---@return boolean
local function isUnder(path, key)
    return path == key or strsub(path, 1, strlen(key) + 1) == key .. ".";
end

---@param keyString string
---@return boolean
local function isPersonal(keyString)
    for _, key in ipairs(PERSONAL) do
        if (isUnder(keyString, key)) then
            return true;
        end
    end

    return false;
end

---@param Table table
---@param keyString string
---@return nil
local function removeKey(Table, keyString)
    local parent, last = strmatch(keyString, "^(.+)%.([^.]+)$");
    local Parent = parent and GL:tableGet(Table, parent) or Table;

    if (type(Parent) == "table") then
        Parent[last or keyString] = nil;
    end
end

--- What stays with its owner when a whole profile is shared: personal settings, never shared ones and module profile choices
---
---@param Data table Profile data
---@return string[]
local function ownPaths(Data)
    local Paths = {};

    for _, List in ipairs({ PERSONAL, NEVER, }) do
        for _, key in ipairs(List) do
            tinsert(Paths, key);
        end
    end

    for module, Module in pairs(Data) do
        if (type(Module) == "table" and Module.activeProfile ~= nil) then
            tinsert(Paths, module .. ".activeProfile");
        end
    end

    return Paths;
end

--- Profile data without what stays with its owner
---
---@param Data table Changed in place
---@return table
local function withoutPersonal(Data)
    for _, path in ipairs(ownPaths(Data)) do
        removeKey(Data, path);
    end

    return Data;
end

--- Drop received values that would break Gargul because they're of another type than the default
---
---@param Data table Changed in place
---@param Defaults? table
---@param prefix? string
---@return table
local function withValidTypes(Data, Defaults, prefix)
    for key, value in pairs(Data) do
        local path = prefix and ("%s.%s"):format(prefix, tostring(key)) or tostring(key);
        local default = (Defaults or Settings.Defaults)[key];
        local expected, received = type(default), type(value);

        if (expected == "table" and received == "table") then
            -- Lists (roll brackets) are kept as a whole
            if (default[1] == nil) then
                withValidTypes(value, default, path);
            end
        elseif (default ~= nil and received ~= expected and not (OTHER_TYPES[path] and OTHER_TYPES[path][received])) then
            -- Some old settings hold their number as text
            Data[key] = expected == "number" and received == "string" and tonumber(value) or nil;
        end
    end

    return Data;
end
SettingsShare.withValidTypes = withValidTypes;

---@param value any
---@return any
local function copy(value)
    return type(value) == "table" and GL:cloneTable(value) or value;
end

--[[ WHAT GETS SHARED ]]

--- The settings key a page setting keeps its value in, nil when it has none that can be shared
---
---@param Setting table
---@return string|nil
function SettingsShare:keyOf(Setting)
    local Rows = GL.Interface.SettingsWindow.Rows;

    if (not Setting.stores and not Rows:hasValue(Setting) and Setting.type ~= "custom") then
        return;
    end

    local key = Setting.stores or Setting.id;

    if (Settings:isShared(key) or isNeverShared(key)) then
        return;
    end

    if (GL:tableGet(Settings.Defaults, key) == nil and GL:tableGet(Settings:all(), key) == nil) then
        return;
    end

    return key;
end

---@param Page table
---@return string[]
function SettingsShare:pageKeys(Page)
    local Keys = {};

    for _, Setting in ipairs(GL.Interface.SettingsWindow:pageSettings(Page)) do
        local key = self:keyOf(Setting);

        if (key) then
            tinsert(Keys, key);
        end
    end

    return Keys;
end

--- What we send: a page's settings, or the whole active profile without anything personal
---
---@param pageID? string
---@return table
function SettingsShare:collect(pageID)
    if (not pageID or pageID == ALL) then
        return withoutPersonal(GL:cloneTable(Settings:all()));
    end

    local Data = {};
    local Page = GL.Interface.SettingsWindow:findPage(pageID);

    for _, key in ipairs(Page and self:pageKeys(Page) or {}) do
        local value = GL:tableGet(Settings:all(), key);

        if (value == nil) then
            value = GL:tableGet(Settings.Defaults, key);
        end

        GL:tableSet(Data, key, copy(value));
    end

    return Data;
end

--[[ SENDING ]]

--- Pick who gets a page (or the whole profile when no page is given)
---
---@param pageID? string
---@return nil
function SettingsShare:share(pageID)
    local Page = pageID and GL.Interface.SettingsWindow:findPage(pageID);
    local Players = {};

    for _, Member in pairs(GL.User:groupMembers()) do
        if (not GL:playerNamesMatch(Member.fqn, GL.User.fqn)) then
            tinsert(Players, { id = Member.fqn, name = Member.fqn, classFile = Member.classFile, });
        end
    end

    local PlayerSelector = GL.Interface.PlayerSelector;
    local send = function (name)
        PlayerSelector:close();
        self:send(name, Page and Page.id or ALL);
    end;

    PlayerSelector:open({
        description = Page and L["Who do you want to share \"%s\" with?"]:format(Page.title)
            or L["Who do you want to share your settings profile with?"],
        Players = Players,
        onPick = function (Player)
            send(Player.name);
        end,
        onOther = send,
        otherText = L["Share with %s"],
    });
end

--- Check their version first: an older Gargul would drop the message without telling anyone
---
---@param recipient string
---@param scope string Page id or "all"
---@return nil
function SettingsShare:send(recipient, scope)
    if (self.sending) then
        GL:warning(L["Wait until your settings are sent, you can only share with one player at a time"]);
        return;
    end

    recipient = GL:formatPlayerName(recipient);
    self.sending = true;

    if (GL:playerNamesMatch(recipient, GL.User.fqn) or GL:playerNamesMatch(recipient, GL.User.name)) then
        self:transmit(recipient, scope);
        return;
    end

    GL:notice(L["Checking whether %s has Gargul..."]:format(recipient));

    local Attempt = {};
    self.Attempt = Attempt;

    GL:after(VERSION_TIMEOUT, VERSION_TIMER, function ()
        self.sending = false;
        self.Attempt = nil;
        GL:warning(L["%s didn't answer, are they online and do they use Gargul?"]:format(recipient));
    end);

    GL.CommMessage.new({
        action = GL.Data.Constants.Comm.Actions.requestAppVersion,
        channel = "WHISPER",
        recipient = recipient,
        onResponse = function (Response)
            -- Answers that come in late belong to a check that already gave up
            if (self.Attempt ~= Attempt) then
                return;
            end

            self.Attempt = nil;
            GL:cancelTimer(VERSION_TIMER);
            local version = Response.version;

            if (not version or not GL.Version:validateAndSplit(version)
                or not GL.Version:leftIsNewerThanOrEqualToRight(version, GL.version)
            ) then
                self.sending = false;
                GL:warning(L["%s needs to update Gargul to %s or newer before you can share settings with them"]:format(recipient, GL.version));
                return;
            end

            self:transmit(recipient, scope);
        end,
    }):send();
end

---@param recipient string
---@param scope string
---@return nil
function SettingsShare:transmit(recipient, scope)
    local Progress = GL.Interface.SettingsShare;

    GL:afterCombatDo(function ()
        local Message = GL.CommMessage.new({
            action = GL.Data.Constants.Comm.Actions.shareSettings,
            content = { scope = scope, Data = self:collect(scope), },
            channel = "WHISPER",
            recipient = recipient,
            onResponse = function (Response)
                self:answered(Response, recipient);
            end,
        });

        -- They can't read what an older Gargul sends
        Message.minimumVersion = GL.version;

        Progress:progress(0);
        Message:send(function ()
            self.sending = false;
            Progress:finished();
        end, function (sent, total)
            Progress:progress(total and total > 0 and floor(sent / total * 100) or 0);
        end);
    end, function ()
        GL:notice(L["Your settings will be sent after combat"]);
    end);
end

---@param Response table
---@param recipient string
---@return nil
function SettingsShare:answered(Response, recipient)
    local answer = type(Response.content) == "table" and Response.content.answer or nil;
    local name = GL:formatPlayerName(recipient, { colorize = true, });

    if (answer == "applied") then
        GL:success(L["%s applied your settings"]:format(name));
    elseif (answer == "savedAsProfile") then
        GL:success(L["%s saved your settings as a new profile"]:format(name));
    elseif (answer == "same") then
        GL:notice(L["%s already has the same settings"]:format(name));
    elseif (answer == "blocked") then
        GL:warning(L["%s blocks shared settings"]:format(name));
    elseif (answer == "declined") then
        GL:warning(L["%s declined your settings"]:format(name));
    end
end

--[[ RECEIVING ]]

---@param Message CommMessage
---@return nil
function SettingsShare:receive(Message)
    local Content = Message.content;

    if (type(Content) ~= "table" or type(Content.Data) ~= "table" or type(Content.scope) ~= "string") then
        return;
    end

    local Page = Content.scope ~= ALL and GL.Interface.SettingsWindow:findPage(Content.scope);
    if (Content.scope ~= ALL and not Page) then
        return;
    end

    local respond = function (answer)
        Message:respond({ answer = answer, });
    end;

    if (Settings:get("SettingsShare.blockIncoming")) then
        respond("blocked");
        return;
    end

    local sender = Message.Sender and Message.Sender.fqn or Message.senderFqn or "";

    -- One question per sender at a time
    for name in pairs(self.Asking) do
        if (GL:playerNamesMatch(name, sender)) then
            respond("declined");
            return;
        end
    end

    self.Asking[sender] = true;
    withValidTypes(Content.Data);

    GL:afterCombatDo(function ()
        self:ask(Content, Page or nil, sender, function (answer)
            self.Asking[sender] = nil;
            respond(answer);
        end);
    end);
end

--- Ask whether to use the settings someone shared
---
---@param Content table { scope, Data, }
---@param Page table|nil Nil for the whole profile
---@param sender string
---@param respond function (answer) Called once
---@return nil
function SettingsShare:ask(Content, Page, sender, respond)
    local Changes, count = self:changes(Content.Data, Content.scope);

    if (count == 0) then
        GL:notice(L["%s shared settings with you, you already have the same settings"]:format(GL:formatPlayerName(sender, { colorize = true, })));
        respond("same");
        return;
    end

    GL.Interface.SettingsShare:ask({
        sender = sender,
        Page = Page,
        Changes = Changes,
        count = count,
        apply = function ()
            self:apply(Content.Data, Content.scope);
            respond("applied");
        end,
        saveAsProfile = function ()
            self:saveAsProfile(Content.Data, Content.scope, sender);
            respond("savedAsProfile");
        end,
        decline = function ()
            respond("declined");
        end,
    });
end

---@param Setting table
---@param value any
---@return string
local function describe(Setting, value)
    if (Setting.invert) then
        value = not value;
    end

    local text = tostring(GL.Interface.SettingsWindow.Rows:describeValue(Setting, value) or "");

    if (strlen(text) > MAX_VALUE_LENGTH) then
        text = strsub(text, 1, MAX_VALUE_LENGTH - 3) .. "...";
    end

    return text;
end

--- What applying shared data would change, a page at a time. Lists like item prices show as one line with the number of entries
---
---@param Data table
---@param scope string Page id or "all"
---@return table[] Groups { title, Lines }, number count
function SettingsShare:changes(Data, scope)
    local SettingsWindow = GL.Interface.SettingsWindow;
    local Rows = SettingsWindow.Rows;
    local Incoming = scope == ALL and withoutPersonal(Settings:withDefaults(GL:cloneTable(Data))) or Data;
    local Current = Settings:all();
    local Groups, Covered, count = {}, {}, 0;

    for _, Section in ipairs(SettingsWindow.Sections) do
        for _, Page in ipairs(Section.Pages) do
            if (scope == ALL or scope == Page.id) then
                local Lines = {};

                for _, Setting in ipairs(SettingsWindow:pageSettings(Page)) do
                    local key = self:keyOf(Setting);
                    local incoming = key and GL:tableGet(Incoming, key);

                    if (key and incoming ~= nil and not Covered[key] and not (scope == ALL and isPersonal(key))) then
                        Covered[key] = true;
                        local current = GL:tableGet(Current, key);

                        if (not Rows:sameValue(current, incoming)) then
                            local label = Setting.label or key;
                            count = count + 1;

                            if (type(incoming) == "table" and not (Setting.type == "select" and Setting.multiple)) then
                                local entries = GL:count(incoming);
                                tinsert(Lines, entries == 1 and L["%s (1 entry)"]:format(label) or L["%s (%d entries)"]:format(label, entries));
                            else
                                tinsert(Lines, ("%s: %s -> %s"):format(label, describe(Setting, current), describe(Setting, incoming)));
                            end
                        end
                    end
                end

                if (Lines[1]) then
                    tinsert(Groups, { title = ("%s - %s"):format(Section.title, Page.title), Lines = Lines, });
                end
            end
        end
    end

    if (scope ~= ALL) then
        return Groups, count;
    end

    -- Everything the pages don't show (PackMule rules, window options), counted per module
    local Before, After = GL:tableFlatten(self:collect(ALL)), GL:tableFlatten(Incoming);
    local PerModule = {};

    for _, Values in ipairs({ Before, After, }) do
        for path in pairs(Values) do
            if (not PerModule[path] and Before[path] ~= After[path] and not Settings:isShared(path)) then
                local covered = false;

                for key in pairs(Covered) do
                    if (isUnder(path, key)) then
                        covered = true;
                        break;
                    end
                end

                if (not covered) then
                    PerModule[path] = true;
                    local module = strmatch(path, "^([^.]+)");
                    PerModule[module] = (tonumber(PerModule[module]) or 0) + 1;
                end
            end
        end
    end

    local Lines = {};
    for module, changed in pairs(PerModule) do
        if (type(changed) == "number") then
            count = count + changed;
            tinsert(Lines, changed == 1 and L["%s (1 change)"]:format(module) or L["%s (%d changes)"]:format(module, changed));
        end
    end

    if (Lines[1]) then
        table.sort(Lines);
        tinsert(Groups, { title = L["Other settings"], Lines = Lines, });
    end

    return Groups, count;
end

--- Apply shared data to the active profile
---
---@param Data table
---@param scope string
---@return nil
function SettingsShare:apply(Data, scope)
    local SettingsWindow = GL.Interface.SettingsWindow;

    SettingsWindow:changeProfiles(function ()
        if (scope == ALL) then
            local Profile = withoutPersonal(GL:cloneTable(Data));

            for _, path in ipairs(ownPaths(Settings:all())) do
                local value = GL:tableGet(Settings:all(), path);

                if (value ~= nil) then
                    GL:tableSet(Profile, path, copy(value));
                end
            end

            Settings:replaceProfileData(Settings:activeProfileID(), Profile);
        else
            local Page = SettingsWindow:findPage(scope);

            for _, key in ipairs(Page and self:pageKeys(Page) or {}) do
                local value = GL:tableGet(Data, key);

                if (value ~= nil) then
                    Settings:set(key, copy(value));
                end
            end
        end
    end);

    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
    GL:success(L["Settings applied to profile \"%s\""]:format(Settings:activeProfile().name));
end

--- Save shared data as a new profile and switch to it. A page starts from a copy of the active profile
---
---@param Data table
---@param scope string
---@param sender string
---@return nil
function SettingsShare:saveAsProfile(Data, scope, sender)
    local base = L["Settings from %s"]:format(GL:stripRealm(sender));
    local name, number = base, 1;

    while (Settings:profileNameTaken(name)) do
        number = number + 1;
        name = ("%s %d"):format(base, number);
    end

    GL.Interface.SettingsWindow:changeProfiles(function ()
        Settings:createProfile(name, Settings:activeProfileID());
    end);

    self:apply(Data, scope);
end
