local _, AutoMod = ...

AutoMod = AutoMod or {}

local UI = {
    rows = {},
    profileRows = {},
    historyRows = {},
    detailsRows = {},
    mode = "setup",
}
AutoMod.UI = UI

UI.STATE_EVENTS = {
    "ACTIONBAR_SLOT_CHANGED",
    "CVAR_UPDATE",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "SPELLS_CHANGED",
    "UPDATE_BINDINGS",
    "UPDATE_MACROS",
}

function UI.RegisterStateEvents(frame)
    for _, event in ipairs(UI.STATE_EVENTS) do
        frame:RegisterEvent(event)
    end
end

local COLORS = {
    muted = { 0.67, 0.63, 0.53 },
    normal = { 0.92, 0.87, 0.75 },
    gold = { 1.0, 0.82, 0.2 },
    green = { 0.45, 0.9, 0.5 },
    orange = { 1.0, 0.62, 0.2 },
    red = { 1.0, 0.32, 0.28 },
}

local CATEGORY_LABELS = {
    macros = "Macros",
    actions = "Action Bar",
    bindings = "Keybindings",
    cvars = "Settings",
}

local KEY_LABELS = {
    BUTTON1 = "Left Mouse Button",
    BUTTON2 = "Right Mouse Button",
    BUTTON3 = "Middle Mouse Button",
    BUTTON4 = "Mouse Button 4",
    BUTTON5 = "Mouse Button 5",
}

local BINDING_LABELS = {
    OPENALLBAGS = "Open All Bags",
    REPLY = "Reply to Whisper",
    TOGGLEBACKPACK = "Open Backpack",
}

local CVAR_LABELS = {
    alwaysShowActionBars = "Always show action bars",
    autoLootDefault = "Auto loot",
}

local ACTION_KIND_LABELS = {
    companion = "Companion",
    equipmentset = "Equipment set",
    item = "Item",
    macro = "Macro",
    spell = "Spell",
}

function UI.NavigationLabels(profileCount, snapshotCount)
    return {
        setup = "Profiles · " .. tostring(profileCount or 0),
        history = "Restore Points · " .. tostring(snapshotCount or 0),
    }
end

function UI.HistoryScopeText(characterName)
    return "Restore points are saved for "
        .. tostring(characterName or "this character")
        .. ". Restoring can also change account-shared keybindings or settings included in that point."
end

function UI.SnapshotMetadata(snapshot, timestampFormatter)
    local formatted
    if timestampFormatter then
        formatted = timestampFormatter(snapshot.timestamp)
    elseif type(date) == "function" and snapshot.timestamp then
        formatted = date("%b %d, %I:%M %p", snapshot.timestamp)
    else
        formatted = tostring(snapshot.timestamp or "Unknown time")
    end

    local changeCount = #(snapshot.entries or {})
        + (snapshot.needsBindingSave and 1 or 0)
    local metadata = formatted
        .. " · "
        .. changeCount
        .. (changeCount == 1 and " change" or " changes")

    if snapshot.presetTitle and snapshot.presetTitle ~= "" then
        metadata = metadata
            .. " · "
            .. snapshot.presetTitle
        if snapshot.presetVersion ~= nil then
            metadata = metadata .. " v" .. tostring(snapshot.presetVersion)
        end
    end

    return metadata
end

function UI.UsageNoteRows(notes)
    local rows = {}
    for _, note in ipairs(notes or {}) do
        rows[#rows + 1] = "• " .. note
    end
    return rows
end

function UI.TruncateSnapshotName(name)
    name = tostring(name or "Unnamed restore point")
    if #name <= 48 then
        return name
    end

    return string.sub(name, 1, 45) .. "..."
end

local function displayKey(key)
    if KEY_LABELS[key] then
        return KEY_LABELS[key]
    end

    local parts = {}
    for part in string.gmatch(key or "", "[^-]+") do
        if part == "SHIFT" then
            part = "Shift"
        elseif part == "CTRL" then
            part = "Ctrl"
        elseif part == "ALT" then
            part = "Alt"
        elseif KEY_LABELS[part] then
            part = KEY_LABELS[part]
        end
        parts[#parts + 1] = part
    end

    return table.concat(parts, "+")
end

local function displayBinding(command)
    if BINDING_LABELS[command] then
        return BINDING_LABELS[command]
    end

    local localized = _G
        and _G["BINDING_NAME_" .. tostring(command)]
    if type(localized) == "string" and localized ~= "" then
        return localized
    end

    local actionSlot = string.match(
        tostring(command),
        "^ACTIONBUTTON(%d+)$"
    )
    if actionSlot then
        return "Action slot " .. actionSlot
    end

    return "Current binding"
end

local function displaySettingValue(value)
    if tostring(value) == "1" then
        return "On"
    elseif tostring(value) == "0" then
        return "Off"
    end

    return tostring(value)
end

local function displayActionName(name, kind)
    for _, action in ipairs(
        (AutoMod.Preset and AutoMod.Preset.actions) or {}
    ) do
        if action.name == name then
            return action.label or action.name
        end
    end

    return name or ACTION_KIND_LABELS[kind] or "Current action"
end

function UI.DescribeSnapshotEntry(entry)
    local change = entry.change or {}
    local before = entry.before

    if entry.category == "macros" then
        local name = change.name or (before and before.name) or "Unnamed"
        if before and before.exists then
            local body = tostring(before.body or "")
            if body ~= "" then
                return 'Macro "' .. name .. '" → restore:\n' .. body
            end
            return 'Macro "' .. name .. '" → restore its previous version'
        end

        return 'Macro "' .. name .. '" → remove it'
    elseif entry.category == "actions" then
        local previous = "Empty"
        if before and before.kind then
            previous = displayActionName(before.name, before.kind)
        end
        return "Action slot "
            .. tostring(change.slot or "?")
            .. " → "
            .. previous
    elseif entry.category == "bindings" then
        local previous = "Unbound"
        if before and before ~= "" then
            previous = displayBinding(before)
        end
        return displayKey(change.key) .. " → " .. previous
    elseif entry.category == "cvars" then
        return (CVAR_LABELS[change.name] or "Game setting")
            .. " → "
            .. displaySettingValue(before)
    end

    return tostring(change.description or "Restore a saved change")
end

function UI.SnapshotPreview(snapshot)
    snapshot = snapshot or {}
    local notes = tostring(snapshot.notes or "")
    if notes == "" then
        notes = "No notes saved for this restore point."
    end

    local changes = {}
    for _, entry in ipairs(snapshot.entries or {}) do
        changes[#changes + 1] = UI.DescribeSnapshotEntry(entry)
    end
    if snapshot.needsBindingSave then
        changes[#changes + 1] = "Save the restored keybindings"
    end

    return {
        name = tostring(snapshot.name or "Unnamed restore point"),
        notes = notes,
        changes = changes,
    }
end

function UI.ActionPreview(preset)
    local slots = {}
    for _, action in ipairs(preset.actions or {}) do
        if action.slot <= 12 then
            slots[action.slot] = action.label or action.name
        end
    end

    local lines = { {}, {}, {} }
    for slot = 1, 12 do
        local label = slots[slot] or "—"
        local text = string.format("[%d %s]", slot, label)
        local lineIndex = math.floor((slot - 1) / 4) + 1
        lines[lineIndex][#lines[lineIndex] + 1] = text
    end

    return table.concat(lines[1], "  ")
        .. "\n"
        .. table.concat(lines[2], "  ")
        .. "\n"
        .. table.concat(lines[3], "  ")
end

local function recordFingerprint(record, fieldNames)
    local values = {}
    for _, fieldName in ipairs(fieldNames) do
        local value = record and record[fieldName]
        if type(value) == "boolean" then
            value = value and "1" or "0"
        end
        values[#values + 1] = tostring(value or "")
    end
    return table.concat(values, "\031")
end

local function indexedRecords(records, keyField)
    local indexed = {}
    for _, record in ipairs(records or {}) do
        indexed[tostring(record[keyField] or "")] = record
    end
    return indexed
end

local function appendRecordDifferences(
    differences,
    label,
    currentRecords,
    draftRecords,
    keyField,
    valueFields,
    describe
)
    local current = indexedRecords(currentRecords, keyField)
    local draft = indexedRecords(draftRecords, keyField)
    local keys = {}
    local included = {}

    for key in pairs(current) do
        keys[#keys + 1] = key
        included[key] = true
    end
    for key in pairs(draft) do
        if not included[key] then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)

    for _, key in ipairs(keys) do
        local changeType
        if not current[key] then
            changeType = "added"
        elseif not draft[key] then
            changeType = "removed"
        elseif recordFingerprint(current[key], valueFields)
            ~= recordFingerprint(draft[key], valueFields)
        then
            changeType = "changed"
        end

        if changeType then
            differences[#differences + 1] =
                describe
                    and describe(
                        changeType,
                        key,
                        current[key],
                        draft[key]
                    )
                or label .. ' "' .. key .. '" ' .. changeType
        end
    end
end

local function usageNotesFingerprint(notes)
    return table.concat(notes or {}, "\031")
end

function UI.ProfileDraftReview(profile, existingProfile)
    profile = profile or {}
    local replacing = type(existingProfile) == "table"
    local operation = replacing and "replace" or "import"
    local actionLabel = replacing
            and "Replace Profile"
        or "Import New Profile"
    local lines = {
        replacing and "REPLACE EXISTING PROFILE" or "IMPORT NEW PROFILE",
        "",
        tostring(profile.title or "Untitled profile")
            .. " v"
            .. tostring(profile.version or "?"),
        "ID: " .. tostring(profile.id or "Unknown"),
    }

    if replacing then
        lines[#lines + 1] = "Replacing: "
            .. tostring(existingProfile.title or existingProfile.id)
            .. " v"
            .. tostring(existingProfile.version or "?")
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "PURPOSE"
    lines[#lines + 1] = tostring(
        profile.description ~= "" and profile.description
            or "No description supplied."
    )
    lines[#lines + 1] = ""

    local differences = {}
    if replacing then
        if tostring(profile.title or "")
            ~= tostring(existingProfile.title or "")
        then
            differences[#differences + 1] = "Profile title changed"
        end
        if tostring(profile.description or "")
            ~= tostring(existingProfile.description or "")
        then
            differences[#differences + 1] =
                "Purpose and description changed"
        end
        if usageNotesFingerprint(profile.usageNotes)
            ~= usageNotesFingerprint(existingProfile.usageNotes)
        then
            differences[#differences + 1] = "Practical usage notes changed"
        end
        appendRecordDifferences(
            differences,
            "Macro",
            existingProfile.macros,
            profile.macros,
            "name",
            { "icon", "body", "perCharacter" },
            function(changeType, name, _, draftMacro)
                local detail = 'Macro "'
                    .. name
                    .. '" '
                    .. changeType
                if draftMacro and draftMacro.body
                    and draftMacro.body ~= ""
                then
                    detail = detail .. ":\n" .. draftMacro.body
                end
                return detail
            end
        )
        appendRecordDifferences(
            differences,
            "Action slot",
            existingProfile.actions,
            profile.actions,
            "slot",
            { "kind", "name", "label", "optional" },
            function(changeType, slot, currentAction, draftAction)
                local currentLabel = currentAction
                        and (currentAction.label or currentAction.name)
                    or "empty"
                local draftLabel = draftAction
                        and (draftAction.label or draftAction.name)
                    or "empty"
                return "Action slot "
                    .. slot
                    .. " "
                    .. changeType
                    .. ": "
                    .. tostring(currentLabel)
                    .. " → "
                    .. tostring(draftLabel)
            end
        )
        appendRecordDifferences(
            differences,
            "Key",
            existingProfile.bindings,
            profile.bindings,
            "key",
            { "slot" },
            function(changeType, key, currentBinding, draftBinding)
                local currentSlot = currentBinding
                        and tostring(currentBinding.slot)
                    or "unbound"
                local draftSlot = draftBinding
                        and tostring(draftBinding.slot)
                    or "unbound"
                return displayKey(key)
                    .. " "
                    .. changeType
                    .. ": action slot "
                    .. currentSlot
                    .. " → "
                    .. draftSlot
            end
        )
        appendRecordDifferences(
            differences,
            "Setting",
            existingProfile.cvars,
            profile.cvars,
            "name",
            { "value" },
            function(changeType, name, currentSetting, draftSetting)
                local currentValue = currentSetting
                        and displaySettingValue(currentSetting.value)
                    or "unset"
                local draftValue = draftSetting
                        and displaySettingValue(draftSetting.value)
                    or "unset"
                return (CVAR_LABELS[name] or name)
                    .. " "
                    .. changeType
                    .. ": "
                    .. currentValue
                    .. " → "
                    .. draftValue
            end
        )
    else
        differences[#differences + 1] = string.format(
            "%d macros, %d action slots, %d keys, and %d settings",
            #(profile.macros or {}),
            #(profile.actions or {}),
            #(profile.bindings or {}),
            #(profile.cvars or {})
        )
    end

    lines[#lines + 1] = replacing
            and "WHAT CHANGED FROM THE SAVED PROFILE"
        or "WHAT WILL BE SAVED"
    if #differences == 0 then
        lines[#lines + 1] = "• No profile definition changes detected."
    else
        for _, difference in ipairs(differences) do
            lines[#lines + 1] = "• " .. difference
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "MAIN ACTION BAR"
    lines[#lines + 1] = UI.ActionPreview(profile)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "KEYS"
    if #(profile.bindings or {}) == 0 then
        lines[#lines + 1] = "• No managed keybindings."
    else
        for _, binding in ipairs(profile.bindings or {}) do
            lines[#lines + 1] = "• "
                .. displayKey(binding.key)
                .. " → action slot "
                .. tostring(binding.slot or "?")
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "HOW TO USE IT"
    if #(profile.usageNotes or {}) == 0 then
        lines[#lines + 1] = "• No practical usage notes supplied."
    else
        for _, note in ipairs(profile.usageNotes or {}) do
            lines[#lines + 1] = "• " .. tostring(note)
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] =
        "Nothing changes on your character until Apply Profile."

    return {
        operation = operation,
        actionLabel = actionLabel,
        text = table.concat(lines, "\n"),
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

    return change.description
end

function UI.FormatRecoveryErrors(errors)
    local details = {}
    for _, issue in ipairs(errors or {}) do
        if type(issue) == "table" then
            local category = CATEGORY_LABELS[issue.category]
                or "Setup"
            details[#details + 1] = category
                .. ": "
                .. tostring(issue.message or "Could not restore this change.")
        else
            details[#details + 1] = "Setup: " .. tostring(issue)
        end
    end

    return details
end

function UI:OnExternalStateChanged()
    self.notice = nil
    self:Refresh()
end

function UI:Initialize(database)
    self.database = database
    AutoMod.History.Initialize(database)

    local frame = CreateFrame(
        "Frame",
        "AutoModFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.frame = frame
    frame:SetSize(500, 620)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnShow", function()
        self:Refresh()
    end)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("AutoMod")
    else
        local title = frame:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlight"
        )
        title:SetPoint("TOP", 0, -7)
        title:SetText("AutoMod")
    end

    local subtitle = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    self.subtitle = subtitle
    subtitle:SetPoint("TOPLEFT", 18, -34)
    subtitle:SetPoint("TOPRIGHT", -18, -34)
    subtitle:SetJustifyH("LEFT")

    local status = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    self.status = status
    status:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -7)
    status:SetPoint("TOPRIGHT", subtitle, "BOTTOMRIGHT", 0, -7)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)

    local setupTab = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.setupTab = setupTab
    setupTab:SetSize(188, 22)
    setupTab:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -8)
    setupTab:SetText("Profiles")
    setupTab:SetScript("OnClick", function()
        self:SetMode("setup")
    end)

    local historyTab = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.historyTab = historyTab
    historyTab:SetSize(174, 22)
    historyTab:SetPoint("LEFT", setupTab, "RIGHT", 6, 0)
    historyTab:SetScript("OnClick", function()
        self:SetMode("history")
    end)

    local scroll = CreateFrame(
        "ScrollFrame",
        "AutoModScrollFrame",
        frame,
        "UIPanelScrollFrameTemplate"
    )
    self.scroll = scroll
    scroll:SetPoint("TOPLEFT", setupTab, "BOTTOMLEFT", -2, -8)
    scroll:SetPoint("BOTTOMRIGHT", -34, 92)

    local content = CreateFrame("Frame", nil, scroll)
    self.content = content
    content:SetSize(438, 1)
    scroll:SetScrollChild(content)

    local selectedProfileBackground = content:CreateTexture(
        nil,
        "BACKGROUND"
    )
    self.selectedProfileBackground = selectedProfileBackground
    selectedProfileBackground:SetColorTexture(0.12, 0.09, 0.035, 0.78)
    selectedProfileBackground:Hide()

    local selectedProfileTopBorder = content:CreateTexture(nil, "ARTWORK")
    self.selectedProfileTopBorder = selectedProfileTopBorder
    selectedProfileTopBorder:SetColorTexture(0.55, 0.42, 0.16, 0.95)
    selectedProfileTopBorder:SetHeight(2)
    selectedProfileTopBorder:Hide()

    local selectedProfileBottomBorder = content:CreateTexture(
        nil,
        "ARTWORK"
    )
    self.selectedProfileBottomBorder = selectedProfileBottomBorder
    selectedProfileBottomBorder:SetColorTexture(0.34, 0.28, 0.16, 0.8)
    selectedProfileBottomBorder:SetHeight(1)
    selectedProfileBottomBorder:Hide()

    local footerLine = frame:CreateTexture(nil, "ARTWORK")
    self.footerLine = footerLine
    footerLine:SetColorTexture(0.34, 0.28, 0.16, 0.75)
    footerLine:SetPoint("BOTTOMLEFT", 14, 82)
    footerLine:SetPoint("BOTTOMRIGHT", -14, 82)
    footerLine:SetHeight(1)

    local applyButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.applyButton = applyButton
    applyButton:SetSize(140, 30)
    applyButton:SetPoint("BOTTOMRIGHT", -18, 42)
    applyButton:SetText("Apply Profile")
    applyButton:SetScript("OnClick", function()
        self:PrimaryAction()
    end)

    local undoButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.undoButton = undoButton
    undoButton:SetSize(140, 30)
    undoButton:SetPoint("BOTTOMLEFT", 18, 42)
    undoButton:SetText("Undo Last Apply")
    undoButton:SetScript("OnClick", function()
        self:SecondaryAction()
    end)

    local profileTextButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileTextButton = profileTextButton
    profileTextButton:SetSize(140, 30)
    profileTextButton:SetPoint("BOTTOM", 0, 42)
    profileTextButton:SetText("Build Profile")
    profileTextButton:SetScript("OnClick", function()
        self:OpenProfileBuilder()
    end)

    local hint = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontDisableSmall"
    )
    self.hint = hint
    hint:SetPoint("BOTTOMLEFT", 18, 18)
    hint:SetPoint("BOTTOMRIGHT", -18, 18)
    hint:SetText("Changes apply only out of combat. Type /automod anytime.")

    if StaticPopupDialogs then
        StaticPopupDialogs.AUTOMOD_RESTORE_SNAPSHOT = {
            text = "Restore \"%s\"?\n\nAutoMod will save your current setup first.",
            button1 = "Restore",
            button2 = "Cancel",
            OnAccept = function()
                AutoMod.UI:RestoreSelected()
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
        StaticPopupDialogs.AUTOMOD_DELETE_SNAPSHOT = {
            text = "Delete \"%s\"?\n\nThis removes the restore point permanently.",
            button1 = "Delete",
            button2 = "Cancel",
            OnAccept = function()
                AutoMod.UI:DeleteSelected()
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
        StaticPopupDialogs.AUTOMOD_REPLACE_PROFILE = {
            text = "Replace \"%s\"?\n\nThis overwrites that saved profile for this character. Your controls do not change until you click Apply Profile.",
            button1 = "Replace Profile",
            button2 = "Cancel",
            OnAccept = function()
                AutoMod.UI:ConfirmReplaceProfileText()
            end,
            OnCancel = function()
                AutoMod.UI:CancelReplaceProfileText()
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
    end

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModFrame")
    end

    local events = CreateFrame("Frame")
    self.events = events
    UI.RegisterStateEvents(events)
    events:SetScript("OnEvent", function()
        if frame:IsShown() then
            self:OnExternalStateChanged()
        end
    end)

    self:InitializeDetailsFrame()
    self:InitializeProfileTextFrame()
    frame:SetScript("OnHide", function()
        self.detailsFrame:Hide()
        self.profileTextFrame:Hide()
    end)
end

function UI.NotesEditorHeight(text)
    local visualLines = 0
    text = tostring(text or "")
    for line in string.gmatch(text .. "\n", "(.-)\n") do
        visualLines = visualLines + math.max(
            1,
            math.ceil(#line / 62)
        )
    end

    return math.max(96, visualLines * 15 + 12)
end

function UI:InitializeDetailsFrame()
    local details = CreateFrame(
        "Frame",
        "AutoModRestorePointDetailsFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.detailsFrame = details
    details:SetSize(540, 650)
    details:SetPoint("LEFT", self.frame, "RIGHT", 12, 0)
    details:SetClampedToScreen(true)
    details:SetFrameStrata("DIALOG")
    details:SetMovable(true)
    details:EnableMouse(true)
    details:RegisterForDrag("LeftButton")
    details:SetScript("OnDragStart", details.StartMoving)
    details:SetScript("OnDragStop", details.StopMovingOrSizing)
    details:Hide()

    if details.TitleText then
        details.TitleText:SetText("Restore Point Details")
    end

    local metadata = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    self.detailsMetadata = metadata
    metadata:SetPoint("TOPLEFT", 18, -36)
    metadata:SetPoint("TOPRIGHT", -18, -36)
    metadata:SetJustifyH("LEFT")
    metadata:SetTextColor(
        COLORS.muted[1],
        COLORS.muted[2],
        COLORS.muted[3]
    )

    local nameLabel = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    nameLabel:SetPoint("TOPLEFT", 18, -62)
    nameLabel:SetText("Restore point name")

    local nameInput = CreateFrame(
        "EditBox",
        nil,
        details,
        "InputBoxTemplate"
    )
    self.detailsNameInput = nameInput
    nameInput:SetPoint("TOPLEFT", 24, -82)
    nameInput:SetPoint("TOPRIGHT", -24, -82)
    nameInput:SetHeight(24)
    nameInput:SetAutoFocus(false)
    nameInput:SetMaxLetters(AutoMod.History.MAX_NAME_LENGTH)

    local notesLabel = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    notesLabel:SetPoint("TOPLEFT", 18, -116)
    notesLabel:SetText("Full notes")

    local notesContainer = CreateFrame("Frame", nil, details)
    self.detailsNotesContainer = notesContainer
    notesContainer:SetPoint("TOPLEFT", 18, -136)
    notesContainer:SetPoint("TOPRIGHT", -18, -136)
    notesContainer:SetHeight(116)

    local notesBackground = notesContainer:CreateTexture(
        nil,
        "BACKGROUND"
    )
    notesBackground:SetAllPoints()
    notesBackground:SetColorTexture(0.04, 0.04, 0.04, 0.9)

    local notesScroll = CreateFrame(
        "ScrollFrame",
        nil,
        notesContainer,
        "UIPanelScrollFrameTemplate"
    )
    self.detailsNotesScroll = notesScroll
    notesScroll:SetPoint("TOPLEFT", 8, -7)
    notesScroll:SetPoint("BOTTOMRIGHT", -28, 7)

    local notesInput = CreateFrame("EditBox", nil, notesScroll)
    self.detailsNotesInput = notesInput
    notesInput:SetWidth(466)
    notesInput:SetHeight(96)
    notesInput:SetAutoFocus(false)
    notesInput:SetMultiLine(true)
    notesInput:SetMaxLetters(AutoMod.History.MAX_NOTES_LENGTH)
    notesInput:SetFontObject(
        _G.GameFontHighlightSmall or GameFontHighlightSmall
    )
    notesInput:SetScript("OnTextChanged", function(edit)
        edit:SetHeight(UI.NotesEditorHeight(edit:GetText()))
        notesScroll:UpdateScrollChildRect()
    end)
    notesScroll:SetScrollChild(notesInput)

    local changesLabel = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    changesLabel:SetPoint("TOPLEFT", 18, -269)
    changesLabel:SetText("What Restore This Setup will change")

    local changesScroll = CreateFrame(
        "ScrollFrame",
        "AutoModRestorePointChangesScrollFrame",
        details,
        "UIPanelScrollFrameTemplate"
    )
    self.detailsChangesScroll = changesScroll
    changesScroll:SetPoint("TOPLEFT", 16, -290)
    changesScroll:SetPoint("BOTTOMRIGHT", -34, 100)

    local changesContent = CreateFrame("Frame", nil, changesScroll)
    self.detailsChangesContent = changesContent
    changesContent:SetSize(484, 1)
    changesScroll:SetScrollChild(changesContent)

    local footerLine = details:CreateTexture(nil, "ARTWORK")
    footerLine:SetColorTexture(0.34, 0.28, 0.16, 0.75)
    footerLine:SetPoint("BOTTOMLEFT", 14, 90)
    footerLine:SetPoint("BOTTOMRIGHT", -14, 90)
    footerLine:SetHeight(1)

    local deleteButton = CreateFrame(
        "Button",
        nil,
        details,
        "UIPanelButtonTemplate"
    )
    self.detailsDeleteButton = deleteButton
    deleteButton:SetSize(130, 28)
    deleteButton:SetPoint("BOTTOMLEFT", 18, 46)
    deleteButton:SetText("Delete")
    deleteButton:SetScript("OnClick", function()
        self:RequestDeleteSelected()
    end)

    local saveButton = CreateFrame(
        "Button",
        nil,
        details,
        "UIPanelButtonTemplate"
    )
    self.detailsSaveButton = saveButton
    saveButton:SetSize(162, 28)
    saveButton:SetPoint("BOTTOM", -1, 46)
    saveButton:SetText("Save Name & Notes")
    saveButton:SetScript("OnClick", function()
        self:SaveSnapshotDetails()
    end)

    local restoreButton = CreateFrame(
        "Button",
        nil,
        details,
        "UIPanelButtonTemplate"
    )
    self.detailsRestoreButton = restoreButton
    restoreButton:SetSize(184, 28)
    restoreButton:SetPoint("BOTTOMRIGHT", -18, 46)
    restoreButton:SetText("Restore This Setup")
    restoreButton:SetScript("OnClick", function()
        self:RequestRestoreSelected()
    end)

    local hint = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontDisableSmall"
    )
    self.detailsHint = hint
    hint:SetPoint("BOTTOMLEFT", 18, 18)
    hint:SetPoint("BOTTOMRIGHT", -18, 18)
    hint:SetJustifyH("CENTER")
    hint:SetText(
        "Previewing and editing do not change your character."
    )

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModRestorePointDetailsFrame")
    end
end

function UI.ProfileTextHeight(text)
    local lineCount = 0
    for _ in string.gmatch(tostring(text or "") .. "\n", "(.-)\n") do
        lineCount = lineCount + 1
    end
    return math.max(390, lineCount * 15 + 20)
end

function UI:InitializeProfileTextFrame()
    local frame = CreateFrame(
        "Frame",
        "AutoModProfileTextFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.profileTextFrame = frame
    frame:SetSize(620, 570)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("Profile Builder")
    end

    local progress = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontDisableSmall"
    )
    self.profileTextProgress = progress
    progress:SetPoint("TOPLEFT", 18, -34)
    progress:SetPoint("TOPRIGHT", -18, -34)
    progress:SetJustifyH("LEFT")
    progress:SetText("Step 1 of 3")

    self.profileTextProgressSegments = {}
    for index = 1, 3 do
        local segment = frame:CreateTexture(nil, "ARTWORK")
        self.profileTextProgressSegments[index] = segment
        segment:SetPoint(
            "TOPLEFT",
            18 + ((index - 1) * 194),
            -52
        )
        segment:SetSize(184, 3)
        segment:SetColorTexture(0.2, 0.18, 0.13, 0.9)
    end

    local stepTitle = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )
    self.profileTextStepTitle = stepTitle
    stepTitle:SetPoint("TOPLEFT", 18, -64)
    stepTitle:SetPoint("TOPRIGHT", -18, -64)
    stepTitle:SetJustifyH("LEFT")
    stepTitle:SetText("Copy LLM Request")

    local instructions = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    self.profileTextInstructions = instructions
    instructions:SetPoint("TOPLEFT", 18, -84)
    instructions:SetPoint("TOPRIGHT", -18, -84)
    instructions:SetJustifyH("LEFT")
    instructions:SetJustifyV("TOP")
    instructions:SetWordWrap(true)
    instructions:SetText(
        "Copy this request into an LLM. It contains the character and selected profile; the LLM will guide the conversation."
    )

    local container = CreateFrame("Frame", nil, frame)
    container:SetPoint("TOPLEFT", 18, -120)
    container:SetPoint("BOTTOMRIGHT", -18, 128)

    local background = container:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.04, 0.04, 0.04, 0.9)

    local scroll = CreateFrame(
        "ScrollFrame",
        "AutoModProfileTextScrollFrame",
        container,
        "UIPanelScrollFrameTemplate"
    )
    self.profileTextScroll = scroll
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)

    local input = CreateFrame("EditBox", nil, scroll)
    self.profileTextInput = input
    input:SetWidth(548)
    input:SetHeight(390)
    input:SetAutoFocus(false)
    input:SetMultiLine(true)
    input:SetMaxLetters(math.max(
        AutoMod.ProfileCodec.MAX_TEXT_LENGTH or 65535,
        AutoMod.LLMPrompt.MAX_TEXT_LENGTH or 65535
    ))
    input:SetFontObject(
        _G.GameFontHighlightSmall or GameFontHighlightSmall
    )
    input:SetScript("OnTextChanged", function(edit)
        edit:SetHeight(UI.ProfileTextHeight(edit:GetText()))
        scroll:UpdateScrollChildRect()
        if not self.profileBuilderRendering
            and self.profileBuilderStep == 2
        then
            self.profileBuilderDraftText = nil
            self.profileBuilderDraftProfile = nil
            self.profileBuilderDraftReview = nil
            self:SetProfileTextStatus(
                "Paste the complete LLM result, then validate it.",
                COLORS.normal
            )
        end
    end)
    input:SetScript("OnEscapePressed", function(edit)
        edit:ClearFocus()
    end)
    scroll:SetScrollChild(input)

    local exportButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileTextExportButton = exportButton
    exportButton:SetSize(170, 26)
    exportButton:SetPoint("BOTTOMLEFT", 18, 84)
    exportButton:SetText("Selected Profile")
    exportButton:SetScript("OnClick", function()
        self:ShowProfileText()
    end)

    local promptButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileTextPromptButton = promptButton
    promptButton:SetSize(170, 26)
    promptButton:SetPoint("LEFT", exportButton, "RIGHT", 8, 0)
    promptButton:SetText("LLM Request")
    promptButton:SetScript("OnClick", function()
        self:ShowLLMPrompt()
    end)

    local backButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileTextBackButton = backButton
    self.profileTextImportButton = backButton
    backButton:SetSize(150, 30)
    backButton:SetPoint("BOTTOMLEFT", 18, 48)
    backButton:SetText("Back")
    backButton:SetScript("OnClick", function()
        self:ProfileBuilderBack()
    end)

    local primaryButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileTextPrimaryButton = primaryButton
    self.profileTextReplaceButton = primaryButton
    primaryButton:SetSize(190, 30)
    primaryButton:SetPoint("BOTTOMRIGHT", -18, 48)
    primaryButton:SetText("I've Copied It")
    primaryButton:SetScript("OnClick", function()
        self:ProfileBuilderPrimaryAction()
    end)

    local status = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontDisableSmall"
    )
    self.profileTextStatus = status
    status:SetPoint("BOTTOMLEFT", 18, 18)
    status:SetPoint("BOTTOMRIGHT", -18, 18)
    status:SetJustifyH("CENTER")
    status:SetWordWrap(true)
    status:SetText(
        "AutoMod sends nothing. Copying and pasting are always manual."
    )

    self.profileBuilderStep = 1
    self.profileBuilderView = "prompt"

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModProfileTextFrame")
    end
end

function UI:AcquireRow()
    local index = self.rowCount + 1
    self.rowCount = index

    local row = self.rows[index]
    if not row then
        row = self.content:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlightSmall"
        )
        row:SetJustifyH("LEFT")
        row:SetJustifyV("TOP")
        row:SetWordWrap(true)
        row:SetWidth(430)
        self.rows[index] = row
    end

    row:Show()
    return row
end

function UI:AcquireDetailsRow()
    local index = self.detailsRowCount + 1
    self.detailsRowCount = index

    local row = self.detailsRows[index]
    if not row then
        row = self.detailsChangesContent:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlightSmall"
        )
        row:SetJustifyH("LEFT")
        row:SetJustifyV("TOP")
        row:SetWordWrap(true)
        row:SetWidth(476)
        self.detailsRows[index] = row
    end

    row:Show()
    return row
end

function UI:AddDetailsRow(text, color, spacing, fontObject)
    local row = self:AcquireDetailsRow()
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 2, -self.detailsContentHeight)
    row:SetFontObject(
        _G[fontObject or "GameFontHighlightSmall"]
            or GameFontHighlightSmall
    )
    row:SetTextColor(color[1], color[2], color[3])
    row:SetText(text)

    local height = math.max(16, row:GetStringHeight()) + (spacing or 4)
    self.detailsContentHeight = self.detailsContentHeight + height
end

function UI:AcquireProfileRow(index)
    local row = self.profileRows[index]
    if not row then
        row = CreateFrame("Button", nil, self.content)
        row:SetSize(430, 62)

        local background = row:CreateTexture(nil, "BACKGROUND")
        row.background = background
        background:SetAllPoints()
        background:SetColorTexture(0.08, 0.06, 0.03, 0.65)

        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(0.35, 0.28, 0.12, 0.35)
        row:SetHighlightTexture(highlight)

        local name = row:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlightSmall"
        )
        row.name = name
        name:SetPoint("TOPLEFT", 10, -7)
        name:SetPoint("TOPRIGHT", -10, -7)
        name:SetJustifyH("LEFT")

        local description = row:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontDisableSmall"
        )
        row.description = description
        description:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
        description:SetPoint("TOPRIGHT", name, "BOTTOMRIGHT", 0, -3)
        description:SetJustifyH("LEFT")

        local metadata = row:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontDisableSmall"
        )
        row.metadata = metadata
        metadata:SetPoint("BOTTOMLEFT", 10, 6)
        metadata:SetPoint("BOTTOMRIGHT", -10, 6)
        metadata:SetJustifyH("LEFT")

        row:SetScript("OnClick", function(clicked)
            self:SelectProfile(clicked.profileID)
        end)
        self.profileRows[index] = row
    end

    row:Show()
    return row
end

function UI:AddProfileRow(profile, index, activeProfile, selectedProfile)
    local row = self:AcquireProfileRow(index)
    local isActive = activeProfile and activeProfile.id == profile.id
    local isSelected = selectedProfile and selectedProfile.id == profile.id

    row.profileID = profile.id
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 2, -self.contentHeight)
    row.name:SetText(profile.title)
    row.description:SetText(profile.description or "")

    local state = isActive and "Active" or "Available"
    if isSelected then
        state = state .. " · Selected preview"
        row.name:SetTextColor(
            COLORS.gold[1],
            COLORS.gold[2],
            COLORS.gold[3]
        )
        row.background:SetColorTexture(0.20, 0.15, 0.06, 0.9)
    else
        row.name:SetTextColor(
            COLORS.normal[1],
            COLORS.normal[2],
            COLORS.normal[3]
        )
        row.background:SetColorTexture(0.08, 0.06, 0.03, 0.65)
    end
    row.metadata:SetText("v" .. tostring(profile.version) .. " · " .. state)

    self.contentHeight = self.contentHeight + 66
end

function UI:HideProfileRows()
    for _, row in ipairs(self.profileRows) do
        row:Hide()
    end
end

function UI:AcquireHistoryRow(index)
    local row = self.historyRows[index]
    if not row then
        row = CreateFrame("Button", nil, self.content)
        row:SetSize(430, 44)

        local background = row:CreateTexture(nil, "BACKGROUND")
        row.background = background
        background:SetAllPoints()
        background:SetColorTexture(0.08, 0.06, 0.03, 0.65)

        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(0.35, 0.28, 0.12, 0.35)
        row:SetHighlightTexture(highlight)

        local name = row:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlightSmall"
        )
        row.name = name
        name:SetPoint("TOPLEFT", 10, -7)
        name:SetPoint("TOPRIGHT", -10, -7)
        name:SetJustifyH("LEFT")

        local metadata = row:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontDisableSmall"
        )
        row.metadata = metadata
        metadata:SetPoint("BOTTOMLEFT", 10, 6)
        metadata:SetPoint("BOTTOMRIGHT", -10, 6)
        metadata:SetJustifyH("LEFT")

        row:SetScript("OnClick", function(clicked)
            self:SelectSnapshot(clicked.snapshotID)
        end)
        self.historyRows[index] = row
    end

    row:Show()
    return row
end

function UI:AddHistoryRow(snapshot, index)
    local row = self:AcquireHistoryRow(index)
    row.snapshotID = snapshot.id
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 2, -self.contentHeight)

    local selected = snapshot.id == self.selectedSnapshotID
    row.name:SetText(
        UI.TruncateSnapshotName(snapshot.name)
    )
    if selected then
        row.name:SetTextColor(
            COLORS.gold[1],
            COLORS.gold[2],
            COLORS.gold[3]
        )
        row.background:SetColorTexture(0.20, 0.15, 0.06, 0.9)
    else
        row.name:SetTextColor(
            COLORS.normal[1],
            COLORS.normal[2],
            COLORS.normal[3]
        )
        row.background:SetColorTexture(0.08, 0.06, 0.03, 0.65)
    end
    row.metadata:SetText(UI.SnapshotMetadata(snapshot))

    self.contentHeight = self.contentHeight + 48
end

function UI:HideHistoryRows()
    for _, row in ipairs(self.historyRows) do
        row:Hide()
    end
end

function UI:AddRow(text, color, spacing, fontObject)
    local row = self:AcquireRow()
    local inset = self.rowInset or 0
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 2 + inset, -self.contentHeight)
    row:SetWidth(430 - (inset * 2))
    row:SetFontObject(
        _G[fontObject or "GameFontHighlightSmall"]
            or GameFontHighlightSmall
    )
    row:SetTextColor(color[1], color[2], color[3])
    row:SetText(text)

    local height = math.max(16, row:GetStringHeight()) + (spacing or 4)
    self.contentHeight = self.contentHeight + height
end

function UI:HideSelectedProfilePanel()
    self.rowInset = 0
    self.selectedProfileBackground:Hide()
    self.selectedProfileTopBorder:Hide()
    self.selectedProfileBottomBorder:Hide()
end

function UI:BeginSelectedProfilePanel()
    self.contentHeight = self.contentHeight + 12
    local top = self.contentHeight

    self.selectedProfileBackground:ClearAllPoints()
    self.selectedProfileBackground:SetPoint(
        "TOPLEFT",
        self.content,
        "TOPLEFT",
        0,
        -top
    )
    self.selectedProfileBackground:Show()

    self.selectedProfileTopBorder:ClearAllPoints()
    self.selectedProfileTopBorder:SetPoint(
        "TOPLEFT",
        self.content,
        "TOPLEFT",
        0,
        -top
    )
    self.selectedProfileTopBorder:SetPoint(
        "TOPRIGHT",
        self.content,
        "TOPRIGHT",
        0,
        -top
    )
    self.selectedProfileTopBorder:Show()

    self.contentHeight = self.contentHeight + 12
    self.rowInset = 10
end

function UI:FinishSelectedProfilePanel()
    self.rowInset = 0
    self.contentHeight = self.contentHeight + 12
    local bottom = self.contentHeight

    self.selectedProfileBackground:SetPoint(
        "BOTTOMRIGHT",
        self.content,
        "TOPRIGHT",
        0,
        -bottom
    )

    self.selectedProfileBottomBorder:ClearAllPoints()
    self.selectedProfileBottomBorder:SetPoint(
        "BOTTOMLEFT",
        self.content,
        "TOPLEFT",
        0,
        -bottom
    )
    self.selectedProfileBottomBorder:SetPoint(
        "BOTTOMRIGHT",
        self.content,
        "TOPRIGHT",
        0,
        -bottom
    )
    self.selectedProfileBottomBorder:Show()
end

function UI:AddCategory(name, changes)
    if #changes == 0 then
        return
    end

    self:AddRow(
        CATEGORY_LABELS[name] .. " · " .. #changes,
        COLORS.gold,
        6,
        "GameFontNormal"
    )

    if name == "actions" then
        self:AddRow(UI.ActionPreview(AutoMod.Preset), COLORS.muted, 8)
    end

    for _, change in ipairs(changes) do
        local detail = "• " .. UI.DescribeChange(name, change)
        if name == "actions" and change.before.kind then
            local previous = displayActionName(
                change.before.name,
                change.before.kind
            )
            detail = detail .. "  (replaces " .. previous .. ")"
        end
        self:AddRow(detail, COLORS.normal, 3)
    end

    self.contentHeight = self.contentHeight + 4
end

function UI:SetStatus(text, color)
    self.status:SetText(text)
    self.status:SetTextColor(color[1], color[2], color[3])
end

function UI:SetButtonEnabled(button, enabled)
    if enabled then
        button:Enable()
    else
        button:Disable()
    end
end

function UI:SetMode(mode)
    if mode ~= "history" then
        mode = "setup"
    end

    self.mode = mode
    self.notice = nil
    if mode ~= "history" and self.detailsFrame then
        self.detailsFrame:Hide()
    end
    self:Refresh()
end

function UI:SelectProfile(profileID)
    local result = AutoMod.Profiles:Select(self.database, profileID)
    if not result.ok then
        self.notice = {
            text = result.error,
            color = COLORS.red,
        }
        self:Refresh()
        return
    end

    AutoMod.Preset = result.profile
    self.mode = "setup"
    self.notice = {
        text = "Previewing "
            .. result.profile.title
            .. ". Nothing has changed on your character.",
        color = COLORS.normal,
    }
    if self.detailsFrame then
        self.detailsFrame:Hide()
    end
    self:Refresh()
end

function UI:SetProfileTextStatus(text, color)
    self.profileTextStatus:SetText(text)
    self.profileTextStatus:SetTextColor(
        color[1],
        color[2],
        color[3]
    )
end

local function showWidget(widget, shown)
    if not widget then
        return
    end
    if shown then
        widget:Show()
    else
        widget:Hide()
    end
end

function UI:SetProfileBuilderText(text, selectAll)
    self.profileBuilderRendering = true
    if type(self.profileTextInput.Enable) == "function" then
        self.profileTextInput:Enable()
    end
    self.profileTextInput:SetText(text or "")
    self.profileTextInput:SetHeight(UI.ProfileTextHeight(text))
    self.profileTextScroll:UpdateScrollChildRect()
    if selectAll then
        self.profileTextInput:SetFocus()
        self.profileTextInput:HighlightText()
    elseif type(self.profileTextInput.ClearFocus) == "function" then
        self.profileTextInput:ClearFocus()
    end
    self.profileBuilderRendering = false
end

function UI:RefreshProfileBuilderChrome()
    if not self.profileTextProgress then
        return
    end

    local step = self.profileBuilderStep or 1
    local numericStep = step == "saved" and 3 or step
    self.profileTextProgress:SetText(
        step == "saved" and "Saved" or "Step " .. numericStep .. " of 3"
    )
    for index, segment in ipairs(
        self.profileTextProgressSegments or {}
    ) do
        if index <= numericStep then
            segment:SetColorTexture(1.0, 0.82, 0.2, 0.95)
        else
            segment:SetColorTexture(0.2, 0.18, 0.13, 0.9)
        end
    end

    if step == 1 then
        self.profileTextStepTitle:SetText(
            self.profileBuilderView == "profile"
                    and "Selected Profile"
                or "Copy LLM Request"
        )
        self.profileTextInstructions:SetText(
            self.profileBuilderView == "profile"
                    and "This is the selected profile's raw export. Copy it for backup or sharing, or return to the LLM request."
                or "Copy this request into an LLM. It contains the character and selected profile; the LLM will guide the conversation."
        )
        showWidget(self.profileTextExportButton, true)
        showWidget(self.profileTextPromptButton, true)
        self:SetButtonEnabled(
            self.profileTextExportButton,
            self.profileBuilderView ~= "profile"
        )
        self:SetButtonEnabled(
            self.profileTextPromptButton,
            self.profileBuilderView ~= "prompt"
        )
        showWidget(self.profileTextBackButton, false)
        showWidget(self.profileTextPrimaryButton, true)
        self.profileTextPrimaryButton:SetText(
            self.profileBuilderView == "profile"
                    and "Back to LLM Request"
                or "I've Copied It"
        )
        self.profileTextInput:Enable()
    elseif step == 2 then
        self.profileTextStepTitle:SetText("Paste Finished Profile")
        self.profileTextInstructions:SetText(
            "After the LLM finishes guiding you, paste its complete AUTOMOD_PROFILE_V1 result here."
        )
        showWidget(self.profileTextExportButton, false)
        showWidget(self.profileTextPromptButton, false)
        showWidget(self.profileTextBackButton, true)
        showWidget(self.profileTextPrimaryButton, true)
        self.profileTextPrimaryButton:SetText("Validate Profile")
        self:SetButtonEnabled(self.profileTextPrimaryButton, true)
        self.profileTextInput:Enable()
    elseif step == 3 then
        self.profileTextStepTitle:SetText("Review and Save")
        self.profileTextInstructions:SetText(
            "Review the complete profile preview below. Saving changes only the selected profile preview, never the character."
        )
        showWidget(self.profileTextExportButton, false)
        showWidget(self.profileTextPromptButton, false)
        showWidget(self.profileTextBackButton, true)
        showWidget(self.profileTextPrimaryButton, true)
        self.profileTextPrimaryButton:SetText(
            self.profileBuilderDraftReview
                    and self.profileBuilderDraftReview.actionLabel
                or "Save Profile"
        )
        self:SetButtonEnabled(
            self.profileTextPrimaryButton,
            self.profileBuilderDraftReview ~= nil
        )
        self.profileTextInput:Disable()
    else
        self.profileTextStepTitle:SetText("Saved")
        self.profileTextInstructions:SetText(
            "The profile is selected as a preview. Return to Profiles to review the live changes and apply when ready."
        )
        showWidget(self.profileTextExportButton, false)
        showWidget(self.profileTextPromptButton, false)
        showWidget(self.profileTextBackButton, false)
        showWidget(self.profileTextPrimaryButton, true)
        self.profileTextPrimaryButton:SetText("Return to Profiles")
        self:SetButtonEnabled(self.profileTextPrimaryButton, true)
        self.profileTextInput:Disable()
    end
end

function UI:OpenProfileBuilder()
    self.profileBuilderStep = 1
    self.profileBuilderView = "prompt"
    self.profileBuilderDraftText = nil
    self.profileBuilderDraftProfile = nil
    self.profileBuilderDraftReview = nil
    self.pendingProfileReplacementText = nil
    self.profileTextFrame:Show()
    self:ShowLLMPrompt()
end

function UI:ShowProfileText()
    local exported, text = pcall(
        AutoMod.ProfileCodec.Export,
        AutoMod.Preset
    )
    self.profileTextFrame:Show()
    if not exported then
        self:SetProfileTextStatus(
            "Could not export this profile: " .. tostring(text),
            COLORS.red
        )
        return
    end

    self.profileBuilderStep = 1
    self.profileBuilderView = "profile"
    self:SetCopyableProfileText(text)
    self:RefreshProfileBuilderChrome()
    self:SetProfileTextStatus(
        "Selected profile highlighted. Copy with Cmd/Ctrl+C.",
        COLORS.normal
    )
end

function UI:SetCopyableProfileText(text)
    self.profileTextFrame:Show()
    self:SetProfileBuilderText(text, true)
end

function UI:ShowLLMPrompt()
    self.profileTextFrame:Show()
    local captured, context = pcall(
        AutoMod.API.CaptureCharacterContext,
        AutoMod.API
    )
    if not captured then
        self:SetProfileTextStatus(
            "Could not read this character: " .. tostring(context),
            COLORS.red
        )
        return
    end

    local exported, profileText = pcall(
        AutoMod.ProfileCodec.Export,
        AutoMod.Preset
    )
    if not exported then
        self:SetProfileTextStatus(
            "Could not export the selected profile: "
                .. tostring(profileText),
            COLORS.red
        )
        return
    end

    local built, prompt = pcall(
        AutoMod.LLMPrompt.Build,
        context,
        profileText,
        AutoMod.Preset
    )
    if not built then
        self:SetProfileTextStatus(
            "Could not build the LLM prompt: " .. tostring(prompt),
            COLORS.red
        )
        return
    end

    self.profileBuilderStep = 1
    self.profileBuilderView = "prompt"
    self:SetCopyableProfileText(prompt)
    self:RefreshProfileBuilderChrome()
    self:SetProfileTextStatus(
        "Request highlighted. Copy with Cmd/Ctrl+C and paste it into your LLM. AutoMod sends nothing.",
        COLORS.normal
    )
end

function UI:BeginProfilePaste()
    self.profileBuilderStep = 2
    self.profileBuilderDraftText = nil
    self.profileBuilderDraftProfile = nil
    self.profileBuilderDraftReview = nil
    self:SetProfileBuilderText("", false)
    self.profileTextInput:SetFocus()
    self:RefreshProfileBuilderChrome()
    self:SetProfileTextStatus(
        "Paste the complete LLM result, then validate it.",
        COLORS.normal
    )
end

function UI:ValidateProfileBuilderText()
    local text = self.profileTextInput:GetText()
    local decoded, result = pcall(
        AutoMod.ProfileCodec.Decode,
        text,
        AutoMod.Planner
    )
    if not decoded then
        self:SetProfileTextStatus(
            "Profile validation failed safely: " .. tostring(result),
            COLORS.red
        )
        return
    end
    if not result.ok then
        self:SetProfileTextStatus(result.error, COLORS.red)
        return
    end

    local existing = AutoMod.Profiles:Get(result.profile.id)
    local review = UI.ProfileDraftReview(result.profile, existing)
    self.profileBuilderDraftText = text
    self.profileBuilderDraftProfile = result.profile
    self.profileBuilderDraftReview = review
    self.profileBuilderStep = 3
    self:SetProfileBuilderText(review.text, false)
    self:RefreshProfileBuilderChrome()
    self:SetProfileTextStatus(
        "Profile validated. Review everything before saving.",
        COLORS.green
    )
end

function UI:ProfileBuilderBack()
    if self.profileBuilderStep == 3 then
        self.profileBuilderStep = 2
        self:SetProfileBuilderText(
            self.profileBuilderDraftText or "",
            false
        )
        self.profileTextInput:SetFocus()
        self:RefreshProfileBuilderChrome()
        self:SetProfileTextStatus(
            "Edit the pasted profile if needed, then validate it again.",
            COLORS.normal
        )
    elseif self.profileBuilderStep == 2 then
        self:ShowLLMPrompt()
    elseif self.profileBuilderStep == "saved" then
        self.profileTextFrame:Hide()
    end
end

function UI:ProfileBuilderPrimaryAction()
    if self.profileBuilderStep == 1 then
        if self.profileBuilderView == "profile" then
            self:ShowLLMPrompt()
        else
            self:BeginProfilePaste()
        end
    elseif self.profileBuilderStep == 2 then
        self:ValidateProfileBuilderText()
    elseif self.profileBuilderStep == 3 then
        self:SaveProfileBuilderDraft()
    elseif self.profileBuilderStep == "saved" then
        self.profileTextFrame:Hide()
        self.frame:Show()
        self:Refresh()
    end
end

function UI:ShowProfileBuilderSaved(result, successVerb)
    self.profileBuilderStep = "saved"
    self.profileBuilderDraftProfile = result.profile
    self:SetProfileBuilderText(
        table.concat({
            "SAVED",
            "",
            tostring(result.profile.title)
                .. " v"
                .. tostring(result.profile.version),
            "",
            successVerb
                .. " as the selected profile preview.",
            "Your character has not changed.",
            "",
            "Return to Profiles to inspect every live change and click Apply Profile when ready.",
        }, "\n"),
        false
    )
    self:RefreshProfileBuilderChrome()
    self:SetProfileTextStatus(
        successVerb
            .. " "
            .. tostring(result.profile.title)
            .. " as a preview.",
        COLORS.green
    )
end

function UI:SaveProfileBuilderDraft()
    if not self.profileBuilderDraftReview
        or not self.profileBuilderDraftText
    then
        self:SetProfileTextStatus(
            "Validate a profile before saving it.",
            COLORS.red
        )
        return
    end

    if self.profileBuilderDraftReview.operation == "replace" then
        self:RequestReplaceProfileText(self.profileBuilderDraftText)
        return
    end

    local result = self:ApplyProfileText(
        AutoMod.ProfileCodec.Import,
        self.profileBuilderDraftText,
        "Imported"
    )
    if result then
        self:ShowProfileBuilderSaved(result, "Imported")
    end
end

function UI:ApplyProfileText(operation, text, successVerb)
    local previousMatch = self.currentProfileMatch
    local imported, result = pcall(
        operation,
        text,
        self.database,
        AutoMod.Profiles,
        AutoMod.Planner
    )
    if not imported then
        self:SetProfileTextStatus(
            "Profile operation failed safely: " .. tostring(result),
            COLORS.red
        )
        return
    end
    if not result.ok then
        self:SetProfileTextStatus(result.error, COLORS.red)
        return
    end

    if result.replaced
        and previousMatch
        and previousMatch.id == result.profile.id
    then
        self.database.profileTransitionSource = previousMatch
    end

    AutoMod.Profiles:Select(self.database, result.profile.id)
    AutoMod.Preset = result.profile
    local normalized = AutoMod.ProfileCodec.Export(result.profile)
    self.profileTextInput:SetText(normalized)
    self.profileTextInput:SetHeight(UI.ProfileTextHeight(normalized))
    self.profileTextScroll:UpdateScrollChildRect()

    local versionNote = result.versionAdjusted
            and " Its version was advanced to v"
                .. result.profile.version
                .. "."
        or ""
    self:SetProfileTextStatus(
        successVerb
            .. " "
            .. result.profile.title
            .. "."
            .. versionNote
            .. " Review the preview, then use Apply Profile when ready.",
        COLORS.green
    )
    self.notice = {
        text = successVerb
            .. " "
            .. result.profile.title
            .. " as a preview. Nothing has changed on your character.",
        color = COLORS.green,
    }
    self.mode = "setup"
    self:Refresh()
    return result
end

function UI:ImportProfileText()
    self:ApplyProfileText(
        AutoMod.ProfileCodec.Import,
        self.profileTextInput:GetText(),
        "Imported"
    )
end

function UI:RequestReplaceProfileText(profileText)
    self.pendingProfileReplacementText = nil
    local text = profileText or self.profileTextInput:GetText()
    local decoded, result = pcall(
        AutoMod.ProfileCodec.Decode,
        text,
        AutoMod.Planner
    )
    if not decoded then
        self:SetProfileTextStatus(
            "Profile validation failed safely: " .. tostring(result),
            COLORS.red
        )
        return
    end
    if not result.ok then
        self:SetProfileTextStatus(result.error, COLORS.red)
        return
    end
    if not AutoMod.Profiles:Get(result.profile.id) then
        self:SetProfileTextStatus(
            'Profile id "'
                .. result.profile.id
                .. '" does not exist. Use Import to add it.',
            COLORS.red
        )
        return
    end
    if not StaticPopup_Show then
        self:SetProfileTextStatus(
            "Replace confirmation is unavailable. Nothing changed.",
            COLORS.red
        )
        return
    end

    self.pendingProfileReplacementText = text
    self:SetProfileTextStatus(
        "Confirm Replace Profile to overwrite "
            .. result.profile.title
            .. ".",
        COLORS.orange
    )
    StaticPopup_Show(
        "AUTOMOD_REPLACE_PROFILE",
        result.profile.title
    )
end

function UI:ConfirmReplaceProfileText()
    local text = self.pendingProfileReplacementText
    self.pendingProfileReplacementText = nil
    if not text then
        self:SetProfileTextStatus(
            "No profile replacement is waiting for confirmation.",
            COLORS.red
        )
        return
    end

    local result = self:ApplyProfileText(
        AutoMod.ProfileCodec.Replace,
        text,
        "Replaced"
    )
    if result and self.profileTextProgress then
        self:ShowProfileBuilderSaved(result, "Replaced")
    end
end

function UI:CancelReplaceProfileText()
    self.pendingProfileReplacementText = nil
    self:SetProfileTextStatus(
        "Replace canceled. Nothing changed.",
        COLORS.normal
    )
end

function UI:SelectSnapshot(snapshotID)
    self.selectedSnapshotID = snapshotID
    self.notice = nil
    self:Refresh()
    self:RefreshSnapshotDetails()
    self.detailsFrame:Show()
end

function UI:ConfigureSetupFooter()
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.setupTab, "BOTTOMLEFT", -2, -8)
    self.scroll:SetPoint("BOTTOMRIGHT", -34, 92)

    self.footerLine:ClearAllPoints()
    self.footerLine:SetPoint("BOTTOMLEFT", 14, 82)
    self.footerLine:SetPoint("BOTTOMRIGHT", -14, 82)

    self.undoButton:ClearAllPoints()
    self.undoButton:SetSize(140, 30)
    self.undoButton:SetPoint("BOTTOMLEFT", 18, 42)
    self.undoButton:SetText("Undo Latest")
    self.undoButton:Show()

    self.applyButton:ClearAllPoints()
    self.applyButton:SetSize(140, 30)
    self.applyButton:SetPoint("BOTTOMRIGHT", -18, 42)
    self.applyButton:SetText("Apply Profile")
    self.applyButton:Show()

    self.profileTextButton:ClearAllPoints()
    self.profileTextButton:SetSize(140, 30)
    self.profileTextButton:SetPoint("BOTTOM", 0, 42)
    self.profileTextButton:Show()

    self.hint:SetText(
        "Selecting previews only. Apply Profile changes controls out of combat."
    )
end

function UI:ConfigureHistoryFooter(selected, recovery)
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.setupTab, "BOTTOMLEFT", -2, -8)
    self.scroll:SetPoint("BOTTOMRIGHT", -34, 92)

    self.footerLine:ClearAllPoints()
    self.footerLine:SetPoint("BOTTOMLEFT", 14, 82)
    self.footerLine:SetPoint("BOTTOMRIGHT", -14, 82)

    self.undoButton:ClearAllPoints()
    self.undoButton:SetSize(210, 30)
    self.undoButton:SetPoint("BOTTOMLEFT", 18, 42)
    self.undoButton:SetText("Finish Recovery")

    self.applyButton:ClearAllPoints()
    self.applyButton:SetSize(220, 30)
    self.applyButton:SetText("View Details")
    if recovery then
        self.undoButton:Show()
        self.applyButton:SetPoint("BOTTOMRIGHT", -18, 42)
    else
        self.undoButton:Hide()
        self.applyButton:SetPoint("BOTTOM", 0, 42)
    end
    self.applyButton:Show()
    self.profileTextButton:Hide()

    self.hint:SetText(
        "Restore points are per character. Opening details changes nothing."
    )

    local outOfCombat = not AutoMod.API:IsInCombat()
    self:SetButtonEnabled(
        self.undoButton,
        recovery ~= nil and outOfCombat
    )
    self:SetButtonEnabled(
        self.applyButton,
        selected ~= nil
    )
end

local function characterName()
    if type(UnitName) == "function" then
        local name = UnitName("player")
        if name and name ~= "" then
            return name
        end
    end

    return "this character"
end

function UI:RefreshSnapshotDetails()
    local selected = AutoMod.History.Get(
        self.database,
        self.selectedSnapshotID
    )
    if not selected then
        self.detailsFrame:Hide()
        return
    end

    local preview = UI.SnapshotPreview(selected)
    self.detailsMetadata:SetText(
        UI.SnapshotMetadata(selected)
            .. " · Preview only"
    )
    if not self.detailsNameInput:HasFocus() then
        self.detailsNameInput:SetText(preview.name)
    end
    if not self.detailsNotesInput:HasFocus() then
        self.detailsNotesInput:SetText(preview.notes)
        self.detailsNotesInput:SetHeight(
            UI.NotesEditorHeight(preview.notes)
        )
        self.detailsNotesScroll:UpdateScrollChildRect()
    end

    self.detailsRowCount = 0
    self.detailsContentHeight = 0
    for _, row in ipairs(self.detailsRows) do
        row:Hide()
    end

    if #preview.changes == 0 then
        self:AddDetailsRow(
            "No managed changes are stored in this restore point.",
            COLORS.muted,
            4
        )
    else
        for _, change in ipairs(preview.changes) do
            self:AddDetailsRow("• " .. change, COLORS.normal, 5)
        end
    end
    self.detailsChangesContent:SetHeight(
        math.max(self.detailsContentHeight, 1)
    )

    local recovery = AutoMod.History.GetRecovery(self.database)
    local inCombat = AutoMod.API:IsInCombat()
    self:SetButtonEnabled(
        self.detailsDeleteButton,
        recovery == nil
    )
    self:SetButtonEnabled(
        self.detailsSaveButton,
        recovery == nil
    )
    self:SetButtonEnabled(
        self.detailsRestoreButton,
        recovery == nil and not inCombat
    )
    if recovery then
        self.detailsNameInput:Disable()
        self.detailsNotesInput:Disable()
        self.detailsHint:SetText(
            "Finish recovery before editing, deleting, or restoring."
        )
    elseif inCombat then
        self.detailsNameInput:Enable()
        self.detailsNotesInput:Enable()
        self.detailsHint:SetText(
            "Preview and notes are available now; restoring waits for combat to end."
        )
    else
        self.detailsNameInput:Enable()
        self.detailsNotesInput:Enable()
        self.detailsHint:SetText(
            "Previewing and editing do not change your character."
        )
    end
end

function UI:RefreshHistory(preset, plan)
    local snapshots = self.database.snapshots or {}
    local recovery = AutoMod.History.GetRecovery(self.database)

    self.subtitle:SetText(
        "Restore Points"
            .. "  •  "
            .. characterName()
            .. "  •  "
            .. #snapshots
            .. " restore points"
    )

    if self.notice then
        self:SetStatus(self.notice.text, self.notice.color)
    elseif recovery then
        self:SetStatus(
            "Recovery is needed before another restore point can be used.",
            COLORS.red
        )
    elseif AutoMod.API:IsInCombat() then
        self:SetStatus(
            "You can browse and edit notes now; restore waits until combat ends.",
            COLORS.orange
        )
    elseif #snapshots == 0 then
        self:SetStatus(
            "Apply a profile to create this character's first restore point.",
            COLORS.muted
        )
    else
        self:SetStatus(
            "Select a restore point to open its details. Nothing changes until you restore.",
            COLORS.normal
        )
    end

    self:AddRow(
        "Restore Points · " .. #snapshots,
        COLORS.gold,
        5,
        "GameFontNormal"
    )
    self:AddRow(
        UI.HistoryScopeText(characterName()),
        COLORS.muted,
        8
    )

    if recovery then
        self:AddRow(
            "Recovery needed",
            COLORS.red,
            4,
            "GameFontNormal"
        )
        self:AddRow(
            "• Finish restoring the interrupted setup before using restore points.",
            COLORS.normal,
            3
        )
        for _, detail in ipairs(
            UI.FormatRecoveryErrors(self.database.recoveryErrors)
        ) do
            self:AddRow("• " .. detail, COLORS.normal, 3)
        end
        self.contentHeight = self.contentHeight + 6
    end

    if #snapshots == 0 then
        self.selectedSnapshotID = nil
        self:AddRow(
            "No restore points yet. AutoMod saves one before each successful Apply or Restore.",
            COLORS.muted,
            4
        )
    else
        if not AutoMod.History.Get(
            self.database,
            self.selectedSnapshotID
        ) then
            self.selectedSnapshotID = snapshots[1].id
        end
        for index, snapshot in ipairs(snapshots) do
            self:AddHistoryRow(snapshot, index)
        end
    end

    local selected = AutoMod.History.Get(
        self.database,
        self.selectedSnapshotID
    )
    self.content:SetHeight(math.max(self.contentHeight, 1))
    self:ConfigureHistoryFooter(selected, recovery)
    if self.detailsFrame:IsShown() then
        self:RefreshSnapshotDetails()
    end
end

function UI:Refresh()
    AutoMod.History.Initialize(self.database)
    local profiles = AutoMod.Profiles:All()
    local preset = AutoMod.Profiles:Selected(self.database)
    local activeProfile = AutoMod.Profiles:Active(self.database)
    AutoMod.Preset = preset
    local state = AutoMod.API:CaptureState(preset)
    local plan = AutoMod.Planner.BuildPlan(preset, state)
    self.plan = plan

    local function planCandidate(candidate)
        if candidate == preset then
            return plan
        end

        local candidateState = AutoMod.API:CaptureState(candidate)
        return AutoMod.Planner.BuildPlan(candidate, candidateState)
    end

    local transitionSource = self.database.profileTransitionSource
    if transitionSource
        and AutoMod.Profiles:ProfileMatches(
            transitionSource,
            planCandidate
        )
    then
        self.currentProfileMatch = transitionSource
    else
        self.database.profileTransitionSource = nil
        self.currentProfileMatch = AutoMod.Profiles:FindMatching(
            self.database,
            planCandidate
        )
    end

    self.subtitle:SetText(
        preset.title
            .. "  •  v"
            .. preset.version
            .. "  •  "
            .. (
                activeProfile and activeProfile.id == preset.id
                    and "Active"
                    or "Preview"
            )
    )

    self.rowCount = 0
    self.contentHeight = 0
    for _, row in ipairs(self.rows) do
        row:Hide()
    end
    self:HideProfileRows()
    self:HideHistoryRows()
    self:HideSelectedProfilePanel()

    local snapshotCount = #(self.database.snapshots or {})
    local labels = UI.NavigationLabels(#profiles, snapshotCount)
    self.setupTab:SetText(labels.setup)
    self.historyTab:SetText(labels.history)
    if self.mode == "history" then
        self:RefreshHistory(preset, plan)
        return
    end

    self:ConfigureSetupFooter()

    self:AddRow(
        "Profiles · " .. #profiles,
        COLORS.gold,
        5,
        "GameFontNormal"
    )
    self:AddRow(
        "Select a profile to preview its controls and notes. Selection alone changes nothing.",
        COLORS.muted,
        8
    )
    for index, profile in ipairs(profiles) do
        self:AddProfileRow(profile, index, activeProfile, preset)
    end
    self:BeginSelectedProfilePanel()
    self:AddRow(
        "Selected Profile",
        COLORS.gold,
        4,
        "GameFontNormal"
    )
    self:AddRow(
        preset.title .. " · v" .. tostring(preset.version),
        COLORS.normal,
        3,
        "GameFontNormal"
    )
    if preset.description and preset.description ~= "" then
        self:AddRow(preset.description, COLORS.muted, 8)
    end

    if #plan.errors > 0 then
        if self.notice then
            self:SetStatus(self.notice.text, self.notice.color)
        else
            self:SetStatus(
                "Setup needs attention before anything can change.",
                COLORS.red
            )
        end
        self:AddRow("Setup needs attention", COLORS.red, 6, "GameFontNormal")
        for _, err in ipairs(plan.errors) do
            self:AddRow("• " .. err, COLORS.normal, 3)
        end
    else
        if self.notice then
            self:SetStatus(self.notice.text, self.notice.color)
        elseif AutoMod.History.GetRecovery(self.database) then
            self:SetStatus(
                "Recovery is still needed. Click Undo Latest to retry.",
                COLORS.red
            )
        elseif AutoMod.API:IsInCombat() then
            self:SetStatus(
                "Finish combat to apply. Nothing has changed yet.",
                COLORS.orange
            )
        elseif plan.totalChanges == 0 then
            local isActiveRevision = self.database.activeProfileID == preset.id
                and self.database.lastAppliedPresetID == preset.id
                and self.database.lastAppliedPresetVersion == preset.version
            if isActiveRevision then
                self:SetStatus(
                    preset.title .. " is active and your setup matches.",
                    COLORS.green
                )
            else
                self:SetStatus(
                    "Ready to activate "
                        .. preset.title
                        .. ". Your controls already match, so no restore point is needed.",
                    COLORS.normal
                )
            end
        else
            if self.currentProfileMatch then
                self:SetStatus(
                    plan.totalChanges
                        .. " changes switch from "
                        .. self.currentProfileMatch.title
                        .. ". Known profiles switch without a Restore Point.",
                    COLORS.normal
                )
            else
                self:SetStatus(
                    plan.totalChanges
                        .. " changes are ready. Your custom setup will be saved as a Restore Point.",
                    COLORS.normal
                )
            end
        end

        self:AddCategory("macros", plan.macros)
        self:AddCategory("actions", plan.actions)
        self:AddCategory("bindings", plan.bindings)
        self:AddCategory("cvars", plan.cvars)

        if #plan.skipped > 0 then
            self:AddRow(
                "Available as you level · " .. #plan.skipped,
                COLORS.gold,
                6,
                "GameFontNormal"
            )
            for _, skipped in ipairs(plan.skipped) do
                self:AddRow(
                    "• "
                        .. skipped.name
                        .. " will be placed after you learn it.",
                    COLORS.muted,
                    3
                )
            end
        end

        if plan.totalChanges == 0 and #plan.skipped == 0 then
            self:AddRow(
                "Everything in this profile already matches your character.",
                COLORS.green,
                4,
                "GameFontNormal"
            )
        end

        local usageRows = UI.UsageNoteRows(preset.usageNotes)
        if #usageRows > 0 then
            self:AddRow(
                "How to use this setup",
                COLORS.gold,
                6,
                "GameFontNormal"
            )
            for _, note in ipairs(usageRows) do
                self:AddRow(note, COLORS.normal, 4)
            end
        end
    end

    local recoveryDetails = self.notice and self.notice.details
    if not recoveryDetails
        and AutoMod.History.GetRecovery(self.database)
    then
        recoveryDetails = UI.FormatRecoveryErrors(
            self.database.recoveryErrors
        )
    end

    if recoveryDetails and #recoveryDetails > 0 then
        self:AddRow("Recovery needed", COLORS.red, 6, "GameFontNormal")
        for _, detail in ipairs(recoveryDetails) do
            self:AddRow("• " .. detail, COLORS.normal, 3)
        end
    end

    self:FinishSelectedProfilePanel()
    self.content:SetHeight(math.max(self.contentHeight, 1))

    local isActiveRevision = self.database.activeProfileID == preset.id
        and self.database.lastAppliedPresetID == preset.id
        and self.database.lastAppliedPresetVersion == preset.version
    local canApply = not AutoMod.API:IsInCombat()
        and #plan.errors == 0
        and (plan.totalChanges > 0 or not isActiveRevision)
        and not AutoMod.History.GetRecovery(self.database)
    self:SetButtonEnabled(self.applyButton, canApply)
    self:SetButtonEnabled(
        self.undoButton,
        not AutoMod.API:IsInCombat()
            and (
                AutoMod.History.GetRecovery(self.database) ~= nil
                or AutoMod.History.Latest(self.database) ~= nil
            )
    )
end

function UI:PrimaryAction()
    if self.mode == "history" then
        self:RefreshSnapshotDetails()
        self.detailsFrame:Show()
    else
        self:Apply()
    end
end

function UI:SecondaryAction()
    if self.mode == "history" then
        if AutoMod.History.GetRecovery(self.database) then
            self:Undo()
        end
    else
        self:Undo()
    end
end

function UI:Apply()
    self.notice = nil
    self:Refresh()

    local profile = AutoMod.Preset
    local previousProfile = self.currentProfileMatch
    if AutoMod.API:IsInCombat() then
        self.notice = {
            text = "Finish combat before applying a profile.",
            color = COLORS.orange,
        }
        self:Refresh()
        return
    end
    if AutoMod.History.GetRecovery(self.database) then
        self.notice = {
            text = "Finish recovery before applying a profile.",
            color = COLORS.red,
        }
        self:Refresh()
        return
    end
    if #self.plan.errors > 0 then
        self.notice = {
            text = "This profile needs attention before it can be applied.",
            color = COLORS.red,
        }
        self:Refresh()
        return
    end

    if self.plan.totalChanges == 0 then
        AutoMod.Profiles:Activate(self.database, profile.id)
        AutoMod.Reconciler.MarkAppliedRevision(profile, self.database)
        self.database.profileTransitionSource = nil
        self.notice = {
            text = profile.title
                .. " is now active. Your controls already matched, so no restore point was created.",
            color = COLORS.green,
        }
        self:Refresh()
        return
    end

    local result = AutoMod.Engine.Apply(
        profile.id,
        self.plan,
        AutoMod.API,
        self.database,
        profile.version,
        profile.title,
        {
            retainRestorePoint = previousProfile == nil,
        }
    )

    if result.ok then
        AutoMod.Profiles:Activate(self.database, profile.id)
        AutoMod.Reconciler.MarkAppliedRevision(
            profile,
            self.database
        )
        self.database.profileTransitionSource = nil
        self.notice = {
            text = profile.title .. " is now active. "
                .. result.appliedCount
                .. " changes applied. "
                .. (
                    result.restorePointCreated
                        and "Your custom setup is saved as a Restore Point."
                        or "Switched from a known profile without creating a Restore Point."
                ),
            color = COLORS.green,
        }
    elseif result.rolledBack then
        self.notice = {
            text = "Apply stopped safely and your previous setup was restored: "
                .. result.error,
            color = COLORS.orange,
        }
    elseif result.rollbackErrors and #result.rollbackErrors > 0 then
        self.notice = {
            text = "Some changes could not be restored. Click Undo Latest to retry.",
            color = COLORS.red,
            details = UI.FormatRecoveryErrors(result.rollbackErrors),
        }
    else
        self.notice = {
            text = "Setup was not fully applied: " .. result.error,
            color = COLORS.red,
        }
    end

    self:Refresh()
end

function UI:SaveSnapshotDetails()
    local snapshot = AutoMod.History.Get(
        self.database,
        self.selectedSnapshotID
    )
    if not snapshot then
        self.notice = {
            text = "Select a restore point first.",
            color = COLORS.red,
        }
        self:Refresh()
        return
    end

    local renamed = AutoMod.History.Rename(
        self.database,
        snapshot.id,
        self.detailsNameInput:GetText()
    )
    if not renamed.ok then
        self.notice = {
            text = renamed.error,
            color = COLORS.red,
        }
        self:Refresh()
        return
    end

    local noted = AutoMod.History.SetNotes(
        self.database,
        snapshot.id,
        self.detailsNotesInput:GetText()
    )
    if not noted.ok then
        self.notice = {
            text = noted.error,
            color = COLORS.red,
        }
        self:Refresh()
        return
    end

    self.notice = {
        text = "Restore point name and notes saved.",
        color = COLORS.green,
    }
    self:Refresh()
    self:RefreshSnapshotDetails()
end

function UI:RequestRestoreSelected()
    local snapshot = AutoMod.History.Get(
        self.database,
        self.selectedSnapshotID
    )
    if not snapshot then
        return
    end

    if type(StaticPopup_Show) == "function" then
        StaticPopup_Show("AUTOMOD_RESTORE_SNAPSHOT", snapshot.name)
    else
        self:RestoreSelected()
    end
end

function UI:SuppressRestoredProfile(result)
    local profile = result
        and AutoMod.Profiles:Get(result.presetID)
    if not profile then
        return false
    end

    return AutoMod.Reconciler.SuppressAfterUndo(
        profile,
        result,
        self.database
    )
end

function UI:RestoreSelected()
    self.notice = nil
    local result = AutoMod.Engine.RestoreSnapshot(
        self.selectedSnapshotID,
        AutoMod.API,
        self.database
    )

    if result.ok then
        self:SuppressRestoredProfile(result)
        self.notice = {
            text = result.restoredCount
                .. " settings restored. The setup you replaced was saved as a new Restore Point.",
            color = COLORS.green,
        }
    elseif result.rolledBack then
        self.notice = {
            text = "Restore stopped safely and the setup you had was put back: "
                .. result.error,
            color = COLORS.orange,
        }
    elseif result.rollbackErrors and #result.rollbackErrors > 0 then
        self.notice = {
            text = "Restore needs recovery before another restore point can be used.",
            color = COLORS.red,
            details = UI.FormatRecoveryErrors(result.rollbackErrors),
        }
    else
        self.notice = {
            text = result.error,
            color = COLORS.red,
        }
    end

    self:Refresh()
end

function UI:RequestDeleteSelected()
    local snapshot = AutoMod.History.Get(
        self.database,
        self.selectedSnapshotID
    )
    if not snapshot then
        return
    end

    if type(StaticPopup_Show) == "function" then
        StaticPopup_Show("AUTOMOD_DELETE_SNAPSHOT", snapshot.name)
    else
        self:DeleteSelected()
    end
end

function UI:DeleteSelected()
    local result = AutoMod.History.Delete(
        self.database,
        self.selectedSnapshotID
    )
    if result.ok then
        self.selectedSnapshotID = nil
        self.detailsFrame:Hide()
        self.notice = {
            text = "Restore point deleted.",
            color = COLORS.green,
        }
    else
        self.notice = {
            text = result.error,
            color = COLORS.red,
        }
    end

    self:Refresh()
end

function UI:Undo()
    self.notice = nil

    local result = AutoMod.Engine.Undo(AutoMod.API, self.database)
    if result.ok then
        self:SuppressRestoredProfile(result)
        self.notice = {
            text = result.restoredCount
                .. " previous settings restored. The setup you replaced is saved as a Restore Point.",
            color = COLORS.green,
        }
    elseif result.restoreErrors and #result.restoreErrors > 0 then
        self.notice = {
            text = "Some previous settings could not be restored. Click Undo Latest to retry.",
            color = COLORS.red,
            details = UI.FormatRecoveryErrors(result.restoreErrors),
        }
    else
        self.notice = {
            text = result.error,
            color = COLORS.red,
        }
    end

    self:Refresh()
end

function UI:Show()
    self.notice = nil
    self.frame:Show()
    self:Refresh()
end

function UI:ShowHistory()
    self.mode = "history"
    self:Show()
end

function UI:Toggle()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end
