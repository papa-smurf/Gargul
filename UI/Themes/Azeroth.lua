---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

-- Inter has no Korean or Chinese glyphs, those clients keep their own font
local locale = GetLocale();
local useInter = locale ~= "koKR" and locale ~= "zhCN" and locale ~= "zhTW";

--- Obsidian dressed up like the game's own panels: Friz Quadrata, gold labels, red buttons, metal frames
UI:registerTheme("Azeroth", {
    extends = "Obsidian",
    textures = "Interface\\AddOns\\Gargul\\Assets\\Textures\\Themes\\Azeroth\\",

    font = {
        regular = STANDARD_TEXT_FONT,
        bold = STANDARD_TEXT_FONT,

        -- Friz Quadrata may lack the close and minimize glyphs
        glyph = useInter and "Interface\\AddOns\\Gargul\\Assets\\Fonts\\Inter-Regular.ttf" or STANDARD_TEXT_FONT,
        shadow = { color = { 0, 0, 0, 1, }, x = 1, y = -1, },
    },

    -- Every radius needs a texture pair for each set that uses it, see Scripts/generate_theme_textures.py
    radius = { xs = 2, sm = 2, md = 3, control = 3, card = 3, window = 8, },

    color = {
        text = "FFFFFF",
        textHover = "FFFFFF",
        muted = "BFAE84",
        dim = "8C8576",
        disabled = "6E6A62",
        accent = "FFD100",
        accentHover = "FFE04D",
        accentPressed = "D9B000",
        accentText = "1F1606",
        danger = "FF4D40",
        success = "3FD14A",
        background = { "16130F", .96, },
        border = "B48A3C",
        divider = "3A3226",
        card = { "000000", .25, },
        cardBorder = { "8C6E3A", .45, },
        well = "0E0D0B",
        rowHover = "2A2418",
        rowSelected = "3A2E14",
        barTrack = "0A0908",
        barCrit = "E03A2A",
        barDim = "3A3630",
        toast = "1F1A13",
        nativeDisabled = "808080",
        red = "A01A10",
        stone = "3A3530",
        stoneHover = "4A443C",
        stonePressed = "26221E",
        stoneRing = "6E5A36",
    },

    -- The game's own item colors, its panels are just as dark as ours
    quality = {
        rare = "0070DD",
        epic = "A335EE",
    },

    components = function (T)
        local C = T.color;
        local white = UI:rgba("FFFFFF");
        local black = UI:rgba("000000");

        return {
            Window = {
                texture = "Frame",
                inset = 5,
                divider = UI:fade(C.border, .35),
                titleColor = C.accent,
                iconFill = UI:fade(C.accent, .10),
                iconRing = UI:fade(C.border, .9),
                shadow = { { 3, .35, }, { 6, .20, }, { 10, .10, }, },
            },

            Button = {
                texture = "Bevel",
                height = 24,

                -- The game's own panel button (UIPanelButtonTemplate), the same files and coords on every client
                art = {
                    normal = "Interface\\Buttons\\UI-Panel-Button-Up",
                    pressed = "Interface\\Buttons\\UI-Panel-Button-Down",
                    disabled = "Interface\\Buttons\\UI-Panel-Button-Disabled",
                    glow = "Interface\\Buttons\\UI-Panel-Button-Highlight",
                    capWidth = 12,
                    coords = { .09375, .53125, .625, .6875, },
                },

                default = {
                    art = true,
                    texture = "Rounded",
                    normal = { fill = C.clear, ring = C.clear, text = C.accent, sheen = C.clear, },
                    hover = { fill = C.clear, ring = C.clear, text = C.textHover, sheen = C.clear, glow = white, },
                    pressed = { fill = C.clear, ring = C.clear, text = C.textHover, sheen = C.clear, },
                    disabled = { fill = C.clear, ring = C.clear, text = C.nativeDisabled, sheen = C.clear, },
                },

                -- The roll you picked: a lasting gold glow
                primary = {
                    art = true,
                    texture = "Rounded",
                    normal = { fill = C.clear, ring = C.clear, text = C.textHover, sheen = C.clear, glow = UI:fade(C.accent, .55), },
                    hover = { fill = C.clear, ring = C.clear, text = C.textHover, sheen = C.clear, glow = UI:fade(C.accentHover, .85), },
                    pressed = { fill = C.clear, ring = C.clear, text = C.textHover, sheen = C.clear, glow = UI:fade(C.accent, .40), },
                    disabled = { fill = C.clear, ring = C.clear, text = C.nativeDisabled, sheen = C.clear, glow = UI:fade(C.accent, .25), },
                },

                -- Title bar controls look like the game's red close button
                ghost = {
                    font = "glyph",
                    normal = { fill = UI:rgba("7A140C"), ring = UI:rgba("9C7A3E"), text = C.accent, sheen = UI:fade(white, .18), },
                    hover = { fill = C.red, ring = UI:rgba("D4A64A"), text = C.textHover, sheen = UI:fade(white, .25), },
                    pressed = { fill = UI:rgba("5C0F09"), ring = UI:rgba("7A5E2E"), text = C.accent, sheen = UI:fade(black, .30), },
                    disabled = { fill = UI:rgba("3A1512"), ring = UI:rgba("3A3024"), text = C.disabled, sheen = C.clear, },
                },

                outline = {
                    font = "glyph",
                    normal = { fill = C.stone, ring = C.stoneRing, text = C.text, sheen = UI:fade(white, .08), },
                    hover = { fill = C.stoneHover, ring = UI:rgba("A88A4E"), text = C.textHover, sheen = UI:fade(white, .12), },
                    pressed = { fill = C.stonePressed, ring = C.stoneRing, text = C.text, sheen = UI:fade(black, .30), },
                    disabled = { fill = UI:rgba("2A2724"), ring = UI:rgba("3E3830"), text = C.disabled, sheen = C.clear, },
                },
            },

            Settings = {
                -- The undo button of a changed setting and the search's clear button, red like the close button
                clearVariant = "ghost",
                resetVariant = "ghost",

                -- Gold headings like the game's own panels
                sectionColor = C.accent,
                navSelectedText = C.accent,
                pageTitleColor = C.text,
                cardTitleColor = C.accent,
                sharedColor = C.muted,
            },

            -- The game's own yellow check on a stone box
            Checkbox = {
                texture = "Bevel",
                desaturate = false,
                check = white,
                normal = { fill = C.stone, ring = C.stoneRing, },
                hover = { fill = C.stoneHover, ring = UI:rgba("A88A4E"), },
                checked = { fill = C.stone, ring = C.stoneRing, },
                checkedHover = { fill = C.stoneHover, ring = UI:rgba("A88A4E"), },
                disabled = { fill = UI:rgba("2A2724"), ring = UI:rgba("3E3830"), check = C.nativeDisabled, },
            },

            Input = {
                height = 24,
                normal = { fill = C.well, ring = C.stoneRing, },
                hover = { fill = C.well, ring = UI:rgba("A88A4E"), },
                focus = { fill = C.well, ring = C.accent, },
            },

            Select = {
                height = 24,
                normal = { fill = C.well, ring = C.stoneRing, },
                hover = { fill = C.well, ring = UI:rgba("A88A4E"), },
                open = { fill = C.well, ring = C.accent, },
            },

            ItemIcon = {
                inset = 2,
                ring = UI:fade(C.border, .6),
            },

            Bar = {
                height = 8,
                texture = "Bevel",
            },

            List = {
                ring = C.cardBorder,
            },

            TextArea = {
                ring = C.cardBorder,
            },

            ScrollBar = {
                width = 4,
                track = UI:fade(C.border, .20),
                thumb = UI:fade(C.border, .85),
                thumbHover = C.accent,
            },

            Toast = {
                texture = "Bevel",
            },

            Alert = {
                texture = "Bevel",
                title = C.accent,
                iconRing = UI:fade(C.border, .9),
            },
        };
    end,

    densities = {
        dense = {
            components = function ()
                return {
                    -- Room for the metal frame and the bevel
                    Window = { titleHeight = 30, },
                    Bar = { height = 6, },
                };
            end,
        },
    },
});
