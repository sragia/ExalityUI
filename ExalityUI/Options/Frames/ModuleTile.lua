---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsHistory
local history = EXUI:GetModule('options-history')

-- Field type `module-tile`: a module with what it is, its on/off switch or a status text, and a way to its settings.
-- toggle is a toggle field (see GetModuleToggle), status a text shown instead. isOff dims the tile.
---@class EXUIOptionsModuleTile
local moduleTile = EXUI:GetModule('options-module-tile')

moduleTile.pool = nil

local HEIGHT = 50
local PADDING = 10
local ICON_SIZE = 30
local GAP = 10
local STATE_WIDTH = 44
local BUTTON_HEIGHT = 25
local BUTTON_TEXT_PADDING = 22
local DESCRIPTION_ALPHA = 0.7
local OFF_ALPHA = 0.45

moduleTile.Init = function(self)
    self.pool = CreateFramePool('Frame', UIParent)
end

local function ConfigureFrame(tile)
    local th = EXFrames.Theme
    tile:SetHeight(HEIGHT)
    EXFrames:ApplyPanelChrome(tile, { fillColor = th.backgroundPanel, borderShown = false })
    EXFrames:AddRoundedMask(tile, tile.PanelFill)

    local icon = tile:CreateTexture(nil, 'ARTWORK')
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint('LEFT', PADDING, 0)
    tile.icon = icon

    local button = EXFrames:GetFrame('simple-button'):Create(tile)
    button:SetPoint('RIGHT', -PADDING, 0)
    tile.button = button

    local status = tile:CreateFontString(nil, 'OVERLAY')
    status:SetFont(EXFrames.assets.font.default(), 11, '')
    status:SetTextColor(th.text[1], th.text[2], th.text[3], DESCRIPTION_ALPHA)
    status:SetJustifyH('RIGHT')
    status:SetPoint('RIGHT', button, 'LEFT', -GAP, 0)
    tile.status = status

    local text = CreateFrame('Frame', nil, tile)
    text:SetPoint('LEFT', icon, 'RIGHT', GAP, 0)
    tile.textArea = text

    local title = text:CreateFontString(nil, 'OVERLAY')
    title:SetFont(EXFrames.assets.font.default(), 12, '')
    title:SetTextColor(unpack(th.text))
    title:SetJustifyH('LEFT')
    title:SetWordWrap(false)
    title:SetPoint('TOPLEFT')
    title:SetPoint('RIGHT')
    tile.title = title

    local description = text:CreateFontString(nil, 'OVERLAY')
    description:SetFont(EXFrames.assets.font.default(), 10, '')
    description:SetTextColor(th.text[1], th.text[2], th.text[3], DESCRIPTION_ALPHA)
    description:SetJustifyH('LEFT')
    description:SetMaxLines(2)
    description:SetSpacing(1)
    description:SetPoint('TOPLEFT', title, 'BOTTOMLEFT', 0, -3)
    tile.description = description

    tile.SetFrameWidth = function(self, width)
        self:SetWidth(width)
    end

    tile.Layout = function(self)
        local stateWidth = self.toggle and STATE_WIDTH or self.status:GetStringWidth()
        local textWidth = math.max(1, self:GetWidth() - PADDING * 2 - ICON_SIZE - GAP * 3
            - self.button:GetWidth() - math.max(STATE_WIDTH, stateWidth))
        self.description:SetWidth(textWidth)
        self.textArea:SetSize(textWidth, self.title:GetStringHeight() + 3 + self.description:GetStringHeight())
    end

    tile.ReleaseToggle = function(self)
        if self.toggle then
            self.toggle:Destroy()
            self.toggle = nil
        end
    end

    tile.SetOptionData = function(self, option)
        self.optionData = option
        self.title:SetText(option.label)
        self.description:SetText(option.description)

        local spec = option.icon
        local isSprite = type(spec) == 'table'
        self.icon:SetTexture(isSprite and spec.texture or spec)
        self.icon:SetTexCoord(unpack(isSprite and spec.inactive or { 0, 1, 0, 1 }))

        self.button:SetOptionData({ label = L['Settings'], onClick = option.onClick })
        optionsFields:CreateOrUpdateTooltip(self.button, nil)
        self.button:SetSize(self.button.text:GetUnboundedStringWidth() + BUTTON_TEXT_PADDING, BUTTON_HEIGHT)

        self:ReleaseToggle()
        if option.toggle then
            local toggle = EXFrames:GetFrame('toggle'):Create({ text = '', value = option.toggle.currentValue() }, self)
            toggle:SetWidth(STATE_WIDTH)
            toggle:SetPoint('RIGHT', self.button, 'LEFT', -GAP, 0)
            local display = { onChange = option.toggle.onChange }
            history:Attach(toggle, display, option.toggle)
            toggle.onChange = display.onChange
            -- Pooled widgets keep the tooltip of the setting that used them before.
            optionsFields:CreateOrUpdateTooltip(toggle, option.toggle.tooltip)
            self.toggle = toggle
        end
        self.status:SetText(option.status or '')
        local isOff = option.isOff
        self.icon:SetAlpha(isOff and OFF_ALPHA or 1)
        self.textArea:SetAlpha(isOff and OFF_ALPHA or 1)
    end

    tile.Destroy = function(self)
        self:ReleaseToggle()
        self.optionData = nil
        moduleTile.pool:Release(self)
    end

    tile.configured = true
end

moduleTile.Create = function(self)
    local tile = self.pool:Acquire()
    if not tile.configured then
        ConfigureFrame(tile)
    end
    tile:Show()
    return tile
end
