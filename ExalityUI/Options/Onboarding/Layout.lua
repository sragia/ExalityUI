---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

-- Turns the setup's choices into pieces with a position and size. The preview draws them and Apply.lua saves them,
-- so what is shown is what ends up on screen. Positions are piece centers from the middle of the screen, y goes up.
---@class EXUIOnboardingLayout
local layout = EXUI:GetModule('onboarding-layout')

local UNIT_SIZES = {
    small = { 170, 34 },
    medium = { 200, 40 },
    large = { 240, 48 },
}
-- The layout is worked out on a screen this many units high and scaled to the real one.
local REFERENCE_HEIGHT = 1080
local CENTER_TOP = -110
local HEALER_TOP = 20
local GAP = 8
local EDGE = 12
local BUTTON = 36
local BUTTON_GAP = 2
local SPECIAL_BUTTON = 30
local XP_HEIGHT = 14
local CHAT_TABS = 24
local MENU_HEIGHT = 40
local BAGS_HEIGHT = 45
local BLIZZARD_BUFFS = { right = 255, top = 10, width = 330, height = 100 }

layout.UNIT_SIZES = UNIT_SIZES
layout.BUTTON = BUTTON
layout.BUTTON_GAP = BUTTON_GAP
layout.SPECIAL_BUTTON = SPECIAL_BUTTON
layout.RAID_SIZE = { 84, 38 }
layout.TARGET_AURA = 25
layout.CHAT_TABS = CHAT_TABS
layout.TARGET_BAR = 18
layout.TOT_HEIGHT = 20
layout.TARGET_CAST_HEIGHT = 18
layout.CAST_HEIGHT = 24
layout.FRAME_CAST_HEIGHT = 20
layout.PLAYER_AURA = 32
layout.DEBUFF = 38
layout.DEFENSIVE = 44
layout.UTILITY_SCALE = 0.72
layout.TRACKED_SCALE = 0.8

-- Starting points of the first step. Picking one also resets moved and resized pieces.
layout.PRESETS = {
    cooldowns = { layout = 'cooldowns', cooldowns = 'full', frames = 'beside', resource = 'points', bars = 'stack',
        group = 'left', raid = 'columns' },
    bars = { layout = 'bars', cooldowns = 'off', frames = 'beside', resource = 'bar', bars = 'stack', group = 'left',
        raid = 'columns' },
    classic = { layout = 'classic', cooldowns = 'off', frames = 'corner', resource = 'off', bars = 'sides',
        group = 'left', raid = 'columns' },
    healer = { layout = 'healer', cooldowns = 'essential', frames = 'beside', resource = 'bar', bars = 'stack',
        group = 'center', raid = 'rows' },
}

layout.NewChoices = function(self)
    local choices = {
        healthColor = 'class',
        frameSize = 'medium',
        castbar = 'center',
        barCount = 3,
        barVisibility = 'always',
        cooldownSize = 42,
        playerAuras = true,
        defensives = true,
        targetDebuffs = 'icons',
        targetBuffs = true,
        minimap = 'square',
        corner = 'TOPRIGHT',
        minimapSize = 225,
        xpBar = 'top',
        moved = {},
        scaled = {},
    }
    for key, value in pairs(self.PRESETS.cooldowns) do
        choices[key] = value
    end
    return choices
end

local function gridSize(count, perRow, size, gap)
    local columns = math.min(count, perRow)
    local rows = math.ceil(count / perRow)
    return columns * size + (columns - 1) * gap, rows * size + (rows - 1) * gap
end

---@class EXUIOnboardingContext
---@field width number screen size in UI units
---@field height number
---@field features table<string, boolean>
---@field units table<string, boolean>
---@field cooldowns { essential: table, utility: table, buffs: table, bars: table } icons per list
---@field points number? segments of the class resource
---@field stance boolean
---@field petBar boolean

-- How much larger or smaller everything is on this screen, so any resolution and UI scale gets the same proportions.
layout.GetFit = function(self, context)
    return context.height / REFERENCE_HEIGHT
end

---@param choices table
---@param context EXUIOnboardingContext
---@param group 'solo'|'party'|'raid'
---@return table[] pieces
layout.Build = function(self, choices, context, group)
    local fit = self:GetFit(context)
    local halfW, halfH = context.width / fit / 2, REFERENCE_HEIGHT / 2
    local features, units = context.features, context.units
    local unitFrames = features.unitFrames
    local pieces = {}
    local stacked = {}

    local function add(id, x, y, width, height, data)
        local piece = data or {}
        piece.id, piece.x, piece.y, piece.width, piece.height = id, x, y, width, height
        table.insert(pieces, piece)
        return piece
    end

    -- The middle of the screen, from top to bottom.
    local groupInStack = choices.layout == 'healer' and choices.group == 'center' and unitFrames
        and (units.party or units.raid)
    local cursor = groupInStack and HEALER_TOP or CENTER_TOP
    local function stack(id, width, height, data, gap)
        local piece = add(id, 0, cursor - height / 2, width, height, data)
        cursor = cursor - height - (gap or GAP)
        table.insert(stacked, piece)
        return piece
    end

    local barCount = features.actionBars and choices.barCount or 0
    local centerBars = choices.layout == 'bars'
    local sideBars = choices.bars == 'sides' and math.max(0, barCount - 2) or 0
    local rowBars = barCount - sideBars
    local barWidth, barHeight = gridSize(12, 12, BUTTON, BUTTON_GAP)
    local blockWidth, blockHeight = gridSize(12, 6, BUTTON, BUTTON_GAP)

    local cooldownWidth = 330
    local showCooldowns = choices.cooldowns ~= 'off'
    local lists = context.cooldowns
    local size = choices.cooldownSize
    if showCooldowns then
        cooldownWidth = gridSize(math.min(8, math.max(5, #lists.essential)), 8, size, 4)
    end

    local barInFrame = choices.resource == 'frame' and unitFrames and units.player
    local function stackResources()
        if choices.resource ~= 'off' and not barInFrame then
            stack('resource', cooldownWidth, 18, { kind = 'resource' }, 4)
        end
        if choices.resource == 'points' and context.points then
            stack('points', cooldownWidth, 12, { kind = 'points', count = context.points }, 6)
        end
    end

    local function stackIcons(id, icons, iconSize, gap)
        if #icons > 0 then
            local width, height = gridSize(#icons, 8, iconSize, 4)
            stack(id, width, height, { kind = 'icons', icons = icons, perRow = 8, size = iconSize, gap = 4 }, gap)
        end
    end

    if showCooldowns then
        if choices.cooldowns == 'full' then
            stackIcons('trackedBuffs', lists.buffs, size * self.TRACKED_SCALE)
        end
        stackResources()
        stackIcons('essential', lists.essential, size, 4)
        if choices.cooldowns ~= 'essential' then
            stackIcons('utility', lists.utility, size * self.UTILITY_SCALE)
        end
        if choices.cooldowns == 'full' and #lists.bars > 0 then
            -- Left of the objective tracker on narrow screens
            local room = halfW - EDGE - sideBars * (BUTTON + 5) - 260 - 16 - 110
            add('trackedBars', math.min(330, room), 90, 220, #lists.bars * 26 - 4, { kind = 'bars', icons = lists.bars })
        end
    else
        stackResources()
    end

    local function barPiece(index, perRow)
        return { kind = 'buttons', bar = index, perRow = perRow }
    end
    local function blocks(place)
        for index = 1, rowBars do
            local row = math.floor((index - 1) / 3)
            local inRow = math.min(3, rowBars - row * 3)
            local column = (index - 1) % 3
            place(index, (column - (inRow - 1) / 2) * (blockWidth + 10), row * (blockHeight + GAP))
        end
        local rows = math.ceil(rowBars / 3)
        return rows * blockHeight + math.max(0, rows - 1) * GAP
    end

    local floor = -halfH + 4
    if features.xpBar and choices.xpBar == 'bottom' then
        floor = floor + XP_HEIGHT + 4
    end
    if centerBars and rowBars > 0 then
        if choices.bars == 'blocks' then
            local height = blocks(function(index, x, y)
                local piece = add('bar' .. index, x, cursor - y - blockHeight / 2, blockWidth, blockHeight,
                    barPiece(index, 6))
                table.insert(stacked, piece)
            end)
            cursor = cursor - height - GAP
        else
            for index = 1, rowBars do
                stack('bar' .. index, barWidth, barHeight, barPiece(index, 12), index == rowBars and GAP or BUTTON_GAP)
            end
        end
    elseif rowBars > 0 then
        if choices.bars == 'blocks' then
            local bottom = floor
            floor = floor + blocks(function(index, x, y)
                add('bar' .. index, x, bottom + y + blockHeight / 2, blockWidth, blockHeight, barPiece(index, 6))
            end) + GAP
        else
            for index = 1, rowBars do
                add('bar' .. index, 0, floor + barHeight / 2, barWidth, barHeight, barPiece(index, 12))
                floor = floor + barHeight + BUTTON_GAP
            end
            floor = floor + GAP - BUTTON_GAP
        end
    end
    if features.actionBars then
        local width, height = gridSize(10, 10, SPECIAL_BUTTON, BUTTON_GAP)
        local both = context.stance and context.petBar
        if context.stance or context.petBar then
            if context.stance then
                add('stance', both and -(width / 2 + 5) or 0, floor + height / 2, width, height,
                    { kind = 'buttons', perRow = 10, count = 10 })
            end
            if context.petBar then
                add('petBar', both and width / 2 + 5 or 0, floor + height / 2, width, height,
                    { kind = 'buttons', perRow = 10, count = 10 })
            end
            floor = floor + height + GAP
        end
    end

    -- Unit frames
    local frameSize = UNIT_SIZES[choices.frameSize]
    local frameW, frameH = frameSize[1], frameSize[2]
    local below = choices.frames == 'below'
    if unitFrames and units.player and choices.castbar == 'center' then
        cursor = cursor - 4
        stack('castbar', math.max(300, cooldownWidth * 0.85), self.CAST_HEIGHT, { kind = 'castbar' }, 10)
    end
    local rowParty = choices.group == 'center'
    local raidW, raidH = self.RAID_SIZE[1], self.RAID_SIZE[2]
    local raidColumns, raidRows = 4, 5
    if choices.raid == 'rows' then
        raidColumns, raidRows = raidRows, raidColumns
    end
    local raidWidth = raidColumns * raidW + raidColumns - 1
    local raidHeight = raidRows * raidH + raidRows - 1
    local partyW, partyH = rowParty and 120 or 160, 50
    local partyWidth = rowParty and partyW * 5 + 8 or partyW
    local partyHeight = rowParty and partyH or partyH * 5 + 8
    local function partyData()
        return { kind = 'party', horizontal = rowParty, unitWidth = partyW, unitHeight = partyH }
    end
    local function raidData()
        return { kind = 'raid', columns = raidColumns, rows = raidRows, unitWidth = raidW, unitHeight = raidH,
            byColumn = choices.raid ~= 'rows' }
    end
    local half = cooldownWidth / 2
    -- Room for the taller of party and raid, so nothing else moves when the group changes.
    local groupTop = cursor
    if groupInStack then
        cursor = cursor - math.max(units.party and partyHeight or 0, units.raid and raidHeight or 0) - 10
        half = math.max(half, units.party and partyWidth / 2 or 0, units.raid and raidWidth / 2 or 0)
    end
    for _, piece in ipairs(stacked) do
        half = math.max(half, math.abs(piece.x) + piece.width / 2)
    end
    local onFrameCast = choices.castbar ~= 'center'
    local targetTop = choices.targetBuffs and self.TARGET_AURA + 2 or 0
    if choices.targetDebuffs == 'bars' then
        targetTop = targetTop + self.TARGET_BAR * 3 + 6
    end
    local playerTop = onFrameCast and self.FRAME_CAST_HEIGHT + 2 or 0
    local underPlayer = barInFrame and 16 or 0
    local underTarget = self.TOT_HEIGHT + 4 + self.TARGET_CAST_HEIGHT
    local playerX, playerY = -(half + frameW / 2 + 28), -170
    if below then
        playerX = -(frameW / 2 + 8)
        playerY = cursor - math.max(targetTop, playerTop) - frameH / 2
        cursor = playerY - frameH / 2 - math.max(underPlayer, underTarget) - GAP
    end
    local overflow = math.max(0, floor - cursor)
    for _, piece in ipairs(stacked) do
        piece.y = piece.y + overflow
    end
    if below then
        playerY = playerY + overflow
    end
    local targetX = -playerX
    if choices.frames == 'wide' then
        targetX = math.max(430, half + frameW / 2 + 28)
        playerX, playerY = -targetX, -60
    elseif choices.frames == 'corner' then
        local top = halfH - EDGE - 60 - frameH / 2
        if choices.corner == 'TOPLEFT' then
            playerX = -halfW + choices.minimapSize + 60 + frameW / 2
        else
            playerX = -halfW + EDGE + 20 + frameW / 2
        end
        targetX, playerY = playerX + frameW + 30, top
    end

    if unitFrames then
        if units.player then
            add('player', playerX, playerY, frameW, frameH, { kind = 'unit', unit = 'player',
                castbar = onFrameCast, cover = { top = playerTop } })
        end
        if units.target then
            add('target', targetX, playerY, frameW, frameH, { kind = 'unit', unit = 'target',
                buffs = choices.targetBuffs, debuffs = choices.targetDebuffs == 'icons',
                castbar = true, cover = { top = choices.targetBuffs and self.TARGET_AURA + 2 or 0, bottom = underTarget } })
            if choices.targetDebuffs == 'bars' then
                add('targetDebuffs', targetX, playerY + frameH / 2 + targetTop - (self.TARGET_BAR * 3 + 4) / 2,
                    frameW, self.TARGET_BAR * 3 + 4, { kind = 'auraBars' })
            end
        end
        if units.targettarget then
            add('targettarget', targetX, playerY - frameH / 2 - 2 - self.TOT_HEIGHT / 2, frameW, self.TOT_HEIGHT,
                { kind = 'unit', unit = 'targettarget' })
        end
        local lower = playerY - frameH / 2 - underPlayer - 6
        if units.pet then
            add('pet', playerX - frameW / 2 + frameW * 0.24, lower - 12, frameW * 0.48, 24, { kind = 'unit', unit = 'pet' })
        end
        if units.focus then
            add('focus', playerX + frameW / 2 - frameW * 0.24, lower - 12, frameW * 0.48, 24,
                { kind = 'unit', unit = 'focus' })
        end
    end
    if barInFrame then
        add('resource', playerX, playerY - frameH / 2 - 9, frameW, 14, { kind = 'resource' })
    end

    -- Corner pieces
    local corner = choices.corner
    local mapOn = features.minimap
    local mapTop = corner:find('TOP') ~= nil
    local mapSide = corner:find('LEFT') and -1 or 1
    local mapSize = choices.minimapSize
    local topEdge = halfH - EDGE
    if features.xpBar and choices.xpBar == 'top' then
        topEdge = topEdge - XP_HEIGHT
    end
    local menuTop = -halfH + 4
    if features.actionBars then
        add('menu', halfW - 4 - 178, -halfH + 4 + (MENU_HEIGHT + BAGS_HEIGHT) / 2, 356, MENU_HEIGHT + BAGS_HEIGHT,
            { kind = 'menu', menuHeight = MENU_HEIGHT, bagsHeight = BAGS_HEIGHT })
        menuTop = menuTop + MENU_HEIGHT + BAGS_HEIGHT + 8
    end
    local sideWidth = sideBars * (BUTTON + 5)
    for index = 1, sideBars do
        add('bar' .. (index + 2), halfW - 4 - BUTTON / 2 - (index - 1) * (BUTTON + 5), menuTop + barWidth / 2 + 6,
            BUTTON, barWidth, { kind = 'buttons', bar = index + 2, perRow = 1, vertical = true })
    end
    local rightEdge = halfW - EDGE - sideWidth

    local mapX, mapY = 0, 0
    if mapOn then
        mapX = mapSide > 0 and rightEdge - mapSize / 2 or -halfW + EDGE + mapSize / 2
        local bottom = mapSide > 0 and menuTop + 4 or -halfH + EDGE
        mapY = mapTop and topEdge - mapSize / 2 or bottom + mapSize / 2
        add('minimap', mapX, mapY, mapSize, mapSize, { kind = 'minimap', shape = choices.minimap, anchor = corner })
    end

    local lowerRight = mapOn and not mapTop and mapSide > 0
    local lowerLeft = mapOn and not mapTop and mapSide < 0
    -- Chat goes above a minimap in the same corner, group frames above both.
    local lowerLeftTop = -halfH + EDGE + (lowerLeft and mapSize + 24 or 0)
    if features.chat then
        local barsHalf = choices.bars == 'blocks' and math.min(3, rowBars) * (blockWidth + 10) / 2 or barWidth / 2
        local besideFrames = halfW - EDGE + playerX - frameW / 2 - 10
        local width = lowerLeft and Clamp(besideFrames, math.min(mapSize, 300), 300)
            or Clamp(halfW - EDGE * 2 - barsHalf, 300, 400)
        -- The tabs hang below the frame.
        add('chat', -halfW + EDGE + width / 2, lowerLeftTop + CHAT_TABS + 83, width, 166, { kind = 'chat', anchor = 'BOTTOMLEFT' })
        lowerLeftTop = lowerLeftTop + 190 + 16
    end
    if features.raidTools then
        local y = lowerLeftTop + 15
        add('readyCheck', -halfW + EDGE + 50, y, 100, 30, { kind = 'button', anchor = 'BOTTOMLEFT' })
        add('pullTimer', -halfW + EDGE + 156, y, 100, 30, { kind = 'button', anchor = 'BOTTOMLEFT' })
        add('brezz', -halfW + EDGE + 232, y, 40, 40, { kind = 'button', anchor = 'BOTTOMLEFT' })
        lowerLeftTop = lowerLeftTop + 46
    end
    if features.damageMeters then
        local right = lowerRight and rightEdge - mapSize - 16 or rightEdge
        add('meter', right - 130, menuTop + 82, 260, 164, { kind = 'meter', anchor = 'BOTTOMRIGHT' })
    end
    if features.objectiveTracker then
        local side = mapOn and mapTop and mapSide or 1
        local top = mapOn and mapTop and mapY - mapSize / 2 - 24 or topEdge - 10
        if not mapOn then
            top = topEdge - 270
        elseif not mapTop and not choices.playerAuras then
            top = topEdge - BLIZZARD_BUFFS.height / fit - 10
        elseif not mapTop then
            top = topEdge - 130
        end
        local x = side > 0 and rightEdge - 130 or -halfW + EDGE + 130
        add('tracker', x, top - 90, 260, 180, { kind = 'tracker', anchor = side > 0 and 'TOPRIGHT' or 'TOPLEFT',
            maxHeight = math.max(180, top - (side > 0 and menuTop + 190 or -halfH + 230)) })
    end
    if features.xpBar then
        local top = choices.xpBar == 'top'
        add('xpBar', 0, top and halfH - XP_HEIGHT / 2 or -halfH + 2 + XP_HEIGHT / 2,
            top and halfW * 2 or 520, XP_HEIGHT, { kind = 'xpBar', anchor = top and 'TOP' or 'BOTTOM' })
    end

    -- Auras
    local aura = self.PLAYER_AURA
    if choices.playerAuras then
        local side = mapOn and mapTop and mapSide or 1
        local start = mapOn and mapTop and mapX - side * (mapSize / 2 + 16) or side * (halfW - EDGE)
        local buffs = gridSize(10, 10, aura, 4)
        local debuffs = gridSize(5, 5, self.DEBUFF, 4)
        local anchor = side > 0 and 'TOPRIGHT' or 'TOPLEFT'
        add('buffs', start - side * buffs / 2, topEdge - aura / 2, buffs, aura,
            { kind = 'auras', count = 10, size = aura, anchor = anchor })
        add('debuffs', start - side * debuffs / 2, topEdge - aura * 2 - 20 - self.DEBUFF / 2, debuffs, self.DEBUFF,
            { kind = 'auras', count = 5, size = self.DEBUFF, harmful = true, anchor = anchor })
    else
        add('blizzardBuffs', halfW - (BLIZZARD_BUFFS.right + BLIZZARD_BUFFS.width / 2) / fit,
            halfH - (BLIZZARD_BUFFS.top + BLIZZARD_BUFFS.height / 2) / fit, BLIZZARD_BUFFS.width, BLIZZARD_BUFFS.height,
            { kind = 'auras', count = 10, size = 30, fixed = true })
    end
    local peak = 0
    for _, piece in ipairs(stacked) do
        peak = math.max(peak, piece.y + piece.height / 2)
    end
    if choices.defensives then
        add('defensives', 0, math.max(150, peak + 34), self.DEFENSIVE * 3 + 12, self.DEFENSIVE,
            { kind = 'auras', count = 3, size = self.DEFENSIVE })
        peak = math.max(150, peak + 34) + self.DEFENSIVE / 2
    end

    if groupInStack then
        groupTop = groupTop + overflow
        if group == 'party' and units.party then
            add('party', 0, groupTop - partyHeight / 2, partyWidth, partyHeight, partyData())
        elseif group == 'raid' and units.raid then
            add('raid', 0, groupTop - raidHeight / 2, raidWidth, raidHeight, raidData())
        end
    elseif unitFrames then
        local side = mapOn and mapTop and mapSide < 0 and 1 or 0
        local listWidth = group == 'raid' and raidWidth or partyWidth
        local inner = choices.frames ~= 'corner' and playerX - frameW / 2 - 16 - listWidth or 0
        local left = math.max(-halfW + EDGE + side * 290, math.min(-790, inner))
        local listHeight = group == 'raid' and raidHeight or partyHeight
        local listY = math.max(40, lowerLeftTop + listHeight / 2)
        if choices.frames ~= 'corner' and left > inner then
            listY = math.max(listY, playerY + frameH / 2 + playerTop + 12 + listHeight / 2)
        end
        if group == 'party' and units.party then
            if rowParty then
                add('party', 0, math.max(230, peak + 40), partyWidth, partyHeight, partyData())
            else
                add('party', left + partyWidth / 2, listY, partyWidth, partyHeight, partyData())
            end
        elseif group == 'raid' and units.raid then
            if rowParty then
                add('raid', 0, peak + 16 + raidHeight / 2, raidWidth, raidHeight, raidData())
            else
                add('raid', left + raidWidth / 2, listY, raidWidth, raidHeight, raidData())
            end
        end
    end

    for _, piece in ipairs(pieces) do
        local moved = choices.moved[piece.id]
        piece.baseX, piece.baseY = piece.x * fit, piece.y * fit
        piece.x = piece.baseX + (moved and moved[1] * fit or 0)
        piece.y = piece.baseY + (moved and moved[2] * fit or 0)
        piece.scale = piece.fixed and 1 or fit * (choices.scaled[piece.id] or 1)
    end
    return pieces
end

local LABELS

layout.GetLabel = function(self, id)
    LABELS = LABELS or {
        player = L['Player'],
        target = L['Target'],
        targettarget = L['Target of Target'],
        focus = L['Focus'],
        pet = L['Pet'],
        party = L['Party'],
        raid = L['Raid'],
        castbar = L['Cast Bar'],
        resource = L['Resource Bar'],
        points = L['Class Resource'],
        trackedBuffs = L['Tracked Buffs'],
        trackedBars = L['Tracked Bars'],
        essential = L['Main Cooldowns'],
        utility = L['Utility Cooldowns'],
        stance = L['Stance Bar'],
        petBar = L['Pet Bar'],
        menu = L['Menu and Bags'],
        minimap = L['Minimap'],
        chat = L['Chat'],
        meter = L['Damage Meters'],
        tracker = L['Objective Tracker'],
        xpBar = L['Experience Bar'],
        readyCheck = L['Ready Check'],
        pullTimer = L['Pull Timer'],
        brezz = L['Battle Res'],
        buffs = L['Your Buffs'],
        debuffs = L['Debuffs on You'],
        defensives = L['Defensives'],
        targetDebuffs = L['Your Debuffs on Target'],
    }
    local bar = id:match('^bar(%d)$')
    return bar and string.format(L['Action Bar %d'], bar) or LABELS[id] or id
end

local POINTS = {
    CENTER = { 0, 0 },
    TOP = { 0, 1 },
    BOTTOM = { 0, -1 },
    LEFT = { -1, 0 },
    RIGHT = { 1, 0 },
    TOPLEFT = { -1, 1 },
    TOPRIGHT = { 1, 1 },
    BOTTOMLEFT = { -1, -1 },
    BOTTOMRIGHT = { 1, -1 },
}

-- Offsets that put the scaled piece where the preview shows it, for SetPoint(point, UIParent, relativePoint, x, y).
layout.GetOffsets = function(self, piece, context, point, relativePoint)
    local own, parent = POINTS[point], POINTS[relativePoint or point]
    local x = piece.x + own[1] * piece.width * piece.scale / 2 - parent[1] * context.width / 2
    local y = piece.y + own[2] * piece.height * piece.scale / 2 - parent[2] * context.height / 2
    return math.floor(x + 0.5), math.floor(y + 0.5)
end
