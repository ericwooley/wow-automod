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

local function recovery()
    return AutoMod.Recovery
end

local function initializeRecovery(database)
    local manager = recovery()
    if not manager or type(manager.Initialize) ~= "function" then
        return false, "Setup repair is unavailable."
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

local function capturePlanState(plan, api)
    local state = {
        entries = {},
    }

    for _, spec in ipairs(CATEGORY_SPECS) do
        for _, change in ipairs(plan[spec.name] or {}) do
            local ok, before = callMethod(api, spec.capture, change)
            if not ok then
                return nil, before
            end

            state.entries[#state.entries + 1] =
                capturedEntry(spec, change, before)
        end
    end

    return state
end

local function recoveryState(source, entries, needsBindingSave)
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
    local state = recoveryState(source, entries, needsSave)
    if preserveAppliedRevision ~= nil then
        state.preserveAppliedRevision = preserveAppliedRevision
    end
    recovery().Set(
        database,
        state,
        errors
    )
end

function Engine.Apply(
    presetID,
    plan,
    api,
    database,
    presetVersion,
    presetTitle
)
    database = database or {}
    local initialized, initializationError =
        initializeRecovery(database)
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

    if recovery().Get(database) then
        return {
            ok = false,
            error = "Repair the previous setup before applying another profile.",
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

    local state, captureError = capturePlanState(plan, api)
    if not state then
        return {
            ok = false,
            error = "Could not save the current setup: " .. captureError,
        }
    end

    state.presetID = presetID
    state.presetTitle = presetTitle
    state.presetVersion = presetVersion
    state.timestamp = api:GetTimestamp()
    if database.currentControlNotes
        and database.currentControlNotes ~= ""
    then
        state.notes = database.currentControlNotes
    end
    database.pendingRecoveryState = state

    local applied = {}
    local failure
    for _, entry in ipairs(state.entries) do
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

    if not failure and hasBindings(state.entries) then
        local ok, err = callMethod(api, "SaveBindings")
        if not ok then
            failure = err
        end
    end

    if failure then
        local rollbackErrors, unresolved, needsBindingSave =
            restoreEntries(api, applied)
        database.pendingRecoveryState = nil
        if #rollbackErrors > 0 then
            storeRecovery(
                database,
                state,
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

    database.pendingRecoveryState = nil
    recovery().Clear(database)
    database.lastApply = {
        presetID = presetID,
        timestamp = state.timestamp,
        changeCount = #state.entries,
    }

    return {
        ok = true,
        appliedCount = #state.entries,
    }
end

function Engine.Recover(api, database)
    database = database or {}
    local initialized, initializationError =
        initializeRecovery(database)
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

    local state = recovery().Get(database)
    if not state then
        return {
            ok = false,
            error = "There is no recovery to finish.",
        }
    end

    local errors, unresolved, needsBindingSave = restoreEntries(
        api,
        state.entries or {},
        state.needsBindingSave
    )
    if #errors > 0 then
        storeRecovery(
            database,
            state,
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

    recovery().Clear(database)
    if not state.preserveAppliedRevision then
        database.lastAppliedPresetID = nil
        database.lastAppliedPresetVersion = nil
    end

    return {
        ok = true,
        presetID = state.presetID,
        presetVersion = state.presetVersion,
        restoredCount = #(state.entries or {})
            + (state.needsBindingSave and 1 or 0),
        recovery = true,
    }
end
