local _, EXUI = ...

local manager = EXUI:GetModule('action-bars-manager')
local barMod = EXUI:GetModule('action-bars-bar')

local function ActiveButton(key)
    return GetBindingAction(key, true):match('^CLICK (.+):Keybind$')
end

test('the hidden vehicle bar leaves the keys of Bar 2 alone', function()
    Mecha.LeaveCombat()
    manager:Enable()
    local vehicleBar = barMod:Get('override')
    assertNotNil(vehicleBar)
    assertNotNil(barMod:Get('bar2'))
    vehicleBar:Hide()
    for index = 1, 12 do
        SetBinding('SHIFT-F' .. index, 'MULTIACTIONBAR1BUTTON' .. index)
    end
    Mecha.AdvanceTime(0.1)
    for index = 1, 12 do
        assertEquals('EXUIActionBar_bar2_' .. index, ActiveButton('SHIFT-F' .. index))
    end

    vehicleBar:Show()
    Mecha.AdvanceTime(0.1)
    assertEquals('EXUIActionBar_override_1', ActiveButton('SHIFT-F1'))
    assertEquals('EXUIActionBar_bar2_7', ActiveButton('SHIFT-F7'))

    vehicleBar:Hide()
    Mecha.AdvanceTime(0.1)
    assertEquals('EXUIActionBar_bar2_1', ActiveButton('SHIFT-F1'))
end)
