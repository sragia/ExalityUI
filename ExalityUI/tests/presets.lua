local _, EXUI = ...

local onboarding = EXUI:GetModule('onboarding')
local presets = EXUI:GetModule('onboarding-presets')
local layout = EXUI:GetModule('onboarding-layout')
local wizard = EXUI:GetModule('onboarding-wizard')
local steps = EXUI:GetModule('onboarding-steps')
local data = EXUI:GetModule('data')

local function Open(id, healer)
    onboarding.Reload = function() end
    data.data.onboardingDone = false
    wizard:Show()
    wizard:ShowPage('presets', 1)
    wizard.presetID, wizard.presetHealer = id, healer
    wizard:RefreshPresets()
    Mecha.AdvanceTime(0.4)
end

-- What it puts on screen beside its frame, such as a portrait or cast bar
local function Edges(piece)
    local cover, scale = piece.cover or {}, piece.scale
    return piece.x - (piece.width / 2 + (cover.left or 0)) * scale, piece.x + (piece.width / 2 + (cover.right or 0)) * scale,
        piece.y - (piece.height / 2 + (cover.bottom or 0)) * scale, piece.y + (piece.height / 2 + (cover.top or 0)) * scale
end

test('preset pieces stay on screen and apart on every screen', function()
    local problems = {}
    for _, preset in ipairs(presets:List()) do
        for _, healer in ipairs({ false, true }) do
            Open(preset.id, healer)
            local context = CopyTable(wizard.context)
            for _, screen in ipairs({ { 1920, 1080 }, { 1728, 1080 }, { 3440, 1440 }, { 5120, 1440 }, { 1280, 720 } }) do
                context.width, context.height = screen[1], screen[2]
                for _, group in ipairs({ 'solo', 'party', 'raid', 'raid40' }) do
                    local pieces = layout:Build(wizard.pending.choices, context, group)
                    for index, a in ipairs(pieces) do
                        local left, right, bottom, top = Edges(a)
                        local name = string.format('%s %s %dx%d %s %s', preset.id, tostring(healer), screen[1], screen[2], group, a.id)
                        if math.max(-left, right) > screen[1] / 2 + 1 or math.max(-bottom, top) > screen[2] / 2 + 1 then
                            table.insert(problems, name .. ' off screen')
                        end
                        for other = index + 1, #pieces do
                            local b = pieces[other]
                            local x = (a.width * a.scale + b.width * b.scale) / 2 - math.abs(a.x - b.x)
                            local y = (a.height * a.scale + b.height * b.scale) / 2 - math.abs(a.y - b.y)
                            if math.min(x, y) > 3 * a.scale then
                                table.insert(problems, name .. ' / ' .. b.id)
                            end
                        end
                    end
                end
            end
        end
    end
    assert(#problems == 0, table.concat(problems, '\n'))
end)

test('every preset has its pictures and can be finished', function()
    for _, preset in ipairs(presets:List()) do
        Open(preset.id, false)
        assert(wizard.pages.presets.picture:IsShown())
        wizard:Next()
        assert(wizard.stepIndex == #steps.LIST, 'not on the last step')
        local expected = wizard.context.cooldowns.spells and 'always' or preset.choices.barVisibility or 'always'
        wizard:Finish()
        assert(data.data.onboardingDone)
        local bars = EXUI:GetModule('action-bars'):GetDB().bars
        assert(bars.bar1.visibility == expected)
        local bags = EXUI:GetModule('onboarding-features'):Get('bags')
        assert(bags.get() == (preset.off == nil), preset.id .. ' bags')
    end
end)

test('a preset can be adjusted, and Back returns to the presets', function()
    Open('classic', false)
    wizard:UsePreset(1)
    assert(wizard.stepIndex == 1 and wizard.pending.choices.minimap == 'circle')
    wizard:Back()
    assert(wizard.pageID == 'presets' and wizard.presetID == 'classic')
    wizard:Back()
    assert(wizard.pageID == 'welcome')
    wizard:StartMode('guided')
    assert(wizard.pending.choices.minimap == 'square', 'the preset leaked into the guided setup')
    wizard.window:HideWindow()
end)

test('healers get their group in the middle with every preset', function()
    for _, preset in ipairs(presets:List()) do
        Open(preset.id, true)
        for _, piece in ipairs(layout:Build(wizard.pending.choices, wizard.context, 'party')) do
            if piece.id == 'party' then
                assert(math.abs(piece.x) < 1, preset.id)
            end
        end
        wizard.window:HideWindow()
    end
end)

test('changes made after picking a preset survive Back', function()
    Open('clean', false)
    wizard:Next()
    wizard:GoToStep(3, -1)
    wizard:Change(function(pending) pending.choices.minimapSize = 300 end)
    wizard:GoToStep(#steps.LIST, 1)
    wizard:Back()
    assert(wizard.stepIndex == #steps.LIST - 1 and wizard.pending.choices.minimapSize == 300)
    wizard:GoToStep(1, -1)
    wizard:Back()
    assert(wizard.pageID == 'presets')
    wizard.window:HideWindow()
end)

test('action bars stay visible for characters without cooldown data', function()
    local apply = EXUI:GetModule('onboarding-apply')
    local original = apply.GetViewerLists
    apply.GetViewerLists = function() return nil end
    Open('clean', false)
    local visibility = wizard.pending.choices.barVisibility
    apply.GetViewerLists = original
    wizard.window:HideWindow()
    assert(visibility == 'always', visibility)
end)
