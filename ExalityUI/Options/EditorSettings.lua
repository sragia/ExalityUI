---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsEditor
local editor = EXUI:GetModule('editor')

---@class EXUICharacterSettings
local characterSettings = EXUI:GetModule('character-settings')

--[[
Links a registered frame to its options page. The editor uses the page's own fields, so labels, limits and
saving are the same as in the options. Part of the meta argument of RegisterFrameForEditor:

page     { module = options name, tab = tab ID, item = list item ID }, or a function(frame) returning it
toggle   name of the field that turns the frame on and off
size     names of range fields, the first two on the page are shown. Can have its own `tab` and `item`, `labels`,
         and for sizes shared with other frames `shared` (name of the "use global" field) and `sharedValue(name)`
refresh  function(frame) that runs after one of these fields changed
]]

local function resolve(value, frame)
    if type(value) == 'function' then
        return value(frame)
    end
    return value
end

editor.GetPage = function(self, entry)
    return entry and entry.meta and resolve(entry.meta.page, entry.frame)
end

local function collectFields(fields, isVisible, found)
    for _, field in ipairs(optionsFields:ExpandOptions(fields)) do
        local visible = isVisible and (not field.depends or field.depends() and true or false)
        if field.name and not found[field.name] then
            found[field.name] = { field = field, visible = visible }
        end
        if field.children then
            collectFields(field.children, visible, found)
        end
    end
    return found
end

local function getPageFields(page, spec)
    local registered = optionsController:GetAllModules()[page.module]
    if not registered then
        return {}
    end
    local options = registered.module:GetOptions(spec.tab or page.tab, spec.item or page.item)
    return collectFields(options or {}, true, {})
end

editor.GetToggle = function(self, entry)
    local page = self:GetPage(entry)
    if not page or not entry.meta.toggle then
        return
    end
    local found = getPageFields(page, {})[entry.meta.toggle]
    return found and found.field
end

---@return table[] sliders { name, label, min, max, step, value }
editor.GetSizeFields = function(self, entry)
    local page = self:GetPage(entry)
    local spec = page and resolve(entry.meta.size, entry.frame)
    local sliders = {}
    if not spec then
        return sliders
    end
    local fields = getPageFields(page, spec)
    local usesShared = spec.shared and fields[spec.shared].field.currentValue()
    for index, name in ipairs(spec) do
        local found = fields[name]
        if found and (found.visible or usesShared) and #sliders < 2 then
            local field = found.field
            table.insert(sliders, {
                name = name,
                label = spec.labels and spec.labels[index] or L[field.label],
                min = field.min,
                max = field.max,
                step = field.step or 1,
                value = usesShared and spec.sharedValue(name) or field.currentValue(),
            })
        end
    end
    return sliders
end

---Runs onChange of the fields in order. The page is read again, as its closures can hold replaced tables.
editor.WriteFields = function(self, page, spec, values)
    local fields = getPageFields(page, spec)
    for _, entry in ipairs(values) do
        fields[entry[1]].field.onChange(entry[2])
    end
end

local function applyChange(self, key, change, values)
    self:WriteFields(change.page, change.spec, values)
    if change.isToggle then
        self:SyncUnitFrameEditVisibility(true)
        self:SyncEntries()
    end
    local entry = self:GetEntryByKey(key)
    if entry and entry.editorActive then
        if entry.meta.refresh then
            entry.meta.refresh(entry.frame)
        end
        self:FinalizeFrameMove(entry.frame)
    end
    self.panelOutdated = true
end

editor.ApplyFieldChange = function(self, change, isUndo)
    local tracked = characterSettings:Track(function()
        applyChange(self, change.key, change, isUndo and change.before or change.after)
    end)
    change.tracked = change.tracked or tracked
end

editor.SetSizeField = function(self, frame, name, value)
    local entry = self:GetEntry(frame)
    local spec = resolve(entry.meta.size, frame)
    local page = self:GetPage(entry)
    local fields = getPageFields(page, spec)
    local change = { kind = 'field', key = self:GetEntryKey(entry), page = page, spec = spec, name = name }
    local usesShared = spec.shared and fields[spec.shared].field.currentValue()
    local current = usesShared and spec.sharedValue(name) or fields[name].field.currentValue()
    if math.abs(value - current) < 0.0001 then
        return
    end
    if usesShared then
        change.before = {}
        change.after = { { spec.shared, false } }
        for _, sharedName in ipairs(spec) do
            table.insert(change.before, { sharedName, fields[sharedName].field.currentValue() })
            table.insert(change.after, { sharedName, sharedName == name and value or spec.sharedValue(sharedName) })
        end
        table.insert(change.before, { spec.shared, true })
    else
        change.before = { { name, current } }
        change.after = { { name, value } }
    end
    self:ApplyFieldChange(change)
    self:PushHistory(change)
end

---Turns the frame off, or back on where that needs a reload and the frame is still there.
editor.ToggleFrame = function(self, frame)
    local entry = self:GetEntry(frame)
    local toggle = self:GetToggle(entry)
    if not toggle then
        return
    end
    local isOn = toggle.currentValue() and true or false
    local change = {
        kind = 'field',
        key = self:GetEntryKey(entry),
        page = self:GetPage(entry),
        spec = {},
        name = toggle.name,
        isToggle = true,
        before = { { toggle.name, isOn } },
        after = { { toggle.name, not isOn } },
    }
    self:ApplyFieldChange(change)
    self.turnedOffLabel = isOn and entry.label or nil
    self:PushHistory(change)
end

editor.HasSettings = function(self, frame)
    local entry = self:GetEntry(frame)
    return self:GetPage(entry) ~= nil
end

---Leaves Edit Mode for the options page of the frame. The options get a button that leads back.
editor.OpenSettings = function(self, frame)
    local entry = self:GetEntry(frame)
    local page = self:GetPage(entry)
    if not page then
        return
    end
    self.resumeKey = self:GetEntryKey(entry)
    self:DisableEditor(true)
    EXUI:GetModule('options-main'):OpenPageFromEditMode(page.module, page.tab, page.item)
end
