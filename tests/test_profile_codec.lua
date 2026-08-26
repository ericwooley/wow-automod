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

Test.run("deletes a saved profile without changing game controls", function()
    local database, registry = newState()
    local leveling = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        registry,
        namespace.Planner
    ).profile
    local dungeons = Codec.Import(
        "Dungeons",
        definition,
        database,
        registry,
        namespace.Planner
    ).profile
    database.activeProfileID = leveling.id
    database.activeProfileTitle = leveling.title
    database.selectedProfileID = leveling.id
    database.lastAppliedPresetID = leveling.id
    database.lastAppliedPresetVersion = leveling.version
    database.currentControlNotes = "Current controls remain in game."
    database.profileVariables = {
        [leveling.id] = { "Tank" },
    }

    local result = Codec.Delete(leveling.id, database, registry)

    Test.truthy(result.ok, result.error)
    Test.equal(result.profile, leveling)
    Test.equal(result.selected, dungeons)
    Test.falsy(registry:Get(leveling.id))
    Test.equal(#database.importedProfiles, 1)
    Test.equal(database.importedProfiles[1], dungeons)
    Test.equal(database.activeProfileID, dungeons.id)
    Test.equal(database.selectedProfileID, dungeons.id)
    Test.falsy(database.lastAppliedPresetID)
    Test.falsy(database.currentControlNotes)
    Test.falsy(database.profileVariables[leveling.id])
    Test.equal(database.autoApplySuppressedPresetID, dungeons.id)
    Test.equal(
        database.autoApplySuppressedPresetVersion,
        dungeons.version
    )
end)

Test.run("deletes the last saved profile", function()
    local database, registry = newState()
    local leveling = Codec.Import(
        "Solo Leveling",
        definition,
        database,
        registry,
        namespace.Planner
    ).profile
    database.activeProfileID = leveling.id
    database.selectedProfileID = leveling.id

    local result = Codec.Delete(leveling.id, database, registry)

    Test.truthy(result.ok, result.error)
    Test.falsy(result.selected)
    Test.falsy(database.activeProfileID)
    Test.falsy(database.selectedProfileID)
    Test.equal(#database.importedProfiles, 0)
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

Test.run("decodes structured and free-form note tabs", function()
    local text = table.concat({
        "AUTOMOD_PROFILE_V2",
        "definition<TAB>1<TAB>0<TAB>Solo questing setup.<TAB>MAGE<TAB>Gnome",
        "note_tab<TAB>quick<TAB>Quick<TAB>structured",
        "note_row<TAB>quick<TAB>1 / MB5<TAB>Frostbolt<TAB>Pull or steady attack<TAB>Keep distance<TAB>Frostbolt",
        "note_tab<TAB>caveats<TAB>Caveats<TAB>freeform",
        "note_text<TAB>caveats<TAB>Keep movement keys unchanged.",
        "end",
    }, "\n")
    local decoded = Codec.Decode(
        text,
        namespace.Planner,
        { id = "solo", title = "Solo" }
    )

    Test.truthy(decoded.ok, decoded.error)
    Test.equal(#decoded.profile.noteTabs, 2)
    Test.equal(decoded.profile.noteTabs[1].id, "quick")
    Test.equal(decoded.profile.noteTabs[1].rows[1].action, "Frostbolt")
    Test.equal(decoded.profile.noteTabs[1].rows[1].icon, "Frostbolt")
    Test.equal(decoded.profile.noteTabs[2].format, "freeform")
    Test.equal(
        decoded.profile.noteTabs[2].text[1],
        "Keep movement keys unchanged."
    )
end)

Test.run("round trips note tabs", function()
    local profile = {
        id = "solo",
        title = "Solo",
        version = 1,
        autoApply = false,
        description = "Solo questing setup.",
        requirements = { class = "MAGE", race = "Gnome" },
        usageNotes = {},
        noteTabs = {
            {
                id = "pull",
                title = "Pull",
                format = "structured",
                rows = {
                    {
                        input = "1",
                        action = "Frostbolt",
                        when = "At range",
                        next = "Wand",
                        icon = 135846,
                    },
                },
            },
            {
                id = "setup",
                title = "Setup",
                format = "freeform",
                text = { "Create food before travel." },
            },
        },
        variables = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }
    local exported = Codec.Export(profile)
    local decoded = Codec.Decode(
        exported,
        namespace.Planner,
        { id = profile.id, title = profile.title }
    )

    Test.truthy(decoded.ok, decoded.error)
    Test.equal(decoded.profile.noteTabs[1].rows[1].icon, "135846")
    Test.equal(decoded.profile.noteTabs[2].text[1], "Create food before travel.")
end)

Test.run("rejects duplicate note tab identifiers", function()
    local text = table.concat({
        "AUTOMOD_PROFILE_V2",
        "definition<TAB>1<TAB>0<TAB>Solo setup.<TAB>MAGE<TAB>Gnome",
        "note_tab<TAB>quick<TAB>Quick<TAB>structured",
        "note_tab<TAB>quick<TAB>Pull<TAB>structured",
        "end",
    }, "\n")
    local decoded = Codec.Decode(
        text,
        namespace.Planner,
        { id = "solo", title = "Solo" }
    )

    Test.falsy(decoded.ok)
    Test.truthy(string.find(decoded.error, "Duplicate note tab", 1, true))
end)

Test.run("requires note tabs before their content", function()
    local text = table.concat({
        "AUTOMOD_PROFILE_V2",
        "definition<TAB>1<TAB>0<TAB>Solo setup.<TAB>MAGE<TAB>Gnome",
        "note_row<TAB>quick<TAB>1<TAB>Frostbolt<TAB>Pull<TAB><TAB>Frostbolt",
        "end",
    }, "\n")
    local decoded = Codec.Decode(
        text,
        namespace.Planner,
        { id = "solo", title = "Solo" }
    )

    Test.falsy(decoded.ok)
    Test.truthy(string.find(decoded.error, "Declare note tab", 1, true))
end)

Test.run("rejects the wrong content for a note tab", function()
    local text = table.concat({
        "AUTOMOD_PROFILE_V2",
        "definition<TAB>1<TAB>0<TAB>Solo setup.<TAB>MAGE<TAB>Gnome",
        "note_tab<TAB>quick<TAB>Quick<TAB>structured",
        "note_text<TAB>quick<TAB>Press 1.",
        "end",
    }, "\n")
    local decoded = Codec.Decode(
        text,
        namespace.Planner,
        { id = "solo", title = "Solo" }
    )

    Test.falsy(decoded.ok)
    Test.truthy(string.find(decoded.error, "structured", 1, true))
end)

Test.run("rejects mixed legacy notes and note tabs", function()
    local text = table.concat({
        "AUTOMOD_PROFILE_V2",
        "definition<TAB>1<TAB>0<TAB>Solo setup.<TAB>MAGE<TAB>Gnome",
        "note<TAB>Press 1.",
        "note_tab<TAB>quick<TAB>Quick<TAB>structured",
        "end",
    }, "\n")
    local decoded = Codec.Decode(
        text,
        namespace.Planner,
        { id = "solo", title = "Solo" }
    )

    Test.falsy(decoded.ok)
    Test.truthy(string.find(decoded.error, "Do not mix", 1, true))
end)

Test.finish()
