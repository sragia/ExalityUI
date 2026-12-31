local _, EXUI = ...

local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')
local data = EXUI:GetModule('data')
local editor = EXUI:GetModule('editor')
local picker = EXUI:GetModule('options-position-picker')

-- Mecha.Click does not work on the Forever client.
local function Click(frame)
    if not EXUI.IsForever() then
        return Mecha.Click(frame)
    end
    for _, script in ipairs({ 'OnMouseDown', 'OnMouseUp' }) do
        local handler = frame:GetScript(script)
        if handler then
            handler(frame, 'LeftButton')
        end
    end
    frame:Click()
end

local function Point(label, name, store, extra)
    local field = {
        type = 'anchor-point', label = label, name = name, width = 25,
        currentValue = function() return store[name] end,
        onChange = function(value) store[name] = value end,
    }
    for key, value in pairs(extra or {}) do field[key] = value end
    return field
end

local function Offset(label, name, store)
    return {
        type = 'range', label = label, name = name, width = 25, min = -50, max = 50, step = 1,
        currentValue = function() return store[name] end,
        onChange = function(value) store[name] = value end,
    }
end

local function Fields(store, extra)
    return {
        Point('Anchor Point', 'point', store, extra),
        Point('Relative Anchor Point', 'relative', store),
        { type = 'spacer', width = 50 },
        Offset('X Offset', 'x', store),
        Offset('Y Offset', 'y', store),
    }
end

local function Widget(store, extra)
    local option = picker:Apply(Fields(store, extra), false)[1]
    local widget = picker:Create()
    widget:SetOptionData(option)
    widget:SetPoint('CENTER')
    widget:SetFrameWidth(600)
    return widget
end

local function Spot(area, point, relativePoint)
    for _, spot in ipairs(area.spots) do
        if spot.point == point and spot.relativePoint == relativePoint then
            return spot
        end
    end
end

local function EachNode(nodes, callback)
    for _, node in ipairs(nodes) do
        callback(node)
        EachNode(node.children or {}, callback)
    end
end

test('position: simple mode swaps the four fields for one, advanced mode explains them', function()
    local simple = picker:Apply(Fields({}), false)
    assertEquals(1, #simple)
    assertEquals('position-picker', simple[1].type)
    assertEquals(100, simple[1].width)

    local original = Fields({})
    original[2].tooltip = { text = 'own' }
    local advanced = picker:Apply(original, true)
    assertEquals(5, #advanced)
    assertNotNil(advanced[1].tooltip.text)
    assertEquals('own', advanced[2].tooltip.text)
    assertNil(original[1].tooltip)
end)

test('position: fields in separate rows and alternatives in one slot are matched', function()
    local store = {}
    local list = Fields(store)
    local rows = { { type = 'row', children = { { type = 'spacer', width = 25 }, list[1], list[2] } },
        { type = 'row', children = { list[4], list[5] } } }
    local out = picker:Apply(rows, false)
    assertEquals(2, #out[1].children)
    assertEquals(75, out[1].children[2].width)
    assertEquals(0, #out[2].children)
    assertEquals(3, #rows[1].children)

    local a, b = Fields({}), Fields({}, { shareSlot = true, screen = {} })
    local mixed = picker:Apply({ a[1], b[1], a[2], b[2], a[4], b[4], a[5], b[5] }, false)
    assertEquals(2, #mixed)
    assertNil(mixed[1].screen)
    assertNotNil(mixed[2].screen)
    assertEquals(b[5], mixed[2].parts.y)
end)

test('position: an unusual position stays until a spot is picked', function()
    local store = { point = 'CENTER', relative = 'TOPRIGHT', x = 7, y = -3 }
    local widget = Widget(store)
    assertTrue(widget.parentArea.marker:IsShown())
    Click(widget.nudges[1])
    assertEquals(-2, store.y)
    assertEquals('CENTER', store.point)
    assertEquals('TOPRIGHT', store.relative)

    Click(Spot(widget.parentArea, 'BOTTOM', 'TOP'))
    assertEquals('BOTTOM', store.point)
    assertEquals('TOP', store.relative)
    assertEquals(0, store.x)
    assertEquals(0, store.y)
    assertFalse(widget.parentArea.marker:IsShown())
    widget:Destroy()
end)

test('position: arrows stay in the range of the offsets and repeat while held', function()
    local store = { point = 'LEFT', relative = 'LEFT', x = 49, y = 0 }
    local widget = Widget(store)
    local right, down = widget.nudges[4], widget.nudges[2]
    Click(right)
    Click(right)
    assertEquals(50, store.x)
    down:GetScript('OnMouseDown')(down, 'LeftButton')
    Mecha.AdvanceTime(1)
    down:GetScript('OnMouseUp')(down, 'LeftButton')
    local moved = store.y
    assertTrue(moved < -5)
    Mecha.AdvanceTime(1)
    assertEquals(moved, store.y)
    Click(widget.resetButton)
    assertEquals(0, store.x)
    assertEquals('LEFT', store.point)
    widget:Destroy()
end)

test('position: a spot on the screen keeps its distance from the edges', function()
    local store = { point = 'CENTER', relative = 'CENTER', x = 30, y = 0 }
    local widget = Widget(store, { screen = { frame = function() end, margin = { RIGHT = 20 } } })
    Click(Spot(widget.screenArea, 'BOTTOMRIGHT', 'BOTTOMRIGHT'))
    assertEquals('BOTTOMRIGHT', store.relative)
    assertEquals(-20, store.x)
    assertEquals(10, store.y)
    widget:Destroy()
end)

test('position: an offset outside of the slider range does not jump', function()
    local store = { point = 'LEFT', relative = 'LEFT', x = 400, y = -300 }
    local widget = Widget(store)
    Click(widget.nudges[4])
    assertEquals(400, store.x)
    Click(widget.nudges[3])
    assertEquals(399, store.x)
    Click(widget.nudges[1])
    assertEquals(-299, store.y)
    widget:Destroy()
end)

test('position: a spot stays marked after pixel snapping', function()
    local store = { point = 'TOPLEFT', relative = 'TOPLEFT', x = 10.00002, y = -9.7 }
    local widget = Widget(store, { screen = { frame = function() end } })
    assertTrue(Spot(widget.screenArea, 'TOPLEFT', 'TOPLEFT').active)
    assertFalse(widget.screenArea.marker:IsShown())
    Click(widget.nudges[4])
    assertFalse(Spot(widget.screenArea, 'TOPLEFT', 'TOPLEFT').active)
    widget:Destroy()
end)

test('position: move on screen is off for things that Edit Mode does not show', function()
    main:Show()
    local on, frame = false, CreateFrame('Frame', nil, UIParent)
    frame:SetSize(50, 50)
    frame:SetPoint('CENTER')
    local shown
    local widget = Widget({}, { screen = { frame = function() return shown end } })
    local button = widget.moveButton
    local function Check(disabled)
        button:GetScript('OnEnter')(button)
        assertEquals(disabled, button.disabled)
        if disabled then
            assertTrue(button.Tooltip:IsShown())
        end
        button:GetScript('OnLeave')(button)
        Click(button)
        assertEquals(not disabled, editor:IsEditorEnabled())
    end

    Check(true)
    shown = frame
    Check(true)
    editor:RegisterFrameForEditor(frame, 'Test', nil, nil, nil, { isEnabled = function() return on end })
    Check(true)

    on = true
    button:GetScript('OnEnter')(button)
    on = false
    Click(button)
    assertFalse(editor:IsEditorEnabled())
    assertTrue(button.disabled)

    on = true
    Check(false)
    assertEquals(frame, editor:GetActiveFrame())
    editor:DisableEditor(true)
    editor:UnregisterFrameForEditor(frame)
    widget:Destroy()
end)

test('position: an aura display that is off has no move button to press', function()
    local auraDisplays = EXUI:GetModule('aura-displays')
    local id = auraDisplays:CreateNewDisplay()
    auraDisplays:UpdateDisplayValue(id, 'enable', false)
    auraDisplays:RefreshDisplay(id)
    local screen
    EachNode(picker:Apply(EXUI:GetModule('aura-displays-container-options'):GetOptions(id), false), function(node)
        screen = screen or node.screen
    end)
    assertFalse(picker:MoveOnScreen(screen.frame()))
    assertFalse(editor:IsEditorEnabled())
end)

-- Everything that stands freely on the screen has to say so, everything else must not.
local FREE = {
    ['Action Bars/anchorPointPosition'] = true,
    ['Aura Displays/anchorPointPosition'] = true,
    ['Chat/anchorPointPosition'] = true,
    ['Cooldown Manager/position.anchorPointPosition'] = true,
    ['Custom Windows/lootRollsAnchorPosition'] = true,
    ['Damage Meters/anchorPointPosition'] = true,
    ['Data Brokers/anchorPosition'] = true,
    ['M+ Timer/anchorPointPosition'] = true,
    ['Minimap/anchorPointPosition'] = true,
    ['Notifications/anchorPosition'] = true,
    ['Objective Tracker/anchorPointPosition'] = true,
    ['Raid Tools/encounterTimerAnchorPosition'] = true,
    ['Resource Displays/anchorPointPosition'] = true,
    ['Unit Frames/castbarAnchorPointUIParentPosition'] = true,
    ['Unit Frames/positionAnchorPointPosition'] = true,
    ['XP Bar/anchorPointPosition'] = true,
}

local function CheckPage(name, options, seen)
    EachNode(fields:NormalizeOptions(options or {}), function(node)
        if node.type == 'anchor-point' then
            assertEquals('Layout Anchor', node.label)
        elseif node.type == 'position-picker' then
            local key = name .. '/' .. node.name
            assertEquals(FREE[key] and key or nil, node.screen and key or nil)
            seen[key] = true
            local frame = node.screen and (not node.depends or node.depends()) and node.screen.frame()
            -- The minimap registers after the reload that turning it on asks for.
            if frame and frame ~= Minimap then
                assertTrue(editor:IsFrameRegistered(frame))
            end
        end
    end)
end

local function CheckModule(name, module, seen)
    if controller:IsModuleOff(module) and module.GetModuleToggle then
        module:GetModuleToggle().onChange(true)
    end
    Mecha.AdvanceTime(0.1)
    for _, tab in ipairs(module.useTabs and module:GetTabs() or { {} }) do
        fields.currTabID = tab.ID
        local items = module.useSplitView and module:GetSplitViewItems() or {}
        for _, item in ipairs(#items > 0 and items or { {} }) do
            local sections = module.useInnerTabs and item.ID and module:GetSectionTabs(item.ID) or {}
            for _, section in ipairs(#sections > 0 and sections or { {} }) do
                CheckPage(name, module:GetOptions(section.ID or tab.ID, item.ID), seen)
            end
        end
    end
end

test('position: every page tells free frames from attached ones and shows no anchor points', function()
    data:SetOptionsMode('simple')
    main:Show()
    EXUI:GetModule('aura-displays'):CreateNewDisplay()
    EXUI:GetModule('resource-displays-core'):CreateNewDisplay()
    EXUI:GetModule('data-brokers').Displays:CreateNew()
    local cdmData = EXUI:GetModule('cdm-data')
    cdmData:Create('group')
    cdmData:Create('item')
    EXUI:GetModule('cdm'):Refresh()

    local seen = {}
    for name, entry in pairs(controller:GetAllModules()) do
        CheckModule(name, entry.module, seen)
    end
    for key in pairs(FREE) do
        if controller:GetAllModules()[key:match('^(.-)/')] then
            assertEquals(key, seen[key] and key)
        end
    end
end)

test('position: aura and text editors show the picture', function()
    data:SetOptionsMode('simple')
    for _, prefix in ipairs({ 'uf', 'np' }) do
        local displayID = EXUI:GetModule(prefix .. '-auras'):CreateNewDisplay('player')
        local seen = {}
        CheckPage('Editor', EXUI:GetModule(prefix .. '-aura-editor-container-options'):GetOptions(displayID), seen)
        CheckPage('Editor', EXUI:GetModule(prefix .. '-aura-editor-visual-options'):GetOptions(displayID), seen)
        assertTrue(seen['Editor/anchorPointPosition'])
        assertTrue(seen['Editor/durationAnchorPointPosition'])
    end

    local texts = EXUI:GetModule('np-custom-texts-editor')
    texts:Show(EXUI:GetModule('np-custom-texts'):Create())
    local types = {}
    for _, field in ipairs(texts.fields) do
        types[field.optionData.type] = true
    end
    assertTrue(types['position-picker'])
    assertNil(types['anchor-point'])
end)

test('position: move on screen opens edit mode with the frame selected and comes back', function()
    data:SetOptionsMode('simple')
    main:Show()
    controller:SetSelectedModule('XP Bar')
    local module = controller:GetSelectedModule().module
    if controller:IsModuleOff(module) then
        module:GetModuleToggle().onChange(true)
    end
    fields:RefreshOptions()
    Mecha.AdvanceTime(0.5)
    local widget
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.type == 'position-picker' then
            widget = field
        end
    end
    Click(widget.moveButton)
    Mecha.AdvanceTime(0.5)
    assertTrue(editor:IsEditorEnabled())
    assertEquals(module.frame, editor:GetActiveFrame())
    assertFalse(main.window:IsShown())
    main:ToggleEditMode()
    Mecha.AdvanceTime(0.5)
    assertTrue(main.window:IsShown())
end)

test('position: move on screen comes back also after a visit from edit mode', function()
    data:SetOptionsMode('simple')
    main:Show()
    controller:SetSelectedModule('XP Bar')
    fields:RefreshOptions()
    Mecha.AdvanceTime(0.5)
    local module = controller:GetSelectedModule().module
    editor.resumeKey = editor:GetEntryKey(editor:GetEntry(module.frame))
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.type == 'position-picker' then
            Click(field.moveButton)
            break
        end
    end
    Mecha.AdvanceTime(0.5)
    assertTrue(editor:IsEditorEnabled())
    main:ToggleEditMode()
    Mecha.AdvanceTime(0.5)
    assertTrue(main.window:IsShown())
end)

test('position: sliders move further than the arrows and follow them', function()
    local store = { point = 'LEFT', relative = 'LEFT', x = 5, y = 0 }
    local widget = Widget(store)
    local x, y = widget.sliders.x, widget.sliders.y
    assertEquals(5, x.value)
    x:SetValue('value', 42)
    y:SetValue('value', -30)
    assertEquals(42, store.x)
    assertEquals(-30, store.y)
    assertEquals('LEFT', store.point)
    Click(widget.nudges[4])
    assertEquals(43, x.value)
    x.isDragging = true
    widget:Hide()
    widget:Show()
    assertFalse(x.isDragging)
    Click(widget.resetButton)
    assertEquals(0, x.value)
    assertEquals(0, y.value)
    widget:Destroy()
end)
