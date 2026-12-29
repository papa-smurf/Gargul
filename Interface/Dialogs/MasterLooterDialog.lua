local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class MasterLooterPopupInterface
GL.Interface.MasterLooterDialog = {
    _initialized = false,
    isVisible = false,
    announcedConflictingAddons = false,
    announcedUseOfGargul = false,
    showedMasterLooterDialog = false,
    VersionCheckTimer = nil,
};
local MasterLooterDialog = GL.Interface.MasterLooterDialog; ---@type MasterLooterPopupInterface

---@return nil
function MasterLooterDialog:_init()
    if (self._initialized) then
        return;
    end

    self._initialized = true;

    GL.Events:register("MasterLooterObtainedListener", "GL.USER_OBTAINED_MASTER_LOOTER", function ()
        if (self.VersionCheckTimer) then
            GL:debug("Cancel MasterLooterDialog.VersionCheckTimer");

            GL:cancelTimer(self.VersionCheckTimer);
            self.VersionCheckTimer = nil;
        end

        if (not self.showedMasterLooterDialog
            and GL.Settings:get("MasterLooting.autoOpenMasterLooterDialog")
        ) then
            self.showedMasterLooterDialog = true;
            self:draw();
        end

        if (not self.announcedUseOfGargul
            and GL.Settings:get("MasterLooting.announceMasterLooter")
        ) then
            self.announcedUseOfGargul = true;
            self:flightAttendant();
        end

        -- Announce potential addon conflicts
        if (not self.announcedConflictingAddons) then
            self.announcedConflictingAddons = true;
            self:announceConflictingAddons();
        end

        -- Make sure we periodically check whether the master looter's Gargul version is up-to-date
        GL:debug("Schedule new MasterLooterDialog.VersionCheckTimer");
        self.VersionCheckTimer = GL:interval(1800, "Dialogs.MasterLooterDialog.VersionCheckTimer", function ()
            GL:debug("Run MasterLooterDialog.VersionCheckTimer");

            GL.Version:inspectQuietly();
        end);

        GL.Version:inspectQuietly();
    end);

    GL.Events:register("MasterLooterLostListener", "GL.USER_LOST_MASTER_LOOTER", function ()
        if (self.VersionCheckTimer) then
            GL:debug("Cancel MasterLooterDialog.VersionCheckTimer");

            GL:cancelTimer(self.VersionCheckTimer);
            self.VersionCheckTimer = nil;
        end
    end);
end

--- Announce the use of Gargul to the rest of the raid
---
---@return nil
---
--- /script _G.Gargul.Interface.MasterLooterDialog:flightAttendant();
function MasterLooterDialog:flightAttendant()
    local function announce()
        local message = L.CHAT["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"];
        local stw = not GL:strContains(strlower(message), L["Gargul"]);

        GL:sendChatMessage(
            message,
            "GROUP",
            nil,
            nil,
            stw
        );
    end

    -- If the add-on has not been loaded for that long yet we need
    -- to set a delay for the announcement message
    local addonLoadedInSeconds = GetServerTime() - GL.loadedOn;

    -- No need to announce if it's < 5 since it's most likely a /reload
    if (addonLoadedInSeconds >= 5) then
        announce();
    end
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function MasterLooterDialog:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("MasterLooterDialog", "GargulUI_MasterLooterDialog_Window")
        :title((L["Gargul v%s"]):format(GL.version))
        :width(UI:theme().Windows.masterLooterDialogWidth)
        :closeOnRightClick(true);
    Window:SetScript("OnHide", function ()
        self.isVisible = Window:IsShown(); -- Alt-Z hides the interface, not the window
    end);
    Window:escape();
    self.Window = Window;

    UI.Text(Window.Body):text(L["You were given the role of Master Looter"]):size("lg"):justify("CENTER"):fitHeight();

    local Buttons = UI.Row(Window.Body):gap("sm");

    self.SoftRes = UI.Button(Buttons):grow(true, 0):onClick(function ()
        if (GL.SoftRes:available()) then
            GL.SoftRes:clear();
            self:refreshButtons();
            return;
        end

        GL.SoftRes:draw();
    end);

    self.TMB = UI.Button(Buttons):grow(true, 0):onClick(function ()
        if (GL.TMB:available()) then
            GL.TMB:clear();
            self:refreshButtons();
            return;
        end

        GL.TMB:draw();
    end);

    UI.Button(Buttons):text(L["GDKP"]):grow(true, 0):onClick(function ()
        GL.Interface.GDKP.Overview:open();
    end);

    UI.Button(Buttons):text(L["+1"]):onClick(function ()
        GL.Interface.PlusOnes.Overview:draw();
    end);

    self.AutoOpen = UI.Checkbox(Window.Body):text(L["Open this window automatically"]):onChange(function (_, checked)
        GL.Settings:set("MasterLooting.autoOpenMasterLooterDialog", checked);
    end);

    GL.Events:register("MasterLooterSoftResImportedListener", "GL.SOFTRES_IMPORTED", function ()
        self:refreshButtons();
    end);
    GL.Events:register("MasterLooterSoftResChangedListener", "GL.SOFTRES_CHANGED", function ()
        self:refreshButtons();
    end);
    GL.Events:register("MasterLooterTMBImportedListener", "GL.TMB_IMPORTED", function ()
        self:refreshButtons();
    end);

    return Window;
end

--- Import or clear, depending on what's loaded
---
---@return nil
function MasterLooterDialog:refreshButtons()
    if (not self.Window) then
        return;
    end

    self.SoftRes:text(GL.SoftRes:available() and L["Clear Softres"] or L["Import Softres"]);
    self.TMB:text(GL.TMB:available() and L["Clear TMB"] or L["Import TMB"]);
end

---@return nil
---
---@test /script _G.Gargul.Interface.MasterLooterDialog:draw();
function MasterLooterDialog:draw()
    if (self.isVisible) then
        return;
    end

    self.isVisible = true;

    local Window = self:window();

    self:refreshButtons();
    self.AutoOpen:checked(GL.Settings:get("MasterLooting.autoOpenMasterLooterDialog", true) and true or false);

    Window:Show();
    Window:Raise();
    UI:flush();
end

---@return nil
function MasterLooterDialog:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end

--- Announce conflicting addons, if any
---@return nil
function MasterLooterDialog:announceConflictingAddons()
    local ConflictingAddons = {};
    local addonLoadedFunction = IsAddOnLoaded or C_AddOns.IsAddOnLoaded;

    for _, addon in pairs(GL.Data.Constants.GargulConflictsWith) do
        if (addonLoadedFunction(addon)) then
            table.insert(ConflictingAddons, addon);
        end
    end

    if (GL:empty(ConflictingAddons)) then
        return;
    end

    GL:warning((L["You have one or more addons installed that can potentially cause Gargul to misfunction: %s"]):format(
        table.concat(ConflictingAddons, ", ")
    ));
end

GL:registerForInit(MasterLooterDialog);
