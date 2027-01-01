--[[
    Fake frames for the offline tests that load the real UI library, see UIWidgets.lua. Not part of the TOC.
        local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
        local GL = Frames.start(ROOT);
]]

local Frames = { cursorY = 0, };
local Methods = {};
local FrameMeta = {};

-- Methods that don't matter here do nothing, fields that aren't set stay nil
function FrameMeta.__index(_, key)
    if (Methods[key]) then
        return Methods[key];
    end

    if (type(key) == "string" and key:match("^%u%l+%u") and key:match("^[SCERAU][elnedp]") and not key:match("Button$")) then
        return function () end;
    end
end

local All = {};

local function newFrame(kind, parent)
    local Frame = setmetatable({ kind = kind, parent = parent, scripts = {}, shownFlag = true, w = 0, h = 0, content = "", scroll = 0, range = 0, level = 1, }, FrameMeta);
    table.insert(All, Frame);

    return Frame;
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
-- Like in the game, frames that aren't visible anyway don't run these scripts
function Methods:Show()
    if (not self.shownFlag) then
        self.shownFlag = true;
        if (UIParent.shownFlag) then run(self, "OnShow"); end
    end
end
function Methods:Hide()
    if (self.shownFlag) then
        self.shownFlag = false;
        if (UIParent.shownFlag) then run(self, "OnHide"); end
    end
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
function Methods:GetRight() return self.w; end
function Methods:GetName() return self.name; end
function Methods:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0; end
function Methods:SetScale(scale) self.scale = scale; end
function Methods:GetScale() return self.scale or 1; end
function Methods:GetFrameLevel() return self.level; end
function Methods:SetFrameLevel(level) self.level = level; end
function Methods:GetEffectiveScale() return 1; end
function Methods:SetText(text) self.content = tostring(text or ""); end
function Methods:GetText() return self.content; end
function Methods:SetFont(face, size, flags) self.face = { face, size, flags, }; return true; end
function Methods:GetFont() if (self.face) then return unpack(self.face); end end
function Methods:GetStringWidth() return #self.content * 6; end
function Methods:IsTruncated() return self:GetStringWidth() > self.w; end
function Methods:GetStringHeight() return 12; end
function Methods:SetFontString(label) self.Label = label; self.SetText = function (_, text) label:SetText(text); end; self.GetText = function () return label:GetText(); end; end
function Methods:CreateTexture() return newFrame("Texture", self); end
function Methods:EnableMouseWheel(enabled) self.mouseWheel = enabled and true or false; end
function Methods:IsMouseWheelEnabled() return self.mouseWheel == true; end
function Methods:SetTexture(texture) self.texture = texture; return true; end
function Methods:GetTexture() return self.texture; end
function Methods:SetTexCoord(...) self.texCoord = { ... }; end
function Methods:SetCreature(npc) self.creature = npc; end
function Methods:GetTexCoord() return unpack(self.texCoord or { 0, 1, 0, 1, }); end
function Methods:CreateFontString() return newFrame("FontString", self); end
function Methods:SetEnabled(enabled) self.isDisabled = not enabled; end
function Methods:Enable() self.isDisabled = false; end
function Methods:Disable() self.isDisabled = true; end
function Methods:IsEnabled() return not self.isDisabled; end
function Methods:IsMouseOver() return not Frames.isMouseAway; end
function Methods:EnableMouse(enabled) self.mouseEnabled = enabled and true or false; end
function Methods:IsMouseEnabled() return self.mouseEnabled == true; end
function Methods:Raise() end
function Methods:Click() run(self, "OnClick", "LeftButton"); end
function Methods:SetVerticalScroll(value) self.scroll = value; run(self, "OnVerticalScroll", value); end
function Methods:GetVerticalScroll() return self.scroll; end
function Methods:GetVerticalScrollRange() return self.range; end
function Methods:SetMaxLetters(letters) self.maxLetters = letters; end
function Methods:HighlightText() end
function Methods:IsOwned() return false; end
function Methods:SetFocus()
    if (not self.focused) then self.focused = true; run(self, "OnEditFocusGained"); end
end
function Methods:ClearFocus()
    if (self.focused) then self.focused = false; run(self, "OnEditFocusLost"); end
end

--[[ WORLD ]]

_G.CreateFrame = function (kind, name, parent)
    local Frame = newFrame(kind, parent);
    Frame.name = name;

    return Frame;
end;
_G.UISpecialFrames = {};
_G.UIParent = newFrame("Frame");
_G.GameTooltip = newFrame("GameTooltip");
_G.STANDARD_TEXT_FONT = "font";
_G.GetLocale = function () return "enUS"; end;
_G.PlaySound = function () end;
_G.GetTime = function () return 0; end;
_G.GetCursorPosition = function () return 0, Frames.cursorY; end;
_G.IsMouseButtonDown = function () return Frames.isMouseDown == true; end;
_G.SetCursor = function (cursor) Frames.cursor = cursor; end;
_G.ResetCursor = function () Frames.cursor = nil; end;
-- Errors the add-on reports instead of raising still fail the test, set Frames.onError to expect one
_G.geterrorhandler = function ()
    return function (message)
        if (Frames.onError) then
            return Frames.onError(message);
        end

        print("FAIL: " .. debug.traceback(tostring(message), 2));
        os.exit(1);
    end;
end;
_G.C_Timer = { After = function (_, fn) fn(); end, };
_G.strsub, _G.strlower, _G.gsub, _G.strmatch, _G.strfind = string.sub, string.lower, string.gsub, string.match, string.find;
_G.strtrim = function (value) return (value:gsub("^%s+", ""):gsub("%s+$", "")); end;
_G.tinsert = table.insert;
_G.Gargul_L = setmetatable({}, { __index = function (_, key) return key; end, });

Frames.new = newFrame;
Frames.run = run;

--- Alt-Z: everything runs its OnHide but stays IsShown()
---
---@return nil
function Frames.hideUI()
    local Visible = {};
    for _, Frame in ipairs(All) do
        if (Frame ~= UIParent and Frame:IsVisible()) then table.insert(Visible, Frame); end
    end

    UIParent.shownFlag = false;
    for _, Frame in ipairs(Visible) do run(Frame, "OnHide"); end
end

--- Alt-Z again
---
---@return nil
function Frames.showUI()
    UIParent.shownFlag = true;

    local Count = #All;
    for index = 1, Count do
        if (All[index] ~= UIParent and All[index]:IsVisible()) then run(All[index], "OnShow"); end
    end
end

--- Like a player typing in a UI.Input
---
---@param Input table
---@param text string
---@return nil
function Frames.type(Input, text)
    Input.EditBox:SetText(text);
    run(Input.EditBox, "OnTextChanged", true);
end

--- Press and release the mouse while a UI.Input has focus
---
---@param Input table
---@param Target? table What's under the mouse, nothing by default
---@param onClick? function What the click does, between press and release like in the game
---@return nil
function Frames.clickAway(Input, Target, onClick)
    Frames.isMouseAway = true;

    if (Target) then
        Target.IsMouseOver = function () return true; end;
    end

    Frames.isMouseDown = true;
    run(Input.EditBox, "OnUpdate", 0);

    if (onClick) then
        onClick();
    end

    Frames.isMouseDown = false;
    run(Input.EditBox, "OnUpdate", 0);
    Frames.isMouseAway = false;

    if (Target) then
        Target.IsMouseOver = nil;
    end
end

--- Load an add-on file the way the game does
---
---@param root string
---@param path string
---@param GL table
---@return nil
function Frames.load(root, path, GL)
    local File = assert(io.open(root .. "/" .. path, "rb"));
    local source = File:read("*a"):gsub("^\239\187\191", ""):gsub("\r\n", "\n");
    File:close();
    assert(loadstring(source, "@" .. path))("Gargul", GL);
end

--- Load the UI library
---
---@param root string
---@param GL? table Overrides for the fake add-on table
---@return table GL
function Frames.start(root, GL)
    GL = GL or {};
    GL.tocVersion = GL.tocVersion or 120107;
    GL.Settings = GL.Settings or { get = function (_, _, default) return default; end, set = function () end, };
    GL.empty = GL.empty or function (_, value) return value == nil or value == "" or (type(value) == "table" and not next(value)); end;

    for _, path in ipairs({
        "UI/UI.lua", "UI/Theme.lua", "UI/Themes/Obsidian.lua", "UI/Themes/Blizzard.lua",
        "UI/Layout.lua",
        "UI/Widgets/Text.lua", "UI/Widgets/Button.lua", "UI/Widgets/Checkbox.lua", "UI/Widgets/Input.lua",
        "UI/Widgets/Select.lua", "UI/Widgets/Tabs.lua", "UI/Widgets/Slider.lua",
        "UI/Widgets/ColorSwatch.lua", "UI/Widgets/Help.lua",
        "UI/Widgets/EditTable.lua", "UI/Widgets/ScrollBar.lua", "UI/Widgets/List.lua", "UI/Widgets/TextArea.lua",
        "UI/Widgets/Scroll.lua", "UI/Widgets/Menu.lua", "UI/Widgets/Window.lua", "UI/Widgets/Dialog.lua",
    }) do
        Frames.load(root, path, GL);
    end

    -- The tests expect the sizes of the theme that the others build on
    GL.UI:activateTheme("Obsidian");

    return GL;
end

return Frames;
