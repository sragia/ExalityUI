local _, EXUI = ...

local layout = EXUI:GetModule('onboarding-layout')
local onboarding = EXUI:GetModule('onboarding')
local wizard = EXUI:GetModule('onboarding-wizard')
local steps = EXUI:GetModule('onboarding-steps')
local data = EXUI:GetModule('data')

local function Icons(count)
    local icons = {}
    for index = 1, count do
        icons[index] = 136081
    end
    return icons
end

local function Context(width, height)
    local everything = setmetatable({}, { __index = function() return true end })
    return {
        width = width,
        height = height,
        features = everything,
        units = everything,
        cooldowns = { essential = Icons(8), utility = Icons(7), buffs = Icons(4), bars = Icons(2) },
        points = 5,
        stance = true,
        petBar = false,
    }
end

-- Overlap depth of two pieces, 0 when they are apart
local function Overlap(a, b)
    local x = (a.width * a.scale + b.width * b.scale) / 2 - math.abs(a.x - b.x)
    local y = (a.height * a.scale + b.height * b.scale) / 2 - math.abs(a.y - b.y)
    return math.min(x, y)
end

local SCREENS = { { 1920, 1080 }, { 1728, 1080 }, { 3440, 1440 }, { 1024, 768 } }

local function EachLayout(wide, callback)
    for _, preset in pairs(layout.PRESETS) do
        for _, frames in ipairs({ 'beside', 'below', 'wide', 'corner' }) do
            for _, bars in ipairs({ 'stack', 'blocks', 'sides' }) do
                for _, corner in ipairs({ 'TOPRIGHT', 'BOTTOMLEFT' }) do
                    for _, group in ipairs({ 'left', 'center' }) do
                        local choices = layout:NewChoices()
                        for key, value in pairs(preset) do
                            choices[key] = value
                        end
                        choices.frames, choices.bars, choices.corner, choices.group = frames, bars, corner, group
                        -- A 4:3 screen has no room for frames next to a minimap with the chat on top.
                        if wide or corner == 'TOPRIGHT' then
                            callback(choices, string.format('%s %s %s %s %s', preset.layout, frames, bars, corner, group))
                        end
                    end
                end
            end
        end
    end
end

local function CheckOverlaps(size, extra, character)
    local problems, checked = {}, 0
    for _, screen in ipairs(SCREENS) do
        local context = Context(screen[1], screen[2])
        context.size = math.min(size, layout:GetMaxSize(screen[1], screen[2]))
        for key, value in pairs(character or {}) do
            context[key] = value
        end
        EachLayout(screen[1] / screen[2] > 1.5, function(choices, name)
            for key, value in pairs(extra) do
                choices[key] = value
            end
            for _, group in ipairs({ 'party', 'raid', 'raid40' }) do
                checked = checked + 1
                local pieces = layout:Build(choices, context, group)
                for index, a in ipairs(pieces) do
                    if math.abs(a.x) + a.width * a.scale / 2 > screen[1] / 2 + 1
                        or math.abs(a.y) + a.height * a.scale / 2 > screen[2] / 2 + 1 then
                        problems[#problems + 1] = string.format('%dx%d %s %s: %s off screen', screen[1], screen[2], name, group, a.id)
                    end
                    for other = index + 1, #pieces do
                        local b = pieces[other]
                        if Overlap(a, b) > 3 * a.scale then
                            problems[#problems + 1] = string.format('%dx%d %s %s: %s / %s %d', screen[1], screen[2], name,
                                group, a.id, b.id, Overlap(a, b))
                        end
                    end
                end
            end
        end)
    end
    local list = {}
    for index = 1, math.min(#problems, 60) do
        list[index] = problems[math.ceil(index * #problems / math.min(#problems, 60))]
    end
    assert(#problems == 0, #problems .. ' of ' .. checked .. '\n' .. table.concat(list, '\n'))
end

test('setup layouts stay on screen and do not overlap', function()
    CheckOverlaps(1, {})
end)

test('setup layouts with everything on do not overlap', function()
    CheckOverlaps(1, { portrait = true, infoPlace = 'top', meters = 'two' })
end)

test('setup layouts do not overlap for a class with stances and a pet', function()
    CheckOverlaps(1, { meters = 'two' }, { petBar = true })
end)

test('setup layouts at another size do not overlap', function()
    CheckOverlaps(1.1, { infoPlace = 'bottom', xpBar = 'bottom' })
    CheckOverlaps(0.8, { portrait = true, meters = 'two' })
end)

test('the same layout has the same proportions on every 16:9 screen', function()
    local small = layout:Build(layout:NewChoices(), Context(1280, 720), 'party')
    local large = layout:Build(layout:NewChoices(), Context(2560, 1440), 'party')
    for index, piece in ipairs(small) do
        assert(math.abs(piece.x * 2 - large[index].x) < 0.01 and math.abs(piece.scale * 2 - large[index].scale) < 0.01, piece.id)
    end
end)

local function StartGuided()
    onboarding.Reload = function() end
    wizard:Show()
    wizard:StartMode('guided')
    Mecha.AdvanceTime(0.5)
end

local function CountDisplays()
    local core, count = EXUI:GetModule('resource-displays-core'), 0
    for id, display in pairs(core:GetDB()) do
        count = count + (core:IsDisplayEntry(id, display) and 1 or 0)
    end
    return count
end

local function CountEntries(entries)
    local count = 0
    for _ in pairs(entries) do
        count = count + 1
    end
    return count
end

local function FindGroups()
    local cdm, found = EXUI:GetModule('cdm-data'), {}
    for id, node in pairs(cdm:GetNodes()) do
        if node.kind == 'group' then
            found[node.fill] = { id = id, node = node, items = #cdm:GetContents(id) }
        end
    end
    return found
end

test('every setup step shows and a choice can be undone', function()
    data.data.onboardingDone = false
    StartGuided()
    for index = 1, #steps.LIST do
        wizard:GoToStep(index, 1)
        Mecha.AdvanceTime(0.4)
        assert(wizard.stepPages[index]:GetHeight() > 40, steps.LIST[index].id .. ' is empty')
    end
    local before = wizard.pending.choices.minimap
    wizard:Change(function(pending) pending.choices.minimap = 'circle' end)
    assert(wizard.pending.choices.minimap == 'circle')
    wizard:Undo()
    assert(wizard.pending.choices.minimap == before)
    wizard.window:HideWindow()
end)

test('class resource choices follow the specialization', function()
    local apply = EXUI:GetModule('onboarding-apply')
    local original = apply.GetClassResource
    local resourceStep
    for index, step in ipairs(steps.LIST) do
        if step.id == 'resources' then
            resourceStep = index
        end
    end
    data.data.onboardingDone = false
    StartGuided()
    local summary = steps.LIST[resourceStep].summary
    wizard:Change(function(pending) pending.choices.resource = 'points' end)
    apply.GetClassResource = function() return { resource = 'Chi', count = 5, keys = 'chi' } end
    local withResource = summary()
    apply.GetClassResource = function() return nil end
    local without = summary()
    apply.GetClassResource = original
    wizard.window:HideWindow()
    local power = apply:GetResourceNames()
    assertEquals(power .. ' and Chi', withResource)
    assertEquals(power, without)
end)

test('a first setup saves into the current profile and can run again', function()
    data.data.onboardingDone = false
    local profile = data:GetCurrentProfile()
    StartGuided()
    assert(wizard.pending.saveTo == 'current')
    local newInstall = data.isNewInstall
    data.isNewInstall = false
    assert(onboarding:GetBackupProfileName(wizard.pending), 'no backup after an earlier session')
    data.isNewInstall = true
    assert(not onboarding:GetBackupProfileName(wizard.pending), 'backup of an untouched profile')
    data.isNewInstall = newInstall
    wizard:Change(function(pending)
        pending.choices.frames = 'wide'
        pending.choices.group = 'center'
        pending.choices.raid = 'rows'
        pending.choices.scaled.player = 1.2
        pending.choices.bars = 'sides'
    end)
    local target
    for _, piece in ipairs(layout:Build(wizard.pending.choices, wizard.context, 'solo')) do
        if piece.id == 'target' then
            target = piece
        end
    end
    wizard:Finish()
    assert(data:GetCurrentProfile() == profile, 'moved to another profile')
    assert(data.data.onboardingDone and data.data.openEditMode)

    local uf = EXUI:GetModule('uf-core')
    assert(math.abs(uf:GetValueForUnit('target', 'positionXOff') - target.x) <= 1)
    assert(uf:GetValueForUnit('player', 'sizeWidth') > uf:GetValueForUnit('target', 'sizeWidth'))
    assert(uf:GetValueForUnit('party', 'growDirection') == 'RIGHT')
    assert(uf:GetValueForUnit('raid', 'groupDirection') == 'DOWN')
    local bars = EXUI:GetModule('action-bars'):GetDB()
    assert(bars.enable and bars.bars.bar3.enable and not bars.bars.bar4.enable)

    local resources, auras = CountDisplays(), CountEntries(EXUI:GetModule('aura-displays'):GetDB().displays)
    assert(resources > 3 and auras == 3 and FindGroups().essential, resources .. ' ' .. auras)

    StartGuided()
    wizard.pending.saveTo = 'current'
    wizard:Finish()
    assert(CountDisplays() == resources)
    assert(CountEntries(EXUI:GetModule('aura-displays'):GetDB().displays) == auras)
    assert(data:HasProfile(profile .. ' (before setup)'), 'no backup')
end)

test('later setups go to a new profile unless changed', function()
    data.data.onboardingDone = true
    local profile = data:GetCurrentProfile()
    local uf = EXUI:GetModule('uf-core')
    uf:UpdateValueForUnit('player', 'positionXOff', 123)
    StartGuided()
    assert(wizard.pending.saveTo == 'new')
    local name = onboarding:GetNewProfileName()
    wizard:Finish()
    assert(data:GetCurrentProfile() == name and name ~= profile)
    assert(uf:GetValueForUnit('player', 'positionXOff') ~= 123)
    data:SetCurrentProfile(profile)
    assert(uf:GetValueForUnit('player', 'positionXOff') == 123, 'the old profile changed')
end)

test('the micro menu lands where the preview shows it on a scaled screen', function()
    data.data.onboardingDone = false
    StartGuided()
    wizard:Change(function(pending)
        pending.uiScale = 768 / 1440
        pending.choices.scaled.menu = 1.2
    end)
    local menu
    for _, piece in ipairs(layout:Build(wizard.pending.choices, wizard.context, 'solo')) do
        if piece.id == 'menu' then
            menu = piece
        end
    end
    local x, y = layout:GetOffsets(menu, wizard.context, 'BOTTOMRIGHT')
    wizard:Finish()
    data:SetDataByKey('uiScale', nil)
    local config = EXUI:GetModule('action-bars'):GetDB().microMenu
    assert(config.scale > 1.3)
    assert(math.abs(config.xOffset * config.scale - x) < 1 and math.abs(config.yOffset * config.scale - y) < 1)
end)

test('a setup starts from an empty profile', function()
    local uf = EXUI:GetModule('uf-core')
    EXUI:GetModule('cdm-data'):Create('group')
    EXUI:GetModule('resource-displays-core'):CreateNewDisplay('Mana')
    uf:UpdateValueForUnit('player', 'healthFontSize', 31)
    data:SetDataByKey('data-brokers', { old = { brokerName = 'EXUI: FPS' } })
    local styles = EXUI:GetModule('styles')
    data.data.onboardingDone = false
    StartGuided()
    wizard:Finish()
    assert(uf:GetValueForUnit('player', 'healthFontSize') ~= 31)
    assert(CountEntries(data:GetDataByKey('data-brokers') or {}) == 0, 'data brokers were kept')
    for _, group in pairs(FindGroups()) do
        assert(group.node.fill, 'an old cooldown group was kept')
    end
end)

test('resource bars cover every class, one shows at a time', function()
    local core = EXUI:GetModule('resource-displays-core')
    local apply = EXUI:GetModule('onboarding-apply')
    data.data.onboardingDone = false
    StartGuided()
    wizard:Change(function(pending) pending.choices.resource = 'points' end)
    wizard:Finish()
    core:InitFrames()
    local found, active = {}, 0
    for id, display in pairs(core:GetDB()) do
        if core:IsDisplayEntry(id, display) then
            assert(not found[display.resourceType], display.resourceType .. ' twice')
            found[display.resourceType] = display
            local isPrimary = tContains(apply:GetPrimaryResources(), display.resourceType)
            local frame = core.frames[id]
            if isPrimary and frame and frame:IsActive() then
                active = active + 1
            end
        end
    end
    assert(active == 1, active .. ' active bars')
    for _, resourceType in ipairs(apply:GetPrimaryResources()) do
        assert(found[resourceType], resourceType)
    end
    for _, entry in ipairs(apply:GetClassResources()) do
        assert(found[entry.resource] and #found[entry.resource].loadClasses > 0, entry.resource)
    end
    if EXUI.IsRetail() then
        assertEquals('Monk', found.Stagger.loadClasses[1])
        assertEquals(EXUI:GetModule('cdm-data'):GetSpecName(268), found.Stagger.loadSpecs[1])
        assertTrue(found.Stagger.loadSpecs[1] ~= found.Chi.loadSpecs[1])
    end
end)

test('only the class resource: characters without one keep their bar', function()
    if EXUI.IsForever() then
        return
    end
    local core, conditions = EXUI:GetModule('resource-displays-core'), EXUI:GetModule('resource-displays-load-conditions')
    data.data.onboardingDone = false
    StartGuided()
    wizard:Change(function(pending) pending.choices.resource = 'class' end)
    local shown = 0
    for _, piece in ipairs(layout:Build(wizard.pending.choices, wizard.context, 'solo')) do
        shown = shown + ((piece.id == 'points' or piece.id == 'resource') and 1 or 0)
    end
    assertEquals(1, shown)
    wizard:Finish()
    local getClass, matchesSpec = conditions.GetPlayerClassName, conditions.MatchesSpec
    local class, spec
    conditions.GetPlayerClassName = function() return class end
    conditions.MatchesSpec = function(_, specs) return not specs or #specs == 0 or tContains(specs, spec) end
    local function Loads(className, specID, resourceType)
        class, spec = className, EXUI:GetModule('cdm-data'):GetSpecName(specID)
        for id, display in pairs(core:GetDB()) do
            if core:IsDisplayEntry(id, display) and display.resourceType == resourceType and conditions:ShouldLoad(display) then
                return true
            end
        end
        return false
    end
    local wanted = {
        { 'Paladin', 66, 'Holy Power', 'Mana' },
        { 'Monk', 268, 'Stagger', 'Energy' },
        { 'Monk', 270, 'Mana', 'Chi' },
        { 'Shaman', 263, 'Maelstrom', 'Mana' },
        { 'Shaman', 264, 'Mana', 'Maelstrom' },
        { 'Shaman', 262, 'Maelstrom Power', 'Mana' },
        { 'Demon Hunter', 577, 'Fury', 'Soul Fragments (Devourer)' },
        { 'Demon Hunter', 1480, 'Soul Fragments (Devourer)', 'Fury' },
        { 'Death Knight', 250, 'DK Runes', 'Runic Power' },
        { 'Warrior', 71, 'Rage', 'Mana' },
        { 'Mage', 64, 'Mana', 'Holy Power' },
    }
    local problems = {}
    for _, case in ipairs(wanted) do
        if not Loads(case[1], case[2], case[3]) or Loads(case[1], case[2], case[4]) then
            table.insert(problems, case[1] .. ' ' .. case[2])
        end
    end
    conditions.GetPlayerClassName, conditions.MatchesSpec = getClass, matchesSpec
    assertEquals('', table.concat(problems, ', '))
end)

test('meters, info texts, nameplates and frame details are saved', function()
    local meters = EXUI:GetModule('damage-meters')
    data.data.onboardingDone = false
    StartGuided()
    wizard:Change(function(pending)
        local choices = pending.choices
        choices.meters, choices.infoPlace, choices.plateColor, choices.portrait = 'two', 'bottom', 'health', true
        choices.healthText = 'percent'
    end)
    wizard:Finish()
    if EXUI:GetModule('onboarding-features'):Get('damageMeters') then
        local windows = {}
        for id, entry in pairs(meters:GetBaseDB()) do
            if meters:IsWindowEntry(id, entry) then
                windows[#windows + 1] = entry
            end
        end
        assert(#windows == 2, #windows .. ' meters')
        assert(windows[1].damageMeterType ~= windows[2].damageMeterType)
        local apart = math.abs(windows[1].XOff - windows[2].XOff) >= windows[1].width
            or math.abs(windows[1].YOff - windows[2].YOff) >= windows[1].height
        assert(apart, 'the meters overlap')
    end
    local names = {}
    for _, entry in pairs(data:GetDataByKey('data-brokers')) do
        names[entry.brokerName] = entry
    end
    assert(names['EXUI: FPS'].XOff < names['EXUI: Clock'].XOff and names['EXUI: Clock'].XOff < names['EXUI: Gold'].XOff)
    local plates = EXUI:GetModule('np-core')
    assert(plates:GetValue('healthColorMode') == 'curve')
    local scale = plates:GetValue('sizeHeight') / 30
    for _, display in pairs(EXUI:GetModule('np-auras'):EnsureDB().displays) do
        for _, group in pairs(display.groups) do
            local size = group.visual.stackFontSize
            assert(size >= math.max(8, math.floor(14 * scale)), 'aura text scaled to ' .. size)
        end
    end
    local uf = EXUI:GetModule('uf-core')
    assert(uf:GetValueForUnit('player', 'portraitEnable') and uf:GetValueForUnit('target', 'portraitXOff') > 0)
    assert(uf:GetValueForUnit('player', 'healthpercEnable') and not uf:GetValueForUnit('player', 'healthEnable'))
end)

test('Blizzard frames are hidden without skins too', function()
    local skins = EXUI:GetModule('skins')
    data.data.onboardingDone = false
    StartGuided()
    wizard:Change(function(pending) pending.features.skins = false end)
    wizard:Finish()
    assert(skins:IsEnabled('BuffFrame') and not skins:IsEnabled('GameTooltip'))
    local entry = EXUI:GetModule('onboarding-features'):Get('skins')
    assert(entry.get() == false)
    entry.set(true)
    assert(entry.get() == true and skins:IsEnabled('GameTooltip'))
end)

test('minimal setup still finishes', function()
    data.data.onboardingDone = false
    onboarding.Reload = function() end
    wizard:Show()
    wizard:StartMode('minimal')
    Mecha.AdvanceTime(0.5)
    wizard:Finish()
    assert(not EXUI:GetModule('action-bars').Data:GetValue('enable'))
    assert(data:GetDataByKey('skinsEnabled'))
end)

test('party and raid members can grow to the right', function()
    local uf = EXUI:GetModule('uf-core')
    local party, raid = uf.headers.party, uf.headers.raid
    uf:UpdateValueForUnit('party', 'growDirection', 'RIGHT')
    uf:UpdateValueForUnit('raid', 'groupDirection', 'DOWN')
    uf:UpdatePartyLayout(party)
    uf:UpdateRaidLayout(raid)
    assert(party:GetWidth() > party:GetHeight())
    assert(uf:GetPartySecureHeader(party):GetAttribute('point') == 'LEFT')
    local first, second = raid.groupHeaders[1], raid.groupHeaders[2]
    local point, relativeTo, relativePoint = second:GetPoint(1)
    assert(point == 'TOPLEFT' and relativeTo == raid and relativePoint == 'TOPLEFT')
    uf:UpdateValueForUnit('raid', 'groupDirection', 'RIGHT')
    uf:UpdateValueForUnit('raid', 'groupsPerLine', 4)
    uf:UpdateRaidLayout(raid)
    local x, y = select(4, raid.groupHeaders[5]:GetPoint(1))
    assert(x == 0 and y < -5 * uf:GetValueForUnit('raid', 'sizeHeight') + 1, 'groups do not wrap')
    uf:UpdateValueForUnit('party', 'growDirection', 'DOWN')
    uf:UpdatePartyLayout(party)
    assert(uf:GetPartySecureHeader(party):GetAttribute('point') == 'TOP' and party:GetWidth() < party:GetHeight())
end)

test('cooldowns copied from the Cooldown Manager become placed groups', function()
    local catalog = EXUI:GetModule('cdm-catalog')
    local apply = EXUI:GetModule('onboarding-apply')
    local cdm = EXUI:GetModule('cdm-data')
    local function Infos(count)
        local list = {}
        for index = 1, count do
            list[index] = { cooldownID = index, flags = 0, isKnown = true }
        end
        return list
    end
    local lists = { essential = Infos(9), utility = Infos(4), buffs = Infos(2), bars = Infos(2) }
    catalog.GetViewerLists = function() return lists end
    catalog.BuildCooldownEntry = function(info)
        return { name = 'Spell', icon = 136081, source = { type = 'spell', spellID = info.cooldownID } }
    end
    catalog.BuildAuraEntry = function(info)
        return { name = 'Aura', icon = 136081, spellIDs = { info.cooldownID }, unit = 'player', filter = 'HELPFUL' }
    end
    apply.GetViewerLists = function() return lists end

    data.data.onboardingDone = false
    StartGuided()
    assert(wizard.context.cooldowns.spells == nil)
    local pieces = {}
    for _, piece in ipairs(layout:Build(wizard.pending.choices, wizard.context, 'solo')) do
        pieces[piece.id] = piece
    end
    wizard:Finish()
    local found = FindGroups()
    assert(found.essential.items == 9 and found.utility.items == 4)
    assert(found.buffs.items == 2 and found.bars.items == 2)
    assert(cdm:IsShared(found.essential.id), 'the groups are not shared')
    local position = found.essential.node.position
    local essential = pieces.essential
    assert(math.abs(position.YOff - (essential.y + essential.height * essential.scale / 2)) <= 1)
end)

test('Edit Mode opens once after a guided setup', function()
    local editor = EXUI:GetModule('editor')
    data.data.onboardingDone = true
    data.data.openEditMode = true
    data.isNewInstall = false
    local entered
    local register = EXUI.RegisterEventHandler
    EXUI.RegisterEventHandler = function(_, event, _, callback)
        entered = event == 'PLAYER_ENTERING_WORLD' and callback
    end
    onboarding:Init()
    EXUI.RegisterEventHandler = register
    entered()
    Mecha.AdvanceTime(4)
    assert(editor:IsEditorEnabled(), 'not opened')
    assert(data.data.openEditMode == nil)
    editor:DisableEditor()
end)

test('frames in the corner keep their portraits on screen', function()
    local choices = layout:NewChoices()
    choices.frames, choices.portrait = 'corner', true
    for _, corner in ipairs({ 'TOPLEFT', 'TOPRIGHT' }) do
        choices.corner = corner
        for _, piece in ipairs(layout:Build(choices, Context(1920, 1080), 'solo')) do
            if piece.id == 'player' then
                assert(piece.x - piece.width / 2 - piece.cover.left >= -960, corner)
            end
        end
    end
end)

test('the Mythic+ timer goes beside the side bars', function()
    if not EXUI.IsRetail() then
        return
    end
    data.data.onboardingDone = false
    StartGuided()
    wizard:Change(function(pending)
        pending.choices.bars, pending.choices.barCount = 'sides', 5
        pending.features.objectiveTracker = false
    end)
    local side
    for _, piece in ipairs(layout:Build(wizard.pending.choices, wizard.context, 'solo')) do
        assert(piece.id ~= 'tracker', 'the preview shows a tracker that is off')
        side = piece.id == 'bar5' and piece or side
    end
    wizard:Finish()
    local timer = EXUI:GetModule('mythic-plus-timer').Data
    assert(timer:GetValue('anchorPoint') == 'TOPRIGHT')
    assert(-timer:GetValue('xOffset') >= wizard.context.width / 2 - side.x + side.width * side.scale / 2 - 1)
end)

local function Pieces(choices, context, group)
    local pieces = {}
    for _, piece in ipairs(layout:Build(choices, context, group or 'solo')) do
        pieces[piece.id] = piece
    end
    return pieces
end

test('side bars only push the quest tracker inwards', function()
    local context = Context(1920, 1080)
    for _, preset in ipairs({ 'cooldowns', 'classic' }) do
        local choices = layout:NewChoices()
        choices.layout, choices.barCount = layout.PRESETS[preset].layout, 5
        local before = Pieces(choices, context)
        choices.bars = 'sides'
        local after = Pieces(choices, context)
        for _, id in ipairs({ 'minimap', 'buffs', 'debuffs' }) do
            assertEquals(before[id].x, after[id].x, id)
            assertEquals(before[id].y, after[id].y, id)
        end
        assertTrue(after.tracker.x < before.tracker.x)
        assertTrue(after.tracker.x + after.tracker.width / 2 < after.bar5.x - after.bar5.width / 2)
    end
end)

test('the quest tracker ends above what is below it', function()
    for _, screen in ipairs(SCREENS) do
        local context = Context(screen[1], screen[2])
        EachLayout(screen[1] / screen[2] > 1.5, function(choices, name)
            for _, moved in ipairs({ {}, { menu = { 0, 120 } }, { meter = { 0, 60 } } }) do
                choices.moved = moved
                local pieces = layout:Build(choices, context, 'raid')
                local tracker
                for _, piece in ipairs(pieces) do
                    tracker = piece.id == 'tracker' and piece or tracker
                end
                local left, right, _, top = layout:GetEdges(tracker)
                local bottom = top - tracker.maxHeight * tracker.scale
                assertTrue(bottom >= -screen[2] / 2, name)
                for _, piece in ipairs(pieces) do
                    local otherLeft, otherRight, _, otherTop = layout:GetEdges(piece)
                    if tracker.maxHeight > 100 and piece ~= tracker and otherTop < top and otherLeft < right and otherRight > left then
                        assertTrue(otherTop < bottom, name .. ' ' .. piece.id)
                    end
                end
            end
        end)
    end
end)

test('the quest tracker leaves room for the menu and bags of the game', function()
    local context = Context(1920, 1080)
    context.features.actionBars = false
    local choices = layout:NewChoices()
    choices.meters = false
    for _, piece in ipairs(layout:Build(choices, context, 'raid')) do
        if piece.id == 'tracker' then
            local _, _, _, top = layout:GetEdges(piece)
            assertTrue(top - piece.maxHeight * piece.scale >= -540 + 85)
        end
    end
end)

test('bars that the preview does not show get a free place', function()
    local HIDDEN = { 'stance', 'petBar', 'vehicleBar', 'leaveVehicle', 'extraAbilities' }
    for _, screen in ipairs(SCREENS) do
        for _, bars in ipairs({ 'stack', 'blocks', 'sides' }) do
            for _, preset in pairs(layout.PRESETS) do
                local context = Context(screen[1], screen[2])
                context.keepAbsent = true
                context.maxLevel = true
                local choices = layout:NewChoices()
                for key, value in pairs(preset) do
                    choices[key] = value
                end
                choices.bars, choices.barCount, choices.xpBar = bars, 5, 'bottom'
                local shown, pieces = {}, {}
                for _, group in ipairs({ 'raid40', 'solo', 'party', 'raid' }) do
                    for _, piece in ipairs(layout:Build(choices, context, group)) do
                        shown[#shown + 1] = piece
                        pieces[piece.id] = piece
                    end
                end
                layout:PlaceHiddenBars(pieces, shown, context)
                for index, id in ipairs(HIDDEN) do
                    for _, other in ipairs(shown) do
                        if other.id ~= id and other.id ~= 'petBar' then
                            assertTrue(Overlap(pieces[id], other) <= 0, preset.layout .. ' ' .. bars .. ' ' .. id .. ' / ' .. other.id)
                        end
                    end
                    for second = index + 1, #HIDDEN do
                        assertTrue(Overlap(pieces[id], pieces[HIDDEN[second]]) <= 0, id .. ' / ' .. HIDDEN[second])
                    end
                end
            end
        end
    end
end)

test('player and target frames match, target debuffs and the clock are not doubled', function()
    local uf = EXUI:GetModule('uf-core')
    local ufAuras = EXUI:GetModule('uf-auras')
    local displays = EXUI:GetModule('resource-displays-core')
    for _, powerBar in ipairs({ true, false }) do
        data.data.onboardingDone = false
        StartGuided()
        wizard:Change(function(pending)
            pending.choices.powerBar = powerBar
            pending.choices.targetDebuffs = 'bars'
            pending.choices.infoPlace = powerBar and 'top' or false
        end)
        local target = Pieces(wizard.pending.choices, wizard.context).target
        wizard:Finish()
        for _, key in ipairs({ 'nameYOffset', 'healthYOffset', 'healthpercYOffset' }) do
            assertEquals(uf:GetValueForUnit('player', key), uf:GetValueForUnit('target', key), key)
        end
        assertEquals(not powerBar, EXUI:GetModule('minimap').Data:GetValue('clockEnable'))
        for _, display in pairs(EXUI:GetModule('aura-displays'):GetDB().displays) do
            assertTrue(display.container.unit ~= 'target', display.name)
        end
        local debuffs = ufAuras:GetDisplay('Nc98r9ZJFlfk')
        local visual = debuffs.groups[debuffs.groupOrder[1]].visual
        assertTrue(debuffs.enable)
        assertEquals('bar', visual.displayStyle)
        assertTrue(visual.stackRelativePoint ~= visual.durationRelativePoint and visual.stackRelativePoint == 'BOTTOMLEFT')
        assertTrue(math.abs(visual.barWidth + visual.barHeight - target.width * target.scale) <= 1)
        for id, display in pairs(displays:GetDB()) do
            if displays:IsDisplayEntry(id, display) then
                assertNil(display.listGroupID)
            end
        end
    end
end)

test('pieces dragged in the preview line up with the others', function()
    if EXUI.IsForever() then
        return
    end
    data.data.onboardingDone = false
    StartGuided()
    local canvas = wizard.canvas
    local piece, other = canvas.pieces.chat, canvas.pieces.player
    local function Drag(dx, dy)
        local x, y = 500, 500
        local scale = canvas.content:GetEffectiveScale()
        local cursor = GetCursorPosition
        local held, shift = IsMouseButtonDown, IsShiftKeyDown
        GetCursorPosition = function() return x, y end
        IsMouseButtonDown = function() return true end
        piece:StartDrag()
        x, y = x + dx * scale, y + dy * scale
        piece.frame:GetScript('OnUpdate')(piece.frame, 0.01)
        GetCursorPosition, IsMouseButtonDown, IsShiftKeyDown = cursor, held, shift
    end
    local left = other.x - other.data.width * other.data.scale / 2
    local own = piece.data.width * piece.data.scale / 2
    Drag(left + own - piece.x + 3, 200)
    assertTrue(math.abs(piece.x - own - left) < 0.01, 'left edges are apart')
    assertTrue(canvas.GuideX:IsShown())
    piece:StopDrag()
    assertFalse(canvas.GuideX:IsShown())
    wizard.window:HideWindow()
end)

test('the last setup step starts with the profile and the reload options', function()
    data.data.onboardingDone = false
    StartGuided()
    wizard:GoToStep(#steps.LIST, 1)
    Mecha.AdvanceTime(0.5)
    local page = steps:CreatePage(UIParent, #steps.LIST)
    page:Refresh()
    local texts = {}
    local function Collect(frame)
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:IsObjectType('FontString') and region:GetText() then
                texts[region:GetText()] = region:GetTop()
            end
        end
        for _, child in ipairs({ frame:GetChildren() }) do
            Collect(child)
        end
    end
    Collect(page)
    assertTrue(texts['Save to'] > texts['After the reload'] and texts['After the reload'] > texts['Your choices'])
    page:Hide()
    wizard.window:HideWindow()
end)

test('gradient bars from the setup reach every bar, solid ones stay plain', function()
    local plates, meters = EXUI:GetModule('np-core'), EXUI:GetModule('damage-meters')
    local uf, displays = EXUI:GetModule('uf-core'), EXUI:GetModule('resource-displays-core')
    for _, fill in ipairs({ 'gradient', 'solid' }) do
        local mode = fill == 'gradient' and 'gradient' or 'none'
        data.data.onboardingDone = false
        StartGuided()
        wizard:Change(function(pending)
            pending.choices.barFill = fill
            pending.choices.gradientDirection = 'VERTICAL'
        end)
        wizard:Finish()
        for _, key in ipairs({ 'health', 'power' }) do
            assertEquals(mode, uf:GetValueForUnit('general', key .. 'GradientMode'))
            assertEquals('VERTICAL', uf:GetValueForUnit('general', key .. 'GradientDirection'))
        end
        assertEquals(mode, plates:GetValue('healthGradientMode'))
        assertEquals(mode, plates:GetValue('castbarGradientMode'))
        local checked = 0
        for id, entry in pairs(meters:EnsureDB()) do
            if meters:IsWindowEntry(id, entry) then
                assertEquals(mode, entry.barGradientMode)
                checked = checked + 1
            end
        end
        for id, display in pairs(displays:GetDB()) do
            if displays:IsDisplayEntry(id, display) then
                assertEquals(mode, display.barGradientMode)
                assertEquals(mode, display.segmentGradientMode)
                checked = checked + 1
            end
        end
        assertTrue(checked > 1)
        if EXUI.IsRetail() then
            assertEquals(mode, EXUI:GetModule('mythic-plus-timer').Data:GetValue('timerBarGradientMode'))
        end
    end
end)
