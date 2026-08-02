local _, AutoMod = ...

AutoMod = AutoMod or {}

local UI = {
    rows = {},
}
AutoMod.UI = UI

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

local function colorText(text, color)
    return string.format(
        "|cff%02x%02x%02x%s|r",
        math.floor(color[1] * 255),
        math.floor(color[2] * 255),
        math.floor(color[3] * 255),
        text
    )
end

local function actionPreview(preset)
    local slots = {}
    for _, action in ipairs(preset.actions or {}) do
        if action.slot <= 10 then
            slots[action.slot] = action.name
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
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    events:RegisterEvent("UPDATE_BINDINGS")
    events:RegisterEvent("UPDATE_MACROS")
    events:RegisterEvent("SPELLS_CHANGED")
    events:SetScript("OnEvent", function()
        if frame:IsShown() then
            self:Refresh()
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
        local detail = "• " .. change.description
        if name == "bindings" and change.before ~= "" then
            detail = detail .. "  (replaces " .. change.before .. ")"
        elseif name == "actions" and change.before.kind then
            local previous = change.before.name
                or change.before.kind
                or "current action"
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

    self.content:SetHeight(math.max(self.contentHeight, 1))

    local canApply = not AutoMod.API:IsInCombat()
        and #plan.errors == 0
        and plan.totalChanges > 0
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
        self.database
    )

    if result.ok then
        self.database.lastAppliedPresetID = AutoMod.Preset.id
        self.database.lastAppliedPresetVersion = AutoMod.Preset.version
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
        self.notice = {
            text = result.restoredCount
                .. " previous settings restored.",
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
