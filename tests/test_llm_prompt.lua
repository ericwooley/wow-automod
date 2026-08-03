local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/LLMPrompt.lua"))("AutoMod", namespace)

Test.run("builds a question-first paste-ready profile prompt", function()
    local selectedProfileText = table.concat({
        "AUTOMOD_PROFILE_V1",
        "profile\tgnome-mage-leveling-v1\tGnome Mage Leveling\t6\t1\tSolo leveling\tMAGE\tGnome",
        "end",
    }, "\n")
    local selectedProfile = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
        macros = {
            { name = "FireBlast" },
        },
        actions = {
            {
                slot = 1,
                kind = "spell",
                name = "Frostbolt",
            },
            {
                slot = 2,
                kind = "macro",
                name = "FireBlast",
                label = "Fire Blast",
            },
        },
        bindings = {
            { slot = 1, key = "1" },
            { slot = 1, key = "BUTTON5" },
            { slot = 2, key = "BUTTON4" },
        },
    }
    local prompt = namespace.LLMPrompt.Build({
        name = "Omamagadin",
        realm = "Whitemane",
        level = 10,
        className = "Mage",
        classToken = "MAGE",
        raceName = "Gnome",
        raceToken = "Gnome",
        faction = "Alliance",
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
        skills = {
            {
                category = "Professions",
                name = "Tailoring",
                rank = 42,
                maxRank = 75,
            },
        },
        talents = {
            {
                tree = "Frost",
                name = "Improved Frostbolt",
                rank = 1,
                maxRank = 5,
            },
        },
        actions = {
            {
                slot = 1,
                kind = "spell",
                name = "Frostbolt",
                id = 205,
                keys = { "1", "BUTTON5" },
            },
        },
    }, selectedProfileText, selectedProfile)

    Test.truthy(string.find(
        prompt,
        "ask exactly three numbered questions",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Classic Era has no Arena mode",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "If I answer only some questions",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Never generate profile text until",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "summarize every proposed difference",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Preserve every macro, action, and binding",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not copy a key from CURRENT MAIN ACTION BAR AND KEYS",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not invent punctuation bindings",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Usage notes must be practical",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "PvP follow-up must distinguish Battlegrounds, World PvP, and duels",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Return only the raw AutoMod profile text",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Level: 10",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Character: Omamagadin - Whitemane",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Arcane Intellect (Rank 1; spell ID 1459)",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Tailoring: 42/75",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Improved Frostbolt: 1/5",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Slot 1: spell Frostbolt (ID 205) | keys: 1, BUTTON5",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "macro<TAB>name<TAB>icon-type<TAB>icon-value<TAB>body<TAB>per-character",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "exact five-character token <TAB>",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not use spaces to align fields",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Profile: Gnome Mage Leveling | id: gnome-mage-leveling-v1 | version: 6",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Slot 1: spell Frostbolt | managed keys: 1, BUTTON5",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        selectedProfileText:gsub("\t", "<TAB>"),
        1,
        true
    ))
    Test.falsy(string.find(prompt, "\t", 1, true))

    local arcane = string.find(prompt, "[Arcane]", 1, true)
    local frost = string.find(prompt, "[Frost]", 1, true)
    Test.truthy(arcane and frost and arcane < frost)
end)

Test.finish()
