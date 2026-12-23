local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

GL.Interface.GargulMasterLoot = GL.Interface.GargulMasterLoot or {};

--[[ CONSTANTS ]]
local MAXIMUM_VISIBLE_LINES = 8;
local IDENTIFIER = "GargulMasterLootViolation";
local GLOBAL_NAME = "GargulUI_GargulMasterLootViolation_Window";
local SHOW_TIMER_ID = "GML.ViolationPopup.Show";
local SOUND_INTERVAL = 3;

--- The (intrusive) popup the master looter gets whenever a player deviates
---@class GargulMasterLootViolationPopup
---@field Violations table
---@field Window table|nil Built once, hidden and shown from then on
---@field soundPlayedAt number
local ViolationPopup = {
    Violations = {},
    Window = nil,
    soundPlayedAt = 0,
};

GL.Interface.GargulMasterLoot.ViolationPopup = ViolationPopup; ---@type GargulMasterLootViolationPopup

--- Raise a violation: print it, make noise and show it until acknowledged
---
---@param Violation table { name, kind, reason, itemLink? }
---@return nil
function ViolationPopup:report(Violation)
    table.insert(self.Violations, Violation);

    GL:warning((L["Gargul Master Loot: %s %s%s"]):format(
        tostring(Violation.name),
        tostring(Violation.reason),
        Violation.itemLink and (" - " .. Violation.itemLink) or ""
    ));

    -- This is a tamper alert, it's loud on purpose and ignores the "no sounds" setting
    if (GetTime() - self.soundPlayedAt >= SOUND_INTERVAL) then
        self.soundPlayedAt = GetTime();
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master");
    end

    -- Violations tend to come in bunches (one per player when a roll ends), show them together
    GL:after(.1, SHOW_TIMER_ID, function ()
        self:show();
    end);
end

---@return table
function ViolationPopup:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Dialog(IDENTIFIER, GLOBAL_NAME, UI:theme().MasterLoot.dialogWidth)
        :title(L["Gargul Master Loot"]);
    Window.Close:shown(false);
    Window.No:shown(false);
    Window.Content:shown(true);
    Window:handlers({ closeOnEscape = false, });
    Window:question(L["Gargul Master Loot warning"]);
    Window.Question:font("bold"):color("danger");

    Window.Lines = {};
    for index = 1, MAXIMUM_VISIBLE_LINES do
        Window.Lines[index] = UI.Text(Window.Content):justify("CENTER"):fitHeight(true):linkTooltips();
    end
    Window.Earlier = UI.Text(Window.Content):size("sm"):color("muted"):justify("CENTER"):fitHeight();

    Window.Yes:text(L["Acknowledge"]):onClick(function ()
        self.Violations = {};
        Window:Hide();
    end);

    self.Window = Window;

    return Window;
end

--- (Re)show the popup with every unacknowledged violation
---
---@return nil
function ViolationPopup:show()
    local Window = self:window();
    local total = #self.Violations;
    local first = math.max(1, total - MAXIMUM_VISIBLE_LINES + 1);

    for slot, Line in ipairs(Window.Lines) do
        local Violation = self.Violations[first + slot - 1];

        Line:shown(Violation ~= nil);

        if (Violation) then
            Line:text(("|c%s%s|r %s%s"):format(
                UI:hex(UI:color("accent")),
                tostring(Violation.name),
                tostring(Violation.reason),
                Violation.itemLink and (" - " .. Violation.itemLink) or ""
            ));
        end
    end

    Window.Earlier:text(first > 1 and (L["... and %d earlier warnings"]):format(first - 1) or "");
    Window.Earlier:shown(first > 1);

    if (Window:IsShown()) then
        Window:Raise();
    else
        Window:open();

        -- Until the player moves it, keep it clear of the assign window in the middle of the screen
        if (not GL.Settings:get(("UI.%s.Position.point"):format(IDENTIFIER))) then
            Window:ClearAllPoints();
            Window:SetPoint("TOP", UIParent, "TOP", 0, -UI:theme().MasterLoot.warningTop);
        end
    end

    UI:flush();
end
