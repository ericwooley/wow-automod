local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/History.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/UI.lua"))("AutoMod", namespace)

Test.run("describes bindings with player-facing labels", function()
    local text = namespace.UI.DescribeChange("bindings", {
        key = "BUTTON4",
        slot = 5,
        actionName = "Polymorph (mouseover)",
        before = "TOGGLEBACKPACK",
    })

    Test.equal(
        text,
        "Mouse Button 4 → Polymorph (mouseover) (replaces Open Backpack)"
    )
end)

Test.run("describes modified mouse bindings with player-facing labels", function()
    local text = namespace.UI.DescribeChange("bindings", {
        key = "SHIFT-BUTTON4",
        slot = 5,
        actionName = "Polymorph (mouseover)",
        before = "",
    })

    Test.equal(
        text,
        "Shift+Mouse Button 4 → Polymorph (mouseover)"
    )
end)

Test.run("describes settings without raw cvar identifiers", function()
    local text = namespace.UI.DescribeChange("cvars", {
        name = "alwaysShowActionBars",
        after = "1",
    })

    Test.equal(text, "Always show action bars: On")
end)

Test.run("shows complete macro bodies in the apply preview", function()
    local text = namespace.UI.DescribeChange("macros", {
        name = "PolyMouse",
        description = 'Update macro "PolyMouse"',
        after = {
            body = "#showtooltip Polymorph\n/stopcasting\n/cast [@mouseover,harm,nodead][] Polymorph",
        },
    })

    Test.equal(
        text,
        'Update macro "PolyMouse":\n'
            .. "#showtooltip Polymorph\n"
            .. "/stopcasting\n"
            .. "/cast [@mouseover,harm,nodead][] Polymorph"
    )
end)

Test.run("formats recovery errors by affected category", function()
    local details = namespace.UI.FormatRecoveryErrors({
        {
            category = "actions",
            message = "WoW did not restore action slot 3.",
        },
    })

    Test.equal(
        details[1],
        "Action Bar: WoW did not restore action slot 3."
    )
end)

Test.run("external state changes clear stale notices before refresh", function()
    local refreshed = false
    local controller = setmetatable({
        notice = {
            text = "Old success",
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        refreshed = true
    end

    controller:OnExternalStateChanged()

    Test.falsy(controller.notice)
    Test.truthy(refreshed)
end)

Test.run("watches every managed state category for changes", function()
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

Test.run("explains character history scope without overstating shared settings", function()
    Test.equal(
        namespace.UI.HistoryScopeText("Fizzwick"),
        "Restore points are saved for Fizzwick. Restoring can also change account-shared keybindings or settings included in that point."
    )
end)

Test.run("names proposed profiles and rollback history by user goal", function()
    local labels = namespace.UI.NavigationLabels(2, 5)

    Test.equal(labels.setup, "Profiles · 2")
    Test.equal(labels.history, "Restore Points · 5")
end)

Test.run("formats selected snapshot metadata for the history list", function()
    Test.equal(
        namespace.UI.SnapshotMetadata({
            timestamp = 12345,
            entries = { {}, {}, {} },
        }, function()
            return "Aug 03, 2:15 PM"
        end),
        "Aug 03, 2:15 PM · 3 changes"
    )
end)

Test.run("labels restore points with the profile that created them", function()
    Test.equal(
        namespace.UI.SnapshotMetadata({
            timestamp = 12345,
            entries = { {} },
            presetTitle = "Gnome Mage Dungeons",
            presetVersion = 1,
        }, function()
            return "Aug 03, 2:15 PM"
        end),
        "Aug 03, 2:15 PM · 1 change · Gnome Mage Dungeons v1"
    )
end)

Test.run("selecting a profile changes only the per-character preview", function()
    local registry = namespace.Profiles.New()
    local leveling = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local dungeons = {
        id = "gnome-mage-dungeons-v1",
        title = "Gnome Mage Dungeons",
        version = 1,
    }
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)
    namespace.Profiles = registry
    namespace.Preset = leveling

    local refreshed = false
    local controller = setmetatable({
        database = {
            activeProfileID = leveling.id,
            selectedProfileID = leveling.id,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        refreshed = true
    end

    controller:SelectProfile(dungeons.id)

    Test.truthy(refreshed)
    Test.equal(namespace.Preset, dungeons)
    Test.equal(controller.database.selectedProfileID, dungeons.id)
    Test.equal(controller.database.activeProfileID, leveling.id)
    Test.truthy(string.find(
        controller.notice.text,
        "Nothing has changed",
        1,
        true
    ))
end)

Test.run("activates a matching selected profile without creating a restore point", function()
    local registry = namespace.Profiles.New()
    local leveling = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local dungeons = {
        id = "gnome-mage-dungeons-v1",
        title = "Gnome Mage Dungeons",
        version = 1,
        usageNotes = { "Let the tank establish threat." },
    }
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)
    namespace.Profiles = registry
    namespace.Preset = dungeons

    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = dungeons.id,
        snapshots = {},
    }
    local controller = setmetatable({
        database = database,
        plan = {
            errors = {},
            totalChanges = 0,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function() end
    namespace.API = {
        IsInCombat = function()
            return false
        end,
    }
    namespace.Engine = {
        Apply = function()
            error("matching profile must not invoke the apply engine")
        end,
    }
    namespace.Reconciler = {
        MarkAppliedRevision = function(profile, target)
            target.lastAppliedPresetID = profile.id
            target.lastAppliedPresetVersion = profile.version
        end,
    }

    controller:Apply()

    Test.equal(database.activeProfileID, dungeons.id)
    Test.equal(database.selectedProfileID, dungeons.id)
    Test.equal(database.lastAppliedPresetID, dungeons.id)
    Test.equal(#database.snapshots, 0)
    Test.truthy(string.find(
        controller.notice.text,
        "now active",
        1,
        true
    ))
end)

Test.run("switches known profiles without retaining a restore point", function()
    local registry = namespace.Profiles.New()
    local leveling = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local dungeons = {
        id = "gnome-mage-dungeons-v1",
        title = "Gnome Mage Dungeons",
        version = 1,
        usageNotes = {},
    }
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)
    namespace.Profiles = registry
    namespace.Preset = dungeons

    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = dungeons.id,
        snapshots = {},
    }
    local controller = setmetatable({
        currentProfileMatch = leveling,
        database = database,
        plan = {
            errors = {},
            totalChanges = 2,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function() end
    namespace.API = {
        IsInCombat = function()
            return false
        end,
    }
    local applyOptions
    namespace.Engine = {
        Apply = function(_, _, _, _, _, _, options)
            applyOptions = options
            return {
                ok = true,
                appliedCount = 2,
                restorePointCreated = false,
            }
        end,
    }
    namespace.Reconciler = {
        MarkAppliedRevision = function(profile, target)
            target.lastAppliedPresetID = profile.id
            target.lastAppliedPresetVersion = profile.version
        end,
    }

    controller:Apply()

    Test.falsy(applyOptions.retainRestorePoint)
    Test.equal(database.activeProfileID, dungeons.id)
    Test.equal(#database.snapshots, 0)
    Test.truthy(string.find(
        controller.notice.text,
        "without creating a Restore Point",
        1,
        true
    ))
end)

Test.run("suppresses the restored profile instead of the selected preview", function()
    local registry = namespace.Profiles.New()
    local leveling = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local dungeons = {
        id = "gnome-mage-dungeons-v1",
        title = "Gnome Mage Dungeons",
        version = 1,
    }
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)
    namespace.Profiles = registry

    local suppressedProfile
    namespace.Reconciler = {
        SuppressAfterUndo = function(profile)
            suppressedProfile = profile
            return true
        end,
    }
    local controller = setmetatable({
        database = {
            activeProfileID = leveling.id,
            selectedProfileID = dungeons.id,
        },
    }, {
        __index = namespace.UI,
    })

    local suppressed = controller:SuppressRestoredProfile({
        ok = true,
        presetID = leveling.id,
    })

    Test.truthy(suppressed)
    Test.equal(suppressedProfile, leveling)
end)

Test.run("opens copy text for the selected profile without changing it", function()
    local selected = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    namespace.Preset = selected
    namespace.ProfileCodec = {
        Export = function(profile)
            Test.equal(profile, selected)
            return "AUTOMOD_PROFILE_V1\nprofile text\nend"
        end,
    }

    local input = {
        text = "",
        SetText = function(self, text)
            self.text = text
        end,
        GetText = function(self)
            return self.text
        end,
        HighlightText = function(self)
            self.highlighted = true
        end,
        SetFocus = function(self)
            self.focused = true
        end,
        SetHeight = function() end,
    }
    local frame = {
        Show = function(self)
            self.shown = true
        end,
    }
    local status = {
        SetText = function(self, text)
            self.text = text
        end,
        SetTextColor = function() end,
    }
    local controller = setmetatable({
        profileTextInput = input,
        profileTextFrame = frame,
        profileTextStatus = status,
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })

    controller:ShowProfileText()

    Test.equal(
        input.text,
        "AUTOMOD_PROFILE_V1\nprofile text\nend"
    )
    Test.truthy(input.highlighted)
    Test.truthy(input.focused)
    Test.truthy(frame.shown)
    Test.truthy(string.find(status.text, "Copy", 1, true))
end)

Test.run("builds a copyable LLM prompt from live character context", function()
    local selected = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local context = {
        name = "Omamagadin",
        level = 10,
    }
    namespace.Preset = selected
    namespace.API = {
        CaptureCharacterContext = function()
            return context
        end,
    }
    namespace.ProfileCodec = {
        Export = function(profile)
            Test.equal(profile, selected)
            return "selected profile text"
        end,
    }
    namespace.LLMPrompt = {
        MAX_TEXT_LENGTH = 65535,
        Build = function(actualContext, profileText, profile)
            Test.equal(actualContext, context)
            Test.equal(profileText, "selected profile text")
            Test.equal(profile, selected)
            return "copyable LLM prompt"
        end,
    }

    local input = {
        SetText = function(self, text)
            self.text = text
        end,
        SetHeight = function() end,
        SetFocus = function(self)
            self.focused = true
        end,
        HighlightText = function(self)
            self.highlighted = true
        end,
    }
    local frame = {
        Show = function(self)
            self.shown = true
        end,
    }
    local status = {
        SetText = function(self, text)
            self.text = text
        end,
        SetTextColor = function() end,
    }
    local controller = setmetatable({
        profileTextInput = input,
        profileTextFrame = frame,
        profileTextStatus = status,
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })

    controller:ShowLLMPrompt()

    Test.equal(input.text, "copyable LLM prompt")
    Test.truthy(input.focused)
    Test.truthy(input.highlighted)
    Test.truthy(frame.shown)
    Test.truthy(string.find(
        status.text,
        "AutoMod sends nothing",
        1,
        true
    ))
end)

Test.run("validates a pasted profile and previews it before saving", function()
    local existing = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
        description = "Solo leveling.",
        usageNotes = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }
    local draft = {
        id = existing.id,
        title = "Gnome Mage PvP",
        version = 7,
        description = "PvP controls.",
        usageNotes = {
            "Use Frostbolt to keep enemies at range.",
        },
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }
    local registry = namespace.Profiles.New()
    registry:Register(existing, { default = true })
    namespace.Profiles = registry
    namespace.ProfileCodec = {
        Decode = function(text, planner)
            Test.equal(text, "pasted profile text")
            Test.equal(planner, namespace.Planner)
            return {
                ok = true,
                profile = draft,
            }
        end,
    }

    local function control(text)
        return {
            text = text or "",
            shown = true,
            enabled = true,
            SetText = function(self, value)
                self.text = value
            end,
            GetText = function(self)
                return self.text
            end,
            SetTextColor = function() end,
            SetHeight = function() end,
            SetColorTexture = function() end,
            SetFocus = function(self)
                self.focused = true
            end,
            HighlightText = function(self)
                self.highlighted = true
            end,
            ClearFocus = function(self)
                self.focused = false
            end,
            Show = function(self)
                self.shown = true
            end,
            Hide = function(self)
                self.shown = false
            end,
            Enable = function(self)
                self.enabled = true
            end,
            Disable = function(self)
                self.enabled = false
            end,
        }
    end

    local input = control("pasted profile text")
    local primary = control()
    local controller = setmetatable({
        profileBuilderStep = 2,
        profileTextInput = input,
        profileTextFrame = control(),
        profileTextProgress = control(),
        profileTextStepTitle = control(),
        profileTextInstructions = control(),
        profileTextStatus = control(),
        profileTextExportButton = control(),
        profileTextPromptButton = control(),
        profileTextBackButton = control(),
        profileTextPrimaryButton = primary,
        profileTextProgressSegments = {
            control(),
            control(),
            control(),
        },
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })

    controller:ValidateProfileBuilderText()

    Test.equal(controller.profileBuilderStep, 3)
    Test.equal(controller.profileBuilderDraftText, "pasted profile text")
    Test.equal(controller.profileBuilderDraftProfile, draft)
    Test.equal(controller.profileBuilderDraftReview.operation, "replace")
    Test.equal(primary.text, "Replace Profile")
    Test.truthy(string.find(
        input.text,
        "REPLACE EXISTING PROFILE",
        1,
        true
    ))
    Test.equal(registry:Get(existing.id), existing)
end)

Test.run("saves a validated new profile as a preview and not as character changes", function()
    local existing = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local draft = {
        id = "gnome-mage-pvp-v1",
        title = "Gnome Mage PvP",
        version = 1,
        description = "PvP controls.",
        usageNotes = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }
    local registry = namespace.Profiles.New()
    registry:Register(existing, { default = true })
    namespace.Profiles = registry
    namespace.Preset = existing
    namespace.ProfileCodec = {
        Import = function(text, database, targetRegistry, planner)
            Test.equal(text, "validated profile text")
            Test.equal(planner, namespace.Planner)
            targetRegistry:Register(draft)
            database.importedProfiles = { draft }
            return {
                ok = true,
                profile = draft,
                replaced = false,
                versionAdjusted = false,
            }
        end,
        Export = function()
            return "normalized profile"
        end,
    }

    local function control()
        return {
            text = "",
            shown = true,
            SetText = function(self, value)
                self.text = value
            end,
            SetTextColor = function() end,
            SetHeight = function() end,
            SetColorTexture = function() end,
            ClearFocus = function() end,
            Enable = function() end,
            Disable = function() end,
            Show = function(self)
                self.shown = true
            end,
            Hide = function(self)
                self.shown = false
            end,
        }
    end

    local input = control()
    local primary = control()
    local database = {
        activeProfileID = existing.id,
        selectedProfileID = existing.id,
    }
    local controller = setmetatable({
        currentProfileMatch = existing,
        database = database,
        profileBuilderStep = 3,
        profileBuilderDraftText = "validated profile text",
        profileBuilderDraftProfile = draft,
        profileBuilderDraftReview = {
            operation = "import",
            actionLabel = "Import New Profile",
        },
        profileTextInput = input,
        profileTextFrame = control(),
        profileTextProgress = control(),
        profileTextStepTitle = control(),
        profileTextInstructions = control(),
        profileTextStatus = control(),
        profileTextExportButton = control(),
        profileTextPromptButton = control(),
        profileTextBackButton = control(),
        profileTextPrimaryButton = primary,
        profileTextProgressSegments = {
            control(),
            control(),
            control(),
        },
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function() end

    controller:SaveProfileBuilderDraft()

    Test.equal(controller.profileBuilderStep, "saved")
    Test.equal(namespace.Preset, draft)
    Test.equal(database.activeProfileID, existing.id)
    Test.equal(database.selectedProfileID, draft.id)
    Test.equal(primary.text, "Return to Profiles")
    Test.truthy(string.find(input.text, "SAVED", 1, true))
    Test.truthy(string.find(
        input.text,
        "Your character has not changed",
        1,
        true
    ))
end)

Test.run("imports a new profile as a preview without replacing one", function()
    local registry = namespace.Profiles.New()
    local leveling = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    registry:Register(leveling, { default = true })
    namespace.Profiles = registry
    namespace.Preset = leveling
    local imported = {
        id = "gnome-mage-farming-v1",
        title = "Gnome Mage Farming",
        version = 1,
    }
    namespace.ProfileCodec = {
        Import = function(text, database, targetRegistry, planner)
            Test.equal(text, "pasted profile text")
            Test.equal(targetRegistry, registry)
            Test.equal(planner, namespace.Planner)
            targetRegistry:Register(imported)
            database.importedProfiles = { imported }
            return {
                ok = true,
                profile = imported,
                replaced = false,
                versionAdjusted = false,
            }
        end,
        Export = function()
            return "normalized imported profile"
        end,
    }

    local input = {
        GetText = function()
            return "pasted profile text"
        end,
        SetText = function(self, text)
            self.text = text
        end,
        SetHeight = function() end,
    }
    local status = {
        SetText = function(self, text)
            self.text = text
        end,
        SetTextColor = function() end,
    }
    local refreshed = false
    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = leveling.id,
    }
    local controller = setmetatable({
        currentProfileMatch = leveling,
        database = database,
        profileTextInput = input,
        profileTextStatus = status,
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        refreshed = true
    end

    controller:ImportProfileText()

    Test.truthy(refreshed)
    Test.equal(namespace.Preset, imported)
    Test.equal(database.selectedProfileID, imported.id)
    Test.falsy(database.profileTransitionSource)
    Test.truthy(string.find(status.text, "Imported", 1, true))
    Test.truthy(string.find(
        controller.notice.text,
        "preview",
        1,
        true
    ))
end)

Test.run("requires confirmation before replacing a profile", function()
    local registry = namespace.Profiles.New()
    local leveling = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local replacement = {
        id = leveling.id,
        title = "My Gnome Mage Leveling",
        version = 7,
    }
    registry:Register(leveling, { default = true })
    namespace.Profiles = registry
    namespace.Preset = leveling

    local replaceCalls = 0
    namespace.ProfileCodec = {
        Decode = function(text, planner)
            Test.equal(text, "replacement profile text")
            Test.equal(planner, namespace.Planner)
            return {
                ok = true,
                profile = replacement,
            }
        end,
        Replace = function(text, database, targetRegistry, planner)
            replaceCalls = replaceCalls + 1
            Test.equal(text, "replacement profile text")
            Test.equal(targetRegistry, registry)
            Test.equal(planner, namespace.Planner)
            targetRegistry:Replace(replacement)
            database.importedProfiles = { replacement }
            return {
                ok = true,
                profile = replacement,
                replaced = true,
                versionAdjusted = false,
            }
        end,
        Export = function()
            return "normalized replacement profile"
        end,
    }

    local input = {
        GetText = function()
            return "replacement profile text"
        end,
        SetText = function(self, text)
            self.text = text
        end,
        SetHeight = function() end,
    }
    local status = {
        SetText = function(self, text)
            self.text = text
        end,
        SetTextColor = function() end,
    }
    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = leveling.id,
    }
    local refreshed = false
    local controller = setmetatable({
        currentProfileMatch = leveling,
        database = database,
        profileTextInput = input,
        profileTextStatus = status,
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        refreshed = true
    end

    local popup
    StaticPopup_Show = function(key, title)
        popup = {
            key = key,
            title = title,
        }
    end

    controller:RequestReplaceProfileText()

    Test.equal(replaceCalls, 0)
    Test.equal(popup.key, "AUTOMOD_REPLACE_PROFILE")
    Test.equal(popup.title, replacement.title)
    Test.equal(
        controller.pendingProfileReplacementText,
        "replacement profile text"
    )

    controller:ConfirmReplaceProfileText()

    Test.equal(replaceCalls, 1)
    Test.truthy(refreshed)
    Test.equal(namespace.Preset, replacement)
    Test.equal(database.selectedProfileID, replacement.id)
    Test.equal(database.profileTransitionSource, leveling)
    Test.truthy(string.find(status.text, "Replaced", 1, true))
end)

Test.run("previews the full selected snapshot name notes and restore state", function()
    local fullName = "Before a very long control iteration with every detail visible"
    local fullNotes = table.concat({
        "Open with Frostbolt from range.",
        "Use Frost Nova if two enemies reach you.",
        "Sheep the mouseover target with Shift plus Mouse Button 4.",
    }, " ")
    local preview = namespace.UI.SnapshotPreview({
        name = fullName,
        notes = fullNotes,
        needsBindingSave = true,
        entries = {
            {
                category = "macros",
                change = { name = "PolyMouse" },
                before = {
                    exists = true,
                    body = "#showtooltip Polymorph\n/cast [@mouseover,harm,nodead][] Polymorph",
                },
            },
            {
                category = "actions",
                change = { slot = 5 },
                before = {
                    kind = "spell",
                    name = "Polymorph",
                },
            },
            {
                category = "bindings",
                change = { key = "SHIFT-BUTTON4" },
                before = "ACTIONBUTTON3",
            },
            {
                category = "cvars",
                change = { name = "alwaysShowActionBars" },
                before = "0",
            },
        },
    })

    Test.equal(preview.name, fullName)
    Test.equal(preview.notes, fullNotes)
    Test.equal(
        preview.changes[1],
        'Macro "PolyMouse" → restore:\n'
            .. "#showtooltip Polymorph\n"
            .. "/cast [@mouseover,harm,nodead][] Polymorph"
    )
    Test.equal(preview.changes[2], "Action slot 5 → Polymorph")
    Test.equal(
        preview.changes[3],
        "Shift+Mouse Button 4 → Action slot 3"
    )
    Test.equal(
        preview.changes[4],
        "Always show action bars → Off"
    )
    Test.equal(
        preview.changes[5],
        "Save the restored keybindings"
    )
end)

Test.run("selecting a restore point opens its dedicated details window", function()
    local mainRefreshed = false
    local detailsRefreshed = false
    local detailsShown = false
    local controller = setmetatable({
        detailsFrame = {
            Show = function()
                detailsShown = true
            end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        mainRefreshed = true
    end
    controller.RefreshSnapshotDetails = function()
        detailsRefreshed = true
    end

    controller:SelectSnapshot(42)

    Test.equal(controller.selectedSnapshotID, 42)
    Test.truthy(mainRefreshed)
    Test.truthy(detailsRefreshed)
    Test.truthy(detailsShown)
end)

Test.run("expands the dedicated notes editor for complete long notes", function()
    Test.equal(namespace.UI.NotesEditorHeight("Short note."), 96)
    Test.truthy(
        namespace.UI.NotesEditorHeight(string.rep("Long notes ", 50)) > 96
    )
end)

Test.run("describes practical setup usage notes", function()
    local rows = namespace.UI.UsageNoteRows({
        "Use 1 for your efficient pull.",
        "Use Mouse 4 to sheep a mouseover target.",
    })

    Test.equal(rows[1], "• Use 1 for your efficient pull.")
    Test.equal(rows[2], "• Use Mouse 4 to sheep a mouseover target.")
end)

Test.run("previews an LLM profile draft before saving it", function()
    local existing = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
        description = "Solo leveling.",
        usageNotes = {
            "Open with Frostbolt.",
        },
        macros = {
            {
                name = "FireBlast",
                icon = 134400,
                body = "#showtooltip Fire Blast\n/cast Fire Blast",
                perCharacter = true,
            },
        },
        actions = {
            {
                slot = 1,
                kind = "spell",
                name = "Frostbolt",
            },
        },
        bindings = {
            {
                slot = 1,
                key = "BUTTON5",
            },
        },
        cvars = {},
    }
    local draft = {
        id = existing.id,
        title = "Gnome Mage PvP",
        version = 7,
        description = "Battleground and world PvP.",
        usageNotes = {
            "Open with Frostbolt, then kite.",
            "Use R on a hostile mouseover to Polymorph.",
        },
        macros = {
            {
                name = "FireBlast",
                icon = 134400,
                body = "#showtooltip Fire Blast\n/stopcasting\n/cast Fire Blast",
                perCharacter = true,
            },
        },
        actions = {
            {
                slot = 1,
                kind = "spell",
                name = "Frostbolt",
            },
        },
        bindings = {
            {
                slot = 1,
                key = "BUTTON5",
            },
        },
        cvars = {},
    }

    local review = namespace.UI.ProfileDraftReview(draft, existing)

    Test.equal(review.operation, "replace")
    Test.equal(review.actionLabel, "Replace Profile")
    Test.truthy(string.find(
        review.text,
        "REPLACE EXISTING PROFILE",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Gnome Mage Leveling v6",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        'Macro "FireBlast" changed',
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "/stopcasting",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Open with Frostbolt, then kite.",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Mouse Button 5",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Nothing changes on your character until Apply Profile",
        1,
        true
    ))
end)

Test.run("labels a new LLM profile draft as an import", function()
    local draft = {
        id = "gnome-mage-pvp-v1",
        title = "Gnome Mage PvP",
        version = 1,
        description = "PvP controls.",
        usageNotes = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }

    local review = namespace.UI.ProfileDraftReview(draft)

    Test.equal(review.operation, "import")
    Test.equal(review.actionLabel, "Import New Profile")
    Test.truthy(string.find(
        review.text,
        "IMPORT NEW PROFILE",
        1,
        true
    ))
end)

Test.run("previews all twelve main action bar slots", function()
    local preview = namespace.UI.ActionPreview({
        actions = {
            {
                slot = 3,
                name = "Fireball",
            },
            {
                slot = 11,
                name = "FrostNova",
                label = "Frost Nova",
            },
        },
    })

    Test.truthy(string.find(preview, "[3 Fireball]", 1, true))
    Test.truthy(string.find(preview, "[11 Frost Nova]", 1, true))
    Test.truthy(string.find(preview, "[12 —]", 1, true))
end)

Test.run("initializes the history controls with basic WoW frame APIs", function()
    local widget
    widget = function()
        local value = {
            shown = true,
            text = "",
        }
        return setmetatable(value, {
            __index = function(_, method)
                if method == "CreateFontString"
                    or method == "CreateTexture"
                then
                    return function()
                        return widget()
                    end
                elseif method == "GetStringHeight" then
                    return function()
                        return 16
                    end
                elseif method == "IsShown" then
                    return function(self)
                        return self.shown
                    end
                elseif method == "HasFocus" then
                    return function()
                        return false
                    end
                elseif method == "GetText" then
                    return function(self)
                        return self.text
                    end
                elseif method == "SetText" then
                    return function(self, text)
                        self.text = text
                    end
                elseif method == "Show" then
                    return function(self)
                        self.shown = true
                    end
                elseif method == "Hide" then
                    return function(self)
                        self.shown = false
                    end
                end

                return function() end
            end,
        })
    end

    UIParent = widget()
    UISpecialFrames = {}
    StaticPopupDialogs = {}
    GameFontHighlightSmall = widget()
    _G.GameFontHighlightSmall = GameFontHighlightSmall
    CreateFrame = function()
        local frame = widget()
        frame.TitleText = widget()
        return frame
    end

    local leveling = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 4,
        usageNotes = {
            "Use 1 for Frostbolt.",
        },
        actions = {},
    }
    local dungeons = {
        id = "gnome-mage-dungeons-v1",
        title = "Gnome Mage Dungeons",
        version = 1,
        usageNotes = {
            "Let the tank establish threat.",
        },
        actions = {},
    }
    local registry = namespace.Profiles.New()
    registry:Register(leveling, { default = true })
    registry:Register(dungeons)
    namespace.Profiles = registry
    namespace.Preset = leveling
    namespace.API = {
        CaptureState = function()
            return {}
        end,
        IsInCombat = function()
            return false
        end,
    }
    namespace.Planner = {
        BuildPlan = function()
            return {
                errors = {},
                totalChanges = 0,
                macros = {},
                actions = {},
                bindings = {},
                cvars = {},
                skipped = {},
            }
        end,
    }

    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = leveling.id,
        nextSnapshotID = 2,
        snapshots = {
            {
                id = 1,
                name = "Before level 10 controls",
                notes = "Use the mouse buttons for Frostbolt and Fire Blast.",
                timestamp = 12345,
                entries = {
                    {
                        category = "bindings",
                        change = { key = "BUTTON4" },
                        before = "ACTIONBUTTON3",
                    },
                },
            },
        },
    }
    namespace.UI:Initialize(database)
    namespace.UI:Refresh()

    Test.truthy(namespace.UI.selectedProfileBackground)
    Test.truthy(namespace.UI.selectedProfileBackground:IsShown())
    Test.truthy(namespace.UI.selectedProfileTopBorder)
    Test.truthy(namespace.UI.selectedProfileTopBorder:IsShown())
    Test.truthy(namespace.UI.selectedProfileBottomBorder)
    Test.truthy(namespace.UI.selectedProfileBottomBorder:IsShown())

    namespace.UI:SetMode("history")

    Test.truthy(namespace.UI.frame)
    Test.falsy(namespace.UI.selectedProfileBackground:IsShown())
    Test.falsy(namespace.UI.selectedProfileTopBorder:IsShown())
    Test.falsy(namespace.UI.selectedProfileBottomBorder:IsShown())
    Test.truthy(namespace.UI.historyTab)
    Test.equal(namespace.UI.setupTab.text, "Profiles · 2")
    Test.equal(namespace.UI.historyTab.text, "Restore Points · 1")
    Test.truthy(namespace.UI.detailsFrame)
    Test.truthy(namespace.UI.detailsNameInput)
    Test.truthy(namespace.UI.detailsNotesInput)
    Test.truthy(namespace.UI.detailsChangesContent)
    Test.truthy(namespace.UI.detailsRestoreButton)
    Test.truthy(namespace.UI.profileTextButton)
    Test.truthy(namespace.UI.profileTextFrame)
    Test.truthy(namespace.UI.profileTextInput)
    Test.truthy(namespace.UI.profileTextImportButton)
    Test.equal(
        namespace.UI.profileTextImportButton.text,
        "Back"
    )
    Test.truthy(namespace.UI.profileTextReplaceButton)
    Test.equal(
        namespace.UI.profileTextReplaceButton.text,
        "I've Copied It"
    )
    Test.truthy(namespace.UI.profileTextPromptButton)
    Test.equal(
        namespace.UI.profileTextPromptButton.text,
        "LLM Request"
    )
    Test.equal(namespace.UI.profileTextButton.text, "Build Profile")
    Test.equal(#namespace.UI.profileRows, 2)
    Test.equal(namespace.UI.selectedSnapshotID, 1)
    namespace.UI:SelectSnapshot(1)
    Test.truthy(namespace.UI.detailsFrame:IsShown())
    Test.truthy(StaticPopupDialogs.AUTOMOD_RESTORE_SNAPSHOT)
    Test.truthy(StaticPopupDialogs.AUTOMOD_DELETE_SNAPSHOT)
    Test.truthy(StaticPopupDialogs.AUTOMOD_REPLACE_PROFILE)
    Test.equal(
        StaticPopupDialogs.AUTOMOD_REPLACE_PROFILE.button1,
        "Replace Profile"
    )
end)

Test.finish()
