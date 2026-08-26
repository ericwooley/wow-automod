local Test = dofile("tests/testlib.lua")
local levelingProfile = {
    id = "mage-leveling",
    version = 2,
}
local dungeonProfile = {
    id = "mage-dungeons",
    version = 1,
}
local namespace = {
    Preset = levelingProfile,
    API = {},
    Planner = {},
    Engine = {},
}
local recipeCacheUpdates = {}
namespace.API.UpdateProfessionRecipeCache = function(_, database, source)
    recipeCacheUpdates[#recipeCacheUpdates + 1] = {
        database = database,
        source = source,
    }
end
local flightPathCacheUpdates = {}
namespace.API.UpdateFlightPathCache = function(_, database)
    flightPathCacheUpdates[#flightPathCacheUpdates + 1] = database
end
local bankCacheUpdates = {}
namespace.API.UpdateBankCache = function(_, database)
    bankCacheUpdates[#bankCacheUpdates + 1] = database
end
namespace.API.CaptureState = function(_, profile)
    return {
        profileID = profile.id,
    }
end
namespace.Planner.BuildPlan = function(profile, state)
    Test.equal(profile.id, state.profileID)
    return {
        errors = {},
        totalChanges = 0,
    }
end

local profilesInitialized = 0
local importedProfilesLoaded = 0
local profilesAvailable = true
namespace.ProfileCodec = {
    LoadImported = function(database, registry, planner)
        importedProfilesLoaded = importedProfilesLoaded + 1
        Test.equal(registry, namespace.Profiles)
        Test.equal(planner, namespace.Planner)
        database.importedProfiles = database.importedProfiles or {}
        return {
            ok = true,
            errors = {},
        }
    end,
}
namespace.Profiles = {
    Initialize = function(_, database, character)
        Test.equal(
            importedProfilesLoaded,
            profilesInitialized + 1
        )
        Test.equal(character.class, "MAGE")
        Test.equal(character.race, "Gnome")
        profilesInitialized = profilesInitialized + 1
        database.activeProfileID = profilesAvailable
                and levelingProfile.id
            or nil
        database.selectedProfileID = profilesAvailable
                and dungeonProfile.id
            or nil
        return {
            active = profilesAvailable and levelingProfile or nil,
            selected = profilesAvailable and dungeonProfile or nil,
        }
    end,
    Active = function()
        return profilesAvailable and levelingProfile or nil
    end,
    Selected = function()
        return dungeonProfile
    end,
}

local recoveryInitialized = 0
namespace.Recovery = {
    Initialize = function(database)
        recoveryInitialized = recoveryInitialized + 1
        database.schemaVersion = 3
    end,
}

local initializedDatabase
local initializedGlobalDatabase
local minimapInitializedDatabase
local shown = 0
local toggled = 0
namespace.UI = {
    Initialize = function(_, database, globalDatabase)
        initializedDatabase = database
        initializedGlobalDatabase = globalDatabase
    end,
    Show = function()
        shown = shown + 1
    end,
    Toggle = function()
        toggled = toggled + 1
    end,
    Apply = function() end,
}
namespace.Minimap = {
    Initialize = function(_, database)
        minimapInitializedDatabase = database
    end,
}

local reconcileCalls = 0
namespace.Reconciler = {
    Reconcile = function(profile, database, dependencies)
        reconcileCalls = reconcileCalls + 1
        Test.equal(profile, levelingProfile)
        Test.equal(database, AutoModDB)
        Test.equal(dependencies.api, namespace.API)
        Test.equal(dependencies.planner, namespace.Planner)
        Test.equal(dependencies.engine, namespace.Engine)
        if reconcileCalls == 1 then
            return {
                status = "deferred",
            }
        end

        return {
            status = "applied",
            appliedCount = 3,
        }
    end,
}

local messages = {}
DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, message)
        messages[#messages + 1] = message
    end,
}
SlashCmdList = {}

local timers = {}
C_Timer = {
    After = function(delay, callback)
        timers[#timers + 1] = {
            delay = delay,
            callback = callback,
        }
    end,
}

local registered = {}
local eventHandler
CreateFrame = function()
    return {
        RegisterEvent = function(_, event)
            registered[#registered + 1] = event
        end,
        SetScript = function(_, script, callback)
            if script == "OnEvent" then
                eventHandler = callback
            end
        end,
    }
end

UnitClass = function()
    return "Mage", "MAGE"
end
UnitRace = function()
    return "Gnome", "Gnome"
end

assert(loadfile("AutoMod/AutoMod.lua"))("AutoMod", namespace)

Test.run("retries a combat-deferred startup profile after combat", function()
    AutoModDB = nil
    AutoModGlobalDB = nil
    eventHandler(nil, "PLAYER_LOGIN")

    Test.truthy(initializedDatabase)
    Test.truthy(initializedGlobalDatabase)
    Test.equal(initializedGlobalDatabase.schemaVersion, 1)
    Test.equal(initializedGlobalDatabase.llmInstructions, "")
    Test.equal(initializedDatabase.llmInstructions, "")
    Test.truthy(initializedDatabase.professionRecipes)
    Test.truthy(initializedDatabase.flightPaths)
    Test.equal(minimapInitializedDatabase, initializedDatabase)
    Test.equal(importedProfilesLoaded, 1)
    Test.equal(profilesInitialized, 1)
    Test.equal(namespace.Preset, dungeonProfile)
    Test.equal(initializedDatabase.activeProfileID, levelingProfile.id)
    Test.equal(initializedDatabase.selectedProfileID, dungeonProfile.id)
    Test.equal(recoveryInitialized, 1)
    Test.equal(initializedDatabase.schemaVersion, 3)
    Test.equal(#timers, 1)
    Test.equal(timers[1].delay, 1)

    timers[1].callback()
    Test.equal(reconcileCalls, 1)
    Test.truthy(string.find(messages[1], "queued until combat ends", 1, true))

    eventHandler(nil, "PLAYER_REGEN_ENABLED")
    Test.equal(#timers, 2)
    Test.equal(timers[2].delay, 0.1)

    timers[2].callback()
    Test.equal(reconcileCalls, 2)
    Test.truthy(string.find(
        messages[2],
        "3 profile changes applied automatically",
        1,
        true
    ))
    Test.equal(shown, 0)
end)

Test.run("registers automatic character export cache events", function()
    Test.contains(registered, "PLAYER_LOGIN")
    Test.contains(registered, "PLAYER_REGEN_ENABLED")
    Test.contains(registered, "TRADE_SKILL_SHOW")
    Test.contains(registered, "TRADE_SKILL_UPDATE")
    Test.contains(registered, "CRAFT_SHOW")
    Test.contains(registered, "CRAFT_UPDATE")
    Test.contains(registered, "TAXIMAP_OPENED")
    Test.contains(registered, "BANKFRAME_OPENED")
    Test.contains(registered, "PLAYERBANKSLOTS_CHANGED")
    Test.contains(registered, "PLAYERBANKBAGSLOTS_CHANGED")

    local timerCount = #timers
    eventHandler(nil, "TRADE_SKILL_SHOW")
    eventHandler(nil, "CRAFT_SHOW")
    eventHandler(nil, "TAXIMAP_OPENED")
    eventHandler(nil, "BANKFRAME_OPENED")
    eventHandler(nil, "PLAYERBANKSLOTS_CHANGED")
    eventHandler(nil, "PLAYERBANKBAGSLOTS_CHANGED")

    Test.equal(recipeCacheUpdates[1].database, AutoModDB)
    Test.equal(recipeCacheUpdates[1].source, "trade")
    Test.equal(recipeCacheUpdates[2].source, "craft")
    Test.equal(flightPathCacheUpdates[1], AutoModDB)
    Test.equal(#timers, timerCount + 1)
    Test.equal(timers[timerCount + 1].delay, 0.1)
    timers[timerCount + 1].callback()
    Test.equal(#flightPathCacheUpdates, 2)
    Test.equal(flightPathCacheUpdates[2], AutoModDB)
    Test.equal(#bankCacheUpdates, 3)
    Test.equal(bankCacheUpdates[1], AutoModDB)
end)

Test.run("opens profiles for unknown slash commands", function()
    SlashCmdList.AUTOMOD("profiles")

    Test.equal(toggled, 1)
end)

Test.run("does not reconcile when this character has no profiles", function()
    profilesAvailable = false
    AutoModDB = nil
    local previousReconcileCalls = reconcileCalls
    local previousTimerCount = #timers

    eventHandler(nil, "PLAYER_LOGIN")

    Test.falsy(namespace.Preset)
    Test.falsy(AutoModDB.activeProfileID)
    Test.falsy(AutoModDB.selectedProfileID)
    Test.equal(#timers, previousTimerCount + 1)

    timers[#timers].callback()
    Test.equal(reconcileCalls, previousReconcileCalls)
end)

Test.finish()
