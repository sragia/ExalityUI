local _, ns = ...

local actionBars = ns:GetModule('action-bars')
local extra = ns:GetModule('action-bars-extra-abilities')
local defaults = ns:GetModule('action-bars-defaults')

local function near(expected, actual, what)
    assert(math.abs(expected - actual) < 1, string.format('%s: expected %s, got %s', what or '', expected, actual))
end

local function configure(changes)
    if not actionBars.enabled then
        actionBars.Data:SetValue('enable', true)
        actionBars:Enable()
    end
    local db = actionBars:GetDB()
    local bar = db.bars.extra
    bar.useGlobalSize, bar.width, bar.height, bar.showBlizzardArtwork = false, 40, 40, false
    bar.anchorPoint, bar.relativeAnchor, bar.xOffset, bar.yOffset = 'BOTTOM', 'BOTTOM', 0, 240
    for key, value in pairs(changes or {}) do
        bar[key] = value
    end
    actionBars.Data:SetDB(db)
    extra.appliedStyleSig = nil
    extra:Apply(db)
end

local function clear()
    ExtraAbilityContainer:RemoveFrame(ExtraActionBarFrame)
    ExtraAbilityContainer:RemoveFrame(ZoneAbilityFrame)
end

local function show(frame, priority)
    ExtraAbilityContainer:AddFrame(frame, priority)
    extra:ApplyLayout()
end

local function checkInBox(button, x)
    local boxX, boxY = extra.anchorFrame:GetCenter()
    local buttonX, buttonY = button:GetCenter()
    near(boxX + x, buttonX, 'x')
    near(boxY, buttonY, 'y')
end

for _, artwork in ipairs({ false, true }) do
    test('the box of extra abilities is as big as the button, artwork ' .. tostring(artwork), function()
        clear()
        configure({ showBlizzardArtwork = artwork })
        near(40, extra.anchorFrame:GetWidth(), 'width')
        near(40, extra.anchorFrame:GetHeight(), 'height')
        show(ExtraActionBarFrame, 100)
        near(40, extra.anchorFrame:GetWidth(), 'width')
        checkInBox(ExtraActionBarFrame.button, 0)
        near(UIParent:GetWidth() / 2, (ExtraActionBarFrame.button:GetCenter()), 'screen')
        clear()
    end)
end

test('a button that comes up in combat is where the box was', function()
    clear()
    configure()
    extra:ApplyLayout()
    -- Blizzard's own layout only, as in combat
    extra.applyingLayout = true
    ExtraActionBarFrame:SetParent(ExtraAbilityContainer)
    ExtraActionBarFrame.layoutIndex = 1
    ExtraActionBarFrame:Show()
    ExtraAbilityContainer:Layout()
    checkInBox(ExtraActionBarFrame.button, 0)
    extra.applyingLayout = false
    clear()
end)

test('two extra abilities are next to each other in the box', function()
    clear()
    configure()
    show(ExtraActionBarFrame, 100)
    show(ZoneAbilityFrame, 200)
    -- Without buttons it has no size
    ZoneAbilityFrame.SpellButtonContainer:SetSize(52, 52)
    near(84, extra.anchorFrame:GetWidth(), 'width')
    checkInBox(ExtraActionBarFrame.button, -22)
    near(extra.anchorFrame:GetRight() - 40, ZoneAbilityFrame.SpellButtonContainer:GetLeft(), 'zone x')
    near(extra.anchorFrame:GetTop(), ZoneAbilityFrame.SpellButtonContainer:GetTop(), 'zone y')
    clear()
end)

test('the button stays where it was when the position is converted', function()
    for _, artwork in ipairs({ false, true }) do
        for _, point in ipairs({ 'BOTTOM', 'CENTER', 'TOPLEFT', 'RIGHT' }) do
            local db = defaults:BuildFullDefaults()
            db.__exuiDefaultsVersion = 5
            local bar = db.bars.extra
            bar.useGlobalSize, bar.width, bar.height, bar.showBlizzardArtwork = false, 40, 40, artwork
            bar.anchorPoint, bar.relativeAnchor, bar.xOffset, bar.yOffset = point, point, 50, 20

            -- What the old version showed
            local box = CreateFrame('Frame', nil, UIParent)
            box:SetSize(artwork and 256 or 250, 120)
            box:SetPoint(point, UIParent, point, 50, 20)
            local size = artwork and { 256, 128 } or { 48, 48 }
            local oldX, oldY = box:GetLeft() + size[1] / 2, box:GetTop() - size[2] / 2

            defaults:MergeIntoDB(db)
            local new = CreateFrame('Frame', nil, UIParent)
            new:SetSize(40, 40)
            new:SetPoint(point, UIParent, point, bar.xOffset, bar.yOffset)
            local x, y = new:GetCenter()
            near(oldX, x, point .. ' x')
            near(oldY, y, point .. ' y')
        end
    end
end)

test('a bar centered on the screen is centered after the conversion', function()
    local db = defaults:BuildFullDefaults()
    db.__exuiDefaultsVersion = 5
    db.bars.extra.yOffset = 170
    defaults:MergeIntoDB(db)
    assertEquals(0, db.bars.extra.xOffset)
    assertEquals(250, db.bars.extra.yOffset)
    defaults:MergeIntoDB(db)
    assertEquals(250, db.bars.extra.yOffset)
end)

test('a bar that was never moved goes to the new default place', function()
    local db = defaults:BuildFullDefaults()
    local default = db.bars.extra.yOffset
    db.__exuiDefaultsVersion = 5
    db.bars.extra.yOffset = 160
    defaults:MergeIntoDB(db)
    assertEquals(0, db.bars.extra.xOffset)
    assertEquals(default, db.bars.extra.yOffset)
end)

test('zone abilities with several buttons fill the box', function()
    clear()
    configure()
    local container = ZoneAbilityFrame.SpellButtonContainer
    local buttons = { CreateFrame('Button', nil, container), CreateFrame('Button', nil, container) }
    for i, button in ipairs(buttons) do
        button.layoutIndex = i
    end
    extra:StyleZoneAbilityFrame(extra.cachedConfig)
    show(ZoneAbilityFrame, 200)
    container:SetSize(84, 52)
    near(84, extra.anchorFrame:GetWidth(), 'width')
    near(extra.anchorFrame:GetLeft(), container:GetLeft(), 'x')
    for _, size in ipairs({ 60, 40 }) do
        configure({ width = size, height = size })
        container:SetSize(1, 52)
        near(extra.anchorFrame:GetLeft(), buttons[1]:GetLeft(), 'first')
        near(extra.anchorFrame:GetRight(), buttons[2]:GetRight(), 'second')
        near(extra.anchorFrame:GetTop(), buttons[2]:GetTop(), 'top')
    end
    for _, button in ipairs(buttons) do button:Hide() end
    clear()
    configure()
end)

test('the box shrinks when one of two abilities goes away', function()
    clear()
    configure()
    show(ExtraActionBarFrame, 100)
    show(ZoneAbilityFrame, 200)
    near(84, extra.anchorFrame:GetWidth(), 'both')
    ExtraAbilityContainer:RemoveFrame(ExtraActionBarFrame)
    Mecha.AdvanceTime(0.1)
    near(40, extra.anchorFrame:GetWidth(), 'one')
    clear()
end)

test('a bar that is off at login hides the button', function()
    clear()
    configure()
    extra.cachedConfig = nil
    ExtraAbilityContainer:SetParent(UIParent)
    configure({ enable = false })
    ExtraAbilityContainer:AddFrame(ExtraActionBarFrame, 100)
    Mecha.AdvanceTime(0.1)
    assertFalse(ExtraActionBarFrame.button:IsVisible())
    clear()
    configure({ enable = true })
end)

test('a bar on a side of the screen is not taken for a centered one', function()
    local db = defaults:BuildFullDefaults()
    db.__exuiDefaultsVersion = 5
    local bar = db.bars.extra
    bar.anchorPoint, bar.relativeAnchor, bar.xOffset, bar.yOffset = 'BOTTOM', 'BOTTOMLEFT', 0, 100
    defaults:MergeIntoDB(db)
    assertEquals(-103, bar.xOffset)
end)
