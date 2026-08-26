local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)

local function profile(id, title, class, race)
    return {
        id = id,
        title = title,
        version = 1,
        requirements = {
            class = class,
            race = race,
        },
    }
end

Test.run("starts without profiles", function()
    local registry = namespace.Profiles.New()
    Test.equal(#registry:All(), 0)
    Test.falsy(registry:Default())
end)

Test.run("registers pasted profiles in order", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("leveling", "Leveling")
    local dungeons = profile("dungeons", "Dungeons")

    Test.truthy(registry:Register(leveling).ok)
    Test.truthy(registry:Register(dungeons).ok)
    Test.equal(registry:All()[1], leveling)
    Test.equal(registry:All()[2], dungeons)
    Test.equal(registry:Default(), leveling)
end)

Test.run("rejects duplicate internal identifiers", function()
    local registry = namespace.Profiles.New()
    Test.truthy(registry:Register(profile("leveling", "Leveling")).ok)
    local duplicate = registry:Register(profile("leveling", "Other"))
    Test.falsy(duplicate.ok)
end)

Test.run("shows only profiles for the current character", function()
    local registry = namespace.Profiles.New()
    local mage = profile("mage", "Mage", "MAGE", "Gnome")
    local rogue = profile("rogue", "Rogue", "ROGUE", "Gnome")
    registry:Register(mage)
    registry:Register(rogue)
    registry:SetCharacter({ class = "MAGE", race = "Gnome" })

    Test.equal(#registry:All(), 1)
    Test.equal(registry:All()[1], mage)
end)

Test.run("initializes an empty character safely", function()
    local registry = namespace.Profiles.New()
    local database = {
        activeProfileID = "missing",
        selectedProfileID = "missing",
    }
    local state = registry:Initialize(database, {
        class = "MAGE",
        race = "Gnome",
    })

    Test.falsy(state.active)
    Test.falsy(state.selected)
    Test.falsy(database.activeProfileID)
    Test.falsy(database.selectedProfileID)
end)

Test.run("selects and activates a profile", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("leveling", "Leveling")
    local dungeons = profile("dungeons", "Dungeons")
    registry:Register(leveling)
    registry:Register(dungeons)
    local database = {}
    registry:Initialize(database, {})

    Test.truthy(registry:Select(database, dungeons.id).ok)
    Test.equal(database.selectedProfileID, dungeons.id)
    Test.truthy(registry:Activate(database, dungeons.id).ok)
    Test.equal(database.activeProfileID, dungeons.id)
    Test.equal(database.activeProfileTitle, dungeons.title)
end)

Test.run("updates a profile without changing its place", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("leveling", "Leveling")
    local dungeons = profile("dungeons", "Dungeons")
    registry:Register(leveling)
    registry:Register(dungeons)
    local updated = profile("leveling", "Solo Leveling")
    updated.version = 2

    local result = registry:Replace(updated, leveling.id)
    Test.truthy(result.ok)
    Test.equal(registry:All()[1], updated)
    Test.equal(registry:All()[2], dungeons)
end)

Test.run("removes a profile and selects the next profile", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("leveling", "Leveling")
    local dungeons = profile("dungeons", "Dungeons")
    local farming = profile("farming", "Farming")
    registry:Register(leveling)
    registry:Register(dungeons)
    registry:Register(farming)

    local result = registry:Remove(dungeons.id)

    Test.truthy(result.ok)
    Test.equal(result.profile, dungeons)
    Test.equal(result.selected, farming)
    Test.falsy(registry:Get(dungeons.id))
    Test.equal(registry:All()[1], leveling)
    Test.equal(registry:All()[2], farming)
end)

Test.run("removes the last profile safely", function()
    local registry = namespace.Profiles.New()
    local leveling = profile("leveling", "Leveling")
    registry:Register(leveling)

    local result = registry:Remove(leveling.id)

    Test.truthy(result.ok)
    Test.falsy(result.selected)
    Test.falsy(registry:Default())
    Test.equal(#registry:All(), 0)
end)

Test.finish()
