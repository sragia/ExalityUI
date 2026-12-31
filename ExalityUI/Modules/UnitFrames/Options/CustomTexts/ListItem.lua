---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUITextChoices
local textChoices = EXUI:GetModule('text-choices')

---@class EXUIUnitFramesOptionsCustomTextsListItem
local listItem = EXUI:GetModule('custom-texts-list-item')

listItem.pool = nil

listItem.Init = function(self)
    self.pool = CreateFramePool('Frame', UIParent)
end

local function ConfigureFrame(f)
    f:SetHeight(35)

    local bg = f:CreateTexture(nil, 'BACKGROUND')
    bg:SetTexture(EXFrames.assets.textures.input.buttonBg)
    bg:SetTextureSliceMargins(10, 10, 10, 10)
    bg:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    bg:SetVertexColor(0.2, 0.2, 0.2, 1)
    bg:SetAllPoints()
    f.bg = bg

    local tagText = f:CreateFontString(nil, 'OVERLAY')
    tagText:SetFont(EXFrames.assets.font.default(), 12, 'OUTLINE')
    tagText:SetPoint('LEFT', 10, 0)
    tagText:SetWidth(0)
    f.tagText = tagText

    local example = f:CreateFontString(nil, 'OVERLAY')
    example:SetFont(EXFrames.assets.font.default(), 12, 'OUTLINE')
    example:SetPoint('LEFT', tagText, 'RIGHT', 10, 0)
    example:SetJustifyH('LEFT')
    example:SetWordWrap(false)
    example:SetAlpha(0.6)
    f.example = example

    f.dialog = EXFrames:GetFrame('dialog-frame'):Create({
        size = { 400, 80 },
        title = 'Delete Custom Text'
    })
    f.dialog:SetText('Are you sure you want to delete this custom text?')
    f:HookScript('OnHide', function(self)
        self.dialog:Hide()
    end)

    local deleteButton = EXFrames:GetFrame('simple-button'):Create(f)
    deleteButton:SetOptionData({
        label = L['Delete'],
        onClick = function(self)
            self:GetParent().dialog:SetButtons({
                {
                    text = 'Yes',
                    onClick = function()
                        self:GetParent().dialog:Hide()
                        self:GetParent().optionData.onDelete()
                    end,
                    color = EXUI.const.colors.red
                },
                {
                    text = 'No',
                    onClick = function()
                        self:GetParent().dialog:Hide()
                    end,
                    color = EXUI.const.colors.gray
                }
            })
            self:GetParent().dialog:ShowDialog()
        end,
        color = { 171 / 255, 0, 20 / 255, 1 },
        hoverColor = EXFrames.Theme.dangerHover,
        hoverBorderColor = EXFrames.Theme.dangerHover,
    })
    deleteButton:SetSize(70, 25)
    deleteButton:SetPoint('RIGHT', -10, 0)
    f.DeleteButton = deleteButton

    local editButton = EXFrames:GetFrame('simple-button'):Create(f)
    editButton:SetOptionData({
        label = L['Edit'],
        onClick = function(self)
            self:GetParent().optionData.onEdit()
        end,
        color = { 219 / 255, 73 / 255, 0, 1 },
    })
    editButton:SetSize(70, 25)
    editButton:SetPoint('RIGHT', deleteButton, 'LEFT', -10, 0)
    f.EditButton = editButton
    example:SetPoint('RIGHT', editButton, 'LEFT', -10, 0)

    f.RefreshTag = function(self)
        local tag = self.optionData.getTag()
        self.tagText:SetText(textChoices:GetLabel(tag))
        if (EXUI:GetModule('options-fields'):IsAdvancedMode()) then
            self.example:SetText(tag)
        else
            self.example:SetText(textChoices:GetExample(tag))
        end
    end

    f.SetOptionData = function(self, option)
        self.optionData = option
        self:RefreshTag()
    end

    f.SetFrameWidth = function(self, width)
        self:SetWidth(width)
    end

    f.configured = true
end

listItem.Create = function(self)
    local f = self.pool:Acquire()
    if (not f.configured) then
        ConfigureFrame(f)
    end
    f.Destroy = function(self)
        listItem.pool:Release(self)
    end
    f:Show()
    return f
end

---Updates the row of a custom text. Rows are reused when the list is rebuilt, so they are looked up by the text's id.
listItem.RefreshText = function(self, id)
    for f in self.pool:EnumerateActive() do
        if (f.optionData and f.optionData.textID == id) then
            f:RefreshTag()
        end
    end
end
