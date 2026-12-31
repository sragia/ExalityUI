local _, EXUI = ...

local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local selector = EXUI:GetModule('options-module-selector')
local main = EXUI:GetModule('options-main')

local function Open(name)
    main:Show()
    controller:SetSelectedModule(name)
    Mecha.AdvanceTime(0.5)
end

local function PageOptions()
    return fields:GetPageOptions(controller:GetSelectedModule().module)
end

local function NavItem(name)
    for _, entry in ipairs(selector.navEntries) do
        if entry.kind == 'item' and entry.module.name == name then
            return entry.frame
        end
    end
end

test('every page of every module builds', function()
    main:Show()
    for name, entry in pairs(controller:GetAllModules()) do
        assertNoErrors(function()
            Open(name)
        end)
        if entry.module.GetModuleToggle then
            local toggle = entry.module:GetModuleToggle()
            assertEquals('Enable', toggle.label)
            assertTrue(toggle.isModuleToggle)
        end
    end
end)

test('main toggle page of a turned off module only shows the toggle', function()
    Open('Nameplates')
    local options = PageOptions()
    assertEquals(1, #options)
    assertTrue(options[1].isModuleToggle)
end)

test('other pages of a turned off module show a notice that turns it on', function()
    Open('Action Bars')
    fields:SetItemID('bar1')
    local options = PageOptions()
    assertEquals(2, #options)
    assertEquals('Action Bars is turned off.', options[1].label)
    assertTrue(NavItem('Action Bars').offIcon:IsShown())

    options[2].onClick()
    assertFalse(controller:IsModuleOff(EXUI:GetModule('action-bars')))
    assertFalse(NavItem('Action Bars').offIcon:IsShown())
    assertTrue(#PageOptions() > 2)
end)

test('compact sidebar dims turned off modules', function()
    Open('General')
    main:SetNavCompact(true, false)
    local item = NavItem('Bags')
    assertTrue(controller:IsModuleOff(EXUI:GetModule('bags')))
    assertTrue(item.main.icon:GetAlpha() < 1)
    main:SetNavCompact(false, false)
    assertEquals(1, item.main.icon:GetAlpha())
    assertTrue(item.offIcon:IsShown())
end)

test('header toggle switches advanced options', function()
    Open('General')
    local data = EXUI:GetModule('data')
    local before = data:GetOptionsMode()
    main.modeToggle:Toggle()
    assertNotEquals(before, data:GetOptionsMode())
    data:SetOptionsMode(before)
    main:SyncModeToggle()
    assertEquals(before == 'advanced', main.modeToggle.value)
end)
