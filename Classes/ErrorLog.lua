---@type GL
local _, GL = ...;

-- Remembers recent Gargul Lua errors so /gl bug can include them, even with scriptErrors off.

---@class ErrorLog
local ErrorLog = {
    _initialized = false,

    MAX_ENTRIES = 20,
    MAX_MESSAGE_LENGTH = 1000,
    MAX_STACK_LENGTH = 2000,

    Entries = {},
};

GL.ErrorLog = ErrorLog; ---@type ErrorLog

---@param value any
---@return boolean
local function isSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value) == true;
end

---@param text any
---@return boolean
local function mentionsGargul(text)
    return type(text) == "string"
        and not isSecret(text)
        and (strfind(text, "AddOns[/\\]Gargul") ~= nil or strfind(text, "'Gargul'", 1, true) ~= nil);
end

---@return nil
function ErrorLog:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    -- Errors caught before the DB was ready get merged into the saved list
    local Pending = self.Entries;
    self.Entries = GL.DB:get("ErrorLog.Entries") or {};
    GL.DB:set("ErrorLog.Entries", self.Entries);

    for _, Entry in ipairs(Pending) do
        self:store(Entry);
    end
end

--- Record an error if it came from (or passed through) Gargul
---@param message any
---@param stack? any
---@param force? boolean Skip the Gargul check
---@return nil
function ErrorLog:record(message, stack, force)
    if (isSecret(message)) then
        return;
    end

    message = tostring(message or "");
    if (type(stack) ~= "string" or isSecret(stack)) then
        stack = nil;
    end

    if (not force and not mentionsGargul(message) and not mentionsGargul(stack)) then
        return;
    end

    local now = GetServerTime();
    self:store({
        message = strsub(message, 1, self.MAX_MESSAGE_LENGTH),
        stack = stack and strsub(stack, 1, self.MAX_STACK_LENGTH) or nil,
        count = 1,
        firstSeen = now,
        lastSeen = now,
        version = GL.version,
    });
end

--- Add an entry, or bump the count of a matching one and move it to the end
---@param Entry table
---@return nil
function ErrorLog:store(Entry)
    for index, Existing in ipairs(self.Entries) do
        if (Existing.message == Entry.message) then
            table.remove(self.Entries, index);
            Existing.count = (Existing.count or 1) + (Entry.count or 1);
            Existing.lastSeen = Entry.lastSeen;
            Existing.version = Entry.version;
            Existing.stack = Entry.stack or Existing.stack;
            Entry = Existing;
            break;
        end
    end

    table.insert(self.Entries, Entry);

    while (#self.Entries > self.MAX_ENTRIES) do
        table.remove(self.Entries, 1);
    end
end

--- Our own entries plus Gargul errors caught by BugGrabber (it blocks other error handlers)
---@return table[]
function ErrorLog:recent()
    local Errors = {};
    local Seen = {};

    for _, Entry in ipairs(self.Entries) do
        table.insert(Errors, Entry);
        Seen[Entry.message] = true;
    end

    local BugGrabber = _G.BugGrabber;
    if (type(BugGrabber) ~= "table" or type(BugGrabber.GetDB) ~= "function") then
        return Errors;
    end

    local ok, BugGrabberErrors = pcall(BugGrabber.GetDB, BugGrabber);
    if (not ok or type(BugGrabberErrors) ~= "table") then
        return Errors;
    end

    local added = 0;
    for index = #BugGrabberErrors, 1, -1 do
        local Error = BugGrabberErrors[index];

        if (type(Error) == "table"
            and type(Error.message) == "string"
            and (mentionsGargul(Error.message) or mentionsGargul(Error.stack))
        ) then
            local message = strsub(Error.message, 1, self.MAX_MESSAGE_LENGTH);

            if (not Seen[message]) then
                Seen[message] = true;
                added = added + 1;

                table.insert(Errors, {
                    message = message,
                    stack = type(Error.stack) == "string" and strsub(Error.stack, 1, self.MAX_STACK_LENGTH) or nil,
                    count = Error.counter,
                    lastSeen = Error.time,
                    source = "BugGrabber",
                });

                if (added >= self.MAX_ENTRIES) then
                    break;
                end
            end
        end
    end

    return Errors;
end

GL:registerForInit(ErrorLog);

--[[ CAPTURE ERRORS AS EARLY AS POSSIBLE ]]

---@param message any
---@param stack? any
---@param force? boolean
---@return nil
local function safeRecord(message, stack, force)
    pcall(ErrorLog.record, ErrorLog, message, stack, force);
end

local EventFrame = CreateFrame("Frame");
EventFrame:RegisterEvent("ADDON_ACTION_BLOCKED");
EventFrame:RegisterEvent("ADDON_ACTION_FORBIDDEN");

-- Newer clients report errors through SCRIPT_ERROR instead of the error handler
if (C_ScriptErrors) then
    EventFrame:RegisterEvent("SCRIPT_ERROR");
else
    -- A no-op when BugGrabber is loaded, recent() reads its list instead
    local previousHandler = geterrorhandler();
    seterrorhandler(function (message, ...)
        safeRecord(message, debugstack(2));

        if (previousHandler) then
            return previousHandler(message, ...);
        end
    end);
end

EventFrame:SetScript("OnEvent", function (_, event, ...)
    if (event == "SCRIPT_ERROR") then
        local _, errorText, stack = ...;
        safeRecord(errorText, stack);

        return;
    end

    local addonName, functionName = ...;
    if (addonName ~= GL.name) then
        return;
    end

    safeRecord(("%s: Gargul tried to call the protected function '%s'"):format(event, tostring(functionName)), nil, true);
end);
