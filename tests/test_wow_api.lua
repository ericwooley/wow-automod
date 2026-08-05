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

Test.finish()
