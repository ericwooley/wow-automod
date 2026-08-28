local _, AutoMod = ...

local startupPending = false

local function printMessage(message)
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cffebc86fAutoMod AI Profiles:|r " .. message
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
                .. " profile changes applied automatically. Type /automod to review them."
        )
    elseif result.status == "invalid" then
        showStartupProblem(
            "The profile was not applied: "
                .. tostring(result.errors[1] or "validation failed.")
        )
    elseif result.status == "recovery" then
        showStartupProblem(
            "AutoMod AI Profiles could not apply the profile safely. Open AutoMod AI Profiles for details."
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
    if type(AutoModDB.llmInstructions) ~= "string" then
        AutoModDB.llmInstructions = ""
    end
    if type(AutoModDB.professionRecipes) ~= "table" then
        AutoModDB.professionRecipes = {}
    end
    if type(AutoModDB.flightPaths) ~= "table" then
        AutoModDB.flightPaths = {}
    end
    if type(AutoModGlobalDB) ~= "table" then
        AutoModGlobalDB = {}
    end
    AutoModGlobalDB.schemaVersion = 1
    if type(AutoModGlobalDB.llmInstructions) ~= "string" then
        AutoModGlobalDB.llmInstructions = ""
    end

    AutoMod.Recovery.Initialize(AutoModDB)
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
        elseif command == "status" then
            AutoMod.UI:Show()
        elseif command == "help" then
            printMessage(
                "/automod opens Profiles. Add a profile by pasting its definition. Select a profile, then choose Use This Profile."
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
events:RegisterEvent("TRADE_SKILL_SHOW")
events:RegisterEvent("TRADE_SKILL_UPDATE")
events:RegisterEvent("CRAFT_SHOW")
events:RegisterEvent("CRAFT_UPDATE")
events:RegisterEvent("TAXIMAP_OPENED")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
events:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        initialize()
    elseif event == "PLAYER_REGEN_ENABLED" and startupPending then
        C_Timer.After(0.1, reconcileProfile)
    elseif type(AutoModDB) == "table" then
        if event == "TAXIMAP_OPENED"
            and type(AutoMod.API.UpdateFlightPathCache) == "function"
        then
            AutoMod.API:UpdateFlightPathCache(AutoModDB)
            C_Timer.After(0.1, function()
                if type(AutoModDB) == "table" then
                    AutoMod.API:UpdateFlightPathCache(AutoModDB)
                end
            end)
        elseif event == "BANKFRAME_OPENED"
            or event == "PLAYERBANKSLOTS_CHANGED"
            or event == "PLAYERBANKBAGSLOTS_CHANGED"
        then
            if type(AutoMod.API.UpdateBankCache) == "function" then
                AutoMod.API:UpdateBankCache(AutoModDB)
            end
        elseif event == "TRADE_SKILL_SHOW"
            or event == "TRADE_SKILL_UPDATE"
        then
            if type(AutoMod.API.UpdateProfessionRecipeCache) == "function" then
                AutoMod.API:UpdateProfessionRecipeCache(AutoModDB, "trade")
            end
        elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
            if type(AutoMod.API.UpdateProfessionRecipeCache) == "function" then
                AutoMod.API:UpdateProfessionRecipeCache(AutoModDB, "craft")
            end
        end
    end
end)
