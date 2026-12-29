---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

GL.Interface.SettingsWindow = GL.Interface.SettingsWindow or {};

---@type SettingsWindow
local SettingsWindow = GL.Interface.SettingsWindow;

--[[ DEFAULT MUTATORS

    GDKP.Mutators holds { [name] = { name, percentage, flat, autoApplyTo, }, } with percentage and flat as
    strings and autoApplyTo as comma separated keywords from GL.GDKP.Pot.ValidAutoApplyPlaceholders. It can hold
    player names and other words too: those are kept as they are and become options in the dropdown.
]]

---@class SettingsWindowMutators
local Mutators = {};
SettingsWindow.Mutators = Mutators;

---@param text string
---@return string|nil
local function optionalNumber(text)
    return (text == "" or tonumber(text)) and text or nil;
end

---@param autoApplyTo string|nil
---@return table Set of keywords and player names
function Mutators:roles(autoApplyTo)
    local Roles = {};

    -- Only commas separate them, names on Forever contain a space
    for word in tostring(autoApplyTo or ""):gmatch("[^,]+") do
        word = strtrim(word);

        if (GL:inTable(GL.GDKP.Pot.ValidAutoApplyPlaceholders, word)) then
            word = string.upper(word);
        end

        if (word ~= "") then
            Roles[word] = true;
        end
    end

    return Roles;
end

---@param Roles table Set of keywords and player names
---@return string In the order of ValidAutoApplyPlaceholders, then everything else
function Mutators:joinRoles(Roles)
    local List, Others = {}, {};

    for _, role in ipairs(GL.GDKP.Pot.ValidAutoApplyPlaceholders) do
        if (Roles[role]) then
            table.insert(List, role);
        end
    end

    for word, picked in pairs(Roles) do
        if (picked and not GL:inTable(GL.GDKP.Pot.ValidAutoApplyPlaceholders, word)) then
            table.insert(Others, word);
        end
    end

    table.sort(Others);
    for _, word in ipairs(Others) do
        table.insert(List, word);
    end

    return table.concat(List, ",");
end

--- Player names and other words the dropdown doesn't know become options too, so they show and can be unticked
---
---@param Entries table[]
---@return nil
function Mutators:addRoleOptions(Entries)
    local Known, New = GL:tableFlip(GL:tableColumn(self.RoleOptions, "value")), {};

    for _, Entry in ipairs(Entries) do
        for word in pairs(Entry.Roles) do
            if (not Known[word]) then
                Known[word] = true;
                table.insert(New, word);
            end
        end
    end

    table.sort(New);
    for _, word in ipairs(New) do
        table.insert(self.RoleOptions, { value = word, text = word, });
    end
end

---@return table[] Sorted by name
function Mutators:entries()
    local Entries = {};

    for name, Mutator in pairs(Settings:get("GDKP.Mutators") or {}) do
        if (type(Mutator) == "table") then
            table.insert(Entries, {
                name = name,
                percentage = tostring(Mutator.percentage or ""),
                flat = tostring(Mutator.flat or ""),
                Roles = self:roles(Mutator.autoApplyTo),
            });
        end
    end

    table.sort(Entries, function (a, b)
        return a.name < b.name;
    end);

    return Entries;
end

---@param Entries table[]
---@return nil
function Mutators:store(Entries)
    local Stored = {};

    for _, Entry in ipairs(Entries) do
        Stored[Entry.name] = {
            name = Entry.name,
            percentage = Entry.percentage,
            flat = Entry.flat,
            autoApplyTo = self:joinRoles(Entry.Roles),
        };
    end

    Settings:set("GDKP.Mutators", Stored);
end

---@return nil
function Mutators:refresh()
    if (self.Table) then
        local Entries = self:entries();

        self:addRoleOptions(Entries);
        self.Table:items(Entries);
    end
end

---@param Parent table
---@return table
function Mutators:build(Parent)
    local width = UI:theme().Settings.numberWidth;
    self.RoleOptions = {};

    for _, role in ipairs(GL.GDKP.Pot.ValidAutoApplyPlaceholders) do
        table.insert(self.RoleOptions, { value = role, text = role, });
    end

    self.Table = UI.EditTable(Parent)
        :columns({
            {
                key = "name",
                text = L["Name"],
                placeholder = L["Name"],
                width = width + width / 2,
                unique = true,
                parse = function (text)
                    return text ~= "" and text or nil;
                end,
                clean = function (text)
                    if (text:find(".", 1, true)) then
                        GL:warning(L["Mutator names can not contains dots (.)"]);
                    end

                    return (text:gsub("%.", ""));
                end,
            },
            { key = "percentage", text = L["Percentage"], placeholder = "%", width = width, parse = optionalNumber, },
            { key = "flat", text = L["Flat gold"], placeholder = L["Gold"], width = width, parse = optionalNumber, },
            {
                key = "Roles",
                type = "select",
                text = L["Apply to"],
                help = L["Raiders who get this mutator automatically"],
                grow = true,
                multiple = true,
                emptyText = L["Nobody"],
                options = self.RoleOptions,
            },
        })
        :addText(L["Add mutator"])
        :onChange(function (_, Entries)
            self:store(Entries);
        end);

    return self.Table;
end
