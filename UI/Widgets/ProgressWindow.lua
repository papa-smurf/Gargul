local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIProgressWindow
local ProgressWindow = {};

--- Show how far along it is
---
---@param percentage number 0 to 100
---@return table
function ProgressWindow:progress(percentage)
    GL:cancelTimer(self.hideTimer);
    self.Bar:value((tonumber(percentage) or 0) / 100);
    self.Status:text(GL:printfn(L["Broadcast ${percentage}%"], { percentage = percentage, }));
    self:Show();

    return self;
end

--- Full bar, hides itself a moment later
---
---@return table
function ProgressWindow:finished()
    self.Bar:value(1);
    self.Status:text(L["Broadcast finished!"]);

    GL:after(2, self.hideTimer, function ()
        self:Hide();
    end);

    return self;
end

--- A small window with a progress bar, for messages that take a while to send. Build it once: progress(percentage), finished()
---
---@param identifier string
---@param globalName string
---@param title string
---@return table
function UI.ProgressWindow(identifier, globalName, title)
    local Window = UI.Window(identifier, globalName):title(title):width(UI:theme().Windows.progressWidth);
    UI:mix(Window, ProgressWindow);
    Window.hideTimer = identifier .. ".Hide";

    local Row = UI.Row(Window.Body):gap("sm");
    Window.Bar = UI.ProgressBar(Row):tone("success"):grow();
    Window.Status = UI.Text(Row):size("sm"):color("muted");

    return Window;
end
