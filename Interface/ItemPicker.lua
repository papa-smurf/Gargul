local L = Gargul_L;

---@type GL
local _, GL = ...;

--[[ CONSTANTS ]]
local SEARCH_TIMER_ID = "ItemPickerSearch";
local HIDE_SUGGESTIONS_TIMER_ID = "ItemPickerHideSuggestions";
local HIDE_PROGRESS_TIMER_ID = "ItemPickerHideProgress";
local SEARCH_DELAY = .7;
local MAX_RESULTS = 10;
local ROW_HEIGHT = 20;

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
--- Options:
---   label         Label above the input
---   width         Width of the input, defaults to 200
---   autoSelect    Picking an item (suggestion, Enter, shift-click, drop) calls onSelect and clears the input.
---                 Otherwise the item link is put in the input, like typing it.
---   onSelect      fun(itemID, itemLink)
---   progressAnchor Frame the item data progress bar shows above, defaults to the input
---   groupByName   Show one suggestion per item name, for when picking an item covers every item with its name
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

    EditBox:SetCallback("OnTextChanged", function ()
        Picker:onTextChanged();
    end);

    -- Enter, but also dropping an item on the input (AceGUI fills in the link and fires OnEnterPressed)
    EditBox:SetCallback("OnEnterPressed", function (_, _, text)
        Picker:onEnterPressed(text);
    end);

    -- Pooled AceGUI widgets keep their scripts, so hook every editbox once and look up its current picker
    local editbox = EditBox.editbox;
    editbox.gargulItemPicker = Picker;
    if (not editbox.gargulItemPickerHooked) then
        editbox.gargulItemPickerHooked = true;

        editbox:HookScript("OnKeyDown", function (self, key)
            if (self.gargulItemPicker) then
                self.gargulItemPicker:onKeyDown(key);
            end
        end);

        editbox:HookScript("OnEditFocusLost", function (self)
            if (self.gargulItemPicker) then
                GL:after(.2, HIDE_SUGGESTIONS_TIMER_ID, function ()
                    ItemPicker:hideSuggestions();
                end);
            end
        end);
    end

    Parent:AddChild(EditBox);

    ItemPicker._Active = Picker;

    if (not self._progressCallback) then
        self._progressCallback = function (progress, done)
            self:updateProgress(progress);

            if (done) then
                GL:after(3, HIDE_PROGRESS_TIMER_ID, function ()
                    self:hideProgress();
                end);
            end
        end;
        GL.ItemDataManager:onProgress(self._progressCallback);
    end

    return Picker;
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
    if (ItemPicker:suggestionsVisible() and Suggestions.selectedIndex > 0) then
        local Button = Suggestions.Buttons[Suggestions.selectedIndex];
        if (Button and Button.result) then
            self:receive(Button.result.itemLink);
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

    local count = #Suggestions.Buttons;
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
    end);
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
    local Filtered, SeenNames = {}, {};

    for _, Result in ipairs(Results or {}) do
        local name = Result.itemName;
        if (#Filtered >= MAX_RESULTS) then
            break;
        end

        if (not ItemPicker.isPlaceholderName(name)
            and not (self.Options.groupByName and name and SeenNames[name])
        ) then
            SeenNames[name or ""] = true;
            tinsert(Filtered, Result);
        end
    end

    return Filtered;
end

--[[ SUGGESTIONS ]]

---@return boolean
function ItemPicker:suggestionsVisible()
    local Suggestions = ItemPicker._Suggestions;

    return Suggestions ~= nil and Suggestions:IsShown() and #Suggestions.Buttons > 0;
end

---@return table
function ItemPicker:suggestionsFrame()
    if (ItemPicker._Suggestions) then
        return ItemPicker._Suggestions;
    end

    local Frame = CreateFrame("Frame", "GargulItemPickerSuggestions", UIParent, "BackdropTemplate");
    Frame:SetSize(240, 200);
    Frame:SetFrameStrata("TOOLTIP");
    Frame:SetFrameLevel(100);
    Frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11, },
    });
    Frame:SetBackdropColor(0, 0, 0, 1);
    Frame:Hide();

    local ScrollFrame = CreateFrame("ScrollFrame", "GargulItemPickerSuggestionsScroll", Frame, "UIPanelScrollFrameTemplate");
    ScrollFrame:SetPoint("TOPLEFT", 10, -10);
    ScrollFrame:SetPoint("BOTTOMRIGHT", -30, 10);

    local Content = CreateFrame("Frame", nil, ScrollFrame);
    Content:SetSize(200, 1);
    ScrollFrame:SetScrollChild(Content);

    Frame.Content = Content;
    Frame.Buttons = {};
    Frame.selectedIndex = 0;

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
    local Content = Frame.Content;

    for _, Button in ipairs(Frame.Buttons) do
        Button:Hide();
        Button:SetParent(nil);
    end
    Frame.Buttons = {};
    Frame.selectedIndex = 0;

    for i, Result in ipairs(Results) do
        local Button = CreateFrame("Button", nil, Content);
        Button:SetSize(200, ROW_HEIGHT);
        Button:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT);
        Button.result = Result;

        local Icon = Button:CreateTexture(nil, "ARTWORK");
        Icon:SetSize(16, 16);
        Icon:SetPoint("LEFT", 2, 0);
        Icon:SetTexture(Result.itemID and select(5, GL.GetItemInfoInstant(Result.itemID)) or nil);

        local Text = Button:CreateFontString(nil, "OVERLAY", "GameFontNormal");
        Text:SetPoint("LEFT", Icon, "RIGHT", 4, 0);
        Text:SetPoint("RIGHT", -2, 0);
        Text:SetJustifyH("LEFT");
        Text:SetWordWrap(false);
        Text:SetText(Result.itemLink or Result.itemName);

        local Highlight = Button:CreateTexture(nil, "BACKGROUND");
        Highlight:SetAllPoints();
        Highlight:SetColorTexture(1, 1, 1, .2);
        Highlight:Hide();
        Button.Highlight = Highlight;

        Button:SetScript("OnClick", function ()
            self:receive(Result.itemLink);
        end);

        Button:SetScript("OnEnter", function ()
            Frame.selectedIndex = i;
            ItemPicker:highlightSuggestion();

            if (Result.itemLink) then
                GameTooltip:SetOwner(Frame, "ANCHOR_RIGHT");
                GameTooltip:SetHyperlink(Result.itemLink);
                GameTooltip:Show();
            end
        end);

        Button:SetScript("OnLeave", function ()
            Frame.selectedIndex = 0;
            ItemPicker:highlightSuggestion();
            GameTooltip:Hide();
        end);

        tinsert(Frame.Buttons, Button);
    end

    Content:SetHeight(math.max(1, #Results * ROW_HEIGHT));

    Frame:ClearAllPoints();
    Frame:SetPoint("TOPLEFT", self.EditBox.editbox, "BOTTOMLEFT", -6, -2);
    Frame:Show();
end

---@return nil
function ItemPicker:hideSuggestions()
    local Frame = ItemPicker._Suggestions;
    if (not Frame) then
        return;
    end

    Frame:Hide();
    Frame.selectedIndex = 0;
end

---@return nil
function ItemPicker:highlightSuggestion()
    local Frame = ItemPicker._Suggestions;
    if (not Frame) then
        return;
    end

    for i, Button in ipairs(Frame.Buttons) do
        Button.Highlight:SetShown(i == Frame.selectedIndex);
    end
end

--[[ ITEM DATA POPULATION PROGRESS ]]

--- Plain frame + texture instead of BackdropTemplate, whose async OnBackdropLoaded delays rendering.
--- See https://warcraft.wiki.gg/wiki/UIOBJECT_StatusBar
---
---@param progress number 0-100
---@return nil
function ItemPicker:updateProgress(progress)
    if (not ItemPicker._Progress) then
        local Frame = CreateFrame("Frame", "GargulItemDataProgressBar", UIParent);
        Frame:SetSize(400, 20);
        Frame:SetFrameStrata("TOOLTIP");
        Frame:SetFrameLevel(200);

        local Background = Frame:CreateTexture(nil, "BACKGROUND");
        Background:SetAllPoints();
        Background:SetColorTexture(0, 0, 0, .8);

        local Border = Frame:CreateTexture(nil, "BORDER");
        Border:SetPoint("TOPLEFT", -1, 1);
        Border:SetPoint("BOTTOMRIGHT", 1, -1);
        Border:SetColorTexture(0, 0, 0, 1);

        local Bar = CreateFrame("StatusBar", nil, Frame);
        Bar:SetPoint("TOPLEFT", 1, -1);
        Bar:SetPoint("BOTTOMRIGHT", -1, 1);
        Bar:SetStatusBarTexture("Interface/AddOns/Gargul/Assets/Textures/timer-bar");
        Bar:SetStatusBarColor(.3, .6, 1, .9);
        Bar:SetMinMaxValues(0, 100);
        Bar:SetValue(0);

        local Text = Bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline");
        Text:SetPoint("CENTER", Bar, "CENTER", 0, 0);

        Frame.Bar = Bar;
        Frame.Text = Text;
        ItemPicker._Progress = Frame;
    end

    local Frame = ItemPicker._Progress;
    GL:cancelTimer(HIDE_PROGRESS_TIMER_ID);

    -- Above the active picker's anchor, top-center of the screen when there's nothing to anchor to
    local Picker = ItemPicker._Active;
    local Anchor = Picker and (Picker.Options.progressAnchor or Picker.EditBox.frame);
    local left = Anchor and Anchor:IsVisible() and Anchor:GetLeft();
    local top = Anchor and Anchor:IsVisible() and Anchor:GetTop();

    Frame:ClearAllPoints();
    if (left and top) then
        Frame:SetWidth(math.max(200, Anchor:GetWidth()));
        Frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, top + 4);
    else
        Frame:SetWidth(400);
        Frame:SetPoint("TOP", UIParent, "TOP", 0, -20);
    end

    Frame.Bar:SetValue(progress);
    Frame.Text:SetText((L["Populating item database... %d%%"]):format(progress));
    Frame:Show();
end

---@return nil
function ItemPicker:hideProgress()
    if (ItemPicker._Progress) then
        ItemPicker._Progress:Hide();
    end
end
