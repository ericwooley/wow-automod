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

function LLMPrompt.Build(context, selectedProfileText)
    if type(context) ~= "table" then
        error("Character context is required.")
    end
    if type(selectedProfileText) ~= "string"
        or selectedProfileText == ""
    then
        error("Selected profile text is required.")
    end

    local lines = {
        "You are helping me create a safe World of Warcraft Classic Era AutoMod profile.",
        "",
        "CONVERSATION WORKFLOW",
        "Your first response must ask me one concise batch of questions about the goal I want this profile to accomplish.",
        "Ask only questions that the context below does not already answer. Cover the intended activity (for example solo leveling, dungeons, PvP, farming, or utility), the play style or rotation I want, controls or bindings I want to keep, mouse-button preferences, abilities I want prioritized, and anything I do not want changed.",
        "Ask roughly 3 to 8 useful questions. Explain unfamiliar choices briefly instead of assuming I know WoW terminology.",
        "Do not output a profile in your first response.",
        "",
        "After I answer your questions, create the profile. Check that every referenced spell appears in my known abilities unless the action is marked optional, that every binding references a declared action slot, and that macro and binding names are unique.",
        "",
        "FINAL RESPONSE RULES",
        "Return only the raw AutoMod profile text, beginning with AUTOMOD_PROFILE_V1 and ending with end.",
        "Do not use a Markdown code fence, commentary, headings, or text before or after the profile.",
        "Use only supported records and literal tab characters between fields.",
        "Keep macros within normal WoW secure-command restrictions. A macro cannot make combat decisions or cast multiple global-cooldown abilities from one key press.",
        "",
    }

    appendCharacterContext(lines, context)

    local contract = {
        "",
        "AUTOMOD RETURN FORMAT",
        "Each record is one line. The notation <TAB> below means one literal tab character.",
        "Percent-encode a literal percent sign as %25 and control characters as %HH. In particular, encode a tab as %09, a carriage return as %0D, and a newline inside a macro body as %0A.",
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
        "This is valid import text for the currently selected profile. Use it as the structural starting point and preserve useful controls unless my answers request changes.",
        selectedProfileText,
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
