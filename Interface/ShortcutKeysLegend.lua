local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class ShortcutKeysLegendInterface
local ShortcutKeysLegend = {
    Panel = nil,
    Rows = {},
};
GL.Interface.ShortcutKeysLegend = ShortcutKeysLegend; ---@type ShortcutKeysLegendInterface

local ACTIONS = {
    { setting = "ShortcutKeys.rollOffOrAuction", label = L["Roll out"], },
    { setting = "ShortcutKeys.award", label = L["Award"], },
    { setting = "ShortcutKeys.disenchant", label = L["Disenchant"], },
};

local HOTKEYS = {
    SHIFT_CLICK = L["Shift + Click"],
    ALT_CLICK = L["Alt + Click"],
    ALT_SHIFT_CLICK = L["Alt + Shift + Click"],
    CTRL_CLICK = L["Control + Click"],
    CTRL_SHIFT_CLICK = L["Control + Shift + Click"],
    CTRL_ALT_CLICK = L["Control + Alt + Click"],
    CTRL_ALT_SHIFT_CLICK = L["Control + Alt + Shift + Click"],
};

---@return table
function ShortcutKeysLegend:build()
    if (self.Panel) then
        return self.Panel;
    end

    local Panel = UI.SidePanel():title(L["Item hotkeys"]);
    self.Panel = Panel;

    for index in ipairs(ACTIONS) do
        local Row = UI.Row(Panel.Body):gap("sm");
        Row.Label = UI.Text(Row):size("sm"):color("muted"):grow();
        Row.Key = UI.Text(Row):size("sm"):color("accent"):justify("RIGHT");
        self.Rows[index] = Row;
    end

    UI.Text(Panel.Body):text(L["Right-click to disable"]):size("xs"):color("dim"):justify("CENTER");

    Panel:SetScript("OnMouseUp", function (_, button)
        if (button == "RightButton") then
            GL.Settings:set("ShortcutKeys.showLegend", false);
            self:close();
        end
    end);

    return Panel;
end

---@param Host? Frame Defaults to the loot window
---@return nil
function ShortcutKeysLegend:draw(Host)
    local offsetY = 0;

    if (not Host) then
        -- The hotkeys are mouse clicks, and the gamepad's cursor would land on the legend
        if (GL.IsGamepadUI()) then
            return self:close();
        end

        local ElvLootFrame = _G.ElvLootFrame;
        Host = LootFrame;

        if (ElvLootFrame and ElvLootFrame:IsShown()) then
            -- Line up with ElvUI's title, which sticks out above its frame
            Host, offsetY = ElvLootFrame, 8;
        end
    end

    local Panel = self:build();
    local shown = 0;

    for index, Action in ipairs(ACTIONS) do
        local hotkey = HOTKEYS[GL.Settings:get(Action.setting)];
        local Row = self.Rows[index];

        Row.Label:text(Action.label);
        Row.Key:text(hotkey);
        Row:shown(hotkey ~= nil);
        shown = shown + (hotkey and 1 or 0);
    end

    if (shown == 0) then
        return self:close();
    end

    Panel:dock(Host, offsetY):open();
end

---@return nil
function ShortcutKeysLegend:close()
    if (self.Panel) then
        self.Panel:Hide();
    end
end
