---@type GL
local _, GL = ...;

local UI = GL.UI; ---@type UI

-- Inter has no Korean or Chinese glyphs, those clients keep their own font
local locale = GetLocale();
local useInter = locale ~= "koKR" and locale ~= "zhCN" and locale ~= "zhTW";
local FONTS = "Interface\\AddOns\\Gargul\\Assets\\Fonts\\";

UI:registerTheme("Obsidian", {
    textures = "Interface\\AddOns\\Gargul\\Assets\\Textures\\Themes\\Obsidian\\",

    font = {
        regular = useInter and FONTS .. "Inter-Regular.ttf" or STANDARD_TEXT_FONT,
        bold = useInter and FONTS .. "Inter-SemiBold.ttf" or STANDARD_TEXT_FONT,
        glyph = useInter and FONTS .. "Inter-Regular.ttf" or STANDARD_TEXT_FONT,
        flags = "",
        shadow = { color = { 0, 0, 0, .35, }, x = 0, y = -1, },
    },

    size = { xs = 10, sm = 11, md = 12, lg = 13, xl = 14, title = 14, glyph = 16, },
    space = { xxs = 2, xs = 4, sm = 6, md = 8, lg = 12, xl = 16, },

    -- Every radius needs a RoundedFill/RoundedRing texture pair, see Scripts/generate_theme_textures.py
    radius = { xs = 3, sm = 4, md = 6, control = 7, card = 8, window = 10, },

    color = {
        text = "ECEBF2",
        textHover = "FFFFFF",
        muted = "A3A2AE",
        dim = "85848F",
        disabled = "74737F",
        accent = "F0BF5A",
        accentHover = "F5C86A",
        accentPressed = "DCA847",
        accentText = "1F1606",
        brand = "A98BE0", -- Gargul's purple
        danger = "FF6B5E",
        success = "56D08A",
        background = { "1E1E26", .95, },
        border = "34343D",
        divider = "2B2B33",
        card = { "FFFFFF", .03, },
        cardBorder = { "FFFFFF", .07, },
        well = "1B1B22",
        rowHover = "2A2A33",
        rowSelected = "332E2B",
        clear = { "FFFFFF", 0, },
        barTrack = "2C2C35",
        barWarn = "F59A3C",
        barCrit = "FF5D4F",
        barDim = "3A3A44",
        toast = "23232B",
        tagSR = "8FB0FF",
        tagTMB = "C58AF0",
        tagHR = "FF6B5E",
        tagPrio = "F59A3C",
        tagBoE = "56C2D6",
    },

    class = {
        warrior = "C69B6D", paladin = "F48CBA", hunter = "AAD372", rogue = "FFF468",
        priest = "FFFFFF", shaman = "0070DD", mage = "3FC7EB", warlock = "8788EE",
        druid = "FF7C0A", deathknight = "C41E3A", demonhunter = "A330C9", monk = "00FF98",
        evoker = "33937F",
    },

    -- Item name colors, rare and epic are lifted a bit so they stay readable on the dark background
    quality = {
        poor = "9D9D9D", common = "FFFFFF", uncommon = "1EFF00", rare = "2E8AE3",
        epic = "B55DF1", legendary = "FF8000", artifact = "E6CC80", heirloom = "00CCFF",
    },

    roll = {
        MS = "4FC24F", OS = "6FB0E0", TMB = "C58AF0", SR = "8FB0FF", BR = "F58FA8",
        PLUSONE = "F2B134", PASS = "8F8B84",
    },

    components = function (T)
        local C = T.color;
        local white = UI:rgba("FFFFFF");

        return {
            Window = {
                fill = C.background,
                ring = C.border,
                radius = "window",
                divider = C.divider,
                inset = 1,
                width = 380, -- Unless a window sets its own
                titleHeight = 38,
                iconSize = 22,
                titleY = 0, -- Moves the title and the icon up from the middle of the title bar
                actionSize = 22, -- Title bar buttons
                compactActionSize = 18, -- The same while minimized
                actionsRight = "md", -- Between those buttons and the edge
                titleAlign = "left", -- Or center (along with the icon), when it fits
                padding = "lg",
                gap = "lg",
                compactPadding = "md",
                compactGap = "md",
                titleSize = "xl",
                titleColor = C.text,
                iconFill = UI:fade(C.accent, .14),
                iconRing = UI:fade(C.accent, .35),
                icon = "Interface\\AddOns\\Gargul\\Assets\\Buttons\\minimap",
                iconInset = .5, -- Halfway under the ring: no gap, and the icon's corners stay inside it
                grip = UI:fade(white, .25),
                gripHover = UI:fade(white, .6),

                -- Soft drop shadow: { spread, alpha } per layer, offset downwards
                shadow = { { 3, .20, }, { 6, .12, }, { 10, .06, }, },
                shadowOffset = 5,
            },

            -- Sizes of windows that don't have a section of their own
            Windows = {
                dialogWidth = 340,
                awardDialogWidth = 340,
                incomingDataWidth = 460,
                itemDataDialogWidth = 380,
                masterLooterDialogWidth = 500,
                nameFixWidth = 420,

                awardWidth = 480,
                importWidth = 380,
                localeWidth = 580, -- Fits a preview per theme
                onboardingWidth = 580,
                onboardingSlideHeight = 450,
                playerSelectorWidth = 480,
                progressWidth = 300, -- UI.ProgressWindow, e.g. broadcasting a multi-auction or shared settings
                profilerWidth = 360,
                rollOffWidth = 520,
                textExportWidth = 440,
                textExportHeight = 240,

                -- The /gl t windows
                testsWidth = 420,
                testsLogHeight = 130,
                virtualGroupWidth = 340,
            },

            -- The window players roll in
            Roller = {
                width = 380,
                compactWidth = 340,
                iconSize = 40,
                compactIconSize = 28,
            },

            Text = {
                size = "md",
                color = "text",
            },

            Button = {
                height = 28,
                radius = "control",
                paddingX = 12,
                size = "md",
                restoreInset = 5,

                -- Drawn plus/minus/minimize/menu glyphs, rounded to whole screen pixels
                glyphLength = 8,
                glyphThickness = 1,
                glyphGap = 2,

                settingsTexture = "Interface\\AddOns\\Gargul\\Assets\\Icons\\cogwheel-white",
                undoTexture = "Interface\\AddOns\\Gargul\\Assets\\Icons\\undo-white",
                glyphTextureSize = 12,

                default = {
                    font = "regular",
                    normal = { fill = UI:fade(white, .06), ring = UI:fade(white, .08), text = C.text, sheen = UI:fade(white, .06), },
                    hover = { fill = UI:fade(white, .10), ring = UI:fade(white, .16), text = C.textHover, sheen = UI:fade(white, .09), },
                    pressed = { fill = UI:fade(white, .03), ring = UI:fade(white, .10), text = UI:rgba("C9C8D2"), sheen = UI:rgba("000000", .25), },
                    disabled = { fill = UI:fade(white, .03), ring = UI:fade(white, .04), text = C.disabled, sheen = C.clear, },
                },

                primary = {
                    font = "bold",
                    normal = { fill = C.accent, ring = C.accentHover, text = C.accentText, sheen = UI:fade(white, .45), },
                    hover = { fill = C.accentHover, ring = UI:rgba("FFD889"), text = C.accentText, sheen = UI:fade(white, .55), },
                    pressed = { fill = C.accentPressed, ring = C.accentPressed, text = C.accentText, sheen = UI:rgba("785000", .30), },
                    disabled = { fill = UI:fade(C.accent, .18), ring = UI:fade(C.accent, .18), text = UI:rgba("9A8558"), sheen = C.clear, },
                },

                -- Title bar controls: no surface until hovered
                ghost = {
                    font = "regular",
                    size = "glyph",
                    radius = "md",
                    glyphLength = 10,
                    normal = { fill = C.clear, text = C.dim, sheen = C.clear, },
                    hover = { fill = UI:fade(white, .08), ring = UI:fade(white, .22), text = C.text, sheen = C.clear, },
                    pressed = { fill = UI:fade(white, .04), ring = UI:fade(white, .16), text = C.text, sheen = C.clear, },
                    disabled = { fill = C.clear, text = C.disabled, sheen = C.clear, },
                },

                -- Small bordered glyph buttons, e.g. vote +/-
                outline = {
                    font = "regular",
                    size = "xl",
                    radius = "sm",
                    normal = { fill = UI:fade(white, .06), ring = UI:fade(white, .10), text = C.text, sheen = C.clear, },
                    hover = { fill = UI:fade(white, .14), ring = UI:fade(white, .22), text = C.textHover, sheen = C.clear, },
                    pressed = { fill = UI:fade(white, .04), ring = UI:fade(white, .16), text = C.text, sheen = C.clear, },
                    disabled = { fill = UI:fade(white, .02), ring = UI:fade(white, .05), text = C.disabled, sheen = C.clear, },
                },

                -- Text only, e.g. the "..." gear toggle
                link = {
                    font = "regular",
                    normal = { fill = C.clear, text = C.muted, sheen = C.clear, },
                    hover = { fill = C.clear, text = C.accent, sheen = C.clear, },
                    pressed = { fill = C.clear, text = C.accentPressed, sheen = C.clear, },
                    disabled = { fill = C.clear, text = C.disabled, sheen = C.clear, },
                },

                -- Three lines to drag something by, never looks like a button
                handle = {
                    font = "regular",
                    glyphLength = 12,
                    normal = { fill = C.clear, text = C.muted, sheen = C.clear, },
                    hover = { fill = C.clear, text = C.accent, sheen = C.clear, },
                    pressed = { fill = C.clear, text = C.accentPressed, sheen = C.clear, },
                    disabled = { fill = C.clear, text = C.disabled, sheen = C.clear, },
                },
            },

            -- The button variants of UI.Tabs
            Tabs = {
                selected = "primary",
                default = "default",
            },

            EditTable = {
                handleWidth = 16,
                draggedAlpha = .6,
            },

            Checkbox = {
                size = 14,
                height = 18,
                radius = "xs",
                gap = "sm",
                textSize = "md",
                text = C.text,
                disabledText = C.disabled,
                checkTexture = "Interface\\Buttons\\UI-CheckBox-Check",
                checkSize = 18,
                desaturate = true,
                check = C.accentText,
                normal = { fill = UI:fade(white, .04), ring = UI:fade(white, .22), },
                hover = { fill = UI:fade(white, .08), ring = UI:fade(white, .38), },
                checked = { fill = C.accent, ring = C.accentHover, },
                checkedHover = { fill = C.accentHover, ring = UI:rgba("FFD889"), },
                disabled = { fill = UI:fade(white, .02), ring = UI:fade(white, .08), check = C.disabled, },
            },

            Input = {
                width = 100,
                height = 28,
                radius = "control",
                paddingX = 10,
                size = "md",
                text = C.text,
                disabledText = C.disabled,
                placeholder = C.dim,
                searchIcon = "common-search-magnifyingglass", -- For fields with :search()
                searchIconSize = 12,
                searchIconX = 8,
                searchIconGap = 5,
                normal = { fill = C.well, ring = UI:fade(white, .10), },
                hover = { fill = C.well, ring = UI:fade(white, .20), },
                focus = { fill = C.well, ring = C.accent, },
                invalid = { fill = C.well, ring = C.danger, },
                disabled = { fill = C.well, ring = UI:fade(white, .05), },
            },

            Select = {
                width = 140,
                height = 28,
                radius = "control",
                paddingX = 10,
                size = "md",
                text = C.text,
                arrow = C.muted,

                -- Width of the drawn arrow in pixels (even, it gets 2 narrower per row)
                arrowSize = 8,

                -- More options than this scroll
                maxItems = 14,
                normal = { fill = C.well, ring = UI:fade(white, .10), },
                hover = { fill = C.well, ring = UI:fade(white, .20), },
                open = { fill = C.well, ring = C.accent, },
                disabled = { fill = C.well, ring = UI:fade(white, .05), },
                disabledText = C.disabled,
            },

            Slider = {
                width = 160,
                height = 20,
                trackHeight = 6,
                radius = "xs",
                track = C.barTrack,
                fill = C.accent,
                thumbSize = 14,
                thumbRadius = "control",
                thumbNormal = { fill = C.text, ring = C.border, },
                thumbHover = { fill = C.textHover, ring = C.accent, },
                thumbDrag = { fill = C.accentHover, ring = C.accent, },
                thumbDisabled = { fill = C.disabled, ring = C.border, },
                disabledFill = C.barDim,
                disabledText = C.disabled,
                valueWidth = 34,
                size = "md",
                text = C.text,
            },

            ColorSwatch = {
                width = 44,
                height = 22,
                radius = "sm",
                ring = UI:fade(white, .30),
                ringHover = C.accent,
            },

            Chip = {
                height = 14,
                radius = "sm",
                paddingX = 6,
                size = "xs",
                fillAlpha = .16,
                ringAlpha = .40,
                default = C.muted,
                tmb = C.tagTMB,
                sr = C.tagSR,
                hr = C.tagHR,
                prio = C.tagPrio,
                boe = C.tagBoE,
                success = C.success,
                danger = C.danger,
            },

            -- The "?" badge next to labels that has a tooltip
            Help = {
                size = 16,
                radius = "md",
                textSize = "xs",
                normal = { fill = UI:fade(C.accent, .18), ring = UI:fade(C.accent, .60), text = C.accent, },
                hover = { fill = C.accent, ring = C.accent, text = C.accentText, },
            },

            Card = {
                fill = C.card,
                ring = C.cardBorder,
                radius = "card",
                danger = { fill = UI:fade(C.danger, .14), ring = UI:fade(C.danger, .60), },
            },

            ItemIcon = {
                radius = "card",
                inset = 3,
                fillAlpha = .22,
                ring = C.border,
                dimmedAlpha = .5,
            },

            Bar = {
                height = 6,
                track = C.barTrack,
                fill = C.accent,
                warn = C.barWarn,
                crit = C.barCrit,
                dim = C.barDim,
                success = C.success,
                danger = C.danger,
                warnAt = .4,
                critAt = .2,
            },

            List = {
                fill = C.well,
                ring = C.divider,
                radius = "card",
                padding = 3,
                rowHeight = 26,
                divider = C.divider,
                rowClear = C.clear,
                rowHover = C.rowHover,
                rowSelected = C.rowSelected,
                rowRadius = "sm",
                marker = C.accent,
                emptyTop = 24, -- The text of an empty list
                lineInset = 12, -- Name and sub line, see UI:placeLines
                lineGap = 8,
                lineShift = 7,
                itemRowHeight = 38, -- Rows with an item: icon, name and a sub line
                itemIconSize = 30,
                emptyAlpha = .55, -- Players without anything to show
            },

            TextArea = {
                fill = C.well,
                ring = C.divider,
                radius = "card",
                padding = 8,
                height = 140,
                size = "sm",
                color = C.text,
                placeholder = C.dim,
            },

            Scroll = {
                height = 300,
                step = 48,
                gutter = 6,
            },

            -- The scrollbar of List, TextArea and Scroll
            ScrollBar = {
                width = 3,
                edge = 3, -- Room on both sides that can also be grabbed
                minThumb = 16,
                track = UI:fade(white, .10),
                thumb = UI:fade(white, .30),
                thumbHover = UI:fade(white, .55),
            },

            -- The /gl settings window
            Settings = {
                width = 880,
                height = 540,
                searchWidth = 320,
                profileWidth = 170,
                shareDialogWidth = 540,
                shareChangesHeight = 220,

                navWidth = 210,
                navItemHeight = 26,
                navPaddingX = "md",
                navSize = "md",
                navText = C.text,
                navSelectedText = C.accent,
                sectionSize = "sm",
                sectionColor = C.brand,
                sectionIconSize = 22,
                sectionGap = "md",

                pageTitleSize = "title",
                pageTitleColor = C.textHover,
                pageGap = "lg",
                cardPadding = "lg",
                cardGap = "md",
                cardTitleSize = "lg",
                cardTitleColor = C.accent,
                labelSize = "md",
                labelColor = C.text,
                iconSize = 28, -- In front of a setting's label, e.g. the Discord logo
                glowIconSize = 36, -- An example of a loot highlight, about as big as in the loot window
                descriptionSize = "sm",
                descriptionColor = C.muted,
                sharedColor = C.brand, -- "Same in every settings profile" below a setting
                rowGap = "lg",

                -- Right side of a setting row
                controlWidth = 190,
                resetSize = 22, -- The undo button of a changed setting
                resetVariant = "outline",
                clearVariant = "outline", -- The clear button next to the search
                numberWidth = 90,
                sliderWidth = 150,

                notice = UI:fade(C.accent, .12),
                noticeRing = UI:fade(C.accent, .45),
                highlight = UI:fade(C.accent, .22),
                highlightDuration = 1.6,
            },

            Toast = {
                fill = C.toast,
                ring = C.border,
                radius = "card",
                width = 150,
                height = 36,
                size = "md",
                color = C.accent,
                duration = 2,
            },

            -- Gargul's lines on the game's item tooltips (Classes/ItemTooltip.lua)
            ItemTooltip = {
                title = C.brand,
                value = C.text,
                label = C.muted,
                dim = C.dim,
                note = C.accent,
                warn = C.barWarn,
                danger = C.danger,
                indent = "  ",
            },

            -- Panels stuck to game frames (trade, loot), they share the window's surface
            SidePanel = {
                width = 240,
                titleHeight = 30,
                titleSize = "md",
                iconSize = 16,
                padding = "lg",
                gap = "sm",
            },

            -- The gold warnings on the trade window and its confirmation
            TradeGold = {
                fill = UI:rgba("140C0C"),
                ring = C.danger,
                radius = "card",
            },

            -- The "Announce Trade" checkbox and its settings button on the trade window
            TradeAnnounce = {
                fill = C.background,
                ring = C.border,
                radius = "md",
                height = 22,
                padding = "xs",
                gap = "xs",
                buttonSize = 16,
            },

            -- Content of Gargul's game alerts (Interface/Alerts.lua)
            Alert = {
                fill = C.background,
                ring = C.border,
                hoverRing = C.accent,
                radius = "card",
                width = 300,
                padding = "lg",
                gap = "md",
                textGap = "xxs",
                iconSize = 36,
                iconRadius = "md",
                iconInset = .5, -- Halfway under the ring: no gap, and the icon's corners stay inside it
                iconFill = UI:fade(C.accent, .14),
                iconRing = UI:fade(C.accent, .35),
                icon = "Interface\\AddOns\\Gargul\\Assets\\Buttons\\minimap",
                titleSize = "lg",
                title = C.text,
                messageSize = "md",
                message = C.muted,
                hintSize = "sm",
                hint = C.accent,
            },

            GearPanel = {
                width = 270,
                rowHeight = 24,
                iconSize = 18,
                padding = 10,
                titleHeight = 34,
                warning = C.barWarn,
            },

            -- The bag check window (/gl inspect): a row per player, a column per item
            BagInspector = {
                nameWidth = 140,
                columnWidth = 48,

                -- The window is wide enough for this many items, more make it wider
                columns = 8,
                iconSize = 26,
                headerHeight = 42,
                rowHeight = 24,

                -- Rows shown until the player drags the bottom grip ("BagInspector.rows")
                rows = 15,
                enough = C.text,
                short = C.danger,
                waiting = C.dim,
                noResponse = C.barWarn,
                offline = C.dim,
                sorted = C.accent,

                -- Counts from someone who went offline since
                staleAlpha = .5,
                listWidth = 170,
                amountWidth = 44,
            },

            -- The bonus features (/gl extras, compact on the last slide of /gl start): two tiles per row
            BonusFeatures = {
                width = 680,
                iconSize = 34,
                compactIconSize = 24,
                nameSize = "lg",
                descriptionSize = "sm",
                commandSize = "sm",
                hover = { fill = UI:fade(white, .08), ring = C.accent, },
            },

            -- The theme tiles of /gl start and /gl locale. Not the accent color, gold is all over the themes
            ThemePicker = {
                active = C.brand,
                glow = { dots = 48, speed = .025, length = 7, width = 1, offsetX = 2, offsetY = 2, }, -- See GL:startHighlight
            },

            -- The worn gear window (/gl gear): a row per player, a column per slot
            GearOverview = {
                nameWidth = 130,
                seenWidth = 62,
                warningSize = 14,
                warning = C.barWarn,
                iconSize = 20,
                iconGap = 4,
                slotAlpha = .7,
                unpickedSlotAlpha = .3,

                -- The inset is how thick the border around a picked slot header is
                pickedSlot = { fill = C.accent, ring = C.accentHover, },
                slotInset = 2,
                inspectedAlpha = .6,
                rowHeight = 26,

                -- Rows shown until the player drags the bottom grip ("GearOverview.rows")
                rows = 15,
            },

            -- The suggestions under item inputs and the item database progress bar, both on the Menu's surface
            ItemSearch = {
                width = 300,
                rows = 7,
                rowHeight = 36,
                iconSize = 26,
                progressHeight = 38,

                -- The button inside item inputs that opens the instance > boss > item browser. In full color and with a
                -- glow until it's used once, a gray icon at the end of the input goes unnoticed
                browseButton = {
                    texture = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
                    size = 20,
                    iconSize = 16,
                    color = UI:fade(white, .9),
                    hoverColor = white,
                    glow = C.accent,
                },
                browseRows = 10,
            },

            Menu = {
                fill = C.background,
                ring = C.border,
                radius = "card",
                padding = "xs",
                minWidth = 170,
                itemHeight = 24,
                itemPaddingX = "md",
                size = "md",
                labelSize = "sm",
                divider = C.divider,
                dividerSpacing = 4,
                tooltipGap = 8, -- Between the menu and the tooltip of a row
            },

            -- Class colored buttons to pick a group member with
            PlayerGrid = {
                columns = 4,
                tileHeight = 24,
                gap = "xs",
                radius = "sm",
                paddingX = "sm",
                size = "md",
                fillAlpha = .14,
                hoverFillAlpha = .30,
                ringAlpha = .30,
                hoverRingAlpha = .75,
                highlightRing = C.accent,
                dimmedAlpha = .25,
                inactiveRing = UI:fade(white, .07),
                inactiveText = UI:fade(C.dim, .75),
                disabledAlpha = .4,
                fullBagsAlpha = .45,
                fullBags = C.danger,
                fullBagsTexture = "Interface\\Icons\\INV_Misc_Bag_08",
                fullBagsSize = 14,
            },

            -- Gargul Master Loot: the assign window, opt-in, warnings and the roster check
            MasterLoot = {
                assignWidth = 540,
                assignIconSize = 36,
                actionWidth = 120,
                dialogWidth = 440,
                rosterRows = 8,
                rosterRowHeight = 36,

                -- Warnings open near the top of the screen, clear of the assign window
                warningTop = 135,
            },

            -- The soft-reserve overview: a player list next to the reservations of the selected player
            SoftRes = {
                width = 590,
                listWidth = 200,
                listRows = 14,
                rowHeight = 24,
                nameSize = "md",
                countSize = "sm",
                itemNoteSize = "sm",
                countColumnWidth = 30,
                partial = C.barWarn,
                missing = C.danger,
                reserved = C.success,
                buttonSize = 18, -- Remove or restore an item
                reserveWidth = 400, -- Your own reserves during a session
                reserveRows = 5,
                startWidth = 400,
            },

            -- The boosted rolls window: players on the left, the selected player or all item bonuses on the right
            BoostedRolls = {
                width = 620,
                listWidth = 220,
                listRows = 14,
                rowHeight = 24,
                nameSize = "md",
                countSize = "sm",
                countColumnWidth = 44,
                itemRows = 6,
                manualItemRows = 4, -- Below these are the item input and aliases
                itemNoteSize = "sm",
                valueWidth = 34,
                stepSize = 18,
                stepButtonWidth = 52,
                bonus = C.success,
            },

            -- The plus ones window: a row per player
            PlusOnes = {
                width = 380,
                rows = 14,
                rowHeight = 26,
                nameSize = "md",
                countSize = "md",
                countWidth = 30,
                stepSize = 18,
                counted = C.accent,
                latestAwards = 5,
            },

            -- The raid groups board: eight groups of five, people not on the roster on the right
            RaidGroups = {
                width = 760,
                importWidth = 440,
                importHeight = 140,
                listWidth = 150,
                listRows = 12,
                slotHeight = 22,
                slotRadius = "sm",
                nameSize = "md",
                tagSize = "xs",
                fill = UI:fade(white, .05),
                emptyRing = UI:fade(white, .07),
                missingRing = UI:fade(C.muted, .45),
                hoverRing = C.accent,
                tag = C.muted,
                tank = C.accent,
                dimAlpha = .55,
            },

            -- The TMB overview: players on the left, their entries on the right
            TMB = {
                width = 590,
                listWidth = 200,
                listRows = 14,
                rowHeight = 24,
                nameSize = "md",
                countSize = "sm",
                itemNoteSize = "sm",
                countColumnWidth = 24,
                prio = C.tagPrio,
                wish = C.tagTMB,
                missing = C.danger,

                -- The loot priority editor
                editorWidth = 560,
                editorHeight = 300,
            },

            -- The windows that import pasted text (TMB, plus ones, boosted rolls, GDKP prices)
            TextImporter = {
                width = 440,
                wideWidth = 520, -- Imports with longer instructions
                inputHeight = 170,
            },

            -- The award history (/gl ah): dates on the left, what was awarded on them on the right
            AwardHistory = {
                width = 740,
                dateWidth = 230,
                dateRowHeight = 36,
                checkInset = 12,
                nameSize = "md",
                subSize = "sm",
                countSize = "sm",

                -- Item rows shown until the player drags the bottom grip ("AwardHistory.rows")
                rows = 10,
                minRows = 5,
                maxRows = 30,

                -- The export docked next to it
                exportWidth = 360,
                exportHeight = 240,
            },

            -- The GDKP overview: the sessions next to the ledger of the selected session
            GDKP = {
                width = 760,
                listWidth = 210,
                listRows = 12,
                sessionRowHeight = 36,
                ledgerRowHeight = 38,

                -- Ledger item icons, unless the "GDKP.ledgerAuctionScale" setting says otherwise
                iconSize = 30,
                nameSize = "md",
                subSize = "sm",
                priceSize = "md",
                potSize = "xl",
                price = C.accent,
                added = C.success,
                removed = C.danger,
                deletedAlpha = .55,

                -- The details and edit panels docked next to the overview
                panelWidth = 300,
                panelIconSize = 40,
                bidRows = 8,
                bidRowHeight = 24,

                -- The cuts window: a row per raider with a column per mutator. Wide enough for two mutators,
                -- every extra mutator adds a column
                cutsWidth = 660,
                cutsRows = 12,
                cutsRowHeight = 36,
                cutsHeaderHeight = 18,
                cutsCheckColumn = 56,
                cutsInputWidth = 64,
                cutsCutWidth = 110,
                cutsImportHeight = 220,
                cutsExportHeight = 260,
                cutsExportWidth = 420,
                statSize = "lg",

                -- Balances once a session is locked: you owe the player, the player owes you, nothing left
                owed = C.barWarn,
                owes = C.danger,
                settled = C.success,

                -- The full screen ledger. Its tables are scaled between the min and max scale to fit everything,
                -- but never so small that a letter gets less than boardMinTextPixels pixels on the monitor
                boardFill = UI:fade(C.background, .98),
                boardMinScale = .55,
                boardMaxScale = 1.3,
                boardMinTextPixels = 9,
                boardRowHeight = 18,
                boardHeadHeight = 18,
                boardInset = 4,
                boardPadding = 6,
                boardCellGap = 10,
                boardIconSize = 14,
                boardIconGap = 5,
                boardTextSize = "md",
                boardHeadSize = "sm",
                boardNameWidth = 130,
                boardItemMinWidth = 130,
                boardItemMaxWidth = 280,
                boardStripe = UI:fade(white, .03),
                boardHover = C.rowHover,

                -- Mailing cuts, docked to the mailbox. Sized to be about as tall as it
                mailWidth = 340,
                mailRows = 8,
                mailRowHeight = 32,

                -- The gold trades window
                tradesWidth = 400,
                tradesRows = 8,
                tradeRowHeight = 36,

                exportWidth = 560,
                exportHeight = 260,

                -- The window raiders bid in
                bidderWidth = 320,
                bidderCompactWidth = 300,
                bidderIconSize = 40,
                bidderCompactIconSize = 28,

                -- The auctioneer (/gl auction), its compact view and the bid list
                auctioneerWidth = 420,
                auctioneerCompactWidth = 320,
                auctioneerIconSize = 32,
                auctioneerBidRows = 6,

                -- The auction queue docked next to the auctioneer
                queueWidth = 360,
                queueRows = 10,
                queueRowHeight = 30,
                queueIconSize = 22,
                queueInputWidth = 60,

                -- The queue every raider sees, it's always on screen so it stays small
                bidderQueueWidth = 230,
                bidderQueueCompactWidth = 150,
                bidderQueueRows = 6,
                bidderQueueRowHeight = 24,
                bidderQueueIconSize = 18,

                -- The multi-auction bid window (/gl bid): a row per item with its own bid box and countdown.
                -- Rows shown until the player drags the bottom grip ("GDKP.MultiAuction.rows")
                multiAuctionWidth = 680,
                multiAuctionCompactWidth = 260,
                multiAuctionRows = 7,
                multiAuctionMinRows = 3,
                multiAuctionRowHeight = 46,
                multiAuctionIconSize = 32,
                multiAuctionInputWidth = 64,
                multiAuctionButtonWidth = 46,
                multiAuctionTimeWidth = 44,
                multiAuctionBarHeight = 4,
                favoriteSize = 16,
                favorite = C.danger,
                favoriteOff = UI:fade(white, .2),
                unusable = C.danger,

                -- Your standing on an auction: a tinted row with a colored stripe on its left edge
                winning = C.success,
                winningTint = UI:fade(C.success, .10),
                outbid = C.danger,
                outbidTint = UI:fade(C.danger, .18),
                standingStripeWidth = 3,

                -- The multi-auction setup (/gl ma) and the progress of broadcasting it
                multiAuctionSetupWidth = 470,
                multiAuctionSetupRows = 10,
                multiAuctionSetupRowHeight = 28,
                multiAuctionSetupIconSize = 20,
            },

            -- The group version check (/gl version), also step two of starting a multi-auction
            VersionCheck = {
                width = 380,
                rows = 12,
                rowHeight = 24,
                roleIconSize = 12,
                upToDate = C.success,
                outdated = C.barWarn,
                noResponse = C.danger,
                offline = C.dim,
                ignored = C.tagBoE,
                checking = C.muted,
            },

            TradeTimers = {
                width = 300,
                compactWidth = 270,
                broadcastWidth = 300,
                rowHeight = 36,
                iconSize = 26,
                badgeSize = 14,
                barHeight = 4,
                nameSize = "md",
                timeSize = "sm",
            },
        };
    end,

    -- Partial themes for windows that ask for one, see UI.Window. They only hold what differs, other themes can
    -- override them the same way
    densities = {
        -- For windows that are often on screen while playing: tighter, but the text stays the same size
        dense = {
            space = { md = 6, lg = 8, },

            components = function ()
                return {
                    Window = {
                        titleHeight = 26,
                        titleSize = "md",
                        iconSize = 16,
                        actionSize = 18,
                        gap = "md",
                    },

                    Button = { height = 24, },
                    Input = { height = 24, },
                    Bar = { height = 4, },
                    List = { rowHeight = 22, padding = 2, },

                    -- As narrow as the columns of the roll tracker allow
                    Roller = { width = 372, iconSize = 34, compactIconSize = 24, },

                    GDKP = {
                        bidderIconSize = 34,
                        bidderCompactIconSize = 24,
                        bidderQueueRowHeight = 20,
                        bidderQueueIconSize = 16,
                    },

                    TradeTimers = { rowHeight = 28, iconSize = 22, badgeSize = 11, },
                };
            end,
        },
    },
});
