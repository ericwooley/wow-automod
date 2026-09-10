local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)

local Planner = namespace.Planner

local function validPreset()
    return {
        id = "mage-level-8-v1",
        title = "Level 8 Mage",
        version = 1,
        requirements = {
            class = "MAGE",
            race = "Gnome",
        },
        macros = {
            {
                name = "FireBlast",
                icon = 134400,
                body = "#showtooltip Fire Blast\n/stopcasting\n/cast Fire Blast",
                perCharacter = true,
            },
        },
        actions = {
            { slot = 1, kind = "spell", name = "Frostbolt" },
            { slot = 3, kind = "macro", name = "FireBlast" },
            {
                slot = 10,
                kind = "spell",
                name = "Conjure Food",
                optional = true,
            },
        },
        bindings = {
            { slot = 1, key = "1" },
            { slot = 3, key = "3" },
        },
        cvars = {
            { name = "alwaysShowActionBars", value = "1" },
        },
    }
end

local function currentState()
    return {
        macros = {
            FireBlast = {
                exists = true,
                icon = 134400,
                body = "#showtooltip Fire Blast\n/cast Fire Blast",
                perCharacter = true,
            },
        },
        actions = {
            [1] = {
                kind = "spell",
                id = 116,
                name = "Frostbolt",
                restorable = true,
            },
            [3] = {
                kind = nil,
                restorable = true,
            },
            [10] = {
                kind = nil,
                restorable = true,
            },
        },
        bindings = {
            ["1"] = "ACTIONBUTTON1",
            ["3"] = "",
        },
        cvars = {
            alwaysShowActionBars = "0",
        },
        spells = {
            Frostbolt = 116,
        },
        player = {
            class = "MAGE",
            race = "Gnome",
        },
    }
end

Test.run("validates a supported preset", function()
    local errors = Planner.ValidatePreset(validPreset())
    Test.equal(#errors, 0)
end)

Test.run("maps Classic Era action slots to native binding commands", function()
    Test.equal(Planner.BindingCommand(1), "ACTIONBUTTON1")
    Test.equal(Planner.BindingCommand(12), "ACTIONBUTTON12")
    Test.equal(Planner.BindingCommand(13), nil)
    Test.equal(Planner.BindingCommand(25), "MULTIACTIONBAR3BUTTON1")
    Test.equal(Planner.BindingCommand(36), "MULTIACTIONBAR3BUTTON12")
    Test.equal(Planner.BindingCommand(37), "MULTIACTIONBAR4BUTTON1")
    Test.equal(Planner.BindingCommand(48), "MULTIACTIONBAR4BUTTON12")
    Test.equal(Planner.BindingCommand(49), "MULTIACTIONBAR2BUTTON1")
    Test.equal(Planner.BindingCommand(60), "MULTIACTIONBAR2BUTTON12")
    Test.equal(Planner.BindingCommand(61), "MULTIACTIONBAR1BUTTON1")
    Test.equal(Planner.BindingCommand(72), "MULTIACTIONBAR1BUTTON12")
    Test.equal(Planner.BindingCommand(73), nil)
end)

Test.run("validates bindings from the reported Classic Era bars", function()
    local preset = validPreset()
    table.insert(preset.actions, {
        slot = 25,
        kind = "spell",
        name = "Counterspell",
    })
    table.insert(preset.actions, {
        slot = 26,
        kind = "spell",
        name = "Blink",
    })
    table.insert(preset.actions, {
        slot = 49,
        kind = "spell",
        name = "Arcane Explosion",
    })
    table.insert(preset.actions, {
        slot = 50,
        kind = "spell",
        name = "Blizzard",
    })
    table.insert(preset.bindings, { slot = 25, key = "Q" })
    table.insert(preset.bindings, { slot = 26, key = "E" })
    table.insert(preset.bindings, { slot = 49, key = "SHIFT-4" })
    table.insert(preset.bindings, { slot = 50, key = "SHIFT-5" })

    local errors = Planner.ValidatePreset(preset)

    Test.equal(#errors, 0)
end)

Test.run("rejects a binding without a native Classic Era command", function()
    local preset = validPreset()
    table.insert(preset.actions, {
        slot = 73,
        kind = "spell",
        name = "Arcane Explosion",
    })
    table.insert(preset.bindings, { slot = 73, key = "SHIFT-4" })

    local errors = Planner.ValidatePreset(preset)

    Test.contains(
        errors,
        "Action slot 73 does not have a supported WoW binding command."
    )
end)

Test.run("rejects a non-boolean auto apply setting", function()
    local preset = validPreset()
    preset.autoApply = "yes"

    local errors = Planner.ValidatePreset(preset)

    Test.contains(errors, "Preset autoApply must be true or false.")
end)

Test.run("rejects duplicate names, slots, keys, and unsafe cvars", function()
    local preset = validPreset()
    table.insert(preset.macros, {
        name = "FireBlast",
        icon = 134400,
        body = "/cast Fire Blast",
        perCharacter = true,
    })
    table.insert(preset.actions, {
        slot = 1,
        kind = "spell",
        name = "Fireball",
    })
    table.insert(preset.bindings, { slot = 4, key = "1" })
    table.insert(preset.cvars, { name = "dangerousSetting", value = "1" })

    local errors = Planner.ValidatePreset(preset)

    Test.contains(errors, 'Duplicate macro name "FireBlast".')
    Test.contains(errors, "Duplicate action slot 1.")
    Test.contains(errors, 'Duplicate binding key "1".')
    Test.contains(errors, 'CVar "dangerousSetting" is not supported.')
end)

Test.run("rejects invalid macro names and bodies", function()
    local preset = validPreset()
    preset.macros[1].name = "ThisMacroNameIsTooLong"
    preset.macros[1].body = string.rep("x", 256)

    local errors = Planner.ValidatePreset(preset)

    Test.contains(errors, "Macro names must be 1 to 16 characters.")
    Test.contains(errors, 'Macro "ThisMacroNameIsTooLong" exceeds 255 characters.')
end)

Test.run("plans only differences and skips unavailable optional spells", function()
    local plan = Planner.BuildPlan(validPreset(), currentState())

    Test.equal(#plan.errors, 0)
    Test.equal(#plan.macros, 1)
    Test.equal(#plan.actions, 1)
    Test.equal(plan.actions[1].slot, 3)
    Test.equal(#plan.bindings, 1)
    Test.equal(#plan.cvars, 1)
    Test.equal(plan.totalChanges, 4)
    Test.equal(#plan.skipped, 1)
    Test.equal(plan.skipped[1].name, "Conjure Food")
end)

Test.run("requires non-optional spells to be known", function()
    local preset = validPreset()
    preset.actions[3].optional = false

    local plan = Planner.BuildPlan(preset, currentState())

    Test.contains(
        plan.errors,
        'Required spell "Conjure Food" is not known.'
    )
end)

Test.run("refuses a preset for a different character", function()
    local state = currentState()
    state.player.class = "PALADIN"
    state.player.race = "Human"

    local plan = Planner.BuildPlan(validPreset(), state)

    Test.contains(
        plan.errors,
        "This setup requires a MAGE character."
    )
    Test.contains(
        plan.errors,
        "This setup requires a Gnome character."
    )
end)

Test.run("refuses to overwrite an action that cannot be restored", function()
    local state = currentState()
    state.actions[3] = {
        kind = "flyout",
        id = 42,
        restorable = false,
    }

    local plan = Planner.BuildPlan(validPreset(), state)

    Test.contains(
        plan.errors,
        "Action slot 3 contains an unsupported action and cannot be safely changed."
    )
end)

Test.run("refuses an existing macro whose scope is unknown", function()
    local state = currentState()
    state.macros.FireBlast.perCharacter = nil

    local plan = Planner.BuildPlan(validPreset(), state)

    Test.contains(
        plan.errors,
        'Macro "FireBlast" scope could not be determined safely.'
    )
end)

Test.run("refuses an account macro for a character macro preset", function()
    local state = currentState()
    state.macros.FireBlast.perCharacter = false

    local plan = Planner.BuildPlan(validPreset(), state)

    Test.contains(
        plan.errors,
        'Macro "FireBlast" already exists in a different macro scope.'
    )
end)

Test.run("returns an empty plan when state already matches", function()
    local preset = validPreset()
    local state = currentState()
    state.macros.FireBlast.body = preset.macros[1].body
    state.actions[3] = {
        kind = "macro",
        name = "FireBlast",
        restorable = true,
    }
    state.bindings["3"] = "ACTIONBUTTON3"
    state.cvars.alwaysShowActionBars = "1"

    local plan = Planner.BuildPlan(preset, state)

    Test.equal(#plan.errors, 0)
    Test.equal(plan.totalChanges, 0)
end)

Test.run("keeps warrior main controls on every stance page", function()
    local preset = validPreset()
    preset.requirements.class = "WARRIOR"
    preset.actions = {
        { slot = 1, kind = "spell", name = "Frostbolt" },
    }
    preset.bindings = {
        { slot = 1, key = "1" },
    }
    preset.cvars = {}

    local state = currentState()
    state.player.class = "WARRIOR"
    state.actions = {
        [1] = {
            kind = "spell",
            id = 116,
            name = "Frostbolt",
            restorable = true,
        },
        [73] = { kind = nil, restorable = true },
        [85] = { kind = nil, restorable = true },
        [97] = { kind = nil, restorable = true },
    }

    local plan = Planner.BuildPlan(preset, state)

    Test.equal(#plan.errors, 0)
    Test.equal(#plan.actions, 3)
    Test.equal(plan.actions[1].slot, 73)
    Test.equal(plan.actions[2].slot, 85)
    Test.equal(plan.actions[3].slot, 97)
end)

Test.run("keeps an explicit warrior stance action", function()
    local preset = validPreset()
    preset.requirements.class = "WARRIOR"
    preset.actions = {
        { slot = 1, kind = "spell", name = "Frostbolt" },
        { slot = 73, kind = "spell", name = "Fireball" },
    }
    preset.bindings = {
        { slot = 1, key = "1" },
    }
    preset.cvars = {}

    local state = currentState()
    state.player.class = "WARRIOR"
    state.spells.Fireball = 133
    state.actions = {}

    local plan = Planner.BuildPlan(preset, state)
    local slots = {}
    for _, change in ipairs(plan.actions) do
        slots[change.slot] = change.after.name
    end

    Test.equal(#plan.errors, 0)
    Test.equal(#plan.actions, 4)
    Test.equal(slots[1], "Frostbolt")
    Test.equal(slots[73], "Fireball")
    Test.equal(slots[85], "Frostbolt")
    Test.equal(slots[97], "Frostbolt")
end)

Test.run("resolves multiple profile values in every macro", function()
    local preset = validPreset()
    preset.variables = {
        { name = "tank", label = "Tank name", kind = "player" },
        { name = "healer", label = "Healer name", kind = "player" },
    }
    preset.macros = {
        {
            name = "GroupHelp",
            icon = 134400,
            body = "/assist {{tank}}\n/cast [@{{healer}}] Mend Pet",
            perCharacter = true,
        },
    }
    preset.actions = {}
    preset.bindings = {}

    local result = Planner.ResolveVariables(preset, {
        tank = "Bigbear",
        healer = "Kindheart-Realm",
    })

    Test.truthy(result.ok, result.error)
    Test.equal(
        result.profile.macros[1].body,
        "/assist Bigbear\n/cast [@Kindheart-Realm] Mend Pet"
    )
    Test.equal(preset.macros[1].body, "/assist {{tank}}\n/cast [@{{healer}}] Mend Pet")
end)

Test.run("rejects missing unsafe and undeclared profile values", function()
    local preset = validPreset()
    preset.variables = {
        { name = "tank", label = "Tank name", kind = "player" },
    }
    preset.macros[1].body = "/assist {{tank}}\n/target {{unknown}}"

    local validationErrors = Planner.ValidatePreset(preset)
    Test.contains(
        validationErrors,
        'Macro "FireBlast" references unknown value "unknown".'
    )

    local missing = Planner.ResolveVariables(preset, {})
    Test.falsy(missing.ok)
    Test.contains(missing.errors, 'Tank name is required.')

    local unsafe = Planner.ResolveVariables(preset, {
        tank = "Tank\n/run bad",
    })
    Test.falsy(unsafe.ok)
    Test.contains(unsafe.errors, 'Tank name has invalid characters.')
end)

Test.finish()
