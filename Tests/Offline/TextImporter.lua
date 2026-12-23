--[[
    Offline tests for the paste and import windows, run outside the game with the bundled Lua 5.1:
        Scripts/bin/lua5.1 Tests/Offline/TextImporter.lua

    Loads the real Interface/TextImporter.lua and Interface/TMB/Importer.lua against fake frames. Not part of the TOC.
]]

local ROOT = arg[1] or (arg[0]:match("^(.*)[/\\]Tests[/\\]Offline[/\\]") or ".");

local failures = 0;
local function check(condition, message)
    if (not condition) then
        failures = failures + 1;
        print("FAIL: " .. message);
    end
end

local function equals(actual, expected, message)
    check(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)));
end

local function test(name, fn)
    local ok, message = pcall(fn);
    check(ok, name .. ": " .. tostring(message));
end

--[[ WORLD ]]

local Frames = dofile(ROOT .. "/Tests/Offline/Fakes/Frames.lua");
local Question, Imported;
local GL = Frames.start(ROOT, {
    Interface = { Dialogs = { PopupDialog = { open = function (_, Dialog) Question = Dialog; end, }, }, },
    TMB = { import = function (_, text, _, source) Imported = { text = text, source = source, }; end, },
    printfn = function (_, text) return text; end,
});
Frames.load(ROOT, "Interface/TextImporter.lua", GL);
Frames.load(ROOT, "Interface/TMB/Importer.lua", GL);

local TMB = GL.Interface.TMB.Importer;

---@param Importer table
---@param text string
---@return nil
local function paste(Importer, text)
    Importer.Input:text(text);
    Importer:update(text);
end

--[[ TESTS ]]

test("TMB data goes to the importer of its source", function ()
    TMB:setStatus("Nothing to show this on yet");
    TMB:draw("dft");
    check(TMB.isVisible and TMB.Window:IsShown(), "open");
    equals(TMB.Window.Title:getText(), "DFT", "named after the source");
    check(not TMB.Intro:IsShown(), "the guide is about TMB");
    check(not TMB.ImportButton:IsEnabled(), "nothing to import yet");

    paste(TMB, "data");
    check(TMB.ImportButton:IsEnabled(), "anything can be imported");
    check(not TMB.Status:IsShown(), "without a message");

    TMB:setStatus("Broken");
    check(TMB.Status:IsShown(), "errors show");
    TMB.ImportButton:Click();
    equals(Imported.text, "data", "what was pasted");
    equals(Imported.source, "dft", "and where it's from");
    check(not TMB.Status:IsShown(), "the last error is gone");
    check(not Question, "no questions asked");

    TMB:draw();
    equals(TMB.Window.Title:getText(), "TMB", "another source while open");
    check(TMB.Intro:IsShown(), "with the guide");
    equals(TMB.Input:getText(), "data", "keeps what was pasted");

    TMB:close();
    check(not TMB.isVisible and not TMB.Window:IsShown(), "closed");
    equals(TMB.Input:getText(), "", "and empty again");
end);

test("Data with a preview is checked first and asks before replacing", function ()
    local imported;
    local Importer = GL.Interface.TextImporter.new({
        identifier = "Test",
        title = "Test",
        description = "Test",
        placeholder = "Test",
        confirmation = "Replace?",
        preview = function (text)
            return text == "good" and 1 or 0, 0;
        end,
        hasData = function () return true; end,
        import = function (text) imported = text; end,
    });

    Importer:draw();
    paste(Importer, "bad");
    check(not Importer.ImportButton:IsEnabled() and Importer.Status:IsShown(), "says what's wrong");

    paste(Importer, "good");
    Importer.ImportButton:Click();
    check(Question and not imported, "asks first");
    Question.OnYes();
    equals(imported, "good", "then imports");
end);

if (failures > 0) then
    print(("%d check(s) failed"):format(failures));
    os.exit(1);
end

print("All text importer tests passed");
