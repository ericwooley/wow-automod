local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/UI.lua"))("AutoMod", namespace)

local profile = {
    id = "solo-leveling",
    title = "Solo Leveling",
    description = "Questing and outdoor combat.",
    usageNotes = {
        "Press 1 for Frostbolt.",
        "Use Mouse Button 4 while moving.",
    },
    actions = {
        {
            slot = 1,
            kind = "spell",
            name = "Frostbolt",
            label = "Main attack",
        },
        {
            slot = 2,
            kind = "macro",
            name = "FireBlast",
            label = "Instant attack",
        },
    },
    bindings = {
        { slot = 1, key = "1" },
        { slot = 2, key = "BUTTON4" },
    },
}

Test.run("marks only the active profile", function()
    local active = namespace.UI.ProfileRowMetadata(
        profile,
        profile.id
    )
    local inactive = namespace.UI.ProfileRowMetadata(
        profile,
        "another-profile"
    )

    Test.truthy(active.active)
    Test.falsy(inactive.active)
    Test.equal(active.name, "Solo Leveling")
    Test.equal(active.bestFor, "Questing and leveling\nsolo (1–60)")
end)

Test.run("uses a profile spell for its icon", function()
    local candidates = namespace.UI.ProfileIconCandidates(profile)

    Test.equal(candidates[1], "Frostbolt")
end)

Test.run("keeps the profile window compact", function()
    local size = namespace.UI.FrameSize(2048, 900)

    Test.equal(size.width, 1000)
    Test.equal(size.height, 600)
end)

Test.run("keeps every profile tab clickable", function()
    local tabStates = {}
    local tabs = {}
    for _, id in ipairs({ "profiles", "editor", "instructions" }) do
        tabs[id] = {
            selection = {
                SetShown = function(_, shown)
                    tabStates[id].selected = shown
                end,
            },
            SetButtonState = function(_, state, locked)
                tabStates[id] = {
                    state = state,
                    locked = locked,
                }
            end,
        }
    end

    namespace.UI.ConfigureTabStates(tabs, "profiles")

    Test.equal(tabStates.profiles.state, "PUSHED")
    Test.falsy(tabStates.profiles.locked)
    Test.truthy(tabStates.profiles.selected)
    Test.equal(tabStates.editor.state, "NORMAL")
    Test.falsy(tabStates.editor.locked)
    Test.falsy(tabStates.editor.selected)
    Test.equal(tabStates.instructions.state, "NORMAL")
    Test.falsy(tabStates.instructions.locked)
    Test.falsy(tabStates.instructions.selected)
end)

Test.run("builds beginner-facing profile details", function()
    local details = namespace.UI.ProfileDetails(profile)

    Test.equal(details.purpose, "Questing and outdoor combat.")
    Test.equal(details.controls[1], "1: Main attack")
    Test.equal(details.controls[2], "Mouse Button 4: Instant attack")
    Test.equal(details.notes[1], "Press 1 for Frostbolt.")
end)

Test.run("describes bindings with familiar labels", function()
    local text = namespace.UI.DescribeChange("bindings", {
        key = "BUTTON4",
        slot = 5,
        actionName = "Polymorph",
        before = "TOGGLEBACKPACK",
    })

    Test.equal(
        text,
        "Mouse Button 4 → Polymorph (replaces Open Backpack)"
    )
end)

Test.run("builds a grouped change preview", function()
    local text = namespace.UI.PlanPreview(profile, {
        errors = {},
        totalChanges = 2,
        macros = {},
        actions = {
            { description = "Place Frostbolt on action slot 1" },
        },
        bindings = {
            {
                key = "1",
                slot = 1,
                actionName = "Frostbolt",
            },
        },
        cvars = {},
    })

    Test.truthy(string.find(text, "Action Bar", 1, true))
    Test.truthy(string.find(text, "Keys", 1, true))
    Test.truthy(string.find(text, "1 → Frostbolt", 1, true))
end)

Test.run("watches each managed setup category", function()
    local registered = {}
    namespace.UI.RegisterStateEvents({
        RegisterEvent = function(_, event)
            registered[#registered + 1] = event
        end,
    })

    Test.contains(registered, "UPDATE_MACROS")
    Test.contains(registered, "ACTIONBAR_SLOT_CHANGED")
    Test.contains(registered, "UPDATE_BINDINGS")
    Test.contains(registered, "SPELLS_CHANGED")
    Test.contains(registered, "CVAR_UPDATE")
end)

Test.finish()
