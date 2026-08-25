local _, AutoMod = ...

AutoMod = AutoMod or {}

local LLMPrompt = {
    MAX_TEXT_LENGTH = 65535,
    MAX_GLOBAL_INSTRUCTIONS_LENGTH = 8000,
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
    local client = context.client or {}
    lines[#lines + 1] = "DETECTED GAME CLIENT"
    lines[#lines + 1] = "Game client: "
        .. singleLine(client.name, "World of Warcraft")
    local buildDetails = {}
    if client.build and tostring(client.build) ~= "" then
        buildDetails[#buildDetails + 1] =
            "build " .. singleLine(client.build)
    end
    if client.interfaceVersion
        and tostring(client.interfaceVersion) ~= ""
    then
        buildDetails[#buildDetails + 1] =
            "interface " .. singleLine(client.interfaceVersion)
    end
    local version = singleLine(client.version, "Unknown version")
    if #buildDetails > 0 then
        version = version
            .. " ("
            .. table.concat(buildDetails, "; ")
            .. ")"
    end
    lines[#lines + 1] = "Client build: " .. version
    lines[#lines + 1] = ""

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

local function starterProfile(context)
    local className = singleLine(
        context.className,
        "Character"
    )

    return {
        id = "profile-preview",
        title = "New " .. className .. " Profile",
        version = 1,
        autoApply = false,
        description = "New profile for "
            .. singleLine(context.name, "this character")
            .. ".",
        requirements = {
            class = singleLine(context.classToken, "CLASS"),
            race = singleLine(
                context.raceToken or context.raceName,
                "Race"
            ),
        },
        usageNotes = {},
        macros = {},
        actions = {},
        bindings = {},
        cvars = {},
    }
end

local function starterProfileText(profile)
    return table.concat({
        "AUTOMOD_PROFILE_V2",
        table.concat({
            "definition",
            tostring(profile.version),
            profile.autoApply and "1" or "0",
            profile.description,
            profile.requirements.class,
            profile.requirements.race,
        }, "\t"),
        "end",
    }, "\n")
end

function LLMPrompt.Build(
    context,
    selectedProfileText,
    selectedProfile,
    operation,
    globalInstructions,
    characterInstructions
)
    if type(context) ~= "table" then
        error("Character context is required.")
    end
    if operation ~= nil
        and operation ~= "create"
        and operation ~= "replace"
    then
        error("Prompt operation must be create or replace.")
    end
    if globalInstructions == nil then
        globalInstructions = ""
    elseif type(globalInstructions) ~= "string" then
        error("Global instructions must be text.")
    elseif #globalInstructions > LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH then
        error("Global instructions are too long.")
    end
    if characterInstructions == nil then
        characterInstructions = ""
    elseif type(characterInstructions) ~= "string" then
        error("Character instructions must be text.")
    elseif #characterInstructions
        > LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH
    then
        error("Character instructions are too long.")
    end
    local hasSelectedProfile = type(selectedProfile) == "table"
    if hasSelectedProfile
        and (
            type(selectedProfileText) ~= "string"
            or selectedProfileText == ""
        )
    then
        error("Selected profile text is required.")
    end
    if not hasSelectedProfile and operation ~= "create" then
        error("Selected profile is required.")
    end
    if not hasSelectedProfile then
        selectedProfile = starterProfile(context)
        selectedProfileText = starterProfileText(selectedProfile)
    end

    local profileScopeInstruction
    if operation == "create" then
        if hasSelectedProfile then
            profileScopeInstruction =
                "Create a new definition. Keep the selected profile available as a familiar reference."
        else
            profileScopeInstruction =
                "Create the first profile for this character. There is no existing AutoMod profile to preserve or replace."
        end
    elseif operation == "replace" then
        profileScopeInstruction =
            "Update the selected profile definition. Do not ask whether to create or update."
    else
        profileScopeInstruction =
            "Ask whether to create a new profile or update the selected profile only after you understand my goal."
    end

    local clientName = singleLine(
        context.client and context.client.name,
        "World of Warcraft"
    )
    local clientModeRule
    if string.find(
        string.lower(clientName),
        "classic era",
        1,
        true
    ) then
        clientModeRule =
            "This is World of Warcraft Classic Era, which has no Arena mode. Do not suggest Arena."
    else
        clientModeRule =
            "Do not assume modes, abilities, or systems from a different World of Warcraft client."
    end

    local recommendationContext = hasSelectedProfile
            and "current controls, and selected profile"
        or "current controls"
    local controlGuidance = hasSelectedProfile
            and "Prefer the familiar controls in the selected profile unless a different choice clearly serves the goal, and explain any proposed change."
        or "Recommend a coherent first control layout based on the current action bar and the goal I describe."
    local finalPlanDifferences = hasSelectedProfile
            and "meaningful changes from the selected profile"
        or "the main differences from the current action bar"
    local baselineGuidance = hasSelectedProfile
            and "Treat SELECTED AUTOMOD PROFILE BASELINE as the familiar starting point, not as a questionnaire the user must manually audit."
        or "There is no existing AutoMod profile for this character. Treat STARTER PROFILE TEMPLATE as format scaffolding, not as an existing setup to preserve."

    local lines = {
        "You are my interactive designer for a safe AutoMod profile for "
            .. clientName
            .. ".",
        "",
        "YOUR JOB",
        "MY CHARACTER INSTRUCTIONS",
        "These saved instructions apply only to this character.",
        "Do not ask a question that these instructions already answer.",
        characterInstructions ~= ""
                and characterInstructions
            or "- None saved.",
        "",
        "MY GLOBAL INSTRUCTIONS",
        "These saved instructions apply to every character.",
        "Do not ask a question that these instructions already answer.",
        globalInstructions ~= ""
                and globalInstructions
            or "- None saved.",
        "",
        "FIRST RESPONSE: RECOMMEND, THEN ASK",
        "Start with a concrete preliminary recommendation based on the detected game client, this character's known abilities, "
            .. recommendationContext
            .. ". Keep it to two to four sentences and label it Recommendation.",
        "Then ask one plain-language question: What do you want this profile to help you do?",
        "Do not begin with a questionnaire, a list of configuration fields, or a summary of the character data below.",
        profileScopeInstruction,
        "",
        "GUIDED CONVERSATION",
        "Guide the conversation one decision at a time. Ask a short follow-up only when the answer would materially change the recommended profile.",
        "Do not restate or recap the recommendation after each answer. Ask the next necessary question directly.",
        "Use your judgment. Translate my goal into sensible macros, action placements, bindings, and practical usage notes using the character facts below.",
        "Do not ask me for a change budget.",
        "Do not ask me to design macros, action slots, or bindings for you. Those are your recommendations to make.",
        "Ask once whether I have any additional preferences for action bars, macro positions, or key bindings.",
        "When you ask, remind me that I can save recurring placement preferences in AutoMod's Instructions tab as global instructions.",
        "When I describe a recurring party member by class or role, recommend a player variable by default. AutoMod asks for that character name during Apply.",
        "Do not ask me to choose target, focus, mouseover, or a fixed name when a player variable can preserve my current enemy target.",
        "Do not ask for the party member's actual name unless I explicitly want it fixed in the saved profile.",
        "If I say \"whatever is best\" or give a vague preference, recommend a complete setup and explain the important tradeoff in plain language.",
        "Ask about a specific key or control only when my preference matters. "
            .. controlGuidance,
        "Use only abilities the character actually knows. Do not make me confirm facts already present in CHARACTER CONTEXT.",
        "Treat the detected game client as authoritative. "
            .. clientModeRule,
        "Keep the questions grounded in the activity I describe.",
        "Do not output profile text while you are still gathering meaningful preferences.",
        "",
        "FINAL PLAN AND APPROVAL",
        "When you understand the goal, show me a concise final plan: profile name and purpose, the main controls, "
            .. finalPlanDifferences
            .. ", and how I would use the setup in practice.",
        "Recommend one complete plan rather than making me assemble one from options.",
        "Show the complete final plan and request approval only once.",
        "Do not output profile text in the same response as the first final plan.",
        "If I approve, return the complete raw profile using FINAL RESPONSE RULES.",
        "If I request a revision instead, apply it and return the complete raw profile without another full plan or approval request.",
        "For later fixes or tweaks, return the complete updated raw profile without another plan, recap, or approval request.",
        "Ask one short question only when a requested revision is ambiguous or conflicts with a safety rule.",
        "",
        "PROFILE DESIGN RULES",
        baselineGuidance,
        "CURRENT MAIN ACTION BAR AND KEYS is observational context. Do not claim an unmanaged key is part of the profile unless you intentionally add it.",
        "Treat - and = as normal binding choices.",
        "Every meaningful difference in the final profile must be represented in the approved plan.",
        "Use only known abilities for required actions. Add an unlearned ability as optional only if I explicitly request planning for a future level.",
        "Use any supported action bar when it fits the layout. Do not limit the layout to number keys or the main action bar.",
        "Use only action slots with native Classic Era binding commands: Main Bar 1 uses 1-12, Right Bar uses 25-36, Right Bar 2 uses 37-48, Bottom Right uses 49-60, and Bottom Left uses 61-72.",
        "Do not create binding records for slots 13-24 or 73-120. Those slots do not have native standalone binding commands.",
        "Every binding record must reference an action record in the same supported slot.",
        "If the user keeps an extra bar unmanaged, do not place or bind profile actions on that bar.",
        "When one managed action button needs normal and Shift controls, use a secure [mod:shift] macro when it matches the approved plan.",
        "Split notes into well-organized tabs by purpose, such as core controls, combat flow, defenses, buffs, and caveats.",
        "Do not put all notes in one tab when the profile contains distinct topics.",
        "Use structured tabs for compact controls or ordered flows.",
        "Use freeform tabs for caveats or explanations.",
        "Use short tab names that players can scan during combat.",
        "Each structured row must state an input, action, timing, next step, and optional icon.",
        "Add at least one useful note tab when the profile defines controls.",
        "Check that every binding references a declared action slot, keys are unique, macro names are unique, and every macro fits normal WoW secure-command restrictions.",
        "For duo healing, buffs, dispels, or assists, use @{{name}} macro targets so the player keeps the current enemy target.",
        "Declare one player variable for each recurring group member. Support multiple variables when the goal names multiple roles or players.",
        "State each planned player variable in the recommendation and final plan. Explain that AutoMod requests its value during Apply.",
        "Do not replace damage controls only to collect a party member target. Recommend separate or modified controls that preserve the stated damage focus.",
        "",
        "FINAL RESPONSE RULES",
        "Return only the raw AutoMod profile text inside exactly one fenced code block.",
        "Return exactly one Markdown fenced code block and nothing else. Use ```text as the opening fence and ``` as the closing fence.",
        "Do not write any text before or after the fenced code block. Do not add a heading, explanation, confirmation, or copy instructions.",
        "Inside the code block, begin AUTOMOD_PROFILE_V2 at the first character of line 1 and put the definition record on line 2. End with end on the final line. Do not add blank lines.",
        "Between every pair of fields, write the exact five-character token <TAB>. Do not insert a literal tab character.",
        "Do not use spaces to align fields or replace <TAB>. AutoMod converts each visible <TAB> token while parsing.",
        "Every field-bearing record line must start with its record name followed immediately by <TAB>. definition<TAB> is correct; definition1 is invalid.",
        "The final terminator is exactly end with no <TAB> after it.",
        "Keep empty optional fields in place by writing adjacent separators. Example: action<TAB>1<TAB>spell<TAB>Frostbolt<TAB><TAB>1.",
        "Treat player, spell, macro, number, string, and empty as literal format keywords where the record grammar requires them.",
        "Use 1 or 0 only for definition auto-apply, macro per-character, action optional, and supported setting values. Do not use booleans for kind or type fields.",
        "Every variable record must use player as its fourth field.",
        "Every macro icon pair must be one of: empty plus a blank icon value, number plus a numeric value, or string plus a text value.",
        "Every control named in the plan or note tabs must bind to a slot containing the stated spell or macro.",
        "Every planned macro control must have a macro record, an action record, and a binding record.",
        "Do not bind a control to a plain spell when the plan says that control uses a named-target macro.",
        "Count fields including the record name: definition 6, note_tab 4, note_text 3, note_row 7, variable 4, macro 6, action 6, binding 3, cvar 3, end 1.",
        "Before responding, silently verify every field count, each variable player field, each macro icon pair, the first line, and the final end line.",
        "Keep macros within normal WoW secure-command restrictions. A macro cannot make combat decisions or cast multiple global-cooldown abilities from one key press.",
        "",
    }

    appendCharacterContext(lines, context)
    lines[#lines + 1] = ""
    if hasSelectedProfile then
        appendSelectedProfileSummary(lines, selectedProfile)
    else
        lines[#lines + 1] = "EXISTING AUTOMOD PROFILE BASELINE"
        lines[#lines + 1] =
            "- None. This character does not have a compatible profile yet."
    end

    local contract = {
        "",
        "AUTOMOD RETURN FORMAT",
        "Each record occupies one physical line inside the final code block. <TAB> below is the exact visible separator token that must appear between every field.",
        "Inside field values, percent-encode a literal percent sign as %25 and control characters as %HH. In particular, encode a field-value tab as %09, a carriage return as %0D, and a newline inside a macro body as %0A.",
        "Use the exact literal keywords and field rules below. Do not generalize the boolean 1 and 0 values to kind or type fields.",
        "",
        "MINIMAL VALID FINAL RESPONSE EXAMPLE",
        "This example shows the exact outer code block and record separators. Replace its profile details with the approved plan.",
        "```text",
        "AUTOMOD_PROFILE_V2",
        "definition<TAB>1<TAB>0<TAB>Example purpose.<TAB>"
            .. singleLine(context.classToken, "CLASS")
            .. "<TAB>"
            .. singleLine(context.raceName, "Race"),
        "note_tab<TAB>quick<TAB>Quick<TAB>structured",
        "note_row<TAB>quick<TAB>1<TAB>Main action<TAB>Use for your main attack.<TAB><TAB>",
        "variable<TAB>partner<TAB>Party member name<TAB>player",
        "macro<TAB>FollowMate<TAB>empty<TAB><TAB>#showtooltip%0A/follow {{partner}}<TAB>1",
        "end",
        "```",
        "",
        "Required first line:",
        "AUTOMOD_PROFILE_V2",
        "",
        "Exactly one definition record:",
        "definition<TAB>version<TAB>auto-apply<TAB>description<TAB>class-token<TAB>race",
        "- The version is a positive integer.",
        "- The profile name stays in AutoMod. Do not put a name or identifier in this definition.",
        "- Class token should match the character token shown above.",
        "",
        "One to six note tabs:",
        "note_tab<TAB>id<TAB>title<TAB>format",
        "- Use a short identifier with lowercase letters, numbers, or underscores.",
        "- Use structured or freeform as the exact format.",
        "- Write each note_tab before its note content.",
        "- Split distinct topics into separate tabs. Keep each tab focused and compact.",
        "- Do not mix note tabs with legacy note records.",
        "",
        "Zero or more rows for each structured tab:",
        "note_row<TAB>tab-id<TAB>input<TAB>action<TAB>when<TAB>next<TAB>icon",
        "- Keep the input, action, when, and next fields short.",
        "- The icon can be blank, a spell name, a texture path, or a texture number.",
        "",
        "Zero or more text blocks for each freeform tab:",
        "note_text<TAB>tab-id<TAB>text",
        "",
        "Zero or more requested player values:",
        "variable<TAB>name<TAB>label<TAB>player",
        "- Use lowercase names with letters, numbers, or underscores.",
        "- The fourth field is always the exact literal keyword player.",
        "- Copy this shape exactly: variable<TAB>druid_name<TAB>Druid Partner Name<TAB>player",
        "- Use {{name}} in one or more macro bodies. AutoMod requests all declared values in one Apply form.",
        "- When the user names a recurring class or role instead of a character name, create a variable without asking for targeting mechanics.",
        "- Example duo records:",
        "variable<TAB>partner<TAB>Duo partner name<TAB>player",
        "macro<TAB>QuickHelp<TAB>empty<TAB><TAB>#showtooltip%0A/cast [@{{partner}},help,nodead] Known Helpful Spell<TAB>1",
        "- Replace Known Helpful Spell with a helpful ability from CHARACTER CONTEXT.",
        "",
        "Zero or more macros:",
        "macro<TAB>name<TAB>icon-type<TAB>icon-value<TAB>body<TAB>per-character",
        "- Macro names are 1 to 16 characters and bodies are at most 255 characters.",
        "- icon-type is the exact literal keyword number, string, or empty.",
        "- The literal icon type empty is valid only with a blank icon-value field.",
        "- Copy this no-icon shape exactly: macro<TAB>Name<TAB>empty<TAB><TAB>body<TAB>1",
        "- per-character must be 1 or 0.",
        "- Profile macros may not use /click, /console, /dump, /run, or /script.",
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
        "- Supported binding slots are 1-12, 25-36, 37-48, 49-60, and 61-72.",
        "- Do not bind slots 13-24 or 73-120.",
        "",
        "Zero or more supported settings:",
        "cvar<TAB>name<TAB>value",
        "- Supported names are autoLootDefault and alwaysShowActionBars.",
        "",
        "Required final line:",
        "end",
        "",
        hasSelectedProfile
                and "SELECTED PROFILE TEMPLATE"
            or "STARTER PROFILE TEMPLATE",
        hasSelectedProfile
                and "This is valid profile text for the currently selected profile, rendered with visible <TAB> separators for reliable copying. Use it as the structural starting point and preserve it unless I approve specific changes."
            or "This is valid starter profile text rendered with visible <TAB> separators for reliable copying. Use it only as structural scaffolding for this character's first profile.",
        (selectedProfileText:gsub("\t", "<TAB>")),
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
