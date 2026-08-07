local Test = dofile("tests/testlib.lua")
local namespace = {}

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Profiles.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Preset.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/ProfileCodec.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/Reconciler.lua"))("AutoMod", namespace)

local Codec = namespace.ProfileCodec

local function decodedCopy(profile)
    local result = Codec.Decode(Codec.Export(profile), namespace.Planner)
    Test.truthy(result.ok, result.error)
    return result.profile
end

Test.run("round trips a complete profile with multiline macros", function()
    local source = namespace.Profiles:Get("gnome-mage-leveling-v1")
    local exported = Codec.Export(source)
    local decoded = Codec.Decode(exported, namespace.Planner)

    Test.truthy(string.find(
        exported,
        "AUTOMOD_PROFILE_V1",
        1,
        true
    ) == 1)
    Test.truthy(decoded.ok, decoded.error)
    Test.truthy(string.find(
        exported,
        "/cast [@mouseover",
        1,
        true
    ))
    Test.equal(decoded.profile.id, source.id)
    Test.equal(decoded.profile.title, source.title)
    Test.equal(
        decoded.profile.macros[1].body,
        source.macros[1].body
    )
    Test.equal(Codec.Export(decoded.profile), exported)
    Test.equal(
        #namespace.Planner.ValidatePreset(decoded.profile),
        0
    )
end)

Test.run("round trips multiple profile value definitions", function()
    local source = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    source.variables = {
        { name = "tank", label = "Tank name", kind = "player" },
        { name = "healer", label = "Healer name", kind = "player" },
    }
    source.macros[1].body = "/assist {{tank}}\n/target {{healer}}"

    local decoded = Codec.Decode(Codec.Export(source), namespace.Planner)

    Test.truthy(decoded.ok, decoded.error)
    Test.equal(#decoded.profile.variables, 2)
    Test.equal(decoded.profile.variables[1].name, "tank")
    Test.equal(decoded.profile.variables[2].label, "Healer name")
end)

Test.run("rejects executable script commands in imported macros", function()
    local profile = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    profile.macros[1].body = '/run print("unexpected")'

    local result = Codec.Decode(
        Codec.Export(profile),
        namespace.Planner
    )

    Test.falsy(result.ok)
    Test.truthy(string.find(
        result.error,
        "unsupported imported command /run",
        1,
        true
    ))
end)

Test.run("round trips string macro icons supported by the profile contract", function()
    local profile = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    profile.macros[1].icon = "Interface\\Icons\\Spell_Nature_Polymorph"

    local result = Codec.Decode(
        Codec.Export(profile),
        namespace.Planner
    )

    Test.truthy(result.ok, result.error)
    Test.equal(
        result.profile.macros[1].icon,
        "Interface\\Icons\\Spell_Nature_Polymorph"
    )
end)

Test.run("rejects imported metadata that would overwhelm the profile UI", function()
    local profile = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    profile.title = string.rep("x", 81)

    local result = Codec.Decode(
        Codec.Export(profile),
        namespace.Planner
    )

    Test.falsy(result.ok)
    Test.truthy(string.find(
        result.error,
        "title",
        1,
        true
    ))
end)

Test.run("rejects executable Lua and malformed encoded text", function()
    local luaResult = Codec.Decode(
        'return { id = "unsafe", title = "Unsafe" }',
        namespace.Planner
    )
    Test.falsy(luaResult.ok)
    Test.truthy(string.find(
        luaResult.error,
        "AUTOMOD_PROFILE_V1",
        1,
        true
    ))

    local malformed = table.concat({
        "AUTOMOD_PROFILE_V1",
        "profile\tbad%ZZ\tBroken\t1\t1\t\tMAGE\tGnome",
        "end",
    }, "\n")
    local malformedResult = Codec.Decode(malformed, namespace.Planner)
    Test.falsy(malformedResult.ok)
    Test.truthy(string.find(
        malformedResult.error,
        "percent encoding",
        1,
        true
    ))
end)

Test.run("accepts visible TAB tokens from an LLM response", function()
    local source = namespace.Profiles:Get("gnome-mage-leveling-v1")
    local visible = Codec.Export(source):gsub("\t", "<TAB>")
    local decoded = Codec.Decode(visible, namespace.Planner)

    Test.truthy(decoded.ok, decoded.error)
    Test.equal(decoded.profile.id, source.id)
    Test.equal(decoded.profile.macros[1].body, source.macros[1].body)
end)

Test.run("explains that spaces cannot separate profile fields", function()
    local spaced = table.concat({
        "AUTOMOD_PROFILE_V1",
        "profile gnome-mage-pvp-v1 Gnome Mage PvP 1 1 PvP MAGE Gnome",
        "end",
    }, "\n")
    local decoded = Codec.Decode(spaced, namespace.Planner)

    Test.falsy(decoded.ok)
    Test.truthy(string.find(decoded.error, "<TAB>", 1, true))
    Test.truthy(string.find(decoded.error, "not spaces", 1, true))
end)

Test.run("explains when copied profile fields have no separators", function()
    local collapsed = table.concat({
        "AUTOMOD_PROFILE_V1",
        "profilegnome-mage-dungeon-v1Gnome Mage Dungeon Utility",
        "end",
    }, "\n")
    local decoded = Codec.Decode(collapsed, namespace.Planner)

    Test.falsy(decoded.ok)
    Test.truthy(string.find(decoded.error, "<TAB>", 1, true))
    Test.truthy(string.find(
        decoded.error,
        "no field separators",
        1,
        true
    ))
end)

Test.run("imports only a new profile for one character", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    registry:Register(leveling, { default = true })

    local farming = decodedCopy(leveling)
    farming.id = "gnome-mage-farming-v1"
    farming.title = "Gnome Mage Farming"
    farming.version = 1
    local database = {}

    local result = Codec.Import(
        Codec.Export(farming),
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(result.ok, result.error)
    Test.falsy(result.replaced)
    Test.falsy(result.versionAdjusted)
    Test.equal(registry:Get(farming.id).title, "Gnome Mage Farming")
    Test.equal(#database.importedProfiles, 1)
    Test.equal(database.importedProfiles[1], result.profile)
end)

Test.run("refuses to import over an existing profile", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    registry:Register(leveling, { default = true })

    local duplicate = decodedCopy(leveling)
    duplicate.title = "Accidental Replacement"
    local database = {}
    local result = Codec.Import(
        Codec.Export(duplicate),
        database,
        registry,
        namespace.Planner
    )

    Test.falsy(result.ok)
    Test.truthy(string.find(result.error, "Use Replace", 1, true))
    Test.equal(registry:Get(leveling.id), leveling)
    Test.equal(#(database.importedProfiles or {}), 0)
end)

Test.run("replaces only an existing profile for one character", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    registry:Register(leveling, { default = true })

    local replacement = decodedCopy(leveling)
    replacement.title = "My Gnome Mage Leveling"
    replacement.description = "A personal leveling variation."
    replacement.version = leveling.version
    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = leveling.id,
    }

    local result = Codec.Replace(
        Codec.Export(replacement),
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(result.ok, result.error)
    Test.truthy(result.replaced)
    Test.truthy(result.versionAdjusted)
    Test.equal(result.profile.version, leveling.version + 1)
    Test.equal(
        registry:Get(leveling.id).title,
        "My Gnome Mage Leveling"
    )
    Test.equal(#database.importedProfiles, 1)
    Test.equal(database.importedProfiles[1], result.profile)
    Test.equal(database.activeProfileID, leveling.id)
    Test.equal(database.selectedProfileID, leveling.id)
end)

Test.run("replacement keeps only the latest profile family entry", function()
    local registry = namespace.Profiles.New()
    local original = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    original.id = "omapaladin-hardcore-duo-v1"
    original.title = "Hardcore Duo"
    registry:Register(original, { default = true })

    local replacement = decodedCopy(original)
    replacement.id = "omapaladin-hardcore-duo-v3"
    replacement.description = "Latest Hardcore Duo controls."
    local database = {
        activeProfileID = original.id,
        selectedProfileID = original.id,
        lastAppliedPresetID = original.id,
        importedProfiles = {
            original,
        },
        profileVariables = {
            [original.id] = {
                tank = "Bigbear",
            },
        },
    }

    local result = Codec.Replace(
        Codec.Export(replacement),
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(result.ok, result.error)
    Test.falsy(registry:Get(original.id))
    Test.equal(registry:Get(replacement.id), result.profile)
    Test.equal(#database.importedProfiles, 1)
    Test.equal(database.importedProfiles[1].id, replacement.id)
    Test.equal(database.activeProfileID, replacement.id)
    Test.equal(database.selectedProfileID, replacement.id)
    Test.falsy(database.lastAppliedPresetID)
    Test.falsy(database.profileVariables[original.id])
    Test.equal(database.profileVariables[replacement.id].tank, "Bigbear")
end)

Test.run("calculates the effective replacement version before saving", function()
    local existing = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local replacement = decodedCopy(existing)
    replacement.title = "Updated Gnome Mage Leveling"

    local version, adjusted =
        Codec.EffectiveReplacementVersion(replacement, existing)

    Test.equal(version, existing.version + 1)
    Test.truthy(adjusted)
    Test.equal(replacement.version, existing.version)
end)

Test.run("refuses to replace a profile that does not exist", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    registry:Register(leveling, { default = true })

    local farming = decodedCopy(leveling)
    farming.id = "gnome-mage-farming-v1"
    farming.title = "Gnome Mage Farming"
    local database = {}
    local result = Codec.Replace(
        Codec.Export(farming),
        database,
        registry,
        namespace.Planner
    )

    Test.falsy(result.ok)
    Test.truthy(string.find(result.error, "Use Create Profile", 1, true))
    Test.falsy(registry:Get(farming.id))
    Test.equal(#(database.importedProfiles or {}), 0)
end)

Test.run("deletes only an inactive custom profile for one character", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local custom = decodedCopy(leveling)
    custom.id = "gnome-mage-pvp-v1"
    custom.title = "Gnome Mage PvP"
    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    registry:Register(custom)
    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = custom.id,
        importedProfiles = {
            custom,
        },
    }

    local result = Codec.Delete(custom.id, database, registry)

    Test.truthy(result.ok, result.error)
    Test.equal(result.profile, custom)
    Test.falsy(registry:Get(custom.id))
    Test.equal(#database.importedProfiles, 0)
    Test.equal(database.activeProfileID, leveling.id)
    Test.equal(database.selectedProfileID, leveling.id)
end)

Test.run("deletes an active custom profile and selects a fallback", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local custom = decodedCopy(leveling)
    custom.id = "gnome-mage-pvp-v1"
    custom.title = "Gnome Mage PvP"
    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    registry:Register(custom)
    local database = {
        activeProfileID = custom.id,
        selectedProfileID = custom.id,
        activeProfileTitle = custom.title,
        lastAppliedPresetID = custom.id,
        lastAppliedPresetVersion = custom.version,
        autoApplySuppressedPresetID = custom.id,
        autoApplySuppressedPresetVersion = custom.version,
        currentControlNotes = "Existing controls remain in game.",
        importedProfiles = {
            custom,
        },
    }

    local result = Codec.Delete(custom.id, database, registry)

    Test.truthy(result.ok, result.error)
    Test.equal(result.profile, custom)
    Test.equal(result.selected, leveling)
    Test.falsy(registry:Get(custom.id))
    Test.equal(registry:Get(leveling.id), leveling)
    Test.equal(#database.importedProfiles, 0)
    Test.equal(database.activeProfileID, leveling.id)
    Test.equal(database.activeProfileTitle, leveling.title)
    Test.equal(database.selectedProfileID, leveling.id)
    Test.falsy(database.lastAppliedPresetID)
    Test.falsy(database.lastAppliedPresetVersion)
    Test.equal(
        database.autoApplySuppressedPresetID,
        leveling.id
    )
    Test.equal(
        database.autoApplySuppressedPresetVersion,
        leveling.version
    )
    Test.falsy(database.currentControlNotes)
    Test.equal(
        namespace.Reconciler.Reconcile(
            leveling,
            database,
            {
                planner = namespace.Planner,
            }
        ).status,
        "suppressed"
    )
end)

Test.run("deletes a built-in profile for one character across reloads", function()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local dungeons = decodedCopy(
        namespace.Profiles:Get("gnome-mage-dungeons-v1")
    )
    local registry = namespace.Profiles.New()
    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    registry:Register(dungeons, {
        builtIn = true,
    })
    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = leveling.id,
    }

    local result = Codec.Delete(leveling.id, database, registry)

    Test.truthy(result.ok, result.error)
    Test.truthy(result.builtIn)
    Test.falsy(registry:Get(leveling.id))
    Test.equal(result.selected, dungeons)
    Test.truthy(database.deletedProfileIDs[leveling.id])

    local reloadedRegistry = namespace.Profiles.New()
    reloadedRegistry:Register(decodedCopy(leveling), {
        default = true,
        builtIn = true,
    })
    reloadedRegistry:Register(decodedCopy(dungeons), {
        builtIn = true,
    })
    local loaded = Codec.LoadImported(
        database,
        reloadedRegistry,
        namespace.Planner
    )

    Test.truthy(loaded.ok)
    Test.falsy(reloadedRegistry:Get(leveling.id))
    Test.equal(
        reloadedRegistry:Default().id,
        dungeons.id
    )
end)

Test.run("deletes a replaced built-in instead of resetting it", function()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local dungeons = decodedCopy(
        namespace.Profiles:Get("gnome-mage-dungeons-v1")
    )
    local replacement = decodedCopy(leveling)
    replacement.title = "My Gnome Mage Leveling"
    local registry = namespace.Profiles.New()
    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    registry:Register(dungeons, {
        builtIn = true,
    })
    registry:Replace(replacement)
    local database = {
        activeProfileID = dungeons.id,
        selectedProfileID = leveling.id,
        importedProfiles = {
            replacement,
        },
    }

    local result = Codec.Delete(leveling.id, database, registry)

    Test.truthy(result.ok, result.error)
    Test.equal(result.profile, replacement)
    Test.truthy(result.builtIn)
    Test.falsy(result.reset)
    Test.falsy(registry:Get(leveling.id))
    Test.equal(#database.importedProfiles, 0)
    Test.truthy(database.deletedProfileIDs[leveling.id])
end)

Test.run("creating a deleted built-in id makes it available again", function()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local dungeons = decodedCopy(
        namespace.Profiles:Get("gnome-mage-dungeons-v1")
    )
    local registry = namespace.Profiles.New()
    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    registry:Register(dungeons, {
        builtIn = true,
    })
    local database = {
        activeProfileID = dungeons.id,
        selectedProfileID = leveling.id,
    }
    local deleted = Codec.Delete(leveling.id, database, registry)
    Test.truthy(deleted.ok, deleted.error)

    local recreated = decodedCopy(leveling)
    recreated.title = "Recreated Mage Leveling"
    local imported = Codec.Import(
        Codec.Export(recreated),
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(imported.ok, imported.error)
    Test.equal(registry:Get(leveling.id).title, recreated.title)
    Test.truthy(registry:IsOverride(leveling.id))
    Test.falsy(database.deletedProfileIDs[leveling.id])
    Test.equal(#database.importedProfiles, 1)
end)

Test.run("refuses to delete the last remaining profile", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    registry:Register(leveling, {
        default = true,
        builtIn = true,
    })
    local database = {
        activeProfileID = leveling.id,
        selectedProfileID = leveling.id,
    }

    local result = Codec.Delete(leveling.id, database, registry)

    Test.falsy(result.ok)
    Test.truthy(string.find(
        result.error,
        "last profile",
        1,
        true
    ))
    Test.equal(registry:Get(leveling.id), leveling)
end)

Test.run("replacing and resetting a built-in profile survives reloads", function()
    local bundled = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local registry = namespace.Profiles.New()
    registry:Register(bundled, {
        default = true,
        builtIn = true,
    })
    local replacement = decodedCopy(bundled)
    replacement.title = "My Gnome Mage Leveling"
    local database = {
        activeProfileID = bundled.id,
        selectedProfileID = bundled.id,
        lastAppliedPresetID = bundled.id,
        lastAppliedPresetVersion = bundled.version,
        autoApplySuppressedPresetID = bundled.id,
        autoApplySuppressedPresetVersion = bundled.version,
    }

    local replaced = Codec.Replace(
        Codec.Export(replacement),
        database,
        registry,
        namespace.Planner
    )
    Test.truthy(replaced.ok, replaced.error)
    Test.truthy(registry:IsOverride(bundled.id))

    local reloadedBundled = decodedCopy(bundled)
    local reloadedRegistry = namespace.Profiles.New()
    reloadedRegistry:Register(reloadedBundled, {
        default = true,
        builtIn = true,
    })
    local loaded = Codec.LoadImported(
        database,
        reloadedRegistry,
        namespace.Planner
    )
    Test.truthy(loaded.ok)
    Test.truthy(reloadedRegistry:IsOverride(bundled.id))
    Test.equal(
        reloadedRegistry:Get(bundled.id).title,
        "My Gnome Mage Leveling"
    )

    local reset = Codec.ResetBuiltIn(
        bundled.id,
        database,
        reloadedRegistry
    )
    Test.truthy(reset.ok, reset.error)
    Test.truthy(reset.reset)
    Test.equal(reset.profile.title, "My Gnome Mage Leveling")
    Test.equal(reset.selected.title, "Gnome Mage Leveling")
    Test.falsy(reloadedRegistry:IsOverride(bundled.id))
    Test.equal(#database.importedProfiles, 0)
    Test.falsy(database.lastAppliedPresetID)
    Test.falsy(database.lastAppliedPresetVersion)
    Test.falsy(database.autoApplySuppressedPresetID)
    Test.falsy(database.autoApplySuppressedPresetVersion)
    Test.equal(
        namespace.Reconciler.Reconcile(
            reset.selected,
            database,
            {
                planner = namespace.Planner,
                api = {
                    IsInCombat = function()
                        return true
                    end,
                },
            }
        ).status,
        "deferred"
    )

    local finalBundled = decodedCopy(bundled)
    local finalRegistry = namespace.Profiles.New()
    finalRegistry:Register(finalBundled, {
        default = true,
        builtIn = true,
    })
    local finalLoad = Codec.LoadImported(
        database,
        finalRegistry,
        namespace.Planner
    )
    Test.truthy(finalLoad.ok)
    Test.equal(finalRegistry:Get(bundled.id), finalBundled)
    Test.falsy(finalRegistry:IsOverride(bundled.id))
end)

Test.run("reset preserves revision markers for another profile", function()
    local bundled = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local replacement = decodedCopy(bundled)
    replacement.title = "My Gnome Mage Leveling"
    local registry = namespace.Profiles.New()
    registry:Register(bundled, {
        default = true,
        builtIn = true,
    })
    registry:Replace(replacement)
    local database = {
        activeProfileID = "another-profile",
        selectedProfileID = bundled.id,
        lastAppliedPresetID = "another-profile",
        lastAppliedPresetVersion = 4,
        autoApplySuppressedPresetID = "another-profile",
        autoApplySuppressedPresetVersion = 4,
        importedProfiles = {
            replacement,
        },
    }

    local reset = Codec.ResetBuiltIn(bundled.id, database, registry)

    Test.truthy(reset.ok, reset.error)
    Test.equal(database.lastAppliedPresetID, "another-profile")
    Test.equal(database.lastAppliedPresetVersion, 4)
    Test.equal(
        database.autoApplySuppressedPresetID,
        "another-profile"
    )
    Test.equal(database.autoApplySuppressedPresetVersion, 4)
end)

Test.run("replace canonicalizes duplicate saved profile records", function()
    local bundled = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local custom = decodedCopy(bundled)
    custom.id = "gnome-mage-farming-v1"
    custom.title = "Old Farming Profile"
    local stale = decodedCopy(custom)
    stale.title = "Stale Farming Profile"
    local replacement = decodedCopy(custom)
    replacement.title = "Current Farming Profile"
    local registry = namespace.Profiles.New()
    registry:Register(bundled, {
        default = true,
        builtIn = true,
    })
    registry:Register(custom)
    local database = {
        importedProfiles = {
            custom,
            stale,
        },
    }

    local result = Codec.Replace(
        Codec.Export(replacement),
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(result.ok, result.error)
    Test.equal(#database.importedProfiles, 1)
    Test.equal(
        database.importedProfiles[1].title,
        "Current Farming Profile"
    )

    local freshRegistry = namespace.Profiles.New()
    freshRegistry:Register(decodedCopy(bundled), {
        default = true,
        builtIn = true,
    })
    local loaded = Codec.LoadImported(
        database,
        freshRegistry,
        namespace.Planner
    )
    Test.truthy(loaded.ok)
    Test.equal(
        freshRegistry:Get(custom.id).title,
        "Current Farming Profile"
    )
end)

Test.run("delete removes every duplicate saved profile record", function()
    local bundled = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local custom = decodedCopy(bundled)
    custom.id = "gnome-mage-farming-v1"
    custom.title = "Farming Profile"
    local duplicate = decodedCopy(custom)
    duplicate.title = "Duplicate Farming Profile"
    local registry = namespace.Profiles.New()
    registry:Register(bundled, {
        default = true,
        builtIn = true,
    })
    registry:Register(custom)
    local database = {
        activeProfileID = bundled.id,
        selectedProfileID = custom.id,
        importedProfiles = {
            custom,
            duplicate,
        },
    }

    local result = Codec.Delete(custom.id, database, registry)

    Test.truthy(result.ok, result.error)
    Test.equal(#database.importedProfiles, 0)

    local freshRegistry = namespace.Profiles.New()
    freshRegistry:Register(decodedCopy(bundled), {
        default = true,
        builtIn = true,
    })
    local loaded = Codec.LoadImported(
        database,
        freshRegistry,
        namespace.Planner
    )
    Test.truthy(loaded.ok)
    Test.falsy(freshRegistry:Get(custom.id))
end)

Test.run("loads saved imports into a fresh registry in stored order", function()
    local builtInLeveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    local builtInDungeons = decodedCopy(
        namespace.Profiles:Get("gnome-mage-dungeons-v1")
    )
    local replacement = decodedCopy(builtInDungeons)
    replacement.title = "My Dungeon Profile"
    replacement.version = builtInDungeons.version + 1
    local extra = decodedCopy(builtInLeveling)
    extra.id = "gnome-mage-farming-v1"
    extra.title = "Gnome Mage Farming"
    extra.version = 1

    local registry = namespace.Profiles.New()
    registry:Register(builtInLeveling, { default = true })
    registry:Register(builtInDungeons)
    local database = {
        importedProfiles = {
            replacement,
            extra,
        },
    }

    local result = Codec.LoadImported(
        database,
        registry,
        namespace.Planner
    )
    local all = registry:All()

    Test.equal(#result.errors, 0)
    Test.equal(all[1].id, builtInLeveling.id)
    Test.equal(all[2].title, "My Dungeon Profile")
    Test.equal(all[3].id, extra.id)
end)

Test.run("load keeps only the latest saved profile family entry", function()
    local original = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    original.id = "omapaladin-hardcore-duo-v1"
    original.title = "Hardcore Duo"
    local replacement = decodedCopy(original)
    replacement.id = "omapaladin-hardcore-duo-v3"
    replacement.description = "Latest Hardcore Duo controls."

    local registry = namespace.Profiles.New()
    local database = {
        activeProfileID = original.id,
        selectedProfileID = original.id,
        importedProfiles = {
            original,
            replacement,
        },
    }

    local result = Codec.LoadImported(
        database,
        registry,
        namespace.Planner
    )

    Test.truthy(result.ok)
    Test.equal(#database.importedProfiles, 1)
    Test.equal(database.importedProfiles[1].id, replacement.id)
    Test.falsy(registry:Get(original.id))
    Test.equal(
        registry:Get(replacement.id).description,
        "Latest Hardcore Duo controls."
    )
    Test.equal(database.activeProfileID, replacement.id)
    Test.equal(database.selectedProfileID, replacement.id)
end)

Test.run("does not replace a profile when validation fails", function()
    local registry = namespace.Profiles.New()
    local leveling = decodedCopy(
        namespace.Profiles:Get("gnome-mage-leveling-v1")
    )
    registry:Register(leveling, { default = true })

    local invalid = decodedCopy(leveling)
    invalid.title = "Invalid Duplicate Binding"
    invalid.bindings[2].key = invalid.bindings[1].key
    local database = {}
    local result = Codec.Import(
        Codec.Export(invalid),
        database,
        registry,
        namespace.Planner
    )

    Test.falsy(result.ok)
    Test.equal(registry:Get(leveling.id), leveling)
    Test.equal(#(database.importedProfiles or {}), 0)
end)

Test.finish()
