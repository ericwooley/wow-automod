local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/LLMPrompt.lua"))("AutoMod", namespace)

Test.run("builds a question-first paste-ready profile prompt", function()
    local selectedProfileText = table.concat({
        "AUTOMOD_PROFILE_V1",
        "profile\tgnome-mage-leveling-v1\tGnome Mage Leveling\t6\t1\tSolo leveling\tMAGE\tGnome",
        "end",
    }, "\n")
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
    }, selectedProfileText)

    Test.truthy(string.find(
        prompt,
        "Your first response must ask me",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not output a profile in your first response.",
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
    Test.truthy(string.find(prompt, selectedProfileText, 1, true))

    local arcane = string.find(prompt, "[Arcane]", 1, true)
    local frost = string.find(prompt, "[Frost]", 1, true)
    Test.truthy(arcane and frost and arcane < frost)
end)

Test.finish()
