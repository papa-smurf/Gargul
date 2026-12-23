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
    The editor keeps its own ordered lines and writes all of them on every change. Line.Saved is what's stored for
    a line, whatever isn't valid (yet) keeps its value from there.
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

---@param name string
---@param Line table
---@return boolean Whether another line has this name
function Mutators:nameTaken(name, Line)
    for _, Other in ipairs(self.Lines) do
        if (Other ~= Line and Other.Saved and Other.Saved.name == name) then
            return true;
        end
    end

    return false;
end

--- Mark what's wrong on a line
---
---@param Line table
---@return table Valid The valid values, a missing one isn't valid
function Mutators:validate(Line)
    local name = strtrim(Line.Name:getText());
    local percentage, flat = strtrim(Line.Percentage:getText()), strtrim(Line.Flat:getText());
    local Valid = {
        name = name ~= "" and not self:nameTaken(name, Line) and name or nil,
        percentage = validNumber(percentage) and percentage or nil,
        flat = validNumber(flat) and flat or nil,
    };

    -- A new line starts without a name, that's not wrong yet
    Line.Name:invalid(not Valid.name and (name ~= "" or Line.Saved ~= nil));
    Line.Percentage:invalid(not Valid.percentage);
    Line.Flat:invalid(not Valid.flat);

    return Valid;
end

--- Take over the valid values of a line, the others stay as they were
---
---@param Line table
---@return nil
function Mutators:commit(Line)
    local Valid = self:validate(Line);
    local Saved = Line.Saved or {};
    local name = Valid.name or Saved.name;

    if (not name) then
        return;
    end

    Line.Saved = {
        name = name,
        percentage = Valid.percentage or Saved.percentage or "",
        flat = Valid.flat or Saved.flat or "",
        autoApplyTo = self:joinRoles(Line.Roles),
    };
end

--- Store every line that has a name
---
---@param Edited? table The line that changed
---@return nil
function Mutators:save(Edited)
    local Stored = {};

    -- First, so the name it gives up is free for the other lines
    if (Edited) then
        self:commit(Edited);
    end

    for _, Line in ipairs(self.Lines) do
        if (Line ~= Edited) then
            self:commit(Line);
        end
    end

    for _, Line in ipairs(self.Lines) do
        if (Line.Saved) then
            Stored[Line.Saved.name] = Line.Saved;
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
            self:save(Line);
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

        self:save(Line);
    end);

    Line.Percentage = UI.Input(Line):width(Style.numberWidth):placeholder("%");
    Line.Flat = UI.Input(Line):width(Style.numberWidth):placeholder(L["Gold"]);

    for _, Input in ipairs({ Line.Percentage, Line.Flat, }) do
        Input:onChange(function ()
            self:save(Line);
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

    local Stored = Settings:get("GDKP.Mutators") or {};
    local Names = {};
    local Entries = {};

    for name, Mutator in pairs(Stored) do
        if (type(Mutator) == "table") then
            table.insert(Names, name);
        end
    end
    table.sort(Names);

    for _, name in ipairs(Names) do
        local Mutator = Stored[name];
        local Saved = {
            name = name,
            percentage = tostring(Mutator.percentage or ""),
            flat = tostring(Mutator.flat or ""),
            autoApplyTo = Mutator.autoApplyTo,
        };

        table.insert(Entries, {
            name = Saved.name,
            percentage = Saved.percentage,
            flat = Saved.flat,
            Roles = self:roles(Saved.autoApplyTo),
            Saved = Saved,
        });
    end

    -- Unsaved lines stay at the bottom
    for _, Line in ipairs(self.Lines) do
        if (not Line.Saved) then
            table.insert(Entries, {
                name = Line.Name:getText(),
                percentage = Line.Percentage:getText(),
                flat = Line.Flat:getText(),
                Roles = Line.Roles,
            });
        end
    end

    self:fill(Entries);
end

---@param index number
---@param Entry table { name, percentage, flat, Roles, Saved, }
---@return table
function Mutators:fillLine(index, Entry)
    local Line = self:line(index);
    Line.index = index;
    Line.Saved = Entry.Saved;
    Line.Roles = {};

    for role in pairs(Entry.Roles or {}) do
        Line.Roles[role] = true;
    end

    Line.Name:text(Entry.name);
    Line.Percentage:text(Entry.percentage);
    Line.Flat:text(Entry.flat);
    self:refreshRolesButton(Line);
    Line:shown(true);

    self.Lines[index] = Line;
    self.Header:shown(true);

    return Line;
end

---@param Entries table
---@return nil
function Mutators:fill(Entries)
    self.Lines = {};

    for index, Entry in ipairs(Entries) do
        self:fillLine(index, Entry);
    end

    for _, Line in ipairs(self.Lines) do
        self:validate(Line);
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
        local Line = self:fillLine(#self.Lines + 1, { name = "", });

        self:validate(Line);
        Line.Name:focus();
    end);

    return Box;
end
