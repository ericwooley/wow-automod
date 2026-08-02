local _, AutoMod = ...

AutoMod = AutoMod or {}

local API = {}
AutoMod.API = API

local function macroIndex(name)
    local index = GetMacroIndexByName(name)
    if index and index > 0 then
        return index
    end

    return nil
end

local function spellName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spellID)
    end

    if GetSpellInfo then
        return GetSpellInfo(spellID)
    end

    return nil
end

local function actionMatches(actual, desired)
    if actual.kind ~= desired.kind then
        return false
    end

    if desired.kind == nil then
        return true
    end

    if desired.kind == "macro" then
        return actual.name == desired.name
    end

    if desired.kind == "equipmentset" then
        return actual.name == desired.name
    end

    return actual.id == desired.id
end

function API:IsInCombat()
    return InCombatLockdown()
end

function API:GetTimestamp()
    return time()
end

function API:GetMacro(name)
    local index = macroIndex(name)
    if not index then
        return {
            exists = false,
            name = name,
        }
    end

    local macroName, icon, body = GetMacroInfo(index)
    local perCharacter
    if type(MAX_ACCOUNT_MACROS) == "number" then
        perCharacter = index > MAX_ACCOUNT_MACROS
    end

    return {
        exists = true,
        index = index,
        name = macroName,
        icon = icon,
        body = body or "",
        perCharacter = perCharacter,
    }
end

function API:GetAction(slot)
    local kind, id, subtype = GetActionInfo(slot)
    if not kind then
        return {
            kind = nil,
            restorable = true,
        }
    end

    local action = {
        kind = kind,
        id = id,
        subtype = subtype,
        restorable = false,
    }

    if kind == "macro" then
        action.name = GetMacroInfo(id)
        action.restorable = action.name ~= nil
    elseif kind == "spell" then
        action.name = spellName(id)
        action.restorable = (
            C_Spell ~= nil and C_Spell.PickupSpell ~= nil
        )
            or PickupSpell ~= nil
    elseif kind == "item" then
        action.restorable = (
            C_Item ~= nil and C_Item.PickupItem ~= nil
        )
            or PickupItem ~= nil
    elseif kind == "equipmentset" then
        if C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo then
            action.name = C_EquipmentSet.GetEquipmentSetInfo(id)
        end
        action.restorable = action.name ~= nil
            and C_EquipmentSet
            and C_EquipmentSet.PickupEquipmentSet ~= nil
    elseif kind == "companion" then
        action.restorable = PickupCompanion ~= nil
    end

    return action
end

function API:GetKnownSpells()
    local spells = {}

    if C_SpellBook
        and C_SpellBook.GetNumSpellBookSkillLines
        and C_SpellBook.GetSpellBookSkillLineInfo
        and C_SpellBook.GetSpellBookItemInfo
        and C_SpellBook.GetSpellBookItemName
        and Enum
        and Enum.SpellBookSpellBank
    then
        local bank = Enum.SpellBookSpellBank.Player
        local lineCount = C_SpellBook.GetNumSpellBookSkillLines()
        for lineIndex = 1, lineCount do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(lineIndex)
            if line then
                local first = (line.itemIndexOffset or 0) + 1
                local last = first + (line.numSpellBookItems or 0) - 1
                for itemIndex = first, last do
                    local name = C_SpellBook.GetSpellBookItemName(
                        itemIndex,
                        bank
                    )
                    local info = C_SpellBook.GetSpellBookItemInfo(
                        itemIndex,
                        bank
                    )
                    if name and info and info.spellID then
                        spells[name] = info.spellID
                    end
                end
            end
        end

        return spells
    end

    if GetNumSpellTabs
        and GetSpellTabInfo
        and GetSpellBookItemName
        and GetSpellBookItemInfo
    then
        for tabIndex = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tabIndex)
            for itemIndex = offset + 1, offset + count do
                local name = GetSpellBookItemName(
                    itemIndex,
                    BOOKTYPE_SPELL
                )
                local _, spellID = GetSpellBookItemInfo(
                    itemIndex,
                    BOOKTYPE_SPELL
                )
                if name and spellID then
                    spells[name] = spellID
                end
            end
        end
    end

    return spells
end

function API:CaptureState(preset)
    local state = {
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
        spells = self:GetKnownSpells(),
        player = {},
    }

    local _, classToken = UnitClass("player")
    local _, raceToken = UnitRace("player")
    state.player.class = classToken
    state.player.race = raceToken

    for _, macro in ipairs(preset.macros or {}) do
        state.macros[macro.name] = self:GetMacro(macro.name)
    end

    for _, action in ipairs(preset.actions or {}) do
        state.actions[action.slot] = self:GetAction(action.slot)
    end

    for _, binding in ipairs(preset.bindings or {}) do
        state.bindings[binding.key] = GetBindingAction(binding.key) or ""
    end

    for _, cvar in ipairs(preset.cvars or {}) do
        state.cvars[cvar.name] = GetCVar(cvar.name)
    end

    return state
end

function API:CaptureMacro(change)
    return self:GetMacro(change.name)
end

function API:ApplyMacro(change)
    local desired = change.after
    local current = self:GetMacro(change.name)

    if current.exists then
        if current.perCharacter == nil then
            return false, "Macro scope could not be determined safely."
        end

        if current.perCharacter ~= desired.perCharacter then
            return false, "Macro exists in a different scope."
        end

        EditMacro(
            current.index,
            desired.name,
            desired.icon,
            desired.body
        )
    else
        local created = CreateMacro(
            desired.name,
            desired.icon,
            desired.body,
            desired.perCharacter
        )
        if not created then
            return false, "No macro slot is available."
        end
    end

    local updated = self:GetMacro(change.name)
    if not updated.exists or updated.body ~= desired.body then
        return false, "WoW did not save macro " .. change.name .. "."
    end

    return true
end

function API:RestoreMacro(before, change)
    local current = self:GetMacro(change.name)

    if not before.exists then
        if current.exists then
            if current.perCharacter == nil
                or current.perCharacter ~= change.after.perCharacter
            then
                return false, "Replacement macro has a different scope."
            end
            DeleteMacro(current.index)
        end
        return not self:GetMacro(change.name).exists
    end

    if current.exists then
        if current.perCharacter == nil
            or current.perCharacter ~= before.perCharacter
        then
            return false, "Macro scope changed before restore."
        end

        EditMacro(
            current.index,
            before.name,
            before.icon,
            before.body
        )
    else
        if before.perCharacter == nil then
            return false, "Macro scope is unavailable during restore."
        end

        local created = CreateMacro(
            before.name,
            before.icon,
            before.body,
            before.perCharacter
        )
        if not created then
            return false, "No macro slot is available during restore."
        end
    end

    local restored = self:GetMacro(before.name)
    return restored.exists and restored.body == before.body
end

function API:CaptureAction(change)
    return self:GetAction(change.slot)
end

function API:PickupActionSpec(action)
    if action.kind == "macro" then
        local index = macroIndex(action.name)
        if not index then
            return false, "Macro " .. tostring(action.name) .. " is missing."
        end
        PickupMacro(index)
    elseif action.kind == "spell" then
        if C_Spell and C_Spell.PickupSpell then
            C_Spell.PickupSpell(action.id)
        elseif PickupSpell then
            PickupSpell(action.id)
        else
            return false, "Spell placement is unavailable."
        end
    elseif action.kind == "item" then
        if C_Item and C_Item.PickupItem then
            C_Item.PickupItem(action.id)
        elseif PickupItem then
            PickupItem(action.id)
        else
            return false, "Item placement is unavailable."
        end
    elseif action.kind == "equipmentset" then
        if C_EquipmentSet and C_EquipmentSet.PickupEquipmentSet then
            C_EquipmentSet.PickupEquipmentSet(action.name)
        else
            return false, "Equipment set placement is unavailable."
        end
    elseif action.kind == "companion" and PickupCompanion then
        PickupCompanion(action.subtype, action.id)
    else
        return false, "Action type " .. tostring(action.kind) .. " is unsupported."
    end

    if not GetCursorInfo() then
        return false, "WoW did not place the action on the cursor."
    end

    return true
end

function API:PlaceActionSpec(action, slot)
    ClearCursor()

    if not action.kind then
        if HasAction(slot) then
            PickupAction(slot)
            ClearCursor()
        end

        return not HasAction(slot)
    end

    local pickedUp, pickupError = self:PickupActionSpec(action)
    if not pickedUp then
        ClearCursor()
        return false, pickupError
    end

    PlaceAction(slot)
    ClearCursor()

    local actual = self:GetAction(slot)
    if not actionMatches(actual, action) then
        return false, "WoW did not update action slot " .. slot .. "."
    end

    return true
end

function API:ApplyAction(change)
    return self:PlaceActionSpec(change.after, change.slot)
end

function API:RestoreAction(before, change)
    return self:PlaceActionSpec(before, change.slot)
end

function API:CaptureBinding(change)
    return GetBindingAction(change.key) or ""
end

function API:ApplyBinding(change)
    return SetBinding(change.key, change.after) ~= false
end

function API:RestoreBinding(before, change)
    if before and before ~= "" then
        return SetBinding(change.key, before) ~= false
    end

    return SetBinding(change.key) ~= false
end

function API:SaveBindings()
    return SaveBindings(GetCurrentBindingSet()) ~= false
end

function API:CaptureCVar(change)
    return GetCVar(change.name)
end

function API:ApplyCVar(change)
    SetCVar(change.name, change.after)
    return tostring(GetCVar(change.name)) == tostring(change.after)
end

function API:RestoreCVar(before, change)
    SetCVar(change.name, before)
    return tostring(GetCVar(change.name)) == tostring(before)
end
