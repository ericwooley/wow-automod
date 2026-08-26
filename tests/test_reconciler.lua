local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Reconciler.lua"))("AutoMod", namespace)
local Reconciler = namespace.Reconciler

local function profile()
    return {
        id = "mage-leveling",
        title = "Mage Leveling",
        version = 2,
        autoApply = true,
        usageNotes = { "Press 1 for Frostbolt." },
    }
end

local function dependencies()
    local calls = {}
    local api = { inCombat = false }
    function api:IsInCombat()
        calls[#calls + 1] = "combat"
        return self.inCombat
    end
    function api:CaptureState()
        calls[#calls + 1] = "capture"
        return {}
    end
    local planner = {}
    function planner.ValidatePreset()
        calls[#calls + 1] = "validate"
        return {}
    end
    function planner.BuildPlan()
        calls[#calls + 1] = "plan"
        return { errors = {}, totalChanges = 2 }
    end
    local engine = {}
    function engine.Apply()
        calls[#calls + 1] = "apply"
        return { ok = true, appliedCount = 2 }
    end
    return {
        api = api,
        planner = planner,
        engine = engine,
        calls = calls,
    }
end

Test.run("applies a new active profile revision", function()
    local deps = dependencies()
    local database = {
        autoApplySuppressedPresetID = "mage-leveling",
        autoApplySuppressedPresetVersion = 1,
    }
    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "applied")
    Test.equal(database.activeProfileID, "mage-leveling")
    Test.equal(database.lastAppliedPresetVersion, 2)
    Test.equal(database.currentControlNotes, "Press 1 for Frostbolt.")
    Test.falsy(database.autoApplySuppressedPresetID)
    Test.falsy(database.autoApplySuppressedPresetVersion)
end)

Test.run("stores note tab content with the applied profile", function()
    local deps = dependencies()
    local candidate = profile()
    candidate.usageNotes = {}
    candidate.noteTabs = {
        {
            title = "Quick",
            format = "structured",
            rows = {
                {
                    input = "1",
                    action = "Frostbolt",
                    when = "At range",
                    next = "Keep distance",
                },
            },
        },
        {
            title = "Caveats",
            format = "freeform",
            text = { "Keep movement keys unchanged." },
        },
    }
    local database = {}

    Reconciler.Reconcile(candidate, database, deps)

    Test.equal(
        database.currentControlNotes,
        "Quick\n1: Frostbolt | At range | Next: Keep distance\n"
            .. "Caveats\nKeep movement keys unchanged."
    )
end)

Test.run("does not apply the same revision twice", function()
    local deps = dependencies()
    local database = {
        lastAppliedPresetID = "mage-leveling",
        lastAppliedPresetVersion = 2,
    }
    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "current")
    Test.falsy(result.plan)
end)

Test.run("does not auto apply a fallback after profile deletion", function()
    local deps = dependencies()
    local database = {
        autoApplySuppressedPresetID = "mage-leveling",
        autoApplySuppressedPresetVersion = 2,
    }
    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "suppressed")
    Test.equal(deps.calls[#deps.calls], "validate")
end)

Test.run("defers all reads during combat", function()
    local deps = dependencies()
    deps.api.inCombat = true
    local result = Reconciler.Reconcile(profile(), {}, deps)

    Test.equal(result.status, "deferred")
    Test.equal(deps.calls[#deps.calls], "combat")
end)

Test.run("does not apply when automatic mode is off", function()
    local deps = dependencies()
    local candidate = profile()
    candidate.autoApply = false
    local result = Reconciler.Reconcile(candidate, {}, deps)

    Test.equal(result.status, "disabled")
end)

Test.run("blocks automatic changes during repair", function()
    local deps = dependencies()
    local result = Reconciler.Reconcile(profile(), {
        recoveryState = { entries = {} },
    }, deps)

    Test.equal(result.status, "recovery")
    Test.truthy(string.find(result.error, "Repair", 1, true))
end)

Test.run("reports validation errors without applying", function()
    local deps = dependencies()
    deps.planner.ValidatePreset = function()
        return { "Bad profile." }
    end
    local result = Reconciler.Reconcile(profile(), {}, deps)

    Test.equal(result.status, "invalid")
    Test.equal(result.errors[1], "Bad profile.")
end)

Test.finish()
