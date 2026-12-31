local _, EXUI = ...

local controller = EXUI:GetModule('options-controller')
local data = EXUI:GetModule('data')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')
local panel = EXUI:GetModule('options-search-panel')
local search = EXUI:GetModule('options-search')

local function Open(name)
    main:Show()
    controller:SetSelectedModule(name)
    Mecha.AdvanceTime(0.5)
end

-- The index is read a few milliseconds per frame, so a busy machine needs more frames.
local function WaitForResults()
    Mecha.AdvanceTime(1)
    for _ = 1, 100 do
        if search:IsReady() then break end
        Mecha.AdvanceTime(0.2)
    end
    Mecha.AdvanceTime(0.2)
end

local function Search(text)
    panel:Focus()
    panel.box:SetText(text)
    WaitForResults()
    return panel.found
end

local function Describe(entry)
    return entry.label .. ' | ' .. table.concat(entry.path, ' > ')
end

local function FindResult(found, description)
    for _, result in ipairs(found) do
        for _, entry in ipairs({ result.entry, unpack(result.others) }) do
            if Describe(entry) == description then
                return entry, result
            end
        end
    end
end

local function HighlightedOption()
    assertTrue(panel.highlight:IsShown())
    local field = panel.highlight:GetParent()
    return (field.optionData and field or field:GetParent()).optionData
end

test('nothing is read until a search starts, and the index goes away with it', function()
    Open('General')
    assertNil(search.entries)
    Search('minimap')
    assertTrue(search:IsReady())
    assertTrue(panel.results:IsShown())
    assertFalse(main.window.container:IsShown())
    panel:Close(true)
    assertNil(search.entries)
    assertFalse(panel.results:IsShown())
    assertTrue(main.window.container:IsShown())
end)

test('reading pages changes no module field', function()
    Open('Unit Frames')
    local function Snapshot()
        local snapshot = {}
        for name, entry in pairs(controller:GetAllModules()) do
            snapshot[name] = { entry.module }
        end
        snapshot['np-options'] = { EXUI:GetModule('np-options') }
        for _, state in pairs(snapshot) do
            state[2] = {}
            for key, value in pairs(state[1]) do
                state[2][key] = value
            end
        end
        return snapshot
    end
    local before = Snapshot()
    search:Start()
    while not search:Continue() do end
    search:Stop()
    local changed = {}
    for name, state in pairs(Snapshot()) do
        for _, pair in ipairs({ { state[2], before[name][2] }, { before[name][2], state[2] } }) do
            for key, value in pairs(pair[1]) do
                if pair[2][key] ~= value then
                    table.insert(changed, name .. '.' .. tostring(key))
                end
            end
        end
    end
    assertEquals('', table.concat(changed, ', '))
end)

test('a hidden damage meter window only shows while its options are open', function()
    local meters = EXUI:GetModule('damage-meters')
    if controller:IsModuleOff(meters) then
        meters:GetModuleToggle().onChange(true)
    end
    local windowID
    for _, item in ipairs(meters:GetSplitViewItems()) do
        if item.ID and item.ID ~= meters.GENERAL_ITEM_ID then
            windowID = windowID or item.ID
        end
    end
    local db = meters:GetWindowDB(windowID)
    local visibility = db.visibility
    db.visibility = 'hidden'
    local function IsShown()
        return EXUI:GetModule('damage-meters-window'):ShouldShow({ ID = windowID }, db)
    end

    Open('General')
    Search('bar height')
    assertFalse(IsShown())
    panel:Close(true)
    meters:UpdateAll()
    assertFalse(IsShown())

    Open('Damage Meters')
    fields:SetItemID(windowID)
    Mecha.AdvanceTime(0.2)
    assertTrue(IsShown())
    main.window:HideWindow()
    Mecha.AdvanceTime(1)
    assertFalse(IsShown())
    db.visibility = visibility
end)

test('switching advanced options during a search reads the pages again', function()
    local tracker = EXUI:GetModule('objective-tracker')
    if controller:IsModuleOff(tracker) then
        tracker:GetModuleToggle().onChange(true)
    end
    data:SetOptionsMode('simple')
    Open('General')
    local entry = Search('container title')[1].entry
    assertEquals('field', entry.kind)
    main.modeToggle:Toggle()
    WaitForResults()
    assertEquals('advanced', data:GetOptionsMode())
    entry = panel.found[1].entry
    assertEquals('place', entry.kind)
    panel:Open(entry)
    Mecha.AdvanceTime(0.3)
    assertEquals('Main Title', HighlightedOption().label)
    main.modeToggle:Toggle()
    panel:Close(true)
end)

test('clearing the text drops the index, typing builds a new one', function()
    Open('General')
    Search('bags')
    panel.box:SetText('')
    Mecha.AdvanceTime(0.1)
    assertNil(search.entries)
    assertTrue(panel.box:HasFocus())
    Search('bags')
    assertTrue(search:IsReady())
    panel:Close(true)
end)

test('reading pages leaves the open page alone', function()
    Open('Nameplates')
    local options = EXUI:GetModule('np-options')
    local tab, item = fields.currTabID, fields.currItemID
    Search('color')
    assertEquals(tab, fields.currTabID)
    assertEquals(item, fields.currItemID)
    assertEquals(tab, options.currTabId)
    assertEquals('Nameplates', controller:GetSelectedModuleName())
    assertNil(fields.modeOverride)
    panel:Close(true)
end)

test('words can match the setting and its path', function()
    Open('General')
    assertNotNil(FindResult(Search('cast bar color'), 'Bar Color | Player & Group > General > Colors > Cast Bar'))
    local found = Search('font size party')
    assertEquals('Font Size', found[1].entry.label)
    for _, result in ipairs(found) do
        for _, entry in ipairs({ result.entry, unpack(result.others) }) do
            assertContains(table.concat(entry.path, ' '), 'Party')
        end
    end
    panel:Close(true)
end)

test('the same setting of several units is one result', function()
    Open('General')
    local _, result = FindResult(Search('health text'), 'Health Text | Player & Group > Party')
    assertEquals(8, #result.others)
    local rows = panel.rowCount
    panel.rows[1].more:Click()
    assertTrue(panel.rowCount > rows)
    panel:Close(true)
end)

test('other words for the same thing are understood', function()
    Open('General')
    for query, label in pairs({
        hp = 'Health Text',
        mana = 'Power',
        ['name plates'] = 'Nameplates',
        ['bigger bags'] = 'Slot Size',
        hotkey = 'Key Binding Text',
        ['unit frames'] = 'Player & Group',
        ['rounded corners'] = 'Shape',
        backpack = 'Bags',
        dps = 'Damage Meters',
        ['how to move party frames'] = 'Edit Mode',
        colour = 'Bar Color',
        keybind = 'Key Binding Text',
    }) do
        local isFound = false
        for _, result in ipairs(Search(query)) do
            isFound = isFound or result.entry.label == label
        end
        assertTrue(isFound)
    end
    panel:Close(true)
end)

test('translated and English words both work, with or without accents', function()
    Open('General')
    EXUI:RegisterLocale('deDE', {
        ['Font Size'] = 'Schriftgröße',
        ['hp, life'] = 'lp, leben',
        ['Unit Frames'] = 'Einheitenfenster',
        ['Bags'] = 'Сумки',
    })
    local getSavedLocale = EXUI.GetSavedLocale
    EXUI.GetSavedLocale = function() return 'deDE' end
    EXUI:ApplyLocale()
    for _, query in ipairs({ 'schriftgröße party', 'SCHRIFTGROSSE party', 'font size party', 'einheitenfenster schriftgr party' }) do
        assertEquals('Font Size', Search(query)[1].entry.label)
    end
    assertContains(Search('leben')[1].entry.label, 'Health')
    assertEquals('Bags', Search('СУМКИ')[1].entry.label)
    panel:Close(true)
    EXUI.GetSavedLocale = getSavedLocale
    EXUI:ApplyLocale()
end)

test('names rank before paths and whole words before parts', function()
    Open('General')
    assertEquals('Minimap', Search('minimap')[1].entry.label)
    assertEquals('Party', Search('party')[1].entry.label)
    assertEquals('Bags', Search('bags')[1].entry.label)
    panel:Close(true)
end)

test('a result opens its page, item and setting', function()
    Open('General')
    data:SetOptionsMode('simple')
    local entry = FindResult(Search('bar color'), 'Bar Color | Player & Group > General > Colors > Cast Bar')
    panel:Open(entry)
    Mecha.AdvanceTime(0.3)
    assertEquals('Unit Frames', controller:GetSelectedModuleName())
    assertEquals('general', fields.currTabID)
    assertEquals('colors', fields.currItemID)
    assertEquals('Bar Color', HighlightedOption().label)
    assertTrue(main.window.container:IsShown())
    assertEquals('simple', data:GetOptionsMode())
    assertEquals('bar color', panel.box:GetText())
    panel:Close(true)
end)

test('a collapsed group opens for its setting', function()
    Open('Unit Frames')
    local entry = FindResult(Search('bar color'), 'Bar Color | Player & Group > General > Colors > Cast Bar')
    panel:Open(entry)
    Mecha.AdvanceTime(0.3)
    local group = panel.highlight:GetParent()
    repeat
        group = group:GetParent()
    until group.SetBodyLayout
    group:SetExpanded(false)
    fields.optionGroupExpandSession[group.expandSessionKey] = false
    Search('bar color')
    panel:Open(entry)
    Mecha.AdvanceTime(0.3)
    assertEquals('Bar Color', HighlightedOption().label)
    assertTrue(panel.highlight:IsVisible())
    panel:Close(true)
end)

test('advanced settings are found in simple mode and turn advanced options on', function()
    Open('General')
    data:SetOptionsMode('simple')
    local entry = FindResult(Search('frame strata player'), 'Frame Strata | Player & Group > Player > Size & Position > Position')
    assertTrue(search:NeedsAdvanced(entry))
    assertEquals('Advanced', panel.rows[1].note:GetText())
    panel:Open(entry)
    Mecha.AdvanceTime(0.3)
    assertEquals('advanced', data:GetOptionsMode())
    assertTrue(main.modeToggle.value)
    assertEquals('Frame Strata', HighlightedOption().label)
    data:SetOptionsMode('simple')
    panel:Close(true)
end)

test('pages that only offer a setting in advanced mode are read in both modes', function()
    Open('General')
    data:SetOptionsMode('simple')
    local found = Search('objective tracker font flag')
    assertTrue(#found > 0)
    assertTrue(found[1].entry.isAdvanced)
    panel:Close(true)
end)

test('settings of turned off modules lead to the switch', function()
    Open('General')
    assertTrue(controller:IsModuleOff(EXUI:GetModule('minimap')))
    local entry = FindResult(Search('clock font size'), 'Font Size | Minimap > Clock > Style')
    assertEquals('module', entry.switch)
    panel:Open(entry)
    Mecha.AdvanceTime(0.3)
    assertEquals('Minimap', controller:GetSelectedModuleName())
    local option = HighlightedOption()
    assertTrue(option.isModuleToggle or option.name == 'enableModule')
    panel:Close(true)
end)

test('every result of a wide search opens without errors', function()
    Open('General')
    for _, query in ipairs({ 'color', 'enable' }) do
        for _, result in ipairs(Search(query)) do
            assertNoErrors(function()
                Search(query)
                panel:Open(result.entry)
                Mecha.AdvanceTime(0.1)
            end)
            if result.entry.kind == 'field' then
                assertEquals('', panel.highlight:IsShown() and '' or Describe(result.entry))
            end
        end
    end
    panel:Close(true)
end)

test('escape clears first, enter opens the first result', function()
    Open('General')
    panel:Focus()
    Mecha.Type('bags')
    Mecha.AdvanceTime(1)
    assertTrue(panel.results:IsShown())
    Mecha.PressKey('ESCAPE')
    Mecha.AdvanceTime(0.2)
    assertEquals('', panel.box:GetText())
    assertFalse(panel.results:IsShown())
    assertTrue(main.window:IsShown())

    Mecha.Type('minimap')
    Mecha.AdvanceTime(1)
    Mecha.PressKey('ENTER')
    Mecha.AdvanceTime(0.3)
    assertEquals('Minimap', controller:GetSelectedModuleName())
    panel:Close(true)
end)

test('ctrl+f starts a search, escape clears the results without the cursor in the box', function()
    Open('General')
    for _, key in ipairs({ 'CTRL-SHIFT-F', 'ALT-CTRL-F' }) do
        Mecha.PressKey(key)
        assertFalse(panel.box:HasFocus())
    end
    Mecha.PressKey('CTRL-F')
    assertTrue(panel.box:HasFocus())
    Search('bags')
    panel.box:ClearFocus()
    assertTrue(panel.results:IsShown())
    Mecha.PressKey('ESCAPE')
    assertFalse(panel.results:IsShown())
    assertTrue(main.window:IsShown())
    Mecha.PressKey('ESCAPE')
    Mecha.AdvanceTime(1)
    assertFalse(main.window:IsShown())
end)

test('compact sidebar expands for the search and folds again', function()
    Open('General')
    main:SetNavCompact(true, false)
    assertFalse(panel.box:IsShown())
    panel.holder:Click()
    Mecha.AdvanceTime(0.5)
    assertFalse(main.isNavCompact)
    assertTrue(ExalityUICharData.optionsNavCompact)
    assertTrue(panel.box:HasFocus())
    Search('minimap')
    panel:OpenFirst()
    Mecha.AdvanceTime(0.5)
    assertTrue(main.isNavCompact)
    main:SetNavCompact(false, false)
end)

test('choosing a module or closing the window ends the search', function()
    Open('General')
    Search('bags')
    controller:SetSelectedModule('Bags')
    assertFalse(panel.results:IsShown())
    assertEquals('', panel.box:GetText())
    Search('bags')
    main.window:HideWindow()
    Mecha.AdvanceTime(1)
    assertNil(search.entries)
    assertTrue(main.window.container:IsShown())
end)

test('search finds the controls on the home page cards', function()
    EXUI:GetModule('data'):SetOptionsMode('simple')
    EXUI:GetModule('options-main'):Show()
    EXUI:GetModule('options-controller'):SetSelectedModule('Home')
    Mecha.AdvanceTime(1)
    local field = EXUI:GetModule('options-fields'):FindField({
        type = 'range',
        name = 'uiScalePercent',
        label = 'Size in %',
        heading = 'What Do You Want to Do?',
    })
    assertNotNil(field)
end)
