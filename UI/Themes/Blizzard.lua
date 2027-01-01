---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

-- Inter has no Korean or Chinese glyphs, those clients keep their own font
local locale = GetLocale();
local useInter = locale ~= "koKR" and locale ~= "zhCN" and locale ~= "zhTW";

--- The four corners and edges of a border, in the order of our slices
---
---@param prefix string
---@return table
local function framePieces(prefix)
    return {
        prefix .. "CornerTopLeft", prefix .. "CornerTopRight", prefix .. "CornerBottomLeft", prefix .. "CornerBottomRight",
        "_" .. prefix .. "EdgeTop", "_" .. prefix .. "EdgeBottom", "!" .. prefix .. "EdgeLeft", "!" .. prefix .. "EdgeRight",
    };
end

--- The window frame of clients without the metal one (PortraitFrameTemplate, same offsets). Its title bar has a separate
--- background
---
---@param mirrored? number Draw the top right corner like the top left one, see Box:applyPieces
---@return table
local function classicFrame(mirrored)
    return {
        fallback = "Frame",
        Fill = { insets = { left = 1, right = 2, top = 2, bottom = 2, }, },
        Ring = {
            pieces = {
                "UI-Frame-TopLeftCornerNoPortrait", "UI-Frame-TopCornerRight", "UI-Frame-BotCornerLeft", "UI-Frame-BotCornerRight",
                "_UI-Frame-TitleTile", "_UI-Frame-Bot", "!UI-Frame-LeftTile", "!UI-Frame-RightTile",
            },
            insets = { left = -6, right = 0, top = -1, bottom = -5, },
            rightEdge = 1,
            mirrored = mirrored,
            header = { atlas = "_UI-Frame-TitleTileBg", left = 2, right = 2, top = 3, },
        },
    };
end

---@param part string
---@param state? string
---@return table Top, middle and bottom
local function scrollPieces(part, state)
    local prefix = "minimal-scrollbar-small-" .. part .. "-";
    local suffix = state and "-" .. state or "";

    return { prefix .. "top" .. suffix, (part == "track" and "!" or "") .. prefix .. "middle" .. suffix, prefix .. "bottom" .. suffix, };
end

--- The default theme, looks like the game's own Retail panels: grey metal frames, black boxes, gold labels and red
--- buttons. Drawn with the game's own art, clients without a piece of it get our generated version
UI:registerTheme("Blizzard", {
    extends = "Obsidian",
    textures = "Interface\\AddOns\\Gargul\\Assets\\Textures\\Themes\\Blizzard\\",

    font = {
        regular = STANDARD_TEXT_FONT,
        bold = STANDARD_TEXT_FONT,

        -- Friz Quadrata may lack the close and minimize glyphs
        glyph = useInter and "Interface\\AddOns\\Gargul\\Assets\\Fonts\\Inter-Regular.ttf" or STANDARD_TEXT_FONT,
        shadow = { color = { 0, 0, 0, 1, }, x = 1, y = -1, },
    },

    size = { title = 18, },

    -- Every radius needs a texture pair for each set that uses it, see Scripts/generate_theme_textures.py
    radius = { xs = 2, sm = 2, md = 3, control = 3, card = 3, window = 8, },

    -- Texture sets drawn with the game's atlases instead of our own files, see "Game art" in ui-library.md
    art = {
        -- Large windows. The offsets are the game's own (NineSliceLayouts), Forever's frame has thicker corners
        Metal = {
            fallback = "ClassicMetal",
            Fill = { insets = { left = 2, right = 2, top = 2, bottom = 3, }, },
            Ring = {
                pieces = framePieces("UI-Frame-Metal-"),
                insets = GL.isForever and { left = -8, right = -2, top = -16, bottom = -8, }
                    or { left = -8, right = -4, top = -16, bottom = -3, },
            },
        },

        -- Large windows on clients without that frame. The corner has a slot for the close button, windows without buttons
        -- get the other corner mirrored: its border is 4 pixels further in than the one it takes the place of
        ClassicMetal = classicFrame(),
        ClassicMetalNoSlot = classicFrame(4),

        -- Small and minimized windows, the border of the game's own popups
        Diamond = {
            fallback = "Frame",
            Fill = { insets = { left = 2, right = 2, top = 2, bottom = 2, }, },
            Ring = {
                pieces = framePieces("UI-Frame-DiamondMetal-"),
                size = 32,
                crop = 16,
                insets = { left = -5, right = -5, top = -5, bottom = -5, },
            },
        },

        -- The sunken border around lists and text areas
        Inset = {
            Ring = {
                pieces = {
                    "UI-Frame-InnerTopLeft", "UI-Frame-InnerTopRight", "UI-Frame-InnerBotLeftCorner", "UI-Frame-InnerBotRight",
                    "_UI-Frame-InnerTopTile", "_UI-Frame-InnerBotTile", "!UI-Frame-InnerLeftTile", "!UI-Frame-InnerRightTile",
                },
            },
        },

        -- The insets are the empty room for the shadow in these pieces
        Dropdown = {
            Fill = { atlas = "common-dropdown-textholder", caps = { 16, 19, }, insets = { left = -8, right = -8, top = -7, bottom = -9, }, },
        },
        DropdownMenu = {
            Fill = { atlas = "common-dropdown-bg", margins = { 16, 13, 16, 19, }, insets = { left = -9, right = -9, top = -6, bottom = -12, }, },
        },
        CheckBox = {
            fallback = "Bevel",
            Fill = { atlas = "checkbox-minimal", insets = { left = -3, right = -3, top = -3, bottom = -3, }, },
        },
        SliderTrack = {
            Fill = { parts = { "Minimal_SliderBar_Left", "_Minimal_SliderBar_Middle", "Minimal_SliderBar_Right", }, },
        },
        SliderThumb = {
            fallback = "Bevel",
            Fill = { atlas = "Minimal_SliderBar_Button", },
        },

        -- Made for the bottom of a window, so upside down like the game does for tabs at the top
        Tab = {
            fallback = "Bevel",
            Fill = { parts = { "uiframe-tab-left", "_uiframe-tab-center", "uiframe-tab-right", }, flip = true, insets = { left = -3, right = -4, top = -3, }, },
        },
        ActiveTab = {
            fallback = "Bevel",
            Fill = { parts = { "uiframe-activetab-left", "_uiframe-activetab-center", "uiframe-activetab-right", }, flip = true, insets = { left = -1, right = -2, top = -3, }, },
        },
    },

    color = {
        text = "FFFFFF",
        textHover = "FFFFFF",
        muted = "B8B8B8",
        dim = "8E8E8E",
        disabled = "7A7A7A",
        accent = "FFD100",
        accentHover = "FFE04D",
        accentPressed = "D9B000",
        accentText = "1F1606",
        danger = "FF4D40",
        success = "3FD14A",
        background = { "131313", .92, },
        border = "8A8A8A",
        divider = "3A3A3A",
        card = { "000000", .25, },
        cardBorder = { "FFFFFF", 0, },
        well = { "000000", .45, },
        rowHover = "2C2C2C",
        rowSelected = "3E3510",
        barTrack = "3A342C",
        barCrit = "E03A2A",
        barDim = "55504A",
        toast = "161616",
        nativeDisabled = "808080",
        box = "0B0C10",
        boxRing = "5C5C5C",
        boxRingHover = "9A9A9A",
        steel = "2B2B2B",
        steelHover = "3A3A3A",
        steelPressed = "1C1C1C",
        red = "8E130C",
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
        local hasMetal = UI:atlasInfo("UI-Frame-Metal-CornerTopRight") ~= nil;

        --- A red button like the title bar ones, for glyphs the game has no button for
        local function ghostState(fill, ring, text)
            return { fill = UI:rgba(fill), ring = UI:rgba(ring), text = text, sheen = UI:fade(white, .14), };
        end

        --- The art of a tab doesn't change, clients without it color their own
        local function tabState(fill, text)
            return { fill = fill, ring = C.boxRing, text = text, sheen = C.clear, };
        end

        -- The cog of the game's own menu buttons (e.g. in the spellbook). Older clients know the atlas but don't have its
        -- file, which draws a green square: they get our own cog in the same grey
        local Cog = { normal = "questlog-icon-setting", glow = "questlog-icon-setting", glowAlpha = .4, size = { 15, 16, }, };
        if (not GL.isForever and GL.tocVersion < 50000) then
            Cog = {
                file = "Interface\\AddOns\\Gargul\\Assets\\Icons\\cogwheel-white",
                color = UI:rgba("8F8680"),
                glowAlpha = .4,
                size = { 16, 16, },
            };
        end

        return {
            Window = {
                texture = "Metal",
                plainTexture = "Diamond",
                buttonlessTexture = not hasMetal and "ClassicMetalNoSlot" or nil,
                inset = 6,

                -- The title bar sits in the metal at the top
                titleTop = 1,
                titleHeight = 24,
                titleAlign = "center",
                titleSize = "md",
                titleColor = C.accent,
                iconSize = 16,
                titleY = 2, -- The dark strip in the metal ends above the bottom of the title bar
                actionSize = 20,
                actionsRight = hasMetal and 0 or -3, -- ClassicMetal has a slot for the close button
                divider = C.clear,
                iconFill = C.clear,
                iconRing = C.clear,
                iconMask = "Interface\\CharacterFrame\\TempPortraitAlphaMask", -- A circle, the logo has dark corners
                grip = UI:fade(white, .35),
                shadow = { { 0, 0, }, },
            },

            SidePanel = {
                titleHeight = 23,
                iconSize = 14,
            },

            Tabs = {
                selected = "activeTab",
                default = "tab",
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

                tab = {
                    font = "regular",
                    texture = "Tab",
                    normal = tabState(C.steel, C.accent),
                    hover = tabState(C.steelHover, C.textHover),
                    pressed = tabState(C.steelPressed, C.textHover),
                    disabled = tabState(C.steelPressed, C.nativeDisabled),
                },

                activeTab = {
                    font = "regular",
                    texture = "ActiveTab",
                    normal = tabState(UI:rgba("8A6410"), C.textHover),
                    hover = tabState(UI:rgba("9C7418"), C.textHover),
                    pressed = tabState(UI:rgba("8A6410"), C.textHover),
                    disabled = tabState(C.steelPressed, C.nativeDisabled),
                },

                ghost = {
                    font = "glyph",
                    glyphArt = {
                        glow = "RedButton-Highlight",
                        menu = Cog,
                        close = { normal = "RedButton-Exit", pressed = "RedButton-exit-pressed", disabled = "RedButton-Exit-Disabled", },
                        minimize = { normal = "RedButton-Condense", pressed = "RedButton-Condense-Pressed", disabled = "RedButton-Condense-disabled", },
                        restore = { normal = "RedButton-Expand", pressed = "RedButton-Expand-Pressed", disabled = "RedButton-Expand-Disabled", },
                    },
                    normal = ghostState("7A110B", "6E6E6E", C.accent),
                    hover = ghostState("A01A10", "9A9A9A", C.textHover),
                    pressed = ghostState("560C07", "5C5C5C", C.accent),
                    disabled = ghostState("2E2E2E", "4A4A4A", C.nativeDisabled),
                },

                outline = {
                    font = "glyph",
                    glyphArt = { menu = Cog, },
                    normal = { fill = C.steel, ring = C.boxRing, text = C.accent, sheen = UI:fade(white, .08), },
                    hover = { fill = C.steelHover, ring = C.boxRingHover, text = C.textHover, sheen = UI:fade(white, .12), },
                    pressed = { fill = C.steelPressed, ring = C.boxRing, text = C.accent, sheen = UI:fade(black, .30), },
                    disabled = { fill = C.steelPressed, ring = UI:rgba("3C3C3C"), text = C.nativeDisabled, sheen = C.clear, },
                },
            },

            Settings = {
                clearVariant = "ghost",
                resetVariant = "ghost",
                sectionColor = C.text,
                navText = C.accent,
                navSelectedText = C.text,
                pageTitleColor = C.text,
                cardTitleColor = C.text,
                labelColor = C.accent,
                sharedColor = C.muted,
            },

            -- The game's yellow check in its dark box
            Checkbox = {
                size = 18,
                height = 20,
                texture = "CheckBox",
                checkAtlas = "checkmark-minimal",
                checkSize = 24,
                desaturate = false,
                check = white,
                normal = { fill = C.box, ring = C.boxRing, },
                hover = { fill = C.steel, ring = C.boxRingHover, },
                checked = { fill = C.box, ring = C.boxRing, },
                checkedHover = { fill = C.steel, ring = C.boxRingHover, },
                disabled = { fill = UI:fade(C.box, .5), ring = UI:rgba("3C3C3C"), check = C.nativeDisabled, },
            },

            Input = {
                height = 24,
                normal = { fill = C.box, ring = C.boxRing, },
                hover = { fill = C.box, ring = C.boxRingHover, },
                focus = { fill = C.box, ring = C.accent, },
                invalid = { fill = C.box, ring = C.danger, },
                disabled = { fill = UI:fade(C.box, .5), ring = UI:rgba("3C3C3C"), },
            },

            Select = {
                height = 24,
                texture = "Dropdown",
                arrow = C.accent,
                arrowArt = {
                    normal = "common-dropdown-a-button",
                    hover = "common-dropdown-a-button-hover",
                    open = "common-dropdown-a-button-open",
                    disabled = "common-dropdown-a-button-disabled",
                    size = 27,
                    x = 1,
                    y = -3,
                },
                arrowSize = 14,
                normal = { fill = C.box, ring = C.boxRing, },
                hover = { fill = C.box, ring = C.boxRingHover, },
                open = { fill = C.box, ring = C.accent, },
                disabled = { fill = UI:fade(C.box, .5), ring = UI:rgba("3C3C3C"), },
            },

            Slider = {
                trackTexture = "SliderTrack",
                trackHeight = 17,
                track = C.box,
                fill = C.clear,
                disabledFill = C.clear,
                thumbTexture = "SliderThumb",
                thumbSize = 20,
                thumbNormal = { fill = UI:rgba("9A9A9A"), ring = C.boxRing, },
                thumbHover = { fill = UI:rgba("C4C4C4"), ring = C.boxRingHover, },
                thumbDrag = { fill = UI:rgba("C4C4C4"), ring = C.accent, },
                thumbDisabled = { fill = UI:fade(UI:rgba("9A9A9A"), .4), ring = UI:rgba("3C3C3C"), },
            },

            -- The gold "i" of the game's own settings, every client has it. The coords cut off its empty sides
            Help = {
                size = 18,
                icon = "Interface\\common\\help-i",
                iconCoords = { .21875, .78125, .21875, .78125, },
            },

            Card = {
                fill = C.card,
                ring = C.cardBorder,
            },

            ItemIcon = {
                inset = 2,
                ring = C.boxRing,
            },

            Bar = {
                height = 8,
                texture = "Bevel",
                fill = UI:rgba("FFC81E"),
                ring = black,
            },

            List = {
                texture = "Inset",
                ring = white,
                rowSelectedArt = "Options_List_Active",
                rowHoverArt = "Options_List_Hover",
                marker = C.clear,
            },

            TextArea = {
                texture = "Inset",
                ring = white,
            },

            ScrollBar = {
                width = 8,
                track = UI:fade(white, .10),
                thumb = UI:rgba("7E7A74"),
                thumbHover = UI:rgba("A8A39B"),
                art = {
                    track = scrollPieces("track"),
                    thumb = scrollPieces("thumb"),
                    thumbHover = scrollPieces("thumb", "over"),
                    capHeight = 8,
                    up = "minimal-scrollbar-small-arrow-top",
                    down = "minimal-scrollbar-small-arrow-bottom",
                    arrowWidth = 14,
                    arrowHeight = 9,
                    arrowRoom = 13,
                    minHeight = 80,
                },
            },

            Menu = {
                fill = UI:rgba("050505", .96),
                ring = C.boxRing,
                texture = "DropdownMenu",
                padding = "sm",
                rowHoverArt = "Options_List_Active",
            },

            Toast = {
                texture = "Bevel",
                ring = C.boxRing,
            },

            Alert = {
                texture = "Diamond",
                radius = "window",
                title = C.accent,
                ring = C.border,
                iconRing = C.boxRing,
            },

            TradeAnnounce = {
                ring = C.boxRing,
            },
        };
    end,

    densities = {
        dense = {
            components = function ()
                return {
                    -- The thin border of the game's popups (also without title buttons), with the title bar below it
                    Window = { texture = "Diamond", buttonlessTexture = "Diamond", titleTop = 5, titleHeight = 26, titleY = 0, iconSize = 14, actionSize = 18, actionsRight = 0, },
                    Bar = { height = 6, },
                };
            end,
        },
    },
});
