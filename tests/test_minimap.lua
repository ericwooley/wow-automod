local Test = dofile("tests/testlib.lua")
local shown = 0
local namespace = {
    UI = {
        Show = function()
            shown = shown + 1
        end,
    },
}

assert(loadfile("AutoMod/Minimap.lua"))("AutoMod", namespace)

Test.run("formats all selected profile notes for the notes window", function()
    local content = namespace.Minimap.NotesContent({
        title = "Dungeon Support",
        notes = {
            "Press 1 to assist the tank.",
            "Press Shift-2 to protect the healer.",
        },
    })

    Test.equal(content.title, "Dungeon Support")
    Test.equal(
        content.text,
        "• Press 1 to assist the tank.\n\n"
            .. "• Press Shift-2 to protect the healer."
    )
end)

Test.run("explains when the selected profile has no notes", function()
    local content = namespace.Minimap.NotesContent({
        title = "Solo Profile",
        notes = {},
    })

    Test.equal(content.title, "Solo Profile")
    Test.equal(content.text, "This profile has no usage notes.")
end)

Test.run("places the minimap button on a circular path", function()
    local x, y = namespace.Minimap.ButtonPosition(0, 80)
    Test.equal(x, 80)
    Test.equal(y, 0)

    x, y = namespace.Minimap.ButtonPosition(90, 80)
    Test.truthy(math.abs(x) < 0.001)
    Test.truthy(math.abs(y - 80) < 0.001)
end)

Test.run("maps minimap clicks to the requested windows", function()
    local notesToggled = 0
    local controller = setmetatable({}, {
        __index = namespace.Minimap,
    })
    controller.ToggleNotes = function()
        notesToggled = notesToggled + 1
    end

    controller:HandleClick("LeftButton")
    controller:HandleClick("RightButton")

    Test.equal(notesToggled, 1)
    Test.equal(shown, 1)
end)

Test.run("changes and saves the notes window lock state", function()
    local database = {
        notesWindow = {
            locked = false,
        },
    }
    local lockButton = {
        SetText = function(self, text)
            self.text = text
        end,
    }
    local controller = setmetatable({
        database = database,
        lockButton = lockButton,
    }, {
        __index = namespace.Minimap,
    })

    controller:ToggleLocked()
    Test.truthy(database.notesWindow.locked)
    Test.equal(lockButton.text, "Unlock")

    controller:ToggleLocked()
    Test.falsy(database.notesWindow.locked)
    Test.equal(lockButton.text, "Lock")
end)
