local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GargulMasterLootRosterCheck_Window";

--- Shown to the master looter when not everyone is ready to start Gargul Master Loot
--- The master looter can remove those players, try again or cancel
---@class GargulMasterLootRosterCheck
---@field Window table|nil Built once, hidden and shown from then on
local RosterCheck = {
    Window = nil,
};

GL.Interface.GargulMasterLoot.RosterCheck = RosterCheck; ---@type GargulMasterLootRosterCheck

---@return table
function RosterCheck:window()
    if (self.Window) then
        return self.Window;
    end

    local Style = UI:theme().MasterLoot;
    local Window = UI.Dialog("PopupDialog", GLOBAL_NAME, Style.dialogWidth)
        :title(L["Gargul Master Loot"]);
    Window.Close:shown(false);
    Window.Content:shown(true);
    Window:handlers({ closeOnEscape = false, }, true);
    Window:question(L["These players are not ready:"]);

    Window.List = UI.List(Window.Content)
        :rowHeight(Style.rosterRowHeight)
        :maxRows(Style.rosterRows)
        :rowBuilder(function (Row)
            Row.Name = UI.Text(Row):font("bold")
                :point("TOPLEFT", "lg", "-xs")
                :point("TOPRIGHT", "-lg", "-xs");
            Row.Status = UI.Text(Row):size("sm"):color("muted")
                :point("BOTTOMLEFT", "lg", "xs")
                :point("BOTTOMRIGHT", "-lg", "xs");
        end)
        :rowFiller(function (Row, Entry)
            local Color = Entry.classFile and UI:classColor(Entry.classFile) or UI:color("text");

            Row.Name:text(Entry.name):color(Color);
            Row.Status:text((GL.GargulMasterLoot.Mode:memberStatus(Entry)));
        end);

    -- Removing players is drastic, so it isn't the highlighted button
    Window.Yes:text(L["Remove them"]):variant("default");
    Window.No:text(L["Check again"]):variant("primary");

    self.Window = Window;

    return Window;
end

--- Show the players that aren't ready
---
---@param NotReady table Member entries
---@param Handlers table { remove: function, retry: function, cancel: function }
---@return nil
function RosterCheck:show(NotReady, Handlers)
    local Window = self:window();

    local answer = function (handler)
        return function ()
            self:hide();
            handler();
        end;
    end;

    Window.Yes:onClick(answer(Handlers.remove));
    Window.No:onClick(answer(Handlers.retry));
    Window.Cancel:onClick(answer(Handlers.cancel));
    Window.List:items(NotReady);

    Window:open();
    UI:flush();
end

---@return nil
function RosterCheck:hide()
    if (self.Window) then
        self.Window:Hide();
    end
end
