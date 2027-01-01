local _, EXUI = ...

local data = EXUI:GetModule('data')
local scope = EXUI:GetModule('character-settings')
local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local history = EXUI:GetModule('options-history')
local main = EXUI:GetModule('options-main')
local editor = EXUI:GetModule('editor')
local ufCore = EXUI:GetModule('uf-core')
local profiles = EXUI:GetModule('profiles')

local function Name() return data:GetCurrentProfile() end
local function Shared() return scope:GetShared(Name()) end
local function Saved() return (ExalityUICharData.profileChanges or {})[Name()] end

local function Reload()
    scope:Close()
    scope:Load()
    scope:FinishLoad()
end

-- Each test starts with a small profile of its own, unless it uses the real modules
local function Fresh(name, content)
    scope:Close()
    data:CreateProfileFromData(name, content)
    data:SetCurrentProfile(name)
end

local function OnOtherCharacter(fn)
    scope:Close()
    local own = ExalityUICharData.profileChanges
    ExalityUICharData.profileChanges = {}
    fn(data.data.profiles[Name()])
    ExalityUICharData.profileChanges = own
    scope:Load()
    scope:FinishLoad()
end

local original = Name()
local function Back()
    history:Clear()
    data:SetCurrentProfile(original)
    scope:Discard(original)
end

test('changes go to the character only while the switch is on', function()
    Fresh('Switch', { bar = { width = 100, height = 20, color = { r = 1, g = 1, b = 1 } }, list = { 1, 2 } })
    data:GetData().bar.height = 21
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    data:GetData().bar.color.r = 0.5
    table.insert(data:GetData().list, 3)
    scope:SetEnabled(false)
    data:GetData().bar.height = 30
    assertEquals(100, Shared().bar.width)
    assertEquals(30, Shared().bar.height)
    assertEquals(1, Shared().bar.color.r)
    assertEquals(2, #Shared().list)

    Reload()
    assertEquals(150, data:GetData().bar.width)
    assertEquals(0.5, data:GetData().bar.color.r)
    assertEquals(3, #data:GetData().list)
    assertEquals(30, data:GetData().bar.height)
    assertFalse(scope:IsEnabled())

    OnOtherCharacter(function(profile)
        assertEquals(100, profile.bar.width)
        assertEquals(30, profile.bar.height)
        profile.bar.height = 40
        profile.bar.width = 110
    end)
    assertEquals(150, data:GetData().bar.width)
    assertEquals(40, data:GetData().bar.height)
    Back()
end)

test('a change for everyone replaces the value of the character', function()
    Fresh('Replace', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    scope:SetEnabled(false)
    data:GetData().bar.width = 170
    assertEquals(170, Shared().bar.width)
    assertFalse(scope:HasChanges())
    Reload()
    assertNil(Saved())
    assertEquals(170, data:GetData().bar.width)
    Back()
end)

local function Gradient(r, g)
    return { from = { r = r, g = 0, b = 0, a = 1 }, to = { r = 0, g = g, b = 0, a = 1 } }
end

test('a gradient is changed for everyone as a whole', function()
    Fresh('Gradient', { bar = { width = 1 }, other = { gradient = Gradient(1, 1) } })
    scope:SetEnabled(true)
    data:GetData().bar.gradient = Gradient(1, 0)
    data:GetData().other.gradient = Gradient(0.5, 0.5)
    scope:SetEnabled(false)
    data:GetData().bar.gradient = Gradient(1, 1)
    data:GetData().other.gradient = Gradient(0.5, 0.7)
    assertEquals(1, Shared().bar.gradient.to.g)
    assertEquals(0.5, Shared().other.gradient.from.r)
    assertFalse(scope:HasChanges())
    Back()
end)

test('changes saved with only a part of a gradient still load', function()
    Fresh('GradientPart', { bar = { gradient = Gradient(1, 1) } })
    scope:SetEnabled(true)
    data:GetData().bar.gradient = Gradient(1, 0.5)
    scope:Close()
    Saved().changes = { c = { bar = { c = { gradient = { v = { to = { r = 0, g = 0.3, b = 0, a = 1 } } } } } } }
    Reload()
    assertEquals(0.3, data:GetData().bar.gradient.to.g)
    assertEquals(1, Shared().bar.gradient.to.g)
    Back()
end)

test('removed and added things stay with the character', function()
    Fresh('Nodes', { nodes = { a = { x = 1 }, b = { x = 2 } } })
    scope:SetEnabled(true)
    data:GetData().nodes.a = nil
    data:GetData().nodes.c = { x = 3 }
    scope:SetEnabled(false)
    -- The new one only exists here, so what is changed in it stays here
    data:GetData().nodes.c.x = 4
    assertEquals(1, Shared().nodes.a.x)
    assertNil(Shared().nodes.c)
    Reload()
    assertNil(data:GetData().nodes.a)
    assertEquals(4, data:GetData().nodes.c.x)
    OnOtherCharacter(function(profile)
        profile.nodes.b = nil
    end)
    assertNil(data:GetData().nodes.b)
    Back()
end)

test('a position is kept as a whole', function()
    Fresh('Position', { f = { positionXOff = 0, positionYOff = 0, positionAnchorPoint = 'CENTER', width = 5 } })
    scope:SetEnabled(true)
    data:GetData().f.positionXOff = 50
    OnOtherCharacter(function(profile)
        profile.f.positionAnchorPoint = 'TOPLEFT'
        profile.f.width = 6
    end)
    assertEquals('CENTER', data:GetData().f.positionAnchorPoint)
    assertEquals(6, data:GetData().f.width)
    Back()
end)

test('what modules fill in at login does not carry values of the character over', function()
    Fresh('Login', { a = { x = 1 } })
    scope:SetEnabled(true)
    data:GetData().a.x = 2
    data:GetData().own = { y = 1 }
    scope:Close()
    scope:Load()
    data:GetData().a.filled = true
    data:GetData().a.x = 3
    data:GetData().own.filled = true
    scope:FinishLoad()
    assertEquals(1, Shared().a.x)
    assertTrue(Shared().a.filled)
    assertNil(Shared().own)
    Back()
end)

test('settings of an older version are converted without the values of the character', function()
    Fresh('Old', CopyTable(data:GetData()))
    local width = data:GetDataByKey('UF').player.sizeWidth
    scope:SetEnabled(true)
    data:GetDataByKey('UF').player.sizeWidth = width + 50
    scope:Close()
    Saved().version = '0.0.1'
    scope:Load()
    local player = data:GetDataByKey('UF').player
    player.movedWidth = player.sizeWidth
    scope:FinishLoad()
    assertEquals(width, Shared().UF.player.sizeWidth)
    assertNil(Shared().UF.player.movedWidth)
    assertEquals(width + 50, data:GetDataByKey('UF').player.sizeWidth)
    Back()
end)

test('copies and exports have the shared values', function()
    Fresh('Copies', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    data:CreateProfile('Copied', true)
    assertEquals(100, data:GetProfileData('Copied').bar.width)
    assertEquals(100, data:GetProfileData('Copies').bar.width)
    assertEquals(150, data:GetData().bar.width)
    Back()
end)

test('renamed and deleted profiles take the changes along', function()
    Fresh('Before', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    data:RenameProfile('Before', 'After')
    Reload()
    assertEquals('After', Name())
    assertEquals(150, data:GetData().bar.width)

    -- Renamed while another character was logged in
    scope:Close()
    data.data.profiles.Later, data.data.profiles.After = data.data.profiles.After, nil
    data.currentProfile = 'Later'
    scope:Load()
    scope:FinishLoad()
    assertEquals(150, data:GetData().bar.width)

    data:SetCurrentProfile(original)
    data:DeleteProfile('Later')
    assertNil(ExalityUICharData.profileChanges.Later)
    Back()
end)

test('changes do not move to another profile with the same name', function()
    Fresh('Same', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    OnOtherCharacter(function()
        data:RenameProfile('Same', 'Renamed')
        data.currentProfile = original
        data:CreateProfileFromData('Same', { bar = { width = 50 } })
        data.currentProfile = 'Same'
    end)
    assertEquals(50, data:GetData().bar.width)
    data:SetCurrentProfile('Renamed')
    Reload()
    assertEquals(150, data:GetData().bar.width)
    Back()
end)

test('things inside something only this character has stay with it', function()
    Fresh('Parents', { nodes = { g = { kind = 'group' }, a = { parentID = 'g', x = 1 } } })
    scope:SetEnabled(true)
    data:GetData().nodes.own = { kind = 'group' }
    scope:SetEnabled(false)
    data:GetData().nodes.item = { parentID = 'own' }
    data:GetData().nodes.a.parentID = 'own'
    data:GetData().nodes.a.x = 2
    data:GetData().nodes.g2 = { kind = 'group' }
    data:GetData().nodes.item2 = { parentID = 'g2' }
    assertNil(Shared().nodes.item)
    assertEquals('g', Shared().nodes.a.parentID)
    assertEquals(2, Shared().nodes.a.x)
    assertEquals('g2', Shared().nodes.item2.parentID)
    Reload()
    assertEquals('own', data:GetData().nodes.item.parentID)
    assertEquals('own', data:GetData().nodes.a.parentID)

    scope:SetEnabled(true)
    data:GetData().nodes.g2, data:GetData().nodes.item2 = nil, nil
    OnOtherCharacter(function(profile)
        profile.nodes.item3 = { parentID = 'g2' }
    end)
    assertNil(data:GetData().nodes.item3)
    assertNotNil(Shared().nodes.item3)
    Back()
end)

test('deleting a group for everyone takes what this character had removed from it along', function()
    Fresh('Delete', { nodes = { g = { kind = 'group' }, a = { parentID = 'g', x = 1 }, b = { parentID = 'g' } } })
    scope:SetEnabled(true)
    data:GetData().nodes.a = nil
    scope:SetEnabled(false)
    local kept = data:GetData().nodes.g
    local tracked = scope:Track(function()
        data:GetData().nodes.g, data:GetData().nodes.b = nil, nil
    end)
    assertNil(next(Shared().nodes))
    scope:Replay(tracked, true, function()
        data:GetData().nodes.g, data:GetData().nodes.b = kept, { parentID = 'g' }
    end)
    assertEquals(1, Shared().nodes.a.x)
    assertNil(data:GetData().nodes.a)
    scope:Replay(tracked, false, function()
        data:GetData().nodes.g, data:GetData().nodes.b = nil, nil
    end)
    assertNil(next(Shared().nodes))
    Back()
end)

test('moving something into a group of this character keeps its place for the others', function()
    Fresh('Move', { nodes = { a = { scope = { mode = 'class' }, order = 1, x = 1 } } })
    scope:SetEnabled(true)
    data:GetData().nodes.own = { kind = 'group' }
    scope:SetEnabled(false)
    local a = data:GetData().nodes.a
    a.parentID, a.scope, a.order, a.x = 'own', nil, 5, 2
    assertEquals('class', Shared().nodes.a.scope.mode)
    assertEquals(1, Shared().nodes.a.order)
    assertEquals(2, Shared().nodes.a.x)
    Back()
end)

test('things without a place go back to the one in the profile', function()
    Fresh('Places', { nodes = { g = { kind = 'group' }, top = { order = 1 }, A = { kind = 'group' }, B = { kind = 'group' } } })
    scope:SetEnabled(true)
    data:GetData().nodes.top.parentID = 'g'
    data:GetData().nodes.A.parentID = 'B'
    OnOtherCharacter(function(profile)
        profile.nodes.g = nil
        profile.nodes.B.parentID = 'A'
    end)
    assertNotNil(data:GetData().nodes.top)
    assertNil(data:GetData().nodes.top.parentID)
    assertNil(data:GetData().nodes.A.parentID)
    assertEquals('A', data:GetData().nodes.B.parentID)
    Back()
end)

test('a loop that only appears while sorting out another one is solved too', function()
    Fresh('Loops', { nodes = { X = {}, A = { parentID = 'X' }, B = {} } })
    scope:SetEnabled(true)
    local nodes = data:GetData().nodes
    nodes.A.parentID, nodes.X.parentID = 'B', 'B'
    OnOtherCharacter(function(profile)
        profile.nodes.B.parentID = 'A'
    end)
    nodes = data:GetData().nodes
    assertEquals('A', nodes.B.parentID)
    assertEquals('X', nodes.A.parentID)
    assertNil(nodes.X.parentID)
    Back()
end)

test('something moved to this character does not stay behind in a deleted group', function()
    Fresh('Behind', { nodes = { g = { kind = 'group' }, a = { parentID = 'g', x = 1 } } })
    scope:SetEnabled(true)
    data:GetData().nodes.own = { kind = 'group' }
    scope:SetEnabled(false)
    data:GetData().nodes.a.parentID = 'own'
    data:GetData().nodes.g = nil
    assertNil(next(Shared().nodes))
    Reload()
    assertEquals('own', data:GetData().nodes.a.parentID)
    Back()
end)

test('profiles written without IDs keep the changes', function()
    Fresh('NoID', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    scope:Close()
    data.data.profiles.NoID.profileID = nil
    Reload()
    assertEquals(150, data:GetData().bar.width)
    Back()
end)

test('undo of a position keeps what was moved later', function()
    Fresh('Later', { f = { XOff = 0, YOff = 0 } })
    scope:SetEnabled(true)
    scope:SetEnabled(false)
    local f = data:GetData().f
    local tracked = scope:Track(function() f.XOff = 50 end)
    f.YOff = 30
    scope:Replay(tracked, true, function() f.XOff = 0 end)
    assertEquals(0, Shared().f.XOff)
    assertEquals(30, Shared().f.YOff)
    assertFalse(scope:HasChanges())

    -- The whole position of the character went to the profile, so the whole one comes back
    f.XOff, f.YOff = 0, 0
    scope:SetEnabled(true)
    f.XOff, f.YOff = 5, 6
    scope:SetEnabled(false)
    tracked = scope:Track(function() f.XOff = 9 end)
    assertEquals(6, Shared().f.YOff)
    scope:Replay(tracked, true, function() f.XOff = 5 end)
    assertEquals(0, Shared().f.XOff)
    assertEquals(0, Shared().f.YOff)
    Back()
end)

test('an import also fills in values the character already has', function()
    Fresh('Import', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    scope:SetEnabled(false)
    data:MergeProfileData({ bar = { width = 150 } })
    assertEquals(150, Shared().bar.width)
    assertFalse(scope:HasChanges())
    Back()
end)

test('a login that broke off keeps the saved changes', function()
    Fresh('Broken', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    scope:Close()
    scope:Load()
    data:GetData().bar.filled = true
    scope:Close()
    assertEquals(150, Saved().changes.c.bar.v.width)
    assertNil(Saved().changes.c.bar.v.filled)
    scope:Load()
    EXUI.handler:GetScript('OnEvent')(EXUI.handler, 'PLAYER_LOGIN')
    data:GetData().bar.height = 5
    assertEquals(5, Shared().bar.height)
    Back()
end)

test('the setup keeps values of the character out of the profile', function()
    Fresh('Setup', CopyTable(data:GetData()))
    data:SetDataByKey('uiScale', 0.5)
    scope:SetEnabled(true)
    data:SetDataByKey('uiScale', 0.8)
    EXUI:GetModule('onboarding'):StartFresh('Setup')
    assertEquals(0.5, data:GetData().uiScale)
    Back()
end)

test('a logout stores the shared profile and the changes apart', function()
    Fresh('Logout', { bar = { width = 100 } })
    scope:SetEnabled(true)
    data:GetData().bar.width = 150
    EXUI.handler:GetScript('OnEvent')(EXUI.handler, 'PLAYER_LOGOUT')
    assertEquals(100, ExalityUIData.profiles.Logout.bar.width)
    assertEquals(150, Saved().changes.c.bar.v.width)
    Back()
end)

local function Open(name, tabID, itemID)
    data:SetOptionsMode('advanced')
    main:Show()
    fields:OpenPage(name, tabID, itemID)
    Mecha.AdvanceTime(2)
    history:Clear()
end

local function Field(name)
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.name == name then
            return field
        end
    end
end

local function Width() return ufCore:GetValueForUnit('player', 'sizeWidth') end
local function SharedWidth() return Shared().UF.player.sizeWidth end
local function OwnMark()
    local mark = Field('sizeWidth').exuiOwnMark
    return mark and mark:IsShown() and mark or nil
end

test('marks over a control stand on the line of the letters', function()
    Open('Unit Frames', 'player', 'sizeposition')
    main.characterToggle:SetValue('value', true)
    Field('sizeWidth'):SetValue('value', Width() + 40)
    local field = Field('sizeWidth')
    local _, labelY = field.label:GetCenter()
    local _, resetY = field.exuiMark:GetCenter()
    local _, ownY = field.exuiOwnMark:GetCenter()
    local resetBottom, ownBottom = resetY - 11 * 20 / 48, ownY - 11 * 24 / 48
    assertTrue(math.abs(resetBottom - ownBottom) < 0.01)
    assertTrue(math.abs(labelY - resetBottom - 3.4) < 0.01)
    OwnMark():GetScript('OnClick')(OwnMark(), 'LeftButton')
    main.characterToggle:SetValue('value', false)
end)

test('the mark of the character shows up and puts the profile value back', function()
    Open('Unit Frames', 'player', 'sizeposition')
    local before = Width()
    assertNil(OwnMark())
    main.characterToggle:SetValue('value', true)
    assertTrue(scope:IsEnabled())
    Field('sizeWidth'):SetValue('value', before + 40)
    assertTrue(OwnMark() ~= nil)
    assertEquals(before, SharedWidth())
    main.characterToggle:SetValue('value', false)
    fields:RefreshOptions()
    assertTrue(OwnMark() ~= nil)

    OwnMark():GetScript('OnClick')(OwnMark(), 'LeftButton')
    assertEquals(before, Width())
    assertNil(OwnMark())
    assertFalse(scope:HasChanges())
    history:Undo()
    assertEquals(before + 40, Width())
    assertEquals(before, SharedWidth())
    assertTrue(OwnMark() ~= nil)
    Back()
end)

test('the mark is still there after another nameplate tab was open', function()
    local function Marks()
        local count = 0
        for _, field in ipairs(fields.fields) do
            if field.exuiOwnMark and field.exuiOwnMark:IsShown() then
                count = count + 1
            end
        end
        return count
    end
    EXUI:GetModule('np-core'):SetValue('enable', true)
    Open('Nameplates', 'general')
    scope:SetEnabled(true)
    Field('sizeWidth'):SetValue('value', 171)
    Mecha.AdvanceTime(1)
    assertEquals(1, Marks())
    -- The pages of the second round are built from what the first one left behind
    for _ = 1, 2 do
        for tabID, marks in pairs({ castbar = 0, general = 1 }) do
            fields:OpenPage('Nameplates', tabID)
            Mecha.AdvanceTime(1)
            assertEquals(marks, Marks())
        end
    end
    Back()
end)

test('undo puts the profile and the character back, whatever the switch says', function()
    Open('Unit Frames', 'player', 'sizeposition')
    local before = Width()
    scope:SetEnabled(true)
    Field('sizeWidth'):SetValue('value', before + 40)
    Mecha.AdvanceTime(2)
    scope:SetEnabled(false)
    Field('sizeWidth'):SetValue('value', before + 60)
    assertEquals(before + 60, SharedWidth())
    assertNil(OwnMark())

    scope:SetEnabled(true)
    history:Undo()
    assertEquals(before + 40, Width())
    assertEquals(before, SharedWidth())
    history:Redo()
    assertEquals(before + 60, SharedWidth())
    assertFalse(scope:HasChanges())
    scope:SetEnabled(false)
    history:Undo()
    history:Undo()
    assertEquals(before, Width())
    assertEquals(before, SharedWidth())
    assertFalse(scope:HasChanges())
    Back()
end)

test('undo leaves the profile alone when it skips a setting', function()
    Open('Unit Frames', 'player', 'sizeposition')
    local before = Width()
    scope:SetEnabled(true)
    scope:SetEnabled(false)
    Field('sizeWidth'):SetValue('value', before + 40)
    ufCore:UpdateValueForUnit('player', 'sizeWidth', before + 77)
    history:Undo()
    assertEquals(before + 77, Width())
    assertEquals(before + 77, SharedWidth())
    ufCore:UpdateValueForUnit('player', 'sizeWidth', before)
    Back()
end)

test('Edit Mode steps from before the switch was used can be undone and redone', function()
    main:Show()
    main.window:HideWindowImmediate()
    assertTrue(editor:EnableEditor())
    Mecha.AdvanceTime(0.5)
    local entry
    for _, candidate in ipairs(editor.frames) do
        local page = editor:GetPage(candidate)
        if page and page.module == 'Unit Frames' and page.tab == 'player' and candidate.editorActive
            and #editor:GetSizeFields(candidate) > 0 then
            entry = entry or candidate
        end
    end
    local before = Width()
    editor:SetSizeField(entry.frame, 'sizeWidth', before + 30)
    scope:SetEnabled(true)
    scope:SetEnabled(false)
    for _ = 1, 2 do
        editor:Undo()
        assertEquals(before, Width())
        assertEquals(before, SharedWidth())
        editor:Redo()
        assertEquals(before + 30, Width())
        assertEquals(before + 30, SharedWidth())
    end
    editor:Undo()
    editor:DisableEditor(true)
    Back()
end)

test('a group of Buffs & Debuffs that only this character has can be selected', function()
    local displays = EXUI:GetModule('aura-displays')
    local id = displays:CreateNewDisplay()
    Open('Aura Displays', 'visual', id)
    scope:SetEnabled(true)
    local display = displays:GetDisplay(id)
    local first = display.groupOrder[1]
    display.groups.own = CopyTable(display.groups[first])
    table.insert(display.groupOrder, 'own')
    displays.currGroupID = 'own'
    fields:RefreshOptions()
    assertEquals('own', displays.currGroupID)
    for _, field in ipairs(fields.fields) do
        assertFalse(field.exuiOwnMark ~= nil and field.exuiOwnMark:IsShown())
    end
    Back()
end)

test('moving a frame in Edit Mode for this character leaves the profile alone', function()
    main:Show()
    main.window:HideWindowImmediate()
    assertTrue(editor:EnableEditor())
    Mecha.AdvanceTime(0.5)
    assertFalse(scope:HasChanges())
    local entry
    for _, candidate in ipairs(editor.frames) do
        local page = editor:GetPage(candidate)
        if page and page.module == 'Unit Frames' and page.tab == 'player' and candidate.editorActive then
            entry = entry or candidate
        end
    end
    local before = CopyTable(Shared().UF.player)
    editor.optionBar.character:SetValue('value', true)
    assertTrue(scope:IsEnabled())
    assertTrue(main.characterToggle.value)
    editor:ApplyPosition(entry.frame, 'CENTER', UIParent, 'CENTER', -123, -45)
    editor.optionBar.character:SetValue('value', false)
    editor:DisableEditor(true)
    Mecha.AdvanceTime(0.5)
    assertEquals(before.positionXOff, Shared().UF.player.positionXOff)
    assertEquals(before.positionAnchorPoint, Shared().UF.player.positionAnchorPoint)
    assertTrue(scope:HasChanges())
    Back()
end)

test('the profiles window offers to remove the changes', function()
    profiles:Show()
    assertFalse(profiles.removeChangesButton:IsShown())
    scope:SetEnabled(true)
    data:GetDataByKey('UF').player.sizeWidth = Width() + 7
    profiles:Refresh()
    assertTrue(profiles.removeChangesButton:IsShown())
    profiles.window:HideWindowImmediate()
    Back()
end)

test('no options page changes settings or breaks with changes of the character', function()
    main:Show()
    scope:SetEnabled(true)
    data:GetDataByKey('UF').player.sizeWidth = Width() + 7
    scope:SetEnabled(false)
    local marked = {}
    for name, entry in pairs(controller:GetAllModules()) do
        local module = entry.module
        controller:SetSelectedModule(name)
        for _, tab in ipairs(module.useTabs and module.GetTabs and module:GetTabs() or { {} }) do
            fields:OpenPage(name, tab.ID)
            Mecha.AdvanceTime(0.1)
            for _, field in ipairs(fields.fields) do
                if field.exuiOwnMark and field.exuiOwnMark:IsShown() then
                    table.insert(marked, name .. ':' .. tostring(field.optionData and field.optionData.name))
                end
            end
        end
    end
    for _, mark in ipairs(marked) do
        assertEquals('Unit Frames:sizeWidth', mark)
    end
    Back()
end)
