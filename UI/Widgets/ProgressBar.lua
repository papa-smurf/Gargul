---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

---@class UIProgressBar
local ProgressBar = {};

--- Count down from remaining to zero (remaining defaults to duration)
---
---@param duration number
---@param remaining? number
---@return table
function ProgressBar:start(duration, remaining)
    self.duration = math.max(duration or 0, .01);
    self.endsAt = GetTime() + math.min(remaining or duration or 0, self.duration);
    self.lastTenths = nil;
    self:SetScript("OnUpdate", ProgressBar.tick);
    self:tick();

    return self;
end

--- Freeze the bar where it is
---
---@return table
function ProgressBar:pause()
    self:SetScript("OnUpdate", nil);

    return self;
end

---@return number
function ProgressBar:remaining()
    return math.max((self.endsAt or 0) - GetTime(), 0);
end

---@param fraction number 0-1
---@return table
function ProgressBar:value(fraction)
    self.fraction = math.min(math.max(fraction or 0, 0), 1);
    self:resizeFill();

    return self:restyle();
end

--- Force a color from the theme's Bar style (e.g. "dim"), nil goes back to the time based colors
---
---@param tone string|nil
---@return table
function ProgressBar:tone(tone)
    self.toneName = tone;

    return self:restyle();
end

---@param shown boolean
---@return table
function ProgressBar:fillShown(shown)
    self.Fill:SetShown(shown);

    return self;
end

--- Called with (Bar, secondsLeft) whenever the tenths of a second change
---
---@param handler function|nil
---@return table
function ProgressBar:onTick(handler)
    self.onTickHandler = handler;

    return self;
end

---@return nil
function ProgressBar:tick()
    local remaining = self:remaining();
    local tenths = math.ceil(remaining * 10);

    if (tenths == self.lastTenths) then
        return;
    end

    self.lastTenths = tenths;
    self:value(remaining / self.duration);

    if (self.onTickHandler) then
        self.onTickHandler(self, remaining);
    end

    if (remaining <= 0) then
        self:pause();
    end
end

---@return nil
function ProgressBar:resizeFill()
    local width, height = self:GetWidth(), self:GetHeight();

    self.Fill:SetWidth(math.max(width * (self.fraction or 1), height));
end

--- An optional border just outside the bar
---
---@param Style table
---@return nil
function ProgressBar:applyRing(Style)
    if (Style.ring and not self.Ring) then
        self.Ring = UI:rounded(self, "Ring", Style.radius or "xs", "OVERLAY", 0, { left = -1, right = -1, top = -1, bottom = -1, });
    end

    if (not self.Ring) then
        return;
    end

    self.Ring:shown(Style.ring ~= nil);

    if (Style.ring) then
        self.Ring.radiusKey = Style.radius or "xs";
        self.Ring:apply();
        self.Ring:color(Style.ring);
    end
end

---@param Theme table
---@return nil
function ProgressBar:applyStyle(Theme)
    local Style = Theme.Bar;
    local Color = Style[self.toneName];

    if (not Color) then
        local fraction = self.fraction or 1;
        Color = (fraction <= Style.critAt and Style.crit) or (fraction <= Style.warnAt and Style.warn) or Style.fill;
    end

    if (self.styledTheme ~= Theme) then
        self.styledTheme = Theme;
        self.Track.radiusKey, self.FillBox.radiusKey = Style.radius or "xs", Style.radius or "xs";
        self.Track.textureSet, self.FillBox.textureSet = Style.trackTexture, Style.texture;
        self.Track:apply();
        self.FillBox:apply();
        self.Track:color(Style.track);
        self:applyRing(Style);
    end

    self.currentColor = Color;
    self.FillBox:color(Color);
end

---@return number, number
function ProgressBar:naturalSize()
    return self.fixedWidth or self:GetWidth(), self.fixedHeight or UI:theme().Bar.height;
end

--- A rounded progress bar that can count down by itself: UI.ProgressBar(Parent):start(30)
---
---@param Parent Frame
---@return table
function UI.ProgressBar(Parent)
    local Frame = CreateFrame("Frame", nil, Parent);

    Frame.Track = UI:rounded(Frame, "Fill", "xs", "BACKGROUND");
    Frame.Fill = CreateFrame("Frame", nil, Frame);
    Frame.Fill:SetPoint("TOPLEFT");
    Frame.Fill:SetPoint("BOTTOMLEFT");
    Frame.FillBox = UI:rounded(Frame.Fill, "Fill", "xs", "ARTWORK");
    Frame:SetScript("OnSizeChanged", ProgressBar.resizeFill);

    UI:adopt(Frame, Parent, ProgressBar);
    Frame:SetHeight(UI:theme().Bar.height);
    Frame:restyle();

    return Frame;
end
