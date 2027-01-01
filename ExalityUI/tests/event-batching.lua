local _, EXUI = ...

local cdm = EXUI:GetModule('cdm')
local data = EXUI:GetModule('cdm-data')
local element = EXUI:GetModule('cdm-element')
local batch = EXUI:GetModule('action-bars-cooldown-batch')
local barMod = EXUI:GetModule('action-bars-bar')
local apply = EXUI:GetModule('np-auras-apply')
local LAB = LibStub('LibActionButton-1.0')

local EVENT = 'ACTIONBAR_UPDATE_COOLDOWN'

local function SpellItem(spellID)
    local id, node = data:Create('item')
    node.source.type = 'spell'
    node.source.spellID = spellID or 853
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

-- Whether the event makes the item refresh.
local function Refreshes(frame, event, ...)
    cdm:RefreshQueuedItems()
    local refresh, refreshed = element.Refresh, false
    element.Refresh = function(self, target, ...)
        refreshed = refreshed or target == frame
        return refresh(self, target, ...)
    end
    cdm:OnItemEvent(frame, event, ...)
    cdm:RefreshQueuedItems()
    element.Refresh = refresh
    return refreshed
end

test('cooldown events only refresh the items they are about', function()
    local frame = SpellItem()
    local original, override = C_Spell.GetOverrideSpell, nil
    C_Spell.GetOverrideSpell = function(spellID)
        return spellID == 853 and override or spellID
    end
    local event, gcd = 'SPELL_UPDATE_COOLDOWN', Constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY
    local results = {
        unrelated = Refreshes(frame, event, 111, nil, nil, nil),
        all = Refreshes(frame, event),
        own = Refreshes(frame, event, 853),
        base = Refreshes(frame, event, 222, 853),
        gcd = Refreshes(frame, event, 111, nil, nil, gcd),
    }
    override = 333
    results.newOverride = Refreshes(frame, event, 111)
    results.override = Refreshes(frame, event, 333)
    override = nil
    results.removedOverride = Refreshes(frame, event, 333)
    results.unrelatedAfter = Refreshes(frame, event, 333)
    C_Spell.GetOverrideSpell = original
    assertFalse(results.unrelated)
    assertTrue(results.all)
    assertTrue(results.own)
    assertTrue(results.base)
    assertTrue(results.gcd)
    assertTrue(results.newOverride)
    assertTrue(results.override)
    assertTrue(results.removedOverride)
    assertFalse(results.unrelatedAfter)
end)

test('usable events only refresh an item when its usability changed', function()
    local frame = SpellItem()
    local original, usable = C_Spell.IsSpellUsable, true
    C_Spell.IsSpellUsable = function()
        return usable, false
    end
    Refreshes(frame, 'SPELL_UPDATE_CHARGES')
    local same = Refreshes(frame, 'SPELL_UPDATE_USABLE')
    usable = false
    local changed = Refreshes(frame, 'SPELL_UPDATE_USABLE')
    local state = frame.state.usable
    C_Spell.IsSpellUsable = original
    assertFalse(same)
    assertTrue(changed)
    assertFalse(state)
end)

test('an item without a spell ignores cooldown and usable events', function()
    local frame = SpellItem('')
    local original, asked = C_Spell.IsSpellUsable, false
    C_Spell.IsSpellUsable = function()
        asked = true
        return true, false
    end
    local cooldown = Refreshes(frame, 'SPELL_UPDATE_COOLDOWN', 111)
    local usable = Refreshes(frame, 'SPELL_UPDATE_USABLE')
    C_Spell.IsSpellUsable = original
    assertFalse(cooldown)
    assertFalse(usable)
    assertFalse(asked)
end)

local function FindListener()
    for _, frame in ipairs({ GetFramesRegisteredForEvent(EVENT) }) do
        if frame:GetScript('OnEvent') == frame.Show then
            return frame
        end
    end
end

-- Real bar with fake buttons, so the test decides what the library knows and what can be seen.
local function WithButtons(run)
    local bar = CreateFrame('Frame', nil, UIParent)
    local counts, saved = {}, {}
    local function Button(name, barId, parent)
        local button = CreateFrame('Frame', nil, parent)
        button.exuiBarId = barId
        counts[name] = 0
        button.UpdateAlpha = function()
            counts[name] = counts[name] + 1
        end
        LAB.actionButtons[button] = true
        return button
    end
    for button in pairs(LAB.actionButtons) do
        saved[button] = true
    end
    wipe(LAB.actionButtons)
    bar.buttons = { Button('bar', 'test', bar) }
    local other = Button('other', nil, UIParent)
    barMod.instances.test = bar
    local ok, err = pcall(run, bar, other, counts)
    barMod.instances.test = nil
    wipe(LAB.actionButtons)
    for button in pairs(saved) do
        LAB.actionButtons[button] = true
    end
    if not ok then
        error(err, 0)
    end
end

local function SendCooldowns(times)
    local listener = FindListener()
    for _ = 1, times do
        listener:GetScript('OnEvent')(listener, EVENT)
    end
    Mecha.AdvanceTime(0.1)
end

test('action button cooldowns update once per frame, and go back to the library when switched off', function()
    batch:Detach()
    LAB.eventFrame:RegisterEvent(EVENT)
    batch:Attach()
    assertFalse(LAB.eventFrame:IsEventRegistered(EVENT))
    assertNotNil(FindListener())
    WithButtons(function(_, _, counts)
        SendCooldowns(5)
        assertEquals(1, counts.bar)
        assertEquals(1, counts.other)
    end)
    batch:Detach()
    assertTrue(LAB.eventFrame:IsEventRegistered(EVENT))
    batch:Attach()
end)

test('buttons that cannot be seen are skipped, and a faded bar catches up when it appears', function()
    LAB.eventFrame:RegisterEvent(EVENT)
    batch:Attach()
    WithButtons(function(bar, other, counts)
        bar:SetAlpha(0)
        other:Hide()
        SendCooldowns(1)
        assertEquals(0, counts.bar)
        assertEquals(0, counts.other)
        batch:UpdateBar(bar)
        assertEquals(0, counts.bar)
        bar:SetAlpha(1)
        batch:UpdateBar(bar)
        batch:UpdateBar(bar)
        assertEquals(1, counts.bar)
    end)
end)

test('bars catch up through their own alpha changes', function()
    local bar = barMod:Create('bar8', EXUI:GetModule('action-bars'):EnsureDB())
    assertNotNil(bar)
    local updateBar, updated = batch.UpdateBar, nil
    batch.UpdateBar = function(_, frame)
        updated = frame
    end
    bar:SetAlpha(bar:GetAlpha())
    batch.UpdateBar = updateBar
    barMod:Destroy('bar8')
    assertEquals(bar, updated)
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
