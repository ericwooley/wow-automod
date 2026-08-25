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
    return {
        active = profile.id == activeProfileID,
        name = profile.title,
        bestFor = profile.description ~= ""
                and profile.description
            or "No description supplied.",
    }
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
    for _, note in ipairs(profile.usageNotes or {}) do
        notes[#notes + 1] = tostring(note)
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
        "Review these changes before AutoMod applies them.",
        "",
    }
    if #(plan.errors or {}) > 0 then
        lines[#lines + 1] = "AutoMod found a problem:"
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
    local input = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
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
    input:SetScript("OnTextChanged", function(self)
        self:SetHeight(math.max(height, self:GetStringHeight() + 20))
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
    local labels = {
        { id = "profiles", text = "Profiles", width = 150 },
        { id = "editor", text = "Add Profile", width = 150 },
        { id = "instructions", text = "Instructions", width = 150 },
    }
    local previous
    for _, spec in ipairs(labels) do
        local button = createButton(self.frame, spec.text, spec.width, 28)
        button:SetPoint(
            "TOPLEFT",
            previous or self.frame,
            previous and "TOPRIGHT" or "TOPLEFT",
            previous and 6 or 20,
            previous and 0 or -38
        )
        button:SetScript("OnClick", function()
            if spec.id == "editor" then
                self:BeginAdd()
            else
                self:SetView(spec.id)
            end
        end)
        self.tabs[spec.id] = button
        previous = button
    end
end

function UI:CreateProfilesView()
    local panel = createPanel(self.content)
    self.views.profiles = panel

    local leftHeader = createLabel(panel, "PROFILE", "GameFontNormalSmall")
    leftHeader:SetPoint("TOPLEFT", 18, -16)
    setFontColor(leftHeader, COLORS.gold)
    local bestHeader = createLabel(panel, "BEST FOR", "GameFontNormalSmall")
    bestHeader:SetPoint("TOPLEFT", 152, -16)
    setFontColor(bestHeader, COLORS.gold)

    local list = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
    list:SetPoint("TOPLEFT", 10, -35)
    list:SetSize(282, 418)
    self.profileList = list

    local details = CreateFrame("Frame", nil, panel, "InsetFrameTemplate")
    details:SetPoint("TOPLEFT", 304, -35)
    details:SetSize(482, 418)
    self.profileDetails = details

    local heading = createLabel(details, "PROFILE DETAILS", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(heading, COLORS.gold)

    self.emptyText = createLabel(
        panel,
        "No profiles yet. Choose Add Profile, enter a name, and paste a profile definition.",
        "GameFontHighlight"
    )
    self.emptyText:SetPoint("TOPLEFT", list, "TOPLEFT", 22, -30)
    self.emptyText:SetWidth(235)
    self.emptyText:SetNonSpaceWrap(true)

    self.nameInput = createInput(details, 300, 26, false)
    self.nameInput:SetPoint("TOPLEFT", 18, -50)
    self.renameButton = createButton(details, "Rename", 112, 26)
    self.renameButton:SetPoint("LEFT", self.nameInput, "RIGHT", 12, 0)
    self.renameButton:SetScript("OnClick", function()
        self:RenameSelected()
    end)

    self.purposeHeading = createLabel(details, "WHAT THIS PROFILE DOES", "GameFontNormal")
    self.purposeHeading:SetPoint("TOPLEFT", 18, -98)
    setFontColor(self.purposeHeading, COLORS.gold)
    self.purposeText = createLabel(details, "", "GameFontHighlight")
    self.purposeText:SetPoint("TOPLEFT", 18, -120)
    self.purposeText:SetWidth(444)
    self.purposeText:SetHeight(44)
    self.purposeText:SetNonSpaceWrap(true)

    self.controlsHeading = createLabel(details, "MAIN CONTROLS", "GameFontNormal")
    self.controlsHeading:SetPoint("TOPLEFT", 18, -177)
    setFontColor(self.controlsHeading, COLORS.gold)
    self.controlsText = createLabel(details, "", "GameFontHighlight")
    self.controlsText:SetPoint("TOPLEFT", 18, -199)
    self.controlsText:SetWidth(444)
    self.controlsText:SetHeight(72)
    self.controlsText:SetNonSpaceWrap(true)

    self.notesHeading = createLabel(details, "HOW TO USE IT", "GameFontNormal")
    self.notesHeading:SetPoint("TOPLEFT", 18, -286)
    setFontColor(self.notesHeading, COLORS.gold)
    self.notesText = createLabel(details, "", "GameFontHighlight")
    self.notesText:SetPoint("TOPLEFT", 18, -308)
    self.notesText:SetWidth(444)
    self.notesText:SetHeight(64)
    self.notesText:SetNonSpaceWrap(true)

    self.useButton = createButton(panel, "Use This Profile", 190, 28)
    self.useButton:SetPoint("BOTTOMRIGHT", -206, 14)
    self.useButton:SetScript("OnClick", function()
        if AutoMod.History.GetRecovery(self.database) then
            self:RepairSetup()
        else
            self:UseSelected()
        end
    end)
    self.updateButton = createButton(panel, "Update Profile", 180, 28)
    self.updateButton:SetPoint("LEFT", self.useButton, "RIGHT", 10, 0)
    self.updateButton:SetScript("OnClick", function()
        self:BeginUpdate()
    end)
end

function UI:CreateEditorView()
    local panel = createPanel(self.content)
    self.views.editor = panel

    self.editorHeading = createLabel(panel, "ADD PROFILE", "GameFontNormalLarge")
    self.editorHeading:SetPoint("TOPLEFT", 18, -16)
    setFontColor(self.editorHeading, COLORS.gold)
    self.editorHelp = createLabel(
        panel,
        "1. Enter a name you will recognize.\n2. Paste the complete profile definition below.\n3. Choose Add Profile.",
        "GameFontHighlight"
    )
    self.editorHelp:SetPoint("TOPLEFT", 18, -44)
    self.editorHelp:SetWidth(520)

    self.promptButton = createButton(panel, "Create LLM Instructions", 190, 26)
    self.promptButton:SetPoint("TOPRIGHT", -18, -44)
    self.promptButton:SetScript("OnClick", function()
        self:ShowLLMPrompt()
    end)

    local nameLabel = createLabel(panel, "PROFILE NAME", "GameFontNormal")
    nameLabel:SetPoint("TOPLEFT", 18, -108)
    setFontColor(nameLabel, COLORS.gold)
    self.editorName = createInput(panel, 750, 26, false)
    self.editorName:SetPoint("TOPLEFT", 18, -130)

    local textLabel = createLabel(panel, "PROFILE DEFINITION", "GameFontNormal")
    textLabel:SetPoint("TOPLEFT", 18, -170)
    setFontColor(textLabel, COLORS.gold)
    self.editorScroll, self.editorText = createScrollingEdit(panel, 744, 236)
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
    local help = createLabel(
        panel,
        "Save preferences that apply to every character. AutoMod adds them to each set of LLM instructions.",
        "GameFontHighlight"
    )
    help:SetPoint("TOPLEFT", 18, -46)
    help:SetWidth(740)
    help:SetNonSpaceWrap(true)

    local example = createLabel(
        panel,
        "Example: I use an MMO mouse. Keep movement keys unchanged. Ask one question at a time.",
        "GameFontHighlightSmall"
    )
    example:SetPoint("TOPLEFT", 18, -78)
    example:SetWidth(740)
    setFontColor(example, COLORS.muted)

    self.instructionsScroll, self.instructionsText =
        createScrollingEdit(panel, 744, 292)
    self.instructionsScroll:SetPoint("TOPLEFT", 18, -112)
    self.instructionsText:SetMaxLetters(
        AutoMod.LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH
    )

    self.instructionsSave = createButton(panel, "Save Instructions", 190, 28)
    self.instructionsSave:SetPoint("BOTTOMRIGHT", -18, 14)
    self.instructionsSave:SetScript("OnClick", function()
        self:SaveGlobalInstructions()
    end)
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
    help:SetWidth(740)

    self.promptScroll, self.promptText = createScrollingEdit(panel, 744, 340)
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
        createScrollingText(panel, 744, 360)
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
        "Enter the player names this profile needs. AutoMod uses these names in its macros.",
        "GameFontHighlight"
    )
    help:SetPoint("TOPLEFT", 18, -46)
    help:SetWidth(740)

    for index = 1, 8 do
        local label = createLabel(panel, "", "GameFontNormal")
        label:SetPoint("TOPLEFT", 18, -76 - ((index - 1) * 42))
        label:SetWidth(280)
        local input = createInput(panel, 430, 26, false)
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
    AutoMod.History.Initialize(database)

    local frame = CreateFrame(
        "Frame",
        "AutoModFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.frame = frame
    frame:SetSize(820, 590)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("AutoMod Profiles")
    end

    self.content = CreateFrame("Frame", nil, frame)
    self.content:SetPoint("TOPLEFT", 12, -70)
    self.content:SetPoint("BOTTOMRIGHT", -12, 34)
    self.views = {}

    self:CreateTabs()
    self:CreateProfilesView()
    self:CreateEditorView()
    self:CreateInstructionsView()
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

function UI:SetView(view)
    self.view = view
    for id, panel in pairs(self.views) do
        if id == view then
            panel:Show()
        else
            panel:Hide()
        end
    end
    for id, tab in pairs(self.tabs) do
        tab:SetButtonState(id == view and "PUSHED" or "NORMAL", true)
    end

    if view == "profiles" then
        self:RefreshProfiles()
    elseif view == "instructions" then
        self.instructionsText:SetText(
            tostring(self.globalDatabase.llmInstructions or "")
        )
        self:SetStatus(
            "These instructions apply to every character.",
            COLORS.normal
        )
    elseif view == "editor" then
        self:SetStatus(
            "The profile name stays in AutoMod. Paste only the definition text below.",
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
    row:SetSize(258, 48)
    row:SetPoint("TOPLEFT", 8, -8 - ((index - 1) * 50))
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints()
    row.highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row.highlight:SetBlendMode("ADD")
    row.highlight:SetAlpha(0.35)
    row.highlight:Hide()
    row.check = row:CreateTexture(nil, "ARTWORK")
    row.check:SetSize(18, 18)
    row.check:SetPoint("LEFT", 4, 0)
    row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.name = createLabel(row, "", "GameFontHighlight")
    row.name:SetPoint("LEFT", 28, 0)
    row.name:SetWidth(112)
    row.name:SetWordWrap(false)
    row.bestFor = createLabel(row, "", "GameFontHighlightSmall")
    row.bestFor:SetPoint("LEFT", 143, 0)
    row.bestFor:SetWidth(108)
    row.bestFor:SetHeight(34)
    row.bestFor:SetNonSpaceWrap(true)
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
    AutoMod.Preset = selected

    for index, profile in ipairs(profiles) do
        local row = self:AcquireProfileRow(index)
        local metadata = UI.ProfileRowMetadata(
            profile,
            active and active.id
        )
        row.profileID = profile.id
        row.name:SetText(metadata.name)
        row.bestFor:SetText(metadata.bestFor)
        if metadata.active then
            row.check:Show()
        else
            row.check:Hide()
        end
        if selected and selected.id == profile.id then
            row.highlight:Show()
        else
            row.highlight:Hide()
        end
        row:Show()
    end
    for index = #profiles + 1, #self.rows do
        self.rows[index]:Hide()
    end

    self.emptyText:SetShown(#profiles == 0)
    self.profileDetails:SetShown(selected ~= nil)
    setButtonEnabled(self.useButton, selected ~= nil)
    setButtonEnabled(self.updateButton, selected ~= nil)

    local recovery = AutoMod.History.GetRecovery(self.database)
    if recovery then
        self.useButton:SetText("Repair Previous Setup")
        setButtonEnabled(self.useButton, not AutoMod.API:IsInCombat())
        setButtonEnabled(self.updateButton, false)
        self:SetStatus(
            "AutoMod could not restore every setting. Choose Repair Previous Setup outside combat.",
            COLORS.red
        )
    else
        self.useButton:SetText("Use This Profile")
        if self.notice then
            self:SetStatus(self.notice.text, self.notice.color)
        elseif #profiles == 0 then
            self:SetStatus(
                "Choose Add Profile to add your first profile.",
                COLORS.normal
            )
        elseif active then
            self:SetStatus(
                "The green check marks the profile in use.",
                COLORS.normal
            )
        else
            self:SetStatus(
                "Select a profile, then choose Use This Profile.",
                COLORS.normal
            )
        end
    end

    if selected then
        local details = UI.ProfileDetails(selected)
        self.nameInput:SetText(selected.title)
        self.purposeText:SetText(details.purpose)
        self.controlsText:SetText(
            bulletList(details.controls, "No controls supplied.", 4)
        )
        self.notesText:SetText(
            bulletList(details.notes, "No instructions supplied.", 3)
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

function UI:RenameSelected()
    local selected = AutoMod.Profiles:Selected(self.database)
    if not selected then
        return
    end
    local result = AutoMod.ProfileCodec.Rename(
        selected.id,
        self.nameInput:GetText(),
        self.database,
        AutoMod.Profiles
    )
    if result.ok then
        self.notice = colorText("Profile name saved.", COLORS.green)
    else
        self.notice = colorText(result.error, COLORS.red)
    end
    self:RefreshProfiles()
end

function UI:BeginAdd()
    self.editorMode = "create"
    self.editorHeading:SetText("ADD PROFILE")
    self.editorHelp:SetText(
        "1. Enter a name you will recognize.\n2. Paste the complete profile definition below.\n3. Choose Add Profile."
    )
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
    if AutoMod.Minimap and AutoMod.Minimap.Refresh then
        AutoMod.Minimap:Refresh()
    end
end

function UI:SaveGlobalInstructions()
    local text = self.instructionsText:GetText()
    if #text > AutoMod.LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH then
        self:SetStatus("The instructions are too long.", COLORS.red)
        return
    end
    self.globalDatabase.llmInstructions = text
    self:SetStatus(
        "Instructions saved for every character.",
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
        tostring(self.globalDatabase.llmInstructions or "")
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
        return
    end

    local result = AutoMod.Engine.Apply(
        sourceProfile.id,
        plan,
        AutoMod.API,
        self.database,
        sourceProfile.version,
        sourceProfile.title,
        { retainRestorePoint = true }
    )
    if result.ok then
        AutoMod.Profiles:Activate(self.database, sourceProfile.id)
        AutoMod.Reconciler.MarkAppliedRevision(sourceProfile, self.database)
        self.database.profileTransitionSource = nil
        self.notice = colorText(
            sourceProfile.title
                .. " is now active. "
                .. tostring(result.appliedCount)
                .. " changes applied.",
            COLORS.green
        )
    elseif result.rolledBack then
        self.notice = colorText(
            "AutoMod stopped safely and restored your previous setup: "
                .. tostring(result.error),
            COLORS.orange
        )
    elseif result.rollbackErrors and #result.rollbackErrors > 0 then
        self.notice = colorText(
            "AutoMod could not restore every changed setting. Use Repair Previous Setup.",
            COLORS.red
        )
    else
        self.notice = colorText(
            "AutoMod could not apply this profile: " .. tostring(result.error),
            COLORS.red
        )
    end
    self:SetView("profiles")
end

function UI:RepairSetup()
    if AutoMod.API:IsInCombat() then
        self.notice = colorText(
            "Finish combat before AutoMod repairs the previous setup.",
            COLORS.orange
        )
        self:RefreshProfiles()
        return
    end
    local result = AutoMod.Engine.Undo(AutoMod.API, self.database)
    if result.ok then
        self.notice = colorText(
            "AutoMod restored the previous setup.",
            COLORS.green
        )
    else
        self.notice = colorText(
            "AutoMod could not restore every setting: " .. tostring(result.error),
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
