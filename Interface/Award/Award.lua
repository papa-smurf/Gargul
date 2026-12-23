local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.Award = GL.Interface.Award or {};

local UI = GL.UI; ---@type UI

---@type Settings
local Settings = GL.Settings;

---@type TMB
local TMB = GL.TMB;

---@type GDKPAuction
local GDKPAuction = GL.GDKP.Auction;

--[[ CONSTANTS ]]
local WIDTH = 480;
local GLOBAL_NAME = "GargulUI_Award_Window";

---@class AwardInterface
---@field Window table|nil
---@field ItemBox table|nil
---@field ItemIcon table|nil
---@field Search table|nil
---@field Grid table|nil
---@field callback function Runs after awarding
local Award = {
    ItemBoxHoldsValidItem = false,
    Window = nil,
    ItemBox = nil,
    ItemIcon = nil,
    Search = nil,
    Grid = nil,
    callback = function () end,
    Defaults = {
        itemIcon = "Interface/Icons/INV_Misc_QuestionMark",
        itemBoxText = "",
    },
};

GL.Interface.Award.Award = Award; ---@type AwardInterface

-- Shift-click an item into the item box while it has focus. Must stay a post-hook: replacing the global
-- taints every secure path that calls it (e.g. bag item clicks)
hooksecurefunc("HandleModifiedItemClick", function (link)
    if (not Award.Window
        or not Award.Window:IsVisible()
        or not IsModifiedClick("CHATLINK")
        or type(link) ~= "string"
        or link == ""
    ) then
        return;
    end

    if (GetCurrentKeyBoardFocus() == Award.ItemBox.EditBox) then
        Award:passItemLink(link);
    end
end);

---@param itemLink? string
---@param callback? function
---@return nil
function Award:draw(itemLink, callback)
    local Window = self:window();
    self.callback = callback or function () end;
    self.Search:text("");
    self.CloseOnAward:checked(Settings:get("UI.Award.closeOnAward", true));

    if (not Window:IsShown()) then
        Window:Show();
    end

    if (itemLink) then
        self:passItemLink(itemLink);
    else
        self:populatePlayers();
    end

    UI:flush();
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function Award:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("Award", GLOBAL_NAME):title(L["Award"]):width(WIDTH);
    Window.ownedByGargul = true;
    self.Window = Window;

    -- Closes on escape, and whenever it's hidden the search starts over
    tinsert(UISpecialFrames, GLOBAL_NAME);
    Window:HookScript("OnHide", function ()
        self.Search:text("");
    end);

    local SettingsButton = UI.Button(Window.Actions):variant("ghost"):glyph("menu"):size(22, 22):tooltip(L["Settings"]);
    SettingsButton:onClick(function ()
        Settings:draw("AwardingLoot");
    end);
    Window.Actions:add(SettingsButton, 1);

    local Body = Window.Body;

    --[[
        ITEM
    ]]
    local ItemRow = UI.Row(Body):gap("md");

    self.ItemIcon = UI.ItemIcon(ItemRow):size(32, 32):texture(Award.Defaults.itemIcon):interactive():tooltip(function (Owner)
        if (self.ItemBoxHoldsValidItem) then
            UI:itemTooltip(Owner, self:itemLink());
            return;
        end

        UI:showTooltip(Owner, L["Drag and drop or shift+click an item in the box on the right"]);
    end);

    self.ItemBox = UI.Input(ItemRow, "GargulUI_Award_Item"):placeholder(L["Item"]):grow();
    self.ItemBox.EditBox:SetMaxLetters(0); -- Item links are long
    self.ItemBox.EditBox:HookScript("OnTextChanged", function ()
        self:update();
    end);
    self.ItemBox:onSubmit(function ()
        self:update();
    end);

    -- Dragging an item onto the box or its icon fills in the link
    local onDrop = function (itemID, itemLink)
        self:passItemLink(itemLink or select(2, GL.GetItemInfo(itemID)) or ("item:%d"):format(itemID));
    end;
    GL.Interface.ItemPicker.acceptDrops(self.ItemBox.EditBox, onDrop);
    GL.Interface.ItemPicker.acceptDrops(self.ItemIcon, onDrop);

    --[[
        BUTTONS
    ]]
    local Buttons = UI.Row(Body):gap("sm");

    self.RandomButton = UI.Button(Buttons):text(L["Random"]):enabled(false):grow(true, 0):onClick(function ()
        self:confirmRandom();
    end);

    self.DisenchantButton = UI.Button(Buttons):text(L["Disenchant"]):enabled(false):grow(true, 0):onClick(function ()
        GL.PackMule:disenchant(self:itemLink(), false, function (disenchanted)
            if (disenchanted and Settings:get("UI.Award.closeOnAward", true)) then
                self:close();
            end
        end);
    end);

    UI.Button(Buttons):text(L["Award history"]):grow(true, 0):onClick(function ()
        GL.Interface.Award.Overview:open();
    end);

    --[[
        PLAYERS
    ]]
    self.Search = UI.Input(Body, "GargulUI_Award_Search"):placeholder(L["Type player name here"]);

    self.Grid = UI.PlayerGrid(Body)
        :onPick(function (Player)
            self:confirmAward(GL:formatPlayerName(Player.name));
        end)
        :attachSearch(self.Search)
        :enabled(false);

    self.CloseOnAward = UI.Checkbox(Body):text(L["Close on award"]):alignSelf("start"):onChange(function (_, checked)
        Settings:set("UI.Award.closeOnAward", checked);
    end);

    return Window;
end

---@return nil
function Award:close()
    if (self.Window) then
        self.Window:Hide();
    end
end

---@return string
function Award:itemLink()
    return self.ItemBox and self.ItemBox:getText() or "";
end

--- Ask to confirm, with the award options (offspec, +1, boosted roll cost, GDKP price)
---
---@param winner string
---@return nil
function Award:confirmAward(winner)
    local itemLink = self:itemLink();

    GL.Interface.Dialogs.AwardDialog:open({
        question = (L["Award %s to %s?"]):format(itemLink, GL:formatPlayerName(winner, { colorize = true, })),
        itemBoost = GL.BoostedRolls:itemBonusOnWin(winner, GL:getItemIDFromLink(itemLink)),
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

--- Random awards skip the award dialog, so they don't read its options and always use up the winner's item bonus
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

    local usesItemBonus = random;

    if (not random) then
        local AwardDialog = GL.Interface.Dialogs.AwardDialog;

        isOS = AwardDialog:offSpec();

        if (AwardDialog:plusOne()) then
            GL.PlusOnes:addPlusOnes(winner);
        end

        local boostedRollCostText = AwardDialog:boostedRollCost();
        if (boostedRollCostText ~= nil) then
            boostedRollCost = GL.BoostedRolls:toPoints(boostedRollCostText);

            if (boostedRollCost) then
                GL.BoostedRolls:modifyPoints(winner, -boostedRollCost);
            end
        end

        usesItemBonus = AwardDialog:usesItemBoost();
        GDKPPrice = AwardDialog:gdkpPrice();
    end

    local Spent = GL.BoostedRolls:consumeOnWin(winner, GL:getItemIDFromLink(itemLink), usesItemBonus);

    if (GL:higherThanZero(GDKPPrice) and GL.GDKP.Session:activeSessionID()) then
        local awardChecksum = GL.AwardedLoot:addWinner({
            BRCost = boostedRollCost,
            BRBonus = Spent.BRBonus,
            BRBoost = Spent.BRBoost,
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
            BRBonus = Spent.BRBonus,
            BRBoost = Spent.BRBoost,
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

    self.Grid:players(Players);
end

--- Pass an item link to the award window
--- This method is used when alt clicking an item
--- in a loot window or when executing /gl award [itemlink]
---
---@param itemLink string
---@return nil
function Award:passItemLink(itemLink)
    if (not self.Window) then
        return;
    end

    self.ItemBox:text(itemLink);
    self:update();
end

--- Update the window based on the value of the item box
---
---@return nil
function Award:update()
    local itemLink = self:itemLink();

    -- The item's icon is in the 10th position
    local icon = itemLink ~= "" and select(10, GL.GetItemInfo(itemLink));

    if (icon) then
        self.ItemIcon:item(itemLink);
        self.ItemBoxHoldsValidItem = true;
    else
        GL:debug("Award:update. Item link is invalid");

        self.ItemIcon:texture(Award.Defaults.itemIcon);
        self.ItemBoxHoldsValidItem = false;
    end

    self:updateWidgets();
end

--- Reset the window to its defaults
---
---@return nil
function Award:reset()
    self.ItemBox:text(Award.Defaults.itemBoxText);
    self.ItemIcon:texture(Award.Defaults.itemIcon);
    self.ItemBoxHoldsValidItem = false;

    self:updateWidgets();
end

--- Players can only be picked when there's a valid item
---
---@return nil
function Award:updateWidgets()
    local enabled = self.ItemBoxHoldsValidItem;

    self.RandomButton:enabled(enabled);
    self.DisenchantButton:enabled(enabled);
    self.Grid:enabled(enabled);
    self:populatePlayers();
end
