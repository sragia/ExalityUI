---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUINameplatesOptionsHelpers
local helpers = EXUI:GetModule('np-options-helpers')

---@class EXUINameplatesCustomTexts
local ctCore = EXUI:GetModule('np-custom-texts')

---@class EXUINameplatesCore
local npCore = EXUI:GetModule('np-core')

---@class EXUINameplatesOptionsTexts
local texts = EXUI:GetModule('np-options-texts')

local function textSection(prefix, extra)
    local options = helpers.TextOptions(prefix)
    local content = EXUI:GetModule('text-choice-picker'):GetFields({
        name = prefix .. 'Tag',
        kind = prefix,
        unit = 'nameplate',
        get = function()
            return npCore:GetValue(prefix .. 'Tag')
        end,
        set = function(value)
            helpers.Set(prefix .. 'Tag', value)
        end,
        refresh = function()
            EXUI:GetModule('np-options'):RefreshCurrentView()
        end,
    })
    local fields = EXUI.utils.append({ table.remove(options, 1) }, content)
    EXUI.utils.append(fields, options)
    return EXUI.utils.append(fields, extra)
end

function texts:GetMenu()
    return {
        {
            id = 'name',
            name = 'Name',
            options = function()
                return textSection('name', {
                    helpers.Range('Max Width %', 'nameMaxWidth', 0, 100, 1, 25),
                })
            end,
        },
        {
            id = 'health',
            name = 'Health',
            options = function()
                return textSection('health')
            end,
        },
        {
            id = 'healthperc',
            name = 'Health %',
            options = function()
                return textSection('healthperc')
            end,
        },
        {
            id = 'custom',
            name = 'Custom Texts',
            options = function()
                local options = {}
                local list = ctCore:List()
                local hasAny = false
                for id in pairs(list) do
                    hasAny = true
                    table.insert(options, {
                        type = 'custom-texts-list-item',
                        width = 100,
                        textID = id,
                        getTag = function()
                            return ctCore:GetValue(id, 'tag')
                        end,
                        onEdit = function()
                            EXUI:GetModule('np-custom-texts-editor'):Show(id)
                        end,
                        onDelete = function()
                            EXUI:GetModule('np-custom-texts-editor'):CloseText(id)
                            ctCore:Delete(id)
                            npCore:UpdateAllPlates()
                            EXUI:GetModule('np-options'):RefreshCurrentView()
                        end,
                    })
                end
                if not hasAny then
                    table.insert(options, {
                        type = 'description',
                        label = 'No custom texts added yet.',
                        width = 100,
                    })
                end
                table.insert(options, EXUI:GetModule('text-choice-picker'):GetAddButton('nameplate', function(tag)
                    ctCore:Create(tag)
                    npCore:UpdateAllPlates()
                    EXUI:GetModule('np-options'):RefreshCurrentView()
                end))
                return options
            end,
        },
    }
end
