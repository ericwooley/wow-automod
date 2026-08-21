local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/ProfileCodec.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/LLMPrompt.lua"))("AutoMod", namespace)

Test.run("builds an adaptive LLM-guided profile prompt", function()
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
        client = {
            name = "World of Warcraft Classic Era",
            version = "1.15.9",
            build = "68940",
            interfaceVersion = 11509,
        },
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
    }, selectedProfileText, selectedProfile, "create")

    Test.truthy(string.find(
        prompt,
        "Start with a concrete preliminary recommendation",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Then ask one plain-language question",
        1,
        true
    ))
    local recommendation = string.find(
        prompt,
        "Start with a concrete preliminary recommendation",
        1,
        true
    )
    local firstQuestion = string.find(
        prompt,
        "Then ask one plain-language question",
        1,
        true
    )
    Test.truthy(
        recommendation
            and firstQuestion
            and recommendation < firstQuestion
    )
    Test.truthy(string.find(
        prompt,
        "Game client: World of Warcraft Classic Era",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Client build: 1.15.9 (build 68940; interface 11509)",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Treat the detected game client as authoritative",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Create a new profile with a new stable id",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Use a new stable id that does not match the selected profile",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "Ask whether to create a new profile or update the selected profile",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Guide the conversation one decision at a time",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Use your judgment",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not ask me for a change budget",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not ask me to design macros, action slots, or bindings for you",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "recommend a complete setup",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "show me a concise final plan",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "wait for my approval",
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
        "Return only the raw AutoMod profile text",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Return exactly one Markdown fenced code block",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not write any text before or after the fenced code block",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Every field-bearing record line must start with its record name followed immediately by <TAB>",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "profile<TAB> is correct; profilegnome is invalid",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "The final terminator is exactly end with no <TAB> after it",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Count fields including the record name: profile 8, note 2, variable 4, macro 6, action 6, binding 3, cvar 3, end 1",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "variable<TAB>name<TAB>label<TAB>player",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "The literal icon type empty is valid only with a blank icon-value field",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Every control named in the plan or usage notes must bind to a slot containing the stated spell or macro",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Every planned macro control must have a macro record, an action record, and a binding record",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        table.concat({
            "MINIMAL VALID FINAL RESPONSE EXAMPLE",
            "This example shows the exact outer code block and record separators. Replace its profile details with the approved plan.",
            "```text",
            "AUTOMOD_PROFILE_V1",
            "profile<TAB>example-profile-v1<TAB>Example Profile<TAB>1<TAB>0<TAB>Example purpose.<TAB>MAGE<TAB>Gnome",
            "note<TAB>Press 1 for your main action.",
            "variable<TAB>partner<TAB>Party member name<TAB>player",
            "macro<TAB>FollowMate<TAB>empty<TAB><TAB>#showtooltip%0A/follow {{partner}}<TAB>1",
            "end",
            "```",
        }, "\n"),
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "Do not use a Markdown code fence",
        1,
        true
    ))
    local exampleProfile = string.match(
        prompt,
        "MINIMAL VALID FINAL RESPONSE EXAMPLE.-```text\n(.-)\n```\n\nRequired first line:"
    )
    Test.truthy(exampleProfile)
    local decodedExample = namespace.ProfileCodec.Decode(
        exampleProfile,
        namespace.Planner
    )
    Test.truthy(decodedExample.ok, decodedExample.error)
    Test.falsy(string.find(
        prompt,
        "ask exactly three numbered questions",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "ROUND 1",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "Change budget",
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
    local selectedProfileTemplate =
        selectedProfileText:gsub("\t", "<TAB>")
    Test.equal(
        string.sub(prompt, -#selectedProfileTemplate),
        selectedProfileTemplate
    )
    Test.falsy(string.match(prompt, "\n%d+$"))
    Test.falsy(string.find(prompt, "\t", 1, true))

    local arcane = string.find(prompt, "[Arcane]", 1, true)
    local frost = string.find(prompt, "[Frost]", 1, true)
    Test.truthy(arcane and frost and arcane < frost)

    local replacementPrompt = namespace.LLMPrompt.Build({
        name = "Omamagadin",
        level = 10,
        client = {
            name = "World of Warcraft Classic Era",
        },
        className = "Mage",
        classToken = "MAGE",
        raceName = "Gnome",
        raceToken = "Gnome",
    }, selectedProfileText, selectedProfile, "replace")
    Test.truthy(string.find(
        replacementPrompt,
        'Replace the selected profile and keep its id "gnome-mage-leveling-v1"',
        1,
        true
    ))
    Test.truthy(string.find(
        replacementPrompt,
        'Use the selected profile id exactly: "gnome-mage-leveling-v1"',
        1,
        true
    ))
end)

Test.run("builds a first-profile prompt without an existing profile", function()
    local prompt = namespace.LLMPrompt.Build({
        name = "Omapaladin",
        realm = "Old Blanchy",
        level = 12,
        client = {
            name = "World of Warcraft Classic Era",
            version = "1.15.9",
            interfaceVersion = 11509,
        },
        className = "Paladin",
        classToken = "PALADIN",
        raceName = "Human",
        raceToken = "Human",
        abilities = {},
        skills = {},
        talents = {},
        actions = {},
    }, nil, nil, "create")

    Test.truthy(string.find(
        prompt,
        "Create the first profile for this character.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "There is no existing AutoMod profile for this character.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "STARTER PROFILE TEMPLATE",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "profile<TAB>new-paladin-profile-v1<TAB>New Paladin Profile<TAB>1<TAB>0<TAB>New profile for Omapaladin.<TAB>PALADIN<TAB>Human",
        1,
        true
    ))
end)

Test.run("includes saved global instructions in every prompt", function()
    local prompt = namespace.LLMPrompt.Build({
        name = "Omapaladin",
        realm = "Old Blanchy",
        level = 12,
        client = {
            name = "World of Warcraft Classic Era",
        },
        className = "Paladin",
        classToken = "PALADIN",
        raceName = "Human",
        raceToken = "Human",
        abilities = {},
        skills = {},
        talents = {},
        actions = {},
    }, nil, nil, "create", table.concat({
        "I use an MMO mouse.",
        "Keep movement keys unchanged.",
    }, "\n"))

    Test.truthy(string.find(
        prompt,
        "MY GLOBAL INSTRUCTIONS",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "I use an MMO mouse.\nKeep movement keys unchanged.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not ask a question that these instructions already answer.",
        1,
        true
    ))
end)

Test.finish()
