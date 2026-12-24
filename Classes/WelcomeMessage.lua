local L = Gargul_L;

---@type GL
local _, GL = ...;

--- The tip Gargul prints after logging in or reloading, a different one every time
---@class WelcomeMessage
local WelcomeMessage = {};
GL.WelcomeMessage = WelcomeMessage; ---@type WelcomeMessage

-- The tip that was shown last
local STORAGE_KEY = "Utility.lastWelcomeTip";

---@return nil
function WelcomeMessage:_init()
    GL:after(2, "GargulWelcomeMessage", function ()
        if (GL.Settings:get("welcomeMessage")) then
            self:show();
        end
    end);
end

---@param text string
---@return string
local function highlight(text)
    return ("|c00%s%s|r"):format(GL.Data.Constants.commandHexColor, text);
end

---@param text string
---@return nil
local function output(text)
    GL:message(("|c00%s%s|r"):format(GL.Data.Constants.addonHexColor, text));
end

--- Every tip for this version of the game, in the order they're shown
---
---@return string[]
function WelcomeMessage:tips()
    local Tips = {};

    ---@param text string
    ---@vararg string What to fill in and highlight, usually a command
    ---@return nil
    local function add(text, ...)
        local Highlights = { ... };

        for index, value in ipairs(Highlights) do
            Highlights[index] = highlight(value);
        end

        table.insert(Tips, text:format(unpack(Highlights)));
    end

    add(L["Using Raid-Helper? Paste your signup into %s to invite everyone and sort the groups"], "/gl groups");
    add(L["%s shows who brought consumables, or any other item"], "/gl inspect");
    add(L["Closed the roll window by accident? %s brings it back"], "/gl rolls");
    add(L["%s shows what everyone in your group is wearing"], "/gl gear");
    add(L["%s rolls need, greed or pass for you, on Gargul rolls and group loot"], "/gl ar");
    add(L["Double-click an item on the trade timers to trade it to your target"]);

    -- The page's ID, so it opens in every language
    add(L["Let a loot council vote on who gets the loot, set it up with %s"], "/gl settings lootcouncil");
    add(L["Raiders without Gargul can whisper you %s to check their soft-reserves, or %s for their plus ones"], "!sr", "!+1");
    add(L["Running a GDKP? %s auctions many items at once"], "/gl ma");
    add(L["%s rewards your regulars with points that boost their rolls"], "/gl br");

    -- The setting's own label, so the search finds it in every language
    add(L["Search the settings straight from chat: %s"], "/gl settings " .. L["Outbid sound"]);
    add(L["Track +1 with %s and see who already won something"], "/gl po");
    add(L["%s shows who still needs to install or update Gargul"], "/gl version");

    -- Retail has no master loot
    if (not GL.isRetail) then
        add(L["%s sends master loot to the right player automatically"], "/gl pm");
    end

    add(L["%s lists Gargul's lesser-known tools"], "/gl extras");

    return Tips;
end

--- The tip after the one that was shown last, starts over after the last one
---
---@return string
function WelcomeMessage:nextTip()
    local Tips = self:tips();
    local index = (tonumber(GL.DB:get(STORAGE_KEY)) or 0) % #Tips + 1;

    GL.DB:set(STORAGE_KEY, index);

    return Tips[index];
end

---@return nil
function WelcomeMessage:show()
    output(L["Tip: %s"]:format(self:nextTip()));
    output(L["New to Gargul? Try %s"]:format(highlight("/gl start")));
end

GL:registerForInit(WelcomeMessage);
