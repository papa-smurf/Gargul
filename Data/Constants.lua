---@type GL
local _, GL = ...;

---@class Constants
GL.Data.Constants = {
    --- Interface version constants for multi-version support.
    --- Use when wrapping version-specific API calls: if GL.tocVersion >= X then ...
    InterfaceVersions = {
        VANILLA = 11200,       -- Original 1.12.1
        VANILLA_WRATH = 30300, -- Original 3.3.5a
        ERA = 11509,
        FOREVER = 16001,
        BCC = 20505,
        WRATH = 30405,
        TITAN = 38000,
        CATA = 40402,
        MISTS = 50503,
        RETAIL = 120000,
    },
    ItemOfInterestReasons = {
        RESERVE = 1,
        WISHLIST = 2,
        PRIOLIST = 3,
    },

    AccentedCharacterCaseMap = {
        ["á"] = "Á",
        ["à"] = "À",
        ["â"] = "Â",
        ["ä"] = "Ä",
        ["ã"] = "Ã",
        ["å"] = "Å",
        ["æ"] = "Æ",
        ["ç"] = "Ç",
        ["é"] = "É",
        ["è"] = "È",
        ["ê"] = "Ê",
        ["ë"] = "Ë",
        ["í"] = "Í",
        ["ì"] = "Ì",
        ["î"] = "Î",
        ["ï"] = "Ï",
        ["ñ"] = "Ñ",
        ["ó"] = "Ó",
        ["ò"] = "Ò",
        ["ô"] = "Ô",
        ["ö"] = "Ö",
        ["õ"] = "Õ",
        ["ø"] = "Ø",
        ["œ"] = "Œ",
        ["ú"] = "Ú",
        ["ù"] = "Ù",
        ["û"] = "Û",
        ["ü"] = "Ü",
    },

    ItemSlotTable = {
        -- Source: https://wowpedia.fandom.com/wiki/Enum.InventoryType
        INVTYPE_AMMO = { 0 },
        INVTYPE_HEAD = { 1 },
        INVTYPE_NECK = { 2 },
        INVTYPE_SHOULDER = { 3 },
        INVTYPE_BODY = { 4 },
        INVTYPE_CHEST = { 5 },
        INVTYPE_ROBE = { 5 },
        INVTYPE_WAIST = { 6 },
        INVTYPE_LEGS = { 7 },
        INVTYPE_FEET = { 8 },
        INVTYPE_WRIST = { 9 },
        INVTYPE_HAND = { 10 },
        INVTYPE_FINGER = { 11, 12 },
        INVTYPE_TRINKET = { 13, 14 },
        INVTYPE_CLOAK = { 15 },
        INVTYPE_WEAPON = { 16, 17 },
        INVTYPE_SHIELD = { 17 },
        INVTYPE_2HWEAPON = { 16 },
        INVTYPE_WEAPONMAINHAND = { 16 },
        INVTYPE_WEAPONOFFHAND = { 17 },
        INVTYPE_HOLDABLE = { 17 },
        INVTYPE_RANGED = { 18 },
        INVTYPE_THROWN = { 18 },
        INVTYPE_RANGEDRIGHT = { 18 },
        INVTYPE_RELIC = { 18 },
        INVTYPE_TABARD = { 19 },
        INVTYPE_BAG = { 20, 21, 22, 23 },
        INVTYPE_QUIVER = { 20, 21, 22, 23 }
    },

    Regions = {
        US = 1, -- (includes Brazil and Oceania)
        Korea = 2,
        Europe = 3, -- (includes Russia)
        Taiwan = 4,
        China = 5,
    },

    ItemQualityColors = {
        [0] = {
            description = "Poor",
            rgb255 = "157,157,157",
            RGB255 = { 157, 157, 157 },
            rgb = "0.62,0.62,0.62",
            RGB = { 0.62, 0.62, 0.62 },
            hex = "9D9D9D"
        },
        [1] = {
            description = "Common",
            rgb255 = "255,255,255",
            RGB255 = { 255, 255, 255 },
            rgb = "1.00,1.00,1.00",
            RGB = { 1.00, 1.00, 1.00 },
            hex = "FFFFFF"
        },
        [2] = {
            description = "Uncommon",
            rgb255 = "30,255,0",
            RGB255 = { 30, 255, 0 },
            rgb = "0.12,1.00,0.00",
            RGB = { 0.12, 1.00, 0.00 },
            hex = "1EFF00"
        },
        [3] = {
            description = "Rare",
            rgb255 = "0,112,221",
            RGB255 = { 0, 112, 221 },
            rgb = "0.00,0.44,0.87",
            RGB = { 0.00, 0.44, 0.87 },
            hex = "0070DD"
        },
        [4] = {
            description = "Epic",
            rgb255 = "163,53,238",
            RGB255 = { 163, 53, 238 },
            rgb = "0.64,0.21,0.93",
            RGB = { 0.64, 0.21, 0.93 },
            hex = "A335EE"
        },
        [5] = {
            description = "Legendary",
            rgb255 = "255,128,0",
            RGB255 = { 255, 128, 0 },
            rgb = "1.00,0.50,0.00",
            RGB = { 1.00, 0.50, 0.00 },
            hex = "FF8000"
        },
        [6] = {
            description = "Artifact",
            rgb255 = "230,204,128",
            RGB255 = { 230, 204, 128 },
            rgb = "0.90,0.80,0.50",
            RGB = { 0.90, 0.80, 0.50 },
            hex = "E6CC80"
        },
        [7] = {
            description = "Heirloom",
            rgb255 = "0,204,255",
            RGB255 = { 0, 204, 255 },
            rgb = "0.00,0.8,1.0",
            RGB = { 0.00, 0.8, 1.0 },
            hex = "00CCFF"
        },
        [8] = {
            description = "WoW Token",
            rgb255 = "0,204,255",
            RGB255 = { 0, 204, 255 },
            rgb = "0.00,0.8,1.0",
            RGB = { 0.00, 0.8, 1.0 },
            hex = "00CCFF"
        },
    },

    HexColorsToItemQuality = {
        ["1EFF00"] = 2,
        ["0070DD"] = 3,
        ["00CCFF"] = 7,
        ["9D9D9D"] = 0,
        A335EE = 4,
        E6CC80 = 6,
        FFFFFF = 1,
        FF8000 = 5,
    },

    Vips = {
        Contributors = {
            "Arvada",
            "Codzima",
            "DingoGDKP",
            "Jadedspirit",
            "Lantis",
            "Lemmings19",
            "Schweex",
        },
        Uncommon = {
            "CarbonFury",
            "Silvertungh",
            "Sneaky",
            "Snickels",
            "Tonio",
        },
        Rare = {
            "Busmonstret",
            "Coldemort",
            "Kelziad",
            "Nambojambo",
            "Panya",
            "Scratchd",
            "Sgtglimmer",
            "WaDaFruCK",
        },
        Epic = {
            "Infinïty",
            "Sapmagic",
            "Vejusatko",
        },
        Legendary = {
            "JoeExoToxiC",
            "Grolol",
        },
    },

    --[[ GLOBAL ]]
    addonHexColor = "967FD2",
    commandHexColor = "1EFF00",
    disabledTextColor = "5F5F5F",

    GearPanelToggle = {
        label = "...",
        font = "GameFontHighlightSmall",
    },

    -- Stands in for a relevant gear icon when the rolled item has nothing to compare against
    gearPlaceholderIcon = "Interface/Icons/INV_Misc_QuestionMark",

    success = 0,
    failure = 1,

    tmbTypePrio = 1,
    tmbTypeWish = 2,

    itemIsNotBound = 18000,

    ExportFormats = {
        TMB = 1,
        DFTUS = 2,
        DFTEU = 3,
        Custom = 4,
        TMBWithRealm = 5,
        JSON = 6,
        RRobin = 7,
    },

    BoostedRollSystems = {
        INCREASED_BOTH = 0,
        INCREASED_MAX = 1,
        FIXED = 2,
    },

    SoftReserveSources = {
        weakaura = 0,
        gargul = 1,
        lootReserve = 2,
    },

    BoostedRollSources = {
        manual = 0,
        softres = 1,
    },

    GargulConflictsWith = {
        "AutoDestroy",
        "AutoLootAssist",
        "AutoLooter",
        "BetterAutoLoot",
        "CEPGP",
        "CommunityDKP",
        "GogoLoot",
        "KillTrack",
        "LootFast2",
        "RCLootCouncil_Classic",
        "SpeedyAutoLoot",
        "iMorph",
        "iMorphNet",
    },

    DroppedLoot = {
        WhenToLogLoot = {
            [1] = "When in a party or raid",
            [2] = "When in a raid",
            [3] = "When master loot is active",
            [4] = "When I'm the master looter",
            [5] = "When I'm the raid leader",
        }
    },

    GDKP = {
        QueuedAuctionNoBidsActions = {
            NOTHING = "NOTHING",
            SKIP = "SKIP",
            DISENCHANT = "DISENCHANT",
        },
        tradeIdentifier = "trade",
        mailIdentifier = "mail",
        mutationIdentifier = "mutation",
        adjustMutatorIdentifier = "+___adjust___+",
        adjustPercentageMutatorIdentifier = "+__%adjust%__+",
        baseMutatorIdentifier = "+___base___+",
        potIncreaseItemID = select(4, GetBuildInfo()) < 30000 and 21100 or 45978, -- Solid gold coin (45978) only exists in Wrath and beyond; Classic era and TBC use Coin of Ancestry (21100)
    },

    GroupLootActions = {
        PASS = 0,
        NEED = 1,
        GREED = 2,
        TRANSMOG = 4, -- Retail only
    },

    ItemsThatShouldntBeAnnounced = {
        20725, -- Nexus Crystal
        22450, -- Void Crystal
        29434, -- Badge of Justice
        34057, -- Abyss Crystal

        -- Temporary Kael'Thas weapons
        30318, -- Netherstrand Longbow
        30313, -- Staff of Disintegration
        30317, -- Cosmic Infuser
        30312, -- Infinity Blade
        30311, -- Warp Slicer
        30316, -- Devastation
        30314, -- Phaseshift Bulwark
    },

    -- Items that can be traded / are safe to trade
    TradableItems = {
        19716, -- Primal Hakkari Bindings
        19717, -- Primal Hakkari Armsplint
        19718, -- Primal Hakkari Stanchion
        19719, -- Primal Hakkari Girdle
        19720, -- Primal Hakkari Sash
        19721, -- Primal Hakkari Shawl
        19722, -- Primal Hakkari Tabard
        19723, -- Primal Hakkari Kossack
        19724, -- Primal Hakkari Aegis

        20926, -- Vek'nilash's Circlet
        20927, -- Ouro's Intact Hide
        20928, -- Qiraji Bindings of Command
        20929, -- Carapace of the Old God
        20930, -- Vek'lor's Diadem
        20931, -- Skin of the Great Sandworm
        20932, -- Qiraji Bindings of Dominance
        20933, -- Husk of the Old God
        20887, -- Qiraji Engraved Jewel
        20883, -- Qiraji Glyphed Jewel

        20884, -- Qiraji Magisterial Ring
        20889, -- Qiraji Regal Drape
        20886, -- Qiraji Spiked Hilt
        21220, -- Head of Ossirian the Unscarred

        -- SoD
        220636, -- Atal'ai Blood Icon
        220637, -- Atal'ai Ritual Token
        233367, -- Intact Peritoneum
        233365, -- Intact Viscera
        233368, -- Intact Entrails
        233370, -- Qiraji Bindings of Command
        233363, -- Carapace of the Old God
        233369, -- Qiraji Bindings of Dominance
        233371, -- Qiraji Bindings of Sovereignty
        233362, -- Husk of the Old God
        234435, -- Schematic: Obsidian Shotgun
        234239, -- Pattern: Razorbramble Leathers
        234241, -- Pattern: Vampiric Shawl
        235049, -- Nightmare Engulfed Object

        -- For testing purposes
        --750, -- Tough wolf meat
    },

    UntradableItems = {
        209035, -- Hearthstone of the Flame
        50226, -- Festergut's Acidic Blood
        50231, -- Rotface's Acidic Blood
        52019, -- Precious's Ribbon
        22726, -- Splinter of Atiesh
        30183, -- Nether Vortex
        23572, -- Primal Nether
        12662, -- Demonic Rune

        --[[ EVENT LOOT ]]
        20400, -- Pumpkin Bag (Hallow's End)
        33117, -- Jack-o'-Lantern (Hallow's End)
        21524, -- Red Winter Hat
        21525, -- Green Winter Hat

        --[[ WORLD BOSS LOOT ]]
        19132, -- Crystal Adorned Crown (Azuregos)
        18541, -- Puissant Cape (Azuregos)
        19130, -- Cold Snap (Azuregos)
        18202, -- Eskhandar's Left Claw (Azuregos)
        17070, -- Fang of the Mystics (Azuregos)
        18542, -- Typhoon (Azuregos)
        19131, -- Snowblind Shoes (Azuregos)
        18547, -- Unmelting Ice Girdle (Azuregos)
        18208, -- Drape of Benediction (Azuregos)
        18545, -- Leggings of Arcane Supremacy (Azuregos)

        18546, -- Infernal Headcage (Lord Kazzak)
        17113, -- Amberseal Keeper (Lord Kazzak)
        17111, -- Blazefury Medallion (Lord Kazzak)
        19134, -- Flayed Doomguard Belt (Lord Kazzak)
        19135, -- Blacklight Bracer (Lord Kazzak)
        18204, -- Eskhandar's Pelt (Lord Kazzak)
        18543, -- Ring of Entropy (Lord Kazzak)
        18544, -- Doomhide Gauntlets (Lord Kazzak)
        17112, -- Empyrean Demolisher (Lord Kazzak)
        19133, -- Fel Infused Leggings (Lord Kazzak)

        20578, -- Emerald Dragonfang (Ysondre)
        20635, -- Jade Inlaid Vestments (Ysondre)
        20636, -- Hibernation Crystal (Ysondre)
        20637, -- Acid Inscribed Pauldrons (Ysondre)
        20638, -- Leggings of the Demented Mind (Ysondre)
        20639, -- Strangely Glyphed Legplates (Ysondre)

        20634, -- Boots of Fright (Taerar)
        20631, -- Mendicant's Slippers (Taerar)
        20632, -- Mindtear Band (Taerar)
        20577, -- Nightmare Blade (Taerar)
        20633, -- Unnatural Leather Spaulders (Taerar)

        20625, -- Belt of the Dark Bog (Lethon)
        20626, -- Black Bark Wristbands (Lethon)
        20627, -- Dark Heart Pants (Lethon)
        20628, -- Deviate Growth Cap (Lethon)
        20630, -- Gauntlets of the Shining Light (Lethon)

        20621, -- Boots of the Endless Moor (Emeriss)
        20623, -- Circlet of Restless Dreams (Emeriss)
        20622, -- Dragonheart Necklace (Emeriss)
        20599, -- Polished Ironwood Crossbow (Emeriss)
        20624, -- Ring of the Unliving (Emeriss)

        20615, -- Dragonspur Wraps (Ysondre, Taerar, Lethon, Emeriss)
        20616, -- Dragonbone Wristguards (Ysondre, Taerar, Lethon, Emeriss)
        20617, -- Ancient Corroded Leggings (Ysondre, Taerar, Lethon, Emeriss)
        20618, -- Gloves of Delusional Power (Ysondre, Taerar, Lethon, Emeriss)
        20619, -- Acid Inscribed Greaves (Ysondre, Taerar, Lethon, Emeriss)
        20579, -- Green Dragonskin Cloak (Ysondre, Taerar, Lethon, Emeriss)
        20581, -- Staff of Rampant Growth (Ysondre, Taerar, Lethon, Emeriss)
        20582, -- Trance Stone (Ysondre, Taerar, Lethon, Emeriss)
        20580, -- Hammer of Bestial Fury (Ysondre, Taerar, Lethon, Emeriss)
        20644, -- Nightmare Engulfed Object (Ysondre, Taerar, Lethon, Emeriss)

        --[[ TBC WORLD BOSS LOOT ]]
        30732, -- Exodar Life-Staff (Doom Lord Kazzak)
        30733, -- Hope Ender (Doom Lord Kazzak)
        30734, -- Leggings of the Seventh Circle (Doom Lord Kazzak)
        30735, -- Ancient Spellcloak of the Highborne (Doom Lord Kazzak)
        30736, -- Ring of Flowing Light (Doom Lord Kazzak)
        30737, -- Gold-Leaf Wildboots (Doom Lord Kazzak)
        30738, -- Ring of Reciprocity (Doom Lord Kazzak)
        30739, -- Scaled Greaves of the Marksman (Doom Lord Kazzak)
        30740, -- Ripfiend Shoulderplates (Doom Lord Kazzak)
        30741, -- Topaz-Studded Battlegrips (Doom Lord Kazzak)

        30722, -- Ethereum Nexus-Reaver (Doomwalker)
        30723, -- Talon of the Tempest (Doomwalker)
        30724, -- Barrel-Blade Longrifle (Doomwalker)
        30725, -- Anger-Spark Gloves (Doomwalker)
        30726, -- Archaic Charm of Presence (Doomwalker)
        30727, -- Gilded Trousers of Benediction (Doomwalker)
        30728, -- Fathom-Helm of the Deeps (Doomwalker)
        30729, -- Black-Iron Battlecloak (Doomwalker)
        30730, -- Terrorweave Tunic (Doomwalker)
        30731, -- Faceguard of the Endless Watch (Doomwalker)

        71141, -- Eternal Ember
    },

    -- Locked Items
    LockedItems = {
        4632, --Ornate Bronze Lockbox
        4633, --Heavy Bronze Lockbox
        4634, --Iron Lockbox
        4636, --Strong Iron Lockbox
        4637, --Steel Lockbox
        4638, --Reinforced Steel Lockbox
        5758, --Mithril Lockbox
        5759, --Thorium Lockbox
        5760, --Eternium Lockbox
        6354, --Small Locked Chest
        6355, --Sturdy Locked Chest
        6712, --Practice Lock
        7209, --Tazan's Satchel
        7868, --Thieven' Kit
        7869, --Lucius's Lockbox
        12033, --Thaurissan Family Jewels
        13875, --Ironbound Locked Chest
        13918, --Reinforced Locked Chest
        16882, --Battered Junkbox
        16883, --Worn Junkbox
        16884, --Sturdy Junkbox
        16885, --Heavy Junkbox
        29569, --Strong Junkbox
        31952, --Khorium Lockbox
        39014, --Floral Foundations
        42953, --Strange Envelope
        43575, --Reinforced Junkbox
        43622, --Froststeel Lockbox
        43624, --Titanium Lockbox
        45986, --Tiny Titanium Lockbox
    },

    Classes = {
        druid = 1,
        hunter = 2,
        mage = 3,
        paladin = 4,
        priest = 5,
        rogue = 6,
        shaman = 7,
        warlock = 8,
        warrior = 9,
        ["death knight"] = 10,
        ["demon hunter"] = 11,
        evoker = 12,
        monk = 13,
    },

    UnitClasses = {
        WARRIOR = 1,
        PALADIN = 2,
        HUNTER = 3,
        ROGUE = 4,
        PRIEST = 5,
        DEATHKNIGHT = 6,
        SHAMAN = 7,
        MAGE = 8,
        WARLOCK = 9,
        MONK = 10,
        DRUID = 11,
        DEMONHUNTER = 12,
        EVOKER = 13,
    },

    Races = {
        human = "Human",
        dwarf = "Dwarf",
        nightelf = "Night Elf",
        gnome = "Gnome",
        draenei = "Draenei",
        worgen = "Worgen",
        orc = "orc",
        scourge = "Undead",
        tauren = "Tauren",
        troll = "Troll",
        bloodelf = "Blood Elf",
        goblin = "Goblin",
        pandaren = "Pandaren",
        dracthyr = "Dracthyr",
    },

    ClassHexColors = {
        druid = "FF7D0A",
        hunter = "ABD473",
        mage = "69CCF0",
        paladin = "F58CBA",
        priest = "FFFFFF",
        rogue = "FFF569",
        shaman = "0070DE",
        warlock = "9482C9",
        warrior = "C79C6E",
        ["death knight"] = "C41E3A",
        deathknight = "C41E3A",
        ["demon hunter"] = "A330C9",
        demonhunter = "A330C9",
        evoker = "33937F",
        monk = "00FF98",
    },

    classRGBAColors = {
        druid = {r = 1, g = .48627, b = .0392, a = 1},
        hunter = {r = .6666, g = .827450, b = .44705, a = 1},
        mage = {r = .4078, g = .8, b = .93725, a = 1},
        paladin = {r = .95686, g = .5490, b = .72941, a = 1},
        priest = {r = 1, g = 1, b = 1, a = 1},
        rogue = {r = 1, g = .95686, b = .40784, a = 1},
        shaman = {r = 0, g = .44, b = .87, a = 1},
        warlock = {r = .57647, g = .5098, b = .788235, a = 1},
        warrior = {r = .77647, g = .607843, b = .42745, a = 1},
        ["death knight"] = {r = .77, g = .12, b = .23, a = 1},
        deathknight = {r = .77, g = .12, b = .23, a = 1},
        ["demon hunter"] = {r = 0.64, g = 0.19, b = 0.79, a = 1},
        demonhunter = {r = 0.64, g = 0.19, b = 0.79, a = 1},
        evoker = {r = 0.20, g = 0.58, b = 0.50, a = 1},
        monk = {r = 0.00, g = 1.00, b= 0.60, a = 1},
    },

    classRGBColors = {
        druid = {1, .48627, .0392,},
        hunter = {.6666, .827450, .44705,},
        mage = {.4078, .8, .93725,},
        paladin = {.95686, .5490, .72941,},
        priest = {1, 1, 1, 1},
        rogue = {1, .95686, .40784,},
        shaman = {0, .44, .87,},
        warlock = {.57647, .5098, .788235,},
        warrior = {.77647, .607843, .42745,},
        ["death knight"] = {r = .77, g = .12, b = .23},
        deathknight = {r = .77, g = .12, b = .23},
        ["demon hunter"] = {r = 0.64, g = 0.19, b = 0.79},
        demonhunter = {r = 0.64, g = 0.19, b = 0.79},
        evoker = {r = 0.20, g = 0.58, b = 0.50},
        monk = {r = 0.00, g = 1.00, b= 0.60},
    },

    TMBTierHexColors = {
        S = "02F3FF",
        [1] = "02F3FF",
        A = "20FF00",
        [2] = "20FF00",
        B = "F7FF00",
        [3] = "F7FF00",
        C = "F80F80",
        [4] = "F80F80",
        D = "F00000",
        [5] = "F00000",
        F = "FF0078",
        [6] = "FF0078",
    },

    LootCouncil = {
        minimumAppVersion = "8.1.3", -- Votes from older versions are ignored
    },

    --[[
        COMM
    ]]
    Comm = {
        channel = "GargulComm2",
        minimumAppVersion = "8.1.0",

        ---@class CommActions
        Actions = {
            -- 1, 15 and 16 were awardItem/editAwardedItem/deleteAwardedItem, now merged
            -- into broadcastAwardMutations below. Leave unused, don't reassign.
            broadcastLootPriorities = 2,
            broadcastSoftRes = 3,
            broadcastTMBData = 4,
            inspectBags = 5,
            response = 6,
            requestAppVersion = 7,
            requestSoftResData = 8,
            requestTMBData = 9,
            startRollOff = 10,
            stopRollOff = 11,
            broadcastBoostedRollsData = 12,
            requestBoostedRollsData = 13,
            broadcastBoostedRollsMutation = 14,
            startGDKPAuction = 17,
            stopGDKPAuction = 18,
            rescheduleGDKPAuction = 19,
            startGDKPMultiAuction = 20,
            requestGDKPSession = 21,
            broadcastGDKPSession = 22,
            broadcastGDKPMutation = 23,
            broadcastGDKPAuctionQueue = 24,
            checkForUpdate = 25,
            broadcastPlusOnesData = 26,
            requestPlusOnesData = 27,
            broadcastPlusOnesMutation = 28,
            bidOnGDKPMultiAuction = 29,
            announceChangesForGDKPMultiAuction = 30,
            requestRunningGDKPMultiAuctionHash = 31,
            requestRunningGDKPMultiAuctionDetails = 32,
            broadcastEquippedGear = 33,
            shareEquippedGear = 34,
            broadcastAwardMutations = 35,
            requestRollOffBoostedRanges = 36,
            broadcastLootCouncilVotes = 37,
            gmlActivate = 38,
            gmlOptInRequest = 39,
            gmlPassReport = 40,
            gmlHeartbeat = 41,
            gmlStateChange = 42,
            gmlEnd = 43,
            gmlSyncRequest = 44,
            gmlAssign = 45,
            gmlRollReceived = 46,
            gmlActions = 47,
            shareSoftResURL = 48,
            shareSettings = 49,
            broadcastSoftResSession = 50,
            submitSoftReserves = 51,
            broadcastSoftResChanges = 52,
        },
    },

    --[[
        GARGUL MASTER LOOT (master loot via group loot)
    ]]
    GargulMasterLoot = {
        -- Everyone in the group needs at least this version to take part
        minimumVersion = "8.1.6",

        -- Bump whenever Mode:itemAction or PackMule:isItemPassable changes which items are covered or which action they get
        coverageRulesVersion = 5,

        heartbeatInterval = 15,
        heartbeatTimeout = 45,
        graceSeconds = 30,
        missingPassGraceSeconds = 5,

        -- The master looter has to assign an item this long before its roll ends, players give up a little later
        assignMarginSeconds = 10,
        holdMarginSeconds = 4,

        -- How long we wait for specific players' Gargul to report a roll before someone else gets the item
        playersWaitSeconds = 8,

        -- How long everyone's Gargul gets to report a roll before we assign it by ourselves, less when they all did
        playersSettleSeconds = 3,

        -- Item rules the master looter can have, they're all sent along with every session message that carries actions
        maximumItemRules = 500,

        -- What happens to a covered item, picked per quality by the master looter
        ItemActions = {
            RANDOM = "random", -- Everyone with free bag space Greeds
            SELF = "self", -- Everyone passes, the master looter Needs
            ASSIGN = "assign", -- Everyone waits, the master looter picks who Needs
        },

        -- Roll frames of other add-ons, kept hidden while a roll waits for its assignment
        RollFrames = {
            { prefix = "ElvUI_LootRollFrame", count = 10, },
            { prefix = "pfLootRollFrame", count = 4, },
        },
    },
};
