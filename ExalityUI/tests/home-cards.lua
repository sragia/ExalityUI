local _, ns = ...

test('the cards on Home have colored icons, also after they are used again', function()
    local main = ns:GetModule('options-main')
    local controller = ns:GetModule('options-controller')
    main:Show()
    for _ = 1, 2 do
        controller:SetSelectedModule('Styles')
        controller:SetSelectedModule('Home')
        Mecha.AdvanceTime(0.5)
        local seen, count = {}, 0
        for _, field in ipairs(ns:GetModule('options-fields').fields) do
            local data = field.optionData
            if data and data.type == 'task-card' then
                count = count + 1
                local colors = table.concat(data.iconColors, ' ')
                assertNil(seen[colors])
                seen[colors] = true
                assertTrue(field.icon:IsShown())
                if data.onClick then
                    field:GetScript('OnEnter')(field)
                    field:GetScript('OnLeave')(field)
                end
            end
        end
        assertEquals(7, count)
    end
    main.window:Hide()
end)
