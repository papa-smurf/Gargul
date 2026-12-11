local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

local SOUND_CLOSE = 799; -- SOUNDKIT.GS_TITLE_OPTION_EXIT

---@class UIDialog
local Dialog = {};

--- Set the question and size its text block to fit
---
---@param text string|nil
---@return table
function Dialog:question(text)
    local Style = UI:theme().Window;

    self.Question:width(self.normalWidth - Style.inset * 2 - UI:space(Style.padding) * 2);
    self.Question:text(text or "");
    self.Question:height(math.max(self.Question.lineHeight or 0, math.ceil(self.Question:GetStringHeight())));

    return self;
end

--- Whether Escape closes the dialog. Windows are pooled, so a former dialog may still have registered it
---
---@param enable boolean
---@return table
function Dialog:escape(enable)
    local name = self:GetName();

    if (not name) then
        return self;
    end

    for index = #UISpecialFrames, 1, -1 do
        if (UISpecialFrames[index] == name) then
            table.remove(UISpecialFrames, index);
        end
    end

    if (enable) then
        tinsert(UISpecialFrames, name);
    end

    return self;
end

--- Set what to call for each answer, all are optional: OnYes, OnNo, OnCancel and OnClose
--- OnClose also fires after an answer, and when the window is closed without one
---
---@param Handlers table|nil
---@param withCancel? boolean
---@return table
function Dialog:handlers(Handlers, withCancel)
    Handlers = Handlers or {};

    self.Handlers = Handlers;
    self.Cancel:shown(withCancel and true or false);
    self:escape(Handlers.closeOnEscape ~= false);

    return self;
end

--- Run the handler of an answer ("OnYes", "OnNo" or "OnCancel"), then close
---
---@param name string
---@param ... any Passed to the handler
---@return nil
function Dialog:answer(name, ...)
    local Handlers = self.Handlers or {};
    local handler = Handlers[name];

    if (type(handler) == "function") then
        handler(...);
    end

    self:Hide();
end

---@return nil
function Dialog:handleHide()
    PlaySound(SOUND_CLOSE);

    -- Take them first, the handler may open a new dialog in this very window
    local Handlers = self.Handlers;
    self.Handlers = nil;

    if (Handlers and type(Handlers.OnClose) == "function") then
        Handlers.OnClose();
    end
end

--- Show the dialog where the player last left it
---
---@return nil
function Dialog:open()
    UI:restorePosition(self, self.positionIdentifier);
    self:Show();
    self:Raise();
    UI:flush();
end

--- A question with room for custom content (Dialog.Content) and Yes, No and (optional) Cancel buttons
---
---@param identifier string Used to remember the position, dialogs can share one
---@param globalName? string Also prefixes the button names
---@param width? number
---@return table
function UI.Dialog(identifier, globalName, width)
    local Window = UI.Window(identifier, globalName):title(L["Gargul"]):width(width or 340);

    Window.ownedByGargul = true;
    Window.positionIdentifier = identifier;
    UI:mix(Window, Dialog);

    Window.Question = UI.Text(Window.Body):size("lg"):justify("CENTER"):wrap(true);
    Window.Content = UI.Stack(Window.Body):gap("md"):shown(false); -- Shown by dialogs that put something in it

    local Buttons = UI.Row(Window.Body):gap("sm");
    local name = function (suffix)
        return globalName and (globalName .. "_" .. suffix) or nil;
    end;

    Window.Yes = UI.Button(Buttons, name("Yes")):text(L["Yes"]):variant("primary"):grow(true, 0):onClick(function ()
        Window:answer("OnYes");
    end);
    Window.No = UI.Button(Buttons, name("No")):text(L["No"]):grow(true, 0):onClick(function ()
        Window:answer("OnNo");
    end);
    Window.Cancel = UI.Button(Buttons, name("Cancel")):text(L["Cancel"]):grow(true, 0):shown(false):onClick(function ()
        Window:answer("OnCancel");
    end);

    Window:SetScript("OnHide", Dialog.handleHide);

    if (globalName) then
        tinsert(UISpecialFrames, globalName);
    end

    return Window;
end

--- Get a dialog that isn't in use. Dialogs can be open at the same time, so each new one asks for a free window
---
---@param Pool table The windows made so far for this kind of dialog
---@param create function Gets the number of the new window and returns it
---@return table
function UI:freeDialog(Pool, create)
    for _, Window in ipairs(Pool) do
        if (not Window:IsShown()) then
            return Window;
        end
    end

    local Window = create(#Pool + 1);
    tinsert(Pool, Window);

    return Window;
end
