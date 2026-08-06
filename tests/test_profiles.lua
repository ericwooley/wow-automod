local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)

local function profile(id, title)
    return {
        id = id,
        title = title,
        version = 1,
    }
end

Test.run("registers profiles in display order and resolves the default", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    local dungeons = profile("gnome-mage-dungeons-v1", "Gnome Mage Dungeons")

    Test.truthy(registry:Register(leveling, { default = true }).ok)
    Test.truthy(registry:Register(dungeons).ok)

    local all = registry:All()
    Test.equal(#all, 2)
    Test.equal(all[1], leveling)
    Test.equal(all[2], dungeons)
    Test.equal(registry:Get(leveling.id), leveling)
    Test.equal(registry:Default(), leveling)
end)

Test.run("hides profiles that do not support the current character", function()
    local registry = namespace.Profiles.New()
    local mage = profile(
        "gnome-mage-leveling-v1",
        "Gnome Mage Leveling"
    )
    mage.requirements = {
        class = "MAGE",
        race = "Gnome",
    }
    registry:Register(mage, {
        default = true,
        builtIn = true,
    })

    local database = {
        activeProfileID = mage.id,
        activeProfileTitle = mage.title,
        selectedProfileID = mage.id,
    }
    local state = registry:Initialize(database, {
        class = "PALADIN",
        race = "Human",
    })

    Test.equal(#registry:All(), 0)
    Test.falsy(registry:Default())
    Test.falsy(registry:Active(database))
    Test.falsy(registry:Selected(database))
    Test.falsy(state.active)
    Test.falsy(state.selected)
    Test.falsy(database.activeProfileID)
    Test.falsy(database.activeProfileTitle)
    Test.falsy(database.selectedProfileID)
    Test.equal(registry:Get(mage.id), mage)

    local selected = registry:Select(database, mage.id)
    Test.falsy(selected.ok)

    local visited = 0
    local matched = registry:FindMatching(database, function()
        visited = visited + 1
        return {
            errors = {},
            totalChanges = 0,
        }
    end)
    Test.falsy(matched)
    Test.equal(visited, 0)
end)

Test.run("rejects invalid and duplicate profile registrations", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")

    Test.falsy(registry:Register({ title = "Missing ID", version = 1 }).ok)
    Test.truthy(registry:Register(leveling, { default = true }).ok)
    Test.falsy(
        registry:Register(
            profile("gnome-mage-leveling-v1", "Duplicate Leveling")
        ).ok
    )
    Test.equal(#registry:All(), 1)
end)

Test.run("removes custom profiles but preserves built-in profiles", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    local custom = profile("gnome-mage-pvp-v1", "Gnome Mage PvP")

    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    registry:Register(custom)

    Test.truthy(registry:IsBuiltIn(leveling.id))
    Test.falsy(registry:IsBuiltIn(custom.id))

    local builtInRemoval = registry:Remove(leveling.id)
    Test.falsy(builtInRemoval.ok)
    Test.equal(registry:Get(leveling.id), leveling)

    local customRemoval = registry:Remove(custom.id)
    Test.truthy(customRemoval.ok, customRemoval.error)
    Test.equal(customRemoval.profile, custom)
    Test.falsy(registry:Get(custom.id))
    Test.equal(#registry:All(), 1)
end)

Test.run("hides a built-in profile while retaining its bundled identity", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    local dungeons = profile("gnome-mage-dungeons-v1", "Gnome Mage Dungeons")
    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    registry:Register(dungeons, {
        builtIn = true,
    })

    local removed = registry:RemoveAny(leveling.id)

    Test.truthy(removed.ok, removed.error)
    Test.truthy(removed.builtIn)
    Test.equal(removed.profile, leveling)
    Test.falsy(registry:Get(leveling.id))
    Test.truthy(registry:IsBuiltIn(leveling.id))
    Test.equal(registry:Default(), dungeons)
    Test.equal(#registry:All(), 1)
end)

Test.run("restores a replaced built-in profile to its bundled definition", function()
    local registry = namespace.Profiles.New()
    local bundled = profile(
        "gnome-mage-leveling-v1",
        "Gnome Mage Leveling"
    )
    local replacement = profile(
        bundled.id,
        "My Gnome Mage Leveling"
    )

    registry:Register(bundled, {
        default = true,
        builtIn = true,
    })
    registry:Replace(replacement)

    Test.truthy(registry:IsBuiltIn(bundled.id))
    Test.truthy(registry:IsOverride(bundled.id))
    Test.equal(registry:Get(bundled.id), replacement)

    local restored = registry:RestoreBuiltIn(bundled.id)

    Test.truthy(restored.ok, restored.error)
    Test.equal(restored.profile, bundled)
    Test.equal(restored.previous, replacement)
    Test.equal(registry:Get(bundled.id), bundled)
    Test.falsy(registry:IsOverride(bundled.id))
    Test.equal(registry:Default(), bundled)
end)

Test.run("initializes per-character selection from a legacy applied profile", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    local dungeons = profile("gnome-mage-dungeons-v1", "Gnome Mage Dungeons")
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)

    local database = {
        lastAppliedPresetID = dungeons.id,
    }
    local state = registry:Initialize(database)

    Test.equal(state.active, dungeons)
    Test.equal(state.selected, dungeons)
    Test.equal(database.activeProfileID, dungeons.id)
    Test.equal(database.activeProfileTitle, dungeons.title)
    Test.equal(database.selectedProfileID, dungeons.id)
end)

Test.run("selecting previews a profile without changing the active profile", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    local dungeons = profile("gnome-mage-dungeons-v1", "Gnome Mage Dungeons")
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)

    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = leveling.id,
    }

    local selection = registry:Select(database, dungeons.id)
    Test.truthy(selection.ok)
    Test.equal(selection.profile, dungeons)
    Test.equal(registry:Selected(database), dungeons)
    Test.equal(registry:Active(database), leveling)

    local activation = registry:Activate(database, dungeons.id)
    Test.truthy(activation.ok)
    Test.equal(registry:Selected(database), dungeons)
    Test.equal(registry:Active(database), dungeons)
end)

Test.run("matches the active profile first when profiles share controls", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    local dungeons = profile("gnome-mage-dungeons-v1", "Gnome Mage Dungeons")
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)

    local visited = {}
    local matched = registry:FindMatching({
        activeProfileID = dungeons.id,
        selectedProfileID = leveling.id,
    }, function(candidate)
        visited[#visited + 1] = candidate.id
        return {
            errors = {},
            totalChanges = 0,
        }
    end)

    Test.equal(matched, dungeons)
    Test.equal(visited[1], dungeons.id)
    Test.equal(#visited, 1)
end)

Test.run("reports a custom setup when no registered profile matches", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    local dungeons = profile("gnome-mage-dungeons-v1", "Gnome Mage Dungeons")
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)

    local matched = registry:FindMatching({
        activeProfileID = leveling.id,
    }, function(candidate)
        if candidate.id == leveling.id then
            return {
                errors = {},
                totalChanges = 1,
            }
        end
        return {
            errors = { "not available for this character" },
            totalChanges = 0,
        }
    end)

    Test.falsy(matched)
end)

Test.run("falls back safely when stored profile identifiers are stale", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("gnome-mage-leveling-v1", "Gnome Mage Leveling")
    registry:Register(leveling, { default = true })

    local database = {
        activeProfileID = "removed-profile",
        selectedProfileID = "also-removed",
    }
    local state = registry:Initialize(database)

    Test.equal(state.active, leveling)
    Test.equal(state.selected, leveling)
    Test.equal(database.activeProfileID, leveling.id)
    Test.equal(database.activeProfileTitle, leveling.title)
    Test.equal(database.selectedProfileID, leveling.id)
end)

Test.finish()
