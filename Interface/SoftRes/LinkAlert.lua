local L = Gargul_L;

---@type GL
local _, GL = ...;

GL.Interface.SoftRes = GL.Interface.SoftRes or {};

---@class SoftResLinkAlert
---@field url string|nil
local LinkAlert = {
    url = nil,
};

GL.Interface.SoftRes.LinkAlert = LinkAlert; ---@type SoftResLinkAlert

--- Shown when a group member shares the softres.it link, clicking it opens the link ready to copy
---
---@param url string
---@param sender? string
---@return nil
function LinkAlert:show(url, sender)
    if (GL:empty(url)) then
        return;
    end

    self.url = url;

    GL.Interface.Alerts:fire("GargulAlert", {
        icon = "Interface\\AddOns\\Gargul\\Assets\\Icons\\softres",
        title = L["%s shared the softres.it link"]:format(GL:formatPlayerName(sender or "?", { colorize = true, })),
        message = url,
        hint = L["Click to copy the link"],
        onClick = function ()
            self:copy();
        end,
    });
end

--- Open the link in a dialog, selected and ready to copy
---
---@return table|nil
function LinkAlert:copy()
    return GL.Interface.Dialogs.HyperlinkDialog:open({
        description = L["Copy the softres.it link and open it in your browser"],
        hyperlink = self.url,
    });
end
