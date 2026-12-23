local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.BoostedRolls = GL.Interface.BoostedRolls or {};

---@type TextImporter
local Importer = GL.Interface.TextImporter.new({
    identifier = "BoostedRollsImport",
    globalName = "GargulUI_BoostedRollsImporter_Window",
    title = L["Boosted Rolls"],
    description = L["\nHere you can import boosted roll data and aliases from a table in CSV or TSV format or pasted from a Google Docs Sheet.\n\nThe table needs at least two columns: The player name followed by the amount of points. Additional columns are optional and may contain aliases for the player.\nHere is an example line:\n\nFoobar,240,Barfoo"]
        .. "\n\n" .. L["Extra columns like 19019+20 (item ID, then the bonus) give that player a bonus on an item"],
    placeholder = "Foobar,240,Barfoo,19019+20",
    confirmation = L["Are you sure you want to clear all boosted roll data?"],
    preview = function (text)
        local Points, _, _, skipped = GL.BoostedRolls:parseImport(text);

        return GL:count(Points), skipped;
    end,
    hasData = function ()
        return GL.BoostedRolls:available();
    end,
    import = function (text)
        GL.BoostedRolls:import(text, true);
    end,
});

GL.Interface.BoostedRolls.Importer = Importer;
