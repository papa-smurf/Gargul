local L = Gargul_L;

---@type GL
local _, GL = ...;

local Overview = GL.Interface.Settings.Overview; ---@type SettingsOverview

--[[ CONSTANTS ]]
local FILTER_TIMER_ID = "Settings.GargulMasterLootItemRules.Filter";
local FLASH_TIMER_ID = "Settings.GargulMasterLootItemRules.Flash";
local REMOVE_ICON = "Interface/AddOns/Gargul/Assets/Buttons/delete";
local LIST_HEIGHT = 250;
local ROW_HEIGHT = 28;
local ITEM_WIDTH = 330;
local ACTION_WIDTH = 110;
local MAX_ITEM_TOOLTIPS = 5;

---@class GargulMasterLootItemRulesSettings
---@field description string
---@field _ItemPicker ItemPicker|nil
---@field _RulesList table|nil AceGUI ScrollFrame
---@field _CountLabel table|nil
---@field _ClearAllButton table|nil
---@field _DropReleasers table Undo functions of ItemPicker.acceptDrops
---@field _Flash table|nil Highlight of the rule that was just added
---@field _filter string
---@field _lastAddedItemID number|nil
---@field _action string|nil The action new rules get, remembered for the rest of the play session
---@field _refreshID number Callbacks of an older refresh bail out
---@field _Tooltips table Our own item tooltips, unlike GameTooltip they don't compare with what you're wearing
local ItemRules = {
    description = L["Pick what happens to specific items. This beats the action of their quality and the Recipes action. Legendary and untradable items are always assigned, and items below your loot threshold don't roll at all.\n\nShift-click items, drag them onto the list or start typing to search. Picking an item adds it right away."],
    _ItemPicker = nil,
    _RulesList = nil,
    _CountLabel = nil,
    _ClearAllButton = nil,
    _DropReleasers = {},
    _Flash = nil,
    _filter = "",
    _lastAddedItemID = nil,
    _action = nil,
    _refreshID = 0,
    _Tooltips = {},
};
GL.Interface.Settings.GargulMasterLootItemRules = ItemRules; ---@type GargulMasterLootItemRulesSettings

---@return table Options, table Order
local function actionOptions()
    local ItemActions = GL.Data.Constants.GargulMasterLoot.ItemActions;

    return {
        [ItemActions.RANDOM] = L["Random"],
        [ItemActions.SELF] = L["Self"],
        [ItemActions.ASSIGN] = L["Assign"],
    }, { ItemActions.RANDOM, ItemActions.SELF, ItemActions.ASSIGN, };
end

---@param Parent table
---@param height number
---@return nil
local function addVerticalSpacer(Parent, height)
    local Spacer = GL.AceGUI:Create("SimpleGroup");
    Spacer:SetLayout("FILL");
    Spacer:SetFullWidth(true);
    Spacer:SetHeight(height);
    Parent:AddChild(Spacer);
end

---@return nil
function ItemRules:draw(Parent)
    local AceGUI = GL.AceGUI;
    local Options, Order = actionOptions();

    self._action = self._action or GL.Data.Constants.GargulMasterLoot.ItemActions.ASSIGN;
    self._filter = "";

    --[[ ADD A RULE ]]
    local AddRuleRow = AceGUI:Create("SimpleGroup");
    AddRuleRow:SetLayout("Flow");
    AddRuleRow:SetFullWidth(true);
    AddRuleRow.noAutoHeight = true;
    AddRuleRow:SetHeight(44);
    Parent:AddChild(AddRuleRow);

    local ActionDropdown = AceGUI:Create("Dropdown");
    ActionDropdown:SetLabel(L["Action"]);
    ActionDropdown.label:SetTextColor(1, .95686, .40784);
    ActionDropdown:SetWidth(ACTION_WIDTH);
    ActionDropdown:SetList(Options, Order);
    ActionDropdown:SetValue(self._action);
    ActionDropdown:SetCallback("OnValueChanged", function (_, _, value)
        self._action = value;
    end);
    AddRuleRow:AddChild(ActionDropdown);

    local Spacer = AceGUI:Create("Label");
    Spacer:SetText("");
    Spacer:SetWidth(8);
    Spacer.alignoffset = 26;
    AddRuleRow:AddChild(Spacer);

    self._ItemPicker = GL.Interface.ItemPicker:create(AddRuleRow, {
        width = 300,
        autoSelect = true,
        groupByName = true,
        progressAnchor = AddRuleRow.frame,
        onSelect = function (itemID)
            self:addRule(itemID);
        end,
    });

    local ItemBox = self._ItemPicker.EditBox;
    ItemBox.alignoffset = 26; -- Match the dropdown
    -- SetLabel/SetHeight get overwritten by AceGUI internals, AceGUI clears OnShow when the widget is released
    ItemBox.frame:SetScript("OnShow", function ()
        ItemBox.frame:SetHeight(40);
        ItemBox.frame.height = 40;
        ItemBox.editbox:SetHeight(24);
    end);

    local NameHint = AceGUI:Create("Label");
    NameHint:SetFontObject(_G.GameFontHighlightSmall);
    NameHint:SetColor(.7, .7, .7);
    NameHint:SetText(L["Rules go by item name: every item with that name gets the action"]);
    NameHint:SetFullWidth(true);
    Parent:AddChild(NameHint);

    Overview:drawSpacer(Parent, 14, 1);

    --[[ HEADER: COUNT, FILTER AND CLEAR ALL ]]
    local CountLabel = AceGUI:Create("Label");
    CountLabel:SetFontObject(_G.GameFontNormal);
    CountLabel:SetColor(1, .95686, .40784);
    CountLabel:SetFullWidth(true);
    Parent:AddChild(CountLabel);
    self._CountLabel = CountLabel;

    local HeaderRow = AceGUI:Create("SimpleGroup");
    HeaderRow:SetLayout("Flow");
    HeaderRow:SetFullWidth(true);
    Parent:AddChild(HeaderRow);

    local FilterBox = AceGUI:Create("EditBox");
    FilterBox:DisableButton(true);
    FilterBox:SetLabel(L["Filter by name or ID"]);
    FilterBox:SetWidth(240);
    FilterBox:SetCallback("OnTextChanged", function (_, _, text)
        self._filter = strlower(strtrim(text or ""));

        GL:after(.2, FILTER_TIMER_ID, function ()
            self:refreshRulesList();
        end);
    end);
    HeaderRow:AddChild(FilterBox);

    local HeaderSpacer = AceGUI:Create("Label");
    HeaderSpacer:SetText("");
    HeaderSpacer:SetWidth(130);
    HeaderRow:AddChild(HeaderSpacer);

    local ClearAllButton = AceGUI:Create("Button");
    ClearAllButton:SetText(L["Clear all"]);
    ClearAllButton:SetWidth(110);
    ClearAllButton.alignoffset = 12;
    ClearAllButton:SetCallback("OnClick", function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Remove all item rules?"],
            OnYes = function ()
                GL.GargulMasterLoot.Mode:clearItemRules();
                self:refreshRulesList();
            end,
        });
    end);
    HeaderRow:AddChild(ClearAllButton);
    self._ClearAllButton = ClearAllButton;

    addVerticalSpacer(Parent, 6);

    --[[ RULES ]]
    local RulesList = AceGUI:Create("ScrollFrame");
    RulesList:SetLayout("List");
    RulesList:SetFullWidth(true);
    RulesList:SetHeight(LIST_HEIGHT);
    Parent:AddChild(RulesList);
    self._RulesList = RulesList;

    self:refreshRulesList();
end

--- Add or update a rule with the action picked in the dropdown. Rules go by name: every item in the
--- item database with the same name gets it too, so look-alike versions of an item are covered.
---
---@param itemID number
---@return nil
function ItemRules:addRule(itemID)
    local action = self._action;

    GL:onItemLoadDo({ itemID, }, function (Details)
        local Item = Details and Details[1];
        local itemIDs = GL.ItemDataManager:itemIDsNamed(Item and Item.name);
        tinsert(itemIDs, itemID);

        if (not GL.GargulMasterLoot.Mode:setItemRules(itemIDs, action) or not self._RulesList) then
            return;
        end

        self._lastAddedItemID = itemID;
        self:refreshRulesList();
    end);
end

--- Stop accepting drops on every frame we registered, they're about to be released
---
---@return nil
function ItemRules:releaseDropTargets()
    for _, release in ipairs(self._DropReleasers) do
        release();
    end

    self._DropReleasers = {};
end

---@param Frame table
---@return nil
function ItemRules:acceptDrops(Frame)
    tinsert(self._DropReleasers, GL.Interface.ItemPicker.acceptDrops(Frame, function (itemID)
        self:addRule(itemID);
    end));
end

---@param Rule table
---@return boolean
function ItemRules:matchesFilter(Rule)
    local filter = self._filter;
    if (filter == "") then
        return true;
    end

    if (strfind(strlower(Rule.name or ""), filter, 1, true)) then
        return true;
    end

    for _, itemID in ipairs(Rule.itemIDs) do
        if (strfind(tostring(itemID), filter, 1, true)) then
            return true;
        end
    end

    return false;
end

---@return nil
function ItemRules:refreshRulesList()
    local RulesList = self._RulesList;
    if (not RulesList) then
        return;
    end

    self._refreshID = self._refreshID + 1;
    local refreshID = self._refreshID;

    local Rules = GL.GargulMasterLoot.Mode:ownItemRules();
    local total = GL:count(Rules);

    self._ClearAllButton:SetDisabled(total == 0);

    if (total == 0) then
        self._CountLabel:SetText((L["Your rules (%d)"]):format(0));
        self:drawRows({});
        return;
    end

    local itemIDs = {};
    for itemID in pairs(Rules) do
        tinsert(itemIDs, itemID);
    end
    table.sort(itemIDs);

    GL:onItemLoadDo(itemIDs, function (Details)
        if (refreshID ~= self._refreshID) then
            return;
        end

        local Loaded = {};
        for _, Item in pairs(Details or {}) do
            Loaded[Item.id] = Item;
        end

        -- One row per name, items that didn't load in time get a row of their own
        local Rows, RowByName = {}, {};
        for _, itemID in ipairs(itemIDs) do
            local Item = Loaded[itemID];
            local key = Item and Item.name or ("#" .. itemID);
            local Row = RowByName[key];

            if (not Row) then
                Row = {
                    id = itemID,
                    itemIDs = {},
                    action = Rules[itemID],
                    name = Item and Item.name or tostring(itemID),
                    link = Item and Item.link or ("|cFFFFFFFF|Hitem:%d|h[%d]|h|r"):format(itemID, itemID),
                    icon = Item and Item.icon or select(5, GL.GetItemInfoInstant(itemID)),
                };
                RowByName[key] = Row;
                tinsert(Rows, Row);
            end

            tinsert(Row.itemIDs, itemID);
        end

        self._CountLabel:SetText((L["Your rules (%d)"]):format(#Rows));
        self:drawRows(Rows);
    end);
end

--- Draw the given rules, filtered and sorted
---
---@param Rows table
---@return nil
function ItemRules:drawRows(Rows)
    local AceGUI = GL.AceGUI;
    local RulesList = self._RulesList;
    local Options, Order = actionOptions();

    self:hideFlash();
    self:hideItemTooltips();
    self:releaseDropTargets();
    RulesList:ReleaseChildren();

    -- Dropping an item anywhere on the list adds it
    self:acceptDrops(RulesList.frame);
    self:acceptDrops(RulesList.content);

    if (GL:empty(Rows)) then
        local Hint = AceGUI:Create("Label");
        Hint:SetFontObject(_G.GameFontHighlight);
        Hint:SetText(L["No item rules yet. Drop an item here or add one above."]);
        Hint:SetFullWidth(true);
        RulesList:AddChild(Hint);
        RulesList:DoLayout();
        self._lastAddedItemID = nil;

        return;
    end

    table.sort(Rows, function (a, b)
        local aName, bName = strlower(a.name or ""), strlower(b.name or "");
        if (aName ~= bName) then
            return aName < bName;
        end

        return a.id < b.id;
    end);

    local shown = 0;
    local addedIndex, AddedRow;
    for _, Rule in ipairs(Rows) do
        if (self:matchesFilter(Rule)) then
            shown = shown + 1;

            local Row = self:drawRow(RulesList, Rule, Options, Order);
            for _, itemID in ipairs(Rule.itemIDs) do
                if (itemID == self._lastAddedItemID) then
                    addedIndex, AddedRow = shown, Row;
                end
            end
        end
    end

    if (shown == 0) then
        local NoMatches = AceGUI:Create("Label");
        NoMatches:SetFontObject(_G.GameFontHighlight);
        NoMatches:SetText(L["No item rules match your filter"]);
        NoMatches:SetFullWidth(true);
        RulesList:AddChild(NoMatches);
    end

    RulesList:DoLayout();

    if (AddedRow) then
        self:revealRow(AddedRow, addedIndex, shown);
    end

    self._lastAddedItemID = nil;
end

---@param RulesList table
---@param Rule table
---@param Options table
---@param Order table
---@return table Row
function ItemRules:drawRow(RulesList, Rule, Options, Order)
    local AceGUI = GL.AceGUI;
    local Mode = GL.GargulMasterLoot.Mode;

    local Row = AceGUI:Create("SimpleGroup");
    Row:SetLayout("Table");
    Row:SetUserData("table", { columns = { ITEM_WIDTH, ACTION_WIDTH, 20, }, spaceH = 8, alignV = "middle", });
    Row:SetFullWidth(true);
    Row:SetHeight(ROW_HEIGHT);
    RulesList:AddChild(Row);

    local itemCount = #Rule.itemIDs;
    local label = Rule.link;
    if (itemCount > 1) then
        label = ("%s |cFF9D9D9D(%s)|r"):format(label, (L["%d items"]):format(itemCount));
    end

    local ItemLabel = AceGUI:Create("InteractiveLabel");
    ItemLabel:SetFontObject(_G.GameFontNormal);
    ItemLabel:SetText(label);
    ItemLabel:SetImage(Rule.icon);
    ItemLabel:SetImageSize(18, 18);
    ItemLabel:SetWidth(ITEM_WIDTH);
    ItemLabel:SetCallback("OnEnter", function ()
        self:showItemTooltips(ItemLabel.frame, Rule);
    end);
    ItemLabel:SetCallback("OnLeave", function ()
        self:hideItemTooltips();
    end);
    Row:AddChild(ItemLabel);
    self:acceptDrops(ItemLabel.frame);

    local ActionDropdown = AceGUI:Create("Dropdown");
    ActionDropdown:SetWidth(ACTION_WIDTH);
    ActionDropdown:SetList(Options, Order);
    ActionDropdown:SetValue(Rule.action);
    ActionDropdown:SetCallback("OnValueChanged", function (_, _, value)
        Mode:setItemRules(Rule.itemIDs, value);
    end);
    Row:AddChild(ActionDropdown);

    local RemoveIcon = AceGUI:Create("Icon");
    RemoveIcon:SetImage(REMOVE_ICON);
    RemoveIcon:SetImageSize(16, 16);
    RemoveIcon:SetWidth(20);
    RemoveIcon:SetCallback("OnClick", function ()
        GameTooltip:Hide();
        Mode:removeItemRules(Rule.itemIDs);
        self:refreshRulesList();
    end);
    RemoveIcon:SetCallback("OnEnter", function ()
        GameTooltip:SetOwner(RemoveIcon.frame, "ANCHOR_RIGHT");
        GameTooltip:SetText(L["Remove"]);
        GameTooltip:Show();
    end);
    RemoveIcon:SetCallback("OnLeave", function ()
        GameTooltip:Hide();
    end);
    Row:AddChild(RemoveIcon);

    return Row;
end

--- The tooltip of every item a rule covers, side by side
---
---@param Owner table
---@param Rule table
---@return nil
function ItemRules:showItemTooltips(Owner, Rule)
    self:hideItemTooltips();

    local Previous;
    for index, itemID in ipairs(Rule.itemIDs) do
        if (index > MAX_ITEM_TOOLTIPS) then
            break;
        end

        local Tooltip = self._Tooltips[index];
        if (not Tooltip) then
            Tooltip = CreateFrame("GameTooltip", "GargulItemRuleTooltip" .. index, UIParent, "GameTooltipTemplate");
            Tooltip:SetFrameStrata("TOOLTIP");
            Tooltip:SetClampedToScreen(true);
            self._Tooltips[index] = Tooltip;
        end

        if (Previous) then
            Tooltip:SetOwner(Owner, "ANCHOR_NONE");
            Tooltip:ClearAllPoints();
            Tooltip:SetPoint("TOPLEFT", Previous, "TOPRIGHT", 2, 0);
        else
            Tooltip:SetOwner(Owner, "ANCHOR_CURSOR");
        end

        Tooltip:SetHyperlink("item:" .. itemID);

        if (index == 1) then
            local itemCount = #Rule.itemIDs;
            Tooltip:AddLine(" ");

            if (itemCount > 1) then
                Tooltip:AddLine((L["Applies to all %d items named %s"]):format(itemCount, Rule.name), 1, .95686, .40784, true);
            else
                Tooltip:AddLine((L["Applies to every item named %s"]):format(Rule.name), 1, .95686, .40784, true);
            end
        end

        Tooltip:Show();
        Previous = Tooltip;
    end
end

---@return nil
function ItemRules:hideItemTooltips()
    for _, Tooltip in ipairs(self._Tooltips) do
        Tooltip:Hide();
    end
end

--- Scroll a newly added rule into view and briefly highlight it
---
---@param Row table
---@param index number
---@param count number
---@return nil
function ItemRules:revealRow(Row, index, count)
    local RulesList = self._RulesList;

    if (RulesList.scrollBarShown and count > 1) then
        RulesList.scrollbar:SetValue(math.floor((index - 1) / (count - 1) * 1000));
    end

    if (not self._Flash) then
        local Flash = CreateFrame("Frame", nil, UIParent);
        local Texture = Flash:CreateTexture(nil, "BACKGROUND");
        Texture:SetAllPoints();
        Texture:SetColorTexture(1, .95686, .40784, .25);
        Flash:Hide();
        self._Flash = Flash;
    end

    local Flash = self._Flash;
    Flash:SetParent(Row.frame);
    Flash:ClearAllPoints();
    Flash:SetAllPoints(Row.frame);
    Flash:SetFrameLevel(Row.frame:GetFrameLevel());
    Flash:Show();

    GL:after(1.5, FLASH_TIMER_ID, function ()
        self:hideFlash();
    end);
end

--- The flash sits on a pooled AceGUI frame, so always take it back before that frame gets released
---
---@return nil
function ItemRules:hideFlash()
    GL:cancelTimer(FLASH_TIMER_ID);

    local Flash = self._Flash;
    if (not Flash) then
        return;
    end

    Flash:Hide();
    Flash:ClearAllPoints();
    Flash:SetParent(UIParent);
end

---@return nil
function ItemRules:onClose()
    GL:cancelTimer(FILTER_TIMER_ID);
    self:hideFlash();
    self:hideItemTooltips();
    self:releaseDropTargets();

    if (self._ItemPicker) then
        self._ItemPicker:release();
        self._ItemPicker = nil;
    end

    self._refreshID = self._refreshID + 1;
    self._RulesList = nil;
    self._CountLabel = nil;
    self._ClearAllButton = nil;
    self._lastAddedItemID = nil;
end
