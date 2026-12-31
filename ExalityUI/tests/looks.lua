local _, EXUI = ...

local minimap = EXUI:GetModule('minimap')
local core = EXUI:GetModule('resource-displays-core')
local uf = EXUI:GetModule('uf-core')

local function Color(color)
    return string.format('%.2f %.2f %.2f', color.r, color.g, color.b)
end

test('the minimap border follows the shape', function()
    assertNil(minimap.Data:GetValue('borderColor'))
    for shape, color in pairs({
        square = '0.00 0.00 0.00',
        ['round-medium'] = '0.00 0.00 0.00',
        ['round-medium-exui'] = '1.00 1.00 1.00',
        circle = '1.00 1.00 1.00',
    }) do
        minimap:SetShape(shape)
        assertEquals(color, Color(minimap:GetBorderColor()))
    end
end)

test('a saved default border color gives way to a new shape, a picked one stays', function()
    minimap.Data:SetValue('shape', 'circle')
    minimap.Data:SetValue('borderColor', { r = 1, g = 1, b = 1, a = 1 })
    minimap:SetShape('round-medium')
    assertEquals('0.00 0.00 0.00', Color(minimap:GetBorderColor()))

    minimap.Data:SetValue('borderColor', { r = 0, g = 1, b = 0, a = 1 })
    minimap:SetShape('circle')
    assertEquals('0.00 1.00 0.00', Color(minimap:GetBorderColor()))
    minimap.Data:SetValue('borderColor', nil)
end)

test('a dark health bar ends in the same gray', function()
    local frame = uf.frames.player
    uf:UpdateValueForUnit('general', 'useCustomHealthColor', true)
    uf:UpdateValueForUnit('general', 'customHealthColor', { r = 0.125, g = 0.125, b = 0.125, a = 1 })
    uf:UpdateValueForUnit('general', 'healthGradientMode', 'gradient')
    frame:Update()
    local color = frame._healthColorCache.customEnd
    assertEquals(color.r, color.g)
    assertEquals(color.r, color.b)
end)

test('icon crops keep the shape of the icon', function()
    for _, size in ipairs({ { 40, 40 }, { 40, 20 }, { 20, 60 }, { 100, 5 } }) do
        local left, right, top, bottom = EXUI.utils.getTexCoords(size[1], size[2], 15)
        assertTrue(right > left and bottom > top)
        assertTrue(math.abs((right - left) / (bottom - top) - size[1] / size[2]) < 0.001)
        assertTrue(math.abs(math.max(right - left, bottom - top) - 0.85) < 0.001)
    end
end)

test('new icons are zoomed and saved zooms stay', function()
    local defaults = EXUI:GetModule('aura-displays-defaults')
    assertEquals(EXUI.const.iconZoom, defaults:BuildNewGroup().visual.iconZoom)
    local cdm = EXUI:GetModule('cdm-defaults')
    assertEquals(EXUI.const.iconZoom, cdm.ICON.zoom)
    assertEquals(EXUI.const.iconZoom, cdm.BAR.zoom)

    local group = { visual = { iconZoom = 0 } }
    defaults:MergeGroupDefaults(group)
    assertEquals(0, group.visual.iconZoom)
end)

test('Elemental has its own Maelstrom type', function()
    local types = core:GetPowerTypes()
    assertEquals('Maelstrom Weapon', types.Maelstrom)
    if EXUI.IsForever() then
        assertNil(types['Maelstrom Power'])
        return
    end
    assertEquals('Maelstrom', types['Maelstrom Power'])
    assertTrue(core:IsGenericResourceType('Maelstrom Power'))

    local id = core:CreateNewDisplay('Maelstrom Power')
    core:InitFrames()
    assertEquals('Maelstrom Display', core:GetDBByDisplayID(id).name)
    assertEquals(Enum.PowerType.Maelstrom, core.frames[id].powerType or
        EXUI:GetModule('resource-displays-generic-power').Types['Maelstrom Power'])
    core:DeleteDisplay(id)
end)

test('a changed primary power switches the bars', function()
    for id in pairs(CopyTable(core.frames, true)) do
        core:DeleteDisplay(id)
    end
    assertFalse(core.eventHandler:IsEventRegistered('UNIT_DISPLAYPOWER'))

    local id = core:CreateNewDisplay('Mana')
    core:InitFrames()
    assertTrue(core.eventHandler:IsEventRegistered('UNIT_DISPLAYPOWER'))

    local frame, active = core.frames[id], false
    frame.IsActive = function() return active end
    core:RefreshDisplayByID(id)
    assertFalse(frame:IsShown())
    active = true
    core.eventHandler:GetScript('OnEvent')(core.eventHandler, 'UNIT_DISPLAYPOWER', 'player')
    assertTrue(frame:IsShown())
    core:DeleteDisplay(id)
end)
