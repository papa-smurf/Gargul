---@type GL
local _, GL = ...;

--- Windows and dialogs register themselves on this table, build them with GL.UI
---@class Interface
local Interface = {
    Colors = {
        POOR = "9D9D9D",
        UNCOMMON = "1EFF00",
        RARE = "0070DD",
    },
};

GL.Interface = Interface; ---@type Interface
