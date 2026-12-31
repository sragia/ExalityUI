---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIUnitFramesCore
local core = EXUI:GetModule('uf-core')

---@class EXUIUnitFramesCustomTexts
local ctCore = EXUI:GetModule('uf-custom-texts')

---@class EXUIUnitFramesOptionsCore
local optionsCore = EXUI:GetModule('uf-options-core')

---@class EXUIUnitFramesCore
local UFCore = EXUI:GetModule('uf-core')

---@class EXUIUnitFramesOptionsCustomTexts
local customTexts = EXUI:GetModule('uf-options-custom-texts')

customTexts.GetOptions = function(self, unit)
    local options = {
        {
            type = 'title',
            label = 'Custom Texts',
            width = 100
        },
    }

    local list = ctCore:List(unit)
    for id, db in pairs(list) do
        if (db) then
            table.insert(options, {
                type = 'custom-texts-list-item',
                textID = id,
                getTag = function()
                    return ctCore:GetValue(unit, id, 'tag')
                end,
                onEdit = function()
                    EXUI:GetModule('custom-texts-editor'):Show(unit, id)
                end,
                onDelete = function()
                    EXUI:GetModule('custom-texts-editor'):CloseText(id)
                    ctCore:Delete(unit, id)
                    optionsCore:RefreshCurrentView()
                    UFCore:UpdateFrameForUnit(unit)
                end,
                width = 100
            })
        end
    end

    if (#options == 1) then
        table.insert(options, {
            type = 'description',
            label = 'No custom texts added yet.',
            width = 100
        })
    end

    table.insert(options, EXUI:GetModule('text-choice-picker'):GetAddButton(unit, function(tag)
        ctCore:Create(unit, tag)
        optionsCore:RefreshCurrentView()
        UFCore:UpdateFrameForUnit(unit)
    end))

    return options
end
