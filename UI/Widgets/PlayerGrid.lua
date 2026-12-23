local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIPlayerGridPlayer
---@field id any Whatever the window needs to know who was picked
---@field name string Name with or without realm
---@field classFile? string
---@field bagsFull? boolean
---@field highlight? boolean Enter in an empty search box picks this player
---@field inactive? boolean Gray and listed last, can still be picked
---@field note? string Extra line in the tooltip

---@class UIPlayerGrid
local PlayerGrid = {};

--- Called with (Player) when a player button is clicked or picked through the search box
---
---@param handler fun(Player: UIPlayerGridPlayer)|nil
---@return table
function PlayerGrid:onPick(handler)
    self.onPickHandler = handler;

    return self;
end

--- Disabled buttons are faded and can't be picked
---
---@param enabled boolean
---@return table
function PlayerGrid:enabled(enabled)
    self.isEnabled = enabled ~= false;

    return self:restyleTiles();
end

--- Number of columns, defaults to the theme's
---
---@param columns? number
---@return table
function PlayerGrid:columns(columns)
    self.columnCount = columns;
    self.rows = math.max(1, math.ceil(#self.Sorted / self:columnTotal()));
    self:arrangeTiles();

    return self:invalidate();
end

---@return number
function PlayerGrid:columnTotal()
    return self.columnCount or UI:theme().PlayerGrid.columns;
end

---@return number
function PlayerGrid:rowCount()
    return self.rows;
end

---@param Tile Button
---@return nil
local function styleTile(Tile)
    local Grid = Tile.Grid;
    local Player = Tile.Player;

    if (not Player) then
        return;
    end

    local Style = UI:theme().PlayerGrid;
    local Color = UI:classColor(Player.classFile);
    local hovered = Tile.isHovered and Grid.isEnabled;
    local Ring = Player.highlight and Style.highlightRing or UI:fade(Color, hovered and Style.hoverRingAlpha or Style.ringAlpha);

    Tile.Surface:colors(UI:fade(Color, hovered and Style.hoverFillAlpha or Style.fillAlpha), Ring);
    Tile.Name:SetTextColor(Color[1], Color[2], Color[3], Player.bagsFull and Style.fullBagsAlpha or 1);
    Tile:SetAlpha((Tile.matches and 1 or Style.dimmedAlpha) * (Grid.isEnabled and 1 or Style.disabledAlpha));

    -- Class colors come back on hover, a faded one is too easily mistaken for a dark one
    if (Player.inactive and not hovered) then
        Tile.Surface:colors(UI:color("clear"), Style.inactiveRing);
        Tile.Name:SetTextColor(unpack(Style.inactiveText));
    end
end

---@param Tile Button
---@return nil
local function applyTileStyle(Tile)
    local Style = UI:theme().PlayerGrid;
    local padding = UI:space(Style.paddingX);

    Tile.Surface:shape(Style.radius, Style.texture);
    UI:applyFont(Tile.Name, "regular", Style.size);
    Tile.Name:ClearAllPoints();
    Tile.Name:SetPoint("LEFT", Tile, "LEFT", padding, 0);
    Tile.Name:SetPoint("RIGHT", Tile, "RIGHT", Tile.Player and Tile.Player.bagsFull and -(Style.fullBagsSize + padding * 2) or -padding, 0);

    Tile.FullBags:SetSize(Style.fullBagsSize, Style.fullBagsSize);
    Tile.FullBags:ClearAllPoints();
    Tile.FullBags:SetPoint("RIGHT", Tile, "RIGHT", -padding, 0);
    Tile.FullBags:SetTexture(Style.fullBagsTexture);
    Tile.FullBags:SetVertexColor(unpack(Style.fullBags));

    styleTile(Tile);
end

--- A player button, created on first use
---
---@param index number
---@return Button
function PlayerGrid:tile(index)
    if (self.Tiles[index]) then
        return self.Tiles[index];
    end

    local Tile = CreateFrame("Button", nil, self);
    Tile.Grid = self;
    Tile:RegisterForClicks("LeftButtonUp");
    Tile.Surface = UI:surface(Tile, UI:theme().PlayerGrid.radius);
    Tile.Name = Tile:CreateFontString(nil, "OVERLAY");
    Tile.Name:SetJustifyH("LEFT");
    Tile.Name:SetWordWrap(false);
    Tile.FullBags = Tile:CreateTexture(nil, "OVERLAY");
    Tile.FullBags:SetTexCoord(.08, .92, .08, .92);
    Tile.FullBags:Hide();

    Tile:SetScript("OnClick", function ()
        if (self.isEnabled and Tile.Player and self.onPickHandler) then
            self.onPickHandler(Tile.Player);
        end
    end);
    Tile:SetScript("OnEnter", function ()
        Tile.isHovered = true;
        styleTile(Tile);

        local Color = UI:classColor(Tile.Player and Tile.Player.classFile);
        GameTooltip:SetOwner(Tile, "ANCHOR_TOP");
        GameTooltip:SetText(Tile.fullName or "", Color[1], Color[2], Color[3]);

        if (Tile.Player and Tile.Player.bagsFull) then
            local Danger = UI:theme().PlayerGrid.fullBags;
            GameTooltip:AddLine(L["Bags full"], Danger[1], Danger[2], Danger[3]);
        end

        if (Tile.Player and Tile.Player.note) then
            local Text = UI:color("text");
            GameTooltip:AddLine(Tile.Player.note, Text[1], Text[2], Text[3]);
        end

        GameTooltip:Show();
    end);
    Tile:SetScript("OnLeave", function ()
        Tile.isHovered = false;
        styleTile(Tile);
        UI:hideTooltip(Tile);
    end);

    self.Tiles[index] = Tile;
    applyTileStyle(Tile);

    return Tile;
end

--- Show these players sorted by name, inactive ones last
---
---@param Players UIPlayerGridPlayer[]
---@return table
function PlayerGrid:players(Players)
    local Sorted, ShortNames, NameCount = {}, {}, {};

    for _, Player in ipairs(Players or {}) do
        local shortName = GL:formatPlayerName(Player.name, { includeRealm = "never", });
        ShortNames[Player] = shortName;
        NameCount[strlower(shortName)] = (NameCount[strlower(shortName)] or 0) + 1;
        table.insert(Sorted, Player);
    end

    table.sort(Sorted, function (a, b)
        if ((a.inactive or false) ~= (b.inactive or false)) then
            return not a.inactive;
        end

        return strlower(ShortNames[a]) < strlower(ShortNames[b]);
    end);

    self.Sorted = Sorted;
    self.rows = math.max(1, math.ceil(#Sorted / self:columnTotal()));

    for index, Player in ipairs(Sorted) do
        local Tile = self:tile(index);
        local shortName = ShortNames[Player];
        local fullName = GL:formatPlayerName(Player.name, { includeRealm = "always", });

        Tile.Player = Player;
        Tile.fullName = fullName;
        Tile.searchName = strlower(shortName);

        -- Only show realms when two players share a name
        Tile.Name:SetText(NameCount[strlower(shortName)] > 1 and fullName or shortName);
        Tile.FullBags:SetShown(Player.bagsFull == true);
        applyTileStyle(Tile);
        Tile:Show();
    end

    for index = #Sorted + 1, #self.Tiles do
        self.Tiles[index].Player = nil;
        self.Tiles[index]:Hide();
    end

    self:search(self.phrase);
    self:arrangeTiles();

    return self:invalidate();
end

--- Fill top to bottom, then left to right: the alphabetical order reads down each column
---
---@return nil
function PlayerGrid:arrangeTiles()
    local Style = UI:theme().PlayerGrid;
    local gap = UI:space(Style.gap);
    local columns = self:columnTotal();
    local tileWidth = math.max(1, math.floor((self:GetWidth() - (columns - 1) * gap) / columns));

    for index in ipairs(self.Sorted) do
        local Tile = self.Tiles[index];
        local column = math.floor((index - 1) / self.rows);
        local row = (index - 1) % self.rows;

        Tile:SetSize(tileWidth, Style.tileHeight);
        Tile:ClearAllPoints();
        Tile:SetPoint("TOPLEFT", self, "TOPLEFT", column * (tileWidth + gap), -(row * (Style.tileHeight + gap)));
    end
end

---@return nil
function PlayerGrid:restyleTiles()
    for _, Tile in ipairs(self.Tiles) do
        styleTile(Tile);
    end

    return self;
end

--- Fade the buttons that don't match the phrase, without moving them
---
---@param phrase? string
---@return table
function PlayerGrid:search(phrase)
    self.phrase = strlower(strtrim(phrase or ""));

    for _, Tile in ipairs(self.Tiles) do
        Tile.matches = Tile.Player ~= nil
            and (self.phrase == "" or strfind(Tile.searchName, self.phrase, 1, true) ~= nil);
    end

    return self:restyleTiles();
end

--- The player buttons whose name contains the search phrase
---
---@return table
function PlayerGrid:matches()
    local Matches = {};

    for _, Tile in ipairs(self.Tiles) do
        if (Tile.Player and Tile.matches) then
            table.insert(Matches, Tile);
        end
    end

    return Matches;
end

--- Filter on what's typed in this input, Enter picks the match
---
---@param Input table A UI.Input
---@return table
function PlayerGrid:attachSearch(Input)
    self.Search = Input;

    Input.EditBox:HookScript("OnTextChanged", function ()
        self:search(Input:getText());
    end);
    Input:onSubmit(function ()
        self:pickMatch();
    end);
    Input.EditBox:HookScript("OnEscapePressed", function ()
        Input:text("");
    end);

    return self;
end

--- Enter in the search box: pick the only match, the only exact name match, or the highlighted player when nothing's typed
---
---@return nil
function PlayerGrid:pickMatch()
    if (not self.isEnabled) then
        return;
    end

    local Matches = {};

    for _, Tile in ipairs(self:matches()) do
        if (self.phrase ~= "" or Tile.Player.highlight) then
            table.insert(Matches, Tile);
        end
    end

    local Match = #Matches == 1 and Matches[1] or nil;
    if (not Match and self.phrase ~= "") then
        for _, Tile in ipairs(Matches) do
            if (Tile.searchName == self.phrase) then
                if (Match) then
                    return;
                end

                Match = Tile;
            end
        end
    end

    if (Match) then
        if (self.Search) then
            self.Search:clearFocus();
        end

        if (self.onPickHandler) then
            self.onPickHandler(Match.Player);
        end
    end
end

---@param Theme table
---@return nil
function PlayerGrid:applyStyle(Theme)
    for _, Tile in ipairs(self.Tiles) do
        applyTileStyle(Tile);
    end

    self:arrangeTiles();
    self:invalidate();
end

---@return number, number
function PlayerGrid:naturalSize()
    local Style = UI:theme().PlayerGrid;
    local gap = UI:space(Style.gap);

    return self.fixedWidth or 100, self.fixedHeight or self.rows * (Style.tileHeight + gap) - gap;
end

---@class UIFullBagsIcon
local FullBagsIcon = {};

---@param Theme table
---@return nil
function FullBagsIcon:applyStyle(Theme)
    local Style = Theme.PlayerGrid;

    self:SetSize(Style.fullBagsSize, Style.fullBagsSize);
    self:ClearAllPoints();
    self:SetPoint("RIGHT", self:GetParent(), "RIGHT", -UI:space(Style.paddingX), 0);
    self:SetTexture(Style.fullBagsTexture);
    self:SetVertexColor(unpack(Style.fullBags));
end

--- The grid's "bags are full" icon, for a button outside of it that picks a player
---
---@param Parent Frame
---@return Texture
function UI.FullBagsIcon(Parent)
    local Texture = Parent:CreateTexture(nil, "OVERLAY");

    Texture:SetTexCoord(.08, .92, .08, .92);
    UI:adopt(Texture, nil, FullBagsIcon);
    Texture:restyle();

    return Texture;
end

--- Class colored buttons to pick a player with. Stretches to its parent's width, the buttons share that width.
--- UI.PlayerGrid(Parent):onPick(fn):attachSearch(Input):players({ { id, name, classFile, bagsFull, highlight, inactive, note, }, })
---
---@param Parent Frame
---@return table
function UI.PlayerGrid(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.Tiles = {};
    Frame.Sorted = {};
    Frame.rows = 1;
    Frame.phrase = "";
    Frame.isEnabled = true;

    UI:adopt(Frame, Parent, PlayerGrid);
    Frame:SetScript("OnSizeChanged", function ()
        Frame:arrangeTiles();
    end);
    Frame:restyle();

    return Frame;
end
