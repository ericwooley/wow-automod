local _, AutoMod = ...

AutoMod = AutoMod or {}

local MinimapControl = {
    BUTTON_RADIUS = 80,
    DEFAULT_ANGLE = 225,
    ICON_MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask",
    MAX_NOTE_TABS = 6,
    NOTE_TAB_OUTSET = 0,
    NOTE_TAB_CENTER_Y = 18,
    NOTES_CONTENT_TOP_INSET = 16,
    NOTES_FRAME_STRATA = "HIGH",
    NOTES_INSET_BOTTOM = 40,
    NOTES_INSET_TOP = 28,
    NOTES_FRAME_TEMPLATE = "BasicFrameTemplateWithInset",
    STRUCTURED_HEADER_ALIGNMENT = {
        input = true,
        action = false,
        when = false,
        next = false,
    },
}
AutoMod.Minimap = MinimapControl

local function atan2(y, x)
    if math.atan2 then
        return math.atan2(y, x)
    end
    if x > 0 then
        return math.atan(y / x)
    end
    if x < 0 and y >= 0 then
        return math.atan(y / x) + math.pi
    end
    if x < 0 then
        return math.atan(y / x) - math.pi
    end
    if y > 0 then
        return math.pi / 2
    end
    if y < 0 then
        return -math.pi / 2
    end
    return 0
end

function MinimapControl.ButtonPosition(angle, radius)
    local radians = math.rad(angle or MinimapControl.DEFAULT_ANGLE)
    radius = radius or MinimapControl.BUTTON_RADIUS
    return math.cos(radians) * radius, math.sin(radians) * radius
end

function MinimapControl.ApplyCircularIconMask(button, icon)
    local mask = button:CreateMaskTexture(nil, "BACKGROUND")
    mask:SetTexture(MinimapControl.ICON_MASK)
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    return mask
end

function MinimapControl.NotesFrameSize(
    parentWidth,
    parentHeight,
    savedWidth,
    savedHeight
)
    parentWidth = math.max(1, tonumber(parentWidth) or 1)
    parentHeight = math.max(1, tonumber(parentHeight) or 1)
    local maxWidth = math.min(720, parentWidth)
    local maxHeight = math.min(
        720,
        math.max(1, parentHeight - MinimapControl.NOTE_TAB_OUTSET)
    )
    local minWidth = math.min(280, maxWidth)
    local minHeight = math.min(170, maxHeight)
    return {
        width = math.max(
            minWidth,
            math.min(maxWidth, tonumber(savedWidth) or 380)
        ),
        height = math.max(
            minHeight,
            math.min(maxHeight, tonumber(savedHeight) or 280)
        ),
    }
end

function MinimapControl.ClampedNotesOffset(
    parentWidth,
    parentHeight,
    frameWidth,
    frameHeight,
    x,
    y,
    bottomOutset
)
    local maxX = math.max(
        0,
        ((tonumber(parentWidth) or 0) - (tonumber(frameWidth) or 0)) / 2
    )
    local freeY = math.max(
        0,
        ((tonumber(parentHeight) or 0) - (tonumber(frameHeight) or 0)) / 2
    )
    local minY = -freeY + math.max(0, tonumber(bottomOutset) or 0)
    local maxY = freeY
    if minY > maxY then
        minY = maxY
    end
    return {
        x = math.max(-maxX, math.min(maxX, tonumber(x) or 0)),
        y = math.max(minY, math.min(maxY, tonumber(y) or 0)),
    }
end

function MinimapControl.StructuredColumnWidths(width)
    width = math.max(1, tonumber(width) or 1)
    local input = math.floor(width * 0.18 + 0.5)
    local action = math.floor(width * 0.28 + 0.5)
    local nextStep = math.floor(width * 0.22 + 0.5)
    return {
        input = input,
        action = action,
        when = width - input - action - nextStep,
        next = nextStep,
    }
end

function MinimapControl.ResizeNativeTab(tab, maxWidth, resize)
    resize = resize or PanelTemplates_TabResize
    if type(resize) == "function" then
        resize(tab, 0, nil, 42, maxWidth)
    else
        tab:SetWidth(maxWidth)
    end
end

function MinimapControl.AnchorFirstNoteTab(tab, frame)
    tab:SetPoint(
        "LEFT",
        frame,
        "BOTTOMLEFT",
        8,
        MinimapControl.NOTE_TAB_CENTER_Y
    )
end

function MinimapControl.FinishNotesMove(window, savePosition)
    window:StopMovingOrSizing()
    savePosition()
end

function MinimapControl.CreateNotesFrame(parent, createFrame)
    createFrame = createFrame or CreateFrame
    return createFrame(
        "Frame",
        "AutoModNotesFrame",
        parent,
        MinimapControl.NOTES_FRAME_TEMPLATE
    )
end

function MinimapControl.ConfigureNotesFrameLayer(frame)
    frame:SetFrameStrata(MinimapControl.NOTES_FRAME_STRATA)
end

function MinimapControl.CreateNotesInset(frame, createFrame)
    createFrame = createFrame or CreateFrame
    return createFrame(
        "Frame",
        nil,
        frame,
        "InsetFrameTemplate"
    )
end

function MinimapControl.CreateNotesScrollFrame(parent, createFrame)
    createFrame = createFrame or CreateFrame
    local scroll = createFrame(
        "ScrollFrame",
        "AutoModNotesScrollFrame",
        parent,
        "UIPanelScrollFrameTemplate"
    )
    if type(scroll.SetClipsChildren) == "function" then
        scroll:SetClipsChildren(true)
    end
    return scroll
end

local function freeformTab(id, title, text)
    return {
        id = id,
        title = title,
        format = "freeform",
        text = text,
    }
end

local COMPACT_KEY_LABELS = {
    ALT = "Alt",
    BUTTON1 = "LMB",
    BUTTON2 = "RMB",
    BUTTON3 = "MMB",
    BUTTON4 = "MB4",
    BUTTON5 = "MB5",
    CTRL = "Ctrl",
    SHIFT = "Shift",
}

local function compactKey(key)
    local parts = {}
    for part in string.gmatch(tostring(key or ""), "[^%-]+") do
        parts[#parts + 1] = COMPACT_KEY_LABELS[part] or part
    end
    return table.concat(parts, "+")
end

local function legacyQuickRows(profile)
    local keysBySlot = {}
    for _, binding in ipairs(profile.bindings or {}) do
        local slot = tonumber(binding.slot)
        if slot then
            keysBySlot[slot] = keysBySlot[slot] or {}
            keysBySlot[slot][#keysBySlot[slot] + 1] =
                compactKey(binding.key)
        end
    end

    local macroIcons = {}
    for _, macro in ipairs(profile.macros or {}) do
        macroIcons[macro.name] = macro.icon
    end

    local rows = {}
    for _, action in ipairs(profile.actions or {}) do
        local slot = tonumber(action.slot)
        local keys = slot and keysBySlot[slot] or {}
        local input = #keys > 0
                and table.concat(keys, " / ")
            or "Slot " .. tostring(action.slot or "?")
        rows[#rows + 1] = {
            input = input,
            action = tostring(action.label or action.name or "Action"),
            when = "",
            next = "",
            icon = action.kind == "spell"
                    and action.name
                or macroIcons[action.name],
        }
    end
    return rows
end

function MinimapControl.NotesContent(profile)
    if type(profile) ~= "table" then
        return {
            profileID = "none",
            title = "No Profile Selected",
            tabs = {
                freeformTab(
                    "notes",
                    "Notes",
                    { "Select a profile from the AutoMod AI Profiles menu." }
                ),
            },
        }
    end

    local tabs = {}
    for index, tab in ipairs(profile.noteTabs or {}) do
        local view = {
            id = tostring(tab.id or "tab_" .. index),
            title = tostring(tab.title or "Tab " .. index),
            format = tab.format == "structured"
                    and "structured"
                or "freeform",
            rows = {},
            text = {},
        }
        if view.format == "structured" then
            for _, noteRow in ipairs(tab.rows or {}) do
                view.rows[#view.rows + 1] = {
                    input = tostring(noteRow.input or ""),
                    action = tostring(noteRow.action or ""),
                    when = tostring(noteRow.when or ""),
                    next = tostring(noteRow.next or ""),
                    icon = noteRow.icon,
                }
            end
        else
            for _, text in ipairs(tab.text or {}) do
                view.text[#view.text + 1] = tostring(text)
            end
        end
        tabs[#tabs + 1] = view
    end

    if #tabs == 0 then
        local quickRows = legacyQuickRows(profile)
        if #quickRows > 0 then
            tabs[#tabs + 1] = {
                id = "quick",
                title = "Quick",
                format = "structured",
                rows = quickRows,
            }
        end
        local text = {}
        for _, note in ipairs(profile.usageNotes or profile.notes or {}) do
            text[#text + 1] = "• " .. tostring(note)
        end
        if #text > 0 then
            tabs[#tabs + 1] = freeformTab("notes", "Notes", text)
        elseif #tabs == 0 then
            text[1] = "This profile has no notes."
            tabs[1] = freeformTab("notes", "Notes", text)
        end
    end

    return {
        profileID = tostring(profile.id or profile.title or "selected"),
        title = tostring(profile.title or "Selected Profile"),
        tabs = tabs,
    }
end

function MinimapControl:EnsureSettings()
    self.database.minimap = type(self.database.minimap) == "table"
            and self.database.minimap
        or {}
    self.database.notesWindow =
        type(self.database.notesWindow) == "table"
            and self.database.notesWindow
        or {}
    if type(self.database.minimap.angle) ~= "number" then
        self.database.minimap.angle = self.DEFAULT_ANGLE
    end
    if type(self.database.notesWindow.locked) ~= "boolean" then
        self.database.notesWindow.locked = false
    end
end

function MinimapControl:UpdateButtonPosition()
    local x, y = self.ButtonPosition(
        self.database.minimap.angle,
        self.BUTTON_RADIUS
    )
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MinimapControl:UpdateButtonFromCursor()
    local scale = UIParent:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    cursorX = cursorX / scale
    cursorY = cursorY / scale
    local angle = math.deg(atan2(cursorY - centerY, cursorX - centerX))
    self.database.minimap.angle = angle
    self:UpdateButtonPosition()
end

function MinimapControl:SaveNotesPosition()
    local centerX, centerY = self.notesFrame:GetCenter()
    local parentX, parentY = UIParent:GetCenter()
    if centerX and centerY and parentX and parentY then
        self.database.notesWindow.x = centerX - parentX
        self.database.notesWindow.y = centerY - parentY
    end
end

function MinimapControl:SaveNotesSize()
    self.database.notesWindow.width = self.notesFrame:GetWidth()
    self.database.notesWindow.height = self.notesFrame:GetHeight()
end

function MinimapControl:RestoreNotesPosition()
    local offset = self.ClampedNotesOffset(
        UIParent:GetWidth(),
        UIParent:GetHeight(),
        self.notesFrame:GetWidth(),
        self.notesFrame:GetHeight(),
        self.database.notesWindow.x,
        self.database.notesWindow.y,
        self.NOTE_TAB_OUTSET
    )
    self.database.notesWindow.x = offset.x
    self.database.notesWindow.y = offset.y
    self.notesFrame:ClearAllPoints()
    self.notesFrame:SetPoint(
        "CENTER",
        UIParent,
        "CENTER",
        offset.x,
        offset.y
    )
end

function MinimapControl:RefreshLockButton()
    self.lockButton:SetText(
        self.database.notesWindow.locked and "Unlock" or "Lock"
    )
    if self.resizeGrip then
        self.resizeGrip:SetAlpha(
            self.database.notesWindow.locked and 0.35 or 1
        )
    end
end

function MinimapControl:ToggleLocked()
    self.database.notesWindow.locked =
        not self.database.notesWindow.locked
    self:RefreshLockButton()
end

local function resolveNoteIcon(icon)
    if icon == nil or tostring(icon) == "" then
        return nil
    end
    local number = tonumber(icon)
    if number then
        return number
    end
    local text = tostring(icon)
    if string.find(text, "Interface\\", 1, true) == 1 then
        return text
    end
    if C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        local texture = C_Spell.GetSpellTexture(text)
        if texture then
            return texture
        end
    end
    if type(GetSpellTexture) == "function" then
        return GetSpellTexture(text)
    end
end

local function positionCell(cell, row, left, width, centered)
    cell:ClearAllPoints()
    cell:SetPoint("LEFT", row, "LEFT", left + 4, 0)
    cell:SetWidth(math.max(1, width - 8))
    cell:SetHeight(20)
    cell:SetJustifyH(centered and "CENTER" or "LEFT")
    if cell.SetWordWrap then
        cell:SetWordWrap(false)
    end
end

function MinimapControl:LayoutNoteTabs()
    if not self.noteTabs or not self.noteContent then
        return
    end
    local count = #self.noteContent.tabs
    if count == 0 then
        return
    end
    local overlap = 16
    local available = math.max(1, self.notesFrame:GetWidth() - 16)
    local maxWidth = math.max(
        42,
        math.floor((available + overlap * (count - 1)) / count)
    )
    for index = 1, count do
        local tab = self.noteTabs[index]
        tab:ClearAllPoints()
        if index == 1 then
            self.AnchorFirstNoteTab(tab, self.notesFrame)
        else
            tab:SetPoint(
                "LEFT",
                self.noteTabs[index - 1],
                "RIGHT",
                -overlap,
                0
            )
        end
        self.ResizeNativeTab(tab, maxWidth)
    end
end

function MinimapControl:RefreshNoteTabs()
    local tabs = self.noteContent.tabs
    local count = math.min(#tabs, self.MAX_NOTE_TABS)
    for index = 1, self.MAX_NOTE_TABS do
        local button = self.noteTabs[index]
        local tab = tabs[index]
        if tab and index <= count then
            button.noteIndex = index
            button:SetText(tab.title)
            button:Show()
        else
            button:Hide()
        end
    end
    if type(PanelTemplates_SetNumTabs) == "function" then
        PanelTemplates_SetNumTabs(self.notesFrame, count)
    else
        self.notesFrame.numTabs = count
    end
    self:LayoutNoteTabs()
end

function MinimapControl:ClearNoteRows()
    if self.noteHeader then
        self.noteHeader:Hide()
    end
    for _, row in ipairs(self.noteRows or {}) do
        row:Hide()
    end
    self.notesText:Hide()
end

function MinimapControl:EnsureNoteRow(index)
    local row = self.noteRows[index]
    if row then
        return row
    end

    row = CreateFrame("Frame", nil, self.notesContent)
    row:SetHeight(24)
    row:EnableMouse(true)

    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    row.background:SetColorTexture(0.06, 0.07, 0.08, 0.42)

    row.separator = row:CreateTexture(nil, "BORDER")
    row.separator:SetColorTexture(0.35, 0.3, 0.18, 0.65)
    row.separator:SetPoint("BOTTOMLEFT")
    row.separator:SetPoint("BOTTOMRIGHT")
    row.separator:SetHeight(1)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.input = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    row.action = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    row.when = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    row.nextStep = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    row.nextStep:SetTextColor(0.45, 1, 0.3)

    row.dividers = {}
    for dividerIndex = 1, 3 do
        local divider = row:CreateTexture(nil, "BORDER")
        divider:SetColorTexture(0.3, 0.27, 0.18, 0.55)
        divider:SetWidth(1)
        divider:SetPoint("TOP", row, "TOP")
        divider:SetPoint("BOTTOM", row, "BOTTOM")
        row.dividers[dividerIndex] = divider
    end

    row:SetScript("OnEnter", function(item)
        local data = item.noteData
        if not data then
            return
        end
        GameTooltip:SetOwner(item, "ANCHOR_RIGHT")
        GameTooltip:AddLine(data.input .. ": " .. data.action)
        if data.when ~= "" then
            GameTooltip:AddLine("When: " .. data.when, 1, 1, 1, true)
        end
        if data.next ~= "" then
            GameTooltip:AddLine("Next: " .. data.next, 0.6, 1, 0.5, true)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.noteRows[index] = row
    return row
end

function MinimapControl:ShowNoteTab(index)
    local tabs = self.noteContent and self.noteContent.tabs or {}
    if #tabs == 0 then
        return
    end
    index = math.max(1, math.min(tonumber(index) or 1, #tabs))
    self.activeNoteTab = index
    if type(PanelTemplates_SetTab) == "function" then
        PanelTemplates_SetTab(self.notesFrame, index)
    else
        self.notesFrame.selectedTab = index
    end

    self:ClearNoteRows()
    local tab = tabs[index]
    local width = math.max(1, self.notesFrame:GetWidth() - 54)
    self.notesContent:SetWidth(width)
    if tab.format == "structured" and #tab.rows > 0 then
        local columns = self.StructuredColumnWidths(width)
        local positions = {
            columns.input,
            columns.input + columns.action,
            columns.input + columns.action + columns.when,
        }
        self.noteHeader:Show()
        self.noteHeader:ClearAllPoints()
        self.noteHeader:SetPoint("TOPLEFT", self.notesContent, "TOPLEFT")
        self.noteHeader:SetWidth(width)
        positionCell(
            self.noteHeader.input,
            self.noteHeader,
            0,
            columns.input,
            self.STRUCTURED_HEADER_ALIGNMENT.input
        )
        positionCell(
            self.noteHeader.action,
            self.noteHeader,
            columns.input,
            columns.action,
            self.STRUCTURED_HEADER_ALIGNMENT.action
        )
        positionCell(
            self.noteHeader.when,
            self.noteHeader,
            positions[2],
            columns.when,
            self.STRUCTURED_HEADER_ALIGNMENT.when
        )
        positionCell(
            self.noteHeader.nextStep,
            self.noteHeader,
            positions[3],
            columns.next,
            self.STRUCTURED_HEADER_ALIGNMENT.next
        )

        local previous = self.noteHeader
        for rowIndex, data in ipairs(tab.rows) do
            local row = self:EnsureNoteRow(rowIndex)
            row.noteData = data
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, 0)
            row:SetWidth(width)
            row.background:SetAlpha(rowIndex % 2 == 0 and 0.7 or 1)
            row.input:SetText(data.input)
            row.action:SetText(data.action)
            row.when:SetText(data.when)
            row.nextStep:SetText(data.next)
            positionCell(row.input, row, 0, columns.input, true)
            local icon = resolveNoteIcon(data.icon)
            local actionLeft = columns.input
            local actionTextLeft = actionLeft
            local actionTextWidth = columns.action
            if icon then
                row.icon:SetTexture(icon)
                row.icon:ClearAllPoints()
                row.icon:SetPoint("LEFT", row, "LEFT", actionLeft + 3, 0)
                row.icon:Show()
                actionTextLeft = actionLeft + 18
                actionTextWidth = columns.action - 18
            else
                row.icon:Hide()
            end
            positionCell(
                row.action,
                row,
                actionTextLeft,
                actionTextWidth,
                false
            )
            positionCell(
                row.when,
                row,
                positions[2],
                columns.when,
                false
            )
            positionCell(
                row.nextStep,
                row,
                positions[3],
                columns.next,
                false
            )
            for dividerIndex, divider in ipairs(row.dividers) do
                divider:ClearAllPoints()
                divider:SetPoint(
                    "LEFT",
                    row,
                    "LEFT",
                    positions[dividerIndex],
                    0
                )
            end
            row:Show()
            previous = row
        end
        self.notesContent:SetHeight(20 + #tab.rows * 24)
    else
        local text = tab.format == "freeform"
                and table.concat(tab.text or {}, "\n\n")
            or "This tab has no rows."
        if text == "" then
            text = "This tab has no notes."
        end
        self.notesText:SetText(text)
        self.notesText:Show()
        local textHeight = self.notesText:GetStringHeight() or 1
        self.notesContent:SetHeight(math.max(1, textHeight + 8))
    end
    self.notesScroll:SetVerticalScroll(0)
    self.notesScroll:UpdateScrollChildRect()
end

function MinimapControl:RefreshNotes()
    local profile = AutoMod.Profiles:Selected(self.database)
    local content = self.NotesContent(profile)
    self.notesTitle:SetText("AutoMod AI Profiles Notes · " .. content.title)
    if self.noteProfileID ~= content.profileID then
        self.activeNoteTab = 1
    end
    self.noteProfileID = content.profileID
    self.noteContent = content
    self:RefreshNoteTabs()
    self:ShowNoteTab(self.activeNoteTab or 1)
end

function MinimapControl:Refresh()
    if self.notesFrame and self.notesFrame:IsShown() then
        self:RefreshNotes()
    end
end

function MinimapControl:RefreshNotesLayout()
    if not self.notesContent then
        return
    end
    self.notesContent:SetWidth(
        math.max(1, self.notesFrame:GetWidth() - 54)
    )
    self:LayoutNoteTabs()
    if self.noteContent then
        self:ShowNoteTab(self.activeNoteTab or 1)
    end
end

function MinimapControl:ToggleNotes()
    if self.notesFrame:IsShown() then
        self.notesFrame:Hide()
    else
        self:RefreshNotes()
        self.notesFrame:Show()
    end
end

function MinimapControl:HandleClick(mouseButton)
    if mouseButton == "RightButton" then
        AutoMod.UI:Show()
    elseif mouseButton == "LeftButton" then
        self:ToggleNotes()
    end
end

function MinimapControl:CreateButton()
    local button = CreateFrame(
        "Button",
        "AutoModMinimapButton",
        Minimap
    )
    self.button = button
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    if Minimap.GetFrameLevel then
        button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    end
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    self.icon = icon
    icon:SetTexture("Interface\\AddOns\\AutoMod\\Media\\AutoModIcon")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    self.iconMask = self.ApplyCircularIconMask(button, icon)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)

    button:SetScript("OnEnter", function()
        GameTooltip:SetOwner(button, "ANCHOR_LEFT")
        GameTooltip:AddLine("AutoMod AI Profiles")
        GameTooltip:AddLine("Left-click: Show profile notes", 1, 1, 1)
        GameTooltip:AddLine("Right-click: Open AutoMod AI Profiles", 1, 1, 1)
        GameTooltip:AddLine("Drag: Move around the minimap", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function(_, mouseButton)
        if self.justDragged then
            self.justDragged = false
            return
        end
        self:HandleClick(mouseButton)
    end)
    button:SetScript("OnDragStart", function()
        self.draggingButton = true
        self.justDragged = true
    end)
    button:SetScript("OnDragStop", function()
        self.draggingButton = false
    end)
    button:SetScript("OnUpdate", function()
        if self.draggingButton then
            self:UpdateButtonFromCursor()
        end
    end)

    self:UpdateButtonPosition()
end

function MinimapControl:CreateNotesWindow()
    local frame = self.CreateNotesFrame(UIParent)
    self.notesFrame = frame
    local size = self.NotesFrameSize(
        UIParent:GetWidth(),
        UIParent:GetHeight(),
        self.database.notesWindow.width,
        self.database.notesWindow.height
    )
    frame:SetSize(size.width, size.height)
    frame:SetClampedToScreen(true)
    self.ConfigureNotesFrameLayer(frame)
    frame:SetMovable(true)
    frame:SetResizable(true)
    local maxResizeWidth = math.min(720, UIParent:GetWidth())
    local maxResizeHeight = math.min(
        720,
        UIParent:GetHeight() - self.NOTE_TAB_OUTSET
    )
    if frame.SetResizeBounds then
        frame:SetResizeBounds(
            math.min(280, maxResizeWidth),
            math.min(170, maxResizeHeight),
            maxResizeWidth,
            maxResizeHeight
        )
    else
        frame:SetMinResize(
            math.min(280, maxResizeWidth),
            math.min(170, maxResizeHeight)
        )
        frame:SetMaxResize(maxResizeWidth, maxResizeHeight)
    end
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(window)
        if not self.database.notesWindow.locked then
            window:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(window)
        self.FinishNotesMove(window, function()
            self:SaveNotesPosition()
        end)
    end)
    frame:Hide()
    self:RestoreNotesPosition()

    local title = frame.TitleText
    self.notesTitle = title
    title:SetTextColor(1, 0.82, 0)

    local close = frame.CloseButton
    close:SetScript("OnClick", function()
        frame:Hide()
    end)

    local lock = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.lockButton = lock
    lock:SetSize(52, 20)
    lock:SetPoint("TOPRIGHT", close, "TOPLEFT", 2, -6)
    lock:SetScript("OnClick", function()
        self:ToggleLocked()
    end)

    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -5)
    title:SetPoint("RIGHT", lock, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")

    local inset = self.CreateNotesInset(frame)
    self.notesInset = inset
    inset:ClearAllPoints()
    inset:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        4,
        -self.NOTES_INSET_TOP
    )
    inset:SetPoint(
        "BOTTOMRIGHT",
        frame,
        "BOTTOMRIGHT",
        -6,
        self.NOTES_INSET_BOTTOM
    )

    self.noteTabs = {}
    for index = 1, self.MAX_NOTE_TABS do
        local tab = CreateFrame(
            "Button",
            "AutoModNotesFrameTab" .. index,
            frame,
            "CharacterFrameTabButtonTemplate"
        )
        tab:SetID(index)
        tab:SetFrameLevel(frame:GetFrameLevel() + 20)
        tab:SetScript("OnClick", function(button)
            self:ShowNoteTab(button.noteIndex or button:GetID())
        end)
        tab:Hide()
        self.noteTabs[index] = tab
    end

    local scroll = self.CreateNotesScrollFrame(inset)
    self.notesScroll = scroll
    scroll:SetPoint(
        "TOPLEFT",
        inset,
        "TOPLEFT",
        10,
        -self.NOTES_CONTENT_TOP_INSET
    )
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -28, 8)

    local content = CreateFrame("Frame", nil, scroll)
    self.notesContent = content
    content:SetSize(326, 1)
    scroll:SetScrollChild(content)

    local notes = content:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlightSmall"
    )
    self.notesText = notes
    notes:SetPoint("TOPLEFT", 3, -3)
    notes:SetPoint("TOPRIGHT", -3, -3)
    notes:SetJustifyH("LEFT")
    notes:SetJustifyV("TOP")
    notes:SetWordWrap(true)

    local header = CreateFrame(
        "Frame",
        nil,
        content
    )
    self.noteHeader = header
    header:SetHeight(20)
    header.input = header:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    header.input:SetText("INPUT")
    header.action = header:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    header.action:SetText("ACTION")
    header.when = header:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    header.when:SetText("WHEN")
    header.nextStep = header:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    header.nextStep:SetText("NEXT")
    header.separator = header:CreateTexture(nil, "BORDER")
    header.separator:SetColorTexture(0.72, 0.55, 0.18, 0.9)
    header.separator:SetPoint("BOTTOMLEFT")
    header.separator:SetPoint("BOTTOMRIGHT")
    header.separator:SetHeight(1)
    header:Hide()

    self.noteRows = {}

    local resizeGrip = CreateFrame("Button", nil, frame)
    self.resizeGrip = resizeGrip
    resizeGrip:SetSize(16, 16)
    resizeGrip:SetPoint("BOTTOMRIGHT", -2, 2)
    resizeGrip:SetNormalTexture(
        "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up"
    )
    resizeGrip:SetHighlightTexture(
        "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight"
    )
    resizeGrip:SetPushedTexture(
        "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down"
    )
    resizeGrip:SetScript("OnMouseDown", function(_, mouseButton)
        if mouseButton == "LeftButton"
            and not self.database.notesWindow.locked
        then
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)
    resizeGrip:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "LeftButton" then
            frame:StopMovingOrSizing()
            self:SaveNotesSize()
            self:SaveNotesPosition()
            self:RefreshNotesLayout()
        end
    end)
    frame:SetScript("OnSizeChanged", function()
        self:RefreshNotesLayout()
    end)
    self:RefreshLockButton()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "AutoModNotesFrame")
    end
end

function MinimapControl:Initialize(database)
    self.database = database
    self:EnsureSettings()
    self:CreateNotesWindow()
    self:CreateButton()
end
