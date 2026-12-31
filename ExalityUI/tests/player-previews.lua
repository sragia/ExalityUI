local _, EXUI = ...

local core = EXUI:GetModule('uf-core')

test('player element previews still work after the frame was force shown', function()
    local frame = core.frames.player
    for _, key in ipairs({ 'raidTargetIndicatorEnable', 'combatIndicatorEnable', 'castbarEnable', 'dispelOverlayEnable' }) do
        core:UpdateValueForUnit('player', key, true)
    end
    core:UpdateFrameForUnit('player')
    local regions = {
        markericon = frame.RaidTargetIndicator,
        combatindicator = frame.CombatIndicator,
        castbar = frame.Castbar,
        dispeloverlay = frame.DispelOverlay,
    }
    core:ForceShow('player')
    core:UnforceAll()
    for element, region in pairs(regions) do
        core:SetElementPreview('player', element, true)
        assertTrue(region:IsShown(), element .. ' shows')
        core:SetElementPreview('player', element, false)
        assertFalse(region:IsShown(), element .. ' hides')
    end
end)

test('leaving a preview ends the element previews of the frame', function()
    core:ForceShow('target')
    core:SetElementPreview('target', 'castbar', true)
    local frame = core.frames.target
    assertTrue(frame:IsElementPreviewEnabled('castbar'))
    core:Unforce('target')
    assertFalse(frame:IsElementPreviewEnabled('castbar'))
    assertFalse(frame.Castbar:IsShown())
end)
