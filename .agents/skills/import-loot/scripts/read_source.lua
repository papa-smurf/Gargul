-- Runs an add-on's loot data file in a sandbox and prints it as JSON.
-- Usage: lua5.1 read_source.lua <reader> <file> [options...]
--   lootreserve <Data.lua> <seasonID> <isForever 0|1> <expansion> <phase>
--   gargulsrforever <ForeverLoot.lua>
--   gargul <Data/Loot/X.lua> <flag>  (reads a file this skill generated)

local reader, file = arg[1], arg[2];

local function encode(value, out)
    local kind = type(value);

    if (kind == "nil") then
        out[#out + 1] = "null";
    elseif (kind == "boolean" or kind == "number") then
        out[#out + 1] = tostring(value);
    elseif (kind == "string") then
        out[#out + 1] = '"' .. value:gsub('[%c"\\]', function (c)
            return ("\\u%04x"):format(c:byte());
        end) .. '"';
    elseif (kind == "table") then
        if (#value > 0 or next(value) == nil) then
            out[#out + 1] = "[";
            for i, item in ipairs(value) do
                if (i > 1) then out[#out + 1] = ","; end
                encode(item, out);
            end
            out[#out + 1] = "]";
        else
            out[#out + 1] = "{";
            local first = true;
            for key, item in pairs(value) do
                if (type(item) ~= "function") then
                    if (not first) then out[#out + 1] = ","; end
                    first = false;
                    encode(tostring(key), out);
                    out[#out + 1] = ":";
                    encode(item, out);
                end
            end
            out[#out + 1] = "}";
        end
    else
        out[#out + 1] = "null";
    end
end

local function readFile(path)
    local handle = assert(io.open(path, "rb"));
    local source = handle:read("*a");
    handle:close();

    return source;
end

-- Only plain Lua, no file or system access for the add-on's code.
local function sandbox(extra)
    local env = {
        assert = assert, error = error, ipairs = ipairs, next = next, pairs = pairs,
        pcall = pcall, select = select, tonumber = tonumber, tostring = tostring,
        type = type, unpack = unpack, setmetatable = setmetatable, getmetatable = getmetatable,
        rawget = rawget, rawset = rawset,
        math = math, string = string, table = table,
        tinsert = table.insert, tremove = table.remove, strlower = string.lower,
        strupper = string.upper, strsub = string.sub, strfind = string.find,
        format = string.format, wipe = function (t) for k in pairs(t) do t[k] = nil; end return t; end,
    };

    for key, value in pairs(extra or {}) do
        env[key] = value;
    end

    -- Game functions it calls after building the loot tables (player class, faction) answer nil.
    return setmetatable(env, {
        __index = function (_, key)
            if (type(key) == "string" and key:match("^Unit")) then
                return function () return nil; end;
            end
        end,
    });
end

local function run(source, env, ...)
    local chunk = assert(loadstring(source, "=" .. file));
    setfenv(chunk, env);

    return chunk(...);
end

local result;

if (reader == "lootreserve") then
    local seasonID, isForever, expansion, phase = tonumber(arg[3]), arg[4] == "1", tonumber(arg[5]), arg[6];
    local Colors = setmetatable({}, { __index = function () return "FFFFFF"; end, });
    local LootReserve = {
        SeasonID = seasonID,
        Constants = { Colors = Colors, },
    };

    function LootReserve:IsForever() return isForever; end
    function LootReserve:GetCurrentExpansion() return expansion; end
    function LootReserve:Deepcopy(Table)
        local Copy = {};
        for key, value in pairs(Table) do
            Copy[key] = type(value) == "table" and self:Deepcopy(value) or value;
        end

        return Copy;
    end

    -- Every phase constant gets the phase this run is for.
    local source = readFile(file):gsub("(local [%u_]+_PHASE%s*=%s*)[%d%.]+;", "%1" .. phase .. ";");

    run(source, sandbox({
        LootReserve = LootReserve,
        Enum = { SeasonID = { SeasonOfDiscovery = 2, Fresh = 11, FreshHardcore = 12, }, },
        UnitFactionGroup = function () return "Alliance"; end,
    }));

    local Hidden = {};
    for itemID, Conditions in pairs(LootReserve.Data.ItemConditions or {}) do
        if (type(Conditions) == "table" and Conditions.Hidden) then
            Hidden[#Hidden + 1] = itemID;
        end
    end
    table.sort(Hidden);

    local Categories = {};
    result = { categories = Categories, hidden = Hidden, };
    for key, Category in pairs(LootReserve.Data.Categories) do
        if (type(key) == "number" and key > 0 and Category and Category.Children) then
            local Children = {};

            for _, Child in ipairs(Category.Children) do
                local Loot = {};

                for _, itemID in ipairs(Child.Loot or {}) do
                    if (type(itemID) == "number" and itemID > 0) then
                        Loot[#Loot + 1] = itemID;
                    end
                end

                Children[#Children + 1] = {
                    name = Child.Name or "",
                    header = Child.Header and true or false,
                    separator = Child.Separator and true or false,
                    indent = Child.IndentType or 0,
                    hidden = Child.Hidden and true or false,
                    loot = Loot,
                };
            end

            Categories[#Categories + 1] = {
                key = key,
                name = Category.Name,
                expansion = Category.Expansion,
                children = Children,
            };
        end
    end

    table.sort(Categories, function (a, b) return a.key < b.key; end);
elseif (reader == "gargulsrforever") then
    local A = { LootCatalog = {}, ReserveItemNames = {}, };

    run(readFile(file), sandbox(), "GargulInGameSRForever", A);

    result = {};
    for key, Entry in pairs(A.LootCatalog) do
        if (Entry.forever and not Entry.legacy) then
            local Sources = {};

            for _, Source in ipairs(Entry.sources or {}) do
                Sources[#Sources + 1] = { name = Source.name, items = Source.items or {}, };
            end

            result[#result + 1] = {
                key = key,
                name = Entry.name,
                kind = Entry.kind,
                pending = Entry.pending and true or false,
                sources = Sources,
            };
        end
    end

    table.sort(result, function (a, b) return a.key < b.key; end);
elseif (reader == "gargul") then
    local Versions = {
        era = 11509, sod = 11509, forever = 16001, tbc = 20506, wrath = 30405, cata = 40402, mists = 50504,
    };
    local version = arg[3];
    local GL = {
        Data = {},
        tocVersion = Versions[version],
        isEra = Versions[version] < 20000,
        isForever = version == "forever",
        isSoD = version == "sod",
    };

    run(readFile(file), sandbox({ GetLocale = function () return "enUS"; end, }), "Gargul", GL);
    result = GL.Data.Loot or {};
else
    error("Unknown reader: " .. tostring(reader));
end

local out = {};
encode(result, out);
io.write(table.concat(out));
