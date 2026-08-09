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

local function projectName(projectID)
    local projects = {
        {
            id = WOW_PROJECT_MAINLINE,
            name = "World of Warcraft Retail",
        },
        {
            id = WOW_PROJECT_CLASSIC,
            name = "World of Warcraft Classic Era",
        },
        {
            id = WOW_PROJECT_BURNING_CRUSADE_CLASSIC,
            name = "World of Warcraft Burning Crusade Classic",
        },
        {
            id = WOW_PROJECT_WRATH_CLASSIC,
            name = "World of Warcraft Wrath Classic",
        },
        {
            id = WOW_PROJECT_CATACLYSM_CLASSIC,
            name = "World of Warcraft Cataclysm Classic",
        },
        {
            id = WOW_PROJECT_MISTS_CLASSIC,
            name = "World of Warcraft Mists of Pandaria Classic",
        },
    }
    for _, project in ipairs(projects) do
        if project.id ~= nil and project.id == projectID then
            return project.name
        end
    end

    if projectID ~= nil then
        return "World of Warcraft (project " .. tostring(projectID) .. ")"
    end
    return "World of Warcraft"
end

function API:GetClientContext()
    local version, build, _, interfaceVersion
    if GetBuildInfo then
        version, build, _, interfaceVersion = GetBuildInfo()
    end

    return {
        projectID = WOW_PROJECT_ID,
        name = projectName(WOW_PROJECT_ID),
        version = version,
        build = build,
        interfaceVersion = interfaceVersion,
    }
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

function API:GetSpellbookAbilities()
    local abilities = {}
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
                    local name, rank = C_SpellBook.GetSpellBookItemName(
                        itemIndex,
                        bank
                    )
                    local info = C_SpellBook.GetSpellBookItemInfo(
                        itemIndex,
                        bank
                    )
                    if type(name) == "table" then
                        rank = name.subName or name.rank
                        name = name.name
                    end
                    if (not rank or rank == "")
                        and info
                        and info.spellID
                        and C_Spell
                        and C_Spell.GetSpellSubtext
                    then
                        rank = C_Spell.GetSpellSubtext(info.spellID)
                    end
                    if name and info and info.spellID then
                        abilities[#abilities + 1] = {
                            section = line.name or "Spellbook",
                            name = name,
                            rank = rank,
                            spellID = info.spellID,
                        }
                    end
                end
            end
        end

        return abilities
    end

    if GetNumSpellTabs
        and GetSpellTabInfo
        and GetSpellBookItemName
        and GetSpellBookItemInfo
    then
        for tabIndex = 1, GetNumSpellTabs() do
            local section, _, offset, count = GetSpellTabInfo(tabIndex)
            for itemIndex = offset + 1, offset + count do
                local name, rank = GetSpellBookItemName(
                    itemIndex,
                    BOOKTYPE_SPELL
                )
                local _, spellID = GetSpellBookItemInfo(
                    itemIndex,
                    BOOKTYPE_SPELL
                )
                if name and spellID then
                    abilities[#abilities + 1] = {
                        section = section or "Spellbook",
                        name = name,
                        rank = rank,
                        spellID = spellID,
                    }
                end
            end
        end
    end

    return abilities
end

function API:GetKnownSpells()
    local spells = {}
    for _, ability in ipairs(self:GetSpellbookAbilities()) do
        spells[ability.name] = ability.spellID
    end
    return spells
end

function API:GetSkillLines()
    local skills = {}
    if not GetNumSkillLines or not GetSkillLineInfo then
        return skills
    end

    local category = "General"
    for index = 1, GetNumSkillLines() do
        local name,
            isHeader,
            _,
            rank,
            _,
            modifier,
            maxRank = GetSkillLineInfo(index)
        if name and isHeader then
            category = name
        elseif name then
            skills[#skills + 1] = {
                category = category,
                name = name,
                rank = rank or 0,
                modifier = modifier or 0,
                maxRank = maxRank or 0,
            }
        end
    end

    return skills
end

function API:GetLearnedTalents()
    local talents = {}
    if not GetNumTalentTabs
        or not GetTalentTabInfo
        or not GetNumTalents
        or not GetTalentInfo
    then
        return talents
    end

    for tabIndex = 1, GetNumTalentTabs() do
        local tree = GetTalentTabInfo(tabIndex)
        for talentIndex = 1, GetNumTalents(tabIndex) do
            local name,
                _,
                _,
                _,
                rank,
                maxRank = GetTalentInfo(tabIndex, talentIndex)
            if name and (rank or 0) > 0 then
                talents[#talents + 1] = {
                    tree = tree or "Talents",
                    name = name,
                    rank = rank,
                    maxRank = maxRank or rank,
                }
            end
        end
    end

    return talents
end

local function itemName(itemID)
    if C_Item and C_Item.GetItemNameByID then
        return C_Item.GetItemNameByID(itemID)
    end
    if GetItemInfo then
        return GetItemInfo(itemID)
    end
end

function API:GetMainActionBarContext()
    local actions = {}
    for slot = 1, 12 do
        local action = self:GetAction(slot)
        local name = action.name
        if not name and action.kind == "item" then
            name = itemName(action.id)
        end
        if not name and action.id then
            name = tostring(action.id)
        end

        local keys = {}
        if GetBindingKey then
            local first, second = GetBindingKey("ACTIONBUTTON" .. slot)
            if first then
                keys[#keys + 1] = first
            end
            if second then
                keys[#keys + 1] = second
            end
        end

        actions[#actions + 1] = {
            slot = slot,
            kind = action.kind or "empty",
            name = name or "empty",
            id = action.id,
            keys = keys,
        }
    end

    return actions
end

function API:CaptureCharacterContext()
    local name = UnitName and UnitName("player")
    local className, classToken
    if UnitClass then
        className, classToken = UnitClass("player")
    end
    local raceName, raceToken
    if UnitRace then
        raceName, raceToken = UnitRace("player")
    end
    local faction
    if UnitFactionGroup then
        faction = UnitFactionGroup("player")
    end

    return {
        name = name,
        realm = GetRealmName and GetRealmName() or nil,
        level = UnitLevel and UnitLevel("player") or nil,
        client = self:GetClientContext(),
        className = className,
        classToken = classToken,
        raceName = raceName,
        raceToken = raceToken,
        faction = faction,
        abilities = self:GetSpellbookAbilities(),
        skills = self:GetSkillLines(),
        talents = self:GetLearnedTalents(),
        actions = self:GetMainActionBarContext(),
    }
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
    if SetBinding(change.key, change.after) == false then
        return false,
            'WoW rejected key "'
                .. tostring(change.key)
                .. '" for action slot '
                .. tostring(change.slot)
                .. " using "
                .. tostring(change.after)
                .. "."
    end

    local actual = GetBindingAction(change.key) or ""
    if actual ~= change.after then
        return false,
            'Key "'
                .. tostring(change.key)
                .. '" still uses "'
                .. tostring(actual ~= "" and actual or "no command")
                .. '" instead of action slot '
                .. tostring(change.slot)
                .. "."
    end

    return true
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
