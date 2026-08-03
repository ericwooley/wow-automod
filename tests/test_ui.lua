local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/History.lua"))("AutoMod", namespace)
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
    namespace.UI.notice = {
        text = "Old success",
    }
    namespace.UI.Refresh = function()
        refreshed = true
    end

    namespace.UI:OnExternalStateChanged()

    Test.falsy(namespace.UI.notice)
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
        "Saved for Fizzwick. Restoring can also change account-shared keybindings or settings included in a snapshot."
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

Test.run("describes practical setup usage notes", function()
    local rows = namespace.UI.UsageNoteRows({
        "Use 1 for your efficient pull.",
        "Use Mouse 4 to sheep a mouseover target.",
    })

    Test.equal(rows[1], "• Use 1 for your efficient pull.")
    Test.equal(rows[2], "• Use Mouse 4 to sheep a mouseover target.")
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

    namespace.Preset = {
        title = "Gnome Mage Leveling",
        version = 4,
        usageNotes = {
            "Use 1 for Frostbolt.",
        },
    }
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

    local database = {}
    namespace.UI:Initialize(database)
    namespace.UI:Refresh()
    namespace.UI:SetMode("history")

    Test.truthy(namespace.UI.frame)
    Test.truthy(namespace.UI.historyTab)
    Test.truthy(namespace.UI.nameInput)
    Test.truthy(namespace.UI.notesInput)
    Test.truthy(StaticPopupDialogs.AUTOMOD_RESTORE_SNAPSHOT)
    Test.truthy(StaticPopupDialogs.AUTOMOD_DELETE_SNAPSHOT)
end)

Test.finish()
