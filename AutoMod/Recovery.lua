local _, AutoMod = ...

AutoMod = AutoMod or {}

local Recovery = {
    SCHEMA_VERSION = 3,
}
AutoMod.Recovery = Recovery

local function recoveryState(state)
    state.entries = state.entries or {}
    state.recoveryOnly = true
    return state
end

function Recovery.Initialize(database)
    database = database or {}

    local state = database.recoveryState
        or database.recoverySnapshot
    if database.pendingRecoveryState then
        state = database.pendingRecoveryState
        state.preserveAppliedRevision = true
        database.recoveryErrors = {
            {
                category = "setup",
                message = "A previous AutoMod AI Profiles operation was interrupted.",
            },
        }
    elseif database.pendingSnapshot then
        state = database.pendingSnapshot
        state.preserveAppliedRevision = true
        database.recoveryErrors = {
            {
                category = "setup",
                message = "A previous AutoMod AI Profiles operation was interrupted.",
            },
        }
    end

    database.recoveryState = state and recoveryState(state) or nil
    database.recoverySnapshot = nil
    database.pendingRecoveryState = nil
    database.pendingSnapshot = nil
    database.snapshots = nil
    database.lastSnapshot = nil
    database.nextSnapshotID = nil
    database.schemaVersion = Recovery.SCHEMA_VERSION
    return database
end

function Recovery.Get(database)
    Recovery.Initialize(database)
    return database.recoveryState
end

function Recovery.Set(database, state, errors)
    Recovery.Initialize(database)
    database.recoveryState = recoveryState(state)
    database.recoveryErrors = errors
    return database.recoveryState
end

function Recovery.Clear(database)
    Recovery.Initialize(database)
    database.recoveryState = nil
    database.recoveryErrors = nil
end
