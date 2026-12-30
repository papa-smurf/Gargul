---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--- What every theme builds on, it defines every style
local BASE_THEME = "Obsidian";

--- What players get until they pick one
UI.defaultTheme = "Blizzard";

--- Token groups that hold colors, these get parsed from hex when a theme is activated
local COLOR_GROUPS = { "color", "class", "quality", "roll", };

---@type table<string, table>
local Themes = {};

--- Stylesheets by theme name and density ("" without one)
---@type table<string, table<string, table>>
local ResolvedThemes = {};

--- What a definition holds besides tokens
local NO_TOKENS = { components = true, densities = true, extends = true, };

--- Parse "RRGGBB" (with an optional alpha) into { r, g, b, a }
---
---@param hex string
---@param alpha? number
---@return table
function UI:rgba(hex, alpha)
    return {
        (tonumber(strsub(hex, 1, 2), 16) or 255) / 255,
        (tonumber(strsub(hex, 3, 4), 16) or 255) / 255,
        (tonumber(strsub(hex, 5, 6), 16) or 255) / 255,
        alpha == nil and 1 or alpha,
    };
end

--- Parse a saved or shared color, nil when it isn't "RRGGBB"
---
---@param value any
---@return table|nil
function UI:savedColor(value)
    if (type(value) == "string" and strmatch(value, "^%x%x%x%x%x%x$")) then
        return self:rgba(value);
    end
end

--- The same color with a different alpha
---
---@param Color table
---@param alpha number
---@return table
function UI:fade(Color, alpha)
    return { Color[1], Color[2], Color[3], alpha, };
end

--- Color as a "FFRRGGBB" string for |c escape codes
---
---@param Color table
---@return string
function UI:hex(Color)
    return ("FF%02X%02X%02X"):format(Color[1] * 255, Color[2] * 255, Color[3] * 255);
end

---@param value any
---@return any
local function parseColor(value)
    if (type(value) == "string") then
        return UI:rgba(value);
    end

    if (type(value) == "table" and type(value[1]) == "string") then
        return UI:rgba(value[1], value[2]);
    end

    return value;
end

--- Deep merge Source into Target. Lists (colors, insets) are replaced as a whole.
---
---@param Target table
---@param Source table
---@return table
local function merge(Target, Source)
    for key, value in pairs(Source) do
        if (type(value) == "table" and value[1] == nil and type(Target[key]) == "table") then
            merge(Target[key], value);
        elseif (type(value) == "table" and value[1] == nil) then
            Target[key] = merge({}, value);
        else
            Target[key] = value;
        end
    end

    return Target;
end

--- Register a theme. It only has to define what differs from its parent: `extends = "Name"` or Obsidian.
--- `components` is a function that receives the resolved tokens and returns the component styles.
--- `densities = { dense = { ... }, }` holds partial themes for windows that ask for one (see UI.Window).
--- Registering a name again replaces it, nil removes it.
---
---@param name string
---@param Definition? table
---@return nil
function UI:registerTheme(name, Definition)
    Themes[name] = Definition;
    ResolvedThemes[name] = nil;
end

---@return string[]
function UI:themes()
    local Names = {};

    for name in pairs(Themes) do
        table.insert(Names, name);
    end

    table.sort(Names);

    return Names;
end

--- Flatten a theme and its parents into one stylesheet, a density goes on top of all of them
---
---@param name string
---@param density? string
---@return table
local function resolve(name, density)
    local Chain = {};
    local Seen = {};

    -- Every chain ends with the base theme, so a theme that misses a newer style falls back instead of erroring
    while (name and Themes[name] and not Seen[name]) do
        Seen[name] = true;
        table.insert(Chain, 1, Themes[name]);
        name = Themes[name].extends or (name ~= BASE_THEME and BASE_THEME or nil);
    end

    for i = 1, density and #Chain or 0 do
        local Density = Chain[i].densities and Chain[i].densities[density];

        if (Density) then
            table.insert(Chain, Density);
        end
    end

    local Resolved = {};
    for _, Definition in ipairs(Chain) do
        for key, value in pairs(Definition) do
            if (not NO_TOKENS[key]) then
                merge(Resolved, { [key] = value, });
            end
        end
    end

    for _, group in ipairs(COLOR_GROUPS) do
        for key, value in pairs(Resolved[group] or {}) do
            Resolved[group][key] = parseColor(value);
        end
    end

    for _, Definition in ipairs(Chain) do
        if (type(Definition.components) == "function") then
            merge(Resolved, Definition.components(Resolved));
        end
    end

    return Resolved;
end

--- The stylesheet of any registered theme (unknown names fall back to the default), active or not
---
---@param name? string
---@param density? string
---@return table
function UI:resolvedTheme(name, density)
    if (not name or not Themes[name]) then
        name = self.defaultTheme;
    end

    density = density or "";
    ResolvedThemes[name] = ResolvedThemes[name] or {};

    local Resolved = ResolvedThemes[name];
    if (not Resolved[density]) then
        Resolved[density] = resolve(name, density ~= "" and density or nil);
        Resolved[density].name = name;
    end

    return Resolved[density];
end

--- Run fn while UI:theme() returns another stylesheet, e.g. the one of a widget (Widget:theme)
---
---@param Theme table
---@param fn function
---@return any, any
function UI:withTheme(Theme, fn, ...)
    if (self.Theme == Theme) then
        return fn(...);
    end

    local Previous = self:theme();
    self.Theme = Theme;

    local ok, first, second = pcall(fn, ...);
    self.Theme = Previous;

    if (not ok) then
        error(first, 0);
    end

    return first, second;
end

--- Switch to a theme (unknown names fall back to the default) and restyle every live widget
---
---@param name? string
---@param persist? boolean Save the choice in the settings
---@return nil
function UI:activateTheme(name, persist)
    if (not name or not Themes[name]) then
        name = self.defaultTheme;
    end

    self.Theme = self:resolvedTheme(name);
    self.themeName = name;

    if (persist) then
        GL.Settings:set("UI.theme", name);
    end

    -- A copy: restyling a list can create rows, adding keys while looping over them isn't allowed
    local Widgets = {};
    for Widget in pairs(self.Widgets) do
        table.insert(Widgets, Widget);
    end

    for _, Widget in ipairs(Widgets) do
        Widget:restyle();
    end

    for _, Widget in ipairs(Widgets) do
        if (Widget.isContainer) then
            Widget:invalidate();
        end
    end

    -- Everything has its new look by now, the windows only have to redo what they colored themselves
    for _, Widget in ipairs(Widgets) do
        if (Widget.handleThemeChange) then
            Widget:handleThemeChange();
        end
    end

    self:flush();
end

--- The active stylesheet, activating the theme from the settings on first use
---
---@return table
function UI:theme()
    if (not self.Theme) then
        self:activateTheme(GL.Settings and GL.Settings:get("UI.theme") or self.defaultTheme);
    end

    return self.Theme;
end
