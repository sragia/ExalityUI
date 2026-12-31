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
    assertEquals('Class Resources', controller:GetDisplayName('Resource Displays'))
    local _, former = catalog:GetTooltip('Resource Displays')
    assertEquals('Also known as: Resource Displays', former)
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
    for _, name in ipairs({ 'showEnemies', 'questColor', 'questColorGradient', 'selectedScale', 'reactionGradientEnd' }) do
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
        local style = target.get()
        assertTrue(style == nil or style == 'cut-6', target.id)
    end
    assertEquals('cut-6', styles:GetDefaultForNew())
    assertEquals('cut-6', styles:GetShared())
    for _, item in ipairs(options:GetSplitViewItems()) do
        if item.ID == 'shapes' then
            assertNotNil(item.iconDecorator)
        end
    end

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

local AURA_MODULES = { 'aura-displays', 'uf-auras', 'np-auras' }

local function StyleTarget(id)
    for _, target in ipairs(styles:GetTargets()) do
        if target.id == id then
            return target
        end
    end
end

test('a shape can be used for the icons of every aura group', function()
    EXUI:GetModule('aura-displays'):CreateNewDisplay()
    for _, id in ipairs(AURA_MODULES) do
        local module, target = EXUI:GetModule(id), StyleTarget(id)
        local refreshed = 0
        local refreshAll = module.RefreshAll
        module.RefreshAll = function(...)
            refreshed = refreshed + 1
            return refreshAll(...)
        end
        target.set('round-6')
        module.RefreshAll = refreshAll
        assertEquals(1, refreshed, id)
        assertEquals('round-6', target.get(), id)

        local db = module:GetDB()
        local _, display = next(db.displays)
        local _, group = next(display.groups)
        group.visual.iconStyle = 'cut-4'
        local displays = db.displays
        db.displays = { one = display, two = { groups = { other = { visual = {} } } } }
        assertEquals(styles.MIXED, target.get(), id)
        assertNil(styles:GetShared())
        db.displays = { bars = { groups = { one = { visual = { displayStyle = 'bar', iconStyle = 'cut-4' } } } } }
        assertNil(target.get(), id)
        db.displays = displays
        target.set(styles.NONE)
    end
end)

test('places with nothing to style do not count for the shared shape', function()
    local target = StyleTarget('aura-displays')
    local db = EXUI:GetModule('aura-displays'):GetDB()
    local displays = db.displays
    for _, other in ipairs(styles:GetTargets()) do
        other.set('round-6')
    end
    db.displays = {}
    assertNil(target.get())
    assertEquals('round-6', styles:GetShared())
    db.displays = displays
    for _, other in ipairs(styles:GetTargets()) do
        other.set(styles.NONE)
    end
end)

test('the guided setup gives aura icons the picked shape', function()
    local wizard = EXUI:GetModule('onboarding-wizard')
    data.data.onboardingDone = false
    EXUI:GetModule('onboarding').Reload = function() end
    wizard:Show()
    wizard:StartMode('guided')
    Mecha.AdvanceTime(0.5)
    wizard:Change(function(pending) pending.style = 'round-6' end)
    wizard:Finish()
    assertEquals('round-6', StyleTarget('uf-frames').get())
    assertEquals('round-6', StyleTarget('uf-auras').get())
    assertEquals('round-6', StyleTarget('np-auras').get())
    assertEquals('round-6', styles:GetShared())
end)

test('Simple mode shows every buff filter and flag that is set', function()
    data:SetOptionsMode('simple')
    for id, conditionsID in pairs({
        ['uf-auras'] = 'uf-aura-editor-conditions-options',
        ['np-auras'] = 'np-aura-editor-conditions-options',
    }) do
        local module = EXUI:GetModule(id)
        local conditions = EXUI:GetModule(conditionsID)
        local defaults = EXUI:GetModule('aura-displays-defaults')
        local flagged = next(module:GetDB().displays)
        for displayID, display in pairs(module:GetDB().displays) do
            for groupID, group in pairs(display.groups) do
                group.conditions.isBossAura = displayID == flagged or nil
                local options = conditions:GetOptions(displayID, groupID)
                for _, filter in ipairs(group.conditions.filterTokens) do
                    assertFalse(fields:IsAdvancedField(Find(options, 'filter_' .. filter.token)), filter.token)
                end
                for _, flag in ipairs(defaults.BOOL_CONDITION_FIELDS) do
                    local isSet = group.conditions[flag] ~= nil
                    assertEquals(not isSet, fields:IsAdvancedField(Find(options, flag)), flag)
                end
                for _, option in ipairs(options) do
                    if option.label == 'Aura Flags' then
                        assertEquals(displayID ~= flagged, fields:IsAdvancedField(option))
                    end
                end
            end
        end
    end
end)

test('heal absorbs and off-screen nameplates are described correctly', function()
    assertNil(plainWords:GetTooltip('Show Off-screen'))
    assert(plainWords:GetTooltip('Show Cooldown Sweep').text:find('buff or debuff'))
    assert(plainWords:GetTooltip('Mark Larger Heal Absorbs').text:find('start of the bar'))
end)
