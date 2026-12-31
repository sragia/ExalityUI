---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local LSM = LibStub('LibSharedMedia-3.0')

local L = EXUI.L

---@class EXUIStyles
local styles = EXUI:GetModule('styles')

---@class EXUIOnboardingLayout
local layout = EXUI:GetModule('onboarding-layout')

-- Draws the setup's pieces as a small game screen. Everything inside a canvas uses real UI sizes and is scaled down.
---@class EXUIOnboardingStage
local stage = EXUI:GetModule('onboarding-stage')

local DEFAULT_TEXTURE = 'ExalityUI Status Bar'
local SOLID = [[Interface\Buttons\WHITE8X8]]
local CIRCLE_MASK = [[Interface\CharacterFrame\TempPortraitAlphaMask]]
local ARROW = [[Interface\Minimap\MinimapArrow]]
local MIN_TEXT_PIXELS = 5
local WANTED_TEXT_PIXELS = 8
local SNAP_PIXELS = 6
local DRAG_START = 4
local GUIDE_LEVEL = 100
local BLACK = { 0, 0, 0, 1 }
local CLASS_ICON = [[Interface\Icons\ClassIcon_%s]]
local ENEMY_ICON = [[Interface\Icons\Achievement_Character_Orc_Male]]
local EMPTY = { 0.09, 0.08, 0.08, 0.9 }
local MANA = { 0.2, 0.4, 0.84, 1 }
local CAST = { 1, 0.54, 0.12, 1 }
local DARK = { 0.125, 0.125, 0.125, 1 }
local ENEMY = { 0.78, 0.25, 0.2, 1 }
local EXPERIENCE = { 0.48, 0.25, 0.84, 1 }
local LINE = { 0.6, 0.6, 0.58, 0.55 }
local TITLE = { 0.91, 0.78, 0.35, 0.9 }

local BUFF_ICONS = {
    [[Interface\Icons\Spell_Holy_WordFortitude]], [[Interface\Icons\Spell_Nature_Regeneration]],
    [[Interface\Icons\Spell_Holy_MagicalSentry]], [[Interface\Icons\Ability_Warrior_BattleShout]],
    [[Interface\Icons\Spell_Nature_Rejuvenation]], [[Interface\Icons\INV_Misc_Food_15]],
}
local DEBUFF_ICONS = {
    [[Interface\Icons\Spell_Shadow_ShadowWordPain]], [[Interface\Icons\Spell_Fire_Immolation]],
    [[Interface\Icons\Spell_Shadow_CurseOfTounges]], [[Interface\Icons\Ability_Rogue_Rupture]],
    [[Interface\Icons\Spell_Nature_CorrosiveBreath]],
}
local DEFENSIVE_ICONS = {
    [[Interface\Icons\Spell_Holy_DivineIntervention]], [[Interface\Icons\Ability_Warrior_ShieldWall]],
    [[Interface\Icons\Spell_Holy_PainSupression]],
}
local MEMBERS = {
    { name = 'Mira', class = 'PRIEST', health = 0.85 },
    { name = 'Tobin', class = 'PALADIN', health = 0.74 },
    { name = 'Ysolde', class = 'MAGE', health = 0.93 },
    { name = 'Fenn', class = 'HUNTER', health = 0.52 },
    { name = 'Bram', class = 'WARRIOR', health = 1 },
    { name = 'Sela', class = 'DRUID', health = 0.66 },
    { name = 'Corin', class = 'ROGUE', health = 0.88 },
}

local function classColor(class)
    local color = RAID_CLASS_COLORS[class]
    return { color.r, color.g, color.b, 1 }
end

local function setMasked(cell, texture, mask)
    local current = cell.masked[texture]
    if current == mask then
        return
    end
    if current then
        texture:RemoveMaskTexture(current)
    end
    if mask then
        texture:AddMaskTexture(mask)
    end
    cell.masked[texture] = mask
end

------------------------------------------------------------
-- Cells: one bar or icon of a piece

local function createCell(frame)
    local cell = { masked = {} }
    cell.Back = frame:CreateTexture(nil, 'BACKGROUND')
    cell.Fill = frame:CreateTexture(nil, 'BORDER')
    cell.Fill:SetPoint('TOPLEFT', cell.Back)
    cell.Fill:SetPoint('BOTTOMLEFT', cell.Back)
    cell.Icon = frame:CreateTexture(nil, 'ARTWORK')
    cell.Icon:SetAllPoints(cell.Back)
    return cell
end

local function applyShape(piece, cell, look, isIcon)
    local style = piece.canvas.shaped and styles:Get(look.style)
    if not style then
        setMasked(cell, cell.Back, nil)
        setMasked(cell, cell.Fill, nil)
        setMasked(cell, cell.Icon, nil)
        if cell.Border then
            cell.Border:Hide()
        end
        return
    end
    if not cell.Mask then
        cell.Mask = piece.frame:CreateMaskTexture()
        cell.Mask:SetAllPoints(cell.Back)
        cell.Border = piece.frame:CreateTexture(nil, 'OVERLAY')
        cell.Border:SetAllPoints(cell.Back)
        cell.Border:SetVertexColor(0, 0, 0, 1)
    end
    cell.Mask:SetTexture(style.mask, 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
    if isIcon then
        cell.Mask:ClearTextureSlice()
    else
        styles:ApplySlices(cell.Mask, style.margins)
    end
    cell.Border:SetTexture(style.border)
    styles:ApplySlices(cell.Border, style.margins)
    cell.Border:Show()
    setMasked(cell, cell.Back, cell.Mask)
    setMasked(cell, cell.Fill, cell.Mask)
    setMasked(cell, cell.Icon, cell.Mask)
end

local function setText(piece, look, x, y, width, height, justify, text)
    local scale = piece.canvas.pixelScale
    local size = math.min(height * 0.65, math.max(12, WANTED_TEXT_PIXELS / scale))
    if not text or not piece.canvas.texts or size * scale < MIN_TEXT_PIXELS then
        return
    end
    piece.usedTexts = piece.usedTexts + 1
    local label = piece.texts[piece.usedTexts]
    if not label then
        label = piece.frame:CreateFontString(nil, 'OVERLAY', nil, 7)
        label:SetWordWrap(false)
        piece.texts[piece.usedTexts] = label
    end
    label:SetFont(look.fontPath, size, 'OUTLINE')
    label:SetJustifyH(justify)
    label:ClearAllPoints()
    label:SetPoint('LEFT', piece.frame, 'TOPLEFT', x + 6, -y - height / 2)
    label:SetWidth(math.max(1, width - 12))
    label:SetText(text)
    label:Show()
end

-- Always as a gradient, so a cell that had one before gets rid of it.
local function colorFill(cell, look, spec)
    local fill = spec.fill
    local from = { r = fill[1], g = fill[2], b = fill[3], a = fill[4] }
    local to = from
    if spec.gradient and look.barFill == 'gradient' then
        to = EXUI.barGradient:DefaultEnd(from)
    end
    cell.Fill:SetGradient(EXUI.barGradient:GetTextureGradient(look.gradientDirection, from, to))
end

-- x and y are the top left corner inside the piece. gradient: the real bar can have one.
-- spec: back, fill, gradient, value, texture, icon, left, center, right
local function drawCell(piece, look, x, y, width, height, spec)
    piece.usedCells = piece.usedCells + 1
    local cell = piece.cells[piece.usedCells]
    if not cell then
        cell = createCell(piece.frame)
        piece.cells[piece.usedCells] = cell
    end
    cell.Back:ClearAllPoints()
    cell.Back:SetPoint('TOPLEFT', piece.frame, 'TOPLEFT', x, -y)
    cell.Back:SetSize(width, height)
    cell.Back:SetColorTexture(unpack(spec.back or EMPTY))
    cell.Back:Show()
    cell.Fill:SetShown(spec.fill ~= nil)
    if spec.fill then
        cell.Fill:SetTexture(spec.flat and SOLID or look.texturePath)
        colorFill(cell, look, spec)
        cell.Fill:SetWidth(math.max(0.1, width * (spec.value or 1)))
    end
    cell.Icon:SetShown(spec.icon ~= nil)
    if spec.icon then
        cell.Icon:SetTexture(spec.icon)
        cell.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if spec.flat then
        applyShape(piece, cell, {}, false)
    else
        applyShape(piece, cell, look, spec.icon ~= nil)
    end
    setText(piece, look, x, y, spec.right and width * (#spec.right > 6 and 0.4 or 0.62) or width, height, 'LEFT', spec.left)
    setText(piece, look, x, y, width, height, 'CENTER', spec.center)
    setText(piece, look, x, y, width, height, 'RIGHT', spec.right)
    return cell
end

local function drawIcons(piece, look, icons, count, size, gap, perRow, x, y)
    for index = 0, count - 1 do
        local row = math.floor(index / perRow)
        local inRow = math.min(perRow, count - row * perRow)
        local width = math.min(count, perRow) * (size + gap)
        local pad = (width - inRow * (size + gap)) / 2
        drawCell(piece, look, (x or 0) + pad + (index % perRow) * (size + gap), (y or 0) + row * (size + gap), size,
            size, { icon = icons[index % #icons + 1] })
    end
end

-- Text on small windows is drawn as lines.
local function drawLines(piece, look, x, y, width, rows, height)
    for index, row in ipairs(rows) do
        drawCell(piece, look, x, y + (index - 1) * height, width * row[1], height * 0.42,
            { back = row[2] and TITLE or LINE, flat = true })
    end
end

local HEALTH_TEXTS = {
    percent = function(value) return string.format('%d%%', value * 100) end,
    amount = function(value) return string.format('%.1fM', value * 2.1) end,
    both = function(value) return string.format('%.1fM %d%%', value * 2.1, value * 100) end,
}

local function healthText(look, value)
    local format = HEALTH_TEXTS[look.healthText]
    return format and format(value)
end

local function healthSpec(look, class, value, name)
    local color = classColor(class)
    local dark = look.healthColor == 'dark'
    return {
        fill = dark and DARK or color,
        gradient = true,
        back = dark and color or { color[1] * 0.2, color[2] * 0.2, color[3] * 0.2, 1 },
        value = value,
        left = name,
        right = string.format('%d%%', value * 100),
    }
end

------------------------------------------------------------
-- What each kind of piece looks like

local DRAW = {}

DRAW.unit = function(piece, look, data)
    local width, height = data.width, data.height
    local _, playerClass = UnitClass('player')
    if data.unit == 'player' or data.unit == 'targettarget' then
        local spec = healthSpec(look, playerClass, 0.86, look.playerName)
        if data.unit == 'player' then
            spec.right = healthText(look, 0.86)
        end
        drawCell(piece, look, 0, 0, width, height, spec)
    elseif data.unit == 'pet' then
        drawCell(piece, look, 0, 0, width, height, { fill = { 0.3, 0.7, 0.3, 1 }, gradient = true })
    elseif data.unit == 'focus' then
        drawCell(piece, look, 0, 0, width, height, healthSpec(look, 'PRIEST', 0.7))
    else
        local dark = look.healthColor == 'dark'
        drawCell(piece, look, 0, 0, width, height, { fill = dark and DARK or ENEMY, back = dark and ENEMY or nil,
            gradient = true, value = 0.64, left = layout:GetLabel('target'), right = healthText(look, 0.64) })
    end
    if data.unit == 'player' or data.unit == 'target' then
        if look.powerBar then
            drawCell(piece, look, 1, height - 7, width - 2, 6, { fill = look.powerColor or MANA, gradient = true, value = 0.8,
                flat = true })
        end
        if look.portrait then
            drawCell(piece, look, data.unit == 'player' and -height - layout.PORTRAIT_GAP or width + layout.PORTRAIT_GAP, 0,
                height, height, { icon = data.unit == 'player' and CLASS_ICON:format(playerClass) or ENEMY_ICON, flat = true })
        end
    end
    if data.unit == 'player' and data.castbar then
        local castHeight = layout.FRAME_CAST_HEIGHT
        drawCell(piece, look, 0, -castHeight - 2, width, castHeight, { fill = CAST, value = 0.58, right = '1.2' })
    elseif data.unit == 'target' and data.castbar then
        drawCell(piece, look, 0, height + layout.TOT_HEIGHT + 4, width, layout.TARGET_CAST_HEIGHT,
            { fill = CAST, value = 0.35 })
    end
    local aura = layout.TARGET_AURA
    if data.buffs then
        drawIcons(piece, look, BUFF_ICONS, 3, aura, 1, 8, 0, -aura - 2)
    end
    if data.debuffs then
        drawIcons(piece, look, DEBUFF_ICONS, 4, aura, 1, 8,
            width + 2 + (look.portrait and height + layout.PORTRAIT_GAP or 0), (height - aura) / 2)
    end
    if data.debuffBars then
        local bar = layout.TARGET_BAR
        for index = 0, 2 do
            local y = -data.cover.top + index * (bar + layout.TARGET_BAR_GAP)
            drawCell(piece, look, 0, y, bar, bar, { icon = DEBUFF_ICONS[index + 1] })
            drawCell(piece, look, bar, y, width - bar, bar, { fill = { 0.61, 0.25, 0.82, 1 }, value = 0.3 + index * 0.25 })
        end
    end
end

DRAW.party = function(piece, look, data)
    local _, playerClass = UnitClass('player')
    for index = 0, 4 do
        local member = MEMBERS[index]
        local x = data.horizontal and index * (data.unitWidth + 2) or 0
        local y = data.horizontal and 0 or index * (data.unitHeight + 2)
        drawCell(piece, look, x, y, data.unitWidth, data.unitHeight, member
            and healthSpec(look, member.class, member.health, member.name)
            or healthSpec(look, playerClass, 0.86, look.playerName))
    end
end

DRAW.raid = function(piece, look, data)
    for index = 0, data.columns * data.rows - 1 do
        local member = MEMBERS[index % #MEMBERS + 1]
        local spec = healthSpec(look, member.class, 1 - (index * 7 % 45) / 100, member.name)
        spec.right = nil
        drawCell(piece, look, index % data.columns * (data.unitWidth + 1),
            math.floor(index / data.columns) * (data.unitHeight + 1), data.unitWidth, data.unitHeight, spec)
    end
end

DRAW.castbar = function(piece, look, data)
    drawCell(piece, look, 0, 0, data.width, data.height, { fill = CAST, value = 0.58, right = '1.2',
        left = layout:GetLabel('castbar') })
end

DRAW.resource = function(piece, look, data)
    drawCell(piece, look, 0, 0, data.width, data.height, { fill = look.powerColor or MANA, gradient = true, value = 0.72,
        center = '72' })
end

DRAW.points = function(piece, look, data)
    if data.count == 1 then
        drawCell(piece, look, 0, 0, data.width, data.height, { fill = look.pointColor, gradient = true, value = 0.45 })
        return
    end
    local gap = 3
    local width = (data.width - (data.count - 1) * gap) / data.count
    for index = 0, data.count - 1 do
        drawCell(piece, look, index * (width + gap), 0, width, data.height,
            { fill = index < math.ceil(data.count / 2) and look.pointColor or nil, gradient = true })
    end
end

DRAW.icons = function(piece, look, data)
    drawIcons(piece, look, data.icons, #data.icons, data.size, data.gap, data.perRow)
end

DRAW.bars = function(piece, look, data)
    for index, icon in ipairs(data.icons) do
        local y = (index - 1) * 26
        drawCell(piece, look, 0, y, 22, 22, { icon = icon })
        drawCell(piece, look, 22, y, data.width - 22, 22, { fill = { 0.25, 0.55, 1, 1 }, gradient = true,
            value = 1 - index * 0.17 })
    end
end

DRAW.buttons = function(piece, look, data)
    local gap = layout.BUTTON_GAP
    local count = data.count or 12
    local size = (data.width - (data.perRow - 1) * gap) / data.perRow
    local definitions = EXUI:GetModule('action-bars-definitions')
    for index = 0, count - 1 do
        local slot = data.bar and definitions:GetActionSlot('bar' .. data.bar, index + 1, 1)
        drawCell(piece, look, index % data.perRow * (size + gap), math.floor(index / data.perRow) * (size + gap), size,
            size, { icon = slot and C_ActionBar.GetActionTexture(slot) or nil })
    end
end

DRAW.menu = function(piece, look, data)
    local button = data.width / 12
    for index = 0, 11 do
        drawCell(piece, look, index * button, data.bagsHeight + 4, button - 3, data.menuHeight - 6,
            { back = { 0.23, 0.19, 0.19, 1 } })
    end
    for index = 0, 4 do
        drawCell(piece, look, data.width - (index + 1) * 44, 2, 41, 41, { back = { 0.3, 0.23, 0.16, 1 } })
    end
end

DRAW.minimap = function(piece, look, data)
    local size = data.width
    local cell = drawCell(piece, look, 0, 0, size, size, { back = { 0.27, 0.36, 0.2, 1 }, flat = true })
    if not piece.MapMask then
        piece.MapMask = piece.frame:CreateMaskTexture()
        piece.MapMask:SetAllPoints()
        piece.Arrow = piece.frame:CreateTexture(nil, 'OVERLAY')
        piece.Arrow:SetTexture(ARROW)
        piece.Arrow:SetPoint('CENTER')
        piece.Arrow:SetSize(40, 40)
    end
    if data.shape == 'circle' then
        piece.MapMask:ClearTextureSlice()
        piece.MapMask:SetTexture(CIRCLE_MASK, 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
    elseif data.shape == 'round' then
        local style = styles:Get('round-10')
        piece.MapMask:SetTexture(style.mask, 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
        styles:ApplySlices(piece.MapMask, style.margins)
    end
    setMasked(cell, cell.Back, data.shape ~= 'square' and piece.MapMask or nil)
end

DRAW.chat = function(piece, look, data)
    drawCell(piece, look, 0, 0, data.width, data.height, { back = { 0.05, 0.04, 0.04, 0.75 }, flat = true })
    for index = 0, 2 do
        drawCell(piece, look, 4 + index * 78, data.height + 2, 74, layout.CHAT_TABS - 6,
            { back = { 0.11, 0.09, 0.1, 1 }, flat = true })
    end
    drawLines(piece, look, 10, 26, data.width - 20, { { 0.7 }, { 0.5 }, { 0.85 }, { 0.4 }, { 0.62 } }, 28)
end

DRAW.meter = function(piece, look, data)
    drawCell(piece, look, 0, 0, data.width, 22, { back = { 0.11, 0.09, 0.1, 1 }, flat = true })
    local rows = data.rows or 6
    local height = (data.height - 24) / rows
    for index = 1, rows do
        local member = MEMBERS[data.healing and #MEMBERS - index or index]
        drawCell(piece, look, 0, 24 + (index - 1) * height, data.width, height - 1,
            { fill = classColor(member.class), gradient = true, value = 1.05 - index * 0.13, left = member.name })
    end
end

DRAW.tracker = function(piece, look, data)
    drawLines(piece, look, 0, 0, data.width, { { 1, true }, { 0.7, true }, { 0.8 }, { 0.6 }, { 0.65, true }, { 0.75 } }, 28)
end

DRAW.button = function(piece, look, data)
    drawCell(piece, look, 0, 0, data.width, data.height, { back = { 0, 0, 0, 0.8 }, flat = true,
        center = layout:GetLabel(data.id) })
end

DRAW.xpBar = function(piece, look, data)
    drawCell(piece, look, 0, 0, data.width, data.height, { fill = EXPERIENCE, value = 0.44 })
    local text = layout.XP_TEXT * 2
    setText(piece, look, 0, -layout.XP_TEXT, data.width, text, 'LEFT', string.format(L['Level %d'], UnitLevel('player')))
    setText(piece, look, 0, -layout.XP_TEXT, data.width, text, 'RIGHT', '44%')
end

local INFO_SAMPLES = { FPS = '120fps', Clock = '20:15', Gold = '88,487g' }

DRAW.info = function(piece, look, data)
    for index, name in ipairs(data.texts) do
        setText(piece, look, (index - 1) * layout.INFO_WIDTH, 0, layout.INFO_WIDTH, data.height, 'CENTER',
            INFO_SAMPLES[name] or L[name])
    end
end

local PLATES = {
    threat = { { 0.49, 0.18, 0.85, 1 }, { 0.82, 0.2, 0.2, 1 } },
    single = { { 0.82, 0.2, 0.2, 1 }, { 0.82, 0.2, 0.2, 1 } },
    health = { { 0.85, 0.6, 0, 1 }, { 0.15, 0.7, 0.15, 1 } },
}

DRAW.plates = function(piece, look, data)
    local colors = PLATES[data.color]
    local width, height = data.plateWidth, data.plateHeight
    for index = 1, 2 do
        drawCell(piece, look, (index - 1) * 60, (index - 1) * (height + 14), width, height,
            { fill = colors[index], gradient = true, value = index == 1 and 0.55 or 0.95, left = L['Enemy'], right = index == 1 and '55%' or '95%' })
    end
    local y = 2 * (height + 14)
    local spec = healthSpec(look, 'PRIEST', 1, MEMBERS[1].name)
    if data.friendly == 'names' then
        setText(piece, look, 30, y, width, height, 'CENTER', MEMBERS[1].name)
    elseif data.friendly == 'bars' then
        drawCell(piece, look, 30, y, width, height, spec)
    end
end

DRAW.auras = function(piece, look, data)
    local icons = data.size == layout.DEFENSIVE and DEFENSIVE_ICONS or data.harmful and DEBUFF_ICONS or BUFF_ICONS
    drawIcons(piece, look, icons, data.count, data.size, data.size == layout.DEFENSIVE and 6 or 4, data.count)
end

-- A game window for the Windows step
DRAW.window = function(piece, look, data)
    local custom = data.custom
    local width, height = data.width, data.height
    local item = custom and { 0.23, 0.19, 0.2, 1 } or { 0.42, 0.33, 0.2, 1 }
    drawCell(piece, look, 0, 0, width, height,
        { back = custom and { 0.1, 0.08, 0.09, 1 } or { 0.23, 0.17, 0.1, 1 }, flat = true })
    drawCell(piece, look, 0, 0, width, 14,
        { back = custom and EXFrames.Theme.accentDark or { 0.5, 0.38, 0.2, 1 }, flat = true })
    local function block(x, y, w, h, color)
        drawCell(piece, look, x * width, 14 + y * (height - 14), w * width, h * (height - 14),
            { back = color or item, flat = true })
    end
    if data.window == 'bags' then
        for index = 0, 17 do
            block(0.06 + index % 6 * 0.15, 0.1 + math.floor(index / 6) * 0.29, 0.12, 0.22)
        end
    elseif data.window == 'characterFrame' then
        for row = 0, 2 do
            block(0.06, 0.1 + row * 0.29, 0.1, 0.22)
            block(0.48, 0.1 + row * 0.29, 0.1, 0.22)
        end
        block(0.2, 0.1, 0.24, 0.8, BLACK)
        for row = 0, 3 do
            block(0.65, 0.1 + row * 0.21, 0.28, 0.1)
        end
    elseif data.window == 'talents' then
        for index = 0, 14 do
            block(0.12 + index % 5 * 0.17, 0.1 + math.floor(index / 5) * 0.29, 0.09, 0.18,
                custom and index % 2 == 0 and EXFrames.Theme.accent or nil)
        end
    elseif data.window == 'questLog' then
        block(0.05, 0.08, 0.32, 0.84)
        block(0.41, 0.08, 0.54, 0.84, { 0.27, 0.36, 0.2, 1 })
    elseif data.window == 'merchant' then
        for index = 0, 5 do
            block(0.05 + index % 2 * 0.47, 0.1 + math.floor(index / 2) * 0.29, 0.43, 0.22)
        end
    else
        for row = 0, 2 do
            block(0.06, 0.1 + row * 0.29, 0.1, 0.22, { 0.54, 0.31, 0.82, 1 })
            block(0.2, 0.14 + row * 0.29, 0.62 - row * 0.1, 0.12)
        end
    end
end

------------------------------------------------------------
-- Canvas

local function drawOutline(owner, frame, color, thickness)
    if not owner.Outline then
        local edges = {}
        for _, points in ipairs({ { 'TOPLEFT', 'TOPRIGHT' }, { 'BOTTOMLEFT', 'BOTTOMRIGHT' }, { 'TOPLEFT', 'BOTTOMLEFT' },
            { 'TOPRIGHT', 'BOTTOMRIGHT' } }) do
            local edge = frame:CreateTexture(nil, 'OVERLAY', nil, 6)
            edge:SetPoint(points[1])
            edge:SetPoint(points[2])
            table.insert(edges, edge)
        end
        owner.Outline = edges
    end
    for index, edge in ipairs(owner.Outline) do
        edge:SetShown(color ~= nil)
        if color then
            edge:SetColorTexture(unpack(color))
            if index <= 2 then
                edge:SetHeight(thickness)
            else
                edge:SetWidth(thickness)
            end
        end
    end
end

-- color: nil hides it
stage.SetOutline = function(self, frame, color)
    drawOutline(frame, frame, color, 2)
end

local function setOutline(piece, color)
    drawOutline(piece, piece.frame, color, 1.5 / (piece.canvas.pixelScale * piece.frame:GetScale()))
end

local function updateOutline(piece)
    local canvas = piece.canvas
    if canvas.selected == piece.id then
        setOutline(piece, EXFrames.Theme.accent)
    elseif canvas.hovered == piece.id then
        setOutline(piece, EXFrames.Theme.white)
    elseif piece.Outline then
        setOutline(piece, nil)
    end
end

local function cursorPosition(content)
    local x, y = GetCursorPosition()
    local scale = content:GetEffectiveScale()
    return x / scale, y / scale
end

local function placePiece(piece, x, y)
    local scale = piece.data.scale
    piece.x, piece.y = x, y
    piece.frame:ClearAllPoints()
    piece.frame:SetPoint('CENTER', piece.canvas.content, 'CENTER', x / scale, y / scale)
end

local function halfSize(data)
    return data.width * data.scale / 2, data.height * data.scale / 2
end

-- Where the center of the dragged piece lines up with something along one axis. axis: 'x' or 'y'
local function snapAxis(piece, axis, position, half)
    local canvas = piece.canvas
    local best, snapped, line = SNAP_PIXELS / canvas.pixelScale, nil, nil
    local function try(target, offset)
        local distance = math.abs(position + offset - target)
        if distance < best then
            best, snapped, line = distance, target - offset, target
        end
    end
    try(0, 0)
    for _, other in pairs(canvas.pieces) do
        if other ~= piece and other.frame:IsShown() and not other.data.sample then
            local width, height = halfSize(other.data)
            local center, size = other[axis], axis == 'x' and width or height
            try(center, 0)
            for _, edge in ipairs({ center - size, center + size }) do
                try(edge, -half)
                try(edge, half)
            end
        end
    end
    return snapped or position, line
end

local function showGuide(guide, axis, line)
    guide:SetShown(line ~= nil)
    if line then
        guide:SetPoint(axis == 'x' and 'TOP' or 'LEFT', axis == 'x' and line or 0, axis == 'x' and 0 or line)
        guide:SetPoint(axis == 'x' and 'BOTTOM' or 'RIGHT', axis == 'x' and line or 0, axis == 'x' and 0 or line)
    end
end

local function hideGuides(canvas)
    canvas.GuideX:Hide()
    canvas.GuideY:Hide()
end

local function updateDrag(piece)
    local canvas, data, drag = piece.canvas, piece.data, piece.drag
    if not IsMouseButtonDown('LeftButton') then
        piece:StopDrag()
        return
    end
    local cursorX, cursorY = cursorPosition(canvas.content)
    local dx, dy = cursorX - drag.cursorX, cursorY - drag.cursorY
    if not drag.moved and math.max(math.abs(dx), math.abs(dy)) * canvas.pixelScale < DRAG_START then
        return
    end
    drag.moved = true
    local halfW, halfH = halfSize(data)
    local limitX = math.max(0, canvas.context.width / 2 - halfW)
    local limitY = math.max(0, canvas.context.height / 2 - halfH)
    local x, lineX = snapAxis(piece, 'x', drag.x + dx, halfW)
    local y, lineY = snapAxis(piece, 'y', drag.y + dy, halfH)
    if IsShiftKeyDown() then
        x, y, lineX, lineY = drag.x + dx, drag.y + dy, nil, nil
    end
    showGuide(canvas.GuideX, 'x', math.abs(x) <= limitX and lineX or nil)
    showGuide(canvas.GuideY, 'y', math.abs(y) <= limitY and lineY or nil)
    placePiece(piece, Clamp(x, -limitX, limitX), Clamp(y, -limitY, limitY))
end

local pieceMethods = {}

function pieceMethods:StartDrag()
    local x, y = cursorPosition(self.canvas.content)
    self.drag = { x = self.x, y = self.y, cursorX = x, cursorY = y }
    self.frame:SetScript('OnUpdate', function()
        updateDrag(self)
    end)
end

function pieceMethods:StopDrag()
    local drag = self.drag
    self.drag = nil
    self.frame:SetScript('OnUpdate', nil)
    hideGuides(self.canvas)
    if drag and drag.moved then
        self.canvas.onMove(self.id, self.x - self.data.baseX, self.y - self.data.baseY)
    end
end

local function createPiece(canvas, id)
    local piece = { canvas = canvas, id = id, cells = {}, texts = {}, usedCells = 0, usedTexts = 0 }
    for name, method in pairs(pieceMethods) do
        piece[name] = method
    end
    local frame = CreateFrame('Frame', nil, canvas.content)
    piece.frame = frame
    if canvas.interactive then
        frame:SetScript('OnEnter', function()
            canvas.hovered = id
            updateOutline(piece)
            GameTooltip:SetOwner(frame, 'ANCHOR_CURSOR')
            GameTooltip:SetText(layout:GetLabel(id))
            GameTooltip:Show()
        end)
        frame:SetScript('OnLeave', function()
            canvas.hovered = nil
            updateOutline(piece)
            GameTooltip:Hide()
        end)
        frame:SetScript('OnMouseDown', function(_, button)
            if button == 'LeftButton' then
                canvas:Select(id)
                piece:StartDrag()
            end
        end)
        frame:SetScript('OnMouseUp', function()
            if piece.drag then
                piece:StopDrag()
            end
        end)
        frame:SetScript('OnHide', function()
            if piece.drag then
                piece.drag.moved = false
                piece:StopDrag()
            end
        end)
        local flash = frame:CreateTexture(nil, 'OVERLAY', nil, 5)
        flash:SetAllPoints()
        flash:SetColorTexture(unpack(EXFrames.Theme.accent))
        flash:SetAlpha(0)
        local group = flash:CreateAnimationGroup()
        local fade = group:CreateAnimation('Alpha')
        fade:SetFromAlpha(0.45)
        fade:SetToAlpha(0)
        fade:SetDuration(0.7)
        piece.Flash = group
    end
    return piece
end

local canvasMethods = {}

function canvasMethods:Select(id)
    local previous = self.selected
    self.selected = id
    for _, pieceID in ipairs({ previous or false, id or false }) do
        if pieceID and self.pieces[pieceID] then
            updateOutline(self.pieces[pieceID])
        end
    end
    if self.onSelect and previous ~= id then
        self.onSelect(id)
    end
end

-- Pieces that changed since the last render light up when flash is set.
function canvasMethods:Render(pieces, context, look, flash)
    self.context = context
    local width, height = self:GetSize()
    local zoom = self.zoom or 1
    local scale = math.max(0.01, math.min(width / context.width, height / context.height) * zoom)
    self.pixelScale = scale
    self.content:SetScale(scale)
    self.content:SetSize(context.width, context.height)
    self.content:SetPoint('CENTER', self, 'CENTER', -(self.focusX or 0) * context.width,
        -(self.focusY or 0) * context.height)
    if self.interactive then
        self.GuideX:SetWidth(1.5 / scale)
        self.GuideY:SetHeight(1.5 / scale)
    end

    local seen = {}
    for order, data in ipairs(pieces) do
        local piece = self.pieces[data.id]
        if not piece then
            piece = createPiece(self, data.id)
            self.pieces[data.id] = piece
        end
        seen[data.id] = true
        piece.data = data
        piece.usedCells, piece.usedTexts = 0, 0
        local frame = piece.frame
        frame:SetFrameLevel(self.content:GetFrameLevel() + 1 + order)
        frame:SetScale(data.scale or 1)
        frame:SetSize(data.width, data.height)
        data.scale = data.scale or 1
        placePiece(piece, data.x, data.y)
        frame:EnableMouse(self.interactive == true and not data.fixed and not data.sample)
        DRAW[data.kind](piece, look, data)
        for index = piece.usedCells + 1, #piece.cells do
            local cell = piece.cells[index]
            cell.Back:Hide()
            cell.Fill:Hide()
            cell.Icon:Hide()
            if cell.Border then
                cell.Border:Hide()
            end
        end
        for index = piece.usedTexts + 1, #piece.texts do
            piece.texts[index]:Hide()
        end
        frame:Show()
        if self.interactive then
            local geometry = string.format('%d:%d:%d:%d:%s', data.x, data.y, data.width, data.height, data.shape or '')
            if flash and piece.geometry ~= geometry then
                piece.Flash:Restart()
            end
            piece.geometry = geometry
            updateOutline(piece)
        end
    end
    for id, piece in pairs(self.pieces) do
        if not seen[id] then
            piece.geometry = nil
            piece.frame:Hide()
        end
    end
    if self.selected and not seen[self.selected] then
        self:Select(nil)
    end
end

---@param options { interactive: boolean?, shaped: boolean?, texts: boolean?, zoom: number?, focusX: number?, focusY: number? }
-- focusX and focusY: what a zoomed canvas centers on, as part of the screen size from its middle
stage.CreateCanvas = function(self, parent, options)
    local canvas = CreateFrame('Frame', nil, parent)
    canvas:SetClipsChildren(true)
    for name, method in pairs(canvasMethods) do
        canvas[name] = method
    end
    for key, value in pairs(options) do
        canvas[key] = value
    end
    canvas.pieces = {}

    local sky = canvas:CreateTexture(nil, 'BACKGROUND', nil, -8)
    sky:SetAllPoints()
    sky:SetTexture(SOLID)
    sky:SetGradient('VERTICAL', CreateColor(0.2, 0.22, 0.18, 1), CreateColor(0.09, 0.12, 0.17, 1))

    local content = CreateFrame('Frame', nil, canvas)
    content:SetPoint('CENTER')
    canvas.content = content

    if options.interactive then
        canvas:EnableMouse(true)
        canvas:SetScript('OnMouseDown', function()
            canvas:Select(nil)
        end)
        local model = CreateFrame('PlayerModel', nil, content)
        model:SetPoint('CENTER', 0, 10)
        model:SetSize(260, 260)
        model:SetScript('OnShow', function(frame)
            frame:SetUnit('player')
        end)
        model:SetUnit('player')
        canvas.Model = model
        local guides = CreateFrame('Frame', nil, content)
        guides:SetAllPoints()
        guides:SetFrameLevel(content:GetFrameLevel() + GUIDE_LEVEL)
        for _, key in ipairs({ 'GuideX', 'GuideY' }) do
            local guide = guides:CreateTexture(nil, 'OVERLAY')
            guide:SetColorTexture(unpack(EXFrames.Theme.accent))
            guide:Hide()
            canvas[key] = guide
        end
    end
    return canvas
end

stage.BuildLook = function(self, look)
    look.texturePath = LSM:Fetch('statusbar', look.texture or DEFAULT_TEXTURE)
    look.fontPath = LSM:Fetch('font', look.font or 'DMSans', true) or EXFrames.assets.font.default()
    look.playerName = UnitName('player')
    return look
end

-- Small sample of frames and icons for the shape and health color cards.
stage.GetSample = function(self)
    return {
        { id = 'player', kind = 'unit', unit = 'player', x = -40, y = 24, width = 180, height = 44 },
        { id = 'castbar', kind = 'castbar', x = -40, y = -24, width = 180, height = 28 },
        { id = 'icons', kind = 'icons', icons = { BUFF_ICONS[5], DEBUFF_ICONS[2] }, x = 94, y = 4, width = 44,
            height = 92, size = 44, gap = 4, perRow = 1 },
    }, { width = 280, height = 126 }
end

stage.GetMinimapSample = function(self, shape)
    return { { id = 'minimap', kind = 'minimap', shape = shape, x = 0, y = 0, width = 110, height = 110 } },
        { width = 230, height = 126 }
end

stage.GetWindowSample = function(self, window, custom)
    return { { id = 'window', kind = 'window', window = window, custom = custom, x = 0, y = 0, width = 180, height = 104 } },
        { width = 230, height = 126 }
end
