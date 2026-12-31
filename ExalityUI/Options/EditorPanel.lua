---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsEditor
local editor = EXUI:GetModule('editor')

local PANEL_WIDTH = 272
local PADDING = 12
local CONTENT_WIDTH = PANEL_WIDTH - PADDING * 2
local COLUMN_GAP = 8
local ROW_GAP = 8
local SECTION_GAP = 12
local BUTTON_HEIGHT = 26
local SMALL_BUTTON_HEIGHT = 22
local SLIDER_HEIGHT = 34
local INPUT_HEIGHT = 22
local ANCHOR_HEIGHT = 84
local LABEL_HEIGHT = 14
-- Leaves room for the arrows around the selected frame.
local FRAME_GAP = 24
local SCREEN_GAP = 6
local MAX_DRIFT = 80

local function createText(parent, size, color)
    local text = parent:CreateFontString(nil, 'OVERLAY')
    text:SetFont(EXUI.const.fonts.DEFAULT, size, 'OUTLINE')
    text:SetTextColor(unpack(color))
    text:SetJustifyH('LEFT')
    text:SetWordWrap(false)
    return text
end

local function createButton(parent, label, onClick, options)
    local button = EXFrames:GetFrame('simple-button'):Create(parent)
    local data = { label = label, onClick = onClick }
    for key, value in pairs(options or {}) do
        data[key] = value
    end
    button:SetOptionData(data)
    button:SetHeight(SMALL_BUTTON_HEIGHT)
    return button
end

local function refocusLater()
    C_Timer.After(0, function()
        if not GetCurrentKeyBoardFocus() then
            editor:FocusKeyboardCapture()
        end
    end)
end

local function createOffsetInput(parent, label, axis)
    local theme = EXUI.const.theme
    local container = CreateFrame('Frame', nil, parent)
    container:SetHeight(INPUT_HEIGHT)

    local name = createText(container, 11, theme.text)
    name:SetPoint('LEFT')
    name:SetText(label)

    local box = CreateFrame('Frame', nil, container, 'BackdropTemplate')
    box:SetPoint('TOPLEFT', 16, 0)
    box:SetPoint('BOTTOMRIGHT')
    EXUI:ApplySolidBorder(box, 1, theme.border, theme.backgroundDeep, { register = false })

    local editBox = CreateFrame('EditBox', nil, box)
    editBox:SetAutoFocus(false)
    editBox:SetFont(EXUI.const.fonts.DEFAULT, 11, 'OUTLINE')
    editBox:SetTextColor(unpack(theme.text))
    editBox:SetPoint('TOPLEFT', 6, 0)
    editBox:SetPoint('BOTTOMRIGHT', -6, 0)
    editBox:SetScript('OnEnterPressed', editBox.ClearFocus)
    editBox:SetScript('OnEscapePressed', function(self)
        self:SetText(self.shownText)
        self:ClearFocus()
    end)
    editBox:SetScript('OnEditFocusLost', function(self)
        local value = tonumber(self:GetText())
        local frame = editor:GetActiveFrame()
        local position = frame and editor:GetFramePosition(frame)
        if value and position and self:GetText() ~= self.shownText then
            position[axis] = value
            editor:ApplyPosition(frame, position.point, position.relativeTo, position.relativePoint, position.x,
                position.y, { skipMagnetism = true })
        end
        container:Refresh()
        refocusLater()
    end)

    container.editBox = editBox
    container.Refresh = function()
        local frame = editor:GetActiveFrame()
        local position = frame and editor:GetFramePosition(frame)
        if position and not editBox:HasFocus() then
            editBox.shownText = tostring(editor:FormatOffset(position[axis]))
            editBox:SetText(editBox.shownText)
        end
    end
    return container
end

local function createAnchorPicker(parent, label, key)
    local picker = EXFrames:GetFrame('anchor-point'):Create()
    picker:SetParent(parent)
    picker.Refresh = function(self)
        self:SetOptionData({
            label = label,
            currentValue = function()
                local frame = editor:GetActiveFrame()
                local position = frame and editor:GetFramePosition(frame)
                return position and position[key]
            end,
            onChange = function(value)
                local frame = editor:GetActiveFrame()
                local position = editor:GetFramePosition(frame)
                position[key] = value
                editor:SetAnchor(frame, position.point, position.relativePoint)
            end,
        })
    end
    return picker
end

local function setDisabled(button, disabled)
    if button.disabled ~= disabled then
        button.optionData.disabled = disabled
        button:SetOptionData(button.optionData)
    end
end

---Stacks rows from the top. Each row is a list of frames that share the width.
local function createStack(panel)
    local stack = { y = -PADDING }
    stack.Add = function(self, height, gap, ...)
        local count = select('#', ...)
        local width = (CONTENT_WIDTH - COLUMN_GAP * (count - 1)) / count
        for i = 1, count do
            local widget = select(i, ...)
            widget:ClearAllPoints()
            widget:SetPoint('TOPLEFT', panel, 'TOPLEFT', PADDING + (i - 1) * (width + COLUMN_GAP), self.y)
            widget:SetSize(width, height)
            widget:Show()
        end
        self.y = self.y - height - gap
    end
    return stack
end

local function createPanel()
    local theme = EXUI.const.theme
    local icons = EXUI.const.textures.frame.icons
    local panel = CreateFrame('Frame', 'ExalityUIEditorPanel', UIParent, 'BackdropTemplate')
    panel:SetFrameStrata('FULLSCREEN_DIALOG')
    panel:SetFrameLevel(5000)
    panel:SetWidth(PANEL_WIDTH)
    panel:EnableMouse(true)
    panel:Hide()
    EXUI:ApplySolidBorder(panel, 1, theme.border, theme.background, { register = false })

    local function run(method, ...)
        local args = { ... }
        return function()
            editor[method](editor, editor:GetActiveFrame(), unpack(args, 1, 2))
            refocusLater()
        end
    end

    panel.name = createText(panel, 14, theme.text)
    panel.name:SetPoint('TOPLEFT', PADDING, -PADDING)
    panel.name:SetPoint('RIGHT', -PADDING - 22, 0)
    panel.module = createText(panel, 11, theme.textMuted)

    panel.close = createButton(panel, nil, function()
        editor:SetActiveFrame(nil)
    end, {
        iconOnly = true,
        icon = { texture = EXUI.const.textures.frame.closeIcon, width = 10, height = 10 },
    })
    panel.close:SetSize(20, 20)
    panel.close:SetPoint('TOPRIGHT', -PADDING + 5, -PADDING + 3)

    panel.previous = createButton(panel, nil, function()
        editor:CycleOverlap(-1)
    end, { icon = { texture = icons.chevronLeft, width = 10, height = 10 } })
    panel.next = createButton(panel, nil, function()
        editor:CycleOverlap(1)
    end, { icon = { texture = icons.chevronRight, width = 10, height = 10 } })
    panel.overlap = createText(panel, 11, theme.text)
    panel.overlap:SetJustifyH('CENTER')

    panel.settings = createButton(panel, L['Settings'], run('OpenSettings'), {
        color = theme.accentDark,
        hoverColor = theme.accent,
        hoverBorderColor = theme.accentLight,
    })
    panel.toggle = createButton(panel, L['Turn Off'], run('ToggleFrame'))

    panel.sliders = {}
    for i = 1, 2 do
        local slider = optionsFields:CreateRange()
        slider:SetParent(panel)
        slider.editBox:HookScript('OnEditFocusLost', refocusLater)
        panel.sliders[i] = slider
    end

    panel.placeLabel = createText(panel, 11, theme.textMuted)
    panel.placeLabel:SetText(L['Place on screen'])
    panel.centerHorizontal = createButton(panel, L['Center left-right'], run('AlignOnScreen', 'CENTER'))
    panel.centerVertical = createButton(panel, L['Center up-down'], run('AlignOnScreen', nil, 'CENTER'))
    panel.edges = {
        createButton(panel, L['Left'], run('AlignOnScreen', 'LEFT')),
        createButton(panel, L['Right'], run('AlignOnScreen', 'RIGHT')),
        createButton(panel, L['Top'], run('AlignOnScreen', nil, 'TOP')),
        createButton(panel, L['Bottom'], run('AlignOnScreen', nil, 'BOTTOM')),
    }
    panel.restore = createButton(panel, L['Put back where it was'], run('RestorePosition'))

    panel.x = createOffsetInput(panel, 'X', 'x')
    panel.y = createOffsetInput(panel, 'Y', 'y')
    panel.point = createAnchorPicker(panel, L['Anchor Point'], 'point')
    panel.relativePoint = createAnchorPicker(panel, L['Relative Anchor Point'], 'relativePoint')
    return panel
end

local function showSliders(panel, stack, frame, fields)
    local shown = {}
    for i, slider in ipairs(panel.sliders) do
        local field = fields[i]
        slider:SetShown(field ~= nil)
        if field then
            -- Set before the data, which writes the value.
            slider:SetOnChange(nil)
            slider:SetOptionData({
                label = field.label,
                min = field.min,
                max = field.max,
                step = field.step,
                currentValue = function()
                    return field.value
                end,
            })
            slider:SetOnChange(function(value)
                editor:SetSizeField(frame, field.name, value)
            end)
            shown[i] = slider
        end
    end
    if #shown > 0 then
        stack:Add(SLIDER_HEIGHT, SECTION_GAP, unpack(shown))
        for _, slider in ipairs(shown) do
            slider:SetFrameWidth(slider:GetWidth())
        end
    end
end

local function rebuild(panel, entry)
    local page = editor:GetPage(entry)
    local stack = createStack(panel)
    panel.name:SetText(entry.label)
    stack.y = stack.y - 18
    panel.module:SetShown(page ~= nil)
    if page then
        panel.module:SetText(EXUI:GetModule('options-catalog'):GetLabel(page.module))
        stack:Add(LABEL_HEIGHT, ROW_GAP, panel.module)
    end

    local index, count = editor:GetOverlap()
    for _, widget in ipairs({ panel.previous, panel.next, panel.overlap }) do
        widget:SetShown(index ~= nil)
    end
    if index then
        panel.overlap:SetText(L['%d of %d in this spot']:format(index, count))
        stack:Add(SMALL_BUTTON_HEIGHT, ROW_GAP, panel.overlap)
        panel.previous:ClearAllPoints()
        panel.previous:SetPoint('LEFT', panel.overlap, 'LEFT')
        panel.previous:SetSize(28, SMALL_BUTTON_HEIGHT)
        panel.next:ClearAllPoints()
        panel.next:SetPoint('RIGHT', panel.overlap, 'RIGHT')
        panel.next:SetSize(28, SMALL_BUTTON_HEIGHT)
    end

    local toggle = editor:GetToggle(entry)
    panel.settings:SetShown(page ~= nil)
    panel.toggle:SetShown(toggle ~= nil)
    if toggle then
        panel.toggle:SetText(toggle.currentValue() and L['Turn Off'] or L['Turn On'])
        stack:Add(BUTTON_HEIGHT, SECTION_GAP, panel.settings, panel.toggle)
    elseif page then
        stack:Add(BUTTON_HEIGHT, SECTION_GAP, panel.settings)
    end

    showSliders(panel, stack, entry.frame, editor:GetSizeFields(entry))

    stack:Add(LABEL_HEIGHT, 4, panel.placeLabel)
    stack:Add(SMALL_BUTTON_HEIGHT, ROW_GAP, panel.centerHorizontal, panel.centerVertical)
    stack:Add(SMALL_BUTTON_HEIGHT, ROW_GAP, unpack(panel.edges))
    stack:Add(SMALL_BUTTON_HEIGHT, SECTION_GAP, panel.restore)

    local isAdvanced = optionsFields:IsAdvancedMode()
    for _, widget in ipairs({ panel.x, panel.y, panel.point, panel.relativePoint }) do
        widget:SetShown(isAdvanced)
    end
    if isAdvanced then
        stack:Add(INPUT_HEIGHT, SECTION_GAP, panel.x, panel.y)
        stack:Add(ANCHOR_HEIGHT, SECTION_GAP, panel.point, panel.relativePoint)
    end
    panel:SetHeight(-stack.y - SECTION_GAP + PADDING)
end

local function getOverlapArea(a, b)
    local width = math.min(a.right, b.right) - math.max(a.left, b.left)
    local height = math.min(a.top, b.top) - math.max(a.bottom, b.bottom)
    return width > 0 and height > 0 and width * height or 0
end

local function getRect(frame, margin)
    local left, bottom, width, height = frame:GetRect()
    if not left then
        return
    end
    return { left = left - margin, bottom = bottom - margin, right = left + width + margin,
        top = bottom + height + margin }
end

-- Next to the frame, on the side that has room for it. A frame that fills the screen has no such side.
local function place(panel, target)
    local width, height = panel:GetSize()
    local screen = getRect(UIParent, -SCREEN_GAP)
    local bar = getRect(editor.optionBar, SCREEN_GAP)
    local centerX = (target.left + target.right - width) / 2
    local centerY = (target.bottom + target.top - height) / 2
    local columns = { target.left, centerX, target.right - width }
    local rows = { target.top - height, centerY, target.bottom }
    local best, bestCost
    local function try(left, bottom)
        left = math.max(screen.left, math.min(left, screen.right - width))
        bottom = math.max(screen.bottom, math.min(bottom, screen.top - height))
        local rect = { left = left, bottom = bottom, right = left + width, top = bottom + height }
        local cost = getOverlapArea(rect, target) * 1000 + getOverlapArea(rect, bar)
        if not bestCost or cost < bestCost then
            best, bestCost = rect, cost
        end
    end
    for _, bottom in ipairs(rows) do
        try(target.right, bottom)
        try(target.left - width, bottom)
    end
    for _, left in ipairs(columns) do
        try(left, target.bottom - height)
        try(left, target.top)
    end
    panel:ClearAllPoints()
    panel:SetPoint('BOTTOMLEFT', UIParent, 'BOTTOMLEFT', best.left - screen.left + SCREEN_GAP,
        best.bottom - screen.bottom + SCREEN_GAP)
end

-- The panel stays put for small changes, so its buttons don't run away from the mouse.
local function canStay(panel, frame)
    local rect = getRect(panel, 0)
    if not rect or panel.placedFor ~= frame or rect.bottom < 0 then
        return false
    end
    return getOverlapArea(rect, getRect(frame.editor, SCREEN_GAP)) == 0
        and getOverlapArea(rect, getRect(frame.editor, MAX_DRIFT)) > 0
end

editor.RefreshPanel = function(self)
    local frame = self.activeFrame
    if not frame or self.pressing or self.draggedFrame then
        if self.panel then
            self.panel:Hide()
        end
        return
    end
    self.panel = self.panel or createPanel()
    local panel = self.panel
    local index = self:GetOverlap()
    if self.panelOutdated or panel.shownFor ~= frame or panel.shownIndex ~= index then
        self.panelOutdated = nil
        panel.shownFor, panel.shownIndex = frame, index
        rebuild(panel, self:GetEntry(frame))
    end
    setDisabled(panel.restore, not self:HasMoved(frame))
    if panel.x:IsShown() then
        panel.x:Refresh()
        panel.y:Refresh()
        panel.point:Refresh()
        panel.relativePoint:Refresh()
    end
    if not canStay(panel, frame) then
        local target = getRect(frame.editor, FRAME_GAP)
        if target then
            place(panel, target)
            panel.placedFor = frame
        end
    end
    panel:Show()
end
