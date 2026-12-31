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
    assertContains(history:GetUndoText(), 'Unit Frames > Player')
    assertContains(history:GetUndoText(), string.format('%d > %d', before + 40, before))

    Mecha.Click(main.undoButton)
    assertEquals(before, PlayerWidth())
    assertEquals(before, Field('sizeWidth').value)
    assertFalse(main.undoButton:IsEnabled())

    Mecha.Click(main.redoButton)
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
    Mecha.Click(main.undoButton)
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
    Mecha.Click(Field('sizeWidth').exuiMark)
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
    Mecha.Click(main.resetPageButton)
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
