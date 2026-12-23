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
    strings and autoApplyTo as comma separated keywords from GL.GDKP.Pot.ValidAutoApplyPlaceholders.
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
---@return table Set of keywords
function Mutators:roles(autoApplyTo)
    local Roles = {};

    for role in tostring(autoApplyTo or ""):gmatch("[^,%s]+") do
        Roles[string.upper(role)] = true;
    end

    return Roles;
end

---@param Roles table Set of keywords
---@return string In the order of ValidAutoApplyPlaceholders
function Mutators:joinRoles(Roles)
    local List = {};

    for _, role in ipairs(GL.GDKP.Pot.ValidAutoApplyPlaceholders) do
        if (Roles[role]) then
            table.insert(List, role);
        end
    end

    return table.concat(List, ",");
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
        self.Table:items(self:entries());
    end
end

---@param Parent table
---@return table
function Mutators:build(Parent)
    local width = UI:theme().Settings.numberWidth;
    local Roles = {};

    for _, role in ipairs(GL.GDKP.Pot.ValidAutoApplyPlaceholders) do
        table.insert(Roles, { value = role, text = role, });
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
                options = Roles,
            },
        })
        :addText(L["Add mutator"])
        :onChange(function (_, Entries)
            self:store(Entries);
        end);

    return self.Table;
end
