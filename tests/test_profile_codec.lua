local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/ProfileCodec.lua"))("AutoMod", namespace)

local Codec = namespace.ProfileCodec

local definition = table.concat({
    "AUTOMOD_PROFILE_V2",
    "definition<TAB>1<TAB>0<TAB>Solo questing setup.<TAB>MAGE<TAB>Gnome",
    "note<TAB>Press 1 for Frostbolt.",
    "action<TAB>1<TAB>spell<TAB>Frostbolt<TAB>Main attack<TAB>0",
    "binding<TAB>1<TAB>1",
    "end",
}, "\n")

local function newState()
    return {}, namespace.Profiles.New()
end

Test.run("exports definition text without profile metadata", function()
    local profile = {
        id = "solo-leveling",
        title = "Solo Leveling",
        version = 1,
        autoApply = false,
        description = "Solo questing setup.",
        requirements = { class = "MAGE", race = "Gnome" },
        usageNotes = {},
        variables = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }
    local text = Codec.Export(profile)

    Test.truthy(string.find(text, "AUTOMOD_PROFILE_V2", 1, true))
    Test.falsy(string.find(text, profile.id, 1, true))
    Test.falsy(string.find(text, profile.title, 1, true))
end)

Test.run("uses the UI name when adding a profile", function()
    local database, registry = newState()
    local result = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(result.ok)
    Test.equal(result.profile.title, "Solo Leveling")
    Test.equal(result.profile.id, "solo-leveling")
    Test.equal(database.importedProfiles[1], result.profile)
end)

Test.run("creates unique internal identifiers for matching names", function()
    local database, registry = newState()
    local first = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        registry,
        namespace.Planner
    )
    local second = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        registry,
        namespace.Planner
    )

    Test.equal(first.profile.id, "solo-leveling")
    Test.equal(second.profile.id, "solo-leveling-2")
end)

Test.run("requires a name outside the pasted definition", function()
    local database, registry = newState()
    local result = Codec.Import(
        "  ",
        definition,
        database,
        registry,
        namespace.Planner
    )

    Test.falsy(result.ok)
    Test.equal(result.error, "Enter a profile name.")
end)

Test.run("updates the selected profile without changing its identifier", function()
    local database, registry = newState()
    local added = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        registry,
        namespace.Planner
    )
    database.activeProfileID = added.profile.id
    local changed = definition:gsub(
        "Solo questing setup%.",
        "Dungeon setup."
    )
    local result = Codec.Replace(
        added.profile.id,
        "Dungeon Build",
        changed,
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(result.ok)
    Test.equal(result.profile.id, added.profile.id)
    Test.equal(result.profile.title, "Dungeon Build")
    Test.equal(result.profile.version, 2)
    Test.equal(database.activeProfileTitle, "Dungeon Build")
end)

Test.run("renames a profile without changing its definition", function()
    local database, registry = newState()
    local added = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        registry,
        namespace.Planner
    )
    local before = Codec.Export(added.profile)
    local result = Codec.Rename(
        added.profile.id,
        "Fast Leveling",
        database,
        registry
    )

    Test.truthy(result.ok)
    Test.equal(result.profile.title, "Fast Leveling")
    Test.equal(Codec.Export(result.profile), before)
end)

Test.run("loads saved profiles without shipped profiles", function()
    local database, sourceRegistry = newState()
    local added = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        sourceRegistry,
        namespace.Planner
    )
    Test.truthy(added.ok)
    local freshRegistry = namespace.Profiles.New()
    local loaded = Codec.LoadImported(
        database,
        freshRegistry,
        namespace.Planner
    )

    Test.truthy(loaded.ok)
    Test.equal(#freshRegistry:All(), 1)
    Test.equal(freshRegistry:All()[1].title, "Solo Leveling")
end)

Test.run("rejects old profile text", function()
    local database, registry = newState()
    local result = Codec.Import(
        "Old Format",
        "AUTOMOD_PROFILE_V1\nend",
        database,
        registry,
        namespace.Planner
    )

    Test.falsy(result.ok)
    Test.truthy(string.find(result.error, "AUTOMOD_PROFILE_V2", 1, true))
end)

Test.finish()
