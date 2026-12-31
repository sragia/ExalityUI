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

local MAX_ACTION_SLOT = 120
local MIN_COOLDOWN = 3000
local MAX_PICKED = 8
local QUESTION_MARK_ICON = 134400
local PET_CLASSES = { HUNTER = true, WARLOCK = true, DEATHKNIGHT = true, MAGE = true }
local TARGET_DEBUFFS_ID = 'Nc98r9ZJFlfk'
local TARGET_BUFFS_ID = 'W3v7eSDr6T6s'
local DARK_HEALTH = { r = 0.125, g = 0.125, b = 0.125, a = 1 }

-- resource: Resource Display type, count: segments, keys: prefix of its size settings, specs: spec IDs, nil for all
local CLASS_RESOURCES = {
    ROGUE = { { resource = 'Combo Points', count = 5, keys = 'comboPoints' } },
    DRUID = { { resource = 'Combo Points', count = 5, keys = 'comboPoints', catForm = true } },
    PALADIN = { { resource = 'Holy Power', count = 5, keys = 'hp' } },
    MONK = { { resource = 'Chi', count = 5, keys = 'chi', specs = { [269] = true } } },
    DEATHKNIGHT = { { resource = 'DK Runes', count = 6, keys = 'rune' } },
    WARLOCK = { { resource = 'Soul Shards', count = 5, keys = 'ss' } },
    EVOKER = { { resource = 'Essence', count = 5, keys = 'essence' } },
}
local FOREVER_CLASSES = { ROGUE = true, DRUID = true }

local function classFile()
    return select(2, UnitClass('player'))
end

apply.GetClassResource = function(self)
    local class = classFile()
    if EXUI.IsForever() and not FOREVER_CLASSES[class] then
        return nil
    end
    local specID = EXUI.IsRetail() and EXUI:GetModule('cdm-data'):GetActiveSpecID()
    for _, entry in ipairs(CLASS_RESOURCES[class] or {}) do
        if not entry.specs or entry.specs[specID] then
            return entry
        end
    end
end

-- Spells with a cooldown on the action bars, for when the game's Cooldown Manager has nothing to copy.
apply.GetActionBarSpells = function(self)
    local list, seen = {}, {}
    for slot = 1, MAX_ACTION_SLOT do
        local actionType, id, subType = GetActionInfo(slot)
        if id and not seen[id] and (actionType == 'spell' or (actionType == 'macro' and subType == 'spell')) then
            seen[id] = true
            local cooldown = GetSpellBaseCooldown(id)
            -- Spells with charges report no base cooldown.
            if (cooldown and cooldown >= MIN_COOLDOWN) or C_Spell.GetSpellCharges(id) ~= nil then
                table.insert(list, {
                    spellID = id,
                    name = C_Spell.GetSpellName(id) or tostring(id),
                    icon = C_Spell.GetSpellTexture(id) or QUESTION_MARK_ICON,
                })
            end
        end
    end
    return list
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
    local spells = self:GetActionBarSpells()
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
        stance = GetNumShapeshiftForms() > 0,
        petBar = PET_CLASSES[class] == true,
    }
end

------------------------------------------------------------
-- Saving. Runs with the target profile active; every module reads its settings again after the reload.

local function round(value)
    return math.floor(value + 0.5)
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
        position('raid', piece, 'TOPLEFT')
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

-- Turns a group into its own top-level group at the piece's place.
local function placeGroup(id, node, piece, context, scope, point)
    node.parentID = nil
    node.line = nil
    node.scope = scope
    node.fromSetup = true
    local position = node.position
    position.anchorPoint, position.relativePoint = point, 'CENTER'
    position.XOff, position.YOff = layout:GetOffsets(piece, context, point, 'CENTER')
end

local function saveIconGroup(id, node, piece, context, scope, point)
    placeGroup(id, node, piece, context, scope, point)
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

local function saveCooldowns(pending, context, pieces)
    local cdmData = EXUI:GetModule('cdm-data')
    local catalog = EXUI:GetModule('cdm-catalog')
    for id, node in pairs(CopyTable(cdmData:GetNodes(), true)) do
        if not node.parentID and cdmData:ScopeLoadsHere(id) then
            if node.fromSetup then
                cdmData:Delete(id)
            else
                node.enable = false
            end
        end
    end
    if pending.choices.cooldowns == 'off' then
        return
    end
    if context.cooldowns.spells then
        if pieces.essential then
            local groupID, group = cdmData:Create('group')
            group.name = L['Main Cooldowns']
            saveIconGroup(groupID, group, pieces.essential, context, cdmData:BuildScope('character',
                cdmData:GetActiveSpecInfo()), 'TOP')
            group.layout.mode = 'grid'
            for _, spell in ipairs(context.cooldowns.spells) do
                if pending.spells[spell.spellID] then
                    local _, node = cdmData:Create('item', groupID)
                    node.name = spell.name
                    node.source.type = 'spell'
                    node.source.spellID = spell.spellID
                    if group.icon == EXUI:GetModule('cdm-defaults').GROUP_ICON then
                        group.icon = spell.icon
                    end
                end
            end
        end
        return
    end
    local mainID = EXUI:GetModule('cdm-prefill'):CreateGroups(true)
    if not mainID then
        return
    end
    local main = cdmData:GetNode(mainID)
    local viewerPieces = { essential = pieces.essential, utility = pieces.utility, buffs = pieces.trackedBuffs,
        bars = pieces.trackedBars }
    local byName = {}
    for _, viewer in ipairs(catalog.VIEWERS) do
        byName[viewer.label] = viewer.key
    end
    for _, child in ipairs(cdmData:GetChildren(mainID)) do
        local id, node = child.id, child.node
        local key = byName[node.name]
        local piece = viewerPieces[key]
        if piece then
            local scope = CopyTable(main.scope)
            if key == 'bars' then
                placeGroup(id, node, piece, context, scope, 'TOP')
                node.barAppearance.width = round(piece.width * piece.scale)
                node.barAppearance.height = round(22 * piece.scale)
                node.layout.spacingX, node.layout.spacingY = 4, 4
            else
                saveIconGroup(id, node, piece, context, scope, key == 'buffs' and 'BOTTOM' or 'TOP')
            end
        end
    end
    cdmData:Delete(mainID)
end

local function powerColor()
    local _, token = UnitPowerType('player')
    local color = PowerBarColor[token]
    return color and { r = color.r, g = color.g, b = color.b, a = 1 }
end

apply.GetPowerColor = function(self)
    return powerColor() or { r = 0, g = 0.5, b = 1, a = 1 }
end

-- Primary resources of classes that switch between several. Only the active one shows.
apply.GetPrimaryResources = function(self)
    local class = classFile()
    local isRetail = EXUI.IsRetail()
    if class == 'DRUID' then
        return isRetail and { 'Mana', 'Energy', 'Rage', 'Astral Power' } or { 'Mana', 'Energy', 'Rage' }
    elseif isRetail and class == 'PRIEST' then
        return { 'Mana', 'Insanity' }
    elseif isRetail and class == 'MONK' then
        return { 'Mana', 'Energy' }
    end
    return { EXUI:GetModule('resource-displays-defaults'):GetPrimaryResourceForPlayer() or 'Mana' }
end

local RESOURCE_LABELS = {
    ['Mana'] = MANA,
    ['Energy'] = ENERGY,
    ['Rage'] = RAGE,
    ['Insanity'] = INSANITY,
    ['Astral Power'] = LUNAR_POWER,
}

-- Whether a display that is not loaded now would load in another specialization of this class.
local function loadsInOtherSpec(display)
    local loadConditions = EXUI:GetModule('resource-displays-load-conditions')
    local withoutSpecs = CopyTable(display, true)
    withoutSpecs.loadSpecs = nil
    if not loadConditions:ShouldLoad(withoutSpecs) then
        return false
    end
    for _, spec in ipairs(EXUI:GetModule('cdm-data'):GetClassSpecs()) do
        if tContains(display.loadSpecs or {}, spec.name) then
            return true
        end
    end
    return false
end

local function resourceColor(resourceType)
    local powerType = EXUI:GetModule('resource-displays-generic-power').Types[resourceType]
    local color = powerType and PowerBarColor[powerType]
    return color and { r = color.r, g = color.g, b = color.b, a = 1 } or apply:GetPowerColor()
end

local function saveResources(context, pieces)
    local core = EXUI:GetModule('resource-displays-core')
    local loadConditions = EXUI:GetModule('resource-displays-load-conditions')
    local db = core:EnsureDB()
    -- The new bars load in every specialization, so they also replace bars of the same type in the others.
    local resourceTypes = pieces.resource and apply:GetPrimaryResources() or {}
    for displayID, display in pairs(CopyTable(db, true)) do
        if core:IsDisplayEntry(displayID, display) then
            if loadConditions:ShouldLoad(display) then
                if display.fromSetup then
                    core:DeleteDisplay(displayID)
                else
                    core:UpdateValueForDisplay(displayID, 'enable', false)
                end
            elseif tContains(resourceTypes, display.resourceType) and loadsInOtherSpec(display) then
                core:UpdateValueForDisplay(displayID, 'enable', false)
            end
        end
    end
    local className = loadConditions:GetPlayerClassName()
    local function create(resourceType, piece, name)
        local id = core:CreateNewDisplay(resourceType)
        local display = core:GetDBByDisplayID(id)
        core:FillNewDefaults(id, display.resourceType)
        display.fromSetup = true
        display.name = name
        display.hasLoadConditions = true
        display.loadClasses = { className }
        display.width = round(piece.width * piece.scale)
        display.height = round(piece.height * piece.scale)
        display.anchorPoint, display.relativeAnchorPoint = 'CENTER', 'CENTER'
        display.XOff, display.YOff = layout:GetOffsets(piece, context, 'CENTER')
        return display
    end
    if pieces.resource then
        for _, resourceType in ipairs(resourceTypes) do
            local name = L['Resource Bar']
            if #resourceTypes > 1 then
                name = string.format('%s (%s)', name, RESOURCE_LABELS[resourceType])
            end
            create(resourceType, pieces.resource, name).barColor = resourceColor(resourceType)
        end
    end
    local resource = apply:GetClassResource()
    if pieces.points and resource then
        local display = create(resource.resource, pieces.points, L['Class Resource'])
        local spacing = round(3 * pieces.points.scale)
        display[resource.keys .. 'Spacing'] = spacing
        display[resource.keys .. 'Width'] = math.floor((display.width - (resource.count - 1) * spacing) / resource.count)
        display[resource.keys .. 'Height'] = display.height
        if resource.catForm then
            display.catFormOnly = true
        end
        if resource.specs then
            display.loadSpecs = { select(2, EXUI:GetModule('cdm-data'):GetActiveSpecInfo()) }
        end
    end
end

local function newAuraDisplay(name, piece, context, point, relativePoint)
    local auraDisplays = EXUI:GetModule('aura-displays')
    local id = auraDisplays:CreateNewDisplay()
    local display = auraDisplays:GetDisplay(id)
    display.fromSetup = true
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

local function saveAuras(choices, context, pieces)
    local auraDisplays = EXUI:GetModule('aura-displays')
    local adDefaults = EXUI:GetModule('aura-displays-defaults')
    for displayID, display in pairs(CopyTable(auraDisplays:EnsureDB().displays, true)) do
        if display.fromSetup then
            auraDisplays:DeleteDisplay(displayID)
        else
            auraDisplays:UpdateDisplayValue(displayID, 'enable', false)
        end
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
        setFrameAura(TARGET_DEBUFFS_ID, choices.targetDebuffs == 'icons')
    end
    if pieces.targetDebuffs then
        local piece = pieces.targetDebuffs
        local display, group = newAuraDisplay(L['Your Debuffs on Target'], piece, context, 'BOTTOMLEFT', 'CENTER')
        display.container.unit = 'target'
        display.verticalGrowth = 'UP'
        setAuraGroup(group, { 'HARMFUL', 'PLAYER' }, layout.TARGET_BAR, 6)
        local visual = group.visual
        visual.displayStyle = 'bar'
        visual.barHeight = round(layout.TARGET_BAR * piece.scale)
        visual.barWidth = round(piece.width * piece.scale)
        visual.elementSpacingY = 2
        visual.showSpellName = true
        visual.spellNameAnchorPoint, visual.spellNameRelativePoint = 'LEFT', 'LEFT'
        visual.spellNameXOff, visual.spellNameYOff = visual.barHeight + 4, 0
        visual.durationAnchorPoint, visual.durationRelativePoint = 'RIGHT', 'RIGHT'
        visual.durationXOff = -4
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
        })
    end
    if pieces.chat then
        place('chat', pieces.chat, pieces.chat.anchor, {
            width = scaled(pieces.chat, 'width'),
            height = scaled(pieces.chat, 'height'),
        })
    end
    local tracker = pieces.tracker
    if tracker then
        place('objective-tracker', tracker, tracker.anchor, {
            width = scaled(tracker, 'width'),
            maxHeight = round(tracker.maxHeight * tracker.scale),
            textAlign = tracker.anchor == 'TOPRIGHT' and 'RIGHT' or 'LEFT',
        })
    end
    if pieces.xpBar then
        place('xp-bar', pieces.xpBar, pieces.xpBar.anchor, {
            width = scaled(pieces.xpBar, 'width'),
            height = scaled(pieces.xpBar, 'height'),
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
    local meter = pieces.meter
    if meter then
        local meters = EXUI:GetModule('damage-meters')
        local db = meters:GetBaseDB()
        local first
        for id, entry in pairs(db) do
            if meters:IsWindowEntry(id, entry) and entry.enable
                and (not first or (entry.createdAt or 0) < (first.createdAt or 0)) then
                first = entry
            end
        end
        if first then
            first.anchorPoint, first.relativePoint = meter.anchor, meter.anchor
            first.XOff, first.YOff = layout:GetOffsets(meter, context, meter.anchor)
            first.width, first.height = scaled(meter, 'width'), scaled(meter, 'height')
            meters:SaveBaseDB(db)
        end
    end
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

apply.Save = function(self, pending, context)
    local choices = pending.choices
    local pieces = {}
    for _, group in ipairs({ 'solo', 'party', 'raid' }) do
        for _, piece in ipairs(layout:Build(choices, context, group)) do
            pieces[piece.id] = piece
        end
    end
    if context.features.unitFrames then
        saveUnitFrames(choices, context, pieces)
    end
    if context.features.actionBars then
        saveActionBars(choices, context, pieces)
    end
    saveCooldowns(pending, context, pieces)
    saveResources(context, pieces)
    saveAuras(choices, context, pieces)
    saveInterface(choices, context, pieces)
    hideBlizzardFrames(choices, pieces)
end
