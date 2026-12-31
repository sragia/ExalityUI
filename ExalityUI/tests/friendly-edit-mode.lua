local _, ns = ...

local editor = ns:GetModule('editor')
local optionsFields = ns:GetModule('options-fields')
local optionsMain = ns:GetModule('options-main')
local optionsController = ns:GetModule('options-controller')
local ufCore = ns:GetModule('uf-core')

local function open()
    if editor:IsEditorEnabled() then
        editor:DisableEditor(true)
    end
    editor.resumeKey = nil
    assert(editor:EnableEditor())
    Mecha.AdvanceTime(0.5)
end

local function close()
    editor:DisableEditor(true)
    Mecha.AdvanceTime(0.5)
end

local function turnOnEverything()
    for name, registered in pairs(optionsController:GetAllModules()) do
        local module = registered.module
        if module.GetModuleToggle and not module:GetModuleToggle().currentValue() and name ~= 'Nameplates' then
            module:GetModuleToggle().onChange(true)
        end
    end
    for _, page in ipairs({
        { 'Raid Tools', 'brezz', 'brezzEnabled' },
        { 'Raid Tools', 'readyCheck', 'readyCheckEnabled' },
        { 'Raid Tools', 'pullTimer', 'pullTimerEnabled' },
        { 'Raid Tools', 'encounterTimer', 'encounterTimerEnabled' },
        { 'Tweaks/Bugfixes', nil, 'flight-timer' },
        { 'Custom Windows', 'lootRolls', 'lootRollsEnabled' },
    }) do
        editor:WriteFields({ module = page[1], item = page[2] }, {}, { { page[3], true } })
    end
    local displays = ns:GetModule('resource-displays-core')
    displays:CreateNewDisplay('Mana')
    displays:InitFrames()
    ns:GetModule('minimap'):RegisterEditorFrames()
    ns:GetModule('cdm-data'):Create('group')
    ns:GetModule('cdm'):Rebuild()
    local auraDisplays = ns:GetModule('aura-displays')
    auraDisplays:RefreshDisplay(auraDisplays:CreateNewDisplay())
    local brokers = ns:GetModule('data-brokers')
    local brokerID = brokers.Displays:CreateNew()
    brokers.Data:UpdateValueForBroker(brokerID, 'brokerName', 'EXUI: Clock')
    brokers.Displays:UpdateById(brokerID)
    Mecha.AdvanceTime(1)
end
turnOnEverything()

local function find(key)
    return editor:GetEntryByKey(key)
end

local PLAYER = 'Unit Frames/player/general/'
local TARGET = 'Unit Frames/target/general/'

local function rect(frame)
    local left, bottom, width, height = frame:GetRect()
    return left, bottom, left + width, bottom + height
end

local function overlaps(a, b)
    local left, bottom, right, top = rect(a)
    local otherLeft, otherBottom, otherRight, otherTop = rect(b)
    return left < otherRight and otherLeft < right and bottom < otherTop and otherBottom < top
end

local function assertNear(expected, actual, message)
    assert(math.abs(expected - actual) < 0.1,
        string.format('%s: expected %s, got %s', message or '', tostring(expected), tostring(actual)))
end

local function clickAt(frame, button)
    Mecha.Click(frame.editor, button)
    Mecha.AdvanceTime(0.1)
end

test('Every frame in Edit Mode leads to an existing options page and has its own key', function()
    open()
    local keys = {}
    for _, entry in ipairs(editor.frames) do
        local page = editor:GetPage(entry)
        assert(page ~= nil, entry.label .. ' has no page')
        assert(optionsController:GetAllModules()[page.module] ~= nil, entry.label .. ' has a wrong module')
        assert(editor:GetToggle(entry) ~= nil, entry.label .. ' has no toggle')
        local key = editor:GetEntryKey(entry)
        assert(keys[key] == nil, key .. ' is used twice')
        keys[key] = true
    end
    assert(#editor.frames >= 40, 'only ' .. #editor.frames .. ' frames')
    close()
end)

test('Size sliders change the frame and can be undone', function()
    open()
    local keys = {}
    for _, entry in ipairs(editor.frames) do
        if entry.editorActive then
            table.insert(keys, editor:GetEntryKey(entry))
        end
    end
    for _, key in ipairs(keys) do
        for _, field in ipairs(editor:GetSizeFields(find(key))) do
            local value = field.value + field.step <= field.max and field.value + field.step or field.value - field.step
            editor:SetActiveFrame(find(key).frame)
            editor:SetSizeField(find(key).frame, field.name, value)
            Mecha.AdvanceTime(0.5)
            local function stored()
                for _, current in ipairs(editor:GetSizeFields(find(key))) do
                    if current.name == field.name then
                        return current.value
                    end
                end
            end
            assertNear(value, stored(), key .. ' ' .. field.name)
            assert(editor.activeFrame == find(key).frame, key .. ' is no longer selected')
            editor:Undo()
            Mecha.AdvanceTime(0.5)
            assertNear(field.value, stored(), key .. ' ' .. field.name .. ' undone')
            assert(not editor:CanUndo(), key .. ' left a step behind')
        end
    end
    close()
end)

test('Unit frames show their new size while editing', function()
    open()
    for _, key in ipairs({ PLAYER, 'Unit Frames/party/general/', 'Unit Frames/raid/general/', 'Unit Frames/boss/general/' }) do
        local frame = find(key).frame
        local before = frame:GetWidth()
        editor:SetSizeField(frame, 'sizeWidth', 180)
        Mecha.AdvanceTime(0.1)
        assert(math.abs(before - frame:GetWidth()) > 1, key .. ' kept its width')
        editor:Undo()
        Mecha.AdvanceTime(0.1)
        assertNear(before, frame:GetWidth(), key)
    end
    close()
end)

test('A shared button size becomes a size of its own, undo shares it again', function()
    open()
    local key = 'Action Bars/layout/bar1/'
    local bar = ns:GetModule('action-bars'):GetDB().bars.bar1
    assert(bar.useGlobalSize ~= false)
    editor:SetSizeField(find(key).frame, 'width', 50)
    assertEquals(false, ns:GetModule('action-bars'):GetDB().bars.bar1.useGlobalSize)
    assertEquals(50, editor:GetSizeFields(find(key))[1].value)
    editor:Undo()
    assert(ns:GetModule('action-bars'):GetDB().bars.bar1.useGlobalSize ~= false)
    close()
end)

test('Frames can be turned off and brought back with undo', function()
    open()
    local keys = {}
    for _, entry in ipairs(editor.frames) do
        if entry.editorActive then
            table.insert(keys, editor:GetEntryKey(entry))
        end
    end
    for _, key in ipairs(keys) do
        local frame = find(key).frame
        editor:SetActiveFrame(frame)
        editor:ToggleFrame(frame)
        Mecha.AdvanceTime(0.5)
        local entry = find(key)
        if key:match('^Minimap') then
            assert(entry.editorActive, 'the minimap stays until a reload')
        else
            assert(not entry or not entry.editorActive, key .. ' is still there')
            assert(not frame.editor or not frame.editor:IsShown(), key .. ' still has its overlay')
            assert(not editor.panel:IsShown(), key .. ' kept the panel')
            assertNotNil(editor.turnedOffLabel)
        end
        editor:Undo()
        Mecha.AdvanceTime(0.5)
        assert(find(key) and find(key).editorActive, key .. ' did not come back')
        assert(find(key).frame.editor:IsShown(), key .. ' has no overlay')
    end
    ns:GetModule('options-reload-dialog').dialog:HideDialog()
    close()
end)

test('Dragging selects and saves, undo and redo go through the same save', function()
    open()
    local frame = find(PLAYER).frame
    local x = ufCore:GetValueForUnit('player', 'positionXOff')
    Mecha.Drag(frame.editor, 60, 40)
    Mecha.AdvanceTime(0.1)
    assert(editor.activeFrame == frame, 'not selected')
    assert(editor.panel:IsShown(), 'no panel after the drag')
    local left = frame:GetLeft()
    local moved = ufCore:GetValueForUnit('player', 'positionXOff')
    assert(math.abs(moved - x) > 1, 'not saved')
    assert(editor:HasMoved(frame))

    editor:Undo()
    assertNear(left - 60, frame:GetLeft(), 'undo')
    assert(not editor:HasMoved(frame))
    editor:Redo()
    assertNear(left, frame:GetLeft(), 'redo')
    assertNear(moved, ufCore:GetValueForUnit('player', 'positionXOff'), 'redo saved')
    editor:RestorePosition(frame)
    assertNear(left - 60, frame:GetLeft(), 'put back')
    editor:Undo()
    editor:DiscardChanges()
    assertNear(left - 60, frame:GetLeft(), 'discard')
    close()
    assertNear(left - 60, frame:GetLeft(), 'after closing')
end)

test('Quick arrow presses are one undo step', function()
    open()
    local frame = find(PLAYER).frame
    editor:SetActiveFrame(frame)
    local left = frame:GetLeft()
    for _ = 1, 5 do
        Mecha.PressKey('RIGHT')
    end
    assert(frame:GetLeft() > left)
    assertEquals(1, #editor.history)
    Mecha.PressKey('CTRL-Z')
    assertNear(left, frame:GetLeft(), 'Ctrl+Z')
    Mecha.PressKey('CTRL-Y')
    assert(frame:GetLeft() > left)
    editor:Undo()
    close()
end)

test('Frames can be centered and put at the edges of the screen', function()
    open()
    for _, key in ipairs({ PLAYER, 'Chat/layout//', 'Action Bars//microMenu/' }) do
        local frame = find(key).frame
        local screenLeft, screenBottom, screenRight, screenTop = rect(UIParent)
        local bottom = frame.editor:GetBottom()
        editor:AlignOnScreen(frame, 'CENTER')
        local left, newBottom, right = rect(frame.editor)
        assertNear((screenLeft + screenRight) / 2, (left + right) / 2, key .. ' centered')
        assertNear(bottom, newBottom, key .. ' kept its height')
        editor:AlignOnScreen(frame, 'LEFT')
        assert(frame.editor:GetLeft() - screenLeft < 8, key .. ' left')
        editor:AlignOnScreen(frame, nil, 'TOP')
        assert(screenTop - frame.editor:GetTop() < 8, key .. ' top')
        assert(frame.editor:GetLeft() - screenLeft < 8, key .. ' still left')
        editor:AlignOnScreen(frame, 'RIGHT', 'BOTTOM')
        assert(screenRight - frame.editor:GetRight() < 8 and frame.editor:GetBottom() - screenBottom < 8, key)
    end
    editor:DiscardChanges()
    close()
end)

test('The panel is on screen and never on its frame', function()
    open()
    for _, mode in ipairs({ 'simple', 'advanced' }) do
        ns:GetModule('data'):SetOptionsMode(mode)
        editor.panelOutdated = true
        local frame = find(PLAYER).frame
        for _, horizontal in ipairs({ 'LEFT', 'CENTER', 'RIGHT' }) do
            for _, vertical in ipairs({ 'TOP', 'CENTER', 'BOTTOM' }) do
                editor:SetActiveFrame(frame)
                editor:AlignOnScreen(frame, horizontal, vertical)
                Mecha.AdvanceTime(0.1)
                local where = mode .. ' ' .. horizontal .. ' ' .. vertical
                assert(editor.panel:IsShown(), where)
                assert(not overlaps(editor.panel, frame), where .. ' covers the frame')
                local left, bottom, right, top = rect(editor.panel)
                assert(left >= 0 and bottom >= 0 and right <= UIParent:GetRight() and top <= UIParent:GetTop(),
                    where .. ' is off screen')
            end
        end
        assertEquals(mode == 'advanced', editor.panel.x:IsShown())
        assertEquals(mode == 'advanced', editor.panel.point:IsShown())
    end
    ns:GetModule('data'):SetOptionsMode('simple')
    editor:DiscardChanges()
    close()
end)

test('Frames under each other can all be selected', function()
    open()
    local player, target = find(PLAYER).frame, find(TARGET).frame
    editor:SetSizeField(target, 'sizeWidth', 90)
    for _, frame in ipairs({ player, target }) do
        editor:ApplyPosition(frame, 'CENTER', UIParent, 'CENTER', 0, 330)
    end
    Mecha.AdvanceTime(0.1)
    editor:SetActiveFrame(nil)
    clickAt(player)
    assert(editor.activeFrame == target, 'the smaller one comes first')
    local index, count = editor:GetOverlap()
    assertEquals(1, index)
    assert(count >= 2)
    assert(editor.panel.next:IsShown())
    local seen = {}
    for _ = 1, count do
        seen[editor.activeFrame] = true
        clickAt(player)
    end
    assert(seen[player] and seen[target])
    editor:DiscardChanges()
    close()
end)

test('Settings opens the page of the frame and leads back', function()
    open()
    local keys = {}
    for _, entry in ipairs(editor.frames) do
        if entry.editorActive then
            table.insert(keys, editor:GetEntryKey(entry))
        end
    end
    editor:SetActiveFrame(find(PLAYER).frame)
    editor:NudgeFrame(find(PLAYER).frame, 30, 0)
    for _, key in ipairs(keys) do
        local entry = find(key)
        local page = editor:GetPage(entry)
        editor:SetActiveFrame(entry.frame)
        editor:OpenSettings(entry.frame)
        Mecha.AdvanceTime(0.5)
        assert(not editor:IsEditorEnabled())
        assert(optionsMain.window:IsShown(), key)
        assertEquals(page.module, optionsController:GetSelectedModuleName())
        if page.tab then
            assert(page.tab == optionsFields.currTabID, key .. ' tab ' .. tostring(optionsFields.currTabID))
        end
        if page.item then
            assert(page.item == optionsFields.currItemID, key .. ' item ' .. tostring(optionsFields.currItemID))
        end
        assert(#optionsFields.fields > 0, key .. ' page is empty')
        assert(optionsMain.backButton:IsShown())
        Mecha.Click(optionsMain.backButton)
        Mecha.AdvanceTime(0.5)
        assert(editor:IsEditorEnabled())
        assert(not optionsMain.window:IsShown(), key .. ' window stayed')
        assertEquals(key, editor.activeFrame and editor:GetEntryKey(editor:GetEntry(editor.activeFrame)))
    end
    assert(editor:CanUndo(), 'the steps are gone')
    editor:DiscardChanges()
    editor:DisableEditor()
    Mecha.AdvanceTime(0.5)
    assert(not optionsMain.window:IsShown(), 'options were not open before')
end)

test('Closing the options forgets the way back', function()
    open()
    editor:OpenSettings(find(PLAYER).frame)
    Mecha.AdvanceTime(0.5)
    optionsMain.window:HideWindow()
    Mecha.AdvanceTime(0.5)
    assertNil(editor.resumeKey)
    optionsMain:Show()
    assert(not optionsMain.backButton:IsShown())
    optionsMain.window:HideWindow()
    Mecha.AdvanceTime(0.5)
end)

test('Moving the cast bar of the target does not touch the one of the player', function()
    ufCore:UpdateValueForUnit('target', 'castbarEnable', true)
    ufCore:UpdateValueForUnit('target', 'castbarAnchorToFrame', false)
    local before = ufCore:GetValueForUnit('player', 'castbarXOffUIParent')
    open()
    ufCore:UpdateFrameForUnit('target')
    Mecha.AdvanceTime(0.1)
    local entry = find('Unit Frames/target/castbar/target')
    assertNotNil(entry)
    editor:NudgeFrame(entry.frame, 25, 0)
    assertEquals(before, ufCore:GetValueForUnit('player', 'castbarXOffUIParent'))
    editor:DiscardChanges()
    close()
end)

test('Snap uses the grid only while it is shown', function()
    open()
    local frame = find(PLAYER).frame
    editor:SetSnapEnabled(true)
    editor.gridShown = true
    editor:RefreshGrid()
    assert(editor.grid:IsShown())
    local center = UIParent:GetWidth() / 2
    editor:ApplyPosition(frame, 'BOTTOMLEFT', UIParent, 'BOTTOMLEFT', center + 64 + 5, 300)
    assertNear(center + 64, frame:GetLeft(), 'grid line')
    editor.gridShown = false
    editor:RefreshGrid()
    assert(not editor.grid:IsShown())
    editor:ApplyPosition(frame, 'BOTTOMLEFT', UIParent, 'BOTTOMLEFT', center + 64 + 5, 300)
    assertNear(center + 69, frame:GetLeft(), 'no grid')
    editor:SetSnapEnabled(false)
    editor:DiscardChanges()
    close()
end)

local function activeKeys()
    local keys = {}
    for _, entry in ipairs(editor.frames) do
        if entry.editorActive then
            table.insert(keys, editor:GetEntryKey(entry))
        end
    end
    return keys
end

-- Paths of all values that differ
local function differences(before, after, path, found)
    found = found or {}
    for key in pairs(before) do
        if after[key] == nil then
            table.insert(found, path .. '.' .. tostring(key) .. ' is gone')
        end
    end
    for key, value in pairs(after) do
        local where = path .. '.' .. tostring(key)
        if type(value) == 'table' and type(before[key]) == 'table' then
            differences(before[key], value, where, found)
        elseif value ~= before[key] then
            table.insert(found, string.format('%s: %s -> %s', where, tostring(before[key]), tostring(value)))
        end
    end
    return found
end

local function detachCastBar(unit, x, y)
    ufCore:UpdateValueForUnit(unit, 'castbarEnable', true)
    ufCore:UpdateValueForUnit(unit, 'castbarAnchorToFrame', false)
    ufCore:UpdateValueForUnit(unit, 'castbarXOffUIParent', x)
    ufCore:UpdateValueForUnit(unit, 'castbarYOffUIParent', y)
    ufCore:UpdateFrameForUnit(unit)
end

test('Opening and closing changes nothing in the profile or on screen', function()
    detachCastBar('player', 11.3, -22.6)
    detachCastBar('target', 33.7, 44.1)
    detachCastBar('boss', 55.2, 66.9)
    Mecha.AdvanceTime(1)
    local function capture()
        local state = {}
        for _, entry in ipairs(editor.frames) do
            local frame = entry.frame
            local left, bottom, width, height = frame:GetRect()
            state[editor:GetEntryKey(entry)] = string.format('%s %.2f %.1f %.1f %.1f %.1f', tostring(frame:IsShown()),
                frame:GetAlpha(), left or 0, bottom or 0, width or 0, height or 0)
        end
        return state
    end
    local profile, state = CopyTable(ns:GetModule('data').data), capture()
    for _ = 1, 4 do
        open()
        close()
    end
    Mecha.AdvanceTime(1)
    local found = differences(profile, ns:GetModule('data').data, 'profile')
    differences(state, capture(), 'screen', found)
    assert(#found == 0, table.concat(found, '\n'))
end)

test('What was turned off in Edit Mode comes back from the options', function()
    open()
    local keys = activeKeys()
    close()
    local problems = {}
    for _, key in ipairs(keys) do
        local frame = find(key).frame
        local wasShown = frame:IsShown()
        open()
        local entry = find(key)
        local page, toggle = editor:GetPage(entry), entry.meta.toggle
        editor:ToggleFrame(entry.frame)
        Mecha.AdvanceTime(0.5)
        close()
        editor:WriteFields(page, {}, { { toggle, true } })
        Mecha.AdvanceTime(0.5)
        entry = find(key)
        if not entry or entry.frame:IsShown() ~= wasShown then
            table.insert(problems, string.format('%s: shown %s -> %s', key, tostring(wasShown),
                tostring(entry and entry.frame:IsShown())))
        end
    end
    ns:GetModule('options-reload-dialog').dialog:HideDialog()
    assert(#problems == 0, table.concat(problems, '\n'))
end)

test('A cast bar is visible again after it or its frame was turned off in Edit Mode', function()
    detachCastBar('player', 0, -200)
    for _, step in ipairs({
        { 'Unit Frames/player/castbar/player', 'castbar', 'castbarEnable' },
        { PLAYER, 'general', 'enable' },
    }) do
        open()
        editor:ToggleFrame(find(step[1]).frame)
        Mecha.AdvanceTime(0.5)
        close()
        editor:WriteFields({ module = 'Unit Frames', tab = 'player', item = step[2] }, {}, { { step[3], true } })
        Mecha.AdvanceTime(0.5)
        local castbar = ufCore.frames.player.Castbar
        castbar:Show()
        assert(castbar:IsVisible(), step[1])
        castbar:Hide()
    end
end)

test('Turning off a cooldown group and a damage meter ends both previews', function()
    local cdm, meters = ns:GetModule('cdm'), ns:GetModule('damage-meters')
    open()
    assertTrue(cdm.previewAll)
    assertTrue(meters.editorShowing)
    for _, key in ipairs(activeKeys()) do
        if key:match('^Cooldown Manager') or key:match('^Damage Meters') then
            editor:ToggleFrame(find(key).frame)
            Mecha.AdvanceTime(0.5)
        end
    end
    close()
    assertFalse(cdm.previewAll)
    assertFalse(meters.editorShowing)
    open()
    editor:DiscardChanges()
    close()
end)

test('Boss cast bars share one position in the history', function()
    detachCastBar('boss', 100, 100)
    open()
    local first = find('Unit Frames/boss/castbar/boss1').frame
    local second = find('Unit Frames/boss/castbar/boss2').frame
    local function offset()
        return ufCore:GetValueForUnit('boss', 'castbarXOffUIParent')
    end
    local start = offset()
    editor:ApplyPosition(first, 'CENTER', UIParent, 'CENTER', 160, 100)
    local afterFirst = offset()
    editor:ApplyPosition(second, 'CENTER', UIParent, 'CENTER', 220, 100)
    assert(editor:HasMoved(first) and editor:HasMoved(second))
    editor:Undo()
    assert(math.abs(offset() - afterFirst) < 1, 'went back to ' .. offset())
    editor:Undo()
    assert(math.abs(offset() - start) < 1, 'went back to ' .. offset())
    close()
end)

test('A slider released on the same value is not a step', function()
    open()
    local frame = find(PLAYER).frame
    editor:NudgeFrame(frame, 5, 0)
    editor:Undo()
    assertTrue(editor:CanRedo())
    editor:SetSizeField(frame, 'sizeWidth', ufCore:GetValueForUnit('player', 'sizeWidth'))
    assertTrue(editor:CanRedo())
    assertFalse(editor:CanUndo())
    local bar = find('Action Bars/layout/bar1/')
    editor:SetSizeField(bar.frame, 'width', editor:GetSizeFields(bar)[1].value)
    assert(ns:GetModule('action-bars'):GetDB().bars.bar1.useGlobalSize ~= false, 'left the global size')
    close()
end)

test('Undo of a shared size keeps the own size of the bar', function()
    local db = ns:GetModule('action-bars'):GetDB()
    db.bars.bar1.width, db.bars.bar1.height, db.bars.bar1.zoom = 61, 62, 7
    open()
    editor:SetSizeField(find('Action Bars/layout/bar1/').frame, 'width', 50)
    editor:DiscardChanges()
    local bar = ns:GetModule('action-bars'):GetDB().bars.bar1
    assert(bar.useGlobalSize ~= false)
    assertEquals('61 62 7', table.concat({ bar.width, bar.height, bar.zoom }, ' '))
    close()
end)

test('Extra Abilities keeps its translated name', function()
    local frame = find('Action Bars/layout/extra/').frame
    editor:UpdateFrameLabel(frame, 'Zusatz')
    ns:GetModule('action-bars'):RefreshBar('extra')
    assertEquals('Zusatz', frame.editor.labelText:GetText())
    editor:UpdateFrameLabel(frame, ns:GetModule('action-bars'):GetBarLabel('extra'))
end)

test('Boss and arena frames that are off stay hidden after a preview and at login', function()
    close()
    for _, unit in ipairs(ns.IsForever() and { 'boss' } or { 'boss', 'arena' }) do
        local frame = ufCore.frames[unit .. '1']
        ufCore:UpdateValueForUnit(unit, 'fadeOutOfRange', true)
        ufCore:UpdateFrameForUnit(unit)
        if unit == 'boss' then
            assertNotNil(ns:GetModule('uf-unit-boss').container:GetScript('OnUpdate'))
        end
        ufCore:UpdateValueForUnit(unit, 'enable', false)
        ufCore:UpdateFrameForUnit(unit)
        assertFalse(UnitWatchRegistered(frame), unit)
        if unit == 'boss' then
            assertNil(ns:GetModule('uf-unit-boss').container:GetScript('OnUpdate'))
        end
        ufCore:ForceShow(unit)
        ufCore:Unforce(unit)
        assertFalse(frame:IsShown(), unit)
        assertFalse(UnitWatchRegistered(frame), unit)
        ufCore:UpdateValueForUnit(unit, 'enable', true)
        ufCore:UpdateFrameForUnit(unit)
        assertTrue(UnitWatchRegistered(frame), unit)
    end
end)

test('A resource display turned off in Edit Mode stops working', function()
    open()
    local displays = ns:GetModule('resource-displays-core')
    local entry
    for _, candidate in ipairs(editor.frames) do
        local page = editor:GetPage(candidate)
        if page and page.module == 'Resource Displays' then
            entry = candidate
        end
    end
    local id, frame = editor:GetPage(entry).item, entry.frame
    local disabled = 0
    local disable = frame.Disable
    frame.Disable = function(...)
        disabled = disabled + 1
        return disable(...)
    end
    displays:GetDBByDisplayID(id).enable = false
    displays:RefreshDisplayByID(id)
    frame.Disable = disable
    assertEquals(1, disabled)
    displays:GetDBByDisplayID(id).enable = true
    displays:RefreshDisplayByID(id)
    close()
end)

test('A frame that is gone is no longer among the overlapping ones', function()
    open()
    local first, second = find(PLAYER), find(TARGET)
    editor.cachedHits = { first, second }
    editor:SetActiveFrame(second.frame)
    editor:DeactivateEntry(first, true)
    editor:CycleOverlap(1)
    assertEquals(second.frame, editor:GetActiveFrame())
    close()
end)

test('An item that does not load is asked for once by the loot roll preview', function()
    local rolls = ns:GetModule('loot-rolls')
    local create, asked = Item.CreateFromItemID, 0
    Item.CreateFromItemID = function()
        return {
            ContinueOnItemLoad = function(_, callback)
                asked = asked + 1
                assert(asked < 5)
                callback(1, false)
            end,
        }
    end
    local roll = { itemID = 999999999 }
    rolls:LoadPreviewItem(roll)
    rolls:LoadPreviewItem(roll)
    Item.CreateFromItemID = create
    assertEquals(1, asked)
end)

test('Ready check and pull timer keep the relative point set in Edit Mode', function()
    local raidTools = ns:GetModule('raid-tools-module')
    local data = ns:GetModule('data')
    raidTools.showStatus = true
    for prefix, refresh in pairs({ readyCheck = 'CreateOrRefreshReadyCheck', pullTimer = 'CreateOrRefreshPullTimer' }) do
        raidTools[refresh](raidTools)
        local frame = raidTools[prefix .. 'Frame']
        open()
        editor:ApplyPosition(frame, 'TOPLEFT', UIParent, 'CENTER', 30, 40)
        local left, top = frame:GetLeft(), frame:GetTop()
        editor:GetEntry(frame).meta.refresh(frame)
        assertNear(left, frame:GetLeft(), prefix)
        close()
        assertEquals('CENTER', data:GetDataByKey(prefix .. 'RelativePoint'))
        assertEquals(1, frame:GetNumPoints())
        assertNear(left, frame:GetLeft(), prefix)
        assertNear(top, frame:GetTop(), prefix)
    end
end)

test('A new info text does not show the text of a deleted one', function()
    local brokers = ns:GetModule('data-brokers')
    local displays = brokers.Displays
    displays:DeleteById(displays:CreateNew()) -- one without a data source
    local function Create()
        local id = displays:CreateNew()
        brokers.Data:UpdateValueForBroker(id, 'brokerName', 'EXUI: Clock')
        displays:UpdateById(id)
        return id
    end
    local id = Create()
    local frame, text = displays.frames[id], displays.frames[id].Text
    text:SetText('OLD')
    displays:DeleteById(id)
    assertNil(displays.frames[id])
    local new = Create()
    assertEquals(frame, displays.frames[new])
    assertEquals(text, displays.frames[new].Text)
    assertNotEquals('OLD', text:GetText())
    displays:DeleteById(new)
end)

test('The grid marks the middle of the screen over the frames', function()
    local editor = ns:GetModule('editor')
    editor.gridShown = true
    editor:RefreshGrid()
    local center = editor.grid.center
    assertTrue(center.vertical:IsVisible() and center.horizontal:IsVisible())
    local line = editor.grid.lines[1]
    assertTrue(center.vertical:GetWidth() > math.min(line:GetWidth(), line:GetHeight()))
    editor.gridShown = false
    editor:RefreshGrid()
    assertFalse(center.vertical:IsVisible())
end)
