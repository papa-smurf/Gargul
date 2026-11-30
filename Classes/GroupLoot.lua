---@type GL
local _, GL = ...;

---@class GroupLoot
GL.GroupLoot = {
    _initialized = false,
}

local LCG = LibStub("LibCustomGlowGargul-1.0");

local GroupLoot = GL.GroupLoot; ---@type GroupLoot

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
                if (_G.GroupLootContainer and _G.GroupLootContainer_RemoveFrame) then
                    _G.GroupLootContainer_RemoveFrame(_G.GroupLootContainer, ItemFrame);
                else
                    ItemFrame:Hide();
                end
            end
        end
    end);
end

GL:registerForInit(GroupLoot);
