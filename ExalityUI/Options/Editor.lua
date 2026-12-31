---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

------------

---@class EXUIOptionsEditor
local editor = EXUI:GetModule('editor')

local ANCHOR_POINTS = {
    'TOPLEFT', 'TOP', 'TOPRIGHT',
    'LEFT', 'CENTER', 'RIGHT',
    'BOTTOMLEFT', 'BOTTOM', 'BOTTOMRIGHT',
}

local ANCHOR_COORDS = {
    TOPLEFT = function(left, bottom, width, height)
        return left, bottom + height
    end,
    TOP = function(left, bottom, width, height)
        return left + width * 0.5, bottom + height
    end,
    TOPRIGHT = function(left, bottom, width, height)
        return left + width, bottom + height
    end,
    LEFT = function(left, bottom, width, height)
        return left, bottom + height * 0.5
    end,
    CENTER = function(left, bottom, width, height)
        return left + width * 0.5, bottom + height * 0.5
    end,
    RIGHT = function(left, bottom, width, height)
        return left + width, bottom + height * 0.5
    end,
    BOTTOMLEFT = function(left, bottom, width, height)
        return left, bottom
    end,
    BOTTOM = function(left, bottom, width, height)
        return left + width * 0.5, bottom
    end,
    BOTTOMRIGHT = function(left, bottom, width, height)
        return left + width, bottom
    end,
}

local function getAnchorCoord(left, bottom, width, height, anchor)
    local fn = ANCHOR_COORDS[anchor]
    if not fn then
        return left, bottom
    end
    return fn(left, bottom, width, height)
end

local function getRelativeAnchorCoord(relativeTo, relativePoint)
    local left, bottom, width, height = relativeTo:GetRect()
    if not left or not bottom or not width or not height then
        return 0, 0
    end
    return getAnchorCoord(left, bottom, width, height, relativePoint)
end

local function roundOffset(value)
    if value >= 0 then
        return math.floor(value + 0.5)
    end
    return math.ceil(value - 0.5)
end

local function isEntryEnabled(entry)
    local isEnabled = entry.meta and entry.meta.isEnabled
    return not isEnabled or isEnabled(entry.frame) ~= false
end

editor.frames = {}
editor.activeFrame = nil
editor.enabled = false
editor.snapEnabled = false
editor.lastClickX = nil
editor.lastClickY = nil
editor.cycleIndex = 1
editor.cachedHits = nil
editor.positionClipboard = nil
editor.onExitEditMode = nil
editor.gridShown = false
editor.GRID_SIZE = 32
editor.resumeKey = nil
editor.lostKey = nil
editor.deferredHides = {}

local COMBAT_EVENT_ID = 'editor-combat'

editor.IsEditorEnabled = function(self)
    return self.enabled
end

editor.GetActiveFrame = function(self)
    return self.activeFrame
end

editor.GetEntry = function(self, frame)
    for _, entry in ipairs(self.frames) do
        if entry.frame == frame then
            return entry
        end
    end
end

editor.GetFramePosition = function(self, frame)
    if not frame or frame:GetNumPoints() == 0 then
        return nil
    end
    local point, relativeTo, relativePoint, xOfs, yOfs = frame:GetPoint(1)
    return {
        point = point,
        relativeTo = relativeTo or UIParent,
        relativePoint = relativePoint or point,
        x = xOfs or 0,
        y = yOfs or 0,
    }
end

local function copyHits(hits)
    local copy = {}
    for i, entry in ipairs(hits) do
        copy[i] = entry
    end
    return copy
end

local function getArea(entry)
    local width, height = entry.frame.editor:GetSize()
    return width * height
end

-- The smallest one first, so a frame inside a larger one is selected right away.
local function sortHitsBySize(hits)
    local areas, order = {}, {}
    for i, entry in ipairs(hits) do
        areas[entry] = getArea(entry)
        order[entry] = i
    end
    table.sort(hits, function(a, b)
        if areas[a] ~= areas[b] then
            return areas[a] < areas[b]
        end
        return order[a] < order[b]
    end)
end

local function isUnitFrameEnabled(ufCore, unit)
    local db = ufCore:GetDBForUnit(unit)
    return db and db.enable ~= false
end

local function hitsSameSet(a, b)
    if not a or not b or #a ~= #b then
        return false
    end
    for _, entryA in ipairs(a) do
        local found = false
        for _, entryB in ipairs(b) do
            if entryA.frame == entryB.frame then
                found = true
                break
            end
        end
        if not found then
            return false
        end
    end
    return true
end

editor.GetFramesAtPoint = function(self, x, y)
    local hits = {}
    for _, entry in ipairs(self.frames) do
        local frame = entry.frame
        if frame.editor and frame.editor:IsShown() then
            local left, bottom, width, height = frame.editor:GetRect()
            if left and bottom and width and height and width > 0 and height > 0 then
                if x >= left and x <= left + width and y >= bottom and y <= bottom + height then
                    table.insert(hits, entry)
                end
            end
        end
    end
    return hits
end

editor.SyncUnitFrameEditVisibility = function(self, enabled)
    local ufCore = EXUI:GetModule('uf-core')
    if not ufCore or not ufCore.ForceShow or InCombatLockdown() then
        return
    end

    if not enabled then
        ufCore:UnforceAll()
        if ufCore.RestoreGroupHeadersAfterEditor then
            ufCore:RestoreGroupHeadersAfterEditor()
        end
        return
    end

    local editorPreview = { editorPreview = true }

    -- Single units are cheap; force-show so target/focus/etc. are visible while editing.
    for _, unit in ipairs(ufCore.units or {}) do
        if isUnitFrameEnabled(ufCore, unit) then
            ufCore:ForceShow(unit, editorPreview)
        end
    end

    -- Party/raid: never ForceShow (startingIndex=-4 spawns ~40 secure children).
    -- Size the edit overlay to the real grid and only flip visibility if needed.
    for _, unit in ipairs({ 'party', 'raid' }) do
        if isUnitFrameEnabled(ufCore, unit) then
            if ufCore.PrepareGroupHeaderForEditor then
                ufCore:PrepareGroupHeaderForEditor(unit)
            end
            ufCore:ApplyEditorGroupLayout(unit, { sizeOnly = true })
        end
    end
end

editor.HandleSelectionClick = function(self, x, y)
    local hits = self:GetFramesAtPoint(x, y)
    if #hits == 0 then
        return
    end

    local threshold = EXUI:ScalePixel(4, UIParent)
    local sameSpot = self.lastClickX and self.lastClickY
        and math.abs(x - self.lastClickX) <= threshold
        and math.abs(y - self.lastClickY) <= threshold
        and hitsSameSet(self.cachedHits, hits)

    if sameSpot and #hits > 1 then
        self.cycleIndex = (self.cycleIndex % #self.cachedHits) + 1
    else
        self.lastClickX = x
        self.lastClickY = y
        self.cachedHits = copyHits(hits)
        sortHitsBySize(self.cachedHits)
        self.cycleIndex = 1
    end

    self:SetActiveFrame(self.cachedHits[self.cycleIndex].frame)
end

---@return number|nil index, number count Place of the selected frame among the ones under the last click
editor.GetOverlap = function(self)
    if self.cachedHits and #self.cachedHits > 1 then
        for i, entry in ipairs(self.cachedHits) do
            if entry.frame == self.activeFrame then
                return i, #self.cachedHits
            end
        end
    end
    return nil, 1
end

editor.CycleOverlap = function(self, delta)
    local index, count = self:GetOverlap()
    if index then
        self.cycleIndex = (index - 1 + delta) % count + 1
        self:SetActiveFrame(self.cachedHits[self.cycleIndex].frame)
    end
end

editor.HandleOverlayMouseDown = function(self, x, y)
    if not self.enabled then
        return
    end

    local hits = self:GetFramesAtPoint(x, y)
    if #hits == 0 then
        return
    end

    self.pressing = true
    self:FocusKeyboardCapture()
    for _, entry in ipairs(hits) do
        if entry.frame == self.activeFrame then
            self.pendingSelectionClick = { x = x, y = y }
            return
        end
    end

    self:HandleSelectionClick(x, y)
end

editor.HandleOverlayMouseUp = function(self, x, y, frame, overlay, button)
    if button == 'RightButton' then
        if not self.activeFrame or not self.activeFrame.editor:IsMouseOver() then
            self:SetActiveFrame(frame)
        end
        self:ShowContextMenu(self.activeFrame, overlay)
        return
    end
    if button ~= 'LeftButton' then
        return
    end
    self.pressing = nil
    if not self.pendingSelectionClick then
        self:RefreshSelection()
        return
    end

    local pending = self.pendingSelectionClick
    self.pendingSelectionClick = nil

    local threshold = EXUI:ScalePixel(4, UIParent)
    if math.abs(x - pending.x) <= threshold and math.abs(y - pending.y) <= threshold then
        self:HandleSelectionClick(pending.x, pending.y)
    else
        self:RefreshSelection()
    end
end

editor.CycleAllFrames = function(self)
    local active = {}
    local currentIndex = 0
    for _, entry in ipairs(self.frames) do
        if entry.editorActive then
            table.insert(active, entry)
            if entry.frame == self.activeFrame then
                currentIndex = #active
            end
        end
    end
    if #active == 0 then
        return
    end

    self.cachedHits = nil
    self:SetActiveFrame(active[(currentIndex % #active) + 1].frame)
end

editor.RefreshEditorOverlayBorder = function(self, frame, isActive)
    local overlay = frame and frame.editor
    if not overlay or not overlay.PPBorder then
        return
    end

    local theme = EXUI.const.theme
    if isActive == nil then
        isActive = self.activeFrame == frame
    end

    if isActive then
        local accent = theme.borderActive or theme.accent
        overlay.PPBorder:SetBorderThickness(1)
        overlay.PPBorder:SetBorderColor(accent[1], accent[2], accent[3], accent[4] or 1)
        if overlay.labelText then
            overlay.labelText:SetTextColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
        end
        if overlay.backdropTint then
            overlay.backdropTint:SetVertexColor(theme.accent[1], theme.accent[2], theme.accent[3], 0.12)
        end
    else
        local border = theme.borderInactive or theme.textMuted
        overlay.PPBorder:SetBorderThickness(1)
        overlay.PPBorder:SetBorderColor(border[1], border[2], border[3], border[4] or 0.8)
        if overlay.labelText then
            overlay.labelText:SetTextColor(theme.textMuted[1], theme.textMuted[2], theme.textMuted[3], 1)
        end
        if overlay.backdropTint then
            overlay.backdropTint:SetVertexColor(0, 0, 0, 0.25)
        end
    end
end

editor.RefreshAllOverlayStyles = function(self)
    for _, entry in ipairs(self.frames) do
        self:RefreshEditorOverlayBorder(entry.frame)
    end
    self:RefreshArrowStyles()
end

editor.RefreshArrowStyles = function(self)
    local theme = EXUI.const.theme
    for _, entry in ipairs(self.frames) do
        local overlay = entry.frame.editor
        if overlay and overlay.arrows then
            local isActive = entry.frame == self.activeFrame
            for _, arrow in ipairs(overlay.arrows) do
                if arrow.texture then
                    if isActive then
                        arrow.texture:SetVertexColor(theme.accent[1], theme.accent[2], theme.accent[3], 1)
                    else
                        arrow.texture:SetVertexColor(1, 1, 1, 1)
                    end
                end
            end
        end
    end
end

editor.RefreshMouseRouting = function(self)
    local baseLevel = 2000
    for _, entry in ipairs(self.frames) do
        local frame = entry.frame
        local isActive = frame == self.activeFrame
        local overlay = frame.editor

        if overlay and overlay:IsShown() then
            overlay:SetFrameLevel(isActive and baseLevel + 20 or baseLevel)
            overlay:EnableMouse(true)
            if isActive and not frame.editorMoveOverride then
                overlay:SetPropagateMouseClicks(true)
            else
                overlay:SetPropagateMouseClicks(false)
            end
        end

        if entry.editorActive then
            if frame.editorMoveOverride then
                overlay:SetMovable(false)
                frame:SetMovable(false)
                frame:EnableMouse(false)
            else
                frame.isMovable = isActive
                frame:SetMovable(isActive)
                frame:EnableMouse(isActive)
            end
        end
    end

end

editor.SyncEditorOverlay = function(self, frame)
    if not frame or not frame.editor then
        return
    end
    frame.editor:ClearAllPoints()
    frame.editor:SetPoint('TOPLEFT', frame, 'TOPLEFT', 0, 0)
    frame.editor:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, 0)
end

---Offsets that keep the frame where it is with another anchor. The frame can have its own scale.
editor.GetOffsets = function(self, frame, point, relativeTo, relativePoint)
    local left, bottom, width, height = frame:GetRect()
    if not left or not bottom or not width or not height then
        return
    end
    local scale = frame:GetEffectiveScale() / relativeTo:GetEffectiveScale()
    local anchorX, anchorY = getAnchorCoord(left * scale, bottom * scale, width * scale, height * scale, point)
    local relX, relY = getRelativeAnchorCoord(relativeTo, relativePoint)
    return (anchorX - relX) / scale, (anchorY - relY) / scale
end

editor.ConvertAnchor = function(self, frame, newPoint, newRelativePoint)
    local point, relativeTo, relativePoint, _, _ = frame:GetPoint(1)
    if not point then
        return
    end
    relativeTo = relativeTo or UIParent
    newRelativePoint = newRelativePoint or relativePoint or point
    newPoint = newPoint or point

    local x, y = self:GetOffsets(frame, newPoint, relativeTo, newRelativePoint)
    if not x then
        return point, relativeTo, relativePoint, 0, 0
    end
    return newPoint, relativeTo, newRelativePoint, x, y
end

editor.ApplyPosition = function(self, frame, point, relativeTo, relativePoint, x, y, options)
    if not frame then
        return
    end
    options = options or {}

    frame:ClearAllPoints()
    frame:SetPoint(point, relativeTo or UIParent, relativePoint or point, x or 0, y or 0)

    if self.snapEnabled and not options.skipMagnetism then
        self:ApplyEdgeMagnetism(frame)
    end

    self:SavePosition(frame, options.source)

    if not options.skipFinalize then
        self:FinalizeFrameMove(frame)
    end

    self:RefreshSelection()
end

-- Distance to the closest grid line for one of the two edges, the lines go out from the center of the screen.
local function getGridOffset(low, high, center, threshold)
    local best
    for _, edge in ipairs({ low, high }) do
        local lines = math.floor((edge - center) / editor.GRID_SIZE + 0.5)
        local distance = center + lines * editor.GRID_SIZE - edge
        if math.abs(distance) <= threshold and (not best or math.abs(distance) < math.abs(best)) then
            best = distance
        end
    end
    return best or 0
end

local function getSnapOffset(low, high, screenSize, threshold)
    local center = screenSize * 0.5
    if math.abs(low) <= threshold then
        return -low
    elseif math.abs(high - screenSize) <= threshold then
        return screenSize - high
    elseif math.abs((low + high) * 0.5 - center) <= threshold then
        return center - (low + high) * 0.5
    end
    return editor.gridShown and getGridOffset(low, high, center, threshold) or 0
end

editor.ApplyEdgeMagnetism = function(self, frame)
    if not frame or frame:GetNumPoints() == 0 then
        return
    end

    local left, bottom, width, height = frame:GetRect()
    if not left or not bottom or not width or not height then
        return
    end

    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local threshold = EXUI:ScalePixel(8, UIParent)
    local screenLeft, screenBottom, screenWidth, screenHeight = UIParent:GetRect()
    left, bottom = left * scale - screenLeft, bottom * scale - screenBottom
    local dx = getSnapOffset(left, left + width * scale, screenWidth, threshold)
    local dy = getSnapOffset(bottom, bottom + height * scale, screenHeight, threshold)
    if dx == 0 and dy == 0 then
        return
    end

    local point, relativeTo, relativePoint, xOfs, yOfs = frame:GetPoint(1)
    frame:ClearAllPoints()
    frame:SetPoint(point, relativeTo, relativePoint, xOfs + dx / scale, yOfs + dy / scale)
end

editor.ShouldSkipPixelSnap = function(self, frame)
    if not frame then
        return true
    end
    if frame.editorMoveOverride or frame.groupHeaders then
        return true
    end
    if self.enabled and frame.editor then
        return true
    end
    return false
end

---Persist anchor offsets from a moved frame. saveFn receives the frame's current x/y offsets.
editor.PersistAnchoredPosition = function(self, frame, saveFn, applyLayout)
    if not frame or frame:GetNumPoints() == 0 or not saveFn then
        return
    end

    local point, _, relativePoint, xOfs, yOfs = frame:GetPoint(1)
    saveFn(point, relativePoint, xOfs or 0, yOfs or 0)

    if applyLayout and not self.enabled then
        applyLayout()
    end
end

editor.FocusKeyboardCapture = function(self)
    if not self.enabled or not self.keyboardCapture or not self.keyboardCapture:IsShown() then
        return
    end
    self.keyboardCapture:SetFocus()
end

editor.NudgeFrame = function(self, frame, deltaX, deltaY)
    if not frame or frame:GetNumPoints() == 0 then
        return
    end
    local point, relativeTo, relativePoint, xOfs, yOfs = frame:GetPoint(1)
    frame:ClearAllPoints()
    frame:SetPoint(point, relativeTo, relativePoint, xOfs + deltaX, yOfs + deltaY)
    self:FinalizeFrameMove(frame)
    self:SavePosition(frame, 'nudge')
    self:RefreshSelection()
end

editor.FinalizeFrameMove = function(self, frame)
    if not frame then
        return
    end

    if not self.enabled then
        local ufCore = EXUI:GetModule('uf-core')
        if ufCore and ufCore.SnapUnitFrame and frame.ElementFrame then
            ufCore:SnapUnitFrame(frame)
        elseif frame:GetNumPoints() == 1 and not self:ShouldSkipPixelSnap(frame) then
            EXUI:SnapFrameToPixels(frame)
        end
    end

    if frame.PPBorder then
        frame.PPBorder:SetBorderThickness(frame.PPBorder.thicknessPixels or 1)
    end
    if frame.EditPlaceholder and frame.EditPlaceholder.PPBorder then
        frame.EditPlaceholder.PPBorder:SetBorderThickness(1)
    end

    self:SyncEditorOverlay(frame)
    self:RefreshEditorOverlayBorder(frame)

    C_Timer.After(0, function()
        if not frame.editor or not frame.editor:IsShown() then
            return
        end
        self:SyncEditorOverlay(frame)
        self:RefreshEditorOverlayBorder(frame)
    end)
end

-- StopMovingOrSizing leaves the frame anchored to the screen, but positions are saved and re-applied relative to
-- UIParent, which isn't always centered on the screen. Re-anchor in place so what is saved matches what is shown.
editor.AnchorToUIParent = function(self, frame)
    if InCombatLockdown() and frame:IsProtected() then
        return
    end
    local point, relativeTo, relativePoint = frame:GetPoint(1)
    if not point or relativeTo ~= nil then
        return
    end
    relativePoint = relativePoint or point
    local x, y = self:GetOffsets(frame, point, UIParent, relativePoint)
    if not x then
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, relativePoint, x, y)
end

editor.OnFrameDragStop = function(self, frame)
    self.pressing = nil
    self.cachedHits = nil
    self:AnchorToUIParent(frame)
    if self.snapEnabled then
        self:ApplyEdgeMagnetism(frame)
    end
    self:SavePosition(frame)
    self:FinalizeFrameMove(frame)
    self:RefreshSelection()
end

---@param label string translated name shown in Edit Mode
---@param onChange fun(frame: Frame) saves the position
---@param onShow fun(frame: Frame)|nil Edit Mode opened
---@param onHide fun(frame: Frame)|nil Edit Mode closed, or the frame was turned off in it
---@param meta table|nil see EditorSettings.lua, and isEnabled(frame), getDefaults(frame), resetPosition(frame),
---keySuffix (tells frames with the same page apart), sharedPosition (those frames also share one saved position), sharedPreview (onHide ends the preview of other frames too)
editor.RegisterFrameForEditor = function(self, frame, label, onChange, onShow, onHide, meta)
    table.insert(self.frames, {
        label = label,
        frame = frame,
        onShow = onShow,
        onHide = onHide,
        meta = meta,
    })
    self:AddEditorOverlay(frame, label, onChange)
    if self.enabled then
        C_Timer.After(0, function()
            self:SyncEntries()
        end)
    end
end

editor.IsFrameRegistered = function(self, frame)
    return self:GetEntry(frame) ~= nil
end

--- Whether Edit Mode shows the frame, so that it can be moved there.
editor.CanEditFrame = function(self, frame)
    local entry = frame and self:GetEntry(frame)
    return entry ~= nil and isEntryEnabled(entry)
end

editor.UpdateFrameLabel = function(self, frame, label)
    local entry = self:GetEntry(frame)
    if entry then
        entry.label = label
        frame.editor.labelText:SetText(label)
    end
    self:RefreshSelection()
end

editor.ActivateEntry = function(self, entry)
    local frame = entry.frame
    entry.editorActive = true
    if not frame:IsShown() then
        frame:Show()
    end
    if entry.onShow then
        entry.onShow(frame)
    end
    frame.editor:SetEditorAsMovable()
    frame.editor:Show()
    self:SyncEditorOverlay(frame)
    self:RefreshEditorOverlayBorder(frame)
    self:TrackPosition(entry)
end

---@param stillOpen boolean|nil only this frame leaves Edit Mode
editor.DeactivateEntry = function(self, entry, stillOpen)
    local frame = entry.frame
    entry.editorActive = nil
    self.cachedHits = nil
    frame.editor:HideArrows()
    frame.editor:Hide()
    if entry.onHide then
        if stillOpen and entry.meta and entry.meta.sharedPreview then
            self.deferredHides[entry] = true
        else
            entry.onHide(frame)
        end
    end
    if frame.isMovable or frame:IsMovable() then
        frame:StopMovingOrSizing()
        self:AnchorToUIParent(frame)
    end
    frame.isMovable = false
    frame:SetMovable(false)
    frame.editorMoveOverride = nil
    if frame.editor then
        frame:EnableMouse(frame.editor.isMouseEnabledByDefault)
    end
    if self.activeFrame == frame then
        self.activeFrame = nil
    end
end

---Picks up frames that were turned on or off, or registered, while Edit Mode is open.
editor.SyncEntries = function(self)
    if not self.enabled or InCombatLockdown() then
        return
    end
    for _, entry in ipairs(copyHits(self.frames)) do
        local isEnabled = isEntryEnabled(entry)
        if isEnabled and not entry.editorActive then
            self:ActivateEntry(entry)
        elseif not isEnabled and entry.editorActive then
            self:DeactivateEntry(entry, true)
            entry.frame:Hide()
        end
    end
    -- A module can rebuild its frames after a change, the selection moves on to the new one.
    local replacement = self.lostKey and not self.activeFrame and self:GetEntryByKey(self.lostKey)
    self.lostKey = nil
    if replacement and replacement.editorActive then
        self:SetActiveFrame(replacement.frame)
        return
    end
    self:RefreshMouseRouting()
    self:RefreshSelection()
end

editor.UnregisterFrameForEditor = function(self, frame)
    local entry
    for i, registered in ipairs(self.frames) do
        if registered.frame == frame then
            entry = table.remove(self.frames, i)
            break
        end
    end

    if not entry then
        return
    end
    if self.enabled and self.activeFrame == frame then
        self.lostKey = self:GetEntryKey(entry)
    end
    if entry.editorActive then
        self:DeactivateEntry(entry, true)
        self:RefreshSelection()
    end
end

---@param frame Frame|nil nil selects nothing
editor.SetActiveFrame = function(self, frame)
    -- Ends typing in the panel, which still belongs to the previous frame.
    self:FocusKeyboardCapture()
    if self.activeFrame and self.activeFrame.editor then
        self.activeFrame.editor:HideArrows()
    end

    self.activeFrame = frame
    self.turnedOffLabel = nil
    if frame then
        frame.editor:ShowArrows()
    end
    self:RefreshAllOverlayStyles()
    self:RefreshMouseRouting()
    self:RefreshSelection()
end

editor.EnsureClickCatcher = function(self)
    if self.clickCatcher then
        return
    end

    local catcher = CreateFrame('Frame', 'ExalityUIEditorClickCatcher', UIParent)
    catcher:SetFrameStrata('FULLSCREEN_DIALOG')
    catcher:SetAllPoints(UIParent)
    catcher:EnableMouse(true)
    catcher:Hide()

    catcher:SetScript('OnMouseDown', function(_, button)
        if button ~= 'LeftButton' or not editor.enabled then
            return
        end
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        editor:HandleSelectionClick(x / scale, y / scale)
    end)

    self.clickCatcher = catcher
end

editor.EnsureKeyboardCapture = function(self)
    if self.keyboardCapture then
        return
    end

    local capture = CreateFrame('EditBox', 'ExalityUIEditorKeyboardCapture', UIParent)
    capture:SetAutoFocus(false)
    capture:EnableKeyboard(true)
    capture:EnableMouse(false)
    capture:SetSize(1, 1)
    capture:SetAlpha(0)
    capture:SetText('')
    capture:Hide()

    capture:SetScript('OnEscapePressed', function(self)
        self:ClearFocus()
        if editor.enabled and not InCombatLockdown() then
            editor:DisableEditor()
        end
    end)

    capture:SetScript('OnKeyDown', function(_, key)
        if not editor.enabled then
            return
        end

        if key == 'TAB' then
            editor:CycleAllFrames()
            return
        end
        if IsControlKeyDown() and (key == 'Z' or key == 'Y') then
            if key == 'Y' or IsShiftKeyDown() then
                editor:Redo()
            else
                editor:Undo()
            end
            return
        end

        local frame = editor.activeFrame
        if not frame then
            return
        end

        local nudge = EXUI:ScalePixels(1, frame)
        if IsShiftKeyDown() then
            nudge = nudge * 10
        end

        if key == 'UP' then
            editor:NudgeFrame(frame, 0, nudge)
        elseif key == 'DOWN' then
            editor:NudgeFrame(frame, 0, -nudge)
        elseif key == 'LEFT' then
            editor:NudgeFrame(frame, -nudge, 0)
        elseif key == 'RIGHT' then
            editor:NudgeFrame(frame, nudge, 0)
        else
            return
        end
    end)

    self.keyboardCapture = capture
end

editor.ShowContextMenu = function(self, frame, anchor)
    if not frame then
        return
    end

    MenuUtil.CreateContextMenu(anchor, function(_, rootDescription)
        rootDescription:CreateTitle(frame.editor.labelText:GetText() or L['Frame'])

        if self:HasSettings(frame) then
            rootDescription:CreateButton(L['Open Settings'], function()
                self:OpenSettings(frame)
            end)
        end
        if self:GetOverlap() then
            rootDescription:CreateButton(L['Next Overlapping Frame'], function()
                self:CycleOverlap(1)
            end)
        end

        rootDescription:CreateDivider()

        rootDescription:CreateButton(L['Center on Screen'], function()
            self:AlignOnScreen(frame, 'CENTER', 'CENTER')
        end)
        rootDescription:CreateButton(L['Align Top'], function()
            self:AlignOnScreen(frame, nil, 'TOP')
        end)
        rootDescription:CreateButton(L['Align Bottom'], function()
            self:AlignOnScreen(frame, nil, 'BOTTOM')
        end)

        if optionsFields:IsAdvancedMode() then
            local anchorMenu = rootDescription:CreateButton(L['Anchor Point'])
            for _, anchorPoint in ipairs(ANCHOR_POINTS) do
                anchorMenu:CreateButton(anchorPoint, function()
                    self:SetAnchor(frame, anchorPoint)
                end)
            end
        end

        rootDescription:CreateDivider()

        rootDescription:CreateButton(L['Copy Position'], function()
            self.positionClipboard = self:GetFramePosition(frame)
        end)
        rootDescription:CreateButton(L['Paste Position'], function()
            local clip = self.positionClipboard
            if clip then
                self:ApplyPosition(frame, clip.point, clip.relativeTo, clip.relativePoint, clip.x, clip.y)
            end
        end)

        local meta = self:GetEntry(frame).meta
        if meta and meta.getDefaults then
            rootDescription:CreateButton(L['Reset to Default'], function()
                local defaults = meta.getDefaults(frame)
                if defaults then
                    self:ApplyPosition(
                        frame,
                        defaults.anchorPoint or defaults.point,
                        defaults.relativeTo or UIParent,
                        defaults.relativeAnchorPoint or defaults.relativePoint or defaults.anchorPoint,
                        defaults.XOff or defaults.x or defaults.xOff or 0,
                        defaults.YOff or defaults.y or defaults.yOff or 0
                    )
                end
                if meta.resetPosition then
                    meta.resetPosition(frame)
                end
            end)
        end
    end)
end

editor.AddEditorOverlay = function(self, frame, label, onChange)
    if frame.editor then
        return
    end

    frame.editor = CreateFrame('Frame', nil, UIParent, 'BackdropTemplate')
    frame.editor.__owner = frame
    frame.editor.onChange = onChange

    frame.editor.SetEditorAsMovable = function(self)
        self.__owner.editorMoveOverride = true
        self:SetMovable(false)
        self.__owner:SetMovable(false)
        self:EnableMouse(true)
        self:SetPropagateMouseClicks(false)
        self:RegisterForDrag('LeftButton')
        self:SetScript('OnDragStart', function(overlay)
            editor.pendingSelectionClick = nil
            -- The press already picked a frame, which can be one below this overlay.
            if not editor.activeFrame then
                editor:SetActiveFrame(overlay.__owner)
            end
            local owner = editor.activeFrame
            editor.draggedFrame = owner
            owner:SetMovable(true)
            owner:StartMoving()
            editor:RefreshSelection()
        end)
        self:SetScript('OnDragStop', function()
            local owner = editor.draggedFrame
            editor.draggedFrame = nil
            if not owner or not editor.enabled then
                return
            end
            if owner:IsMovable() then
                owner:StopMovingOrSizing()
                owner:SetMovable(false)
            end
            editor:SyncEditorOverlay(owner)
            editor:OnFrameDragStop(owner)
        end)
    end

    frame.isMovable = false
    frame:SetMovable(false)
    frame.editor.isMouseEnabledByDefault = frame:IsMouseEnabled()
    frame:RegisterForDrag('LeftButton')
    frame:SetScript('OnDragStart', function(self)
        editor.pendingSelectionClick = nil
        if self.isMovable then
            self:StartMoving()
        end
    end)
    frame:SetScript('OnDragStop', function(self)
        if self.isMovable then
            self:StopMovingOrSizing()
            editor:OnFrameDragStop(self)
        end
    end)

    frame.editor:SetPoint('TOPLEFT', frame, 'TOPLEFT', 0, 0)
    frame.editor:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', 0, 0)
    frame.editor:SetFrameStrata('FULLSCREEN_DIALOG')
    EXUI:ApplySolidBorder(frame.editor, 1, { 1, 1, 1, 1 }, { 0, 0, 0, 0.3 }, {
        register = false,
        layer = 'OVERLAY',
        outwardBottom = false,
    })

    local backdropTint = frame.editor:CreateTexture(nil, 'BACKGROUND', nil, -1)
    backdropTint:SetAllPoints()
    backdropTint:SetColorTexture(1, 1, 1, 1)
    frame.editor.backdropTint = backdropTint

    frame.editor:SetPropagateMouseClicks(true)
    frame.editor:SetScript('OnMouseDown', function(_, button)
        if button ~= 'LeftButton' then
            return
        end
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        editor:HandleOverlayMouseDown(x / scale, y / scale)
    end)
    frame.editor:SetScript('OnMouseUp', function(_, button)
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        editor:HandleOverlayMouseUp(x / scale, y / scale, frame, frame.editor, button)
    end)

    local labelText = frame.editor:CreateFontString(nil, 'OVERLAY')
    labelText:SetFont(EXUI.const.fonts.DEFAULT, 11, 'OUTLINE')
    labelText:SetPoint('TOPLEFT', EXUI:GetBorderInset(frame.editor, 1, 3), EXUI:GetBorderInset(frame.editor, -1, -3))
    labelText:SetWidth(0)
    labelText:SetText(label)
    frame.editor.labelText = labelText

    frame.editor.arrows = {}
    table.insert(frame.editor.arrows, self:AddOffsetArrow(frame, 'X', 1))
    table.insert(frame.editor.arrows, self:AddOffsetArrow(frame, 'X', -1))
    table.insert(frame.editor.arrows, self:AddOffsetArrow(frame, 'Y', 1))
    table.insert(frame.editor.arrows, self:AddOffsetArrow(frame, 'Y', -1))

    frame.editor.ShowArrows = function(self)
        for _, arrow in ipairs(self.arrows) do
            arrow:Show()
        end
    end
    frame.editor.HideArrows = function(self)
        for _, arrow in ipairs(self.arrows) do
            arrow:Hide()
        end
    end

    frame.editor:Hide()
end

editor.AddOffsetArrow = function(self, frame, direction, sign)
    local arrow = CreateFrame('Button', nil, frame.editor)
    arrow:SetFrameStrata('FULLSCREEN_DIALOG')
    arrow:SetFrameLevel(frame.editor:GetFrameLevel() + 10)
    local texture = arrow:CreateTexture(nil, 'BACKGROUND')
    texture:SetTexture(EXUI.const.textures.frame.editor.arrowInactive)
    texture:SetVertexColor(1, 1, 1, 1)
    arrow.texture = texture

    arrow:SetSize(18, 12)

    EXUI.utils.switch(direction, {
        ['X'] = function()
            texture:SetRotation(EXUI.utils.degToRad(90 * sign))
            if sign > 0 then
                arrow:SetPoint('LEFT', frame.editor, 'RIGHT', 2, 0)
            else
                arrow:SetPoint('RIGHT', frame.editor, 'LEFT', -2, 0)
            end
        end,
        ['Y'] = function()
            if sign > 0 then
                texture:SetRotation(EXUI.utils.degToRad(180))
            end
            if sign > 0 then
                arrow:SetPoint('BOTTOM', frame.editor, 'TOP', 0, 3)
            else
                arrow:SetPoint('TOP', frame.editor, 'BOTTOM', 0, -3)
            end
        end,
    })

    texture:SetAllPoints()
    arrow:SetScript('OnEnter', function()
        texture:SetTexture(EXUI.const.textures.frame.editor.arrowActive)
    end)
    arrow:SetScript('OnLeave', function()
        texture:SetTexture(EXUI.const.textures.frame.editor.arrowInactive)
        editor:RefreshArrowStyles()
    end)

    arrow:SetScript('OnClick', function()
        editor:SetActiveFrame(frame)
        local nudge = EXUI:ScalePixels(1, frame)
        if direction == 'X' then
            editor:NudgeFrame(frame, sign * nudge, 0)
        else
            editor:NudgeFrame(frame, 0, sign * nudge)
        end
    end)

    arrow:Hide()
    return arrow
end

editor.EnableEditor = function(self)
    if self.enabled then
        return true
    end
    if InCombatLockdown() then
        EXUI.utils.printOut(L['You cannot enter Edit Mode during combat.'])
        return false
    end
    self.enabled = true
    self.cycleIndex = 1
    self.cachedHits = nil
    self.pendingSelectionClick = nil
    self.pressing = nil
    self.draggedFrame = nil
    self.lostKey = nil
    local resumeKey = self.resumeKey
    self.resumeKey = nil
    self:StartHistory(resumeKey ~= nil)
    self:EnsureKeyboardCapture()
    self.keyboardCapture:Show()
    self:FocusKeyboardCapture()

    self:SyncUnitFrameEditVisibility(true)

    self:ShowOptionBar()
    for _, entry in ipairs(copyHits(self.frames)) do
        if isEntryEnabled(entry) then
            self:ActivateEntry(entry)
        end
    end

    local resumed = resumeKey and self:GetEntryByKey(resumeKey)
    self:SetActiveFrame(resumed and resumed.editorActive and resumed.frame or nil)

    EXUI:RegisterEventHandler('PLAYER_REGEN_DISABLED', COMBAT_EVENT_ID, function()
        EXUI.utils.printOut(L['Edit Mode closed because you entered combat.'])
        self:DisableEditor(true)
    end)
    return true
end

---Modules apply a new position only once Edit Mode is closed. Frames that did not move are not written.
editor.CommitFramePositions = function(self)
    local committed = {}
    for _, entry in ipairs(self.frames) do
        local frame = entry.frame
        if frame and frame.editor and frame.editor.onChange and self:HasPositionChanged(entry)
            and not committed[self:GetPositionKey(entry)] then
            committed[self:GetPositionKey(entry)] = true
            frame.editor.onChange(frame)
        end
    end
end

---@param skipReopen boolean|nil don't run onExitEditMode (combat started)
editor.DisableEditor = function(self, skipReopen)
    if not self.enabled then
        return
    end
    EXUI:UnregisterEventHandler('PLAYER_REGEN_DISABLED', COMBAT_EVENT_ID)
    self.pendingSelectionClick = nil

    self.activeFrame = nil
    for _, entry in ipairs(copyHits(self.frames)) do
        if entry.editorActive then
            self:DeactivateEntry(entry)
        end
    end
    for entry in pairs(self.deferredHides) do
        entry.onHide(entry.frame)
    end
    wipe(self.deferredHides)

    if self.keyboardCapture then
        self.keyboardCapture:ClearFocus()
        self.keyboardCapture:Hide()
    end

    self:HideOptionBar()
    self:RefreshSelection()

    self.enabled = false
    self:CommitFramePositions()

    self:SyncUnitFrameEditVisibility(false)

    local stateController = EXUI:GetModule('action-bars-state')
    if stateController and stateController.ApplyAll then
        stateController:ApplyAll()
    end

    if self.onExitEditMode and not skipReopen then
        self.onExitEditMode()
    end
end

-- Option bar UI is defined in EditorOptionBar.lua, the panel of the selected frame in EditorPanel.lua
editor.RefreshSelection = function(self)
    if self.optionBar then
        self.optionBar:Refresh()
    end
    self:RefreshPanel()
end

editor.ShowOptionBar = function(self)
    self:EnsureOptionBar()
    self.optionBar:Show()
    self:RefreshGrid()
end

editor.HideOptionBar = function(self)
    if self.optionBar then
        self.optionBar:Hide()
        self:RefreshGrid(true)
    end
end

editor.SetSnapEnabled = function(self, enabled)
    self.snapEnabled = enabled and true or false
end

editor.GetRegisteredFrameEntries = function(self)
    return self.frames
end

editor.SelectRegisteredFrame = function(self, frame)
    self.cachedHits = nil
    self:SetActiveFrame(frame)
end

---Changes the anchor and keeps the frame where it is.
editor.SetAnchor = function(self, frame, point, relativePoint)
    if self:GetFramePosition(frame) then
        local newPoint, relativeTo, newRelativePoint, x, y = self:ConvertAnchor(frame, point, relativePoint)
        self:ApplyPosition(frame, newPoint, relativeTo, newRelativePoint, x, y, { skipMagnetism = true })
    end
end

editor.GetAnchorPoints = function()
    return ANCHOR_POINTS
end

editor.FormatOffset = function(_, value)
    return roundOffset(value)
end
