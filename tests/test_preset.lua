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
end)

Test.run("does not manage runtime-owned action bar visibility", function()
    for _, cvar in ipairs(namespace.Preset.cvars or {}) do
        Test.falsy(
            cvar.name == "alwaysShowActionBars",
            "Gnome Mage profile must leave alwaysShowActionBars to the action bar owner"
        )
    end
end)

Test.finish()
