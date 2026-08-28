local _, AutoMod = ...

AutoMod = AutoMod or {}

local UI = {
    rows = {},
    variableRows = {},
    view = "profiles",
}
AutoMod.UI = UI

local COLORS = {
    gold = { 1, 0.82, 0 },
    normal = { 1, 0.93, 0.78 },
    muted = { 0.72, 0.72, 0.72 },
    green = { 0.35, 1, 0.35 },
    orange = { 1, 0.55, 0.15 },
    red = { 1, 0.3, 0.3 },
}

local CATEGORY_LABELS = {
    macros = "Macros",
    actions = "Action Bar",
    bindings = "Keys",
    cvars = "Game Settings",
}

local CVAR_LABELS = {
    autoLootDefault = "Auto Loot",
    alwaysShowActionBars = "Always Show Action Bars",
}

local KEY_LABELS = {
    BUTTON1 = "Left Mouse Button",
    BUTTON2 = "Right Mouse Button",
    BUTTON3 = "Middle Mouse Button",
    BUTTON4 = "Mouse Button 4",
    BUTTON5 = "Mouse Button 5",
}

local BINDING_LABELS = {
    TOGGLEBACKPACK = "Open Backpack",
    OPENALLBAGS = "Open All Bags",
}

local INSTRUCTION_SCOPES = {
    character = {
        id = "character",
        tab = "This Character",
        help = "Save preferences for this character. AutoMod AI Profiles adds them only to LLM instructions for this character.",
        example = "Example: Use Q and E for emergency abilities. Keep this mage's controls close to the movement keys.",
        saved = "Instructions saved for this character.",
    },
    global = {
        id = "global",
        tab = "All Characters",
        help = "Save preferences that apply to every character. AutoMod AI Profiles adds them to every set of LLM instructions.",
        example = "Example: I use an MMO mouse. Keep movement keys unchanged. Ask one question at a time.",
        saved = "Instructions saved for every character.",
    },
}

local HELP_TOPIC_ORDER = {
    "start",
    "profiles",
    "instructions",
    "notes",
    "export",
    "tips",
}

local HELP_TOPICS = {
    start = {
        id = "start",
        tab = "Start",
        sections = {
            {
                heading = "WHY USE A PROFILE",
                lines = {
                    "• A profile saves a complete control setup for one play style.",
                    "• You can review every change before AutoMod AI Profiles applies it.",
                },
            },
            {
                heading = "HOW TO CREATE YOUR FIRST PROFILE",
                lines = {
                    "1. Enter /automod in the WoW chat box, then choose Add Profile.",
                    "2. Choose Create LLM Instructions, then choose Select All Instructions.",
                    "3. Copy the selected text and paste it into your LLM.",
                    "4. Answer its questions and approve the final plan.",
                    "5. Copy the profile definition from the final code block.",
                    "6. Return to AutoMod AI Profiles, enter a profile name, and paste the definition.",
                    "7. Choose Add Profile.",
                },
            },
            {
                heading = "HOW TO USE THE PROFILE",
                lines = {
                    "1. Open Profiles and select the profile.",
                    "2. Choose Use This Profile.",
                    "3. Review each planned change.",
                    "4. Choose Apply Changes.",
                },
            },
        },
    },
    profiles = {
        id = "profiles",
        tab = "Profiles",
        sections = {
            {
                heading = "WHY KEEP MORE THAN ONE PROFILE",
                lines = {
                    "• Keep separate control setups for solo play, dungeons, or other needs.",
                    "• Change setups without rebuilding your bars, macros, and keys by hand.",
                },
            },
            {
                heading = "HOW TO SELECT AND USE A PROFILE",
                lines = {
                    "1. Select a profile to see its details. This does not change your character.",
                    "2. Find the green check to identify the active profile.",
                    "3. Choose Use This Profile to review and apply its changes.",
                },
            },
            {
                heading = "HOW TO UPDATE OR RENAME A PROFILE",
                lines = {
                    "1. Select the profile, then choose Update Profile.",
                    "2. Keep or change the profile name.",
                    "3. Paste a new definition only when the setup changed.",
                    "4. Choose Save Update.",
                    "5. Choose Use This Profile to apply setup changes.",
                },
            },
            {
                heading = "HOW TO DELETE A PROFILE",
                lines = {
                    "1. Select the profile in the Profiles tab.",
                    "2. Choose Delete Profile.",
                    "3. Confirm the deletion.",
                    "• Your current game controls stay unchanged.",
                },
            },
            {
                heading = "HOW PROFILE STORAGE WORKS",
                lines = {
                    "• Profiles belong to the current character.",
                    "• AutoMod AI Profiles shows profiles that match the character's class and race.",
                },
            },
        },
    },
    instructions = {
        id = "instructions",
        tab = "Instructions",
        sections = {
            {
                heading = "WHY SAVE INSTRUCTIONS",
                lines = {
                    "• Tell the LLM about your keys, devices, and play preferences once.",
                    "• AutoMod AI Profiles adds these details when you copy new LLM instructions.",
                },
            },
            {
                heading = "HOW TO SAVE YOUR PREFERENCES",
                lines = {
                    "1. Open Instructions.",
                    "2. Choose This Character for character-only preferences.",
                    "3. Choose All Characters for preferences used everywhere.",
                    "4. Enter your preferences, then choose Save Instructions.",
                },
            },
            {
                heading = "HOW TO USE THEM WITH AN LLM",
                lines = {
                    "• Saved preferences appear in each set of LLM instructions.",
                    "• Your LLM receives information only when you copy and paste it.",
                    "• Open Add Profile and choose Create LLM Instructions.",
                },
            },
        },
    },
    notes = {
        id = "notes",
        tab = "Notes",
        sections = {
            {
                heading = "WHY USE PROFILE NOTES",
                lines = {
                    "• Keep controls, pull steps, and reminders visible while you play.",
                    "• Note tabs separate information so you can find it quickly.",
                },
            },
            {
                heading = "HOW TO OPEN PROFILE NOTES",
                lines = {
                    "• Left-click the minimap button to open the active profile's notes.",
                    "• Choose a note tab to show another section.",
                    "• Right-click the minimap button to open AutoMod AI Profiles.",
                },
            },
            {
                heading = "HOW TO MOVE OR LOCK NOTES",
                lines = {
                    "1. Choose Unlock when the notes window is locked.",
                    "2. Drag the title bar to move the window.",
                    "3. Choose Lock to prevent accidental movement.",
                },
            },
        },
    },
    export = {
        id = "export",
        tab = "Export",
        sections = {
            {
                heading = "WHY EXPORT YOUR CHARACTER",
                lines = {
                    "• Give an LLM the current character details it needs to answer specific questions.",
                    "• Ask about your location, flight paths, quests, equipment, inventory, bank inventory, abilities, recipes, controls, or next steps.",
                },
            },
            {
                heading = "HOW TO COPY THE CHARACTER SNAPSHOT",
                lines = {
                    "1. Open a flight master's taxi map to save known flight paths.",
                    "2. Open your bank window to save its current inventory.",
                    "3. Open Character Export.",
                    "4. AutoMod AI Profiles reads the character, saved travel and bank data, and known profession recipes.",
                    "5. Choose Select All, then copy the selected text.",
                    "6. Paste the text into your LLM and add your question.",
                },
            },
            {
                heading = "HOW YOUR DATA MOVES",
                lines = {
                    "• AutoMod AI Profiles shows the current character data inside a copyable text box.",
                    "• Copy the export when you decide to share it.",
                    "• Your LLM receives the snapshot only when you copy and paste it.",
                },
            },
        },
    },
    tips = {
        id = "tips",
        tab = "Tips",
        sections = {
            {
                heading = "WHY USE THESE TIPS",
                lines = {
                    "• These shortcuts keep AutoMod AI Profiles useful without covering your game.",
                    "• Small status clues show what AutoMod AI Profiles will use before you make changes.",
                },
            },
            {
                heading = "HOW TO USE THE MINIMAP BUTTON",
                lines = {
                    "• Left-click to open the active profile's notes.",
                    "• Right-click to open AutoMod AI Profiles.",
                    "• Drag the button to move it around the minimap.",
                },
            },
            {
                heading = "HOW TO OPEN AUTOMOD FASTER",
                lines = {
                    "• Enter /automod to open or close the main window.",
                    "• Enter /automod apply to start the active profile review.",
                },
            },
            {
                heading = "HOW TO READ PROFILE STATE",
                lines = {
                    "• The green check marks the active profile.",
                    "• Selecting another profile only shows its details.",
                    "• Choose Use This Profile when you want to review its changes.",
                },
            },
            {
                heading = "HOW TO ORGANIZE INSTRUCTIONS AND NOTES",
                lines = {
                    "• Use This Character for preferences that belong to one character.",
                    "• Use All Characters for preferences that every character shares.",
                    "• Use note tabs for short sections such as controls, pulls, or warnings.",
                    "• Lock the notes window after you place it.",
                },
            },
            {
                heading = "HOW COMBAT AFFECTS CHANGES",
                lines = {
                    "• AutoMod AI Profiles waits until combat ends before it changes protected controls.",
                    "• Finish combat, then AutoMod AI Profiles continues the pending change.",
                },
            },
        },
    },
}

local function colorText(text, color)
    return {
        text = text,
        color = color,
    }
end

local function displayKey(key)
    local value = tostring(key or "")
    local parts = {}
    for token in string.gmatch(value, "[^%-]+") do
        parts[#parts + 1] = token
    end

    local labels = {}
    for _, part in ipairs(parts) do
        if part == "SHIFT" then
            labels[#labels + 1] = "Shift"
        elseif part == "CTRL" then
            labels[#labels + 1] = "Control"
        elseif part == "ALT" then
            labels[#labels + 1] = "Alt"
        else
            labels[#labels + 1] = KEY_LABELS[part] or part
        end
    end
    return table.concat(labels, "+")
end

local function displayBinding(binding)
    return BINDING_LABELS[binding] or displayKey(binding)
end

local function displaySettingValue(value)
    if tostring(value) == "1" then
        return "On"
    elseif tostring(value) == "0" then
        return "Off"
    end
    return tostring(value or "")
end

local function bindingMap(profile)
    local keysBySlot = {}
    for _, binding in ipairs(profile.bindings or {}) do
        local slot = tonumber(binding.slot)
        if slot then
            keysBySlot[slot] = keysBySlot[slot] or {}
            keysBySlot[slot][#keysBySlot[slot] + 1] =
                displayKey(binding.key)
        end
    end
    return keysBySlot
end

function UI.ProfileRowMetadata(profile, activeProfileID)
    local description = tostring(profile.description or "")
    local lowered = string.lower(description)
    local bestFor
    if string.find(lowered, "dungeon", 1, true) then
        bestFor = "5-player dungeons\nand group content"
    elseif string.find(lowered, "solo", 1, true)
        or string.find(lowered, "quest", 1, true)
        or string.find(lowered, "level", 1, true)
    then
        bestFor = "Questing and leveling\nsolo (1–60)"
    elseif string.find(lowered, "battleground", 1, true)
        or string.find(lowered, "pvp", 1, true)
    then
        bestFor = "PvP and battlegrounds"
    else
        bestFor = description ~= ""
                and description
            or "General play"
    end
    return {
        active = profile.id == activeProfileID,
        name = profile.title,
        bestFor = bestFor,
    }
end

function UI.ProfileIconCandidates(profile)
    local candidates = {}
    for _, action in ipairs(profile.actions or {}) do
        if action.kind == "spell" and action.name then
            candidates[#candidates + 1] = action.name
        elseif action.kind == "macro" then
            for _, macro in ipairs(profile.macros or {}) do
                if macro.name == action.name and macro.icon then
                    candidates[#candidates + 1] = macro.icon
                    break
                end
            end
        end
    end
    return candidates
end

function UI.FrameSize(parentWidth, parentHeight)
    return {
        width = math.min(
            1000,
            math.max(820, (tonumber(parentWidth) or 1000) - 48)
        ),
        height = math.min(
            600,
            math.max(540, (tonumber(parentHeight) or 600) - 36)
        ),
    }
end

function UI.MainTabSpecs()
    return {
        { id = "profiles", text = "Profiles", width = 120 },
        { id = "editor", text = "Add Profile", width = 140 },
        { id = "instructions", text = "Instructions", width = 140 },
        { id = "export", text = "Character Export", width = 160 },
        { id = "help", text = "Help", width = 100 },
    }
end

function UI.CharacterExportGuidance()
    return "Here is an export of your whole character. Give it to an LLM to get guidance. Use Create LLM Instructions in Add Profile to help create a profile."
end

function UI.HelpTopicOrder()
    local result = {}
    for index, topicID in ipairs(HELP_TOPIC_ORDER) do
        result[index] = topicID
    end
    return result
end

function UI.HelpTopicDetails(topicID)
    return HELP_TOPICS[topicID] or HELP_TOPICS.start
end

function UI.HelpText(topicID)
    local topic = UI.HelpTopicDetails(topicID)
    local lines = {}
    for sectionIndex, section in ipairs(topic.sections) do
        if sectionIndex > 1 then
            lines[#lines + 1] = ""
        end
        lines[#lines + 1] = "|cffffd100" .. section.heading .. "|r"
        for _, line in ipairs(section.lines) do
            lines[#lines + 1] = line
        end
    end
    return table.concat(lines, "\n")
end

function UI.SectionHeading(section, label)
    return string.upper(tostring(section or ""))
        .. ": "
        .. string.upper(tostring(label or ""))
end

function UI.ProfileGuidance(location)
    if location == "empty" then
        return "No profiles yet. Choose Add Profile, copy the instructions, paste them into your LLM, then paste the finished profile into AutoMod AI Profiles."
    end
    return "Copy the instructions, paste them into your LLM, then paste the finished profile into AutoMod AI Profiles."
end

function UI.ProfileActionSpecs()
    return {
        use = { text = "Use This Profile", width = 250 },
        update = { text = "Update Profile", width = 190 },
        delete = { text = "Delete Profile", width = 190 },
    }
end

function UI.ProfileDeleteAvailability(profile, recovery)
    if type(profile) ~= "table" then
        return {
            enabled = false,
            reason = "Select a profile first.",
        }
    end
    if recovery then
        return {
            enabled = false,
            reason = "Repair the previous setup before you delete a profile.",
        }
    end
    return {
        enabled = true,
        reason = "",
    }
end

function UI.RegisterProfileDialogs()
    if type(StaticPopupDialogs) ~= "table" then
        return false
    end

    StaticPopupDialogs.AUTOMOD_DELETE_PROFILE = {
        text = "Delete \"%s\"?\n\nThis removes the profile from this character. Your current game controls stay unchanged.",
        button1 = "Delete Profile",
        button2 = "Cancel",
        OnAccept = function()
            AutoMod.UI:ConfirmDeleteProfile()
        end,
        OnCancel = function()
            AutoMod.UI.pendingProfileDeletionID = nil
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    return true
end

function UI.ProfileViewLayout(profileCount, viewHeight)
    local showGuidance = (tonumber(profileCount) or 0) == 0
    local shift = showGuidance and 0 or 40
    return {
        showGuidance = showGuidance,
        headerTop = 48 - shift,
        listTop = 64 - shift,
        detailsTop = 202 - shift,
        detailHeight = math.max(
            230,
            (tonumber(viewHeight) or 0) - 252 + shift
        ),
    }
end

function UI.ProfileRowLayout(index)
    index = math.max(1, math.floor(tonumber(index) or 1))
    return {
        top = 4 + ((index - 1) * 38),
        height = 36,
    }
end

function UI.ProfileListContentHeight(count, viewportHeight)
    count = math.max(0, math.floor(tonumber(count) or 0))
    viewportHeight = math.max(1, tonumber(viewportHeight) or 1)
    if count == 0 then
        return viewportHeight
    end
    local last = UI.ProfileRowLayout(count)
    return math.max(viewportHeight, last.top + last.height)
end

function UI.ScrollingEditHeight(viewHeight, textHeight)
    return math.max(viewHeight, (textHeight or 0) + 20)
end

function UI.InputTemplate(multiline)
    if multiline then
        return nil
    end
    return "InputBoxTemplate"
end

function UI.InstructionScopeDetails(scope)
    return INSTRUCTION_SCOPES[scope] or INSTRUCTION_SCOPES.character
end

function UI.InstructionText(database, globalDatabase, scope)
    local source = scope == "global" and globalDatabase or database
    if type(source) ~= "table" then
        return ""
    end
    return tostring(source.llmInstructions or "")
end

function UI.StoreInstructionText(
    database,
    globalDatabase,
    scope,
    text
)
    local target = scope == "global" and globalDatabase or database
    target.llmInstructions = text
end

function UI.ConfigureTabStates(
    tabs,
    activeView,
    setTab
)
    local tab = tabs[activeView]
    if not tab then
        return
    end
    setTab = setTab or PanelTemplates_SetTab
    setTab(tab:GetParent(), tab:GetID())
end

function UI.ConfigureInstructionTabStates(
    tabs,
    activeScope,
    setTab
)
    UI.ConfigureTabStates(tabs, activeScope, setTab)
    for scope, tab in pairs(tabs or {}) do
        local selected = scope == activeScope
        if tab.selectedMark then
            if selected then
                tab.selectedMark:Show()
            else
                tab.selectedMark:Hide()
            end
        end
        if tab.selectedFill then
            if selected then
                tab.selectedFill:Show()
            else
                tab.selectedFill:Hide()
            end
        end
        if tab.selectedIcon then
            if selected then
                tab.selectedIcon:Show()
            else
                tab.selectedIcon:Hide()
            end
        end
        if tab.scopeText and tab.SetText then
            tab:SetText(tab.scopeText)
        end
        local fontString = tab.GetFontString and tab:GetFontString()
        if fontString then
            local color = selected and COLORS.gold or COLORS.muted
            fontString:SetTextColor(color[1], color[2], color[3])
        end
    end
end

local function resolveProfileIcon(profile)
    local description = string.lower(tostring(profile.description or ""))
    if string.find(description, "dungeon", 1, true) then
        return "Interface\\Icons\\INV_Sword_27"
    end
    for _, candidate in ipairs(UI.ProfileIconCandidates(profile)) do
        if type(candidate) == "number" then
            return candidate
        end
        if type(candidate) == "string" then
            if string.find(candidate, "Interface\\", 1, true) == 1 then
                return candidate
            end
            if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
                local texture = C_Spell.GetSpellTexture(candidate)
                if texture then
                    return texture
                end
            end
            if type(GetSpellTexture) == "function" then
                local texture = GetSpellTexture(candidate)
                if texture then
                    return texture
                end
            end
        end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

function UI.ProfileDetails(profile)
    local keysBySlot = bindingMap(profile)
    local controls = {}
    for _, action in ipairs(profile.actions or {}) do
        local label = action.label or action.name or "Action"
        local keys = keysBySlot[tonumber(action.slot)] or {}
        if #keys > 0 then
            controls[#controls + 1] = table.concat(keys, ", ")
                .. ": "
                .. label
        else
            controls[#controls + 1] = "Action slot "
                .. tostring(action.slot or "?")
                .. ": "
                .. label
        end
    end

    local notes = {}
    if #(profile.noteTabs or {}) > 0 then
        for _, tab in ipairs(profile.noteTabs) do
            if tab.format == "structured" then
                for _, noteRow in ipairs(tab.rows or {}) do
                    local text = tostring(noteRow.input or "")
                        .. ": "
                        .. tostring(noteRow.action or "")
                    if tostring(noteRow.when or "") ~= "" then
                        text = text .. ". " .. tostring(noteRow.when)
                    end
                    notes[#notes + 1] = text
                end
            else
                for _, text in ipairs(tab.text or {}) do
                    notes[#notes + 1] = tostring(text)
                end
            end
        end
    else
        for _, note in ipairs(profile.usageNotes or {}) do
            notes[#notes + 1] = tostring(note)
        end
    end

    return {
        purpose = profile.description ~= ""
                and profile.description
            or "This profile does not include a purpose.",
        controls = controls,
        notes = notes,
    }
end

function UI.DescribeChange(category, change)
    if category == "macros"
        and change.after
        and type(change.after.body) == "string"
    then
        return tostring(change.description or "Update macro")
            .. ":\n"
            .. change.after.body
    elseif category == "bindings" then
        local text = displayKey(change.key)
            .. " → "
            .. (change.actionName or "Action slot " .. change.slot)
        if change.before and change.before ~= "" then
            text = text
                .. " (replaces "
                .. displayBinding(change.before)
                .. ")"
        end
        return text
    elseif category == "cvars" then
        return (CVAR_LABELS[change.name] or "Game setting")
            .. ": "
            .. displaySettingValue(change.after)
    end
    return tostring(change.description or "Change setup")
end

function UI.PlanPreview(profile, plan)
    local lines = {
        profile.title,
        "Review these changes before AutoMod AI Profiles applies them.",
        "",
    }
    if #(plan.errors or {}) > 0 then
        lines[#lines + 1] = "AutoMod AI Profiles found a problem:"
        for _, message in ipairs(plan.errors) do
            lines[#lines + 1] = "• " .. tostring(message)
        end
        return table.concat(lines, "\n")
    end
    if plan.totalChanges == 0 then
        lines[#lines + 1] = "Your current setup already matches this profile."
        return table.concat(lines, "\n")
    end

    for _, category in ipairs({ "macros", "actions", "bindings", "cvars" }) do
        local changes = plan[category] or {}
        if #changes > 0 then
            lines[#lines + 1] = CATEGORY_LABELS[category]
            for _, change in ipairs(changes) do
                lines[#lines + 1] = "• "
                    .. UI.DescribeChange(category, change)
            end
            lines[#lines + 1] = ""
        end
    end
    return table.concat(lines, "\n")
end

function UI.RegisterStateEvents(frame)
    for _, event in ipairs({
        "UPDATE_MACROS",
        "ACTIONBAR_SLOT_CHANGED",
        "UPDATE_BINDINGS",
        "SPELLS_CHANGED",
        "CVAR_UPDATE",
    }) do
        frame:RegisterEvent(event)
    end
end

local function setFontColor(fontString, color)
    fontString:SetTextColor(color[1], color[2], color[3])
end

local function setFontSize(fontString, size)
    if not fontString then
        return
    end
    local path, _, flags = fontString:GetFont()
    if path then
        fontString:SetFont(path, size, flags)
    end
end

local function createLabel(parent, text, fontObject)
    local label = parent:CreateFontString(nil, "ARTWORK", fontObject or "GameFontNormal")
    label:SetText(text or "")
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    return label
end

local function createButton(parent, text, width, height)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height or 24)
    button:SetText(text)
    return button
end

local function createInput(parent, width, height, multiline)
    local input = CreateFrame(
        "EditBox",
        nil,
        parent,
        UI.InputTemplate(multiline)
    )
    input:SetSize(width, height or 26)
    input:SetAutoFocus(false)
    input:SetFontObject("ChatFontNormal")
    input:SetTextInsets(8, 8, 4, 4)
    if multiline then
        input:SetMultiLine(true)
        input:SetJustifyV("TOP")
    end
    input:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return input
end

local function createScrollingEdit(parent, width, height)
    local scroll = CreateFrame(
        "ScrollFrame",
        nil,
        parent,
        "UIPanelScrollFrameTemplate"
    )
    scroll:SetSize(width, height)
    local input = createInput(scroll, width - 30, height, true)
    input:SetMaxLetters(65535)
    scroll:SetScrollChild(input)
    local measure = scroll:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
    measure:SetWidth(width - 46)
    measure:SetNonSpaceWrap(true)
    measure:SetAlpha(0)
    input:SetScript("OnTextChanged", function(self)
        measure:SetText(self:GetText() or "")
        self:SetHeight(UI.ScrollingEditHeight(
            height,
            measure:GetStringHeight()
        ))
    end)
    return scroll, input
end

local function createScrollingText(parent, width, height)
    local scroll = CreateFrame(
        "ScrollFrame",
        nil,
        parent,
        "UIPanelScrollFrameTemplate"
    )
    scroll:SetSize(width, height)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width - 30, height)
    scroll:SetScrollChild(content)
    local text = createLabel(content, "", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 4, -4)
    text:SetWidth(width - 38)
    text:SetNonSpaceWrap(true)
    return scroll, content, text
end

local function createPanel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)
    panel:Hide()
    return panel
end

local function createStyledSubTab(
    parent,
    name,
    index,
    label
)
    local tab = CreateFrame(
        "Button",
        name,
        parent,
        "CharacterFrameTabButtonTemplate"
    )
    tab:SetID(index)
    tab.scopeText = label
    tab:SetText(label)
    tab:SetFrameLevel(parent:GetFrameLevel() + 20)
    tab.selectedFill = tab:CreateTexture(nil, "ARTWORK")
    tab.selectedFill:SetPoint("TOPLEFT", tab, "TOPLEFT", 12, -6)
    tab.selectedFill:SetPoint(
        "BOTTOMRIGHT",
        tab,
        "BOTTOMRIGHT",
        -12,
        6
    )
    tab.selectedFill:SetColorTexture(
        COLORS.gold[1],
        COLORS.gold[2],
        COLORS.gold[3],
        0.22
    )
    tab.selectedFill:Hide()
    tab.selectedIcon = tab:CreateTexture(nil, "OVERLAY")
    tab.selectedIcon:SetSize(14, 14)
    tab.selectedIcon:SetPoint("LEFT", tab, "LEFT", 8, -1)
    tab.selectedIcon:SetTexture(
        "Interface\\Buttons\\UI-CheckBox-Check"
    )
    tab.selectedIcon:Hide()
    tab.selectedMark = tab:CreateTexture(nil, "OVERLAY")
    tab.selectedMark:SetHeight(3)
    tab.selectedMark:SetPoint(
        "BOTTOMLEFT",
        tab,
        "BOTTOMLEFT",
        14,
        5
    )
    tab.selectedMark:SetPoint(
        "BOTTOMRIGHT",
        tab,
        "BOTTOMRIGHT",
        -14,
        5
    )
    tab.selectedMark:SetColorTexture(
        COLORS.gold[1],
        COLORS.gold[2],
        COLORS.gold[3],
        0.95
    )
    tab.selectedMark:Hide()
    return tab
end

local function setButtonEnabled(button, enabled)
    if enabled then
        button:Enable()
        button:SetAlpha(1)
    else
        button:Disable()
        button:SetAlpha(0.45)
    end
end

function UI:CreateTabs()
    self.tabs = {}
    local labels = UI.MainTabSpecs()
    local previous
    for index, spec in ipairs(labels) do
        local tabID = spec.id
        local button = CreateFrame(
            "Button",
            "AutoModFrameTab" .. index,
            self.frame,
            "CharacterFrameTabButtonTemplate"
        )
        button:SetID(index)
        button:SetText(spec.text)
        button:SetFrameLevel(self.frame:GetFrameLevel() + 20)
        if index == 1 then
            button:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 20, -29)
        else
            button:SetPoint("LEFT", previous, "RIGHT", -16, 0)
        end
        if type(PanelTemplates_TabResize) == "function" then
            PanelTemplates_TabResize(button, 0, nil, 70, spec.width)
        else
            button:SetWidth(spec.width)
        end
        button:SetScript("OnClick", function()
            if tabID == "editor" then
                self:BeginAdd()
            else
                self:SetView(tabID)
            end
        end)
        self.tabs[tabID] = button
        previous = button
    end
    if type(PanelTemplates_SetNumTabs) == "function" then
        PanelTemplates_SetNumTabs(self.frame, #labels)
    else
        self.frame.numTabs = #labels
    end
end

function UI:CreateProfilesView()
    local panel = createPanel(self.content)
    self.views.profiles = panel
    local viewWidth = self.contentWidth
    local viewHeight = self.contentHeight
    local listWidth = viewWidth - 16
    local detailHeight = math.max(230, viewHeight - 252)
    local innerWidth = listWidth - 36
    local columnGap = 32
    local columnWidth = math.floor((innerWidth - columnGap) / 2)
    local rightColumnX = 18 + columnWidth + columnGap
    self.profileViewHeight = viewHeight
    self.profileListWidth = listWidth

    local helper = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
    helper:SetPoint("TOPLEFT", 8, -6)
    helper:SetSize(listWidth, 36)
    local helperIcon = helper:CreateTexture(nil, "ARTWORK")
    helperIcon:SetSize(24, 24)
    helperIcon:SetPoint("LEFT", 12, 0)
    helperIcon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    local helperText = createLabel(
        helper,
        UI.ProfileGuidance("empty"),
        "GameFontHighlight"
    )
    helperText:SetPoint("LEFT", helperIcon, "RIGHT", 10, 0)
    helperText:SetWidth(listWidth - 66)
    setFontSize(helperText, 13)
    self.profileHelp = helper

    local leftHeader = createLabel(panel, "PROFILE", "GameFontNormalSmall")
    leftHeader:SetPoint("TOPLEFT", 66, -48)
    setFontColor(leftHeader, COLORS.gold)
    setFontSize(leftHeader, 12)
    self.profileNameHeader = leftHeader
    local bestHeader = createLabel(panel, "BEST FOR", "GameFontNormalSmall")
    bestHeader:SetPoint(
        "TOPLEFT",
        16 + math.floor((listWidth - 24) * 0.59),
        -48
    )
    setFontColor(bestHeader, COLORS.gold)
    setFontSize(bestHeader, 12)
    self.profileBestHeader = bestHeader

    local list = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
    list:SetPoint("TOPLEFT", 8, -64)
    list:SetSize(listWidth, 130)
    self.profileListFrame = list
    local listScroll = CreateFrame(
        "ScrollFrame",
        nil,
        list,
        "UIPanelScrollFrameTemplate"
    )
    listScroll:SetPoint("TOPLEFT", 7, -6)
    listScroll:SetPoint("BOTTOMRIGHT", -25, 6)
    self.profileListScroll = listScroll
    local listContent = CreateFrame("Frame", nil, listScroll)
    listContent:SetSize(listWidth - 44, 118)
    listScroll:SetScrollChild(listContent)
    self.profileList = listContent
    self.profileListViewportHeight = 118

    local details = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
    details:SetPoint("TOPLEFT", 8, -202)
    details:SetSize(listWidth, detailHeight)
    self.profileDetails = details

    self.detailIcon = details:CreateTexture(nil, "ARTWORK")
    self.detailIcon:SetSize(44, 44)
    self.detailIcon:SetPoint("TOPLEFT", 18, -10)
    self.detailIconBorder = details:CreateTexture(nil, "OVERLAY")
    self.detailIconBorder:SetSize(56, 56)
    self.detailIconBorder:SetPoint("CENTER", self.detailIcon, "CENTER", 0, 0)
    self.detailIconBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    self.detailTitle = createLabel(details, "", "GameFontNormalLarge")
    self.detailTitle:SetPoint("LEFT", self.detailIcon, "RIGHT", 14, 0)
    self.detailTitle:SetWidth(listWidth - 120)
    setFontColor(self.detailTitle, COLORS.gold)
    setFontSize(self.detailTitle, 18)

    self.purposeHeading = createLabel(details, "WHAT THIS PROFILE DOES", "GameFontNormalLarge")
    self.purposeHeading:SetPoint("TOPLEFT", 18, -60)
    setFontColor(self.purposeHeading, COLORS.gold)
    setFontSize(self.purposeHeading, 14)
    self.purposeText = createLabel(details, "", "GameFontHighlightLarge")
    self.purposeText:SetPoint("TOPLEFT", 18, -80)
    self.purposeText:SetWidth(listWidth - 36)
    self.purposeText:SetHeight(34)
    self.purposeText:SetNonSpaceWrap(true)
    setFontSize(self.purposeText, 14)

    self.controlsHeading = createLabel(details, "MAIN CONTROLS", "GameFontNormalLarge")
    self.controlsHeading:SetPoint("TOPLEFT", 18, -132)
    setFontColor(self.controlsHeading, COLORS.gold)
    setFontSize(self.controlsHeading, 14)
    self.controlsText = createLabel(details, "", "GameFontHighlightLarge")
    self.controlsText:SetPoint("TOPLEFT", 18, -153)
    self.controlsText:SetWidth(columnWidth)
    self.controlsText:SetHeight(80)
    self.controlsText:SetNonSpaceWrap(true)
    setFontSize(self.controlsText, 13)

    self.notesHeading = createLabel(details, "HOW TO USE IT", "GameFontNormalLarge")
    self.notesHeading:SetPoint("TOPLEFT", rightColumnX, -132)
    setFontColor(self.notesHeading, COLORS.gold)
    setFontSize(self.notesHeading, 14)
    self.notesText = createLabel(details, "", "GameFontHighlightLarge")
    self.notesText:SetPoint("TOPLEFT", rightColumnX, -153)
    self.notesText:SetWidth(columnWidth)
    self.notesText:SetHeight(80)
    self.notesText:SetNonSpaceWrap(true)
    setFontSize(self.notesText, 13)

    local purposeDivider = details:CreateTexture(nil, "ARTWORK")
    purposeDivider:SetColorTexture(
        COLORS.gold[1],
        COLORS.gold[2],
        COLORS.gold[3],
        0.22
    )
    purposeDivider:SetPoint("TOPLEFT", 18, -120)
    purposeDivider:SetSize(listWidth - 36, 1)
    local columnDivider = details:CreateTexture(nil, "ARTWORK")
    columnDivider:SetColorTexture(
        COLORS.gold[1],
        COLORS.gold[2],
        COLORS.gold[3],
        0.22
    )
    columnDivider:SetPoint("TOPLEFT", rightColumnX - 16, -132)
    columnDivider:SetSize(1, 100)

    local actionSpecs = UI.ProfileActionSpecs()
    self.useButton = createButton(
        panel,
        actionSpecs.use.text,
        actionSpecs.use.width,
        34
    )
    self.useButton:SetPoint("BOTTOMLEFT", 8, 6)
    self.useButton:SetScript("OnClick", function()
        if AutoMod.Recovery.Get(self.database) then
            self:RepairSetup()
        else
            self:UseSelected()
        end
    end)
    setFontSize(self.useButton:GetFontString(), 14)
    self.updateButton = createButton(
        panel,
        actionSpecs.update.text,
        actionSpecs.update.width,
        34
    )
    self.updateButton:SetPoint("LEFT", self.useButton, "RIGHT", 10, 0)
    self.updateButton:SetScript("OnClick", function()
        self:BeginUpdate()
    end)
    setFontSize(self.updateButton:GetFontString(), 14)
    self.deleteButton = createButton(
        panel,
        actionSpecs.delete.text,
        actionSpecs.delete.width,
        34
    )
    self.deleteButton:SetPoint("LEFT", self.updateButton, "RIGHT", 10, 0)
    self.deleteButton:SetScript("OnClick", function()
        self:RequestDeleteProfile()
    end)
    setFontSize(self.deleteButton:GetFontString(), 14)
end

function UI:CreateEditorView()
    local panel = createPanel(self.content)
    self.views.editor = panel

    self.editorHeading = createLabel(panel, "ADD PROFILE", "GameFontNormalLarge")
    self.editorHeading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(self.editorHeading, COLORS.gold)
    self.editorHelp = createLabel(
        panel,
        UI.ProfileGuidance("add"),
        "GameFontHighlight"
    )
    self.editorHelp:SetPoint("TOPLEFT", 18, -44)
    self.editorHelp:SetWidth(self.contentWidth - 260)

    self.promptButton = createButton(panel, "Create LLM Instructions", 190, 26)
    self.promptButton:SetPoint("TOPRIGHT", -18, -44)
    self.promptButton:SetScript("OnClick", function()
        self:ShowLLMPrompt()
    end)

    local nameLabel = createLabel(panel, "PROFILE NAME", "GameFontNormal")
    nameLabel:SetPoint("TOPLEFT", 18, -108)
    setFontColor(nameLabel, COLORS.gold)
    self.editorName = createInput(panel, self.contentWidth - 36, 26, false)
    self.editorName:SetPoint("TOPLEFT", 18, -130)

    local textLabel = createLabel(panel, "PROFILE DEFINITION", "GameFontNormal")
    textLabel:SetPoint("TOPLEFT", 18, -170)
    setFontColor(textLabel, COLORS.gold)
    self.editorScroll, self.editorText = createScrollingEdit(
        panel,
        self.contentWidth - 42,
        self.contentHeight - 250
    )
    self.editorScroll:SetPoint("TOPLEFT", 18, -192)

    self.editorSave = createButton(panel, "Add Profile", 180, 28)
    self.editorSave:SetPoint("BOTTOMRIGHT", -204, 14)
    self.editorSave:SetScript("OnClick", function()
        self:SaveEditor()
    end)
    self.editorCancel = createButton(panel, "Cancel", 180, 28)
    self.editorCancel:SetPoint("LEFT", self.editorSave, "RIGHT", 10, 0)
    self.editorCancel:SetScript("OnClick", function()
        self:SetView("profiles")
    end)
end

function UI:CreateInstructionsView()
    local panel = createPanel(self.content)
    self.views.instructions = panel

    local heading = createLabel(panel, "INSTRUCTIONS", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(heading, COLORS.gold)
    self.instructionsHeading = heading

    self.instructionTabs = {}
    local previous
    for index, scope in ipairs({ "character", "global" }) do
        local scopeID = scope
        local details = UI.InstructionScopeDetails(scopeID)
        local tab = createStyledSubTab(
            panel,
            "AutoModInstructionTab" .. index,
            index,
            details.tab
        )
        if index == 1 then
            tab:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -38)
        else
            tab:SetPoint("LEFT", previous, "RIGHT", -16, 0)
        end
        if type(PanelTemplates_TabResize) == "function" then
            PanelTemplates_TabResize(tab, 0, nil, 90, 150)
        else
            tab:SetWidth(150)
        end
        tab:SetScript("OnClick", function()
            self:SetInstructionScope(scopeID)
        end)
        self.instructionTabs[scopeID] = tab
        previous = tab
    end
    if type(PanelTemplates_SetNumTabs) == "function" then
        PanelTemplates_SetNumTabs(panel, 2)
    else
        panel.numTabs = 2
    end

    self.instructionsHelp = createLabel(
        panel,
        "",
        "GameFontHighlight"
    )
    self.instructionsHelp:SetPoint("TOPLEFT", 18, -76)
    self.instructionsHelp:SetWidth(self.contentWidth - 36)
    self.instructionsHelp:SetNonSpaceWrap(true)

    self.instructionsExample = createLabel(
        panel,
        "",
        "GameFontHighlightSmall"
    )
    self.instructionsExample:SetPoint("TOPLEFT", 18, -106)
    self.instructionsExample:SetWidth(self.contentWidth - 36)
    setFontColor(self.instructionsExample, COLORS.muted)

    self.instructionsScroll, self.instructionsText = createScrollingEdit(
        panel,
        self.contentWidth - 42,
        self.contentHeight - 194
    )
    self.instructionsScroll:SetPoint("TOPLEFT", 18, -138)
    self.instructionsText:SetMaxLetters(
        AutoMod.LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH
    )

    self.instructionsSave = createButton(panel, "Save Instructions", 190, 28)
    self.instructionsSave:SetPoint("BOTTOMRIGHT", -18, 14)
    self.instructionsSave:SetScript("OnClick", function()
        self:SaveInstructions()
    end)
end

function UI:CreateCharacterExportView()
    local panel = createPanel(self.content)
    self.views.export = panel

    local heading = createLabel(
        panel,
        "CHARACTER EXPORT",
        "GameFontNormalLarge"
    )
    heading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(heading, COLORS.gold)

    local help = createLabel(
        panel,
        UI.CharacterExportGuidance(),
        "GameFontHighlight"
    )
    help:SetPoint("TOPLEFT", 18, -44)
    help:SetWidth(self.contentWidth - 36)

    self.characterExportScroll, self.characterExportText =
        createScrollingEdit(
            panel,
            self.contentWidth - 42,
            self.contentHeight - 134
        )
    self.characterExportScroll:SetPoint("TOPLEFT", 18, -78)
    self.characterExportText:SetMaxLetters(
        AutoMod.CharacterExport.MAX_TEXT_LENGTH
    )

    self.selectCharacterExportButton = createButton(
        panel,
        "Select All",
        190,
        28
    )
    self.selectCharacterExportButton:SetPoint(
        "BOTTOMRIGHT",
        -18,
        14
    )
    self.selectCharacterExportButton:SetScript("OnClick", function()
        self.characterExportText:SetFocus()
        self.characterExportText:HighlightText()
    end)
end

function UI:CreateHelpView()
    local panel = createPanel(self.content)
    self.views.help = panel

    local heading = createLabel(panel, "HELP", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(heading, COLORS.gold)
    self.helpHeading = heading

    self.helpTabs = {}
    local previous
    local widths = {
        start = 86,
        profiles = 105,
        instructions = 125,
        notes = 90,
        export = 90,
        tips = 80,
    }
    for index, topicID in ipairs(UI.HelpTopicOrder()) do
        local selectedTopicID = topicID
        local details = UI.HelpTopicDetails(selectedTopicID)
        local tab = createStyledSubTab(
            panel,
            "AutoModHelpTab" .. index,
            index,
            details.tab
        )
        if index == 1 then
            tab:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -38)
        else
            tab:SetPoint("LEFT", previous, "RIGHT", -16, 0)
        end
        if type(PanelTemplates_TabResize) == "function" then
            PanelTemplates_TabResize(
                tab,
                0,
                nil,
                70,
                widths[selectedTopicID]
            )
        else
            tab:SetWidth(widths[selectedTopicID])
        end
        tab:SetScript("OnClick", function()
            self:SetHelpTopic(selectedTopicID)
        end)
        self.helpTabs[selectedTopicID] = tab
        previous = tab
    end
    if type(PanelTemplates_SetNumTabs) == "function" then
        PanelTemplates_SetNumTabs(panel, #HELP_TOPIC_ORDER)
    else
        panel.numTabs = #HELP_TOPIC_ORDER
    end

    local inset = CreateFrame(
        "Frame",
        nil,
        panel,
        "InsetFrameTemplate"
    )
    inset:SetPoint("TOPLEFT", 8, -72)
    inset:SetPoint("BOTTOMRIGHT", -8, 8)
    self.helpInset = inset

    self.helpViewportHeight = self.contentHeight - 104
    self.helpScroll, self.helpContent, self.helpText =
        createScrollingText(
            inset,
            self.contentWidth - 42,
            self.helpViewportHeight
        )
    self.helpScroll:SetPoint("TOPLEFT", 12, -10)
    setFontSize(self.helpText, 13)
end

function UI:CreatePromptView()
    local panel = createPanel(self.content)
    self.views.prompt = panel
    local heading = createLabel(panel, "LLM INSTRUCTIONS", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(heading, COLORS.gold)
    local help = createLabel(
        panel,
        "Select all text, copy it, and paste it into your LLM. Return here with the definition it creates.",
        "GameFontHighlight"
    )
    help:SetPoint("TOPLEFT", 18, -44)
    help:SetWidth(self.contentWidth - 36)

    self.promptScroll, self.promptText = createScrollingEdit(
        panel,
        self.contentWidth - 42,
        self.contentHeight - 134
    )
    self.promptScroll:SetPoint("TOPLEFT", 18, -78)

    self.selectPromptButton = createButton(panel, "Select All Instructions", 200, 28)
    self.selectPromptButton:SetPoint("BOTTOMRIGHT", -214, 14)
    self.selectPromptButton:SetScript("OnClick", function()
        self.promptText:SetFocus()
        self.promptText:HighlightText()
    end)
    self.promptBackButton = createButton(panel, "Back", 190, 28)
    self.promptBackButton:SetPoint("LEFT", self.selectPromptButton, "RIGHT", 10, 0)
    self.promptBackButton:SetScript("OnClick", function()
        self:SetView("editor")
    end)
end

function UI:CreatePreviewView()
    local panel = createPanel(self.content)
    self.views.preview = panel
    local heading = createLabel(panel, "REVIEW CHANGES", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(heading, COLORS.gold)
    self.previewScroll, self.previewContent, self.previewText =
        createScrollingText(
            panel,
            self.contentWidth - 42,
            self.contentHeight - 124
        )
    self.previewScroll:SetPoint("TOPLEFT", 18, -50)

    self.applyButton = createButton(panel, "Apply Changes", 190, 28)
    self.applyButton:SetPoint("BOTTOMRIGHT", -204, 14)
    self.applyButton:SetScript("OnClick", function()
        self:ApplyPreview()
    end)
    self.previewCancel = createButton(panel, "Cancel", 180, 28)
    self.previewCancel:SetPoint("LEFT", self.applyButton, "RIGHT", 10, 0)
    self.previewCancel:SetScript("OnClick", function()
        self:SetView("profiles")
    end)
end

function UI:CreateVariablesView()
    local panel = createPanel(self.content)
    self.views.variables = panel
    local heading = createLabel(panel, "PROFILE DETAILS", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(heading, COLORS.gold)
    local help = createLabel(
        panel,
        "Enter the player names this profile needs. AutoMod AI Profiles uses these names in its macros.",
        "GameFontHighlight"
    )
    help:SetPoint("TOPLEFT", 18, -46)
    help:SetWidth(self.contentWidth - 36)

    for index = 1, 8 do
        local label = createLabel(panel, "", "GameFontNormal")
        label:SetPoint("TOPLEFT", 18, -76 - ((index - 1) * 42))
        label:SetWidth(280)
        local input = createInput(panel, self.contentWidth - 330, 26, false)
        input:SetPoint("TOPLEFT", 312, -70 - ((index - 1) * 42))
        label:Hide()
        input:Hide()
        self.variableRows[index] = {
            label = label,
            input = input,
        }
    end

    self.variablesContinue = createButton(panel, "Review Changes", 190, 28)
    self.variablesContinue:SetPoint("BOTTOMRIGHT", -204, 14)
    self.variablesContinue:SetScript("OnClick", function()
        self:ConfirmVariables()
    end)
    self.variablesCancel = createButton(panel, "Cancel", 180, 28)
    self.variablesCancel:SetPoint("LEFT", self.variablesContinue, "RIGHT", 10, 0)
    self.variablesCancel:SetScript("OnClick", function()
        self:SetView("profiles")
    end)
end

function UI:Initialize(database, globalDatabase)
    self.database = database
    self.globalDatabase = globalDatabase or {
        schemaVersion = 1,
        llmInstructions = "",
    }
    AutoMod.Recovery.Initialize(database)
    UI.RegisterProfileDialogs()

    local frame = CreateFrame(
        "Frame",
        "AutoModFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.frame = frame
    local size = UI.FrameSize(UIParent:GetWidth(), UIParent:GetHeight())
    local frameWidth = size.width
    local frameHeight = size.height
    self.frameWidth = frameWidth
    self.frameHeight = frameHeight
    self.contentWidth = frameWidth - 24
    self.contentHeight = frameHeight - 104
    self.instructionScope = "character"
    self.instructionDrafts = {}
    self.helpTopic = "start"
    frame:SetSize(frameWidth, frameHeight)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("AutoMod AI Profiles")
        frame.TitleText:SetFontObject(GameFontNormalLarge)
        setFontSize(frame.TitleText, 16)
        frame.TitleText:SetTextColor(
            COLORS.gold[1],
            COLORS.gold[2],
            COLORS.gold[3]
        )
    end

    self.content = CreateFrame("Frame", nil, frame)
    self.content:SetPoint("TOPLEFT", 12, -70)
    self.content:SetPoint("BOTTOMRIGHT", -12, 34)
    self.views = {}

    self:CreateTabs()
    self:CreateProfilesView()
    self:CreateEditorView()
    self:CreateInstructionsView()
    self:CreateCharacterExportView()
    self:CreateHelpView()
    self:CreatePromptView()
    self:CreatePreviewView()
    self:CreateVariablesView()

    self.status = createLabel(frame, "", "GameFontHighlightSmall")
    self.status:SetPoint("BOTTOMLEFT", 20, 12)
    self.status:SetWidth(580)
    self.status:SetNonSpaceWrap(true)

    UI.RegisterStateEvents(frame)
    frame:SetScript("OnEvent", function()
        if frame:IsShown() and self.view == "profiles" then
            self:RefreshProfiles()
        end
    end)

    UISpecialFrames = UISpecialFrames or {}
    table.insert(UISpecialFrames, "AutoModFrame")
    self:SetView("profiles")
end

function UI:SetStatus(text, color)
    self.status:SetText(text or "")
    setFontColor(self.status, color or COLORS.normal)
end

function UI:SetInstructionScope(scope, skipCapture)
    local details = UI.InstructionScopeDetails(scope)
    if self.instructionsHeading then
        self.instructionsHeading:SetText(UI.SectionHeading(
            "Instructions",
            details.tab
        ))
    end
    if not skipCapture
        and self.instructionScope
        and self.instructionsText
    then
        self.instructionDrafts[self.instructionScope] =
            self.instructionsText:GetText()
    end

    self.instructionScope = details.id
    self.instructionsHelp:SetText(details.help)
    self.instructionsExample:SetText(details.example)
    local text = self.instructionDrafts[details.id]
    if text == nil then
        text = UI.InstructionText(
            self.database,
            self.globalDatabase,
            details.id
        )
    end
    self.instructionsText:SetText(text)
    UI.ConfigureInstructionTabStates(
        self.instructionTabs,
        details.id
    )
    self:SetStatus("", COLORS.normal)
end

function UI:SetHelpTopic(topicID)
    local details = UI.HelpTopicDetails(topicID)
    self.helpTopic = details.id
    self.helpHeading:SetText(UI.SectionHeading(
        "Help",
        details.tab
    ))
    self.helpText:SetText(UI.HelpText(details.id))
    self.helpContent:SetHeight(math.max(
        self.helpViewportHeight,
        self.helpText:GetStringHeight() + 16
    ))
    self.helpScroll:SetVerticalScroll(0)
    self.helpScroll:UpdateScrollChildRect()
    UI.ConfigureInstructionTabStates(
        self.helpTabs,
        details.id
    )
    self:SetStatus("", COLORS.normal)
end

function UI:SetView(view)
    self.view = view
    for id, panel in pairs(self.views) do
        if id == view then
            panel:Show()
        else
            panel:Hide()
        end
    end
    UI.ConfigureTabStates(self.tabs, view)

    if view == "profiles" then
        self:RefreshProfiles()
    elseif view == "instructions" then
        self:SetInstructionScope(
            self.instructionScope or "character",
            true
        )
    elseif view == "export" then
        self:RefreshCharacterExport()
    elseif view == "help" then
        self:SetHelpTopic(self.helpTopic or "start")
    elseif view == "editor" then
        self:SetStatus(
            "The profile name stays in AutoMod AI Profiles. Paste only the definition text below.",
            COLORS.normal
        )
    end
end

function UI:AcquireProfileRow(index)
    local row = self.rows[index]
    if row then
        return row
    end

    row = CreateFrame("Button", nil, self.profileList)
    local rowWidth = self.profileList:GetWidth()
    local bestColumnX = math.floor(rowWidth * 0.59)
    local layout = UI.ProfileRowLayout(index)
    row:SetSize(rowWidth, layout.height)
    row:SetPoint("TOPLEFT", 0, -layout.top)
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints()
    row.highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row.highlight:SetBlendMode("ADD")
    row.highlight:SetAlpha(0.35)
    row.highlight:Hide()
    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(16, 16)
    row.check:SetPoint("LEFT", 3, 0)
    row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", 24, 0)
    row.iconBorder = row:CreateTexture(nil, "OVERLAY")
    row.iconBorder:SetSize(36, 36)
    row.iconBorder:SetPoint("CENTER", row.icon, "CENTER", 0, 0)
    row.iconBorder:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    row.name = createLabel(row, "", "GameFontHighlightLarge")
    row.name:SetPoint("LEFT", 64, 0)
    row.name:SetWidth(bestColumnX - 76)
    row.name:SetWordWrap(false)
    setFontSize(row.name, 14)
    row.bestFor = createLabel(row, "", "GameFontHighlight")
    row.bestFor:SetPoint("LEFT", bestColumnX, 0)
    row.bestFor:SetWidth(rowWidth - bestColumnX - 18)
    row.bestFor:SetHeight(30)
    row.bestFor:SetNonSpaceWrap(true)
    setFontSize(row.bestFor, 12)
    row:SetScript("OnEnter", function(self)
        self.highlight:Show()
    end)
    row:SetScript("OnLeave", function(self)
        if self.profileID ~= self.owner.database.selectedProfileID then
            self.highlight:Hide()
        end
    end)
    row:SetScript("OnClick", function(self)
        self.owner:SelectProfile(self.profileID)
    end)
    row.owner = self
    self.rows[index] = row
    return row
end

local function bulletList(values, emptyText, limit)
    if #values == 0 then
        return emptyText
    end
    local lines = {}
    for index, value in ipairs(values) do
        if not limit or index <= limit then
            lines[#lines + 1] = "• " .. tostring(value)
        end
    end
    if limit and #values > limit then
        lines[#lines + 1] = "• " .. (#values - limit) .. " more"
    end
    return table.concat(lines, "\n")
end

function UI:RefreshProfiles()
    local profiles = AutoMod.Profiles:All()
    local selected = AutoMod.Profiles:Selected(self.database)
    local active = AutoMod.Profiles:Active(self.database)
    local layout = UI.ProfileViewLayout(
        #profiles,
        self.profileViewHeight
    )
    AutoMod.Preset = selected

    self.profileHelp:SetShown(layout.showGuidance)
    self.profileNameHeader:ClearAllPoints()
    self.profileNameHeader:SetPoint(
        "TOPLEFT",
        66,
        -layout.headerTop
    )
    self.profileBestHeader:ClearAllPoints()
    self.profileBestHeader:SetPoint(
        "TOPLEFT",
        16 + math.floor((self.profileListWidth - 24) * 0.59),
        -layout.headerTop
    )
    self.profileListFrame:ClearAllPoints()
    self.profileListFrame:SetPoint(
        "TOPLEFT",
        8,
        -layout.listTop
    )
    self.profileDetails:ClearAllPoints()
    self.profileDetails:SetPoint(
        "TOPLEFT",
        8,
        -layout.detailsTop
    )
    self.profileDetails:SetHeight(layout.detailHeight)

    self.profileList:SetHeight(UI.ProfileListContentHeight(
        #profiles,
        self.profileListViewportHeight
    ))
    if #profiles == 0 then
        self.profileListScroll:SetVerticalScroll(0)
    end
    self.profileListScroll:UpdateScrollChildRect()

    for index, profile in ipairs(profiles) do
        local row = self:AcquireProfileRow(index)
        local metadata = UI.ProfileRowMetadata(
            profile,
            active and active.id
        )
        row.profileID = profile.id
        row.name:SetText(metadata.name)
        row.bestFor:SetText(metadata.bestFor)
        row.icon:SetTexture(resolveProfileIcon(profile))
        if metadata.active then
            row.check:Show()
        else
            row.check:Hide()
        end
        if selected and selected.id == profile.id then
            row.highlight:Show()
            setFontColor(row.name, COLORS.gold)
            setFontColor(row.bestFor, COLORS.normal)
        else
            row.highlight:Hide()
            setFontColor(row.name, COLORS.normal)
            setFontColor(row.bestFor, COLORS.normal)
        end
        row:Show()
    end
    for index = #profiles + 1, #self.rows do
        self.rows[index]:Hide()
    end

    self.profileDetails:SetShown(selected ~= nil)
    setButtonEnabled(self.useButton, selected ~= nil)
    setButtonEnabled(self.updateButton, selected ~= nil)

    local recovery = AutoMod.Recovery.Get(self.database)
    local deleteAvailability = UI.ProfileDeleteAvailability(
        selected,
        recovery
    )
    setButtonEnabled(self.deleteButton, deleteAvailability.enabled)
    if recovery then
        self.useButton:SetText("Repair Previous Setup")
        setButtonEnabled(self.useButton, not AutoMod.API:IsInCombat())
        setButtonEnabled(self.updateButton, false)
        self:SetStatus(
            "AutoMod AI Profiles could not restore every setting. Choose Repair Previous Setup outside combat.",
            COLORS.red
        )
    else
        self.useButton:SetText("Use This Profile")
        if self.notice then
            self:SetStatus(self.notice.text, self.notice.color)
        elseif #profiles == 0 then
            self:SetStatus("", COLORS.normal)
        else
            self:SetStatus("", COLORS.normal)
        end
    end

    if selected then
        local details = UI.ProfileDetails(selected)
        self.detailTitle:SetText(selected.title)
        self.detailIcon:SetTexture(resolveProfileIcon(selected))
        self.purposeText:SetText(details.purpose)
        self.controlsText:SetText(
            bulletList(details.controls, "No controls supplied.", 4)
        )
        self.notesText:SetText(
            bulletList(details.notes, "No instructions supplied.", 2)
        )
    end
end

function UI:SelectProfile(profileID)
    local result = AutoMod.Profiles:Select(self.database, profileID)
    if not result.ok then
        self.notice = colorText(result.error, COLORS.red)
    else
        self.notice = nil
    end
    self:RefreshProfiles()
end

function UI:RefreshProfileNotes()
    if AutoMod.Minimap and AutoMod.Minimap.Refresh then
        AutoMod.Minimap:Refresh()
    end
end

function UI:BeginAdd()
    self.editorMode = "create"
    self.editorHeading:SetText("ADD PROFILE")
    self.editorHelp:SetText(UI.ProfileGuidance("add"))
    self.editorSave:SetText("Add Profile")
    self.editorName:SetText("")
    self.editorText:SetText("")
    self:SetView("editor")
end

function UI:BeginUpdate()
    local selected = AutoMod.Profiles:Selected(self.database)
    if not selected then
        return
    end
    self.editorMode = "replace"
    self.editorHeading:SetText("UPDATE PROFILE")
    self.editorHelp:SetText(
        "1. Keep or change the profile name.\n2. Paste the updated definition below.\n3. Choose Save Update."
    )
    self.editorSave:SetText("Save Update")
    self.editorName:SetText(selected.title)
    self.editorText:SetText(AutoMod.ProfileCodec.Export(selected))
    self:SetView("editor")
end

function UI:RequestDeleteProfile()
    local selected = AutoMod.Profiles:Selected(self.database)
    local availability = UI.ProfileDeleteAvailability(
        selected,
        AutoMod.Recovery.Get(self.database)
    )
    if not availability.enabled then
        self:SetStatus(availability.reason, COLORS.red)
        return
    end
    if type(StaticPopup_Show) ~= "function" then
        self:SetStatus(
            "Delete confirmation is unavailable. Nothing changed.",
            COLORS.red
        )
        return
    end

    self.pendingProfileDeletionID = selected.id
    StaticPopup_Show("AUTOMOD_DELETE_PROFILE", selected.title)
end

function UI:ConfirmDeleteProfile()
    local profileID = self.pendingProfileDeletionID
    self.pendingProfileDeletionID = nil
    if not profileID then
        self:SetStatus(
            "No profile is waiting for deletion.",
            COLORS.red
        )
        return
    end

    local deleted, result = pcall(
        AutoMod.ProfileCodec.Delete,
        profileID,
        self.database,
        AutoMod.Profiles
    )
    if not deleted then
        self:SetStatus(
            "AutoMod AI Profiles could not delete the profile. Nothing changed.",
            COLORS.red
        )
        return
    end
    if not result.ok then
        self:SetStatus(result.error, COLORS.red)
        return
    end

    AutoMod.Preset = result.selected
    if result.selected then
        self.notice = colorText(
            "Profile deleted. "
                .. result.selected.title
                .. " is now selected. Your current game controls did not change.",
            COLORS.green
        )
    else
        self.notice = colorText(
            "Profile deleted. You have no profiles. Your current game controls did not change.",
            COLORS.green
        )
    end
    self:RefreshProfiles()
    self:RefreshProfileNotes()
end

function UI:SaveEditor()
    local result
    if self.editorMode == "replace" then
        local selected = AutoMod.Profiles:Selected(self.database)
        result = AutoMod.ProfileCodec.Replace(
            selected and selected.id,
            self.editorName:GetText(),
            self.editorText:GetText(),
            self.database,
            AutoMod.Profiles,
            AutoMod.Planner
        )
    else
        result = AutoMod.ProfileCodec.Import(
            self.editorName:GetText(),
            self.editorText:GetText(),
            self.database,
            AutoMod.Profiles,
            AutoMod.Planner
        )
    end

    if not result.ok then
        self:SetStatus(result.error, COLORS.red)
        return
    end

    AutoMod.Profiles:Select(self.database, result.profile.id)
    AutoMod.Preset = result.profile
    self.notice = colorText(
        self.editorMode == "replace"
                and "Profile update saved."
            or "Profile added.",
        COLORS.green
    )
    self:SetView("profiles")
    self:RefreshProfileNotes()
end

function UI:SaveInstructions()
    local text = self.instructionsText:GetText()
    if #text > AutoMod.LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH then
        self:SetStatus("The instructions are too long.", COLORS.red)
        return
    end
    local details = UI.InstructionScopeDetails(self.instructionScope)
    UI.StoreInstructionText(
        self.database,
        self.globalDatabase,
        details.id,
        text
    )
    self.instructionDrafts[details.id] = text
    self:SetStatus(details.saved, COLORS.green)
end

function UI:RefreshCharacterExport()
    local ok, text = pcall(function()
        if type(AutoMod.API.CaptureMissingProfessionRecipes)
            == "function"
        then
            AutoMod.API:CaptureMissingProfessionRecipes(self.database)
        end
        local context = AutoMod.API:CaptureCharacterExportContext(
            self.database
        )
        return AutoMod.CharacterExport.Build(context)
    end)
    if not ok then
        self:SetStatus(
            "AutoMod AI Profiles could not read the current character. Open another tab, then reopen Character Export.",
            COLORS.red
        )
        return
    end

    self.characterExportText:SetText(text)
    if self.characterExportText.SetCursorPosition then
        self.characterExportText:SetCursorPosition(0)
    end
    self.characterExportScroll:SetVerticalScroll(0)
    self:SetStatus(
        "The character export is ready to copy.",
        COLORS.green
    )
end

function UI:ShowLLMPrompt()
    local selected = AutoMod.Profiles:Selected(self.database)
    local selectedText = selected
            and AutoMod.ProfileCodec.Export(selected)
        or nil
    local operation = self.editorMode == "replace" and "replace" or "create"
    local ok, prompt = pcall(
        AutoMod.LLMPrompt.Build,
        AutoMod.API:CaptureCharacterContext(),
        selectedText,
        selected,
        operation,
        tostring(self.globalDatabase.llmInstructions or ""),
        tostring(self.database.llmInstructions or "")
    )
    if not ok then
        self:SetStatus(tostring(prompt), COLORS.red)
        return
    end
    self.promptText:SetText(prompt)
    self:SetView("prompt")
    self:SetStatus(
        "Select all instructions, then copy and paste them into your LLM.",
        COLORS.normal
    )
end

function UI:BuildPlan(profile)
    local state = AutoMod.API:CaptureState(profile)
    return AutoMod.Planner.BuildPlan(profile, state)
end

function UI:ShowVariables(profile)
    self.variableProfile = profile
    local stored = type(self.database.profileVariables) == "table"
            and self.database.profileVariables[profile.id]
        or {}
    for index, row in ipairs(self.variableRows) do
        local definition = (profile.variables or {})[index]
        if definition then
            row.definition = definition
            row.label:SetText(definition.label)
            row.input:SetText(tostring(stored[definition.name] or ""))
            row.label:Show()
            row.input:Show()
        else
            row.definition = nil
            row.label:Hide()
            row.input:Hide()
        end
    end
    self:SetView("variables")
    self:SetStatus("Enter each player name, then review the changes.", COLORS.normal)
end

function UI:ConfirmVariables()
    local profile = self.variableProfile
    if not profile then
        self:SetView("profiles")
        return
    end
    local values = {}
    for _, row in ipairs(self.variableRows) do
        if row.definition then
            values[row.definition.name] = row.input:GetText()
        end
    end
    local resolved = AutoMod.Planner.ResolveVariables(profile, values)
    if not resolved.ok then
        self:SetStatus(resolved.error, COLORS.red)
        return
    end
    self.database.profileVariables =
        type(self.database.profileVariables) == "table"
            and self.database.profileVariables
        or {}
    self.database.profileVariables[profile.id] = values
    self:ShowPreview(resolved.profile, profile)
end

function UI:UseSelected()
    local selected = AutoMod.Profiles:Selected(self.database)
    if not selected then
        return
    end
    if AutoMod.API:IsInCombat() then
        self.notice = colorText(
            "Finish combat before you use a profile.",
            COLORS.orange
        )
        self:RefreshProfiles()
        return
    end
    if #(selected.variables or {}) > 0 then
        self:ShowVariables(selected)
        return
    end
    self:ShowPreview(selected, selected)
end

function UI:ShowPreview(profile, sourceProfile)
    local plan = self:BuildPlan(profile)
    self.previewProfile = profile
    self.previewSourceProfile = sourceProfile or profile
    self.previewPlan = plan
    self.previewText:SetText(UI.PlanPreview(sourceProfile or profile, plan))
    local height = math.max(360, self.previewText:GetStringHeight() + 16)
    self.previewContent:SetHeight(height)
    setButtonEnabled(self.applyButton, #(plan.errors or {}) == 0)
    self:SetView("preview")
    self:SetStatus(
        plan.totalChanges == 0
                and "This profile already matches your setup."
            or "Review each change before you apply it.",
        COLORS.normal
    )
end

function UI:ApplyPreview()
    local profile = self.previewProfile
    local sourceProfile = self.previewSourceProfile
    local plan = self.previewPlan
    if not profile or not sourceProfile or not plan then
        self:SetView("profiles")
        return
    end
    if AutoMod.API:IsInCombat() then
        self:SetStatus("Finish combat before you apply changes.", COLORS.orange)
        return
    end
    if #(plan.errors or {}) > 0 then
        self:SetStatus("Fix the profile definition before you apply it.", COLORS.red)
        return
    end

    if plan.totalChanges == 0 then
        AutoMod.Profiles:Activate(self.database, sourceProfile.id)
        AutoMod.Reconciler.MarkAppliedRevision(sourceProfile, self.database)
        self.notice = colorText(
            sourceProfile.title .. " is now active. No changes were needed.",
            COLORS.green
        )
        self:SetView("profiles")
        self:RefreshProfileNotes()
        return
    end

    local result = AutoMod.Engine.Apply(
        sourceProfile.id,
        plan,
        AutoMod.API,
        self.database,
        sourceProfile.version,
        sourceProfile.title
    )
    if result.ok then
        AutoMod.Profiles:Activate(self.database, sourceProfile.id)
        AutoMod.Reconciler.MarkAppliedRevision(sourceProfile, self.database)
        self:RefreshProfileNotes()
        self.notice = colorText(
            sourceProfile.title
                .. " is now active. "
                .. tostring(result.appliedCount)
                .. " changes applied.",
            COLORS.green
        )
    elseif result.rolledBack then
        self.notice = colorText(
            "AutoMod AI Profiles stopped safely and restored your previous setup: "
                .. tostring(result.error),
            COLORS.orange
        )
    elseif result.rollbackErrors and #result.rollbackErrors > 0 then
        self.notice = colorText(
            "AutoMod AI Profiles could not restore every changed setting. Use Repair Previous Setup.",
            COLORS.red
        )
    else
        self.notice = colorText(
            "AutoMod AI Profiles could not apply this profile: " .. tostring(result.error),
            COLORS.red
        )
    end
    self:SetView("profiles")
end

function UI:RepairSetup()
    if AutoMod.API:IsInCombat() then
        self.notice = colorText(
            "Finish combat before AutoMod AI Profiles repairs the previous setup.",
            COLORS.orange
        )
        self:RefreshProfiles()
        return
    end
    local result = AutoMod.Engine.Recover(AutoMod.API, self.database)
    if result.ok then
        self.notice = colorText(
            "AutoMod AI Profiles restored the previous setup.",
            COLORS.green
        )
    else
        self.notice = colorText(
            "AutoMod AI Profiles could not restore every setting: " .. tostring(result.error),
            COLORS.red
        )
    end
    self:RefreshProfiles()
end

function UI:Apply()
    self:UseSelected()
end

function UI:Show()
    self.notice = nil
    self.frame:Show()
    self:SetView("profiles")
end

function UI:Toggle()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end
