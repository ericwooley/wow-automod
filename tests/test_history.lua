local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/History.lua"))("AutoMod", namespace)

local History = namespace.History

local function snapshot(timestamp, presetVersion)
    return {
        entries = {
            {
                category = "macros",
                change = { name = "Wand" },
                before = { exists = true, body = "old" },
                restoreMethod = "RestoreMacro",
            },
        },
        presetID = "gnome-mage-leveling-v1",
        presetTitle = "Gnome Mage Leveling",
        presetVersion = presetVersion or 3,
        timestamp = timestamp,
    }
end

Test.run("initializes per-character history schema", function()
    local database = {}

    History.Initialize(database)

    Test.equal(database.schemaVersion, 2)
    Test.equal(#database.snapshots, 0)
    Test.equal(database.nextSnapshotID, 1)
end)

Test.run("adds newest snapshots first with practical default metadata", function()
    local database = {}

    local first = History.Add(database, snapshot(100, 3))
    local second = History.Add(database, snapshot(200, 4))

    Test.equal(database.snapshots[1], second)
    Test.equal(database.snapshots[2], first)
    Test.equal(first.id, 1)
    Test.equal(second.id, 2)
    Test.equal(first.name, "Before Gnome Mage Leveling v3")
    Test.truthy(string.find(first.notes, "Gnome Mage Leveling", 1, true))
end)

Test.run("keeps the fifty newest normal snapshots", function()
    local database = {}

    for index = 1, 55 do
        History.Add(database, snapshot(index, index))
    end

    Test.equal(History.MAX_SNAPSHOTS, 50)
    Test.equal(#database.snapshots, 50)
    Test.equal(database.snapshots[1].presetVersion, 55)
    Test.equal(database.snapshots[50].presetVersion, 6)
end)

Test.run("keeps a restored oldest snapshot while adding its replacement", function()
    local database = {}
    local oldest
    for index = 1, 50 do
        local saved = History.Add(database, snapshot(index, index))
        oldest = oldest or saved
    end

    History.Add(
        database,
        snapshot(51, 51),
        nil,
        nil,
        oldest.id
    )

    Test.equal(#database.snapshots, 50)
    Test.equal(History.Get(database, oldest.id), oldest)
end)

Test.run("renames snapshots and saves trimmed notes", function()
    local database = {}
    local saved = History.Add(database, snapshot(100))

    local renamed = History.Rename(database, saved.id, "  Dungeon bars  ")
    local noted = History.SetNotes(
        database,
        saved.id,
        "  Sheep the caster with Mouse 4, then Frostbolt the main target.  "
    )

    Test.truthy(renamed.ok)
    Test.truthy(noted.ok)
    Test.equal(saved.name, "Dungeon bars")
    Test.equal(
        saved.notes,
        "Sheep the caster with Mouse 4, then Frostbolt the main target."
    )
end)

Test.run("rejects empty and overlong names or notes", function()
    local database = {}
    local saved = History.Add(database, snapshot(100))

    Test.falsy(History.Rename(database, saved.id, "   ").ok)
    Test.falsy(History.Rename(database, saved.id, string.rep("x", 61)).ok)
    Test.falsy(
        History.SetNotes(database, saved.id, string.rep("x", 501)).ok
    )
end)

Test.run("deletes a selected normal snapshot", function()
    local database = {}
    local saved = History.Add(database, snapshot(100))

    local result = History.Delete(database, saved.id)

    Test.truthy(result.ok)
    Test.equal(#database.snapshots, 0)
    Test.falsy(History.Get(database, saved.id))
end)

Test.run("migrates one legacy undo snapshot into named history", function()
    local database = {
        schemaVersion = 1,
        lastSnapshot = snapshot(100, 2),
    }

    History.Initialize(database)

    Test.equal(database.schemaVersion, 2)
    Test.equal(#database.snapshots, 1)
    Test.equal(database.snapshots[1].name, "Before Gnome Mage Leveling v2")
    Test.falsy(database.lastSnapshot)
end)

Test.run("migrates recovery separately so it cannot be pruned or deleted", function()
    local legacy = snapshot(100)
    legacy.recoveryOnly = true
    local database = {
        schemaVersion = 1,
        lastSnapshot = legacy,
    }

    History.Initialize(database)

    Test.equal(#database.snapshots, 0)
    Test.equal(History.GetRecovery(database), legacy)
    Test.falsy(History.Delete(database, legacy.id).ok)
end)

Test.run("promotes an interrupted pending operation to recovery", function()
    local pending = snapshot(100)
    local database = {
        pendingSnapshot = pending,
    }

    History.Initialize(database)

    Test.equal(History.GetRecovery(database), pending)
    Test.truthy(pending.recoveryOnly)
    Test.falsy(database.pendingSnapshot)
end)

Test.finish()
