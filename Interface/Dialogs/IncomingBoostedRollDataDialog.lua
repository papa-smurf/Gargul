---@type GL
local _, GL = ...;

---@class IncomingBoostedRollDataDialogInterface
GL:tableSet(GL, "Interface.Dialogs.IncomingBoostedRollDataDialog", GL.Interface.Dialogs.IncomingDataDialog:new({
    name = "IncomingBoostedRollDataDialog",
    module = "BoostedRolls",
}));
