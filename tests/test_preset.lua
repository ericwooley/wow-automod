local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Preset.lua"))("AutoMod", namespace)

Test.run("ships a valid Gnome Mage preset", function()
    local errors = namespace.Planner.ValidatePreset(namespace.Preset)

    Test.equal(#errors, 0)
    Test.equal(namespace.Preset.requirements.class, "MAGE")
    Test.equal(namespace.Preset.requirements.race, "Gnome")
    Test.truthy(namespace.Preset.autoApply)
    Test.equal(namespace.Preset.version, 3)
    Test.equal(#namespace.Preset.macros, 5)
    Test.equal(#namespace.Preset.actions, 10)
    Test.equal(#namespace.Preset.bindings, 10)
    Test.equal(#namespace.Preset.cvars, 0)
end)

Test.finish()
