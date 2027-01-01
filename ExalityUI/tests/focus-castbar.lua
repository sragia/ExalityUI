local _, EXUI = ...

local core = EXUI:GetModule('uf-core')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')

local function FindOption(type, name)
    for _, frame in ipairs(fields.fields) do
        if frame.optionData and frame.optionData.type == type and frame.optionData.name == name then
            return frame
        end
    end
end

local function OpenCastBar(unit)
    main:Show()
    fields:OpenPage('Unit Frames', unit, 'castbar')
    Mecha.AdvanceTime(0.5)
end

test('the focus cast bar is off by default and works once enabled', function()
    local frame = core.frames.focus
    assertFalse(core:GetValueForUnit('focus', 'castbarEnable'))
    assertFalse(frame:IsElementEnabled('Castbar'))
    assertFalse(frame.Castbar:IsVisible())

    core:UpdateValueForUnit('focus', 'castbarEnable', true)
    core:UpdateFrameForUnit('focus')
    assertTrue(frame:IsElementEnabled('Castbar'))

    core:ForceShow('focus')
    core:SetElementPreview('focus', 'castbar', true)
    assertTrue(frame.Castbar:IsVisible())
    core:Unforce('focus')
    assertFalse(frame.Castbar:IsShown())

    core:UpdateValueForUnit('focus', 'castbarEnable', false)
    core:UpdateFrameForUnit('focus')
    assertFalse(frame:IsElementEnabled('Castbar'))
end)

for _, unit in ipairs({ 'player', 'target', 'focus', 'boss', 'arena' }) do
    test('the ' .. unit .. ' cast bar options lead to the general colors', function()
        core:UpdateValueForUnit(unit, 'castbarEnable', true)
        core:UpdateValueForUnit(unit, 'castbarOverrideColor', true)
        OpenCastBar(unit)
        assertNil(FindOption('button', 'castbarEditGeneralColors'))
        assertNotNil(FindOption('color-picker', 'castbarForegroundColor'))

        core:UpdateValueForUnit(unit, 'castbarOverrideColor', false)
        OpenCastBar(unit)
        assertNil(FindOption('color-picker', 'castbarForegroundColor'))
        FindOption('button', 'castbarEditGeneralColors').optionData.onClick()
        Mecha.AdvanceTime(0.5)
        assertEquals('general', fields.currTabID)
        assertEquals('colors', fields.currItemID)
        local fill = FindOption('dropdown', 'castbarGradientMode')
        local scroll = fields:GetActiveScrollFrame()
        assertTrue(fill:GetTop() <= scroll:GetTop() and fill:GetBottom() >= scroll:GetBottom())
    end)
end

test('the cast bar shows either the bar color or the gradient colors', function()
    core:UpdateValueForUnit('target', 'castbarEnable', true)
    core:UpdateValueForUnit('target', 'castbarOverrideColor', true)
    for unit, page in pairs({ general = 'colors', target = 'castbar' }) do
        for mode, gradient in pairs({ none = false, gradient = true }) do
            core:UpdateValueForUnit(unit, 'castbarGradientMode', mode)
            main:Show()
            fields:OpenPage('Unit Frames', unit, page)
            Mecha.AdvanceTime(0.5)
            assertEquals(not gradient, FindOption('color-picker', 'castbarForegroundColor') ~= nil)
            local picker = FindOption('gradient-picker', 'castbarGradientColors')
            assertEquals(gradient, picker ~= nil)
            if picker then
                assertFalse(picker.optionData.allowBarColor)
                assertNotNil(picker.value.from)
            end
        end
    end
end)
