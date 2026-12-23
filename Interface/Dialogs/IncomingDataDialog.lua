local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--- Confirm data (+1s, boosted rolls) broadcasted by another player, with the option to always trust that player
---@class IncomingDataDialog
GL:tableSet(GL, "Interface.Dialogs.IncomingDataDialog", {});
local IncomingDataDialog = GL.Interface.Dialogs.IncomingDataDialog; ---@type IncomingDataDialog

--- Make a dialog class
---
---@param Config table name, module (name of the GL module that has playerIsTrusted, markPlayerAsTrusted and removePlayerFromTrusted), blockSetting (optional setting that blocks all incoming data)
---@return table
function IncomingDataDialog:new(Config)
    local Dialog = { Windows = {}, };

    ---@param number number
    ---@return table
    local function create(number)
        local globalName = ("GargulUI_%s_Window%d"):format(Config.name, number);
        local Window = UI.Dialog("PopupDialog", globalName, UI:theme().Windows.incomingDataWidth);

        Window.Content:shown(true);
        Window.Trust = UI.Checkbox(Window.Content, globalName .. "_Trust");
        Window.Trust:onChange(function (_, checked)
            if (not Window.sender) then
                return;
            end

            if (checked) then
                GL[Config.module]:markPlayerAsTrusted(Window.sender);
            else
                GL[Config.module]:removePlayerFromTrusted(Window.sender);
            end
        end);

        if (Config.blockSetting) then
            Window.Block = UI.Checkbox(Window.Content, globalName .. "_Block"):text(L["Block all incoming +1 shared data"]);
            Window.Block:onChange(function (_, checked)
                GL.Settings:set(Config.blockSetting, checked);
            end);
        end

        return Window;
    end

    --- Dialog: question, sender, OnYes, OnNo
    ---
    ---@param Details table
    ---@return nil
    function Dialog:open(Details)
        local Window = UI:freeDialog(self.Windows, create);
        local sender = not GL:empty(Details.sender) and Details.sender or nil;

        Window:question(Details.question);
        Window:handlers({
            OnYes = Details.OnYes,
            OnNo = Details.OnNo,
        });

        Window.sender = nil; -- Setting the checkbox below shouldn't change anything
        Window.Trust:shown(sender ~= nil);

        if (sender) then
            Window.Trust:text((L["Automatically accept incoming broadcasts from %s"]):format(GL:formatPlayerName(sender, { colorize = true, })));
            Window.Trust:checked(GL[Config.module]:playerIsTrusted(sender) and true or false);
            Window.sender = sender;
        end

        if (Window.Block) then
            Window.Block:checked(GL.Settings:get(Config.blockSetting, false) and true or false);
        end

        Window:open();
        self.Current = Window;
    end

    return Dialog;
end
