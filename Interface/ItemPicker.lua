local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local SEARCH_TIMER_ID = "ItemPickerSearch";
local HIDE_SUGGESTIONS_TIMER_ID = "ItemPickerHideSuggestions";
local HIDE_PROGRESS_TIMER_ID = "ItemPickerHideProgress";
local SEARCH_DELAY = .7;
local MAX_RESULTS = 10;

-- Blizzard's item data still holds test and placeholder items. Their names are rarely translated, case matters.
local PLACEHOLDER_NAME_PATTERNS = {
    "%f[%w]TEST%f[%W]",
    "^Test ",
    "%f[%w]QA%f[%W]",
    "%f[%w]DND%f[%W]",
    "%f[%w]DNT%f[%W]",
    "%f[%w]NYI%f[%W]",
    "%f[%w]PH%f[%W]",
    "%f[%w]UNUSED%f[%W]",
    "^Unused ",
    "[Dd]eprecated",
    "DEPRECATED",
    "^Monster %- ",
    "^OLD ",
    "%(OLD%)",
    "^zz",
};

--- An item input that takes item IDs, links (shift-click or drag and drop) and names.
--- Names are searched in Gargul_ItemData, which the player is asked to enable the first time.
---
---@class ItemPicker
---@field Input table The UI.Input, suggestions open below it
---@field Options table
---@field lastQuery string
---@field _itemDataPromptShown boolean Shared by every picker: we only ask once per play session
---@field _Suggestions table|nil Shared suggestion dropdown
---@field _Progress table|nil Shared item data population progress bar
---@field _Active ItemPicker|nil The picker that receives shift-clicked links
local ItemPicker = {
    _itemDataPromptShown = false,
    _Suggestions = nil,
    _Progress = nil,
    _Active = nil,
    _Glowing = setmetatable({}, { __mode = "k", }), -- Browse buttons with a glow
};
ItemPicker.__index = ItemPicker;
GL.Interface.ItemPicker = ItemPicker; ---@type ItemPicker

-- Shift-click links into the active picker. Must stay a post-hook: replacing the global
-- taints every secure path that calls it (e.g. bag item clicks)
hooksecurefunc("HandleModifiedItemClick", function (link)
    if (not IsModifiedClick("CHATLINK") or type(link) ~= "string" or link == "") then
        return;
    end

    local Picker = ItemPicker._Active;
    if (not Picker or not Picker.Input.EditBox:IsVisible()) then
        return;
    end

    -- Another editbox (e.g. chat) has focus, Blizzard already inserted the link there
    local focus = GetCurrentKeyBoardFocus();
    if (focus and focus ~= Picker.Input.EditBox) then
        return;
    end

    if (Picker.Options.requireFocus and not focus) then
        return;
    end

    Picker:receive(link);
end);

--- The item ID of an item ID or item link, nil when the item doesn't exist
---
---@param input any
---@return number|nil
function ItemPicker.itemIDFromInput(input)
    if (type(input) ~= "string" and type(input) ~= "number") then
        return nil;
    end

    input = strtrim(tostring(input));
    local itemID = tonumber(input) or GL:getItemIDFromLink(input);
    -- Not the first value, that can be the ID we asked for even when there's no such item
    if (not itemID or itemID < 1 or not select(2, GL.GetItemInfoInstant(itemID))) then
        return nil;
    end

    return itemID;
end

--- Make a frame accept items dragged onto it. Call the returned function when you're done with the frame:
--- it stops accepting drops and gets its mouse setting back.
---
---@param Frame table
---@param onItemID fun(itemID: number, itemLink: string|nil): nil
---@return fun(): nil
function ItemPicker.acceptDrops(Frame, onItemID)
    if (not Frame.gargulItemDropHooked) then
        Frame.gargulItemDropHooked = true;

        local receive = function (self)
            local kind, itemID, itemLink = GetCursorInfo();
            if (not self.gargulOnItemDrop or kind ~= "item" or not tonumber(itemID)) then
                return;
            end

            ClearCursor();
            self.gargulOnItemDrop(tonumber(itemID), itemLink);
        end;

        Frame:HookScript("OnReceiveDrag", receive);
        Frame:HookScript("OnMouseUp", receive);
    end

    local mouseWasEnabled = Frame:IsMouseEnabled();
    Frame.gargulOnItemDrop = onItemID;
    Frame:EnableMouse(true);

    return function ()
        if (Frame.gargulOnItemDrop ~= onItemID) then
            return;
        end

        Frame.gargulOnItemDrop = nil;
        Frame:EnableMouse(mouseWasEnabled);
    end;
end

--- Use a UI.Input as the picker's input. Call release when its window closes, focusing the input picks it up again
---
--- Suggestions show one item per name, so whatever a pick is used for must cover every item with that name:
--- look picked items up with ItemDataManager:keysByName or valueByName
--- Options:
---   autoSelect    Picking an item (suggestion, Enter, shift-click, drop) calls onSelect and clears the input.
---                 Otherwise the item link is put in the input, like typing it.
---   onSelect      fun(itemID, itemLink)
---   progressAnchor Frame the item data progress bar shows above, defaults to the input
---   includeConsumables Also suggest consumables below rare
---   requireFocus  Only take shift-clicks while the input has focus, for when picking an item changes data
---
---@param Input table UI.Input
---@param Options table
---@return ItemPicker
function ItemPicker:attach(Input, Options)
    local Picker = setmetatable({
        Input = Input,
        Options = Options or {},
        lastQuery = "",
    }, ItemPicker);
    local editbox = Input.EditBox;

    editbox:SetMaxLetters(0); -- Item links are long
    editbox:HookScript("OnTextChanged", function (_, userInput)
        Picker:onTextChanged(userInput);
    end);
    editbox:HookScript("OnEditFocusGained", function ()
        Picker:activate();
    end);
    Input:onSubmit(function (_, text)
        Picker:onEnterPressed(text);
    end);
    ItemPicker.acceptDrops(editbox, function (itemID, itemLink)
        Picker:receive(itemLink or tostring(itemID));
    end);

    -- Browse raid > boss > item, not on clients without curated loot (Retail)
    if (GL.LootTables and GL.LootTables:hasLoot()) then
        Input:trailingButton(function (Theme)
            return Theme.ItemSearch.browseButton;
        end, function ()
            GL.Interface.LootBrowser:toggle(Picker);
        end, L["Browse loot by instance and boss"]);
        ItemPicker:glowBrowseButton(Input.TrailingButton);
    end

    return Picker;
end

--- The browse button glows until the browser was opened once, it's easy to miss at the end of an input
---
---@param Button table
---@return nil
function ItemPicker:glowBrowseButton(Button)
    if (GL.DB:get("Utility.lootBrowserUsed") or ItemPicker._Glowing[Button]) then
        return;
    end

    ItemPicker._Glowing[Button] = true;
    GL:startHighlight(Button, UI:theme().ItemSearch.browseButton.glow, { dots = 8, speed = .04, length = 3, width = 1, offsetX = 1, offsetY = 1, });
end

--- Remember the browser was found and stop every glow
---
---@return nil
function ItemPicker:browserUsed()
    GL.DB:set("Utility.lootBrowserUsed", true);

    for Button in pairs(ItemPicker._Glowing) do
        GL:stopHighlight(Button);
    end
    ItemPicker._Glowing = setmetatable({}, { __mode = "k", });
end

--- Make this the picker that receives shift-clicks, suggestions and arrow keys
---
---@return nil
function ItemPicker:activate()
    -- An input can get another picker, so hook its editbox once and look up the current one
    local editbox = self.Input.EditBox;
    editbox.gargulItemPicker = self;
    if (not editbox.gargulItemPickerHooked) then
        editbox.gargulItemPickerHooked = true;

        editbox:HookScript("OnKeyDown", function (Box, key)
            if (Box.gargulItemPicker) then
                Box.gargulItemPicker:onKeyDown(key);
            end
        end);

        editbox:HookScript("OnEditFocusLost", function (Box)
            if (Box.gargulItemPicker) then
                GL:after(.2, HIDE_SUGGESTIONS_TIMER_ID, function ()
                    ItemPicker:hideSuggestions();
                end);
            end
        end);
    end

    ItemPicker._Active = self;

    if (not ItemPicker._progressCallback) then
        ItemPicker._progressCallback = function (progress, done)
            ItemPicker:updateProgress(progress);

            if (done) then
                GL:after(3, HIDE_PROGRESS_TIMER_ID, function ()
                    ItemPicker:hideProgress();
                end);
            end
        end;
        GL.ItemDataManager:onProgress(ItemPicker._progressCallback);
    end
end

--- Call when the parent gets closed
---
---@return nil
function ItemPicker:release()
    if (self.Input.EditBox.gargulItemPicker == self) then
        self.Input.EditBox.gargulItemPicker = nil;
    end

    if (ItemPicker._Active ~= self) then
        return;
    end

    ItemPicker._Active = nil;
    GL:cancelTimer(SEARCH_TIMER_ID);
    ItemPicker:hideSuggestions();
    ItemPicker:hideProgress();
    GL.Interface.LootBrowser:close(self);

    if (ItemPicker._progressCallback) then
        GL.ItemDataManager:offProgress(ItemPicker._progressCallback);
        ItemPicker._progressCallback = nil;
    end
end

---@return string
function ItemPicker:getText()
    return strtrim(self.Input:getText() or "");
end

---@param text? string
---@return nil
function ItemPicker:setText(text)
    self.lastQuery = "";
    self.Input:text(text or "");
end

--- An item link or ID came in through a shift-click or suggestion
---
---@param link string
---@return nil
function ItemPicker:receive(link)
    ItemPicker:hideSuggestions();

    if (self.Options.autoSelect and self:select(link)) then
        return;
    end

    self:setText(link);
end

--- Hand the item to onSelect and clear the input
---
---@param input string|number
---@return boolean
function ItemPicker:select(input)
    local itemID = ItemPicker.itemIDFromInput(input);
    if (not itemID) then
        return false;
    end

    self:setText("");

    if (type(self.Options.onSelect) == "function") then
        local link = type(input) == "string" and strfind(input, "|H", 1, true) and input or nil;
        self.Options.onSelect(itemID, link);
    end

    return true;
end

---@param text? string
---@return nil
function ItemPicker:onEnterPressed(text)
    -- The highlighted suggestion wins over whatever is typed
    local Suggestions = ItemPicker._Suggestions;
    if (ItemPicker:suggestionsVisible()) then
        local Result = Suggestions.Results[Suggestions.selectedIndex];
        if (Result) then
            self:receive(Result.itemLink);
            return;
        end
    end

    if (not self.Options.autoSelect) then
        return;
    end

    text = strtrim(text or "");
    if (text ~= "" and not self:select(text) and (tonumber(text) or strfind(text, "|H", 1, true))) then
        GL:warning(L["Invalid item link or ID"]);
    end
end

---@param key string
---@return nil
function ItemPicker:onKeyDown(key)
    local Suggestions = ItemPicker._Suggestions;
    if (not ItemPicker:suggestionsVisible()) then
        return;
    end

    local count = #Suggestions.Results;
    if (key == "DOWN") then
        Suggestions.selectedIndex = Suggestions.selectedIndex % count + 1;
        ItemPicker:highlightSuggestion();
    elseif (key == "UP") then
        Suggestions.selectedIndex = Suggestions.selectedIndex <= 1 and count or Suggestions.selectedIndex - 1;
        ItemPicker:highlightSuggestion();
    elseif (key == "ESCAPE") then
        ItemPicker:hideSuggestions();
    end
end

---@param userInput? boolean The player typed or pasted
---@return nil
function ItemPicker:onTextChanged(userInput)
    local text = self:getText();

    -- Typing switches back to searching
    if (userInput) then
        GL.Interface.LootBrowser:close(self);
    end

    -- Item links don't need a search
    if (strfind(text, "|H", 1, true)) then
        ItemPicker:hideSuggestions();
        return;
    end

    if (text == self.lastQuery) then
        return;
    end

    self.lastQuery = text;

    if (not ItemPicker.isSearchable(text)) then
        GL:cancelTimer(SEARCH_TIMER_ID);
        ItemPicker:hideSuggestions();
        return;
    end

    GL:after(SEARCH_DELAY, SEARCH_TIMER_ID, function ()
        self:search();
    end);
end

--- At least 3 characters, 2 of which aren't digits (so item IDs don't trigger a search)
---
---@param text string
---@return boolean
function ItemPicker.isSearchable(text)
    if (strlen(text) < 3) then
        return false;
    end

    local _, digits = text:gsub("%d", "");

    return strlen(text) - digits >= 2;
end

--- Nothing found: offer a scan (once per play session) to players who never scanned and aren't scanning
---
---@return nil
function ItemPicker:offerScan()
    local Manager = GL.ItemDataManager;

    -- Also not after the soft-reserve question this session (ItemDataManager:offerScan)
    if (ItemPicker._itemDataPromptShown or Manager._scanOffered or Manager:hasScanned() or Manager:isScanning()) then
        return;
    end

    ItemPicker._itemDataPromptShown, Manager._scanOffered = true, true;
    Manager:promptSetup();
end

---@return nil
function ItemPicker:search()
    local text = self:getText();

    if (ItemPicker._Active ~= self or not ItemPicker.isSearchable(text) or strfind(text, "|H", 1, true)) then
        ItemPicker:hideSuggestions();
        return;
    end

    -- Ask for more than we show, placeholders and duplicate names get dropped
    GL.ItemDataManager:search(text, MAX_RESULTS * 3, function (Results)
        -- The query changed while item info was loading
        if (ItemPicker._Active ~= self or self:getText() ~= text) then
            return;
        end

        local Matches = ItemPicker.filterResults(Results);
        if (#Matches == 0) then
            ItemPicker:hideSuggestions();
            self:offerScan();
            return;
        end

        self:showSuggestions(Matches);
    end, self.Options.includeConsumables);
end

--- Test and placeholder items that only exist in Blizzard's item data
---
---@param name any
---@return boolean
function ItemPicker.isPlaceholderName(name)
    if (type(name) ~= "string") then
        return false;
    end

    for _, pattern in ipairs(PLACEHOLDER_NAME_PATTERNS) do
        if (strfind(name, pattern)) then
            return true;
        end
    end

    return false;
end

--- What to show of ItemDataManager:search results: no placeholders and one item per name
---
---@param Results table
---@param limit? number MAX_RESULTS by default, false for no limit
---@return table
function ItemPicker.filterResults(Results, limit)
    local Filtered, IndexByName = {}, {};
    limit = limit == nil and MAX_RESULTS or limit or math.huge;

    -- Picking an item covers every item that has it (see ItemDataManager:keysByName)
    local requiresLevel = function (Result)
        local minLevel = Result.itemID and select(5, GL.GetItemInfo(Result.itemID));
        return (minLevel or 0) > 0;
    end;

    for _, Result in ipairs(Results or {}) do
        local name = Result.itemName;

        if (not ItemPicker.isPlaceholderName(name)) then
            local index = name and IndexByName[name];

            if (index) then
                -- Of the items sharing a name, show one with a level requirement
                if (not requiresLevel(Filtered[index]) and requiresLevel(Result)) then
                    Filtered[index] = Result;
                end
            elseif (#Filtered < limit) then
                table.insert(Filtered, Result);

                if (name) then
                    IndexByName[name] = #Filtered;
                end
            end
        end
    end

    return Filtered;
end

--[[ SUGGESTIONS ]]

--- A floating panel above everything, on the themed popup menu surface
---@class UIItemPickerPopup
local Popup = {};

---@param Theme table
---@return nil
function Popup:applyStyle(Theme)
    local Style = Theme.Menu;

    self.Surface:shape(Style.radius, Style.texture);
    self.Surface:colors(Style.fill, Style.ring);
end

---@param globalName string
---@param level number
---@return table
function ItemPicker.createPopup(globalName, level)
    local Frame = CreateFrame("Frame", globalName, UIParent);

    Frame:Hide();
    Frame:SetFrameStrata("TOOLTIP");
    Frame:SetFrameLevel(level);
    Frame:SetClampedToScreen(true);
    Frame:EnableMouse(true);
    Frame.Surface = UI:surface(Frame, "card");

    UI:adopt(Frame, nil, Popup);
    Frame:restyle();

    return Frame;
end

--- The hovered row is what Enter picks, its item tooltip shows next to the list
---
---@param Row table
---@return nil
local function hoverItemRow(Row)
    local Popup = Row.Popup;

    Popup.selectedIndex = Row.itemIndex;
    Popup.List:refresh();

    if (Row.Item and Row.Item.itemLink) then
        Popup.tooltipAnchor = "ANCHOR_RIGHT";
        UI:plainItemTooltip(Popup, Row.Item.itemLink);
    end
end

--- An item row: icon, name in its quality color, and a summary. Also used by the loot browser
---
---@param Row table
---@param Popup table The popup with the List, its selectedIndex is the hovered row
---@return nil
function ItemPicker.buildItemRow(Row, Popup)
    local size = UI:theme().ItemSearch.iconSize;

    Row.Popup = Popup;
    Row.Icon = UI.ItemIcon(Row):size(size, size):point("LEFT", 10, 0);
    Row.Name = UI.Text(Row):point("TOPLEFT", Row.Icon, "TOPRIGHT", 8, 0);
    Row.Name:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.Summary = UI.Text(Row):size("sm"):color("muted"):point("BOTTOMLEFT", Row.Icon, "BOTTOMRIGHT", 8, 0);
    Row.Summary:SetPoint("RIGHT", Row, "RIGHT", -8, 0);

    Row:HookScript("OnEnter", hoverItemRow);
    Row:HookScript("OnLeave", function ()
        Popup.selectedIndex = 0;
        Popup.List:refresh();
        UI:hideTooltip(Popup);
    end);
end

---@param Row table
---@param Result table { itemID, itemLink, itemName, }
---@param index number
---@return nil
function ItemPicker.fillItemRow(Row, Result, index)
    local _, link, quality, level, _, _, _, _, equipLocation = GL.GetItemInfo(Result.itemID);

    Row.itemIndex = index;
    Row.selected = index == Row.Popup.selectedIndex;

    -- Setting the same item again would make its quality border flicker
    if (Row.Icon.shownItemID ~= Result.itemID) then
        Row.Icon.shownItemID = Result.itemID;
        Row.Icon:item(Result.itemID);
    end

    Row.Name:text(Result.itemName):color(UI:qualityColor(quality) or "text");
    Row.Summary:text(UI:itemSummary({ link = link or Result.itemLink, inventoryType = equipLocation, level = level, }));
end

---@return boolean
function ItemPicker:suggestionsVisible()
    local Suggestions = ItemPicker._Suggestions;

    return Suggestions ~= nil and Suggestions:IsShown() and #Suggestions.Results > 0;
end

---@return table
function ItemPicker:suggestionsFrame()
    if (ItemPicker._Suggestions) then
        return ItemPicker._Suggestions;
    end

    local Style = UI:theme().ItemSearch;
    local Frame = ItemPicker.createPopup("GargulItemPickerSuggestions", 100);
    local inset = UI:space(UI:theme().Menu.padding);

    Frame.Results = {};
    Frame.selectedIndex = 0;
    Frame.List = UI.List(Frame)
        :rowHeight(Style.rowHeight)
        :maxRows(Style.rows)
        :rowBuilder(function (Row)
            ItemPicker.buildItemRow(Row, Frame);
        end)
        :rowFiller(ItemPicker.fillItemRow)
        :onRowClick(function (_, Result)
            Frame.picker:receive(Result.itemLink);
        end);
    Frame.List:SetPoint("TOPLEFT", Frame, "TOPLEFT", inset, -inset);
    Frame.List:SetPoint("TOPRIGHT", Frame, "TOPRIGHT", -inset, -inset);

    -- Scrolling moves another item under the mouse without it entering a new row
    Frame.List:HookScript("OnMouseWheel", function (List)
        for _, Row in ipairs(List.Rows) do
            if (Row:IsShown() and Row.isHovered) then
                hoverItemRow(Row);
                return;
            end
        end
    end);

    ItemPicker._Suggestions = Frame;

    return Frame;
end

---@param Results table
---@return nil
function ItemPicker:showSuggestions(Results)
    if (GL:empty(Results)) then
        ItemPicker:hideSuggestions();
        return;
    end

    local Frame = ItemPicker:suggestionsFrame();
    local Anchor = self.Input;

    Frame.picker = self;
    Frame.Results = Results;
    Frame.selectedIndex = 0;

    for _, Row in ipairs(Frame.List.Rows) do
        Row.isHovered = false;
    end

    Frame:SetScale(Anchor:GetEffectiveScale() / UIParent:GetEffectiveScale());
    Frame:SetWidth(math.max(UI:theme().ItemSearch.width, Anchor:GetWidth()));
    Frame:ClearAllPoints();
    Frame:SetPoint("TOPLEFT", Anchor, "BOTTOMLEFT", 0, -UI:space("xs"));
    Frame:Show();

    Frame.List:items(Results):reveal(1, true);
    Frame:SetHeight(Frame.List.contentHeight + UI:space(UI:theme().Menu.padding) * 2);
end

---@return nil
function ItemPicker:hideSuggestions()
    local Frame = ItemPicker._Suggestions;
    if (not Frame) then
        return;
    end

    Frame:Hide();
    Frame.selectedIndex = 0;
    UI:hideTooltip(Frame);
end

--- Show the selected suggestion, scrolling to it when needed
---
---@return nil
function ItemPicker:highlightSuggestion()
    local Frame = ItemPicker._Suggestions;
    if (not Frame) then
        return;
    end

    if (Frame.selectedIndex > 0) then
        Frame.List:reveal(Frame.selectedIndex);
    else
        Frame.List:refresh();
    end
end

--[[ ITEM DATA POPULATION PROGRESS ]]

---@return table
local function progressFrame()
    if (ItemPicker._Progress) then
        return ItemPicker._Progress;
    end

    local Frame = ItemPicker.createPopup("GargulItemDataProgressBar", 200);
    Frame:SetHeight(UI:theme().ItemSearch.progressHeight);

    Frame.Text = UI.Text(Frame):size("sm"):point("TOPLEFT", 10, -8);
    Frame.Bar = UI.ProgressBar(Frame):tone("fill");
    Frame.Bar:SetPoint("BOTTOMLEFT", Frame, "BOTTOMLEFT", 10, 9);
    Frame.Bar:SetPoint("BOTTOMRIGHT", Frame, "BOTTOMRIGHT", -10, 9);

    ItemPicker._Progress = Frame;

    return Frame;
end

---@param progress number 0-100
---@return nil
function ItemPicker:updateProgress(progress)
    local Frame = progressFrame();
    GL:cancelTimer(HIDE_PROGRESS_TIMER_ID);

    -- Above the active picker's anchor, top-center of the screen when there's nothing to anchor to
    local Picker = ItemPicker._Active;
    local Anchor = Picker and (Picker.Options.progressAnchor or Picker.Input);
    Anchor = Anchor and Anchor:IsVisible() and Anchor or nil;

    -- At the anchor's scale, so its coordinates can be used as they are
    Frame:SetScale(Anchor and Anchor:GetEffectiveScale() / UIParent:GetEffectiveScale() or 1);
    local left, top = Anchor and Anchor:GetLeft(), Anchor and Anchor:GetTop();

    Frame:ClearAllPoints();
    if (left and top) then
        Frame:SetWidth(math.max(UI:theme().ItemSearch.width, Anchor:GetWidth()));
        Frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, top + 4);
    else
        Frame:SetWidth(400);
        Frame:SetPoint("TOP", UIParent, "TOP", 0, -20);
    end

    Frame.Text:text((L["Populating item database... %d%%"]):format(progress));
    Frame:Show();
    Frame.Bar:value(progress / 100);
end

---@return nil
function ItemPicker:hideProgress()
    if (ItemPicker._Progress) then
        ItemPicker._Progress:Hide();
    end
end
