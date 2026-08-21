local _, AutoMod = ...

local startupPending = false

local function printMessage(message)
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cffebc86fAutoMod:|r " .. message
    )
end

local function showStartupProblem(message)
    printMessage(message .. " Type /automod for details.")
    AutoMod.UI:Show()
end

local function reconcileProfile()
    local profile = AutoMod.Profiles:Active(AutoModDB)
    if not profile then
        startupPending = false
        return
    end
    if #(profile.variables or {}) > 0
        and type(AutoMod.Planner.ResolveVariables) == "function"
    then
        local stored = type(AutoModDB.profileVariables) == "table"
                and AutoModDB.profileVariables[profile.id]
            or nil
        local resolved = AutoMod.Planner.ResolveVariables(profile, stored)
        if not resolved.ok then
            startupPending = false
            return
        end
        profile = resolved.profile
    end

    local result = AutoMod.Reconciler.Reconcile(
        profile,
        AutoModDB,
        {
            api = AutoMod.API,
            planner = AutoMod.Planner,
            engine = AutoMod.Engine,
            transitionProfile = AutoModDB.profileTransitionSource,
            profileMatches = function(candidate)
                return AutoMod.Profiles:ProfileMatches(
                    candidate,
                    function(profileToMatch)
                        local state = AutoMod.API:CaptureState(
                            profileToMatch
                        )
                        return AutoMod.Planner.BuildPlan(
                            profileToMatch,
                            state
                        )
                    end
                )
            end,
        }
    )

    if result.status == "deferred" then
        if not startupPending then
            printMessage(
                "Profile update is queued until combat ends."
            )
        end
        startupPending = true
        return
    end

    startupPending = false
    if result.status == "applied" then
        printMessage(
            result.appliedCount
                .. " profile changes applied automatically. Type /automod to review or undo."
        )
    elseif result.status == "invalid" then
        showStartupProblem(
            "The profile was not applied: "
                .. tostring(result.errors[1] or "validation failed.")
        )
    elseif result.status == "recovery" then
        showStartupProblem(
            "The profile was not applied because Undo recovery is still needed."
        )
    elseif result.status == "failed" then
        if result.rolledBack then
            showStartupProblem(
                "The profile could not be applied; your previous setup was restored: "
                    .. tostring(result.error)
            )
        else
            showStartupProblem(
                "The profile could not be fully applied: "
                    .. tostring(result.error)
            )
        end
    end
end

local function initialize()
    AutoModDB = AutoModDB or {
        schemaVersion = 2,
    }
    if type(AutoModGlobalDB) ~= "table" then
        AutoModGlobalDB = {}
    end
    AutoModGlobalDB.schemaVersion = 1
    if type(AutoModGlobalDB.llmInstructions) ~= "string" then
        AutoModGlobalDB.llmInstructions = ""
    end

    AutoMod.History.Initialize(AutoModDB)
    AutoMod.ProfileCodec.LoadImported(
        AutoModDB,
        AutoMod.Profiles,
        AutoMod.Planner
    )
    local _, classToken = UnitClass("player")
    local _, raceToken = UnitRace("player")
    local profileState = AutoMod.Profiles:Initialize(AutoModDB, {
        class = classToken,
        race = raceToken,
    })
    AutoMod.Preset = profileState.selected
    AutoMod.Database = AutoModDB
    AutoMod.GlobalDatabase = AutoModGlobalDB
    AutoMod.UI:Initialize(AutoModDB, AutoModGlobalDB)
    AutoMod.Minimap:Initialize(AutoModDB)

    SLASH_AUTOMOD1 = "/automod"
    SlashCmdList.AUTOMOD = function(input)
        local command = string.lower(
            string.match(input or "", "^%s*(.-)%s*$") or ""
        )

        if command == "apply" then
            AutoMod.UI:Show()
            AutoMod.UI:Apply()
        elseif command == "undo" then
            AutoMod.UI:Show()
            AutoMod.UI:Undo()
        elseif command == "status" then
            AutoMod.UI:Show()
        elseif command == "history" then
            AutoMod.UI:ShowHistory()
        elseif command == "help" then
            printMessage(
                "New versions of the active profile apply on login or /reload. /automod opens Profiles, where Manage Profile copies, replaces, or deletes the selected profile and Create Profile opens the paste flow; /automod history opens this character's Restore Points; /automod apply applies the selected profile; /automod undo restores the latest point."
            )
        else
            AutoMod.UI:Toggle()
        end
    end

    C_Timer.After(1, reconcileProfile)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        initialize()
    elseif event == "PLAYER_REGEN_ENABLED" and startupPending then
        C_Timer.After(0.1, reconcileProfile)
    end
end)
