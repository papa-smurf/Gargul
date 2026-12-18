local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local WIDTH = 480;
local GLOBAL_NAME = "GargulUI_PlayerSelector_Window";

--- Pick one of the given group members, e.g. who gets an item or who disenchants
---@class PlayerSelectorInterface
---@field Window table|nil Built once, hidden and shown from then on
---@field Description table|nil
---@field Search table|nil
---@field Grid table|nil
---@field callback function|nil Gets the name of the player that was picked
---@field isVisible boolean
local PlayerSelector = {
    Window = nil,
    Description = nil,
    Search = nil,
    Grid = nil,
    callback = nil,
    isVisible = false,
};

GL.Interface.PlayerSelector = PlayerSelector; ---@type PlayerSelectorInterface

--- The confirmation a pick opens shares our strata, make sure it's not hidden behind us
---
---@return nil
local function raiseDialogs()
    for _, Dialog in pairs({ GL.Interface.Dialogs.PopupDialog, GL.Interface.Dialogs.AwardDialog, }) do
        local Current = Dialog.Current;

        if (Current and Current:IsShown()) then
            Current:Raise();
        end
    end
end

---@param description string
---@param PlayerNames string|table
---@param callback function
---@return nil
function PlayerSelector:draw(description, PlayerNames, callback)
    if (type(PlayerNames) ~= "table") then
        PlayerNames = { PlayerNames, };
    end

    local Window = self:window();
    self.callback = callback;

    local Players = {};
    for _, Member in pairs(GL.User:groupMembers()) do
        local realmlessMemberName = GL:stripRealm(Member.name);

        for _, playerName in pairs(PlayerNames) do
            if (GL:playerNamesMatch(realmlessMemberName, GL:stripRealm(playerName))) then
                tinsert(Players, {
                    id = Member.fqn,
                    name = Member.fqn,
                    classFile = Member.classFile,
                });

                break;
            end
        end
    end

    self.Description:text(description or "");
    self.Search:text("");
    self.Grid:players(Players);

    Window:Show();
    Window:Raise();
    self.isVisible = true;
    UI:remeasureWhenShown(Window, self.Description);

    self.Search:focus();
end

---@return nil
function PlayerSelector:close()
    if (self.Window and self.Window:IsShown()) then
        self.Window:Hide();
    end
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function PlayerSelector:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("PlayerSelector", GLOBAL_NAME)
        :title(L["Gargul"])
        :width(WIDTH)
        :closeOnRightClick(true);
    Window.ownedByGargul = true;
    self.Window = Window;
    tinsert(UISpecialFrames, GLOBAL_NAME);

    local Body = Window.Body;
    self.Description = UI.Text(Body):size("lg"):justify("CENTER"):fitHeight(true):linkTooltips();
    self.Search = UI.Input(Body, "GargulUI_PlayerSelector_Search"):placeholder(L["Type player name here"]);

    self.Grid = UI.PlayerGrid(Body)
        :onPick(function (Player)
            if (self.callback) then
                self.callback(GL:formatPlayerName(Player.name));
                raiseDialogs();
            end
        end)
        :attachSearch(self.Search);

    Window:HookScript("OnHide", function ()
        self.isVisible = false;
        self.callback = nil;
        self.Search:text("");
    end);

    return Window;
end
