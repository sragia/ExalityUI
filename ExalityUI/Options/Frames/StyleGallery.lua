---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

---@class EXUIOptionsStylePreview
local stylePreview = EXUI:GetModule('options-style-preview')

-- Options field of type `style-gallery`: a tile per style, drawn with that style.
-- Takes getStyles() with { id, label, note }, currentValue() and onChange(id).
---@class EXUIOptionsStyleGallery
local styleGallery = EXUI:GetModule('options-style-gallery')

local COLUMNS = 3
local GAP = 10
local TILE_HEIGHT = 96
local PADDING = 12
local ICON_SIZE = 36
local BAR_HEIGHT = 24
local FILL_ALPHA = 0.4

local pool

local function ColorTile(tile)
    local th = EXFrames.Theme
    local color = tile.selected and th.accent or tile.hovered and th.textMuted or th.border
    tile.border:SetBackdropBorderColor(color[1], color[2], color[3], 1)
    tile.label:SetTextColor(unpack(tile.selected and th.white or th.text))
end

local function CreateTile(gallery)
    local tile = CreateFrame('Button', nil, gallery)
    local background = tile:CreateTexture(nil, 'BACKGROUND')
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, FILL_ALPHA)

    local border = CreateFrame('Frame', nil, tile, 'BackdropTemplate')
    border:SetAllPoints()
    border:SetBackdrop({ edgeFile = EXFrames.assets.textures.solidWhite, edgeSize = EXFrames:ScalePixels(1, tile) })
    tile.border = border

    tile.icon = stylePreview:CreateIconSample(tile, ICON_SIZE)
    tile.icon:SetPoint('TOPLEFT', PADDING, -PADDING)
    tile.bar = stylePreview:CreateBarSample(tile, 1, BAR_HEIGHT, 0.7)
    local barTop = -PADDING - (ICON_SIZE - BAR_HEIGHT) / 2
    tile.bar:SetHeight(BAR_HEIGHT)
    tile.bar:SetPoint('TOPLEFT', PADDING + ICON_SIZE + 10, barTop)
    tile.bar:SetPoint('TOPRIGHT', -PADDING, barTop)

    local label = tile:CreateFontString(nil, 'OVERLAY')
    label:SetFont(EXFrames.assets.font.default(), 12, 'OUTLINE')
    label:SetPoint('BOTTOMLEFT', PADDING, PADDING + 14)
    label:SetPoint('BOTTOMRIGHT', -PADDING, PADDING + 14)
    label:SetJustifyH('LEFT')
    label:SetWordWrap(false)
    tile.label = label

    local note = tile:CreateFontString(nil, 'OVERLAY')
    note:SetFont(EXFrames.assets.font.default(), 10, 'OUTLINE')
    note:SetPoint('BOTTOMLEFT', PADDING, PADDING - 2)
    note:SetPoint('BOTTOMRIGHT', -PADDING, PADDING - 2)
    note:SetJustifyH('LEFT')
    note:SetWordWrap(false)
    note:SetTextColor(unpack(EXFrames.Theme.textMuted))
    tile.note = note

    tile:SetScript('OnEnter', function(self)
        self.hovered = true
        ColorTile(self)
    end)
    tile:SetScript('OnLeave', function(self)
        self.hovered = false
        ColorTile(self)
    end)
    tile:SetScript('OnClick', function(self)
        gallery.optionData.onChange(self.styleID)
    end)
    return tile
end

local function ConfigureGallery(gallery)
    gallery.tiles = {}

    gallery.SetOptionData = function(self, option)
        self.optionData = option
        local list = option.getStyles()
        local current = option.currentValue()
        for index, style in ipairs(list) do
            local tile = self.tiles[index] or CreateTile(self)
            self.tiles[index] = tile
            tile.styleID = style.id
            tile.selected = style.id == current
            tile.label:SetText(style.label)
            tile.note:SetText(style.note or '')
            stylePreview:ApplyStyle(tile.icon, style.id)
            stylePreview:ApplyStyle(tile.bar, style.id)
            ColorTile(tile)
            tile:Show()
        end
        for index = #list + 1, #self.tiles do
            self.tiles[index]:Hide()
        end
        self.count = #list
        self:SetFrameWidth(self:GetWidth())
    end

    gallery.SetFrameWidth = function(self, width)
        local tileWidth = math.max(1, (width - GAP * (COLUMNS - 1)) / COLUMNS)
        for index = 1, self.count or 0 do
            local tile = self.tiles[index]
            local column, row = (index - 1) % COLUMNS, math.floor((index - 1) / COLUMNS)
            tile:SetSize(tileWidth, TILE_HEIGHT)
            tile:ClearAllPoints()
            tile:SetPoint('TOPLEFT', column * (tileWidth + GAP), -row * (TILE_HEIGHT + GAP))
        end
        local rows = math.ceil((self.count or 0) / COLUMNS)
        self:SetHeight(math.max(1, rows * (TILE_HEIGHT + GAP) - GAP))
    end

    gallery.Destroy = function(self)
        pool:Release(self)
    end

    gallery.configured = true
end

styleGallery.Create = function(self)
    pool = pool or CreateFramePool('Frame', UIParent)
    local gallery = pool:Acquire()
    if not gallery.configured then
        ConfigureGallery(gallery)
    end
    return gallery
end
