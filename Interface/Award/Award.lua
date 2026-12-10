local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.Award = GL.Interface.Award or {};

local AceGUI = GL.AceGUI;
local PlayerGrid = GL.Interface.PlayerGrid; ---@type PlayerGrid

---@type Settings
local Settings = GL.Settings;

---@type TMB
local TMB = GL.TMB;

---@type GDKPAuction
local GDKPAuction = GL.GDKP.Auction;

--[[ CONSTANTS ]]
-- AceGUI's frame puts its content 17 from the sides, 27 from the top and 40 from the bottom. Its Flow layout puts 3 above every row.
local CONTENT_INSET = 17;
local CONTENT_TOP = 27;
local CONTENT_BOTTOM = 40;
local ROW_SPACING = 3;
local SEARCH_HEIGHT = 20;

---@class AwardInterface
---@field Window table|nil
---@field FirstRow table|nil
---@field GridRow table|nil
---@field Grid PlayerGrid|nil
---@field Search EditBox|nil
---@field callback function Runs after awarding
local Award = {
    ItemBoxHoldsValidItem = false,
    Window = nil,
    FirstRow = nil,
    GridRow = nil,
    Grid = nil,
    Search = nil,
    callback = function () end,
    Defaults = {
        itemIcon = "Interface/Icons/INV_Misc_QuestionMark",
        itemBoxText = "",
    },
};

GL.Interface.Award.Award = Award; ---@type AwardInterface

---@param itemLink string
---@param callback function
---@return nil
function Award:draw(itemLink, callback)
    local Window = self:window();
    self.callback = callback or function () end;
    self.Search:Clear();

    if (not Window:IsShown()) then
        Window:Show();
    end

    if (itemLink) then
        self:passItemLink(itemLink);
    else
        self:populatePlayers();
    end
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Award:window()
    if (self.Window) then
        return self.Window;
    end

    local Spacer;

    -- Create a container/parent frame
    local Window = AceGUI:Create("Frame");
    Window:SetTitle((L["Gargul v%s"]):format(GL.version));
    Window:SetLayout("Flow");
    Window:SetWidth(PlayerGrid.WIDTH + CONTENT_INSET * 2);
    Window:EnableResize(false);
    Window.statustext:GetParent():Hide(); -- Hide the statustext bar
    Window:SetCallback("OnClose", function ()
        self:close();
    end);
    GL.Interface:restorePosition(Window, "Award");
    self.Window = Window;

    --[[
        SETTINGS BUTTON
    ]]
    local SettingsButton = GL.LegacyUI:createSettingsButton(
        Window.frame,
        "AwardingLoot"
    );
    self.SettingsButton = SettingsButton;

    -- Make sure the window can be closed by pressing the escape button
    _G.GARGUL_AWARD_WINDOW = Window.frame;
    tinsert(UISpecialFrames, "GARGUL_AWARD_WINDOW");

    --[[
        FIRST ROW (ITEM AND BUTTONS)
    ]]

    local FirstRow = AceGUI:Create("SimpleGroup");
    FirstRow:SetLayout("Flow");
    FirstRow:SetFullWidth(true);
    FirstRow:SetHeight(30);
    Window:AddChild(FirstRow);
    self.FirstRow = FirstRow;

    --[[
        ITEM ICON
    ]]

    local ItemIcon = AceGUI:Create("Icon");
    ItemIcon:SetImage(Award.Defaults.itemIcon);
    ItemIcon:SetImageSize(30, 30);
    ItemIcon:SetWidth(40);
    FirstRow:AddChild(ItemIcon);
    GL.Interface:set(self, "Item", ItemIcon);

    --[[
        ITEM TEXTBOX
    ]]
    local ItemBox = AceGUI:Create("EditBox");

    ItemBox:DisableButton(true);
    ItemBox:SetHeight(20);
    ItemBox:SetWidth(150);
    ItemBox:SetCallback("OnTextChanged", function () self:ItemBoxChanged() end); -- Update item info when input value changes
    ItemBox:SetCallback("OnEnterPressed", function () self:ItemBoxChanged() end); -- Update item info when item is dragged on top (makes no sense to use OnEnterPressed I know)
    GL.Interface:set(self, "Item", ItemBox);

    FirstRow:AddChild(ItemBox);

    -- Show a gametooltip if the icon shown belongs to an item
    ItemIcon:SetCallback("OnEnter", function ()
        if (not Award.ItemBoxHoldsValidItem) then
            GameTooltip:SetOwner(ItemIcon.frame, "ANCHOR_TOP");
            GameTooltip:AddLine(L["Drag and drop or shift+click an item in the box on the right"]);
            GameTooltip:Show();
            return;
        end

        local tooltipItemLink = ItemBox:GetText();
        GameTooltip:SetOwner(ItemIcon.frame, "ANCHOR_TOP");
        GameTooltip:SetHyperlink(tooltipItemLink);
        GameTooltip:Show();
    end)

    ItemIcon:SetCallback("OnLeave", function ()
        GameTooltip:Hide();
    end)

    Spacer = AceGUI:Create("SimpleGroup");
    Spacer:SetLayout("Flow");
    Spacer:SetWidth(4);
    Spacer:SetHeight(20);
    FirstRow:AddChild(Spacer);

    --[[
        RANDOM BUTTON
    ]]

    local RandomButton = AceGUI:Create("Button");
    RandomButton:SetText(L["Random"]);
    RandomButton:SetWidth(90);
    RandomButton:SetHeight(20);
    RandomButton:SetDisabled(true);
    RandomButton:SetCallback("OnClick", function ()
        self:confirmRandom();
    end);
    FirstRow:AddChild(RandomButton);
    GL.Interface:set(self, "Random", RandomButton);

    --[[
        AWARD HISTORY BUTTON
    ]]

    local AwardHistoryButton = GL.LegacyUI:createFrame("Button", "MasterLooterUIAwardOverviewButton" .. GL:uuid(), Window.frame, "UIPanelButtonTemplate");
    AwardHistoryButton:SetSize(22, 20);
    AwardHistoryButton:SetPoint("TOPLEFT", RandomButton.frame, "TOPRIGHT", 0, 0);
    AwardHistoryButton:SetMotionScriptsWhileDisabled(true); -- Make sure tooltip still shows even when button is disabled

    local AwardHistoryButtonHighlight = AwardHistoryButton:CreateTexture();
    AwardHistoryButtonHighlight:SetTexture("Interface/AddOns/Gargul/Assets/Buttons/award");
    AwardHistoryButtonHighlight:SetPoint("CENTER", AwardHistoryButton, "CENTER", 0, 0);
    AwardHistoryButtonHighlight:SetSize(22, 20);

    AwardHistoryButton:SetNormalTexture("Interface/AddOns/Gargul/Assets/Buttons/award");
    AwardHistoryButton:SetDisabledTexture("Interface/AddOns/Gargul/Assets/Buttons/award-disabled");
    AwardHistoryButton:SetHighlightTexture(AwardHistoryButtonHighlight);

    AwardHistoryButton:SetScript("OnEnter", function ()
        GameTooltip:SetOwner(AwardHistoryButton, "ANCHOR_TOP");
        GameTooltip:SetText(L["Award history"]);
        GameTooltip:Show();
    end);

    AwardHistoryButton:SetScript("OnLeave", function ()
        GameTooltip:Hide();
    end);

    AwardHistoryButton:SetScript("OnClick", function ()
        GL.Interface.Award.Overview:open();
    end);

    Spacer = AceGUI:Create("SimpleGroup");
    Spacer:SetLayout("Flow");
    Spacer:SetWidth(22);
    Spacer:SetHeight(20);
    FirstRow:AddChild(Spacer);

    --[[
        DISENCHANT BUTTON
    ]]
    local DisenchantButton = AceGUI:Create("Button");
    DisenchantButton:SetText(L["Disenchant"]);
    DisenchantButton:SetWidth(100);
    DisenchantButton:SetHeight(20);
    DisenchantButton:SetDisabled(true);
    DisenchantButton:SetCallback("OnClick", function ()
        GL.PackMule:disenchant(self:itemLink(), false, function (disenchanted)
            if (disenchanted and Settings:get("UI.Award.closeOnAward", true)) then
                self:close();
            end
        end);
    end);
    FirstRow:AddChild(DisenchantButton);
    GL.Interface:set(self, "Disenchant", DisenchantButton);

    --[[
        SECOND ROW (SEARCH)
    ]]

    local SecondRow = AceGUI:Create("SimpleGroup");
    SecondRow:SetLayout("Fill");
    SecondRow:SetFullWidth(true);
    SecondRow:SetHeight(SEARCH_HEIGHT);
    Window:AddChild(SecondRow);

    -- The template's border sticks out on the left, shift it so it lines up with the buttons
    ---@type EditBox
    local Search = GL.Interface:inputBox(SecondRow.frame, nil, L["Type player name here"]);
    Search:SetPoint("LEFT", SecondRow.frame, "LEFT", 6, 0);
    Search:SetWidth(PlayerGrid.TILE_WIDTH * 2 + PlayerGrid.TILE_SPACING - 6);
    self.Search = Search;

    --[[
        THIRD ROW (PLAYERS)
    ]]

    local GridRow = AceGUI:Create("SimpleGroup");
    GridRow:SetLayout("Fill");
    GridRow:SetFullWidth(true);
    GridRow:SetHeight(PlayerGrid.TILE_HEIGHT);
    Window:AddChild(GridRow);
    self.GridRow = GridRow;

    local Grid = PlayerGrid.new(GridRow.frame, function (Player)
        self:confirmAward(GL:formatPlayerName(Player.name));
    end);
    Grid.Frame:SetPoint("TOPLEFT", GridRow.frame, "TOPLEFT");
    Grid:attachSearch(Search);
    Grid:setEnabled(false);
    self.Grid = Grid;

    --[[
        FOURTH ROW (AUTO CLOSE CHECKBOX)
    ]]

    local FourthRow = AceGUI:Create("SimpleGroup");
    FourthRow:SetLayout("Flow");
    FourthRow:SetFullWidth(true);
    FourthRow:SetHeight(50);
    Window:AddChild(FourthRow);

    local CloseOnAward = AceGUI:Create("CheckBox");
    CloseOnAward:SetLabel(L["Close on award"]);
    CloseOnAward:SetValue(Settings:get("UI.Award.closeOnAward", true));
    CloseOnAward:SetCallback("OnValueChanged", function (widget)
        Settings:set("UI.Award.closeOnAward", widget:GetValue());
    end);
    CloseOnAward:SetWidth(150);
    FourthRow:AddChild(CloseOnAward);

    return Window;
end

---@return nil
function Award:close()
    local Window = self.Window;

    if (not Window) then
        return;
    end

    self.Search:Clear();
    GL.Interface:storePosition(Window, "Award");
    Window:Hide();
end

---@return string
function Award:itemLink()
    return GL.Interface:get(self, "EditBox.Item"):GetText();
end

--- Ask to confirm, with the award options (offspec, +1, boosted roll cost, GDKP price)
---
---@param winner string
---@return nil
function Award:confirmAward(winner)
    local itemLink = self:itemLink();

    GL.Interface.Dialogs.AwardDialog:open({
        question = (L["Award %s to %s?"]):format(itemLink, GL:formatPlayerName(winner, { colorize = true, })),
        OnYes = function ()
            self:award(itemLink, winner);
        end,
    });
end

---@return nil
function Award:confirmRandom()
    local itemLink = self:itemLink();

    GL.Interface.Dialogs.PopupDialog:open({
        question = (L["Do you want to award %s to a random player?"]):format(itemLink),
        OnYes = function ()
            local GroupMembers = GL.User:groupMembers();
            local winner = GL:tableGet(GroupMembers[math.random(#GroupMembers)] or {}, "name", false);

            -- We couldn't find any winner (shouldn't be possible, just a safety check)
            if (not winner) then
                return;
            end

            GL:sendChatMessage((L.CHAT["Random winner for %s selected (%s)"]):format(itemLink, winner), "GROUP");
            self:award(itemLink, winner, true);
        end,
    });
end

--- Random awards skip the award dialog, so they don't read its options
---
---@param itemLink string
---@param winner string
---@param random? boolean
---@return nil
function Award:award(itemLink, winner, random)
    winner = GL:addRealm(winner);

    local isOS = false;
    local boostedRollCost = nil;
    local GDKPPrice = nil;

    if (not random) then
        local OSCheckBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "CheckBox.OffSpec");
        if (OSCheckBox) then
            isOS = GL:toboolean(OSCheckBox:GetValue());
        end

        local addPlusOneCheckBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "CheckBox.PlusOne");
        if (addPlusOneCheckBox and GL:toboolean(addPlusOneCheckBox:GetValue())) then
            GL.PlusOnes:addPlusOnes(winner);
        end

        local BoostedRollCostEditBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "EditBox.Cost");
        if (BoostedRollCostEditBox) then
            boostedRollCost = GL.BoostedRolls:toPoints(BoostedRollCostEditBox:GetText());

            if (boostedRollCost) then
                GL.BoostedRolls:modifyPoints(winner, -boostedRollCost);
            end
        end

        local GDKPPriceEditBox = GL.Interface:get(GL.Interface.Dialogs.AwardDialog, "EditBox.GDKPPrice");
        if (GDKPPriceEditBox) then
            GDKPPrice = tonumber(GDKPPriceEditBox:GetText());
        end
    end

    if (GL:higherThanZero(GDKPPrice) and GL.GDKP.Session:activeSessionID()) then
        local awardChecksum = GL.AwardedLoot:addWinner({
            BRCost = boostedRollCost,
            gdkpCost = GDKPPrice,
            isOS = isOS,
            itemLink = itemLink,
            winner = winner,
        });

        GDKPAuction:create(itemLink, GDKPPrice, winner, nil, nil, nil, awardChecksum);
    else
        -- Add the player we awarded the item to to the item's tooltip
        GL.AwardedLoot:addWinner({
            BRCost = boostedRollCost,
            isOS = isOS,
            itemLink = itemLink,
            winner = winner,
        });
    end

    self:reset();

    if (Settings:get("UI.Award.closeOnAward", true)) then
        self:close();
    end

    self.callback();
end

--- Check if a single player is top prio on a given item ID
---
---@param itemID
---@return nil|string
function Award:topPrioForItem(itemID)
    -- This item was only reserved by one player
    if (GL.SoftRes:available()) then
        local lastPlayerName = false;
        local moreThanOnePersonReservedThisItem = false;
        for _, playerName in pairs(GL.SoftRes:byItemID(itemID, true)) do
            if (not lastPlayerName) then
                lastPlayerName = playerName;
            end

            if (playerName ~= lastPlayerName) then
                moreThanOnePersonReservedThisItem = true;
                break;
            end
        end

        if (lastPlayerName
            and not moreThanOnePersonReservedThisItem
        ) then
            return lastPlayerName;
        end
    end

    local PrioListEntries = {};
    local WishListEntries = {};
    for _, Entry in pairs(TMB:byItemID(itemID, true)) do
        -- Priolist entry
        if (Entry.type == 1) then
            tinsert(PrioListEntries, Entry);

            -- Wishlist entry
        elseif (Entry.type == 2) then
            tinsert(WishListEntries, Entry);
        end
    end

    -- There are prio list entries available, use them
    if (not GL:empty(PrioListEntries)) then
        if (GL:count(PrioListEntries) == 1) then
            return PrioListEntries[1].character;
        end

        PrioListEntries = TMB:sortEntries(PrioListEntries);

        -- There's more than 1 person with top prio
        if (PrioListEntries[1].prio == PrioListEntries[2].prio) then
            return;
        end

        return PrioListEntries[1].character;
    end

    -- Return a sanitized name variant to ensure proper name matching
    local sanitizePlayerName = function (name)
        name = name:gsub("%(os%)", "");
        name = strlower(GL:disambiguateName(name));
        return name;
    end;

    -- There are wish list entries available, use them
    if (not GL:empty(WishListEntries)) then
        if (GL:count(WishListEntries) == 1) then
            return sanitizePlayerName(WishListEntries[1].character);
        end

        WishListEntries = TMB:sortEntries(WishListEntries);

        -- There's more than 1 person with top prio
        if (WishListEntries[1].prio == WishListEntries[2].prio) then
            return;
        end

        return sanitizePlayerName(WishListEntries[1].character);
    end
end

--- Show your group members, the top prio player for the item highlighted
---
---@return nil
function Award:populatePlayers()
    if (not self.Grid) then
        return;
    end

    local itemID = self.ItemBoxHoldsValidItem and GL:getItemIDFromLink(self:itemLink());
    local topPrioForItem = itemID and self:topPrioForItem(itemID);
    if (topPrioForItem) then
        topPrioForItem = strlower(GL:stripRealm(topPrioForItem));
    end

    local Players = {};
    for _, Player in pairs(GL.User:groupMembers()) do
        table.insert(Players, {
            id = Player.fqn,
            name = Player.fqn,
            classFile = Player.classFile,
            highlight = topPrioForItem and GL:playerNamesMatch(topPrioForItem, Player.name) or false,
        });
    end

    self.Grid:setPlayers(Players);

    -- The content ends at the grid, the close on award checkbox below it sits in the bottom bar next to the close button
    local gridHeight = self.Grid:height();
    local aboveGrid = CONTENT_TOP + ROW_SPACING * 3 + self.FirstRow.frame:GetHeight() + SEARCH_HEIGHT;
    self.GridRow:SetHeight(gridHeight);
    PlayerGrid.setHeightKeepingTop(self.Window, aboveGrid + gridHeight + CONTENT_BOTTOM);
    self.Window:DoLayout();
end

--- The item box contents changed
---@return nil
function Award:ItemBoxChanged()
    Award:passItemLink(self:itemLink());
end

--- Pass an item link to the master looter UI
--- This method is used when alt clicking an item
--- in a loot window or when executing /gl roll [itemlink]
---
---@param itemLink string
---@return nil
function Award:passItemLink(itemLink)
    if (not self.Window) then
        return;
    end

    GL.Interface:get(self, "EditBox.Item"):SetText(itemLink);
    Award:update();
end

--- Update the master looter UI based on the value of the ItemBox input
---
---@return nil
function Award:update()
    local IconWidget = GL.Interface:get(self, "Icon.Item");
    local itemLink = self:itemLink();

    -- If the item link is not valid then
    --   Show the default question mark icon
    if (not itemLink or itemLink == "") then
        GL:debug("Award:update. Item link is invalid");

        Award.ItemBoxHoldsValidItem = false;
        IconWidget:SetImage(Award.Defaults.itemIcon);

        Award:updateWidgets();
        return;
    end

    -- The item's icon is in the 10th position
    local icon = select(10, GL.GetItemInfo(itemLink));

    if (icon) then
        IconWidget:SetImage(icon);
        Award.ItemBoxHoldsValidItem = true;
    else
        Award.ItemBoxHoldsValidItem = false;
        IconWidget:SetImage(Award.Defaults.itemIcon);
    end

    Award:updateWidgets();
end

--- Reset the roll off UI to its defaults
---
---@return nil
function Award:reset()
    GL.Interface:get(self, "Icon.Item"):SetImage(Award.Defaults.itemIcon);
    GL.Interface:get(self, "EditBox.Item"):SetText(Award.Defaults.itemBoxText);
    Award.ItemBoxHoldsValidItem = false;

    Award:updateWidgets();
end

--- Players can only be picked when there's a valid item
---
---@return nil
function Award:updateWidgets()
    local disabled = not Award.ItemBoxHoldsValidItem;

    GL.Interface:get(self, "Button.Random"):SetDisabled(disabled);
    GL.Interface:get(self, "Button.Disenchant"):SetDisabled(disabled);
    self.Grid:setEnabled(not disabled);
    self:populatePlayers();
end
