---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUIOptionsMain
local optionsMain = EXUI:GetModule('options-main')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsEditor
local editor = EXUI:GetModule('editor')

-- Simple mode's stand-in for the two anchor points and their offsets, see docs/SIMPLE-ADVANCED.md.
---@class EXUIOptionsPositionPicker
local positionPicker = EXUI:GetModule('options-position-picker')

local FIRST_LABELS = { ['Anchor Point'] = true, ['Icon Anchor'] = true, ['Aura Anchor'] = true }
local SECOND_LABELS = { ['Relative Anchor Point'] = true, ['Unit Frame'] = true, ['Nameplate'] = true }
local OFFSET_LABELS = { ['X Offset'] = 'x', ['Y Offset'] = 'y' }
local PICKER_TYPES = { ['anchor-point'] = true, dropdown = true }

local POINTS = {
    TOPLEFT = { -1, 1 },
    TOP = { 0, 1 },
    TOPRIGHT = { 1, 1 },
    LEFT = { -1, 0 },
    CENTER = { 0, 0 },
    RIGHT = { 1, 0 },
    BOTTOMLEFT = { -1, -1 },
    BOTTOM = { 0, -1 },
    BOTTOMRIGHT = { 1, -1 },
}

local STAGE_WIDTH, STAGE_HEIGHT = 236, 108
local PARENT_WIDTH, PARENT_HEIGHT = 138, 56
local SCREEN_WIDTH, SCREEN_HEIGHT = 170, 94
local SPOT_WIDTH, SPOT_HEIGHT = 32, 13
local SPOT_GAP = 3
local NUDGE_SIZE = 24
local NUDGE_GAP = 2
local NUDGE_STEP = NUDGE_SIZE + NUDGE_GAP
local SLIDER_GAP = 10
local SLIDER_HEIGHT = 32
local MAX_SLIDER_WIDTH = 260
local DEFAULT_OFFSET_RANGE = 1000
local COLUMN_GAP = 16
local TITLE_HEIGHT = 16
local TEXT_LEFT = STAGE_WIDTH + NUDGE_STEP * 3 - NUDGE_GAP + COLUMN_GAP * 2
local DEFAULT_SCREEN_MARGIN = 10
local DISABLED_TOOLTIP_WIDTH = 300
local SPOT_TOLERANCE = 0.5 -- frames are snapped to pixels
local REPEAT_DELAY, REPEAT_INTERVAL = 0.35, 0.05

local SPOT_COLOR = { 1, 1, 1, 0.12 }
local SPOT_HOVER_COLOR = { 1, 1, 1, 0.35 }

local pointNames, outsideSpots, nudges

--------------------------------------------------------------------------------
-- Finding the fields
--------------------------------------------------------------------------------

local function addToGroup(field, groups, slot, previous)
    for _, group in ipairs(groups) do
        if not group[slot] and (not previous or group[previous]) then
            group[slot] = field
            return
        end
    end
end

-- Alternatives that share a slot sit next to each other (A1 A2 R1 R2 ...), so each field goes to the first group missing it.
local function collectGroups(nodes, groups, found)
    for _, node in ipairs(nodes) do
        if node.type == 'optionGroup' or node.type == 'section' then
            collectGroups(node.children or {}, {}, found)
        elseif node.children then
            collectGroups(node.children, groups, found)
        elseif node.type == 'spacer' then
            local group = groups[#groups]
            if group and not group.y then
                table.insert(group.spacers, node)
            end
        elseif PICKER_TYPES[node.type] and FIRST_LABELS[node.label] then
            local group = { point = node, spacers = {} }
            table.insert(groups, group)
            table.insert(found, group)
        elseif PICKER_TYPES[node.type] and SECOND_LABELS[node.label] then
            addToGroup(node, groups, 'relativePoint')
        elseif node.type == 'range' and OFFSET_LABELS[node.label] then
            addToGroup(node, groups, OFFSET_LABELS[node.label], 'relativePoint')
        end
    end
    return found
end

local function copyNode(node, changes)
    local copy = {}
    for key, value in pairs(node) do
        copy[key] = value
    end
    for key, value in pairs(changes) do
        copy[key] = value
    end
    return copy
end

local function replaceNodes(nodes, replacements)
    local out = {}
    for _, node in ipairs(nodes) do
        local replacement = replacements[node]
        if replacement then
            table.insert(out, replacement)
        elseif replacement == nil then
            table.insert(out, node.children and copyNode(node, {
                children = replaceNodes(node.children, replacements),
            }) or node)
        end
    end
    return out
end

-- Takes the room that its row has left, so a spacer that indents the row keeps doing it.
local function rowWidth(row, group, replacements)
    local width = 100
    for _, node in ipairs(row) do
        if node ~= group.point and replacements[node] == nil then
            width = width - (node.width or 0)
        end
    end
    return width
end

local function findRow(nodes, field)
    for _, node in ipairs(nodes) do
        if node == field then
            return nil, true
        end
        if node.children then
            local row, found = findRow(node.children, field)
            if found then
                return row or (node.type == 'row' and node.children or nil), true
            end
        end
    end
end

local function hasTooltip(field)
    return field.tooltip and field.tooltip.text and field.tooltip.text ~= ''
end

local function explain(field, text)
    return hasTooltip(field) and field or copyNode(field, { tooltip = { text = text } })
end

--------------------------------------------------------------------------------
-- Reading and writing the position
--------------------------------------------------------------------------------

local function clamp(value, min, max)
    return math.min(math.max(value, min), max)
end

local function readPosition(parts)
    local point = parts.point.currentValue() or 'CENTER'
    return point, parts.relativePoint.currentValue() or point, parts.x.currentValue() or 0, parts.y.currentValue() or 0
end

local function write(field, value)
    if field.currentValue() ~= value then
        field.onChange(value)
    end
end

-- An offset that is already outside of the slider's range can only come back, one step at a time.
local function nudgedOffset(field, change)
    local current = field.currentValue() or 0
    return clamp(current + change, math.min(field.min or -math.huge, current), math.max(field.max or math.huge, current))
end

--- Swaps every anchor point pair with offsets for one position field in Simple mode, explains the pair in Advanced mode.
--- The first field of something that stands freely on the screen has
--- `screen = { frame = function() end, margin = number or { LEFT, RIGHT, TOP, BOTTOM }, linked = {} }`,
--- anything without it is part of another frame. `linked` is a setting that follows the picked spot:
--- `{ currentValue = function() end, onChange = function(value) end, forSpot = function(point) end }`.
positionPicker.Apply = function(self, nodes, isAdvanced)
    local groups = collectGroups(nodes, {}, {})
    if #groups == 0 then
        return nodes
    end

    local replacements = {}
    for _, group in ipairs(groups) do
        if group.relativePoint and group.x and group.y then
            local point = group.point
            if isAdvanced then
                replacements[point] = explain(point, L['The part of this element that is held in place.'])
                replacements[group.relativePoint] = explain(group.relativePoint, point.screen
                    and L['The part of the screen it is held to. The offsets move it from there.']
                    or L['The part of the frame behind it that it is held to. The offsets move it from there.'])
            else
                replacements[group.relativePoint] = false
                replacements[group.x] = false
                replacements[group.y] = false
                for _, spacer in ipairs(group.spacers) do
                    replacements[spacer] = false
                end
                local row = findRow(nodes, point)
                local linked = point.screen and point.screen.linked
                local function getValue()
                    local anchor, relativePoint, x, y = readPosition(group)
                    return { point = anchor, relativePoint = relativePoint, x = x, y = y }
                end
                local function setValue(value)
                    write(group.point, value.point)
                    write(group.relativePoint, value.relativePoint)
                    write(group.x, value.x)
                    write(group.y, value.y)
                    if value.linked ~= nil then
                        linked.onChange(value.linked)
                    end
                end
                replacements[point] = {
                    type = 'position-picker',
                    label = point.screen and L['Place on Screen'] or L['Where It Sits'],
                    name = point.name .. 'Position',
                    width = point.width and (row and rowWidth(row, group, replacements) or 100),
                    flex = point.flex,
                    depends = point.depends,
                    advanced = point.advanced or false,
                    screen = point.screen,
                    parts = group,
                    -- The whole position is one value, so that it is one step to undo.
                    currentValue = getValue,
                    onChange = setValue,
                    undo = linked and {
                        read = function()
                            local value = getValue()
                            value.linked = linked.currentValue()
                            return value
                        end,
                        write = setValue,
                    },
                }
            end
        end
    end
    return replaceNodes(nodes, replacements)
end

local function describeSpot(point, relativePoint)
    if point == relativePoint then
        return L['Inside: %s']:format(pointNames[point])
    end
    for _, spot in ipairs(outsideSpots) do
        if spot[1] == point and spot[2] == relativePoint then
            return spot[3]
        end
    end
    local own, parent = POINTS[point], POINTS[relativePoint]
    for axis = 1, 2 do
        local other = 3 - axis
        if parent[axis] ~= 0 and own[axis] == 0 and (own[other] == parent[other] or own[other] == 0) then
            return L['On the edge: %s']:format(pointNames[relativePoint])
        end
    end
    return L['Custom Spot']
end

local function describeOffsets(x, y)
    x, y = editor:FormatOffset(x), editor:FormatOffset(y)
    local moves = {}
    if x ~= 0 then
        table.insert(moves, (x < 0 and L['%d left'] or L['%d right']):format(math.abs(x)))
    end
    if y ~= 0 then
        table.insert(moves, (y < 0 and L['%d down'] or L['%d up']):format(math.abs(y)))
    end
    return #moves > 0 and L['Moved: %s']:format(table.concat(moves, ', ')) or ''
end

--------------------------------------------------------------------------------
-- Widget
--------------------------------------------------------------------------------

positionPicker.Init = function(self)
    self.pool = CreateFramePool('Frame', UIParent)
end

local function showTooltip(owner, text, width)
    if not owner.Tooltip then
        owner.Tooltip = EXFrames:GetFrame('tooltip'):Get({ text = text, width = width }, owner)
    end
    owner.Tooltip:SetText(text)
    owner.Tooltip:ShowTooltip()
end

local function hideTooltip(owner)
    if owner.Tooltip then
        owner.Tooltip:HideTooltip()
    end
end

-- The language is not known yet while the files load.
local function loadTexts()
    pointNames = {
        TOPLEFT = L['Top Left'],
        TOP = L['Top'],
        TOPRIGHT = L['Top Right'],
        LEFT = L['Left'],
        CENTER = L['Center'],
        RIGHT = L['Right'],
        BOTTOMLEFT = L['Bottom Left'],
        BOTTOM = L['Bottom'],
        BOTTOMRIGHT = L['Bottom Right'],
    }

    -- Spots next to the parent: own point, parent's point, name.
    outsideSpots = {
        { 'BOTTOMLEFT',  'TOPLEFT',     L['Above, on the left'] },
        { 'BOTTOM',      'TOP',         L['Above, in the middle'] },
        { 'BOTTOMRIGHT', 'TOPRIGHT',    L['Above, on the right'] },
        { 'RIGHT',       'LEFT',        L['Next to it, on the left'] },
        { 'LEFT',        'RIGHT',       L['Next to it, on the right'] },
        { 'TOPLEFT',     'BOTTOMLEFT',  L['Below, on the left'] },
        { 'TOP',         'BOTTOM',      L['Below, in the middle'] },
        { 'TOPRIGHT',    'BOTTOMRIGHT', L['Below, on the right'] },
    }

    nudges = {
        { x = 0,  y = 1,  tooltip = L['Move Up'],    texCoord = { 0, 1, 0, 0, 1, 1, 1, 0 } },
        { x = 0,  y = -1, tooltip = L['Move Down'],  texCoord = { 0, 0, 0, 1, 1, 0, 1, 1 } },
        { x = -1, y = 0,  tooltip = L['Move Left'],  texCoord = { 0, 1, 1, 1, 0, 0, 1, 0 } },
        { x = 1,  y = 0,  tooltip = L['Move Right'], texCoord = { 0, 0, 1, 0, 0, 1, 1, 1 } },
    }
end

local function createText(parent, size, color)
    local text = parent:CreateFontString(nil, 'OVERLAY')
    text:SetFont(EXFrames.assets.font.default(), size, 'OUTLINE')
    text:SetTextColor(unpack(color))
    text:SetJustifyH('LEFT')
    return text
end

local function createSpot(f, area, point, relativePoint, name)
    local spot = CreateFrame('Button', nil, area)
    spot:SetSize(SPOT_WIDTH, SPOT_HEIGHT)
    local anchor = POINTS[relativePoint]
    local inside = point == relativePoint
    local gap = inside and -SPOT_GAP or SPOT_GAP
    local sideways = not inside and anchor[2] == 0
    spot:SetPoint(point, area, relativePoint, (inside or sideways) and anchor[1] * gap or 0,
        sideways and 0 or anchor[2] * gap)
    spot:SetHitRectInsets(-2, -2, -2, -2)
    spot.point, spot.relativePoint = point, relativePoint

    local fill = spot:CreateTexture(nil, 'ARTWORK')
    fill:SetAllPoints()
    fill:SetColorTexture(1, 1, 1, 1)
    spot.fill = fill

    spot.SetActive = function(self, active)
        self.active = active
        fill:SetVertexColor(unpack(active and EXFrames.Theme.accent or SPOT_COLOR))
    end
    spot:SetScript('OnEnter', function(self)
        if not self.active then
            fill:SetVertexColor(unpack(SPOT_HOVER_COLOR))
        end
        showTooltip(self, name)
    end)
    spot:SetScript('OnLeave', function(self)
        self:SetActive(self.active)
        hideTooltip(self)
    end)
    spot:SetScript('OnClick', function(self)
        f:PickSpot(self.point, self.relativePoint)
    end)
    return spot
end

local function createArea(f, stage, width, height, fillColor)
    local area = CreateFrame('Frame', nil, stage)
    area:SetSize(width, height)
    area:SetPoint('CENTER')
    EXFrames:ApplyPanelChrome(area, { fillColor = fillColor, borderColor = EXFrames.Theme.borderInactive })
    area.spots = {}
    for point in pairs(POINTS) do
        table.insert(area.spots, createSpot(f, area, point, point, pointNames[point]))
    end

    -- Shows positions that are none of the spots.
    local marker = CreateFrame('Frame', nil, area)
    marker:SetSize(SPOT_WIDTH, SPOT_HEIGHT)
    marker:SetFrameLevel(area:GetFrameLevel() + 5)
    EXFrames:ApplyPanelChrome(marker, {
        fillColor = { EXFrames.Theme.accent[1], EXFrames.Theme.accent[2], EXFrames.Theme.accent[3], 0.5 },
        borderColor = EXFrames.Theme.accent,
    })
    area.marker = marker
    return area
end

local function createNudgeButton(f, icon, tooltip)
    local theme = EXFrames.Theme
    local button = CreateFrame('Button', nil, f)
    button:SetSize(NUDGE_SIZE, NUDGE_SIZE)
    EXFrames:ApplyPanelChrome(button, { fillColor = theme.backgroundLight, borderColor = theme.border })
    local texture = button:CreateTexture(nil, 'OVERLAY')
    texture:SetPoint('CENTER')
    texture:SetSize(icon.width, icon.height)
    texture:SetTexture(icon.texture)
    if icon.texCoord then
        texture:SetTexCoord(unpack(icon.texCoord))
    end
    button:SetScript('OnEnter', function(self)
        self.PPBorder:SetBorderColor(unpack(theme.accent))
        showTooltip(self, tooltip)
    end)
    button:SetScript('OnLeave', function(self)
        self.PPBorder:SetBorderColor(unpack(theme.border))
        hideTooltip(self)
    end)
    return button
end

local function stopNudging(button)
    if button.ticker then
        button.ticker:Cancel()
        button.ticker = nil
    end
end

local function createNudge(f, nudge)
    local button = createNudgeButton(f, {
        texture = EXFrames.assets.textures.icon.chevronDown,
        width = 12,
        height = 12,
        texCoord = nudge.texCoord,
    }, nudge.tooltip .. '\n' .. L['Hold to keep moving, hold Shift for bigger steps.'])
    button:SetPoint('CENTER', f.nudgeCenter, 'CENTER', nudge.x * NUDGE_STEP, nudge.y * NUDGE_STEP)
    local function step()
        f:Nudge(nudge.x, nudge.y)
    end
    button:SetScript('OnMouseDown', function(self, mouseButton)
        if mouseButton ~= 'LeftButton' then
            return
        end
        step()
        stopNudging(self)
        self.ticker = C_Timer.NewTimer(REPEAT_DELAY, function()
            self.ticker = C_Timer.NewTicker(REPEAT_INTERVAL, step)
        end)
    end)
    button:SetScript('OnMouseUp', stopNudging)
    button:SetScript('OnHide', stopNudging)
    return button
end

local function createSlider(f, axis)
    local slider = optionsFields:CreateRange()
    slider:SetParent(f)
    slider:SetOnChange(function(value)
        local option = f.optionData
        local position = option.currentValue()
        position[axis] = value
        option.onChange(position)
        f:Refresh()
    end)
    return slider
end

local function configure(f)
    f:SetSize(TEXT_LEFT + 200, TITLE_HEIGHT + STAGE_HEIGHT + SLIDER_GAP + SLIDER_HEIGHT + 2)

    f.Label = createText(f, 10, EXFrames.Theme.text)
    f.Label:SetPoint('TOPLEFT')

    local stage = CreateFrame('Frame', nil, f)
    stage:SetSize(STAGE_WIDTH, STAGE_HEIGHT)
    stage:SetPoint('TOPLEFT', 0, -TITLE_HEIGHT)
    EXFrames:ApplyPanelChrome(stage, {
        fillColor = EXFrames.Theme.backgroundDeep,
        borderColor = EXFrames.Theme.border,
    })

    f.parentArea = createArea(f, stage, PARENT_WIDTH, PARENT_HEIGHT, EXFrames.Theme.backgroundLight)
    for _, spot in ipairs(outsideSpots) do
        table.insert(f.parentArea.spots, createSpot(f, f.parentArea, unpack(spot)))
    end
    f.screenArea = createArea(f, stage, SCREEN_WIDTH, SCREEN_HEIGHT, EXFrames.Theme.backgroundLight)

    f.nudgeCenter = CreateFrame('Frame', nil, f)
    f.nudgeCenter:SetSize(NUDGE_SIZE, NUDGE_SIZE)
    f.nudgeCenter:SetPoint('CENTER', stage, 'RIGHT', COLUMN_GAP + NUDGE_STEP + NUDGE_SIZE / 2, 0)
    f.nudges = {}
    for i, nudge in ipairs(nudges) do
        f.nudges[i] = createNudge(f, nudge)
    end
    f.resetButton = createNudgeButton(f, {
        texture = EXFrames.assets.textures.solidWhite,
        width = 6,
        height = 6,
    }, L['Back to the Spot'])
    f.resetButton:SetPoint('CENTER', f.nudgeCenter)
    f.resetButton:SetScript('OnClick', function()
        f:PickSpot(f.point, f.relativePoint)
    end)

    f.sliders = {}
    for _, axis in ipairs({ 'x', 'y' }) do
        f.sliders[axis] = createSlider(f, axis)
    end
    f.sliders.x:SetPoint('TOPLEFT', stage, 'BOTTOMLEFT', 0, -SLIDER_GAP)
    f.sliders.y:SetPoint('LEFT', f.sliders.x, 'RIGHT', COLUMN_GAP, 0)

    f.Spot = createText(f, 12, EXFrames.Theme.text)
    f.Moved = createText(f, 11, EXFrames.Theme.textMuted)
    f.Spot:SetPoint('TOPLEFT', stage, 'TOPLEFT', TEXT_LEFT, -20)
    f.Moved:SetPoint('TOPLEFT', f.Spot, 'BOTTOMLEFT', 0, -8)

    f.moveButton = EXFrames:GetFrame('simple-button'):Create(f)
    f.moveButton:SetPoint('TOPLEFT', f.Moved, 'BOTTOMLEFT', 0, -10)
    f.moveButton:HookScript('OnEnter', function(self)
        f:RefreshMoveButton()
        if self.disabled then
            showTooltip(self, L['It is not on your screen right now. It may be turned off, waiting for a reload, or made for another specialization. You can still pick a spot on the small screen.'],
                DISABLED_TOOLTIP_WIDTH)
        end
    end)
    f.moveButton:HookScript('OnLeave', hideTooltip)

    f.Refresh = function(self)
        local option = self.optionData
        local point, relativePoint, x, y = readPosition(option.parts)
        self.point, self.relativePoint = point, relativePoint
        for axis, value in pairs({ x = x, y = y }) do
            self.sliders[axis]:SetState(value)
        end
        if option.screen then
            self:RefreshScreen(point, relativePoint, x, y)
        else
            self:RefreshParent(point, relativePoint, x, y)
        end
    end

    f.RefreshParent = function(self, point, relativePoint, x, y)
        local onSpot = false
        for _, spot in ipairs(self.parentArea.spots) do
            local active = spot.point == point and spot.relativePoint == relativePoint
            spot:SetActive(active)
            onSpot = onSpot or active
        end
        local marker = self.parentArea.marker
        marker:SetShown(not onSpot)
        marker:ClearAllPoints()
        marker:SetPoint(point, self.parentArea, relativePoint)
        self.Spot:SetText(describeSpot(point, relativePoint))
        self.Moved:SetText(describeOffsets(x, y))
    end

    f.RefreshScreen = function(self, point, relativePoint, x, y)
        local onSpot = false
        for _, spot in ipairs(self.screenArea.spots) do
            local spotX, spotY = self:GetScreenOffsets(spot.point)
            local active = spot.point == point and point == relativePoint
                and math.abs(spotX - x) < SPOT_TOLERANCE and math.abs(spotY - y) < SPOT_TOLERANCE
            spot:SetActive(active)
            onSpot = onSpot or active
        end
        local marker = self.screenArea.marker
        marker:SetShown(not onSpot)
        if onSpot then
            return
        end
        local frame = self.optionData.screen.frame()
        local scale = frame and frame:GetScale() or 1
        local own, parent = POINTS[point], POINTS[relativePoint]
        local maxX, maxY = (SCREEN_WIDTH - SPOT_WIDTH) / 2 - 1, (SCREEN_HEIGHT - SPOT_HEIGHT) / 2 - 1
        local centerX = (parent[1] / 2 + x * scale / UIParent:GetWidth()) * SCREEN_WIDTH - own[1] * SPOT_WIDTH / 2
        local centerY = (parent[2] / 2 + y * scale / UIParent:GetHeight()) * SCREEN_HEIGHT - own[2] * SPOT_HEIGHT / 2
        marker:ClearAllPoints()
        marker:SetPoint('CENTER', clamp(centerX, -maxX, maxX), clamp(centerY, -maxY, maxY))
    end

    -- Away from the edge by the margin, towards the middle of the screen.
    f.GetScreenOffsets = function(self, point)
        local margin = self.optionData.screen.margin or DEFAULT_SCREEN_MARGIN
        local x, y = POINTS[point][1], POINTS[point][2]
        local function get(side)
            return type(margin) == 'table' and (margin[side] or DEFAULT_SCREEN_MARGIN) or margin
        end
        return -x * get(x < 0 and 'LEFT' or 'RIGHT'), -y * get(y < 0 and 'BOTTOM' or 'TOP')
    end

    f.PickSpot = function(self, point, relativePoint)
        local option = self.optionData
        local parts, screen = option.parts, option.screen
        local x, y = 0, 0
        if screen then
            x, y = self:GetScreenOffsets(point)
        end
        option.onChange({
            point = point,
            relativePoint = relativePoint,
            x = clamp(x, parts.x.min or x, parts.x.max or x),
            y = clamp(y, parts.y.min or y, parts.y.max or y),
            linked = screen and screen.linked and screen.linked.forSpot(point),
        })
        self:Refresh()
        if screen and screen.linked then
            optionsFields:RefreshOptions()
        end
    end

    f.Nudge = function(self, x, y)
        local option = self.optionData
        local step = IsShiftKeyDown() and 10 or 1
        local value = option.currentValue()
        value.x = nudgedOffset(option.parts.x, x * step)
        value.y = nudgedOffset(option.parts.y, y * step)
        option.onChange(value)
        self:Refresh()
    end

    f.SetFrameWidth = function(self, width)
        self:SetWidth(width)
        local textWidth = math.max(60, width - TEXT_LEFT)
        self.Spot:SetWidth(textWidth)
        self.Moved:SetWidth(textWidth)
        self.moveButton:SetWidth(math.min(textWidth, math.max(180, self.moveButton.text:GetUnboundedStringWidth() + 32)))
        local sliderWidth = math.min(MAX_SLIDER_WIDTH, (width - COLUMN_GAP) / 2)
        self.sliders.x:SetFrameWidth(sliderWidth)
        self.sliders.y:SetFrameWidth(sliderWidth)
        for _, panel in ipairs({ stage, self.parentArea, self.screenArea, self.parentArea.marker, self.screenArea.marker,
            self.resetButton, unpack(self.nudges) }) do
            panel.PPBorder:SetBorderThickness(1)
        end
    end

    f.RefreshMoveButton = function(self)
        local screen = self.optionData.screen
        local disabled = not editor:CanEditFrame(screen.frame())
        local shown = self.moveButton.optionData
        if shown and shown.screen == screen and shown.disabled == disabled then
            return
        end
        self.moveButton:SetOptionData({
            label = L['Move on Screen'],
            screen = screen,
            disabled = disabled,
            color = disabled and EXFrames.Theme.backgroundLight or EXFrames.Theme.accent,
            borderColor = disabled and EXFrames.Theme.border or EXFrames.Theme.accent,
            hoverColor = EXFrames.Theme.accentLight,
            onClick = function()
                if not positionPicker:MoveOnScreen(screen.frame()) then
                    self:RefreshMoveButton()
                end
            end,
        })
    end

    f.SetOptionData = function(self, option)
        self.optionData = option
        self.Label:SetText(option.label)
        for axis, label in pairs({ x = L['Left / Right'], y = L['Up / Down'] }) do
            local part = option.parts[axis]
            self.sliders[axis]:SetOptionData({ label = label, min = part.min or -DEFAULT_OFFSET_RANGE,
                max = part.max or DEFAULT_OFFSET_RANGE, step = part.step })
        end
        local screen = option.screen
        self.parentArea:SetShown(not screen)
        self.screenArea:SetShown(screen ~= nil)
        self.resetButton:SetShown(not screen)
        self.moveButton:SetShown(screen ~= nil)
        if screen then
            self.Spot:SetText(L['Drag it where you want it'])
            self.Moved:SetText(L['Or pick a spot on the small screen, and use the arrows for the last bit.'])
            self:RefreshMoveButton()
        end
        self:Refresh()
    end

    -- A slider that is held while the window closes never gets its mouse up.
    f:SetScript('OnHide', function(self)
        for _, slider in pairs(self.sliders) do
            slider.isDragging = false
        end
    end)

    f.Destroy = function(self)
        positionPicker.pool:Release(self)
    end

    f.configured = true
end

positionPicker.Create = function(self)
    local f = self.pool:Acquire()
    if not pointNames then
        loadTexts()
    end
    if not f.configured then
        configure(f)
    end
    f:Show()
    return f
end

--- Opens Edit Mode with the frame selected; the options come back when it closes.
---@return boolean opened
positionPicker.MoveOnScreen = function(self, frame)
    if not editor:CanEditFrame(frame) then
        return false
    end
    if not editor:IsEditorEnabled() then
        optionsMain:ToggleEditMode()
        optionsMain.reopenAfterEditMode = editor:IsEditorEnabled()
    end
    if not editor:IsEditorEnabled() then
        return false
    end
    editor:SelectRegisteredFrame(frame)
    return true
end
