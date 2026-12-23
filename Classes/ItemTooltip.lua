---@type GL
local _, GL = ...;

local L = Gargul_L;

--- Everything Gargul adds to item tooltips. Features register a provider and describe
--- their data, this file owns how it looks. See .agents/rules/item-tooltips.mdc
---@class ItemTooltip
local ItemTooltip = {
    Providers = {},
    Cache = {},
};

GL.ItemTooltip = ItemTooltip; ---@type ItemTooltip

-- The game redraws the same tooltip many times a second
local CACHE_IN_SECONDS = .4;

--[[ NAMES ]]

local GuildRoster, GuildClasses;

--- A guild member's class, nil when they're not in ours
---
---@param name string
---@return string|nil
local function guildClass(name)
    local Roster = GL.User:guildMembers();

    if (Roster ~= GuildRoster) then
        GuildRoster, GuildClasses = Roster, {};

        for _, Member in ipairs(Roster) do
            GuildClasses[Member.fqn] = Member.classFile;
            GuildClasses[strlower(Member.name)] = Member.classFile;
        end
    end

    return GuildClasses[GL:playerNameKey(name)];
end

--- Everything we know about a player's class: group and units, soft-reserves, then the guild
---
---@param name string
---@return string|nil
function ItemTooltip:classOf(name)
    local class = GL.Player:classByName(name, 0);

    if (type(class) == "string") then
        return class;
    end

    local SoftResClasses = GL.SoftRes.MaterializedData.ClassByPlayerName or {};
    local key = GL:playerNameKey(name);
    local withoutRealm, realm = GL:stripRealm(key);

    -- Softres names on our own realm usually come without it
    return SoftResClasses[key]
        or (realm and GL:iEquals(realm, GL.User.realm) and SoftResClasses[withoutRealm])
        or guildClass(name);
end

--- A class colored player name, every name on a tooltip goes through here
---
---@param name string
---@param class? string When the caller knows better
---@param display? string Shown instead of the formatted name
---@return string
function ItemTooltip:playerName(name, class, display)
    return ("|c00%s%s|r"):format(
        GL:classHexColor(type(class) == "string" and class or self:classOf(name), GL.Data.Constants.disabledTextColor),
        display or GL:formatPlayerName(name)
    );
end

--- The class a phrase names: "Paladin", "Death Knight" or "Holy Paladin"
---
---@param phrase string
---@return string|nil color
local function classColorIn(phrase)
    local lower = strlower(phrase);
    local Colors = GL.Data.Constants.ClassHexColors;

    -- classHexColor always falls back to a color, so look these up ourselves
    return Colors[lower]
        or Colors[lower:match("(%S+%s+%S+)$") or ""]
        or Colors[lower:match("(%S+)$") or ""];
end

--- Color the classes and players in free text like "Aldric, Holy Paladin > Rogue"
---
---@param text string
---@return string
function ItemTooltip:colorNames(text)
    text = tostring(text);

    -- Leave text that brings its own colors or links alone
    if (strfind(text, "|", 1, true)) then
        return text;
    end

    return (text:gsub("[^,>=/&]+", function (part)
        local before, phrase, after = part:match("^(%s*)(.-)(%s*)$");

        if (phrase == "") then
            return part;
        end

        local color = classColorIn(phrase);
        if (not color) then
            local class = self:classOf(phrase);
            color = class and GL.Data.Constants.ClassHexColors[class];
        end

        return color and ("%s|c00%s%s|r%s"):format(before, color, phrase, after) or part;
    end));
end

--[[ SECTION ]]

---@class ItemTooltipSection
local Section = {};
Section.__index = Section;

--- A label with its value on the right
---
---@param label string|number
---@param value? string|number
---@param Options? { labelStyle: string, valueStyle: string, indent: number } Styles are keys of Theme.ItemTooltip
---@return nil
function Section:row(label, value, Options)
    Options = Options or {};

    table.insert(self.Rows, {
        left = tostring(label),
        right = value ~= nil and value ~= "" and tostring(value) or nil,
        leftStyle = Options.labelStyle or "label",
        rightStyle = Options.valueStyle or "value",
        indent = Options.indent or 1,
    });
end

--- A class colored player name with their value on the right. Counts towards the section's limit
---
---@param name string
---@param value? string|number
---@param Options? { class: string, suffix: string, valueStyle: string }
---@return boolean added False when the section is full
function Section:player(name, value, Options)
    Options = Options or {};

    if (self.limit and self.players >= self.limit) then
        self.overflow = self.overflow + 1;
        return false;
    end

    self.players = self.players + 1;

    self:row(ItemTooltip:playerName(name, Options.class), value, { labelStyle = "value", valueStyle = Options.valueStyle, });
    self.Rows[#self.Rows].suffix = Options.suffix;

    return true;
end

--- Extra info below the row above it
---
---@param text string
---@param style? string
---@return nil
function Section:detail(text, style)
    self:row(text, nil, { labelStyle = style or "dim", indent = 2, });
end

--- A sentence, wraps when it's long
---
---@param text string
---@param style? string
---@return nil
function Section:text(text, style)
    self:row(text, nil, { labelStyle = style or "value", });
    self.Rows[#self.Rows].wrap = true;
end

--[[ BUILDING ]]

--- Add information to item tooltips
---
---@param identifier string
---@param order number Lower comes first
---@param provider fun(Tooltip: table, itemLink: string) Call Tooltip:section() for anything worth showing
---@return nil
function ItemTooltip:register(identifier, order, provider)
    table.insert(self.Providers, { identifier = identifier, order = order, provider = provider, });

    table.sort(self.Providers, function (a, b)
        return a.order < b.order;
    end);
end

--- Ask every provider what it knows about an item
---
---@param itemLink string
---@return table Sections
function ItemTooltip:build(itemLink)
    local Sections = {};
    local Tooltip = {};

    ---@param title string
    ---@param Options? { detail: string, style: string, limit: number, keepEmpty: boolean } The detail sits to the right of the title, sections without rows are left out unless kept
    ---@return ItemTooltipSection
    function Tooltip:section(title, Options)
        Options = Options or {};

        local Instance = setmetatable({
            title = title,
            aside = Options.detail,
            style = Options.style or "title",
            limit = tonumber(Options.limit),
            keepEmpty = Options.keepEmpty,
            players = 0,
            overflow = 0,
            Rows = {},
        }, Section);

        table.insert(Sections, Instance);

        return Instance;
    end

    for _, Entry in ipairs(self.Providers) do
        Entry.provider(Tooltip, itemLink);
    end

    return Sections;
end

--[[ RENDERING ]]

---@param Tooltip table A GameTooltip
---@param Sections table
---@return nil
function ItemTooltip:render(Tooltip, Sections)
    local UI = GL.UI; ---@type UI
    local Style = UI:theme().ItemTooltip;
    local added = false;

    for _, Entry in ipairs(Sections) do
        if (#Entry.Rows > 0 or Entry.keepEmpty) then
            added = true;
            Tooltip:AddLine(" ");

            local r, g, b = unpack(Style[Entry.style]);
            if (Entry.aside) then
                local dimR, dimG, dimB = unpack(Style.dim);
                Tooltip:AddDoubleLine(Entry.title, Entry.aside, r, g, b, dimR, dimG, dimB);
            else
                Tooltip:AddLine(Entry.title, r, g, b);
            end

            for _, Row in ipairs(Entry.Rows) do
                local left = Style.indent:rep(Row.indent) .. Row.left;
                if (Row.suffix) then
                    left = ("%s |c%s%s|r"):format(left, UI:hex(Style.dim), Row.suffix);
                end

                local leftR, leftG, leftB = unpack(Style[Row.leftStyle]);
                if (Row.right) then
                    local rightR, rightG, rightB = unpack(Style[Row.rightStyle]);
                    Tooltip:AddDoubleLine(left, Row.right, leftR, leftG, leftB, rightR, rightG, rightB);
                else
                    Tooltip:AddLine(left, leftR, leftG, leftB, Row.wrap);
                end
            end

            if (Entry.overflow > 0) then
                local dimR, dimG, dimB = unpack(Style.dim);
                Tooltip:AddLine(Style.indent .. (L["... and %d more"]):format(Entry.overflow), dimR, dimG, dimB);
            end
        end
    end

    if (added) then
        Tooltip:AddLine(" ");
    end
end

---@param Tooltip table A GameTooltip
---@param itemLink string
---@return nil
function ItemTooltip:append(Tooltip, itemLink)
    local Cache = self.Cache;
    local now = GetTime();

    if (Cache.itemLink ~= itemLink or Cache.time < now - CACHE_IN_SECONDS) then
        Cache.Sections = self:build(itemLink);
    end

    Cache.itemLink = itemLink;
    Cache.time = now;

    self:render(Tooltip, Cache.Sections);
end
