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

local function recipeIDFromLink(link)
    if type(link) ~= "string" then
        return nil
    end

    return tonumber(string.match(link, "|H%a+:(%d+)"))
end

local function recipeKey(recipe)
    if recipe.recipeID then
        return "id:" .. tostring(recipe.recipeID)
    end
    return "name:" .. tostring(recipe.name or "")
end

local function mergeProfessionRecipes(previous, current)
    if previous
        and tonumber(previous.rank)
        and tonumber(current.rank)
        and tonumber(current.rank) < tonumber(previous.rank)
    then
        previous = nil
    end

    local byKey = {}
    for _, recipe in ipairs((previous and previous.recipes) or {}) do
        byKey[recipeKey(recipe)] = recipe
    end
    for _, recipe in ipairs(current.recipes or {}) do
        byKey[recipeKey(recipe)] = recipe
    end

    local recipes = {}
    for _, recipe in pairs(byKey) do
        recipes[#recipes + 1] = recipe
    end
    table.sort(recipes, function(left, right)
        return tostring(left.name or "") < tostring(right.name or "")
    end)

    return {
        name = current.name,
        rank = current.rank or (previous and previous.rank),
        maxRank = current.maxRank or (previous and previous.maxRank),
        capturedAt = current.capturedAt,
        recipes = recipes,
    }
end

local RECIPE_PROFESSIONS = {
    Alchemy = { spellName = "Alchemy", source = "trade" },
    Blacksmithing = { spellName = "Blacksmithing", source = "trade" },
    Cooking = { spellName = "Cooking", source = "trade" },
    Enchanting = { spellName = "Enchanting", source = "craft" },
    Engineering = { spellName = "Engineering", source = "trade" },
    ["First Aid"] = { spellName = "First Aid", source = "trade" },
    Leatherworking = { spellName = "Leatherworking", source = "trade" },
    Mining = { spellName = "Smelting", source = "trade" },
    Poisons = { spellName = "Poisons", source = "trade" },
    Tailoring = { spellName = "Tailoring", source = "trade" },
}

local KNOWN_TAXI_NODE_TYPES = {
    CURRENT = true,
    DISTANT = true,
    REACHABLE = true,
}

local function frameIsShown(frame)
    return frame
        and type(frame.IsShown) == "function"
        and frame:IsShown()
end

local function captureTradeSkillRecipes(api)
    if type(GetTradeSkillLine) ~= "function"
        or type(GetNumTradeSkills) ~= "function"
        or type(GetTradeSkillInfo) ~= "function"
    then
        return nil
    end

    local name, rank, maxRank = GetTradeSkillLine()
    local count = tonumber(GetNumTradeSkills()) or 0
    if not name
        or name == ""
        or name == "UNKNOWN"
        or (UNKNOWN and name == UNKNOWN)
        or count == 0
    then
        return nil
    end

    local recipes = {}
    for index = 1, count do
        local recipeName, recipeType = GetTradeSkillInfo(index)
        if recipeName and recipeType ~= "header" then
            local link
            if type(GetTradeSkillRecipeLink) == "function" then
                link = GetTradeSkillRecipeLink(index)
            end
            recipes[#recipes + 1] = {
                name = recipeName,
                recipeID = recipeIDFromLink(link),
            }
        end
    end
    if #recipes == 0 then
        return nil
    end

    return {
        name = name,
        rank = rank,
        maxRank = maxRank,
        capturedAt = api:GetTimestamp(),
        recipes = recipes,
    }
end

local function captureCraftRecipes(api)
    if type(GetCraftName) ~= "function"
        or type(GetNumCrafts) ~= "function"
        or type(GetCraftInfo) ~= "function"
    then
        return nil
    end

    local name, rank, maxRank = GetCraftName()
    local count = tonumber(GetNumCrafts()) or 0
    if not name or name == "" or count == 0 then
        return nil
    end

    local recipes = {}
    for index = 1, count do
        local recipeName, _, recipeType = GetCraftInfo(index)
        if recipeName and recipeType ~= "header" then
            local link
            if type(GetCraftRecipeLink) == "function" then
                link = GetCraftRecipeLink(index)
            end
            recipes[#recipes + 1] = {
                name = recipeName,
                recipeID = recipeIDFromLink(link),
            }
        end
    end
    if #recipes == 0 then
        return nil
    end

    return {
        name = name,
        rank = rank,
        maxRank = maxRank,
        capturedAt = api:GetTimestamp(),
        recipes = recipes,
    }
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

function API:UpdateProfessionRecipeCache(database, source)
    if type(database) ~= "table" then
        return nil
    end

    database.professionRecipes =
        type(database.professionRecipes) == "table"
            and database.professionRecipes
        or {}

    local captured
    if source == "trade" then
        captured = captureTradeSkillRecipes(self)
    elseif source == "craft" then
        captured = captureCraftRecipes(self)
    else
        captured = captureTradeSkillRecipes(self)
            or captureCraftRecipes(self)
    end
    if not captured then
        return nil
    end

    local previous = database.professionRecipes[captured.name]
    local merged = mergeProfessionRecipes(previous, captured)
    database.professionRecipes[captured.name] = merged
    return merged
end

function API:GetProfessionRecipeContext(database, skills)
    if type(database) ~= "table"
        or type(database.professionRecipes) ~= "table"
    then
        return {}
    end

    local skillsByName = {}
    for _, skill in ipairs(skills or {}) do
        if skill.name then
            skillsByName[skill.name] = skill
        end
    end
    local hasSkills = next(skillsByName) ~= nil

    local professions = {}
    for name, cached in pairs(database.professionRecipes) do
        local skill = skillsByName[name]
        local cacheIsCurrent = not skill
            or not tonumber(cached.rank)
            or not tonumber(skill.rank)
            or tonumber(cached.rank) <= tonumber(skill.rank)
        if (not hasSkills or skill) and cacheIsCurrent then
            professions[#professions + 1] = {
                name = cached.name or name,
                rank = skill and skill.rank or cached.rank,
                maxRank = skill and skill.maxRank or cached.maxRank,
                capturedAt = cached.capturedAt,
                recipes = cached.recipes or {},
            }
        end
    end
    table.sort(professions, function(left, right)
        return tostring(left.name or "") < tostring(right.name or "")
    end)
    return professions
end

function API:GetMissingRecipeProfessions(database, skills)
    local cached = type(database) == "table"
            and type(database.professionRecipes) == "table"
            and database.professionRecipes
        or {}
    local missing = {}
    for _, skill in ipairs(skills or {}) do
        local definition = RECIPE_PROFESSIONS[skill.name]
        local recipes = cached[skill.name]
        local hasRecipes = type(recipes) == "table"
            and #(recipes.recipes or {}) > 0
        local rankIsCurrent = not hasRecipes
            or recipes.rank == nil
            or tonumber(recipes.rank) == tonumber(skill.rank)
        if definition
            and (tonumber(skill.rank) or 0) > 0
            and (not hasRecipes or not rankIsCurrent)
        then
            missing[#missing + 1] = {
                name = skill.name,
                spellName = definition.spellName,
                source = definition.source,
            }
        end
    end
    return missing
end

function API:CaptureMissingProfessionRecipes(database, skills)
    if type(database) ~= "table"
        or type(CastSpellByName) ~= "function"
        or (type(InCombatLockdown) == "function" and InCombatLockdown())
        or frameIsShown(TradeSkillFrame)
        or frameIsShown(CraftFrame)
    then
        return 0
    end

    local capturedCount = 0
    for _, profession in ipairs(
        self:GetMissingRecipeProfessions(
            database,
            skills or self:GetSkillLines()
        )
    ) do
        local opened = pcall(CastSpellByName, profession.spellName)
        local captured
        if opened then
            captured = self:UpdateProfessionRecipeCache(
                database,
                profession.source
            )
        end
        if captured then
            if captured.name ~= profession.name then
                database.professionRecipes[captured.name] = nil
                captured.name = profession.name
                database.professionRecipes[profession.name] = captured
            end
            capturedCount = capturedCount + 1
        end

        if profession.source == "craft" then
            if type(CloseCraft) == "function" then
                pcall(CloseCraft)
            end
        elseif type(CloseTradeSkill) == "function" then
            pcall(CloseTradeSkill)
        end
    end
    return capturedCount
end

function API:UpdateFlightPathCache(database)
    if type(database) ~= "table" then
        return 0
    end

    database.flightPaths = type(database.flightPaths) == "table"
            and database.flightPaths
        or {}
    local capturedCount = 0

    if type(C_Map) == "table"
        and type(C_Map.GetBestMapForUnit) == "function"
        and type(C_TaxiMap) == "table"
        and type(C_TaxiMap.GetTaxiNodesForMap) == "function"
    then
        local mapRead, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        local nodesRead, nodes = false, nil
        if mapRead and mapID then
            nodesRead, nodes = pcall(
                C_TaxiMap.GetTaxiNodesForMap,
                mapID
            )
        end
        if nodesRead and type(nodes) == "table" then
            local capturedAt = self:GetTimestamp()
            for _, node in ipairs(nodes) do
                local isNode = type(node) == "table"
                local name = isNode and node.name or nil
                if isNode
                    and node.isUndiscovered ~= true
                    and type(name) == "string"
                    and name ~= ""
                then
                    database.flightPaths[name] = {
                        name = name,
                        capturedAt = capturedAt,
                    }
                    capturedCount = capturedCount + 1
                end
            end
        end
    end

    if capturedCount > 0 then
        return capturedCount
    end

    if type(NumTaxiNodes) ~= "function"
        or type(TaxiNodeName) ~= "function"
        or type(TaxiNodeGetType) ~= "function"
    then
        return 0
    end

    local countRead, count = pcall(NumTaxiNodes)
    if not countRead then
        return 0
    end
    local capturedAt = self:GetTimestamp()
    for index = 1, tonumber(count) or 0 do
        local typeRead, nodeType = pcall(TaxiNodeGetType, index)
        local nameRead, name = pcall(TaxiNodeName, index)
        if typeRead
            and nameRead
            and KNOWN_TAXI_NODE_TYPES[nodeType]
            and type(name) == "string"
            and name ~= ""
        then
            database.flightPaths[name] = {
                name = name,
                capturedAt = capturedAt,
            }
            capturedCount = capturedCount + 1
        end
    end
    return capturedCount
end

function API:GetFlightPathContext(database)
    if type(database) ~= "table"
        or type(database.flightPaths) ~= "table"
    then
        return {}
    end

    local flightPaths = {}
    for name, cached in pairs(database.flightPaths) do
        flightPaths[#flightPaths + 1] = {
            name = cached.name or name,
            capturedAt = cached.capturedAt,
        }
    end
    table.sort(flightPaths, function(left, right)
        return tostring(left.name or "") < tostring(right.name or "")
    end)
    return flightPaths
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
    if itemID and GetItemInfo then
        return GetItemInfo(itemID)
    end
end

local EQUIPMENT_SLOTS = {
    { key = "HeadSlot", label = "Head" },
    { key = "NeckSlot", label = "Neck" },
    { key = "ShoulderSlot", label = "Shoulders" },
    { key = "ShirtSlot", label = "Shirt" },
    { key = "ChestSlot", label = "Chest" },
    { key = "WaistSlot", label = "Waist" },
    { key = "LegsSlot", label = "Legs" },
    { key = "FeetSlot", label = "Feet" },
    { key = "WristSlot", label = "Wrists" },
    { key = "HandsSlot", label = "Hands" },
    { key = "Finger0Slot", label = "Finger 1" },
    { key = "Finger1Slot", label = "Finger 2" },
    { key = "Trinket0Slot", label = "Trinket 1" },
    { key = "Trinket1Slot", label = "Trinket 2" },
    { key = "BackSlot", label = "Back" },
    { key = "MainHandSlot", label = "Main Hand" },
    { key = "SecondaryHandSlot", label = "Off Hand" },
    { key = "RangedSlot", label = "Ranged" },
    { key = "TabardSlot", label = "Tabard" },
}

local ACTION_BARS = {
    {
        name = "Main Bar",
        first = 1,
        last = 12,
        bindingPrefix = "ACTIONBUTTON",
    },
    {
        name = "Right Bar",
        first = 25,
        last = 36,
        bindingPrefix = "MULTIACTIONBAR3BUTTON",
    },
    {
        name = "Right Bar 2",
        first = 37,
        last = 48,
        bindingPrefix = "MULTIACTIONBAR4BUTTON",
    },
    {
        name = "Bottom Right",
        first = 49,
        last = 60,
        bindingPrefix = "MULTIACTIONBAR2BUTTON",
    },
    {
        name = "Bottom Left",
        first = 61,
        last = 72,
        bindingPrefix = "MULTIACTIONBAR1BUTTON",
    },
}

local REPUTATION_NAMES = {
    [1] = "Hated",
    [2] = "Hostile",
    [3] = "Unfriendly",
    [4] = "Neutral",
    [5] = "Friendly",
    [6] = "Honored",
    [7] = "Revered",
    [8] = "Exalted",
}

local function itemIDFromLink(link)
    if type(link) ~= "string" then
        return nil
    end
    return tonumber(string.match(link, "item:(%d+)"))
end

local function itemNameFromLink(link)
    if type(link) ~= "string" then
        return nil
    end
    return string.match(link, "%[([^%]]+)%]")
end

local function itemDetails(itemID, link)
    itemID = itemID or itemIDFromLink(link)
    local reference = link or itemID
    local name,
        _,
        quality,
        itemLevel,
        minimumLevel,
        itemType,
        itemSubtype,
        _,
        equipLocation,
        _,
        sellPrice
    if reference and GetItemInfo then
        name,
            _,
            quality,
            itemLevel,
            minimumLevel,
            itemType,
            itemSubtype,
            _,
            equipLocation,
            _,
            sellPrice = GetItemInfo(reference)
    end
    name = name
        or (itemID and itemName(itemID))
        or itemNameFromLink(link)

    if link and GetDetailedItemLevelInfo then
        itemLevel = GetDetailedItemLevelInfo(link) or itemLevel
    elseif link
        and C_Item
        and C_Item.GetDetailedItemLevelInfo
    then
        itemLevel = C_Item.GetDetailedItemLevelInfo(link) or itemLevel
    end

    return {
        id = itemID,
        name = name,
        quality = quality,
        itemLevel = itemLevel,
        minimumLevel = minimumLevel,
        itemType = itemType,
        itemSubtype = itemSubtype,
        equipLocation = equipLocation,
        sellPrice = sellPrice,
    }
end

local function containerNumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bag) or 0
    end
    if GetContainerNumSlots then
        return GetContainerNumSlots(bag) or 0
    end
    return 0
end

local function containerFreeSlots(bag)
    if C_Container and C_Container.GetContainerNumFreeSlots then
        return C_Container.GetContainerNumFreeSlots(bag)
    end
    if GetContainerNumFreeSlots then
        return GetContainerNumFreeSlots(bag)
    end
end

local function containerItemInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        return C_Container.GetContainerItemInfo(bag, slot)
    end
    if not GetContainerItemInfo then
        return nil
    end

    local _,
        count,
        _,
        quality,
        _,
        _,
        link,
        _,
        noValue,
        itemID,
        isBound = GetContainerItemInfo(bag, slot)
    if not itemID and GetContainerItemID then
        itemID = GetContainerItemID(bag, slot)
    end
    return {
        stackCount = count,
        quality = quality,
        hyperlink = link,
        hasNoValue = noValue,
        itemID = itemID,
        isBound = isBound,
    }
end

local function containerContext(bag, fixedName, fallbackName)
    local capacity = containerNumSlots(bag)
    local freeSlots, bagType = containerFreeSlots(bag)
    local items = {}
    for slot = 1, capacity do
        local info = containerItemInfo(bag, slot)
        if info and (info.itemID or info.hyperlink) then
            local details = itemDetails(info.itemID, info.hyperlink)
            details.slot = slot
            details.count = info.stackCount or 1
            details.quality = info.quality or details.quality
            details.bound = info.isBound
            details.questItem = info.isQuestItem
            details.questID = info.questID
            details.noValue = info.hasNoValue
            items[#items + 1] = details
        end
    end
    if freeSlots == nil then
        freeSlots = math.max(0, capacity - #items)
    end
    local name = fixedName
    if not name and GetBagName then
        name = GetBagName(bag)
    end
    return {
        id = bag,
        name = name or fallbackName or ("Bag " .. bag),
        capacity = capacity,
        freeSlots = freeSlots,
        bagType = bagType,
        items = items,
    }
end

local function questLogEntryCount()
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        return C_QuestLog.GetNumQuestLogEntries() or 0
    end
    if GetNumQuestLogEntries then
        return GetNumQuestLogEntries() or 0
    end
    return 0
end

local function questLogEntry(index)
    if C_QuestLog and C_QuestLog.GetInfo then
        return C_QuestLog.GetInfo(index)
    end
    if not GetQuestLogTitle then
        return nil
    end

    local title,
        level,
        suggestedGroup,
        isHeader,
        isCollapsed,
        isComplete,
        frequency,
        questID = GetQuestLogTitle(index)
    if not title then
        return nil
    end
    return {
        title = title,
        level = level,
        suggestedGroup = suggestedGroup,
        isHeader = isHeader,
        isCollapsed = isCollapsed,
        isComplete = isComplete,
        frequency = frequency,
        questID = questID,
    }
end

local function questObjectives(questID, logIndex)
    if questID
        and C_QuestLog
        and C_QuestLog.GetQuestObjectives
    then
        return C_QuestLog.GetQuestObjectives(questID) or {}
    end

    local objectives = {}
    if not GetNumQuestLeaderBoards or not GetQuestLogLeaderBoard then
        return objectives
    end
    for index = 1, GetNumQuestLeaderBoards(logIndex) do
        local text, objectiveType, finished =
            GetQuestLogLeaderBoard(index, logIndex)
        if text then
            objectives[#objectives + 1] = {
                text = text,
                type = objectiveType,
                finished = finished,
            }
        end
    end
    return objectives
end

local function captureAuras(unitAura)
    local auras = {}
    if not unitAura then
        return auras
    end
    for index = 1, 40 do
        local name,
            _,
            count,
            auraType,
            duration,
            expirationTime,
            source,
            _,
            _,
            spellID = unitAura("player", index)
        if not name then
            break
        end
        auras[#auras + 1] = {
            name = name,
            count = count or 0,
            auraType = auraType,
            duration = duration,
            expirationTime = expirationTime,
            source = source,
            spellID = spellID,
        }
    end
    return auras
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

function API:GetProgressContext()
    local guildName, guildRank
    if GetGuildInfo then
        guildName, guildRank = GetGuildInfo("player")
    end
    local restStateID, restStateName, restMultiplier
    if GetRestState then
        restStateID, restStateName, restMultiplier = GetRestState()
    end

    return {
        xp = UnitXP and UnitXP("player") or nil,
        xpMax = UnitXPMax and UnitXPMax("player") or nil,
        restedXP = GetXPExhaustion and GetXPExhaustion() or nil,
        restStateID = restStateID,
        restStateName = restStateName,
        restMultiplier = restMultiplier,
        money = GetMoney and GetMoney() or nil,
        guildName = guildName,
        guildRank = guildRank,
    }
end

function API:GetLocationContext()
    local mapID, x, y
    if C_Map and C_Map.GetBestMapForUnit then
        mapID = C_Map.GetBestMapForUnit("player")
        if mapID and C_Map.GetPlayerMapPosition then
            local position = C_Map.GetPlayerMapPosition(mapID, "player")
            if position then
                if position.GetXY then
                    x, y = position:GetXY()
                else
                    x, y = position.x, position.y
                end
            end
        end
    end
    local pvpType, isSubZonePVP, factionName
    if GetZonePVPInfo then
        pvpType, isSubZonePVP, factionName = GetZonePVPInfo()
    end

    return {
        zone = GetRealZoneText and GetRealZoneText() or nil,
        area = GetZoneText and GetZoneText() or nil,
        subzone = GetSubZoneText and GetSubZoneText() or nil,
        minimapZone = GetMinimapZoneText and GetMinimapZoneText() or nil,
        bindLocation = GetBindLocation and GetBindLocation() or nil,
        mapID = mapID,
        x = x,
        y = y,
        pvpType = pvpType,
        isSubZonePVP = isSubZonePVP,
        factionName = factionName,
    }
end

function API:GetStatusContext()
    local powerType, powerToken
    if UnitPowerType then
        powerType, powerToken = UnitPowerType("player")
    end
    local armorBase, armorEffective, armor, armorPositive, armorNegative
    if UnitArmor then
        armorBase,
            armorEffective,
            armor,
            armorPositive,
            armorNegative = UnitArmor("player")
    end
    local attackPowerBase, attackPowerPositive, attackPowerNegative
    if UnitAttackPower then
        attackPowerBase,
            attackPowerPositive,
            attackPowerNegative = UnitAttackPower("player")
    end
    local rangedPowerBase, rangedPowerPositive, rangedPowerNegative
    if UnitRangedAttackPower then
        rangedPowerBase,
            rangedPowerPositive,
            rangedPowerNegative = UnitRangedAttackPower("player")
    end

    local statNames = {
        "Strength",
        "Agility",
        "Stamina",
        "Intellect",
        "Spirit",
    }
    local stats = {}
    if UnitStat then
        for index, name in ipairs(statNames) do
            local base, effective, positive, negative =
                UnitStat("player", index)
            stats[#stats + 1] = {
                name = name,
                base = base,
                effective = effective,
                positive = positive,
                negative = negative,
            }
        end
    end

    return {
        health = UnitHealth and UnitHealth("player") or nil,
        healthMax = UnitHealthMax and UnitHealthMax("player") or nil,
        power = UnitPower and UnitPower("player") or nil,
        powerMax = UnitPowerMax and UnitPowerMax("player") or nil,
        powerType = powerType,
        powerToken = powerToken,
        armor = armor or armorEffective,
        armorBase = armorBase,
        armorPositive = armorPositive,
        armorNegative = armorNegative,
        attackPower = attackPowerBase,
        attackPowerPositive = attackPowerPositive,
        attackPowerNegative = attackPowerNegative,
        rangedAttackPower = rangedPowerBase,
        rangedAttackPowerPositive = rangedPowerPositive,
        rangedAttackPowerNegative = rangedPowerNegative,
        meleeCrit = GetCritChance and GetCritChance() or nil,
        stats = stats,
        inCombat = UnitAffectingCombat
                and UnitAffectingCombat("player")
            or false,
        deadOrGhost = UnitIsDeadOrGhost
                and UnitIsDeadOrGhost("player")
            or false,
        resting = IsResting and IsResting() or false,
        mounted = IsMounted and IsMounted() or false,
        swimming = IsSwimming and IsSwimming() or false,
    }
end

function API:GetEquipmentContext()
    local equipment = {}
    if not GetInventorySlotInfo then
        return equipment
    end
    for _, spec in ipairs(EQUIPMENT_SLOTS) do
        local slotID = GetInventorySlotInfo(spec.key)
        local itemID = slotID
                and GetInventoryItemID
                and GetInventoryItemID("player", slotID)
            or nil
        local link = slotID
                and GetInventoryItemLink
                and GetInventoryItemLink("player", slotID)
            or nil
        local details = itemDetails(itemID, link)
        details.slot = spec.label
        details.slotID = slotID
        details.count = slotID
                and GetInventoryItemCount
                and GetInventoryItemCount("player", slotID)
            or nil
        if slotID and GetInventoryItemDurability then
            details.durability, details.durabilityMax =
                GetInventoryItemDurability(slotID)
        end
        equipment[#equipment + 1] = details
    end
    return equipment
end

function API:GetInventoryContext()
    local bags = {}
    local lastBag = tonumber(NUM_BAG_SLOTS) or 4
    for bag = 0, lastBag do
        bags[#bags + 1] = containerContext(
            bag,
            bag == 0 and "Backpack" or nil,
            "Bag " .. bag
        )
    end
    return bags
end

function API:GetOpenBankContext()
    local mainBag = tonumber(BANK_CONTAINER) or -1
    local mainRead, main = pcall(containerContext, mainBag, "Bank")
    if not mainRead or (tonumber(main.capacity) or 0) <= 0 then
        return nil
    end

    local bags = { main }
    local carriedBagCount = tonumber(NUM_BAG_SLOTS) or 4
    local bankBagCount = tonumber(NUM_BANKBAGSLOTS) or 7
    for bankBag = 1, bankBagCount do
        local bagID = carriedBagCount + bankBag
        local bagRead, bag = pcall(
            containerContext,
            bagID,
            nil,
            "Bank Bag " .. bankBag
        )
        if bagRead and (tonumber(bag.capacity) or 0) > 0 then
            bags[#bags + 1] = bag
        end
    end
    return bags
end

function API:UpdateBankCache(database)
    if type(database) ~= "table" then
        return nil
    end

    local bags = self:GetOpenBankContext()
    if not bags then
        return nil
    end
    local capturedAt = self:GetTimestamp()
    local cache = {
        capturedAt = capturedAt,
        bags = bags,
    }
    if date then
        cache.capturedAtText = date(
            "%Y-%m-%d %H:%M:%S",
            capturedAt
        )
    end
    database.bankInventory = cache
    return cache
end

function API:GetBankInventoryContext(database)
    if type(database) ~= "table"
        or type(database.bankInventory) ~= "table"
    then
        return nil
    end
    return database.bankInventory
end

function API:GetQuestContext()
    local quests = {}
    local section = "Quest Log"
    for logIndex = 1, questLogEntryCount() do
        local info = questLogEntry(logIndex)
        if info and info.isHeader then
            section = info.title or section
        elseif info and info.title then
            local questID = info.questID
            local complete = info.isComplete
            if complete == nil
                and questID
                and C_QuestLog
                and C_QuestLog.IsComplete
            then
                complete = C_QuestLog.IsComplete(questID)
            end
            quests[#quests + 1] = {
                logIndex = logIndex,
                id = questID,
                section = section,
                title = info.title,
                level = info.level,
                suggestedGroup = info.suggestedGroup,
                frequency = info.frequency,
                complete = complete == true or complete == 1,
                failed = info.isFailed == true,
                objectives = questObjectives(questID, logIndex),
            }
        end
    end
    return quests
end

function API:GetReputationContext()
    local reputations = {}
    if not GetNumFactions or not GetFactionInfo then
        return reputations
    end
    local section = "Reputation"
    for index = 1, GetNumFactions() do
        local name,
            description,
            standingID,
            barMin,
            barMax,
            barValue,
            atWar,
            _,
            isHeader,
            _,
            hasReputation,
            isWatched,
            _,
            factionID = GetFactionInfo(index)
        if name and isHeader then
            section = name
        elseif name and (hasReputation or standingID) then
            reputations[#reputations + 1] = {
                id = factionID,
                section = section,
                name = name,
                description = description,
                standingID = standingID,
                standing = REPUTATION_NAMES[standingID],
                value = barValue,
                minimum = barMin,
                maximum = barMax,
                atWar = atWar,
                watched = isWatched,
            }
        end
    end
    return reputations
end

function API:GetActionBarContext()
    local bars = {}
    for _, spec in ipairs(ACTION_BARS) do
        local actions = {}
        for slot = spec.first, spec.last do
            local action = self:GetAction(slot)
            local name = action.name
            if not name and action.kind == "item" then
                name = itemName(action.id)
            end
            local keys = {}
            if GetBindingKey then
                local button = slot - spec.first + 1
                local first, second = GetBindingKey(
                    spec.bindingPrefix .. button
                )
                if first then
                    keys[#keys + 1] = first
                end
                if second then
                    keys[#keys + 1] = second
                end
            end
            actions[#actions + 1] = {
                slot = slot,
                button = slot - spec.first + 1,
                kind = action.kind or "empty",
                name = name or "empty",
                id = action.id,
                keys = keys,
            }
        end
        bars[#bars + 1] = {
            name = spec.name,
            actions = actions,
        }
    end
    return bars
end

function API:GetBindingContext()
    local bindings = {}
    if not GetNumBindings or not GetBinding then
        return bindings
    end
    for index = 1, GetNumBindings() do
        local command, category, key1, key2, key3, key4 =
            GetBinding(index)
        local keys = {}
        local reportedKeys = { key1, key2, key3, key4 }
        for keyIndex = 1, 4 do
            local key = reportedKeys[keyIndex]
            if key then
                keys[#keys + 1] = key
            end
        end
        if command and #keys > 0 then
            bindings[#bindings + 1] = {
                command = command,
                category = category,
                keys = keys,
            }
        end
    end
    return bindings
end

function API:GetMacroContext()
    local macros = {}
    if not GetMacroInfo then
        return macros
    end
    local accountCount, characterCount = 0, 0
    if GetNumMacros then
        accountCount, characterCount = GetNumMacros()
    end
    local accountLimit = tonumber(MAX_ACCOUNT_MACROS) or accountCount or 0
    local characterLimit = tonumber(MAX_CHARACTER_MACROS)
        or characterCount
        or 0

    local function captureRange(first, last, perCharacter)
        for index = first, last do
            local name, icon, body = GetMacroInfo(index)
            if name then
                macros[#macros + 1] = {
                    index = index,
                    name = name,
                    icon = icon,
                    body = body or "",
                    perCharacter = perCharacter,
                }
            end
        end
    end
    captureRange(1, accountLimit, false)
    captureRange(
        accountLimit + 1,
        accountLimit + characterLimit,
        true
    )
    return macros
end

function API:GetAuraContext()
    return {
        buffs = captureAuras(UnitBuff),
        debuffs = captureAuras(UnitDebuff),
    }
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

function API:CaptureCharacterExportContext(database)
    local context = self:CaptureCharacterContext()
    self:UpdateProfessionRecipeCache(database)
    self:UpdateFlightPathCache(database)
    context.professionRecipes = self:GetProfessionRecipeContext(
        database,
        context.skills
    )
    context.flightPaths = self:GetFlightPathContext(database)
    context.bankInventory = self:GetBankInventoryContext(database)
    context.capturedAt = self:GetTimestamp()
    if date then
        context.capturedAtText = date(
            "%Y-%m-%d %H:%M:%S",
            context.capturedAt
        )
    end
    if GetGameTime then
        context.gameHour, context.gameMinute = GetGameTime()
    end
    context.progress = self:GetProgressContext()
    context.location = self:GetLocationContext()
    context.status = self:GetStatusContext()
    context.equipment = self:GetEquipmentContext()
    context.inventory = self:GetInventoryContext()
    context.quests = self:GetQuestContext()
    context.reputations = self:GetReputationContext()
    context.actionBars = self:GetActionBarContext()
    context.bindings = self:GetBindingContext()
    context.macros = self:GetMacroContext()
    context.auras = self:GetAuraContext()
    return context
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
