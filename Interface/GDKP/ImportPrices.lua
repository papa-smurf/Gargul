local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@type DB
local DB = GL.DB;

---@type GDKP
local GDKP = GL.GDKP;

--[[ CONSTANTS ]]
local ICON_SIZE = 20;
local ROW_HEIGHT = 26;
local VISIBLE_ROWS = 6;
local VALUE_WIDTH = 80;

---@param Row table
---@return nil
local function buildRow(Row)
    Row.Icon = UI.ItemIcon(Row):size(ICON_SIZE, ICON_SIZE):interactive():point("LEFT", Row, "LEFT", "lg", 0);
    Row.Increment = UI.Text(Row):justify("RIGHT"):width(VALUE_WIDTH):point("RIGHT", Row, "RIGHT", "-md", 0);
    Row.Minimum = UI.Text(Row):justify("RIGHT"):width(VALUE_WIDTH):point("RIGHT", Row.Increment, "LEFT", 0, 0);
    Row.Name = UI.Text(Row)
        :point("LEFT", Row.Icon, "RIGHT", "sm", 0)
        :point("RIGHT", Row.Minimum, "LEFT", "-sm", 0);
end

---@param Row table
---@param Item table
---@return nil
local function fillRow(Row, Item)
    Row.Icon:item(Item.itemID);
    Row.Minimum:text(tostring(Item.minimum));
    Row.Increment:text(tostring(Item.increment));
    Row.Name:text(tostring(Item.itemID));

    GL:onItemLoadDo(Item.itemID, function (Details)
        -- Rows are reused, the item may have scrolled away
        if (Details and Row.Item == Item) then
            Row.Name:text(Details.link);
        end
    end);
end

---@param Body table
---@return table
local function buildPreview(Body)
    local Preview = UI.Stack(Body):gap("xs"):shown(false);

    local Header = UI.Row(Preview);
    Preview.Header = Header;
    UI.Text(Header):text(L["Item"]):color("muted"):grow();
    UI.Text(Header):text(L["Minimum"]):color("muted"):justify("RIGHT"):width(VALUE_WIDTH);
    UI.Text(Header):text(L["Increment"]):color("muted"):justify("RIGHT"):width(VALUE_WIDTH);

    Preview.List = UI.List(Preview):rowHeight(ROW_HEIGHT):rowBuilder(buildRow):rowFiller(fillRow):maxRows(VISIBLE_ROWS);

    return Preview;
end

---@param Preview table
---@param Items? table
---@return nil
local function fillPreview(Preview, Items)
    Preview:shown(Items ~= nil and #Items > 0);
    Preview.List:items(Items or {}):reveal(1, true);

    -- Line the headers up with the rows, they move over for the scrollbar
    Preview.Header:padding(0, Preview.List:rowInset() + UI:space("md"), 0, UI:space("lg") + 1);
end

---@class ImportPrices : TextImporter
local ImportPrices = GL.Interface.TextImporter.new({
    identifier = "GDKPImportPrices",
    globalName = "GargulUI_GDKPImportPrices_Window",
    title = L["Import item prices and increments"],
    description = L["\nImport GDKP minimum prices and increments.\n\nThe format is as follows: ItemID + minimum or increment are required. (|c00BE3333REQUIRES A HEADER!!):\n\n|c00BE3333ItemID,Minimum,Increment|c00967FD2\n18608,4000,500\n"],
    placeholder = "ItemID,Minimum,Increment\n18608,4000,500",
    confirmation = L["Delete existing price settings? Click yes to delete all price data, no to simply override existing ones with the data you provided here"],
    readyMessage = L["Items ready to import: %s"],
    buildPreview = buildPreview,
    fillPreview = fillPreview,
    preview = function (text)
        local Items, Problems = GDKP:parsePerItemSettings(text);

        -- Only a header so far
        if (Items and #Items == 0 and #Problems == 0) then
            Problems = { L["Nothing to import!"], };
        end

        return Items and #Items or 0, Items and #Problems or 0, Items, Problems[1];
    end,
    hasData = function ()
        return not GL:empty(DB:get("GDKP.SettingsPerItem", {}));
    end,
    import = function (text)
        GDKP:resetPerItemSettings();
        GDKP:importPerItemSettings(text);
        GL.Interface.GDKP.ImportPrices:close();
    end,
    keep = function (text)
        GDKP:importPerItemSettings(text);
        GL.Interface.GDKP.ImportPrices:close();
    end,
});

GL.Interface.GDKP.ImportPrices = ImportPrices; ---@type ImportPrices

--- Toggle the window
---
---@return nil
function ImportPrices:open()
    if (self.isVisible) then
        return self:close();
    end

    self:draw();
end
