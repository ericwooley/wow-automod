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

local function captureSnapshot(plan, api)
    local snapshot = {
        entries = {},
    }

    for _, spec in ipairs(CATEGORY_SPECS) do
        for _, change in ipairs(plan[spec.name] or {}) do
            local ok, before = callMethod(api, spec.capture, change)
            if not ok then
                return nil, before
            end

            snapshot.entries[#snapshot.entries + 1] = {
                category = spec.name,
                change = change,
                before = before,
                applyMethod = spec.apply,
                restoreMethod = spec.restore,
            }
        end
    end

    return snapshot
end

function Engine.Apply(presetID, plan, api, database, presetVersion)
    database = database or {}

    if api:IsInCombat() then
        return {
            ok = false,
            error = "Cannot apply setup while in combat.",
        }
    end

    if database.lastSnapshot
        and database.lastSnapshot.recoveryOnly
    then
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

    local snapshot, captureError = captureSnapshot(plan, api)
    if not snapshot then
        return {
            ok = false,
            error = "Could not save the current setup: " .. captureError,
        }
    end

    snapshot.presetID = presetID
    snapshot.presetVersion = presetVersion
    snapshot.timestamp = api:GetTimestamp()
    database.pendingSnapshot = snapshot

    local applied = {}
    local failure
    for _, entry in ipairs(snapshot.entries) do
        applied[#applied + 1] = entry
        local ok, err = callMethod(api, entry.applyMethod, entry.change)
        if not ok then
            failure = err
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
            database.lastSnapshot = {
                entries = unresolved,
                needsBindingSave = needsBindingSave or nil,
                presetID = snapshot.presetID,
                presetVersion = snapshot.presetVersion,
                recoveryOnly = true,
                timestamp = snapshot.timestamp,
            }
            database.recoveryErrors = rollbackErrors
        end

        return {
            ok = false,
            error = failure,
            rolledBack = #rollbackErrors == 0,
            rollbackErrors = rollbackErrors,
        }
    end

    database.pendingSnapshot = nil
    database.lastSnapshot = snapshot
    database.recoveryErrors = nil
    database.lastApply = {
        presetID = presetID,
        timestamp = snapshot.timestamp,
        changeCount = #snapshot.entries,
    }

    return {
        ok = true,
        appliedCount = #snapshot.entries,
    }
end

function Engine.Undo(api, database)
    database = database or {}

    if api:IsInCombat() then
        return {
            ok = false,
            error = "Cannot undo setup while in combat.",
        }
    end

    local snapshot = database.lastSnapshot
    if not snapshot then
        return {
            ok = false,
            error = "There is no setup to undo.",
        }
    end

    local errors, unresolved, needsBindingSave = restoreEntries(
        api,
        snapshot.entries or {},
        snapshot.needsBindingSave
    )
    if #errors > 0 then
        database.lastSnapshot = {
            entries = unresolved,
            needsBindingSave = needsBindingSave or nil,
            presetID = snapshot.presetID,
            presetVersion = snapshot.presetVersion,
            recoveryOnly = true,
            timestamp = snapshot.timestamp,
        }
        database.recoveryErrors = errors
        return {
            ok = false,
            error = "Some previous settings could not be restored.",
            restoreErrors = errors,
        }
    end

    database.lastSnapshot = nil
    database.recoveryErrors = nil
    if database.lastAppliedPresetID == snapshot.presetID then
        database.lastAppliedPresetID = nil
        database.lastAppliedPresetVersion = nil
    end
    database.lastUndo = {
        presetID = snapshot.presetID,
        timestamp = api:GetTimestamp(),
    }

    return {
        ok = true,
        presetID = snapshot.presetID,
        presetVersion = snapshot.presetVersion,
        restoredCount = #(snapshot.entries or {})
            + (snapshot.needsBindingSave and 1 or 0),
    }
end
