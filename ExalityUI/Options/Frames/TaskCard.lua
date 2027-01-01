---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIIcons
local icons = EXUI:GetModule('icons')

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsHistory
local history = EXUI:GetModule('options-history')

-- Field type `task-card`: icon, title and one sentence. iconColors are the colors of the icon at the top and the bottom.
-- onClick makes the whole card a button. children are fields in a row below the text, `controlHeight` tall.
---@class EXUIOptionsTaskCard
local taskCard = EXUI:GetModule('options-task-card')

taskCard.pool = nil

local PADDING = 12
local TEXT_HEIGHT = 54
local ICON_HOLDER_SIZE = 36
local ICON_SIZE = 20
local ICON_GAP = 12
local CHEVRON_SIZE = 12
local CONTROL_GAP = 10
local DESCRIPTION_ALPHA = 0.7

taskCard.Init = function(self)
    self.pool = CreateFramePool('Button', UIParent)
end

local function UpdateHover(card, hovered)
    local th = EXFrames.Theme
    local active = hovered and card.onClick ~= nil
    card.fill:SetVertexColor(unpack(active and th.backgroundLight or th.backgroundPanel))
    card.border:SetVertexColor(unpack(active and th.accent or th.border))
    card.chevron:SetVertexColor(unpack(active and th.white or th.textMuted))
end

local function ClearControls(card)
    if card.controls then
        card.controls:Destroy()
        card.controls = nil
    end
    for _, field in ipairs(card.fields) do
        field:Destroy()
    end
    wipe(card.fields)
end

local function AddControls(card, children)
    local layout = EXFrames:GetFrame('layout-frame'):Create(card, { direction = 'row', gap = CONTROL_GAP })
    layout:SetPoint('BOTTOMLEFT', PADDING, PADDING)
    card.controls = layout
    for _, node in ipairs(children) do
        if not node.depends or node.depends() then
            local field = optionsFields:GetField(node)
            local display = optionsFields:LocalizeOption(node)
            optionsFields:CreateOrUpdateTooltip(field, node.tooltip)
            history:Attach(field, display, node)
            field.suppressOnChange = true
            field:SetOptionData(display)
            field.suppressOnChange = false
            table.insert(card.fields, field)
            layout:Add(field, optionsFields:FieldLayoutSpec(node))
        end
    end
end

local function ConfigureFrame(card)
    local th = EXFrames.Theme
    card.fields = {}

    local fill = card:CreateTexture(nil, 'BACKGROUND')
    fill:SetTexture(EXFrames.assets.textures.solidWhite)
    fill:SetAllPoints()
    EXFrames:AddRoundedMask(card, fill)
    card.fill = fill

    local border = card:CreateTexture(nil, 'BORDER')
    border:SetTexture(EXFrames.assets.textures.generic.border5)
    border:SetTextureSliceMargins(6, 6, 6, 6)
    border:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    border:SetAllPoints()
    card.border = border

    local holder = CreateFrame('Frame', nil, card)
    holder:SetSize(ICON_HOLDER_SIZE, ICON_HOLDER_SIZE)
    holder:SetPoint('TOPLEFT', PADDING, -(PADDING + (TEXT_HEIGHT - ICON_HOLDER_SIZE) / 2))
    local holderBg = holder:CreateTexture(nil, 'BACKGROUND')
    holderBg:SetTexture(EXFrames.assets.textures.solidWhite)
    holderBg:SetVertexColor(unpack(th.backgroundDeep))
    holderBg:SetAllPoints()
    EXFrames:AddRoundedMask(holder, holderBg)

    local icon = holder:CreateTexture(nil, 'ARTWORK')
    icon:SetPoint('CENTER')
    card.icon = icon

    local chevron = card:CreateTexture(nil, 'ARTWORK')
    chevron:SetTexture(EXFrames.assets.textures.icon.chevronDown)
    chevron:SetSize(CHEVRON_SIZE, CHEVRON_SIZE)
    chevron:SetRotation(math.rad(90))
    chevron:SetPoint('TOPRIGHT', -PADDING, -(PADDING + (TEXT_HEIGHT - CHEVRON_SIZE) / 2))
    card.chevron = chevron

    local text = CreateFrame('Frame', nil, card)
    text:SetHeight(TEXT_HEIGHT)
    text:SetPoint('TOPLEFT', PADDING + ICON_HOLDER_SIZE + ICON_GAP, -PADDING)
    card.textArea = text

    local title = text:CreateFontString(nil, 'OVERLAY')
    title:SetFont(EXFrames.assets.font.default(), 13, '')
    title:SetTextColor(unpack(th.text))
    title:SetJustifyH('LEFT')
    title:SetWordWrap(false)
    card.title = title

    local description = text:CreateFontString(nil, 'OVERLAY')
    description:SetFont(EXFrames.assets.font.default(), 11, '')
    description:SetTextColor(th.text[1], th.text[2], th.text[3], DESCRIPTION_ALPHA)
    description:SetJustifyH('LEFT')
    description:SetMaxLines(3)
    description:SetSpacing(1)
    card.description = description

    card:SetScript('OnEnter', function(self)
        UpdateHover(self, true)
    end)
    card:SetScript('OnLeave', function(self)
        UpdateHover(self, false)
    end)
    card:SetScript('OnClick', function(self)
        if self.onClick then
            self.onClick()
        end
    end)

    card.SetFrameWidth = function(self, width)
        self:SetWidth(width)
    end

    card.Layout = function(self)
        local width = self:GetWidth()
        local right = PADDING + (self.onClick and CHEVRON_SIZE + ICON_GAP or 0)
        local textWidth = math.max(1, width - PADDING - ICON_HOLDER_SIZE - ICON_GAP - right)
        self.textArea:SetWidth(textWidth)
        self.title:SetWidth(textWidth)
        self.description:SetWidth(textWidth)
        -- Title and sentence are centered as one block, next to the icon.
        local gap = 4
        local blockHeight = self.title:GetStringHeight() + gap + self.description:GetStringHeight()
        self.title:ClearAllPoints()
        self.title:SetPoint('TOPLEFT', 0, -math.max(0, (TEXT_HEIGHT - blockHeight) / 2))
        self.description:ClearAllPoints()
        self.description:SetPoint('TOPLEFT', self.title, 'BOTTOMLEFT', 0, -gap)

        local height = PADDING * 2 + TEXT_HEIGHT
        if self.controls then
            self.controls:SetWidth(math.max(1, width - PADDING * 2))
            self.controls:Layout()
            height = height + CONTROL_GAP + self.controlHeight
        end
        self:SetHeight(height)
    end

    card.SetOptionData = function(self, option)
        self.optionData = option
        self.onClick = option.onClick
        self.controlHeight = option.controlHeight or 0
        self.title:SetText(option.label)
        self.description:SetText(option.description)
        icons:Set(self.icon, option.icon, ICON_SIZE)
        local top, bottom = unpack(option.iconColors)
        self.icon:SetGradient('VERTICAL', CreateColorFromHexString(bottom), CreateColorFromHexString(top))
        self.chevron:SetShown(self.onClick ~= nil)
        self:EnableMouse(self.onClick ~= nil)
        UpdateHover(self, false)
        ClearControls(self)
        if option.children then
            AddControls(self, option.children)
        end
    end

    card.Destroy = function(self)
        ClearControls(self)
        self.optionData = nil
        self.onClick = nil
        taskCard.pool:Release(self)
    end

    card.configured = true
end

taskCard.Create = function(self)
    local card = self.pool:Acquire()
    if not card.configured then
        ConfigureFrame(card)
    end
    card:Show()
    return card
end
