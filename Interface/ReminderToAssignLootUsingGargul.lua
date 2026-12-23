local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class ReminderToAssignLootUsingGargulInterface
local ReminderToAssignLootUsingGargul = {
    Panel = nil,
};
GL.Interface.ReminderToAssignLootUsingGargul = ReminderToAssignLootUsingGargul; ---@type ReminderToAssignLootUsingGargulInterface

---@param Host Frame
---@return table
function ReminderToAssignLootUsingGargul:build(Host)
    if (self.Panel) then
        return self.Panel;
    end

    local Panel = UI.SidePanel(Host):title("Gargul");
    self.Panel = Panel;

    UI.Text(Panel.Body):text(L["Don't forget to use Gargul instead if you wish to export loot later"]):wrap(true):justify("CENTER");
    UI.Text(Panel.Body):text(L["Right-click to disable"]):size("xs"):color("dim"):justify("CENTER");

    Panel:SetScript("OnMouseUp", function (_, button)
        if (button == "RightButton") then
            GL.Settings:set("ExportingLoot.showLootAssignmentReminder", false);
            self:close();
        end
    end);

    return Panel;
end

---@param Host? Frame Defaults to the game's master looter menu
---@return nil
function ReminderToAssignLootUsingGargul:draw(Host)
    Host = Host or MasterLooterFrame;

    self:build(Host):dock(Host):open();
end

---@return nil
function ReminderToAssignLootUsingGargul:close()
    if (self.Panel) then
        self.Panel:Hide();
    end
end
