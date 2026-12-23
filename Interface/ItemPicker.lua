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
---@field EditBox table AceGUI EditBox
---@field Anchor Frame The visible input box, suggestions open below it
---@field anchorOffset number Horizontal offset of the suggestions to Anchor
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
    if (not Picker or not Picker.EditBox.editbox:IsVisible()) then
        return;
    end

    -- Another editbox (e.g. chat) has focus, Blizzard already inserted the link there
    local focus = GetCurrentKeyBoardFocus();
    if (focus and focus ~= Picker.EditBox.editbox) then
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
    if (not itemID or itemID < 1 or not GL.GetItemInfoInstant(itemID)) then
        return nil;
    end

    return itemID;
end

--- Make a frame accept items dragged onto it. AceGUI frames are pooled, so call the returned function
--- when you're done with the frame: it stops accepting drops and gets its mouse setting back.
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

--- Create a picker and add it to Parent
---
--- Suggestions show one item per name, so whatever a pick is used for must cover every item with that name:
--- look picked items up with ItemDataManager:keysByName or valueByName
--- Options:
---   label         Label above the input
---   width         Width of the input, defaults to 200
---   autoSelect    Picking an item (suggestion, Enter, shift-click, drop) calls onSelect and clears the input.
---                 Otherwise the item link is put in the input, like typing it.
---   onSelect      fun(itemID, itemLink)
---   progressAnchor Frame the item data progress bar shows above, defaults to the input
---   includeConsumables Also suggest consumables below rare
---   requireFocus  Only take shift-clicks while the input has focus, for when picking an item changes data
---
---@param Parent table AceGUI container
---@param Options table
---@return ItemPicker
function ItemPicker:create(Parent, Options)
    local Picker = setmetatable({
        Options = Options or {},
        lastQuery = "",
    }, ItemPicker);

    local EditBox = GL.AceGUI:Create("EditBox");
    EditBox:DisableButton(true);
    EditBox:SetWidth(Picker.Options.width or 200);
    EditBox:SetLabel(Picker.Options.label or L["Item link, ID, or type to search"]);
    EditBox.label:SetTextColor(1, .95686, .40784);
    Picker.EditBox = EditBox;
    Picker.Anchor, Picker.anchorOffset = EditBox.editbox, -6; -- AceGUI draws its border left of the editbox

    EditBox:SetCallback("OnTextChanged", function ()
        Picker:onTextChanged();
    end);

    -- Enter, but also dropping an item on the input (AceGUI fills in the link and fires OnEnterPressed)
    EditBox:SetCallback("OnEnterPressed", function (_, _, text)
        Picker:onEnterPressed(text);
    end);

    Parent:AddChild(EditBox);
    Picker:activate();

    return Picker;
end

--- Use a UI.Input as the picker's input. Call release when its window closes, focusing the input picks it up again
---
---@param Input table UI.Input
---@param Options table See create
---@return ItemPicker
function ItemPicker:attach(Input, Options)
    local Picker = setmetatable({
        Options = Options or {},
        lastQuery = "",
    }, ItemPicker);

    -- Stands in for the AceGUI EditBox the rest of the picker talks to
    local editbox = Input.EditBox;
    Picker.EditBox = {
        editbox = editbox,
        frame = Input,
        GetText = function () return Input:getText(); end,
        SetText = function (_, text) Input:text(text); end,
    };
    Picker.Anchor, Picker.anchorOffset = Input, 0;

    editbox:SetMaxLetters(0); -- Item links are long
    editbox:HookScript("OnTextChanged", function ()
        Picker:onTextChanged();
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

    return Picker;
end

--- Make this the picker that receives shift-clicks, suggestions and arrow keys
---
---@return nil
function ItemPicker:activate()
    -- Pooled AceGUI widgets keep their scripts, so hook every editbox once and look up its current picker
    local editbox = self.EditBox.editbox;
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
    if (self.EditBox and self.EditBox.editbox.gargulItemPicker == self) then
        self.EditBox.editbox.gargulItemPicker = nil;
    end

    if (ItemPicker._Active ~= self) then
        return;
    end

    ItemPicker._Active = nil;
    GL:cancelTimer(SEARCH_TIMER_ID);
    ItemPicker:hideSuggestions();
    ItemPicker:hideProgress();

    if (ItemPicker._progressCallback) then
        GL.ItemDataManager:offProgress(ItemPicker._progressCallback);
        ItemPicker._progressCallback = nil;
    end
end

---@return string
function ItemPicker:getText()
    return strtrim(self.EditBox:GetText() or "");
end

---@param text? string
---@return nil
function ItemPicker:setText(text)
    self.lastQuery = "";
    self.EditBox:SetText(text or "");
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

---@return nil
function ItemPicker:onTextChanged()
    local text = self:getText();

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

--- Is item data loaded and filled? Asks the player to set it up (once per play session) when it isn't
---
---@return boolean
function ItemPicker:itemDataReady()
    local Manager = GL.ItemDataManager;

    if (not Manager:isLoaded() and Manager:isEnabled()) then
        Manager:load();
    end

    if (Manager:isLoaded()) then
        -- ADDON_LOADED of a load on demand add-on can still be queued
        local ItemData = _G.Gargul_ItemData;
        if (ItemData and not ItemData.DB) then
            ItemData:_init();
        end

        if (Manager:countItems() > 0) then
            return true;
        end
    end

    if (not ItemPicker._itemDataPromptShown) then
        ItemPicker._itemDataPromptShown = true;
        Manager:promptSetup();
    end

    return false;
end

---@return nil
function ItemPicker:search()
    local text = self:getText();

    if (ItemPicker._Active ~= self or not ItemPicker.isSearchable(text) or strfind(text, "|H", 1, true)) then
        ItemPicker:hideSuggestions();
        return;
    end

    if (not self:itemDataReady()) then
        ItemPicker:hideSuggestions();
        return;
    end

    -- Ask for more than we show, placeholders and duplicate names get dropped
    GL.ItemDataManager:search(text, MAX_RESULTS * 3, function (Results)
        -- The query changed while item info was loading
        if (ItemPicker._Active ~= self or self:getText() ~= text) then
            return;
        end

        self:showSuggestions(self:filterResults(Results));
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

---@param Results table
---@return table
function ItemPicker:filterResults(Results)
    local Filtered, IndexByName = {}, {};

    -- One suggestion per name, picking an item covers every item that has it (see ItemDataManager:keysByName)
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
            elseif (#Filtered < MAX_RESULTS) then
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
local function createPopup(globalName, level)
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
local function hoverSuggestion(Row)
    local Frame = ItemPicker._Suggestions;

    Frame.selectedIndex = Row.itemIndex;
    Frame.List:refresh();

    Frame.tooltipAnchor = "ANCHOR_RIGHT";
    UI:plainItemTooltip(Frame, Row.Item.itemLink);
end

---@param Row table
---@return nil
local function buildSuggestion(Row)
    local size = UI:theme().ItemSearch.iconSize;

    Row.Icon = UI.ItemIcon(Row):size(size, size):point("LEFT", 10, 0);
    Row.Name = UI.Text(Row):point("TOPLEFT", Row.Icon, "TOPRIGHT", 8, 0);
    Row.Name:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
    Row.Summary = UI.Text(Row):size("sm"):color("muted"):point("BOTTOMLEFT", Row.Icon, "BOTTOMRIGHT", 8, 0);
    Row.Summary:SetPoint("RIGHT", Row, "RIGHT", -8, 0);

    Row:HookScript("OnEnter", hoverSuggestion);
    Row:HookScript("OnLeave", function ()
        local Frame = ItemPicker._Suggestions;

        Frame.selectedIndex = 0;
        Frame.List:refresh();
        UI:hideTooltip(Frame);
    end);
end

---@param Row table
---@param Result table { itemID, itemLink, itemName, }
---@param index number
---@return nil
local function fillSuggestion(Row, Result, index)
    local _, link, quality, level, _, _, _, _, equipLocation = GL.GetItemInfo(Result.itemID);

    Row.itemIndex = index;
    Row.selected = index == ItemPicker._Suggestions.selectedIndex;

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
    local Frame = createPopup("GargulItemPickerSuggestions", 100);
    local inset = UI:space(UI:theme().Menu.padding);

    Frame.Results = {};
    Frame.selectedIndex = 0;
    Frame.List = UI.List(Frame)
        :rowHeight(Style.rowHeight)
        :maxRows(Style.rows)
        :rowBuilder(buildSuggestion)
        :rowFiller(fillSuggestion)
        :onRowClick(function (_, Result)
            Frame.picker:receive(Result.itemLink);
        end);
    Frame.List:SetPoint("TOPLEFT", Frame, "TOPLEFT", inset, -inset);
    Frame.List:SetPoint("TOPRIGHT", Frame, "TOPRIGHT", -inset, -inset);

    -- Scrolling moves another item under the mouse without it entering a new row
    Frame.List:HookScript("OnMouseWheel", function (List)
        for _, Row in ipairs(List.Rows) do
            if (Row:IsShown() and Row.isHovered) then
                hoverSuggestion(Row);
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
    local Anchor = self.Anchor;

    Frame.picker = self;
    Frame.Results = Results;
    Frame.selectedIndex = 0;

    for _, Row in ipairs(Frame.List.Rows) do
        Row.isHovered = false;
    end

    Frame:SetScale(Anchor:GetEffectiveScale() / UIParent:GetEffectiveScale());
    Frame:SetWidth(math.max(UI:theme().ItemSearch.width, Anchor:GetWidth()));
    Frame:ClearAllPoints();
    Frame:SetPoint("TOPLEFT", Anchor, "BOTTOMLEFT", self.anchorOffset, -UI:space("xs"));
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

    local Frame = createPopup("GargulItemDataProgressBar", 200);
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
    local Anchor = Picker and (Picker.Options.progressAnchor or Picker.EditBox.frame);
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
