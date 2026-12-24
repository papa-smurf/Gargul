local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.AceGUI = GL.AceGUI or LibStub("AceGUI-3.0");
GL.ScrollingTable = GL.ScrollingTable or LibStub("ScrollingTable");

local AceGUI = GL.AceGUI;
local Constants = GL.Data.Constants; ---@type Data
local DB = GL.DB; ---@type DB
local ScrollingTable = GL.ScrollingTable;
local SRPlus = GL.SRPlus; ---@type SRPlus

GL:tableSet(GL, "Interface.SRPlus.Overview", {
    isVisible = false,
    selectedCharacter = nil,
});

---@class SRPlusOverview
local Overview = GL.Interface.SRPlus.Overview;

--- Everyone's reserves on the left, the selected player's items and ranges on the right
---
---@return nil
function Overview:draw()
    if (self.isVisible) then
        return;
    end

    GL.Events:register("SRPlusShareButtonRosterUpdatedListener", "GROUP_ROSTER_UPDATE", function () self:updateShareButton(); end);

    self.isVisible = true;

    local Window = AceGUI:Create("Frame");
    GL.Interface:AceGUIDefaults(self, Window, "SRPlusOverview", 600, 470);
    Window:EnableResize(false);

    Window:SetStatusText((L["Imported on |c00A79EFF%s at |c00A79EFF%s"]):format(
        date(L["%Y-%m-%d"], DB:get("SRPlus.MetaData.importedAt", GetServerTime())),
        date(L["%H:%M"], DB:get("SRPlus.MetaData.importedAt", GetServerTime()))
    ));

    -- Make sure the window can be closed by pressing the escape button
    _G.GARGUL_SRPLUS_OVERVIEW_WINDOW = Window.frame;
    tinsert(UISpecialFrames, "GARGUL_SRPLUS_OVERVIEW_WINDOW");

    local ShareButton = GL.Interface:createShareButton(Window, {
        onClick = function () GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to broadcast your SR+ data to everyone in your party/raid?"],
            OnYes = function ()
                SRPlus:broadcast();
            end,
        }); end,
        tooltip = L["Broadcast"],
        disabledTooltip = L["You need to be the master looter or have an assist / lead role!"],
        position = "TOPRIGHT",
    });
    GL.Interface:set(self, "ShareButton", ShareButton);

    if (not SRPlus:userIsAllowedToBroadcast()) then
        ShareButton:Disable();
    else
        ShareButton:Enable();
    end

    --[[ FIRST COLUMN: character table and hard reserve label ]]
    local FirstColumn = AceGUI:Create("SimpleGroup");
    FirstColumn:SetLayout("FLOW");
    FirstColumn:SetWidth(240);
    FirstColumn:SetHeight(350);
    Window:AddChild(FirstColumn);

    local FirstColumnVerticalSpacer = AceGUI:Create("SimpleGroup");
    FirstColumnVerticalSpacer:SetLayout("FILL");
    FirstColumnVerticalSpacer:SetWidth(200);
    FirstColumnVerticalSpacer:SetHeight(294);
    FirstColumn:AddChild(FirstColumnVerticalSpacer);

    local HardReserveFrame = AceGUI:Create("InlineGroup");
    HardReserveFrame:SetLayout("FILL");
    HardReserveFrame:SetHeight(50);
    HardReserveFrame:SetWidth(250);
    FirstColumn:AddChild(HardReserveFrame);

    local HardReservesLabel = AceGUI:Create("InteractiveLabel");
    HardReservesLabel:SetText("         " .. L["No items are hard-reserved"]);
    HardReservesLabel:SetFontObject(_G.GameFontNormalSmall);
    GL.Interface:set(self, "HardReserves", HardReservesLabel);
    HardReserveFrame:AddChild(HardReservesLabel);

    local ColumnSpacer = AceGUI:Create("SimpleGroup");
    ColumnSpacer:SetLayout("FILL");
    ColumnSpacer:SetWidth(25);
    ColumnSpacer:SetHeight(350);
    Window:AddChild(ColumnSpacer);

    --[[ SECOND COLUMN: character or hard reserve details ]]
    local SecondColumn = AceGUI:Create("InlineGroup");
    SecondColumn:SetLayout("FILL");
    SecondColumn:SetWidth(300);
    SecondColumn:SetHeight(350);
    GL.Interface:set(self, "SecondColumn", SecondColumn);
    Window:AddChild(SecondColumn);

    -- Keeps the second column at a fixed size
    local Details = AceGUI:Create("SimpleGroup");
    Details:SetLayout("FLOW");
    Details:SetFullWidth(true);
    Details:SetFullHeight(true);
    SecondColumn:AddChild(Details);

    local Title = AceGUI:Create("Label");
    Title:SetFontObject(_G.GameFontNormalLarge);
    Title:SetFullWidth(true);
    Title:SetText(" ");
    Details:AddChild(Title);

    local Note = AceGUI:Create("Label");
    Note:SetFontObject(_G.GameFontNormalSmall);
    Note:SetFullWidth(true);
    Note:SetText(" \n \n ");
    Details:AddChild(Note);

    for index = 1, SRPlus.maxNumberOfReservedItems do
        local ItemIcon = AceGUI:Create("Icon");
        ItemIcon:SetWidth(30);
        ItemIcon:SetHeight(30);
        ItemIcon:SetImageSize(30, 30);
        Details:AddChild(ItemIcon);
        ItemIcon:SetCallback("OnLeave", function ()
            GameTooltip:Hide();
        end);

        local ItemSpacer = AceGUI:Create("SimpleGroup");
        ItemSpacer:SetLayout("FILL");
        ItemSpacer:SetWidth(10);
        ItemSpacer:SetHeight(30);
        Details:AddChild(ItemSpacer);

        local ItemLabel = AceGUI:Create("Label");
        ItemLabel:SetFontObject(_G.GameFontNormalSmall);
        ItemLabel:SetWidth(220);
        Details:AddChild(ItemLabel);
        ItemLabel:SetText(" \n ");

        GL.Interface:set(self, "Item" .. index, ItemIcon);
        GL.Interface:set(self, "Item" .. index, ItemLabel);
    end

    --[[ BUTTONS ]]
    local ButtonFrame = AceGUI:Create("SimpleGroup");
    ButtonFrame:SetLayout("FLOW");
    ButtonFrame:SetFullWidth(true);
    Window:AddChild(ButtonFrame);

    local PostLinkButton = AceGUI:Create("Button");
    PostLinkButton:SetText(L["Post SR URL"]);
    PostLinkButton:SetWidth(104);
    PostLinkButton:SetCallback("OnClick", function ()
        SRPlus:postLink();
    end);
    ButtonFrame:AddChild(PostLinkButton);
    PostLinkButton:ClearAllPoints();

    local PostMissingButton = AceGUI:Create("Button");
    PostMissingButton:SetText(L["Post missing SRs"]);
    PostMissingButton:SetWidth(130);
    PostMissingButton:SetCallback("OnClick", function ()
        SRPlus:postMissingReserves();
    end);
    ButtonFrame:AddChild(PostMissingButton);

    local ExportNightButton = AceGUI:Create("Button");
    ExportNightButton:SetText(L["Export night"]);
    ExportNightButton:SetAutoWidth(true);
    ExportNightButton:SetCallback("OnClick", function ()
        SRPlus:exportNight();
    end);
    ButtonFrame:AddChild(ExportNightButton);

    local ClearDataButton = AceGUI:Create("Button");
    ClearDataButton:SetText(L["Clear"]);
    ClearDataButton:SetWidth(100);
    ClearDataButton:SetCallback("OnClick", function ()
        GL.Interface.Dialogs.PopupDialog:open({
            question = L["Are you sure you want to clear all existing SR+ data?"],
            OnYes = function ()
                self:close();
                SRPlus:clear();
                SRPlus:draw();
            end,
        });
    end);
    ButtonFrame:AddChild(ClearDataButton);

    local SettingsButton = AceGUI:Create("Button");
    SettingsButton:SetText(L["Settings"]);
    SettingsButton:SetWidth(84);
    SettingsButton:SetCallback("OnClick", function ()
        GL.Settings:draw("SRPlus");
    end);
    ButtonFrame:AddChild(SettingsButton);

    self:drawCharacterTable(FirstColumn.frame);

    GL.Interface:set(self, "Title", Title);
    GL.Interface:set(self, "Note", Note);

    if (not GL:empty(SRPlus.MaterializedData.HardReserveDetailsByID)) then
        HardReservesLabel:SetText("     " .. L["Click here to see hard-reserve info"]);
        HardReservesLabel:SetCallback("OnClick", function ()
            self:showHardReserves();
        end);
    end
end

--- Update the share button when the group setup changes
---
---@return nil
function Overview:updateShareButton()
    local ShareButton = GL.Interface:get(self, "Frame.ShareButton");

    GL:after(1.5, nil, function ()
        if (not ShareButton) then
            return;
        end

        if (not SRPlus:userIsAllowedToBroadcast()) then
            ShareButton:Disable();
            return;
        end

        ShareButton:Enable();
    end);
end

--- Show the selected player's reserves, with the range a plus gives them
---
---@return nil
function Overview:refreshDetailsFrame()
    self:clearDetailsFrame();

    if (not self.selectedCharacter) then
        return;
    end

    local Title = GL.Interface:get(self, "Label.Title");
    local Note = GL.Interface:get(self, "Label.Note");

    local Details = SRPlus:getDetailsForPlayer(GL:stripRealm(self.selectedCharacter));
    local class = GL:tableGet(Details, "class", SRPlus:getPlayerClass(self.selectedCharacter));

    Title:SetText(GL:capitalize(self.selectedCharacter));
    Title:SetColor(unpack(GL:classRGBColor(class)));

    if (GL:empty(Details)) then
        Note:SetText(L["This player did not reserve anything!"]);
        Note:SetColor(1, 0, 0);

        return;
    end

    Note:SetText(" ");

    local processedItems = 0;
    for itemID, numberOfReservations in pairs(Details.Items or {}) do
        local index = processedItems + 1;

        if (processedItems >= SRPlus.maxNumberOfReservedItems) then
            break;
        end

        -- Items are always cached before the overview opens
        local Item = GL:getCachedItem(itemID);

        if (not Item) then
            GL:error(L["Something went wrong!"]);
            return;
        end

        local ItemIcon = GL.Interface:get(self, "Icon.Item" .. index);
        local ItemLabel = GL.Interface:get(self, "Label.Item" .. index);

        if (ItemIcon) then
            ItemIcon:SetImage(Item.icon);
            ItemIcon:SetCallback("OnEnter", function ()
                GameTooltip:SetOwner(ItemIcon.frame, "ANCHOR_CURSOR");
                GameTooltip:SetHyperlink(Item.link);
                GameTooltip:Show();
            end);
            ItemIcon:SetCallback("OnClick", function ()
                HandleModifiedItemClick(Item.link);
            end);
            ItemIcon.frame:Show();
        end

        if (ItemLabel) then
            local labelString = Item.link;

            if (numberOfReservations > 1) then
                labelString = (L["%s (%sx)"]):format(labelString, numberOfReservations);
            end

            local low, high = SRPlus:rangeFor(self.selectedCharacter, itemID);
            if (low) then
                labelString = (L["%s (roll %s-%s)"]):format(labelString, low, high);
            elseif (SRPlus:isPlusPick(self.selectedCharacter, itemID)) then
                labelString = (L["%s (plus)"]):format(labelString);
            end

            ItemLabel:SetText(labelString);
            ItemLabel.frame:Show();
        end

        processedItems = processedItems + 1;
    end
end

--- Clear the details frame
---
---@return nil
function Overview:clearDetailsFrame()
    local Title = GL.Interface:get(self, "Label.Title");
    local Note = GL.Interface:get(self, "Label.Note");

    if (Title) then
        Title:SetColor(1, 1, 1);
        Title:SetText("");
    end

    if (Note) then
        Note:SetText("");
        Note:SetColor(1, 1, 1);
    end

    for index = 1, SRPlus.maxNumberOfReservedItems do
        local ItemIcon = GL.Interface:get(self, "Icon.Item" .. index);
        local ItemLabel = GL.Interface:get(self, "Label.Item" .. index);

        if (ItemIcon) then
            ItemIcon:SetImage("");
            ItemIcon.frame:Hide();
        end

        if (ItemLabel) then
            ItemLabel:SetText("");
            ItemLabel.frame:Hide();
        end
    end

    -- Only exists once the player clicked the hard reserve label
    local HardReservesTable = GL.Interface:get(self, "Table.HardReserves");
    if (HardReservesTable) then
        HardReservesTable:SetData({}, true);
        HardReservesTable:Hide();
    end
end

---@return nil
function Overview:showHardReserves()
    self:clearDetailsFrame();
    self:drawHardReservesTable(GL.Interface:get(self, "Frame.SecondColumn").frame);
end

---@param Parent table
---@return nil
function Overview:drawCharacterTable(Parent)
    local columns = {
        {
            name = L["Player"],
            width = 131,
            align = "LEFT",
            color = { r = .5, g = .5, b = 1, a = 1, },
            colorargs = nil,
            defaultsort = Constants.ScrollingTable.ascending,
        },
        {
            name = L["SR"],
            width = 37,
            align = "LEFT",
            color = { r = .5, g = .5, b = 1, a = 1, },
            colorargs = nil,
            sort = Constants.ScrollingTable.ascending,
            sortnext = 1,
        },
        {
            name = L["SR+"],
            width = 37,
            align = "LEFT",
            color = { r = .5, g = .5, b = 1, a = 1, },
            colorargs = nil,
        },
    };

    local Table = ScrollingTable:CreateST(columns, 14, 20, nil, Parent);
    Table:EnableSelection(true);
    Table:SetWidth(205);
    Table.frame:SetPoint("TOPLEFT", Parent, "TOPLEFT", 0, -18);

    Table:RegisterEvents({
        OnClick = function (_, _, data, _, _, realrow)
            if (not GL:higherThanZero(realrow)
                or type(data) ~= "table"
                or not data[realrow]
                or not data[realrow].cols
                or not data[realrow].cols[1]
            ) then
                return;
            end

            local selected = data[realrow].cols[1].value;

            if (selected and type(selected) == "string") then
                self.selectedCharacter = strlower(selected);
            end

            self:refreshDetailsFrame();
        end
    });

    local PlayerData = {};

    -- Everyone in the group is listed so you can tell who forgot to reserve
    if (GL.User.isInGroup) then
        for _, Player in pairs(GL.User:groupMembers()) do
            PlayerData[strlower(GL:stripRealm(Player.name))] = {
                class = Player.class,
                Items = {},
                Shifts = {},
            };
        end
    end

    for playerName, Entry in pairs(SRPlus.MaterializedData.DetailsByPlayerName) do
        PlayerData[playerName] = Entry;
    end

    local TableData = {};

    for playerName, Entry in pairs(PlayerData) do
        local numberOfReservedItems = 0;
        local numberOfPlusItems = 0;

        -- A plus pick counts in the SR+ column only, so the two columns add up to the import
        for idString, numberOfReserves in pairs(Entry.Items or {}) do
            if ((Entry.Plus or {})[idString] or GL:higherThanZero((Entry.Shifts or {})[idString])) then
                numberOfPlusItems = numberOfPlusItems + 1;
                numberOfReservedItems = numberOfReservedItems + numberOfReserves - 1;
            else
                numberOfReservedItems = numberOfReservedItems + numberOfReserves;
            end
        end

        local ReserveColor = { r = 0, g = 1, b = 0, a = 1, };
        if (numberOfReservedItems < 1 and numberOfPlusItems < 1) then
            ReserveColor = { r = 1, g = 0, b = 0, a = 1, };
        end

        tinsert(TableData, {
            cols = {
                {
                    value = GL:capitalize(playerName),
                    color = GL:classRGBAColor(Entry.class),
                },
                {
                    value = numberOfReservedItems,
                    color = ReserveColor,
                },
                {
                    value = numberOfPlusItems > 0 and numberOfPlusItems or "",
                    color = GL:classRGBAColor(Entry.class),
                },
            },
        });
    end

    Table:SetData(TableData);
    GL.Interface:set(self, "Characters", Table);
end

---@param Parent table
---@return nil
function Overview:drawHardReservesTable(Parent)
    local columns = {
        {
            name = " ",
            width = 266,
            align = "LEFT",
            color = { r = .5, g = .5, b = 1, a = 1, },
            colorargs = nil,
        },
    };

    local Table = ScrollingTable:CreateST(columns, 16, 20, nil, Parent);
    Table:SetWidth(266);
    Table.frame:SetPoint("TOPLEFT", Parent, "TOPLEFT", 0, -18);

    Table:RegisterEvents({
        OnEnter = function (rowFrame, _, data, _, _, realrow)
            if (not GL:higherThanZero(realrow)
                or type(data) ~= "table"
                or not data[realrow]
                or not data[realrow].cols
                or not data[realrow].cols[1]
            ) then
                return;
            end

            local selected = data[realrow].cols[1].value;
            local itemID = GL:getItemIDFromLink(selected);

            if (not SRPlus.MaterializedData.HardReserveDetailsByID[tostring(itemID)]) then
                return;
            end

            GameTooltip:SetOwner(rowFrame, "ANCHOR_CURSOR");
            GameTooltip:SetHyperlink(selected);

            local note = SRPlus:getHardReserveNoteByID(itemID);
            if (note) then
                GameTooltip:AddLine((L["|c00CC2743 Note: %s"]):format(note), 1, 1, 1, true);
            end

            GameTooltip:Show();
        end,

        OnLeave = function ()
            GameTooltip:Hide();
        end,

        OnClick = function (_, _, data, _, _, realrow)
            if (not GL:higherThanZero(realrow)
                or type(data) ~= "table"
                or not data[realrow]
                or not data[realrow].cols
                or not data[realrow].cols[1]
            ) then
                return;
            end

            HandleModifiedItemClick(data[realrow].cols[1].value);
        end,
    });

    local TableData = {};
    for _, Entry in pairs(DB:get("SRPlus.HardReserves", {})) do
        local Item = GL:getCachedItem(Entry.id);

        if (Item) then
            tinsert(TableData, {
                cols = {
                    {
                        value = Item.link,
                    },
                },
            });
        end
    end

    Table:SetData(TableData);
    GL.Interface:set(self, "HardReserves", Table);
end

---@return nil
function Overview:close()
    local Window = GL.Interface:get(self, "SRPlusOverview");

    if (not self.isVisible
        or not Window
    ) then
        return;
    end

    GL.Events:unregister("SRPlusShareButtonRosterUpdatedListener");

    GL.Interface:release(Window);
    self.isVisible = false;

    local ShareButton = GL.Interface:get(self, "Frame.ShareButton");
    if (ShareButton) then
        ShareButton:Hide();
    end

    local CharacterTable = GL.Interface:get(self, "Table.Characters");
    if (CharacterTable) then
        CharacterTable:SetData({}, true);
        CharacterTable:Hide();
    end
end
