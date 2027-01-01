---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIOptionsEditor
local editor = EXUI:GetModule('editor')

---@class EXUICharacterSettings
local characterSettings = EXUI:GetModule('character-settings')

local NUDGE_MERGE_TIME = 1
local FIELD_MERGE_TIME = 2
local EDGE_GAP = 4

-- Kept by key: modules can swap the frame of an entry. Baseline is from the first visit, opened from the current one.
editor.history = {}
editor.redoStack = {}
editor.positions = {}
editor.baseline = {}
editor.opened = {}

editor.GetEntryKey = function(self, entry)
    local page = self:GetPage(entry)
    if not page then
        return entry.frame
    end
    return table.concat({ page.module, page.tab or '', page.item or '', entry.meta.keySuffix or '' }, '/')
end

---Frames that share a saved position also share its history.
editor.GetPositionKey = function(self, entry)
    local page = entry.meta and entry.meta.sharedPosition and self:GetPage(entry)
    if not page then
        return self:GetEntryKey(entry)
    end
    return table.concat({ page.module, page.tab or '', page.item or '' }, '/')
end

editor.GetEntryByKey = function(self, key)
    for _, entry in ipairs(self.frames) do
        if self:GetEntryKey(entry) == key then
            return entry
        end
    end
end

local function isSamePosition(a, b)
    return a and b and a.point == b.point and a.relativePoint == b.relativePoint and a.relativeTo == b.relativeTo
        and math.abs(a.x - b.x) < 0.01 and math.abs(a.y - b.y) < 0.01
end

---Undo is kept while the player is away in the options, otherwise each visit to Edit Mode starts clean.
editor.StartHistory = function(self, keep)
    if not keep then
        wipe(self.history)
        wipe(self.redoStack)
        wipe(self.baseline)
    end
    wipe(self.positions)
    wipe(self.opened)
end

editor.TrackPosition = function(self, entry)
    local key = self:GetPositionKey(entry)
    local position = self:GetFramePosition(entry.frame)
    self.positions[key] = position
    self.baseline[key] = self.baseline[key] or position
    self.opened[key] = self.opened[key] or position
end

editor.HasPositionChanged = function(self, entry)
    local position = self:GetFramePosition(entry.frame)
    local opened = self.opened[self:GetPositionKey(entry)]
    return position ~= nil and opened ~= nil and not isSamePosition(opened, position)
end

---Every move ends here: the module saves the position and the history remembers it.
---@param source string|nil 'nudge' merges quick key presses into one step, 'history' does not add a step
editor.SavePosition = function(self, frame, source)
    local tracked
    if frame.editor and frame.editor.onChange then
        tracked = characterSettings:Track(function()
            frame.editor.onChange(frame)
        end)
    end
    local entry = self:GetEntry(frame)
    if not self.enabled or not entry then
        return
    end
    local key = self:GetPositionKey(entry)
    local before = self.positions[key]
    local after = self:GetFramePosition(frame)
    self.positions[key] = after
    if source == 'history' or not before or isSamePosition(before, after) then
        return
    end
    self:PushHistory({
        kind = 'move', key = self:GetEntryKey(entry), source = source, before = before, after = after, tracked = tracked,
    })
end

local function canMerge(last, change)
    if not last or last.key ~= change.key or last.kind ~= change.kind then
        return false
    end
    local passed = GetTime() - last.time
    if change.kind == 'move' then
        return change.source == 'nudge' and last.source == 'nudge' and passed < NUDGE_MERGE_TIME
    end
    return not change.isToggle and not change.spec.shared and last.name == change.name and passed < FIELD_MERGE_TIME
end

editor.PushHistory = function(self, change)
    wipe(self.redoStack)
    change.time = GetTime()
    local last = self.history[#self.history]
    if canMerge(last, change) then
        last.after = change.after
        last.tracked = characterSettings:MergeTracked(last.tracked, change.tracked)
        last.time = change.time
    else
        table.insert(self.history, change)
    end
    self:RefreshSelection()
end

local function applyStep(self, change, isUndo)
    if change.kind == 'field' then
        self:ApplyFieldChange(change, isUndo)
        return
    end
    local entry = self:GetEntryByKey(change.key)
    if not entry then
        return
    end
    local position = isUndo and change.before or change.after
    self:ApplyPosition(entry.frame, position.point, position.relativeTo, position.relativePoint, position.x, position.y,
        { skipMagnetism = true, source = 'history' })
end

local function step(self, from, to, isUndo)
    local change = table.remove(from)
    if not change or InCombatLockdown() then
        return
    end
    characterSettings:Replay(change.tracked, isUndo, function()
        applyStep(self, change, isUndo)
    end)
    change.time = 0
    self.turnedOffLabel = nil
    table.insert(to, change)
    return change
end

local function selectChanged(self, change)
    local entry = change and self:GetEntryByKey(change.key)
    if entry and entry.editorActive then
        self:SetActiveFrame(entry.frame)
    else
        self:RefreshSelection()
    end
end

editor.CanUndo = function(self)
    return #self.history > 0
end

editor.CanRedo = function(self)
    return #self.redoStack > 0
end

editor.Undo = function(self)
    selectChanged(self, step(self, self.history, self.redoStack, true))
end

editor.Redo = function(self)
    selectChanged(self, step(self, self.redoStack, self.history, false))
end

---Undoes everything since Edit Mode was opened. Redo still brings it back.
editor.DiscardChanges = function(self)
    while self:CanUndo() do
        if not step(self, self.history, self.redoStack, true) then
            break
        end
    end
    self:RefreshSelection()
end

editor.HasMoved = function(self, frame)
    local entry = self:GetEntry(frame)
    local key = entry and self:GetPositionKey(entry)
    local baseline = key and self.baseline[key]
    return baseline ~= nil and not isSamePosition(baseline, self.positions[key])
end

editor.RestorePosition = function(self, frame)
    local position = self.baseline[self:GetPositionKey(self:GetEntry(frame))]
    if position then
        self:ApplyPosition(frame, position.point, position.relativeTo, position.relativePoint, position.x, position.y,
            { skipMagnetism = true })
    end
end

local ALIGN_X = { LEFT = EDGE_GAP, CENTER = 0, RIGHT = -EDGE_GAP }
local ALIGN_Y = { TOP = -EDGE_GAP, CENTER = 0, BOTTOM = EDGE_GAP }

local function getSides(point)
    local vertical = point:match('^TOP') or point:match('^BOTTOM') or 'CENTER'
    local horizontal = point:match('LEFT$') or point:match('RIGHT$') or 'CENTER'
    return horizontal, vertical
end

local function joinSides(horizontal, vertical)
    if horizontal == 'CENTER' then
        return vertical
    end
    return vertical == 'CENTER' and horizontal or vertical .. horizontal
end

---Centers the frame or puts it at an edge of the screen. It is anchored to that side, so it stays there when its
---size or the UI scale changes. The other direction keeps its place.
---@param horizontal string|nil LEFT, CENTER or RIGHT
---@param vertical string|nil TOP, CENTER or BOTTOM
editor.AlignOnScreen = function(self, frame, horizontal, vertical)
    local position = self:GetFramePosition(frame)
    if not position then
        return
    end
    local currentHorizontal, currentVertical = getSides(position.point)
    local point = joinSides(horizontal or currentHorizontal, vertical or currentVertical)
    local x, y = self:GetOffsets(frame, point, UIParent, point)
    if not x then
        return
    end
    self:ApplyPosition(frame, point, UIParent, point, horizontal and ALIGN_X[horizontal] or x,
        vertical and ALIGN_Y[vertical] or y, { skipMagnetism = true })
end
