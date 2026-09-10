local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/ProfileCodec.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/LLMPrompt.lua"))("AutoMod", namespace)

local context = {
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
    },
    skills = {},
    talents = {},
    actions = {},
}

local selectedProfile = {
    id = "solo-leveling",
    title = "Solo Leveling",
    version = 1,
    autoApply = false,
    description = "Solo questing setup.",
    requirements = { class = "MAGE", race = "Gnome" },
    usageNotes = { "Press 1 for Frostbolt." },
    variables = {},
    macros = {},
    actions = {},
    bindings = {},
    cvars = {},
}

Test.run("builds a direct prompt for a clear profile request", function()
    local selectedText = namespace.ProfileCodec.Export(selectedProfile)
    local prompt = namespace.LLMPrompt.Build(
        context,
        selectedText,
        selectedProfile,
        "create"
    )

    Test.truthy(string.find(
        prompt,
        "If I give a clear create or update request, create or update the profile and return the complete raw profile.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Create a new profile.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "AUTOMOD_PROFILE_V2",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "definition<TAB>version<TAB>auto-apply<TAB>description<TAB>class-token<TAB>race",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not put a name or identifier in this definition.",
        1,
        true
    ))
    Test.falsy(string.find(prompt, selectedProfile.id, 1, true))
end)

Test.run("includes valid definition-only example text", function()
    local prompt = namespace.LLMPrompt.Build(
        context,
        namespace.ProfileCodec.Export(selectedProfile),
        selectedProfile,
        "replace"
    )
    local example = string.match(
        prompt,
        "MINIMAL VALID FINAL RESPONSE EXAMPLE.-```text\n(.-)\n```\n\nRequired first line:"
    )
    Test.truthy(example)
    local decoded = namespace.ProfileCodec.Decode(
        example,
        namespace.Planner,
        { id = "example", title = "Example" }
    )
    Test.truthy(decoded.ok, decoded.error)
end)

Test.run("builds a first-profile prompt without shipped profiles", function()
    local prompt = namespace.LLMPrompt.Build(
        context,
        nil,
        nil,
        "create"
    )

    Test.truthy(string.find(
        prompt,
        "There is no existing profile in AutoMod AI Profiles for this character.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "definition<TAB>1<TAB>0<TAB>New profile for Omamagadin.<TAB>MAGE<TAB>Gnome",
        1,
        true
    ))
    Test.falsy(string.find(prompt, "new-mage-profile", 1, true))
end)

Test.run("includes global and character instructions in every prompt", function()
    local prompt = namespace.LLMPrompt.Build(
        context,
        nil,
        nil,
        "create",
        "I use an MMO mouse.\nKeep movement keys unchanged.",
        "Use Q and E for this mage's emergency abilities."
    )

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
        "MY CHARACTER INSTRUCTIONS",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Use Q and E for this mage's emergency abilities.",
        1,
        true
    ))
end)

Test.run("defines structured and free-form note tab records", function()
    local prompt = namespace.LLMPrompt.Build(
        context,
        namespace.ProfileCodec.Export(selectedProfile),
        selectedProfile,
        "replace"
    )

    Test.truthy(string.find(
        prompt,
        "note_tab<TAB>id<TAB>title<TAB>format",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "note_row<TAB>tab-id<TAB>input<TAB>action<TAB>when<TAB>next<TAB>icon",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "note_text<TAB>tab-id<TAB>text",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "note_tab 4, note_text 3, note_row 7",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Split notes into well-organized tabs by purpose, such as core controls, combat flow, defenses, buffs, and caveats.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Always make the first note tab note_tab<TAB>overview<TAB>Overview<TAB>freeform.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "note_text<TAB>overview<TAB>Use the main action for combat.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Keep the Overview text as short as possible. State how the profile is organized and how the player should use it.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not put all notes in one tab when the profile contains distinct topics.",
        1,
        true
    ))
end)

Test.run("defines valid Classic Era binding slots", function()
    local prompt = namespace.LLMPrompt.Build(
        context,
        namespace.ProfileCodec.Export(selectedProfile),
        selectedProfile,
        "replace"
    )

    Test.truthy(string.find(
        prompt,
        "Main Bar 1 uses 1-12, Right Bar uses 25-36, Right Bar 2 uses 37-48, Bottom Right uses 49-60, and Bottom Left uses 61-72.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not create binding records for slots 13-24 or 73-120.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "For Warriors, actions in Main Bar slots 1-12 also fill the matching Battle, Defensive, and Berserker Stance buttons.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Use slots 73-84 for Battle Stance, 85-96 for Defensive Stance, or 97-108 for Berserker Stance when a button must differ.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Do not add a binding to a stance slot. Bind the matching Main Bar slot from 1-12.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "If the user keeps an extra bar unmanaged, do not place or bind profile actions on that bar.",
        1,
        true
    ))
end)

Test.run("updates a selected profile without a forced interview", function()
    local prompt = namespace.LLMPrompt.Build(
        context,
        namespace.ProfileCodec.Export(selectedProfile),
        selectedProfile,
        "replace"
    )

    Test.truthy(string.find(
        prompt,
        "For an update, preserve everything that I did not ask to change.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "If I ask for guidance, help me one decision at a time and make recommendations in plain language.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Ask one short question only when essential information is missing, my request is ambiguous, or two instructions conflict.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Use FINAL RESPONSE RULES only after you have enough information and are returning the finished profile.",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "What do you want this profile to help you do?",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "Ask once whether I have any additional preferences for action bars, macro positions, or key bindings.",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "Show the complete final plan and request approval only once.",
        1,
        true
    ))
    Test.truthy(string.find(
        prompt,
        "Treat - and = as normal binding choices.",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "After each answer, briefly update the recommendation",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "Avoid surprising punctuation bindings",
        1,
        true
    ))
    Test.falsy(string.find(
        prompt,
        "Keep actions on main-bar slots 1 through 12",
        1,
        true
    ))
end)

Test.finish()
