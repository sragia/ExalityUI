local _, EXUI = ...

local data = EXUI:GetModule('cdm-data')
local cdm = EXUI:GetModule('cdm')
local prefill = EXUI:GetModule('cdm-prefill')
local catalog = EXUI:GetModule('cdm-catalog')
local share = EXUI:GetModule('share')
local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')

local SPEC_A, SPEC_B = 1, 2
local SPEC_NAMES = { 'Alpha', 'Beta' }
local activeSpec, activeClass = SPEC_A, 'PALADIN'

data.GetActiveSpecInfo = function() return activeSpec, SPEC_NAMES[activeSpec] end
data.GetContentSpecID = function() return activeSpec or 0 end
data.GetSpecName = function(_, specID) return SPEC_NAMES[specID] end
data.GetPlayerClass = function() return activeClass end

-- The spell IDs here are made up
EXUI:GetModule('cdm-sources').IsSpellKnown = function() return true end

local levelling = false
prefill.IsLevelling = function() return levelling end

local viewerLists, actionSpells = nil, {}
local defaultLists
catalog.GetViewerLists = function(_, current)
    if defaultLists and not current then
        return defaultLists, nil, false
    end
    if viewerLists == 'loading' then
        return nil, 'Loading', true
    end
    return viewerLists, 'Not available', false
end
catalog.GetActionBarSpells = function() return actionSpells end
catalog.BuildCooldownEntry = function(info)
    if info.equipSlot then
        return { name = info.itemName, source = { type = 'equipment', slot = info.equipSlot } }
    end
    return { name = 'Spell ' .. info.spellID, source = { type = 'spell', spellID = info.spellID } }
end
catalog.BuildAuraEntry = function(info)
    return { name = 'Aura ' .. info.spellID, spellIDs = { info.spellID }, unit = 'player', filter = 'HELPFUL' }
end

local function Infos(...)
    local list = {}
    for index, spellID in ipairs({ ... }) do
        list[index] = { spellID = spellID, flags = 0 }
    end
    return list
end

local function Lists(essential, utility, buffs, bars)
    return { essential = essential or {}, utility = utility or {}, buffs = buffs or {}, bars = bars or {} }
end

local function Use(spec, class)
    activeSpec, activeClass = spec, class or 'PALADIN'
    cdm:OnModuleEvent('PLAYER_SPECIALIZATION_CHANGED', 'player')
end

local function Reset()
    Mecha.LeaveCombat()
    wipe(data:GetNodes())
    viewerLists, actionSpells = nil, {}
    Use(SPEC_A)
    cdm:Rebuild()
end

local function Names(children)
    local names = {}
    for index, child in ipairs(children) do
        names[index] = child.node.name
    end
    return table.concat(names, ' ')
end

local function Item(groupID, name)
    local id, node = data:Create('item', groupID)
    node.name = name
    node.source.spellID = 853
    return id, node
end

test('new groups are shared and items belong to the specialization', function()
    Reset()
    local groupID, group = data:Create('group')
    assertEquals('all', group.scope.mode)
    local itemID, item = Item(groupID, 'A1')
    assertEquals('class', item.scope.mode)
    assertEquals(SPEC_A, item.scope.specID)
    cdm:Rebuild()
    assertNotNil(cdm:GetFrame(itemID))

    Use(SPEC_B)
    assertTrue(data:ScopeLoadsHere(groupID))
    assertFalse(data:ScopeLoadsHere(itemID))
    assertNil(cdm:GetFrame(itemID))
    assertEquals('', Names(data:GetContents(groupID)))

    Use(SPEC_A)
    assertTrue(data:ScopeLoadsHere(itemID))
    assertNotNil(cdm:GetFrame(itemID))
    Use(SPEC_A, 'MAGE')
    assertFalse(data:ScopeLoadsHere(itemID))
end)

test('an item can be for the class or everyone', function()
    Reset()
    local groupID = data:Create('group')
    local itemID = Item(groupID, 'Trinket')
    data:SetContentMode(itemID, 'class')
    Use(SPEC_B)
    assertTrue(data:ScopeLoadsHere(itemID))
    Use(SPEC_B, 'MAGE')
    assertFalse(data:ScopeLoadsHere(itemID))
    Use(SPEC_A)
    data:SetContentMode(itemID, 'all')
    Use(SPEC_B, 'MAGE')
    assertTrue(data:ScopeLoadsHere(itemID))
end)

test('potions and trinkets are for everyone, spells for the class', function()
    Reset()
    local groupID = data:Create('group')
    local id, node = data:Create('item', groupID)
    assertEquals('spec', data:GetContentMode(id))
    node.source.type = 'equipment'
    data:FollowSourceType(node, 'spell')
    Use(SPEC_B, 'MAGE')
    assertTrue(data:ScopeLoadsHere(id))
    data:SetContentMode(id, 'class')
    node.source.type = 'item'
    data:FollowSourceType(node, 'equipment')
    assertEquals('class', data:GetContentMode(id))
    data:SetContentMode(id, 'all')
    node.source.type = 'spell'
    data:FollowSourceType(node, 'item')
    assertEquals('spec', data:GetContentMode(id))
    Use(SPEC_A)
end)

test('potions and trinkets added before become shared, filled ones stay', function()
    Reset()
    local groupID = data:Create('group')
    local filledID, filled = data:Create('group')
    filled.fill = 'essential'
    local function Add(parentID, kind)
        local id, node = data:Create('item', parentID)
        node.source.type = kind
        return id
    end
    local trinket, potion, spell = Add(groupID, 'equipment'), Add(groupID, 'item'), Add(groupID, 'spell')
    local filledTrinket = Add(filledID, 'equipment')
    data:GetDB().__version = 13
    assertEquals('all', data:GetContentMode(trinket))
    assertEquals('all', data:GetContentMode(potion))
    assertEquals('spec', data:GetContentMode(spell))
    assertEquals('spec', data:GetContentMode(filledTrinket))

    -- Every specialization has its own copy already
    local first, second = Add(groupID, 'equipment'), Add(groupID, 'equipment')
    data:GetNode(first).source.slot, data:GetNode(second).source.slot = 14, 14
    data:GetDB().__version = 13
    assertEquals('spec', data:GetContentMode(first))
    assertEquals('spec', data:GetContentMode(second))
end)

test('items made before the first specialization stay with the class', function()
    Reset()
    Use(nil)
    local groupID, group = data:Create('group')
    local itemID = Item(groupID, 'Early')
    group.fill = 'essential'
    actionSpells = { { spellID = 853, name = 'Hammer' } }
    assertEquals(1, prefill:FillGroup(groupID))
    assertEquals('Early Hammer', Names(data:GetContents(groupID)))
    assertTrue(data:ScopeLoadsHere(itemID))
    Use(SPEC_A)
    assertEquals('Early', Names(data:GetContents(groupID)))
end)

test('groups fill once per specialization and deleted items stay away', function()
    Reset()
    viewerLists = Lists(Infos(1, 2), Infos(3), Infos(4))
    local mainID = prefill:CreateGroups(true)
    local main_ = data:GetNode(mainID)
    assertEquals('Cooldown Manager', main_.name)
    assertEquals('all', main_.scope.mode)
    local groups = {}
    for _, child in ipairs(data:GetChildren(mainID)) do
        groups[child.node.fill] = child.id
    end
    assertEquals('Spell 1 Spell 2', Names(data:GetContents(groups.essential)))
    assertEquals('Aura 4', Names(data:GetContents(groups.buffs)))
    cdm:Rebuild()

    viewerLists = Lists(Infos(11), Infos(12, 13), nil, Infos(14))
    Use(SPEC_B)
    assertEquals('', Names(data:GetContents(groups.essential)))
    Mecha.AdvanceTime(1.5)
    assertEquals('Spell 11', Names(data:GetContents(groups.essential)))
    assertEquals('Spell 12 Spell 13', Names(data:GetContents(groups.utility)))
    assertEquals('Aura 14', Names(data:GetContents(groups.bars)))
    local created = data:GetContents(groups.essential)[1].id
    assertNotNil(cdm:GetFrame(created))
    assertFalse(prefill.waiting)

    data:Delete(created)
    Use(SPEC_A)
    Mecha.AdvanceTime(1.5)
    assertEquals('Spell 1 Spell 2', Names(data:GetContents(groups.essential)))
    Use(SPEC_B)
    Mecha.AdvanceTime(1.5)
    assertEquals('', Names(data:GetContents(groups.essential)))
end)

test('the automatic fill waits for Blizzard, combat and empty bars', function()
    Reset()
    viewerLists = 'loading'
    local groupID, group = data:Create('group')
    group.fill = 'essential'
    cdm:Rebuild()
    assertTrue(prefill.waiting)
    Mecha.AdvanceTime(3)
    assertTrue(prefill.waiting)
    assertFalse(data:IsFilledHere(groupID))

    viewerLists = Lists()
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertFalse(data:IsFilledHere(groupID))

    actionSpells = { { spellID = 853, name = 'Hammer' } }
    Mecha.EnterCombat()
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertEquals('', Names(data:GetContents(groupID)))
    Mecha.LeaveCombat()
    Mecha.AdvanceTime(2)
    assertEquals('Hammer', Names(data:GetContents(groupID)))
    assertFalse(prefill.waiting)
end)

test('a levelling character gets new spells and removed ones stay away', function()
    Reset()
    levelling = true
    local groupID, group = data:Create('group')
    group.fill = 'essential'
    actionSpells = { { spellID = 100, name = 'Charge' }, { spellID = 200, name = 'Bash' } }
    cdm:Rebuild()
    Mecha.AdvanceTime(1.5)
    assertEquals('Charge Bash', Names(data:GetContents(groupID)))
    data:Delete(data:GetContents(groupID)[1].id)
    actionSpells = { { spellID = 101, name = 'Charge' }, { spellID = 200, name = 'Bash' }, { spellID = 300, name = 'Slam' } }
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertEquals('Bash Slam', Names(data:GetContents(groupID)))
    assertTrue(prefill.waiting)

    -- A talent renames a spell, and a spell added by hand is in the group already.
    local itemID, item = data:Create('item', groupID)
    data:SetContentMode(itemID, 'spec')
    item.source.type, item.source.spellID = 'spell', 400
    actionSpells = { { spellID = 200, name = 'Better Bash' }, { spellID = 400, name = 'Rend' } }
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertEquals(3, #data:GetContents(groupID))

    -- Another trinket in the same slot
    for _, trinket in ipairs({ 'Idol', 'Totem' }) do
        viewerLists = Lists({ { equipSlot = 13, itemName = trinket, flags = 0 } })
        prefill:SetWaiting(true)
        Mecha.AdvanceTime(1.5)
        assertEquals(4, #data:GetContents(groupID))
    end
    viewerLists = nil

    -- Spells left out by the player are not added later either.
    prefill:FillGroup(groupID, { { spellID = 300, name = 'Slam' } })
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertEquals('Slam', Names(data:GetContents(groupID)))

    levelling = false
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertTrue(data:IsFilledHere(groupID))
    assertFalse(prefill.waiting)
end)

test('groups made from the defaults stay with them', function()
    Reset()
    levelling = true
    defaultLists, viewerLists = Lists(Infos(1, 2)), 'loading'
    local mainID = prefill:CreateGroups(false)
    local groupID
    for _, child in ipairs(data:GetChildren(mainID)) do
        groupID = child.node.fill == 'essential' and child.id or groupID
    end
    defaultLists = Lists(Infos(1, 2, 3))
    cdm:Rebuild()
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertEquals('Spell 1 Spell 2 Spell 3', Names(data:GetContents(groupID)))
    viewerLists = Lists(Infos(9))
    prefill:SetWaiting(true)
    Mecha.AdvanceTime(1.5)
    assertEquals(3, #data:GetContents(groupID))
    assertEquals(3, prefill:FillGroup(groupID))
    defaultLists, levelling = nil, false
end)

test('nothing waits without groups to fill', function()
    Reset()
    local groupID = data:Create('group')
    Item(groupID, 'A1')
    cdm:Rebuild()
    assertFalse(prefill.waiting or false)
    -- Contents made by hand count as filled.
    data:GetNode(groupID).fill = 'essential'
    viewerLists = Lists(Infos(1))
    cdm:Rebuild()
    Mecha.AdvanceTime(1.5)
    assertEquals('A1', Names(data:GetContents(groupID)))
    assertTrue(data:IsFilledHere(groupID))
end)

test('filling with given spells replaces only this specialization', function()
    Reset()
    local groupID, group = data:Create('group')
    group.fill = 'essential'
    Item(groupID, 'A1')
    local trinket = Item(groupID, 'Trinket')
    data:SetContentMode(trinket, 'all')
    Use(SPEC_B)
    Item(groupID, 'B1')
    assertEquals(2, prefill:FillGroup(groupID, { { spellID = 853, name = 'X' }, { spellID = 642, name = 'Y' } }))
    assertEquals('Trinket X Y', Names(data:GetContents(groupID)))
    assertTrue(data:IsFilledHere(groupID))
    Use(SPEC_A)
    assertEquals('A1 Trinket', Names(data:GetContents(groupID)))
end)

test('deleting a group removes every specialization\'s items', function()
    Reset()
    local groupID = data:Create('group')
    local nested = data:Create('group', groupID)
    Item(nested, 'A1')
    Use(SPEC_B)
    Item(nested, 'B1')
    assertTrue(data:HasForeignContents(groupID))
    data:Delete(groupID)
    assertNil(next(data:GetNodes()))
end)

test('reordering keeps the order of hidden items', function()
    Reset()
    local groupID = data:Create('group')
    Item(groupID, 'A1')
    Item(groupID, 'A2')
    Use(SPEC_B)
    Item(groupID, 'B1')
    local last = Item(groupID, 'B2')
    Use(SPEC_A)
    Item(groupID, 'A3')
    Use(SPEC_B)
    assertTrue(data:Reorder(last, groupID, 1))
    assertEquals('B2 B1', Names(data:GetContents(groupID)))
    Use(SPEC_A)
    assertEquals('A1 A2 A3', Names(data:GetContents(groupID)))
    data:Reorder(data:GetContents(groupID)[1].id, groupID, 3)
    assertEquals('A2 A3 A1', Names(data:GetContents(groupID)))
    Use(SPEC_B)
    assertEquals('B2 B1', Names(data:GetContents(groupID)))
end)

test('duplicates and copies follow the specialization', function()
    Reset()
    local groupID = data:Create('group')
    local copyID = data:Duplicate((Item(groupID, 'A1')))
    assertEquals(SPEC_A, data:GetNode(copyID).scope.specID)
    Use(SPEC_B)
    Item(groupID, 'B1')
    assertEquals('B1', Names(data:GetContents(groupID)))
    assertEquals(SPEC_A, data:GetOtherContentSpecs(groupID)[1].specID)
    assertEquals(2, data:CopyContentsFrom(groupID, SPEC_A))
    assertEquals('A1 A1 (Copy)', Names(data:GetContents(groupID)))
    Use(SPEC_A)
    assertEquals('A1 A1 (Copy)', Names(data:GetContents(groupID)))
end)

test('an export has only this specialization and imports for the importer', function()
    Reset()
    local groupID, group = data:Create('group')
    group.fill = 'essential'
    data:SetFilledHere(groupID)
    Item(groupID, 'A1')
    data:SetContentMode((Item(groupID, 'Trinket')), 'all')
    Use(SPEC_B)
    Item(groupID, 'B1')
    Use(SPEC_A)
    local adapter = share:GetAdapter('cdm')
    local payload = share:Decode(share:Encode(share:BuildGroupPayload(adapter, groupID)))
    Use(SPEC_B, 'MAGE')
    local newID = share:Apply(adapter, payload)
    assertEquals('all', data:GetNode(newID).scope.mode)
    assertFalse(data:IsFilledHere(newID))
    assertEquals('A1 Trinket', Names(data:GetChildren(newID)))
    local first, second = unpack(data:GetChildren(newID))
    assertEquals('MAGE', first.node.scope.class)
    assertEquals(SPEC_B, first.node.scope.specID)
    assertEquals('all', second.node.scope.mode)
end)

test('groups of one character keep working and can become shared', function()
    Reset()
    local groupID, group = data:Create('group')
    group.scope = data:BuildScope('character')
    local itemID, item = Item(groupID, 'Old')
    assertNil(item.scope)
    Use(SPEC_B)
    assertTrue(data:ScopeLoadsHere(itemID))
    cdm:Rebuild()
    assertNotNil(cdm:GetFrame(itemID))
    data:SetScopeMode(groupID, 'all')
    assertTrue(data:ScopeLoadsHere(itemID))
    Use(SPEC_B, 'MAGE')
    assertTrue(data:ScopeLoadsHere(groupID))
    assertFalse(data:ScopeLoadsHere(itemID))
end)

test('moving items between shared and own groups keeps who they are for', function()
    Reset()
    local shared = data:Create('group')
    local own, ownNode = data:Create('group')
    ownNode.scope = data:BuildScope('character', SPEC_A)
    local itemID, item = Item(own, 'Old')
    data:Reorder(itemID, shared, 1)
    assertEquals('class', item.scope.mode)
    assertEquals(SPEC_A, item.scope.specID)
    data:Reorder(itemID, nil, 1)
    assertEquals(SPEC_A, item.scope.specID)
    data:Reorder(itemID, shared, 1)
    assertEquals(SPEC_A, data:GetItemScope(itemID).specID)
end)

test('empty groups take no room in their parent', function()
    Reset()
    local mainID, mainGroup = data:Create('group')
    mainGroup.layout.mode, mainGroup.layout.direction = 'row', 'vertical'
    local filled = data:Create('group', mainID)
    Item(filled, 'A1')
    cdm:Rebuild()
    local height = cdm:GetFrame(mainID):GetHeight()
    data:Create('group', mainID)
    cdm:Rebuild()
    assertEquals(height, cdm:GetFrame(mainID):GetHeight())
end)

test('the options page follows the specialization', function()
    Reset()
    main:Show()
    controller:SetSelectedModule('Cooldown Manager')
    local groupID, group = data:Create('group')
    group.name, group.fill = 'Shared Group', 'essential'
    viewerLists = Lists(Infos(853, 642))
    prefill:FillGroup(groupID)
    local itemID = data:GetContents(groupID)[1].id
    cdm:SelectCreated(itemID)
    Mecha.AdvanceTime(0.5)
    assertEquals(itemID, fields.currItemID)
    local listed = 0
    for _, row in ipairs(cdm:GetSplitViewItems()) do
        listed = listed + (row.parentID == groupID and 1 or 0)
    end
    assertEquals(2, listed)
    viewerLists = nil
    Use(SPEC_B)
    Mecha.AdvanceTime(0.5)
    assertEquals(groupID, fields.currItemID)
    for _, tab in ipairs(cdm:GetSectionTabs(groupID)) do
        assertTrue(#cdm:GetOptions(tab.ID, groupID) > 0)
    end
    main.window:HideWindow()
end)

test('deleting a shared group asks when others have contents', function()
    Reset()
    local groupID = data:Create('group')
    Item(groupID, 'A1')
    Use(SPEC_B)
    cdm:DeleteNode(groupID)
    assertNotNil(data:GetNode(groupID))
    assertTrue(cdm.confirmDialog:IsShown())
    cdm.confirmDialog:HideDialog()
    Use(SPEC_A)
    cdm:DeleteNode(groupID)
    assertNil(data:GetNode(groupID))
end)

test('old Cooldowns move over as items for everyone', function()
    Reset()
    EXUI:GetModule('cdm-migration'):ConvertLegacy({
        __groups = { folder = { name = 'Folder' } },
        old = { name = 'Old', spellID = 853, groupID = 'folder' },
    }, function(id, node) data:Insert(id, node) end)
    Use(SPEC_B, 'MAGE')
    assertTrue(data:ScopeLoadsHere('old') and data:IsShared('folder'))
    cdm:Rebuild()
    assertNotNil(cdm:GetFrame('old'))
end)

local function LowestEdge(frame)
    local lowest = math.huge
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:IsObjectType('Texture') and region:IsShown() and region:GetBottom() then
            lowest = math.min(lowest, region:GetBottom())
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsShown() then
            lowest = math.min(lowest, LowestEdge(child))
        end
    end
    return lowest
end

test('borders of items and their buffs end at the item, not below it', function()
    Reset()
    local itemID, node = data:Create('item')
    node.source.type = 'aura'
    node.source.spellIDs = { 853 }
    node.source.unit = 'player'
    node.source.filter = 'HELPFUL'
    node.visibility.auraState = 'active'
    cdm:Rebuild()
    local frame = cdm:GetFrame(itemID)
    frame:Show()
    assertTrue(math.abs(frame.PPBorder.Bottom:GetBottom() - frame:GetBottom()) < 0.01)

    frame.previewing = true
    frame.previewAuraDuration = C_DurationUtil.CreateDuration()
    EXUI:GetModule('cdm-auras'):SyncPreview(frame)
    local slot = frame.PreviewSlots[1]
    assertNotNil(slot)
    assertTrue(math.abs(LowestEdge(slot) - frame:GetBottom()) < 0.01)
    frame.previewing = false
    EXUI:GetModule('cdm-auras'):SyncPreview(frame)
end)

test('a spell without charges shows its use count and follows its changes', function()
    Reset()
    local itemID, node = data:Create('item')
    node.source.type = 'spell'
    node.source.spellID = 853
    cdm:Rebuild()
    local frame = cdm:GetFrame(itemID)
    assertTrue(frame:IsEventRegistered('SPELL_UPDATE_USES'))

    local castCount, displayCount, charges = C_Spell.GetSpellCastCount, C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges
    local uses, maxCharges = 3, nil
    C_Spell.GetSpellCastCount = function() return uses end
    C_Spell.GetSpellDisplayCount = function() return maxCharges and '0' or '' end
    C_Spell.GetSpellCharges = function()
        return maxCharges and { currentCharges = 0, maxCharges = maxCharges, isActive = true } or nil
    end
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_USES', 642)
    cdm:RefreshQueuedItems()
    local afterOther = frame.state.count
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_USES', 642, 853)
    cdm:RefreshQueuedItems()
    local afterOwn = frame.state.count
    uses = 0
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_USES', 853)
    cdm:RefreshQueuedItems()
    local afterZero = frame.state.count
    maxCharges = 2
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_CHARGES')
    cdm:RefreshQueuedItems()
    local noCharges = frame.state.count
    C_Spell.GetSpellCastCount, C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges = castCount, displayCount, charges
    assertTrue(afterOther ~= '3')
    assertEquals('3', afterOwn)
    assertEquals('', afterZero)
    assertEquals('0', noCharges)
end)

test('the options preview shows real charges for spells that have them', function()
    Reset()
    local itemID, node = data:Create('item')
    node.source.type = 'spell'
    node.source.spellID = 853
    cdm:Rebuild()
    local frame = cdm:GetFrame(itemID)
    local element = EXUI:GetModule('cdm-element')

    local displayCount, charges = C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges
    local current, maxCharges = 3, nil
    C_Spell.GetSpellDisplayCount = function() return tostring(current) end
    C_Spell.GetSpellCharges = function()
        return maxCharges and { currentCharges = current, maxCharges = maxCharges, isActive = current < maxCharges } or nil
    end
    element:SetPreview(frame, true)
    local sample = frame.state.count
    maxCharges = 3
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_CHARGES')
    cdm:RefreshQueuedItems()
    local full = frame.state.count
    current = 1
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_CHARGES')
    cdm:RefreshQueuedItems()
    local afterCasts = frame.state.count
    element:SetPreview(frame, false)
    C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges = displayCount, charges
    assertEquals('2', sample)
    assertEquals('3', full)
    assertEquals('1', afterCasts)
end)

test('a replaced spell shows the charges of its replacement', function()
    Reset()
    local itemID, node = data:Create('item')
    node.source.type = 'spell'
    node.source.spellID = 853
    cdm:Rebuild()
    local frame = cdm:GetFrame(itemID)
    local override, displayCount, charges = C_Spell.GetOverrideSpell, C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges
    local current = 3
    C_Spell.GetOverrideSpell = function(spellID) return spellID == 853 and 642 or spellID end
    C_Spell.GetSpellDisplayCount = function(spellID) return spellID == 642 and tostring(current) or '2' end
    C_Spell.GetSpellCharges = function(spellID)
        local maxCharges = spellID == 642 and 3 or 2
        return { currentCharges = maxCharges, maxCharges = maxCharges, isActive = false }
    end
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_CHARGES')
    cdm:RefreshQueuedItems()
    local full = frame.state.count
    current = 2
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_CHARGES')
    cdm:RefreshQueuedItems()
    local afterCast = frame.state.count
    C_Spell.GetOverrideSpell, C_Spell.GetSpellDisplayCount, C_Spell.GetSpellCharges = override, displayCount, charges
    assertEquals('3', full)
    assertEquals('2', afterCast)
end)

local function LinkedColorItem()
    local defaults = EXUI:GetModule('cdm-defaults')
    local itemID, node = data:Create('item')
    node.source.type = 'spell'
    node.source.spellID = 853
    node.linkedAuras = { { id = 'linked', spellIDs = { 101643 }, icon = 'none' } }
    node.conditions = { {
        id = 'rule',
        enable = true,
        checks = { { key = 'aura', aura = 'linked', state = 'active' } },
        effects = { { type = 'glow' }, { type = 'iconColor', color = { r = 0, g = 1, b = 0, a = 1 } } },
    } }
    defaults:MergeNode(node)
    return itemID, node
end

test('a linked buff without an icon recolours the item icon under its swipe', function()
    Reset()
    local itemID = LinkedColorItem()
    cdm:Rebuild()
    local frame = cdm:GetFrame(itemID)
    frame:Show()
    frame.previewing = true
    frame.previewAuraDuration = C_DurationUtil.CreateDuration()
    EXUI:GetModule('cdm-auras'):SyncPreview(frame)
    local tint
    for _, child in ipairs({ frame.PreviewSlots[1]:GetChildren() }) do
        if child:GetFrameLevel() == frame:GetFrameLevel() + 1 then
            tint = child
        end
    end
    assertNotNil(tint)
    local texture
    for _, region in ipairs({ tint:GetRegions() }) do
        texture = region:GetObjectType() == 'Texture' and region or texture
    end
    local r, g, b = texture:GetVertexColor()
    assertEquals('0 1 0', string.format('%d %d %d', r, g, b))
    assertEquals(frame.Texture:GetTexture(), texture:GetTexture())
    assertTrue(tint:GetFrameLevel() < frame.Cooldown:GetFrameLevel())
    assertTrue(frame.Cooldown:GetFrameLevel() < frame.BorderFrame:GetFrameLevel())
    frame.previewing = false
    EXUI:GetModule('cdm-auras'):SyncPreview(frame)
end)

test('linked buff icon colors stay with the bridge where a tinted copy would be wrong', function()
    Reset()
    local conditions = EXUI:GetModule('cdm-conditions')
    local _, node = LinkedColorItem()
    local rule = node.conditions[1]
    local function Channel()
        return conditions:Support(node, rule, 'iconColor')
    end
    assertEquals('slot', Channel())

    local other = { enable = true, checks = { { key = 'combat' } }, effects = { { type = 'iconColor', color = { r = 1, g = 0, b = 0, a = 1 } } } }
    node.conditions = { rule, other }
    assertEquals('slot', Channel())
    node.conditions = { other, rule }
    assertEquals('bridge', Channel())
    other.enable = false
    assertEquals('slot', Channel())
    other.enable = true
    other.effects = { { type = 'desaturate' } }
    assertEquals('bridge', Channel())

    node.conditions = { rule }
    rule.effects[2].color.a = 0.5
    assertEquals('bridge', Channel())
end)
