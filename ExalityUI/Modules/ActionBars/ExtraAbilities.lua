---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIOptionsEditor
local editor = EXUI:GetModule('editor')

---@class EXUIActionBarsConfigResolver
local configResolver = EXUI:GetModule('action-bars-config-resolver')

---@class EXUIActionBarsExtraAbilities
local extraAbilities = EXUI:GetModule('action-bars-extra-abilities')

---@class EXUIActionBarsManager
local manager = EXUI:GetModule('action-bars-manager')

---@class EXUIActionBarsStyle
local barStyle = EXUI:GetModule('action-bars-style')

extraAbilities.anchorFrame = nil
extraAbilities.applyingLayout = false
extraAbilities.cachedConfig = nil
extraAbilities.pendingStyle = false
extraAbilities.pendingClickThrough = false
extraAbilities.refreshScheduled = false
---@type boolean|nil desired anchor shown state deferred until combat ends
extraAbilities.pendingShown = nil

local ARTWORK_WIDTH, ARTWORK_HEIGHT = 256, 128
local BUTTON_GAP = 4

---Blizzard overlaps the frames next to each other for the artwork around the buttons.
local function getOverlap()
    return -(ExtraAbilityContainer.spacing or 0)
end

---@return number frameWidth
---@return number frameHeight
local function getFrameSize(config, buttonsWidth)
    local width = buttonsWidth + getOverlap() + BUTTON_GAP
    if config.showBlizzardArtwork then
        return math.max(ARTWORK_WIDTH, width), math.max(ARTWORK_HEIGHT, config.height)
    end
    return width, config.height
end

local function getZoneButtons()
    local buttons = {}
    for _, child in ipairs({ ZoneAbilityFrame.SpellButtonContainer:GetChildren() }) do
        if child:IsShown() then
            table.insert(buttons, child)
        end
    end
    table.sort(buttons, function(a, b)
        return (a.layoutIndex or 0) < (b.layoutIndex or 0)
    end)
    return buttons
end

local function getZoneSpacing()
    return ZoneAbilityFrame.SpellButtonContainer.spacing or 0
end

local function getButtonsWidth(frame, config)
    if frame ~= ZoneAbilityFrame then
        return config.width
    end
    local count = math.max(#getZoneButtons(), 1)
    return count * config.width + (count - 1) * getZoneSpacing()
end

---The area of the buttons, without the room around them in the frames of Blizzard.
---@return number width
---@return number insetX how far the frames reach over the buttons on the left
---@return number insetY the same at the top
local function getButtonArea(config)
    local width, insetX, insetRight = 0, nil, nil
    for i, entry in ipairs(ExtraAbilityContainer.frames or {}) do
        local buttonsWidth = getButtonsWidth(entry.frame, config)
        local frameWidth = getFrameSize(config, buttonsWidth)
        insetRight = (frameWidth - buttonsWidth) / 2
        insetX = insetX or insetRight
        width = width + frameWidth - (i > 1 and getOverlap() or 0)
    end
    local emptyWidth, frameHeight = getFrameSize(config, config.width)
    local insetY = (frameHeight - config.height) / 2
    if not insetX then
        return config.width, (emptyWidth - config.width) / 2, insetY
    end
    return width - insetX - insetRight, insetX, insetY
end

local function canModifyExtraFrames()
    return not InCombatLockdown()
end

local function applyFramePosition(frame, config, defaults)
    if not frame then
        return
    end

    local point = config.anchorPoint or defaults.point
    local relativePoint = config.relativeAnchor or defaults.relativePoint
    local x = config.xOffset
    if x == nil then
        x = defaults.x
    end
    local y = config.yOffset
    if y == nil then
        y = defaults.y
    end

    if frame.ClearAllPointsBase then
        frame:ClearAllPointsBase()
        frame:SetPointBase(point, UIParent, relativePoint, EXUI:ScalePixel(x, frame), EXUI:ScalePixel(y, frame))
    else
        frame:ClearAllPoints()
        EXUI:SetPoint(frame, point, UIParent, relativePoint, x, y)
    end
end

local function isEditorActive(frame)
    return frame and frame.editor and frame.editor:IsShown()
end

local function hookHoverTarget(frame, onEnter, onLeave)
    if not frame or frame.__exuiHoverHooked then
        return
    end
    frame.__exuiHoverHooked = true
    frame:HookScript('OnEnter', onEnter)
    frame:HookScript('OnLeave', function()
        C_Timer.After(0.05, onLeave)
    end)
end

extraAbilities.GetAnchorFrame = function(self)
    if not self.anchorFrame then
        local frame = CreateFrame('Frame', 'EXUIExtraAbilitiesAnchor', UIParent)
        frame:SetSize(1, 1)
        frame:SetClampedToScreen(true)
        frame:EnableMouse(false)
        frame:SetPropagateMouseClicks(true)
        self.anchorFrame = frame
    end
    return self.anchorFrame
end

extraAbilities.ConfigureClickThrough = function(self)
    if InCombatLockdown() then
        self.pendingClickThrough = true
        return
    end
    self.pendingClickThrough = false

    local function passThrough(frame)
        if not frame then
            return
        end
        frame:EnableMouse(false)
        if frame.SetPropagateMouseClicks then
            frame:SetPropagateMouseClicks(true)
        end
    end

    passThrough(self.anchorFrame)
    passThrough(ExtraAbilityContainer)
    passThrough(ExtraActionBarFrame)
    passThrough(ZoneAbilityFrame)
    if ZoneAbilityFrame then
        passThrough(ZoneAbilityFrame.SpellButtonContainer)
    end
end

extraAbilities.HookAbilityButtonHover = function(self)
    if not self.hoverHooked or not self._hoverOnEnter then
        return
    end

    if ExtraActionBarFrame and ExtraActionBarFrame.button then
        hookHoverTarget(ExtraActionBarFrame.button, self._hoverOnEnter, self._hoverOnLeave)
    end
    if ZoneAbilityFrame and ZoneAbilityFrame.SpellButtonContainer then
        for _, child in ipairs({ ZoneAbilityFrame.SpellButtonContainer:GetChildren() }) do
            hookHoverTarget(child, self._hoverOnEnter, self._hoverOnLeave)
        end
    end
end

extraAbilities.ClearManagedContainer = function(self)
    if UIParentBottomManagedFrameContainer and ExtraAbilityContainer then
        UIParentBottomManagedFrameContainer.showingFrames[ExtraAbilityContainer] = nil
    end
end

extraAbilities.ApplyPending = function(self)
    if InCombatLockdown() then
        return
    end

    if self.pendingShown ~= nil and self.anchorFrame then
        self.anchorFrame:SetShown(self.pendingShown)
        self.pendingShown = nil
    end

    if not manager.enabled or not self.cachedConfig then
        return
    end
    if not self.pendingStyle and not self.pendingLayout and not self.pendingClickThrough then
        return
    end

    local clickThroughOnly = self.pendingClickThrough and not self.pendingStyle and not self.pendingLayout

    self.pendingStyle = false
    self.pendingLayout = false
    self.pendingClickThrough = false

    if clickThroughOnly then
        self:ConfigureClickThrough()
    else
        self:ApplyStyle(self.cachedConfig)
        self:ApplyLayout()
    end
end

extraAbilities.ApplyLayout = function(self)
    -- A bar that is off has no style, its buttons are still moved into the hidden frame
    local config = self.cachedConfig or self.anchorFrame and self.anchorFrame.exuiBarConfig
    if not ExtraAbilityContainer or not config then
        return
    end
    if InCombatLockdown() then
        self.pendingLayout = true
        return
    end

    self.applyingLayout = true
    self:ClearManagedContainer()

    -- The container keeps the size Blizzard gives it and puts its frames in the top left corner
    local width, insetX, insetY = getButtonArea(config)
    EXUI:SetSize(self.anchorFrame, width, config.height)

    ExtraAbilityContainer:SetParent(self.anchorFrame)
    ExtraAbilityContainer:SetToplevel(false)
    if ExtraAbilityContainer.ClearAllPointsBase then
        ExtraAbilityContainer:ClearAllPointsBase()
        ExtraAbilityContainer:SetPointBase('TOPLEFT', self.anchorFrame, 'TOPLEFT', -insetX, insetY)
    else
        ExtraAbilityContainer:ClearAllPoints()
        ExtraAbilityContainer:SetPoint('TOPLEFT', self.anchorFrame, 'TOPLEFT', -insetX, insetY)
    end

    if ExtraAbilityContainer.Layout then
        ExtraAbilityContainer:Layout()
    end

    self:ConfigureClickThrough()

    self.applyingLayout = false
    self.pendingLayout = false
end

extraAbilities.StyleZoneAbilityFrame = function(self, config)
    if not ZoneAbilityFrame then
        return
    end

    if ZoneAbilityFrame.Style then
        ZoneAbilityFrame.Style:SetShown(config.showBlizzardArtwork == true)
    end

    if ZoneAbilityFrame.SpellButtonContainer then
        for _, child in ipairs({ ZoneAbilityFrame.SpellButtonContainer:GetChildren() }) do
            barStyle:StyleBlizzardAbilityButton(child, 'extra', config)
        end
    end

    local buttonsWidth = getButtonsWidth(ZoneAbilityFrame, config)
    local width, height = getFrameSize(config, buttonsWidth)
    ZoneAbilityFrame:SetSize(width, height)
    if ZoneAbilityFrame.SpellButtonContainer then
        -- Its height is fixed too, with the buttons in the top left corner
        ZoneAbilityFrame.SpellButtonContainer:ClearAllPoints()
        ZoneAbilityFrame.SpellButtonContainer:SetPoint('TOPLEFT', (width - buttonsWidth) / 2, (config.height - height) / 2)
        -- Blizzard does not place them again when their size changes
        for i, button in ipairs(getZoneButtons()) do
            button:ClearAllPoints()
            button:SetPoint('TOPLEFT', (i - 1) * (config.width + getZoneSpacing()), 0)
        end
    end
end

extraAbilities.StyleExtraActionFrame = function(self, config)
    if not ExtraActionBarFrame or not ExtraActionBarFrame.button then
        return
    end

    local button = ExtraActionBarFrame.button
    if button.style then
        button.style:SetShown(config.showBlizzardArtwork == true)
    end

    barStyle:StyleBlizzardAbilityButton(button, 'extra', config)

    ExtraActionBarFrame:SetSize(getFrameSize(config, config.width))
end

extraAbilities.ApplyStyle = function(self, config)
    if not config then
        return
    end
    self.cachedConfig = config

    if not canModifyExtraFrames() then
        self.pendingStyle = true
        return
    end
    self.pendingStyle = false

    local styleSig = barStyle:GetStyleSignature(config)
    local styleChanged = self.appliedStyleSig ~= styleSig
    self.appliedStyleSig = styleSig

    barStyle:Init()

    -- Extra Action chrome only needs a full pass when bar config changes.
    if styleChanged then
        self:StyleExtraActionFrame(config)
    end
    -- Zone ability buttons are recreated by Blizzard; always restyle/hover-hook them.
    self:StyleZoneAbilityFrame(config)
    if styleChanged or self.pendingClickThrough then
        self:ConfigureClickThrough()
    end
    self:HookAbilityButtonHover()
end

extraAbilities.ScheduleDeferredRefresh = function(self, withLayout)
    if not manager.enabled or not self.cachedConfig then
        return
    end
    self.pendingStyle = true
    if withLayout then
        self.pendingLayout = true
    end
    if self.refreshScheduled then
        return
    end
    self.refreshScheduled = true
    C_Timer.After(0, function()
        extraAbilities.refreshScheduled = false
        if not manager.enabled or not extraAbilities.cachedConfig then
            return
        end
        if InCombatLockdown() then
            return
        end
        if extraAbilities.pendingStyle then
            extraAbilities:ApplyStyle(extraAbilities.cachedConfig)
        end
        if extraAbilities.pendingLayout then
            extraAbilities.pendingLayout = false
            extraAbilities:ApplyLayout()
        end
    end)
end

extraAbilities.UpdateVisibilityAlpha = function(self, config, isHovering)
    local frame = self.anchorFrame
    if not frame then
        return
    end

    local shouldShow = config.visibility ~= 'hidden'

    -- Show/Hide on the anchor is protected in combat because the secure
    -- extra ability frames are parented to it; fall back to alpha and
    -- defer the real Show/Hide until combat ends.
    if InCombatLockdown() then
        if frame:IsShown() ~= shouldShow then
            self.pendingShown = shouldShow
        end
        if not shouldShow then
            frame:SetAlpha(0)
            return
        end
    else
        self.pendingShown = nil
        frame:SetShown(shouldShow)
        if not shouldShow then
            return
        end
    end

    if isEditorActive(frame) then
        frame:SetAlpha(1)
    elseif config.visibility == 'hover' then
        frame:SetAlpha(isHovering and 1 or 0)
    else
        frame:SetAlpha(1)
    end
end

extraAbilities.ConfigureMouse = function(self)
    self:ConfigureClickThrough()
end

extraAbilities.Apply = function(self, db)
    if not ExtraAbilityContainer then
        return
    end

    local config = configResolver:GetBarConfig(db, 'extra')
    local frame = self:GetAnchorFrame()
    frame.exuiBarConfig = config

    if not config.enable then
        if InCombatLockdown() then
            frame:SetAlpha(0)
            self.pendingShown = false
        else
            frame:Hide()
            self:ApplyLayout()
        end
        return
    end

    applyFramePosition(frame, config, {
        point = 'BOTTOM',
        relativePoint = 'BOTTOM',
        x = 0,
        y = 280,
    })

    self:ApplyStyle(config)
    self:ApplyLayout()
    self:ConfigureClickThrough()
    self:UpdateVisibilityAlpha(config, frame.isHovering)

    if not self.editorRegistered then
        local actionBars = EXUI:GetModule('action-bars')
        editor:RegisterFrameForEditor(frame, actionBars:GetBarLabel('extra'), function(movedFrame)
            if movedFrame:GetNumPoints() == 0 then
                return
            end
            local point, _, relativePoint, xOfs, yOfs = movedFrame:GetPoint(1)
            if not point then
                return
            end
            xOfs = xOfs or 0
            yOfs = yOfs or 0
            local currentDb = actionBars:GetDB()
            local barDb = currentDb.bars.extra
            barDb.anchorPoint = point
            barDb.relativeAnchor = relativePoint
            barDb.xOffset = xOfs
            barDb.yOffset = yOfs
            actionBars.Data:SetDB(currentDb)
            if not editor.enabled then
                self:Apply(currentDb)
            end
        end, function()
            frame._exuiSavedAlpha = frame:GetAlpha()
            frame:SetAlpha(1)
            self:ApplyLayout()
            frame.editor:SetEditorAsMovable()
        end, function()
            frame.editorMoveOverride = nil
            local actionBars = EXUI:GetModule('action-bars')
            self:ConfigureClickThrough()
            if frame._exuiSavedAlpha then
                frame:SetAlpha(frame._exuiSavedAlpha)
                frame._exuiSavedAlpha = nil
            end
            self:ApplyLayout()
        end, actionBars:GetBarEditorMeta('extra'))
        self.editorRegistered = true
    end
end

extraAbilities.SetupHover = function(self)
    local frame = self.anchorFrame
    if not frame or self.hoverHooked then
        return
    end
    self.hoverHooked = true
    frame.isHovering = false

    local function targetsMouseOver()
        if ExtraActionBarFrame and ExtraActionBarFrame.button and ExtraActionBarFrame.button:IsMouseOver() then
            return true
        end
        if ZoneAbilityFrame and ZoneAbilityFrame.SpellButtonContainer then
            for _, child in ipairs({ ZoneAbilityFrame.SpellButtonContainer:GetChildren() }) do
                if child:IsMouseOver() then
                    return true
                end
            end
        end
        return false
    end

    local function setHover(state)
        if isEditorActive(frame) then
            return
        end
        frame.isHovering = state
        local config = frame.exuiBarConfig
        if config then
            self:UpdateVisibilityAlpha(config, state)
        end
    end

    local function onEnter()
        setHover(true)
    end

    local function onLeave()
        if not targetsMouseOver() then
            setHover(false)
        end
    end

    self._hoverOnEnter = onEnter
    self._hoverOnLeave = onLeave

    self:HookAbilityButtonHover()
end

extraAbilities.InitHooks = function(self)
    if self.hooksInitialized or not ExtraAbilityContainer then
        return
    end
    self.hooksInitialized = true

    hooksecurefunc(ExtraAbilityContainer, 'SetPoint', function()
        if not self.applyingLayout and self.anchorFrame and manager.enabled and canModifyExtraFrames() then
            self:ApplyLayout()
        elseif InCombatLockdown() then
            self.pendingLayout = true
        end
    end)

    if ExtraAbilityContainer.ApplySystemAnchor then
        hooksecurefunc(ExtraAbilityContainer, 'ApplySystemAnchor', function()
            self:ClearManagedContainer()
            if manager.enabled then
                if canModifyExtraFrames() then
                    self:ApplyLayout()
                else
                    self.pendingLayout = true
                end
            end
        end)
    end

    if ExtraAbilityContainer.HighlightSystem then
        hooksecurefunc(ExtraAbilityContainer, 'HighlightSystem', function()
            if ExtraAbilityContainer.Selection then
                ExtraAbilityContainer.Selection:Hide()
            end
        end)
    end

    if ExtraAbilityContainer.UpdateShownState then
        hooksecurefunc(ExtraAbilityContainer, 'UpdateShownState', function()
            if manager.enabled then
                self:ConfigureClickThrough()
                self:ScheduleDeferredRefresh(true)
            end
        end)
    end

    EXUI:RegisterEventHandler('PLAYER_REGEN_ENABLED', 'action-bars-extra-abilities-layout', function()
        extraAbilities:ApplyPending()
    end)

    if ZoneAbilityFrame and ZoneAbilityFrame.UpdateDisplayedZoneAbilities then
        hooksecurefunc(ZoneAbilityFrame, 'UpdateDisplayedZoneAbilities', function()
            extraAbilities:ScheduleDeferredRefresh(true)
        end)
    end

    if ZoneAbilityFrameSpellButtonMixin and ZoneAbilityFrameSpellButtonMixin.Refresh then
        hooksecurefunc(ZoneAbilityFrameSpellButtonMixin, 'Refresh', function()
            extraAbilities:ScheduleDeferredRefresh(false)
        end)
    end

    if ExtraActionBar_Update then
        hooksecurefunc('ExtraActionBar_Update', function()
            extraAbilities:ScheduleDeferredRefresh(true)
        end)
    end
end

extraAbilities.Disable = function(self)
    if self.anchorFrame then
        if InCombatLockdown() then
            self.anchorFrame:SetAlpha(0)
            self.pendingShown = false
        else
            self.anchorFrame:Hide()
        end
    end
    if ExtraAbilityContainer then
        if ExtraAbilityContainer.ClearAllPointsBase then
            ExtraAbilityContainer:ClearAllPointsBase()
        else
            ExtraAbilityContainer:ClearAllPoints()
        end
        ExtraAbilityContainer:SetParent(UIParent)
        if ExtraAbilityContainer.ApplySystemAnchor then
            ExtraAbilityContainer:ApplySystemAnchor()
        end
    end
end

extraAbilities.Init = function(self)
    if not InCombatLockdown() then
        self:GetAnchorFrame()
    end
    self:InitHooks()
end
