local _, EXUI = ...

local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local selector = EXUI:GetModule('options-module-selector')
local main = EXUI:GetModule('options-main')
local home = EXUI:GetModule('options-home')
local info = EXUI:GetModule('options-catalog')
local data = EXUI:GetModule('data')
local features = EXUI:GetModule('onboarding-features')
local ufCore = EXUI:GetModule('uf-core')

local function Open(name)
    main:Show()
    controller:SetSelectedModule(name or 'Home')
    Mecha.AdvanceTime(0.5)
end

local function Shown(name)
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.name == name then
            return field
        end
    end
end

local function Control(cardName, name)
    for _, field in ipairs(Shown(cardName).fields) do
        if field.optionData.name == name then
            return field
        end
    end
end

test('options open on the home page and remember the last page of the session', function()
    main:Show()
    Mecha.AdvanceTime(0.5)
    assertEquals('Home', controller:GetSelectedModuleName())
    assertNotNil(Shown('move'))
    controller:SetSelectedModule('Bags')
    main.window:HideWindowImmediate()
    main:Show()
    assertEquals('Bags', controller:GetSelectedModuleName())
end)

test('every page has a plain description', function()
    for name in pairs(controller:GetAllModules()) do
        assertNotNil(info:GetTooltip(name), name)
    end
end)

test('every module in the sidebar has a tile', function()
    Open()
    for _, entry in ipairs(selector.navEntries) do
        local name = entry.kind == 'item' and entry.module.name
        if name and name ~= 'Home' then
            local tile = Shown('module' .. name)
            assertNotNil(tile, name)
            assertEquals(entry.module.data.GetModuleToggle ~= nil, tile.toggle ~= nil)
        end
    end
end)

test('a tile switches its module and opens its settings', function()
    Open()
    local bags = EXUI:GetModule('bags')
    assertTrue(controller:IsModuleOff(bags))
    Shown('moduleBags').toggle:Toggle()
    assertFalse(controller:IsModuleOff(bags))
    assertTrue(Shown('moduleBags').toggle.value)
    assertEquals(1, Shown('moduleBags').icon:GetAlpha())
    Shown('moduleBags').toggle:Toggle()
    assertTrue(controller:IsModuleOff(bags))
    Shown('moduleBags').button:Click()
    assertEquals('Bags', controller:GetSelectedModuleName())
end)

test('the keybind card turns on action bars first', function()
    Open()
    local actionBars = EXUI:GetModule('action-bars')
    assertTrue(controller:IsModuleOff(actionBars))
    Shown('keybinds'):Click()
    assertFalse(controller:IsModuleOff(actionBars))
    Mecha.AdvanceTime(0.5)
    main.window:HideWindowImmediate()
    Open()
    assertNoErrors(function()
        Shown('keybinds'):Click()
    end)
    assertTrue(QuickKeybindFrame:IsShown())
    QuickKeybindFrame:Hide()
    Mecha.AdvanceTime(0.5)
end)

test('shape and health color apply everywhere at once', function()
    Open()
    local styles = EXUI:GetModule('styles')
    local id = styles:List()[1].id
    Control('look', 'shape').optionData.onChange(id)
    for _, target in ipairs(styles:GetTargets()) do
        local used = target.get()
        assertTrue(used == nil or used == id, target.id)
    end
    assertEquals(id, Control('look', 'shape').value)

    assertNil(Control('look', 'customHealthColor'))
    Control('look', 'healthColor').optionData.onChange('custom')
    assertTrue(ufCore:GetValueForUnit('general', 'useCustomHealthColor'))
    assertNotNil(Control('look', 'customHealthColor'))
    Control('look', 'healthColor').optionData.onChange('health')
    assertTrue(ufCore:GetValueForUnit('general', 'useSmoothHealthColor'))
    assertFalse(ufCore:GetValueForUnit('general', 'useCustomHealthColor'))
    Control('look', 'healthColor').optionData.onChange('class')
    assertFalse(ufCore:GetValueForUnit('general', 'useSmoothHealthColor'))
end)

test('a module that mixes styles inside shows as mixed', function()
    local styles = EXUI:GetModule('styles')
    local cdmData = EXUI:GetModule('cdm-data')
    local meters = EXUI:GetModule('damage-meters')
    local displays = EXUI:GetModule('resource-displays-core')
    local getNodes, getMeters, getDisplays, isDisplay =
        cdmData.GetNodes, meters.GetBaseDB, displays.GetDB, displays.IsDisplayEntry
    local isWindow = meters.IsWindowEntry
    local a, b = styles:List()[1].id, styles:List()[2].id
    local nodes, windows, entries = {}, {}, {}
    cdmData.GetNodes = function() return nodes end
    meters.GetBaseDB = function() return windows end
    meters.IsWindowEntry = function() return true end
    displays.GetDB = function() return entries end
    displays.IsDisplayEntry = function() return true end
    local get = {}
    for _, target in ipairs(styles:GetTargets()) do
        get[target.id] = target.get
    end

    for _, id in ipairs({ 'cdm', 'damage-meters', 'resource-displays' }) do
        assertNil(get[id](), id)
    end
    nodes[1] = { iconAppearance = { style = a }, barAppearance = { style = b } }
    windows[1] = { windowStyle = a, barStyle = b, icon = { style = a } }
    entries[1], entries[2] = { style = a }, { style = b }
    for _, id in ipairs({ 'cdm', 'damage-meters', 'resource-displays' }) do
        assertEquals(styles.MIXED, get[id](), id)
    end
    assertNil(styles:GetShared())
    nodes[1].barAppearance.style = a
    assertEquals(a, get.cdm())

    cdmData.GetNodes, meters.GetBaseDB, meters.IsWindowEntry = getNodes, getMeters, isWindow
    displays.GetDB, displays.IsDisplayEntry = getDisplays, isDisplay
end)

test('module switches do not keep the tooltip of another setting', function()
    data:SetOptionsMode('simple')
    for _ = 1, 2 do
        Open('General')
        Open('Home')
        for _, field in ipairs(fields.fields) do
            if field.toggle then
                local expected = field.optionData.toggle.tooltip
                assertEquals(expected ~= nil, field.toggle.isTooltipEnabled == true, field.optionData.name)
                if expected then
                    assertEquals(expected.text, field.toggle.Tooltip.text:GetText())
                end
            end
            if field.button and field.status then
                assertFalse(field.button.isTooltipEnabled == true, field.optionData.name)
            end
        end
    end
end)

test('the font control keeps texts with another font', function()
    Open()
    local font = Control('look', 'mainFont').value
    ufCore:UpdateValueForUnit('player', 'nameFont', '2002')
    Control('look', 'mainFont').optionData.onChange('Friz Quadrata TT')
    assertEquals('Friz Quadrata TT', data:GetDataByKey('font'))
    assertEquals('2002', ufCore:GetValueForUnit('player', 'nameFont'))
    Control('look', 'mainFont').optionData.onChange(font)
end)

test('the size applies at once and offers a reload', function()
    Open()
    local before = UIParent:GetScale()
    assertNil(Control('size', 'reloadForScale'))
    Control('size', 'uiScalePercent').optionData.onChange(80)
    assertTrue(math.abs(UIParent:GetScale() - 0.8) < 0.001)
    assertNotNil(Control('size', 'reloadForScale'))
    home:SetUIScale(before)
    assertNil(Control('size', 'reloadForScale'))
end)

test('group frames show without a group, until the window closes', function()
    Open()
    Control('group', 'raidPreview').optionData.onClick()
    Mecha.AdvanceTime(0.5)
    assertNotNil(ufCore.forcedHeaders.raid1)
    assertEquals('Hide Raid', Control('group', 'raidPreview').text:GetText())
    main.window:HideWindow()
    Mecha.AdvanceTime(1)
    assertNil(ufCore.forcedHeaders.raid1)
    Open()
    assertEquals('Show Raid', Control('group', 'raidPreview').text:GetText())

    features:SetUnitEnabled('raid', false)
    fields:RefreshOptions()
    assertNil(Control('group', 'raidPreview'))
    Control('group', 'raidEnable').optionData.onClick()
    assertTrue(features:IsUnitEnabled('raid'))

    local header = ufCore.headers.raid
    ufCore.headers.raid = nil
    fields:RefreshOptions()
    assertNil(Control('group', 'raidPreview'))
    assertNotNil(Control('group', 'raidReload'))
    ufCore.headers.raid = header
    fields:RefreshOptions()
    assertNotNil(Control('group', 'raidPreview'))
end)

test('the page description shows in simple mode only', function()
    local before = data:GetOptionsMode()
    data:SetOptionsMode('simple')
    Open('Nameplates')
    assertEquals((info:GetTooltip('Nameplates')), main.window.exuiPageHint:GetText())
    data:SetOptionsMode('advanced')
    main:UpdatePageHint()
    assertEquals('', main.window.exuiPageHint:GetText() or '')
    data:SetOptionsMode(before)
end)

test('sidebar entries explain themselves on hover', function()
    Open()
    local item
    for _, entry in ipairs(selector.navEntries) do
        if entry.kind == 'item' and entry.module.name == 'Data Brokers' then
            item = entry.frame
        end
    end
    Mecha.Hover(item.main)
    Mecha.AdvanceTime(1)
    assertTrue(selector.tooltip:IsShown())
    assertEquals(table.concat({ info:GetTooltip('Data Brokers') }, '\n'), selector.tooltip.text:GetText())
    Mecha.Unhover()
    Mecha.AdvanceTime(1)
    assertFalse(selector.tooltip:IsShown())
end)
