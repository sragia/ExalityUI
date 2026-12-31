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
-- The minimap's buttons reach over its edge.
local TOP_EDGE = 22
local BUTTON = 36
local BUTTON_GAP = 2
local SPECIAL_BUTTON = 30
local XP_HEIGHT = 28
-- The bar's texts sit on its edges.
local XP_TEXT = 8
local XP_WIDTH = 600
local INFO_HEIGHT = 18
local INFO_WIDTH = 100
local METER_GAP = 8
local CHAT_TABS = 24
local MENU_WIDTH = 356
local MENU_HEIGHT = 40
local BAGS_HEIGHT = 45
local PIECE_GAP = 6
local MIN_TRACKER_HEIGHT = 100
local EMPTY_ICON = [[Interface\Icons\INV_Misc_QuestionMark]]
-- Blizzard's size of it, with room for the buttons of a zone and an encounter
local EXTRA_ABILITIES = { width = 250, height = 120, above = 220 }
local BLIZZARD_BUFFS = { right = 255, top = 10, width = 330, height = 100 }

layout.UNIT_SIZES = UNIT_SIZES
layout.BUTTON = BUTTON
layout.BUTTON_GAP = BUTTON_GAP
layout.SPECIAL_BUTTON = SPECIAL_BUTTON
layout.RAID_SIZE = { 84, 38 }
layout.XP_TEXT = XP_TEXT
layout.INFO_WIDTH = INFO_WIDTH
layout.TARGET_AURA = 25
layout.CHAT_TABS = CHAT_TABS
layout.TARGET_BAR = 18
layout.TARGET_BAR_GAP = 2
layout.TOT_HEIGHT = 20
layout.TARGET_CAST_HEIGHT = 18
layout.CAST_HEIGHT = 24
layout.FRAME_CAST_HEIGHT = 20
layout.PLAYER_AURA = 32
layout.DEBUFF = 38
layout.DEFENSIVE = 44
layout.UTILITY_SCALE = 0.72
layout.TRACKED_SCALE = 0.8
layout.PORTRAIT_GAP = 6
layout.PLATE_SIZES = { small = { 150, 18 }, medium = { 190, 22 }, large = { 240, 28 } }
layout.CHAT_SIZES = { small = { 340, 140 }, medium = { 400, 166 }, large = { 460, 220 } }
layout.INFO_TEXTS = { 'FPS', 'Clock', 'Gold', 'Friends', 'Guild' }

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
        barFill = 'solid',
        gradientDirection = 'HORIZONTAL',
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
        maxLevelReputation = false,
        size = 1,
        portrait = false,
        healthText = 'both',
        powerBar = true,
        plateSize = 'medium',
        plateColor = 'threat',
        plateFriendly = 'names',
        chatSize = 'medium',
        meters = 'one',
        infoPlace = false,
        infoTexts = { FPS = true, Clock = true, Gold = true, Friends = false, Guild = false },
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
---@field maxLevel boolean? the character gains no more experience
---@field size number? how much larger the player wants everything
---@field step string? step that is open
---@field keepAbsent boolean? also return pieces this class does not have

-- How much larger or smaller everything is on this screen, so any resolution and UI scale gets the same proportions.
layout.GetFit = function(self, context)
    return context.height / REFERENCE_HEIGHT * (context.size or 1)
end

-- Narrow screens have no room for a larger size.
layout.GetMaxSize = function(self, width, height)
    return width / height > 1.7 and 1.1 or 1
end

---@param choices table
---@param context EXUIOnboardingContext
---@param group 'solo'|'party'|'raid'|'raid40'
---@return table[] pieces
layout.Build = function(self, choices, context, group)
    local fit = self:GetFit(context)
    local halfW, halfH = context.width / fit / 2, context.height / fit / 2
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
        if choices.resource == 'points' then
            stack('points', cooldownWidth, 12, { kind = 'points', count = context.points, absent = not context.points }, 4)
        end
        if choices.resource == 'class' then
            -- Whichever of the two a character has goes here.
            stack(context.points and 'points' or 'resource', cooldownWidth, 18,
                { kind = context.points and 'points' or 'resource', count = context.points }, 6)
        elseif choices.resource ~= 'off' and not barInFrame then
            stack('resource', cooldownWidth, 18, { kind = 'resource' }, 6)
        end
    end

    local function stackIcons(id, icons, iconSize, gap)
        -- The layout is shared by all characters, so a list that is empty on this one keeps its place.
        if #icons == 0 and not lists.spells then
            icons = { EMPTY_ICON }
        end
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
        if choices.cooldowns == 'full' and not lists.spells then
            local bars = #lists.bars > 0 and lists.bars or { EMPTY_ICON }
            -- Left of the objective tracker on narrow screens
            local room = halfW - EDGE - sideBars * (BUTTON + 5) - 260 - 16 - 110
            add('trackedBars', math.min(330, room), 90, 220, #bars * 26 - 4, { kind = 'bars', icons = bars })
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
    local infoPlace = choices.infoPlace
    local infoBottom, xpBottom = floor, floor + XP_TEXT
    if infoPlace == 'bottom' then
        floor = floor + INFO_HEIGHT + 4
        xpBottom = floor + XP_TEXT
    end
    if features.xpBar and choices.xpBar == 'bottom' then
        floor = xpBottom + XP_HEIGHT + XP_TEXT + 4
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
    -- Half the width that the bars take at the bottom of the screen
    local barsHalf = choices.bars == 'blocks' and math.min(3, rowBars) * (blockWidth + 10) / 2 or barWidth / 2
    if features.actionBars then
        local width, height = gridSize(10, 10, SPECIAL_BUTTON, BUTTON_GAP)
        local both = context.stance and context.petBar
        add('stance', both and -(width / 2 + 5) or 0, floor + height / 2, width, height,
            { kind = 'buttons', perRow = 10, count = 10, absent = not context.stance })
        add('petBar', both and width / 2 + 5 or 0, floor + height / 2, width, height,
            { kind = 'buttons', perRow = 10, count = 10, absent = not context.petBar })
        if both then
            barsHalf = math.max(barsHalf, width + 5)
        end
        floor = floor + height + GAP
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
    local byColumn = choices.raid ~= 'rows'
    if groupInStack and not byColumn then
        raidH = 34
    end
    -- Columns wrap after four groups, so 40 players are two blocks of 20.
    local raidGroups = group == 'raid40' and 8 or 4
    local function raidRowCount(groups)
        return byColumn and math.ceil(groups / 4) * 5 or groups
    end
    local raidColumns = byColumn and 4 or 5
    local raidRows = raidRowCount(raidGroups)
    local raidWidth = raidColumns * raidW + raidColumns - 1
    local raidHeight = raidRows * raidH + raidRows - 1
    local raidRoom = raidRowCount(8) * (raidH + 1) - 1
    local partyW, partyH = rowParty and 120 or 160, 50
    local partyWidth = rowParty and partyW * 5 + 8 or partyW
    local partyHeight = rowParty and partyH or partyH * 5 + 8
    local function partyData()
        return { kind = 'party', horizontal = rowParty, unitWidth = partyW, unitHeight = partyH }
    end
    local function raidData()
        return { kind = 'raid', columns = raidColumns, rows = raidRows, unitWidth = raidW, unitHeight = raidH,
            byColumn = byColumn, perLine = byColumn and 4 or 8 }
    end
    local half = cooldownWidth / 2
    if choices.portrait then
        half = half + frameH + self.PORTRAIT_GAP
    end
    -- Room for the taller of party and raid, so nothing else moves when the group changes.
    local groupTop = cursor
    if groupInStack then
        cursor = cursor - math.max(units.party and partyHeight or 0, units.raid and raidRoom or 0) - 10
        half = math.max(half, units.party and partyWidth / 2 or 0, units.raid and raidWidth / 2 or 0)
    end
    for _, piece in ipairs(stacked) do
        half = math.max(half, math.abs(piece.x) + piece.width / 2)
    end
    local onFrameCast = choices.castbar ~= 'center'
    local targetTop = choices.targetBuffs and self.TARGET_AURA + 2 or 0
    local debuffBars = choices.targetDebuffs == 'bars'
    if debuffBars then
        targetTop = targetTop + (self.TARGET_BAR + self.TARGET_BAR_GAP) * 3
    end
    local playerTop = onFrameCast and self.FRAME_CAST_HEIGHT + 2 or 0
    local underPlayer = barInFrame and 16 or 0
    local underTarget = self.TOT_HEIGHT + 4 + self.TARGET_CAST_HEIGHT
    local playerX, playerY = -(half + frameW / 2 + 28), -170
    if choices.portrait then
        playerX = playerX - 6
    end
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
    local portraitRoom = choices.portrait and frameH + self.PORTRAIT_GAP or 0
    if choices.frames == 'wide' then
        targetX = math.max(430, half + frameW / 2 + 28)
        playerX, playerY = -targetX, -60
    elseif choices.frames == 'corner' then
        local top = halfH - EDGE - 60 - frameH / 2
        if choices.corner == 'TOPLEFT' then
            playerX = -halfW + choices.minimapSize + 60 + portraitRoom + frameW / 2
        else
            playerX = -halfW + EDGE + 20 + portraitRoom + frameW / 2
        end
        targetX, playerY = playerX + frameW + 30, top
    end

    if unitFrames then
        if units.player then
            add('player', playerX, playerY, frameW, frameH, { kind = 'unit', unit = 'player',
                castbar = onFrameCast, cover = { top = playerTop, left = portraitRoom } })
        end
        if units.target then
            add('target', targetX, playerY, frameW, frameH, { kind = 'unit', unit = 'target',
                buffs = choices.targetBuffs, debuffs = choices.targetDebuffs == 'icons',
                debuffBars = debuffBars, castbar = true, cover = { top = targetTop, bottom = underTarget,
                    right = portraitRoom } })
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
    local topEdge = halfH - (mapOn and mapTop and TOP_EDGE or EDGE)
    -- The strip at the top of the screen, between the corners. Without enough room there the corners move down.
    local xpTop = features.xpBar and choices.xpBar == 'top'
    local xpWidth = XP_WIDTH
    local strip = (infoPlace == 'top' and INFO_HEIGHT + 4 or 0) + (xpTop and XP_HEIGHT + XP_TEXT * 2 + 2 or 0)
    if strip > 0 then
        local taken = EDGE + 16
        if choices.playerAuras then
            taken = taken + gridSize(10, 10, self.PLAYER_AURA, 4)
                + (mapOn and mapTop and mapSize + 16 or 0)
        else
            taken = math.max(taken, (BLIZZARD_BUFFS.right + BLIZZARD_BUFFS.width) / fit + 16)
        end
        if choices.frames == 'corner' then
            taken = math.max(taken, halfW + targetX + frameW / 2 + portraitRoom + 16
                + (choices.targetDebuffs == 'icons' and 4 * (self.TARGET_AURA + 1) or 0))
        end
        local room = (halfW - taken) * 2
        if room >= math.max(xpTop and 420 or 0, infoPlace == 'top' and #self.INFO_TEXTS * INFO_WIDTH or 0) then
            xpWidth = math.min(XP_WIDTH, room)
        else
            topEdge = topEdge - strip
        end
    end
    local menuTop = -halfH + 4
    if features.actionBars then
        add('menu', halfW - 4 - MENU_WIDTH / 2, -halfH + 4 + (MENU_HEIGHT + BAGS_HEIGHT) / 2, MENU_WIDTH, MENU_HEIGHT + BAGS_HEIGHT,
            { kind = 'menu', menuHeight = MENU_HEIGHT, bagsHeight = BAGS_HEIGHT })
        menuTop = menuTop + MENU_HEIGHT + BAGS_HEIGHT + 8
    end
    local sideWidth = sideBars * (BUTTON + 5)
    for index = 1, sideBars do
        add('bar' .. (index + 2), halfW - 4 - BUTTON / 2 - (index - 1) * (BUTTON + 5), menuTop + barWidth / 2 + 6,
            BUTTON, barWidth, { kind = 'buttons', bar = index + 2, perRow = 1, vertical = true })
    end
    -- The side bars only reach up to about the middle of the screen, what is above them stays at the edge.
    local edge = halfW - EDGE
    local rightEdge = edge - sideWidth

    local mapX, mapY = 0, 0
    if mapOn then
        mapX = mapSide > 0 and (mapTop and edge or rightEdge) - mapSize / 2 or -halfW + EDGE + mapSize / 2
        local bottom = mapSide > 0 and menuTop + 4 or -halfH + EDGE
        mapY = mapTop and topEdge - mapSize / 2 or bottom + mapSize / 2
        add('minimap', mapX, mapY, mapSize, mapSize, { kind = 'minimap', shape = choices.minimap, anchor = corner })
    end

    local lowerRight = mapOn and not mapTop and mapSide > 0
    local lowerLeft = mapOn and not mapTop and mapSide < 0
    -- Chat goes above a minimap in the same corner, group frames above both.
    local lowerLeftTop = -halfH + EDGE + (lowerLeft and mapSize + 24 or 0)
    if features.chat then
        local besideFrames = halfW - EDGE + playerX - frameW / 2 - portraitRoom - 10
        local wanted, height = unpack(self.CHAT_SIZES[choices.chatSize])
        local width = lowerLeft and Clamp(besideFrames, math.min(mapSize, 300), 300)
            or Clamp(halfW - EDGE * 2 - barsHalf, 300, wanted)
        -- The tabs hang below the frame.
        add('chat', -halfW + EDGE + width / 2, lowerLeftTop + CHAT_TABS + height / 2, width, height,
            { kind = 'chat', anchor = 'BOTTOMLEFT' })
        lowerLeftTop = lowerLeftTop + height + CHAT_TABS + 16
    end
    if features.raidTools then
        local y = lowerLeftTop + 15
        add('readyCheck', -halfW + EDGE + 56, y, 112, 30, { kind = 'button', anchor = 'BOTTOMLEFT' })
        add('pullTimer', -halfW + EDGE + 174, y, 112, 30, { kind = 'button', anchor = 'BOTTOMLEFT' })
        add('brezz', -halfW + EDGE + 256, y, 40, 40, { kind = 'button', anchor = 'BOTTOMLEFT' })
        lowerLeftTop = lowerLeftTop + 46
    end
    if features.damageMeters then
        local right = lowerRight and rightEdge - mapSize - 16 or rightEdge
        if choices.meters == 'two' then
            -- Next to each other, or on top of each other when the bars leave too little room.
            local width = math.min(230, (right - barsHalf - 16 - METER_GAP) / 2)
            if width >= 150 then
                add('meter', right - width / 2, menuTop + 82, width, 164, { kind = 'meter', anchor = 'BOTTOMRIGHT' })
                add('meter2', right - width * 1.5 - METER_GAP, menuTop + 82, width, 164,
                    { kind = 'meter', anchor = 'BOTTOMRIGHT', healing = true })
            else
                add('meter', right - 115, menuTop + 48, 230, 96, { kind = 'meter', anchor = 'BOTTOMRIGHT', rows = 3 })
                add('meter2', right - 115, menuTop + 48 + 96 + METER_GAP, 230, 96,
                    { kind = 'meter', anchor = 'BOTTOMRIGHT', healing = true, rows = 3 })
            end
        else
            add('meter', right - 130, menuTop + 82, 260, 164, { kind = 'meter', anchor = 'BOTTOMRIGHT' })
        end
    end
    -- The Mythic+ timer takes the place of the tracker.
    if features.objectiveTracker or features.mythicPlusTimer then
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
            absent = not features.objectiveTracker })
    end
    if features.xpBar then
        local top = choices.xpBar == 'top'
        add('xpBar', 0, top and halfH - strip + XP_TEXT + XP_HEIGHT / 2 or xpBottom + XP_HEIGHT / 2,
            top and xpWidth or math.min(XP_WIDTH, math.max(barWidth, 400)), XP_HEIGHT,
            { kind = 'xpBar', absent = context.maxLevel and not choices.maxLevelReputation, anchor = top and 'TOP' or 'BOTTOM',
                 cover = { top = XP_TEXT, bottom = XP_TEXT } })
    end
    if infoPlace then
        local texts = {}
        for _, name in ipairs(self.INFO_TEXTS) do
            if choices.infoTexts[name] then
                table.insert(texts, name)
            end
        end
        if #texts > 0 then
            add('info', 0, infoPlace == 'top' and halfH - 3 - INFO_HEIGHT / 2 or infoBottom + INFO_HEIGHT / 2,
                #texts * INFO_WIDTH, INFO_HEIGHT,
                { kind = 'info', anchor = infoPlace == 'top' and 'TOP' or 'BOTTOM', texts = texts })
        end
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

    if context.step == 'nameplates' and features.nameplates then
        local plate = self.PLATE_SIZES[choices.plateSize]
        add('plates', 0, math.max(150, peak) + 90, plate[1] + 60, 120, { kind = 'plates', plateWidth = plate[1],
            plateHeight = plate[2], color = choices.plateColor, friendly = choices.plateFriendly, sample = true })
    end

    local isRaid = group == 'raid' or group == 'raid40'
    if groupInStack then
        groupTop = groupTop + overflow
        if group == 'party' and units.party then
            add('party', 0, groupTop - partyHeight / 2, partyWidth, partyHeight, partyData())
        elseif isRaid and units.raid then
            add('raid', 0, groupTop - raidHeight / 2, raidWidth, raidHeight, raidData())
        end
    elseif unitFrames then
        -- Frames in the top corner or a minimap below leave less height for 40 players.
        local ceiling = choices.frames == 'corner' and playerY - frameH / 2 - underPlayer - 30 or halfH - strip
        local rows = raidRowCount(8)
        raidH = Clamp((ceiling - 12 - lowerLeftTop) / rows - 1, 24, raidH)
        raidHeight, raidRoom = raidRows * (raidH + 1) - 1, rows * (raidH + 1) - 1
        local side = mapOn and mapTop and mapSide < 0 and 1 or 0
        local listWidth = isRaid and raidWidth or partyWidth
        local inner = choices.frames ~= 'corner' and playerX - frameW / 2 - portraitRoom - 16 - listWidth or 0
        local left = math.max(-halfW + EDGE + side * 290, math.min(-790, inner))
        local listHeight = isRaid and raidRoom or partyHeight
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
        elseif isRaid and units.raid then
            -- The room of 40 players, filled from the top
            add('raid', left + raidWidth / 2, listY + (raidRoom - raidHeight) / 2, raidWidth, raidHeight, raidData())
        end
    end

    -- The profile is for every character, so what this class does not have keeps its place.
    if not context.keepAbsent then
        for index = #pieces, 1, -1 do
            if pieces[index].absent then
                table.remove(pieces, index)
            end
        end
    end

    local tracker
    for _, piece in ipairs(pieces) do
        local moved = choices.moved[piece.id]
        piece.baseX, piece.baseY = piece.x * fit, piece.y * fit
        piece.x = piece.baseX + (moved and moved[1] * fit or 0)
        piece.y = piece.baseY + (moved and moved[2] * fit or 0)
        piece.scale = piece.fixed and 1 or fit * (choices.scaled[piece.id] or 1)
        tracker = piece.kind == 'tracker' and piece or tracker
    end
    if tracker then
        tracker.maxHeight = self:GetTrackerRoom(pieces, tracker, context)
    end
    return pieces
end

-- With what a piece shows around its frame, such as a portrait or cast bar
layout.GetEdges = function(self, piece)
    local cover, scale = piece.cover or {}, piece.scale
    return piece.x - (piece.width / 2 + (cover.left or 0)) * scale, piece.x + (piece.width / 2 + (cover.right or 0)) * scale,
        piece.y - (piece.height / 2 + (cover.bottom or 0)) * scale, piece.y + (piece.height / 2 + (cover.top or 0)) * scale
end

-- How far down the tracker can grow before it reaches something, in its own units.
layout.GetTrackerRoom = function(self, pieces, tracker, context)
    local fit = self:GetFit(context)
    local left, right, _, top = self:GetEdges(tracker)
    local floor = -context.height / 2 + EDGE * fit
    if not context.features.actionBars and right > context.width / 2 - MENU_WIDTH then
        -- Blizzard's own menu and bags stay in the corner.
        floor = floor + MENU_HEIGHT + BAGS_HEIGHT
    end
    for _, piece in ipairs(pieces) do
        local otherLeft, otherRight, _, otherTop = self:GetEdges(piece)
        if piece ~= tracker and otherTop < top and otherLeft < right and otherRight > left then
            floor = math.max(floor, otherTop + EDGE * fit)
        end
    end
    return math.max(MIN_TRACKER_HEIGHT, (top - floor) / tracker.scale)
end

-- Rather above or below the wanted spot than beside it, so things in the middle stay there.
local function nearestFree(obstacles, context, wantedX, wantedY, width, height, step)
    local limitX, limitY = (context.width - width) / 2, (context.height - height) / 2
    local bestX, bestY, best = wantedX, wantedY, math.huge
    for column = math.ceil((-limitX - wantedX) / step), math.floor((limitX - wantedX) / step) do
        for row = math.ceil((-limitY - wantedY) / step), math.floor((limitY - wantedY) / step) do
            local distance = column * column * 4 + row * row
            if distance < best then
                local x, y = wantedX + column * step, wantedY + row * step
                local free = true
                for _, edges in ipairs(obstacles) do
                    if x - width / 2 < edges[2] and x + width / 2 > edges[1] and y - height / 2 < edges[4]
                        and y + height / 2 > edges[3] then
                        free = false
                        break
                    end
                end
                if free then
                    bestX, bestY, best = x, y, distance
                end
            end
        end
    end
    return bestX, bestY
end

--- Finds room for the bars that the preview does not show, so none of them covers another when it comes up.
---@param pieces table<string, table> piece per ID, gets the new ones
---@param shown table[] pieces of every group size
layout.PlaceHiddenBars = function(self, pieces, shown, context)
    local fit = self:GetFit(context)
    local gap = PIECE_GAP * fit
    local obstacles = {}
    local function block(piece)
        local left, right, bottom, top = self:GetEdges(piece)
        if piece.maxHeight then
            bottom = math.min(bottom, top - piece.maxHeight * piece.scale)
        end
        table.insert(obstacles, { left - gap, right + gap, bottom - gap, top + gap })
    end
    local function isMissing(piece)
        return piece.absent and (piece.id == 'stance' or piece.id == 'petBar')
    end
    for _, piece in ipairs(shown) do
        if not isMissing(piece) then
            block(piece)
        end
    end
    local function place(id, x, y, width, height, scale)
        local piece = pieces[id] or { id = id, kind = 'buttons' }
        piece.width, piece.height, piece.scale = width, height, scale
        piece.x, piece.y = nearestFree(obstacles, context, x, y, width * scale, height * scale, 4 * fit)
        pieces[id] = piece
        block(piece)
    end
    for _, id in ipairs({ 'stance', 'petBar' }) do
        local piece = pieces[id]
        if isMissing(piece) then
            place(id, piece.x, piece.y, piece.width, piece.height, piece.scale)
        end
    end
    -- The buttons of extra abilities come up in the middle of a fight, so they get the best spot.
    place('extraAbilities', 0, -context.height / 2 + EXTRA_ABILITIES.above * fit, EXTRA_ABILITIES.width,
        EXTRA_ABILITIES.height, 1)
    local main = pieces.bar1 or { x = 0, y = -context.height / 2 + 100 * fit, width = 0, scale = fit }
    local width, height = gridSize(6, 6, BUTTON, BUTTON_GAP)
    place('vehicleBar', 0, main.y, width, height, fit)
    place('leaveVehicle', main.x - main.width * main.scale / 2, main.y, BUTTON, BUTTON, fit)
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
        meter2 = L['Healing Meter'],
        info = L['Info Texts'],
        plates = L['Nameplates'],
        tracker = L['Quest Tracker'],
        xpBar = L['Experience Bar'],
        readyCheck = L['Ready Check'],
        pullTimer = L['Pull Timer'],
        brezz = L['Battle Res'],
        buffs = L['Your Buffs'],
        debuffs = L['Debuffs on You'],
        defensives = L['Defensives'],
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
