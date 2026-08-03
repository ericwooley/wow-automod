local _, AutoMod = ...

AutoMod = AutoMod or {}

local LLMPrompt = {
    MAX_TEXT_LENGTH = 65535,
}
AutoMod.LLMPrompt = LLMPrompt

local function singleLine(value, fallback)
    local text = tostring(value or "")
    text = text:gsub("[\r\n\t]", " "):gsub("%s+", " ")
    text = text:match("^%s*(.-)%s*$") or ""
    if text == "" then
        return fallback or "Unknown"
    end
    return text
end

local function sortedCopy(values, compare)
    local result = {}
    for _, value in ipairs(values or {}) do
        result[#result + 1] = value
    end
    table.sort(result, compare)
    return result
end

local function bySectionAndName(left, right)
    local leftSection = singleLine(left.section, "Other")
    local rightSection = singleLine(right.section, "Other")
    if leftSection ~= rightSection then
        return leftSection < rightSection
    end

    local leftName = singleLine(left.name)
    local rightName = singleLine(right.name)
    if leftName ~= rightName then
        return leftName < rightName
    end

    return (tonumber(left.spellID) or 0)
        < (tonumber(right.spellID) or 0)
end

local function byCategoryAndName(left, right)
    local leftCategory = singleLine(left.category, "Other")
    local rightCategory = singleLine(right.category, "Other")
    if leftCategory ~= rightCategory then
        return leftCategory < rightCategory
    end

    return singleLine(left.name) < singleLine(right.name)
end

local function byTreeAndName(left, right)
    local leftTree = singleLine(left.tree, "Other")
    local rightTree = singleLine(right.tree, "Other")
    if leftTree ~= rightTree then
        return leftTree < rightTree
    end

    return singleLine(left.name) < singleLine(right.name)
end

local function appendGrouped(lines, values, groupField, formatValue)
    if #values == 0 then
        lines[#lines + 1] = "- None reported."
        return
    end

    local currentGroup
    for _, value in ipairs(values) do
        local group = singleLine(value[groupField], "Other")
        if group ~= currentGroup then
            lines[#lines + 1] = "[" .. group .. "]"
            currentGroup = group
        end
        lines[#lines + 1] = "- " .. formatValue(value)
    end
end

local function appendCharacterContext(lines, context)
    lines[#lines + 1] = "CHARACTER CONTEXT"
    lines[#lines + 1] = "Character: "
        .. singleLine(context.name)
        .. " - "
        .. singleLine(context.realm)
    lines[#lines + 1] = "Level: " .. singleLine(context.level)
    lines[#lines + 1] = "Race: "
        .. singleLine(context.raceName)
        .. " ("
        .. singleLine(context.raceToken)
        .. ")"
    lines[#lines + 1] = "Class: "
        .. singleLine(context.className)
        .. " ("
        .. singleLine(context.classToken)
        .. ")"
    lines[#lines + 1] = "Faction: " .. singleLine(context.faction)
    lines[#lines + 1] = ""

    lines[#lines + 1] = "KNOWN SPELLBOOK ABILITIES"
    appendGrouped(
        lines,
        sortedCopy(context.abilities, bySectionAndName),
        "section",
        function(ability)
            local detail = singleLine(ability.name)
            local metadata = {}
            if ability.rank and tostring(ability.rank) ~= "" then
                metadata[#metadata + 1] = singleLine(ability.rank)
            end
            if ability.spellID then
                metadata[#metadata + 1] =
                    "spell ID " .. tostring(ability.spellID)
            end
            if #metadata > 0 then
                detail = detail .. " (" .. table.concat(metadata, "; ") .. ")"
            end
            return detail
        end
    )
    lines[#lines + 1] = ""

    lines[#lines + 1] = "SKILL LINES AND PROFESSIONS"
    appendGrouped(
        lines,
        sortedCopy(context.skills, byCategoryAndName),
        "category",
        function(skill)
            local rank = tonumber(skill.rank) or 0
            local maxRank = tonumber(skill.maxRank) or 0
            local modifier = tonumber(skill.modifier) or 0
            local detail = singleLine(skill.name)
                .. ": "
                .. rank
                .. "/"
                .. maxRank
            if modifier ~= 0 then
                detail = detail .. " (" .. (modifier > 0 and "+" or "")
                    .. modifier
                    .. " modifier)"
            end
            return detail
        end
    )
    lines[#lines + 1] = ""

    lines[#lines + 1] = "LEARNED TALENTS"
    appendGrouped(
        lines,
        sortedCopy(context.talents, byTreeAndName),
        "tree",
        function(talent)
            return singleLine(talent.name)
                .. ": "
                .. tostring(tonumber(talent.rank) or 0)
                .. "/"
                .. tostring(tonumber(talent.maxRank) or 0)
        end
    )
    lines[#lines + 1] = ""

    lines[#lines + 1] = "CURRENT MAIN ACTION BAR AND KEYS"
    local actions = sortedCopy(context.actions, function(left, right)
        return (tonumber(left.slot) or 0) < (tonumber(right.slot) or 0)
    end)
    if #actions == 0 then
        lines[#lines + 1] = "- None reported."
    else
        for _, action in ipairs(actions) do
            local detail = "Slot "
                .. tostring(action.slot or "?")
                .. ": "
                .. singleLine(action.kind, "empty")
                .. " "
                .. singleLine(action.name, "empty")
            if action.id then
                detail = detail .. " (ID " .. tostring(action.id) .. ")"
            end

            local keys = sortedCopy(action.keys, function(left, right)
                return tostring(left) < tostring(right)
            end)
            if #keys > 0 then
                local labels = {}
                for _, key in ipairs(keys) do
                    labels[#labels + 1] = singleLine(key)
                end
                detail = detail .. " | keys: " .. table.concat(labels, ", ")
            else
                detail = detail .. " | keys: none"
            end
            lines[#lines + 1] = "- " .. detail
        end
    end
end

local function appendSelectedProfileSummary(lines, profile)
    local keysBySlot = {}
    for _, binding in ipairs(profile.bindings or {}) do
        local slot = tonumber(binding.slot)
        if slot then
            keysBySlot[slot] = keysBySlot[slot] or {}
            keysBySlot[slot][#keysBySlot[slot] + 1] =
                singleLine(binding.key)
        end
    end

    lines[#lines + 1] = "SELECTED AUTOMOD PROFILE BASELINE"
    lines[#lines + 1] = "Profile: "
        .. singleLine(profile.title)
        .. " | id: "
        .. singleLine(profile.id)
        .. " | version: "
        .. singleLine(profile.version)

    local macroNames = {}
    for _, macro in ipairs(profile.macros or {}) do
        macroNames[#macroNames + 1] = singleLine(macro.name)
    end
    table.sort(macroNames)
    lines[#lines + 1] = "Managed macros: "
        .. (#macroNames > 0 and table.concat(macroNames, ", ") or "none")
    lines[#lines + 1] = "Managed controls:"

    local actions = sortedCopy(profile.actions, function(left, right)
        return (tonumber(left.slot) or 0) < (tonumber(right.slot) or 0)
    end)
    if #actions == 0 then
        lines[#lines + 1] = "- None."
    else
        for _, action in ipairs(actions) do
            local slot = tonumber(action.slot)
            local keys = slot and keysBySlot[slot] or {}
            table.sort(keys)
            lines[#lines + 1] = "- Slot "
                .. tostring(action.slot or "?")
                .. ": "
                .. singleLine(action.kind)
                .. " "
                .. singleLine(action.label or action.name)
                .. " | managed keys: "
                .. (#keys > 0 and table.concat(keys, ", ") or "none")
        end
    end
end

function LLMPrompt.Build(context, selectedProfileText, selectedProfile)
    if type(context) ~= "table" then
        error("Character context is required.")
    end
    if type(selectedProfileText) ~= "string"
        or selectedProfileText == ""
    then
        error("Selected profile text is required.")
    end
    if type(selectedProfile) ~= "table" then
        error("Selected profile is required.")
    end

    local lines = {
        "You are helping me create a safe World of Warcraft Classic Era AutoMod profile.",
        "",
        "CONVERSATION WORKFLOW — FOLLOW EVERY ROUND",
        "",
        "ROUND 1 — establish scope",
        "In your first response, ask exactly three numbered questions and nothing else:",
        "1. Goal: ask me to choose the exact activity and situation: solo questing/open-world leveling, 5-player dungeons, Battlegrounds, World PvP, duels, farming/professions, or utility. Classic Era has no Arena mode, so never offer Arena.",
        "2. Profile scope: ask whether I want a new profile or want to replace the selected profile shown below. Explain that a new profile keeps the selected profile untouched.",
        "3. Change budget: ask whether every current managed control should stay fixed, or which exact macros, action slots, and keys I am willing to change. Default to preserving everything.",
        "Do not ask about rotations or individual abilities until the goal is known.",
        "Do not output profile text in Round 1.",
        "",
        "ROUND 2 — ask targeted design questions",
        "After I completely answer Round 1, ask 2 to 4 goal-specific questions. Each question must describe one concrete control decision, give 2 to 4 mutually exclusive choices, and mark one choice Recommended with a short reason based on my level, known abilities, and stated goal.",
        "PvP follow-up must distinguish Battlegrounds, World PvP, and duels; ask which situations matter most, then ask about concrete priorities such as escaping melee, ranged pressure, crowd control, or protecting teammates using only abilities I actually know.",
        "Dungeon follow-up must ask about threat restraint, crowd-control responsibility, mana conservation, and emergency escape only when relevant.",
        "Leveling or farming follow-up must ask about pull style, downtime, multi-enemy safety, and loot or utility only when relevant.",
        "If I answer only some questions, ask only the unanswered or ambiguous questions. Do not infer that a missing answer approves your recommendation.",
        "Never generate profile text until every required question has a clear answer.",
        "",
        "ROUND 3 — approve exact changes",
        "After all design questions are answered, summarize every proposed difference from SELECTED AUTOMOD PROFILE BASELINE. List each macro added/removed/changed, each action moved or added, every key added/removed, and every setting change. Explain the practical effect in one short line per difference.",
        "Then ask me to approve or revise that exact change list. Do not output profile text in the same response as the change summary.",
        "Never generate profile text until I explicitly approve the complete change list.",
        "",
        "PROFILE DESIGN RULES",
        "Preserve every macro, action, and binding from SELECTED AUTOMOD PROFILE BASELINE unless I explicitly approve that exact change.",
        "Treat SELECTED AUTOMOD PROFILE BASELINE as authoritative for managed controls. CURRENT MAIN ACTION BAR AND KEYS is observational context only.",
        "Do not copy a key from CURRENT MAIN ACTION BAR AND KEYS into managed bindings unless it is already in the selected baseline or I explicitly approve it.",
        "Do not invent punctuation bindings such as -, =, [, ], or ; without explicit approval.",
        "Every difference in the final profile must trace to an answer and the approved change list.",
        "Use only known abilities for required actions. Add an unlearned ability as optional only if I explicitly request planning for a future level.",
        "Keep actions on main-bar slots 1 through 12 unless I explicitly request another bar.",
        "Usage notes must be practical control instructions: say what to press, when to press it, the intended target, and what to do next. Do not add generic game-mode trivia or facts such as whether Arena exists.",
        "Check that every binding references a declared action slot, keys are unique, macro names are unique, and every macro fits normal WoW secure-command restrictions.",
        "",
        "FINAL RESPONSE RULES",
        "Return only the raw AutoMod profile text, beginning with AUTOMOD_PROFILE_V1 and ending with end.",
        "Do not use a Markdown code fence, commentary, headings, or text before or after the profile.",
        "Begin AUTOMOD_PROFILE_V1 at the first character of line 1. The profile record must be line 2. Do not add blank lines.",
        "Between every pair of fields, write the exact five-character token <TAB>. Do not insert a literal tab character.",
        "Do not use spaces to align fields or replace <TAB>. AutoMod converts each visible <TAB> token during import.",
        "Before responding, self-check the field count on every line and verify that no profile line uses spaces as its field separator.",
        "Keep macros within normal WoW secure-command restrictions. A macro cannot make combat decisions or cast multiple global-cooldown abilities from one key press.",
        "",
    }

    appendCharacterContext(lines, context)
    lines[#lines + 1] = ""
    appendSelectedProfileSummary(lines, selectedProfile)

    local contract = {
        "",
        "AUTOMOD RETURN FORMAT",
        "Each record is one line. <TAB> below is the exact visible separator token that must appear in your final response.",
        "Inside field values, percent-encode a literal percent sign as %25 and control characters as %HH. In particular, encode a field-value tab as %09, a carriage return as %0D, and a newline inside a macro body as %0A.",
        "Use 1 for true, 0 for false, and an empty field only where optional is allowed.",
        "",
        "Required first line:",
        "AUTOMOD_PROFILE_V1",
        "",
        "Exactly one profile record:",
        "profile<TAB>id<TAB>title<TAB>version<TAB>auto-apply<TAB>description<TAB>class-token<TAB>race",
        "- id and title are required; version is a positive integer.",
        "- Use the same id to replace the selected profile, or a new stable id to add another profile.",
        "- Class token should match the character token shown above.",
        "",
        "Zero or more practical usage notes:",
        "note<TAB>text",
        "",
        "Zero or more macros:",
        "macro<TAB>name<TAB>icon-type<TAB>icon-value<TAB>body<TAB>per-character",
        "- Macro names are 1 to 16 characters and bodies are at most 255 characters.",
        "- icon-type is number, string, or empty. Use empty with an empty icon value when no icon is supplied.",
        "- per-character must be 1 or 0.",
        "- Imported macros may not use /click, /console, /dump, /run, or /script.",
        "",
        "Zero or more action placements:",
        "action<TAB>slot<TAB>kind<TAB>name<TAB>label<TAB>optional",
        "- slot is a unique integer from 1 to 120.",
        "- kind is spell or macro. A macro action name must match a declared macro.",
        "- optional may be 1, 0, or empty.",
        "",
        "Zero or more keybindings:",
        "binding<TAB>slot<TAB>key",
        "- Every binding slot must have an action record, and every key must be unique.",
        "",
        "Zero or more supported settings:",
        "cvar<TAB>name<TAB>value",
        "- Supported names are autoLootDefault and alwaysShowActionBars.",
        "",
        "Required final line:",
        "end",
        "",
        "SELECTED PROFILE TEMPLATE",
        "This is valid import text for the currently selected profile, rendered with visible <TAB> separators for reliable copying. Use it as the structural starting point and preserve it unless I approve specific changes.",
        selectedProfileText:gsub("\t", "<TAB>"),
    }

    for _, line in ipairs(contract) do
        lines[#lines + 1] = line
    end

    local prompt = table.concat(lines, "\n")
    if #prompt > LLMPrompt.MAX_TEXT_LENGTH then
        error("The LLM prompt is too long to display safely.")
    end
    return prompt
end
