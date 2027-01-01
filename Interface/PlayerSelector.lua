local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_PlayerSelector_Window";

---@class PlayerSelectorDetails
---@field description? string
---@field Players UIPlayerGridPlayer[]
---@field onPick fun(Player: UIPlayerGridPlayer)
---@field onOther? fun(name: string) Allows typing the name of someone who isn't listed
---@field otherText? string Format of the button that picks the typed name, "Add %s" by default

--- Pick a player, e.g. who gets an item, who disenchants or who goes in a raid group
---@class PlayerSelectorInterface
---@field Window table|nil Built once, hidden and shown from then on
---@field Description table|nil
---@field Search table|nil
---@field Grid table|nil
---@field OtherButton table|nil Picks the typed name when it isn't listed
---@field Details PlayerSelectorDetails|nil What it's open for, nil while hidden
---@field isVisible boolean
local PlayerSelector = {
    Window = nil,
    Description = nil,
    Search = nil,
    Grid = nil,
    OtherButton = nil,
    Details = nil,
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

--- Pick one of the given group members
---
---@param description string
---@param PlayerNames string|table
---@param callback function
---@return nil
function PlayerSelector:draw(description, PlayerNames, callback)
    if (type(PlayerNames) ~= "table") then
        PlayerNames = { PlayerNames, };
    end

    local Players = {};
    for _, Member in pairs(GL.User:groupMembers()) do
        local realmlessMemberName = GL:stripRealm(Member.name);

        for _, playerName in pairs(PlayerNames) do
            if (GL:playerNamesMatch(realmlessMemberName, GL:stripRealm(playerName))) then
                table.insert(Players, {
                    id = Member.fqn,
                    name = Member.fqn,
                    classFile = Member.classFile,
                });

                break;
            end
        end
    end

    self:open({
        description = description,
        Players = Players,
        onPick = function (Player)
            if (callback) then
                callback(GL:formatPlayerName(Player.name));
            end
        end,
    });
end

--- Pick one of the given players, in the group or not. Whoever opens it closes it
---
---@param Details PlayerSelectorDetails
---@return nil
function PlayerSelector:open(Details)
    local Window = self:window();
    self.Details = Details;

    self.Description:text(Details.description or "");
    self.Search:text("");
    self.Grid:players(Details.Players):shown(Details.Players[1] ~= nil);
    self:refreshOtherButton();

    Window:Show();
    Window:Raise();
    self.isVisible = true;
    UI:flush();

    self.Search:focus();
end

---@return nil
function PlayerSelector:close()
    if (self.Window and self.Window:IsShown()) then
        self.Window:Hide();
    end
end

--- The typed name, nil when it's a listed player or when only listed players can be picked
---
---@return string|nil
function PlayerSelector:otherName()
    local typed = strtrim(self.Search:getText());

    if (typed == "" or not self.Details or not self.Details.onOther) then
        return;
    end

    for _, Tile in ipairs(self.Grid.Tiles) do
        if (Tile.Player and Tile.searchName == strlower(typed)) then
            return;
        end
    end

    return GL:capitalize(typed);
end

---@return nil
function PlayerSelector:refreshOtherButton()
    local name = self:otherName();

    self.OtherButton:text(name and (self.Details.otherText or L["Add %s"]):format(name) or ""):shown(name ~= nil);
end

---@return nil
function PlayerSelector:pickOther()
    local name = self:otherName();

    if (name) then
        self.Details.onOther(name);
        raiseDialogs();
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
        :width(UI:theme().Windows.playerSelectorWidth)
        :closeOnRightClick(true);
    self.Window = Window;
    Window:escape();

    local Body = Window.Body;
    self.Description = UI.Text(Body):size("lg"):justify("CENTER"):fitHeight(true):linkTooltips();
    self.Search = UI.Input(Body, "GargulUI_PlayerSelector_Search"):search():placeholder(L["Type player name here"]);

    self.Grid = UI.PlayerGrid(Body)
        :onPick(function (Player)
            if (self.Details) then
                self.Details.onPick(Player);
                raiseDialogs();
            end
        end)
        :attachSearch(self.Search);

    self.OtherButton = UI.Button(Body):shown(false):onClick(function ()
        self:pickOther();
    end);

    self.Search.EditBox:HookScript("OnTextChanged", function ()
        self:refreshOtherButton();
    end);
    self.Search:onSubmit(function ()
        if (self.Grid:matches()[1]) then
            self.Grid:pickMatch();
        else
            self:pickOther();
        end
    end);

    Window:HookScript("OnHide", function ()
        -- Still shown means the whole interface was hidden (Alt-Z)
        if (Window:IsShown()) then
            return;
        end

        self.isVisible = false;
        self.Details = nil;
        self.Search:text("");
    end);

    return Window;
end
