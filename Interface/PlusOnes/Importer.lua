local L = Gargul_L;

---@type GL
local _, GL = ...;

local DB = GL.DB; ---@type DB

GL.Interface.PlusOnes = GL.Interface.PlusOnes or {};

---@type TextImporter
local Importer = GL.Interface.TextImporter.new({
    identifier = "PlusOnesImport",
    globalName = "GargulUI_PlusOnesImporter_Window",
    title = L["Plus Ones"],
    description = L["\nHere you can import plus one data from a table in CSV or TSV format or pasted from a Google Docs Sheet.\n\nThe table needs at least two columns: The player name followed by the amount of points. Additional columns are ignored.\n\nHere is an example line:\n\nFoobar,240\n"],
    placeholder = "Foobar,2",
    confirmation = L["This will clear all your +1 data. Continue?"],
    preview = function (text)
        local Totals, skipped = GL.PlusOnes:parseImport(text);

        return GL:count(Totals), skipped;
    end,
    hasData = function ()
        return not GL:empty(DB:get("PlusOnes.Totals", {}));
    end,
    import = function (text)
        GL.PlusOnes:import(text, true);
    end,
});

GL.Interface.PlusOnes.Importer = Importer;
