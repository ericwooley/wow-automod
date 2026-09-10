local Test = dofile("tests/testlib.lua")
local namespace = {}

MAX_ACCOUNT_MACROS = 120

local macros = {
    [5] = {
        name = "SharedName",
        icon = 134400,
        body = "/say shared",
    },
    [121] = {
        name = "CharacterName",
        icon = 134400,
        body = "/say character",
    },
}
local editedMacro

GetMacroIndexByName = function(name)
    for index, macro in pairs(macros) do
        if macro.name == name then
            return index
        end
    end

    return 0
end

GetMacroInfo = function(index)
    local macro = macros[index]
    if macro then
        return macro.name, macro.icon, macro.body
    end
end

EditMacro = function(index, name, icon, body)
    editedMacro = {
        index = index,
        name = name,
        icon = icon,
        body = body,
    }
    macros[index] = {
        name = name,
        icon = icon,
        body = body,
    }
end

CreateMacro = function(name, icon, body, perCharacter)
    local index = perCharacter and 122 or 6
    macros[index] = {
        name = name,
        icon = icon,
        body = body,
    }
    return index
end

DeleteMacro = function(index)
    macros[index] = nil
end

local actions = {
    [1] = { kind = "spell", id = 116 },
    [2] = { kind = "item", id = 6948 },
}
local cursor
local clearCount = 0

C_Spell = {
    GetSpellName = function(spellID)
        return "Spell " .. spellID
    end,
    PickupSpell = function(spellID)
        cursor = { kind = "spell", id = spellID }
    end,
}

C_Item = {
    PickupItem = function(itemID)
        cursor = { kind = "item", id = itemID }
    end,
}

GetActionInfo = function(slot)
    local action = actions[slot]
    if action then
        return action.kind, action.id, action.subtype
    end
end

GetCursorInfo = function()
    if cursor then
        return cursor.kind, cursor.id
    end
end

ClearCursor = function()
    cursor = nil
    clearCount = clearCount + 1
end

PickupMacro = function(index)
    cursor = { kind = "macro", id = index }
end

PickupAction = function(slot)
    cursor = actions[slot]
    actions[slot] = nil
end

PlaceAction = function(slot)
    if cursor then
        actions[slot] = {
            kind = cursor.kind,
            id = cursor.id,
            subtype = cursor.subtype,
        }
    end
end

HasAction = function(slot)
    return actions[slot] ~= nil
end

local bindings = {
    ["3"] = "ACTIONBUTTON9",
}
local savedBindings = 0

GetBindingAction = function(key)
    return bindings[key] or ""
end

SetBinding = function(key, command)
    bindings[key] = command
    return true
end

GetCurrentBindingSet = function()
    return 2
end

SaveBindings = function(bindingSet)
    Test.equal(bindingSet, 2)
    savedBindings = savedBindings + 1
    return true
end

local cvars = {
    alwaysShowActionBars = "0",
}

GetCVar = function(name)
    return cvars[name]
end

SetCVar = function(name, value)
    cvars[name] = tostring(value)
end

assert(loadfile("AutoMod/Planner.lua"))("AutoMod", namespace)
assert(loadfile("AutoMod/WoWAPI.lua"))("AutoMod", namespace)

Test.run("captured action capability flags are serializable booleans", function()
    local spell = namespace.API:GetAction(1)
    local item = namespace.API:GetAction(2)

    Test.equal(type(spell.restorable), "boolean")
    Test.truthy(spell.restorable)
    Test.equal(type(item.restorable), "boolean")
    Test.truthy(item.restorable)
end)

Test.run("derives macro scope from its index", function()
    Test.equal(namespace.API:GetMacro("SharedName").perCharacter, false)
    Test.equal(namespace.API:GetMacro("CharacterName").perCharacter, true)
end)

Test.run("refuses to edit an account macro as a character macro", function()
    editedMacro = nil

    local ok = namespace.API:ApplyMacro({
        name = "SharedName",
        after = {
            exists = true,
            name = "SharedName",
            icon = 134400,
            body = "/say character",
            perCharacter = true,
        },
    })

    Test.falsy(ok)
    Test.falsy(editedMacro)
    Test.equal(macros[5].body, "/say shared")
end)

Test.run("creates and removes a character macro", function()
    local change = {
        name = "Temporary",
        after = {
            exists = true,
            name = "Temporary",
            icon = 134400,
            body = "/say temporary",
            perCharacter = true,
        },
    }

    Test.truthy(namespace.API:ApplyMacro(change))
    Test.equal(namespace.API:GetMacro("Temporary").body, "/say temporary")
    Test.truthy(namespace.API:RestoreMacro({
        exists = false,
        name = "Temporary",
    }, change))
    Test.falsy(namespace.API:GetMacro("Temporary").exists)
end)

Test.run("does not delete a replacement macro from another scope", function()
    local change = {
        name = "Temporary",
        after = {
            exists = true,
            name = "Temporary",
            icon = 134400,
            body = "/say temporary",
            perCharacter = true,
        },
    }
    macros[6] = {
        name = "Temporary",
        icon = 134400,
        body = "/say account replacement",
    }

    local ok = namespace.API:RestoreMacro({
        exists = false,
        name = "Temporary",
    }, change)

    Test.falsy(ok)
    Test.equal(macros[6].body, "/say account replacement")
    macros[6] = nil
end)

Test.run("places and restores an action with cursor cleanup", function()
    local before = namespace.API:GetAction(3)
    local change = {
        slot = 3,
        after = {
            kind = "macro",
            name = "CharacterName",
        },
    }

    Test.truthy(namespace.API:ApplyAction(change))
    Test.equal(namespace.API:GetAction(3).name, "CharacterName")
    Test.falsy(cursor)

    Test.truthy(namespace.API:RestoreAction(before, change))
    Test.falsy(namespace.API:GetAction(3).kind)
    Test.falsy(cursor)
    Test.truthy(clearCount > 0)
end)

Test.run("captures every managed warrior stance slot", function()
    local previousUnitClass = UnitClass
    local previousUnitRace = UnitRace
    local previousGetKnownSpells = namespace.API.GetKnownSpells
    UnitClass = function()
        return "Warrior", "WARRIOR"
    end
    UnitRace = function()
        return "Human", "Human"
    end
    namespace.API.GetKnownSpells = function()
        return {}
    end
    actions[73] = { kind = "spell", id = 2457 }
    actions[85] = { kind = "spell", id = 71 }
    actions[97] = { kind = "spell", id = 2458 }

    local state = namespace.API:CaptureState({
        actions = {
            { slot = 1, kind = "spell", name = "Heroic Strike" },
        },
    })

    Test.equal(state.actions[1].id, 116)
    Test.equal(state.actions[73].id, 2457)
    Test.equal(state.actions[85].id, 71)
    Test.equal(state.actions[97].id, 2458)

    actions[73] = nil
    actions[85] = nil
    actions[97] = nil
    namespace.API.GetKnownSpells = previousGetKnownSpells
    UnitClass = previousUnitClass
    UnitRace = previousUnitRace
end)

Test.run("clears the cursor when action pickup fails", function()
    cursor = { kind = "item", id = 1 }

    local ok = namespace.API:ApplyAction({
        slot = 3,
        after = {
            kind = "macro",
            name = "MissingMacro",
        },
    })

    Test.falsy(ok)
    Test.falsy(cursor)
end)

Test.run("applies restores and saves bindings", function()
    local change = {
        key = "3",
        after = "ACTIONBUTTON3",
    }
    local before = namespace.API:CaptureBinding(change)

    Test.truthy(namespace.API:ApplyBinding(change))
    Test.equal(bindings["3"], "ACTIONBUTTON3")
    Test.truthy(namespace.API:RestoreBinding(before, change))
    Test.equal(bindings["3"], "ACTIONBUTTON9")
    Test.truthy(namespace.API:SaveBindings())
    Test.equal(savedBindings, 1)
end)

Test.run("applies and restores supported cvars", function()
    local change = {
        name = "alwaysShowActionBars",
        after = "1",
    }
    local before = namespace.API:CaptureCVar(change)

    Test.truthy(namespace.API:ApplyCVar(change))
    Test.equal(cvars.alwaysShowActionBars, "1")
    Test.truthy(namespace.API:RestoreCVar(before, change))
    Test.equal(cvars.alwaysShowActionBars, "0")
end)

Test.run("captures complete character context for an LLM prompt", function()
    BOOKTYPE_SPELL = "spell"
    GetNumSpellTabs = function()
        return 2
    end
    GetSpellTabInfo = function(index)
        if index == 1 then
            return "Arcane", nil, 0, 1
        end
        return "Frost", nil, 1, 1
    end
    GetSpellBookItemName = function(index)
        if index == 1 then
            return "Arcane Intellect", "Rank 1"
        end
        return "Frostbolt", "Rank 2"
    end
    GetSpellBookItemInfo = function(index)
        return "SPELL", index == 1 and 1459 or 205
    end

    local skillLines = {
        { "Professions", true, nil, nil, nil, nil, nil },
        { "Tailoring", false, nil, 42, 0, 3, 75 },
    }
    GetNumSkillLines = function()
        return #skillLines
    end
    GetSkillLineInfo = function(index)
        return unpack(skillLines[index])
    end

    GetNumTalentTabs = function()
        return 1
    end
    GetTalentTabInfo = function()
        return "Frost"
    end
    GetNumTalents = function()
        return 1
    end
    GetTalentInfo = function()
        return "Improved Frostbolt", nil, 1, 1, 1, 5
    end

    UnitName = function()
        return "Omamagadin"
    end
    GetRealmName = function()
        return "Whitemane"
    end
    UnitLevel = function()
        return 10
    end
    UnitClass = function()
        return "Mage", "MAGE"
    end
    UnitRace = function()
        return "Gnome", "Gnome"
    end
    UnitFactionGroup = function()
        return "Alliance"
    end
    WOW_PROJECT_ID = 2
    WOW_PROJECT_CLASSIC = 2
    WOW_PROJECT_MAINLINE = 1
    GetBuildInfo = function()
        return "1.15.9", "68940", "Aug 5 2026", 11509
    end
    GetBindingKey = function(command)
        if command == "ACTIONBUTTON1" then
            return "1", "BUTTON5"
        end
    end

    local context = namespace.API:CaptureCharacterContext()

    Test.equal(context.name, "Omamagadin")
    Test.equal(context.realm, "Whitemane")
    Test.equal(context.level, 10)
    Test.equal(context.client.name, "World of Warcraft Classic Era")
    Test.equal(context.client.version, "1.15.9")
    Test.equal(context.client.build, "68940")
    Test.equal(context.client.interfaceVersion, 11509)
    Test.equal(context.classToken, "MAGE")
    Test.equal(context.raceName, "Gnome")
    Test.equal(context.faction, "Alliance")
    Test.equal(#context.abilities, 2)
    Test.equal(context.abilities[1].section, "Arcane")
    Test.equal(context.abilities[1].rank, "Rank 1")
    Test.equal(context.abilities[2].spellID, 205)
    Test.equal(#context.skills, 1)
    Test.equal(context.skills[1].category, "Professions")
    Test.equal(context.skills[1].rank, 42)
    Test.equal(context.skills[1].modifier, 3)
    Test.equal(#context.talents, 1)
    Test.equal(context.talents[1].name, "Improved Frostbolt")
    Test.equal(context.talents[1].rank, 1)
    Test.equal(#context.actions, 12)
    Test.equal(context.actions[1].slot, 1)
    Test.equal(context.actions[1].kind, "spell")
    Test.equal(context.actions[1].keys[1], "1")
    Test.equal(context.actions[1].keys[2], "BUTTON5")
end)

Test.run("captures abilities through the modern Classic spellbook API", function()
    Enum = {
        SpellBookSpellBank = {
            Player = 1,
        },
    }
    C_Spell.GetSpellSubtext = function(spellID)
        return spellID == 1459 and "Rank 1" or "Rank 2"
    end
    C_SpellBook = {
        GetNumSpellBookSkillLines = function()
            return 1
        end,
        GetSpellBookSkillLineInfo = function()
            return {
                name = "Arcane",
                itemIndexOffset = 0,
                numSpellBookItems = 2,
            }
        end,
        GetSpellBookItemName = function(index)
            return index == 1 and "Arcane Intellect" or "Arcane Explosion"
        end,
        GetSpellBookItemInfo = function(index)
            return {
                spellID = index == 1 and 1459 or 1449,
            }
        end,
    }

    local abilities = namespace.API:GetSpellbookAbilities()

    Test.equal(#abilities, 2)
    Test.equal(abilities[1].section, "Arcane")
    Test.equal(abilities[1].name, "Arcane Intellect")
    Test.equal(abilities[1].rank, "Rank 1")
    Test.equal(abilities[2].spellID, 1449)

    C_SpellBook = nil
    C_Spell.GetSpellSubtext = nil
    Enum = nil
end)

Test.run("captures and caches trade skill recipes", function()
    time = function()
        return 1787662800
    end
    GetTradeSkillLine = function()
        return "Tailoring", 42, 75
    end
    GetNumTradeSkills = function()
        return 3
    end
    GetTradeSkillInfo = function(index)
        if index == 1 then
            return "Materials", "header"
        elseif index == 2 then
            return "Linen Bag", "optimal"
        end
        return "Brown Linen Robe", "medium"
    end
    GetTradeSkillRecipeLink = function(index)
        if index == 2 then
            return "|cffffd000|Henchant:3755|h[Linen Bag]|h|r"
        end
        return "|cffffd000|Henchant:7623|h[Brown Linen Robe]|h|r"
    end

    local database = {
        professionRecipes = {
            Alchemy = {
                name = "Alchemy",
                rank = 15,
                maxRank = 75,
                recipes = {
                    { name = "Minor Healing Potion", recipeID = 2330 },
                },
            },
            Tailoring = {
                name = "Tailoring",
                rank = 41,
                maxRank = 75,
                recipes = {
                    { name = "Red Linen Shirt", recipeID = 2392 },
                },
            },
        },
    }
    local captured = namespace.API:UpdateProfessionRecipeCache(
        database,
        "trade"
    )

    Test.equal(captured.name, "Tailoring")
    Test.equal(captured.rank, 42)
    Test.equal(captured.maxRank, 75)
    Test.equal(#captured.recipes, 3)
    Test.equal(captured.recipes[1].name, "Brown Linen Robe")
    Test.equal(captured.recipes[1].recipeID, 7623)
    Test.equal(captured.recipes[2].name, "Linen Bag")
    Test.equal(captured.recipes[2].recipeID, 3755)
    Test.equal(captured.recipes[3].name, "Red Linen Shirt")
    Test.equal(captured.recipes[3].recipeID, 2392)
    Test.equal(database.professionRecipes.Alchemy.name, "Alchemy")
    Test.equal(database.professionRecipes.Tailoring.capturedAt, 1787662800)

    GetTradeSkillLine = nil
    GetNumTradeSkills = nil
    GetTradeSkillInfo = nil
    GetTradeSkillRecipeLink = nil
end)

Test.run("captures enchanting recipes from the craft window", function()
    GetCraftName = function()
        return "Enchanting", 60, 75
    end
    GetNumCrafts = function()
        return 2
    end
    GetCraftInfo = function(index)
        if index == 1 then
            return "Boot Enchants", nil, "header"
        end
        return "Enchant Boots - Minor Speed", nil, "optimal"
    end
    GetCraftRecipeLink = function()
        return "|cffffd000|Henchant:13890|h[Enchant Boots - Minor Speed]|h|r"
    end

    local database = {}
    local captured = namespace.API:UpdateProfessionRecipeCache(
        database,
        "craft"
    )

    Test.equal(captured.name, "Enchanting")
    Test.equal(#captured.recipes, 1)
    Test.equal(captured.recipes[1].recipeID, 13890)

    GetCraftName = nil
    GetNumCrafts = nil
    GetCraftInfo = nil
    GetCraftRecipeLink = nil
end)

Test.run("finds uncached professions that have recipe windows", function()
    local database = {
        professionRecipes = {
            Enchanting = {
                name = "Enchanting",
                recipes = {
                    { name = "Enchant Bracer - Minor Health" },
                },
            },
        },
    }
    local missing = namespace.API:GetMissingRecipeProfessions(
        database,
        {
            { name = "Alchemy", rank = 124 },
            { name = "Enchanting", rank = 80 },
            { name = "Herbalism", rank = 140 },
            { name = "Mining", rank = 100 },
        }
    )

    Test.equal(#missing, 2)
    Test.equal(missing[1].name, "Alchemy")
    Test.equal(missing[1].spellName, "Alchemy")
    Test.equal(missing[1].source, "trade")
    Test.equal(missing[2].name, "Mining")
    Test.equal(missing[2].spellName, "Smelting")
end)

Test.run("captures missing profession recipes for an export tab click", function()
    local activeProfession
    local opened = {}
    local tradeCloses = 0
    local craftCloses = 0
    CastSpellByName = function(spellName)
        opened[#opened + 1] = spellName
        activeProfession = spellName
    end
    GetTradeSkillLine = function()
        if activeProfession == "Alchemy" then
            return "Alchemy", 124, 150
        end
        return "UNKNOWN", 0, 0
    end
    GetNumTradeSkills = function()
        return activeProfession == "Alchemy" and 2 or 0
    end
    GetTradeSkillInfo = function(index)
        if index == 1 then
            return "Consumable", "header"
        end
        return "Healing Potion", "optimal"
    end
    GetTradeSkillRecipeLink = function()
        return "|cffffd000|Henchant:3447|h[Healing Potion]|h|r"
    end
    CloseTradeSkill = function()
        tradeCloses = tradeCloses + 1
        activeProfession = nil
    end
    GetCraftName = function()
        if activeProfession == "Enchanting" then
            return "Enchanting", 80, 150
        end
    end
    GetNumCrafts = function()
        return activeProfession == "Enchanting" and 1 or 0
    end
    GetCraftInfo = function()
        return "Enchant Bracer - Minor Health", nil, "optimal"
    end
    GetCraftRecipeLink = function()
        return "|cffffd000|Henchant:7418|h[Enchant Bracer - Minor Health]|h|r"
    end
    CloseCraft = function()
        craftCloses = craftCloses + 1
        activeProfession = nil
    end
    TradeSkillFrame = {
        IsShown = function()
            return false
        end,
    }
    CraftFrame = {
        IsShown = function()
            return false
        end,
    }

    local database = {}
    local captured = namespace.API:CaptureMissingProfessionRecipes(
        database,
        {
            { name = "Alchemy", rank = 124 },
            { name = "Enchanting", rank = 80 },
        }
    )

    Test.equal(captured, 2)
    Test.equal(opened[1], "Alchemy")
    Test.equal(opened[2], "Enchanting")
    Test.equal(tradeCloses, 1)
    Test.equal(craftCloses, 1)
    Test.equal(
        database.professionRecipes.Alchemy.recipes[1].name,
        "Healing Potion"
    )
    Test.equal(
        database.professionRecipes.Enchanting.recipes[1].name,
        "Enchant Bracer - Minor Health"
    )

    CastSpellByName = nil
    GetTradeSkillLine = nil
    GetNumTradeSkills = nil
    GetTradeSkillInfo = nil
    GetTradeSkillRecipeLink = nil
    CloseTradeSkill = nil
    GetCraftName = nil
    GetNumCrafts = nil
    GetCraftInfo = nil
    GetCraftRecipeLink = nil
    CloseCraft = nil
    TradeSkillFrame = nil
    CraftFrame = nil
end)

Test.run("caches only current and reachable flight paths", function()
    time = function()
        return 1787749200
    end
    NumTaxiNodes = function()
        return 4
    end
    TaxiNodeName = function(index)
        return ({
            "Stormwind, Elwynn",
            "Ironforge, Dun Morogh",
            "Booty Bay, Stranglethorn",
            "Undiscovered Camp",
        })[index]
    end
    TaxiNodeGetType = function(index)
        return ({ "CURRENT", "REACHABLE", "DISTANT", "NONE" })[index]
    end

    local database = {
        flightPathCacheVersion = 1,
        flightPaths = {
            ["Menethil Harbor, Wetlands"] = {
                name = "Menethil Harbor, Wetlands",
                capturedAt = 1787662800,
            },
            ["Booty Bay, Stranglethorn"] = {
                name = "Booty Bay, Stranglethorn",
                capturedAt = 1787662800,
            },
            ["Undiscovered Camp"] = {
                name = "Undiscovered Camp",
                capturedAt = 1787662800,
            },
        },
    }
    local captured = namespace.API:UpdateFlightPathCache(database)
    local context = namespace.API:GetFlightPathContext(database)

    Test.equal(captured, 2)
    Test.equal(#context, 3)
    Test.equal(context[1].name, "Ironforge, Dun Morogh")
    Test.equal(context[2].name, "Menethil Harbor, Wetlands")
    Test.equal(context[3].name, "Stormwind, Elwynn")
    Test.equal(context[3].capturedAt, 1787749200)
    Test.falsy(database.flightPaths["Booty Bay, Stranglethorn"])
    Test.falsy(database.flightPaths["Undiscovered Camp"])

    time = nil
    NumTaxiNodes = nil
    TaxiNodeName = nil
    TaxiNodeGetType = nil
end)

Test.run("rebuilds the legacy flight path cache", function()
    time = function()
        return 1787749200
    end
    NumTaxiNodes = function()
        return 1
    end
    TaxiNodeName = function()
        return "Stormwind, Elwynn"
    end
    TaxiNodeGetType = function()
        return "REACHABLE"
    end

    local database = {
        flightPaths = {
            ["Cenarion Hold, Silithus"] = {
                name = "Cenarion Hold, Silithus",
                capturedAt = 1787662800,
            },
        },
    }
    local captured = namespace.API:UpdateFlightPathCache(database)
    local context = namespace.API:GetFlightPathContext(database)

    Test.equal(captured, 1)
    Test.equal(database.flightPathCacheVersion, 1)
    Test.equal(#context, 1)
    Test.equal(context[1].name, "Stormwind, Elwynn")
    Test.falsy(database.flightPaths["Cenarion Hold, Silithus"])

    time = nil
    NumTaxiNodes = nil
    TaxiNodeName = nil
    TaxiNodeGetType = nil
end)

Test.run("keeps cached flight paths when the taxi map is closed", function()
    NumTaxiNodes = function()
        error("taxi map is closed")
    end
    TaxiNodeName = function()
        return nil
    end
    TaxiNodeGetType = function()
        return nil
    end
    local database = {
        flightPaths = {
            ["Ironforge, Dun Morogh"] = {
                name = "Ironforge, Dun Morogh",
            },
        },
    }

    local captured = namespace.API:UpdateFlightPathCache(database)

    Test.equal(captured, 0)
    Test.truthy(database.flightPaths["Ironforge, Dun Morogh"])

    NumTaxiNodes = nil
    TaxiNodeName = nil
    TaxiNodeGetType = nil
end)

Test.run("keeps the legacy cache when no taxi nodes are available", function()
    time = function()
        return 1787749200
    end
    NumTaxiNodes = function()
        return 0
    end
    TaxiNodeName = function()
        return nil
    end
    TaxiNodeGetType = function()
        return nil
    end
    local database = {
        flightPaths = {
            ["Ironforge, Dun Morogh"] = {
                name = "Ironforge, Dun Morogh",
            },
        },
    }

    local captured = namespace.API:UpdateFlightPathCache(database)
    local cacheVersion = database.flightPathCacheVersion
    local cached = database.flightPaths["Ironforge, Dun Morogh"]

    time = nil
    NumTaxiNodes = nil
    TaxiNodeName = nil
    TaxiNodeGetType = nil

    Test.equal(captured, 0)
    Test.falsy(cacheVersion)
    Test.truthy(cached)
end)

Test.run("caches bank inventory while the bank is open", function()
    BANK_CONTAINER = -1
    NUM_BAG_SLOTS = 4
    NUM_BANKBAGSLOTS = 2
    time = function()
        return 1787752800
    end
    date = function()
        return "2026-08-26 10:00:00"
    end
    C_Container = {
        GetContainerNumSlots = function(bag)
            if bag == BANK_CONTAINER then
                return 2
            elseif bag == 5 then
                return 1
            end
            return 0
        end,
        GetContainerNumFreeSlots = function(bag)
            return bag == BANK_CONTAINER and 1 or 0, 0
        end,
        GetContainerItemInfo = function(bag, slot)
            if bag == BANK_CONTAINER and slot == 1 then
                return {
                    stackCount = 1,
                    quality = 1,
                    hyperlink = "|cffffffff|Hitem:6948|h[Hearthstone]|h|r",
                    itemID = 6948,
                    isBound = true,
                }
            elseif bag == 5 and slot == 1 then
                return {
                    stackCount = 5,
                    quality = 1,
                    hyperlink = "|cffffffff|Hitem:117|h[Tough Jerky]|h|r",
                    itemID = 117,
                }
            end
        end,
    }
    GetBagName = function(bag)
        return bag == 5 and "Traveler's Backpack" or nil
    end
    GetItemInfo = function(value)
        local itemID = tonumber(value)
            or tonumber(string.match(tostring(value), "item:(%d+)"))
        if itemID == 6948 then
            return "Hearthstone", nil, 1
        elseif itemID == 117 then
            return "Tough Jerky", nil, 1
        end
    end

    local database = {}
    local captured = namespace.API:UpdateBankCache(database)
    local context = namespace.API:GetBankInventoryContext(database)

    Test.equal(#captured.bags, 2)
    Test.equal(captured.capturedAt, 1787752800)
    Test.equal(captured.capturedAtText, "2026-08-26 10:00:00")
    Test.equal(context.bags[1].name, "Bank")
    Test.equal(context.bags[1].items[1].name, "Hearthstone")
    Test.equal(context.bags[2].name, "Traveler's Backpack")
    Test.equal(context.bags[2].items[1].count, 5)

    C_Container.GetContainerNumSlots = function()
        error("bank is closed")
    end
    Test.falsy(namespace.API:UpdateBankCache(database))
    Test.equal(
        namespace.API:GetBankInventoryContext(database).bags[1].items[1].name,
        "Hearthstone"
    )

    BANK_CONTAINER = nil
    NUM_BAG_SLOTS = nil
    NUM_BANKBAGSLOTS = nil
    time = nil
    date = nil
    C_Container = nil
    GetBagName = nil
    GetItemInfo = nil
end)

Test.run("captures the expanded read-only character export context", function()
    NUM_BAG_SLOTS = 1
    MAX_CHARACTER_MACROS = 18
    time = function()
        return 1787662800
    end
    date = function()
        return "2026-08-25 09:00:00"
    end
    GetGameTime = function()
        return 10, 5
    end
    UnitXP = function()
        return 4000
    end
    UnitXPMax = function()
        return 8000
    end
    GetXPExhaustion = function()
        return 2000
    end
    GetRestState = function()
        return 1, "Rested", 2
    end
    GetMoney = function()
        return 123456
    end
    GetGuildInfo = function()
        return "Moon Guard", "Member"
    end

    C_Map = {
        GetBestMapForUnit = function()
            return 1429
        end,
        GetPlayerMapPosition = function()
            return { x = 0.421, y = 0.652 }
        end,
    }
    GetRealZoneText = function()
        return "Elwynn Forest"
    end
    GetZoneText = function()
        return "Elwynn Forest"
    end
    GetSubZoneText = function()
        return "Goldshire"
    end
    GetMinimapZoneText = function()
        return "Goldshire"
    end
    GetBindLocation = function()
        return "Ironforge"
    end
    GetZonePVPInfo = function()
        return "friendly", false, "Alliance"
    end

    UnitPowerType = function()
        return 0, "MANA"
    end
    UnitHealth = function()
        return 500
    end
    UnitHealthMax = function()
        return 600
    end
    UnitPower = function()
        return 800
    end
    UnitPowerMax = function()
        return 1000
    end
    UnitArmor = function()
        return 140, 150, 150, 10, 0
    end
    UnitAttackPower = function()
        return 25, 5, 0
    end
    UnitRangedAttackPower = function()
        return 0, 0, 0
    end
    GetCritChance = function()
        return 4.5
    end
    UnitStat = function(_, index)
        return 10 + index, 11 + index, 1, 0
    end
    UnitAffectingCombat = function()
        return false
    end
    UnitIsDeadOrGhost = function()
        return false
    end
    IsResting = function()
        return true
    end
    IsMounted = function()
        return false
    end
    IsSwimming = function()
        return false
    end

    GetInventorySlotInfo = function(slot)
        if slot == "HeadSlot" then
            return 1
        end
    end
    GetInventoryItemID = function(_, slot)
        if slot == 1 then
            return 1001
        end
    end
    GetInventoryItemLink = function(_, slot)
        if slot == 1 then
            return "|cff1eff00|Hitem:1001|h[Apprentice Hat]|h|r"
        end
    end
    GetInventoryItemCount = function()
        return 1
    end
    GetInventoryItemDurability = function()
        return 20, 25
    end
    GetDetailedItemLevelInfo = function()
        return 11
    end
    GetItemInfo = function(value)
        local itemID = tonumber(value)
            or tonumber(string.match(tostring(value), "item:(%d+)"))
        if itemID == 1001 then
            return "Apprentice Hat",
                nil,
                2,
                10,
                5,
                "Armor",
                "Cloth",
                1,
                "INVTYPE_HEAD",
                nil,
                125
        elseif itemID == 6948 then
            return "Hearthstone",
                nil,
                1,
                1,
                1,
                "Miscellaneous",
                "Junk",
                1,
                "",
                nil,
                0
        end
    end

    C_Container = {
        GetContainerNumSlots = function(bag)
            if bag == 0 then
                return 2
            elseif bag > 0 then
                return 1
            end
            return 0
        end,
        GetContainerNumFreeSlots = function()
            return 1, 0
        end,
        GetContainerItemInfo = function(bag, slot)
            if bag == 0 and slot == 1 then
                return {
                    stackCount = 1,
                    quality = 1,
                    hyperlink = "|cffffffff|Hitem:6948|h[Hearthstone]|h|r",
                    itemID = 6948,
                    isBound = true,
                }
            end
        end,
    }
    GetBagName = function(bag)
        return "Bag " .. bag
    end

    C_QuestLog = {
        GetNumQuestLogEntries = function()
            return 2
        end,
        GetInfo = function(index)
            if index == 1 then
                return {
                    title = "Elwynn Forest",
                    isHeader = true,
                }
            end
            return {
                title = "The Fargodeep Mine",
                level = 7,
                questID = 62,
                isComplete = false,
            }
        end,
        GetQuestObjectives = function()
            return {
                {
                    text = "Explore the Fargodeep Mine",
                    finished = false,
                },
            }
        end,
    }

    GetNumFactions = function()
        return 2
    end
    GetFactionInfo = function(index)
        if index == 1 then
            return "Alliance",
                nil,
                nil,
                nil,
                nil,
                nil,
                nil,
                nil,
                true
        end
        return "Stormwind",
            "The human capital.",
            5,
            3000,
            9000,
            3500,
            false,
            false,
            false,
            false,
            true,
            true,
            false,
            72
    end

    GetNumBindings = function()
        return 1
    end
    GetBinding = function()
        return "ACTIONBUTTON1", "Action Bar", "1", "BUTTON5"
    end
    GetNumMacros = function()
        return 1, 1
    end
    UnitBuff = function(_, index)
        if index == 1 then
            return "Arcane Intellect",
                nil,
                1,
                nil,
                600,
                1000,
                "player",
                nil,
                nil,
                1459
        end
    end
    UnitDebuff = function()
        return nil
    end

    local database = {
        bankInventory = {
            capturedAt = 1787662600,
            capturedAtText = "2026-08-25 08:56:40",
            bags = {
                {
                    id = -1,
                    name = "Bank",
                    capacity = 24,
                    freeSlots = 23,
                    items = {
                        { slot = 1, id = 117, name = "Tough Jerky", count = 5 },
                    },
                },
            },
        },
        flightPaths = {
            ["Ironforge, Dun Morogh"] = {
                name = "Ironforge, Dun Morogh",
                capturedAt = 1787662700,
            },
        },
        professionRecipes = {
            Tailoring = {
                name = "Tailoring",
                rank = 42,
                maxRank = 75,
                capturedAt = 1787662700,
                recipes = {
                    { name = "Linen Bag", recipeID = 3755 },
                },
            },
        },
    }
    local context = namespace.API:CaptureCharacterExportContext(database)

    Test.equal(context.capturedAt, 1787662800)
    Test.equal(context.capturedAtText, "2026-08-25 09:00:00")
    Test.equal(context.progress.xp, 4000)
    Test.equal(context.progress.money, 123456)
    Test.equal(context.location.subzone, "Goldshire")
    Test.equal(context.location.mapID, 1429)
    Test.equal(context.flightPaths[1].name, "Ironforge, Dun Morogh")
    Test.equal(context.bankInventory.bags[1].items[1].name, "Tough Jerky")
    Test.equal(context.status.health, 500)
    Test.equal(context.status.powerToken, "MANA")
    Test.equal(context.equipment[1].name, "Apprentice Hat")
    Test.equal(context.equipment[1].quality, 2)
    Test.equal(context.equipment[1].itemLevel, 11)
    Test.equal(context.equipment[1].durability, 20)
    Test.equal(context.inventory[1].items[1].name, "Hearthstone")
    Test.equal(context.inventory[1].items[1].bound, true)
    Test.equal(context.quests[1].title, "The Fargodeep Mine")
    Test.equal(context.quests[1].objectives[1].text, "Explore the Fargodeep Mine")
    Test.equal(context.reputations[1].standing, "Friendly")
    Test.equal(#context.actionBars, 5)
    Test.equal(context.actionBars[1].actions[1].keys[1], "1")
    Test.equal(context.bindings[1].command, "ACTIONBUTTON1")
    Test.equal(context.macros[1].name, "SharedName")
    Test.equal(context.auras.buffs[1].name, "Arcane Intellect")
    Test.equal(context.professionRecipes[1].name, "Tailoring")
    Test.equal(context.professionRecipes[1].recipes[1].name, "Linen Bag")
end)

Test.finish()
