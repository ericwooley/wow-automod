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
    if #(profile.noteTabs or {}) > 0 then
        for _, tab in ipairs(profile.noteTabs) do
            notes[#notes + 1] = tostring(tab.title or "Notes")
            if tab.format == "structured" then
                for _, noteRow in ipairs(tab.rows or {}) do
                    local fields = {
                        tostring(noteRow.input or "")
                            .. ": "
                            .. tostring(noteRow.action or ""),
                    }
                    if tostring(noteRow.when or "") ~= "" then
                        fields[#fields + 1] = tostring(noteRow.when)
                    end
                    if tostring(noteRow.next or "") ~= "" then
                        fields[#fields + 1] =
                            "Next: " .. tostring(noteRow.next)
                    end
                    notes[#notes + 1] = table.concat(fields, " | ")
                end
            else
                for _, text in ipairs(tab.text or {}) do
                    notes[#notes + 1] = tostring(text)
                end
            end
        end
    else
        for _, note in ipairs(profile.usageNotes or {}) do
            notes[#notes + 1] = tostring(note)
        end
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

    if database.recoveryState then
        return {
            status = "recovery",
            error = "Repair the previous setup before applying this profile.",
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
        profile.title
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
    return {
        status = "applied",
        appliedCount = result.appliedCount,
        plan = plan,
    }
end
