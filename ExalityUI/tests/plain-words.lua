local _, EXUI = ...

local L = EXUI.L
local catalog = EXUI:GetModule('options-catalog')
local controller = EXUI:GetModule('options-controller')
local data = EXUI:GetModule('data')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')
local plainWords = EXUI:GetModule('options-plain-words')
local selector = EXUI:GetModule('options-module-selector')
local styles = EXUI:GetModule('styles')

local function Open(name, mode)
    data:SetOptionsMode(mode or 'simple')
    main:Show()
    controller:SetSelectedModule(name)
    Mecha.AdvanceTime(0.5)
end

local function PageOptions()
    return fields:GetPageOptions(controller:GetSelectedModule().module)
end

local function Find(options, name)
    for _, option in ipairs(fields:ExpandOptions(options or {})) do
        if option.name == name then
            return option
        end
        local found = Find(option.children, name)
        if found then
            return found
        end
    end
end

test('the sidebar groups every module under a plain heading', function()
    Open('General')
    local headings, seen = {}, {}
    for _, group in ipairs(catalog:GetGroups(controller:GetAllModules())) do
        table.insert(headings, group.label or '-')
        for _, name in ipairs(group.modules) do
            assertNil(seen[name])
            seen[name] = true
        end
    end
    assertEquals('-, Health Bars, Combat, On Your Screen, Windows & Extras', table.concat(headings, ', '))
    for name in pairs(controller:GetAllModules()) do
        assertTrue(seen[name], name)
        assertNotNil(catalog:GetTooltip(name), name)
    end
end)

test('a module that is not in the catalog still gets a place', function()
    local groups = catalog:GetGroups({ ['General'] = {}, ['Something New'] = {} })
    assertEquals('Something New', groups[#groups].modules[1])
    assertEquals('Something New', catalog:GetLabel('Something New'))
end)

test('renamed modules keep their key and show the former name', function()
    Open('Unit Frames')
    assertEquals('Unit Frames', controller:GetSelectedModule().module:GetName())
    assertEquals('Player & Group', controller:GetDisplayName('Unit Frames'))
    local _, former = catalog:GetTooltip('Unit Frames')
    assertEquals('Also known as: Unit Frames', former)
    local _, none = catalog:GetTooltip('Minimap')
    assertNil(none)
    for _, entry in ipairs(selector.navEntries) do
        if entry.kind == 'item' and entry.module.name == 'Data Brokers' then
            assertEquals('Info Texts', entry.frame.main.text:GetText())
        end
    end
end)

test('fine tuning by name is hidden in Simple mode only', function()
    for _, name in ipairs({ 'castbarSparkColor', 'tappedColor', 'tappedColorGradient', 'showEnemyTotems', 'minScale' }) do
        assertTrue(plainWords:IsAdvancedName(name), name)
    end
    for _, name in ipairs({ 'showEnemies', 'questColor', 'questColorGradient', 'selectedScale' }) do
        assertFalse(plainWords:IsAdvancedName(name), name)
    end
    assertFalse(fields:IsAdvancedField({ type = 'toggle', name = 'minScale', advanced = false }))
end)

test('words are explained where a setting has no tooltip of its own', function()
    assertEquals('Shields that soak up damage before health is lost.', plainWords:GetTooltip('Shields').text)
    assertNil(plainWords:GetTooltip('Enable'))
end)

test('buff filters have plain names in Simple mode and tokens in Advanced', function()
    local auras = EXUI:GetModule('aura-displays')
    local conditions = EXUI:GetModule('aura-displays-conditions-options')
    local id = auras:CreateNewDisplay() or auras.currDisplayID
    local function Token(token)
        return Find(conditions:GetFilterFields(id, 1), 'filter_' .. token)
    end
    data:SetOptionsMode('simple')
    assertEquals('Buffs', Token('HELPFUL').label)
    assertTrue(fields:IsAdvancedField(Token('MAW')))
    assertFalse(fields:IsAdvancedField(Token('HELPFUL')))
    data:SetOptionsMode('advanced')
    assertEquals('HELPFUL', Token('HELPFUL').label)
end)

test('Styles is one gallery in Simple mode', function()
    Open('Styles')
    local options = EXUI:GetModule('styles-options')
    local pages = 0
    for _, item in ipairs(options:GetSplitViewItems()) do
        pages = pages + (item.type == 'category' and 0 or 1)
    end
    assertEquals(3, pages)

    Find(PageOptions(), 'style-gallery').onChange('cut-6')
    Find(PageOptions(), 'style-everywhere').onClick()
    for _, target in ipairs(styles:GetTargets()) do
        local style, isEmpty = target.get()
        assertTrue(isEmpty or style == 'cut-6', target.id)
    end
    assertEquals('cut-6', styles:GetDefaultForNew())

    local target = styles:GetTargets()[1]
    local switch = Find(PageOptions(), 'target-' .. target.id)
    assertTrue(switch.currentValue())
    switch.onChange(false)
    assertEquals(styles.NONE, target.get())

    Find(PageOptions(), 'style-gallery').onChange(styles.NONE)
    assertNil(Find(PageOptions(), 'target-' .. target.id))
    Find(PageOptions(), 'style-everywhere').onClick()
    assertEquals(styles.NONE, styles:GetShared() or styles.NONE)

    Open('Styles', 'advanced')
    assertTrue(#options:GetSplitViewItems() > 3)
end)
