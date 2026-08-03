local _, AutoMod = ...

AutoMod = AutoMod or {}

local Reconciler = {}
AutoMod.Reconciler = Reconciler

local function sameRevision(database, idField, versionField, profile)
    return database[idField] == profile.id
        and database[versionField] == profile.version
end

local function validationFailure(message)
    return {
        status = "invalid",
        errors = { message },
    }
end

local function joinedUsageNotes(profile)
    local notes = {}
    for _, note in ipairs(profile.usageNotes or {}) do
        notes[#notes + 1] = tostring(note)
    end
    return table.concat(notes, "\n")
end

function Reconciler.MarkAppliedRevision(profile, database)
    database.activeProfileID = profile.id
    database.activeProfileTitle = profile.title
    database.lastAppliedPresetID = profile.id
    database.lastAppliedPresetVersion = profile.version
    database.currentControlNotes = joinedUsageNotes(profile)
    database.autoApplySuppressedPresetID = nil
    database.autoApplySuppressedPresetVersion = nil
end

function Reconciler.SuppressRevision(profile, database)
    database.activeProfileID = profile.id
    database.activeProfileTitle = profile.title
    database.autoApplySuppressedPresetID = profile.id
    database.autoApplySuppressedPresetVersion = profile.version

    if sameRevision(
        database,
        "lastAppliedPresetID",
        "lastAppliedPresetVersion",
        profile
    ) then
        database.lastAppliedPresetID = nil
        database.lastAppliedPresetVersion = nil
    end
end

function Reconciler.SuppressAfterUndo(profile, undoResult, database)
    if not undoResult
        or undoResult.ok ~= true
        or undoResult.presetID ~= profile.id
    then
        return false
    end

    Reconciler.SuppressRevision(profile, database)
    return true
end

function Reconciler.Reconcile(profile, database, dependencies)
    database = database or {}
    dependencies = dependencies or {}

    local planner = dependencies.planner
    local api = dependencies.api
    local engine = dependencies.engine

    if type(planner) ~= "table"
        or type(planner.ValidatePreset) ~= "function"
        or type(planner.BuildPlan) ~= "function"
    then
        return validationFailure("Profile planner is unavailable.")
    end

    local validated, validationErrors = pcall(
        planner.ValidatePreset,
        profile
    )
    if not validated then
        return validationFailure(
            "Profile validation failed: " .. tostring(validationErrors)
        )
    end
    if #validationErrors > 0 then
        return {
            status = "invalid",
            errors = validationErrors,
        }
    end

    if database.recoverySnapshot then
        return {
            status = "recovery",
            error = "Finish Undo recovery before applying this profile.",
        }
    end

    if profile.autoApply ~= true then
        return {
            status = "disabled",
        }
    end

    if sameRevision(
        database,
        "autoApplySuppressedPresetID",
        "autoApplySuppressedPresetVersion",
        profile
    ) then
        return {
            status = "suppressed",
        }
    end

    if sameRevision(
        database,
        "lastAppliedPresetID",
        "lastAppliedPresetVersion",
        profile
    ) then
        return {
            status = "current",
            alreadyApplied = true,
        }
    end

    if type(api) ~= "table" or type(api.IsInCombat) ~= "function" then
        return validationFailure("WoW adapter is unavailable.")
    end
    if api:IsInCombat() then
        return {
            status = "deferred",
        }
    end

    local retainRestorePoint =
        dependencies.retainRestorePoint ~= false
    if dependencies.transitionProfile
        and type(dependencies.profileMatches) == "function"
    then
        local matched, isMatch = pcall(
            dependencies.profileMatches,
            dependencies.transitionProfile
        )
        if matched and isMatch then
            retainRestorePoint = false
        end
    end

    local captured, state = pcall(api.CaptureState, api, profile)
    if not captured then
        return validationFailure(
            "Could not read the current setup: " .. tostring(state)
        )
    end

    local planned, plan = pcall(planner.BuildPlan, profile, state)
    if not planned then
        return validationFailure(
            "Could not plan the profile: " .. tostring(plan)
        )
    end
    if #plan.errors > 0 then
        return {
            status = "invalid",
            errors = plan.errors,
            plan = plan,
        }
    end

    if plan.totalChanges == 0 then
        Reconciler.MarkAppliedRevision(profile, database)
        if not retainRestorePoint then
            database.profileTransitionSource = nil
        end
        return {
            status = "current",
            plan = plan,
        }
    end

    if type(engine) ~= "table" or type(engine.Apply) ~= "function" then
        return validationFailure("Profile engine is unavailable.")
    end

    local applied, result = pcall(
        engine.Apply,
        profile.id,
        plan,
        api,
        database,
        profile.version,
        profile.title,
        {
            retainRestorePoint = retainRestorePoint,
        }
    )
    if not applied then
        return {
            status = "failed",
            error = "Profile apply failed: " .. tostring(result),
        }
    end
    if not result.ok then
        result.status = "failed"
        return result
    end

    Reconciler.MarkAppliedRevision(profile, database)
    if not retainRestorePoint then
        database.profileTransitionSource = nil
    end
    return {
        status = "applied",
        appliedCount = result.appliedCount,
        plan = plan,
    }
end
