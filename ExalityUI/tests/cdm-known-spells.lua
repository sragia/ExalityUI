local _, EXUI = ...

local data = EXUI:GetModule('cdm-data')
local cdm = EXUI:GetModule('cdm')
local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')

local TALENT, BASELINE, OTHER = 642, 853, 633

-- 'player' or 'pet' by spell ID
local book = {}
C_SpellBook.IsSpellKnownOrInSpellBook = function(spellID, bank)
    return book[spellID] == (bank == Enum.SpellBookSpellBank.Pet and 'pet' or 'player')
end

local function Learn(spellID, bank)
    book[spellID] = bank
    cdm:OnModuleEvent('SPELLS_CHANGED')
end

local function Item(groupID, spellID)
    local id, node = data:Create('item', groupID)
    node.source.spellID = spellID
    return id, node
end

local function Setup()
    Mecha.LeaveCombat()
    controller:SetSelectedModule('Minimap')
    wipe(data:GetNodes())
    book = { [BASELINE] = 'player', [OTHER] = 'player' }
    local groupID = data:Create('group')
    local first = Item(groupID, BASELINE)
    local talent, node = Item(groupID, TALENT)
    local last = Item(groupID, OTHER)
    cdm:Rebuild()
    return groupID, first, talent, last, node
end

test('a talent that is not taken has no icon and no gap', function()
    local groupID, first, talent, last = Setup()
    assertNil(cdm:GetFrame(talent))
    local width = cdm:GetFrame(groupID):GetWidth()
    local distance = cdm:GetFrame(last):GetLeft() - cdm:GetFrame(first):GetLeft()

    Learn(TALENT, 'player')
    assertNotNil(cdm:GetFrame(talent))
    assertTrue(cdm:GetFrame(groupID):GetWidth() > width)
    assertTrue(cdm:GetFrame(last):GetLeft() - cdm:GetFrame(first):GetLeft() > distance + 1)

    Learn(TALENT, nil)
    assertNil(cdm:GetFrame(talent))
    assertTrue(math.abs(cdm:GetFrame(groupID):GetWidth() - width) < 0.1)
end)

test('the option keeps unknown spells, and items and auras are never checked', function()
    local _, _, talent, _, node = Setup()
    node.source.onlyKnown = false
    cdm:Rebuild()
    assertNotNil(cdm:GetFrame(talent))

    node.source.onlyKnown = true
    node.source.type, node.source.slot = 'equipment', 13
    cdm:Rebuild()
    assertNotNil(cdm:GetFrame(talent))
end)

test('pet spells and replaced spells count as known', function()
    local _, _, talent = Setup()
    Learn(TALENT, 'pet')
    assertNotNil(cdm:GetFrame(talent))
    Learn(TALENT, nil)
    assertNil(cdm:GetFrame(talent))

    local original = C_Spell.GetOverrideSpell
    C_Spell.GetOverrideSpell = function(spellID) return spellID == TALENT and 31884 or spellID end
    Learn(31884, 'player')
    C_Spell.GetOverrideSpell = original
    assertNotNil(cdm:GetFrame(talent))
end)

test('spells lost in combat stay until it ends, new ones show at once', function()
    local _, _, talent = Setup()
    Mecha.EnterCombat()
    Learn(TALENT, 'player')
    assertNotNil(cdm:GetFrame(talent))
    Learn(TALENT, nil)
    cdm:Rebuild()
    assertNotNil(cdm:GetFrame(talent))
    Mecha.LeaveCombat()
    Mecha.AdvanceTime(0.1)
    assertNil(cdm:GetFrame(talent))
end)

test('nothing is rebuilt when the known spells stay the same', function()
    Setup()
    local rebuilds, original = 0, cdm.Rebuild
    cdm.Rebuild = function(...)
        rebuilds = rebuilds + 1
        return original(...)
    end
    cdm:OnModuleEvent('SPELLS_CHANGED')
    cdm:OnModuleEvent('SPELLS_CHANGED')
    cdm.Rebuild = original
    assertEquals(0, rebuilds)
end)

test('an unknown spell shows with a notice while its page is open', function()
    local groupID, _, talent = Setup()
    main:Show()
    fields:OpenPage('Cooldown Manager', 'general', talent)
    Mecha.AdvanceTime(0.5)
    assertNotNil(cdm:GetFrame(talent))

    local function HasNotice()
        for _, field in ipairs(cdm:GetOptions('general', talent)) do
            if field.name == 'unknownSpellNotice' then
                return true
            end
        end
        return false
    end
    assertTrue(HasNotice())

    local refreshes, original = 0, cdm.RefreshOpenOptions
    cdm.RefreshOpenOptions = function(...)
        refreshes = refreshes + 1
        return original(...)
    end
    cdm:Rebuild()
    wipe(cdm.knownSpells)
    cdm:GetWanted()
    Learn(TALENT, 'player')
    cdm.RefreshOpenOptions = original
    assertEquals(1, refreshes)
    assertFalse(HasNotice())
    Learn(TALENT, nil)

    fields:OpenPage('Cooldown Manager', 'general', groupID)
    Mecha.AdvanceTime(0.5)
    assertNil(cdm:GetFrame(talent))
    main.window:Hide()
end)

test('items saved before the option existed hide too', function()
    local _, _, talent, _, node = Setup()
    node.source.onlyKnown = nil
    data:GetDB().__version = 14
    cdm:Rebuild()
    assertNil(cdm:GetFrame(talent))
end)
