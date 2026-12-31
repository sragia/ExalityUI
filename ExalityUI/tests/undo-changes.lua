local _, EXUI = ...

local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local history = EXUI:GetModule('options-history')
local main = EXUI:GetModule('options-main')
local data = EXUI:GetModule('data')
local ufCore = EXUI:GetModule('uf-core')
local xpBar = EXUI:GetModule('xp-bar')

local function Open(name, tabID, itemID)
    data:SetOptionsMode('advanced')
    main:Show()
    local module = controller:GetAllModules()[name].module
    if controller:IsModuleOff(module) then
        module:GetModuleToggle().onChange(true)
    end
    fields:OpenPage(name, tabID, itemID)
    Mecha.AdvanceTime(2)
    history:Clear()
end

local function Field(name)
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.name == name then
            return field
        end
    end
end

-- Mecha.Click does not work for the Forever client
local function Click(button)
    button:GetScript('OnClick')(button, 'LeftButton')
end

local function PlayerWidth()
    return ufCore:GetValueForUnit('player', 'sizeWidth')
end

local function OpenPlayer()
    Open('Unit Frames', 'player', 'sizeposition')
end

test('undo and redo a slider', function()
    OpenPlayer()
    local before = PlayerWidth()
    assertFalse(main.undoButton:IsEnabled())
    Field('sizeWidth'):SetValue('value', before + 40)
    assertEquals(before + 40, PlayerWidth())
    assertTrue(main.undoButton:IsEnabled())
    assertContains(history:GetUndoText(), 'Player & Group > Player')
    assertContains(history:GetUndoText(), string.format('%d > %d', before + 40, before))

    Click(main.undoButton)
    assertEquals(before, PlayerWidth())
    assertEquals(before, Field('sizeWidth').value)
    assertFalse(main.undoButton:IsEnabled())

    Click(main.redoButton)
    assertEquals(before + 40, PlayerWidth())
    history:Undo()
end)

test('quick clicks on one slider are one step, a pause starts a new one', function()
    OpenPlayer()
    local before = PlayerWidth()
    for i = 1, 3 do
        Field('sizeWidth'):SetValue('value', before + i)
    end
    assertEquals(1, #history.steps)
    Mecha.AdvanceTime(2)
    Field('sizeWidth'):SetValue('value', before + 10)
    assertEquals(2, #history.steps)
    history:Undo()
    assertEquals(before + 3, PlayerWidth())
    history:Undo()
    assertEquals(before, PlayerWidth())
end)

test('undo opens the page of the setting', function()
    OpenPlayer()
    local before = PlayerWidth()
    Field('sizeWidth'):SetValue('value', before + 40)
    fields:OpenPage('Minimap', 'clock')
    Mecha.AdvanceTime(0.5)
    Click(main.undoButton)
    assertEquals('Unit Frames', controller:GetSelectedModuleName())
    assertEquals('player', fields.currTabID)
    assertEquals(before, PlayerWidth())
end)

test('one visit of the color picker is one step and cancel is none', function()
    Open('XP Bar')
    local color
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.type == 'color-picker' then
            color = field
            break
        end
    end
    local before = CopyTable(color.optionData.currentValue())
    color:OpenPicker()
    color:SetPendingColor({ r = 0.1, g = 0.2, b = 0.3, a = 1 })
    Mecha.AdvanceTime(3)
    color:SetPendingColor({ r = 0.4, g = 0.2, b = 0.3, a = 1 })
    color:ConfirmSelection()
    assertEquals(1, #history.steps)
    history:Undo()
    assertEquals(before.r, history.steps[1].changes[1].node.currentValue().r)
    history:Clear()

    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.type == 'color-picker' then
            color = field
            break
        end
    end
    color:OpenPicker()
    color:SetPendingColor({ r = 0.9, g = 0.2, b = 0.3, a = 1 })
    Mecha.AdvanceTime(3)
    color:ClosePicker()
    assertEquals(0, #history.steps)
end)

test('a setting changed elsewhere in the meantime is left alone', function()
    OpenPlayer()
    local before = PlayerWidth()
    Field('sizeWidth'):SetValue('value', before + 40)
    ufCore:UpdateValueForUnit('player', 'sizeWidth', before + 77)
    history:Undo()
    assertEquals(before + 77, PlayerWidth())
    assertFalse(history:CanUndo())
    ufCore:UpdateValueForUnit('player', 'sizeWidth', before)
end)

test('another profile starts without steps', function()
    OpenPlayer()
    Field('sizeWidth'):SetValue('value', PlayerWidth() + 40)
    assertTrue(history:CanUndo())
    history:Undo()
    history:Redo()
    local name = data:GetCurrentProfile()
    data:CreateProfile('Other', true)
    data:SetCurrentProfile('Other')
    fields:RefreshOptions()
    assertFalse(history:CanUndo())
    data:SetCurrentProfile(name)
    fields:RefreshOptions()
    assertFalse(history:CanUndo())
end)

test('the mark follows the value and puts the setting back', function()
    OpenPlayer()
    ufCore:UpdateValueForUnit('player', 'sizeWidth', data:BuildDefaultProfile().UF.player.sizeWidth)
    fields:RefreshOptions()
    local default = PlayerWidth()
    local mark = Field('sizeWidth').exuiMark
    assertFalse(mark ~= nil and mark:IsShown())
    Field('sizeWidth'):SetValue('value', default + 15)
    assertTrue(Field('sizeWidth').exuiMark:IsShown())
    Click(Field('sizeWidth').exuiMark)
    assertEquals(default, PlayerWidth())
    assertFalse(Field('sizeWidth').exuiMark:IsShown())
    history:Undo()
    assertEquals(default + 15, PlayerWidth())
    history:Redo()
end)

test('reset of a page lists the settings, leaves switches alone and is one step', function()
    OpenPlayer()
    local width, height = PlayerWidth(), ufCore:GetValueForUnit('player', 'sizeHeight')
    ufCore:UpdateValueForUnit('player', 'sizeWidth', width + 11)
    ufCore:UpdateValueForUnit('player', 'sizeHeight', height + 7)
    fields:RefreshOptions()
    history:Clear()
    local enabled = ufCore:GetValueForUnit('player', 'enable')
    assertTrue(main.resetPageButton:IsShown())
    Click(main.resetPageButton)
    assertContains(history.dialog.bodyText, string.format('%d > ', width + 11))
    history.dialog.buttonConfigs[1].onClick()

    local defaults = data:BuildDefaultProfile().UF.player
    assertEquals(defaults.sizeWidth, PlayerWidth())
    assertEquals(defaults.sizeHeight, ufCore:GetValueForUnit('player', 'sizeHeight'))
    assertEquals(enabled, ufCore:GetValueForUnit('player', 'enable'))
    assertEquals(0, #history:GetChangedEntries())
    assertFalse(main.resetPageButton:IsShown())
    assertEquals(1, #history.steps)

    history:Undo()
    assertEquals(width + 11, PlayerWidth())
    assertEquals(height + 7, ufCore:GetValueForUnit('player', 'sizeHeight'))
    ufCore:UpdateValueForUnit('player', 'sizeWidth', width)
    ufCore:UpdateValueForUnit('player', 'sizeHeight', height)
end)

test('reading the defaults leaves the profile as it is', function()
    data:GetData().UF.player.sizeWidth = 321
    local before = CopyTable(data:GetData())
    local defaults = data:BuildDefaultProfile()
    assertNotEquals(321, defaults.UF.player.sizeWidth)
    assertEquals(321, data:GetData().UF.player.sizeWidth)
    assertTrue(tCompare(before, data:GetData(), 12))
end)

-- Changes every setting that is on screen, in every module, and goes back and forth.
test('undo brings every setting back', function()
    local function Other(node, value)
        if node.type == 'toggle' or node.type == 'checkbox' then
            return not value
        elseif node.type == 'range' then
            local step = node.step or 1
            value = tonumber(value) or node.min or 0
            return value + step <= (node.max or 100) and value + step or value - step
        elseif node.type == 'color-picker' then
            return { r = 0.25, g = 0.5, b = 0.75, a = 1 }
        elseif node.type == 'anchor-point' then
            return value == 'TOP' and 'LEFT' or 'TOP'
        end
    end
    local failed, count = {}, 0
    for name, registered in pairs(controller:GetAllModules()) do
        -- Built from scratch or without a page of their own on a new profile
        if name ~= 'Styles' and name ~= 'General' then
            Open(name)
            local names = {}
            for key, entry in pairs(history.page.entries) do
                if history.page.frames[entry] and entry.undoable and not entry.node.isModuleToggle then
                    table.insert(names, key)
                end
            end
            for _, key in ipairs(names) do
                local entry = history.page.entries[key]
                local frame = entry and history.page.frames[entry]
                local value = entry and entry.node.currentValue()
                local other = frame and Other(entry.node, value)
                if other ~= nil and value ~= nil then
                    value = type(value) == 'table' and CopyTable(value) or value
                    history:Clear()
                    frame.optionData.onChange(other)
                    history:Undo()
                    count = count + 1
                    local now = history.page.entries[key].node.currentValue()
                    local same = type(value) == 'table' and tCompare(value, now, 3) or value == now
                        or (type(value) == 'number' and math.abs(value - now) < 0.001)
                    if not same then
                        table.insert(failed, name .. ' ' .. key)
                    end
                end
            end
        end
    end
    assertTrue(count > 50)
    assertEquals('', table.concat(failed, ', '))
end)

local function Entry(name)
    for _, entry in pairs(history.page.entries) do
        if entry.node.name == name then
            return entry
        end
    end
end

-- Runs fn and returns what it printed
local function Printed(fn)
    local lines, original = {}, EXUI.utils.printOut
    EXUI.utils.printOut = function(text)
        table.insert(lines, text)
    end
    fn()
    EXUI.utils.printOut = original
    return table.concat(lines, ' ')
end

test('the default of a nameplate setting does not follow the client setting', function()
    local cvars = EXUI:GetModule('np-cvars')
    local before = data:BuildDefaultProfile().nameplates
    local old = {}
    for key, spec in pairs(cvars.SPEC) do
        old[key] = cvars:Read(key)
        if spec.kind == 'number' and old[key] then
            cvars:ApplyKey(key, old[key] + 1)
        elseif spec.kind == 'bool' and old[key] ~= nil then
            cvars:ApplyKey(key, not old[key])
        end
    end
    local after = data:BuildDefaultProfile().nameplates
    assertNotEquals(old.maxScale, cvars:Read('maxScale'))
    for key, value in pairs(old) do
        cvars:ApplyKey(key, value)
    end
    assertNotNil(before.maxScale)
    for key in pairs(cvars.SPEC) do
        assertEquals(before[key], after[key], key)
    end
end)

test('settings outside the profile have no default', function()
    Open('General')
    for _, name in ipairs({ 'uiScale', 'optionsWindowScale', 'locale' }) do
        assertNotNil(Entry(name))
        assertNil(Entry(name).default)
    end
    assertNotNil(Entry('bottomVignette').default)
end)

test('feature switches have no default', function()
    Open('General')
    for _, entry in pairs(history.page.entries) do
        if entry.node.name:find('^skin') then
            assertNil(entry.default)
        end
    end
    Open('Tweaks/Bugfixes')
    assertNotNil(Entry('repair-notification'))
    assertNil(Entry('repair-notification').default)
end)

test('the type of a resource display is not recorded', function()
    local displayID = EXUI:GetModule('resource-displays-core'):CreateNewDisplay('Mana')
    Open('Resource Displays', nil, displayID)
    assertFalse(Entry('resourceType').undoable)
end)

test('undo for a deleted aura group, and for the display after a group was deleted', function()
    local auraDisplays = EXUI:GetModule('aura-displays')
    local displayID = auraDisplays:CreateNewDisplay()
    local display = auraDisplays:GetDisplay(displayID)
    local groupID = auraDisplays:AddGroup(displayID)

    auraDisplays.currGroupID = groupID
    Open('Aura Displays', 'container', displayID)
    local enabled = Entry('enable').node.currentValue()
    Field('enable').optionData.onChange(not enabled)
    fields:OpenPage('Aura Displays', 'visual', displayID)
    assertEquals(groupID, auraDisplays.currGroupID)
    Field('showStacks').optionData.onChange(not Entry('showStacks').node.currentValue())
    assertEquals(2, #history.steps)

    auraDisplays:RemoveGroup(displayID, groupID)
    fields:RefreshOptions()
    assertContains(Printed(function() history:Undo() end), 'no longer exists')
    assertEquals('', Printed(function() history:Undo() end))
    assertEquals(enabled, Entry('enable').node.currentValue())
    assertEquals(1, #display.groupOrder)
end)

test('a setting that cannot be read does not cost the page its other defaults', function()
    history:Clear()
    local function Node(name, currentValue)
        return { type = 'toggle', name = name, currentValue = currentValue, onChange = function() end }
    end
    local defaults = history:GetPageDefaults({
        GetName = function() return 'General' end,
        GetOptions = function()
            return {
                Node('broken', function() error('no value') end),
                Node('fine', function() return true end),
            }
        end,
    })
    history:Clear()
    assertNil(defaults['|toggle|broken#1/1'])
    assertTrue(defaults['|toggle|fine#1/1'])
end)

test('a picked place on the screen is one step in Simple mode', function()
    OpenPlayer()
    data:SetOptionsMode('simple')
    fields:Refresh()
    Mecha.AdvanceTime(1)
    history:Clear()
    local function Position()
        local db = ufCore:GetDBForUnit('player')
        return table.concat({ db.positionAnchorPoint, db.positionRelativePoint, db.positionXOff, db.positionYOff }, ' ')
    end
    local before = Position()
    local picker
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.type == 'position-picker' then
            picker = field
        end
    end
    picker:PickSpot('TOPLEFT', 'TOPLEFT')
    assert(Position() ~= before)
    assertEquals(1, #history.steps)
    Click(main.undoButton)
    assertEquals(before, Position())
    main.window:HideWindow()
end)

local function PositionPicker()
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.type == 'position-picker' then
            return field
        end
    end
end

test('undo goes back to the mode the change was made in', function()
    OpenPlayer()
    data:SetOptionsMode('simple')
    fields:Refresh()
    Mecha.AdvanceTime(1)
    history:Clear()
    local function X()
        return ufCore:GetValueForUnit('player', 'positionXOff')
    end
    local before = X()
    PositionPicker():Nudge(1, 0)
    assertEquals(before + 1, X())
    main:SetAdvancedMode(true)
    Mecha.AdvanceTime(1)
    Click(main.undoButton)
    assertEquals(before, X())
    assertEquals('simple', data:GetOptionsMode())
    assertFalse(main.modeToggle.value)

    main:SetAdvancedMode(true)
    Mecha.AdvanceTime(1)
    history:Clear()
    Field('positionXOff'):SetValue('value', before + 5)
    assertEquals(before + 5, X())
    main:SetAdvancedMode(false)
    Mecha.AdvanceTime(1)
    Click(main.undoButton)
    assertEquals(before, X())
    assertEquals('advanced', data:GetOptionsMode())
    assertTrue(main.modeToggle.value)
end)

test('both modes know the defaults of their own fields', function()
    OpenPlayer()
    data:SetOptionsMode('simple')
    fields:Refresh()
    Mecha.AdvanceTime(1)
    local function HasDefault(kind)
        for _, entry in pairs(history.page.entries) do
            if entry.node.type == kind and entry.default ~= nil then
                return true
            end
        end
        return false
    end
    assertTrue(HasDefault('position-picker'))
    main:SetAdvancedMode(true)
    Mecha.AdvanceTime(1)
    assertTrue(HasDefault('anchor-point'))
end)

test('the home page records its switches and controls, but not shape and font', function()
    data:SetOptionsMode('simple')
    main:Show()
    controller:SetSelectedModule('Home')
    Mecha.AdvanceTime(1)
    history:Clear()
    local bags = EXUI:GetModule('bags')
    local wasOff = controller:IsModuleOff(bags)
    Field('moduleBags').toggle:Toggle()
    assertEquals(not wasOff, controller:IsModuleOff(bags))
    assertEquals(1, #history.steps)
    Click(main.undoButton)
    assertEquals(wasOff, controller:IsModuleOff(bags))

    history:Clear()
    local function Control(name)
        for _, frame in ipairs(fields.fields) do
            for _, field in ipairs(frame.fields or {}) do
                if field.optionData.name == name then
                    return field
                end
            end
        end
    end
    if not EXUI:GetModule('onboarding-features'):Get('unitFrames').get() then
        EXUI:GetModule('onboarding-features'):Get('unitFrames').set(true)
        fields:RefreshOptions()
    end
    local wasSmooth = ufCore:GetValueForUnit('general', 'useSmoothHealthColor')
    Control('healthColor').optionData.onChange(wasSmooth and 'class' or 'health')
    assertEquals(1, #history.steps)
    Click(main.undoButton)
    assertEquals(wasSmooth or false, ufCore:GetValueForUnit('general', 'useSmoothHealthColor') or false)

    history:Clear()
    Control('shape').optionData.onChange(EXUI:GetModule('styles').NONE)
    assertEquals(0, #history.steps)
end)

test('a spot for the loot rolls and the grow direction it sets are one step', function()
    Open('Custom Windows', nil, 'lootRolls')
    local windows = EXUI:GetModule('custom-windows')
    windows.Data:SetValue('LootRollsEnabled', true)
    windows.Data:SetValue('LootRollsGrowth', 'up')
    data:SetOptionsMode('simple')
    fields:Refresh()
    Mecha.AdvanceTime(1)
    history:Clear()
    PositionPicker():PickSpot('TOP', 'TOP')
    assertEquals('down', windows.Data:GetValue('LootRollsGrowth'))
    assertEquals(1, #history.steps)
    Click(main.undoButton)
    assertEquals('up', windows.Data:GetValue('LootRollsGrowth'))
end)

test('undo closes the search results first', function()
    OpenPlayer()
    local before = PlayerWidth()
    Field('sizeWidth'):SetValue('value', before + 40)
    local panel = EXUI:GetModule('options-search-panel')
    panel.box:SetText('minimap')
    panel.results:Show()
    main.window.container:Hide()
    Click(main.undoButton)
    assertEquals(before, PlayerWidth())
    assertFalse(panel.results:IsShown())
    assertTrue(main.window.container:IsShown())
    main.window:HideWindow()
end)

test('reset, undo and redo of the loot roll position keep the grow direction apart', function()
    Open('Custom Windows', nil, 'lootRolls')
    local windows = EXUI:GetModule('custom-windows')
    local function State()
        return table.concat({ windows.Data:GetValue('LootRollsAnchor'), windows.Data:GetValue('LootRollsYOff'),
            windows.Data:GetValue('LootRollsGrowth') }, ' ')
    end
    windows.Data:SetValue('LootRollsEnabled', true)
    data:SetOptionsMode('simple')
    fields:Refresh()
    Mecha.AdvanceTime(1)
    history:Reset(history:GetChangedEntries())
    history:Clear()
    local before = State()

    windows.Data:SetValue('LootRollsGrowth', 'down')
    fields:RefreshOptions()
    Mecha.AdvanceTime(1)
    assertEquals(1, #history:GetChangedEntries())
    windows.Data:SetValue('LootRollsGrowth', 'up')

    PositionPicker():PickSpot('TOP', 'TOP')
    Mecha.AdvanceTime(1)
    local picked = State()
    assert(picked ~= before)
    history:Reset(history:GetChangedEntries())
    assertEquals(before, State())
    history:Undo()
    assertEquals(picked, State())
    history:Redo()
    assertEquals(before, State())
    history:Undo()
    history:Undo()
    assertEquals(before, State())
    history:Redo()
    assertEquals(picked, State())
end)

test('undo of a setting that is gone keeps the mode', function()
    OpenPlayer()
    local before = PlayerWidth()
    Field('sizeWidth'):SetValue('value', before + 5)
    local step = history.steps[1]
    step.changes[1].key, step.changes[1].node = 'gone', { type = 'range', name = 'gone' }
    main:SetAdvancedMode(false)
    Mecha.AdvanceTime(1)
    history:Undo()
    assertEquals('simple', data:GetOptionsMode())
    assertFalse(main.modeToggle.value)
    ufCore:UpdateValueForUnit('player', 'sizeWidth', before)
end)

test('undo on the home page brings back the exact size and both health color switches', function()
    main:Show()
    controller:SetSelectedModule('Home')
    data:SetDataByKey('uiScale', 768 / 1080)
    ufCore:UpdateValueForUnit('general', 'useSmoothHealthColor', true)
    ufCore:UpdateValueForUnit('general', 'useCustomHealthColor', true)
    fields:RefreshOptions()
    Mecha.AdvanceTime(1)
    history:Clear()
    local function Change(name, value)
        for _, frame in ipairs(fields.fields) do
            for _, field in ipairs(frame.fields or {}) do
                if field.optionData.name == name then
                    field.optionData.onChange(value)
                    return
                end
            end
        end
    end
    Change('uiScalePercent', 80)
    Change('healthColor', 'class')
    assertEquals(2, #history.steps)
    history:Undo()
    assertTrue(ufCore:GetValueForUnit('general', 'useSmoothHealthColor'))
    assertTrue(ufCore:GetValueForUnit('general', 'useCustomHealthColor'))
    history:Undo()
    assertEquals(768 / 1080, data:GetData().uiScale)
    ufCore:UpdateValueForUnit('general', 'useSmoothHealthColor', false)
    ufCore:UpdateValueForUnit('general', 'useCustomHealthColor', false)
    main.window:HideWindow()
end)
