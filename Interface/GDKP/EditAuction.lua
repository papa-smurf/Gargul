local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI
local GDKPAuction = GL.GDKP.Auction; ---@type GDKPAuction
local GDKPSession = GL.GDKP.Session; ---@type GDKPSession

--[[ CONSTANTS ]]
local GLOBAL_NAME = "GargulUI_GDKPEditAuction_Window";

---@class GDKPEditAuction
---@field Window table|nil
---@field sessionID string|nil
---@field auctionID string|nil
local EditAuction = {
    Window = nil,
    sessionID = nil,
    auctionID = nil,
};

GL.Interface.GDKP.EditAuction = EditAuction; ---@type GDKPEditAuction

--[[ CONSTRUCTION ]]

--- The window is built once and reused
---
---@return table
function EditAuction:window()
    if (self.Window) then
        return self.Window;
    end

    local Overview = GL.Interface.GDKP.Overview;
    local Style = UI:theme().GDKP;
    local Window = Overview:panel("GDKPEditAuction", GLOBAL_NAME, function ()
        self.sessionID = nil;
        self.auctionID = nil;

        if (self.Session.Popup) then
            self.Session.Popup:Hide();
        end
    end):title(L["Edit"]);
    self.Window = Window;

    local Body = Window.Body;
    local save = function ()
        self:save();
    end;

    -- The item and who bought it for how much
    local Header = UI.Row(Body):gap("sm");
    self.Icon = UI.ItemIcon(Header):size(Style.panelIconSize, Style.panelIconSize):interactive();

    local Lines = UI.Stack(Header):gap("xxs"):grow(true, 0);
    self.Name = UI.Text(Lines):font("bold"):size(Style.nameSize):fitHeight(true);
    self.Sub = UI.Text(Lines):size(Style.subSize):color("muted"):fitHeight(true);

    local Fields = UI.Stack(Body):gap("xs");

    Overview:fieldLabel(Fields, L["Session"]);
    self.Session = UI.Select(Fields);

    Overview:fieldLabel(Fields, L["Player"]);
    self.Player = UI.Input(Fields):onSubmit(save);

    Overview:fieldLabel(Fields, L["Note"]);
    self.Note = UI.Input(Fields):onSubmit(save);
    self.Note.EditBox:SetMaxLetters(0);

    local paidHelp = strtrim(L["\n\nGargul automatically keeps track of gold traded. As long as players pay\nfor what they bought then you shouldn't ever need this field\n\n'Paid amount' refers to the amount of gold the buyer already traded you.\nThis does not change the actual price of the item!\n\nWarning: only set a value here if the player promises to pay\noutside of the raid or trades the gold from an alt / mail etc!\n\n\n"]);
    Overview:fieldLabel(Fields, L["Paid"], paidHelp);
    self.Paid = UI.Input(Fields):onSubmit(save):tooltip(paidHelp);

    local Footer = UI.Row(Body):gap("sm");
    UI.Button(Footer):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);
    UI.Button(Footer):text(L["Save"]):variant("primary"):grow(true, 0):onClick(save);

    return Window;
end

--[[ CONTENT ]]

--- Sessions the auction can be moved to: its own session and every other session that isn't deleted or locked
---
---@return table
function EditAuction:sessionOptions()
    local Options = {};

    for _, Entry in ipairs(GL.Interface.GDKP.Overview:sessions()) do
        local Session = Entry.Session;

        if (Entry.ID == self.sessionID
            or (not Session.deletedAt and not Session.lockedAt)
        ) then
            tinsert(Options, { value = Entry.ID, text = Session.title or Entry.ID, });
        end
    end

    return Options;
end

---@return table|nil
function EditAuction:auction()
    return GL:tableGet(GDKPSession:byID(self.sessionID) or {}, "Auctions." .. tostring(self.auctionID));
end

---@param session string
---@param checksum string
---@return nil
function EditAuction:draw(session, checksum)
    local Overview = GL.Interface.GDKP.Overview;

    session = tostring(session);
    checksum = tostring(checksum);

    if (not Overview.isVisible
        or not GL:tableGet(GDKPSession:byID(session) or {}, "Auctions." .. checksum)
    ) then
        return;
    end

    Overview:closeSubWindows();

    self.sessionID = session;
    self.auctionID = checksum;

    local Auction = self:auction();
    local Description = Overview:describeAuction(Auction);
    local Window = self:window();

    Overview:showAuctionIcon(self.Icon, Auction);
    self.Name:text(Description.name);
    self.Sub:text(("%s  %s"):format(Description.sub, Description.price));
    self.Session:options(self:sessionOptions()):value(session);
    self.Player:text(GL:formatPlayerName(GL:tableGet(Auction, "Winner.guid") or GL:tableGet(Auction, "Winner.name") or ""));
    self.Note:text(Auction.note);
    self.Paid:text(Auction.paid);

    Window:Show();
    UI:flush();
end

--- Apply the changes, moving the auction to another session has to happen last
---
---@return nil
function EditAuction:save()
    local Auction = self:auction();

    if (not Auction) then
        self:close();
        return;
    end

    local session, checksum = self.sessionID, self.auctionID;
    local newName = strtrim(self.Player:getText());
    local note = strtrim(self.Note:getText());
    local paid = strtrim(self.Paid:getText());
    local newSession = self.Session:getValue();

    if (not GL:empty(newName)
        and GL:tableGet(Auction, "Winner.name") ~= newName
    ) then
        GDKPAuction:reassignAuction(session, checksum, newName);
    end

    if ((Auction.note or "") ~= note) then
        GDKPAuction:setNote(session, checksum, note);
    end

    if (not GL:empty(paid)
        and tonumber(paid)
        and tonumber(Auction.paid) ~= tonumber(paid)
    ) then
        GDKPAuction:setPaid(session, checksum, paid);
    end

    if (newSession and session ~= newSession) then
        GDKPAuction:move(checksum, session, newSession);
    end

    self:close();
end

---@return nil
function EditAuction:close()
    if (self.Window) then
        self.Window:Hide();
    end
end
