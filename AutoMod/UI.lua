local _, AutoMod = ...

AutoMod = AutoMod or {}

local UI = {
    rows = {},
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

local function actionPreview(preset)
    local slots = {}
    for _, action in ipairs(preset.actions or {}) do
        if action.slot <= 10 then
            slots[action.slot] = action.label or action.name
        end
    end

    local first = {}
    local second = {}
    for slot = 1, 10 do
        local label = slots[slot] or "—"
        local text = string.format("[%d %s]", slot, label)
        if slot <= 5 then
            first[#first + 1] = text
        else
            second[#second + 1] = text
        end
    end

    return table.concat(first, "  ") .. "\n" .. table.concat(second, "  ")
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

    local frame = CreateFrame(
        "Frame",
        "AutoModFrame",
        UIParent,
        "BasicFrameTemplateWithInset"
    )
    self.frame = frame
    frame:SetSize(480, 560)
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

    local scroll = CreateFrame(
        "ScrollFrame",
        "AutoModScrollFrame",
        frame,
        "UIPanelScrollFrameTemplate"
    )
    self.scroll = scroll
    scroll:SetPoint("TOPLEFT", status, "BOTTOMLEFT", -2, -10)
    scroll:SetPoint("BOTTOMRIGHT", -34, 92)

    local content = CreateFrame("Frame", nil, scroll)
    self.content = content
    content:SetSize(418, 1)
    scroll:SetScrollChild(content)

    local footerLine = frame:CreateTexture(nil, "ARTWORK")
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
        self:Apply()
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
        self:Undo()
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
        row:SetWidth(410)
        self.rows[index] = row
    end

    row:Show()
    return row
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
        self:AddRow(actionPreview(AutoMod.Preset), COLORS.muted, 8)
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

function UI:Refresh()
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
        elseif self.database.lastSnapshot
            and self.database.lastSnapshot.recoveryOnly
        then
            self:SetStatus(
                "Recovery is still needed. Click Undo Last Apply to retry.",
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
                    .. " changes are ready. Your current setup will be saved for Undo.",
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
    end

    local recoveryDetails = self.notice and self.notice.details
    if not recoveryDetails
        and self.database.lastSnapshot
        and self.database.lastSnapshot.recoveryOnly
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
        and not (
            self.database.lastSnapshot
            and self.database.lastSnapshot.recoveryOnly
        )
    self:SetButtonEnabled(self.applyButton, canApply)
    self:SetButtonEnabled(
        self.undoButton,
        not AutoMod.API:IsInCombat()
            and self.database.lastSnapshot ~= nil
    )
end

function UI:Apply()
    self.notice = nil
    self:Refresh()

    local result = AutoMod.Engine.Apply(
        AutoMod.Preset.id,
        self.plan,
        AutoMod.API,
        self.database,
        AutoMod.Preset.version
    )

    if result.ok then
        AutoMod.Reconciler.MarkAppliedRevision(
            AutoMod.Preset,
            self.database
        )
        self.notice = {
            text = result.appliedCount
                .. " changes applied. Undo is available below.",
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
            text = "Some changes could not be restored. Click Undo Last Apply to retry.",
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

function UI:Undo()
    self.notice = nil

    local result = AutoMod.Engine.Undo(AutoMod.API, self.database)
    if result.ok then
        if result.presetID == AutoMod.Preset.id
            and result.presetVersion == AutoMod.Preset.version
        then
            AutoMod.Reconciler.SuppressRevision(
                AutoMod.Preset,
                self.database
            )
        end
        self.notice = {
            text = result.restoredCount
                .. " previous settings restored.",
            color = COLORS.green,
        }
    elseif result.restoreErrors and #result.restoreErrors > 0 then
        self.notice = {
            text = "Some previous settings could not be restored. Click Undo Last Apply to retry.",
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

function UI:Toggle()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end
