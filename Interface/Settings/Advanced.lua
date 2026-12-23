---@type GL
local _, GL = ...;
local L = Gargul_L;

---@type SettingsOverview
local Overview = GL.Interface.Settings.Overview;

---@class AdvancedSettings
GL.Interface.Settings.Advanced = {};
local Advanced = GL.Interface.Settings.Advanced; ---@type AdvancedSettings

---@return nil
function Advanced:draw(Parent)
    GL:debug("AdvancedSettings:draw");

    Overview:drawCheckboxes({
        {
            label = L["Experimental: debug mode"],
            description = L["Enable debug mode, showing debug info in your chatbox. This is only meant for developers actively working on the Gargul add-on"],
            setting = "debugModeEnabled",
        },
        {
            label = L["Experimental: comm debug mode"],
            description = L["Enable comm debug output, showing add-on message traffic info in your chatbox."],
            setting = "commDebugEnabled",
        },
        {
            label = L["Experimental: comm session recorder (for support)"],
            description = L["Record all Gargul add-on communication this session (sends, receives, drops, timing, roll-off starts and queue pressure). Reproduce your issue, then run /gl commtrace to export a report you can share on Discord. Auto-disables after a while."],
            setting = "commTraceEnabled",
            callback = function ()
                GL.CommRecorder:setEnabled(GL.Settings:get("commTraceEnabled"));
            end,
        },
        {
            label = L["Experimental: addon usage"],
            description = L["Show Gargul's CPU and memory usage. Warning: may cause FPS drop!"],
            setting = "profilerEnabled",
            callback = function ()
                if (GL.Settings:get("profilerEnabled")) then
                    GL.Profiler:draw();
                else
                    GL.Profiler:close();
                end
            end,
        },
    }, Parent);
end
