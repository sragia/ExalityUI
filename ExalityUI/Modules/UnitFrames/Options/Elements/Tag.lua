---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIUnitFramesCore
local core = EXUI:GetModule('uf-core')

---@class EXUIUnitFramesOptionsTag
local tag = EXUI:GetModule('uf-options-tag')

tag.GetOptions = function(self, unit, prefix)
    return EXUI:GetModule('text-choice-picker'):GetFields({
        name = prefix .. 'Tag',
        kind = prefix,
        unit = unit,
        get = function()
            return core:GetValueForUnit(unit, prefix .. 'Tag')
        end,
        set = function(value)
            core:UpdateValueForUnit(unit, prefix .. 'Tag', value)
            core:UpdateFrameForUnit(unit)
        end,
        refresh = function()
            EXUI:GetModule('uf-options-core'):RefreshCurrentView()
        end,
    })
end
