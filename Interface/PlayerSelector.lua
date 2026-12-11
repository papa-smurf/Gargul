local L = Gargul_L;

---@type GL
local _, GL = ...;

local PlayerGrid = GL.Interface.PlayerGrid; ---@type PlayerGrid

--[[ CONSTANTS ]]
local WINDOW_NAME = "Gargul.Interface.PlayerSelector.Window";
local PADDING = 20;
local DESCRIPTION_TOP = 42;
local SPACING = 10;
local SEARCH_HEIGHT = 20;

--- Pick one of the given group members, e.g. who gets an item or who disenchants
---@class PlayerSelectorInterface
---@field Window Frame|nil
---@field Widgets table
---@field Grid PlayerGrid|nil
---@field callback function|nil Gets the name of the player that was picked
---@field isVisible boolean
local PlayerSelector = {
    Window = nil,
    Widgets = {},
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

        -- Legacy dialogs wrap their frame, GL.UI windows are the frame
        local Frame = Current and (Current.frame or Current);

        if (Frame and Frame.IsShown and Frame:IsShown()) then
            Frame:Raise();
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
    local Widgets = self.Widgets;
    self.callback = callback;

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

    Widgets.Description:SetText(description);
    Widgets.Search:Clear();
    self.Grid:setPlayers(Players);

    PlayerGrid.setHeightKeepingTop(Window, DESCRIPTION_TOP
        + Widgets.Description:GetStringHeight()
        + SPACING + SEARCH_HEIGHT + SPACING
        + self.Grid:height()
        + PADDING
    );

    Window:Show();
    Window:Raise();
    self.isVisible = true;

    Widgets.Search:SetFocus();
end

---@return nil
function PlayerSelector:close()
    if (self.Window and self.Window:IsShown()) then
        self.Window:Hide();
    end
end

--- Build the window once, it's hidden and shown from then on
---
---@return Frame
function PlayerSelector:window()
    if (self.Window) then
        return self.Window;
    end

    local Interface = GL.Interface;

    local Window = Interface:createWindow({
        name = WINDOW_NAME,
        width = PADDING * 2 + PlayerGrid.WIDTH,
        height = 200,
        hideMinimizeButton = true,
        hideResizeButton = true,
        hideWatermark = true,
    });
    Window:Hide();

    -- Drag anywhere, not just by the move button
    Window:RegisterForDrag("LeftButton");
    Window:SetScript("OnDragStart", function () Window:StartMoving(); end);
    Window:SetScript("OnDragStop", function ()
        Window:StopMovingOrSizing();
        Interface:storePosition(Window);
    end);

    local Title = Interface:createFontString(Window, ("|c00%s%s|r"):format(GL.Data.Constants.addonHexColor, (L["Gargul v%s"]):format(GL.version)));
    Title:SetFont(1.25, "OUTLINE");
    Title:SetPoint("TOP", Window, "TOP", 0, -18);

    local Description = Interface:createFontString(Window, "");
    Description:SetWidth(PlayerGrid.WIDTH);
    Description:SetJustifyH("CENTER");
    Description:SetPoint("TOPLEFT", Window, "TOPLEFT", PADDING, -DESCRIPTION_TOP);

    -- The template's border sticks out on the left, shift it so it lines up with the buttons
    ---@type EditBox
    local Search = Interface:inputBox(Window, nil, L["Type player name here"]);
    Search:SetPoint("TOPLEFT", Description, "BOTTOMLEFT", 6, -SPACING);
    Search:SetWidth(PlayerGrid.TILE_WIDTH * 2 + PlayerGrid.TILE_SPACING - 6);

    local Grid = PlayerGrid.new(Window, function (Player)
        if (self.callback) then
            self.callback(GL:formatPlayerName(Player.name));
            raiseDialogs();
        end
    end);
    Grid.Frame:SetPoint("TOPLEFT", Search, "BOTTOMLEFT", -6, -SPACING);
    Grid:attachSearch(Search);

    self.Widgets = {
        Description = Description,
        Search = Search,
    };
    self.Grid = Grid;
    self.Window = Window;

    Window:SetScript("OnHide", function ()
        self.isVisible = false;
        self.callback = nil;
        Search:Clear();
        Interface:storePosition(Window);
    end);

    return Window;
end
