--[[
    Offline tests for the shared UI widgets, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/UIWidgets.lua

    Loads the real UI library against fake frames. Covers dragging scrollbars, tabs and dropdowns (refilling,
    long lists and picking several options). Not part of the TOC.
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

--[[ FAKE FRAMES ]]

local cursorY = 0;
local Methods = {};
local FrameMeta = {};

-- Methods that don't matter here do nothing, fields that aren't set stay nil
function FrameMeta.__index(_, key)
    if (Methods[key]) then
        return Methods[key];
    end

    if (type(key) == "string" and key:match("^%u%l+%u") and key:match("^[SCERAU][elnedp]")) then
        return function () end;
    end
end

local function newFrame(kind, parent)
    return setmetatable({ kind = kind, parent = parent, scripts = {}, shownFlag = true, w = 0, h = 0, content = "", scroll = 0, range = 0, level = 1, }, FrameMeta);
end

local function run(Frame, script, ...)
    if (Frame.scripts[script]) then
        Frame.scripts[script](Frame, ...);
    end
end

function Methods:SetScript(name, fn) self.scripts[name] = fn; end
function Methods:GetScript(name) return self.scripts[name]; end
function Methods:HasScript(name) return name ~= "OnClick" or self.kind == "Button"; end
function Methods:HookScript(name, fn)
    local original = self.scripts[name];
    self.scripts[name] = function (...)
        if (original) then original(...); end
        fn(...);
    end;
end
function Methods:Show()
    if (not self.shownFlag) then self.shownFlag = true; run(self, "OnShow"); end
end
function Methods:Hide()
    if (self.shownFlag) then self.shownFlag = false; run(self, "OnHide"); end
end
function Methods:SetShown(shown) if (shown) then self:Show(); else self:Hide(); end end
function Methods:IsShown() return self.shownFlag; end
function Methods:IsVisible() return self.shownFlag and (not self.parent or self.parent:IsVisible()); end
function Methods:GetParent() return self.parent; end
function Methods:SetParent(parent) self.parent = parent; end
function Methods:SetSize(w, h) self.w, self.h = w, h; end
function Methods:SetWidth(w) self.w = w; end
function Methods:SetHeight(h) self.h = h; end
function Methods:GetWidth() return self.w; end
function Methods:GetHeight() return self.h; end
function Methods:GetTop() return 1000; end
function Methods:GetBottom() return 1000 - self.h; end
function Methods:GetLeft() return 0; end
function Methods:GetFrameLevel() return self.level; end
function Methods:SetFrameLevel(level) self.level = level; end
function Methods:GetEffectiveScale() return 1; end
function Methods:SetText(text) self.content = tostring(text or ""); end
function Methods:GetText() return self.content; end
function Methods:SetFont(face, size, flags) self.face = { face, size, flags, }; return true; end
function Methods:GetFont() if (self.face) then return unpack(self.face); end end
function Methods:GetStringWidth() return #self.content * 6; end
function Methods:GetStringHeight() return 12; end
function Methods:SetFontString(label) self.Label = label; self.SetText = function (_, text) label:SetText(text); end; self.GetText = function () return label:GetText(); end; end
function Methods:CreateTexture() return newFrame("Texture", self); end
function Methods:CreateFontString() return newFrame("FontString", self); end
function Methods:SetEnabled(enabled) self.isDisabled = not enabled; end
function Methods:Enable() self.isDisabled = false; end
function Methods:Disable() self.isDisabled = true; end
function Methods:IsEnabled() return not self.isDisabled; end
function Methods:IsMouseOver() return true; end
function Methods:Click() run(self, "OnClick", "LeftButton"); end
function Methods:SetVerticalScroll(value) self.scroll = value; run(self, "OnVerticalScroll", value); end
function Methods:GetVerticalScroll() return self.scroll; end
function Methods:GetVerticalScrollRange() return self.range; end
function Methods:IsOwned() return false; end

--[[ WORLD ]]

_G.CreateFrame = function (kind, _, parent) return newFrame(kind, parent); end;
_G.UIParent = newFrame("Frame");
_G.GameTooltip = newFrame("GameTooltip");
_G.STANDARD_TEXT_FONT = "font";
_G.GetLocale = function () return "enUS"; end;
_G.GetTime = function () return 0; end;
_G.GetCursorPosition = function () return 0, cursorY; end;
_G.C_Timer = { After = function (_, fn) fn(); end, };
_G.strsub, _G.strlower, _G.gsub, _G.strmatch, _G.strfind = string.sub, string.lower, string.gsub, string.match, string.find;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.tinsert = table.insert;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

local GL = {
    Settings = { get = function (_, _, default) return default; end, set = function () end, },
    empty = function (_, value) return value == nil or value == "" or (type(value) == "table" and not next(value)); end,
};

for _, path in ipairs({
    "UI/UI.lua", "UI/Theme.lua", "UI/Themes/Obsidian.lua", "UI/Themes/Azeroth.lua", "UI/Layout.lua",
    "UI/Widgets/Text.lua", "UI/Widgets/Button.lua", "UI/Widgets/Checkbox.lua", "UI/Widgets/Select.lua",
    "UI/Widgets/Tabs.lua", "UI/Widgets/Slider.lua", "UI/Widgets/ScrollBar.lua", "UI/Widgets/List.lua",
    "UI/Widgets/TextArea.lua", "UI/Widgets/Scroll.lua", "UI/Widgets/Menu.lua",
}) do
    local File = assert(io.open(ROOT .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();
    assert(loadstring(source, "@" .. path))("Gargul", GL);
end

local UI = GL.UI;
local Window = newFrame("Frame", UIParent);

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--- Put the cursor this far below the top of a frame
local function cursorAt(y)
    cursorY = 1000 - y;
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

test("Both themes can style everything", function ()
    UI:activateTheme("Azeroth");
    UI:activateTheme("Obsidian");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("UIWidgets: all tests passed");
