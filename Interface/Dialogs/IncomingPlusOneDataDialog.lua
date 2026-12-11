---@type GL
local _, GL = ...;

---@class IncomingPlusOneDataDialogInterface
GL:tableSet(GL, "Interface.Dialogs.IncomingPlusOneDataDialog", GL.Interface.Dialogs.IncomingDataDialog:new({
    name = "IncomingPlusOneDataDialog",
    module = "PlusOnes",
    blockSetting = "PlusOnes.blockShareData",
}));
