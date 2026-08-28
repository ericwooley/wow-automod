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

Test.run("creates notes with the main AutoMod AI Profiles frame trim", function()
    local arguments
    local expected = {}
    local parent = {}
    local frame = namespace.Minimap.CreateNotesFrame(
        parent,
        function(...)
            arguments = { ... }
            return expected
        end
    )

    Test.equal(frame, expected)
    Test.equal(arguments[1], "Frame")
    Test.equal(arguments[2], "AutoModNotesFrame")
    Test.equal(arguments[3], parent)
    Test.equal(arguments[4], "BasicFrameTemplateWithInset")
end)

Test.run("keeps notes below the main AutoMod AI Profiles dialog", function()
    local frameStrata
    local frame = {
        SetFrameStrata = function(_, value)
            frameStrata = value
        end,
    }

    namespace.Minimap.ConfigureNotesFrameLayer(frame)

    Test.equal(frameStrata, "HIGH")
end)

Test.run("creates a native inset panel inside the note frame", function()
    local arguments
    local expected = {}
    local frame = {}
    local inset = namespace.Minimap.CreateNotesInset(
        frame,
        function(...)
            arguments = { ... }
            return expected
        end
    )

    Test.equal(inset, expected)
    Test.equal(arguments[1], "Frame")
    Test.equal(arguments[3], frame)
    Test.equal(arguments[4], "InsetFrameTemplate")
end)

Test.run("clips note content inside the inset panel", function()
    local clipped = false
    local inset = {}
    local parent
    local expected = {
        SetClipsChildren = function(_, value)
            clipped = value
        end,
    }
    local scroll = namespace.Minimap.CreateNotesScrollFrame(
        inset,
        function(_, _, capturedParent)
            parent = capturedParent
            return expected
        end
    )

    Test.equal(scroll, expected)
    Test.equal(parent, inset)
    Test.equal(clipped, true)
end)

Test.run("anchors native note tabs below the panel", function()
    local arguments
    local tab = {
        SetPoint = function(_, ...)
            arguments = { ... }
        end,
    }
    local frame = {}

    namespace.Minimap.AnchorFirstNoteTab(tab, frame)

    Test.equal(arguments[1], "LEFT")
    Test.equal(arguments[2], frame)
    Test.equal(arguments[3], "BOTTOMLEFT")
    Test.equal(arguments[4], 8)
    Test.equal(arguments[5], 18)
end)

Test.run("finishes a note move without reanchoring the frame", function()
    local stopped = 0
    local saved = 0
    local window = {
        StopMovingOrSizing = function()
            stopped = stopped + 1
        end,
    }

    namespace.Minimap.FinishNotesMove(window, function()
        saved = saved + 1
    end)

    Test.equal(stopped, 1)
    Test.equal(saved, 1)
end)

Test.run("uses one free-form tab for legacy notes", function()
    local content = namespace.Minimap.NotesContent({
        title = "Dungeon Support",
        notes = {
            "Press 1 to assist the tank.",
            "Press Shift-2 to protect the healer.",
        },
    })

    Test.equal(content.title, "Dungeon Support")
    Test.equal(#content.tabs, 1)
    Test.equal(content.tabs[1].title, "Notes")
    Test.equal(content.tabs[1].format, "freeform")
    Test.equal(content.tabs[1].text[1], "• Press 1 to assist the tank.")
    Test.equal(
        content.tabs[1].text[2],
        "• Press Shift-2 to protect the healer."
    )
end)

Test.run("explains when the selected profile has no note tabs", function()
    local content = namespace.Minimap.NotesContent({
        title = "Solo Profile",
        notes = {},
    })

    Test.equal(content.title, "Solo Profile")
    Test.equal(content.tabs[1].text[1], "This profile has no notes.")
end)

Test.run("preserves structured and free-form note tabs", function()
    local content = namespace.Minimap.NotesContent({
        title = "Mage Leveling",
        noteTabs = {
            {
                id = "quick",
                title = "Quick",
                format = "structured",
                rows = {
                    {
                        input = "1 / MB5",
                        action = "Frostbolt",
                        when = "Pull or steady attack",
                        next = "Keep distance",
                        icon = "Frostbolt",
                    },
                },
            },
            {
                id = "caveats",
                title = "Caveats",
                format = "freeform",
                text = { "Keep movement keys unchanged." },
            },
        },
    })

    Test.equal(#content.tabs, 2)
    Test.equal(content.tabs[1].id, "quick")
    Test.equal(content.tabs[1].rows[1].input, "1 / MB5")
    Test.equal(content.tabs[2].format, "freeform")
    Test.equal(content.tabs[2].text[1], "Keep movement keys unchanged.")
end)

Test.run("adds a dense Quick tab to legacy profiles", function()
    local content = namespace.Minimap.NotesContent({
        title = "Mage Leveling",
        usageNotes = { "Keep movement keys unchanged." },
        macros = {
            { name = "FireBlast", icon = "Fire Blast" },
        },
        actions = {
            {
                slot = 1,
                kind = "spell",
                name = "Frostbolt",
                label = "Frostbolt",
            },
            {
                slot = 2,
                kind = "macro",
                name = "FireBlast",
                label = "Fire Blast",
            },
        },
        bindings = {
            { slot = 1, key = "1" },
            { slot = 1, key = "BUTTON5" },
            { slot = 2, key = "SHIFT-BUTTON4" },
        },
    })

    Test.equal(#content.tabs, 2)
    Test.equal(content.tabs[1].title, "Quick")
    Test.equal(content.tabs[1].format, "structured")
    Test.equal(content.tabs[1].rows[1].input, "1 / MB5")
    Test.equal(content.tabs[1].rows[1].action, "Frostbolt")
    Test.equal(content.tabs[1].rows[1].icon, "Frostbolt")
    Test.equal(content.tabs[1].rows[2].input, "Shift+MB4")
    Test.equal(content.tabs[1].rows[2].icon, "Fire Blast")
    Test.equal(content.tabs[2].title, "Notes")
    Test.equal(content.tabs[2].text[1], "• Keep movement keys unchanged.")
end)

Test.run("keeps dense note columns within the content width", function()
    local widths = namespace.Minimap.StructuredColumnWidths(326)

    Test.equal(widths.input, 59)
    Test.equal(widths.action, 91)
    Test.equal(widths.when, 104)
    Test.equal(widths.next, 72)
    Test.equal(
        widths.input + widths.action + widths.when + widths.next,
        326
    )
end)

Test.run("aligns headers with their note values", function()
    local alignment = namespace.Minimap.STRUCTURED_HEADER_ALIGNMENT

    Test.equal(alignment.input, true)
    Test.equal(alignment.action, false)
    Test.equal(alignment.when, false)
    Test.equal(alignment.next, false)
end)

Test.run("keeps headings below the title bar", function()
    Test.equal(namespace.Minimap.NOTES_CONTENT_TOP_INSET, 16)
end)

Test.run("clamps saved note positions inside the current screen", function()
    local offset = namespace.Minimap.ClampedNotesOffset(
        1835,
        768,
        375,
        256,
        -879,
        336
    )

    Test.equal(offset.x, -730)
    Test.equal(offset.y, 256)
end)

Test.run("keeps bottom tabs inside the note frame", function()
    local size = namespace.Minimap.NotesFrameSize(900, 600, 720, 600)
    local offset = namespace.Minimap.ClampedNotesOffset(
        900,
        600,
        size.width,
        size.height,
        0,
        -100,
        namespace.Minimap.NOTE_TAB_OUTSET
    )

    Test.equal(size.width, 720)
    Test.equal(size.height, 600)
    Test.equal(offset.y, 0)
end)

Test.run("uses the current Classic tab resize argument order", function()
    local tab = {}
    local arguments
    namespace.Minimap.ResizeNativeTab(tab, 90, function(...)
        arguments = { ... }
    end)

    Test.equal(arguments[1], tab)
    Test.equal(arguments[2], 0)
    Test.equal(arguments[4], 42)
    Test.equal(arguments[5], 90)
end)

Test.run("places the minimap button on a circular path", function()
    local x, y = namespace.Minimap.ButtonPosition(0, 80)
    Test.equal(x, 80)
    Test.equal(y, 0)

    x, y = namespace.Minimap.ButtonPosition(90, 80)
    Test.truthy(math.abs(x) < 0.001)
    Test.truthy(math.abs(y - 80) < 0.001)
end)

Test.run("masks the square minimap icon to a circle", function()
    local createdLayer
    local maskPath
    local maskTarget
    local addedMask
    local mask = {
        SetTexture = function(_, path)
            maskPath = path
        end,
        SetAllPoints = function(_, target)
            maskTarget = target
        end,
    }
    local button = {
        CreateMaskTexture = function(_, _, layer)
            createdLayer = layer
            return mask
        end,
    }
    local icon = {
        AddMaskTexture = function(_, value)
            addedMask = value
        end,
    }

    local result = namespace.Minimap.ApplyCircularIconMask(button, icon)

    Test.equal(result, mask)
    Test.equal(createdLayer, "BACKGROUND")
    Test.equal(
        maskPath,
        "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
    )
    Test.equal(maskTarget, icon)
    Test.equal(addedMask, mask)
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

Test.run("refreshes profile notes while the notes window is open", function()
    local refreshed = 0
    local controller = setmetatable({
        notesFrame = {
            IsShown = function()
                return true
            end,
        },
    }, {
        __index = namespace.Minimap,
    })
    controller.RefreshNotes = function()
        refreshed = refreshed + 1
    end

    controller:Refresh()

    Test.equal(refreshed, 1)
end)
