local _, EXUI = ...

local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')
local data = EXUI:GetModule('data')

local function Open(name)
    main:Show()
    controller:SetSelectedModule(name)
    Mecha.AdvanceTime(0.5)
end

local function ListButton(id)
    for _, button in ipairs(fields.splitView.items) do
        if button:IsShown() and button.ID == id then
            return button
        end
    end
end

test('raid tools list marks turned off tools and follows the toggle', function()
    data:SetDataByKey('brezzEnabled', false)
    Open('Raid Tools')
    assertTrue(ListButton('brezz').statusIcon:IsShown())
    fields:SetItemID('brezz')
    Mecha.AdvanceTime(0.2)
    EXUI:GetModule('raid-tools-module'):GetOptions(nil, 'brezz')[1].onChange(true)
    Mecha.AdvanceTime(0.2)
    assertFalse(ListButton('brezz').statusIcon:IsShown())
    assertTrue(ListButton('pullTimer').statusIcon:IsShown())
end)

test('every raid tool and custom window has its own page', function()
    for _, name in ipairs({ 'Raid Tools', 'Custom Windows' }) do
        local module = controller:GetAllModules()[name].module
        for _, item in ipairs(module:GetSplitViewItems()) do
            local toggles = 0
            for _, option in ipairs(module:GetOptions(nil, item.ID)) do
                if option.type == 'toggle' and option.label == 'Enable' then
                    toggles = toggles + 1
                end
            end
            assertEquals(1, toggles)
        end
    end
end)

test('nameplate tabs with one page have no list', function()
    Open('Nameplates')
    local module = controller:GetSelectedModule().module
    if controller:IsModuleOff(module) then
        module:GetModuleToggle().onChange(true)
    end
    for _, tab in ipairs({ 'health', 'behavior', 'friendly', 'castbar', 'behavior' }) do
        fields.tabs:onTabClick(tab)
        Mecha.AdvanceTime(0.2)
        assertEquals(tab ~= 'behavior', fields.splitView ~= nil)
        assertEquals(tab == 'behavior' and fields.tabs.container or fields.splitView.container, fields.container)
        assertTrue(#fields.fields > 0)
    end
    assertTrue(fields.tabs.scrollFrame:IsShown())
end)

test('objective tracker font sizes share one group in simple mode', function()
    local style = EXUI:GetModule('objective-tracker-style-options')
    local function CountLabel(mode, label)
        data:SetOptionsMode(mode)
        local count = 0
        for _, option in ipairs(style:GetOptions()) do
            if option.label == label then
                count = count + 1
            end
        end
        return count
    end
    assertEquals(1, CountLabel('simple', 'Font Size'))
    assertEquals(0, CountLabel('simple', 'Font Flag'))
    assertEquals(4, CountLabel('advanced', 'Font Size'))
    assertEquals(4, CountLabel('advanced', 'Font'))
    assertEquals(4, CountLabel('advanced', 'Font Flag'))
end)

test('slider handle keeps its width after hovering', function()
    local range = fields:CreateRange()
    local width = range.sparkTex:GetWidth()
    range.sparkThickness = 1
    range:ApplySparkLayout(10)
    assertEquals(width, range.sparkTex:GetWidth())
    range:Destroy()
end)

test('slider fill and handle meet the border without covering it', function()
    local range = fields:CreateRange()
    range:SetParent(UIParent)
    range:SetPoint('CENTER')
    range:SetSize(200, 32)
    range:ApplySparkLayout(100)
    local border = range.bar.PPBorder
    for _, texture in ipairs({ range.exuiFill, range.sparkTex }) do
        assertTrue(math.abs(texture:GetTop() - border.Top:GetBottom()) < 0.01)
        assertTrue(math.abs(texture:GetBottom() - border.Bottom:GetTop()) < 0.01)
    end
    assertTrue(math.abs(range.exuiFill:GetLeft() - border.Left:GetRight()) < 0.01)
    range:Destroy()
end)
