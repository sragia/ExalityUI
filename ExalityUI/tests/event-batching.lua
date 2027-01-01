local _, EXUI = ...

local cdm = EXUI:GetModule('cdm')
local data = EXUI:GetModule('cdm-data')
local element = EXUI:GetModule('cdm-element')
local batch = EXUI:GetModule('action-bars-cooldown-batch')
local apply = EXUI:GetModule('np-auras-apply')
local LAB = LibStub('LibActionButton-1.0')

local EVENT = 'ACTIONBAR_UPDATE_COOLDOWN'

local function SpellItem()
    local id, node = data:Create('item')
    node.source.type = 'spell'
    node.source.spellID = 853
    cdm:Rebuild()
    Mecha.AdvanceTime(0.1)
    return cdm:GetFrame(id), id
end

test('many events in a frame refresh an item once', function()
    local frame = SpellItem()
    local refresh, count = element.Refresh, 0
    element.Refresh = function(self, refreshed, ...)
        if refreshed == frame then
            count = count + 1
        end
        return refresh(self, refreshed, ...)
    end
    for _ = 1, 8 do
        cdm:OnItemEvent(frame, 'SPELL_UPDATE_COOLDOWN')
    end
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_USABLE')
    local duringEvents = count
    Mecha.AdvanceTime(0.1)
    element.Refresh = refresh
    assertEquals(0, duringEvents)
    assertEquals(1, count)
end)

test('the global cooldown flag is read during the event, not at the refresh', function()
    local frame = SpellItem()
    local original, onGCD = C_Spell.GetSpellCooldown, true
    C_Spell.GetSpellCooldown = function()
        return { startTime = GetTime(), duration = 1.5, isEnabled = true, isActive = true, modRate = 1, isOnGCD = onGCD }
    end
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_COOLDOWN')
    onGCD = false
    cdm:RefreshQueuedItems()
    local afterEvent, cooldownAfterEvent = frame.state.isOnGCD, frame.state.onCooldown
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_USABLE')
    cdm:RefreshQueuedItems()
    local afterOther = frame.state.isOnGCD
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_COOLDOWN')
    cdm:RefreshQueuedItems()
    local afterNext, cooldownAfterNext = frame.state.isOnGCD, frame.state.onCooldown
    C_Spell.GetSpellCooldown = original
    assertTrue(afterEvent)
    assertFalse(cooldownAfterEvent)
    assertTrue(afterOther)
    assertFalse(afterNext)
    assertTrue(cooldownAfterNext)
end)

test('an item deleted after its event is not refreshed', function()
    local frame, id = SpellItem()
    cdm:OnItemEvent(frame, 'SPELL_UPDATE_COOLDOWN')
    data:Delete(id)
    cdm:Rebuild()
    cdm:RefreshQueuedItems()
    assertNil(cdm:GetFrame(id))
end)

test('action button cooldowns update once per frame, and go back to the library when switched off', function()
    batch:Detach()
    LAB.eventFrame:RegisterEvent(EVENT)
    batch:Attach()
    assertFalse(LAB.eventFrame:IsEventRegistered(EVENT))
    local handler, count = LAB.eventFrame:GetScript('OnEvent'), 0
    LAB.eventFrame:SetScript('OnEvent', function(self, event, ...)
        if event == EVENT then
            count = count + 1
        end
        if handler then
            return handler(self, event, ...)
        end
    end)
    local listener
    for _, frame in ipairs({ GetFramesRegisteredForEvent(EVENT) }) do
        if frame:GetScript('OnEvent') == frame.Show then
            listener = frame
        end
    end
    assertNotNil(listener)
    for _ = 1, 5 do
        listener:GetScript('OnEvent')(listener, EVENT)
    end
    Mecha.AdvanceTime(0.1)
    LAB.eventFrame:SetScript('OnEvent', handler)
    assertEquals(1, count)
    batch:Detach()
    assertTrue(LAB.eventFrame:IsEventRegistered(EVENT))
    batch:Attach()
end)

test('prewarmed nameplate containers leave out the nameplates that have theirs', function()
    local plates = apply.plateFrames
    apply.plateFrames = {
        [{ NPAuraContainers = { display = { _exuiHardSig = 'a' } } }] = true,
        [{ NPAuraContainers = { display = { _exuiHardSig = 'old' } } }] = true,
        [{ NPAuraContainers = {} }] = true,
        [{}] = true,
    }
    local count = apply:CountPlateContainers('display', 'a')
    apply.plateFrames = plates
    assertEquals(1, count)
end)
