---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsEditor
local editor = EXUI:GetModule('editor')

---@class EXUICharacterSettings
local characterSettings = EXUI:GetModule('character-settings')

local MIN_WIDTH = 640
local PADDING = 12
local GAP = 8
local GROUP_GAP = 18
local BUTTON_HEIGHT = 26
local BUTTON_PADDING = 26
local CENTER_LINE_PIXELS = 3
-- Above the frames and their arrows, below the right-click menu
local CENTER_LINE_LEVEL = 2200

local function createToggle(bar, label, value, onChange)
    local toggle = EXFrames:GetFrame('checkbox'):Create()
    toggle:SetParent(bar)
    toggle:SetOptionData({
        label = label,
        currentValue = function()
            return value
        end,
        onChange = onChange,
    })
    toggle:SetFrameWidth(24 + toggle.Label:GetUnboundedStringWidth())
    return toggle
end

local function createButton(bar, label, onClick, options)
    local button = EXFrames:GetFrame('simple-button'):Create(bar)
    local data = { label = label, onClick = onClick }
    for key, value in pairs(options or {}) do
        data[key] = value
    end
    button:SetOptionData(data)
    button:SetSize(button.text:GetUnboundedStringWidth() + BUTTON_PADDING, BUTTON_HEIGHT)
    return button
end

local function setDisabled(button, disabled)
    if button.disabled ~= disabled then
        button.optionData.disabled = disabled
        button:SetOptionData(button.optionData)
    end
end

local function getHelpText()
    if editor.activeFrame then
        return L['Drag it or use the arrow keys (Shift: bigger steps). Click the same spot again to reach what is behind it.']
    end
    if editor.turnedOffLabel then
        return L['%s is turned off. Undo brings it back.']:format(editor.turnedOffLabel)
    end
    return L['Click anything on your screen to change it, or drag it to move it. Escape closes Edit Mode.']
end

editor.EnsureOptionBar = function(self)
    if self.optionBar then
        return
    end

    local theme = EXUI.const.theme
    local bar = CreateFrame('Frame', 'ExalityUIEditorOptionBar', UIParent, 'BackdropTemplate')
    bar:SetFrameStrata('FULLSCREEN_DIALOG')
    bar:SetFrameLevel(5000)
    bar:SetClampedToScreen(true)
    bar:SetPoint('TOP', UIParent, 'TOP', 0, -8)
    EXUI:ApplySolidBorder(bar, 1, theme.border, theme.background, { register = false })

    bar:EnableMouse(true)
    bar:SetMovable(true)
    bar:RegisterForDrag('LeftButton')
    bar:SetScript('OnDragStart', bar.StartMoving)
    bar:SetScript('OnDragStop', function()
        bar:StopMovingOrSizing()
        editor:RefreshSelection()
    end)

    local title = bar:CreateFontString(nil, 'OVERLAY')
    title:SetFont(EXUI.const.fonts.DEFAULT, 14, 'OUTLINE')
    title:SetTextColor(unpack(theme.text))
    title:SetText(L['Edit Mode'])
    title:SetPoint('LEFT', bar, 'TOPLEFT', PADDING, -PADDING - BUTTON_HEIGHT / 2)

    bar.snap = createToggle(bar, L['Snap'], self.snapEnabled, function(value)
        editor:SetSnapEnabled(value)
        editor:FocusKeyboardCapture()
    end)
    bar.grid = createToggle(bar, L['Grid'], self.gridShown, function(value)
        editor.gridShown = value
        editor:RefreshGrid()
        editor:FocusKeyboardCapture()
    end)
    bar.character = createToggle(bar, L['Only This Character'], characterSettings:IsEnabled(), function(value)
        characterSettings:SetEnabled(value)
        editor:FocusKeyboardCapture()
    end)
    characterSettings:Observe('enabled', function(value)
        bar.character.suppressOnChange = true
        bar.character:SetValue('value', value)
        bar.character.suppressOnChange = false
    end)
    bar.undo = createButton(bar, L['Undo'], function()
        editor:Undo()
    end)
    bar.redo = createButton(bar, L['Redo'], function()
        editor:Redo()
    end)
    bar.discard = createButton(bar, L['Discard Changes'], function()
        editor:DiscardChanges()
    end)
    bar.done = createButton(bar, L['Done'], function()
        editor:DisableEditor()
    end, {
        color = theme.accentDark,
        hoverColor = theme.accent,
        hoverBorderColor = theme.accentLight,
    })
    bar.done:SetWidth(math.max(90, bar.done:GetWidth()))

    local x = PADDING
    for _, item in ipairs({
        { bar.done, GROUP_GAP },
        { bar.discard, GAP },
        { bar.redo, GAP },
        { bar.undo, GROUP_GAP },
        { bar.character, GROUP_GAP },
        { bar.grid, GROUP_GAP },
        { bar.snap, GROUP_GAP },
    }) do
        local widget, gap = unpack(item)
        widget:SetPoint('RIGHT', bar, 'TOPRIGHT', -x, -PADDING - BUTTON_HEIGHT / 2)
        x = x + widget:GetWidth() + gap
    end
    local width = math.max(MIN_WIDTH, x + title:GetUnboundedStringWidth() + PADDING)
    bar:SetWidth(width)

    local help = bar:CreateFontString(nil, 'OVERLAY')
    help:SetFont(EXUI.const.fonts.DEFAULT, 11, 'OUTLINE')
    help:SetTextColor(unpack(theme.textMuted))
    help:SetJustifyH('LEFT')
    help:SetSpacing(3)
    help:SetWidth(width - PADDING * 2)
    help:SetPoint('TOPLEFT', PADDING, -PADDING - BUTTON_HEIGHT - GAP)
    bar.help = help

    bar.Refresh = function(f)
        local text = getHelpText()
        if optionsFields:IsAdvancedMode() then
            text = text .. '\n' .. L['Tab selects the next frame, right-click opens a menu with more.']
        end
        f.help:SetText(text)
        f:SetHeight(PADDING * 2 + BUTTON_HEIGHT + GAP + f.help:GetStringHeight())
        setDisabled(f.undo, not editor:CanUndo())
        setDisabled(f.redo, not editor:CanRedo())
        setDisabled(f.discard, not editor:CanUndo())
    end

    self.optionBar = bar
end

local function addLine(grid, isVertical, offset, thickness)
    grid.used = grid.used + 1
    local line = grid.lines[grid.used] or grid:CreateTexture(nil, 'BACKGROUND')
    grid.lines[grid.used] = line
    line:ClearAllPoints()
    if isVertical then
        line:SetPoint('TOP', offset, 0)
        line:SetPoint('BOTTOM', offset, 0)
        line:SetWidth(thickness)
    else
        line:SetPoint('LEFT', 0, offset)
        line:SetPoint('RIGHT', 0, offset)
        line:SetHeight(thickness)
    end
    line:SetColorTexture(1, 1, 1, 0.13)
    line:Show()
end

-- The middle of the screen, drawn over the frames so it can be seen through all of them
local function createCenterLines(grid)
    local center = CreateFrame('Frame', nil, grid)
    center:SetAllPoints()
    center:SetFrameLevel(CENTER_LINE_LEVEL)
    center.vertical = center:CreateTexture(nil, 'ARTWORK')
    center.vertical:SetPoint('TOP')
    center.vertical:SetPoint('BOTTOM')
    center.horizontal = center:CreateTexture(nil, 'ARTWORK')
    center.horizontal:SetPoint('LEFT')
    center.horizontal:SetPoint('RIGHT')
    for _, line in ipairs({ center.vertical, center.horizontal }) do
        line:SetColorTexture(unpack(EXUI.const.theme.accent))
    end
    grid.center = center
end

local function drawGrid(grid)
    local thickness = EXUI:ScalePixels(1, grid)
    grid.used = 0
    grid.center.vertical:SetWidth(thickness * CENTER_LINE_PIXELS)
    grid.center.horizontal:SetHeight(thickness * CENTER_LINE_PIXELS)
    for isVertical, length in pairs({ [true] = UIParent:GetWidth(), [false] = UIParent:GetHeight() }) do
        for i = 1, math.floor(length / 2 / editor.GRID_SIZE) do
            addLine(grid, isVertical, i * editor.GRID_SIZE, thickness)
            addLine(grid, isVertical, -i * editor.GRID_SIZE, thickness)
        end
    end
    for i = grid.used + 1, #grid.lines do
        grid.lines[i]:Hide()
    end
end

---@param isClosing boolean|nil
editor.RefreshGrid = function(self, isClosing)
    if isClosing or not self.gridShown then
        if self.grid then
            self.grid:Hide()
        end
        return
    end
    if not self.grid then
        self.grid = CreateFrame('Frame', nil, UIParent)
        self.grid:SetFrameStrata('FULLSCREEN_DIALOG')
        self.grid:SetFrameLevel(1)
        self.grid:SetAllPoints()
        self.grid.lines = {}
        createCenterLines(self.grid)
    end
    drawGrid(self.grid)
    self.grid:Show()
end
