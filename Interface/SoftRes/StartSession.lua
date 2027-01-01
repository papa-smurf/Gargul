local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.SoftRes = GL.Interface.SoftRes or {};

local UI = GL.UI; ---@type UI
local SoftRes = GL.SoftRes; ---@type SoftRes
local Session = GL.SoftResSession; ---@type SoftResSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_SoftResStart_Window";
local MAX_RESERVES = 10; -- More when an imported list has more
local TIMERS = { 0, 2, 5, 10, 15, 30, 60, }; -- Minutes, 0 is until the host locks it
local KEEP_TIMER = -1;

--- Start an in-game session, from scratch or on top of the list we have. Also changes the rules of our own session
---
---@class SoftResStartSession
---@field Window table|nil
---@field isChanging boolean Changing the rules of a session instead of starting one
local StartSession = {
    isChanging = false,
    isVisible = false,
    Window = nil,
};

GL.Interface.SoftRes.StartSession = StartSession; ---@type SoftResStartSession

--- Build the window once, it's hidden and shown from then on
---
---@return table
function StartSession:window()
    if (self.Window) then
        return self.Window;
    end

    local Window = UI.Window("SoftReserveStart", GLOBAL_NAME):icon("Interface\\AddOns\\Gargul\\Assets\\Icons\\softres"):width(UI:theme().SoftRes.startWidth);
    self.Window = Window;

    Window:escape();
    Window:onHidden(function ()
        self.isVisible = false;
    end);

    local Body = Window.Body;
    self.Description = UI.Text(Body):wrap(true):color("muted");

    local Fields = UI.Stack(Body):gap("xs");

    UI.FieldLabel(Fields, L["Reserves per player"]);
    self.MaxReserves = UI.Slider(Fields):range(1, MAX_RESERVES, 1):onChange(function (_, value)
        self.MaxPerItem:range(1, value, 1);
    end);

    UI.FieldLabel(Fields, L["Reserves on the same item"], L["How many times a player can reserve the same item, e.g. for a better chance to win it"]);
    self.MaxPerItem = UI.Slider(Fields):range(1, MAX_RESERVES, 1);

    UI.FieldLabel(Fields, L["Close the session"]);
    self.Minutes = UI.Select(Fields);

    UI.FieldLabel(Fields, L["Note"]);
    self.Note = UI.Input(Fields):onSubmit(function ()
        self:save();
    end);
    self.Note.EditBox:SetMaxLetters(64); -- The whole group receives it

    self.Hide = UI.Checkbox(Body):text(L["Hide reserves until the session is locked"]):tooltip(L["Players only see their own reserves until then"]);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    self.SaveButton = UI.Button(Footer):variant("primary"):grow(true, 0):onClick(function ()
        self:save();
    end);

    return Window;
end

---@param canKeep boolean Offer to leave the running timer alone
---@return table[]
local function timerOptions(canKeep)
    local Options = canKeep and { { value = KEEP_TIMER, text = L["Don't change"], }, } or {};

    for _, minutes in ipairs(TIMERS) do
        table.insert(Options, { value = minutes, text = minutes == 0 and L["When I lock it"] or (L["After %s minutes"]):format(minutes), });
    end

    return Options;
end

--- Fill in the rules of our session, or the ones we used last time
---
---@return nil
function StartSession:open()
    if (not SoftRes:userIsAllowedToBroadcast()) then
        GL:warning(L["You need to be the master looter or have an assist / lead role!"]);
        return;
    end

    local Window = self:window();
    local Current = Session:isHost() and Session:current() or nil;
    self.isChanging = Current ~= nil;

    local limit, maxPerItem, minutes, isHidden, note, description;
    if (Current) then
        limit, maxPerItem = Current.maxReserves, Current.maxPerItem;
        minutes = Current.endsAt and KEEP_TIMER or 0;
        isHidden, note = Current.hideReserves, Current.note;
        description = L["Everyone keeps what they reserved, also when it's more than the new limit."];
    else
        local isImported = Session:startsWithList();

        limit = isImported and Session:commonLimit() or GL.Settings:get("SoftRes.Session.maxReserves", 2);
        maxPerItem = GL.Settings:get("SoftRes.Session.maxPerItem", 1);
        minutes = GL.Settings:get("SoftRes.Session.minutes", 0);
        isHidden = isImported and Session:isMarkedHidden() or (not isImported and GL.Settings:get("SoftRes.Session.hideReserves", false));
        description = isImported
            and L["Everyone keeps what they reserved and can change it until you lock the session."]
            or L["Players reserve items in Gargul, or by whispering you. Lock the session once everyone is done."];
    end

    Window:title(Current and L["Change rules"] or L["Start session"]);
    self.SaveButton:text(not Current and L["Start session"] or Current.locked and L["Unlock"] or L["Save"]);
    self.Description:text(description);
    self.MaxReserves:range(1, math.max(MAX_RESERVES, limit), 1):value(limit);
    self.MaxPerItem:range(1, limit, 1):value(math.min(limit, maxPerItem));
    self.Minutes:options(timerOptions(minutes == KEEP_TIMER)):value(minutes);
    self.Hide:checked(isHidden);
    self.Note:text(note or "");

    self.isVisible = true;
    Window:Show();
    Window:Raise();
    UI:flush();
end

---@param isConfirmed? boolean Ending someone else's session is fine
---@return nil
function StartSession:save(isConfirmed)
    local isImported = Session:startsWithList();
    local Options = {
        maxReserves = self.MaxReserves:getValue(),
        maxPerItem = self.MaxPerItem:getValue(),
        minutes = self.Minutes:getValue(),
        keepTimer = self.Minutes:getValue() == KEEP_TIMER,
        hideReserves = self.Hide:isChecked(),
        note = self.Note:getText(),
    };

    -- The session can be gone by now, then there's nothing left to change
    if (self.isChanging) then
        local wasLocked = Session:current() ~= nil and Session:current().locked;

        if (Session:changeRules(Options) and wasLocked) then
            GL.ItemDataManager:offerScan();
        end

        self:close();
        return;
    end

    local question = not isConfirmed and Session:canReplace() and Session:replaceQuestion() or nil;
    if (question) then
        GL.Interface.Dialogs.PopupDialog:open({
            question = question,
            OnYes = function ()
                self:save(Session:replaceQuestion() == question); -- Asks again when it's about something else by now
            end,
        });

        return;
    end

    if (not Session:start(Options)) then
        return;
    end

    -- Prefilled next time, an imported list has its own limit and may be hidden
    GL.Settings:set("SoftRes.Session.maxPerItem", Options.maxPerItem);
    GL.Settings:set("SoftRes.Session.minutes", Options.minutes);
    if (not isImported) then
        GL.Settings:set("SoftRes.Session.maxReserves", Options.maxReserves);
        GL.Settings:set("SoftRes.Session.hideReserves", Options.hideReserves);
    end

    self:close();
    GL.Interface.SoftRes.Importer:close();
    SoftRes:drawOverview();

    -- Players whisper item names, a scan recognizes more of them. The session is open already
    GL.ItemDataManager:offerScan();
end

---@return nil
function StartSession:close()
    if (self.Window) then
        self.Window:Hide();
    end

    self.isVisible = false;
end
