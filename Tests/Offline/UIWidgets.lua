--[[
    Offline tests for the shared UI widgets, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/UIWidgets.lua

    Loads the real UI library against fake frames. Covers dragging scrollbars, tabs, dropdowns (refilling, long
    lists and picking several options), lists, the editable table, what windows share and the error on a settings
    page. Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

local failures = 0;
local function check(condition, message)
    if (not condition) then
        failures = failures + 1;
        print("FAIL: " .. message);
    end
end

local function equals(actual, expected, message)
    check(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
end

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local newFrame, run = Frames.new, Frames.run;
local GL = Frames.start(ROOT);

local UI = GL.UI;
local Window = newFrame("Frame", UIParent);

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--- Put the cursor this far below the top of a frame
local function cursorAt(y)
    Frames.cursorY = 1000 - y;
end

local function numbers(count)
    local Items = {};
    for index = 1, count do Items[index] = index; end

    return Items;
end

local function options(...)
    local Options = {};
    for _, value in ipairs({ ... }) do table.insert(Options, { value = value, text = "Option " .. value, }); end

    return Options;
end

--[[ SCROLLBAR ]]

test("Dragging the scrollbar scrolls the list", function ()
    local List = UI.List(Window):rowBuilder(function () end):rowFiller(function () end):maxRows(10):items(numbers(30));
    local Bar = List.ScrollBar;

    check(Bar:IsShown(), "shown when there are more rows");

    local thumbHeight, top = Bar:thumb();
    equals(top, 0, "starts at the top");

    cursorAt(5);
    run(Bar, "OnMouseDown", "LeftButton");
    equals(List.offset, 0, "grabbing the thumb doesn't move it");

    cursorAt(5 + (Bar:GetHeight() - thumbHeight) / 2);
    run(Bar, "OnUpdate");
    equals(List.offset, 10, "halfway");

    cursorAt(5000);
    run(Bar, "OnUpdate");
    equals(List.offset, 20, "never past the end");

    run(Bar, "OnMouseUp");
    cursorAt(0);
    run(Bar, "OnUpdate");
    equals(List.offset, 20, "stops after letting go");
end);

test("A list only takes the mouse wheel when it has something to scroll", function ()
    local List = UI.List(Window):rowBuilder(function () end):rowFiller(function () end):maxRows(10):items(numbers(5));
    check(not List:IsMouseWheelEnabled(), "everything fits, the page around it scrolls");

    List:items(numbers(30));
    check(List:IsMouseWheelEnabled(), "more than fits, the list scrolls");

    List:collapsed(true);
    check(not List:IsMouseWheelEnabled(), "not while collapsed");
end);

test("Rows can be taller than the rest, a scrolling list keeps room for them", function ()
    local List = UI.List(Window):rowBuilder(function () end):rowFiller(function () end):rowHeight(20):maxRows(4)
        :rowHeightFor(function (Item) return Item % 3 == 0 and 32 or nil; end)
        :items(numbers(4));
    local padding = UI:theme().List.padding;

    equals(List.Rows[3]:GetHeight(), 32, "a taller row");
    equals(List.Rows[4]:GetHeight(), 20, "the rest keep their height");
    equals(List.contentHeight, padding * 2 + 20 * 3 + 32, "the list fits them");

    List:items(numbers(10));
    equals(List.contentHeight, padding * 2 + 20 * 4 + 12 * 3, "scrolling: room for the 3 taller rows that fit at once");
    List:scrollBy(-3);
    equals(List.contentHeight, padding * 2 + 20 * 4 + 12 * 3, "and it stays that high while scrolling");
end);

test("Clicking next to the thumb jumps there", function ()
    local List = UI.List(Window):rowBuilder(function () end):rowFiller(function () end):maxRows(10):items(numbers(30));

    cursorAt(List.ScrollBar:GetHeight());
    run(List.ScrollBar, "OnMouseDown", "LeftButton");
    equals(List.offset, 20, "at the end");
    run(List.ScrollBar, "OnMouseUp");

    List:items(numbers(5));
    check(not List.ScrollBar:IsShown(), "hidden when everything fits");
end);

test("Text areas and scroll areas follow their scrollbar", function ()
    local Area = UI.TextArea(Window);
    Area.Scroll.h, Area.Scroll.range = 100, 300;
    Area.ScrollBar.h = 100;
    Area:refreshScrollbar();
    cursorAt(100);
    run(Area.ScrollBar, "OnMouseDown", "LeftButton");
    equals(Area.Scroll.scroll, 300, "text area at the end");
    run(Area.ScrollBar, "OnMouseUp");

    local Scroll = UI.Scroll(Window);
    Scroll.Frame.h, Scroll.Content.contentHeight, Scroll.ScrollBar.h = 100, 500, 100;
    Scroll:refreshScrollbar();
    cursorAt(100);
    run(Scroll.ScrollBar, "OnMouseDown", "LeftButton");
    equals(Scroll:offset(), 400, "scroll area at the end");
end);

test("Pasted text doesn't jump to the end", function ()
    local Area = UI.TextArea(Window):stickToEnd(false);
    Area.Scroll.range = 100;
    Area.Scroll:SetVerticalScroll(100);
    Area.Scroll.range = 300;
    run(Area.Scroll, "OnScrollRangeChanged", 0, 300);

    equals(Area.Scroll.scroll, 100, "stays where it was");
end);

--[[ LIST ]]

test("Empty lists say so", function ()
    local List = UI.List(Window):rowFiller(function () end):emptyText("Nothing here");
    check(not List.Empty:IsShown(), "not before there are items to show");

    List:items({});
    check(List.Empty:IsShown() and List.Empty:getText() == "Nothing here", "shown without items");

    List:items(numbers(2));
    check(not List.Empty:IsShown(), "hidden with items");

    List:items({}):emptyText(nil);
    equals(List.Empty:getText(), "", "no text");
end);

test("Row tooltips follow the item under the mouse", function ()
    local Shown = {};
    local List = UI.List(Window):rowFiller(function () end):maxRows(2):items(numbers(5))
        :rowTooltip(function (_, Item) table.insert(Shown, Item); end);

    run(List.Rows[1], "OnEnter");
    equals(Shown[1], 1, "on hover");

    List:scrollBy(-1);
    equals(Shown[2], 2, "scrolled to another item");

    run(List.Rows[1], "OnLeave");
    List:scrollBy(-1);
    equals(#Shown, 2, "not after leaving");
end);

test("A name and its sub line are centered on the row", function ()
    local function text()
        local Text = newFrame("FontString", Window);
        Text.SetPoint = function (_, point, _, _, x, y) Text[point] = { x, y, }; end;

        return Text;
    end

    local Style = UI:theme().List;
    local Row = newFrame("Button", Window);
    Row.Name, Row.Sub = text(), text();

    UI:placeLines(Row, true, { After = Window, });
    equals(Row.Name.LEFT[1], Style.lineGap, "next to a region");
    equals(Row.Name.RIGHT[1], -Style.lineInset, "up to the edge");
    equals(Row.Name.LEFT[2], Style.lineShift, "the name above");
    equals(Row.Sub.LEFT[2], -Style.lineShift, "the sub line below");

    UI:placeLines(Row, false);
    check(Row.Name.LEFT[2] == 0 and not Row.Sub:IsShown(), "only the name");
end);

--[[ TABS ]]

test("Tabs select, fire and update their text", function ()
    local picked;
    local Tabs = UI.Tabs(Window):fill():options(options("a", "b")):value("a"):onChange(function (_, value) picked = value; end);

    equals(Tabs:tab("a").variantName, "primary", "selected");
    equals(Tabs:tab("b").variantName, "default", "not selected");
    equals(Tabs:tab("b").growFactor, 1, "fills the width");

    Tabs:tab("b"):Click();
    equals(picked, "b", "the handler");
    equals(Tabs:getValue(), "b", "the value");
    equals(Tabs:tab("b").variantName, "primary", "moved");

    local Button = Tabs:tab("b");
    Tabs:options({ { value = "a", text = "A (1)", }, { value = "b", text = "B (2)", }, });
    equals(Tabs:tab("b"), Button, "the same button");
    equals(Button:getText(), "B (2)", "with its new text");

    Tabs:enabled(false);
    check(not Button:IsEnabled(), "disabled");
end);

--[[ SELECT ]]

test("A dropdown refills its menu in place", function ()
    local picked;
    local Select = UI.Select(Window):options(options(1, 2, 3)):value(2):onChange(function (_, value) picked = value; end);
    equals(Select.Label:GetText(), "Option 2", "the label");

    Select:toggle();
    local Popup = Select.Popup;
    check(Popup:IsShown(), "open");

    Select:options(options(4, 5));
    check(Popup:IsShown(), "stays open while its options change");
    equals(Select.Popup, Popup, "the same menu");
    equals(Select.Items[1].Label:getText(), "Option 4", "new option");
    check(not Select.Items[3]:IsShown(), "the leftover is hidden");

    run(Select.Items[2], "OnMouseUp", "LeftButton");
    equals(picked, 5, "picked by its new value");
    check(not Popup:IsShown(), "closed after picking");
    check(not Select.isOpen, "and knows it");
end);

test("Disabled dropdowns and sliders can't be used", function ()
    local Select = UI.Select(Window):options(options(1, 2)):value(1);
    Select:toggle();
    Select:enabled(false);
    check(not Select.isOpen, "an open menu closes");
    equals(Select:state(), "disabled", "and it looks disabled");
    equals(Select:enabled(true):state(), "normal", "and back");

    local Slider = UI.Slider(Window):range(0, 10):value(5);
    Slider:enabled(false);
    run(Slider, "OnMouseDown", "LeftButton");
    check(not Slider.isDragging, "can't be dragged");
    Slider:enabled(true);
    run(Slider, "OnMouseDown", "LeftButton");
    check(Slider.isDragging, "and back");
    run(Slider, "OnMouseUp", "LeftButton");
end);

test("Rows of lists, menus and the settings navigation share a look", function ()
    local Row = CreateFrame("Button", nil, Window);
    local Style = UI:theme().List;
    local color;
    UI:rowBackground(Row, 5);
    Row.Background.colors = function (_, value) color = value; end;

    UI:styleRow(Row);
    equals(color, Style.rowClear, "nothing");
    UI:styleRow(Row, true);
    equals(color, Style.rowSelected, "picked");
    check(Row.Marker:IsShown(), "with a marker");
    Row.isHovered = true;
    UI:styleRow(Row, true);
    equals(color, Style.rowHover, "hovering shows on picked rows too");
end);

test("Long dropdowns scroll and can become short again", function ()
    local Select = UI.Select(Window):options(options(unpack(numbers(40)))):value(30);

    Select:toggle();
    check(Select.List:IsShown(), "a list");
    equals(Select.List.offset, 26, "the picked option is in view");
    Select:toggle();
    check(not Select.isOpen, "toggles closed");

    Select:options(options(1, 2));
    Select:toggle();
    check(not Select.List:IsShown(), "no list anymore");
    check(Select.Items[2]:IsShown(), "but items");
end);

test("Several options can be picked", function ()
    local Picked;
    local Select = UI.Select(Window):multiple("Nobody"):options(options("a", "b", "c")):onChange(function (_, value) Picked = value; end);
    equals(Select.Label:GetText(), "Nobody", "the empty text");

    Select:value({ c = true, b = false, });
    equals(Select.Label:GetText(), "Option c", "false isn't picked");

    Select:toggle();
    check(Select.Items[3].Checkbox:isChecked(), "checked");
    run(Select.Items[1], "OnMouseUp", "LeftButton");
    check(Picked.a and Picked.c and not Picked.b, "the handler gets a set");
    equals(Select.Label:GetText(), "Option a, Option c", "in the order of the options");
    check(Select.Popup:IsShown(), "the menu stays open");

    run(Select.Items[3], "OnMouseUp", "LeftButton");
    check(not Select:getValue().c, "unpicked again");
end);

--- A dropdown with an input for names, its words become the set as they are
local function nameSelect(onChange)
    return UI.Select(Window):multiple("Nobody"):customValues("Names", function (text)
        local Picked = {};
        for word in text:gmatch("[^,%s]+") do
            Picked[word] = true;
        end

        return Picked;
    end):options(options("a", "b")):onChange(onChange);
end

test("An input at the top of a dropdown takes values that aren't an option", function ()
    local changes, Picked = 0, nil;
    local Select = nameSelect(function (_, value) changes, Picked = changes + 1, value; end):value({ a = true, Zed = true, });
    equals(Select.Label:GetText(), "Option a, Zed", "the label, options first");

    Select:toggle();
    local Input = Select.CustomInput;
    equals(Select.Popup.Body.Children[2], Input.LayoutParent, "above the options");
    equals(Input:getText(), "Zed", "what was picked");

    Input:focus();
    Frames.type(Input, "Zed, Bob");
    equals(changes, 0, "not while typing");
    run(Input.EditBox, "OnEnterPressed");
    check(not Input.hasFocus and Select.isOpen, "enter leaves the input, the menu stays open");
    check(Picked.a and Picked.Zed and Picked.Bob, "the set has all of them");
    equals(Input:getText(), "Bob, Zed", "tidied up");

    Input:focus();
    Frames.type(Input, "Zed,Bob");
    Input:clearFocus();
    equals(changes, 1, "the same names don't count as a change");

    Input:focus();
    Frames.type(Input, "b");
    Input:clearFocus();
    check(Picked.b and not Picked.Bob, "a typed option");
    check(Select.Items[2].Checkbox:isChecked(), "gets ticked");
    equals(Input:getText(), "", "and leaves the input");
end);

test("Names still being typed aren't lost", function ()
    local Picked;
    local Select = nameSelect(function (_, value) Picked = value; end);

    Select:toggle();
    Select.CustomInput:focus();
    Frames.type(Select.CustomInput, "Bob");
    run(Select.Items[1], "OnMouseUp", "LeftButton");
    check(Picked.a and Picked.Bob, "saved when an option is ticked");

    Frames.type(Select.CustomInput, "Bob, Ann");
    run(Select.Popup.Catcher, "OnClick");
    check(Picked.a and Picked.Bob and Picked.Ann, "saved when the menu closes");
    check(not Select.CustomInput.hasFocus, "without keeping the keyboard");

    Select:value({});
    equals(Select.CustomInput:getText(), "", "a new value empties the input");
    equals(Select.Label:GetText(), "Nobody", "and the label");
end);

test("Ticking an option that's also being typed ticks it", function ()
    local Select = nameSelect();

    Select:toggle();
    Select.CustomInput:focus();
    Frames.type(Select.CustomInput, "b");
    run(Select.Items[2], "OnMouseUp", "LeftButton");

    check(Select:getValue().b, "picked");
    check(Select.Items[2].Checkbox:isChecked(), "and ticked");
end);

test("Values survive when their option goes away", function ()
    local Select = nameSelect():value({ a = true, b = true, });

    Select:toggle();
    Select:options(options("a"));
    equals(Select.CustomInput:getText(), "b", "moved to the input");
    Select:toggle();
    check(Select:getValue().b, "still picked after closing");
end);

test("Cut-off labels show in full while the menu is open", function ()
    local isOver = true;
    local Select = UI.Select(Window):multiple("Nobody"):options(options("a", "b")):value({ a = true, b = true, });
    Select.IsMouseOver = function () return isOver; end;

    Select:toggle();
    Select.Popup.IsMouseOver = function () return false; end;
    run(Select.Popup, "OnUpdate");
    check(Select.showsFullText, "shown on hover");

    isOver = false;
    run(Select.Popup, "OnUpdate");
    check(not Select.showsFullText, "hidden after leaving");

    isOver = true;
    run(Select.Popup, "OnUpdate");
    Select:toggle();
    check(not Select.showsFullText and not Select.isHovered, "hidden along with the menu");
end);

--[[ COLOR SWATCH ]]

--- The game's color picker, it rounds like the real one and calls back while it opens
local function fakePicker()
    local Picker = newFrame("Frame", UIParent);
    Picker:Hide();
    Picker.pickColor = function (_, r, g, b)
        Picker.Color = { r + .0001, g - .0001, b, };
        if (Picker.swatchFunc) then Picker.swatchFunc(); end
    end;
    Picker.GetColorRGB = function () return unpack(Picker.Color); end;
    Picker.SetupColorPickerAndShow = function (_, Info)
        Picker.swatchFunc, Picker.cancelFunc = Info.swatchFunc, Info.cancelFunc;
        Picker:pickColor(Info.r, Info.g, Info.b);
        Picker:Show();
    end;
    _G.ColorPickerFrame = Picker;

    return Picker;
end

test("A color swatch follows the color picker", function ()
    local Picker = fakePicker();
    local Picked = {};
    local Swatch = UI.ColorSwatch(Window):value("F48CBA"):onChange(function (_, hex) table.insert(Picked, hex); end);

    Swatch:Click();
    check(Picker:IsShown(), "open");
    Picker.swatchFunc();
    equals(#Picked, 0, "opening it or clicking Okay right away changes nothing");

    Picker:pickColor(0, 1, 0);
    equals(Picked[1], "00FF00", "while picking");
    equals(Swatch:getValue(), "00FF00", "and shown");

    Picker.cancelFunc();
    equals(Picked[2], "F48CBA", "cancel brings the exact old color back");
end);

test("The color picker closes along with its swatch, unless someone else uses it", function ()
    local Picker = fakePicker();
    local Swatch = UI.ColorSwatch(Window):value("F48CBA");

    Swatch:Click();
    Swatch:value("F48CBA");
    check(Picker:IsShown(), "a refresh leaves it open");
    Swatch:value("FFFFFF");
    check(not Picker:IsShown(), "a reset closes it");

    Swatch:Click();
    Swatch:Hide();
    check(not Picker:IsShown(), "so does hiding the swatch");

    Swatch:Show();
    Swatch:Click();
    Picker.swatchFunc = function () end;
    Swatch:Hide();
    check(Picker:IsShown(), "another addon's stays");
end);

test("Saved colors have to be valid", function ()
    equals(UI:savedColor("00FF00")[2], 1, "a color");
    check(not UI:savedColor("00FF0") and not UI:savedColor("GGGGGG") and not UI:savedColor({}) and not UI:savedColor(nil), "anything else");
end);

--[[ TEXT ]]

test("Text that's cut off shows in full on hover", function ()
    local Text = UI.Text(Window):text("Molten Core, Onyxia's Lair"):width(1000):tooltipWhenCut();
    local Host = Text:GetParent();
    local original, shown = UI.showTooltip, nil;
    UI.showTooltip = function (_, _, content) shown = content; end;

    run(Host, "OnEnter");
    equals(shown, nil, "not when it fits");
    Text:width(50);
    run(Host, "OnEnter");
    equals(shown, "Molten Core, Onyxia's Lair", "the full text");
    Text:linkTooltips();
    equals(Text:GetParent(), Host, "shares its frame with links");

    UI.showTooltip = original;
end);

test("A window can be dragged by its subtitle", function ()
    local Host, Docked = UI.Window("SubtitleHost"):subtitle("Started by Bob"), UI.Window("SubtitleDocked"):subtitle("More");
    local moved = {};
    Host.StartMoving = function () table.insert(moved, "host"); end;
    Docked.StartMoving = function () table.insert(moved, "docked"); end;

    run(Host.Subtitle:GetParent(), "OnDragStart");
    run(Docked.Subtitle:GetParent(), "OnDragStart");
    Docked:dock(Host);
    run(Docked.Subtitle:GetParent(), "OnDragStart");
    Docked:dock(Host, true);
    run(Docked.Subtitle:GetParent(), "OnDragStart");
    equals(table.concat(moved, " "), "host docked host", "docked windows move their host, fixed ones nothing");
end);

test("Item links in dialogs show a tooltip without comparison", function ()
    local Host = UI.Dialog("PopupDialog"):question("Send |Hitem:19019|h[Thunderfury]|h to Bob?").Question:GetParent();
    local plain, hide, shown, hidden = UI.plainItemTooltip, UI.hideTooltip, nil, nil;
    UI.plainItemTooltip = function (_, Owner, link) shown = Owner == Host and link; end;
    UI.hideTooltip = function (_, Owner) hidden = Owner; end;

    run(Host, "OnHyperlinkEnter", "player:Bob");
    equals(shown, nil, "only for items");
    run(Host, "OnHyperlinkEnter", "item:19019");
    equals(shown, "item:19019", "the plain tooltip");

    run(Host, "OnHide");
    equals(hidden, Host, "gone along with the dialog");

    UI.plainItemTooltip, UI.hideTooltip = plain, hide;
end);

--[[ INPUT ]]

test("Text set before the box has a size is scrolled into view", function ()
    local Input = UI.Input(Window):text("Tanks");
    local cursor = 5;
    Input.EditBox.SetCursorPosition = function (_, position) cursor = position; end;

    run(Input.EditBox, "OnSizeChanged", 90, 28);
    equals(cursor, 0, "from the start");

    Input:focus();
    equals(cursor, 5, "typing continues at the end");

    cursor = 3;
    run(Input.EditBox, "OnSizeChanged", 120, 28);
    equals(cursor, 3, "never moves while typing");
end);

--[[ EDITABLE TABLE ]]

local Stored;

---@param Entries table[]
---@return table
local function levelTable(Entries)
    Stored = nil;

    local function number(text) return tonumber(text); end

    return UI.EditTable(Window):columns({
        { key = "level", text = "Level", width = 90, unique = true, parse = number, hint = "A number", },
        { key = "price", text = "Price", width = 90, parse = number, },
        { key = "os", type = "checkbox", text = "OS", help = "Off spec", width = 60, },
    }):addText("Add"):onChange(function (_, Values) Stored = Values; end):items(Entries);
end

test("A new line is saved once it's complete", function ()
    local Table = levelTable({});
    check(not Table.Header:IsShown(), "no header without lines");

    Table.AddButton:Click();
    local Controls = Table.Lines[1].Controls;
    check(Table.Header:IsShown() and Controls.level.hasFocus, "ready to type");

    Table.AddButton:Click();
    equals(#Table.Lines, 1, "an empty line is used first");

    Frames.type(Controls.level, "252");
    equals(#Stored, 0, "not saved yet");
    check(not Controls.price.isInvalid, "not wrong yet");

    Controls.price:focus();
    Controls.level.EditBox:ClearFocus();
    check(not Controls.price.isInvalid, "still typing on this line");

    Controls.price:clearFocus();
    check(Controls.price.isInvalid, "wrong after leaving the line");

    Frames.type(Controls.price, "500");
    equals(Stored[1] and Stored[1].price, 500, "saved");
    check(Stored[1].os == false and not Controls.price.isInvalid, "with the checkbox");

    Controls.os:Click();
    check(Stored[1].os == true, "checkboxes save too");
end);

test("Lines that aren't saved survive a refresh and a removal", function ()
    local Table = levelTable({ { level = 1, price = 10, }, { level = 2, price = 20, }, });

    Table.AddButton:Click();
    Frames.type(Table.Lines[3].Controls.level, "3");
    Frames.type(Table.Lines[2].Controls.price, "x");
    equals(Stored[2].price, 20, "the last valid price");

    Table.Lines[1].Remove:Click();
    equals(#Table.Lines, 2, "one line less");
    equals(#Stored, 1, "one saved line left");
    equals(Stored[1].level, 2, "the right one");
    equals(Table.Lines[1].Controls.price:getText(), "x", "what's typed moved along");
    equals(Table.Lines[2].Controls.level:getText(), "3", "so did the unfinished line");
    check(not Table.Pool[3]:IsShown(), "the leftover is hidden");

    Table:items({ { level = 2, price = 20, }, });
    equals(Table.Lines[1].Controls.price:getText(), "20", "a refresh shows what's stored");
    equals(Table.Lines[2].Controls.level:getText(), "3", "below it the unfinished line");
end);

test("The same value twice is wrong, on hover it says what's expected", function ()
    local Table = levelTable({ { level = 1, price = 10, }, { level = 2, price = 20, }, });
    local Level = Table.Lines[2].Controls.level;

    Frames.type(Level, "1");
    check(Level.isInvalid and Level.tooltipContent == "A number", "marked");
    equals(Stored[2].level, 2, "the old one stays");

    Frames.type(Level, "3");
    check(not Level.isInvalid and not Level.tooltipContent, "fine again");
end);

test("No more lines than allowed", function ()
    local Table = levelTable({ { level = 1, price = 10, }, }):maxLines(2);
    check(Table.AddButton:IsEnabled(), "room for one");

    Table.AddButton:Click();
    check(not Table.AddButton:IsEnabled(), "full");

    Table.Lines[2].Remove:Click();
    check(Table.AddButton:IsEnabled(), "room again");
end);

test("Lines can be dragged into another order", function ()
    local Table = levelTable({}):sortable("Drag me");
    Table:items({ { level = 1, price = 10, }, });
    check(not Table.Lines[1].Handle:IsShown(), "nothing to sort with one line");

    Table:items({ { level = 1, price = 10, }, { level = 2, price = 20, }, { level = 3, price = 30, }, });
    UI:flush();

    local First = Table.Lines[1];
    local Handle = First.Handle;
    local step = First:GetHeight() + UI:space("xs");
    check(Handle:IsShown() and Table.HeaderStart:IsShown(), "handles, with room for them in the header");
    equals(First.Children[1], Handle, "in front of the line");

    run(Handle, "OnEnter");
    check(Frames.cursor ~= nil, "a hand on hover");

    cursorAt(1);
    run(Handle, "OnMouseDown", "LeftButton");
    run(Handle, "OnUpdate");
    run(Handle, "OnMouseUp", "LeftButton");
    equals(Stored, nil, "a click changes nothing");

    Frames.type(Table.Lines[2].Controls.price, "x");
    run(Handle, "OnMouseDown", "LeftButton");
    cursorAt(step * 1.5);
    run(Handle, "OnUpdate");
    equals(Table.Lines[2], First, "moves along with the cursor");
    equals(Stored[1].level, 1, "not saved while dragging");

    run(Handle, "OnLeave");
    check(Frames.cursor ~= nil, "still a hand next to the handle");
    cursorAt(5000);
    run(Handle, "OnUpdate");
    run(Handle, "OnMouseUp", "LeftButton");
    equals(Frames.cursor, nil, "back to normal after letting go");
    equals(("%d%d%d"):format(Stored[1].level, Stored[2].level, Stored[3].level), "231", "saved in the new order");
    equals(Table.Lines[1].Controls.price:getText(), "x", "what's typed moved along");
    equals(Table.LineStack.Children[3], First, "and it's shown there");

    Table.Lines[1].Remove:Click();
    equals(("%d%d"):format(Stored[1].level, Stored[2].level), "31", "removing still takes the right line");

    Stored = nil;
    run(Table.Lines[1].Handle, "OnMouseDown", "RightButton");
    check(not Table.Dragged, "only the left button drags");
    run(Table.Lines[1].Handle, "OnMouseDown", "LeftButton");
    Table.Lines[1].Handle:Hide();
    check(not Table.Dragged and Stored == nil, "hiding stops the drag");
end);

test("Fonts are refreshed a frame later, also for buttons made in a visible window", function ()
    local Timers = {};
    local after = C_Timer.After;
    C_Timer.After = function (_, fn) table.insert(Timers, fn); end;

    local function nextFrame()
        local Due = Timers;
        Timers = {};
        for _, fn in ipairs(Due) do fn(); end
    end

    local function count(Widget)
        local original = Widget.refreshFont;
        Widget.refreshes = 0;
        Widget.refreshFont = function (Self)
            Self.refreshes = Self.refreshes + 1;
            original(Self);
        end;

        return Widget;
    end

    local Button, Help = count(UI.Button(Window):text("MS"):variant("primary")), count(UI.Help(Window));
    nextFrame();
    equals(Button.refreshes, 1, "the button, without an OnShow");
    equals(Button:getText(), "MS", "keeps its label");
    equals(Help.refreshes, 1, "the help badge");

    run(Button, "OnShow");
    nextFrame();
    equals(Button.refreshes, 1, "only once");

    local Host = newFrame("Frame", UIParent);
    Host:Hide();
    local Hidden = count(UI.Button(Host):text("OS"));
    nextFrame();
    equals(Hidden.refreshes, 0, "hidden buttons wait");
    Host:Show();
    run(Hidden, "OnShow");
    nextFrame();
    equals(Hidden.refreshes, 1, "until they show");

    C_Timer.After = after;
end);

test("Drawn glyphs keep all their bars on every spot of the screen", function ()
    local Handle = UI.Button(UIParent):variant("handle"):glyph("menu");
    local scale;

    _G.GetPhysicalScreenSize = function () return 1920, 1080; end;
    Handle.GetEffectiveScale = function () return scale; end;

    for _, value in ipairs({ .5, .64, .71, .9, 1, 1.3, }) do
        scale = value;
        run(Handle, "OnShow");

        local pixel = UI:pixel(Handle);
        for _, Bar in ipairs(Handle.GlyphBars) do
            local thickness = Bar.h / pixel;
            check(thickness > .99, "at least a pixel thick at scale " .. scale);
            check(math.abs(thickness - math.floor(thickness + .5)) < .001, "whole pixels at scale " .. scale);
        end
    end

    _G.GetPhysicalScreenSize = nil;
end);

--[[ WINDOW ]]

---@param name string
---@return number How often Escape would close it
local function escapes(name)
    local count = 0;
    for _, registered in ipairs(UISpecialFrames) do
        count = count + (registered == name and 1 or 0);
    end

    return count;
end

test("Windows close with Escape when they want to", function ()
    local Escaping = UI.Window("A", "TestWindowA"):escape():escape();
    equals(escapes("TestWindowA"), 1, "registered once");

    Escaping:escape(false);
    equals(escapes("TestWindowA"), 0, "and off again");

    UI.Window("B", "TestWindowB");
    equals(escapes("TestWindowB"), 0, "not by default");

    local Dialog = UI.Dialog("C", "TestDialog");
    equals(escapes("TestDialog"), 1, "dialogs do by default");
    Dialog:handlers({ closeOnEscape = false, });
    equals(escapes("TestDialog"), 0, "unless they need an answer");
end);

test("Windows save their scale and scale others along", function ()
    local Saved = { ["Test.scale"] = "0.8", };
    local get, set = GL.Settings.get, GL.Settings.set;
    GL.Settings.get = function (_, key, default) if (Saved[key] == nil) then return default; end return Saved[key]; end;
    GL.Settings.set = function (_, key, value) Saved[key] = value; end;

    local along;
    local Scaled = UI.Window("D"):scaleSetting("Test.scale", function (_, scale) along = scale; end);
    equals(Scaled:GetScale(), .8, "the saved one");

    local ScaleRow = UI.Menu():windowScale(Scaled);
    check(ScaleRow, "a slider in the menu");

    Scaled:changeScale(1.2);
    equals(Saved["Test.scale"], 1.2, "saved");
    equals(Scaled:GetScale(), 1.2, "applied");
    equals(along, 1.2, "the handler");
    equals(UI.Window("E"):scaleSetting("Test.new"):GetScale(), 1, "normal size without a saved one");

    GL.Settings.get, GL.Settings.set = get, set;
end);

test("Docked windows stick to their host", function ()
    local Host = UI.Window("G");
    local Docked = UI.Window("H"):dock(function () return Host; end);
    local moved, anchored = 0, 0;
    Host.StartMoving = function () moved = moved + 1; end;
    Docked.SetPoint = function (_, point, Target)
        anchored = anchored + (point == "TOPLEFT" and Target == Host and 1 or 0);
    end;

    Host:rescale(.7);
    equals(Docked:GetScale(), 1, "hidden windows wait until they're shown");
    Docked:Show();
    equals(Docked:GetScale(), .7, "the host's scale on show");
    check(anchored > 0, "next to the host");

    Host:rescale(1.3);
    equals(Docked:GetScale(), 1.3, "scales along");

    anchored = 0;
    Docked:fitToBody(300);
    equals(anchored, 1, "still docked after a height change");

    run(Docked, "OnDragStart");
    equals(moved, 1, "dragging it moves the host");

    local Fixed = UI.Window("I"):dock(Host, true);
    Fixed:Show();
    equals(Fixed:GetScale(), 1, "fixed windows keep their own scale");
    check(not Fixed:GetScript("OnDragStart"), "and stay put");

    local Orphan = UI.Window("J"):dock(function () return nil; end);
    Orphan:Show();
    run(Orphan, "OnDragStart");
end);

test("The menu button builds, opens and closes the menu", function ()
    local Menu;
    local builds = 0;
    local Owner = UI.Window("F"):menu(function ()
        if (not Menu) then
            builds = builds + 1;
            Menu = UI.Menu();
        end

        return Menu;
    end, true);
    Owner:Show();
    check(not Menu, "not built yet");

    Owner.MenuButton:Click();
    check(Menu:IsShown() and Menu.Anchor == Owner.MenuButton, "open");
    Owner.MenuButton:Click();
    check(not Menu:IsShown(), "closed again");

    Owner.CompactMenuButton:Click();
    check(Menu:IsShown() and builds == 1, "the same menu while minimized");

    Owner:Hide();
    run(Menu, "OnUpdate");
    check(not Menu:IsShown(), "closes along with the window");
end);

test("Tooltips of menu rows show beside the menu", function ()
    local anchor, offset, wraps;
    local setOwner, setText = rawget(GameTooltip, "SetOwner"), rawget(GameTooltip, "SetText");
    GameTooltip.SetOwner = function (_, _, point, x) anchor, offset = point, x; end;
    GameTooltip.SetText = function (_, _, _, _, _, _, wrap) wraps = wrap; end;

    local Menu = UI.Menu();
    local Row = Menu:check("Option", function () return true; end, function () end):tooltip("A long explanation");
    run(Row, "OnEnter");
    equals(anchor, "ANCHOR_LEFT", "on the left");
    equals(offset, -UI:theme().Menu.tooltipGap, "with a gap");
    check(wraps, "wrapped");

    run(UI.Button(Window):text("Button"):tooltip("Short"), "OnEnter");
    check(anchor == "ANCHOR_TOP" and offset == 0 and not wraps, "others stay above their widget");

    GameTooltip.SetOwner, GameTooltip.SetText = setOwner, setText;
end);

test("The bottom grip shows more or fewer rows", function ()
    local Saved = {};
    local get, set = GL.Settings.get, GL.Settings.set;
    GL.Settings.get = function (_, key, default) if (Saved[key] == nil) then return default; end return Saved[key]; end;
    GL.Settings.set = function (_, key, value) Saved[key] = value; end;
    UIParent.h = 1000;

    local function resizable(Options)
        local Resized = UI.Window("G");
        local List = UI.List(Resized):rowFiller(function () end):rowHeight(20):maxRows(5):items(numbers(50));
        Resized:resizeRows(List, "Test.rows", Options):resizable(true);
        Resized.h = 200;

        return Resized, List;
    end

    local function drag(Resized, rows)
        cursorAt(0);
        run(Resized.Grip, "OnMouseDown", "LeftButton");
        cursorAt(rows * 20);
        run(Resized.Grip, "OnUpdate");
        run(Resized.Grip, "OnMouseUp", "LeftButton");
    end

    local Resized, List = resizable({ min = 3, });
    equals(Resized:savedRows(), nil, "nothing saved yet");
    equals(List.maxRowsValue, 5, "so the default stays");

    drag(Resized, 4);
    equals(List.maxRowsValue, 9, "four more");
    equals(Saved["Test.rows"], 9, "saved");

    drag(Resized, -50);
    equals(Resized:savedRows(), 3, "never below the minimum");

    drag(Resized, 500);
    equals(Resized:savedRows(), 43, "never taller than the screen");

    Saved["Test.rows"] = 8;
    Resized, List = resizable({ min = 3, max = 10, });
    equals(List.maxRowsValue, 8, "applied when it's built");
    drag(Resized, 10);
    equals(Resized:savedRows(), 10, "never above its own maximum");

    GL.Settings.get, GL.Settings.set = get, set;
end);

test("Import dates get the theme's color in every language", function ()
    local accent = UI:hex(UI:color("accent"));
    _G.date = function (format, timestamp) return format .. timestamp; end;

    equals(UI:importedText(1), ("Imported on |c%s%%Y-%%m-%%d1|r at |c%s%%H:%%M1|r"):format(accent, accent), "imported only");
    check(UI:importedText(1, 2):find("Updated on |c" .. accent .. "%Y-%m-%d2|r", 1, true), "and updated");
    equals(select(2, UI:importedText(1, 2):gsub("|r", "")), 4, "every value is closed");
end);

test("Windows hear about theme switches, hidden ones once they're shown", function ()
    local original = UI.themeName or UI:theme().name;
    local other = original == "Blizzard" and "Obsidian" or "Blizzard";
    local calls = 0;
    local Themed = UI.Window("K"):onThemeChange(function () calls = calls + 1; end);

    Themed:Show();
    equals(calls, 0, "nothing changed yet");
    UI:activateTheme(other);
    equals(calls, 1, "while shown");

    Themed:Hide();
    UI:activateTheme(original);
    equals(calls, 1, "not while hidden");
    Themed:Show();
    equals(calls, 2, "but as soon as it's back");
end);

test("Only the player's own minimizing is remembered", function ()
    local Saved = {};
    local get, set = GL.Settings.get, GL.Settings.set;
    GL.Settings.get = function (_, key, default) if (Saved[key] == nil) then return default; end return Saved[key]; end;
    GL.Settings.set = function (_, key, value) Saved[key] = value; end;

    local compacted;
    local function minimizable(key)
        return UI.Window("L"):minimizable(true):onCompact(function (_, compact) compacted = compact; end):rememberMinimized(key);
    end

    local Minimized = minimizable();
    check(not Minimized.isCompact, "in full by default");
    Minimized:compact(true);
    equals(Saved["UI.L.minimized"], nil, "not when the addon does it");
    Minimized:compact(false);

    Minimized.Minimize:Click();
    equals(Saved["UI.L.minimized"], true, "minimized");
    compacted = nil;
    check(minimizable().isCompact and compacted, "still minimized when it's built again");

    Minimized.Restore:Click();
    equals(Saved["UI.L.minimized"], false, "restored");
    check(not minimizable().isCompact, "also when it's built again");

    Minimized:rememberMinimized("Test.minimized").Minimize:Click();
    equals(Saved["Test.minimized"], true, "under its own setting");

    GL.Settings.get, GL.Settings.set = get, set;
end);

--[[ DENSITY ]]

test("A dense window draws everything in it dense, other windows don't change", function ()
    local Regular, Dense = UI:theme(), UI:resolvedTheme(UI.themeName, "dense");
    check(Dense.Button.height < Regular.Button.height, "there's something to see");

    local function filled(density)
        local Owner = UI.Window("M", nil, density);
        local Button = UI.Button(Owner.Body):text("Button");
        local List = UI.List(Owner.Body):rowFiller(function () end):items(numbers(2));
        UI:flush();

        return Owner, Button, List;
    end

    local Owner, Button, List = filled("dense");
    equals(Button:GetHeight(), Dense.Button.height, "buttons");
    equals(List.Rows[1]:GetHeight(), Dense.List.rowHeight, "list rows");
    equals(Owner.Close:GetWidth(), Dense.Window.actionSize, "title bar buttons");
    equals(Button:GetWidth(), Owner.Body:GetWidth() - Dense.space.lg * 2, "less padding");

    Owner, Button, List = filled();
    equals(Button:GetHeight(), Regular.Button.height, "a regular button");
    equals(List.Rows[1]:GetHeight(), Regular.List.rowHeight, "regular rows");
    equals(Owner.Close:GetWidth(), Regular.Window.actionSize, "a regular title bar");
    equals(UI:theme(), Regular, "the active theme is untouched");
end);

test("Themes inherit densities and can override them", function ()
    UI:registerTheme("Child", { extends = "Obsidian", space = { md = 20, }, });
    equals(UI:resolvedTheme("Child", "dense").space.md, UI:resolvedTheme("Obsidian", "dense").space.md, "inherited");
    equals(UI:resolvedTheme("Child").space.md, 20, "only when asked for");

    UI:registerTheme("Child", { extends = "Obsidian", densities = { dense = {
        space = { md = 3, },
        components = function (T) return { Button = { height = T.space.md * 5, }, }; end,
    }, }, });
    local Child = UI:resolvedTheme("Child", "dense");
    equals(Child.space.md, 3, "its own token");
    equals(Child.Button.height, 15, "and component");
    equals(Child.List.rowHeight, UI:resolvedTheme("Obsidian", "dense").List.rowHeight, "the rest is still inherited");
    equals(UI:resolvedTheme("Child", "unknown").Button.height, UI:resolvedTheme("Child").Button.height, "unknown densities change nothing");

    UI:registerTheme("Child", nil);
end);

test("Dense windows follow theme switches", function ()
    local original = UI.themeName;
    local Owner = UI.Window("N", nil, "dense");
    local Button = UI.Button(Owner.Body):text("Button");

    UI:activateTheme("Blizzard");
    UI:flush();
    equals(Button:GetHeight(), UI:resolvedTheme("Blizzard", "dense").Button.height, "the other theme's dense");
    equals(Owner.TitleBar:GetHeight(), UI:resolvedTheme("Blizzard", "dense").Window.titleHeight - UI:resolvedTheme("Blizzard", "dense").Window.titleTop, "with its own title bar");
    UI:activateTheme(original);
end);

--[[ LAYOUT ]]

test("A container that found a new parent is only laid out by that parent", function ()
    local Root = UI.Stack(Window);
    Root.fixedWidth = 200;

    local Line = UI.Row(Root);
    UI.Text(Line):text(("x"):rep(100)):grow();

    -- Taken out, changed and put back, like the settings search does with its results
    Root:remove(Line);
    Line:invalidate();
    Root:add(Line);

    local alone = 0;
    Line.layout = function () alone = alone + 1; end;
    UI:flush();

    equals(alone, 0, "not on its own");
    equals(Line:GetWidth(), 200, "as wide as the parent allows");
end);

--[[ SETTING ROWS ]]

test("Search results that open a page work as one button", function ()
    GL.Interface = GL.Interface or {};
    Frames.load(ROOT, "Interface/Settings/Rows.lua", GL);

    local SettingsWindow = GL.Interface.SettingsWindow;
    local opened;
    SettingsWindow.showSetting = function (_, settingID) opened = settingID; end;

    local Row = SettingsWindow.Rows:build(UI.Stack(Window), { id = "prices", type = "custom", label = "Prices", }, { inSearch = true, });

    run(Row, "OnEnter");
    check(Row.isHovered, "lights up");
    run(Row, "OnMouseUp", "RightButton");
    equals(opened, nil, "only the left button");
    run(Row, "OnMouseUp", "LeftButton");
    equals(opened, "prices", "opens the setting");

    Row:Hide();
    check(not Row.isHovered, "doesn't come back lit up");
end);

test("A highlight color shows an example that glows in it", function ()
    local Stored = {};
    local OriginalSettings = GL.Settings;
    local Glowing, glow;
    fakePicker();
    Frames.load(ROOT, "UI/Widgets/ItemIcon.lua", GL);
    GL.Settings = {
        Defaults = {},
        isShared = function () return false; end,
        get = function (_, key) return Stored[key]; end,
        set = function (_, key, value) Stored[key] = value; end,
    };
    GL.tableGet = GL.tableGet or function () end;
    GL.startHighlight = function (_, Icon, Color) Glowing, glow = Icon, UI:hex(Color); end;
    Frames.load(ROOT, "Interface/Settings/Rows.lua", GL);

    local SettingsWindow = GL.Interface.SettingsWindow;
    SettingsWindow.settingChanged = function () end;
    local Row = SettingsWindow.Rows:build(UI.Stack(Window), {
        id = "color", type = "color", label = "Color", icon = "icon", glow = true, default = "FF0000",
    });
    equals(glow, "FFFF0000", "the default without a saved color");
    equals(Glowing, Row.Icon, "around the icon");

    Row.Control:Click();
    ColorPickerFrame:pickColor(0, 0, 1);
    equals(Stored.color, "0000FF", "saved while picking");
    Row:refresh();
    equals(glow, "FF0000FF", "the example follows");
    check(Row.ResetButton:IsShown(), "and can be reset");

    Stored.color = "nonsense";
    Row:refresh();
    equals(glow, "FFFF0000", "a broken color falls back to the default");

    GL.Settings = OriginalSettings;
end);

test("A settings page shows an error while the boosted roll button and a roll bracket share their text", function ()
    local Stored = {
        ["BoostedRolls.enabled"] = true,
        ["BoostedRolls.identifier"] = "BOOST",
        ["RollTracking.Brackets"] = { { "MS", 1, 100, }, { "OS", 1, 99, }, },
    };
    local OriginalSettings = GL.Settings;
    GL.Settings = { get = function (_, key, default)
        if (Stored[key] ~= nil) then return Stored[key]; end
        return default;
    end, };
    GL.DB, GL.Data = GL.DB or {}, GL.Data or {};
    GL.Data.Constants = GL.Data.Constants or {};
    GL.Data.Constants.Comm = GL.Data.Constants.Comm or { Actions = {}, };
    GL.ItemTooltip = GL.ItemTooltip or { register = function () end, };
    GL.registerForInit = GL.registerForInit or function () end;
    Frames.load(ROOT, "UI/Widgets/Card.lua", GL);
    Frames.load(ROOT, "Classes/BoostedRolls.lua", GL);
    Frames.load(ROOT, "Interface/Settings/Window.lua", GL);

    local SettingsWindow = GL.Interface.SettingsWindow;
    local opened;
    SettingsWindow.findSetting = function () return {}, { title = "Roll tracking", }; end;
    SettingsWindow.showSetting = function (_, settingID) opened = settingID; end;
    SettingsWindow.isOpen = function () return true; end;

    local Card = SettingsWindow:buildError(UI.Stack(Window), {
        text = function () return GL.BoostedRolls:identifierError(); end,
        setting = "RollTracking.Brackets",
    });
    SettingsWindow.CurrentRows, SettingsWindow.currentPageID, SettingsWindow.Views = {}, "test", { test = { Error = Card, }, };

    local function isShown()
        SettingsWindow:refreshView("BoostedRolls.identifier");
        return Card:IsShown();
    end

    check(not isShown(), "hidden while the texts differ");

    Stored["BoostedRolls.identifier"] = "OS";
    check(isShown(), "shown when a bracket has the same text");
    check(Card.Children[1]:getText():find("\"OS\"", 1, true), "names the text");
    run(Card.Children[2], "OnClick", "LeftButton");
    equals(opened, "RollTracking.Brackets", "the button opens the other setting");

    Stored["RollTracking.Brackets"] = { { "MS", 1, 100, }, };
    check(not isShown(), "gone once the bracket is");

    Stored["BoostedRolls.identifier"], Stored["BoostedRolls.enabled"] = "MS", false;
    check(not isShown(), "never while boosted rolls are off");

    GL.Settings = OriginalSettings;
end);

--[[ ALT-Z AND ERRORS ]]

test("Dialogs still work after the interface was hidden", function ()
    local answers, closed = 0, 0;
    local Dialog = UI.Dialog("AltZ");
    Dialog:handlers({ OnYes = function () answers = answers + 1; end, OnClose = function () closed = closed + 1; end, });
    Dialog:open();

    Frames.hideUI();
    equals(closed, 0, "hiding the interface doesn't close it");
    Frames.showUI();

    Dialog.Yes:Click();
    equals(answers, 1, "the answer still counts");
    equals(closed, 1, "closed once");
end);

test("Menus close along with the interface", function ()
    local Menu = UI.Menu();
    Menu:item("Item", function () end);
    Menu:open(UI.Button(Window));
    check(Menu:IsShown() and Menu.Catcher:IsShown(), "open");

    Frames.hideUI();
    Frames.showUI();
    check(not Menu:IsShown() and not Menu.Catcher:IsShown(), "both are gone");
end);

test("An error in one window doesn't stop the others from being drawn", function ()
    local errors, drawn = 0, 0;
    Frames.onError = function () errors = errors + 1; end;

    for index = 1, 6 do
        local Root = UI.Stack(Window);
        local layout = Root.layout;
        Root.layout = function ()
            Root.layout = layout;
            if (index % 2 == 0) then error("broken"); end
            drawn = drawn + 1;
        end;
        Root:invalidate();
    end
    UI:flush();
    Frames.onError = nil;

    equals(drawn, 3, "every other window");
    equals(errors, 3, "and every error is reported");
end);

test("An editable table still refreshes after an error while saving", function ()
    local errors = 0;
    Frames.onError = function () errors = errors + 1; end;

    local Table = levelTable({ { level = 1, price = 10, }, });
    Table:onChange(function () error("broken"); end);
    Frames.type(Table.Lines[1].Controls.price, "20");
    Frames.onError = nil;
    equals(errors, 1, "reported");

    Table:items({ { level = 5, price = 50, }, });
    equals(Table.Lines[1].Controls.level:getText(), "5", "refreshed");
end);

--[[ SMALL WIDGET BUGS ]]

test("Sliders only report values that changed", function ()
    local changes = 0;
    local Slider = UI.Slider(Window):range(.8, 1.8, .1):onChange(function () changes = changes + 1; end);
    local x = 0;
    local getCursor = _G.GetCursorPosition;
    _G.GetCursorPosition = function () return x, 0; end;
    Slider.Rail.w = 100;

    for step = 1, 10 do
        changes, x = 0, step * 10;
        for _ = 1, 5 do Slider:dragTo(); end
        equals(changes, 1, ("holding still at %s"):format(Slider.current));
    end

    _G.GetCursorPosition = getCursor;
end);

test("Sliders make room for their longest value", function ()
    local Slider = UI.Slider(Window):range(1, 240):value(5);
    local short = Slider.ValueText.w;
    equals(short, UI:theme().Slider.valueWidth, "short values keep the theme's width");

    Slider:format(function (value) return value .. " Min."; end);
    equals(Slider.ValueText:GetText(), "5 Min.", "still shows the current value");
    check(Slider.ValueText.w > short, "wider before it gets there");

    Slider:value(240);
    check(not Slider.ValueText:IsTruncated(), "the longest value fits");

    Slider:range(1, 5, .5):value(4.5);
    check(not Slider.ValueText:IsTruncated(), "decimals fit too");
end);

test("Lists without items can be scrolled", function ()
    local List = UI.List(Window):rowBuilder(function () end):rowFiller(function () end);
    equals(List:maxOffset(), 0, "nowhere to go");
end);

test("An item icon that was cleared stays empty", function ()
    local finish;
    GL.onItemLoadDo = function (_, _, callback) finish = callback; end;
    GL.GetItemInfoInstant = GL.GetItemInfoInstant or function () end;
    Frames.load(ROOT, "UI/Widgets/ItemIcon.lua", GL);

    local Icon = UI.ItemIcon(Window):item("item:1");
    local restyled = 0;
    Icon:item(nil);
    Icon.restyle = function () restyled = restyled + 1; end;
    finish({ quality = 5, icon = 1, link = "item:1", });
    equals(restyled, 0, "the old item doesn't come back");
end);

test("Color swatches work with the old color picker", function ()
    local Picker = fakePicker();
    local Picked = {};
    Picker.SetupColorPickerAndShow = false;
    Picker.SetColorRGB = function (_, r, g, b)
        Picker.Color = { r, g, b, };
        if (Picker.func) then Picker.func(); end
    end;

    local Swatch = UI.ColorSwatch(Window):value("F48CBA"):onChange(function (_, hex) table.insert(Picked, hex); end);
    Swatch:Click();
    check(Picker:IsShown(), "open");
    equals(#Picked, 0, "opening changes nothing");

    Picker:SetColorRGB(0, 1, 0);
    equals(Picked[1], "00FF00", "while picking");
    Picker.cancelFunc();
    equals(Picked[2], "F48CBA", "cancel");

    Swatch:Hide();
    check(not Picker:IsShown(), "closes along with the swatch");
end);

test("Editable text areas follow the cursor", function ()
    local Area = UI.TextArea(Window):readOnly(false):stickToEnd(false);
    local Scroll, EditBox = Area.Scroll, Area.EditBox;
    Scroll.h, Scroll.range = 100, 900;

    local function cursor(y) run(EditBox, "OnCursorChanged", 0, -y, 1, 10); end

    Area:text("a lot of text");
    EditBox:SetFocus();
    cursor(500);
    equals(Scroll.scroll, 0, "new text doesn't scroll");

    cursor(510);
    equals(Scroll.scroll, 420, "down to the cursor");
    cursor(450);
    equals(Scroll.scroll, 420, "nothing to do while it's in view");
    cursor(300);
    equals(Scroll.scroll, 300, "up to the cursor");

    Scroll:SetVerticalScroll(800);
    cursor(300);
    equals(Scroll.scroll, 800, "the player's own scrolling stays");

    EditBox:ClearFocus();
    cursor(0);
    equals(Scroll.scroll, 800, "only while typing");

    Area:readOnly(true);
    EditBox:SetFocus();
    cursor(600);
    equals(Scroll.scroll, 800, "never in read only text");
end);

test("Clicking away takes the focus of an input that asks for it", function ()
    local blurs = 0;
    local Select = UI.Select(Window):options({ { value = 1, text = "One", }, });
    local Input = UI.Input(Window):blurOnClickAway(Select):onBlur(function () blurs = blurs + 1; end);

    -- The click that puts the cursor in it
    Frames.isMouseDown, Frames.isMouseAway = true, true;
    Input:focus();
    run(Input.EditBox, "OnUpdate", 0);
    Frames.isMouseDown = false;
    run(Input.EditBox, "OnUpdate", 0);
    check(Input.hasFocus, "a button that was already down doesn't count");

    Frames.clickAway(Input, Input);
    check(Input.hasFocus, "clicking in the text keeps it");
    Frames.clickAway(Input, Select);
    Select.isOpen = true;
    Frames.clickAway(Input);
    check(Input.hasFocus, "so does its select and that one's menu");
    Select.isOpen = false;

    Frames.clickAway(Input, nil, function ()
        check(Input.hasFocus, "whatever is clicked goes first");
    end);
    check(not Input.hasFocus, "anywhere else takes it");
    equals(blurs, 1, "once");

    Input:focus();
    Frames.clickAway(Input, nil, function ()
        Input:clearFocus();
        Input:focus();
    end);
    check(Input.hasFocus, "a click that puts the cursor back in it keeps it there");
    Input:clearFocus();
    check(not Input.EditBox:GetScript("OnUpdate"), "nothing left running");
end);

test("A typed item ID becomes the item after a pause or on enter", function ()
    local Timers, Links = {}, {};
    GL.after = function (_, _, id, fn) Timers[id] = fn; end;
    GL.cancelTimer = function (_, id) Timers[id] = nil; end;
    GL.onItemLoadDo = function (_, itemID, callback) callback({ link = "link:" .. itemID, }); end;

    local function pause()
        local Due = Timers;
        Timers = {};
        for _, fn in pairs(Due) do fn(); end
    end

    local Input = UI.Input(Window):resolveItemIDs(function (link) table.insert(Links, link); end);
    equals(Input.EditBox.maxLetters, 0, "links fit");

    Frames.type(Input, "190");
    Frames.type(Input, "19019");
    equals(#Links, 0, "not while typing");
    pause();
    equals(table.concat(Links, ","), "link:19019", "only the finished number");

    Frames.type(Input, " 18832 ");
    run(Input.EditBox, "OnEnterPressed");
    equals(Links[2], "link:18832", "enter doesn't wait");
    pause();
    equals(#Links, 2, "and only counts once");

    Frames.type(Input, "19019 or so");
    pause();
    run(Input.EditBox, "OnEnterPressed");
    equals(#Links, 2, "other text is left alone");

    -- The item loads after the player went on typing
    local finish;
    GL.onItemLoadDo = function (_, _, callback) finish = callback; end;
    Frames.type(Input, "190");
    run(Input.EditBox, "OnEnterPressed");
    Frames.type(Input, "1901");
    finish({ link = "link:190", });
    equals(#Links, 2, "never replaces newer text");
end);

test("Players who never picked a theme get Blizzard, every theme builds on Obsidian", function ()
    equals(UI:resolvedTheme().name, "Blizzard", "without a name");
    equals(UI:resolvedTheme("Azeroth").name, "Blizzard", "a theme that's gone");

    UI:registerTheme("Child", {});
    equals(UI:resolvedTheme("Child").color.background[1], UI:resolvedTheme("Obsidian").color.background[1], "what a theme leaves out");
    UI:registerTheme("Child", nil);
end);

test("Every theme can style everything", function ()
    for _, name in ipairs(UI:themes()) do
        UI:activateTheme(name);
    end

    UI:activateTheme("Obsidian");
end);

--- Run with the game's atlases, or only the ones that don't match missing
---
---@param missing string|nil
---@param fn function
---@return nil
local function withAtlases(missing, fn)
    _G.C_Texture = { GetAtlasInfo = function (name)
        if (missing and name:find(missing, 1, true)) then return nil; end

        return { width = 64, height = 64, file = name, leftTexCoord = 0, rightTexCoord = .5, topTexCoord = 0, bottomTexCoord = .5, };
    end, };

    -- Which atlases there are is remembered per theme
    local Definition = { extends = "Blizzard", };
    UI:registerTheme("Atlases", Definition);
    UI:activateTheme("Atlases");

    local ok, message = pcall(fn);
    _G.C_Texture = nil;
    UI:activateTheme("Obsidian");
    UI:registerTheme("Atlases", nil);
    assert(ok, message);
end

--- Remember what a surface draws, the fakes ignore textures
---
---@param Box table
---@return table
local function spy(Box)
    for _, Slice in ipairs(Box.Slices) do
        Slice.SetTexture = function (Self, file) Self.file = file; end;
        Slice.SetAtlas = Slice.SetTexture;
        Slice.SetTexCoord = function (Self, ...) Self.coords = table.concat({ ..., }, " "); end;
        Slice.SetVertexColor = function (Self, r, g, b, a) Self.tint = table.concat({ r, g, b, a, }, " "); end;
    end

    Box:apply();

    return Box.Slices;
end

test("The Blizzard theme draws windows with the game's own frame", function ()
    local Window = UI.Window("ArtWindow"):title("Hi"):width(400);
    local Ring, Fill = spy(Window.Surface.Ring), spy(Window.Surface.Fill);
    local own = Ring[1].file;
    Window:Show();

    withAtlases(nil, function ()
        equals(Ring[1].file, "UI-Frame-Metal-CornerTopLeft", "a metal corner");
        equals(Ring[5].file, "_UI-Frame-Metal-EdgeTop", "a metal edge");
        equals(Ring[5].coords, "0 1 0 1", "all of it, the game keeps the coords of our own border");
        equals(Ring[1].tint, "1 1 1 1", "in its own colors");
        check(Fill[1].file:find("Blizzard\\RoundedFill8", 1, true), "around our own background");

        Window:compact(true);
        equals(Ring[1].file, "UI-Frame-DiamondMetal-CornerTopLeft", "no title bar while minimized");
        equals(Ring[1]:GetWidth(), 16, "only the outer part of the corner");
        Window:compact(false);
    end);

    equals(Ring[1].file, own, "our own border again");
    equals(Ring[1]:GetWidth(), UI:theme().radius.window, "at its own size");

    withAtlases("UI-Frame-", function ()
        check(Ring[1].file:find("Blizzard\\FrameRing8", 1, true), "clients without a frame get ours");
    end);
end);

test("The Blizzard theme uses the older window frame on clients without the metal one", function ()
    Frames.load(ROOT, "UI/Widgets/SidePanel.lua", GL);

    local Window = UI.Window("ClassicArtWindow"):title("Hi"):width(400);
    local Border = Window.Surface.Ring;
    local Ring = spy(Border);
    Window:Show();

    withAtlases("UI-Frame-Metal", function ()
        equals(Ring[1].file, "UI-Frame-TopLeftCornerNoPortrait", "the corner of the game's own windows");
        equals(Ring[5].file, "_UI-Frame-TitleTile", "with a title bar");
        check(Border.Header:IsShown(), "and its background");

        Window:compact(true);
        check(not Border.Header:IsShown(), "no title bar while minimized");
        Window:compact(false);
        check(Border.Header:IsShown(), "it comes back");
    end);

    check(not Border.Header:IsShown(), "gone in other themes");

    withAtlases("UI-Frame-Metal", function ()
        equals(Ring[2].file, "UI-Frame-TopCornerRight", "a slot for the close button");
        Window.Close:shown(false);
        UI:flush();
        equals(Ring[2].file, "UI-Frame-TopLeftCornerNoPortrait", "no slot without buttons");
        equals(Ring[2].coords, "0.5 0.03125 0 0.5", "the other corner mirrored, without its outer 4 pixels");
        equals(Ring[2]:GetWidth(), 60, "so it's narrower");

        Window:minimizable(true);
        UI:flush();
        equals(Ring[2].file, "UI-Frame-TopCornerRight", "back for any other button");

        local Panel = UI.SidePanel():title("Hi");
        equals(spy(Panel.Surface.Ring)[2].file, "UI-Frame-TopLeftCornerNoPortrait", "side panels never have buttons");

        local Dense = UI.Window("DenseClassicArtWindow", nil, "dense"):title("Hi"):width(300);
        Dense.Close:shown(false);
        UI:flush();
        equals(Dense.Surface.Ring.textureSet, "Diamond", "dense windows keep their thin border without buttons");
    end);

    withAtlases("UI-Frame-TitleTileBg", function ()
        equals(Ring[1].file, "UI-Frame-Metal-CornerTopLeft", "clients with the metal frame don't need it");
        check(not Border.Header:IsShown(), "that has the background in its border");
    end);
end);

--[[ SIDE PANELS ]]

--- Run with the real side panels next to an open game window and a hotkey set
local function withSidePanels(isGamepadUI, fn)
    local Old = {
        Interface = GL.Interface, Settings = GL.Settings, IsGamepadUI = GL.IsGamepadUI,
        copperToMoneyTexture = GL.copperToMoneyTexture,
    };
    local create, OldLootFrame = CreateFrame, _G.LootFrame;
    local Host = CreateFrame("Frame", nil, UIParent);

    _G.LootFrame = Host;
    GL.Interface = {};
    GL.Settings = { get = function () return "ALT_CLICK"; end, set = function () end, };
    GL.IsGamepadUI = function () return isGamepadUI; end;
    GL.copperToMoneyTexture = function (_, copper) return tostring(copper); end;

    local ok, message = pcall(function ()
        for _, path in ipairs({
            "UI/Widgets/SidePanel.lua", "Interface/ShortcutKeysLegend.lua",
            "Interface/ReminderToAssignLootUsingGargul.lua", "Interface/GDKP/TradePanel.lua",
        }) do
            Frames.load(ROOT, path, GL);
        end

        fn(Host, GL.Interface);
    end);

    _G.CreateFrame, _G.LootFrame = create, OldLootFrame;
    for _, key in ipairs({ "Interface", "Settings", "IsGamepadUI", "copperToMoneyTexture", }) do
        GL[key] = Old[key];
    end
    assert(ok, message);
end

test("Side panels never create frames inside an open game window, that blocks the gamepad's action bars", function ()
    withSidePanels(false, function (Host, Interface)
        local create, inHost = CreateFrame, 0;
        _G.CreateFrame = function (frameType, name, Parent, ...)
            local Ancestor = Parent;
            while (Ancestor) do
                inHost = inHost + (Ancestor == Host and 1 or 0);
                Ancestor = Ancestor:GetParent();
            end

            return create(frameType, name, Parent, ...);
        end;

        -- Twice, the second time they're already attached
        for _ = 1, 2 do
            Interface.ShortcutKeysLegend:draw();
            Interface.ReminderToAssignLootUsingGargul:draw(Host);
            Interface.GDKP.TradePanel:open({ balance = 50000, copyable = true, }, Host);
        end

        equals(inHost, 0, "frames created inside the game window");
        for name, Panel in pairs({
            legend = Interface.ShortcutKeysLegend.Panel,
            reminder = Interface.ReminderToAssignLootUsingGargul.Panel,
            trade = Interface.GDKP.TradePanel.Panel,
        }) do
            equals(Panel:GetParent(), Host, name .. " is attached to the window");
            check(Panel:IsShown(), name .. " is shown");
        end
    end);
end);

test("The item hotkeys don't show next to the loot window with the gamepad interface on", function ()
    withSidePanels(true, function (_, Interface)
        Interface.ShortcutKeysLegend:draw();
        equals(Interface.ShortcutKeysLegend.Panel, nil, "legend");
    end);
end);

test("The Blizzard theme explains things with the game's info icon", function ()
    local Help = UI.Help(UI.Window("HelpWindow").Body):tooltip("Why");
    local Fill, Ring = Help.Surface.Fill.Slices, Help.Surface.Ring.Slices;
    check(Help.Label:IsShown() and not Help.Icon, "our own badge");

    UI:activateTheme("Blizzard");
    check(Help.Icon:IsShown(), "the icon");
    check(not Help.Label:IsShown() and not Fill[1]:IsShown() and not Ring[1]:IsShown(), "instead of the badge");
    check(not Help.Glow:IsShown(), "not lit");
    Help.isHovered = true;
    Help:restyle();
    check(Help.Glow:IsShown() and not Ring[1]:IsShown(), "lit while hovered");
    Help.isHovered = false;

    UI:activateTheme("Obsidian");
    check(not Help.Icon:IsShown() and not Help.Glow:IsShown(), "no icon in other themes");
    check(Help.Label:IsShown() and Fill[1]:IsShown() and Ring[1]:IsShown(), "the badge is back");
end);

test("Labels get a pixel more than they measure, or the game can cut them off", function ()
    local Label, Box = UI.Text(Window):text("Profile:"), UI.Checkbox(Window):text("All dates");
    local Style = UI:theme().Checkbox;

    equals((Label:naturalSize()), Label:GetStringWidth() + 1, "text");
    equals((Box:naturalSize()), Style.size + UI:space(Style.gap) + Box.Label:GetStringWidth() + 1, "checkbox");
    equals((UI.Text(Window):text(""):naturalSize()), 0, "nothing for no text");
end);

test("Changing the scale of a window measures its texts again", function ()
    local Scaled, Other = UI.Window("ScaledWindow"):width(400), UI.Window("UnscaledWindow"):width(400);
    local Label = UI.Text(UI.Row(Scaled.Body)):text("Profile:");
    -- Like the content of a scroll area: in the window, but not part of its layout
    local Nested = UI.Text(UI.Row(CreateFrame("Frame", nil, Scaled))):text("Nested");
    local Elsewhere = UI.Text(UI.Row(Other.Body)):text("Other");
    UI:flush();

    local width, otherWidth = Label:GetWidth(), Elsewhere:GetWidth();
    for _, Text in ipairs({ Label, Nested, Elsewhere, }) do
        Text.GetStringWidth = function () return 90; end;
    end

    Scaled:SetScale(1);
    UI:flush();
    equals(Label:GetWidth(), width, "nothing to do at the same scale");

    Scaled:SetScale(.8);
    UI:flush();
    equals(Scaled:GetScale(), .8, "the scale");
    equals(Label:GetWidth(), 91, "wide enough for the text at the new scale");
    equals(Nested:GetWidth(), 91, "also what the window doesn't lay out itself");
    equals(Elsewhere:GetWidth(), otherWidth, "other windows are left alone");
end);

test("Game art hides the parts it doesn't use, and they come back", function ()
    local Select = UI.Select(Window):options({ { value = 1, text = "One", }, }):value(1);
    local Fill, Ring = Select.Surface.Fill.Slices, Select.Surface.Ring.Slices;

    withAtlases(nil, function ()
        check(not Fill[1]:IsShown() and Fill[7]:IsShown() and Fill[9]:IsShown(), "a left, a middle and a right");
        check(not Ring[1]:IsShown(), "the border is part of the art");
        check(Select.ArrowArt:IsShown() and not Select.Arrow.Rows[1]:IsShown(), "the game's arrow");
        Select.isHovered = true;
        Select:restyle();
        check(not Ring[1]:IsShown(), "also while hovered");
        Select.isHovered = false;
    end);

    check(Fill[1]:IsShown() and Ring[1]:IsShown(), "everything is back");
    check(not Select.ArrowArt:IsShown() and Select.Arrow.Rows[1]:IsShown(), "our own arrow too");
end);

test("Title bar buttons, tabs and rows use the game's art", function ()
    local Close = UI.Button(Window):variant("ghost"):glyph("close");
    local Undo = UI.Button(Window):variant("ghost"):glyph("undo");
    local Tabs = UI.Tabs(Window):options({ { value = 1, text = "One", }, { value = 2, text = "Two", }, }):value(1);
    local Row = CreateFrame("Frame", nil, UIParent);
    UI:rowBackground(Row, 2);

    withAtlases(nil, function ()
        check(Close.GlyphArt:IsShown(), "the red X");
        equals(Close:getText(), "", "without our own X on top");
        equals(Undo.GlyphArt, nil, "the game has no undo button");
        equals(Tabs:tab(1).variantName .. " " .. Tabs:tab(2).variantName, "activeTab tab", "real tabs");

        UI:styleRow(Row, true);
        check(Row.BackgroundArt:IsShown(), "a picked row");
        UI:styleRow(Row, false);
        check(not Row.BackgroundArt:IsShown(), "nothing while it isn't picked or hovered");
    end);

    check(not Close.GlyphArt:IsShown() and Close:getText() == "×", "our own X again");
    equals(Tabs:tab(1).variantName .. " " .. Tabs:tab(2).variantName, "primary default", "buttons again");
end);

test("The menu button is a cog and search fields get a magnifying glass", function ()
    local Menu = UI.Button(Window):variant("ghost"):glyph("menu"):size(20, 20);
    local Search, Plain = UI.Input(Window):search(), UI.Input(Window);
    local left;
    Search.EditBox.SetTextInsets = function (_, value) left = value; end;

    withAtlases(nil, function ()
        local Style = UI:theme().Input;
        check(Menu.GlyphArt:IsShown(), "the cog");
        equals(Menu.GlyphArt:GetWidth(), 15, "at its own size, not stretched over the button");
        check(Search.Magnifier:IsShown(), "the magnifying glass");
        equals(left, Style.searchIconX + Style.searchIconSize + Style.searchIconGap, "the text starts after it");
        equals(Plain.Magnifier, nil, "not in other fields");
    end);

    check(not Menu.GlyphArt:IsShown() and not Search.Magnifier:IsShown(), "clients without the art get neither");
    equals(left, UI:theme().Input.paddingX, "the text starts where it did");

    -- Obsidian has the magnifying glass too, but not the cog
    _G.C_Texture = { GetAtlasInfo = function (name) return { width = 64, height = 64, file = name, }; end, };
    for _, Widget in ipairs({ Menu, Search, }) do Widget.styledTheme = nil; Widget:restyle(); end
    check(Search.Magnifier:IsShown() and not Menu.GlyphArt:IsShown(), "Obsidian");
    _G.C_Texture = nil;
end);

test("Older clients know the game's cog but don't have its file, they get ours", function ()
    local Menu = UI.Button(Window):variant("ghost"):glyph("menu"):size(20, 20);
    local client, file = GL.tocVersion, nil;

    local function cog(tocVersion, isForever)
        GL.tocVersion, GL.isForever, file = tocVersion, isForever, nil;
        withAtlases(nil, function ()
            Menu.GlyphArt.SetTexture = function (_, value) file = value; end;
            Menu:restyle();
            check(Menu.GlyphArt:IsShown(), "there is a cog");
        end);

        return file and file:match("[%w%-]+$") or "game";
    end

    equals(cog(11509), "cogwheel-white", "Era");
    equals(cog(20506), "cogwheel-white", "Anniversary");
    equals(cog(38002), "cogwheel-white", "Titan");
    equals(cog(50504), "game", "MoP");
    equals(cog(16001, true), "game", "Forever");
    equals(cog(120107), "game", "Blizzard");
    GL.tocVersion, GL.isForever = client, nil;
end);

test("The arrows of a scrollbar scroll a step", function ()
    local Bar = UI.ScrollBar(Window);
    local position;
    Bar:SetHeight(200);
    Bar:onScroll(function (_, value) position = value; end);
    Bar:update(10, 20, .5);

    withAtlases(nil, function ()
        local room = UI:theme().ScrollBar.art.arrowRoom;
        equals(select(3, Bar:thumb()), 200 - room * 2, "the track makes room for the arrows");

        -- The fakes put the top of everything at 1000
        Frames.cursorY = 998;
        run(Bar, "OnMouseDown", "LeftButton");
        equals(position, .3, "up");
        Frames.cursorY = 802;
        run(Bar, "OnMouseDown", "LeftButton");
        equals(position, .7, "down");
        equals(Bar.dragPosition, nil, "without dragging");

        Bar:SetHeight(40);
        equals(Bar:arrowRoom(), 0, "no arrows on a short bar");
        Bar:SetHeight(200);
    end);

    equals(Bar:arrowRoom(), 0, "no arrows in other themes");
    Frames.cursorY = 0;
end);

test("The icon and title are centered together, or on the left when they don't fit", function ()
    local Owner = UI.Window("CenteredWindow"):width(300);
    local Points = {};
    Owner.Icon.SetPoint = function (_, point, _, relativePoint, x) Points = { point, relativePoint, x, }; end;

    local function place() return table.concat(Points, " ", 1, 2); end

    UI:activateTheme("Blizzard");
    Owner:title("Short");
    equals(place(), "LEFT CENTER", "in the middle of the window");
    local short = Points[3];
    equals(short, -math.floor((UI:theme().Window.iconSize + UI:space("sm") + Owner.Title:naturalSize()) / 2), "half of both to the left");
    Owner:title("Longer title");
    check(Points[3] < short, "a longer title moves the icon");
    Owner:title(("Long "):rep(12));
    equals(place(), "LEFT LEFT", "too long");
    Owner:title("Short"):subtitle("With more text");
    equals(place(), "LEFT LEFT", "or with a subtitle");

    UI:activateTheme("Obsidian");
    equals(place(), "LEFT LEFT", "Obsidian never centers it");
end);

test("The title and icon line up the same way at every scale and position", function ()
    local Owner = UI.Window("TitlePixelsWindow"):width(300);
    local scale = 1;
    local iconY, titleY, top, pinnedTop;
    Owner.Icon.SetPoint = function (_, _, _, _, _, y) iconY = y; end;
    Owner.Title.SetPoint = function (_, point, _, _, _, y)
        if (point == "LEFT") then
            titleY = y;
        end
    end;
    Owner.GetEffectiveScale = function () return scale; end;
    Owner.GetTop = function () return top; end;
    Owner.SetPoint = function (_, _, _, _, _, y) pinnedTop = y; end;
    _G.GetPhysicalScreenSize = function () return 2560, 1440; end;

    UI:activateTheme("Blizzard");
    local Style = UI:theme().Window;
    local middle = Style.titleTop + (Style.titleHeight - Style.titleTop) / 2;

    for _, value in ipairs({ .5, .64, .8, 1, 1.13, }) do
        scale = value;
        local pixel = UI:pixel(Owner);

        local function isWhole(distance)
            return math.abs(distance / pixel - math.floor(distance / pixel + .5)) < .0001;
        end

        for _, title in ipairs({ "Short", ("Long "):rep(12), }) do
            Owner:title(title);

            local textMiddle, iconMiddle = middle - iconY - titleY, middle - iconY;
            check(isWhole(textMiddle - Owner.Title:GetStringHeight() / 2), "the title starts on a whole pixel");
            check(isWhole(iconMiddle - Style.iconSize / 2), "so does the icon");
            check(math.abs(textMiddle - iconMiddle) <= pixel / 2 + .0001, "the icon stays next to the title");
            check(math.abs(middle - Style.titleY - textMiddle) <= pixel / 2 + .0001, "as high as the theme wants it");
        end

        for _, position in ipairs({ 500.2, 500.7, }) do
            top = position;
            UI:pinTopLeft(Owner);
            check(isWhole(pinnedTop), "and the window itself");
        end
    end

    _G.GetPhysicalScreenSize = nil;
    UI:activateTheme("Obsidian");
end);

test("A dragged window saves the corner the game picked", function ()
    local Owner = UI.Window("DraggedWindow");
    local point = "RIGHT";
    Owner.StopMovingOrSizing = function () end;
    Owner.GetPoint = function () return point, UIParent, point, -20, 0; end;
    Owner.SetPoint = function (_, newPoint) point = newPoint; end;

    local Saved = {};
    local set = GL.Settings.set;
    GL.Settings.set = function (_, key, value) Saved[key] = value; end;
    run(Owner, "OnDragStop");
    GL.Settings.set = set;

    equals(Saved["UI.DraggedWindow.Position.point"], "RIGHT", "saved");
    equals(point, "TOPLEFT", "and then put on whole pixels");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("UIWidgets: all tests passed");
