local _, AutoMod = ...

AutoMod = AutoMod or {}

local Engine = {}
AutoMod.Engine = Engine

local CATEGORY_SPECS = {
    {
        name = "macros",
        capture = "CaptureMacro",
        apply = "ApplyMacro",
        restore = "RestoreMacro",
    },
    {
        name = "actions",
        capture = "CaptureAction",
        apply = "ApplyAction",
        restore = "RestoreAction",
    },
    {
        name = "bindings",
        capture = "CaptureBinding",
        apply = "ApplyBinding",
        restore = "RestoreBinding",
    },
    {
        name = "cvars",
        capture = "CaptureCVar",
        apply = "ApplyCVar",
        restore = "RestoreCVar",
    },
}

local CATEGORY_BY_NAME = {}
for _, spec in ipairs(CATEGORY_SPECS) do
    CATEGORY_BY_NAME[spec.name] = spec
end

local function history()
    return AutoMod.History
end

local function initializeHistory(database)
    local manager = history()
    if not manager or type(manager.Initialize) ~= "function" then
        return false, "Snapshot history is unavailable."
    end

    manager.Initialize(database)
    return true
end

local function callMethod(api, methodName, ...)
    local method = api[methodName]
    if type(method) ~= "function" then
        return false, "Adapter does not implement " .. methodName .. "."
    end

    local ok, result, err = pcall(method, api, ...)
    if not ok then
        return false, tostring(result)
    end

    if result == false then
        return false, tostring(err or methodName .. " failed.")
    end

    return true, result
end

local function hasBindings(entries)
    for _, entry in ipairs(entries) do
        if entry.category == "bindings" then
            return true
        end
    end

    return false
end

local function restoreEntries(api, entries, retryBindingSave)
    local errors = {}
    local unresolved = {}

    for index = #entries, 1, -1 do
        local entry = entries[index]
        local ok, err = callMethod(
            api,
            entry.restoreMethod,
            entry.before,
            entry.change
        )
        if not ok then
            errors[#errors + 1] = {
                category = entry.category,
                message = err,
            }
            unresolved[entry] = true
        end
    end

    local needsBindingSave = retryBindingSave or hasBindings(entries)
    if needsBindingSave then
        local ok, err = callMethod(api, "SaveBindings")
        if not ok then
            errors[#errors + 1] = {
                category = "bindings",
                message = err,
            }
        else
            needsBindingSave = false
        end
    end

    local unresolvedEntries = {}
    for _, entry in ipairs(entries) do
        if unresolved[entry] then
            unresolvedEntries[#unresolvedEntries + 1] = entry
        end
    end

    return errors, unresolvedEntries, needsBindingSave
end

local function capturedEntry(spec, change, before)
    return {
        category = spec.name,
        change = change,
        before = before,
        applyMethod = spec.apply,
        restoreMethod = spec.restore,
    }
end

local function capturePlanSnapshot(plan, api)
    local snapshot = {
        entries = {},
    }

    for _, spec in ipairs(CATEGORY_SPECS) do
        for _, change in ipairs(plan[spec.name] or {}) do
            local ok, before = callMethod(api, spec.capture, change)
            if not ok then
                return nil, before
            end

            snapshot.entries[#snapshot.entries + 1] =
                capturedEntry(spec, change, before)
        end
    end

    return snapshot
end

local function captureEntrySnapshot(entries, api)
    local snapshot = {
        entries = {},
    }

    for _, entry in ipairs(entries or {}) do
        local spec = CATEGORY_BY_NAME[entry.category]
        if not spec then
            return nil, "Unsupported snapshot category: "
                .. tostring(entry.category)
                .. "."
        end

        local ok, before = callMethod(api, spec.capture, entry.change)
        if not ok then
            return nil, before
        end

        snapshot.entries[#snapshot.entries + 1] =
            capturedEntry(spec, entry.change, before)
    end

    return snapshot
end

local function recoverySnapshot(source, entries, needsBindingSave)
    return {
        entries = entries,
        needsBindingSave = needsBindingSave or nil,
        presetID = source.presetID,
        presetTitle = source.presetTitle,
        presetVersion = source.presetVersion,
        timestamp = source.timestamp,
        name = source.name,
        notes = source.notes,
        preserveAppliedRevision = source.preserveAppliedRevision,
        recoveryOnly = true,
    }
end

local function storeRecovery(
    database,
    source,
    errors,
    entries,
    needsSave,
    preserveAppliedRevision
)
    local snapshot = recoverySnapshot(source, entries, needsSave)
    if preserveAppliedRevision ~= nil then
        snapshot.preserveAppliedRevision = preserveAppliedRevision
    end
    history().SetRecovery(
        database,
        snapshot,
        errors
    )
end

function Engine.Apply(
    presetID,
    plan,
    api,
    database,
    presetVersion,
    presetTitle,
    options
)
    database = database or {}
    options = options or {}
    local initialized, initializationError =
        initializeHistory(database)
    if not initialized then
        return {
            ok = false,
            error = initializationError,
        }
    end

    if api:IsInCombat() then
        return {
            ok = false,
            error = "Cannot apply setup while in combat.",
        }
    end

    if history().GetRecovery(database) then
        return {
            ok = false,
            error = "Finish Undo recovery before applying another setup.",
        }
    end

    if #plan.errors > 0 then
        return {
            ok = false,
            error = "Setup has validation errors.",
        }
    end

    if plan.totalChanges == 0 then
        return {
            ok = false,
            error = "Nothing needs to change.",
        }
    end

    local snapshot, captureError = capturePlanSnapshot(plan, api)
    if not snapshot then
        return {
            ok = false,
            error = "Could not save the current setup: " .. captureError,
        }
    end

    snapshot.presetID = presetID
    snapshot.presetTitle = presetTitle
    snapshot.presetVersion = presetVersion
    snapshot.timestamp = api:GetTimestamp()
    if database.currentControlNotes
        and database.currentControlNotes ~= ""
    then
        snapshot.notes = database.currentControlNotes
    end
    database.pendingSnapshot = snapshot

    local applied = {}
    local failure
    for _, entry in ipairs(snapshot.entries) do
        applied[#applied + 1] = entry
        local ok, err = callMethod(api, entry.applyMethod, entry.change)
        if not ok then
            failure = tostring(
                entry.change.description
                    or "Apply " .. entry.category
            ) .. " failed: " .. tostring(err)
            break
        end
    end

    if not failure and hasBindings(snapshot.entries) then
        local ok, err = callMethod(api, "SaveBindings")
        if not ok then
            failure = err
        end
    end

    if failure then
        local rollbackErrors, unresolved, needsBindingSave =
            restoreEntries(api, applied)
        database.pendingSnapshot = nil
        if #rollbackErrors > 0 then
            storeRecovery(
                database,
                snapshot,
                rollbackErrors,
                unresolved,
                needsBindingSave,
                true
            )
        end

        return {
            ok = false,
            error = failure,
            rolledBack = #rollbackErrors == 0,
            rollbackErrors = rollbackErrors,
        }
    end

    database.pendingSnapshot = nil
    local saved
    if options.retainRestorePoint ~= false then
        saved = history().Add(database, snapshot)
    end
    history().ClearRecovery(database)
    database.lastApply = {
        presetID = presetID,
        timestamp = snapshot.timestamp,
        changeCount = #snapshot.entries,
        snapshotID = saved and saved.id or nil,
    }

    return {
        ok = true,
        appliedCount = #snapshot.entries,
        restorePointCreated = saved ~= nil,
        snapshotID = saved and saved.id or nil,
    }
end

function Engine.RestoreSnapshot(snapshotID, api, database)
    database = database or {}
    local initialized, initializationError =
        initializeHistory(database)
    if not initialized then
        return {
            ok = false,
            error = initializationError,
        }
    end

    if api:IsInCombat() then
        return {
            ok = false,
            error = "Cannot restore a snapshot while in combat.",
        }
    end

    if history().GetRecovery(database) then
        return {
            ok = false,
            error = "Finish recovery before restoring another snapshot.",
        }
    end

    local target = history().Get(database, snapshotID)
    if not target then
        return {
            ok = false,
            error = "That snapshot is no longer available.",
        }
    end

    local displaced, captureError =
        captureEntrySnapshot(target.entries, api)
    if not displaced then
        return {
            ok = false,
            error = "Could not save the current setup: " .. captureError,
        }
    end

    displaced.presetID = database.lastAppliedPresetID
    displaced.presetTitle = database.activeProfileTitle
        or target.presetTitle
    displaced.presetVersion = database.lastAppliedPresetVersion
    displaced.timestamp = api:GetTimestamp()
    displaced.name = "Before restoring " .. tostring(target.name)
    displaced.notes = database.currentControlNotes
        or (
            "Saved automatically before restoring \""
            .. tostring(target.name)
            .. "\". Add practical notes for this control iteration here."
        )
    database.pendingSnapshot = displaced

    local attemptedRollbackEntries = {}
    local failure
    for index, entry in ipairs(target.entries or {}) do
        attemptedRollbackEntries[#attemptedRollbackEntries + 1] =
            displaced.entries[index]
        local ok, err = callMethod(
            api,
            entry.restoreMethod,
            entry.before,
            entry.change
        )
        if not ok then
            failure = err
            break
        end
    end

    if not failure
        and (
            target.needsBindingSave
            or hasBindings(target.entries or {})
        )
    then
        local ok, err = callMethod(api, "SaveBindings")
        if not ok then
            failure = err
        end
    end

    if failure then
        local rollbackErrors, unresolved, needsBindingSave =
            restoreEntries(api, attemptedRollbackEntries)
        database.pendingSnapshot = nil
        if #rollbackErrors > 0 then
            storeRecovery(
                database,
                displaced,
                rollbackErrors,
                unresolved,
                needsBindingSave,
                true
            )
        end

        return {
            ok = false,
            error = failure,
            rolledBack = #rollbackErrors == 0,
            rollbackErrors = rollbackErrors,
        }
    end

    database.pendingSnapshot = nil
    local saved = history().Add(
        database,
        displaced,
        displaced.name,
        displaced.notes,
        target.id
    )
    database.lastAppliedPresetID = nil
    database.lastAppliedPresetVersion = nil
    database.currentControlNotes = target.notes
    database.lastUndo = {
        presetID = target.presetID,
        timestamp = displaced.timestamp,
        snapshotID = target.id,
    }

    return {
        ok = true,
        presetID = target.presetID,
        presetVersion = target.presetVersion,
        restoredCount = #(target.entries or {})
            + (target.needsBindingSave and 1 or 0),
        snapshotID = target.id,
        savedSnapshotID = saved.id,
    }
end

function Engine.Recover(api, database)
    database = database or {}
    local initialized, initializationError =
        initializeHistory(database)
    if not initialized then
        return {
            ok = false,
            error = initializationError,
        }
    end

    if api:IsInCombat() then
        return {
            ok = false,
            error = "Cannot finish recovery while in combat.",
        }
    end

    local snapshot = history().GetRecovery(database)
    if not snapshot then
        return {
            ok = false,
            error = "There is no recovery to finish.",
        }
    end

    local errors, unresolved, needsBindingSave = restoreEntries(
        api,
        snapshot.entries or {},
        snapshot.needsBindingSave
    )
    if #errors > 0 then
        storeRecovery(
            database,
            snapshot,
            errors,
            unresolved,
            needsBindingSave
        )
        return {
            ok = false,
            error = "Some previous settings could not be restored.",
            restoreErrors = errors,
        }
    end

    history().ClearRecovery(database)
    if not snapshot.preserveAppliedRevision then
        database.lastAppliedPresetID = nil
        database.lastAppliedPresetVersion = nil
    end
    database.lastUndo = {
        presetID = snapshot.presetID,
        timestamp = api:GetTimestamp(),
        recovery = true,
    }

    return {
        ok = true,
        presetID = snapshot.presetID,
        presetVersion = snapshot.presetVersion,
        restoredCount = #(snapshot.entries or {})
            + (snapshot.needsBindingSave and 1 or 0),
        recovery = true,
    }
end

function Engine.Undo(api, database)
    database = database or {}
    local initialized, initializationError =
        initializeHistory(database)
    if not initialized then
        return {
            ok = false,
            error = initializationError,
        }
    end

    if history().GetRecovery(database) then
        return Engine.Recover(api, database)
    end

    local snapshot = history().Latest(database)
    if not snapshot then
        return {
            ok = false,
            error = "There is no setup to undo.",
        }
    end

    return Engine.RestoreSnapshot(snapshot.id, api, database)
end
