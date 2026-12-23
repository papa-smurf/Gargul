local L = Gargul_L;

---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

--- A window to paste data in, preview it and import it
---@class TextImporter
---@field Window table|nil
---@field Input table|nil
local TextImporter = {};

GL.Interface.TextImporter = TextImporter; ---@type TextImporter

--- Definition: identifier, globalName, title, description, placeholder, import(text)
--- Optional:
---     preview(text) returning the number of entries, skipped lines, preview data and what's wrong. Without it
---     anything can be imported and import(text) reports what's wrong through setStatus
---     hasData() and confirmation, to ask before replacing data. keep(text) makes answering no import too
---     readyMessage, buildPreview(Body), fillPreview(Widget, Data), buildIntro(Body) (below the description) and width
---
---@param Definition table
---@return table
function TextImporter.new(Definition)
    return setmetatable({ Definition = Definition, isVisible = false, }, { __index = TextImporter, });
end

--- Build the window once, it's hidden and shown from then on
---
---@return table
function TextImporter:window()
    if (self.Window) then
        return self.Window;
    end

    local Definition, Style = self.Definition, UI:theme().TextImporter;
    local Window = UI.Window(Definition.identifier, Definition.globalName):title(Definition.title):width(Definition.width or Style.width);
    Window.ownedByGargul = true;
    self.Window = Window;

    Window:escape();
    Window:HookScript("OnHide", function ()
        self.isVisible = false;
    end);

    local Body = Window.Body;

    self.Description = UI.Text(Body):wrap(true):color("muted");
    self.Description:text(strtrim(Definition.description));
    self.Intro = Definition.buildIntro and Definition.buildIntro(Body);

    self.Input = UI.TextArea(Body):readOnly(false):stickToEnd(false):height(Style.inputHeight):placeholder(Definition.placeholder);
    self.Input.EditBox:SetMaxLetters(0);
    self.Input:onChange(function (_, text)
        self:update(text);
    end);

    self.Status = UI.Text(Body):wrap(true):color("danger"):shown(false);
    self.Preview = Definition.buildPreview and Definition.buildPreview(Body);

    local Buttons = UI.Row(Body):gap("sm");
    self.ImportButton = UI.Button(Buttons):text(L["Import"]):variant("primary"):enabled(false):grow(true, 0):onClick(function ()
        self:confirm();
    end);
    UI.Button(Buttons):text(L["Cancel"]):grow(true, 0):onClick(function ()
        self:close();
    end);

    return Window;
end

--- Show a message below the input, errors are red
---
---@param message? string
---@param color? string A theme color key, danger by default
---@return nil
function TextImporter:setStatus(message, color)
    if (not self.Window) then
        return;
    end

    message = message or "";

    self.Status:color(color or "danger");
    self.Status:shown(message ~= "");
    self.Status:text(message);
    UI:flush();
end

--- Tell what the pasted data would import before anything happens
---
---@param text string
---@return nil
function TextImporter:update(text)
    text = strtrim(text or "");
    self.ImportButton:enabled(false);

    if (text == "") then
        self:fillPreview();
        self:setStatus("");
        return;
    end

    if (not self.Definition.preview) then
        self:setStatus("");
        self.ImportButton:enabled(true);
        return;
    end

    local count, skipped, Data, problem = self.Definition.preview(text);
    self:fillPreview(Data);

    if (count < 1) then
        self:setStatus(problem or L["Invalid data provided. Make sure that the contents follows the required format and no header row is included"]);
        return;
    end

    local message = (self.Definition.readyMessage or L["Players ready to import: %s"]):format(count);
    if (skipped > 0) then
        message = ("%s\n%s"):format(message, (L["Lines skipped because of their format: %s"]):format(skipped));

        if (problem) then
            message = ("%s\n%s"):format(message, problem);
        end
    end

    self:setStatus(message, skipped > 0 and "text" or "success");
    self.ImportButton:enabled(true);
end

---@param Data? table
---@return nil
function TextImporter:fillPreview(Data)
    if (not self.Preview) then
        return;
    end

    self.Definition.fillPreview(self.Preview, Data);
end

--- Ask before replacing data, the window and what was pasted stay until the answer is yes (or keep)
---
---@return nil
function TextImporter:confirm()
    -- Read now, closing the window before answering empties the input
    local text = self.Input:getText();
    local function import()
        self.Definition.import(text);
    end

    if (not self.Definition.hasData or not self.Definition.hasData()) then
        return import();
    end

    local keep = self.Definition.keep;
    GL.Interface.Dialogs.PopupDialog:open({
        question = self.Definition.confirmation,
        OnYes = import,
        OnNo = keep and function ()
            keep(text);
        end or nil,
        withCancel = keep ~= nil,
    });
end

---@return nil
function TextImporter:draw()
    local Window = self:window();

    if (self.isVisible) then
        return;
    end

    self.isVisible = true;
    self.Input:text("");
    self:update("");
    Window:Show();
    self.Input:focus();
    UI:flush();
end

---@return nil
function TextImporter:close()
    if (self.Window) then
        self.Window:Hide();
        self.Input:text("");
        self:update("");
    end

    self.isVisible = false;
end
