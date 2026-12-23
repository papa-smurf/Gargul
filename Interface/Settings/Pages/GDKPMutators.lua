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
    The editor keeps its own ordered lines and writes all of them on every valid change.
]]

---@class SettingsWindowMutators
local Mutators = {
    Lines = {},
};
SettingsWindow.Mutators = Mutators;

---@param text string|nil
---@return boolean
local function validNumber(text)
    text = strtrim(text or "");

    return text == "" or tonumber(text) ~= nil;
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

--- Write every complete line, lines with a missing name or a bad number are skipped
---
---@return nil
function Mutators:save()
    local Stored = {};

    for _, Line in ipairs(self.Lines) do
        local name = strtrim(Line.Name:getText() or "");
        local percentage, flat = strtrim(Line.Percentage:getText() or ""), strtrim(Line.Flat:getText() or "");

        if (name ~= "" and not Stored[name] and validNumber(percentage) and validNumber(flat)) then
            Stored[name] = {
                name = name,
                percentage = percentage,
                flat = flat,
                autoApplyTo = self:joinRoles(Line.Roles),
            };
        end
    end

    -- Refilling the lines while typing would move the cursor
    self.saving = true;
    Settings:set("GDKP.Mutators", Stored);
    self.saving = false;
end

---@param Line table
---@return nil
function Mutators:refreshRolesButton(Line)
    local text = self:joinRoles(Line.Roles):gsub(",", ", ");

    Line.RolesButton:text(text ~= "" and text or L["Nobody"]);
end

---@param Line table
---@return table
function Mutators:rolesMenu(Line)
    if (Line.Menu) then
        return Line.Menu;
    end

    local Menu = UI.Menu();
    Line.Menu = Menu;
    Menu:label(L["Apply to"]);

    for _, role in ipairs(GL.GDKP.Pot.ValidAutoApplyPlaceholders) do
        Menu:check(role, function ()
            return Line.Roles[role] and true or false;
        end, function (checked)
            Line.Roles[role] = checked or nil;
            self:refreshRolesButton(Line);
            self:save();
        end);
    end

    return Menu;
end

---@param index number
---@return table
function Mutators:line(index)
    local Line = self.Pool[index];

    if (Line) then
        return Line;
    end

    local Style = UI:theme().Settings;
    Line = UI.Row(self.LineStack):gap("sm");

    Line.Name = UI.Input(Line):width(Style.numberWidth + Style.numberWidth / 2):placeholder(L["Name"]);
    Line.Name:onChange(function (Input, text)
        if (text:find(".", 1, true)) then
            Input:text((text:gsub("%.", "")));
            GL:warning(L["Mutator names can not contains dots (.)"]);
        end

        self:save();
    end);

    Line.Percentage = UI.Input(Line):width(Style.numberWidth):placeholder("%");
    Line.Flat = UI.Input(Line):width(Style.numberWidth):placeholder(L["Gold"]);

    for _, Input in ipairs({ Line.Percentage, Line.Flat, }) do
        Input:onChange(function ()
            self:save();
        end);
    end

    Line.RolesButton = UI.Button(Line):grow():onClick(function ()
        self:rolesMenu(Line):toggle(Line.RolesButton);
    end);

    UI.Button(Line):glyph("close"):variant("ghost"):tooltip(L["Remove"]):onClick(function ()
        table.remove(self.Lines, Line.index);
        self:save();
        self:refresh();
    end);

    self.Pool[index] = Line;

    return Line;
end

--- Show the stored mutators again (sorted by name), plus the lines that are still being filled in
---
---@return nil
function Mutators:refresh()
    if (not self.Box or self.saving) then
        return;
    end

    local Data = {};
    local Names = {};

    for name, Mutator in pairs(Settings:get("GDKP.Mutators") or {}) do
        if (type(Mutator) == "table") then
            table.insert(Names, name);
            Data[name] = Mutator;
        end
    end
    table.sort(Names);

    local Entries = {};
    for _, name in ipairs(Names) do
        local Mutator = Data[name];
        table.insert(Entries, {
            name = name,
            percentage = Mutator.percentage,
            flat = Mutator.flat,
            Roles = self:roles(Mutator.autoApplyTo),
        });
    end

    -- Unsaved lines (no name yet) stay at the bottom
    for _, Line in ipairs(self.Lines) do
        if (strtrim(Line.Name:getText() or "") == "") then
            table.insert(Entries, {
                name = "",
                percentage = Line.Percentage:getText(),
                flat = Line.Flat:getText(),
                Roles = Line.Roles,
            });
        end
    end

    self:fill(Entries);
end

---@param Entries table
---@return nil
function Mutators:fill(Entries)
    self.Lines = {};

    for index, Entry in ipairs(Entries) do
        local Line = self:line(index);
        Line.index = index;
        Line.Roles = {};

        for role in pairs(Entry.Roles or {}) do
            Line.Roles[role] = true;
        end

        Line.Name:text(Entry.name);
        Line.Percentage:text(Entry.percentage or "");
        Line.Flat:text(Entry.flat or "");
        self:refreshRolesButton(Line);
        Line:shown(true);

        self.Lines[index] = Line;
    end

    for index = #Entries + 1, #self.Pool do
        self.Pool[index]:shown(false);
    end

    self.Header:shown(#Entries > 0);
end

---@param Parent table
---@return table
function Mutators:build(Parent)
    local Style = UI:theme().Settings;
    local Box = UI.Stack(Parent):gap("xs");
    self.Box = Box;
    self.Pool = {};

    local Header = UI.Row(Box):gap("sm");
    self.Header = Header;
    UI.Text(Header):text(L["Name"]):size("sm"):color("muted"):width(Style.numberWidth + Style.numberWidth / 2);
    UI.Text(Header):text(L["Percentage"]):size("sm"):color("muted"):width(Style.numberWidth);
    UI.Text(Header):text(L["Flat gold"]):size("sm"):color("muted"):width(Style.numberWidth);
    UI.Text(Header):text(L["Apply to"]):size("sm"):color("muted");
    UI.Help(Header):tooltip(L["Raiders who get this mutator automatically"]);

    self.LineStack = UI.Stack(Box):gap("xs");

    local Footer = UI.Row(Box):gap("sm");
    UI.Button(Footer):text(L["Add mutator"]):onClick(function ()
        local Entries = {};

        for _, Line in ipairs(self.Lines) do
            table.insert(Entries, {
                name = Line.Name:getText(),
                percentage = Line.Percentage:getText(),
                flat = Line.Flat:getText(),
                Roles = Line.Roles,
            });
        end

        table.insert(Entries, { name = "", Roles = {}, });
        self:fill(Entries);
        self.Lines[#self.Lines].Name:focus();
    end);

    return Box;
end
