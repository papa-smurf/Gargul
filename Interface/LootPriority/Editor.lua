local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.LootPriority = GL.Interface.LootPriority or {};

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local WIDTH = 560;
local GLOBAL_NAME = "GargulUI_LootPriority_Window";

---@class LootPriorityEditor
---@field Window table|nil
---@field Input table|nil
local Editor = {
    isVisible = false,
    Window = nil,
    Input = nil,
};

GL.Interface.LootPriority.Editor = Editor; ---@type LootPriorityEditor

--- Give a wrapped text a width and the height its text needs, a layout can't measure wrapped text
---
---@param Text table
---@param value string
---@return nil
local function fitText(Text, value)
    local width = WIDTH - UI:theme().Window.inset * 2 - UI:space(UI:theme().Window.padding) * 2;

    Text:width(width);
    Text:SetWidth(width);
    Text:SetHeight(0); -- A previous height would cut the text off and make it measure as that height
    Text:text(value);
    Text:height(math.max(Text.lineHeight or 0, math.ceil(Text:GetStringHeight())));
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Editor:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("LootPriority", GLOBAL_NAME):title(L["Loot Prio"]):width(WIDTH);
    Window.ownedByGargul = true;
    self.Window = Window;

    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
    end);

    local Body = Window.Body;

    self.Description = UI.Text(Body):wrap(true):color("muted");
    fitText(self.Description, L["Provide a prio CSV in the following format (1 line per item): id or name > prio1, equalprio > prio2 > etc"]);

    self.Input = UI.TextArea(Body):readOnly(false):stickToEnd(false):height(UI:theme().TMB.editorHeight);
    self.Input.EditBox:SetMaxLetters(0);

    self.Progress = UI.Text(Body):size("sm"):color("muted"):shown(false);

    local Buttons = UI.Row(Body):gap("sm");
    UI.Button(Buttons):text(L["Ok"]):variant("primary"):grow(true, 0):onClick(function ()
        GL.LootPriority:save(self.Input:getText());
    end);
    UI.Button(Buttons):text(L["Clear"]):grow(true, 0):onClick(function ()
        self.Input:text("");
    end);
    UI.Button(Buttons):text(L["Broadcast"]):grow(true, 0):onClick(function ()
        GL.LootPriority:broadcast();
    end);

    return Window;
end

--- Called while broadcasting (see LootPriority:broadcast)
---
---@param text? string
---@return nil
function Editor:setBroadcastProgress(text)
    if (not self.Window) then
        return;
    end

    text = text or "";

    self.Progress:text(text):shown(text ~= "");
    UI:flush();
end

---@return nil
function Editor:draw()
    local Window = self:window();

    self.isVisible = true;
    self.Input:text(GL.LootPriority:toCSV());
    self.Progress:text(""):shown(false);
    Window:Show();
    self.Input:focus();
    UI:flush();
end

---@return nil
function Editor:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
