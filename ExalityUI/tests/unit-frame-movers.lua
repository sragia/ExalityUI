local _, EXUI = ...

local core = EXUI:GetModule('uf-core')
local editor = EXUI:GetModule('editor')
local data = EXUI:GetModule('data')

local function Position(unit)
    local db = core:GetDBForUnit(unit)
    return ('%s %s %d %d'):format(db.castbarAnchorPointUIParent, db.castbarRelativeAnchorPointUIParent,
        editor:FormatOffset(db.castbarXOffUIParent), editor:FormatOffset(db.castbarYOffUIParent))
end

local function Detach(unit, x, y)
    for key, value in pairs({
        enable = true,
        castbarEnable = true,
        castbarAnchorToFrame = false,
        castbarAnchorPointUIParent = 'CENTER',
        castbarRelativeAnchorPointUIParent = 'CENTER',
        castbarXOffUIParent = x,
        castbarYOffUIParent = y,
    }) do
        core:UpdateValueForUnit(unit, key, value)
    end
    core:UpdateFrameForUnit(unit)
end

local function Move(frame, x, y)
    editor:EnableEditor()
    editor:ApplyPosition(frame.Castbar.container, 'TOP', UIParent, 'TOP', x, y)
    editor:DisableEditor(true)
end

for unit, frameKey in pairs({ target = 'target', boss = 'boss2', arena = 'arena1' }) do
    test('cast bar mover: ' .. unit .. ' saves its own position and leaves the player alone', function()
        if unit == 'arena' and EXUI.IsForever() then
            return
        end
        Detach('player', 11, 22)
        Detach(unit, 0, 0)
        local frame = core.frames[frameKey]
        assertNotNil(frame)
        assertEquals(EXUI.utils.capitalize(unit) .. ': Cast Bar', frame.Castbar.container.editor.labelText:GetText())

        Move(frame, 60, -70)
        assertEquals('TOP TOP 60 -70', Position(unit))
        assertEquals('CENTER CENTER 11 22', Position('player'))
        if frameKey ~= unit then
            assertNil(data:GetDataByKey('UF')[frameKey])
        end
        local point, _, _, x = frame.Castbar.container:GetPoint(1)
        assertEquals('TOP', point)
        assertEquals(60, editor:FormatOffset(x))
    end)
end

test('cast bar mover: moving another frame keeps every cast bar where it was', function()
    Detach('player', 11, 22)
    Detach('target', 33, 44)
    Detach('boss', 55, 66)
    editor:EnableEditor()
    editor:ApplyPosition(core.frames.target, 'CENTER', UIParent, 'CENTER', 5, 5)
    editor:DisableEditor(true)
    assertEquals('CENTER CENTER 11 22', Position('player'))
    assertEquals('CENTER CENTER 33 44', Position('target'))
    assertEquals('CENTER CENTER 55 66', Position('boss'))
end)

test('cast bar mover: the player cast bar still saves', function()
    Detach('player', 11, 22)
    Move(core.frames.player, 70, -80)
    assertEquals('TOP TOP 70 -80', Position('player'))
end)
