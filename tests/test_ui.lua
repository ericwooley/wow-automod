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

Test.run("puts LLM handoff guidance in Add Profile", function()
    local guidance = namespace.UI.ProfileGuidance("add")

    Test.truthy(string.find(
        guidance,
        "Copy the instructions",
        1,
        true
    ))
    Test.falsy(string.find(
        guidance,
        "choose Add Profile",
        1,
        true
    ))
end)

Test.run("shows profile guidance only for the empty state", function()
    local empty = namespace.UI.ProfileViewLayout(0, 500)
    local populated = namespace.UI.ProfileViewLayout(3, 500)

    Test.truthy(empty.showGuidance)
    Test.equal(empty.headerTop, 48)
    Test.equal(empty.listTop, 64)
    Test.equal(empty.detailsTop, 202)
    Test.truthy(string.find(
        namespace.UI.ProfileGuidance("empty"),
        "Choose Add Profile",
        1,
        true
    ))

    Test.falsy(populated.showGuidance)
    Test.equal(populated.headerTop, 8)
    Test.equal(populated.listTop, 24)
    Test.equal(populated.detailsTop, 162)
    Test.equal(populated.detailHeight, empty.detailHeight + 40)
end)

Test.run("allows a selected profile to be deleted outside recovery", function()
    local actions = namespace.UI.ProfileActionSpecs()
    local available = namespace.UI.ProfileDeleteAvailability(profile, nil)
    local missing = namespace.UI.ProfileDeleteAvailability(nil, nil)
    local recovery = namespace.UI.ProfileDeleteAvailability(
        profile,
        { entries = {} }
    )

    Test.equal(actions.delete.text, "Delete Profile")
    Test.truthy(available.enabled)
    Test.falsy(missing.enabled)
    Test.truthy(string.find(missing.reason, "Select", 1, true))
    Test.falsy(recovery.enabled)
    Test.truthy(string.find(recovery.reason, "Repair", 1, true))
end)

Test.run("registers a clear profile deletion confirmation", function()
    local previousDialogs = StaticPopupDialogs
    StaticPopupDialogs = {}

    namespace.UI.RegisterProfileDialogs()

    local dialog = StaticPopupDialogs.AUTOMOD_DELETE_PROFILE
    StaticPopupDialogs = previousDialogs
    Test.truthy(dialog)
    Test.equal(dialog.button1, "Delete Profile")
    Test.truthy(string.find(dialog.text, "controls stay unchanged", 1, true))
end)

Test.run("requests confirmation for the selected profile", function()
    local previousProfiles = namespace.Profiles
    local previousRecovery = namespace.Recovery
    local previousPopup = StaticPopup_Show
    local shownDialog
    local shownTitle
    namespace.Profiles = {
        Selected = function()
            return profile
        end,
    }
    namespace.Recovery = {
        Get = function()
            return nil
        end,
    }
    StaticPopup_Show = function(dialog, title)
        shownDialog = dialog
        shownTitle = title
    end
    local view = setmetatable({
        database = {},
        SetStatus = function() end,
    }, { __index = namespace.UI })

    view:RequestDeleteProfile()

    namespace.Profiles = previousProfiles
    namespace.Recovery = previousRecovery
    StaticPopup_Show = previousPopup
    Test.equal(view.pendingProfileDeletionID, profile.id)
    Test.equal(shownDialog, "AUTOMOD_DELETE_PROFILE")
    Test.equal(shownTitle, profile.title)
end)

Test.run("fits three dense profile rows without overlap", function()
    local first = namespace.UI.ProfileRowLayout(1)
    local third = namespace.UI.ProfileRowLayout(3)

    Test.equal(first.top, 4)
    Test.equal(first.height, 36)
    Test.equal(third.top + third.height, 116)
    Test.equal(namespace.UI.ProfileListContentHeight(3, 118), 118)
    Test.equal(namespace.UI.ProfileListContentHeight(4, 118), 154)
end)

Test.run("sizes multiline inputs from measured text", function()
    Test.equal(namespace.UI.ScrollingEditHeight(180, 0), 180)
    Test.equal(namespace.UI.ScrollingEditHeight(180, 240), 260)
end)

Test.run("removes the single-line texture from multiline editors", function()
    Test.falsy(namespace.UI.InputTemplate(true))
    Test.equal(namespace.UI.InputTemplate(false), "InputBoxTemplate")
end)

Test.run("keeps every main tab clickable", function()
    local selectedFrame
    local selectedID
    local parent = {}
    local tabs = {}
    for index, id in ipairs({
        "profiles",
        "editor",
        "instructions",
        "export",
        "help",
    }) do
        tabs[id] = {
            GetID = function()
                return index
            end,
            GetParent = function()
                return parent
            end,
        }
    end

    namespace.UI.ConfigureTabStates(
        tabs,
        "profiles",
        function(frame, id)
            selectedFrame = frame
            selectedID = id
        end
    )

    Test.equal(selectedFrame, parent)
    Test.equal(selectedID, 1)
end)

Test.run("adds character export and Help as main tabs", function()
    local tabs = namespace.UI.MainTabSpecs()

    Test.equal(#tabs, 5)
    Test.equal(tabs[4].id, "export")
    Test.equal(tabs[4].text, "Character Export")
    Test.equal(tabs[5].id, "help")
    Test.equal(tabs[5].text, "Help")
end)

Test.run("explains the automatic character export", function()
    Test.equal(
        namespace.UI.CharacterExportGuidance(),
        "Here is an export of your whole character. Give it to an LLM to get guidance. Use Create LLM Instructions in Add Profile to help create a profile."
    )
end)

Test.run("explains flight paths in character export help", function()
    local text = namespace.UI.HelpText("export")

    Test.truthy(string.find(text, "flight paths", 1, true))
    Test.truthy(string.find(text, "flight master's taxi map", 1, true))
end)

Test.run("explains bank data in character export help", function()
    local text = namespace.UI.HelpText("export")

    Test.truthy(string.find(text, "bank inventory", 1, true))
    Test.truthy(string.find(text, "bank window", 1, true))
end)

Test.run("organizes help by common tasks", function()
    local topics = namespace.UI.HelpTopicOrder()

    Test.equal(#topics, 6)
    Test.equal(topics[1], "start")
    Test.equal(topics[2], "profiles")
    Test.equal(topics[3], "instructions")
    Test.equal(topics[4], "notes")
    Test.equal(topics[5], "export")
    Test.equal(topics[6], "tips")
end)

Test.run("starts each help topic with its purpose", function()
    for _, topicID in ipairs(namespace.UI.HelpTopicOrder()) do
        local details = namespace.UI.HelpTopicDetails(topicID)

        Test.equal(string.sub(details.sections[1].heading, 1, 3), "WHY")
    end
end)

Test.run("names the active help and instruction sections", function()
    Test.equal(
        namespace.UI.SectionHeading("Help", "Tips"),
        "HELP: TIPS"
    )
    Test.equal(
        namespace.UI.SectionHeading("Instructions", "All Characters"),
        "INSTRUCTIONS: ALL CHARACTERS"
    )
end)

Test.run("explains the complete first profile flow", function()
    local text = namespace.UI.HelpText("start")

    Test.truthy(string.find(text, "/automod", 1, true))
    Test.truthy(string.find(
        text,
        "Create LLM Instructions",
        1,
        true
    ))
    Test.truthy(string.find(text, "Apply Changes", 1, true))
end)

Test.run("explains profiles, instructions, notes, and export", function()
    local profiles = namespace.UI.HelpText("profiles")
    local instructions = namespace.UI.HelpText("instructions")
    local notes = namespace.UI.HelpText("notes")
    local export = namespace.UI.HelpText("export")

    Test.truthy(string.find(profiles, "green check", 1, true))
    Test.truthy(string.find(profiles, "Update Profile", 1, true))
    Test.truthy(string.find(
        instructions,
        "This Character",
        1,
        true
    ))
    Test.truthy(string.find(
        instructions,
        "All Characters",
        1,
        true
    ))
    Test.truthy(string.find(notes, "Left-click", 1, true))
    Test.truthy(string.find(notes, "Lock", 1, true))
    Test.truthy(string.find(export, "Character Export", 1, true))
    Test.truthy(string.find(export, "Select All", 1, true))
    Test.truthy(string.find(export, "copy and paste", 1, true))
end)

Test.run("collects less visible features in Tips", function()
    local tips = namespace.UI.HelpText("tips")

    Test.truthy(string.find(tips, "minimap", 1, true))
    Test.truthy(string.find(tips, "/automod apply", 1, true))
    Test.truthy(string.find(tips, "green check", 1, true))
    Test.truthy(string.find(tips, "This Character", 1, true))
    Test.truthy(string.find(tips, "combat", 1, true))
end)

Test.run("describes character and global instruction scopes", function()
    local character = namespace.UI.InstructionScopeDetails("character")
    local global = namespace.UI.InstructionScopeDetails("global")

    Test.equal(character.tab, "This Character")
    Test.truthy(string.find(character.help, "this character", 1, true))
    Test.equal(global.tab, "All Characters")
    Test.truthy(string.find(global.help, "every character", 1, true))
end)

Test.run("makes the selected instruction tab clear", function()
    local selectedID
    local parent = {}
    local states = {}
    local tabs = {}
    for index, scope in ipairs({ "character", "global" }) do
        local state = {
            markerShown = false,
            fillShown = false,
            iconShown = false,
            color = {},
            label = "",
        }
        states[scope] = state
        tabs[scope] = {
            GetID = function() return index end,
            GetParent = function() return parent end,
            GetFontString = function()
                return {
                    SetTextColor = function(_, red, green, blue)
                        state.color = { red, green, blue }
                    end,
                }
            end,
            SetText = function(_, value) state.label = value end,
            scopeText = scope == "character"
                    and "This Character"
                or "All Characters",
            selectedMark = {
                Show = function() state.markerShown = true end,
                Hide = function() state.markerShown = false end,
            },
            selectedFill = {
                Show = function() state.fillShown = true end,
                Hide = function() state.fillShown = false end,
            },
            selectedIcon = {
                Show = function() state.iconShown = true end,
                Hide = function() state.iconShown = false end,
            },
        }
    end

    namespace.UI.ConfigureInstructionTabStates(
        tabs,
        "global",
        function(_, id) selectedID = id end
    )

    Test.equal(selectedID, 2)
    Test.falsy(states.character.markerShown)
    Test.falsy(states.character.fillShown)
    Test.falsy(states.character.iconShown)
    Test.equal(states.character.label, "This Character")
    Test.equal(states.character.color[1], 0.72)
    Test.truthy(states.global.markerShown)
    Test.truthy(states.global.fillShown)
    Test.truthy(states.global.iconShown)
    Test.equal(states.global.label, "All Characters")
    Test.equal(states.global.color[1], 1)
    Test.equal(states.global.color[2], 0.82)
end)

Test.run("loads instructions from the selected scope", function()
    local database = { llmInstructions = "Character instructions" }
    local globalDatabase = { llmInstructions = "Global instructions" }

    Test.equal(
        namespace.UI.InstructionText(
            database,
            globalDatabase,
            "character"
        ),
        "Character instructions"
    )
    Test.equal(
        namespace.UI.InstructionText(
            database,
            globalDatabase,
            "global"
        ),
        "Global instructions"
    )
end)

Test.run("saves instructions to the selected scope", function()
    local database = { llmInstructions = "Old character text" }
    local globalDatabase = { llmInstructions = "Old global text" }

    namespace.UI.StoreInstructionText(
        database,
        globalDatabase,
        "character",
        "New character text"
    )
    Test.equal(database.llmInstructions, "New character text")
    Test.equal(globalDatabase.llmInstructions, "Old global text")

    namespace.UI.StoreInstructionText(
        database,
        globalDatabase,
        "global",
        "New global text"
    )
    Test.equal(database.llmInstructions, "New character text")
    Test.equal(globalDatabase.llmInstructions, "New global text")
end)

Test.run("keeps an unsaved draft when instruction tabs change", function()
    local selectedTab
    local parent = {}
    local editText = "Unsaved character text"
    local helpText
    local exampleText
    local originalSetTab = PanelTemplates_SetTab
    PanelTemplates_SetTab = function(_, id)
        selectedTab = id
    end

    local view = setmetatable({
        instructionScope = "character",
        instructionDrafts = {},
        database = { llmInstructions = "Saved character text" },
        globalDatabase = { llmInstructions = "Saved global text" },
        instructionTabs = {
            character = {
                GetID = function() return 1 end,
                GetParent = function() return parent end,
            },
            global = {
                GetID = function() return 2 end,
                GetParent = function() return parent end,
            },
        },
        instructionsText = {
            GetText = function() return editText end,
            SetText = function(_, value) editText = value end,
        },
        instructionsHelp = {
            SetText = function(_, value) helpText = value end,
        },
        instructionsExample = {
            SetText = function(_, value) exampleText = value end,
        },
        SetStatus = function() end,
    }, { __index = namespace.UI })

    view:SetInstructionScope("global")
    PanelTemplates_SetTab = originalSetTab

    Test.equal(view.instructionDrafts.character, "Unsaved character text")
    Test.equal(editText, "Saved global text")
    Test.truthy(string.find(helpText, "every character", 1, true))
    Test.truthy(string.find(exampleText, "MMO mouse", 1, true))
    Test.equal(selectedTab, 2)
end)

Test.run("refreshes the standalone character export", function()
    local professionCaptures = 0
    local captured = 0
    local exportedContext
    local displayedText
    local cursorPosition
    local scrollPosition
    local statusText
    namespace.API = {
        CaptureMissingProfessionRecipes = function(_, database)
            professionCaptures = professionCaptures + 1
            Test.equal(database, "character database")
        end,
        CaptureCharacterExportContext = function(_, database)
            captured = captured + 1
            Test.equal(database, "character database")
            return { name = "Omamagadin" }
        end,
    }
    namespace.CharacterExport = {
        Build = function(context)
            exportedContext = context
            return "Standalone character snapshot"
        end,
    }

    local view = setmetatable({
        database = "character database",
        characterExportText = {
            SetText = function(_, value)
                displayedText = value
            end,
            SetCursorPosition = function(_, value)
                cursorPosition = value
            end,
        },
        characterExportScroll = {
            SetVerticalScroll = function(_, value)
                scrollPosition = value
            end,
        },
        SetStatus = function(_, value)
            statusText = value
        end,
    }, { __index = namespace.UI })

    view:RefreshCharacterExport()

    Test.equal(professionCaptures, 1)
    Test.equal(captured, 1)
    Test.equal(exportedContext.name, "Omamagadin")
    Test.equal(displayedText, "Standalone character snapshot")
    Test.equal(cursorPosition, 0)
    Test.equal(scrollPosition, 0)
    Test.truthy(string.find(statusText, "ready to copy", 1, true))
end)

Test.run("loads the character export when its tab opens", function()
    local refreshed = 0
    local originalSetTab = PanelTemplates_SetTab
    PanelTemplates_SetTab = function() end
    local parent = {}
    local view = setmetatable({
        views = {
            export = {
                Show = function() end,
                Hide = function() end,
            },
        },
        tabs = {
            export = {
                GetParent = function()
                    return parent
                end,
                GetID = function()
                    return 1
                end,
            },
        },
        RefreshCharacterExport = function()
            refreshed = refreshed + 1
        end,
    }, { __index = namespace.UI })

    view:SetView("export")
    PanelTemplates_SetTab = originalSetTab

    Test.equal(refreshed, 1)
end)

Test.run("shows a clear character export read error", function()
    local displayed = 0
    local statusText
    namespace.API = {
        CaptureCharacterExportContext = function()
            error("unavailable test data")
        end,
    }
    namespace.CharacterExport = {
        Build = function()
            error("the formatter must not run")
        end,
    }
    local view = setmetatable({
        characterExportText = {
            SetText = function()
                displayed = displayed + 1
            end,
        },
        characterExportScroll = {},
        SetStatus = function(_, value)
            statusText = value
        end,
    }, { __index = namespace.UI })

    view:RefreshCharacterExport()

    Test.equal(displayed, 0)
    Test.equal(
        statusText,
        "AutoMod AI Profiles could not read the current character. Open another tab, then reopen Character Export."
    )
end)

Test.run("builds beginner-facing profile details", function()
    local details = namespace.UI.ProfileDetails(profile)

    Test.equal(details.purpose, "Questing and outdoor combat.")
    Test.equal(details.controls[1], "1: Main attack")
    Test.equal(details.controls[2], "Mouse Button 4: Instant attack")
    Test.equal(details.notes[1], "Press 1 for Frostbolt.")
end)

Test.run("summarizes note tabs in profile details", function()
    local candidate = {
        description = "Questing setup.",
        noteTabs = {
            {
                format = "structured",
                rows = {
                    {
                        input = "1 / MB5",
                        action = "Frostbolt",
                        when = "Pull or steady attack",
                    },
                },
            },
            {
                format = "freeform",
                text = { "Keep movement keys unchanged." },
            },
        },
        actions = {},
        bindings = {},
    }
    local details = namespace.UI.ProfileDetails(candidate)

    Test.equal(
        details.notes[1],
        "1 / MB5: Frostbolt. Pull or steady attack"
    )
    Test.equal(details.notes[2], "Keep movement keys unchanged.")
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

Test.run("refreshes profile notes after profile activation", function()
    local refreshed = 0
    local activated
    local originalAPI = namespace.API
    local originalMinimap = namespace.Minimap
    local originalProfiles = namespace.Profiles
    local originalReconciler = namespace.Reconciler
    namespace.API = {
        IsInCombat = function()
            return false
        end,
    }
    namespace.Minimap = {
        Refresh = function()
            refreshed = refreshed + 1
        end,
    }
    namespace.Profiles = {
        Activate = function(_, _, profileID)
            activated = profileID
            return { ok = true }
        end,
    }
    namespace.Reconciler = {
        MarkAppliedRevision = function() end,
    }
    local candidate = {
        id = "dungeon-support",
        title = "Dungeon Support",
        version = 2,
    }
    local view = setmetatable({
        database = {},
        previewProfile = candidate,
        previewSourceProfile = candidate,
        previewPlan = {
            errors = {},
            totalChanges = 0,
        },
        SetView = function() end,
    }, {
        __index = namespace.UI,
    })

    view:ApplyPreview()

    namespace.API = originalAPI
    namespace.Minimap = originalMinimap
    namespace.Profiles = originalProfiles
    namespace.Reconciler = originalReconciler
    Test.equal(activated, candidate.id)
    Test.equal(refreshed, 1)
end)

Test.finish()
