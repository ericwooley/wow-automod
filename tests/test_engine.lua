local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/History.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Engine.lua"))("AutoMod", namespace)

local Engine = namespace.Engine

local function copy(value)
    if type(value) ~= "table" then
        return value
    end

    local result = {}
    for key, child in pairs(value) do
        result[key] = copy(child)
    end
    return result
end

local function fakeAPI()
    local api = {
        inCombat = false,
        calls = {},
        failOn = nil,
        macros = {
            FireBlast = {
                exists = true,
                body = "old body",
            },
        },
        actions = {
            [3] = { kind = "spell", id = 133 },
        },
        bindings = {
            ["3"] = "ACTIONBUTTON9",
        },
        cvars = {
            alwaysShowActionBars = "0",
        },
    }

    local function record(self, name)
        table.insert(self.calls, name)
        if self.failOn == name then
            return false, "forced " .. name .. " failure"
        end
        return true
    end

    function api:IsInCombat()
        return self.inCombat
    end

    function api:GetTimestamp()
        return 12345
    end

    function api:CaptureMacro(change)
        return copy(self.macros[change.name] or { exists = false })
    end

    function api:CaptureAction(change)
        return copy(self.actions[change.slot] or { kind = nil })
    end

    function api:CaptureBinding(change)
        return self.bindings[change.key] or ""
    end

    function api:CaptureCVar(change)
        return self.cvars[change.name]
    end

    function api:ApplyMacro(change)
        local ok, err = record(self, "apply:macro")
        if not ok then
            return false, err
        end
        self.macros[change.name] = copy(change.after)
        return true
    end

    function api:ApplyAction(change)
        local ok, err = record(self, "apply:action")
        if not ok then
            return false, err
        end
        self.actions[change.slot] = copy(change.after)
        return true
    end

    function api:ApplyBinding(change)
        local ok, err = record(self, "apply:binding")
        if not ok then
            return false, err
        end
        self.bindings[change.key] = change.after
        return true
    end

    function api:ApplyCVar(change)
        local ok, err = record(self, "apply:cvar")
        if not ok then
            return false, err
        end
        self.cvars[change.name] = change.after
        return true
    end

    function api:RestoreMacro(before, change)
        local ok, err = record(self, "restore:macro")
        if not ok then
            return false, err
        end
        self.macros[change.name] = copy(before)
        return true
    end

    function api:RestoreAction(before, change)
        local ok, err = record(self, "restore:action")
        if not ok then
            return false, err
        end
        self.actions[change.slot] = copy(before)
        return true
    end

    function api:RestoreBinding(before, change)
        local ok, err = record(self, "restore:binding")
        if not ok then
            return false, err
        end
        self.bindings[change.key] = before
        return true
    end

    function api:RestoreCVar(before, change)
        local ok, err = record(self, "restore:cvar")
        if not ok then
            return false, err
        end
        self.cvars[change.name] = before
        return true
    end

    function api:SaveBindings()
        return record(self, "save:bindings")
    end

    return api
end

local function plan()
    return {
        errors = {},
        totalChanges = 4,
        macros = {
            {
                name = "FireBlast",
                after = { exists = true, body = "new body" },
            },
        },
        actions = {
            {
                slot = 3,
                after = { kind = "macro", name = "FireBlast" },
            },
        },
        bindings = {
            {
                key = "3",
                after = "ACTIONBUTTON3",
            },
        },
        cvars = {
            {
                name = "alwaysShowActionBars",
                after = "1",
            },
        },
    }
end

Test.run("applies all categories and stores an undo snapshot", function()
    local api = fakeAPI()
    local database = {
        currentControlNotes = "Use the previous control setup this way.",
    }

    local result = Engine.Apply(
        "mage-level-8-v1",
        plan(),
        api,
        database,
        2
    )

    Test.truthy(result.ok)
    Test.equal(result.appliedCount, 4)
    Test.equal(api.macros.FireBlast.body, "new body")
    Test.equal(api.actions[3].kind, "macro")
    Test.equal(api.bindings["3"], "ACTIONBUTTON3")
    Test.equal(api.cvars.alwaysShowActionBars, "1")
    Test.equal(#database.snapshots, 1)
    Test.equal(database.snapshots[1].presetVersion, 2)
    Test.equal(
        database.snapshots[1].notes,
        "Use the previous control setup this way."
    )
    Test.equal(database.snapshots[1].id, result.snapshotID)
    Test.equal(database.lastApply.presetID, "mage-level-8-v1")
    Test.equal(database.lastApply.timestamp, 12345)
    Test.equal(api.calls[#api.calls], "save:bindings")
end)

Test.run("discards the rollback snapshot after a known profile switch", function()
    local api = fakeAPI()
    local database = {}

    local result = Engine.Apply(
        "gnome-mage-dungeons-v1",
        plan(),
        api,
        database,
        1,
        "Gnome Mage Dungeons",
        {
            retainRestorePoint = false,
        }
    )

    Test.truthy(result.ok)
    Test.equal(result.appliedCount, 4)
    Test.falsy(result.restorePointCreated)
    Test.falsy(result.snapshotID)
    Test.equal(#database.snapshots, 0)
    Test.falsy(database.pendingSnapshot)
    Test.falsy(database.lastApply.snapshotID)
    Test.equal(api.macros.FireBlast.body, "new body")
end)

Test.run("still rolls back a failed known profile switch", function()
    local api = fakeAPI()
    api.failOn = "apply:action"
    local database = {}

    local result = Engine.Apply(
        "gnome-mage-dungeons-v1",
        plan(),
        api,
        database,
        1,
        "Gnome Mage Dungeons",
        {
            retainRestorePoint = false,
        }
    )

    Test.falsy(result.ok)
    Test.truthy(result.rolledBack)
    Test.equal(api.macros.FireBlast.body, "old body")
    Test.equal(api.actions[3].kind, "spell")
    Test.equal(#database.snapshots, 0)
    Test.falsy(database.pendingSnapshot)
end)

Test.run("undo identifies the restored profile revision", function()
    local api = fakeAPI()
    local database = {}
    Test.truthy(
        Engine.Apply(
            "mage-level-8-v1",
            plan(),
            api,
            database,
            7
        ).ok
    )

    local result = Engine.Undo(api, database)

    Test.truthy(result.ok)
    Test.equal(result.presetID, "mage-level-8-v1")
    Test.equal(result.presetVersion, 7)
end)

Test.run("legacy undo still identifies the restored profile", function()
    local api = fakeAPI()
    local database = {
        lastAppliedPresetID = "mage-level-8-v1",
        lastAppliedPresetVersion = 2,
        lastSnapshot = {
            entries = {},
            presetID = "mage-level-8-v1",
            timestamp = 100,
        },
    }

    local result = Engine.Undo(api, database)

    Test.truthy(result.ok)
    Test.equal(result.presetID, "mage-level-8-v1")
    Test.falsy(result.presetVersion)
end)

Test.run("rolls back a partial apply", function()
    local api = fakeAPI()
    api.failOn = "apply:action"
    local database = {}

    local result = Engine.Apply("mage-level-8-v1", plan(), api, database)

    Test.falsy(result.ok)
    Test.truthy(result.rolledBack)
    Test.equal(api.macros.FireBlast.body, "old body")
    Test.equal(api.actions[3].kind, "spell")
    Test.falsy(database.lastSnapshot)
end)

Test.run("rolls back the failing entry when it mutates before failing", function()
    local api = fakeAPI()
    function api:ApplyAction(change)
        table.insert(self.calls, "apply:action")
        self.actions[change.slot] = copy(change.after)
        return false, "action verification failed after mutation"
    end
    local database = {}

    local result = Engine.Apply("mage-level-8-v1", plan(), api, database)

    Test.falsy(result.ok)
    Test.truthy(result.rolledBack)
    Test.equal(api.macros.FireBlast.body, "old body")
    Test.equal(api.actions[3].kind, "spell")
    Test.falsy(database.lastSnapshot)
end)

Test.run("failed rollback retains only unresolved attempted entries", function()
    local api = fakeAPI()
    api.failOn = "apply:action"
    local shouldFailMacroRestore = true
    local restoreMacro = api.RestoreMacro
    function api:RestoreMacro(before, change)
        if shouldFailMacroRestore then
            table.insert(self.calls, "restore:macro")
            return false, "forced restore:macro failure"
        end

        return restoreMacro(self, before, change)
    end
    local database = {}

    local result = Engine.Apply("mage-level-8-v1", plan(), api, database)

    Test.falsy(result.ok)
    Test.equal(#result.rollbackErrors, 1)
    Test.equal(result.rollbackErrors[1].category, "macros")
    Test.equal(#database.recoverySnapshot.entries, 1)
    Test.equal(database.recoverySnapshot.entries[1].category, "macros")
    Test.truthy(database.recoverySnapshot.recoveryOnly)
    Test.equal(database.recoveryErrors[1].category, "macros")

    api.failOn = nil
    shouldFailMacroRestore = false
    api.cvars.alwaysShowActionBars = "player change"

    local undoResult = Engine.Undo(api, database)

    Test.truthy(undoResult.ok)
    Test.equal(api.cvars.alwaysShowActionBars, "player change")
    Test.falsy(database.recoveryErrors)
end)

Test.run("does nothing in combat", function()
    local api = fakeAPI()
    api.inCombat = true
    local database = {}

    local result = Engine.Apply("mage-level-8-v1", plan(), api, database)

    Test.falsy(result.ok)
    Test.equal(result.error, "Cannot apply setup while in combat.")
    Test.equal(#api.calls, 0)
end)

Test.run("does not apply over an incomplete recovery snapshot", function()
    local api = fakeAPI()
    local database = {
        lastSnapshot = {
            recoveryOnly = true,
            entries = {},
        },
    }

    local result = Engine.Apply("mage-level-8-v1", plan(), api, database)

    Test.falsy(result.ok)
    Test.equal(
        result.error,
        "Finish Undo recovery before applying another setup."
    )
    Test.equal(#api.calls, 0)
end)

Test.run("undo restores every affected category", function()
    local api = fakeAPI()
    local database = {
        lastAppliedPresetID = "mage-level-8-v1",
        lastAppliedPresetVersion = 1,
    }

    local applyResult = Engine.Apply(
        "mage-level-8-v1",
        plan(),
        api,
        database
    )
    Test.truthy(applyResult.ok)

    local undoResult = Engine.Undo(api, database)

    Test.truthy(undoResult.ok)
    Test.equal(api.macros.FireBlast.body, "old body")
    Test.equal(api.actions[3].kind, "spell")
    Test.equal(api.bindings["3"], "ACTIONBUTTON9")
    Test.equal(api.cvars.alwaysShowActionBars, "0")
    Test.falsy(database.lastSnapshot)
    Test.falsy(database.lastAppliedPresetID)
    Test.falsy(database.lastAppliedPresetVersion)
end)

Test.run("undo retains the snapshot when restoration fails", function()
    local api = fakeAPI()
    local database = {}
    Test.truthy(
        Engine.Apply("mage-level-8-v1", plan(), api, database).ok
    )
    api.failOn = "restore:action"

    local result = Engine.Undo(api, database)

    Test.falsy(result.ok)
    Test.truthy(database.recoverySnapshot)
end)

Test.run("failed undo retains only entries still needing recovery", function()
    local api = fakeAPI()
    local database = {
        lastAppliedPresetID = "mage-level-8-v1",
        lastAppliedPresetVersion = 3,
    }
    Test.truthy(
        Engine.Apply("mage-level-8-v1", plan(), api, database).ok
    )
    api.failOn = "restore:action"

    local firstUndo = Engine.Undo(api, database)

    Test.falsy(firstUndo.ok)
    Test.equal(#database.recoverySnapshot.entries, 1)
    Test.equal(database.recoverySnapshot.entries[1].category, "actions")
    Test.truthy(database.recoverySnapshot.recoveryOnly)
    Test.equal(database.recoveryErrors[1].category, "actions")

    api.failOn = nil
    api.cvars.alwaysShowActionBars = "player change"

    local secondUndo = Engine.Undo(api, database)

    Test.truthy(secondUndo.ok)
    Test.equal(api.cvars.alwaysShowActionBars, "player change")
    Test.falsy(database.recoveryErrors)
    Test.equal(database.lastAppliedPresetID, "mage-level-8-v1")
    Test.equal(database.lastAppliedPresetVersion, 3)
end)

Test.run("save-only binding recovery does not replay restored bindings", function()
    local api = fakeAPI()
    local database = {}
    Test.truthy(
        Engine.Apply("mage-level-8-v1", plan(), api, database).ok
    )
    api.failOn = "save:bindings"

    local firstUndo = Engine.Undo(api, database)

    Test.falsy(firstUndo.ok)
    Test.equal(#database.recoverySnapshot.entries, 0)
    Test.truthy(database.recoverySnapshot.needsBindingSave)

    api.bindings["3"] = "PLAYER_CHANGED"
    api.failOn = nil
    api.calls = {}

    local secondUndo = Engine.Undo(api, database)

    Test.truthy(secondUndo.ok)
    Test.equal(api.bindings["3"], "PLAYER_CHANGED")
    Test.equal(#api.calls, 1)
    Test.equal(api.calls[1], "save:bindings")
    Test.falsy(database.recoverySnapshot)
end)

Test.run("apply rollback retries only binding persistence", function()
    local api = fakeAPI()
    api.failOn = "save:bindings"
    local database = {}

    local applyResult = Engine.Apply(
        "mage-level-8-v1",
        plan(),
        api,
        database
    )

    Test.falsy(applyResult.ok)
    Test.equal(#database.recoverySnapshot.entries, 0)
    Test.truthy(database.recoverySnapshot.needsBindingSave)

    api.bindings["3"] = "PLAYER_CHANGED"
    api.failOn = nil
    api.calls = {}

    local undoResult = Engine.Undo(api, database)

    Test.truthy(undoResult.ok)
    Test.equal(api.bindings["3"], "PLAYER_CHANGED")
    Test.equal(#api.calls, 1)
    Test.equal(api.calls[1], "save:bindings")
end)

Test.run("restores a selected snapshot and saves the displaced setup", function()
    local api = fakeAPI()
    local database = {}
    local applyResult = Engine.Apply(
        "mage-level-8-v1",
        plan(),
        api,
        database,
        3,
        "Gnome Mage Leveling"
    )
    Test.truthy(applyResult.ok)
    local targetID = applyResult.snapshotID

    database.lastAppliedPresetID = "gnome-mage-dungeons-v1"
    database.lastAppliedPresetVersion = 1
    database.activeProfileTitle = "Gnome Mage Dungeons"
    api.macros.FireBlast.body = "player iteration"
    api.actions[3] = { kind = "spell", id = 116 }
    api.bindings["3"] = "PLAYER_CHANGED"
    api.cvars.alwaysShowActionBars = "player change"

    local result = Engine.RestoreSnapshot(targetID, api, database)

    Test.truthy(result.ok)
    Test.equal(api.macros.FireBlast.body, "old body")
    Test.equal(api.actions[3].kind, "spell")
    Test.equal(api.actions[3].id, 133)
    Test.equal(api.bindings["3"], "ACTIONBUTTON9")
    Test.equal(api.cvars.alwaysShowActionBars, "0")
    Test.equal(#database.snapshots, 2)
    Test.equal(
        database.snapshots[1].name,
        "Before restoring Before Gnome Mage Leveling v3"
    )
    Test.equal(
        database.snapshots[1].presetID,
        "gnome-mage-dungeons-v1"
    )
    Test.equal(
        database.snapshots[1].presetTitle,
        "Gnome Mage Dungeons"
    )
    Test.equal(database.snapshots[1].presetVersion, 1)
    Test.equal(database.snapshots[1].entries[1].before.body, "player iteration")
    Test.equal(database.snapshots[2].id, targetID)
    Test.equal(result.savedSnapshotID, database.snapshots[1].id)
end)

Test.run("does not mutate when the selected snapshot is missing", function()
    local api = fakeAPI()
    local database = {}

    local result = Engine.RestoreSnapshot(999, api, database)

    Test.falsy(result.ok)
    Test.equal(result.error, "That snapshot is no longer available.")
    Test.equal(#api.calls, 0)
end)

Test.run("rolls back a failed selected restore transaction", function()
    local api = fakeAPI()
    local database = {}
    local applyResult = Engine.Apply(
        "mage-level-8-v1",
        plan(),
        api,
        database,
        3,
        "Gnome Mage Leveling"
    )
    Test.truthy(applyResult.ok)

    local failedOnce = false
    local restoreAction = api.RestoreAction
    function api:RestoreAction(before, change)
        if not failedOnce then
            failedOnce = true
            return false, "forced selected restore failure"
        end
        return restoreAction(self, before, change)
    end

    local result = Engine.RestoreSnapshot(
        applyResult.snapshotID,
        api,
        database
    )

    Test.falsy(result.ok)
    Test.truthy(result.rolledBack)
    Test.equal(api.macros.FireBlast.body, "new body")
    Test.equal(api.actions[3].kind, "macro")
    Test.equal(#database.snapshots, 1)
    Test.falsy(database.recoverySnapshot)
end)

Test.finish()
