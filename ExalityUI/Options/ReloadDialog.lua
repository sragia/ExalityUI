---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---------

---@class EXUIOptionsReloadDialog
local optionsReloadDialog = EXUI:GetModule('options-reload-dialog')

optionsReloadDialog.dialog = nil

-- Above the frame overlays and the panels of Edit Mode.
local EDIT_MODE_LEVEL = 7000

optionsReloadDialog.CreateDialog = function(self)
    self.dialog = EXFrames:GetFrame('dialog-frame'):Create()
    self.dialog:SetButtons({
        {
            text = L['Reload UI'],
            onClick = function()
                ReloadUI()
            end,
            color = { 25 / 255, 120 / 255, 0, 1 }
        },
        {
            text = L['Will Reload Later'],
            onClick = function()
                self.dialog:HideDialog()
            end,
            color = { 158 / 255, 0, 32 / 255, 1 }
        }
    })
end

---@param message string|nil optional dialog body; defaults to reload prompt
optionsReloadDialog.ShowDialog = function(self, message)
    if not self.dialog then
        self:CreateDialog()
    end
    self.dialog:SetText(message or L['Reload UI to apply changes.'])
    self.dialog:ShowDialog()
    if EXUI:GetModule('editor'):IsEditorEnabled() then
        self.dialog:SetFrameLevel(EDIT_MODE_LEVEL)
    end
end
