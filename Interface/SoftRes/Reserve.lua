local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.SoftRes = GL.Interface.SoftRes or {};

local UI = GL.UI; ---@type UI
local DB = GL.DB; ---@type DB
local SoftRes = GL.SoftRes; ---@type SoftRes
local Session = GL.SoftResSession; ---@type SoftResSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_SoftResReserve_Window";

--- Your own reserves during a session. Changes are saved right away, the host has the last word
---
---@class SoftResReserve
---@field Window table|nil
---@field isSaving boolean Waiting for the host's answer
local Reserve = {
    isVisible = false,
    isSaving = false,
    Window = nil,
};

GL.Interface.SoftRes.Reserve = Reserve; ---@type SoftResReserve

--[[ WINDOW ]]

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Reserve:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().SoftRes;
    local Window = UI.Window("SoftReserveReserve", GLOBAL_NAME):title(L["My reserves"]):icon("Interface\\AddOns\\Gargul\\Assets\\Icons\\softres"):width(Style.reserveWidth);
    Window:scaleSetting("SoftRes.scale");
    Window:onThemeChange(function ()
        self:refresh();
    end);
    self.Window = Window;

    Window:escape();
    Window:onHidden(function ()
        self:handleHide();
    end);

    local Body = Window.Body;
    local Header = UI.Card(Body, "vertical"):padding("md", "lg"):gap("sm");
    local TitleRow = UI.Row(Header):gap("sm");
    self.State = UI.Text(TitleRow):font("bold"):size("lg"):grow();
    self.UsedChip = UI.Chip(TitleRow);
    self.Host = UI.Text(Header):size("sm"):color("muted");
    self.Note = UI.Text(Header):wrap(true);

    self.ItemInput = UI.Input(Body):placeholder(L["Add an item: name, ID or shift-click"]);
    self.ItemPicker = GL.Interface.ItemPicker:attach(self.ItemInput, {
        autoSelect = true,
        requireFocus = true,
        onSelect = function (itemID)
            self:add(itemID);
        end,
    });

    local height = Style.reserveRows * UI:theme().List.itemRowHeight + UI:theme().List.padding * 2;
    local Holder = CreateFrame("Frame", nil, Body);
    UI:adopt(Holder, Body):height(height);
    self.List = UI.List(Holder)
        :rowHeight(UI:theme().List.itemRowHeight)
        :maxRows(Style.reserveRows)
        :minHeight(height)
        :rowBuilder(function (Row)
            self:buildRow(Row);
        end)
        :rowFiller(function (Row, Item)
            self:fillRow(Row, Item);
        end)
        :onRowClick(function (_, Item)
            HandleModifiedItemClick(Item.link);
        end)
        :rowTooltip(function (Row, Item)
            UI:plainItemTooltip(Row, Item.link);
        end);
    self.List:SetPoint("TOPLEFT", Holder, "TOPLEFT");
    self.List:SetPoint("TOPRIGHT", Holder, "TOPRIGHT");

    self.Status = UI.Text(Body):wrap(true);

    -- For whoever outranks the host
    self.LeaderRow = UI.Row(Body):gap("sm");
    self.TakeOverButton = UI.Button(self.LeaderRow):text(L["Take over"]):grow(true, 0):onClick(function ()
        GL.Interface.SoftRes.Overview:askTakeOver(function ()
            self:close();
            SoftRes:drawOverview(); -- Has the buttons to run it
        end);
    end):tooltip(L["Everyone keeps what they reserved, players send their reserves to you from now on"]);
    self.ImportButton = UI.Button(self.LeaderRow):text(L["Import"]):grow(true, 0):onClick(function ()
        self:close();
        GL.Interface.SoftRes.Importer:draw();
    end):tooltip(L["Ends this session: import other soft-reserves or start a new session"]);

    local Footer = UI.Row(Body):gap("sm");
    self.AllButton = UI.Button(Footer):text(L["All reserves"]):grow(true, 0):onClick(function ()
        SoftRes:drawOverview();
    end);
    UI.Button(Footer):text(L["Close"]):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

---@param Row table
---@return nil
function Reserve:buildRow(Row)
    local Style = UI:theme().SoftRes;

    Row.Icon = UI.ItemIcon(Row):size(UI:theme().List.itemIconSize, UI:theme().List.itemIconSize);
    Row.Icon:SetPoint("LEFT", Row, "LEFT", 8, 0);
    Row.Name = UI.Text(Row):size(Style.nameSize);
    Row.Sub = UI.Text(Row):size(Style.itemNoteSize):color("muted");
    Row.Remove = UI.Button(Row):variant("ghost"):glyph("close"):size(Style.buttonSize, Style.buttonSize):tooltip(L["Remove this item"]):onClick(function ()
        self:remove(Row.itemIndex);
    end);
    Row.Remove:SetPoint("RIGHT", Row, "RIGHT", -8, 0);
end

---@param Row table
---@param Item table { itemID, link, sub, index, }
---@return nil
function Reserve:fillRow(Row, Item)
    Row.itemIndex = Item.index;
    Row.Icon:item(Item.itemID);
    Row.Name:text(Item.link);
    Row.Sub:text(Item.sub);
    Row.Remove:shown(Session:isOpen()):enabled(not self.isSaving);

    UI:placeLines(Row, Item.sub ~= "", { After = Row.Icon, Before = Row.Remove, });
end

--[[ CHANGES ]]

---@param itemID number
---@return nil
function Reserve:add(itemID)
    local Items = GL:cloneTable(Session:itemsOf(Session:ownName()));

    table.insert(Items, itemID);
    self:save(Items);
end

---@param index number
---@return nil
function Reserve:remove(index)
    local Items = GL:cloneTable(Session:itemsOf(Session:ownName()));

    table.remove(Items, index);
    self:save(Items);
end

---@param Items number[]
---@return nil
function Reserve:save(Items)
    if (self.isSaving) then
        return;
    end

    -- We know the rules too, no need to bother the host
    local Reason = Session:refusal(Session:ownName(), Items);
    if (Reason) then
        self:setStatus(Session:reasonText(Reason), "danger");
        return;
    end

    self.isSaving = true;
    self:setStatus(L["Saving..."], "muted");
    self:refresh();

    Session:requestReserves(Items, function (success, Why)
        self.isSaving = false;
        self:setStatus(success and L["Saved"] or Session:reasonText(Why), success and "success" or "danger");
        self:refresh();
    end);
end

---@param message string
---@param color string A theme color key
---@return nil
function Reserve:setStatus(message, color)
    if (self.Window) then
        self.Status:text(message):color(color):shown(message ~= "");
        UI:flush();
    end
end

--[[ REFRESHING ]]

--- The time that's left, counts down while the session has a timer
---
---@return nil
function Reserve:refreshState()
    self.State:text(Session:stateText());

    if (not Session:isOpen() or Session:secondsLeft() <= 0) then
        GL:cancelTimer("SoftResReserveState");
    elseif (not GL.Timers.SoftResReserveState) then
        GL:interval(1, "SoftResReserveState", function ()
            self:refreshState();
        end);
    end
end

---@return nil
function Reserve:refresh()
    local State = Session:current();

    if (not self.isVisible) then
        return;
    end

    -- The session was closed or replaced by a list without one, or we're no longer in the host's group
    if (not State or not Session:isHostHere()) then
        self:close();
        return;
    end

    local isOpen = Session:isOpen();
    local Items = Session:itemsOf(Session:ownName());
    local limit = SoftRes:reserveLimitFor(Session:ownName());

    self:refreshState();
    self.UsedChip:text(("%d/%d"):format(#Items, limit)):variant(#Items >= limit and "success" or "prio");
    self.Host:text((L["Host: %s"]):format(GL:formatPlayerName(State.host, { colorize = true, })));
    self.Note:text(State.note or ""):shown(not GL:empty(State.note));
    self.ItemInput:shown(isOpen):enabled(not self.isSaving);
    self.AllButton:shown(not DB:get("SoftRes.MetaData.partial"));
    self.LeaderRow:shown(Session:canReplace());
    self.TakeOverButton:shown(Session:canTakeOver());
    self.List:emptyText(isOpen and L["Nothing reserved yet, add an item above"] or L["You didn't reserve anything"]);

    local Rows = {};
    for index, itemID in ipairs(Items) do
        local _, link, _, level, _, _, _, _, equipLocation = GL.GetItemInfo(itemID);

        table.insert(Rows, {
            index = index,
            itemID = itemID,
            link = link or ("item:%s"):format(itemID),
            sub = link and UI:itemSummary({ link = link, inventoryType = equipLocation, level = level, }) or "",
        });
    end
    self.List:items(Rows);
    UI:flush();
end

--- Refresh once our items are loaded
---
---@return nil
function Reserve:load()
    Session:withLinks(Session:itemsOf(Session:ownName()), function ()
        self:refresh();
    end);
end

--[[ PUBLIC ]]

---@return nil
function Reserve:open()
    if (not Session:isHostHere()) then
        SoftRes:draw();
        return;
    end

    local Window = self:window();

    if (not self.isVisible) then
        self.isVisible = true;

        for listener, event in pairs({
            SoftResReserveImportedListener = "GL.SOFTRES_IMPORTED",
            SoftResReserveChangedListener = "GL.SOFTRES_CHANGED",
            SoftResReserveRosterListener = "GL.GROUP_ROSTER_UPDATE_THROTTLED",
        }) do
            GL.Events:register(listener, event, function ()
                self:load();
            end);
        end

        self:setStatus("", "muted");
    end

    Window:Show();
    Window:Raise();
    self:refresh();
    self:load();
end

---@return nil
function Reserve:handleHide()
    self.isVisible = false;
    GL.Events:unregister("SoftResReserveImportedListener");
    GL.Events:unregister("SoftResReserveChangedListener");
    GL.Events:unregister("SoftResReserveRosterListener");
    GL:cancelTimer("SoftResReserveState");
    self.ItemPicker:release();
    UI:hideTooltip();
end

---@return nil
function Reserve:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
