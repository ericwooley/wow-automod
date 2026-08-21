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

function UI.ProfileDeleteAvailability(profile, database, registry)
    if type(profile) ~= "table" then
        return {
            enabled = false,
            label = "Delete Profile",
            reason = "Select a profile first.",
        }
    end
    if type(registry) ~= "table"
        or type(registry.All) ~= "function"
    then
        return {
            enabled = false,
            label = "Delete Profile",
            reason = "Profile list is unavailable.",
        }
    end

    if #registry:All() <= 1 then
        return {
            enabled = false,
            label = "Delete Profile",
            reason = "The last profile cannot be deleted. Create another profile first.",
        }
    end

    return {
        enabled = true,
        label = "Delete Profile",
        reason = "",
    }
end

function UI.ProfileResetAvailability(profile, registry)
    local visible = type(profile) == "table"
        and type(registry) == "table"
        and type(registry.IsBuiltIn) == "function"
        and type(registry.IsOverride) == "function"
        and registry:IsBuiltIn(profile.id)
        and registry:IsOverride(profile.id)
    if not visible then
        return {
            enabled = false,
            visible = false,
            label = "Reset Built-in",
        }
    end

    return {
        enabled = true,
        visible = true,
        label = "Reset Built-in",
    }
end

function UI.ProfileDraftTargetError(mode, draftProfile, selected, registry)
    if type(draftProfile) ~= "table" then
        return "profile data is missing."
    end
    if registry
        and type(registry.IsAvailable) == "function"
        and not registry:IsAvailable(draftProfile)
    then
        return "the profile class or race does not match this character."
    end
    if mode == "create" then
        if registry and registry:Get(draftProfile.id) then
            return 'id "'
                .. draftProfile.id
                .. '" already exists. Choose another id or use Replace Selected.'
        end
        return
    end

    if mode == "replace"
        and (
            not selected
            or (
                draftProfile.id ~= selected.id
                and (
                    not AutoMod.ProfileCodec
                    or type(
                        AutoMod.ProfileCodec.SameProfileFamily
                    ) ~= "function"
                    or not AutoMod.ProfileCodec.SameProfileFamily(
                        draftProfile.id,
                        selected.id
                    )
                )
            )
        )
    then
        return "the profile id must remain "
            .. tostring(selected and selected.id or "unchanged")
            .. "."
    end
end

function UI.ProfileRowMetadata(profile, state, isSelected)
    local selected = isSelected and " · Selected preview" or ""
    return "ID: "
        .. tostring(profile and profile.id or "Unknown")
        .. " · "
        .. tostring(state or "Available")
        .. selected
end

function UI.ProfileRevisionState(profile, database)
    database = database or {}
    if type(profile) == "table"
        and database.activeProfileID == profile.id
        and database.lastAppliedPresetID == profile.id
        and database.lastAppliedPresetVersion == profile.version
    then
        return "Active"
    end

    return "Preview"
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

local function displayAutomaticApply(value)
    if value == true then
        return "Enabled"
    elseif value == false then
        return "Disabled"
    end

    return "Not set (disabled)"
end

local function displayRequirement(value)
    if value == nil or tostring(value) == "" then
        return "Any"
    end
    return tostring(value)
end

local function displayMacroScope(value)
    if value == true then
        return "Per-character"
    elseif value == false then
        return "Account-wide"
    end

    return "Scope not set"
end

local function displayMacroMetadata(macro)
    if type(macro) ~= "table" then
        return "missing"
    end
    return displayMacroScope(macro.perCharacter)
        .. ", icon "
        .. tostring(macro.icon or "default")
end

local function displayProfileAction(action)
    if type(action) ~= "table" then
        return "empty"
    end

    local actionName = tostring(action.label or action.name or "Unknown")
    if action.label
        and action.name
        and action.label ~= action.name
    then
        actionName = actionName
            .. " ("
            .. tostring(action.name)
            .. ")"
    end

    return tostring(action.kind or "unknown")
        .. " "
        .. actionName
        .. (action.optional and " (optional)" or " (required)")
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
    local operation = replacing and "replace" or "create"
    local actionLabel = replacing
            and "Replace Profile"
        or "Create Profile"
    local lines = {
        replacing and "REPLACE EXISTING PROFILE" or "CREATE NEW PROFILE",
        "",
        tostring(profile.title or "Untitled profile"),
        "ID: " .. tostring(profile.id or "Unknown"),
    }

    if replacing then
        lines[#lines + 1] = "Replacing: "
            .. tostring(existingProfile.title or existingProfile.id)
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "PURPOSE"
    lines[#lines + 1] = tostring(
        profile.description ~= "" and profile.description
            or "No description supplied."
    )
    lines[#lines + 1] = ""
    lines[#lines + 1] = "PROFILE RULES"
    lines[#lines + 1] = "• Automatic apply: "
        .. displayAutomaticApply(profile.autoApply)
    local requirements = profile.requirements or {}
    lines[#lines + 1] = "• Class requirement: "
        .. displayRequirement(requirements.class)
    lines[#lines + 1] = "• Race requirement: "
        .. displayRequirement(requirements.race)
    if #(profile.variables or {}) > 0 then
        local labels = {}
        for _, definition in ipairs(profile.variables) do
            labels[#labels + 1] = tostring(definition.label)
        end
        lines[#lines + 1] = "• Requested at Apply: "
            .. table.concat(labels, ", ")
    end
    lines[#lines + 1] = ""

    local differences = {}
    if replacing then
        local existingRequirements = existingProfile.requirements or {}
        if profile.autoApply ~= existingProfile.autoApply then
            differences[#differences + 1] =
                "Automatic apply changed: "
                    .. displayAutomaticApply(existingProfile.autoApply)
                    .. " → "
                    .. displayAutomaticApply(profile.autoApply)
        end
        if requirements.class ~= existingRequirements.class then
            differences[#differences + 1] =
                "Class requirement changed: "
                    .. displayRequirement(existingRequirements.class)
                    .. " → "
                    .. displayRequirement(requirements.class)
        end
        if requirements.race ~= existingRequirements.race then
            differences[#differences + 1] =
                "Race requirement changed: "
                    .. displayRequirement(existingRequirements.race)
                    .. " → "
                    .. displayRequirement(requirements.race)
        end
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
            function(changeType, name, currentMacro, draftMacro)
                if changeType == "removed" then
                    return 'Macro "'
                        .. name
                        .. '" no longer managed; its current in-game value stays unchanged.'
                end
                local detail = 'Macro "'
                    .. name
                    .. '" '
                    .. changeType
                if currentMacro or draftMacro then
                    detail = detail
                        .. ": "
                        .. displayMacroMetadata(currentMacro)
                        .. " → "
                        .. displayMacroMetadata(draftMacro)
                end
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
                if changeType == "removed" then
                    return "Action slot "
                        .. slot
                        .. " no longer managed; its current in-game value stays unchanged."
                end
                return "Action slot "
                    .. slot
                    .. " "
                    .. changeType
                    .. ": "
                    .. displayProfileAction(currentAction)
                    .. " → "
                    .. displayProfileAction(draftAction)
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
                if changeType == "removed" then
                    return displayKey(key)
                        .. " no longer managed; its current in-game binding stays unchanged."
                end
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
                if changeType == "removed" then
                    return (CVAR_LABELS[name] or name)
                        .. " no longer managed; its current in-game value stays unchanged."
                end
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
        for _, macro in ipairs(profile.macros or {}) do
            local detail = 'Macro "'
                .. tostring(macro.name or "Unnamed")
                .. '" ('
                .. displayMacroMetadata(macro)
                .. ")"
            if macro.body and macro.body ~= "" then
                detail = detail .. ":\n" .. macro.body
            end
            differences[#differences + 1] = detail
        end
        for _, setting in ipairs(profile.cvars or {}) do
            differences[#differences + 1] =
                (CVAR_LABELS[setting.name] or setting.name or "Setting")
                    .. ": "
                    .. displaySettingValue(setting.value)
        end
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
    lines[#lines + 1] = "MANAGED ACTIONS"
    if #(profile.actions or {}) == 0 then
        lines[#lines + 1] = "• No managed actions."
    else
        for _, action in ipairs(profile.actions or {}) do
            lines[#lines + 1] = "• Slot "
                .. tostring(action.slot or "?")
                .. ": "
                .. displayProfileAction(action)
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "MAIN ACTION BAR (SLOTS 1-12)"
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

function UI:Initialize(database, globalDatabase)
    self.database = database
    self.globalDatabase = globalDatabase
        or AutoMod.GlobalDatabase
        or {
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
    applyButton:SetText("Create Profile")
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
    profileTextButton:SetText("Manage Profile")
    profileTextButton:SetScript("OnClick", function()
        self:OpenProfileManager()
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
        StaticPopupDialogs.AUTOMOD_DELETE_PROFILE = {
            text = "Delete \"%s\"?\n\nThis profile stays removed from this character after login or /reload. If it has a built-in version, that version is removed too. Your current controls stay in place, and another profile is selected without applying it.",
            button1 = "Delete Profile",
            button2 = "Cancel",
            OnAccept = function()
                AutoMod.UI:ConfirmDeleteProfile()
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        }
        StaticPopupDialogs.AUTOMOD_RESET_BUILTIN_PROFILE = {
            text = "Reset \"%s\"?\n\nThis removes your saved replacement and restores AutoMod's built-in profile. Your controls do not change until you click Apply Profile.",
            button1 = "Reset Built-in",
            button2 = "Cancel",
            OnAccept = function()
                AutoMod.UI:ConfirmResetBuiltIn()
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
    self:InitializeProfileDetailsFrame()
    self:InitializeProfileTextFrame()
    self:InitializeLLMPromptFrame()
    self:InitializeGlobalInstructionsFrame()
    self:InitializeProfileVariablesFrame()
    frame:SetScript("OnHide", function()
        self.detailsFrame:Hide()
        self.profileDetailsFrame:Hide()
        self.profileTextFrame:Hide()
        self.promptFrame:Hide()
        self.globalInstructionsFrame:Hide()
        self.profileVariablesFrame:Hide()
    end)
end

function UI:InitializeProfileVariablesFrame()
    local frame = CreateFrame(
        "Frame",
        "AutoModProfileVariablesFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.profileVariablesFrame = frame
    frame:SetSize(520, 500)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:Hide()
    if frame.TitleText then
        frame.TitleText:SetText("Profile Values")
    end

    local instructions = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    self.profileVariablesInstructions = instructions
    instructions:SetPoint("TOPLEFT", 20, -40)
    instructions:SetPoint("TOPRIGHT", -20, -40)
    instructions:SetJustifyH("LEFT")
    instructions:SetWordWrap(true)
    instructions:SetText(
        "Enter the group values for this apply. Saved values appear as defaults."
    )

    self.profileVariableRows = {}
    local status = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    self.profileVariablesStatus = status
    status:SetPoint("BOTTOMLEFT", 20, 72)
    status:SetPoint("BOTTOMRIGHT", -20, 72)
    status:SetJustifyH("LEFT")

    local cancel = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    cancel:SetSize(140, 30)
    cancel:SetPoint("BOTTOMLEFT", 20, 28)
    cancel:SetText("Cancel")
    cancel:SetScript("OnClick", function()
        frame:Hide()
    end)

    local apply = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    apply:SetSize(180, 30)
    apply:SetPoint("BOTTOMRIGHT", -20, 28)
    apply:SetText("Apply Profile")
    apply:SetScript("OnClick", function()
        self:ConfirmProfileVariables()
    end)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModProfileVariablesFrame")
    end
end

function UI:OpenProfileVariables(profile)
    self.pendingVariableProfile = profile
    self.database.profileVariables =
        type(self.database.profileVariables) == "table"
            and self.database.profileVariables
        or {}
    local saved = self.database.profileVariables[profile.id] or {}

    for _, row in ipairs(self.profileVariableRows) do
        row.label:Hide()
        row.input:Hide()
    end
    for index, definition in ipairs(profile.variables or {}) do
        local row = self.profileVariableRows[index]
        if not row then
            local label = self.profileVariablesFrame:CreateFontString(
                nil,
                "OVERLAY",
                "GameFontNormal"
            )
            local input = CreateFrame(
                "EditBox",
                nil,
                self.profileVariablesFrame,
                "InputBoxTemplate"
            )
            input:SetSize(280, 28)
            input:SetAutoFocus(false)
            input:SetMaxLetters(64)
            input:SetScript("OnEnterPressed", function(edit)
                edit:ClearFocus()
                self:ConfirmProfileVariables()
            end)
            row = { label = label, input = input }
            self.profileVariableRows[index] = row
        end
        row.definition = definition
        row.label:ClearAllPoints()
        row.label:SetPoint("TOPLEFT", 28, -88 - ((index - 1) * 44))
        row.label:SetText(definition.label)
        row.label:Show()
        row.input:ClearAllPoints()
        row.input:SetPoint("TOPRIGHT", -28, -80 - ((index - 1) * 44))
        row.input:SetText(saved[definition.name] or "")
        row.input:Show()
    end
    self.profileVariablesStatus:SetText("")
    self.profileVariablesFrame:Show()
    if self.profileVariableRows[1] then
        self.profileVariableRows[1].input:SetFocus()
    end
end

function UI:ConfirmProfileVariables()
    local profile = self.pendingVariableProfile
    if not profile then
        return
    end
    local values = {}
    for index, definition in ipairs(profile.variables or {}) do
        values[definition.name] =
            self.profileVariableRows[index].input:GetText()
    end
    local result = AutoMod.Planner.ResolveVariables(profile, values)
    if not result.ok then
        self.profileVariablesStatus:SetText(result.error)
        self.profileVariablesStatus:SetTextColor(
            COLORS.red[1],
            COLORS.red[2],
            COLORS.red[3]
        )
        return
    end

    local state = AutoMod.API:CaptureState(result.profile)
    local plan = AutoMod.Planner.BuildPlan(result.profile, state)
    if #plan.errors > 0 then
        self.profileVariablesStatus:SetText(plan.errors[1])
        self.profileVariablesStatus:SetTextColor(
            COLORS.red[1],
            COLORS.red[2],
            COLORS.red[3]
        )
        return
    end
    self.database.profileVariables[profile.id] = values
    self.profileVariablesFrame:Hide()
    self.pendingVariableProfile = nil
    self:ApplyResolvedProfile(result.profile, plan)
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

function UI:InitializeProfileDetailsFrame()
    local details = CreateFrame(
        "Frame",
        "AutoModProfileDetailsFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.profileDetailsFrame = details
    details:SetSize(560, 650)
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
        details.TitleText:SetText("Profile Details")
    end

    local metadata = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )
    self.profileDetailsMetadata = metadata
    metadata:SetPoint("TOPLEFT", 18, -36)
    metadata:SetPoint("TOPRIGHT", -18, -36)
    metadata:SetJustifyH("LEFT")

    local status = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    self.profileDetailsStatus = status
    status:SetPoint("TOPLEFT", metadata, "BOTTOMLEFT", 0, -7)
    status:SetPoint("TOPRIGHT", metadata, "BOTTOMRIGHT", 0, -7)
    status:SetJustifyH("LEFT")
    status:SetJustifyV("TOP")
    status:SetWordWrap(true)

    local scroll = CreateFrame(
        "ScrollFrame",
        "AutoModProfileDetailsScrollFrame",
        details,
        "UIPanelScrollFrameTemplate"
    )
    self.profileDetailsScroll = scroll
    scroll:SetPoint("TOPLEFT", 16, -92)
    scroll:SetPoint("BOTTOMRIGHT", -34, 102)

    local content = CreateFrame("Frame", nil, scroll)
    self.profileDetailsContent = content
    content:SetSize(504, 1)
    scroll:SetScrollChild(content)

    local footerLine = details:CreateTexture(nil, "ARTWORK")
    footerLine:SetColorTexture(0.34, 0.28, 0.16, 0.75)
    footerLine:SetPoint("BOTTOMLEFT", 14, 90)
    footerLine:SetPoint("BOTTOMRIGHT", -14, 90)
    footerLine:SetHeight(1)

    local closeButton = CreateFrame(
        "Button",
        nil,
        details,
        "UIPanelButtonTemplate"
    )
    self.profileDetailsCloseButton = closeButton
    closeButton:SetSize(180, 30)
    closeButton:SetPoint("BOTTOMLEFT", 18, 46)
    closeButton:SetText("Close")
    closeButton:SetScript("OnClick", function()
        details:Hide()
    end)

    local applyButton = CreateFrame(
        "Button",
        nil,
        details,
        "UIPanelButtonTemplate"
    )
    self.profileDetailsApplyButton = applyButton
    applyButton:SetSize(220, 30)
    applyButton:SetPoint("BOTTOMRIGHT", -18, 46)
    applyButton:SetText("Apply Profile")
    applyButton:SetScript("OnClick", function()
        self:Apply()
    end)

    local hint = details:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontDisableSmall"
    )
    self.profileDetailsHint = hint
    hint:SetPoint("BOTTOMLEFT", 18, 18)
    hint:SetPoint("BOTTOMRIGHT", -18, 18)
    hint:SetJustifyH("CENTER")
    hint:SetText(
        "Previewing does not change your character. Apply works out of combat."
    )

    self.profileDetailsRows = {}

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModProfileDetailsFrame")
    end
end

function UI.ProfileTextHeight(text)
    local visualLines = 0
    for line in string.gmatch(
        tostring(text or "") .. "\n",
        "(.-)\n"
    ) do
        visualLines = visualLines + math.max(
            1,
            math.ceil(#line / 72)
        )
    end
    return math.max(390, visualLines * 15 + 20)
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
        frame.TitleText:SetText("Manage Profile")
    end

    local selectedBackground = frame:CreateTexture(nil, "BACKGROUND")
    selectedBackground:SetPoint("TOPLEFT", 14, -30)
    selectedBackground:SetPoint("TOPRIGHT", -14, -30)
    selectedBackground:SetHeight(50)
    selectedBackground:SetColorTexture(0.12, 0.09, 0.035, 0.8)

    local selectedTitle = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )
    self.profileManagerSelectedTitle = selectedTitle
    selectedTitle:SetPoint("TOPLEFT", 24, -39)
    selectedTitle:SetPoint("TOPRIGHT", -24, -39)
    selectedTitle:SetJustifyH("LEFT")

    local selectedMetadata = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontDisableSmall"
    )
    self.profileManagerSelectedMetadata = selectedMetadata
    selectedMetadata:SetPoint("TOPLEFT", 24, -61)
    selectedMetadata:SetPoint("TOPRIGHT", -24, -61)
    selectedMetadata:SetJustifyH("LEFT")

    local copyButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileManagerCopyButton = copyButton
    self.profileTextExportButton = copyButton
    copyButton:SetSize(134, 26)
    copyButton:SetPoint("TOPLEFT", 26, -88)
    copyButton:SetText("Copy Profile")
    copyButton:SetScript("OnClick", function()
        self:ShowProfileText(true)
    end)

    local replaceButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileManagerReplaceButton = replaceButton
    replaceButton:SetSize(134, 26)
    replaceButton:SetPoint("LEFT", copyButton, "RIGHT", 8, 0)
    replaceButton:SetText("Replace Selected")
    replaceButton:SetScript("OnClick", function()
        self:BeginProfileReplace()
    end)

    local resetButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileManagerResetButton = resetButton
    resetButton:SetSize(134, 26)
    resetButton:SetPoint("LEFT", replaceButton, "RIGHT", 8, 0)
    resetButton:SetText("Reset Built-in")
    resetButton:SetScript("OnClick", function()
        self:RequestResetBuiltIn()
    end)

    local deleteButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileManagerDeleteButton = deleteButton
    deleteButton:SetSize(134, 26)
    deleteButton:SetPoint("LEFT", resetButton, "RIGHT", 8, 0)
    deleteButton:SetText("Delete Profile")
    deleteButton:SetScript("OnClick", function()
        self:RequestDeleteProfile()
    end)

    local heading = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )
    self.profileManagerHeading = heading
    self.profileTextStepTitle = heading
    heading:SetPoint("TOPLEFT", 18, -128)
    heading:SetPoint("TOPRIGHT", -18, -128)
    heading:SetJustifyH("LEFT")
    heading:SetText("Selected Profile")

    local instructions = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    self.profileTextInstructions = instructions
    instructions:SetPoint("TOPLEFT", 18, -150)
    instructions:SetPoint("TOPRIGHT", -18, -150)
    instructions:SetJustifyH("LEFT")
    instructions:SetJustifyV("TOP")
    instructions:SetWordWrap(true)
    instructions:SetText(
        "Raw profile text for backup or sharing."
    )

    local container = CreateFrame("Frame", nil, frame)
    container:SetPoint("TOPLEFT", 18, -181)
    container:SetPoint("BOTTOMRIGHT", -18, 122)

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
    input:SetHeight(270)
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
        local currentText = edit:GetText()
        local textChanged =
            currentText ~= self.profileManagerObservedText
        self.profileManagerObservedText = currentText
        edit:SetHeight(UI.ProfileTextHeight(currentText))
        scroll:UpdateScrollChildRect()
        if not self.profileManagerRendering
            and textChanged
            and (
                self.profileManagerMode == "create"
                or self.profileManagerMode == "replace"
            )
        then
            self.profileManagerDraftText = nil
            self.profileManagerDraftProfile = nil
            self.profileManagerDraftReview = nil
            self.profileManagerValidationError = nil
            local verb = self.profileManagerMode == "replace"
                    and "replace"
                or "create"
            if self.profileManagerHeading then
                self:RefreshProfileManagerChrome()
            end
            self:SetProfileTextStatus(
                "Paste a complete AUTOMOD_PROFILE_V1 profile, then click "
                    .. (
                        verb == "replace"
                            and "Replace Profile."
                        or "Validate Profile."
                    ),
                COLORS.normal
            )
        end
    end)
    input:SetScript("OnEscapePressed", function(edit)
        edit:ClearFocus()
    end)
    scroll:SetScrollChild(input)

    local promptButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileTextPromptButton = promptButton
    promptButton:SetSize(172, 28)
    promptButton:SetPoint("BOTTOMLEFT", 18, 48)
    promptButton:SetText("Open Helper Prompt")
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
    backButton:SetSize(120, 30)
    backButton:SetPoint("LEFT", promptButton, "RIGHT", 8, 0)
    backButton:SetText("Cancel")
    backButton:SetScript("OnClick", function()
        self:CancelProfileManagerEdit()
    end)

    local primaryButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.profileTextPrimaryButton = primaryButton
    self.profileTextReplaceButton = primaryButton
    primaryButton:SetSize(172, 30)
    primaryButton:SetPoint("BOTTOMRIGHT", -18, 48)
    primaryButton:SetText("Validate Profile")
    primaryButton:SetScript("OnClick", function(button)
        self:RunProfileManagerPrimaryAction(
            button and button.autoModAction
        )
    end)

    local status = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    self.profileTextStatus = status
    status:SetPoint("BOTTOMLEFT", 18, 84)
    status:SetPoint("BOTTOMRIGHT", -18, 84)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)
    status:SetText(
        "Choose an action above. Nothing changes on your character until Apply Profile."
    )

    self.profileManagerMode = "view"

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModProfileTextFrame")
    end
end

function UI:InitializeLLMPromptFrame()
    local frame = CreateFrame(
        "Frame",
        "AutoModLLMPromptFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.promptFrame = frame
    frame:SetSize(680, 620)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(100)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnHide", function()
        if self.promptTextInput
            and type(self.promptTextInput.ClearFocus) == "function"
        then
            self.promptTextInput:ClearFocus()
        end
    end)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("Helper Prompt")
    end

    local instructions = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    instructions:SetPoint("TOPLEFT", 18, -38)
    instructions:SetPoint("TOPRIGHT", -18, -38)
    instructions:SetJustifyH("LEFT")
    instructions:SetWordWrap(true)
    instructions:SetText(
        "Copy this prompt into an LLM. Close this window when you are done; your pasted profile draft is kept separately."
    )

    local container = CreateFrame("Frame", nil, frame)
    container:SetPoint("TOPLEFT", 18, -76)
    container:SetPoint("BOTTOMRIGHT", -18, 122)

    local background = container:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.04, 0.04, 0.04, 0.9)

    local scroll = CreateFrame(
        "ScrollFrame",
        "AutoModLLMPromptScrollFrame",
        container,
        "UIPanelScrollFrameTemplate"
    )
    self.promptTextScroll = scroll
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)

    local input = CreateFrame("EditBox", nil, scroll)
    self.promptTextInput = input
    input:SetWidth(608)
    input:SetHeight(390)
    input:SetAutoFocus(false)
    input:SetMultiLine(true)
    input:SetMaxLetters(AutoMod.LLMPrompt.MAX_TEXT_LENGTH or 65535)
    input:SetFontObject(
        _G.GameFontHighlightSmall or GameFontHighlightSmall
    )
    input:SetScript("OnTextChanged", function(edit)
        edit:SetHeight(UI.ProfileTextHeight(edit:GetText()))
        scroll:UpdateScrollChildRect()
    end)
    input:SetScript("OnEscapePressed", function(edit)
        edit:ClearFocus()
    end)
    scroll:SetScrollChild(input)

    local selectButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.promptSelectButton = selectButton
    selectButton:SetSize(220, 30)
    selectButton:SetPoint("BOTTOMLEFT", 18, 48)
    selectButton:SetText("Select Prompt to Copy")
    selectButton:SetScript("OnClick", function()
        self:SelectLLMPrompt()
    end)

    local closeButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.promptCloseButton = closeButton
    closeButton:SetSize(140, 30)
    closeButton:SetPoint("BOTTOMRIGHT", -18, 48)
    closeButton:SetText("Close")
    closeButton:SetScript("OnClick", function()
        self:CloseLLMPrompt()
    end)

    local globalInstructionsButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.promptGlobalInstructionsButton = globalInstructionsButton
    globalInstructionsButton:SetSize(200, 30)
    globalInstructionsButton:SetPoint(
        "RIGHT",
        closeButton,
        "LEFT",
        -8,
        0
    )
    globalInstructionsButton:SetText("Global Instructions")
    globalInstructionsButton:SetScript("OnClick", function()
        self:ShowGlobalInstructions()
    end)

    local status = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    self.promptStatus = status
    status:SetPoint("BOTTOMLEFT", 18, 84)
    status:SetPoint("BOTTOMRIGHT", -18, 84)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)
    status:SetText("The prompt will be selected for copying.")

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModLLMPromptFrame")
    end
end

function UI:InitializeGlobalInstructionsFrame()
    local frame = CreateFrame(
        "Frame",
        "AutoModGlobalInstructionsFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.globalInstructionsFrame = frame
    frame:SetSize(620, 500)
    frame:SetPoint("CENTER")
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(110)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetScript("OnHide", function()
        if self.globalInstructionsInput
            and type(self.globalInstructionsInput.ClearFocus) == "function"
        then
            self.globalInstructionsInput:ClearFocus()
        end
    end)
    frame:Hide()

    if frame.TitleText then
        frame.TitleText:SetText("Global Instructions")
    end

    local instructions = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    instructions:SetPoint("TOPLEFT", 18, -38)
    instructions:SetPoint("TOPRIGHT", -18, -38)
    instructions:SetJustifyH("LEFT")
    instructions:SetWordWrap(true)
    instructions:SetText(
        "These instructions apply to every character and appear in each helper prompt. Add preferences that you do not want to repeat."
    )

    local container = CreateFrame("Frame", nil, frame)
    container:SetPoint("TOPLEFT", 18, -84)
    container:SetPoint("BOTTOMRIGHT", -18, 122)

    local background = container:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.04, 0.04, 0.04, 0.9)

    local scroll = CreateFrame(
        "ScrollFrame",
        "AutoModGlobalInstructionsScrollFrame",
        container,
        "UIPanelScrollFrameTemplate"
    )
    self.globalInstructionsScroll = scroll
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)

    local input = CreateFrame("EditBox", nil, scroll)
    self.globalInstructionsInput = input
    input:SetWidth(548)
    input:SetHeight(290)
    input:SetAutoFocus(false)
    input:SetMultiLine(true)
    input:SetMaxLetters(
        AutoMod.LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH or 8000
    )
    input:SetFontObject(
        _G.GameFontHighlightSmall or GameFontHighlightSmall
    )
    input:SetScript("OnTextChanged", function(edit)
        edit:SetHeight(UI.ProfileTextHeight(edit:GetText()))
        scroll:UpdateScrollChildRect()
    end)
    input:SetScript("OnEscapePressed", function(edit)
        edit:ClearFocus()
    end)
    scroll:SetScrollChild(input)

    local cancelButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.globalInstructionsCancelButton = cancelButton
    cancelButton:SetSize(140, 30)
    cancelButton:SetPoint("BOTTOMLEFT", 18, 48)
    cancelButton:SetText("Cancel")
    cancelButton:SetScript("OnClick", function()
        frame:Hide()
    end)

    local saveButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.globalInstructionsSaveButton = saveButton
    saveButton:SetSize(180, 30)
    saveButton:SetPoint("BOTTOMRIGHT", -18, 48)
    saveButton:SetText("Save Instructions")
    saveButton:SetScript("OnClick", function()
        self:SaveGlobalInstructions()
    end)

    local status = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    self.globalInstructionsStatus = status
    status:SetPoint("BOTTOMLEFT", 18, 84)
    status:SetPoint("BOTTOMRIGHT", -18, 84)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)
    status:SetText(
        "AutoMod saves this text for all characters on this account."
    )

    if UISpecialFrames then
        table.insert(
            UISpecialFrames,
            "AutoModGlobalInstructionsFrame"
        )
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

function UI:AcquireProfileDetailsRow()
    local index = self.profileDetailsRowCount + 1
    self.profileDetailsRowCount = index

    local row = self.profileDetailsRows[index]
    if not row then
        row = self.profileDetailsContent:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontHighlightSmall"
        )
        row:SetJustifyH("LEFT")
        row:SetJustifyV("TOP")
        row:SetWordWrap(true)
        row:SetWidth(494)
        self.profileDetailsRows[index] = row
    end

    row:Show()
    return row
end

function UI:AddProfileDetailsRow(text, color, spacing, fontObject)
    local row = self:AcquireProfileDetailsRow()
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 2, -self.profileDetailsContentHeight)
    row:SetFontObject(
        _G[fontObject or "GameFontHighlightSmall"]
            or GameFontHighlightSmall
    )
    row:SetTextColor(color[1], color[2], color[3])
    row:SetText(text)

    local height = math.max(16, row:GetStringHeight()) + (spacing or 4)
    self.profileDetailsContentHeight =
        self.profileDetailsContentHeight + height
end

function UI:AddProfileDetailsCategory(name, changes, profile)
    if #changes == 0 then
        return
    end

    self:AddProfileDetailsRow(
        CATEGORY_LABELS[name] .. " · " .. #changes,
        COLORS.gold,
        6,
        "GameFontNormal"
    )

    if name == "actions" then
        self:AddProfileDetailsRow(
            UI.ActionPreview(profile),
            COLORS.muted,
            8
        )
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
        self:AddProfileDetailsRow(detail, COLORS.normal, 3)
    end

    self.profileDetailsContentHeight =
        self.profileDetailsContentHeight + 4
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

function UI:AddProfileRow(profile, index, selectedProfile)
    local row = self:AcquireProfileRow(index)
    local isActive = UI.ProfileRevisionState(
        profile,
        self.database
    ) == "Active"
    local isSelected = selectedProfile and selectedProfile.id == profile.id

    row.profileID = profile.id
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 2, -self.contentHeight)
    row.name:SetText(profile.title)
    row.description:SetText(profile.description or "")

    local state = isActive and "Active" or "Available"
    if isSelected then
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
    row.metadata:SetText(
        UI.ProfileRowMetadata(profile, state, isSelected)
    )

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
    if mode == "history" and self.profileDetailsFrame then
        self.profileDetailsFrame:Hide()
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
    if AutoMod.Minimap
        and AutoMod.Minimap.notesFrame
        and AutoMod.Minimap.notesFrame:IsShown()
    then
        AutoMod.Minimap:RefreshNotes()
    end
    self:OpenSelectedProfileDetails()
end

function UI:OpenSelectedProfileDetails()
    if self.profileDetailsFrame then
        self:RefreshProfileDetails()
        self.profileDetailsFrame:Show()
    end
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

function UI:SetProfileManagerText(text, selectAll)
    local renderedText = text or ""
    self.profileManagerRendering = true
    self.profileManagerObservedText = renderedText
    if type(self.profileTextInput.Enable) == "function" then
        self.profileTextInput:Enable()
    end
    self.profileTextInput:SetText(renderedText)
    self.profileTextInput:SetHeight(
        UI.ProfileTextHeight(renderedText)
    )
    self.profileTextScroll:UpdateScrollChildRect()
    if selectAll then
        self.profileTextInput:SetFocus()
        self.profileTextInput:HighlightText()
    else
        if type(self.profileTextInput.HighlightText) == "function" then
            self.profileTextInput:HighlightText(0, 0)
        end
        if type(self.profileTextInput.ClearFocus) == "function" then
            self.profileTextInput:ClearFocus()
        end
    end
    self.profileManagerRendering = false
end

function UI:SetPromptStatus(text, color)
    self.promptStatus:SetText(text)
    self.promptStatus:SetTextColor(
        color[1],
        color[2],
        color[3]
    )
end

function UI:SetPromptText(text, selectAll)
    self.promptTextInput:SetText(text or "")
    self.promptTextInput:SetHeight(UI.ProfileTextHeight(text))
    self.promptTextScroll:UpdateScrollChildRect()
    if selectAll then
        self.promptTextInput:SetFocus()
        self.promptTextInput:HighlightText()
    else
        if type(self.promptTextInput.HighlightText) == "function" then
            self.promptTextInput:HighlightText(0, 0)
        end
        if type(self.promptTextInput.ClearFocus) == "function" then
            self.promptTextInput:ClearFocus()
        end
    end
end

function UI:SelectLLMPrompt()
    self.promptTextInput:SetFocus()
    self.promptTextInput:HighlightText()
    self:SetPromptStatus(
        "Prompt selected. Copy with Cmd/Ctrl+C, then close this window.",
        COLORS.normal
    )
end

function UI:CloseLLMPrompt()
    if type(self.promptTextInput.ClearFocus) == "function" then
        self.promptTextInput:ClearFocus()
    end
    self.promptFrame:Hide()
end

function UI:ShowGlobalInstructions()
    local instructions = ""
    if type(self.globalDatabase) == "table"
        and type(self.globalDatabase.llmInstructions) == "string"
    then
        instructions = self.globalDatabase.llmInstructions
    end

    self.globalInstructionsInput:SetText(instructions)
    self.globalInstructionsFrame:Show()
    self.globalInstructionsInput:SetFocus()
    if type(self.globalInstructionsInput.SetCursorPosition) == "function" then
        self.globalInstructionsInput:SetCursorPosition(#instructions)
    end
end

function UI:SaveGlobalInstructions()
    local instructions = self.globalInstructionsInput:GetText() or ""
    local maximum =
        AutoMod.LLMPrompt.MAX_GLOBAL_INSTRUCTIONS_LENGTH or 8000
    if #instructions > maximum then
        self.globalInstructionsStatus:SetText(
            "Shorten the instructions before you save them."
        )
        self.globalInstructionsStatus:SetTextColor(
            COLORS.red[1],
            COLORS.red[2],
            COLORS.red[3]
        )
        return
    end

    self.globalDatabase.llmInstructions = instructions
    if type(self.globalInstructionsInput.ClearFocus) == "function" then
        self.globalInstructionsInput:ClearFocus()
    end
    self.globalInstructionsFrame:Hide()
    if self.promptFrame:IsShown() then
        self:ShowLLMPrompt()
    end
end

function UI:SetProfileBuilderText(text, selectAll)
    self:SetProfileManagerText(text, selectAll)
end

function UI:RefreshProfileManagerHeader()
    local mode = self.profileManagerMode or "view"
    if mode == "create" or mode == "confirm-create" then
        if self.profileManagerSelectedTitle then
            self.profileManagerSelectedTitle:SetText("Create Profile")
        end
        if self.profileManagerSelectedMetadata then
            self.profileManagerSelectedMetadata:SetText(
                "Creates a separate per-character profile"
            )
        end
        return
    end

    local profile = AutoMod.Profiles:Selected(self.database)
        or AutoMod.Preset
    if not profile then
        return
    end

    if self.profileManagerSelectedTitle then
        self.profileManagerSelectedTitle:SetText(profile.title)
    end
    if self.profileManagerSelectedMetadata then
        local source
        if type(AutoMod.Profiles.IsOverride) == "function"
            and AutoMod.Profiles:IsOverride(profile.id)
        then
            source = "Custom override"
        elseif AutoMod.Profiles:IsBuiltIn(profile.id) then
            source = "Built-in"
        else
            source = "Custom"
        end
        local state = UI.ProfileRevisionState(profile, self.database)
        self.profileManagerSelectedMetadata:SetText(
            profile.id
                .. "  •  "
                .. source
                .. "  •  "
                .. state
        )
    end
end

function UI:RefreshProfileManagerChrome()
    local mode = self.profileManagerMode or "view"
    local editing = mode == "create" or mode == "replace"
    local confirming = mode == "confirm-create"
        or mode == "confirm-replace"
    local viewing = not editing and not confirming

    self:RefreshProfileManagerHeader()
    self.profileTextInstructions:SetTextColor(
        COLORS.normal[1],
        COLORS.normal[2],
        COLORS.normal[3]
    )
    if self.profileTextFrame.TitleText then
        self.profileTextFrame.TitleText:SetText(
            (
                mode == "create"
                    or mode == "confirm-create"
            ) and "Create Profile"
                or "Manage Profile"
        )
    end
    showWidget(self.profileManagerCopyButton, viewing)
    showWidget(self.profileManagerReplaceButton, viewing)
    showWidget(self.profileManagerResetButton, false)
    showWidget(self.profileManagerDeleteButton, viewing)
    showWidget(self.profileTextPromptButton, editing)
    showWidget(self.profileTextBackButton, editing or confirming)
    showWidget(self.profileTextPrimaryButton, editing or confirming)
    self.profileTextPrimaryButton.autoModAction = nil
    if editing or confirming then
        self.profileTextBackButton:SetText(
            confirming and "Back" or "Cancel"
        )
    end

    if viewing then
        self.profileManagerHeading:SetText("Selected Profile")
        local selected = AutoMod.Profiles:Selected(self.database)
        local deleteState = UI.ProfileDeleteAvailability(
            selected,
            self.database,
            AutoMod.Profiles
        )
        local resetState = UI.ProfileResetAvailability(
            selected,
            AutoMod.Profiles
        )
        showWidget(
            self.profileManagerResetButton,
            resetState.visible
        )
        self:SetButtonEnabled(
            self.profileManagerResetButton,
            resetState.enabled
        )
        self:SetButtonEnabled(
            self.profileManagerDeleteButton,
            deleteState.enabled
        )
        self.profileManagerDeleteButton:SetText(deleteState.label)
        self:LayoutProfileManagerActions(resetState.visible)
        self.profileTextInstructions:SetText(
            resetState.visible
                    and "Reset restores the bundled version. Delete keeps this profile and its built-in version removed from this character after login or /reload."
                or (
                    deleteState.enabled
                        and "Raw profile text for backup or sharing. Delete keeps this profile removed from this character after login or /reload; any built-in version is removed too."
                    or "Raw profile text for backup or sharing. "
                        .. deleteState.reason
                )
        )
        self.profileTextInput:Enable()
    elseif mode == "create" then
        if self.profileManagerValidationError then
            self.profileManagerHeading:SetText("Profile Needs Fixing")
            self.profileTextInstructions:SetText(
                self.profileManagerValidationError
            )
            self.profileTextInstructions:SetTextColor(
                COLORS.red[1],
                COLORS.red[2],
                COLORS.red[3]
            )
        else
            self.profileManagerHeading:SetText("Paste Profile")
            self.profileTextInstructions:SetText(
                "Paste the complete AUTOMOD_PROFILE_V1 response from the LLM, then validate it. The helper prompt opens separately and never replaces this draft."
            )
        end
        self.profileTextPrimaryButton.autoModAction = "create"
        self.profileTextPrimaryButton:SetText("Validate Profile")
        self:SetButtonEnabled(self.profileTextPrimaryButton, true)
        self.profileTextInput:Enable()
    elseif mode == "replace" then
        if self.profileManagerValidationError then
            self.profileManagerHeading:SetText("Profile Needs Fixing")
            self.profileTextInstructions:SetText(
                self.profileManagerValidationError
            )
            self.profileTextInstructions:SetTextColor(
                COLORS.red[1],
                COLORS.red[2],
                COLORS.red[3]
            )
        else
            self.profileManagerHeading:SetText(
                "Replace "
                    .. tostring(
                        AutoMod.Preset and AutoMod.Preset.title
                            or "Selected Profile"
                    )
            )
            self.profileTextInstructions:SetText(
                "Paste the replacement profile. Its profile id must match the selected profile."
            )
        end
        self.profileTextPrimaryButton.autoModAction = "replace"
        self.profileTextPrimaryButton:SetText("Replace Profile")
        self:SetButtonEnabled(self.profileTextPrimaryButton, true)
        self.profileTextInput:Enable()
    else
        self.profileManagerHeading:SetText(
                mode == "confirm-replace"
                    and "Confirm Replacement"
                or "Confirm Creation"
        )
        self.profileTextInstructions:SetText(
            "Review the exact profile changes below before saving. Your character is still unchanged."
        )
        self.profileTextPrimaryButton:SetText(
            mode == "confirm-replace"
                    and "Confirm Replace"
                or "Confirm Create"
        )
        self.profileTextPrimaryButton.autoModAction = mode
        self:SetButtonEnabled(
            self.profileTextPrimaryButton,
            self.profileManagerDraftReview ~= nil
        )
        self.profileTextInput:Disable()
    end
end

function UI:LayoutProfileManagerActions(showReset)
    local buttons = {
        self.profileManagerCopyButton,
        self.profileManagerReplaceButton,
        self.profileManagerDeleteButton,
    }
    local width = 172
    local left = 44
    if showReset then
        buttons = {
            self.profileManagerCopyButton,
            self.profileManagerReplaceButton,
            self.profileManagerResetButton,
            self.profileManagerDeleteButton,
        }
        width = 134
        left = 26
    end

    for index, button in ipairs(buttons) do
        button:ClearAllPoints()
        button:SetSize(width, 26)
        if index == 1 then
            button:SetPoint("TOPLEFT", left, -88)
        else
            button:SetPoint(
                "LEFT",
                buttons[index - 1],
                "RIGHT",
                8,
                0
            )
        end
    end
end

function UI:OpenProfileManager()
    if self.profileDetailsFrame then
        self.profileDetailsFrame:Hide()
    end
    self.profileManagerMode = "view"
    self.profileManagerDraftText = nil
    self.profileManagerDraftProfile = nil
    self.profileManagerDraftReview = nil
    self.profileManagerValidationError = nil
    self.profileTextFrame:Show()
    self:ShowProfileText(false)
end

function UI:OpenNewProfile()
    if self.profileDetailsFrame then
        self.profileDetailsFrame:Hide()
    end
    self.profileTextFrame:Show()
    if type(self.profileTextFrame.Raise) == "function" then
        self.profileTextFrame:Raise()
    end
    self:BeginProfileCreate()
end

function UI:OpenProfileBuilder()
    self:OpenProfileManager()
end

function UI:ShowProfileText(selectAll)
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

    self.profileManagerMode = "view"
    self.profileManagerValidationError = nil
    self:SetProfileManagerText(text, selectAll == true)
    if self.profileManagerHeading then
        self:RefreshProfileManagerChrome()
    end
    if selectAll then
        self:SetProfileTextStatus(
            "Selected profile highlighted. Copy with Cmd/Ctrl+C. Nothing changed.",
            COLORS.normal
        )
    else
        self:SetProfileTextStatus(
            "Choose Copy Profile to copy this text. Nothing changed.",
            COLORS.normal
        )
    end
end

function UI:SetCopyableProfileText(text)
    self.profileTextFrame:Show()
    self:SetProfileManagerText(text, true)
end

function UI:ShowLLMPrompt()
    self.promptFrame:Show()
    self:SetPromptText("", false)
    self:SetButtonEnabled(self.promptSelectButton, false)
    local captured, context = pcall(
        AutoMod.API.CaptureCharacterContext,
        AutoMod.API
    )
    if not captured then
        self:SetPromptStatus(
            "Could not read this character: " .. tostring(context),
            COLORS.red
        )
        return
    end

    local profileText
    if AutoMod.Preset then
        local exported
        exported, profileText = pcall(
            AutoMod.ProfileCodec.Export,
            AutoMod.Preset
        )
        if not exported then
            self:SetPromptStatus(
                "Could not export the selected profile: "
                    .. tostring(profileText),
                COLORS.red
            )
            return
        end
    end

    local built, prompt = pcall(
        AutoMod.LLMPrompt.Build,
        context,
        profileText,
        AutoMod.Preset,
        self.profileManagerMode == "replace" and "replace" or "create",
        self.globalDatabase.llmInstructions
    )
    if not built then
        self:SetPromptStatus(
            "Could not build the LLM prompt: " .. tostring(prompt),
            COLORS.red
        )
        return
    end

    self:SetPromptText(prompt, true)
    self:SetButtonEnabled(self.promptSelectButton, true)
    self:SetPromptStatus(
        "Prompt selected. Copy with Cmd/Ctrl+C, then close this window. AutoMod sends nothing.",
        COLORS.normal
    )
end

function UI:BeginProfileCreate()
    self.profileManagerMode = "create"
    self.profileManagerDraftText = nil
    self.profileManagerDraftProfile = nil
    self.profileManagerDraftReview = nil
    self.profileManagerValidationError = nil
    self:SetProfileManagerText("", false)
    self.profileTextInput:SetFocus()
    self:RefreshProfileManagerChrome()
    self:SetProfileTextStatus(
        "Paste a complete profile, then click Validate Profile.",
        COLORS.normal
    )
end

function UI:BeginProfileReplace()
    self.profileManagerMode = "replace"
    self.profileManagerDraftText = nil
    self.profileManagerDraftProfile = nil
    self.profileManagerDraftReview = nil
    self.profileManagerValidationError = nil
    local exported, text = pcall(
        AutoMod.ProfileCodec.Export,
        AutoMod.Preset
    )
    self:SetProfileManagerText(exported and text or "", false)
    self.profileTextInput:SetFocus()
    self:RefreshProfileManagerChrome()
    self:SetProfileTextStatus(
        exported
                and "Edit or replace the raw profile, then click Replace Profile."
            or "Could not load the selected profile: " .. tostring(text),
        exported and COLORS.normal or COLORS.red
    )
end

function UI:ShowProfileValidationError(mode, message)
    local verb = mode == "replace" and "replace" or "create"
    local detail = tostring(message or "Profile validation failed.")
    self.profileManagerValidationError = detail
    self.profileManagerHeading:SetText("Profile Needs Fixing")
    self.profileTextInstructions:SetText(detail)
    self.profileTextInstructions:SetTextColor(
        COLORS.red[1],
        COLORS.red[2],
        COLORS.red[3]
    )
    self.profileTextPrimaryButton:SetText(
        mode == "replace" and "Replace Profile" or "Validate Profile"
    )
    self:SetButtonEnabled(self.profileTextPrimaryButton, true)
    self:SetProfileTextStatus(
        "Couldn't " .. verb .. " profile: " .. detail,
        COLORS.red
    )
end

function UI:PreviewProfileManagerSave()
    local mode = self.profileManagerMode
    if mode ~= "create" and mode ~= "replace" then
        self:SetProfileTextStatus(
            "Choose Create Profile or Replace Selected first.",
            COLORS.red
        )
        return
    end

    local text = self.profileTextInput:GetText()
    local decoded, result = pcall(
        AutoMod.ProfileCodec.Decode,
        text,
        AutoMod.Planner
    )
    if not decoded then
        self:ShowProfileValidationError(
            mode,
            "Validation failed safely: " .. tostring(result)
        )
        return
    end
    if not result.ok then
        self:ShowProfileValidationError(mode, result.error)
        return
    end

    local existing = mode == "replace"
            and AutoMod.Profiles:Selected(self.database)
        or nil
    local targetError = UI.ProfileDraftTargetError(
        mode,
        result.profile,
        existing,
        AutoMod.Profiles
    )
    if targetError then
        self:ShowProfileValidationError(mode, targetError)
        return
    end

    local review = UI.ProfileDraftReview(
        result.profile,
        existing
    )
    self.profileManagerValidationError = nil
    self.profileManagerDraftText = text
    self.profileManagerDraftProfile = result.profile
    self.profileManagerDraftReview = review
    self.profileManagerMode = mode == "replace"
            and "confirm-replace"
        or "confirm-create"
    self:SetProfileManagerText(review.text, false)
    self:RefreshProfileManagerChrome()
    self:SetProfileTextStatus(
        "Profile parsed successfully. Confirm to save this profile preview.",
        COLORS.green
    )
end

function UI:CancelProfileManagerEdit()
    if self.profileManagerMode == "confirm-create" then
        self.profileManagerMode = "create"
        self:SetProfileManagerText(
            self.profileManagerDraftText or "",
            false
        )
        self:RefreshProfileManagerChrome()
        self:SetProfileTextStatus(
            "Edit the pasted profile, then click Validate Profile again.",
            COLORS.normal
        )
    elseif self.profileManagerMode == "confirm-replace" then
        self.profileManagerMode = "replace"
        self:SetProfileManagerText(
            self.profileManagerDraftText or "",
            false
        )
        self:RefreshProfileManagerChrome()
        self:SetProfileTextStatus(
            "Edit the pasted profile, then click Replace Profile again.",
            COLORS.normal
        )
    elseif self.profileManagerMode == "create" then
        self.profileManagerMode = "view"
        self.profileManagerDraftText = nil
        self.profileManagerDraftProfile = nil
        self.profileManagerDraftReview = nil
        if type(self.profileTextInput.ClearFocus) == "function" then
            self.profileTextInput:ClearFocus()
        end
        self.profileTextFrame:Hide()
    else
        self:ShowProfileText(false)
    end
end

function UI:ProfileManagerPrimaryAction()
    if self.profileManagerMode == "create"
        or self.profileManagerMode == "replace"
    then
        self:PreviewProfileManagerSave()
    elseif self.profileManagerMode == "confirm-create" then
        self:ConfirmProfileManagerSave()
    elseif self.profileManagerMode == "confirm-replace" then
        self:ConfirmProfileManagerReplacement()
    end
end

function UI:RunProfileManagerPrimaryAction(requestedMode)
    local mode = requestedMode or self.profileManagerMode
    if mode == "create"
        or mode == "replace"
        or mode == "confirm-create"
        or mode == "confirm-replace"
    then
        self.profileManagerMode = mode
    end
    local editText
    if (mode == "create" or mode == "replace")
        and self.profileTextInput
        and type(self.profileTextInput.GetText) == "function"
    then
        local captured, text = pcall(
            self.profileTextInput.GetText,
            self.profileTextInput
        )
        if captured then
            editText = text
        end
    end

    local succeeded, actionError = pcall(
        self.ProfileManagerPrimaryAction,
        self
    )
    if succeeded then
        return
    end

    if mode == "create" or mode == "replace" then
        self.profileManagerMode = mode
        self.profileManagerDraftText = nil
        self.profileManagerDraftProfile = nil
        self.profileManagerDraftReview = nil
        if editText ~= nil then
            local restored, restoreError = pcall(
                self.SetProfileManagerText,
                self,
                editText,
                false
            )
            if not restored then
                actionError = tostring(actionError)
                    .. " The pasted draft could not be restored: "
                    .. tostring(restoreError)
            end
        end
        self:ShowProfileValidationError(
            mode,
            "Validation stopped safely before any profile was saved. "
                .. tostring(actionError)
        )
        return
    end

    self:SetProfileTextStatus(
        "The profile action stopped unexpectedly; check the profile list before retrying. "
            .. tostring(actionError),
        COLORS.red
    )
end

function UI:ConfirmProfileManagerSave()
    if self.profileManagerMode ~= "confirm-create"
        or not self.profileManagerDraftReview
        or not self.profileManagerDraftText
    then
        self:SetProfileTextStatus(
            "Create a valid profile preview before confirming.",
            COLORS.red
        )
        return
    end

    local result = self:ApplyProfileText(
        AutoMod.ProfileCodec.Import,
        self.profileManagerDraftText,
        "Created"
    )
    if result then
        self.profileManagerMode = "view"
        self.profileManagerDraftText = nil
        self.profileManagerDraftProfile = nil
        self.profileManagerDraftReview = nil
        if type(self.profileTextInput.ClearFocus) == "function" then
            self.profileTextInput:ClearFocus()
        end
        self.profileTextFrame:Hide()
        self:OpenSelectedProfileDetails()
    end
end

function UI:ConfirmProfileManagerReplacement()
    if self.profileManagerMode ~= "confirm-replace"
        or not self.profileManagerDraftReview
        or not self.profileManagerDraftText
    then
        self:SetProfileTextStatus(
            "Create a valid replacement preview before confirming.",
            COLORS.red
        )
        return
    end

    local result = self:ApplyProfileText(
        AutoMod.ProfileCodec.Replace,
        self.profileManagerDraftText,
        "Replaced"
    )
    if result then
        self.profileManagerMode = "view"
        self.profileManagerDraftText = nil
        self.profileManagerDraftProfile = nil
        self.profileManagerDraftReview = nil
        if type(self.profileTextInput.ClearFocus) == "function" then
            self.profileTextInput:ClearFocus()
        end
        self.profileTextFrame:Hide()
        self:OpenSelectedProfileDetails()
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
    self:SetProfileManagerText(normalized, false)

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

function UI:RequestDeleteProfile()
    local selected = AutoMod.Profiles:Selected(self.database)
    local availability = UI.ProfileDeleteAvailability(
        selected,
        self.database,
        AutoMod.Profiles
    )
    if not availability.enabled then
        self:SetProfileTextStatus(availability.reason, COLORS.red)
        return
    end
    if not StaticPopup_Show then
        self:SetProfileTextStatus(
            "Delete confirmation is unavailable. Nothing changed.",
            COLORS.red
        )
        return
    end

    self.pendingProfileDeletionID = selected.id
    StaticPopup_Show(
        "AUTOMOD_DELETE_PROFILE",
        selected.title
    )
end

function UI:RequestResetBuiltIn()
    local selected = AutoMod.Profiles:Selected(self.database)
    local availability = UI.ProfileResetAvailability(
        selected,
        AutoMod.Profiles
    )
    if not availability.enabled then
        self:SetProfileTextStatus(
            "The selected profile does not have a built-in replacement to reset.",
            COLORS.red
        )
        return
    end
    if not StaticPopup_Show then
        self:SetProfileTextStatus(
            "Reset confirmation is unavailable. Nothing changed.",
            COLORS.red
        )
        return
    end

    self.pendingProfileResetID = selected.id
    StaticPopup_Show(
        "AUTOMOD_RESET_BUILTIN_PROFILE",
        selected.title
    )
end

function UI:ConfirmDeleteProfile()
    local profileID = self.pendingProfileDeletionID
    self.pendingProfileDeletionID = nil
    if not profileID then
        self:SetProfileTextStatus(
            "No profile deletion is waiting for confirmation.",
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
        self:SetProfileTextStatus(
            "Profile deletion failed safely: " .. tostring(result),
            COLORS.red
        )
        return
    end
    if not result.ok then
        self:SetProfileTextStatus(result.error, COLORS.red)
        return
    end

    AutoMod.Preset = result.selected
    local actionText = "Deleted " .. result.profile.title
    self.notice = {
        text = actionText
            .. ". "
            .. result.selected.title
            .. " is selected for review. Your controls were unchanged.",
        color = COLORS.green,
    }
    self.mode = "setup"
    self:Refresh()
    self:ShowProfileText(false)
    self:SetProfileTextStatus(
        self.notice.text,
        COLORS.green
    )
end

function UI:ConfirmResetBuiltIn()
    local profileID = self.pendingProfileResetID
    self.pendingProfileResetID = nil
    if not profileID then
        self:SetProfileTextStatus(
            "No built-in reset is waiting for confirmation.",
            COLORS.red
        )
        return
    end

    local reset, result = pcall(
        AutoMod.ProfileCodec.ResetBuiltIn,
        profileID,
        self.database,
        AutoMod.Profiles
    )
    if not reset then
        self:SetProfileTextStatus(
            "Profile reset failed safely: " .. tostring(result),
            COLORS.red
        )
        return
    end
    if not result.ok then
        self:SetProfileTextStatus(result.error, COLORS.red)
        return
    end

    AutoMod.Preset = result.selected
    local actionText = "Reset "
        .. result.profile.title
        .. " to its built-in version"
    self.notice = {
        text = actionText .. ". Your character was unchanged.",
        color = COLORS.green,
    }
    self.mode = "setup"
    self:Refresh()
    self:ShowProfileText(false)
    self:SetProfileTextStatus(
        self.notice.text,
        COLORS.green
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
    self.applyButton:SetText("Create Profile")
    self.applyButton:Show()

    self.profileTextButton:ClearAllPoints()
    self.profileTextButton:SetSize(140, 30)
    self.profileTextButton:SetPoint("BOTTOM", 0, 42)
    self.profileTextButton:SetText("Manage Profile")
    self.profileTextButton:Show()

    self.hint:SetText(
        "Select a profile to open details and apply it. Create Profile opens a separate paste window."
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

function UI:RefreshProfileDetails()
    local profile = AutoMod.Profiles:Selected(self.database)
        or AutoMod.Preset
    local plan = self.plan
    if not profile or not plan then
        self.profileDetailsFrame:Hide()
        return
    end

    local revisionState = UI.ProfileRevisionState(
        profile,
        self.database
    )
    self.profileDetailsMetadata:SetText(
        profile.title
            .. "  •  "
            .. revisionState
    )

    self.profileDetailsRowCount = 0
    self.profileDetailsContentHeight = 0
    for _, row in ipairs(self.profileDetailsRows) do
        row:Hide()
    end

    self:AddProfileDetailsRow(
        "Purpose",
        COLORS.gold,
        5,
        "GameFontNormal"
    )
    self:AddProfileDetailsRow(
        "Profile ID: " .. profile.id,
        COLORS.muted,
        4
    )
    self:AddProfileDetailsRow(
        profile.description and profile.description ~= ""
                and profile.description
            or "No purpose notes were provided for this profile.",
        COLORS.muted,
        10
    )

    if #plan.errors > 0 then
        self:AddProfileDetailsRow(
            "Setup needs attention",
            COLORS.red,
            6,
            "GameFontNormal"
        )
        for _, err in ipairs(plan.errors) do
            self:AddProfileDetailsRow(
                "• " .. err,
                COLORS.normal,
                3
            )
        end
    else
        self:AddProfileDetailsRow(
            "What Apply Profile will change",
            COLORS.gold,
            6,
            "GameFontNormal"
        )
        if plan.totalChanges == 0 then
            self:AddProfileDetailsRow(
                "Everything in this profile already matches your character.",
                COLORS.green,
                7
            )
        end

        self:AddProfileDetailsCategory(
            "macros",
            plan.macros,
            profile
        )
        self:AddProfileDetailsCategory(
            "actions",
            plan.actions,
            profile
        )
        self:AddProfileDetailsCategory(
            "bindings",
            plan.bindings,
            profile
        )
        self:AddProfileDetailsCategory(
            "cvars",
            plan.cvars,
            profile
        )

        if #plan.skipped > 0 then
            self:AddProfileDetailsRow(
                "Available as you level · " .. #plan.skipped,
                COLORS.gold,
                6,
                "GameFontNormal"
            )
            for _, skipped in ipairs(plan.skipped) do
                self:AddProfileDetailsRow(
                    "• "
                        .. skipped.name
                        .. " will be placed after you learn it.",
                    COLORS.muted,
                    3
                )
            end
        end

        local usageRows = UI.UsageNoteRows(profile.usageNotes)
        if #usageRows > 0 then
            self:AddProfileDetailsRow(
                "How to use this profile",
                COLORS.gold,
                6,
                "GameFontNormal"
            )
            for _, note in ipairs(usageRows) do
                self:AddProfileDetailsRow(
                    note,
                    COLORS.normal,
                    4
                )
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
        self:AddProfileDetailsRow(
            "Recovery needed",
            COLORS.red,
            6,
            "GameFontNormal"
        )
        for _, detail in ipairs(recoveryDetails) do
            self:AddProfileDetailsRow(
                "• " .. detail,
                COLORS.normal,
                3
            )
        end
    end

    self.profileDetailsContent:SetHeight(
        math.max(self.profileDetailsContentHeight, 1)
    )

    local recovery = AutoMod.History.GetRecovery(self.database)
    local inCombat = AutoMod.API:IsInCombat()
    local isActiveRevision = revisionState == "Active"
    local canApply = not inCombat
        and #plan.errors == 0
        and (plan.totalChanges > 0 or not isActiveRevision)
        and not recovery
    self:SetButtonEnabled(self.profileDetailsApplyButton, canApply)

    local statusText
    local statusColor
    if self.notice then
        statusText = self.notice.text
        statusColor = self.notice.color
    elseif #plan.errors > 0 then
        statusText = "Resolve the setup issues below before applying."
        statusColor = COLORS.red
    elseif recovery then
        statusText = "Finish recovery before applying another profile."
        statusColor = COLORS.red
    elseif inCombat then
        statusText = "Finish combat to apply. Previewing is still safe."
        statusColor = COLORS.orange
    elseif plan.totalChanges == 0 and isActiveRevision then
        statusText = profile.title
            .. " is active and your setup matches."
        statusColor = COLORS.green
    elseif plan.totalChanges == 0 then
        statusText = "Ready to activate. Your controls already match."
        statusColor = COLORS.normal
    elseif self.currentProfileMatch then
        statusText = tostring(plan.totalChanges)
            .. " changes switch from "
            .. self.currentProfileMatch.title
            .. "."
        statusColor = COLORS.normal
    else
        statusText = tostring(plan.totalChanges)
            .. " changes are ready. Your custom setup will be saved first."
        statusColor = COLORS.normal
    end
    self.profileDetailsStatus:SetText(statusText)
    self.profileDetailsStatus:SetTextColor(
        statusColor[1],
        statusColor[2],
        statusColor[3]
    )

    if recovery then
        self.profileDetailsHint:SetText(
            "Finish recovery from the main window before applying."
        )
    elseif inCombat then
        self.profileDetailsHint:SetText(
            "Previewing is safe now; Apply Profile waits for combat to end."
        )
    else
        self.profileDetailsHint:SetText(
            "Previewing changes nothing. Apply Profile changes controls."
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
    AutoMod.Preset = preset
    local function resolvedForPlan(profile)
        if not profile
            or #(profile.variables or {}) == 0
            or type(AutoMod.Planner.ResolveVariables) ~= "function"
        then
            return profile
        end
        local stored = type(self.database.profileVariables) == "table"
                and self.database.profileVariables[profile.id]
            or nil
        local resolved = AutoMod.Planner.ResolveVariables(profile, stored)
        return resolved.ok and resolved.profile or profile
    end
    local plan
    if preset then
        local plannedPreset = resolvedForPlan(preset)
        local state = AutoMod.API:CaptureState(plannedPreset)
        plan = AutoMod.Planner.BuildPlan(plannedPreset, state)
    end
    self.plan = plan

    local function planCandidate(candidate)
        local plannedCandidate = resolvedForPlan(candidate)
        if candidate == preset then
            return plan
        end

        local candidateState = AutoMod.API:CaptureState(plannedCandidate)
        return AutoMod.Planner.BuildPlan(
            plannedCandidate,
            candidateState
        )
    end

    local transitionSource = preset
        and self.database.profileTransitionSource
        or nil
    if not preset then
        self.database.profileTransitionSource = nil
        self.currentProfileMatch = nil
    elseif transitionSource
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
        "Profiles"
            .. "  •  "
            .. characterName()
            .. "  •  "
            .. #profiles
            .. " saved"
    )

    self.rowCount = 0
    self.contentHeight = 0
    for _, row in ipairs(self.rows) do
        row:Hide()
    end
    self:HideProfileRows()
    self:HideHistoryRows()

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
    if #profiles == 0 then
        self:AddRow(
            "No profiles are available for this character yet.",
            COLORS.normal,
            5
        )
        self:AddRow(
            "Choose Create Profile to make the first one from this character's class, race, abilities, and controls.",
            COLORS.muted,
            8
        )
    else
        self:AddRow(
            "Select a profile to open its details, practical notes, and Apply Profile action.",
            COLORS.muted,
            8
        )
        for index, profile in ipairs(profiles) do
            self:AddProfileRow(profile, index, preset)
        end
    end

    if self.notice then
        self:SetStatus(self.notice.text, self.notice.color)
    elseif AutoMod.History.GetRecovery(self.database) then
        self:SetStatus(
            "Recovery is still needed. Click Undo Latest to retry.",
            COLORS.red
        )
    elseif #profiles == 0 then
        self:SetStatus(
            "Create this character's first profile when you're ready.",
            COLORS.normal
        )
    else
        self:SetStatus(
            "Select a profile to open its details. Use Manage Profile or Create Profile for changes.",
            COLORS.normal
        )
    end

    self.content:SetHeight(math.max(self.contentHeight, 1))
    self:SetButtonEnabled(self.applyButton, true)
    self:SetButtonEnabled(self.profileTextButton, preset ~= nil)
    self:SetButtonEnabled(
        self.undoButton,
        not AutoMod.API:IsInCombat()
            and (
                AutoMod.History.GetRecovery(self.database) ~= nil
                or AutoMod.History.Latest(self.database) ~= nil
            )
    )
    if not preset then
        self.profileDetailsFrame:Hide()
    elseif self.profileDetailsFrame:IsShown() then
        self:RefreshProfileDetails()
    end
end

function UI:PrimaryAction()
    if self.mode == "history" then
        self:RefreshSnapshotDetails()
        self.detailsFrame:Show()
    else
        self:OpenNewProfile()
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
    if not profile or not self.plan then
        self.notice = {
            text = "Create or select a profile before applying.",
            color = COLORS.orange,
        }
        self:Refresh()
        return
    end
    if #(profile.variables or {}) > 0 then
        self:OpenProfileVariables(profile)
        return
    end

    self:ApplyResolvedProfile(profile, self.plan)
end

function UI:ApplyResolvedProfile(profile, plan)
    self.notice = nil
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
    if #plan.errors > 0 then
        self.notice = {
            text = "This profile needs attention before it can be applied.",
            color = COLORS.red,
        }
        self:Refresh()
        return
    end

    if plan.totalChanges == 0 then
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
        plan,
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
