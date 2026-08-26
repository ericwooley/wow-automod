local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/CharacterExport.lua"))("AutoMod", namespace)

local context = {
    capturedAt = 1787662800,
    capturedAtText = "2026-08-25 09:00:00",
    gameHour = 10,
    gameMinute = 5,
    client = {
        name = "World of Warcraft Classic Era",
        version = "1.15.9",
        build = "68940",
        interfaceVersion = 11509,
    },
    name = "Omamagadin",
    realm = "Whitemane",
    level = 10,
    raceName = "Gnome",
    raceToken = "Gnome",
    className = "Mage",
    classToken = "MAGE",
    faction = "Alliance",
    progress = {
        xp = 4000,
        xpMax = 8000,
        restedXP = 2000,
        restStateName = "Rested",
        money = 123456,
        guildName = "Moon Guard",
        guildRank = "Member",
    },
    location = {
        zone = "Elwynn Forest",
        area = "Elwynn Forest",
        subzone = "Goldshire",
        minimapZone = "Goldshire",
        bindLocation = "Ironforge",
        mapID = 1429,
        x = 0.421,
        y = 0.652,
        pvpType = "friendly",
    },
    flightPaths = {
        { name = "Stormwind, Elwynn" },
        { name = "Ironforge, Dun Morogh" },
    },
    status = {
        health = 500,
        healthMax = 600,
        power = 800,
        powerMax = 1000,
        powerToken = "MANA",
        armor = 150,
        attackPower = 25,
        rangedAttackPower = 0,
        meleeCrit = 4.5,
        resting = true,
        stats = {
            {
                name = "Intellect",
                base = 40,
                effective = 45,
                positive = 5,
                negative = 0,
            },
        },
    },
    equipment = {
        {
            slot = "Main Hand",
            id = 1234,
            name = "Training Staff",
            quality = 2,
            itemLevel = 12,
            durability = 20,
            durabilityMax = 25,
        },
        { slot = "Off Hand" },
    },
    inventory = {
        {
            id = 0,
            name = "Backpack",
            capacity = 16,
            freeSlots = 14,
            items = {
                {
                    slot = 1,
                    id = 6948,
                    name = "Hearthstone",
                    count = 1,
                    quality = 1,
                },
                {
                    slot = 2,
                    id = 117,
                    name = "Tough Jerky",
                    count = 5,
                    quality = 1,
                },
            },
        },
    },
    bankInventory = {
        capturedAtText = "2026-08-25 08:56:40",
        bags = {
            {
                id = -1,
                name = "Bank",
                capacity = 24,
                freeSlots = 23,
                items = {
                    {
                        slot = 1,
                        id = 1710,
                        name = "Greater Healing Potion",
                        count = 3,
                        quality = 1,
                    },
                },
            },
        },
    },
    quests = {
        {
            id = 62,
            section = "Elwynn Forest",
            title = "The Fargodeep Mine",
            level = 7,
            complete = false,
            objectives = {
                {
                    text = "Explore the Fargodeep Mine",
                    finished = false,
                },
            },
        },
    },
    abilities = {
        {
            section = "Frost",
            name = "Frostbolt",
            rank = "Rank 2",
            spellID = 205,
        },
        {
            section = "Arcane",
            name = "Arcane Intellect",
            rank = "Rank 1",
            spellID = 1459,
        },
    },
    talents = {
        {
            tree = "Frost",
            name = "Improved Frostbolt",
            rank = 2,
            maxRank = 5,
        },
    },
    skills = {
        {
            category = "Professions",
            name = "Tailoring",
            rank = 42,
            maxRank = 75,
            modifier = 3,
        },
    },
    professionRecipes = {
        {
            name = "Tailoring",
            rank = 42,
            maxRank = 75,
            recipes = {
                {
                    name = "Brown Linen Robe",
                    recipeID = 7623,
                },
                {
                    name = "Linen Bag",
                    recipeID = 3755,
                },
            },
        },
    },
    actionBars = {
        {
            name = "Main Bar",
            actions = {
                {
                    slot = 1,
                    button = 1,
                    kind = "spell",
                    name = "Frostbolt",
                    id = 205,
                    keys = { "1", "BUTTON5" },
                },
            },
        },
    },
    reputations = {
        {
            section = "Alliance",
            name = "Stormwind",
            standing = "Friendly",
            value = 3500,
            minimum = 3000,
            maximum = 9000,
            watched = true,
        },
    },
    auras = {
        buffs = {
            {
                name = "Arcane Intellect",
                spellID = 1459,
            },
        },
        debuffs = {},
    },
    bindings = {
        {
            category = "Action Bar",
            command = "ACTIONBUTTON1",
            keys = { "1", "BUTTON5" },
        },
    },
    macros = {
        {
            name = "TargetHelp",
            perCharacter = true,
            body = "/target player\n/say Ready",
        },
    },
}

Test.run("builds a standalone character snapshot", function()
    local text = namespace.CharacterExport.Build(context)

    Test.truthy(string.find(
        text,
        "Use this snapshot as the full character context",
        1,
        true
    ))
    Test.truthy(string.find(text, "CURRENT LOCATION", 1, true))
    Test.truthy(string.find(text, "Goldshire", 1, true))
    Test.truthy(string.find(text, "Map position: 42.1, 65.2", 1, true))
    Test.truthy(string.find(text, "KNOWN FLIGHT PATHS", 1, true))
    Test.truthy(string.find(text, "- Ironforge, Dun Morogh", 1, true))
    Test.truthy(string.find(text, "- Stormwind, Elwynn", 1, true))
    Test.truthy(string.find(text, "EQUIPMENT", 1, true))
    Test.truthy(string.find(text, "Training Staff", 1, true))
    Test.truthy(string.find(text, "INVENTORY", 1, true))
    Test.truthy(string.find(text, "Tough Jerky", 1, true))
    Test.truthy(string.find(text, "BANK INVENTORY", 1, true))
    Test.truthy(string.find(text, "Last read: 2026-08-25 08:56:40", 1, true))
    Test.truthy(string.find(text, "Greater Healing Potion", 1, true))
    Test.truthy(string.find(text, "QUEST LOG", 1, true))
    Test.truthy(string.find(text, "The Fargodeep Mine", 1, true))
    Test.truthy(string.find(text, "KNOWN SPELLBOOK ABILITIES", 1, true))
    Test.truthy(string.find(text, "Improved Frostbolt: 2/5", 1, true))
    Test.truthy(string.find(text, "Tailoring: 42/75", 1, true))
    Test.truthy(string.find(text, "KNOWN PROFESSION RECIPES", 1, true))
    Test.truthy(string.find(text, "[Tailoring: 42/75]", 1, true))
    Test.truthy(string.find(text, "Linen Bag (recipe ID 3755)", 1, true))
    Test.truthy(string.find(text, "Stormwind: Friendly", 1, true))
    Test.truthy(string.find(text, "ACTIONBUTTON1: 1, BUTTON5", 1, true))
    Test.truthy(string.find(text, "/target player", 1, true))
end)

Test.run("sorts grouped character data without changing the input", function()
    local firstAbility = context.abilities[1]
    local text = namespace.CharacterExport.Build(context)
    local arcanePosition = string.find(text, "[Arcane]", 1, true)
    local frostPosition = string.find(text, "[Frost]", 1, true)

    Test.truthy(arcanePosition < frostPosition)
    Test.equal(context.abilities[1], firstAbility)
end)

Test.run("shortens a snapshot at the copy limit", function()
    local previousLimit = namespace.CharacterExport.MAX_TEXT_LENGTH
    namespace.CharacterExport.MAX_TEXT_LENGTH = 700

    local text = namespace.CharacterExport.Build(context)

    namespace.CharacterExport.MAX_TEXT_LENGTH = previousLimit
    Test.truthy(#text <= 700)
    Test.truthy(string.find(text, "EXPORT NOTICE", 1, true))
    Test.truthy(string.find(text, "shortened this snapshot", 1, true))
end)

Test.run("requires captured character data", function()
    local ok, message = pcall(namespace.CharacterExport.Build, nil)

    Test.falsy(ok)
    Test.truthy(string.find(message, "Character data is required", 1, true))
end)

Test.finish()
