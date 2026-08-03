local _, AutoMod = ...

AutoMod = AutoMod or {}

local UI = {
    rows = {},
    historyRows = {},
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

function UI.HistoryScopeText(characterName)
    return "Saved for "
        .. tostring(characterName or "this character")
        .. ". Restoring can also change account-shared keybindings or settings included in a snapshot."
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
    return formatted
        .. " · "
        .. changeCount
        .. (changeCount == 1 and " change" or " changes")
end

function UI.UsageNoteRows(notes)
    local rows = {}
    for _, note in ipairs(notes or {}) do
        rows[#rows + 1] = "• " .. note
    end
    return rows
end

function UI.TruncateSnapshotName(name)
    name = tostring(name or "Unnamed snapshot")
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
        notes = "No notes saved for this snapshot."
    end

    local changes = {}
    for _, entry in ipairs(snapshot.entries or {}) do
        changes[#changes + 1] = UI.DescribeSnapshotEntry(entry)
    end
    if snapshot.needsBindingSave then
        changes[#changes + 1] = "Save the restored keybindings"
    end

    return {
        name = tostring(snapshot.name or "Unnamed snapshot"),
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

function UI.DescribeChange(category, change)
    if category == "bindings" then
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
    setupTab:SetSize(110, 22)
    setupTab:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -8)
    setupTab:SetText("Setup")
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
    historyTab:SetSize(130, 22)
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
    applyButton:SetSize(210, 30)
    applyButton:SetPoint("BOTTOMRIGHT", -18, 42)
    applyButton:SetText("Apply Setup")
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
    undoButton:SetSize(210, 30)
    undoButton:SetPoint("BOTTOMLEFT", 18, 42)
    undoButton:SetText("Undo Last Apply")
    undoButton:SetScript("OnClick", function()
        self:SecondaryAction()
    end)

    local detailButton = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.detailButton = detailButton
    detailButton:SetSize(140, 28)
    detailButton:SetPoint("BOTTOM", 0, 40)
    detailButton:SetText("Save Details")
    detailButton:SetScript("OnClick", function()
        self:SaveSnapshotDetails()
    end)
    detailButton:Hide()

    local nameLabel = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    self.nameLabel = nameLabel
    nameLabel:SetPoint("BOTTOMLEFT", 20, 174)
    nameLabel:SetText("Selected snapshot name")
    nameLabel:Hide()

    local nameInput = CreateFrame(
        "EditBox",
        nil,
        frame,
        "InputBoxTemplate"
    )
    self.nameInput = nameInput
    nameInput:SetPoint("BOTTOMLEFT", 24, 148)
    nameInput:SetPoint("BOTTOMRIGHT", -24, 148)
    nameInput:SetHeight(24)
    nameInput:SetAutoFocus(false)
    nameInput:SetMaxLetters(AutoMod.History.MAX_NAME_LENGTH)
    nameInput:Hide()

    local notesLabel = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    self.notesLabel = notesLabel
    notesLabel:SetPoint("BOTTOMLEFT", 20, 130)
    notesLabel:SetText("Notes for this control iteration")
    notesLabel:Hide()

    local notesInput = CreateFrame(
        "EditBox",
        nil,
        frame,
        "InputBoxTemplate"
    )
    self.notesInput = notesInput
    notesInput:SetPoint("BOTTOMLEFT", 24, 78)
    notesInput:SetPoint("BOTTOMRIGHT", -24, 78)
    notesInput:SetHeight(48)
    notesInput:SetAutoFocus(false)
    notesInput:SetMultiLine(true)
    notesInput:SetMaxLetters(AutoMod.History.MAX_NOTES_LENGTH)
    notesInput:SetFontObject(
        _G.GameFontHighlightSmall or GameFontHighlightSmall
    )
    notesInput:Hide()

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
            text = "Delete \"%s\"?\n\nThis removes the saved snapshot permanently.",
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
        (selected and "▶ " or "   ")
            .. UI.TruncateSnapshotName(snapshot.name)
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

function UI:AddSnapshotPreview(snapshot)
    local preview = UI.SnapshotPreview(snapshot)

    self:AddRow(
        "Full snapshot name",
        COLORS.gold,
        3,
        "GameFontNormal"
    )
    self:AddRow(preview.name, COLORS.normal, 7)
    self:AddRow(
        "Full notes",
        COLORS.gold,
        3,
        "GameFontNormal"
    )
    self:AddRow(preview.notes, COLORS.normal, 7)
    self:AddRow(
        "What Restore will change",
        COLORS.gold,
        3,
        "GameFontNormal"
    )
    if #preview.changes == 0 then
        self:AddRow(
            "• No managed changes are stored in this snapshot.",
            COLORS.muted,
            3
        )
    else
        for _, change in ipairs(preview.changes) do
            self:AddRow("• " .. change, COLORS.normal, 3)
        end
    end
    self.contentHeight = self.contentHeight + 8
end

function UI:HideHistoryRows()
    for _, row in ipairs(self.historyRows) do
        row:Hide()
    end
end

function UI:AddRow(text, color, spacing, fontObject)
    local row = self:AcquireRow()
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 2, -self.contentHeight)
    row:SetFontObject(
        _G[fontObject or "GameFontHighlightSmall"]
            or GameFontHighlightSmall
    )
    row:SetTextColor(color[1], color[2], color[3])
    row:SetText(text)

    local height = math.max(16, row:GetStringHeight()) + (spacing or 4)
    self.contentHeight = self.contentHeight + height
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
    self:Refresh()
end

function UI:SelectSnapshot(snapshotID)
    self.selectedSnapshotID = snapshotID
    self.notice = nil
    self:Refresh()
end

function UI:ConfigureSetupFooter()
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.setupTab, "BOTTOMLEFT", -2, -8)
    self.scroll:SetPoint("BOTTOMRIGHT", -34, 92)

    self.footerLine:ClearAllPoints()
    self.footerLine:SetPoint("BOTTOMLEFT", 14, 82)
    self.footerLine:SetPoint("BOTTOMRIGHT", -14, 82)

    self.undoButton:ClearAllPoints()
    self.undoButton:SetSize(220, 30)
    self.undoButton:SetPoint("BOTTOMLEFT", 18, 42)
    self.undoButton:SetText("Undo Latest")

    self.applyButton:ClearAllPoints()
    self.applyButton:SetSize(220, 30)
    self.applyButton:SetPoint("BOTTOMRIGHT", -18, 42)
    self.applyButton:SetText("Apply Setup")

    self.detailButton:Hide()
    self.nameLabel:Hide()
    self.nameInput:Hide()
    self.notesLabel:Hide()
    self.notesInput:Hide()
    self.hint:SetText(
        "Changes apply only out of combat. Type /automod anytime."
    )
end

function UI:ConfigureHistoryFooter(selected, recovery)
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", self.setupTab, "BOTTOMLEFT", -2, -8)
    self.scroll:SetPoint("BOTTOMRIGHT", -34, 204)

    self.footerLine:ClearAllPoints()
    self.footerLine:SetPoint("BOTTOMLEFT", 14, 194)
    self.footerLine:SetPoint("BOTTOMRIGHT", -14, 194)

    self.undoButton:ClearAllPoints()
    self.undoButton:SetSize(140, 28)
    self.undoButton:SetPoint("BOTTOMLEFT", 18, 40)
    self.undoButton:SetText(recovery and "Finish Recovery" or "Delete")

    self.detailButton:ClearAllPoints()
    self.detailButton:SetSize(140, 28)
    self.detailButton:SetPoint("BOTTOM", 0, 40)
    self.detailButton:SetText("Save Details")
    self.detailButton:Show()

    self.applyButton:ClearAllPoints()
    self.applyButton:SetSize(140, 28)
    self.applyButton:SetPoint("BOTTOMRIGHT", -18, 40)
    self.applyButton:SetText("Restore")

    local showEditor = selected ~= nil
    if showEditor then
        self.nameLabel:Show()
        self.nameInput:Show()
        self.notesLabel:Show()
        self.notesInput:Show()
        if not self.nameInput:HasFocus() then
            self.nameInput:SetText(selected.name or "")
        end
        if not self.notesInput:HasFocus() then
            self.notesInput:SetText(selected.notes or "")
        end
    else
        self.nameLabel:Hide()
        self.nameInput:Hide()
        self.notesLabel:Hide()
        self.notesInput:Hide()
    end

    self.hint:SetText(
        "Snapshot history is per character. Restore and recovery wait for combat to end."
    )

    local outOfCombat = not AutoMod.API:IsInCombat()
    self:SetButtonEnabled(
        self.undoButton,
        (recovery ~= nil and outOfCombat)
            or (recovery == nil and selected ~= nil)
    )
    self:SetButtonEnabled(
        self.detailButton,
        selected ~= nil and recovery == nil
    )
    self:SetButtonEnabled(
        self.applyButton,
        outOfCombat and selected ~= nil and recovery == nil
    )
    if showEditor and recovery == nil then
        self.nameInput:Enable()
        self.notesInput:Enable()
    else
        self.nameInput:Disable()
        self.notesInput:Disable()
    end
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

function UI:RefreshHistory(preset, plan)
    local snapshots = self.database.snapshots or {}
    local recovery = AutoMod.History.GetRecovery(self.database)

    self.subtitle:SetText(
        preset.title
            .. "  •  "
            .. characterName()
            .. "  •  "
            .. #snapshots
            .. " saved"
    )

    if self.notice then
        self:SetStatus(self.notice.text, self.notice.color)
    elseif recovery then
        self:SetStatus(
            "Recovery is needed before another snapshot can be restored.",
            COLORS.red
        )
    elseif AutoMod.API:IsInCombat() then
        self:SetStatus(
            "You can browse and edit notes now; restore waits until combat ends.",
            COLORS.orange
        )
    elseif #snapshots == 0 then
        self:SetStatus(
            "Apply a setup to create this character's first snapshot.",
            COLORS.muted
        )
    else
        self:SetStatus(
            "Select a snapshot to rename it, edit its notes, or restore it.",
            COLORS.normal
        )
    end

    self:AddRow(
        "Snapshot History · " .. #snapshots,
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
            "• Finish restoring the interrupted setup before using history.",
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
            "No snapshots yet. AutoMod saves one before each successful Apply or Restore.",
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
            if snapshot.id == self.selectedSnapshotID then
                self:AddSnapshotPreview(snapshot)
            end
        end
    end

    local selected = AutoMod.History.Get(
        self.database,
        self.selectedSnapshotID
    )
    self.content:SetHeight(math.max(self.contentHeight, 1))
    self:ConfigureHistoryFooter(selected, recovery)
end

function UI:Refresh()
    AutoMod.History.Initialize(self.database)
    local preset = AutoMod.Preset
    local state = AutoMod.API:CaptureState(preset)
    local plan = AutoMod.Planner.BuildPlan(preset, state)
    self.plan = plan

    self.subtitle:SetText(
        preset.title
            .. "  •  preset "
            .. preset.version
            .. "  •  "
            .. plan.totalChanges
            .. " pending"
    )

    self.rowCount = 0
    self.contentHeight = 0
    for _, row in ipairs(self.rows) do
        row:Hide()
    end
    self:HideHistoryRows()

    local snapshotCount = #(self.database.snapshots or {})
    self.setupTab:SetText("Setup")
    self.historyTab:SetText("History · " .. snapshotCount)
    if self.mode == "history" then
        self:RefreshHistory(preset, plan)
        return
    end

    self:ConfigureSetupFooter()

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
            self:SetStatus("You're already set up.", COLORS.green)
        else
            self:SetStatus(
                plan.totalChanges
                    .. " changes are ready. Your current setup will be saved in History.",
                COLORS.normal
            )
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
                "Everything in this preset already matches your character.",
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

    self.content:SetHeight(math.max(self.contentHeight, 1))

    local canApply = not AutoMod.API:IsInCombat()
        and #plan.errors == 0
        and plan.totalChanges > 0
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
        self:RequestRestoreSelected()
    else
        self:Apply()
    end
end

function UI:SecondaryAction()
    if self.mode == "history" then
        if AutoMod.History.GetRecovery(self.database) then
            self:Undo()
        else
            self:RequestDeleteSelected()
        end
    else
        self:Undo()
    end
end

function UI:Apply()
    self.notice = nil
    self:Refresh()

    local result = AutoMod.Engine.Apply(
        AutoMod.Preset.id,
        self.plan,
        AutoMod.API,
        self.database,
        AutoMod.Preset.version,
        AutoMod.Preset.title
    )

    if result.ok then
        AutoMod.Reconciler.MarkAppliedRevision(
            AutoMod.Preset,
            self.database
        )
        self.notice = {
            text = result.appliedCount
                .. " changes applied. Your previous setup is saved in History.",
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
            text = "Select a snapshot first.",
            color = COLORS.red,
        }
        self:Refresh()
        return
    end

    local renamed = AutoMod.History.Rename(
        self.database,
        snapshot.id,
        self.nameInput:GetText()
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
        self.notesInput:GetText()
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
        text = "Snapshot name and notes saved.",
        color = COLORS.green,
    }
    self:Refresh()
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

function UI:RestoreSelected()
    self.notice = nil
    local result = AutoMod.Engine.RestoreSnapshot(
        self.selectedSnapshotID,
        AutoMod.API,
        self.database
    )

    if result.ok then
        AutoMod.Reconciler.SuppressAfterUndo(
            AutoMod.Preset,
            result,
            self.database
        )
        self.notice = {
            text = result.restoredCount
                .. " settings restored. The setup you replaced was saved as a new snapshot.",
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
            text = "Restore needs recovery before history can be used again.",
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
        local latest = AutoMod.History.Latest(self.database)
        self.selectedSnapshotID = latest and latest.id or nil
        self.notice = {
            text = "Snapshot deleted.",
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
        AutoMod.Reconciler.SuppressAfterUndo(
            AutoMod.Preset,
            result,
            self.database
        )
        self.notice = {
            text = result.restoredCount
                .. " previous settings restored. The setup you replaced is saved in History.",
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
