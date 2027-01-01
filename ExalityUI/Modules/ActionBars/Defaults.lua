---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIActionBarsDefinitions
local definitions = EXUI:GetModule('action-bars-definitions')

---@class EXUIActionBarsDefaults
local defaults = EXUI:GetModule('action-bars-defaults')

defaults.SCHEMA_VERSION = 6
defaults._barTemplates = {}

local function textDefaults(overrides)
    local text = {
        useGlobal = true,
        enabled = true,
        font = 'DMSans',
        fontSize = 12,
        fontFlag = 'OUTLINE',
        fontShadow = false,
        fontShadowX = 1,
        fontShadowY = -1,
        fontShadowColor = { r = 0, g = 0, b = 0, a = 1 },
        anchorPoint = 'BOTTOMRIGHT',
        relativePoint = 'BOTTOMRIGHT',
        xOffset = -2,
        yOffset = 2,
        color = { r = 1, g = 1, b = 1, a = 1 },
    }
    if overrides then
        for key, value in pairs(overrides) do
            text[key] = value
        end
    end
    return text
end

defaults.GLOBAL = {
    width = 36,
    height = 36,
    zoom = EXUI.const.iconZoom,
    showBorder = true,
    showBackdrop = true,
    backdropColor = { r = 0, g = 0, b = 0, a = 0.5 },
    useMasque = false,
    masqueSkin = 'ExalityUI Square',
    buttonStyle = 'default',
    showCooldownSwipe = true,
    showCooldownText = true,
    hideCooldownCharge = false,
    glowType = 'libbuttonglow',
    glowColor = { r = 0.95, g = 0.95, b = 0.32, a = 1 },
    glowFrequency = 0.25,
    glowFrameLevel = 8,
    glowPixelLines = 8,
    glowPixelLength = 8,
    glowPixelThickness = 1,
    glowPixelBorder = true,
    glowAutoCastParticles = 4,
    glowAutoCastScale = 1,
    glowProcDuration = 1,
    glowProcStartAnim = true,
    visibility = 'always',
    hotkey = textDefaults(),
    count = textDefaults({
        fontSize = 14,
        anchorPoint = 'TOPRIGHT',
        relativePoint = 'TOPRIGHT',
        yOffset = -2,
    }),
    macro = textDefaults({
        enabled = false,
        fontSize = 10,
        anchorPoint = 'BOTTOM',
        relativePoint = 'BOTTOM',
        xOffset = 0,
    }),
    cooldown = textDefaults({
        fontSize = 16,
        anchorPoint = 'CENTER',
        relativePoint = 'CENTER',
        xOffset = 0,
        yOffset = 0,
    }),
}

defaults.BAR1_STATES = {
    enabled = true,
    possess = true,
    actionbar = false,
    default = 0,
    ctrl = 0,
    alt = 0,
    shift = 0,
    stance = {
        DRUID = { bear = 9, cat = 7, prowl = 8 },
        ROGUE = { stealth = 7 },
        EVOKER = { soar = 7 },
    },
}

defaults.BAR = {
    useGlobalSize = true,
    useGlobalAppearance = true,
    useGlobalStyle = true,
    useGlobalText = true,
    enable = true,
    name = 'Bar',
    width = 36,
    height = 36,
    zoom = EXUI.const.iconZoom,
    showBorder = true,
    useMasque = false,
    masqueSkin = 'ExalityUI Square',
    buttonStyle = 'default',
    showCooldownSwipe = true,
    showCooldownText = true,
    visibility = 'always',
    anchorPoint = 'BOTTOM',
    relativeAnchor = 'BOTTOM',
    xOffset = 0,
    yOffset = 0,
    orientation = 'horizontal',
    numButtons = 12,
    buttonsPerRow = 12,
    paddingX = 2,
    paddingY = 2,
    growHorizontal = 'right',
    growVertical = 'up',
    showBackdrop = true,
    backdropColor = { r = 0, g = 0, b = 0, a = 0.5 },
    hotkey = textDefaults(),
    count = defaults.GLOBAL.count,
    macro = defaults.GLOBAL.macro,
    cooldown = defaults.GLOBAL.cooldown,
}

defaults.MICRO_MENU = {
    enable = true,
    anchorPoint = 'BOTTOMRIGHT',
    relativeAnchor = 'BOTTOMRIGHT',
    xOffset = -4,
    yOffset = 4,
    orientation = 'horizontal',
    order = 'default',
    visibility = 'always',
    scale = 1,
}

defaults.BAGS = {
    enable = true,
    anchorPoint = 'BOTTOMRIGHT',
    relativeAnchor = 'BOTTOMRIGHT',
    xOffset = -6,
    yOffset = 39,
    visibility = 'always',
    scale = 1,
}

defaults.BuildBarDefaults = function(self, barId)
    local def = definitions:Get(barId)
    local bar = EXUI.utils.deepCloneTable(self.BAR)
    bar.name = def and def.label or barId
    bar.enable = def and def.defaultEnabled or false
    bar.numButtons = def and def.numButtons or 12
    bar.buttonsPerRow = def and def.numButtons or 12
    if def and def.defaultAnchor then
        bar.anchorPoint = def.defaultAnchor.point
        bar.relativeAnchor = def.defaultAnchor.relativePoint
        bar.xOffset = def.defaultAnchor.x
        bar.yOffset = def.defaultAnchor.y
    end
    if barId == 'extra' then
        bar.showBlizzardArtwork = false
    end
    if barId == 'bar1' then
        bar.states = EXUI.utils.deepCloneTable(self.BAR1_STATES)
    end
    bar.hotkey = EXUI.utils.deepCloneTable(self.GLOBAL.hotkey)
    bar.count = EXUI.utils.deepCloneTable(self.GLOBAL.count)
    bar.macro = EXUI.utils.deepCloneTable(self.GLOBAL.macro)
    bar.cooldown = EXUI.utils.deepCloneTable(self.GLOBAL.cooldown)
    return bar
end

defaults.BuildFullDefaults = function(self)
    local db = {
        enable = false,
        global = EXUI.utils.deepCloneTable(self.GLOBAL),
        bars = {},
        microMenu = EXUI.utils.deepCloneTable(self.MICRO_MENU),
        bags = EXUI.utils.deepCloneTable(self.BAGS),
    }
    for _, barId in ipairs(definitions.ALL_BAR_IDS) do
        db.bars[barId] = self:BuildBarDefaults(barId)
    end
    db.__exuiDefaultsVersion = self.SCHEMA_VERSION
    return db
end

defaults.GetBarTemplate = function(self, barId)
    if not self._barTemplates[barId] then
        self._barTemplates[barId] = self:BuildBarDefaults(barId)
    end
    return self._barTemplates[barId]
end

local TEXT_BLOCK_KEYS = { 'hotkey', 'count', 'macro', 'cooldown' }

local function mergeMissingKeys(target, template)
    for key, value in pairs(template) do
        if target[key] == nil then
            target[key] = type(value) == 'table' and EXUI.utils.deepCloneTable(value) or value
        end
    end
end

local function mergeTextBlocks(target, template)
    if type(target) ~= 'table' or type(template) ~= 'table' then
        return
    end
    for _, key in ipairs(TEXT_BLOCK_KEYS) do
        if type(target[key]) == 'table' and type(template[key]) == 'table' then
            mergeMissingKeys(target[key], template[key])
        end
    end
end

---Before version 6 the position was the one of the frame of Blizzard, which is much bigger than the button. Keeps the
---button where it was. Without the artwork it was in the top left corner, bars centered on the screen are centered now.
local function migrateExtraPosition(db)
    local bar = db.bars and db.bars.extra
    if not bar or not bar.yOffset then
        return
    end
    local point = bar.anchorPoint or 'BOTTOM'
    if point == 'BOTTOM' and (bar.relativeAnchor or point) == 'BOTTOM' and (bar.xOffset or 0) == 0 and bar.yOffset == 160 then
        -- Never moved
        bar.yOffset = definitions:Get('extra').defaultAnchor.y
        return
    end
    local source = bar.useGlobalSize ~= false and (db.global or defaults.GLOBAL) or bar
    local width, height = source.width or defaults.GLOBAL.width, source.height or defaults.GLOBAL.height
    local frameWidth, frameHeight = bar.showBlizzardArtwork and 256 or 250, 120
    local x, y = 0, frameHeight / 2 - 64
    if not bar.showBlizzardArtwork then
        local buttonFrame = math.max(width, height) + 8
        x, y = (buttonFrame - frameWidth) / 2, (frameHeight - buttonFrame) / 2
    end
    local sideX = point:find('LEFT') and -0.5 or point:find('RIGHT') and 0.5 or 0
    local sideY = point:find('BOTTOM') and -0.5 or point:find('TOP') and 0.5 or 0
    local parentPoint = bar.relativeAnchor or point
    local isCentered = sideX == 0 and not parentPoint:find('LEFT') and not parentPoint:find('RIGHT')
    if not isCentered or (bar.xOffset or 0) ~= 0 then
        bar.xOffset = (bar.xOffset or 0) + x + sideX * (width - frameWidth)
    end
    bar.yOffset = bar.yOffset + y + sideY * (height - frameHeight)
end

defaults.MergeIntoDB = function(self, db)
    if db.__exuiDefaultsVersion == self.SCHEMA_VERSION then
        return db
    end

    if db.enable == nil then
        db.enable = false
    end

    if (db.__exuiDefaultsVersion or 0) < 6 then
        migrateExtraPosition(db)
    end

    if not db.global then
        db.global = EXUI.utils.deepCloneTable(self.GLOBAL)
    else
        mergeMissingKeys(db.global, self.GLOBAL)
        mergeTextBlocks(db.global, self.GLOBAL)
    end

    db.bars = db.bars or {}
    for _, barId in ipairs(definitions.ALL_BAR_IDS) do
        if not db.bars[barId] then
            db.bars[barId] = self:BuildBarDefaults(barId)
        else
            local template = self:GetBarTemplate(barId)
            mergeMissingKeys(db.bars[barId], template)
            mergeTextBlocks(db.bars[barId], template)
            if barId == 'bar1' and not db.bars[barId].states then
                db.bars[barId].states = EXUI.utils.deepCloneTable(self.BAR1_STATES)
            end
            if barId == 'extra' and db.bars[barId].showBlizzardArtwork == nil then
                db.bars[barId].showBlizzardArtwork = false
            end
        end
    end

    if not db.microMenu then
        db.microMenu = EXUI.utils.deepCloneTable(self.MICRO_MENU)
    else
        mergeMissingKeys(db.microMenu, self.MICRO_MENU)
    end

    if not db.bags then
        db.bags = EXUI.utils.deepCloneTable(self.BAGS)
    else
        mergeMissingKeys(db.bags, self.BAGS)
    end

    db.__exuiDefaultsVersion = self.SCHEMA_VERSION
    return db
end
