---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIIcons
local icons = EXUI:GetModule('icons')

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUIData
local data = EXUI:GetModule('data')

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUICharacterSettings
local characterSettings = EXUI:GetModule('character-settings')

----------------

-- Undo, redo and "changed" marks for the settings of the options window. A step remembers where a setting is (module,
-- tab, list item, group, field) and its old and new value. Going back calls the field's own onChange.
---@class EXUIOptionsHistory
local history = EXUI:GetModule('options-history')

local MAX_STEPS = 50
-- Clicks on +/- and typed letters that follow each other this fast are one step
local MERGE_SECONDS = 1.5
local MAX_VALUE_LETTERS = 24
local MAX_DIALOG_LINES = 10

-- Settings (name patterns) and tabs without undo. Buttons are never recorded, and neither are the editors for auras
-- and custom texts, which build their own pages.
local NOT_UNDOABLE = {
    ['Aura Displays'] = {
        -- Picks what the page shows
        names = { '^activeGroup$' },
    },
    ['Cooldown Manager'] = {
        -- Their change drops or copies over other settings
        names = { '^override%.', '^source%.type$', '^scopeMode$', '^scopeSpec$', '^contentMode$' },
        -- Rows are told apart by their number, which moves when one is deleted or reordered
        tabs = { conditions = true, linked = true },
    },
    ['Damage Meters'] = {
        names = { '^copyStyleFrom$' },
    },
    Home = {
        -- They write over many settings that can all be different
        names = { '^shape$', '^mainFont$' },
    },
    ['Resource Displays'] = {
        -- Drops the settings of the old type
        names = { '^resourceType$' },
    },
    Styles = {
        -- Choices for the buttons below them, and "use this style" boxes that forget the style used before
        names = { '^media%-', '^target%-', '^default%-for%-new$', '^style%-gallery$' },
    },
}

-- Modules with a fixed set of settings, which a new profile has as well. In the others (Aura Displays, Cooldown Manager,
-- Data Brokers, Damage Meters, Resource Displays, Styles) they belong to things the player made.
local DEFAULTS_KNOWN = {
    ['Action Bars'] = true,
    Bags = true,
    Chat = true,
    ['Custom Windows'] = true,
    General = true,
    ['M+ Timer'] = true,
    Minimap = true,
    Nameplates = true,
    Notifications = true,
    ['Objective Tracker'] = true,
    ['Raid Tools'] = true,
    ['Tweaks/Bugfixes'] = true,
    ['Unit Frames'] = true,
    ['XP Bar'] = true,
}

-- Settings that are not part of the profile, colors that follow another setting, and client settings with an unknown default
local NO_DEFAULT = {
    General = { uiScale = true, optionsWindowScale = true, locale = true },
    Minimap = { borderColor = true },
    Nameplates = { stackEnemies = true, stackFriendlies = true },
    ['Unit Frames'] = { castbarForegroundColor = true },
}

-- Tabs that show the settings of the selected group (Aura Displays)
local GROUP_TABS = { visual = true, conditions = true, load = true }

local ANCHOR_LABELS = {
    TOPLEFT = 'Top Left',
    TOP = 'Top',
    TOPRIGHT = 'Top Right',
    LEFT = 'Left',
    CENTER = 'Center',
    RIGHT = 'Right',
    BOTTOMLEFT = 'Bottom Left',
    BOTTOM = 'Bottom',
    BOTTOMRIGHT = 'Bottom Right',
}

history.steps = {}
history.position = 0
history.page = nil

local function copy(value)
    return type(value) == 'table' and CopyTable(value) or value
end

local function equal(a, b)
    if type(a) == 'number' and type(b) == 'number' then
        return math.abs(a - b) < 0.0001
    end
    if type(a) ~= 'table' or type(b) ~= 'table' then
        return a == b
    end
    for key, value in pairs(a) do
        if not equal(value, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

local function isSwitch(node)
    return node.type == 'toggle' or node.type == 'checkbox'
end

local function read(node)
    local value = node.currentValue()
    if isSwitch(node) then
        return value and true or false
    end
    if node.type == 'color-picker' and type(value) == 'table' then
        return { r = value.r, g = value.g, b = value.b, a = value.a or 1 }
    end
    return copy(value)
end

-- `node.undo = { read = function() end, write = function(value) end }` is for fields that show less than they change.
local function readExact(node)
    return node.undo and copy(node.undo.read()) or nil
end

local function valueText(node, value)
    if isSwitch(node) then
        return value and L['On'] or L['Off']
    end
    if type(value) == 'number' and node.type == 'range' then
        return value % 1 == 0 and string.format('%.0f', value) or string.format('%.2f', value)
    end
    if node.type == 'color-picker' and type(value) == 'table' then
        return string.format('|TInterface\\Buttons\\WHITE8X8:10:10:0:0:8:8:0:8:0:8:%d:%d:%d|t', value.r * 255, value.g * 255,
            value.b * 255)
    end
    if node.type == 'dropdown' then
        local options = node.options
        if node.getOptions and not node.isFontDropdown and not node.isTextureDropdown then
            options = node.getOptions()
        end
        local entry = type(options) == 'table' and options[value]
        entry = type(entry) == 'table' and entry.label or entry
        if type(entry) == 'string' and entry ~= '' then
            return L[entry]
        end
    end
    if node.type == 'anchor-point' then
        return L[ANCHOR_LABELS[value] or value]
    end
    if type(value) == 'string' and value ~= '' then
        return strlenutf8(value) <= MAX_VALUE_LETTERS and value or nil
    end
end

local function changeText(entry, from, to)
    local node, label = entry.node, entry.label
    local fromText, toText = valueText(node, from), valueText(node, to)
    if fromText and toText then
        return string.format('%s  %s > %s', label, fromText, toText)
    end
    return label
end

------------------------------------------------------------
-- Pages

local function visit(nodes, path, found, group)
    for _, node in ipairs(nodes) do
        if node.children then
            visit(node.children, node.label and (path .. '/' .. node.label) or path, found, node.label or group)
        elseif node.currentValue and node.onChange then
            local name = node.isModuleToggle and 'moduleToggle'
                or string.format('%s|%s|%s', path, node.type, node.name or node.label or '')
            table.insert(found, { node = node, name = name, group = group, label = L[node.label or ''] or '' })
        elseif node.toggle then
            -- The switch on a module tile
            table.insert(found, {
                node = node.toggle,
                name = string.format('%s|%s|%s', path, node.type, node.name),
                label = L[node.label],
            })
        end
    end
end

local function collect(nodes)
    local found, count, labels = {}, {}, {}
    visit(nodes, '', found)
    for _, entry in ipairs(found) do
        labels[entry.label] = (labels[entry.label] or 0) + 1
        count[entry.name] = (count[entry.name] or 0) + 1
        entry.index = count[entry.name]
    end
    for _, entry in ipairs(found) do
        -- The number of fields with the same name is part of the key: a list that got shorter no longer matches
        entry.key = string.format('%s#%d/%d', entry.name, entry.index, count[entry.name])
        if labels[entry.label] > 1 and entry.group then
            entry.label = string.format('%s: %s', L[entry.group], entry.label)
        end
    end
    return found
end

local function placeLabel(items, id)
    for _, item in ipairs(items or {}) do
        if item.ID == id then
            return item.label and L[item.label]
        end
    end
end

local function describePlace(page)
    local module = optionsController:GetAllModules()[page.module].module
    local parts = { optionsController:GetDisplayName(page.module) }
    if module.useTabs and module.GetTabs then
        parts[#parts + 1] = placeLabel(module:GetTabs(), page.tabID)
    end
    if optionsFields.splitView and module.GetSplitViewItems then
        parts[#parts + 1] = placeLabel(module:GetSplitViewItems(), page.itemID)
    end
    if module.useInnerTabs and module.GetSectionTabs then
        parts[#parts + 1] = placeLabel(module:GetSectionTabs(page.itemID), page.tabID)
    end
    return table.concat(parts, ' > ')
end

local function isUndoable(page, node)
    local blocked = NOT_UNDOABLE[page.module]
    if not blocked then
        return true
    end
    if blocked.tabs and blocked.tabs[page.tabID] then
        return false
    end
    for _, pattern in ipairs(blocked.names) do
        if (node.name or ''):find(pattern) then
            return false
        end
    end
    return true
end

-- Switches that turn a feature on or off have no mark and stay as they are when a page is reset
local function keepsState(node)
    return node.isModuleToggle or node.isElementToggle or node.isFeatureToggle
end

local function getPageKey(moduleName)
    return string.format('%s:%s:%s:%s', moduleName, optionsFields.currTabID or '', optionsFields.currItemID or '',
        tostring(optionsFields:IsAdvancedMode()))
end

--- What the page shows without the changes of this character. Nil as long as it has none.
history.GetPageShared = function(self, module)
    if not characterSettings:IsActive() then
        self.shared = nil
        return
    end
    local profile = characterSettings:GetShared(data:GetCurrentProfile())
    local key = string.format('%s:%s:%d', getPageKey(module:GetName()), module.currGroupID or '', characterSettings.revision)
    if self.shared and self.shared.key == key then
        return self.shared.values
    end
    local values = {}
    local search = EXUI:GetModule('options-search')
    local page = search.SavePage(module)
    data:ReadFromProfile(profile, function()
        -- The open item may only exist for this character
        local isBuilt, nodes = pcall(function()
            return optionsFields:NormalizeOptions(module:GetOptions(optionsFields.currTabID, optionsFields.currItemID))
        end)
        for _, entry in ipairs(isBuilt and collect(nodes) or {}) do
            local ok, value = pcall(read, entry.node)
            if ok and value ~= nil then
                local _, exact = pcall(readExact, entry.node)
                values[entry.key] = { value = value, exact = exact }
            end
        end
    end)
    -- Something only this character has has no value in the profile
    if not search.IsSamePage(page) then
        values = {}
    end
    search.RestorePage(page)
    self.shared = { key = key, values = values }
    return values
end

--- What the page shows in a profile that was never changed. The page is built a second time for it, because some
--- options hold on to the profile they were built with.
history.GetPageDefaults = function(self, module)
    if self.profile ~= data:GetData() then
        self:Clear()
    end
    local name = module:GetName()
    if not DEFAULTS_KNOWN[name] then
        return
    end
    local tabID, itemID = optionsFields.currTabID, optionsFields.currItemID
    local pageKey = getPageKey(name)
    if not self.defaults[pageKey] then
        local defaults = {}
        self.defaultProfile = self.defaultProfile or data:BuildDefaultProfile()
        data:ReadFromProfile(self.defaultProfile, function()
            for _, entry in ipairs(collect(optionsFields:NormalizeOptions(module:GetOptions(tabID, itemID)))) do
                -- A hidden setting may have nothing to read yet
                local ok, value = pcall(read, entry.node)
                if ok then
                    defaults[entry.key] = value
                end
            end
        end)
        self.defaults[pageKey] = defaults
    end
    return self.defaults[pageKey]
end

--- Called with the options of the page that is about to be shown.
---@param shared? table see GetPageShared
history.BeginPage = function(self, module, nodes, defaults, shared)
    local page = {
        module = module:GetName(),
        tabID = optionsFields.currTabID,
        itemID = optionsFields.currItemID,
        groupID = GROUP_TABS[optionsFields.currTabID] and module.currGroupID,
        isAdvanced = optionsFields:IsAdvancedMode(),
        entries = {},
        byNode = {},
        frames = {},
        moduleTable = module,
    }
    for _, entry in ipairs(collect(nodes)) do
        entry.undoable = isUndoable(page, entry.node)
        entry.shared = shared and shared[entry.key]
        page.entries[entry.key] = entry
        page.byNode[entry.node] = entry
    end
    if defaults then
        local skipped = NO_DEFAULT[page.module] or {}
        for key, entry in pairs(page.entries) do
            if entry.undoable and not keepsState(entry.node) and not skipped[entry.node.name] then
                entry.default = defaults[key]
            end
        end
    end
    self.page = page
end

local function isChanged(entry)
    return entry.default ~= nil and not equal(read(entry.node), entry.default)
end

-- Settings that undo leaves alone change others with them, so they can't be put back one by one either
local function isOwn(entry)
    local shared = entry.undoable and entry.shared
    if not shared then
        return false
    end
    if shared.exact ~= nil then
        return not equal(readExact(entry.node), shared.exact)
    end
    return not equal(read(entry.node), shared.value)
end

--- Settings on screen that differ from their default.
history.GetChangedEntries = function(self)
    local changed = {}
    for _, entry in pairs(self.page and self.page.byNode or {}) do
        if self.page.frames[entry] and isChanged(entry) then
            table.insert(changed, entry)
        end
    end
    table.sort(changed, function(a, b)
        return a.order < b.order
    end)
    return changed
end

------------------------------------------------------------
-- Steps

history.Clear = function(self)
    self.steps = {}
    self.position = 0
    self.defaults = {}
    self.defaultProfile = nil
    self.shared = nil
    self.profile = data:GetData()
    self:Notify()
end

history.Notify = function(self)
    if self.onUpdate then
        self.onUpdate()
    end
end

local function mergeToken(entry, frame)
    -- One visit of the color picker is one step, however long it stays open
    if entry.node.type == 'color-picker' then
        return frame.previousColor
    end
end

history.AddStep = function(self, step)
    for i = #self.steps, self.position + 1, -1 do
        table.remove(self.steps, i)
    end
    table.insert(self.steps, step)
    if #self.steps > MAX_STEPS then
        table.remove(self.steps, 1)
    end
    self.position = #self.steps
end

local function newStep(page, changes)
    return {
        module = page.module,
        tabID = page.tabID,
        itemID = page.itemID,
        groupID = page.groupID,
        isAdvanced = page.isAdvanced,
        place = describePlace(page),
        changes = changes,
        time = GetTime(),
    }
end

local function samePage(step, page)
    return page and step.module == page.module and step.tabID == page.tabID and step.itemID == page.itemID
        and step.groupID == page.groupID
end

local function canMerge(step, page, entry, token)
    if not step or #step.changes ~= 1 or step.isReset or not samePage(step, page) or step.changes[1].key ~= entry.key then
        return false
    end
    if entry.node.type == 'color-picker' then
        return token ~= nil and step.token == token
    end
    return GetTime() - step.time < MERGE_SECONDS
end

---@param tracked? table from characterSettings:Track
history.Record = function(self, page, entry, old, new, token, exact, tracked)
    local last = self.position == #self.steps and self.steps[self.position]
    if canMerge(last, page, entry, token) then
        local change = last.changes[1]
        change.new = new
        if exact then
            change.exact.new = exact.new
        end
        last.time = GetTime()
        last.tracked = characterSettings:MergeTracked(last.tracked, tracked)
        if equal(exact and change.exact.old or change.old, exact and exact.new or new) then
            table.remove(self.steps)
            self.position = #self.steps
        end
        return
    end
    local step = newStep(page, {
        { key = entry.key, node = entry.node, label = entry.label, old = old, new = new, exact = exact },
    })
    step.token = token
    step.tracked = tracked
    self:AddStep(step)
end

-- A change for everyone can move what the marks on this page compare with
local function updateShared(self, page)
    local values = self:GetPageShared(page.moduleTable)
    for key, entry in pairs(page.entries) do
        entry.shared = values and values[key]
        self:UpdateMark(entry.node)
    end
end

characterSettings:Observe('enabled', function()
    if history.page then
        updateShared(history, history.page)
    end
end)

local function runChange(self, page, entry, frame, onChange, ...)
    local old, exactOld = read(entry.node), readExact(entry.node)
    local args, count = { ... }, select('#', ...)
    local tracked = characterSettings:Track(function()
        onChange(unpack(args, 1, count))
    end)
    if self.profile ~= data:GetData() then
        self:Clear()
        return
    end
    local new = read(entry.node)
    local exact = exactOld ~= nil and { old = exactOld, new = readExact(entry.node) } or nil
    local isSame = equal(exact and exact.old or old, exact and exact.new or new)
    -- A setting that was never filled in has no value to go back to
    if entry.undoable and old ~= nil and new ~= nil and not isSame then
        self:Record(page, entry, old, new, mergeToken(entry, frame), exact, tracked)
    end
    if tracked and #tracked > 0 and page == self.page then
        updateShared(self, page)
    else
        self:UpdateMark(entry.node)
    end
    self:Notify()
end

local function openPage(step)
    if samePage(step, history.page) and optionsController:GetSelectedModuleName() == step.module then
        return true
    end
    local registered = optionsController:GetAllModules()[step.module]
    if step.groupID then
        registered.module.currGroupID = step.groupID
    end
    optionsFields:OpenPage(step.module, step.tabID, step.itemID)
    return samePage(step, history.page)
end

-- Group titles can show a value, so a changed title must not hide the setting.
local function findEntry(page, change)
    local match = page.entries[change.key]
    if match or not change.node.name then
        return match
    end
    for _, entry in pairs(page.entries) do
        if entry.node.name == change.node.name and entry.node.type == change.node.type then
            if match then
                return nil
            end
            match = entry
        end
    end
    return match
end

local function printSkipped(change, isMissing)
    local text = isMissing and L['"%s" no longer exists, so there is nothing to change back.']
        or L['"%s" was changed in another way in the meantime, so it was left as it is.']
    EXUI.utils.printOut(string.format(text, change.label))
end

local function apply(changes, fromKey, toKey, first, last, direction)
    local page = history.page
    local skipped, isMissing
    optionsFields:HoldRefresh(function()
        for i = first, last, direction do
            local change = changes[i]
            local entry = findEntry(page, change)
            local exact = entry and entry.node.undo and change.exact
            if exact and equal(readExact(entry.node), exact[fromKey]) then
                entry.node.undo.write(copy(exact[toKey]))
            elseif entry and not exact and equal(read(entry.node), change[fromKey]) then
                entry.node.onChange(copy(change[toKey]))
            elseif not skipped then
                skipped, isMissing = change, not entry
            end
        end
    end)
    if skipped then
        printSkipped(skipped, isMissing)
    end
end

-- Simple and Advanced mode show some settings with different fields
local function openStep(step)
    local function countFound()
        local count = 0
        if openPage(step) then
            for _, change in ipairs(step.changes) do
                count = count + (findEntry(history.page, change) and 1 or 0)
            end
        end
        return count
    end
    local function setAdvanced(isAdvanced)
        local optionsMain = EXUI:GetModule('options-main')
        optionsMain:SetAdvancedMode(isAdvanced)
        optionsMain:SyncModeToggle()
    end
    local found = countFound()
    local isAdvanced = optionsFields:IsAdvancedMode()
    if found < #step.changes and step.isAdvanced ~= isAdvanced then
        setAdvanced(step.isAdvanced)
        if countFound() <= found then
            setAdvanced(isAdvanced)
        end
    end
    return openPage(step)
end

local function move(self, step, fromKey, toKey, first, last, direction)
    if openStep(step) then
        characterSettings:Replay(step.tracked, direction < 0, function()
            apply(step.changes, fromKey, toKey, first, last, direction)
        end)
        if characterSettings:IsActive() and self.page then
            updateShared(self, self.page)
        end
        local entry = findEntry(self.page, step.changes[first])
        optionsFields:ShowField(entry and self.page.frames[entry])
    else
        printSkipped(step.changes[1], true)
    end
    self:Notify()
end

history.CanUndo = function(self)
    return self.position > 0
end

history.CanRedo = function(self)
    return self.position < #self.steps
end

history.Undo = function(self)
    local step = self.steps[self.position]
    if not step or InCombatLockdown() then
        return
    end
    self.position = self.position - 1
    move(self, step, 'new', 'old', #step.changes, 1, -1)
end

history.Redo = function(self)
    local step = self.steps[self.position + 1]
    if not step or InCombatLockdown() then
        return
    end
    self.position = self.position + 1
    move(self, step, 'old', 'new', 1, #step.changes, 1)
end

local function describeStep(step, fromKey, toKey)
    local text
    if #step.changes == 1 then
        local change = step.changes[1]
        text = changeText(change, change[fromKey], change[toKey])
    else
        text = string.format(L['Reset of %d settings'], #step.changes)
    end
    return step.place .. '\n' .. text
end

history.GetUndoText = function(self)
    local step = self.steps[self.position]
    return step and string.format(L['Undo: %s'], describeStep(step, 'new', 'old')) or L['Nothing to undo']
end

history.GetRedoText = function(self)
    local step = self.steps[self.position + 1]
    return step and string.format(L['Redo: %s'], describeStep(step, 'old', 'new')) or L['Nothing to redo']
end

------------------------------------------------------------
-- Back to default

local function setValues(self, entries, write)
    local page = self.page
    local before = {}
    for i, entry in ipairs(entries) do
        before[i] = read(entry.node)
    end
    -- Exact values can include another setting of the same step
    local exactBefore = #entries == 1 and readExact(entries[1].node) or nil
    local tracked = characterSettings:Track(function()
        optionsFields:HoldRefresh(function()
            for _, entry in ipairs(entries) do
                write(entry)
            end
        end)
    end)
    local changes = {}
    for i, entry in ipairs(entries) do
        local new = read(entry.node)
        if before[i] ~= nil and not equal(before[i], new) then
            local exact = exactBefore ~= nil and { old = exactBefore, new = readExact(entry.node) } or nil
            table.insert(changes, {
                key = entry.key, node = entry.node, label = entry.label, old = before[i], new = new, exact = exact,
            })
        end
    end
    if #changes > 0 then
        local step = newStep(page, changes)
        step.isReset = true
        step.tracked = tracked
        self:AddStep(step)
    end
    self:Notify()
end

history.Reset = function(self, entries)
    setValues(self, entries, function(entry)
        entry.node.onChange(copy(entry.default))
    end)
end

--- Gives a setting the value of the profile again. Only this character changes.
history.ResetToShared = function(self, entry)
    characterSettings:RunForCharacter(function()
        setValues(self, { entry }, function()
            if entry.shared.exact ~= nil then
                entry.node.undo.write(copy(entry.shared.exact))
            else
                entry.node.onChange(copy(entry.shared.value))
            end
        end)
    end)
end

history.ConfirmResetPage = function(self)
    local entries = self:GetChangedEntries()
    if #entries == 0 then
        return
    end
    if not self.dialog then
        local dialog = EXFrames:GetFrame('dialog-frame'):Create()
        dialog:SetButtons({
            {
                text = L['Reset'],
                onClick = function()
                    dialog:HideDialog()
                    self:Reset(self.pendingReset)
                end,
                color = EXFrames.Theme.danger,
            },
            {
                text = L['Cancel'],
                onClick = function()
                    dialog:HideDialog()
                end,
                color = EXFrames.Theme.faded,
            },
        })
        -- A reload dialog can be open at the same spot
        dialog:SetFrameLevel(200)
        self.dialog = dialog
    end
    self.pendingReset = entries
    local lines = { string.format(L['These settings on this page go back to their default (%d):'], #entries), '' }
    for i, entry in ipairs(entries) do
        if i > MAX_DIALOG_LINES then
            table.insert(lines, string.format(L['and %d more'], #entries - MAX_DIALOG_LINES))
            break
        end
        table.insert(lines, changeText(entry, read(entry.node), entry.default))
    end
    table.insert(lines, '')
    table.insert(lines, L['You can undo this.'])
    self.dialog:SetText(table.concat(lines, '\n'))
    self.dialog:ShowDialog()
end

------------------------------------------------------------
-- Marks next to the label: changed from the default, and changed for this character only. Clicking one puts the setting
-- back to the default or to the value of the profile.

local MARK_SIZE = 11
local MARK_GAP = 9
-- From the middle of a label down to the bottom of its letters
local LABEL_BASELINE = 3.4
local LABEL_BESIDE = {
    ['toggle'] = true,
    ['checkbox'] = true,
    ['tri-state-checkbox'] = true,
    ['color-picker'] = true,
    ['gradient-picker'] = true,
}

local MARKS = {
    {
        key = 'exuiMark',
        icon = 'reset',
        bottom = MARK_SIZE * 20 / 48,
        color = EXFrames.Theme.accentLight,
        isShown = isChanged,
        getText = function(entry)
            local text = valueText(entry.node, entry.default)
            return (text and string.format(L['Changed. Default: %s'], text) or L['Changed from the default'])
                .. '\n' .. L['Click to put it back']
        end,
        onClick = function(entry)
            history:Reset({ entry })
        end,
    },
    {
        key = 'exuiOwnMark',
        icon = 'character',
        bottom = MARK_SIZE * 24 / 48,
        color = { 0.45, 0.78, 1, 1 },
        isShown = isOwn,
        getText = function(entry)
            local text = valueText(entry.node, entry.shared.value)
            return (text and string.format(L['Only for this character. Profile: %s'], text) or L['Only for this character'])
                .. '\n' .. L['Click to use the value of the profile']
        end,
        onClick = function(entry)
            history:ResetToShared(entry)
        end,
    },
}

local function placeMarks(field)
    local label = field.label or field.Label
    local shown = {}
    for _, mark in ipairs(MARKS) do
        local button = field[mark.key]
        if button and button:IsShown() then
            table.insert(shown, button)
        end
    end
    if #shown == 0 then
        return
    end
    local width = label:GetUnboundedStringWidth()
    if isSwitch(shown[1].entry.node) then
        -- Long labels of switches end at the edge of their column
        width = math.min(width, field:GetWidth() - (label:GetLeft() or 0) + (field:GetLeft() or 0)
            - (MARK_SIZE + MARK_GAP) * #shown)
    end
    -- Over a control, marks stand on the line of the letters to keep the same distance to it
    local isBeside = LABEL_BESIDE[shown[1].entry.node.type]
    for i, button in ipairs(shown) do
        button:SetPoint('LEFT', label, 'LEFT', math.max(0, width) + MARK_GAP + (i - 1) * (MARK_SIZE + MARK_GAP),
            isBeside and 0 or button.bottom - LABEL_BASELINE)
    end
end

local function createMark(field, mark)
    local button = CreateFrame('Button', nil, field)
    button:SetSize(MARK_SIZE, MARK_SIZE)
    button.bottom = mark.bottom
    button:SetHitRectInsets(-4, -4, -4, -4)
    local icon = button:CreateTexture(nil, 'OVERLAY')
    icons:Set(icon, mark.icon, MARK_SIZE)
    icon:SetPoint('CENTER')
    icon:SetVertexColor(unpack(mark.color))
    button.tooltip = EXFrames:GetFrame('tooltip'):Get({ text = '' }, button)
    button:SetScript('OnEnter', function(self)
        icon:SetVertexColor(unpack(EXFrames.Theme.white))
        self.tooltip:SetText(mark.getText(self.entry))
        self.tooltip:ShowTooltip()
    end)
    button:SetScript('OnLeave', function(self)
        icon:SetVertexColor(unpack(mark.color))
        self.tooltip:HideTooltip()
    end)
    button:SetScript('OnHide', function(self)
        self.tooltip:Hide()
    end)
    button:SetScript('OnClick', function(self)
        mark.onClick(self.entry)
    end)
    if not field.exuiMarksPlaced then
        field.exuiMarksPlaced = true
        field:HookScript('OnSizeChanged', placeMarks)
    end
    return button
end

local function hideMarks(field)
    for _, mark in ipairs(MARKS) do
        if field[mark.key] then
            field[mark.key]:Hide()
        end
    end
end

-- Fields go back to a pool that other windows use too.
local function hideMarksOnDestroy(field)
    if field.exuiMarkDestroy then
        return
    end
    local destroy = field.Destroy
    field.exuiMarkDestroy = true
    field.Destroy = function(self, ...)
        hideMarks(self)
        self.exuiMarkDestroy = nil
        self.Destroy = destroy
        return destroy(self, ...)
    end
end

history.UpdateMark = function(self, node)
    local entry = self.page and self.page.byNode[node]
    local field = entry and self.page.frames[entry]
    if not field or not (field.label or field.Label) then
        return
    end
    for _, mark in ipairs(MARKS) do
        if mark.isShown(entry) then
            field[mark.key] = field[mark.key] or createMark(field, mark)
            field[mark.key].entry = entry
            field[mark.key]:Show()
            hideMarksOnDestroy(field)
        elseif field[mark.key] then
            field[mark.key]:Hide()
        end
    end
    placeMarks(field)
end

--- Connects a field on screen with its setting. `display` is the localized copy of `node` the widget works with.
history.Attach = function(self, field, display, node)
    local page = self.page
    local entry = page and page.byNode[node]
    if not entry then
        hideMarks(field)
        return
    end
    page.count = (page.count or 0) + 1
    entry.order = page.count
    page.frames[entry] = field
    display.onChange = function(...)
        runChange(self, page, entry, field, node.onChange, ...)
    end
    if node.type == 'range' then
        field:SetOnChange(display.onChange)
    end
end
