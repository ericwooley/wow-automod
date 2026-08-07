local _, AutoMod = ...

AutoMod = AutoMod or {}

local MinimapControl = {
    BUTTON_RADIUS = 80,
    DEFAULT_ANGLE = 225,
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

function MinimapControl.NotesContent(profile)
    if type(profile) ~= "table" then
        return {
            title = "No Profile Selected",
            text = "Select a profile from the AutoMod menu.",
        }
    end

    local lines = {}
    for _, note in ipairs(profile.usageNotes or profile.notes or {}) do
        lines[#lines + 1] = "• " .. tostring(note)
    end

    return {
        title = tostring(profile.title or "Selected Profile"),
        text = #lines > 0
                and table.concat(lines, "\n\n")
            or "This profile has no usage notes.",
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
    self.notesFrame:ClearAllPoints()
    self.notesFrame:SetPoint(
        "CENTER",
        UIParent,
        "CENTER",
        tonumber(self.database.notesWindow.x) or 0,
        tonumber(self.database.notesWindow.y) or 0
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

function MinimapControl:RefreshNotes()
    local profile = AutoMod.Profiles:Selected(self.database)
    local content = self.NotesContent(profile)
    self.notesTitle:SetText("AutoMod Notes · " .. content.title)
    self.notesText:SetText(content.text)
    local textHeight = self.notesText:GetStringHeight() or 1
    self.notesContent:SetHeight(math.max(1, textHeight + 12))
    self.notesScroll:UpdateScrollChildRect()
end

function MinimapControl:RefreshNotesLayout()
    if not self.notesText then
        return
    end
    self.notesContent:SetWidth(
        math.max(1, self.notesFrame:GetWidth() - 54)
    )
    local textHeight = self.notesText:GetStringHeight() or 1
    self.notesContent:SetHeight(math.max(1, textHeight + 12))
    self.notesScroll:UpdateScrollChildRect()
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

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)

    button:SetScript("OnEnter", function()
        GameTooltip:SetOwner(button, "ANCHOR_LEFT")
        GameTooltip:AddLine("AutoMod")
        GameTooltip:AddLine("Left-click: Show profile notes", 1, 1, 1)
        GameTooltip:AddLine("Right-click: Open AutoMod", 1, 1, 1)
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

local function addBorder(frame)
    local edges = {
        { "TOPLEFT", "TOPRIGHT", 1 },
        { "BOTTOMLEFT", "BOTTOMRIGHT", 1 },
        { "TOPLEFT", "BOTTOMLEFT", nil, 1 },
        { "TOPRIGHT", "BOTTOMRIGHT", nil, 1 },
    }
    for _, edge in ipairs(edges) do
        local texture = frame:CreateTexture(nil, "BORDER")
        texture:SetColorTexture(0.72, 0.55, 0.18, 0.9)
        texture:SetPoint(edge[1])
        texture:SetPoint(edge[2])
        if edge[3] then
            texture:SetHeight(edge[3])
        else
            texture:SetWidth(edge[4])
        end
    end
end

function MinimapControl:CreateNotesWindow()
    local frame = CreateFrame(
        "Frame",
        "AutoModNotesFrame",
        UIParent
    )
    self.notesFrame = frame
    frame:SetSize(
        tonumber(self.database.notesWindow.width) or 380,
        tonumber(self.database.notesWindow.height) or 280
    )
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(280, 180, 720, 720)
    else
        frame:SetMinResize(280, 180)
        frame:SetMaxResize(720, 720)
    end
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(window)
        if not self.database.notesWindow.locked then
            window:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(window)
        window:StopMovingOrSizing()
        self:SaveNotesPosition()
    end)
    frame:Hide()
    self:RestoreNotesPosition()

    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.025, 0.035, 0.05, 0.62)
    addBorder(frame)

    local title = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontHighlight"
    )
    self.notesTitle = title
    title:SetPoint("TOPLEFT", 14, -13)
    title:SetPoint("TOPRIGHT", -42, -13)
    title:SetJustifyH("LEFT")

    local close = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelCloseButton"
    )
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function()
        frame:Hide()
    end)

    local scroll = CreateFrame(
        "ScrollFrame",
        "AutoModNotesScrollFrame",
        frame,
        "UIPanelScrollFrameTemplate"
    )
    self.notesScroll = scroll
    scroll:SetPoint("TOPLEFT", 14, -43)
    scroll:SetPoint("BOTTOMRIGHT", -32, 48)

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

    local lock = CreateFrame(
        "Button",
        nil,
        frame,
        "UIPanelButtonTemplate"
    )
    self.lockButton = lock
    lock:SetSize(88, 24)
    lock:SetPoint("BOTTOMRIGHT", -38, 13)
    lock:SetScript("OnClick", function()
        self:ToggleLocked()
    end)

    local resizeGrip = CreateFrame("Button", nil, frame)
    self.resizeGrip = resizeGrip
    resizeGrip:SetSize(24, 24)
    resizeGrip:SetPoint("BOTTOMRIGHT", -5, 5)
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
            self:RefreshNotesLayout()
        end
    end)
    frame:SetScript("OnSizeChanged", function()
        self:RefreshNotesLayout()
    end)
    self:RefreshLockButton()

    local hint = frame:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontDisableSmall"
    )
    hint:SetPoint("BOTTOMLEFT", 14, 20)
    hint:SetText("Drag the background. Drag the corner to resize.")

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
