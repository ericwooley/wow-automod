local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Recovery.lua"))("AutoMod", namespace)
local Recovery = namespace.Recovery

Test.run("initializes recovery-only storage", function()
    local database = {
        snapshots = { { id = 1 } },
        nextSnapshotID = 2,
    }
    Recovery.Initialize(database)

    Test.equal(database.schemaVersion, 3)
    Test.falsy(database.snapshots)
    Test.falsy(database.nextSnapshotID)
    Test.falsy(Recovery.Get(database))
end)

Test.run("stores and clears incomplete repairs", function()
    local database = {}
    local state = { entries = { { category = "actions" } } }
    Recovery.Set(database, state, { "failed" })

    Test.equal(Recovery.Get(database), state)
    Test.truthy(state.recoveryOnly)
    Recovery.Clear(database)
    Test.falsy(Recovery.Get(database))
    Test.falsy(database.recoveryErrors)
end)

Test.run("migrates an interrupted apply into recovery", function()
    local pending = { entries = {} }
    local database = { pendingSnapshot = pending }
    Recovery.Initialize(database)

    Test.equal(Recovery.Get(database), pending)
    Test.truthy(pending.preserveAppliedRevision)
    Test.falsy(database.pendingSnapshot)
end)

Test.finish()
