---@type GL
local _, GL = ...;
local L = Gargul_L;

local UI = GL.UI; ---@type UI

--[[ EDITABLE TABLE

    Lines of inputs below a header, each with a remove button, and an add button at the bottom. Every change is
    saved right away. Line.Saved holds the last valid values of a line: whatever is wrong turns red and keeps its
    value from there, a new line is saved once all of it is valid.

    Columns:
    {
        key = "level",
        text = L["Item level"],               -- Header
        help = L["..."],                      -- Optional, "?" badge in the header
        type = "input",                       -- input (default), select or checkbox
        width = 90,                           -- Or grow = true
        placeholder = L["..."],               -- input
        parse = function (text, Line) end,    -- input: the value to save, nil when it's wrong
        clean = function (text) end,          -- input: correct what's typed, e.g. drop characters that can't be used
        unique = true,                        -- input: no two lines can have the same value
        hint = L["..."],                      -- input: what it should be, shown on hover while it's wrong
        options = { { value, text, }, },      -- select
        multiple = true, emptyText = L["..."], -- select, see UI.Select
        customPlaceholder = L["..."],         -- select with multiple: adds an input for values that aren't an option
        parseCustom = function (text) end,    -- Goes with customPlaceholder: the set of values in what's typed
    }

    An entry that's edited somewhere else can only be dragged. It shows a text and a button instead of the columns
    and doesn't count for maxLines:
    { locked = { text = "BR", buttonText = L["..."], onClick = function () end, }, }
]]

-- The game's own open hand
local DRAG_CURSOR = "Interface\\Cursor\\openhand";
local LINE_GAP = "xs";

---@class UIEditTable
local EditTable = {};

--[[ CONTROLS ]]

local Controls = { input = {}, select = {}, checkbox = {}, };

---@param Column table
---@return table
local function controlType(Column)
    return Controls[Column.type or "input"];
end

---@param Table table
---@param Line table
---@param Column table
---@return table
function Controls.input.build(Table, Line, Column)
    local Input = UI.Input(Line):placeholder(Column.placeholder);

    Input:onChange(function (_, text)
        local cleaned = Column.clean and Column.clean(text) or text;

        if (cleaned ~= text) then
            Input:text(cleaned);
        end

        Table:save(Line);
    end);
    Input:onSubmit(function ()
        Input:clearFocus();
    end);
    Input:onBlur(function ()
        -- The focus may only be moving to another input on this line
        C_Timer.After(0, function ()
            Table:lineLeft(Line);
        end);
    end);

    return Input;
end

function Controls.input.get(Input) return Input:getText(); end
function Controls.input.set(Input, value) Input:text(value); end

---@param Table table
---@param Line table
---@param Column table
---@return table
function Controls.select.build(Table, Line, Column)
    local Select = UI.Select(Line);

    if (Column.multiple) then
        Select:multiple(Column.emptyText);
    end

    if (Column.parseCustom) then
        Select:customValues(Column.customPlaceholder, Column.parseCustom);
    end

    return Select:options(Column.options):onChange(function ()
        Table:save(Line);
    end);
end

function Controls.select.get(Select) return Select:getValue(); end
function Controls.select.set(Select, value) Select:value(value); end

---@param Table table
---@param Line table
---@return table
function Controls.checkbox.build(Table, Line)
    return UI.Checkbox(Line):onChange(function ()
        Table:save(Line);
    end);
end

function Controls.checkbox.get(Checkbox) return Checkbox:isChecked(); end
function Controls.checkbox.set(Checkbox, value) Checkbox:checked(value); end

--[[ SETUP ]]

--- Set once, before the items
---
---@param Columns table[] See the top of this file
---@return table
function EditTable:columns(Columns)
    self.Columns = Columns;

    for _, Column in ipairs(Columns) do
        local Cell = Column.help and UI.Row(self.Header):gap("xs") or self.Header;
        local Label = UI.Text(Cell):text(Column.text):size("sm"):color("muted");

        if (Column.help) then
            UI.Help(Cell):tooltip(Column.help);
        end

        self:sizeCell(Column.help and Cell or Label, Column);
    end

    -- As wide as the remove buttons, so columns behind a growing one line up
    self.HeaderEnd = UI.Spacer(self.Header):grow(false);

    return self;
end

---@param text string For the button that adds a line
---@return table
function EditTable:addText(text)
    self.AddButton:text(text);

    return self;
end

--- Give every line a handle to drag it to another spot. Set once, before the items
---
---@param tooltip string Shown on the handles
---@return table
function EditTable:sortable(tooltip)
    self.sortTooltip = tooltip;

    -- As wide as the handles, so the columns line up
    self.HeaderStart = UI.Spacer(self.Header):grow(false);
    self.Header:add(self.HeaderStart, 1);

    return self:refreshAround();
end

---@param count number
---@return table
function EditTable:maxLines(count)
    self.maxLinesValue = count;

    return self:refreshAround();
end

--- Called with (Table, Entries) after every change, with the valid values of every line: { { [key] = value, }, }
---
---@param handler function|nil
---@return table
function EditTable:onChange(handler)
    self.onChangeHandler = handler;

    return self;
end

---@param Cell table
---@param Column table
---@return nil
function EditTable:sizeCell(Cell, Column)
    if (Column.grow) then
        Cell:grow(true, 0);
    else
        Cell:width(Column.width);
    end
end

--[[ VALIDATION ]]

---@param Line table
---@return boolean
function EditTable:isLocked(Line)
    return Line.Saved ~= nil and Line.Saved.locked ~= nil;
end

--- Whether another line was saved with this value
---
---@param Line table
---@param Column table
---@param value any
---@return boolean
function EditTable:isTaken(Line, Column, value)
    for _, Other in ipairs(self.Lines) do
        if (Other ~= Line and Other.Saved and Other.Saved[Column.key] == value) then
            return true;
        end
    end

    return false;
end

--- Read a line and mark what's wrong
---
---@param Line table
---@return table, boolean The valid values, and whether that's all of them
function EditTable:validate(Line)
    if (self:isLocked(Line)) then
        return Line.Saved, true;
    end

    local Values = {};
    local isComplete = true;

    for _, Column in ipairs(self.Columns) do
        local Control = Line.Controls[Column.key];
        local value = controlType(Column).get(Control);

        if (controlType(Column) == Controls.input) then
            local text = strtrim(value);
            value = text;

            if (Column.parse) then
                value = Column.parse(text, Line);
            end

            if (value ~= nil and Column.unique and self:isTaken(Line, Column, value)) then
                value = nil;
            end

            -- What isn't filled in yet on a new line isn't wrong yet
            local isWrong = value == nil and (text ~= "" or Line.Saved ~= nil or Line.isLeft == true);
            Control:invalid(isWrong):tooltip(isWrong and Column.hint or nil);
            isComplete = isComplete and value ~= nil;
        end

        Values[Column.key] = value;
    end

    return Values, isComplete;
end

--- Take over the valid values of a line, the others stay as they were
---
---@param Line table
---@return nil
function EditTable:commit(Line)
    local Values, isComplete = self:validate(Line);

    if (not Line.Saved and not isComplete) then
        return;
    end

    for key, value in pairs(Line.Saved or {}) do
        if (Values[key] == nil) then
            Values[key] = value;
        end
    end

    Line.Saved = Values;
end

---@param Edited? table The line that changed
---@return nil
function EditTable:save(Edited)
    -- First, so the value it gives up is free for the other lines
    if (Edited) then
        self:commit(Edited);
    end

    local Entries = {};
    for _, Line in ipairs(self.Lines) do
        if (Line ~= Edited) then
            self:commit(Line);
        end

        if (Line.Saved) then
            table.insert(Entries, Line.Saved);
        end
    end

    -- Refilling the lines while typing would move the cursor
    self.isSaving = true;
    if (self.onChangeHandler) then
        -- After an error items() still has to work
        xpcall(function ()
            self.onChangeHandler(self, Entries);
        end, geterrorhandler());
    end
    self.isSaving = false;
end

--- Nothing was typed on this line yet
---
---@param Line table
---@return boolean
function EditTable:isBlank(Line)
    for _, Column in ipairs(self.Columns) do
        if (controlType(Column) == Controls.input and strtrim(Line.Controls[Column.key]:getText()) ~= "") then
            return false;
        end
    end

    return true;
end

--- The player is done with a new line, so whatever is still empty is wrong now
---
---@param Line table
---@return nil
function EditTable:lineLeft(Line)
    if (Line.Saved or not Line:IsShown() or self:isBlank(Line)) then
        return;
    end

    for _, Control in pairs(Line.Controls) do
        if (Control.hasFocus) then
            return;
        end
    end

    Line.isLeft = true;
    self:validate(Line);
end

--[[ LINES ]]

---@param index number
---@return table
function EditTable:line(index)
    local Line = self.Pool[index];

    if (Line) then
        return Line;
    end

    Line = UI.Row(self.LineStack):gap("sm");
    Line.Controls = {};
    self.Pool[index] = Line;

    if (self.sortTooltip) then
        Line.Handle = self:buildHandle(Line);
    end

    for _, Column in ipairs(self.Columns) do
        local Control = controlType(Column).build(self, Line, Column);

        self:sizeCell(Control, Column);
        Line.Controls[Column.key] = Control;
    end

    Line.Remove = UI.Button(Line):glyph("close"):variant("ghost"):tooltip(L["Remove"]):onClick(function ()
        self:removeLine(Line);
    end);

    return Line;
end

--- What a line shows right now, including what isn't valid
---
---@param Line table
---@return table
function EditTable:lineState(Line)
    local Shown = {};

    for _, Column in ipairs(self.Columns) do
        Shown[Column.key] = controlType(Column).get(Line.Controls[Column.key]);
    end

    return { Shown = Shown, Saved = Line.Saved, isLeft = Line.isLeft, };
end

--- Swap the columns of a line for the text and button of a locked entry, or back
---
---@param Line table
---@return nil
function EditTable:refreshLocked(Line)
    local isLocked = self:isLocked(Line);

    if (isLocked and not Line.LockedCell) then
        Line.LockedCell = UI.Row(Line):padding(0, "md"):grow(true, 0);
        Line.LockedText = UI.Text(Line.LockedCell):grow():tooltipWhenCut();
        Line.LockedButton = UI.Button(Line);
    end

    for _, Control in pairs(Line.Controls) do
        Control:shown(not isLocked);
    end
    Line.Remove:shown(not isLocked);

    if (Line.LockedCell) then
        Line.LockedCell:shown(isLocked);
        Line.LockedButton:shown(isLocked);
    end

    if (isLocked) then
        local Locked = Line.Saved.locked;

        Line.LockedText:text(Locked.text);
        Line.LockedButton:text(Locked.buttonText):onClick(Locked.onClick);
    end
end

---@param index number
---@param State table { Shown, Saved, isLeft, }
---@return table
function EditTable:fillLine(index, State)
    local Line = self:line(index);

    Line.Saved, Line.isLeft = State.Saved, State.isLeft;
    for _, Column in ipairs(self.Columns) do
        controlType(Column).set(Line.Controls[Column.key], State.Shown[Column.key]);
    end
    self:refreshLocked(Line);

    self.Lines[index] = Line;

    return Line:shown(true);
end

---@param States table[]
---@return nil
function EditTable:fillLines(States)
    self.Lines = {};

    for index, State in ipairs(States) do
        self:fillLine(index, State);
    end

    for index = #States + 1, #self.Pool do
        self.Pool[index]:shown(false);
    end

    for _, Line in ipairs(self.Lines) do
        self:validate(Line);
    end

    self:refreshAround();
end

--- Show these values, lines that weren't saved yet stay at the bottom. Does nothing during onChange.
---
---@param Entries table[] { { [key] = value, }, }
---@return table
function EditTable:items(Entries)
    if (self.isSaving) then
        return self;
    end

    local States = {};

    for _, Entry in ipairs(Entries) do
        table.insert(States, { Shown = Entry, Saved = Entry, });
    end

    for _, Line in ipairs(self.Lines) do
        if (not Line.Saved) then
            table.insert(States, self:lineState(Line));
        end
    end

    self:fillLines(States);

    return self;
end

--- Add an empty line, or go back to the one that's still empty
---
---@return nil
function EditTable:addLine()
    local Target;

    for _, Line in ipairs(self.Lines) do
        if (not Line.Saved and self:isBlank(Line)) then
            Target = Line;
        end
    end

    if (not Target) then
        Target = self:fillLine(#self.Lines + 1, { Shown = {}, });
        self:validate(Target);
        self:refreshAround();
    end

    for _, Column in ipairs(self.Columns) do
        if (controlType(Column) == Controls.input) then
            Target.Controls[Column.key]:focus();
            return;
        end
    end
end

---@param Removed table
---@return nil
function EditTable:removeLine(Removed)
    local States = {};

    for _, Line in ipairs(self.Lines) do
        -- The lines below move up, the cursor would end up on another one
        for _, Control in pairs(Line.Controls) do
            if (Control.hasFocus) then
                Control:clearFocus();
            end
        end

        if (Line ~= Removed) then
            table.insert(States, self:lineState(Line));
        end
    end

    self:fillLines(States);
    self:save();
end

--[[ SORTING ]]

---@param Line table
---@return table
function EditTable:buildHandle(Line)
    local Handle = UI.Button(Line):glyph("menu"):variant("handle"):width(UI:theme().EditTable.handleWidth);

    Handle:tooltip(function ()
        if (not self.Dragged) then
            UI:showTooltip(Handle, self.sortTooltip);
        end
    end);
    Handle:onEnter(function ()
        SetCursor(DRAG_CURSOR);
    end);
    Handle:onLeave(function ()
        if (not self.Dragged) then
            ResetCursor();
        end
    end);

    Handle:HookScript("OnMouseDown", function (_, mouseButton)
        if (mouseButton == "LeftButton") then
            self:startDrag(Line);
        end
    end);
    Handle:HookScript("OnMouseUp", function (_, mouseButton)
        if (mouseButton == "LeftButton") then
            self:stopDrag();
        end
    end);
    Handle:HookScript("OnHide", function ()
        if (self.Dragged == Line) then
            self:stopDrag();
        end
    end);

    return Handle;
end

---@param Line table
---@return nil
function EditTable:startDrag(Line)
    self.Dragged, self.isMoved = Line, false;

    UI:hideTooltip(Line.Handle);
    Line:SetAlpha(UI:theme().EditTable.draggedAlpha);
    Line.Handle:SetScript("OnUpdate", function ()
        self:drag();
    end);
end

--- The dragged line takes the spot under the cursor right away
---
---@return nil
function EditTable:drag()
    -- Other widgets under the cursor can change it
    SetCursor(DRAG_CURSOR);

    local target = self:dropIndex();
    for index, Line in ipairs(self.Lines) do
        if (Line == self.Dragged) then
            if (index ~= target) then
                self:moveLine(index, target);
            end

            return;
        end
    end
end

---@return nil
function EditTable:stopDrag()
    local Line = self.Dragged;

    if (not Line) then
        return;
    end

    self.Dragged = nil;
    Line.Handle:SetScript("OnUpdate", nil);
    Line:SetAlpha(1);

    if (not Line.Handle.isHovered) then
        ResetCursor();
    end

    if (self.isMoved) then
        self:save();
    end
end

--- The spot under the cursor, all lines are equally tall
---
---@return number
function EditTable:dropIndex()
    local _, y = GetCursorPosition();
    local distance = self.LineStack:GetTop() - y / self.LineStack:GetEffectiveScale();
    local index = math.floor(distance / (self.Dragged:GetHeight() + UI:space(LINE_GAP))) + 1;

    return math.max(1, math.min(index, #self.Lines));
end

--- Moves the line itself instead of its values, so whatever is being typed stays as it is
---
---@param from number
---@param to number
---@return nil
function EditTable:moveLine(from, to)
    local Line = table.remove(self.Lines, from);

    table.insert(self.Lines, to, Line);
    table.insert(self.Pool, to, table.remove(self.Pool, from));
    self.LineStack:add(Line, to);
    self.isMoved = true;
end

--- The header, the drag handles and the add button
---
---@return table
function EditTable:refreshAround()
    local First = self.Lines[1];
    local count = 0;

    for _, Line in ipairs(self.Lines) do
        count = count + (self:isLocked(Line) and 0 or 1);
    end

    self.Header:shown(First ~= nil);
    self.AddButton:enabled(not self.maxLinesValue or count < self.maxLinesValue);

    if (self.sortTooltip) then
        local canSort = #self.Lines > 1;

        self.HeaderStart:shown(canSort);
        for _, Line in ipairs(self.Lines) do
            Line.Handle:shown(canSort);
        end

        if (First) then
            self.HeaderStart:width((First.Handle:naturalSize()));
        end
    end

    if (First) then
        self.HeaderEnd:width((First.Remove:naturalSize()));
    end

    return self;
end

--- A table the player can edit: UI.EditTable(Parent):columns({ ... }):addText(L["Add"]):onChange(fn):items(Entries)
---
---@param Parent Frame
---@return table
function UI.EditTable(Parent)
    local Frame = UI.Stack(Parent):gap("xs");

    UI:mix(Frame, EditTable);
    Frame.Columns, Frame.Lines, Frame.Pool = {}, {}, {};
    Frame.Header = UI.Row(Frame):gap("sm");
    Frame.LineStack = UI.Stack(Frame):gap(LINE_GAP);
    Frame.Footer = UI.Row(Frame):gap("sm");
    Frame.AddButton = UI.Button(Frame.Footer):onClick(function ()
        Frame:addLine();
    end);
    Frame.Header:shown(false);

    return Frame;
end
