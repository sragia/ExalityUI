local _, EXUI = ...

local core = EXUI:GetModule('resource-displays-core')
local helpers = EXUI:GetModule('resource-displays-helpers')
local statusBar = EXUI:GetModule('resource-displays-elements-status-bar')
local scope = EXUI:GetModule('character-settings')

local function Color(r, g, b) return { r = r, g = g, b = b, a = 1 } end

-- A bar that is green to blue, and red from 50%
local function Bar(changes)
    local frame = core:Create('Rage')
    frame.db = {
        resourceType = 'Rage', enable = true, barTexture = 'ExalityUI Status Bar', barColor = Color(1, 1, 1),
        barGradientMode = 'gradient', barGradientColors = { from = Color(0, 1, 0), to = Color(0, 0, 1) },
        resourceColorCurveEnabled = true, resourceColorCurve = { { percent = 50, color = Color(1, 0, 0) } },
    }
    for key, value in pairs(changes or {}) do
        frame.db[key] = value
    end
    statusBar:Update(frame)
    return frame, frame.StatusBar
end

local function assertColor(expected, r, g, b)
    for i, value in ipairs({ r, g, b }) do
        assertTrue(math.abs(expected[i] - value) < 0.01, string.format('part %d is %s, not %s', i, value, expected[i]))
    end
end

test('Color by Amount shows on a bar with a gradient', function()
    local frame, bar = Bar()
    local overlay = bar.EXUIGradientOverlay
    statusBar:ApplyPowerValue(frame, 20, 100)
    assertColor({ 0, 1, 0 }, bar:GetStatusBarColor())
    assertColor({ 0, 0, 1 }, overlay:GetVertexColor())
    statusBar:ApplyPowerValue(frame, 80, 100)
    assertColor({ 1, 0, 0 }, bar:GetStatusBarColor())
    assertColor({ 0.4, 0, 0 }, overlay:GetVertexColor())
    assertTrue(overlay:IsShown() and overlay.useRamp)

    -- A change in the options paints the bar again without a new amount
    statusBar:Update(frame)
    assertColor({ 0.4, 0, 0 }, overlay:GetVertexColor())

    frame.db.resourceColorCurveEnabled = false
    statusBar:Update(frame)
    assertFalse(overlay.useRamp)
end)

test('Color by Amount shows on a solid bar', function()
    local frame, bar = Bar({ barGradientMode = 'none' })
    statusBar:ApplyPowerValue(frame, 20, 100)
    assertColor({ 1, 1, 1 }, bar:GetStatusBarColor())
    statusBar:ApplyPowerValue(frame, 80, 100)
    assertColor({ 1, 0, 0 }, bar:GetStatusBarColor())
    assertNil(bar.EXUIGradientOverlay)
end)

test('Color by Amount shows in the preview', function()
    local frame, bar = Bar({ resourceColorCurve = { { percent = 0, color = Color(1, 0, 0) } } })
    frame.staticPreview = true
    core:GetPowerTypeControl('Rage').Update(frame)
    assertColor({ 1, 0, 0 }, bar:GetStatusBarColor())
end)

test('Gradient Colors picked with the switch off have no mark of the character', function()
    local data = EXUI:GetModule('data')
    local fields, main = EXUI:GetModule('options-fields'), EXUI:GetModule('options-main')
    data:SetOptionsMode('advanced')
    local displayID = core:CreateNewDisplay('Rage')
    core:UpdateValueForDisplay(displayID, 'barGradientMode', 'gradient')
    main:Show()
    fields:OpenPage('Resource Displays', 'display', displayID)
    Mecha.AdvanceTime(2)
    local function Field()
        for _, field in ipairs(fields.fields) do
            if field.optionData and field.optionData.name == 'barGradientColors' then
                return field
            end
        end
    end
    local function HasMark()
        local mark = Field().exuiOwnMark
        return mark and mark:IsShown() or false
    end
    scope:SetEnabled(true)
    Field().value = { from = Color(0, 1, 0), to = Color(0, 0, 1) }
    Field():Commit()
    assertTrue(HasMark())
    scope:SetEnabled(false)
    Field().value.to = Color(1, 0, 1)
    Field():Commit()
    assertFalse(HasMark())
    assertFalse(scope:HasChanges())
    core:DeleteDisplay(displayID)
    scope:Discard(data:GetCurrentProfile())
end)
