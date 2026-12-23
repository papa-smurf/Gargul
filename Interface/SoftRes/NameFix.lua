local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.SoftRes = GL.Interface.SoftRes or {};

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_SoftResNameFix_Window";

---@class SoftResNameFix
---@field Window table|nil
local NameFix = {
    Window = nil,
};

GL.Interface.SoftRes.NameFix = NameFix; ---@type SoftResNameFix

--- Build the dialog once, it's reused for every import
---
---@return table
function NameFix:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Dialog("PopupDialog", GLOBAL_NAME, UI:theme().Windows.nameFixWidth);
    Window.Content:shown(true);
    Window.Pairings = {};
    self.Window = Window;

    return Window;
end

--- A row showing "softres name > raid member", created on first use
---
---@param Window table
---@param index number
---@return table
local function pairing(Window, index)
    if (Window.Pairings[index]) then
        return Window.Pairings[index];
    end

    local Row = UI.Card(Window.Content):padding("sm", "md"):gap("md");
    Row.From = UI.Text(Row):grow(true, 0);
    Row.Arrow = UI.Text(Row):color("muted"):text(">");
    Row.To = UI.Text(Row):grow(true, 0);

    Window.Pairings[index] = Row;

    return Row;
end

--- Ask whether misspelled soft-reserve names belong to the raid members we think they do
---
---@param Details table Proposals (soft-reserve name > raid member), ClassBySoftResName and callback(Accepted)
---@return nil
function NameFix:open(Details)
    local Window = self:window();
    local Sorted = {};

    -- Answers (counts as a no) whatever is still open before we take its place
    if (Window:IsShown()) then
        Window:Hide();
    end

    for softResName, playerName in pairs(Details.Proposals) do
        table.insert(Sorted, { from = softResName, to = playerName, });
    end

    table.sort(Sorted, function (a, b)
        return strlower(a.from) < strlower(b.from);
    end);

    for index, Pair in ipairs(Sorted) do
        local Row = pairing(Window, index);

        Row.From:text(GL:formatPlayerName(Pair.from)):color(UI:classColor(Details.ClassBySoftResName[Pair.from]));
        Row.To:text(GL:formatPlayerName(Pair.to)):color(UI:classColor(GL.Player:classByName(Pair.to, false)));
        Row:shown(true);
    end

    for index = #Sorted + 1, #Window.Pairings do
        Window.Pairings[index]:shown(false);
    end

    -- Dismissing the dialog counts as a no, and OnClose fires after yes/no too
    local answered = false;
    local answer = function (Accepted)
        if (not answered) then
            answered = true;
            Details.callback(Accepted);
        end
    end;

    Window:question(("%s\n\n%s"):format(
        L["These Softreserves look like misspelled names. Link them to these players in your raid?"],
        L["Choosing no imports the Softreserves unchanged"]
    ));

    -- The import is on hold until this is answered, so make it a deliberate choice
    Window:handlers({
        closeOnEscape = false,
        OnYes = function ()
            answer(Details.Proposals);
        end,
        OnNo = function ()
            answer({});
        end,
        OnClose = function ()
            answer({});
        end,
    });

    Window:open();
end
