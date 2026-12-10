local L = Gargul_L;

---@type GL
local _, GL = ...;

--[[ CONSTANTS ]]
local COLUMNS = 4;
local TILE_SPACING = 4;
local TILE_WIDTH = 127;
local TILE_HEIGHT = 22;
local BAGS_FULL_ICON = "Interface\\Icons\\INV_Misc_Bag_08";
local BAGS_FULL_ICON_SIZE = 14;
local HIGHLIGHT_BORDER = 2;

---@class PlayerGridPlayer
---@field id any Whatever the window needs to know who was picked
---@field name string Name with or without realm
---@field classFile? string
---@field bagsFull? boolean
---@field highlight? boolean Enter in an empty search box picks this player

--- Class colored buttons to pick a player with, the search box fades the ones that don't match
---@class PlayerGrid
---@field Frame Frame
---@field Tiles table Player buttons, reused between setPlayers calls
---@field Search EditBox|nil
---@field onPick fun(Player: PlayerGridPlayer)
---@field enabled boolean
---@field rows number
local PlayerGrid = {
    WIDTH = COLUMNS * TILE_WIDTH + (COLUMNS - 1) * TILE_SPACING,
    TILE_WIDTH = TILE_WIDTH,
    TILE_HEIGHT = TILE_HEIGHT,
    TILE_SPACING = TILE_SPACING,
};
PlayerGrid.__index = PlayerGrid;
GL.Interface.PlayerGrid = PlayerGrid; ---@type PlayerGrid

---@param classFile? string
---@return number, number, number
local function classColor(classFile)
    if (type(classFile) ~= "string" or classFile == "") then
        return .6, .6, .6;
    end

    local r, g, b = GetClassColor(strupper(classFile));
    if (not r) then
        return .6, .6, .6;
    end

    return r, g, b;
end

--- A red bag on the right of a button, shown when that player's bags are full
---
---@param Parent Button
---@param inset number Distance from the right edge
---@return Texture
function PlayerGrid.bagsFullIcon(Parent, inset)
    local Icon = Parent:CreateTexture(nil, "OVERLAY");
    Icon:SetSize(BAGS_FULL_ICON_SIZE, BAGS_FULL_ICON_SIZE);
    Icon:SetPoint("RIGHT", Parent, "RIGHT", -inset, 0);
    Icon:SetTexture(BAGS_FULL_ICON);
    Icon:SetTexCoord(.08, .92, .08, .92);
    Icon:SetVertexColor(1, .35, .35);
    Icon:Hide();

    return Icon;
end

--- Resize downwards, so what's at the top of the window stays where the player is looking
---
---@param Window Frame|table A frame or an AceGUI widget
---@param height number
---@return nil
function PlayerGrid.setHeightKeepingTop(Window, height)
    local Frame = Window.frame or Window;
    local left, top = Frame:GetLeft(), Frame:GetTop();

    if (left and top) then
        Window:ClearAllPoints();
        Window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top);
    end

    Window:SetHeight(height);
end

---@param Parent Frame
---@param onPick fun(Player: PlayerGridPlayer)
---@return PlayerGrid
function PlayerGrid.new(Parent, onPick)
    local Grid = setmetatable({
        Frame = CreateFrame("Frame", nil, Parent),
        Tiles = {},
        Search = nil,
        onPick = onPick,
        enabled = true,
        rows = 1,
    }, PlayerGrid);

    Grid.Frame:SetSize(PlayerGrid.WIDTH, TILE_HEIGHT);

    return Grid;
end

--- Filter on what's typed in this box, Enter picks the match
---
---@param Search EditBox
---@return nil
function PlayerGrid:attachSearch(Search)
    self.Search = Search;

    Search:SetScript("OnTextChanged", function ()
        self:applySearch();
    end);
    Search:SetScript("OnEnterPressed", function ()
        self:pickSearchMatch();
    end);
    Search:SetScript("OnEscapePressed", function ()
        Search:Clear();
    end);
end

---@return nil
function PlayerGrid:clearSearch()
    if (self.Search) then
        self.Search:Clear();
    end
end

--- Disabled buttons are faded and can't be picked
---
---@param enabled boolean
---@return nil
function PlayerGrid:setEnabled(enabled)
    self.enabled = enabled;

    for _, Tile in ipairs(self.Tiles) do
        Tile:SetEnabled(enabled);
    end

    self:applySearch();
end

---@return number
function PlayerGrid:height()
    return self.rows * (TILE_HEIGHT + TILE_SPACING) - TILE_SPACING;
end

--- A player button, created on first use
---
---@param index number
---@return Button
function PlayerGrid:tile(index)
    if (self.Tiles[index]) then
        return self.Tiles[index];
    end

    local Tile = CreateFrame("Button", nil, self.Frame);
    Tile:SetSize(TILE_WIDTH, TILE_HEIGHT);
    Tile:RegisterForClicks("LeftButtonUp");
    Tile:SetMotionScriptsWhileDisabled(true);
    Tile:SetEnabled(self.enabled);

    -- Sticks out behind the background, so only its edge shows
    Tile.Glow = Tile:CreateTexture(nil, "BACKGROUND", nil, -8);
    Tile.Glow:SetPoint("TOPLEFT", Tile, "TOPLEFT", -HIGHLIGHT_BORDER, HIGHLIGHT_BORDER);
    Tile.Glow:SetPoint("BOTTOMRIGHT", Tile, "BOTTOMRIGHT", HIGHLIGHT_BORDER, -HIGHLIGHT_BORDER);
    Tile.Glow:SetColorTexture(1, .82, 0);
    Tile.Glow:Hide();

    Tile.Background = Tile:CreateTexture(nil, "BACKGROUND");
    Tile.Background:SetAllPoints(Tile);

    Tile.Stripe = Tile:CreateTexture(nil, "ARTWORK");
    Tile.Stripe:SetPoint("TOPLEFT", Tile, "TOPLEFT");
    Tile.Stripe:SetPoint("BOTTOMLEFT", Tile, "BOTTOMLEFT");
    Tile.Stripe:SetWidth(3);

    local Highlight = Tile:CreateTexture(nil, "HIGHLIGHT");
    Highlight:SetAllPoints(Tile);
    Highlight:SetColorTexture(1, 1, 1, .15);

    Tile.Name = Tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
    Tile.BagsFull = PlayerGrid.bagsFullIcon(Tile, 4);

    Tile.Name:SetPoint("LEFT", Tile, "LEFT", 8, 0);
    Tile.Name:SetPoint("RIGHT", Tile, "RIGHT", -4, 0);
    Tile.Name:SetJustifyH("LEFT");
    Tile.Name:SetWordWrap(false);

    Tile:SetScript("OnClick", function ()
        if (self.enabled and Tile.Player) then
            self.onPick(Tile.Player);
        end
    end);
    Tile:SetScript("OnEnter", function ()
        GameTooltip:SetOwner(Tile, "ANCHOR_TOP");
        GameTooltip:SetText(Tile.fullName or "", Tile.r, Tile.g, Tile.b);

        if (Tile.Player and Tile.Player.bagsFull) then
            GameTooltip:AddLine(L["Bags full"], 1, .3, .3);
        end

        GameTooltip:Show();
    end);
    Tile:SetScript("OnLeave", function ()
        GameTooltip:Hide();
    end);

    self.Tiles[index] = Tile;

    return Tile;
end

--- Show these players, sorted by name
---
---@param Players PlayerGridPlayer[]
---@return nil
function PlayerGrid:setPlayers(Players)
    local Sorted, ShortNames, NameCount = {}, {}, {};

    for _, Player in ipairs(Players) do
        local shortName = GL:formatPlayerName(Player.name, { includeRealm = "never", });
        ShortNames[Player] = shortName;
        NameCount[strlower(shortName)] = (NameCount[strlower(shortName)] or 0) + 1;
        table.insert(Sorted, Player);
    end

    table.sort(Sorted, function (a, b)
        return strlower(ShortNames[a]) < strlower(ShortNames[b]);
    end);

    -- Fill top to bottom, then left to right: the alphabetical order reads down each column
    self.rows = math.max(1, math.ceil(#Sorted / COLUMNS));
    for index, Player in ipairs(Sorted) do
        local Tile = self:tile(index);
        local column = math.floor((index - 1) / self.rows);
        local row = (index - 1) % self.rows;
        local r, g, b = classColor(Player.classFile);
        local shortName = ShortNames[Player];
        local fullName = GL:formatPlayerName(Player.name, { includeRealm = "always", });
        local opacity = Player.bagsFull and .4 or 1;

        Tile.Player = Player;
        Tile.fullName = fullName;
        Tile.searchName = strlower(shortName);
        Tile.r, Tile.g, Tile.b = r, g, b;

        Tile.Background:SetColorTexture(r * .2, g * .2, b * .2, .9);
        Tile.Stripe:SetColorTexture(r, g, b, opacity);
        Tile.Glow:SetShown(Player.highlight == true);

        -- Only show realms when two players share a name
        Tile.Name:SetText(NameCount[strlower(shortName)] > 1 and fullName or shortName);
        Tile.Name:SetTextColor(r, g, b, opacity);
        Tile.BagsFull:SetShown(Player.bagsFull == true);
        Tile.Name:SetPoint("RIGHT", Tile, "RIGHT", Player.bagsFull and -(BAGS_FULL_ICON_SIZE + 8) or -4, 0);

        Tile:ClearAllPoints();
        Tile:SetPoint("TOPLEFT", self.Frame, "TOPLEFT",
            column * (TILE_WIDTH + TILE_SPACING),
            -(row * (TILE_HEIGHT + TILE_SPACING))
        );
        Tile:Show();
    end

    for index = #Sorted + 1, #self.Tiles do
        self.Tiles[index].Player = nil;
        self.Tiles[index]:Hide();
    end

    self.Frame:SetHeight(self:height());
    self:applySearch();
end

---@return string
function PlayerGrid:phrase()
    return self.Search and strlower(strtrim(self.Search:GetText())) or "";
end

--- The player buttons whose name contains what's typed in the search box
---
---@return table
function PlayerGrid:searchMatches()
    local Matches = {};
    local phrase = self:phrase();

    for _, Tile in ipairs(self.Tiles) do
        if (Tile.Player
            and (phrase == "" or strfind(Tile.searchName, phrase, 1, true))
        ) then
            table.insert(Matches, Tile);
        end
    end

    return Matches;
end

--- Fade the buttons that don't match the search, without moving them
---
---@return nil
function PlayerGrid:applySearch()
    local Matching = {};
    for _, Tile in ipairs(self:searchMatches()) do
        Matching[Tile] = true;
    end

    for _, Tile in ipairs(self.Tiles) do
        Tile:SetAlpha((Matching[Tile] and 1 or .2) * (self.enabled and 1 or .4));
    end
end

--- Enter in the search box: pick the only match, the only exact name match, or the highlighted player when nothing's typed
---
---@return nil
function PlayerGrid:pickSearchMatch()
    if (not self.enabled) then
        return;
    end

    local phrase = self:phrase();
    local Matches = {};

    for _, Tile in ipairs(self:searchMatches()) do
        if (phrase ~= "" or Tile.Player.highlight) then
            table.insert(Matches, Tile);
        end
    end

    local Match = #Matches == 1 and Matches[1] or nil;
    if (not Match and phrase ~= "") then
        for _, Tile in ipairs(Matches) do
            if (Tile.searchName == phrase) then
                if (Match) then
                    return;
                end

                Match = Tile;
            end
        end
    end

    if (Match) then
        self.Search:ClearFocus();
        self.onPick(Match.Player);
    end
end
