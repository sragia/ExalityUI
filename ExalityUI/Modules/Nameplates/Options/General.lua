---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUINameplatesOptionsHelpers
local helpers = EXUI:GetModule('np-options-helpers')

---@class EXUIOptionsReloadDialog
local optionsReloadDialog = EXUI:GetModule('options-reload-dialog')

---@class EXUINameplatesOptionsGeneral
local general = EXUI:GetModule('np-options-general')

function general:GetModuleToggle()
    return {
        isModuleToggle = true,
        type = 'toggle',
        label = 'Enable',
        name = 'enable',
        width = 100,
        currentValue = function()
            return helpers.Get('enable')
        end,
        onChange = function(value)
            EXUI:GetModule('np-core'):SetValue('enable', value)
            EXUI:GetModule('options-fields'):RefreshOptions()
            optionsReloadDialog:ShowDialog()
        end,
        tooltip = {
            text = 'Requires a UI reload. While disabled, nameplates do nothing at runtime.',
        },
    }
end

function general:GetMenu()
    return {
        {
            id = 'general',
            name = 'General',
            options = function()
                return {
                    self:GetModuleToggle(),
                    { type = 'title', label = 'Size', width = 100, size = 18 },
                    helpers.Range('Width', 'sizeWidth', 40, 400, 1, 50),
                    helpers.Range('Height', 'sizeHeight', 4, 80, 1, 50),
                }
            end,
        },
        {
            id = 'appearance',
            name = 'Appearance',
            options = function()
                return {
                    { type = 'title', label = 'Style', width = 100, size = 18 },
                    helpers.Dropdown('Frame Style', 'frameStyle', function()
                        return EXUI:GetModule('styles'):GetDropdownOptions()
                    end, 50),
                    {
                        type = 'button',
                        label = 'Manage Styles',
                        name = 'manageStyles',
                        width = 25,
                        onClick = function()
                            EXUI:GetModule('styles-options'):Open()
                        end,
                    },
                    helpers.TextureDropdown('Status Bar Texture', 'statusBarTexture', 50),
                    { type = 'title', label = 'Border', width = 100, size = 18 },
                    helpers.Color('Color', 'borderColor', 25),
                    helpers.Range('Thickness', 'borderThickness', 0, 4, 1, 25),
                }
            end,
        },
    }
end
