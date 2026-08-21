local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/History.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/ProfileCodec.lua"))("AutoMod", namespace)
local actualProfileCodec = namespace.ProfileCodec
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

Test.run("profile deletion supports built-in active and custom profiles", function()
    local builtIn = {
        id = "gnome-mage-leveling-v1",
    }
    local custom = {
        id = "gnome-mage-pvp-v1",
    }
    local registry = {
        IsBuiltIn = function(_, profileID)
            return profileID == builtIn.id
        end,
        IsOverride = function(_, profileID)
            return profileID == builtIn.id and builtIn.overridden
        end,
        All = function()
            return {
                builtIn,
                custom,
            }
        end,
    }
    local database = {
        activeProfileID = builtIn.id,
        importedProfiles = {
            custom,
        },
    }

    local builtInState = namespace.UI.ProfileDeleteAvailability(
        builtIn,
        database,
        registry
    )
    Test.truthy(builtInState.enabled)
    Test.equal(builtInState.label, "Delete Profile")

    builtIn.overridden = true
    local overrideState = namespace.UI.ProfileResetAvailability(
        builtIn,
        registry
    )
    Test.truthy(overrideState.enabled)
    Test.truthy(overrideState.visible)
    Test.equal(overrideState.label, "Reset Built-in")

    database.activeProfileID = custom.id
    local activeState = namespace.UI.ProfileDeleteAvailability(
        custom,
        database,
        registry
    )
    Test.truthy(activeState.enabled)

    database.activeProfileID = builtIn.id
    local customState = namespace.UI.ProfileDeleteAvailability(
        custom,
        database,
        registry
    )
    Test.truthy(customState.enabled)
    Test.equal(customState.reason, "")

    registry.All = function()
        return {
            builtIn,
        }
    end
    local lastState = namespace.UI.ProfileDeleteAvailability(
        builtIn,
        database,
        registry
    )
    Test.falsy(lastState.enabled)
    Test.truthy(string.find(
        lastState.reason,
        "last profile",
        1,
        true
    ))
end)

Test.run("a bundled override offers separate reset and delete confirmations", function()
    local previousRegistry = namespace.Profiles
    local bundled = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local replacement = {
        id = bundled.id,
        title = "My Gnome Mage Leveling",
        version = 7,
    }
    local registry = namespace.Profiles.New()
    registry:Register(bundled, {
        default = true,
        builtIn = true,
    })
    registry:Register({
        id = "gnome-mage-dungeons-v1",
        title = "Gnome Mage Dungeons",
        version = 1,
    }, {
        builtIn = true,
    })
    registry:Replace(replacement)
    namespace.Profiles = registry
    local database = {
        activeProfileID = bundled.id,
        selectedProfileID = bundled.id,
        importedProfiles = {
            replacement,
        },
    }
    local controller = setmetatable({
        database = database,
        profileTextStatus = {
            SetText = function() end,
            SetTextColor = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    local popup
    StaticPopup_Show = function(key, title)
        popup = {
            key = key,
            title = title,
        }
    end

    controller:RequestResetBuiltIn()

    Test.equal(popup.key, "AUTOMOD_RESET_BUILTIN_PROFILE")
    Test.equal(popup.title, replacement.title)
    Test.equal(controller.pendingProfileResetID, bundled.id)

    controller:RequestDeleteProfile()

    Test.equal(popup.key, "AUTOMOD_DELETE_PROFILE")
    Test.equal(popup.title, replacement.title)
    Test.equal(controller.pendingProfileDeletionID, bundled.id)
    namespace.Profiles = previousRegistry
end)

Test.run("delete confirmation selects the fallback without applying controls", function()
    local previousCodec = namespace.ProfileCodec
    local deleted = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
    }
    local fallback = {
        id = "gnome-mage-dungeons-v1",
        title = "Gnome Mage Dungeons",
    }
    namespace.ProfileCodec = {
        Delete = function(profileID, database, registry)
            Test.equal(profileID, deleted.id)
            Test.equal(database.marker, "database")
            Test.equal(registry, namespace.Profiles)
            return {
                ok = true,
                profile = deleted,
                selected = fallback,
                builtIn = true,
            }
        end,
    }
    local refreshed = false
    local managerShown = false
    local statusText
    local controller = setmetatable({
        database = {
            marker = "database",
        },
        pendingProfileDeletionID = deleted.id,
        profileTextStatus = {
            SetText = function(_, text)
                statusText = text
            end,
            SetTextColor = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        refreshed = true
    end
    controller.ShowProfileText = function()
        managerShown = true
    end

    controller:ConfirmDeleteProfile()

    Test.falsy(controller.pendingProfileDeletionID)
    Test.equal(namespace.Preset, fallback)
    Test.truthy(refreshed)
    Test.truthy(managerShown)
    Test.truthy(string.find(
        controller.notice.text,
        "selected for review",
        1,
        true
    ))
    Test.equal(statusText, controller.notice.text)
    namespace.ProfileCodec = previousCodec
end)

Test.run("reset confirmation restores the bundled profile definition", function()
    local previousCodec = namespace.ProfileCodec
    local replacement = {
        id = "gnome-mage-leveling-v1",
        title = "My Gnome Mage Leveling",
    }
    local bundled = {
        id = replacement.id,
        title = "Gnome Mage Leveling",
    }
    namespace.ProfileCodec = {
        ResetBuiltIn = function(profileID, database, registry)
            Test.equal(profileID, replacement.id)
            Test.equal(database.marker, "database")
            Test.equal(registry, namespace.Profiles)
            return {
                ok = true,
                profile = replacement,
                selected = bundled,
                reset = true,
            }
        end,
    }
    local refreshed = false
    local managerShown = false
    local controller = setmetatable({
        database = {
            marker = "database",
        },
        pendingProfileResetID = replacement.id,
        profileTextStatus = {
            SetText = function() end,
            SetTextColor = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        refreshed = true
    end
    controller.ShowProfileText = function()
        managerShown = true
    end

    controller:ConfirmResetBuiltIn()

    Test.falsy(controller.pendingProfileResetID)
    Test.equal(namespace.Preset, bundled)
    Test.truthy(refreshed)
    Test.truthy(managerShown)
    Test.truthy(string.find(
        controller.notice.text,
        "built-in version",
        1,
        true
    ))
    namespace.ProfileCodec = previousCodec
end)

Test.run("create and replace drafts must target the requested profile operation", function()
    local selected = {
        id = "gnome-mage-leveling-v1",
    }
    local registry = {
        Get = function(_, profileID)
            if profileID == selected.id then
                return selected
            end
        end,
    }

    local duplicateError = namespace.UI.ProfileDraftTargetError(
        "create",
        selected,
        selected,
        registry
    )
    Test.truthy(string.find(
        duplicateError,
        "already exists",
        1,
        true
    ))

    local replacementError = namespace.UI.ProfileDraftTargetError(
        "replace",
        { id = "gnome-mage-pvp-v1" },
        selected,
        registry
    )
    Test.truthy(string.find(
        replacementError,
        selected.id,
        1,
        true
    ))

    Test.falsy(namespace.UI.ProfileDraftTargetError(
        "replace",
        { id = selected.id },
        selected,
        registry
    ))
end)

Test.run("replacement drafts can advance the profile family id", function()
    local selected = {
        id = "omapaladin-hardcore-duo-v1",
    }
    local registry = {
        IsAvailable = function()
            return true
        end,
    }

    Test.falsy(namespace.UI.ProfileDraftTargetError(
        "replace",
        { id = "omapaladin-hardcore-duo-v3" },
        selected,
        registry
    ))
end)

Test.run("profile rows show one stable identity without a version label", function()
    Test.equal(
        namespace.UI.ProfileRowMetadata({
            id = "omapaladin-hardcore-duo-v3",
            version = 1,
        }, "Available", false),
        "ID: omapaladin-hardcore-duo-v3 · Available"
    )
end)

Test.run("apply requests all profile values before changing controls", function()
    local profile = {
        id = "hunter-group",
        title = "Hunter Group",
        version = 1,
        variables = {
            { name = "tank", label = "Tank name", kind = "player" },
            { name = "healer", label = "Healer name", kind = "player" },
        },
    }
    namespace.Preset = profile
    namespace.API = {
        IsInCombat = function()
            return false
        end,
    }
    namespace.History.GetRecovery = function()
        return nil
    end
    local opened
    local controller = setmetatable({
        database = {},
        plan = { errors = {}, totalChanges = 1 },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function() end
    controller.OpenProfileVariables = function(_, actualProfile)
        opened = actualProfile
    end

    controller:Apply()

    Test.equal(opened, profile)
end)

Test.run("rejects a draft for a different character", function()
    local registry = namespace.Profiles.New()
    registry:SetCharacter({
        class = "PALADIN",
        race = "Human",
    })
    local errorMessage = namespace.UI.ProfileDraftTargetError(
        "create",
        {
            id = "gnome-mage-leveling-v1",
            title = "Gnome Mage Leveling",
            version = 1,
            requirements = {
                class = "MAGE",
                race = "Gnome",
            },
        },
        nil,
        registry
    )

    Test.truthy(string.find(
        errorMessage,
        "does not match this character",
        1,
        true
    ))
end)

Test.run("labels only the applied profile revision as active", function()
    local profile = {
        id = "gnome-mage-leveling-v1",
        version = 7,
    }
    local database = {
        activeProfileID = profile.id,
        lastAppliedPresetID = profile.id,
        lastAppliedPresetVersion = 6,
    }

    Test.equal(
        namespace.UI.ProfileRevisionState(profile, database),
        "Preview"
    )

    database.lastAppliedPresetVersion = profile.version
    Test.equal(
        namespace.UI.ProfileRevisionState(profile, database),
        "Active"
    )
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
        "Aug 03, 2:15 PM · 1 change · Gnome Mage Dungeons"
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
    local detailsRefreshed = false
    local detailsShown = false
    local controller = setmetatable({
        database = {
            activeProfileID = leveling.id,
            selectedProfileID = leveling.id,
        },
        profileDetailsFrame = {
            Show = function()
                detailsShown = true
            end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function()
        refreshed = true
    end
    controller.RefreshProfileDetails = function()
        detailsRefreshed = true
    end

    controller:SelectProfile(dungeons.id)

    Test.truthy(refreshed)
    Test.truthy(detailsRefreshed)
    Test.truthy(detailsShown)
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

Test.run("create profile raises its paste window above the main UI", function()
    local shown = false
    local raised = false
    local beganCreate = false
    local controller = setmetatable({
        profileTextFrame = {
            Show = function()
                shown = true
            end,
            Raise = function()
                raised = true
            end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.BeginProfileCreate = function()
        beganCreate = true
    end

    controller:OpenNewProfile()

    Test.truthy(shown)
    Test.truthy(raised)
    Test.truthy(beganCreate)
end)

Test.run("cancelling new profile closes it instead of opening manage profile", function()
    local hidden = false
    local focusCleared = false
    local controller = setmetatable({
        profileManagerMode = "create",
        profileManagerDraftText = "draft text",
        profileManagerDraftProfile = {
            id = "draft",
        },
        profileManagerDraftReview = {
            text = "draft review",
        },
        profileTextFrame = {
            Hide = function()
                hidden = true
            end,
        },
        profileTextInput = {
            ClearFocus = function()
                focusCleared = true
            end,
        },
    }, {
        __index = namespace.UI,
    })

    controller:CancelProfileManagerEdit()

    Test.truthy(hidden)
    Test.truthy(focusCleared)
    Test.equal(controller.profileManagerMode, "view")
    Test.falsy(controller.profileManagerDraftText)
    Test.falsy(controller.profileManagerDraftProfile)
    Test.falsy(controller.profileManagerDraftReview)
end)

Test.run("setup primary action opens new profile instead of applying", function()
    local openedNew = false
    local applied = false
    local controller = setmetatable({
        mode = "setup",
    }, {
        __index = namespace.UI,
    })
    controller.OpenNewProfile = function()
        openedNew = true
    end
    controller.Apply = function()
        applied = true
    end

    controller:PrimaryAction()

    Test.truthy(openedNew)
    Test.falsy(applied)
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

Test.run("shows profile text without stealing focus until copy", function()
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
        HighlightText = function(self, first, last)
            self.highlighted = not (first == 0 and last == 0)
        end,
        SetFocus = function(self)
            self.focused = true
        end,
        ClearFocus = function(self)
            self.focused = false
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

    controller:ShowProfileText(true)

    Test.equal(
        input.text,
        "AUTOMOD_PROFILE_V1\nprofile text\nend"
    )
    Test.truthy(input.highlighted)
    Test.truthy(input.focused)
    Test.truthy(frame.shown)

    controller:ShowProfileText(false)

    Test.falsy(input.highlighted)
    Test.falsy(input.focused)
    Test.truthy(string.find(status.text, "Copy Profile", 1, true))
end)

Test.run("opening the profile manager does not request text focus", function()
    local requestedSelection
    local controller = setmetatable({
        profileTextFrame = {
            Show = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.ShowProfileText = function(_, selectAll)
        requestedSelection = selectAll
    end

    controller:OpenProfileManager()

    Test.equal(requestedSelection, false)
end)

Test.run("opens the LLM prompt separately without replacing the profile draft", function()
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
        MAX_GLOBAL_INSTRUCTIONS_LENGTH = 8000,
        Build = function(
            actualContext,
            profileText,
            profile,
            operation,
            globalInstructions
        )
            Test.equal(actualContext, context)
            Test.equal(profileText, "selected profile text")
            Test.equal(profile, selected)
            Test.equal(operation, "create")
            Test.equal(
                globalInstructions,
                "I prefer mouse buttons for utility actions."
            )
            return "copyable LLM prompt"
        end,
    }

    local draftInput = {
        text = "draft profile stays here",
    }
    local promptInput = {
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
        ClearFocus = function(self)
            self.focused = false
        end,
    }
    local promptFrame = {
        Show = function(self)
            self.shown = true
        end,
        Hide = function(self)
            self.shown = false
        end,
    }
    local promptStatus = {
        SetText = function(self, text)
            self.text = text
        end,
        SetTextColor = function() end,
    }
    local promptSelectButton = {
        Enable = function(self)
            self.enabled = true
        end,
        Disable = function(self)
            self.enabled = false
        end,
    }
    local controller = setmetatable({
        profileTextInput = draftInput,
        promptTextInput = promptInput,
        promptFrame = promptFrame,
        promptStatus = promptStatus,
        promptSelectButton = promptSelectButton,
        profileManagerMode = "create",
        globalDatabase = {
            llmInstructions =
                "I prefer mouse buttons for utility actions.",
        },
        promptTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })

    controller:ShowLLMPrompt()

    Test.equal(draftInput.text, "draft profile stays here")
    Test.equal(controller.profileManagerMode, "create")
    Test.equal(promptInput.text, "copyable LLM prompt")
    Test.truthy(promptInput.focused)
    Test.truthy(promptInput.highlighted)
    Test.truthy(promptFrame.shown)
    Test.truthy(promptSelectButton.enabled)
    Test.truthy(string.find(
        promptStatus.text,
        "AutoMod sends nothing",
        1,
        true
    ))

    controller:CloseLLMPrompt()

    Test.falsy(promptInput.focused)
    Test.falsy(promptFrame.shown)
    Test.equal(draftInput.text, "draft profile stays here")

    namespace.API.CaptureCharacterContext = function()
        error("character context unavailable")
    end
    controller:ShowLLMPrompt()

    Test.equal(promptInput.text, "")
    Test.falsy(promptSelectButton.enabled)
    Test.truthy(string.find(
        promptStatus.text,
        "Could not read this character",
        1,
        true
    ))
    Test.equal(draftInput.text, "draft profile stays here")

    namespace.Preset = nil
    namespace.API.CaptureCharacterContext = function()
        return context
    end
    namespace.ProfileCodec.Export = function()
        error("no profile should be exported")
    end
    namespace.LLMPrompt.Build = function(
        actualContext,
        profileText,
        profile,
        operation,
        globalInstructions
    )
        Test.equal(actualContext, context)
        Test.falsy(profileText)
        Test.falsy(profile)
        Test.equal(operation, "create")
        Test.equal(
            globalInstructions,
            "I prefer mouse buttons for utility actions."
        )
        return "first-profile LLM prompt"
    end

    controller:ShowLLMPrompt()

    Test.equal(promptInput.text, "first-profile LLM prompt")
    Test.truthy(promptSelectButton.enabled)
end)

Test.run("edits account-wide instructions and refreshes the prompt", function()
    local input = {
        text = "",
        SetText = function(self, text)
            self.text = text
        end,
        GetText = function(self)
            return self.text
        end,
        SetFocus = function(self)
            self.focused = true
        end,
        ClearFocus = function(self)
            self.focused = false
        end,
    }
    local frame = {
        Show = function(self)
            self.shown = true
        end,
        Hide = function(self)
            self.shown = false
        end,
    }
    local promptFrame = {
        IsShown = function()
            return true
        end,
    }
    local refreshed = 0
    local controller = setmetatable({
        globalDatabase = {
            llmInstructions = "Keep movement keys unchanged.",
        },
        globalInstructionsInput = input,
        globalInstructionsFrame = frame,
        promptFrame = promptFrame,
    }, {
        __index = namespace.UI,
    })
    controller.ShowLLMPrompt = function()
        refreshed = refreshed + 1
    end

    controller:ShowGlobalInstructions()

    Test.equal(input.text, "Keep movement keys unchanged.")
    Test.truthy(input.focused)
    Test.truthy(frame.shown)

    input.text = table.concat({
        "Keep movement keys unchanged.",
        "Use mouse buttons for utility actions.",
    }, "\n")
    controller:SaveGlobalInstructions()

    Test.equal(
        controller.globalDatabase.llmInstructions,
        input.text
    )
    Test.falsy(input.focused)
    Test.falsy(frame.shown)
    Test.equal(refreshed, 1)
end)

Test.run("create shows a prominent inline parse error without leaving the editor", function()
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
    local registry = namespace.Profiles.New()
    registry:Register(existing, { default = true })
    namespace.Profiles = registry
    namespace.ProfileCodec = {
        Decode = function(text, planner)
            Test.equal(
                text,
                "AUTOMOD_PROFILE_V1\nprofilegnome-mage-dungeon-v1\nend"
            )
            Test.equal(planner, namespace.Planner)
            return {
                ok = false,
                error = "Line 2: copied profile fields have no field separators. Use the exact <TAB> token between fields.",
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
            SetTextColor = function(self, ...)
                self.color = { ... }
            end,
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

    local input = control(
        "AUTOMOD_PROFILE_V1\nprofilegnome-mage-dungeon-v1\nend"
    )
    local primary = control()
    primary:SetText("Validate Profile")
    local status = control()
    local controller = setmetatable({
        profileManagerMode = "create",
        profileTextInput = input,
        profileTextFrame = control(),
        profileManagerHeading = control(),
        profileTextInstructions = control(),
        profileTextStatus = status,
        profileManagerCopyButton = control(),
        profileManagerReplaceButton = control(),
        profileManagerDeleteButton = control(),
        profileTextPromptButton = control(),
        profileTextBackButton = control(),
        profileTextPrimaryButton = primary,
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })

    controller:PreviewProfileManagerSave()

    Test.equal(controller.profileManagerMode, "create")
    Test.equal(
        input.text,
        "AUTOMOD_PROFILE_V1\nprofilegnome-mage-dungeon-v1\nend"
    )
    Test.equal(primary.text, "Validate Profile")
    Test.equal(controller.profileManagerHeading.text, "Profile Needs Fixing")
    Test.truthy(string.find(
        controller.profileTextInstructions.text,
        "<TAB>",
        1,
        true
    ))
    Test.equal(controller.profileTextInstructions.color[1], 1.0)
    Test.truthy(string.find(
        status.text,
        "Couldn't create profile:",
        1,
        true
    ))
    Test.truthy(string.find(
        status.text,
        "Line 2",
        1,
        true
    ))
    Test.equal(status.color[1], 1.0)
end)

Test.run("validation errors render even when the full profile chrome cannot refresh", function()
    local function control(text)
        return {
            text = text or "",
            enabled = true,
            SetText = function(self, value)
                self.text = value
            end,
            SetTextColor = function(self, ...)
                self.color = { ... }
            end,
            Enable = function(self)
                self.enabled = true
            end,
            Disable = function(self)
                self.enabled = false
            end,
        }
    end

    local controller = setmetatable({
        profileManagerMode = "create",
        profileManagerHeading = control("Paste Profile"),
        profileTextInstructions = control("Paste a profile."),
        profileTextStatus = control("Validate Profile."),
        profileTextPrimaryButton = control("Validate Profile"),
    }, {
        __index = namespace.UI,
    })
    controller.RefreshProfileManagerChrome = function()
        error("simulated native profile chrome failure")
    end

    local rendered, renderError = pcall(
        controller.ShowProfileValidationError,
        controller,
        "create",
        "Line 2: copied profile fields have no field separators."
    )

    Test.truthy(rendered, tostring(renderError))
    Test.equal(controller.profileManagerMode, "create")
    Test.equal(controller.profileManagerHeading.text, "Profile Needs Fixing")
    Test.truthy(string.find(
        controller.profileTextInstructions.text,
        "Line 2",
        1,
        true
    ))
    Test.equal(controller.profileTextInstructions.color[1], 1.0)
    Test.equal(controller.profileTextPrimaryButton.text, "Validate Profile")
    Test.truthy(controller.profileTextPrimaryButton.enabled)
    Test.truthy(string.find(
        controller.profileTextStatus.text,
        "Couldn't create profile:",
        1,
        true
    ))
    Test.equal(controller.profileTextStatus.color[1], 1.0)
end)

Test.run("primary profile action surfaces unexpected runtime failures", function()
    local function control(text)
        return {
            text = text or "",
            enabled = true,
            SetText = function(self, value)
                self.text = value
            end,
            SetTextColor = function(self, ...)
                self.color = { ... }
            end,
            Enable = function(self)
                self.enabled = true
            end,
            Disable = function(self)
                self.enabled = false
            end,
        }
    end

    local controller = setmetatable({
        profileManagerMode = "create",
        profileManagerHeading = control("Paste Profile"),
        profileTextInstructions = control("Paste a profile."),
        profileTextStatus = control("Validate Profile."),
        profileTextPrimaryButton = control("Validate Profile"),
    }, {
        __index = namespace.UI,
    })
    controller.ProfileManagerPrimaryAction = function()
        error("simulated native validation failure")
    end

    controller:RunProfileManagerPrimaryAction()

    Test.equal(controller.profileManagerMode, "create")
    Test.equal(controller.profileManagerHeading.text, "Profile Needs Fixing")
    Test.truthy(string.find(
        controller.profileTextInstructions.text,
        "Validation stopped safely",
        1,
        true
    ))
    Test.truthy(string.find(
        controller.profileTextInstructions.text,
        "simulated native validation failure",
        1,
        true
    ))
end)

Test.run("validation runtime failures restore the pasted draft and edit mode", function()
    local function control(text)
        return {
            text = text or "",
            enabled = true,
            SetText = function(self, value)
                self.text = value
            end,
            GetText = function(self)
                return self.text
            end,
            SetTextColor = function(self, ...)
                self.color = { ... }
            end,
            SetHeight = function() end,
            ClearFocus = function() end,
            HighlightText = function() end,
            Enable = function(self)
                self.enabled = true
            end,
            Disable = function(self)
                self.enabled = false
            end,
        }
    end

    local originalDraft =
        "AUTOMOD_PROFILE_V1\nprofile<TAB>new-profile\nend"
    local controller = setmetatable({
        profileManagerMode = "create",
        profileTextInput = control(originalDraft),
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
        profileManagerHeading = control("Paste Profile"),
        profileTextInstructions = control("Paste a profile."),
        profileTextStatus = control("Validate Profile."),
        profileTextPrimaryButton = control("Validate Profile"),
    }, {
        __index = namespace.UI,
    })
    controller.ProfileManagerPrimaryAction = function(self)
        self.profileManagerDraftText = originalDraft
        self.profileManagerDraftProfile = { id = "new-profile" }
        self.profileManagerDraftReview = { text = "review" }
        self.profileManagerMode = "confirm-create"
        self:SetProfileManagerText("confirmation preview", false)
        error("simulated confirmation refresh failure")
    end

    controller:RunProfileManagerPrimaryAction()

    Test.equal(controller.profileManagerMode, "create")
    Test.equal(controller.profileTextInput.text, originalDraft)
    Test.falsy(controller.profileManagerDraftText)
    Test.falsy(controller.profileManagerDraftProfile)
    Test.falsy(controller.profileManagerDraftReview)
    Test.equal(controller.profileManagerHeading.text, "Profile Needs Fixing")

    local previewed = 0
    local saved = 0
    controller.ProfileManagerPrimaryAction =
        namespace.UI.ProfileManagerPrimaryAction
    controller.PreviewProfileManagerSave = function()
        previewed = previewed + 1
    end
    controller.ConfirmProfileManagerSave = function()
        saved = saved + 1
    end
    controller:RunProfileManagerPrimaryAction()

    Test.equal(previewed, 1)
    Test.equal(saved, 0)
end)

Test.run("confirm action failures do not claim the profile was not saved", function()
    local status = {
        SetText = function(self, value)
            self.text = value
        end,
        SetTextColor = function(self, ...)
            self.color = { ... }
        end,
    }
    local saved = false
    local controller = setmetatable({
        profileManagerMode = "confirm-create",
        profileTextStatus = status,
    }, {
        __index = namespace.UI,
    })
    controller.ProfileManagerPrimaryAction = function()
        saved = true
        error("simulated post-save UI failure")
    end

    controller:RunProfileManagerPrimaryAction()

    Test.truthy(saved)
    Test.truthy(string.find(
        status.text,
        "check the profile list before retrying",
        1,
        true
    ))
    Test.falsy(string.find(
        status.text,
        "before anything was saved",
        1,
        true
    ))
end)

Test.run("create primary action validates the pasted profile", function()
    local previewed = false
    local controller = setmetatable({
        profileManagerMode = "create",
    }, {
        __index = namespace.UI,
    })
    controller.PreviewProfileManagerSave = function()
        previewed = true
    end

    controller:ProfileManagerPrimaryAction()

    Test.truthy(previewed)
end)

Test.run("create parses pasted text and shows a concrete confirmation preview", function()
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
            Enable = function(self)
                self.enabled = true
            end,
            Disable = function(self)
                self.enabled = false
            end,
            Show = function(self)
                self.shown = true
            end,
            Hide = function(self)
                self.shown = false
            end,
        }
    end

    local input = control("pasted profile text")
    local primary = control()
    local controller = setmetatable({
        profileManagerMode = "create",
        profileTextInput = input,
        profileTextFrame = control(),
        profileManagerHeading = control(),
        profileTextInstructions = control(),
        profileTextStatus = control(),
        profileManagerCopyButton = control(),
        profileManagerReplaceButton = control(),
        profileManagerDeleteButton = control(),
        profileTextPromptButton = control(),
        profileTextBackButton = control(),
        profileTextPrimaryButton = primary,
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller:PreviewProfileManagerSave()

    Test.equal(controller.profileManagerMode, "confirm-create")
    Test.equal(controller.profileManagerDraftText, "pasted profile text")
    Test.equal(controller.profileManagerDraftProfile, draft)
    Test.equal(primary.text, "Confirm Create")
    Test.truthy(string.find(
        input.text,
        "CREATE NEW PROFILE",
        1,
        true
    ))
    Test.falsy(registry:Get(draft.id))
end)

Test.run("confirm create saves only the selected profile preview", function()
    local existing = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
    }
    local draft = {
        id = "gnome-mage-pvp-v1",
        title = "Gnome Mage PvP",
        version = 1,
    }
    local registry = namespace.Profiles.New()
    registry:Register(existing, { default = true })
    namespace.Profiles = registry
    namespace.Preset = existing
    namespace.ProfileCodec = {
        Import = function(text, database, targetRegistry, planner)
            Test.equal(text, "valid pasted profile")
            Test.equal(targetRegistry, registry)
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
        Export = function(profile)
            Test.equal(profile, draft)
            return "normalized created profile"
        end,
    }

    local input = {
        text = "",
        Enable = function() end,
        SetText = function(self, text)
            self.text = text
        end,
        SetHeight = function() end,
        ClearFocus = function() end,
        SetFocus = function() end,
        HighlightText = function() end,
    }
    local status = {
        SetText = function(self, text)
            self.text = text
        end,
        SetTextColor = function() end,
    }
    local database = {
        activeProfileID = existing.id,
        selectedProfileID = existing.id,
    }
    local detailsRefreshed = false
    local controller = setmetatable({
        currentProfileMatch = existing,
        database = database,
        profileManagerMode = "confirm-create",
        profileManagerDraftText = "valid pasted profile",
        profileManagerDraftReview = {
            operation = "create",
        },
        profileTextInput = input,
        profileTextFrame = {
            shown = true,
            Show = function(self)
                self.shown = true
            end,
            Hide = function(self)
                self.shown = false
            end,
        },
        profileDetailsFrame = {
            shown = false,
            Show = function(self)
                self.shown = true
            end,
        },
        profileTextStatus = status,
        profileTextScroll = {
            UpdateScrollChildRect = function() end,
        },
    }, {
        __index = namespace.UI,
    })
    controller.Refresh = function() end
    controller.RefreshProfileDetails = function()
        detailsRefreshed = true
    end

    controller:ConfirmProfileManagerSave()

    Test.equal(controller.profileManagerMode, "view")
    Test.equal(namespace.Preset, draft)
    Test.equal(database.activeProfileID, existing.id)
    Test.equal(database.selectedProfileID, draft.id)
    Test.equal(input.text, "normalized created profile")
    Test.falsy(controller.profileTextFrame.shown)
    Test.truthy(controller.profileDetailsFrame.shown)
    Test.truthy(detailsRefreshed)
    Test.truthy(string.find(
        controller.notice.text,
        "Nothing has changed",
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

Test.run("confirm replace saves directly after the concrete preview", function()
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
    local detailsRefreshed = false
    local controller = setmetatable({
        currentProfileMatch = leveling,
        database = database,
        profileManagerMode = "confirm-replace",
        profileManagerDraftText = "replacement profile text",
        profileManagerDraftReview = {
            operation = "replace",
        },
        profileTextInput = input,
        profileTextFrame = {
            shown = true,
            Show = function(self)
                self.shown = true
            end,
            Hide = function(self)
                self.shown = false
            end,
        },
        profileDetailsFrame = {
            shown = false,
            Show = function(self)
                self.shown = true
            end,
        },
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
    controller.RefreshProfileDetails = function()
        detailsRefreshed = true
    end

    local popup
    StaticPopup_Show = function(key, title)
        popup = {
            key = key,
            title = title,
        }
    end

    controller:ProfileManagerPrimaryAction()

    Test.equal(replaceCalls, 1)
    Test.falsy(popup)
    Test.truthy(refreshed)
    Test.equal(namespace.Preset, replacement)
    Test.equal(database.selectedProfileID, replacement.id)
    Test.equal(database.profileTransitionSource, leveling)
    Test.falsy(controller.profileTextFrame.shown)
    Test.truthy(controller.profileDetailsFrame.shown)
    Test.truthy(detailsRefreshed)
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

namespace.ProfileCodec = actualProfileCodec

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
        "Gnome Mage Leveling",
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

Test.run("previews automatic apply and requirement-only replacements", function()
    local existing = {
        id = "gnome-mage-leveling-v1",
        title = "Gnome Mage Leveling",
        version = 6,
        autoApply = true,
        description = "Solo leveling.",
        requirements = {
            class = "MAGE",
            race = "Gnome",
        },
        usageNotes = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }
    local draft = {
        id = existing.id,
        title = existing.title,
        version = existing.version,
        autoApply = false,
        description = existing.description,
        requirements = {
            class = "PRIEST",
            race = "Human",
        },
        usageNotes = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }

    local review = namespace.UI.ProfileDraftReview(draft, existing)

    Test.truthy(string.find(
        review.text,
        "Automatic apply changed: Enabled → Disabled",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Gnome Mage Leveling",
        1,
        true
    ))
    Test.falsy(string.find(review.text, "version", 1, true))
    Test.truthy(string.find(
        review.text,
        "Class requirement changed: MAGE → PRIEST",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Race requirement changed: Gnome → Human",
        1,
        true
    ))
    Test.falsy(string.find(
        review.text,
        "No profile definition changes detected",
        1,
        true
    ))
end)

Test.run("previews action kind and optional-state replacement changes", function()
    local existing = {
        id = "gnome-mage-actions-v1",
        title = "Gnome Mage Actions",
        version = 1,
        description = "Action comparison.",
        usageNotes = {},
        macros = {},
        actions = {
            {
                slot = 1,
                kind = "spell",
                name = "Frostbolt",
                optional = false,
            },
            {
                slot = 2,
                kind = "spell",
                name = "Shared",
                optional = false,
            },
        },
        bindings = {},
        cvars = {},
    }
    local draft = {
        id = existing.id,
        title = existing.title,
        version = 2,
        description = existing.description,
        usageNotes = {},
        macros = {},
        actions = {
            {
                slot = 1,
                kind = "spell",
                name = "Frostbolt",
                optional = true,
            },
            {
                slot = 2,
                kind = "macro",
                name = "Shared",
                optional = false,
            },
        },
        bindings = {},
        cvars = {},
    }

    local review = namespace.UI.ProfileDraftReview(draft, existing)

    Test.truthy(string.find(
        review.text,
        "Action slot 1 changed: spell Frostbolt (required) → spell Frostbolt (optional)",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Action slot 2 changed: spell Shared (required) → macro Shared (required)",
        1,
        true
    ))
end)

Test.run("explains that removed records stop management without clearing controls", function()
    local existing = {
        id = "gnome-mage-managed-v1",
        title = "Gnome Mage Managed",
        version = 1,
        description = "Removal comparison.",
        usageNotes = {},
        macros = {
            {
                name = "OldMacro",
                icon = 134400,
                body = "#showtooltip Frostbolt\n/cast Frostbolt",
                perCharacter = true,
            },
        },
        actions = {
            {
                slot = 3,
                kind = "spell",
                name = "Frostbolt",
                optional = false,
            },
        },
        bindings = {
            {
                slot = 3,
                key = "R",
            },
        },
        cvars = {
            {
                name = "autoLootDefault",
                value = "1",
            },
        },
    }
    local draft = {
        id = existing.id,
        title = existing.title,
        version = 2,
        description = existing.description,
        usageNotes = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }

    local review = namespace.UI.ProfileDraftReview(draft, existing)

    Test.truthy(string.find(
        review.text,
        'Macro "OldMacro" no longer managed; its current in-game value stays unchanged.',
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Action slot 3 no longer managed; its current in-game value stays unchanged.",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "R no longer managed; its current in-game binding stays unchanged.",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Auto loot no longer managed; its current in-game value stays unchanged.",
        1,
        true
    ))
end)

Test.run("sizes long wrapped profile previews so every section can scroll", function()
    local notes = {}
    for index = 1, 20 do
        notes[index] = string.rep(
            "Use Frostbolt to control range before the next action. ",
            8
        )
    end
    local review = namespace.UI.ProfileDraftReview({
        id = "gnome-mage-long-notes-v1",
        title = "Gnome Mage Long Notes",
        version = 1,
        description = string.rep("Long practical description. ", 18),
        usageNotes = notes,
        macros = {},
        actions = {
            {
                slot = 20,
                kind = "spell",
                name = "Blink",
            },
        },
        bindings = {},
        cvars = {},
    })

    Test.truthy(namespace.UI.ProfileTextHeight(review.text) > 1800)
    Test.truthy(string.find(
        review.text,
        "Slot 20: spell Blink",
        1,
        true
    ))
end)

Test.run("labels a new profile draft as a create operation", function()
    local draft = {
        id = "gnome-mage-pvp-v1",
        title = "Gnome Mage PvP",
        version = 1,
        description = "PvP controls.",
        usageNotes = {},
        macros = {
            {
                name = "PolyMouse",
                icon = 134400,
                body = "#showtooltip Polymorph\n/cast [@mouseover,harm,nodead][] Polymorph",
                perCharacter = true,
            },
        },
        actions = {
            {
                slot = 20,
                kind = "spell",
                name = "Blink",
                label = "Blink",
                optional = false,
            },
        },
        bindings = {},
        cvars = {
            {
                name = "autoLootDefault",
                value = "1",
            },
        },
    }

    local review = namespace.UI.ProfileDraftReview(draft)

    Test.equal(review.operation, "create")
    Test.equal(review.actionLabel, "Create Profile")
    Test.truthy(string.find(
        review.text,
        "CREATE NEW PROFILE",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        'Macro "PolyMouse"',
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "/cast [@mouseover,harm,nodead][] Polymorph",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Auto loot: On",
        1,
        true
    ))
    Test.truthy(string.find(
        review.text,
        "Slot 20: spell Blink",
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
            scripts = {},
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
                elseif method == "SetFocus" then
                    return function(self)
                        self.focused = true
                    end
                elseif method == "ClearFocus" then
                    return function(self)
                        self.focused = false
                    end
                elseif method == "HighlightText" then
                    return function(self)
                        self.highlighted = true
                    end
                elseif method == "Show" then
                    return function(self)
                        self.shown = true
                    end
                elseif method == "Hide" then
                    return function(self)
                        self.shown = false
                    end
                elseif method == "SetScript" then
                    return function(self, event, callback)
                        self.scripts[event] = callback
                    end
                elseif method == "SetFrameStrata" then
                    return function(self, strata)
                        self.frameStrata = strata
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
        CaptureCharacterContext = function()
            return {
                name = "Omamagadin",
                realm = "Whitemane",
                level = 12,
                client = {
                    name = "World of Warcraft Classic Era",
                },
            }
        end,
        IsInCombat = function()
            return false
        end,
    }
    namespace.LLMPrompt = {
        MAX_TEXT_LENGTH = 65535,
        Build = function()
            return "separate helper prompt"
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
    local globalDatabase = {
        schemaVersion = 1,
        llmInstructions = "Keep movement keys unchanged.",
    }
    namespace.UI:Initialize(database, globalDatabase)
    namespace.UI:Refresh()

    Test.falsy(namespace.UI.selectedProfileBackground)
    Test.falsy(namespace.UI.selectedProfileTopBorder)
    Test.falsy(namespace.UI.selectedProfileBottomBorder)
    Test.truthy(namespace.UI.profileDetailsFrame)
    Test.equal(
        namespace.UI.profileVariablesFrame.frameStrata,
        "FULLSCREEN_DIALOG"
    )
    Test.truthy(namespace.UI.profileDetailsApplyButton)
    Test.equal(
        namespace.UI.profileDetailsApplyButton.text,
        "Apply Profile"
    )
    namespace.UI:SelectProfile(dungeons.id)
    Test.truthy(namespace.UI.profileDetailsFrame:IsShown())
    Test.truthy(string.find(
        namespace.UI.profileDetailsMetadata.text,
        "Gnome Mage Dungeons",
        1,
        true
    ))
    local foundDungeonUsage = false
    for _, row in ipairs(namespace.UI.profileDetailsRows) do
        if string.find(
            row.text,
            "Let the tank establish threat.",
            1,
            true
        ) then
            foundDungeonUsage = true
            break
        end
    end
    Test.truthy(foundDungeonUsage)
    local appliedProfileID
    local originalApply = namespace.UI.Apply
    namespace.UI.Apply = function()
        appliedProfileID = namespace.Preset.id
    end
    Test.truthy(namespace.UI.profileDetailsApplyButton.scripts.OnClick)
    namespace.UI.profileDetailsApplyButton.scripts.OnClick(
        namespace.UI.profileDetailsApplyButton
    )
    Test.equal(appliedProfileID, dungeons.id)
    namespace.UI.Apply = originalApply

    namespace.UI:SetMode("history")
    Test.falsy(namespace.UI.profileDetailsFrame:IsShown())

    Test.truthy(namespace.UI.frame)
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
    Test.truthy(namespace.UI.promptFrame)
    Test.truthy(namespace.UI.promptTextInput)
    Test.truthy(namespace.UI.promptGlobalInstructionsButton)
    Test.equal(
        namespace.UI.promptGlobalInstructionsButton.text,
        "Global Instructions"
    )
    Test.truthy(namespace.UI.globalInstructionsFrame)
    Test.truthy(namespace.UI.globalInstructionsInput)
    Test.equal(
        namespace.UI.globalInstructionsSaveButton.text,
        "Save Instructions"
    )
    Test.equal(
        namespace.UI.promptSelectButton.text,
        "Select Prompt to Copy"
    )
    Test.equal(namespace.UI.promptCloseButton.text, "Close")
    namespace.UI.promptGlobalInstructionsButton.scripts.OnClick(
        namespace.UI.promptGlobalInstructionsButton
    )
    Test.truthy(namespace.UI.globalInstructionsFrame:IsShown())
    Test.equal(
        namespace.UI.globalInstructionsInput.text,
        "Keep movement keys unchanged."
    )
    namespace.UI.globalInstructionsInput:SetText(
        "Use mouse buttons for utility actions."
    )
    namespace.UI.globalInstructionsSaveButton.scripts.OnClick(
        namespace.UI.globalInstructionsSaveButton
    )
    Test.equal(
        globalDatabase.llmInstructions,
        "Use mouse buttons for utility actions."
    )
    Test.falsy(namespace.UI.globalInstructionsFrame:IsShown())
    Test.truthy(namespace.UI.profileTextImportButton)
    Test.equal(
        namespace.UI.profileTextImportButton.text,
        "Cancel"
    )
    Test.truthy(namespace.UI.profileTextReplaceButton)
    Test.equal(
        namespace.UI.profileTextReplaceButton.text,
        "Validate Profile"
    )
    Test.truthy(namespace.UI.profileTextPromptButton)
    Test.equal(
        namespace.UI.profileTextPromptButton.text,
        "Open Helper Prompt"
    )
    Test.truthy(namespace.UI.profileManagerCopyButton)
    Test.equal(namespace.UI.profileManagerCopyButton.text, "Copy Profile")
    namespace.UI:OpenProfileManager()
    Test.falsy(namespace.UI.profileManagerCreateButton)
    Test.equal(
        namespace.UI.profileTextFrame.TitleText.text,
        "Manage Profile"
    )
    Test.truthy(namespace.UI.profileManagerReplaceButton)
    Test.equal(
        namespace.UI.profileManagerReplaceButton.text,
        "Replace Selected"
    )
    Test.truthy(namespace.UI.profileManagerResetButton)
    Test.equal(
        namespace.UI.profileManagerResetButton.text,
        "Reset Built-in"
    )
    Test.falsy(namespace.UI.profileManagerResetButton:IsShown())
    Test.truthy(namespace.UI.profileManagerDeleteButton)
    Test.equal(
        namespace.UI.profileManagerDeleteButton.text,
        "Delete Profile"
    )
    Test.falsy(namespace.UI.profileTextProgress)
    Test.equal(namespace.UI.profileTextButton.text, "Manage Profile")
    namespace.UI:SetMode("setup")
    Test.equal(namespace.UI.applyButton.text, "Create Profile")
    Test.truthy(namespace.UI.applyButton.scripts.OnClick)
    namespace.UI.applyButton.scripts.OnClick(namespace.UI.applyButton)
    Test.equal(namespace.UI.profileManagerMode, "create")
    Test.truthy(namespace.UI.profileTextFrame:IsShown())
    Test.equal(
        namespace.UI.profileTextFrame.TitleText.text,
        "Create Profile"
    )
    Test.equal(
        namespace.UI.profileTextPrimaryButton.text,
        "Validate Profile"
    )
    namespace.UI.profileTextInput:SetText(
        "AUTOMOD_PROFILE_V1\nprofile-without-separators\nend"
    )
    namespace.UI.profileTextInput.scripts.OnTextChanged(
        namespace.UI.profileTextInput
    )
    namespace.UI.profileManagerMode = "view"
    Test.truthy(namespace.UI.profileTextPrimaryButton.scripts.OnClick)
    namespace.UI.profileTextPrimaryButton.scripts.OnClick(
        namespace.UI.profileTextPrimaryButton
    )
    Test.equal(namespace.UI.profileManagerMode, "create")
    Test.equal(
        namespace.UI.profileManagerHeading.text,
        "Profile Needs Fixing"
    )
    Test.truthy(string.find(
        namespace.UI.profileTextStatus.text,
        "Line 2",
        1,
        true
    ))
    namespace.UI.profileTextInput.scripts.OnTextChanged(
        namespace.UI.profileTextInput
    )
    Test.equal(
        namespace.UI.profileManagerHeading.text,
        "Profile Needs Fixing"
    )
    Test.truthy(string.find(
        namespace.UI.profileTextStatus.text,
        "Line 2",
        1,
        true
    ))
    namespace.UI.profileTextInput:SetText("corrected profile")
    namespace.UI.profileTextInput.scripts.OnTextChanged(
        namespace.UI.profileTextInput
    )
    Test.equal(namespace.UI.profileManagerHeading.text, "Paste Profile")
    Test.falsy(namespace.UI.profileManagerValidationError)
    namespace.UI:BeginProfileCreate()
    namespace.UI.profileTextInput:SetText("draft profile stays here")
    Test.truthy(namespace.UI.profileTextPromptButton.scripts.OnClick)
    namespace.UI.profileTextPromptButton.scripts.OnClick(
        namespace.UI.profileTextPromptButton
    )
    Test.truthy(namespace.UI.promptFrame:IsShown())
    Test.equal(
        namespace.UI.promptTextInput.text,
        "separate helper prompt"
    )
    Test.equal(
        namespace.UI.profileTextInput.text,
        "draft profile stays here"
    )
    Test.truthy(namespace.UI.promptTextInput.focused)
    Test.truthy(namespace.UI.promptCloseButton.scripts.OnClick)
    namespace.UI.promptCloseButton.scripts.OnClick(
        namespace.UI.promptCloseButton
    )
    Test.falsy(namespace.UI.promptFrame:IsShown())
    Test.falsy(namespace.UI.promptTextInput.focused)
    Test.equal(
        namespace.UI.profileTextInput.text,
        "draft profile stays here"
    )
    namespace.UI.profileTextInput:SetText(
        "AUTOMOD_PROFILE_V1\nprofile-without-separators\nend"
    )
    Test.truthy(namespace.UI.profileTextPrimaryButton.scripts.OnClick)
    namespace.UI.profileTextPrimaryButton.scripts.OnClick(
        namespace.UI.profileTextPrimaryButton
    )
    Test.equal(namespace.UI.profileManagerMode, "create")
    Test.truthy(string.find(
        namespace.UI.profileTextStatus.text,
        "Line 2",
        1,
        true
    ))
    Test.equal(#namespace.UI.profileRows, 2)
    Test.equal(namespace.UI.selectedSnapshotID, 1)
    namespace.UI:SelectSnapshot(1)
    Test.truthy(namespace.UI.detailsFrame:IsShown())
    Test.truthy(StaticPopupDialogs.AUTOMOD_RESTORE_SNAPSHOT)
    Test.truthy(StaticPopupDialogs.AUTOMOD_DELETE_SNAPSHOT)
    Test.truthy(StaticPopupDialogs.AUTOMOD_DELETE_PROFILE)
    Test.truthy(StaticPopupDialogs.AUTOMOD_RESET_BUILTIN_PROFILE)
    Test.truthy(string.find(
        StaticPopupDialogs.AUTOMOD_DELETE_PROFILE.text,
        "after login or /reload",
        1,
        true
    ))
    Test.truthy(string.find(
        StaticPopupDialogs.AUTOMOD_DELETE_PROFILE.text,
        "built-in version",
        1,
        true
    ))
    Test.equal(
        StaticPopupDialogs.AUTOMOD_RESET_BUILTIN_PROFILE.button1,
        "Reset Built-in"
    )

    local deleteAccepted = 0
    local resetAccepted = 0
    local originalConfirmDelete = namespace.UI.ConfirmDeleteProfile
    local originalConfirmReset = namespace.UI.ConfirmResetBuiltIn
    namespace.UI.ConfirmDeleteProfile = function()
        deleteAccepted = deleteAccepted + 1
    end
    namespace.UI.ConfirmResetBuiltIn = function()
        resetAccepted = resetAccepted + 1
    end

    StaticPopupDialogs.AUTOMOD_DELETE_PROFILE.OnAccept()
    Test.equal(deleteAccepted, 1)
    Test.equal(resetAccepted, 0)

    StaticPopupDialogs.AUTOMOD_RESET_BUILTIN_PROFILE.OnAccept()
    Test.equal(deleteAccepted, 1)
    Test.equal(resetAccepted, 1)

    namespace.UI.ConfirmDeleteProfile = originalConfirmDelete
    namespace.UI.ConfirmResetBuiltIn = originalConfirmReset
end)

Test.finish()
