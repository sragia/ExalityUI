local _, EXUI = ...

local data = EXUI:GetModule('cdm-data')
local cdm = EXUI:GetModule('cdm')
local conditions = EXUI:GetModule('cdm-conditions')
local defaults = EXUI:GetModule('cdm-defaults')
local sources = EXUI:GetModule('cdm-sources')

local function Item(display, check)
    EXUI:GetModule('options-controller'):SetSelectedModule('Minimap')
    sources.IsSpellKnown = function() return true end
    wipe(data:GetNodes())
    local itemID, node = data:Create('item')
    node.source.spellID = 853
    node.display = display
    node.barAppearance.backgroundColor = { r = 0, g = 0, b = 1, a = 0.4 }
    node.conditions[1] = {
        checks = { check },
        effects = { { type = 'barBackground', color = { r = 1, g = 0, b = 0, a = 0.8 } } },
    }
    defaults:MergeNode(node)
    cdm:Rebuild()
    return cdm:GetFrame(itemID), node, itemID
end

local function assertBackground(frame, r, b, a)
    local red, _, blue, alpha = frame.BarBackground:GetVertexColor()
    assertTrue(math.abs(red - r) < 0.01, 'red ' .. red)
    assertTrue(math.abs(blue - b) < 0.01, 'blue ' .. blue)
    assertTrue(math.abs(alpha - a) < 0.01, 'alpha ' .. alpha)
end

test('a rule colors the background of a bar and gives it back', function()
    local frame = Item('bar', { key = 'combat:out' })
    assertBackground(frame, 1, 0, 0.8)
    cdm.inCombat = true
    cdm:RefreshItems()
    assertBackground(frame, 0, 1, 0.4)
    cdm.inCombat = false
    cdm:RefreshItems()
    assertBackground(frame, 1, 0, 0.8)
end)

test('the color on a missing aura keeps its own alpha', function()
    local frame, node, itemID = Item('bar', { key = 'combat:out' })
    local bridge = EXUI:GetModule('cdm-bridge')
    local isActive = bridge.IsActive
    local missing = true
    bridge.IsActive = function() return not missing end
    node.source.type, node.source.unit, node.source.filter = 'aura', 'player', 'HELPFUL'
    node.source.spellIDs = { 195181 }
    node.source.missingAlpha = 0.4
    node.visibility.auraState = 'always'
    node.conditions[1].checks[1] = { key = 'aura', aura = 'source', state = 'missing' }
    defaults:MergeNode(node)
    cdm:Rebuild()
    frame = cdm:GetFrame(itemID)
    assertBackground(frame, 1, 0, 0.8)
    missing = false
    cdm:RefreshItems()
    assertBackground(frame, 0, 1, 0.16)
    bridge.IsActive = isActive
end)

test('cooldown time left can color the background', function()
    local frame, node = Item('bar', { key = 'cdRemaining', op = 'below', value = 5 })
    assertEquals('curve', conditions:Support(node, node.conditions[1], 'barBackground'))
    assertBackground(frame, 0, 1, 0.4)
end)

test('icons and active auras do not offer the bar background', function()
    local _, node = Item('icon', { key = 'combat:out' })
    assertNil(conditions:Support(node, node.conditions[1], 'barBackground'))
    _, node = Item('bar', { key = 'combat:out' })
    node.source.type = 'aura'
    assertNil(conditions:Support(node, node.conditions[1], 'barBackground'))
    node.conditions[1].checks[1] = { key = 'aura', aura = 'source', state = 'missing' }
    assertEquals('bridge', conditions:Support(node, node.conditions[1], 'barBackground'))
end)
