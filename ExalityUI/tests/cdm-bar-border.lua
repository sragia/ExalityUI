local _, EXUI = ...

local data = EXUI:GetModule('cdm-data')
local cdm = EXUI:GetModule('cdm')
local conditions = EXUI:GetModule('cdm-conditions')
local defaults = EXUI:GetModule('cdm-defaults')
local sources = EXUI:GetModule('cdm-sources')
local styles = EXUI:GetModule('styles')

local function Border(area)
    return { type = 'border', area = area, size = 2, color = { r = 1, g = 0, b = 0, a = 1 } }
end

-- A bar with one rule per area that is always true out of combat
local function BarItem(areas, look)
    EXUI:GetModule('options-controller'):SetSelectedModule('Minimap')
    sources.IsSpellKnown = function() return true end
    wipe(data:GetNodes())
    local itemID, node = data:Create('item')
    node.source.spellID = 853
    node.display = 'bar'
    for index, area in ipairs(areas) do
        node.conditions[index] = { checks = { { key = 'combat:out' } }, effects = { Border(area) } }
    end
    for key, value in pairs(look or {}) do
        node.barAppearance[key] = value
    end
    defaults:MergeNode(node)
    cdm:Rebuild()
    local frame = cdm:GetFrame(itemID)
    frame:Show()
    return frame, node
end

local function assertRect(rect, frame, content)
    assertTrue(math.abs(content:GetWidth() - rect.w) < 0.01, 'width')
    assertTrue(math.abs(content:GetHeight() - rect.h) < 0.01, 'height')
    assertTrue(math.abs(content:GetLeft() - frame:GetLeft() - rect.x) < 0.01, 'left')
    assertTrue(math.abs(frame:GetTop() - content:GetTop() - rect.y) < 0.01, 'top')
end

test('a border goes around the chosen part of a bar', function()
    for _, style in ipairs({ styles.NONE, 'round-6' }) do
        local frame = BarItem({ 'bar', 'icon', 'item' }, { style = style })
        assertEquals(3, #frame.plan.overlays)
        local function Drawn(index)
            local content = frame.RuleOverlays[index].Content
            return style == styles.NONE and content or content.BorderArt[1]
        end
        assertRect(frame.barRect, frame, Drawn(1))
        assertRect(frame.iconRect, frame, Drawn(2))
        assertRect({ x = 0, y = 0, w = frame:GetWidth(), h = frame:GetHeight() }, frame, frame.RuleOverlays[3].Content)
    end
end)

test('borders around different parts do not replace each other', function()
    local frame = BarItem({ 'bar', 'icon', 'bar' })
    local overlays = frame.plan.overlays
    assertEquals('border:bar', overlays[1].prop)
    assertEquals('border:icon', overlays[2].prop)
    assertEquals(2, #frame.plan.props['border:bar'])
end)

test('without an icon a border goes around the whole bar', function()
    local frame, node = BarItem({ 'bar' }, { iconPosition = 'none' })
    assertFalse(conditions:HasBorderAreas(node))
    assertEquals('border', frame.plan.overlays[1].prop)
    assertTrue(math.abs(frame.RuleOverlays[1].Content:GetWidth() - frame:GetWidth()) < 0.01)
end)

test('borders from before the choice stay around the whole item', function()
    local _, node = BarItem({ 'bar' })
    node.conditions[1].effects[1].area = nil
    defaults:MergeNode(node)
    assertEquals('item', node.conditions[1].effects[1].area)
end)

test('a border rule only offers a size without a Style', function()
    local HasSize
    function HasSize(fields)
        for _, field in pairs(fields) do
            if type(field) == 'table' and (field.label == 'Size' and field.type == 'range'
                or field.label == nil and HasSize(field) or field.fields and HasSize(field.fields)) then
                return true
            end
        end
        return false
    end
    local conditionOptions = EXUI:GetModule('cdm-condition-options')
    for style, offered in pairs({ [styles.NONE] = true, ['round-6'] = false }) do
        BarItem({ 'bar' }, { style = style })
        local itemID = next(data:GetNodes())
        assertEquals(offered, HasSize(conditionOptions:GetFields(itemID)))
    end
end)

test('with a Style the icon and the bar are separate shapes', function()
    local frame = BarItem({ 'item' }, { style = 'round-6', gap = 4 })
    assertTrue(frame.split)
    assertTrue(frame.barRect.x - frame.iconRect.x - frame.iconRect.w > 3)
    assertRect(frame.barRect, frame, frame.Shape.Mask)
    assertRect(frame.barRect, frame, frame.Shape.Border)
    assertRect(frame.iconRect, frame, frame.IconShape.Border)
    assertTrue(frame.IconShape.Border:IsShown())
    local art = frame.RuleOverlays[1].Content.BorderArt
    assertRect(frame.barRect, frame, art[1])
    assertRect(frame.iconRect, frame, art[2])
end)

test('an icon inside the bar shares its shape', function()
    for _, look in ipairs({ { style = 'round-6', iconInside = true }, { style = 'round-6', iconPosition = 'none' },
        { style = styles.NONE } }) do
        local frame = BarItem({ 'item' }, look)
        assertFalse(frame.split)
        assertFalse(frame.IconShape.Border:IsShown())
        assertRect({ x = 0, y = 0, w = frame:GetWidth(), h = frame:GetHeight() }, frame, frame.Shape.Mask)
    end
end)
