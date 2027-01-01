---@type GL
local _, GL = ...;

GL.Tests = GL.Tests or {};
GL.Tests.Tools = GL.Tests.Tools or {};

local DB = GL.DB; ---@type DB
local Profiles = GL.Profiles; ---@type Profiles
local Settings = GL.Settings; ---@type Settings
local UI = GL.UI; ---@type UI

--- What undo needs, kept in the saved data so it still works after a reload
local STORE = "Utility.BugReportImport";

--- Settings we keep our own value of. Reports don't have the UI ones
local OURS = {
    "UI",
    "chatLocale",
    "commDebugEnabled",
    "commTraceEnabled",
    "commTraceEnabledAt",
    "debugModeEnabled",
    "profilerEnabled",
    "SettingsShare.blockIncoming",
};

--- Try someone's settings from their /gl bug output. They go in their own profiles, undo removes those again
---@class BugReportImportTool
---@field Importer TextImporter
local BugReportImport = {};

GL.Tests.Tools.BugReportImport = BugReportImport; ---@type BugReportImportTool

---@param value any
---@return table
local function asTable(value)
    return type(value) == "table" and value or {};
end

---@param value any
---@return any
local function copy(value)
    return type(value) == "table" and GL:cloneTable(value) or value;
end

---@param path any
---@param value any
---@return boolean
local function isScale(path, value)
    return type(path) == "string"
        and type(value) == "number"
        and value > 0
        and strfind(path, "[Ss]cale$") ~= nil
        and Settings:isShared(path);
end

---@param text string
---@return table|nil Report
---@return string|nil problem
function BugReportImport:decode(text)
    -- Same cleanup as Scripts/decode_bug_report.py
    text = gsub(text or "", "[^%w%+/=]", "");
    if (strlen(text) % 4 == 1) then
        text = strsub(text, 1, -2);
    end

    local succeeded, Report = pcall(function ()
        local json = LibStub:GetLibrary("LibDeflate"):DecompressZlib(GL.Base64.decode(text));

        return json and GL.JSON:decode(json);
    end);

    if (not succeeded or type(Report) ~= "table") then
        return nil, "Can't read this, is it the complete /gl bug output?";
    end

    if (type(Report.Settings) ~= "table") then
        return nil, "There are no settings in this report";
    end

    return Report;
end

--- Their settings, completed with what we keep of our own
---
---@param Report table
---@return table
function BugReportImport:profileData(Report)
    local Data = GL:tableMerge(GL:cloneTable(Report.Settings), GL:cloneTable(asTable(asTable(Report.SharedSettings).Overrides)));
    Data = GL.SettingsShare.withValidTypes(Data);

    for _, path in ipairs(OURS) do
        local value = copy(Settings:get(path));

        if (value ~= nil or GL:tableGet(Data, path) ~= nil) then
            GL:tableSet(Data, path, value);
        end
    end

    -- Their ID means nothing here, the import makes a profile when the report has their rules
    for _, namespace in ipairs({ Profiles.NAMESPACE_AUTOROLL, Profiles.NAMESPACE_PACKMULE, }) do
        GL:tableSet(Data, namespace .. ".activeProfile", Settings:get(namespace .. ".activeProfile"));
    end
    Data.PackMule.Rules = nil; -- Only in reports from v8, see describe

    return Data;
end

--- The rules in a report by namespace, older versions don't send them
---
---@param Report table
---@return table
function BugReportImport:rules(Report)
    local Theirs, Rules = asTable(asTable(Report.SharedSettings).Rules), {};

    for _, namespace in ipairs({ Profiles.NAMESPACE_AUTOROLL, Profiles.NAMESPACE_PACKMULE, }) do
        if (type(Theirs[namespace]) == "table" and type(Theirs[namespace].data) == "table") then
            Rules[namespace] = Theirs[namespace].data;
        end
    end

    return Rules;
end

---@param Report table
---@return string
function BugReportImport:describe(Report)
    local Client = asTable(asTable(Report.Context).Client);
    local version = asTable(asTable(Report.AddonData).Gargul)[1];
    local Rules = self:rules(Report);
    local Lines = {
        ("%s: Gargul %s, client %s (%s)"):format(tostring(Report.name), tostring(version or "?"), tostring(Client.version or "?"), tostring(Report.tocVersion or "?")),
    };

    if (Report.tocVersion ~= GL.tocVersion) then
        tinsert(Lines, ("They play another game version, you're on %s"):format(tostring(GL.tocVersion)));
    end

    -- Gargul v8 had its rules there, in a format that only the update to v9 converts
    if (asTable(Report.Settings.PackMule).Rules ~= nil) then
        tinsert(Lines, "Made with Gargul v8 or older: its rules, group loot options and window scales can't be imported");
    elseif (type(Report.SharedSettings) ~= "table") then
        tinsert(Lines, "Made before reports had rules and window scales");
    end

    for _, namespace in ipairs({ Profiles.NAMESPACE_AUTOROLL, Profiles.NAMESPACE_PACKMULE, }) do
        tinsert(Lines, ("%s rules: %s"):format(namespace, Rules[namespace] and "theirs" or "yours stay active"));
    end
    tinsert(Lines, ("Window scales: %s"):format(type(asTable(Report.SharedSettings).Scales) == "table" and "theirs" or "yours stay"));
    tinsert(Lines, "Hotkeys and minimap button clicks: theirs");

    local Groups, count = GL.SettingsShare:changes(self:profileData(Report), "all");
    tinsert(Lines, "");
    tinsert(Lines, count > 0 and ("Other settings that differ (yours -> theirs): %d"):format(count) or "No other settings differ");

    for _, Group in ipairs(Groups) do
        tinsert(Lines, "");
        tinsert(Lines, Group.title);

        for _, line in ipairs(Group.Lines) do
            tinsert(Lines, "  " .. line);
        end
    end

    return table.concat(Lines, "\n");
end

---@param base string
---@param isTaken function (name)
---@return string
local function freeName(base, isTaken)
    local name, number = base, 1;

    while (isTaken(name)) do
        number = number + 1;
        name = ("%s %d"):format(base, number);
    end

    return name;
end

--- Their rules go in profiles of their own, used by the settings profile that's active
---
---@param Report table
---@param name string
---@return table IDs By namespace
function BugReportImport:addRules(Report, name)
    local IDs = {};

    for namespace, Data in pairs(self:rules(Report)) do
        local freeRulesName = freeName(name, function (candidate)
            for _, Profile in pairs(Profiles:getProfiles(namespace)) do
                if (GL:iEquals(Profile.name, candidate)) then
                    return true;
                end
            end

            return false;
        end);

        IDs[namespace] = Profiles:createProfile(namespace, freeRulesName, GL:cloneTable(Data));
    end

    return IDs;
end

--- Scales are the same in every profile, so ours are returned for undo. False is one we never changed
---
---@param Report table
---@return table Before
function BugReportImport:applyScales(Report)
    local Theirs, Before = asTable(Report.SharedSettings).Scales, {};
    if (type(Theirs) ~= "table") then
        return Before;
    end

    local Ours = Settings:sharedInUse().Scales;
    for _, Scales in ipairs({ Theirs, Ours, }) do
        for path, value in pairs(Scales) do
            if (isScale(path, value)) then
                Before[path] = Ours[path] or false;
            end
        end
    end

    for path in pairs(Before) do
        Settings:set(path, isScale(path, Theirs[path]) and Theirs[path] or nil);
    end

    return Before;
end

---@param text string
---@return boolean
function BugReportImport:import(text)
    local Report, problem = self:decode(text);
    if (not Report) then
        self.Importer:setStatus(problem);
        return false;
    end

    -- One at a time, so undo always goes back to our own settings
    self:undo();

    local name = freeName(("Bug report: %s"):format(tostring(Report.name)), function (candidate)
        return Settings:profileNameTaken(candidate);
    end);
    local Data = self:profileData(Report);
    local State = { previous = Settings:activeProfileID(), Rules = {}, Scales = {}, };

    GL.Interface.SettingsWindow:changeProfiles(function ()
        State.profile = Settings:createProfile(name);
        DB:set(STORE, State);

        Settings:replaceProfileData(State.profile, Data);
        State.Rules = self:addRules(Report, name);
        State.Scales = self:applyScales(Report);
    end);

    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");
    self.Importer:close();
    GL:success(("You now use the settings profile \"%s\". Close \"Import bug report\" in /gl t to get your own settings back"):format(name));

    if (next(State.Scales)) then
        GL:notice("Windows you already opened get their new scale after a /reload");
    end

    return true;
end

--- Remove what the last import added and go back to our own settings
---
---@return boolean Whether there was anything to undo
function BugReportImport:undo()
    local State = DB:get(STORE);
    if (type(State) ~= "table") then
        return false;
    end

    local Store = DB.SettingsProfiles;
    local previous = Store.Profiles[State.previous] and State.previous or Settings.DEFAULT_PROFILE;

    GL.Interface.SettingsWindow:changeProfiles(function ()
        if (Settings:activeProfileID() == State.profile) then
            Settings:switchProfile(previous);
        end

        -- Undoing on another character: the one that imported goes back too
        for character, id in pairs(Store.ActiveByCharacter) do
            if (id == State.profile) then
                Store.ActiveByCharacter[character] = previous ~= Settings.DEFAULT_PROFILE and previous or nil;
            end
        end

        Settings:deleteProfile(State.profile);

        for namespace, id in pairs(State.Rules) do
            Profiles:deleteProfile(namespace, id);
        end

        for path, scale in pairs(State.Scales) do
            Settings:set(path, scale or nil);
        end
    end);

    DB:set(STORE, nil);
    GL.Events:fire("GL.GDKP_ITEM_PRICES_CHANGED");

    return true;
end

---@return nil
function BugReportImport:open()
    self.Importer:draw();
end

---@return nil
function BugReportImport:close()
    self.Importer:close();

    if (self:undo()) then
        GL:success("The imported settings are gone, you use your own again");
    end
end

BugReportImport.Importer = GL.Interface.TextImporter.new({
    identifier = "BugReportImport",
    globalName = "GargulUI_BugReportImport_Window",
    title = "Import bug report",
    description = "Use someone's settings from their /gl bug output. They go in a new settings profile, yours stay as they are. Close \"Import bug report\" in /gl t to remove it and go back.",
    placeholder = "Paste the /gl bug output here",
    readyMessage = "Ready to import",
    wide = true,
    preview = function (text)
        local Report, problem = BugReportImport:decode(text);
        if (not Report) then
            return 0, 0, nil, problem;
        end

        return 1, 0, BugReportImport:describe(Report);
    end,
    import = function (text)
        BugReportImport:import(text);
    end,
    buildPreview = function (Body)
        return UI.TextArea(Body):height(UI:theme().Settings.shareChangesHeight):shown(false);
    end,
    fillPreview = function (Preview, description)
        Preview:shown(description ~= nil);
        Preview:text(description or "");
    end,
});
