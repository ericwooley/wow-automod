local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Reconciler.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/History.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Engine.lua"))("AutoMod", namespace)

local Reconciler = namespace.Reconciler
local Engine = namespace.Engine

local function profile()
    return {
        id = "mage-leveling",
        title = "Mage Leveling",
        version = 2,
        autoApply = true,
        usageNotes = {
            "Use 1 for Frostbolt.",
            "Use Mouse 4 for Polymorph.",
        },
    }
end

local function dependencies()
    local calls = {}
    local plan = {
        errors = {},
        totalChanges = 2,
    }
    local api = {
        inCombat = false,
    }
    function api:IsInCombat()
        calls[#calls + 1] = "combat"
        return self.inCombat
    end
    function api:CaptureState()
        calls[#calls + 1] = "capture"
        return { player = { class = "MAGE" } }
    end

    local planner = {}
    function planner.ValidatePreset()
        calls[#calls + 1] = "validate"
        return {}
    end
    function planner.BuildPlan()
        calls[#calls + 1] = "plan"
        return plan
    end

    local engine = {
        result = {
            ok = true,
            appliedCount = 2,
        },
    }
    function engine.Apply(_, _, _, _, _, _, options)
        calls[#calls + 1] = "apply"
        engine.options = options
        return engine.result
    end

    return {
        api = api,
        planner = planner,
        engine = engine,
        calls = calls,
        plan = plan,
    }
end

Test.run("applies a new profile revision and records it", function()
    local deps = dependencies()
    local database = {}

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "applied")
    Test.equal(result.appliedCount, 2)
    Test.equal(database.lastAppliedPresetID, "mage-leveling")
    Test.equal(database.lastAppliedPresetVersion, 2)
    Test.equal(database.activeProfileID, "mage-leveling")
    Test.equal(database.activeProfileTitle, "Mage Leveling")
    Test.equal(
        database.currentControlNotes,
        "Use 1 for Frostbolt.\nUse Mouse 4 for Polymorph."
    )
    Test.falsy(database.autoApplySuppressedPresetID)
    Test.equal(deps.calls[#deps.calls], "apply")
end)

Test.run("does not reapply a revision that already succeeded", function()
    local deps = dependencies()
    local database = {
        lastAppliedPresetID = "mage-leveling",
        lastAppliedPresetVersion = 2,
    }

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "current")
    Test.equal(#deps.calls, 1)
    Test.equal(deps.calls[1], "validate")
end)

Test.run("honors undo suppression until the profile version changes", function()
    local deps = dependencies()
    local database = {}
    Reconciler.SuppressRevision(profile(), database)
    Test.equal(database.activeProfileID, "mage-leveling")
    Test.equal(database.activeProfileTitle, "Mage Leveling")

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "suppressed")
    Test.equal(#deps.calls, 1)

    local updated = profile()
    updated.version = 3
    result = Reconciler.Reconcile(updated, database, deps)

    Test.equal(result.status, "applied")
    Test.falsy(database.autoApplySuppressedPresetID)
    Test.falsy(database.autoApplySuppressedPresetVersion)
end)

Test.run("legacy same-profile undo suppresses the promoted revision", function()
    local deps = dependencies()
    deps.plan.totalChanges = 0
    local database = {
        lastSnapshot = {
            entries = {},
            presetID = "mage-leveling",
        },
    }

    local initial = Reconciler.Reconcile(profile(), database, deps)
    Test.equal(initial.status, "current")
    Test.equal(database.lastAppliedPresetVersion, 2)

    local suppressed = Reconciler.SuppressAfterUndo(profile(), {
        ok = true,
        presetID = "mage-leveling",
        presetVersion = nil,
    }, database)
    Test.truthy(suppressed)

    local nextLogin = Reconciler.Reconcile(
        profile(),
        database,
        dependencies()
    )
    Test.equal(nextLogin.status, "suppressed")
end)

Test.run("unrelated-profile undo invalidates the current revision", function()
    local deps = dependencies()
    local database = {
        lastAppliedPresetID = "mage-leveling",
        lastAppliedPresetVersion = 2,
        lastSnapshot = {
            entries = {},
            presetID = "older-profile",
            presetVersion = 4,
        },
    }
    local undoResult = Engine.Undo({
        IsInCombat = function()
            return false
        end,
        GetTimestamp = function()
            return 12345
        end,
    }, database)

    Test.truthy(undoResult.ok)
    Test.falsy(
        Reconciler.SuppressAfterUndo(
            profile(),
            undoResult,
            database
        )
    )

    local nextLogin = Reconciler.Reconcile(
        profile(),
        database,
        deps
    )
    Test.equal(nextLogin.status, "applied")
    Test.equal(deps.calls[#deps.calls], "apply")
end)

Test.run("defers without reading state while in combat", function()
    local deps = dependencies()
    deps.api.inCombat = true

    local result = Reconciler.Reconcile(profile(), {}, deps)

    Test.equal(result.status, "deferred")
    Test.equal(#deps.calls, 2)
    Test.equal(deps.calls[2], "combat")
end)

Test.run("does not apply when automatic mode is disabled", function()
    local deps = dependencies()
    local disabled = profile()
    disabled.autoApply = false

    local result = Reconciler.Reconcile(disabled, {}, deps)

    Test.equal(result.status, "disabled")
    Test.equal(#deps.calls, 1)
end)

Test.run("records a matching profile without invoking the engine", function()
    local deps = dependencies()
    deps.plan.totalChanges = 0
    local database = {}

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "current")
    Test.equal(database.lastAppliedPresetVersion, 2)
    Test.equal(database.activeProfileID, "mage-leveling")
    Test.equal(deps.calls[#deps.calls], "plan")
end)

Test.run("does not mutate when profile validation fails", function()
    local deps = dependencies()
    deps.planner.ValidatePreset = function()
        deps.calls[#deps.calls + 1] = "validate"
        return { "bad profile" }
    end
    local database = {}

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "invalid")
    Test.equal(result.errors[1], "bad profile")
    Test.falsy(database.lastAppliedPresetVersion)
    Test.equal(#deps.calls, 1)
end)

Test.run("blocks automatic changes while recovery is incomplete", function()
    local deps = dependencies()
    local database = {
        recoverySnapshot = {
            recoveryOnly = true,
        },
    }

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "recovery")
    Test.equal(#deps.calls, 1)
end)

Test.run("reports a failed apply without marking the revision", function()
    local deps = dependencies()
    deps.engine.result = {
        ok = false,
        error = "forced failure",
        rolledBack = true,
    }
    local database = {}

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "failed")
    Test.equal(result.error, "forced failure")
    Test.truthy(result.rolledBack)
    Test.falsy(database.lastAppliedPresetVersion)
end)

Test.run("discards a persisted known transition after automatic apply", function()
    local deps = dependencies()
    deps.retainRestorePoint = false
    local database = {
        profileTransitionSource = {
            id = "previous-profile-version",
        },
    }

    local result = Reconciler.Reconcile(profile(), database, deps)

    Test.equal(result.status, "applied")
    Test.falsy(deps.engine.options.retainRestorePoint)
    Test.falsy(database.profileTransitionSource)
end)

Test.finish()
