local _, AutoMod = ...

AutoMod = AutoMod or {}

local History = {
    SCHEMA_VERSION = 2,
    MAX_SNAPSHOTS = 50,
    MAX_NAME_LENGTH = 60,
    MAX_NOTES_LENGTH = 500,
}
AutoMod.History = History

local function trim(value)
    return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function revisionLabel(snapshot)
    local title = trim(snapshot.presetTitle)
    if title == "" then
        title = trim(snapshot.presetID)
    end
    if title == "" then
        title = "AutoMod setup"
    end

    if snapshot.presetVersion ~= nil then
        title = title .. " v" .. tostring(snapshot.presetVersion)
    end

    return title
end

local function defaultName(snapshot)
    return "Before " .. revisionLabel(snapshot)
end

local function defaultNotes(snapshot)
    return "Saved before AutoMod applied "
        .. revisionLabel(snapshot)
        .. ". Add practical notes for this control iteration here."
end

local function nextID(database)
    local id = tonumber(database.nextSnapshotID) or 1
    database.nextSnapshotID = id + 1
    return id
end

local function ensureSnapshot(database, snapshot)
    snapshot.entries = snapshot.entries or {}
    if type(snapshot.id) ~= "number" then
        snapshot.id = nextID(database)
    elseif snapshot.id >= database.nextSnapshotID then
        database.nextSnapshotID = snapshot.id + 1
    end

    snapshot.name = trim(snapshot.name)
    if snapshot.name == "" then
        snapshot.name = defaultName(snapshot)
    end
    if #snapshot.name > History.MAX_NAME_LENGTH then
        snapshot.name = string.sub(snapshot.name, 1, History.MAX_NAME_LENGTH)
    end
    if snapshot.notes == nil then
        snapshot.notes = defaultNotes(snapshot)
    else
        snapshot.notes = tostring(snapshot.notes)
    end
    if #snapshot.notes > History.MAX_NOTES_LENGTH then
        snapshot.notes = string.sub(
            snapshot.notes,
            1,
            History.MAX_NOTES_LENGTH
        )
    end

    return snapshot
end

local function prune(database, preserveSnapshotID)
    while #database.snapshots > History.MAX_SNAPSHOTS do
        local removeIndex = #database.snapshots
        while removeIndex > 0
            and database.snapshots[removeIndex].id == preserveSnapshotID
        do
            removeIndex = removeIndex - 1
        end
        if removeIndex == 0 then
            break
        end
        table.remove(database.snapshots, removeIndex)
    end
end

function History.Initialize(database)
    database = database or {}
    database.snapshots = type(database.snapshots) == "table"
            and database.snapshots
        or {}
    database.nextSnapshotID = tonumber(database.nextSnapshotID) or 1

    for _, saved in ipairs(database.snapshots) do
        ensureSnapshot(database, saved)
    end

    if database.recoverySnapshot then
        database.recoverySnapshot.recoveryOnly = true
        ensureSnapshot(database, database.recoverySnapshot)
    end

    if database.lastSnapshot then
        local legacy = database.lastSnapshot
        database.lastSnapshot = nil
        ensureSnapshot(database, legacy)
        if legacy.recoveryOnly then
            database.recoverySnapshot = legacy
        else
            table.insert(database.snapshots, 1, legacy)
        end
    end

    if database.pendingSnapshot then
        local interrupted = database.pendingSnapshot
        database.pendingSnapshot = nil
        interrupted.recoveryOnly = true
        interrupted.preserveAppliedRevision = true
        ensureSnapshot(database, interrupted)
        database.recoverySnapshot = interrupted
        database.recoveryErrors = {
            {
                category = "setup",
                message = "A previous AutoMod operation was interrupted.",
            },
        }
    end

    prune(database)
    database.schemaVersion = History.SCHEMA_VERSION
    return database
end

function History.Add(
    database,
    snapshot,
    name,
    notes,
    preserveSnapshotID
)
    History.Initialize(database)
    snapshot.recoveryOnly = nil
    if name ~= nil then
        snapshot.name = trim(name)
    end
    if notes ~= nil then
        snapshot.notes = trim(notes)
    end
    ensureSnapshot(database, snapshot)
    table.insert(database.snapshots, 1, snapshot)
    prune(database, preserveSnapshotID)
    return snapshot
end

function History.Get(database, snapshotID)
    History.Initialize(database)
    for _, snapshot in ipairs(database.snapshots) do
        if snapshot.id == snapshotID then
            return snapshot
        end
    end
end

function History.Latest(database)
    History.Initialize(database)
    return database.snapshots[1]
end

function History.GetRecovery(database)
    History.Initialize(database)
    return database.recoverySnapshot
end

function History.SetRecovery(database, snapshot, errors)
    History.Initialize(database)
    snapshot.recoveryOnly = true
    ensureSnapshot(database, snapshot)
    database.recoverySnapshot = snapshot
    database.recoveryErrors = errors
    return snapshot
end

function History.ClearRecovery(database)
    History.Initialize(database)
    database.recoverySnapshot = nil
    database.recoveryErrors = nil
end

function History.Rename(database, snapshotID, name)
    local snapshot = History.Get(database, snapshotID)
    if not snapshot then
        return {
            ok = false,
            error = "That snapshot is no longer available.",
        }
    end

    name = trim(name)
    if name == "" then
        return {
            ok = false,
            error = "Enter a snapshot name.",
        }
    end
    if #name > History.MAX_NAME_LENGTH then
        return {
            ok = false,
            error = "Snapshot names can be at most "
                .. History.MAX_NAME_LENGTH
                .. " characters.",
        }
    end

    snapshot.name = name
    return {
        ok = true,
        snapshot = snapshot,
    }
end

function History.SetNotes(database, snapshotID, notes)
    local snapshot = History.Get(database, snapshotID)
    if not snapshot then
        return {
            ok = false,
            error = "That snapshot is no longer available.",
        }
    end

    notes = trim(notes)
    if #notes > History.MAX_NOTES_LENGTH then
        return {
            ok = false,
            error = "Snapshot notes can be at most "
                .. History.MAX_NOTES_LENGTH
                .. " characters.",
        }
    end

    snapshot.notes = notes
    return {
        ok = true,
        snapshot = snapshot,
    }
end

function History.Delete(database, snapshotID)
    History.Initialize(database)
    local recovery = database.recoverySnapshot
    if recovery and recovery.id == snapshotID then
        return {
            ok = false,
            error = "Finish recovery before removing this snapshot.",
        }
    end

    for index, snapshot in ipairs(database.snapshots) do
        if snapshot.id == snapshotID then
            table.remove(database.snapshots, index)
            return {
                ok = true,
                snapshot = snapshot,
            }
        end
    end

    return {
        ok = false,
        error = "That snapshot is no longer available.",
    }
end
