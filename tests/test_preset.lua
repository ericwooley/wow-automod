local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Preset.lua"))("AutoMod", namespace)

Test.run("ships two valid Gnome Mage profiles in display order", function()
    local profiles = namespace.Profiles:All()

    Test.equal(#profiles, 2)
    Test.equal(profiles[1].id, "gnome-mage-leveling-v1")
    Test.equal(profiles[1].title, "Gnome Mage Leveling")
    Test.equal(profiles[2].id, "gnome-mage-dungeons-v1")
    Test.equal(profiles[2].title, "Gnome Mage Dungeons")
    Test.equal(namespace.Profiles:Default(), profiles[1])
    Test.equal(namespace.Preset, profiles[1])
    Test.falsy(profiles[1] == profiles[2])

    for _, profile in ipairs(profiles) do
        local errors = namespace.Planner.ValidatePreset(profile)

        Test.equal(#errors, 0)
        Test.equal(profile.requirements.class, "MAGE")
        Test.equal(profile.requirements.race, "Gnome")
        Test.truthy(profile.autoApply)
        Test.equal(#profile.macros, 6)
        Test.equal(#profile.actions, 11)
        Test.equal(#profile.bindings, 15)
    end
end)

Test.run("keeps the current level 10 setup as the leveling profile", function()
    Test.equal(namespace.Preset.version, 6)
end)

Test.run("does not manage runtime-owned action bar visibility", function()
    for _, cvar in ipairs(namespace.Preset.cvars or {}) do
        Test.falsy(
            cvar.name == "alwaysShowActionBars",
            "Gnome Mage profile must leave alwaysShowActionBars to the action bar owner"
        )
    end
end)

Test.run("includes practical notes for the current control iteration", function()
    Test.truthy(type(namespace.Preset.usageNotes) == "table")
    Test.truthy(#namespace.Preset.usageNotes > 0)
    for _, note in ipairs(namespace.Preset.usageNotes) do
        Test.truthy(type(note) == "string")
        Test.truthy(note ~= "")
    end
end)

Test.run("uses the requested level 10 mouse and keyboard control scheme", function()
    local actionBySlot = {}
    for _, action in ipairs(namespace.Preset.actions) do
        actionBySlot[action.slot] = action
    end

    local slotByKey = {}
    for _, binding in ipairs(namespace.Preset.bindings) do
        slotByKey[binding.key] = binding.slot
    end

    Test.equal(actionBySlot[1].name, "Frostbolt")
    Test.equal(actionBySlot[2].name, "FireBlast")
    Test.equal(actionBySlot[3].name, "Fireball")
    Test.equal(actionBySlot[5].name, "PolyMouse")
    Test.equal(actionBySlot[6].name, "Escape")
    Test.equal(actionBySlot[11].name, "FrostNova")

    Test.equal(slotByKey.BUTTON4, 2)
    Test.equal(slotByKey.BUTTON5, 1)
    Test.equal(slotByKey["SHIFT-BUTTON4"], 11)
    Test.equal(slotByKey["SHIFT-BUTTON5"], 6)
    Test.equal(slotByKey.R, 5)
    Test.equal(slotByKey["3"], 3)
end)

Test.run("documents the practical mouse polymorph fireball and frost nova flow", function()
    local notes = table.concat(namespace.Preset.usageNotes, "\n")

    Test.truthy(string.find(notes, "Mouse Button 4", 1, true))
    Test.truthy(string.find(notes, "Mouse Button 5", 1, true))
    Test.truthy(string.find(notes, "Shift+Mouse Button 4", 1, true))
    Test.truthy(string.find(notes, "Shift+Mouse Button 5", 1, true))
    Test.truthy(string.find(notes, "R", 1, true))
    Test.truthy(string.find(notes, "Polymorph", 1, true))
    Test.truthy(string.find(notes, "Fireball", 1, true))
    Test.truthy(string.find(notes, "Frost Nova", 1, true))
end)

Test.run("gives the dungeon profile practical group-play guidance", function()
    local profile = namespace.Profiles:Get("gnome-mage-dungeons-v1")
    local notes = table.concat(profile.usageNotes, "\n")

    Test.truthy(string.find(notes, "tank", 1, true))
    Test.truthy(string.find(notes, "threat", 1, true))
    Test.truthy(string.find(notes, "Polymorph", 1, true))
    Test.truthy(string.find(notes, "avoid breaking", 1, true))
    Test.truthy(string.find(notes, "Mouse Button 4", 1, true))
    Test.truthy(string.find(notes, "Mouse Button 5", 1, true))
    Test.truthy(string.find(notes, "R", 1, true))
end)

Test.finish()
