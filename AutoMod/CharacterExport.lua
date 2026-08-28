local _, AutoMod = ...

AutoMod = AutoMod or {}

local CharacterExport = {
    MAX_TEXT_LENGTH = 65535,
}
AutoMod.CharacterExport = CharacterExport

local QUALITY_NAMES = {
    [0] = "Poor",
    [1] = "Common",
    [2] = "Uncommon",
    [3] = "Rare",
    [4] = "Epic",
    [5] = "Legendary",
    [6] = "Artifact",
    [7] = "Heirloom",
}

local function oneLine(value, fallback)
    local text = tostring(value or "")
    text = text:gsub("[%c]", " "):gsub("%s+", " ")
    text = text:match("^%s*(.-)%s*$") or ""
    if text == "" then
        return fallback or "Unknown"
    end
    return text
end

local function sortedCopy(values, compare)
    local copy = {}
    for _, value in ipairs(values or {}) do
        copy[#copy + 1] = value
    end
    table.sort(copy, compare)
    return copy
end

local function yesNo(value)
    return value and "yes" or "no"
end

local function addSection(lines, title)
    if #lines > 0 then
        lines[#lines + 1] = ""
    end
    lines[#lines + 1] = title
end

local function addEmpty(lines, values)
    if #(values or {}) == 0 then
        lines[#lines + 1] = "- None reported."
        return true
    end
    return false
end

local function ratio(value, maximum)
    if value == nil or maximum == nil then
        return "Unknown"
    end
    return tostring(value) .. "/" .. tostring(maximum)
end

local function percentage(value, maximum)
    value = tonumber(value)
    maximum = tonumber(maximum)
    if not value or not maximum or maximum <= 0 then
        return nil
    end
    return string.format("%.1f%%", (value / maximum) * 100)
end

local function moneyText(copper)
    copper = tonumber(copper)
    if not copper then
        return "Unknown"
    end
    copper = math.max(0, math.floor(copper))
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local remainingCopper = copper % 100
    return gold .. "g " .. silver .. "s " .. remainingCopper .. "c"
end

local function itemText(item)
    local text = oneLine(item.name, "Unknown item")
    local details = {}
    if item.id then
        details[#details + 1] = "item ID " .. tostring(item.id)
    end
    if item.count and tonumber(item.count) and tonumber(item.count) > 1 then
        details[#details + 1] = "count " .. tostring(item.count)
    end
    if item.itemLevel then
        details[#details + 1] = "item level " .. tostring(item.itemLevel)
    end
    if item.minimumLevel and tonumber(item.minimumLevel) > 0 then
        details[#details + 1] =
            "requires level " .. tostring(item.minimumLevel)
    end
    if item.quality ~= nil then
        details[#details + 1] = QUALITY_NAMES[tonumber(item.quality)]
            or ("quality " .. tostring(item.quality))
    end
    if item.itemSubtype and tostring(item.itemSubtype) ~= "" then
        details[#details + 1] = oneLine(item.itemSubtype)
    end
    if item.durabilityMax and tonumber(item.durabilityMax) > 0 then
        details[#details + 1] = "durability "
            .. ratio(item.durability, item.durabilityMax)
    end
    if item.bound then
        details[#details + 1] = "bound"
    end
    if item.questItem then
        details[#details + 1] = "quest item"
    end
    if #details > 0 then
        text = text .. " (" .. table.concat(details, "; ") .. ")"
    end
    return text
end

local function addClient(lines, context)
    addSection(lines, "SNAPSHOT DETAILS")
    local client = context.client or {}
    lines[#lines + 1] = "- Game: "
        .. oneLine(client.name, "World of Warcraft")
    lines[#lines + 1] = "- Client version: "
        .. oneLine(client.version)
    lines[#lines + 1] = "- Client build: " .. oneLine(client.build)
    lines[#lines + 1] = "- Interface version: "
        .. oneLine(client.interfaceVersion)
    lines[#lines + 1] = "- Snapshot time: "
        .. oneLine(context.capturedAtText, context.capturedAt)
    if context.gameHour ~= nil and context.gameMinute ~= nil then
        lines[#lines + 1] = string.format(
            "- Current game time: %02d:%02d",
            tonumber(context.gameHour) or 0,
            tonumber(context.gameMinute) or 0
        )
    end
end

local function addIdentity(lines, context)
    addSection(lines, "CHARACTER AND PROGRESS")
    local progress = context.progress or {}
    lines[#lines + 1] = "- Character: "
        .. oneLine(context.name)
        .. " - "
        .. oneLine(context.realm)
    lines[#lines + 1] = "- Level: " .. oneLine(context.level)
    lines[#lines + 1] = "- Race: "
        .. oneLine(context.raceName)
        .. " ("
        .. oneLine(context.raceToken)
        .. ")"
    lines[#lines + 1] = "- Class: "
        .. oneLine(context.className)
        .. " ("
        .. oneLine(context.classToken)
        .. ")"
    lines[#lines + 1] = "- Faction: " .. oneLine(context.faction)
    lines[#lines + 1] = "- Guild: "
        .. oneLine(progress.guildName, "None reported")
    if progress.guildRank then
        lines[#lines + 1] = "- Guild rank: "
            .. oneLine(progress.guildRank)
    end
    local xpText = ratio(progress.xp, progress.xpMax)
    local xpPercent = percentage(progress.xp, progress.xpMax)
    if xpPercent then
        xpText = xpText .. " (" .. xpPercent .. ")"
    end
    lines[#lines + 1] = "- Experience: " .. xpText
    lines[#lines + 1] = "- Rested experience: "
        .. oneLine(progress.restedXP, "None reported")
    lines[#lines + 1] = "- Rest state: "
        .. oneLine(progress.restStateName)
    lines[#lines + 1] = "- Money: " .. moneyText(progress.money)
end

local function addLocation(lines, context)
    addSection(lines, "CURRENT LOCATION")
    local location = context.location or {}
    lines[#lines + 1] = "- Zone: " .. oneLine(location.zone)
    lines[#lines + 1] = "- Area: " .. oneLine(location.area)
    lines[#lines + 1] = "- Subzone: " .. oneLine(location.subzone)
    lines[#lines + 1] = "- Minimap area: "
        .. oneLine(location.minimapZone)
    if location.mapID then
        lines[#lines + 1] = "- Map ID: " .. tostring(location.mapID)
    end
    if location.x and location.y then
        lines[#lines + 1] = string.format(
            "- Map position: %.1f, %.1f",
            tonumber(location.x) * 100,
            tonumber(location.y) * 100
        )
    else
        lines[#lines + 1] = "- Map position: Unknown"
    end
    lines[#lines + 1] = "- Hearthstone location: "
        .. oneLine(location.bindLocation)
    lines[#lines + 1] = "- Zone type: "
        .. oneLine(location.pvpType)
    if location.factionName then
        lines[#lines + 1] = "- Zone faction: "
            .. oneLine(location.factionName)
    end
end

local function addFlightPaths(lines, context)
    addSection(lines, "KNOWN FLIGHT PATHS")
    local flightPaths = sortedCopy(
        context.flightPaths,
        function(left, right)
            return oneLine(left.name) < oneLine(right.name)
        end
    )
    if addEmpty(lines, flightPaths) then
        return
    end
    for _, flightPath in ipairs(flightPaths) do
        lines[#lines + 1] = "- " .. oneLine(flightPath.name)
    end
end

local function addStatus(lines, context)
    addSection(lines, "CURRENT STATUS AND STATS")
    local status = context.status or {}
    lines[#lines + 1] = "- Health: "
        .. ratio(status.health, status.healthMax)
    lines[#lines + 1] = "- "
        .. oneLine(status.powerToken, "Power")
        .. ": "
        .. ratio(status.power, status.powerMax)
    lines[#lines + 1] = "- Armor: " .. oneLine(status.armor)
    lines[#lines + 1] = "- Attack power: "
        .. oneLine(status.attackPower)
    lines[#lines + 1] = "- Ranged attack power: "
        .. oneLine(status.rangedAttackPower)
    lines[#lines + 1] = "- Melee critical chance: "
        .. oneLine(status.meleeCrit)
        .. (status.meleeCrit ~= nil and "%" or "")
    lines[#lines + 1] = "- In combat: " .. yesNo(status.inCombat)
    lines[#lines + 1] = "- Dead or ghost: "
        .. yesNo(status.deadOrGhost)
    lines[#lines + 1] = "- Resting: " .. yesNo(status.resting)
    lines[#lines + 1] = "- Mounted: " .. yesNo(status.mounted)
    lines[#lines + 1] = "- Swimming: " .. yesNo(status.swimming)
    for _, stat in ipairs(status.stats or {}) do
        local value = stat.effective or stat.base
        local detail = "- " .. oneLine(stat.name) .. ": "
            .. oneLine(value)
        if (tonumber(stat.positive) or 0) ~= 0
            or (tonumber(stat.negative) or 0) ~= 0
        then
            detail = detail
                .. " (base "
                .. oneLine(stat.base)
                .. ", positive "
                .. oneLine(stat.positive, 0)
                .. ", negative "
                .. oneLine(stat.negative, 0)
                .. ")"
        end
        lines[#lines + 1] = detail
    end
end

local function addEquipment(lines, context)
    addSection(lines, "EQUIPMENT")
    if addEmpty(lines, context.equipment) then
        return
    end
    for _, item in ipairs(context.equipment) do
        lines[#lines + 1] = "- "
            .. oneLine(item.slot, "Slot")
            .. ": "
            .. (item.name and itemText(item) or "Empty")
    end
end

local function addBags(lines, bags)
    for _, bag in ipairs(bags or {}) do
        local capacity = tonumber(bag.capacity) or 0
        local freeSlots = tonumber(bag.freeSlots) or 0
        lines[#lines + 1] = "["
            .. oneLine(bag.name, "Bag")
            .. ": "
            .. tostring(math.max(0, capacity - freeSlots))
            .. "/"
            .. tostring(capacity)
            .. " slots used]"
        if #(bag.items or {}) == 0 then
            lines[#lines + 1] = "- Empty."
        else
            for _, item in ipairs(bag.items) do
                lines[#lines + 1] = "- Slot "
                    .. tostring(item.slot or "?")
                    .. ": "
                    .. itemText(item)
            end
        end
    end
end

local function addInventory(lines, context)
    addSection(lines, "INVENTORY")
    if addEmpty(lines, context.inventory) then
        return
    end
    addBags(lines, context.inventory)
end

local function addBankInventory(lines, context)
    addSection(lines, "BANK INVENTORY")
    local bank = context.bankInventory or {}
    if addEmpty(lines, bank.bags) then
        return
    end
    lines[#lines + 1] = "- Last read: "
        .. oneLine(bank.capturedAtText, bank.capturedAt)
    addBags(lines, bank.bags)
end

local function addQuests(lines, context)
    addSection(lines, "QUEST LOG")
    if addEmpty(lines, context.quests) then
        return
    end
    local currentSection
    for _, quest in ipairs(context.quests) do
        local section = oneLine(quest.section, "Quest Log")
        if section ~= currentSection then
            lines[#lines + 1] = "[" .. section .. "]"
            currentSection = section
        end
        local details = {}
        if quest.id then
            details[#details + 1] = "quest ID " .. tostring(quest.id)
        end
        if quest.level then
            details[#details + 1] = "level " .. tostring(quest.level)
        end
        if (tonumber(quest.suggestedGroup) or 0) > 0 then
            details[#details + 1] =
                "group " .. tostring(quest.suggestedGroup)
        end
        if quest.complete then
            details[#details + 1] = "complete"
        elseif quest.failed then
            details[#details + 1] = "failed"
        end
        local text = "- " .. oneLine(quest.title)
        if #details > 0 then
            text = text .. " (" .. table.concat(details, "; ") .. ")"
        end
        lines[#lines + 1] = text
        if #(quest.objectives or {}) == 0 then
            lines[#lines + 1] = "  - No objectives reported."
        else
            for _, objective in ipairs(quest.objectives) do
                local objectiveText = "  - "
                    .. oneLine(objective.text, "Objective")
                if objective.numFulfilled ~= nil
                    and objective.numRequired ~= nil
                then
                    objectiveText = objectiveText
                        .. " ("
                        .. ratio(
                            objective.numFulfilled,
                            objective.numRequired
                        )
                        .. ")"
                end
                if objective.finished then
                    objectiveText = objectiveText .. " [complete]"
                end
                lines[#lines + 1] = objectiveText
            end
        end
    end
end

local function addAbilities(lines, context)
    addSection(lines, "KNOWN SPELLBOOK ABILITIES")
    local abilities = sortedCopy(context.abilities, function(left, right)
        local leftSection = oneLine(left.section, "Other")
        local rightSection = oneLine(right.section, "Other")
        if leftSection ~= rightSection then
            return leftSection < rightSection
        end
        return oneLine(left.name) < oneLine(right.name)
    end)
    if addEmpty(lines, abilities) then
        return
    end
    local currentSection
    for _, ability in ipairs(abilities) do
        local section = oneLine(ability.section, "Other")
        if section ~= currentSection then
            lines[#lines + 1] = "[" .. section .. "]"
            currentSection = section
        end
        local details = {}
        if ability.rank and tostring(ability.rank) ~= "" then
            details[#details + 1] = oneLine(ability.rank)
        end
        if ability.spellID then
            details[#details + 1] =
                "spell ID " .. tostring(ability.spellID)
        end
        local text = "- " .. oneLine(ability.name)
        if #details > 0 then
            text = text .. " (" .. table.concat(details, "; ") .. ")"
        end
        lines[#lines + 1] = text
    end
end

local function addTalents(lines, context)
    addSection(lines, "LEARNED TALENTS")
    local talents = sortedCopy(context.talents, function(left, right)
        local leftTree = oneLine(left.tree, "Other")
        local rightTree = oneLine(right.tree, "Other")
        if leftTree ~= rightTree then
            return leftTree < rightTree
        end
        return oneLine(left.name) < oneLine(right.name)
    end)
    if addEmpty(lines, talents) then
        return
    end
    local currentTree
    for _, talent in ipairs(talents) do
        local tree = oneLine(talent.tree, "Other")
        if tree ~= currentTree then
            lines[#lines + 1] = "[" .. tree .. "]"
            currentTree = tree
        end
        lines[#lines + 1] = "- "
            .. oneLine(talent.name)
            .. ": "
            .. ratio(talent.rank, talent.maxRank)
    end
end

local function addSkills(lines, context)
    addSection(lines, "SKILLS AND PROFESSIONS")
    local skills = sortedCopy(context.skills, function(left, right)
        local leftCategory = oneLine(left.category, "Other")
        local rightCategory = oneLine(right.category, "Other")
        if leftCategory ~= rightCategory then
            return leftCategory < rightCategory
        end
        return oneLine(left.name) < oneLine(right.name)
    end)
    if addEmpty(lines, skills) then
        return
    end
    local currentCategory
    for _, skill in ipairs(skills) do
        local category = oneLine(skill.category, "Other")
        if category ~= currentCategory then
            lines[#lines + 1] = "[" .. category .. "]"
            currentCategory = category
        end
        local text = "- "
            .. oneLine(skill.name)
            .. ": "
            .. ratio(skill.rank, skill.maxRank)
        if (tonumber(skill.modifier) or 0) ~= 0 then
            text = text
                .. " (modifier "
                .. tostring(skill.modifier)
                .. ")"
        end
        lines[#lines + 1] = text
    end
end

local function addProfessionRecipes(lines, context)
    addSection(lines, "KNOWN PROFESSION RECIPES")
    local professions = sortedCopy(
        context.professionRecipes,
        function(left, right)
            return oneLine(left.name) < oneLine(right.name)
        end
    )
    if addEmpty(lines, professions) then
        return
    end

    for _, profession in ipairs(professions) do
        local heading = "[" .. oneLine(profession.name)
        if profession.rank ~= nil or profession.maxRank ~= nil then
            heading = heading
                .. ": "
                .. ratio(profession.rank, profession.maxRank)
        end
        lines[#lines + 1] = heading .. "]"

        local recipes = sortedCopy(
            profession.recipes,
            function(left, right)
                return oneLine(left.name) < oneLine(right.name)
            end
        )
        if #recipes == 0 then
            lines[#lines + 1] = "- None reported."
        else
            for _, recipe in ipairs(recipes) do
                local text = "- " .. oneLine(recipe.name)
                if recipe.recipeID then
                    text = text
                        .. " (recipe ID "
                        .. tostring(recipe.recipeID)
                        .. ")"
                end
                lines[#lines + 1] = text
            end
        end
    end
end

local function addActionBars(lines, context)
    addSection(lines, "ACTION BARS AND KEYS")
    if addEmpty(lines, context.actionBars) then
        return
    end
    for _, bar in ipairs(context.actionBars) do
        lines[#lines + 1] = "[" .. oneLine(bar.name, "Action Bar") .. "]"
        for _, action in ipairs(bar.actions or {}) do
            local text = "- Button "
                .. tostring(action.button or "?")
                .. " (slot "
                .. tostring(action.slot or "?")
                .. "): "
                .. oneLine(action.kind, "empty")
                .. " "
                .. oneLine(action.name, "empty")
            if action.id then
                text = text .. " (ID " .. tostring(action.id) .. ")"
            end
            if #(action.keys or {}) > 0 then
                local keys = {}
                for _, key in ipairs(action.keys) do
                    keys[#keys + 1] = oneLine(key)
                end
                text = text .. " | keys: " .. table.concat(keys, ", ")
            else
                text = text .. " | keys: none"
            end
            lines[#lines + 1] = text
        end
    end
end

local function addReputations(lines, context)
    addSection(lines, "REPUTATION")
    local reputations = sortedCopy(
        context.reputations,
        function(left, right)
            local leftSection = oneLine(left.section, "Other")
            local rightSection = oneLine(right.section, "Other")
            if leftSection ~= rightSection then
                return leftSection < rightSection
            end
            return oneLine(left.name) < oneLine(right.name)
        end
    )
    if addEmpty(lines, reputations) then
        return
    end
    local currentSection
    for _, reputation in ipairs(reputations) do
        local section = oneLine(reputation.section, "Other")
        if section ~= currentSection then
            lines[#lines + 1] = "[" .. section .. "]"
            currentSection = section
        end
        local current = tonumber(reputation.value)
        local minimum = tonumber(reputation.minimum)
        local maximum = tonumber(reputation.maximum)
        local progress = "Unknown progress"
        if current and minimum and maximum then
            progress = ratio(current - minimum, maximum - minimum)
        end
        lines[#lines + 1] = "- "
            .. oneLine(reputation.name)
            .. ": "
            .. oneLine(reputation.standing)
            .. " ("
            .. progress
            .. ")"
            .. (reputation.atWar and " [at war]" or "")
            .. (reputation.watched and " [watched]" or "")
    end
end

local function addAuras(lines, context)
    addSection(lines, "ACTIVE BUFFS AND DEBUFFS")
    local auras = context.auras or {}
    lines[#lines + 1] = "[Buffs]"
    if #(auras.buffs or {}) == 0 then
        lines[#lines + 1] = "- None reported."
    else
        for _, aura in ipairs(auras.buffs) do
            local text = "- " .. oneLine(aura.name)
            if (tonumber(aura.count) or 0) > 1 then
                text = text .. " x" .. tostring(aura.count)
            end
            if aura.spellID then
                text = text .. " (spell ID " .. tostring(aura.spellID) .. ")"
            end
            lines[#lines + 1] = text
        end
    end
    lines[#lines + 1] = "[Debuffs]"
    if #(auras.debuffs or {}) == 0 then
        lines[#lines + 1] = "- None reported."
    else
        for _, aura in ipairs(auras.debuffs) do
            local text = "- " .. oneLine(aura.name)
            if (tonumber(aura.count) or 0) > 1 then
                text = text .. " x" .. tostring(aura.count)
            end
            if aura.auraType then
                text = text .. " (" .. oneLine(aura.auraType) .. ")"
            end
            if aura.spellID then
                text = text .. " (spell ID " .. tostring(aura.spellID) .. ")"
            end
            lines[#lines + 1] = text
        end
    end
end

local function addBindings(lines, context)
    addSection(lines, "ALL KEY BINDINGS")
    local bindings = sortedCopy(context.bindings, function(left, right)
        local leftCategory = oneLine(left.category, "Other")
        local rightCategory = oneLine(right.category, "Other")
        if leftCategory ~= rightCategory then
            return leftCategory < rightCategory
        end
        return oneLine(left.command) < oneLine(right.command)
    end)
    if addEmpty(lines, bindings) then
        return
    end
    local currentCategory
    for _, binding in ipairs(bindings) do
        local category = oneLine(binding.category, "Other")
        if category ~= currentCategory then
            lines[#lines + 1] = "[" .. category .. "]"
            currentCategory = category
        end
        local keys = {}
        for _, key in ipairs(binding.keys or {}) do
            keys[#keys + 1] = oneLine(key)
        end
        lines[#lines + 1] = "- "
            .. oneLine(binding.command)
            .. ": "
            .. table.concat(keys, ", ")
    end
end

local function addMacros(lines, context)
    addSection(lines, "MACROS")
    local macros = sortedCopy(context.macros, function(left, right)
        if left.perCharacter ~= right.perCharacter then
            return left.perCharacter == false
        end
        return oneLine(left.name) < oneLine(right.name)
    end)
    if addEmpty(lines, macros) then
        return
    end
    for _, macro in ipairs(macros) do
        lines[#lines + 1] = "- "
            .. oneLine(macro.name)
            .. " ("
            .. (macro.perCharacter and "character" or "account")
            .. ")"
        local body = tostring(macro.body or "")
        if body == "" then
            lines[#lines + 1] = "  [empty body]"
        else
            body = body:gsub("\r\n", "\n"):gsub("\r", "\n")
            for bodyLine in (body .. "\n"):gmatch("(.-)\n") do
                lines[#lines + 1] = "  " .. oneLine(bodyLine, " ")
            end
        end
    end
end

local function limitText(text)
    if #text <= CharacterExport.MAX_TEXT_LENGTH then
        return text
    end
    local suffix = table.concat({
        "",
        "EXPORT NOTICE",
        "- AutoMod AI Profiles shortened this snapshot because it exceeded the copy limit.",
        "- Refresh the export after you remove unused macros or bag items if you need the omitted data.",
    }, "\n")
    local prefix = string.sub(
        text,
        1,
        CharacterExport.MAX_TEXT_LENGTH - #suffix
    )
    local lastLine = string.match(prefix, "^.*()\n")
    if lastLine then
        prefix = string.sub(prefix, 1, lastLine - 1)
    end
    return prefix .. suffix
end

function CharacterExport.Build(context)
    if type(context) ~= "table" then
        error("Character data is required.")
    end

    local lines = {
        "WORLD OF WARCRAFT CHARACTER SNAPSHOT",
        "",
        "You are a World of Warcraft assistant.",
        "Use this snapshot as the full character context for any question that follows.",
        "Give practical steps for this character's current state, location, flight paths, quests, equipment, inventory, bank inventory, abilities, professions, recipes, and controls.",
        "Use general game knowledge, but do not invent character facts that this snapshot does not contain.",
        "State the missing fact when the snapshot does not support a specific answer.",
    }

    addClient(lines, context)
    addIdentity(lines, context)
    addLocation(lines, context)
    addFlightPaths(lines, context)
    addStatus(lines, context)
    addEquipment(lines, context)
    addInventory(lines, context)
    addBankInventory(lines, context)
    addQuests(lines, context)
    addAbilities(lines, context)
    addTalents(lines, context)
    addSkills(lines, context)
    addProfessionRecipes(lines, context)
    addActionBars(lines, context)
    addReputations(lines, context)
    addAuras(lines, context)
    addBindings(lines, context)
    addMacros(lines, context)

    return limitText(table.concat(lines, "\n"))
end
