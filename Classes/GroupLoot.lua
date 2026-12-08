---@type GL
local _, GL = ...;

---@class GroupLoot
---@field Held table rollID => true for rolls whose frames have to stay hidden
---@field Found table Roll frames of unknown add-ons, found by scanning
---@field Hooked table Frames we hooked OnShow of
GL.GroupLoot = {
    _initialized = false,
    Held = {},
    Found = {},
    Hooked = {},
}

local LCG = LibStub("LibCustomGlowGargul-1.0");

local GroupLoot = GL.GroupLoot; ---@type GroupLoot

local HOLD_TIMER_ID = "GroupLoot.HeldRollFrames";
local SCAN_TIMER_ID = "GroupLoot.ScanRollFrames";

--- Retail keeps NUM_GROUP_LOOT_FRAMES local
---
---@return number
local function numberOfRollFrames()
    return _G.NUM_GROUP_LOOT_FRAMES or 4;
end

---@return boolean
function GroupLoot:_init()
    if (self._initialized) then
        return false;
    end

    -- Whenever an item drops that is eligible for rolling on we trigger the highlighter method
    GL.Events:register("GroupLootStartLootRollListener", "START_LOOT_ROLL", function () self:highlightItemsOfInterest(); end);

    self._initialized = true;
    return true;
end

--- Fired whenever a loot roll is started (only applicable to group loot)
--- The purpose of this handler is to add a glowing border to the item frames
--- of dropped loot in case it's SRed or otherwise marked on someone's list
---
---@return nil
function GroupLoot:highlightItemsOfInterest()
    -- Check if the player disabled the highlighting of items
    if (not GL.Settings:get("highlightsEnabled")
        or (
            not GL.Settings:get("highlightHardReservedItems")
            and not GL.Settings:get("highlightSoftReservedItems")
            and not GL.Settings:get("highlightWishlistedItems")
            and not GL.Settings:get("highlightPriolistedItems")
        )
    ) then
        return;
    end

    for itemIndex = 1, numberOfRollFrames() do
        local ItemFrame = _G["GroupLootFrame" .. itemIndex];

        if (ItemFrame and not GL.isRetail) then
            GL:stopHighlight(ItemFrame);
        end

        if (ItemFrame and ItemFrame:IsVisible() and ItemFrame.rollID) then
            local itemLink = GetLootRollItemLink(ItemFrame.rollID);

            GL:highlightItem(ItemFrame, itemLink);
        end
    end
end

--- Hide one of Blizzard's roll frames, via the container so it doesn't leave a gap
---
---@param ItemFrame Frame
---@return nil
local function hideBlizzardRollFrame(ItemFrame)
    if (_G.GroupLootContainer and _G.GroupLootContainer_RemoveFrame) then
        _G.GroupLootContainer_RemoveFrame(_G.GroupLootContainer, ItemFrame);
    else
        ItemFrame:Hide();
    end
end

--- Hide Blizzard's roll frame of the given roll on the next frame, rolling from code doesn't always close it
---
---@param rollID number
---@return nil
function GroupLoot:hideRollFrame(rollID)
    if (not rollID) then
        return;
    end

    GL:after(0, nil, function ()
        for itemIndex = 1, numberOfRollFrames() do
            local ItemFrame = _G["GroupLootFrame" .. itemIndex];

            if (ItemFrame and ItemFrame:IsShown() and ItemFrame.rollID == rollID) then
                hideBlizzardRollFrame(ItemFrame);
            end
        end
    end);
end

--[[ HELD ROLLS ]]

--- The roll a (Blizzard or add-on) roll frame shows. XLoot calls it rollid.
---
---@param Frame table
---@return number|nil
local function frameRollID(Frame)
    local rollID = Frame.rollID;
    if (rollID == nil) then
        rollID = Frame.rollid;
    end

    return tonumber(rollID);
end

--- Loot history rows can carry a rollID too, those aren't roll frames
---
---@param Frame table
---@return boolean
local function isLootHistory(Frame)
    local Parent = Frame;

    for _ = 1, 6 do
        if (not Parent) then
            return false;
        end

        if (Parent == _G.LootHistoryFrame or Parent == _G.GroupLootHistoryFrame) then
            return true;
        end

        Parent = type(Parent.GetParent) == "function" and Parent:GetParent() or nil;
    end

    return false;
end

---@param value any
---@return boolean
local function isSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value) == true;
end

--- Modern clients restrict some frames (auras for example) or return secret values for them, call through pcall
---
---@param Frame table
---@param Held table
---@return boolean
local function isHeldRollFrame(Frame, Held)
    if (Frame.IsForbidden and Frame:IsForbidden()) then
        return false;
    end

    if (not Held[frameRollID(Frame) or 0]) then
        return false;
    end

    local isShown = Frame:IsShown();

    return not isSecret(isShown) and isShown == true and not isLootHistory(Frame);
end

--- Blizzard's roll frames and those of add-ons we know about
---
---@return table Frame => true when it's one of Blizzard's
function GroupLoot:knownRollFrames()
    local Frames = {};

    for itemIndex = 1, numberOfRollFrames() do
        local ItemFrame = _G["GroupLootFrame" .. itemIndex];
        if (type(ItemFrame) == "table") then
            Frames[ItemFrame] = true;
        end
    end

    local Config = GL.Data.Constants.GargulMasterLoot or {};
    for _, Definition in ipairs(Config.RollFrames or {}) do
        for index = 1, Definition.count do
            local AddonFrame = _G[Definition.prefix .. index];
            if (type(AddonFrame) == "table" and not Frames[AddonFrame]) then
                Frames[AddonFrame] = false;
            end
        end
    end

    for Frame in pairs(self.Found) do
        if (Frames[Frame] == nil) then
            Frames[Frame] = false;
        end
    end

    return Frames;
end

--- Hide the frame right away, and again whenever it shows while its roll is held
---
---@param Frame table
---@param isBlizzard boolean
---@return nil
function GroupLoot:hideHeldFrame(Frame, isBlizzard)
    if (not self.Hooked[Frame] and type(Frame.HookScript) == "function") then
        self.Hooked[Frame] = true;

        -- Hiding while the frame is still being shown upsets Blizzard's container, so wait a frame
        Frame:HookScript("OnShow", function ()
            if (not self.Held[frameRollID(Frame) or 0]) then
                return;
            end

            GL:after(0, nil, function ()
                if (Frame:IsShown() and self.Held[frameRollID(Frame) or 0]) then
                    self:hideHeldFrame(Frame, isBlizzard);
                end
            end);
        end);
    end

    if (not Frame:IsShown() or not self.Held[frameRollID(Frame) or 0]) then
        return;
    end

    if (isBlizzard) then
        hideBlizzardRollFrame(Frame);
    else
        Frame:Hide();
    end
end

---@return nil
function GroupLoot:hideHeldRollFrames()
    if (not next(self.Held)) then
        GL:cancelTimer(HOLD_TIMER_ID);
        return;
    end

    for Frame, isBlizzard in pairs(self:knownRollFrames()) do
        self:hideHeldFrame(Frame, isBlizzard);
    end
end

--- Look through every frame for roll frames of add-ons we don't know yet. Only runs once per held roll.
---
---@return nil
function GroupLoot:scanForRollFrames()
    if (not next(self.Held) or type(_G.EnumerateFrames) ~= "function") then
        return;
    end

    local Known = self:knownRollFrames();
    local Frame = _G.EnumerateFrames();

    while (Frame) do
        if (Known[Frame] == nil) then
            local success, isHeld = pcall(isHeldRollFrame, Frame, self.Held);

            if (success and isHeld) then
                self.Found[Frame] = true;
                self:hideHeldFrame(Frame, false);
            end
        end

        Frame = _G.EnumerateFrames(Frame);
    end
end

--- Keep every roll frame of this roll hidden until it's released, whatever tries to show it
---
---@param rollID number
---@return nil
function GroupLoot:holdRollFrame(rollID)
    rollID = tonumber(rollID);
    if (not rollID) then
        return;
    end

    self.Held[rollID] = true;
    self:hideHeldRollFrames();

    if (not GL.Timers[HOLD_TIMER_ID]) then
        GL:interval(.2, HOLD_TIMER_ID, function () self:hideHeldRollFrames(); end);
    end

    -- Add-ons create their roll frame in response to the same event, give them a moment
    GL:after(.5, SCAN_TIMER_ID, function () self:scanForRollFrames(); end);
end

---@param rollID number
---@return nil
function GroupLoot:releaseRollFrame(rollID)
    self.Held[tonumber(rollID) or 0] = nil;

    if (not next(self.Held)) then
        GL:cancelTimer({ HOLD_TIMER_ID, SCAN_TIMER_ID, });
    end
end

---@return nil
function GroupLoot:releaseAllRollFrames()
    self.Held = {};
    GL:cancelTimer({ HOLD_TIMER_ID, SCAN_TIMER_ID, });
end

--- Show Blizzard's roll frame of a roll we hid earlier, if the client still lets us
---
---@param rollID number
---@return boolean
function GroupLoot:showRollFrame(rollID)
    rollID = tonumber(rollID);
    if (not rollID
        or type(_G.GroupLootFrame_OpenNewFrame) ~= "function"
        or type(_G.GetLootRollTimeLeft) ~= "function"
    ) then
        return false;
    end

    local timeLeft = tonumber(_G.GetLootRollTimeLeft(rollID)) or 0;
    if (timeLeft <= 0) then
        return false;
    end

    return pcall(_G.GroupLootFrame_OpenNewFrame, rollID, timeLeft);
end

GL:registerForInit(GroupLoot);
