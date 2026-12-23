---@type GL
local _, GL = ...;

--[[ SETTINGS SEARCH

    Searches the settings window's sections (see Interface/Settings/Sections.lua). Every typed word has to be
    found in the section, page or card title, or in the setting itself (label, description, keywords), and at
    least one word in the setting itself. Pages that aren't rebuilt yet (legacy) are only found by their name.
]]

---@class SettingsSearch
local SettingsSearch = {};
GL.SettingsSearch = SettingsSearch;

--- Uppercase to lowercase for two byte UTF-8 letters strlower leaves alone: Latin-1 and Cyrillic
---@param character string
---@return string
local function lowerTwoBytes(character)
    local first, second = character:byte(1, 2);
    local codepoint = (first - 192) * 64 + (second - 128);

    if ((codepoint >= 0xC0 and codepoint <= 0xDE and codepoint ~= 0xD7) or (codepoint >= 0x410 and codepoint <= 0x42F)) then
        codepoint = codepoint + 0x20;
    elseif (codepoint >= 0x400 and codepoint <= 0x40F) then
        codepoint = codepoint + 0x50;
    else
        return character;
    end

    return string.char(192 + math.floor(codepoint / 64), 128 + codepoint % 64);
end

--- Lowercase without color codes or textures, for comparing
---
---@param text any
---@return string
function SettingsSearch:normalize(text)
    text = tostring(text or "")
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
        :gsub("|T.-|t", "")
        :gsub("\n", " ");

    return (string.lower(text):gsub("[\192-\223][\128-\191]", lowerTwoBytes));
end

---@param query string
---@return table
function SettingsSearch:words(query)
    local Words = {};

    for word in self:normalize(query):gmatch("%S+") do
        table.insert(Words, word);
    end

    return Words;
end

---@param haystack string
---@param word string
---@return boolean
local function contains(haystack, word)
    return string.find(haystack, word, 1, true) ~= nil;
end

--- The searchable text of a setting
---
---@param Setting table
---@return string Label, string Everything
function SettingsSearch:settingText(Setting)
    local label = self:normalize(Setting.label);

    return label, table.concat({
        label,
        self:normalize(Setting.description),
        self:normalize(Setting.keywords),
    }, " ");
end

--- Search every page of every section
---
---@param Sections table { { title, Pages = { { id, title, keywords, legacy, Groups = { { title, Settings = { ... } } } } } } }
---@param query string
---@return table Results { { Section, Page, pageMatched, score, Matches = { { Setting, Group, score, HiddenBy } } } }
function SettingsSearch:search(Sections, query)
    local Words = self:words(query);
    local Results = {};

    if (#Words == 0) then
        return Results;
    end

    for _, Section in ipairs(Sections) do
        for _, Page in ipairs(Section.Pages or {}) do
            local pageText = table.concat({
                self:normalize(Section.title),
                self:normalize(Page.title),
                self:normalize(Page.keywords),
            }, " ");

            local pageMatched = true;
            for _, word in ipairs(Words) do
                if (not contains(pageText, word)) then
                    pageMatched = false;
                    break;
                end
            end

            local Result = { Section = Section, Page = Page, pageMatched = pageMatched, score = pageMatched and 2 or 0, Matches = {}, };

            if (not Page.legacy) then
                local SettingsByID = {};
                for _, Group in ipairs(Page.Groups or {}) do
                    for _, Setting in ipairs(Group.Settings or {}) do
                        if (Setting.id) then
                            SettingsByID[Setting.id] = Setting;
                        end
                    end
                end

                local order = 0;
                for _, Group in ipairs(Page.Groups or {}) do
                    local context = pageText .. " " .. self:normalize(Group.title);

                    for _, Setting in ipairs(Group.Settings or {}) do
                        order = order + 1;
                        local label, own = self:settingText(Setting);
                        local found, inLabel, everywhere = false, true, true;

                        for _, word in ipairs(Words) do
                            if (contains(own, word)) then
                                found = true;
                            elseif (not contains(context, word)) then
                                everywhere = false;
                                break;
                            end

                            inLabel = inLabel and contains(label, word);
                        end

                        if (found and everywhere) then
                            table.insert(Result.Matches, {
                                Setting = Setting,
                                Group = Group,
                                order = order,
                                score = inLabel and 3 or 1,
                                HiddenBy = Setting.parent and SettingsByID[Setting.parent] or nil,
                            });
                            Result.score = math.max(Result.score, inLabel and 3 or 1);
                        end
                    end
                end

                table.sort(Result.Matches, function (a, b)
                    if (a.score ~= b.score) then
                        return a.score > b.score;
                    end

                    return a.order < b.order;
                end);
            end

            if (pageMatched or #Result.Matches > 0) then
                Result.order = #Results;
                table.insert(Results, Result);
            end
        end
    end

    table.sort(Results, function (a, b)
        if (a.score ~= b.score) then
            return a.score > b.score;
        end

        return a.order < b.order;
    end);

    return Results;
end
