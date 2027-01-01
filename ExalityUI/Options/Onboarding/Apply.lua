---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIData
local data = EXUI:GetModule('data')

local L = EXUI.L

---@class EXUIOnboardingLayout
local layout = EXUI:GetModule('onboarding-layout')

-- What the setup knows about the character, and saving the chosen layout into the current profile.
---@class EXUIOnboardingApply
local apply = EXUI:GetModule('onboarding-apply')

local MAX_PICKED = 8
local QUESTION_MARK_ICON = 134400
local PET_CLASSES = { HUNTER = true, WARLOCK = true, DEATHKNIGHT = true, MAGE = true }
local TARGET_DEBUFFS_ID = 'Nc98r9ZJFlfk'
local TARGET_BUFFS_ID = 'W3v7eSDr6T6s'
local MAX_TARGET_BARS = 6
local DARK_HEALTH = { r = 0.125, g = 0.125, b = 0.125, a = 1 }

-- resource: Resource Display type, label: when its own name does not read well, count: segments, keys: prefix of its size settings, nil for a plain bar, classes: names
-- of loadClasses, specs: spec IDs, nil for all, color: in the preview, nil for the class color,
-- mainSpec: the only one the setup talks about, the others just use it now and then
local CLASS_RESOURCES = {
    { resource = 'Combo Points', count = 5, keys = 'comboPoints', classes = { ROGUE = 'Rogue', DRUID = 'Druid' },
        forever = true, mainSpec = { DRUID = 103 } },
    { resource = 'Holy Power', count = 5, keys = 'hp', classes = { PALADIN = 'Paladin' } },
    { resource = 'Chi', count = 5, keys = 'chi', classes = { MONK = 'Monk' }, specs = { 269 } },
    { resource = 'Stagger', count = 1, classes = { MONK = 'Monk' }, specs = { 268 }, color = { 0, 0.61, 0.09, 1 } },
    { resource = 'DK Runes', label = 'Runes', count = 6, keys = 'rune', classes = { DEATHKNIGHT = 'Death Knight' } },
    { resource = 'Soul Shards', count = 5, keys = 'ss', classes = { WARLOCK = 'Warlock' } },
    { resource = 'Essence', count = 5, keys = 'essence', classes = { EVOKER = 'Evoker' } },
    { resource = 'Maelstrom', count = 1, classes = { SHAMAN = 'Shaman' }, specs = { 263 } },
    { resource = 'Soul Fragments (Devourer)', label = 'Soul Fragments', count = 1,
        classes = { DEMONHUNTER = 'Demon Hunter' }, specs = { 1480 } },
}

-- Power bars for those without a class resource, when the others only want that one
local BARS_WITHOUT_CLASS_RESOURCE = {
    { resource = 'Mana', classes = { 'Druid', 'Mage', 'Monk', 'Priest' } },
    { resource = 'Mana', classes = { 'Shaman' }, specs = { 264 } },
    { resource = 'Rage' },
    { resource = 'Focus' },
    { resource = 'Fury', classes = { 'Demon Hunter' }, specs = { 577, 581 } },
    { resource = 'Insanity' },
    { resource = 'Astral Power' },
    { resource = 'Maelstrom Power' },
}
local FOREVER_BARS_WITHOUT_CLASS_RESOURCE = { { resource = 'Mana' }, { resource = 'Rage' } }

-- The game's own ones for these are too dark or too harsh for a flat bar.
local POWER_COLORS = {
    [Enum.PowerType.Mana] = { r = 0, g = 0.5, b = 1 },
    [Enum.PowerType.Rage] = { r = 0.8, g = 0.16, b = 0.16 },
    [Enum.PowerType.Energy] = { r = 1, g = 0.82, b = 0.2 },
}

local function classFile()
    return select(2, UnitClass('player'))
end

-- The profile is for every character, so it gets the resources of all classes. They only load where they belong.
apply.GetClassResources = function(self)
    local list = {}
    for _, entry in ipairs(CLASS_RESOURCES) do
        if entry.forever or EXUI.IsRetail() then
            table.insert(list, entry)
        end
    end
    return list
end

-- The one of this class and specialization
apply.GetClassResource = function(self)
    local class = classFile()
    local spec = EXUI.IsRetail() and EXUI:GetModule('cdm-data'):GetActiveSpecInfo()
    for _, entry in ipairs(self:GetClassResources()) do
        local mainSpec = spec and entry.mainSpec and entry.mainSpec[class]
        if entry.classes[class] and (not entry.specs or tContains(entry.specs, spec))
            and (not mainSpec or mainSpec == spec) then
            return entry
        end
    end
end

-- Names of the power bar and the class resource this character has right now
apply.GetResourceNames = function(self)
    local core = EXUI:GetModule('resource-displays-core')
    local powerType, token = UnitPowerType('player')
    local power = _G[token] or L['Resource Bar']
    for _, name in ipairs(self:GetPrimaryResources()) do
        if EXUI:GetModule('resource-displays-generic-power').Types[name] == powerType then
            power = L[core:GetPowerTypeLabel(name)]
        end
    end
    local entry = self:GetClassResource()
    return power, entry and L[entry.label or core:GetPowerTypeLabel(entry.resource)]
end

apply.GetViewerLists = function(self)
    if not C_CooldownViewer or not C_CooldownViewer.IsCooldownViewerAvailable() then
        return nil
    end
    local lists = EXUI:GetModule('cdm-catalog'):GetViewerLists(true)
    if lists and #lists.essential + #lists.utility > 0 then
        return lists
    end
end

local function viewerIcons(catalog, list, aura)
    local icons = {}
    for _, info in ipairs(list) do
        local entry = aura and catalog.BuildAuraEntry(info) or not aura and catalog.BuildCooldownEntry(info)
        if entry then
            table.insert(icons, entry.icon or QUESTION_MARK_ICON)
        end
    end
    return icons
end

-- icons per list, and spells to pick from when they come from the action bars
apply.GetCooldowns = function(self, picked)
    local lists = self:GetViewerLists()
    if lists then
        local catalog = EXUI:GetModule('cdm-catalog')
        return {
            essential = viewerIcons(catalog, lists.essential),
            utility = viewerIcons(catalog, lists.utility),
            buffs = viewerIcons(catalog, lists.buffs, true),
            bars = viewerIcons(catalog, lists.bars, true),
        }
    end
    local spells = EXUI:GetModule('cdm-catalog'):GetActionBarSpells()
    if not next(picked) then
        for index = 1, math.min(MAX_PICKED, #spells) do
            picked[spells[index].spellID] = true
        end
    end
    local icons = {}
    for _, spell in ipairs(spells) do
        if picked[spell.spellID] then
            table.insert(icons, spell.icon)
        end
    end
    return { essential = icons, utility = {}, buffs = {}, bars = {}, spells = spells }
end

apply.GetScreenSize = function(self, scale)
    local width, height = GetPhysicalScreenSize()
    local unitsHigh = 768 / scale
    return unitsHigh * width / height, unitsHigh
end

-- cooldowns: from an earlier context, to not read them again
apply.GetContext = function(self, pending, scale, cooldowns)
    local width, height = self:GetScreenSize(scale)
    local resource = self:GetClassResource()
    local class = classFile()
    return {
        width = width,
        height = height,
        features = pending.features,
        units = pending.units,
        cooldowns = cooldowns or self:GetCooldowns(pending.spells),
        points = resource and resource.count,
        size = pending.choices.size,
        stance = GetNumShapeshiftForms() > 0,
        petBar = PET_CLASSES[class] == true,
        maxLevel = UnitLevel('player') >= EXUI:GetModule('xp-bar').maxLevel,
    }
end

------------------------------------------------------------
-- Saving. Runs with the target profile active; every module reads its settings again after the reload.

local function round(value)
    return math.floor(value + 0.5)
end

local function scaleTexts(node, scale)
    for key, value in pairs(node) do
        if type(value) == 'table' then
            scaleTexts(value, scale)
        elseif type(value) == 'number' and type(key) == 'string' and key:find('[fF]ontSize$') then
            node[key] = math.max(8, round(value * scale))
        end
    end
end

-- auras: the module of the unit frame or nameplate auras
local RAID_AURA_SCALE = 0.8

local function scaleAuras(auras, scale, raidScale)
    for displayID, display in pairs(auras:EnsureDB().displays) do
        local displayScale = display.units and display.units.raid and raidScale or scale
        for groupID, group in pairs(display.groups) do
            for _, key in ipairs({ 'iconWidth', 'iconHeight' }) do
                auras:UpdateGroupVisual(displayID, groupID, key, round(group.visual[key] * displayScale))
            end
        end
    end
end

-- Solid or gradient bars. The gradient goes from the bar's own color to a darker one.
local function fillValues(choices, ...)
    local values = {}
    for _, prefix in ipairs({ ... }) do
        values[prefix .. 'GradientMode'] = choices.barFill == 'gradient' and 'gradient' or 'none'
        values[prefix .. 'GradientDirection'] = choices.gradientDirection
    end
    return values
end

local function saveUnitFrames(choices, context, pieces)
    local core = EXUI:GetModule('uf-core')
    local function set(unit, key, value)
        core:UpdateValueForUnit(unit, key, value)
    end
    local function position(unit, piece, point)
        local x, y = layout:GetOffsets(piece, context, point, 'CENTER')
        set(unit, 'positionAnchorPoint', point)
        set(unit, 'positionRelativePoint', 'CENTER')
        set(unit, 'positionXOff', x)
        set(unit, 'positionYOff', y)
    end
    local function size(unit, width, height, scale)
        set(unit, 'sizeWidth', round(width * scale))
        set(unit, 'sizeHeight', round(height * scale))
    end
    for _, unit in ipairs({ 'player', 'target', 'targettarget', 'focus', 'pet' }) do
        local piece = pieces[unit]
        if piece then
            size(unit, piece.width, piece.height, piece.scale)
            position(unit, piece, 'CENTER')
        end
    end
    if pieces.player then
        local castbar = pieces.castbar
        set('player', 'castbarEnable', true)
        set('player', 'castbarAnchorToFrame', castbar == nil)
        if castbar then
            local x, y = layout:GetOffsets(castbar, context, 'CENTER')
            set('player', 'castbarAnchorPointUIParent', 'CENTER')
            set('player', 'castbarRelativeAnchorPointUIParent', 'CENTER')
            set('player', 'castbarXOffUIParent', x)
            set('player', 'castbarYOffUIParent', y)
            set('player', 'castbarMatchFrameWidth', false)
            set('player', 'castbarWidth', round(castbar.width * castbar.scale))
            set('player', 'castbarHeight', round(castbar.height * castbar.scale))
        else
            set('player', 'castbarAnchorPoint', 'BOTTOM')
            set('player', 'castbarRelativeAnchorPoint', 'TOP')
            set('player', 'castbarXOff', 0)
            set('player', 'castbarYOff', 2)
            set('player', 'castbarMatchFrameWidth', true)
            set('player', 'castbarHeight', round(layout.FRAME_CAST_HEIGHT * pieces.player.scale))
        end
        set('player', 'castbarFontSize', 12)
    end
    for _, unit in ipairs({ 'player', 'target' }) do
        local piece = pieces[unit]
        if piece then
            local side = unit == 'player' and -1 or 1
            set(unit, 'portraitEnable', choices.portrait)
            set(unit, 'portraitStyle', 'square')
            set(unit, 'portraitSize', round(piece.height * piece.scale))
            set(unit, 'portraitAnchorPoint', side < 0 and 'RIGHT' or 'LEFT')
            set(unit, 'portraitRelativeAnchorPoint', side < 0 and 'LEFT' or 'RIGHT')
            set(unit, 'portraitXOff', side * round(layout.PORTRAIT_GAP * piece.scale))
            set(unit, 'healthEnable', choices.healthText == 'amount' or choices.healthText == 'both')
            set(unit, 'healthpercEnable', choices.healthText == 'percent' or choices.healthText == 'both')
            set(unit, 'powerEnable', choices.powerBar)
            set(unit, 'powerHeight', round(6 * piece.scale))
            -- The texts sit above the power bar.
            set(unit, 'nameYOffset', round((choices.powerBar and 5 or 0) * piece.scale))
            set(unit, 'healthYOffset', round((choices.powerBar and 7 or 0) * piece.scale))
            set(unit, 'healthpercYOffset', round((choices.powerBar and 12 or 6) * piece.scale))
        end
    end
    if pieces.target then
        set('target', 'castbarAnchorToFrame', true)
        set('target', 'castbarAnchorPoint', 'TOP')
        set('target', 'castbarRelativeAnchorPoint', 'BOTTOM')
        set('target', 'castbarXOff', 0)
        set('target', 'castbarYOff', -round((layout.TOT_HEIGHT + 4) * pieces.target.scale))
        set('target', 'castbarMatchFrameWidth', true)
        set('target', 'castbarHeight', round(layout.TARGET_CAST_HEIGHT * pieces.target.scale))
    end
    if pieces.party then
        local piece = pieces.party
        size('party', piece.unitWidth, piece.unitHeight, piece.scale)
        set('party', 'spacing', round(2 * piece.scale))
        set('party', 'growDirection', piece.horizontal and 'RIGHT' or 'DOWN')
        position('party', piece, 'TOPLEFT')
    end
    if pieces.raid then
        local piece = pieces.raid
        size('raid', piece.unitWidth, piece.unitHeight, piece.scale)
        set('raid', 'spacingX', 1)
        set('raid', 'spacingY', 1)
        set('raid', 'groupDirection', piece.byColumn and 'RIGHT' or 'DOWN')
        set('raid', 'groupsPerLine', piece.perLine)
        -- The frames are too narrow for the name and the percentage next to each other.
        set('raid', 'healthpercAnchorPoint', 'TOPRIGHT')
        set('raid', 'healthpercRelativeAnchorPoint', 'TOPRIGHT')
        set('raid', 'healthpercYOffset', -3)
        set('raid', 'nameMaxWidth', 95)
        position('raid', piece, 'TOPLEFT')
    end

    for powerType in pairs(POWER_COLORS) do
        set('general', 'powerColor' .. powerType, apply:GetPowerColor(powerType))
    end

    for key, value in pairs(fillValues(choices, 'health', 'power')) do
        set('general', key, value)
    end
    local dark = choices.healthColor == 'dark'
    set('general', 'useCustomHealthColor', dark)
    set('general', 'useClassColoredBackdrop', dark)
    if dark then
        set('general', 'customHealthColor', CopyTable(DARK_HEALTH))
        set('general', 'useCustomBackdropColor', false)
    end
    for unit in pairs(context.units) do
        -- Group frames keep their own dark backdrop with class colors.
        local own = not dark and (unit == 'party' or unit == 'raid')
        set(unit, 'overrideHealthColor', own)
        if own then
            set(unit, 'useCustomHealthColor', false)
        end
    end
end

local function saveActionBars(choices, context, pieces)
    local actionBars = EXUI:GetModule('action-bars')
    local db = actionBars:EnsureDB(actionBars:GetDB())
    local globalSize = round(layout.BUTTON * layout:GetFit(context))
    local gap = round(layout.BUTTON_GAP * layout:GetFit(context))
    db.global.width, db.global.height = globalSize, globalSize
    for index = 1, 8 do
        local bar = db.bars['bar' .. index]
        local piece = pieces['bar' .. index]
        bar.enable = piece ~= nil
        if piece then
            local vertical = piece.vertical == true
            local point = vertical and 'RIGHT' or 'BOTTOM'
            local buttonSize = round(layout.BUTTON * piece.scale)
            bar.useGlobalSize = choices.scaled[piece.id] == nil
            bar.width, bar.height = buttonSize, buttonSize
            bar.numButtons = 12
            bar.orientation = vertical and 'vertical' or 'horizontal'
            bar.buttonsPerRow = vertical and 12 or piece.perRow
            bar.paddingX, bar.paddingY = gap, gap
            bar.visibility = choices.barVisibility
            bar.anchorPoint, bar.relativeAnchor = point, point
            bar.xOffset, bar.yOffset = layout:GetOffsets(piece, context, point)
        end
    end
    for barId, pieceId in pairs({ stance = 'stance', pet = 'petBar' }) do
        local bar, piece = db.bars[barId], pieces[pieceId]
        if piece then
            local buttonSize = round(layout.SPECIAL_BUTTON * piece.scale)
            bar.enable = true
            bar.useGlobalSize = false
            bar.width, bar.height = buttonSize, buttonSize
            bar.buttonsPerRow = 10
            bar.paddingX, bar.paddingY = gap, gap
            bar.anchorPoint, bar.relativeAnchor = 'BOTTOM', 'BOTTOM'
            bar.xOffset, bar.yOffset = layout:GetOffsets(piece, context, 'BOTTOM')
        end
    end
    for barId, pieceId in pairs({ override = 'vehicleBar', vehicleLeave = 'leaveVehicle', extra = 'extraAbilities' }) do
        local bar, piece = db.bars[barId], pieces[pieceId]
        bar.useGlobalSize = true
        bar.buttonsPerRow = bar.numButtons
        bar.paddingX, bar.paddingY = gap, gap
        -- The room for the extra abilities is larger than one button, which goes in its middle.
        local point = barId == 'extra' and 'CENTER' or 'BOTTOM'
        bar.anchorPoint, bar.relativeAnchor = point, point
        bar.xOffset, bar.yOffset = layout:GetOffsets(piece, context, point)
    end
    local menu = pieces.menu
    if menu then
        local x, y = layout:GetOffsets(menu, context, 'BOTTOMRIGHT')
        for _, entry in ipairs({ { db.microMenu, 0 }, { db.bags, menu.menuHeight * menu.scale + 2 } }) do
            local config = entry[1]
            config.anchorPoint, config.relativeAnchor = 'BOTTOMRIGHT', 'BOTTOMRIGHT'
            -- Both frames are scaled, which scales their offsets too.
            config.xOffset, config.yOffset = x / menu.scale, (y + entry[2]) / menu.scale
            config.scale = menu.scale
        end
    end
    actionBars:SetDB(db)
end

local function setNodeIconSize(node, size)
    node.iconAppearance.width, node.iconAppearance.height = size, size
end

local function placeGroup(node, piece, context, point)
    local position = node.position
    position.anchorPoint, position.relativePoint = point, 'CENTER'
    position.XOff, position.YOff = layout:GetOffsets(piece, context, point, 'CENTER')
end

local function saveIconGroup(node, piece, context, point)
    placeGroup(node, piece, context, point)
    setNodeIconSize(node, round(piece.size * piece.scale))
    node.layout.direction = 'horizontal'
    node.layout.align = 'center'
    local gap = round(piece.gap * piece.scale)
    node.layout.spacingX, node.layout.spacingY = gap, gap
    node.layout.perLine = piece.perRow
    if node.layout.mode ~= 'row' then
        node.layout.mode = 'grid'
    end
end

-- One group per list of Blizzard's Cooldown Manager. The groups are for every character, each specialization fills them
-- with its own cooldowns when it loads.
local function saveCooldowns(pending, context, pieces)
    local prefill = EXUI:GetModule('cdm-prefill')
    local groupPieces = { essential = pieces.essential, utility = pieces.utility, buffs = pieces.trackedBuffs,
        bars = pieces.trackedBars }
    for _, viewer in ipairs(EXUI:GetModule('cdm-catalog').VIEWERS) do
        local piece = groupPieces[viewer.key]
        if piece then
            local groupID, group = prefill:CreateViewerGroup(viewer)
            if viewer.key == 'bars' then
                placeGroup(group, piece, context, 'TOP')
                group.barAppearance.width = round(piece.width * piece.scale)
                group.barAppearance.height = round(22 * piece.scale)
                Mixin(group.barAppearance, fillValues(pending.choices, 'bar'))
                group.layout.spacingX, group.layout.spacingY = 4, 4
            else
                saveIconGroup(group, piece, context, viewer.key == 'buffs' and 'BOTTOM' or 'TOP')
            end
            local picked
            if context.cooldowns.spells then
                picked = {}
                for _, spell in ipairs(context.cooldowns.spells) do
                    if pending.spells[spell.spellID] then
                        table.insert(picked, spell)
                    end
                end
            end
            prefill:FillGroup(groupID, picked)
        end
    end
end

apply.GetPowerColor = function(self, powerType)
    local color = POWER_COLORS[powerType] or PowerBarColor[powerType] or POWER_COLORS[Enum.PowerType.Mana]
    return { r = color.r, g = color.g, b = color.b, a = 1 }
end

-- Only the one the character uses at the moment shows.
apply.GetPrimaryResources = function(self)
    if EXUI.IsForever() then
        return { 'Mana', 'Energy', 'Rage' }
    end
    return { 'Mana', 'Energy', 'Rage', 'Focus', 'Runic Power', 'Fury', 'Insanity', 'Astral Power', 'Maelstrom Power' }
end

local function saveResources(choices, context, pieces)
    local core = EXUI:GetModule('resource-displays-core')
    local cdmData = EXUI:GetModule('cdm-data')
    local db = core:EnsureDB()
    for displayID, display in pairs(CopyTable(db, true)) do
        if core:IsDisplayEntry(displayID, display) then
            core:DeleteDisplay(displayID)
        end
    end
    local function setLoad(display, classes, specs)
        display.hasLoadConditions = true
        display.loadClasses = {}
        for _, name in pairs(classes) do
            table.insert(display.loadClasses, name)
        end
        if specs then
            display.loadSpecs = {}
            for _, specID in ipairs(specs) do
                table.insert(display.loadSpecs, cdmData:GetSpecName(specID))
            end
        end
    end
    local function create(resourceType, piece)
        local id = core:CreateNewDisplay(resourceType)
        local display = core:GetDBByDisplayID(id)
        core:FillNewDefaults(id, display.resourceType)
        display.name = core:GetPowerTypeLabel(resourceType)
        display.width = round(piece.width * piece.scale)
        display.height = round(piece.height * piece.scale)
        Mixin(display, fillValues(choices, 'bar', 'segment'))
        display.anchorPoint, display.relativeAnchorPoint = 'CENTER', 'CENTER'
        display.XOff, display.YOff = layout:GetOffsets(piece, context, 'CENTER')
        return display
    end
    local types = EXUI:GetModule('resource-displays-generic-power').Types
    if choices.resource == 'class' then
        -- One spot for both, this character only has a piece for one of them.
        pieces.resource = pieces.resource or pieces.points
        pieces.points = pieces.points or pieces.resource
        local bars = EXUI.IsForever() and FOREVER_BARS_WITHOUT_CLASS_RESOURCE or BARS_WITHOUT_CLASS_RESOURCE
        for _, entry in ipairs(bars) do
            local display = create(entry.resource, pieces.resource)
            display.barColor = apply:GetPowerColor(types[entry.resource])
            if entry.classes then
                setLoad(display, entry.classes, entry.specs)
            end
            if entry.specs then
                display.name = string.format('%s (%s)', display.name, table.concat(display.loadSpecs, ', '))
            end
        end
    elseif pieces.resource then
        for _, resourceType in ipairs(apply:GetPrimaryResources()) do
            create(resourceType, pieces.resource).barColor = apply:GetPowerColor(types[resourceType])
        end
    end
    if choices.resource == 'points' or choices.resource == 'class' then
        local spacing = round(3 * pieces.points.scale)
        for _, entry in ipairs(apply:GetClassResources()) do
            local display = create(entry.resource, pieces.points)
            if entry.keys then
                display[entry.keys .. 'Spacing'] = spacing
                display[entry.keys .. 'Width'] = math.floor((display.width - (entry.count - 1) * spacing) / entry.count)
                display[entry.keys .. 'Height'] = display.height
            end
            display.catFormOnly = entry.classes.DRUID and true or nil
            setLoad(display, entry.classes, entry.specs)
        end
    end
end

local function newAuraDisplay(name, piece, context, point, relativePoint)
    local auraDisplays = EXUI:GetModule('aura-displays')
    local id = auraDisplays:CreateNewDisplay()
    local display = auraDisplays:GetDisplay(id)
    display.name = name
    display.anchorPoint, display.relativePoint = point, relativePoint or point
    display.XOff, display.YOff = layout:GetOffsets(piece, context, point, relativePoint)
    display.containerAnchorPoint = point == 'CENTER' and 'TOPLEFT' or point
    display.rowWidth = math.floor(piece.width * piece.scale + 1.5)
    return display, display.groups[display.groupOrder[1]]
end

local function setAuraGroup(group, tokens, size, count)
    group.conditions.filterTokens = {}
    for _, token in ipairs(tokens) do
        table.insert(group.conditions.filterTokens, { token = token, negated = false })
    end
    group.conditions.maxFrameCount = count
    group.visual.iconWidth, group.visual.iconHeight = size, size
    group.visual.elementSpacingX, group.visual.elementSpacingY = 4, 4
end

-- The target frame's own debuffs as bars above it, over the buffs.
local function saveTargetBars(ufAuras, choices, target)
    local above = choices.targetBuffs and layout.TARGET_AURA + layout.TARGET_BAR_GAP or 0
    for key, value in pairs({
        name = L['Your Debuffs on Target'],
        anchorPoint = 'BOTTOMLEFT',
        containerAnchorPoint = 'BOTTOMLEFT',
        relativePoint = 'TOPLEFT',
        verticalGrowth = 'UP',
        XOff = 0,
        YOff = round((above + layout.TARGET_BAR_GAP) * target.scale),
    }) do
        ufAuras:UpdateDisplayValue(TARGET_DEBUFFS_ID, key, value)
    end
    local height = round(layout.TARGET_BAR * target.scale)
    local visual = {
        displayStyle = 'bar',
        barHeight = height,
        -- The icon comes on top of the bar's width.
        barWidth = round(target.width * target.scale) - height,
        elementSpacingY = round(layout.TARGET_BAR_GAP * target.scale),
        showSpellName = true,
        spellNameAnchorPoint = 'LEFT',
        spellNameRelativePoint = 'LEFT',
        spellNameXOff = 4,
        spellNameYOff = 0,
        durationAnchorPoint = 'RIGHT',
        durationRelativePoint = 'RIGHT',
        durationXOff = -4,
        -- In the corner of the icon, which is left of the bar
        stackAnchorPoint = 'BOTTOMRIGHT',
        stackRelativePoint = 'BOTTOMLEFT',
        stackXOff = 0,
        stackYOff = 0,
    }
    for groupID in pairs(ufAuras:GetDisplay(TARGET_DEBUFFS_ID).groups) do
        ufAuras:UpdateGroupConditions(TARGET_DEBUFFS_ID, groupID, 'maxFrameCount', MAX_TARGET_BARS)
        for key, value in pairs(visual) do
            ufAuras:UpdateGroupVisual(TARGET_DEBUFFS_ID, groupID, key, value)
        end
    end
end

local function saveAuras(choices, context, pieces)
    local auraDisplays = EXUI:GetModule('aura-displays')
    local adDefaults = EXUI:GetModule('aura-displays-defaults')
    for displayID in pairs(CopyTable(auraDisplays:EnsureDB().displays, true)) do
        auraDisplays:DeleteDisplay(displayID)
    end

    for id, entry in pairs({ buffs = { L['Your Buffs'], 'HELPFUL', 32 }, debuffs = { L['Debuffs on You'], 'HARMFUL', 16 } }) do
        local piece = pieces[id]
        if piece then
            local display, group = newAuraDisplay(entry[1], piece, context, piece.anchor)
            display.horizontalGrowth = piece.anchor == 'TOPRIGHT' and 'LEFT' or 'RIGHT'
            setAuraGroup(group, { entry[2] }, round(piece.size * piece.scale), entry[3])
            group.visual.enableMouse = true
        end
    end
    if pieces.defensives then
        local piece = pieces.defensives
        local size = round(piece.size * piece.scale)
        local display, group = newAuraDisplay(L['Defensives'], piece, context, 'TOPLEFT', 'CENTER')
        setAuraGroup(group, { 'HELPFUL', 'BIG_DEFENSIVE' }, size, 3)
        local external = adDefaults:BuildNewGroup()
        setAuraGroup(external, { 'HELPFUL', 'EXTERNAL_DEFENSIVE' }, size, 2)
        external.visual.gapX = 4
        local groupID = EXUI.utils.generateRandomString(12)
        display.groups[groupID] = external
        table.insert(display.groupOrder, groupID)
    end

    local ufAuras = EXUI:GetModule('uf-auras')
    scaleAuras(ufAuras, layout:GetFit(context), layout:GetFit(context) * RAID_AURA_SCALE)
    local function setFrameAura(id, enabled)
        local display = ufAuras:GetDisplay(id)
        if not display then
            return
        end
        ufAuras:UpdateDisplayValue(id, 'enable', enabled)
        local size = round(layout.TARGET_AURA * pieces.target.scale)
        for groupID in pairs(display.groups) do
            ufAuras:UpdateGroupVisual(id, groupID, 'iconWidth', size)
            ufAuras:UpdateGroupVisual(id, groupID, 'iconHeight', size)
        end
    end
    if context.features.unitFrames and context.units.target then
        setFrameAura(TARGET_BUFFS_ID, choices.targetBuffs)
        setFrameAura(TARGET_DEBUFFS_ID, choices.targetDebuffs ~= false)
        if choices.targetDebuffs == 'bars' then
            saveTargetBars(ufAuras, choices, pieces.target)
        elseif choices.portrait then
            local room = round((pieces.target.height + layout.PORTRAIT_GAP) * pieces.target.scale)
            ufAuras:UpdateDisplayValue(TARGET_DEBUFFS_ID, 'XOff', ufAuras:GetDisplayValue(TARGET_DEBUFFS_ID, 'XOff') + room)
        end
    end
end

local MINIMAP_SHAPES = { square = 'square', round = 'round-medium', circle = 'circle' }

local function saveInterface(choices, context, pieces)
    local function place(moduleID, piece, point, values)
        local controls = EXUI:GetModule(moduleID).Data
        local x, y = layout:GetOffsets(piece, context, point)
        controls:SetValue('anchorPoint', point)
        controls:SetValue('relativeAnchor', point)
        controls:SetValue('xOffset', x)
        controls:SetValue('yOffset', y)
        for key, value in pairs(values) do
            controls:SetValue(key, value)
        end
    end
    local function scaled(piece, key)
        return round(piece[key] * piece.scale)
    end
    local map = pieces.minimap
    if map then
        place('minimap', map, map.anchor, {
            size = scaled(map, 'width'),
            shape = MINIMAP_SHAPES[map.shape],
            clockEnable = not (pieces.info and choices.infoTexts.Clock),
        })
    end
    if pieces.chat then
        place('chat', pieces.chat, pieces.chat.anchor, {
            width = scaled(pieces.chat, 'width'),
            height = scaled(pieces.chat, 'height'),
        })
    end
    local tracker = pieces.tracker
    if tracker and context.features.objectiveTracker then
        place('objective-tracker', tracker, tracker.anchor, {
            width = scaled(tracker, 'width'),
            maxHeight = round(tracker.maxHeight * tracker.scale),
            textAlign = tracker.anchor == 'TOPRIGHT' and 'RIGHT' or 'LEFT',
        })
    end
    if tracker and context.features.mythicPlusTimer then
        place('mythic-plus-timer', tracker, tracker.anchor,
            Mixin(fillValues(choices, 'timerBar', 'forcesBar'), { barWidth = scaled(tracker, 'width') }))
    end
    if pieces.xpBar then
        place('xp-bar', pieces.xpBar, pieces.xpBar.anchor, {
            width = scaled(pieces.xpBar, 'width'),
            height = scaled(pieces.xpBar, 'height'),
            showWatchedReputation = choices.maxLevelReputation,
        })
    end
    for _, key in ipairs({ 'readyCheck', 'pullTimer', 'brezz' }) do
        local piece = pieces[key]
        if piece then
            data:SetDataByKey(key .. 'Enabled', true)
            local x, y = layout:GetOffsets(piece, context, piece.anchor)
            local values = { Anchor = piece.anchor, RelativePoint = piece.anchor, XOff = x, YOff = y }
            if key == 'brezz' then
                values.Size = scaled(piece, 'width')
            else
                values.Width, values.Height = scaled(piece, 'width'), scaled(piece, 'height')
            end
            for name, value in pairs(values) do
                data:SetDataByKey(key .. name, value)
            end
        end
    end
    if pieces.meter then
        local meters = EXUI:GetModule('damage-meters')
        local db = meters:EnsureDB()
        local function placeMeter(entry, piece)
            entry.anchorPoint, entry.relativePoint = piece.anchor, piece.anchor
            entry.XOff, entry.YOff = layout:GetOffsets(piece, context, piece.anchor)
            entry.width, entry.height = scaled(piece, 'width'), scaled(piece, 'height')
            entry.barHeight, entry.headerHeight = round(20 * piece.scale), round(22 * piece.scale)
            Mixin(entry, fillValues(choices, 'bar'))
        end
        local damage
        for id, entry in pairs(db) do
            damage = meters:IsWindowEntry(id, entry) and entry or damage
        end
        placeMeter(damage, pieces.meter)
        if pieces.meter2 then
            local healing = EXUI.utils.deepCloneTable(damage)
            healing.ID = EXUI.utils.generateRandomString(10)
            healing.createdAt = damage.createdAt + 1
            healing.name = 'Healing'
            healing.damageMeterType = EXUI:GetModule('damage-meters-views').Type.Hps
            placeMeter(healing, pieces.meter2)
            db[healing.ID] = healing
        end
        meters:SaveBaseDB(db)
    end
end

local function saveInfoTexts(context, pieces)
    local piece = pieces.info
    if not piece then
        return
    end
    local brokers = EXUI:GetModule('data-brokers')
    local typography = EXUI:GetModule('styles-typography')
    for index, name in ipairs(piece.texts) do
        local cell = { x = piece.x + (index - (#piece.texts + 1) / 2) * layout.INFO_WIDTH * piece.scale, y = piece.y,
            width = layout.INFO_WIDTH, height = piece.height, scale = piece.scale }
        local entry = typography:ApplyGlobalTo(EXUI.utils.deepCloneTable(brokers.Displays.DEFAULTS))
        entry.brokerName = 'EXUI: ' .. name
        entry.anchor, entry.relativeAnchor = piece.anchor, piece.anchor
        entry.XOff, entry.YOff = layout:GetOffsets(cell, context, piece.anchor)
        brokers.Data:UpdateDefaults(EXUI.utils.generateRandomString(10), entry)
    end
end

local function saveNameplates(choices, context)
    local core = EXUI:GetModule('np-core')
    local size = layout.PLATE_SIZES[choices.plateSize]
    local fit = layout:GetFit(context)
    -- Texts, the cast bar and auras are made for the default height.
    local scale = size[2] * fit / core:GetValue('sizeHeight')
    core:SetValue('sizeWidth', round(size[1] * fit))
    core:SetValue('sizeHeight', round(size[2] * fit))
    core:SetValue('castbarHeight', round(core:GetValue('castbarHeight') * scale))
    for key, value in pairs(fillValues(choices, 'health', 'castbar')) do
        core:SetValue(key, value)
    end
    local db = core:GetDB()
    scaleTexts(db, scale)
    core:SetDB(db)
    local npAuras = EXUI:GetModule('np-auras')
    scaleAuras(npAuras, scale)
    core:SetValue('healthColorMode', choices.plateColor == 'health' and 'curve' or 'custom')
    if choices.plateColor ~= 'threat' then
        for _, key in ipairs({ 'colorThreat', 'colorMiniboss', 'colorCaster', 'colorEncounterBoss' }) do
            core:SetValue(key, false)
        end
    end
    core:SetValue('showFriendlyPlayers', choices.plateFriendly ~= 'none')
    core:SetValue('friendlyNameOnly', choices.plateFriendly ~= 'bars')
end

local function hideBlizzardFrames(choices, pieces)
    local values = {
        BuffFrame = choices.playerAuras,
        CooldownViewer = (pieces.essential or pieces.utility) ~= nil or nil,
    }
    local skins = data:GetDataByKey('skins')
    -- Hiding depends on the skins switch, so without skins that stays on and the skins themselves go off.
    if data:GetDataByKey('skinsEnabled') == false and (values.BuffFrame or values.CooldownViewer) then
        for _, entry in ipairs(EXUI:GetModule('skins').list) do
            skins[entry.key] = false
        end
        data:SetDataByKey('skinsEnabled', true)
    end
    for key, value in pairs(values) do
        skins[key] = value
    end
    data:SetDataByKey('skins', skins)
end

-- What the setup sizes for the screen. Everything else keeps its texts.
local TEXT_KEYS = { 'UF', 'action-bars', 'cdm', 'resource-displays', 'aura-displays', 'damageMeters', 'xpBar', 'minimap',
    'objectiveTracker', 'data-brokers', 'notifications', 'readyCheckFontSize', 'pullTimerFontSize', 'brezzFontSize',
    'encounterTimerFontSize' }

local function saveTextSizes(context)
    local scale = Clamp(layout:GetFit(context), 0.7, 1.5)
    local profile = {}
    for _, key in ipairs(TEXT_KEYS) do
        profile[key] = data:GetDataByKey(key)
    end
    scaleTexts(profile, scale)
    for key, value in pairs(profile) do
        data:SetDataByKey(key, value)
    end
end

apply.Save = function(self, pending, context)
    local choices = pending.choices
    local pieces, shown = {}, {}
    local trackerRoom = math.huge
    context.keepAbsent = true
    for _, group in ipairs({ 'raid40', 'solo', 'party', 'raid' }) do
        for _, piece in ipairs(layout:Build(choices, context, group)) do
            pieces[piece.id] = piece
            table.insert(shown, piece)
            trackerRoom = math.min(trackerRoom, piece.maxHeight or trackerRoom)
        end
    end
    context.keepAbsent = nil
    if pieces.tracker then
        pieces.tracker.maxHeight = trackerRoom
    end
    if context.features.unitFrames then
        saveUnitFrames(choices, context, pieces)
    end
    if context.features.actionBars then
        layout:PlaceHiddenBars(pieces, shown, context)
        saveActionBars(choices, context, pieces)
    end
    saveCooldowns(pending, context, pieces)
    saveResources(choices, context, pieces)
    saveAuras(choices, context, pieces)
    saveInterface(choices, context, pieces)
    saveInfoTexts(context, pieces)
    if context.features.nameplates then
        saveNameplates(choices, context)
    end
    saveTextSizes(context)
    hideBlizzardFrames(choices, pieces)
end
