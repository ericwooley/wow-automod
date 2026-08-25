local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Recovery.lua"))("AutoMod", namespace)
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
        failOn = nil,
        failRestore = nil,
        calls = {},
        macros = { FireBlast = { exists = true, body = "old" } },
        actions = { [3] = { kind = "spell", id = 133 } },
        bindings = { ["3"] = "ACTIONBUTTON9" },
        cvars = { alwaysShowActionBars = "0" },
    }
    local function record(self, name, failureName)
        self.calls[#self.calls + 1] = name
        if self.failOn == name
            or (failureName and self.failRestore == failureName)
        then
            return false, "forced failure"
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
        if not ok then return false, err end
        self.macros[change.name] = copy(change.after)
        return true
    end
    function api:ApplyAction(change)
        local ok, err = record(self, "apply:action")
        if not ok then return false, err end
        self.actions[change.slot] = copy(change.after)
        return true
    end
    function api:ApplyBinding(change)
        local ok, err = record(self, "apply:binding")
        if not ok then return false, err end
        self.bindings[change.key] = change.after
        return true
    end
    function api:ApplyCVar(change)
        local ok, err = record(self, "apply:cvar")
        if not ok then return false, err end
        self.cvars[change.name] = change.after
        return true
    end
    function api:RestoreMacro(before, change)
        local ok, err = record(self, "restore:macro", "macro")
        if not ok then return false, err end
        self.macros[change.name] = copy(before)
        return true
    end
    function api:RestoreAction(before, change)
        local ok, err = record(self, "restore:action", "action")
        if not ok then return false, err end
        self.actions[change.slot] = copy(before)
        return true
    end
    function api:RestoreBinding(before, change)
        local ok, err = record(self, "restore:binding", "binding")
        if not ok then return false, err end
        self.bindings[change.key] = before
        return true
    end
    function api:RestoreCVar(before, change)
        local ok, err = record(self, "restore:cvar", "cvar")
        if not ok then return false, err end
        self.cvars[change.name] = before
        return true
    end
    function api:SaveBindings()
        return record(self, "save:bindings", "save")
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
                description = "Update FireBlast",
                after = { exists = true, body = "new" },
            },
        },
        actions = {
            {
                slot = 3,
                description = "Place Frostbolt",
                after = { kind = "spell", id = 205 },
            },
        },
        bindings = {
            {
                key = "3",
                description = "Bind 3",
                after = "ACTIONBUTTON3",
            },
        },
        cvars = {
            {
                name = "alwaysShowActionBars",
                description = "Show bars",
                after = "1",
            },
        },
    }
end

Test.run("applies all categories without saving visible history", function()
    local api = fakeAPI()
    local database = {}
    local result = Engine.Apply(
        "mage",
        plan(),
        api,
        database,
        2,
        "Mage"
    )

    Test.truthy(result.ok, result.error)
    Test.equal(result.appliedCount, 4)
    Test.falsy(database.recoveryState)
    Test.falsy(database.snapshots)
    Test.equal(database.lastApply.changeCount, 4)
end)

Test.run("rolls back changes after an apply failure", function()
    local api = fakeAPI()
    api.failOn = "apply:cvar"
    local result = Engine.Apply("mage", plan(), api, {}, 2, "Mage")

    Test.falsy(result.ok)
    Test.truthy(result.rolledBack)
    Test.equal(api.macros.FireBlast.body, "old")
    Test.equal(api.actions[3].id, 133)
    Test.equal(api.bindings["3"], "ACTIONBUTTON9")
end)

Test.run("keeps only failed repair work", function()
    local api = fakeAPI()
    api.failOn = "apply:cvar"
    api.failRestore = "action"
    local database = {}
    local result = Engine.Apply(
        "mage",
        plan(),
        api,
        database,
        2,
        "Mage"
    )

    Test.falsy(result.ok)
    Test.falsy(result.rolledBack)
    Test.equal(#database.recoveryState.entries, 1)
    Test.equal(database.recoveryState.entries[1].category, "actions")
end)

Test.run("repairs an incomplete rollback", function()
    local api = fakeAPI()
    api.failOn = "apply:cvar"
    api.failRestore = "action"
    local database = {}
    Engine.Apply("mage", plan(), api, database, 2, "Mage")
    api.failOn = nil
    api.failRestore = nil

    local result = Engine.Recover(api, database)
    Test.truthy(result.ok)
    Test.falsy(database.recoveryState)
    Test.equal(api.actions[3].id, 133)
end)

Test.run("blocks apply during combat", function()
    local api = fakeAPI()
    api.inCombat = true
    local result = Engine.Apply("mage", plan(), api, {}, 2, "Mage")

    Test.falsy(result.ok)
    Test.equal(#api.calls, 0)
end)

Test.run("blocks apply until repair finishes", function()
    local api = fakeAPI()
    local database = {
        recoveryState = { entries = {} },
    }
    local result = Engine.Apply(
        "mage",
        plan(),
        api,
        database,
        2,
        "Mage"
    )

    Test.falsy(result.ok)
    Test.truthy(string.find(result.error, "Repair", 1, true))
end)

Test.finish()
