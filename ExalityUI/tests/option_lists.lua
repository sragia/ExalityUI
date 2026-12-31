local _, EXUI = ...

local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')

local function Headings(items)
    local out = {}
    for _, item in ipairs(items) do
        if item.type == 'category' then
            table.insert(out, item.label)
        end
    end
    return table.concat(out, ', ')
end

test('damage meter windows sit under their own heading', function()
    local meters = EXUI:GetModule('damage-meters')
    local items = meters:GetSplitViewItems()
    assertEquals(meters.GENERAL_ITEM_ID, items[1].ID)
    assertEquals('category', items[2].type)
    assertNotNil(items[3].ID)
end)

test('action bar list is grouped', function()
    assertEquals('Action Bars, Special Bars, Menu & Bags', Headings(EXUI:GetModule('action-bars'):GetSplitViewItems()))
end)

test('unit frame lists keep every element', function()
    local core = EXUI:GetModule('uf-options-core')
    EXUI:GetModule('options-main'):Show()
    controller:SetSelectedModule('Unit Frames')
    for _, tab in ipairs(core.options) do
        fields.currTabID = tab.id
        local items = core:GetSplitViewItems()
        local seen = {}
        for _, item in ipairs(items) do
            if item.ID then
                assertNil(seen[item.ID])
                seen[item.ID] = true
            end
        end
        for _, element in ipairs(tab.menu) do
            assertTrue(seen[element.id])
        end
        assertEquals(tab.menu[1].id, items[1].ID)
        assertEquals(tab.id == 'general' and '' or 'Bars, Texts, Auras & Icons', Headings(items))
    end
end)
