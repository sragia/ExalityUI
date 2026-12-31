---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUITextChoices
local textChoices = EXUI:GetModule('text-choices')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUITextChoicePicker
local picker = EXUI:GetModule('text-choice-picker')

picker.pool = nil
picker.menu = nil

local ROW_HEIGHT = 24
local ROW_GAP = 2
local HEADER_HEIGHT = 20
local GROUP_GAP = 8
local PADDING = 8
local COLUMN_GAP = 10
local TEXT_GAP = 24
local TITLE_HEIGHT = 24
local MIN_COLUMN_WIDTH = 210
local ANCHOR_GAP = 4
local EXAMPLE_ALPHA = 0.6
local FIELD_CHROME = 48 -- insets, chevron and the gaps next to the example
local TEXT_SLACK = 4 -- texts that are exactly as wide as their frame can end in dots
local MIN_EXAMPLE_WIDTH = 40
local INVALID_COLOR = { 1, 0.35, 0.3, 1 }

local function createText(parent, size, align)
    local text = parent:CreateFontString(nil, 'OVERLAY')
    text:SetFont(EXFrames.assets.font.default(), size, 'OUTLINE')
    text:SetTextColor(unpack(EXFrames.Theme.text))
    text:SetJustifyH(align)
    text:SetWordWrap(false)
    return text
end

local function createFill(parent, layer, color, alpha)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetTexture(EXFrames.assets.textures.solidWhite)
    texture:SetVertexColor(unpack(color))
    texture:SetAllPoints()
    texture:SetAlpha(alpha)
    return texture
end

local function getWindow(frame)
    local parent = frame:GetParent()
    while parent and parent ~= UIParent do
        frame, parent = parent, parent:GetParent()
    end
    return frame
end

---------------- Menu ----------------

local function configureRow(row, menu)
    createFill(row, 'BACKGROUND', EXFrames.Theme.background, 1)
    row.selected = createFill(row, 'BORDER', EXFrames.Theme.accent, 0.3)
    row.hover = createFill(row, 'ARTWORK', EXFrames.Theme.accent, 0.2)
    row.hover:Hide()
    row.label = createText(row, 11, 'LEFT')
    row.label:SetPoint('LEFT', 8, 0)
    row.example = createText(row, 11, 'RIGHT')
    row.example:SetPoint('RIGHT', -8, 0)
    row.example:SetAlpha(EXAMPLE_ALPHA)
    row:SetScript('OnEnter', function(self)
        self.hover:Show()
        self.example:SetAlpha(1)
    end)
    row:SetScript('OnLeave', function(self)
        self.hover:Hide()
        self.example:SetAlpha(EXAMPLE_ALPHA)
    end)
    row:SetScript('OnClick', function(self)
        local onPick = menu.onPick
        menu:Hide()
        if self.tag then
            onPick(self.tag)
        end
    end)
end

local function createMenu()
    local menu = CreateFrame('Frame', nil, UIParent)
    menu:Hide()
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    EXFrames:ApplyPopupChrome(menu)
    menu.rows = CreateFramePool('Button', menu)
    menu.headers = CreateFontStringPool(menu, 'OVERLAY')
    menu.title = createText(menu, 12, 'LEFT')
    menu.title:SetPoint('TOPLEFT', PADDING, -PADDING - 2)
    menu:SetScript('OnShow', function(self)
        self:RegisterEvent('GLOBAL_MOUSE_DOWN')
    end)
    menu:SetScript('OnHide', function(self)
        self:UnregisterEvent('GLOBAL_MOUSE_DOWN')
        self:Hide()
    end)
    menu:SetScript('OnEvent', function(self)
        if not self:IsMouseOver() and not self.anchor:IsMouseOver() then
            self:Hide()
        end
    end)
    return menu
end

local function addHeader(menu, label)
    local header = menu.headers:Acquire()
    header:SetFont(EXFrames.assets.font.default(), 10, 'OUTLINE')
    header:SetTextColor(unpack(EXFrames.Theme.text))
    header:SetAlpha(EXAMPLE_ALPHA)
    header:SetText(L[label])
    header:Show()
    return header
end

local function addRow(menu, label, example, tag, isSelected)
    local row = menu.rows:Acquire()
    if not row.label then
        configureRow(row, menu)
    end
    row.tag = tag
    row.label:SetText(label)
    row.example:SetText(example)
    row.example:SetAlpha(EXAMPLE_ALPHA)
    row.hover:Hide()
    row.selected:SetShown(isSelected)
    row:Show()
    return row
end

-- Groups go to the shorter column, so the menu stays compact.
local function layoutMenu(menu, groups, minWidth)
    local top = PADDING + (menu.title:IsShown() and TITLE_HEIGHT or 0)
    local columnWidth = MIN_COLUMN_WIDTH
    local columns = {}
    for index = 1, math.min(#groups, 2) do
        columns[index] = { height = 0, items = {} }
    end
    for _, group in ipairs(groups) do
        local column = columns[1]
        if columns[2] and columns[2].height < column.height then
            column = columns[2]
        end
        if column.height > 0 then
            column.height = column.height + GROUP_GAP
        end
        if group.header then
            table.insert(column.items, { frame = group.header, y = column.height, isHeader = true })
            column.height = column.height + HEADER_HEIGHT
            columnWidth = math.max(columnWidth, group.header:GetStringWidth() + 16)
        end
        for _, row in ipairs(group.rows) do
            table.insert(column.items, { frame = row, y = column.height })
            column.height = column.height + ROW_HEIGHT + ROW_GAP
            columnWidth = math.max(columnWidth,
                row.label:GetStringWidth() + row.example:GetStringWidth() + TEXT_GAP + 16)
        end
    end
    local spacing = PADDING * 2 + COLUMN_GAP * (#columns - 1)
    columnWidth = math.max(columnWidth, (minWidth - spacing) / #columns)

    local height = 0
    for index, column in ipairs(columns) do
        local x = PADDING + (index - 1) * (columnWidth + COLUMN_GAP)
        for _, item in ipairs(column.items) do
            item.frame:ClearAllPoints()
            if item.isHeader then
                item.frame:SetPoint('TOPLEFT', x, -top - item.y - 4)
            else
                item.frame:SetPoint('TOPLEFT', x, -top - item.y)
                item.frame:SetSize(columnWidth, ROW_HEIGHT)
            end
        end
        height = math.max(height, column.height)
    end
    menu:SetSize(columnWidth * #columns + spacing, height - ROW_GAP + top + PADDING)
end

---@param anchor frame
---@param options { kind?: string, unit?: string, current?: string, minWidth?: number, title?: string, onPick: function }
picker.ShowMenu = function(self, anchor, options)
    self.menu = self.menu or createMenu()
    local menu = self.menu
    if menu:IsShown() and menu.anchor == anchor then
        menu:Hide()
        return
    end
    menu.anchor = anchor
    menu.onPick = options.onPick
    menu.rows:ReleaseAll()
    menu.headers:ReleaseAll()
    menu.title:SetText(options.title or '')
    menu.title:SetShown(options.title ~= nil)

    -- A child of the anchor's window follows its scale and closes with it.
    menu:SetParent(getWindow(anchor))
    menu:SetFrameStrata('TOOLTIP')
    menu:SetFrameLevel(200)

    local current = options.current
    local entry = textChoices:Find(current)
    local choiceGroups = textChoices:GetGroups(options.kind, options.unit, current)
    local groups = {}
    for _, group in ipairs(choiceGroups) do
        local rows = {}
        for _, choice in ipairs(group.entries) do
            table.insert(rows, addRow(menu, L[choice.label], textChoices:GetExample(choice.tag), choice.tag,
                choice == entry))
        end
        table.insert(groups, { header = #choiceGroups > 1 and addHeader(menu, group.label) or nil, rows = rows })
    end
    if current and not entry then
        table.insert(groups[1].rows, 1, addRow(menu, L['Custom Text'], textChoices:GetExample(current), nil, true))
    end
    layoutMenu(menu, groups, options.minWidth or 0)

    menu:ClearAllPoints()
    local below = anchor:GetBottom() * anchor:GetEffectiveScale()
    if below > (menu:GetHeight() + ANCHOR_GAP) * menu:GetEffectiveScale() then
        menu:SetPoint('TOPLEFT', anchor, 'BOTTOMLEFT', 0, -ANCHOR_GAP)
    else
        menu:SetPoint('BOTTOMLEFT', anchor, 'TOPLEFT', 0, ANCHOR_GAP)
    end
    menu:Show()
end

---------------- Field ----------------

local function configureField(f)
    f:SetHeight(40)

    f.label = createText(f, 10, 'LEFT')
    f.label:SetPoint('TOPLEFT')

    local inputArea = CreateFrame('Frame', nil, f)
    inputArea:SetPoint('TOPLEFT', 0, -EXFrames:ScalePixel(12, f))
    inputArea:SetPoint('BOTTOMRIGHT')
    f.inputArea = inputArea

    local bg = inputArea:CreateTexture(nil, 'BACKGROUND')
    bg:SetTexture(EXFrames.assets.textures.ui.inputBg)
    bg:SetTextureSliceMargins(6, 6, 6, 6)
    bg:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    bg:SetVertexColor(unpack(EXFrames.Theme.background))
    bg:SetAllPoints()
    EXFrames:ApplyInputBorder(inputArea, 1)

    local chevron = inputArea:CreateTexture(nil, 'OVERLAY')
    chevron:SetSize(12, 12)
    chevron:SetPoint('RIGHT', -10, 0)
    chevron:SetTexture(EXFrames.assets.textures.icon.chevronDown)

    f.example = createText(inputArea, 11, 'RIGHT')
    f.example:SetPoint('RIGHT', chevron, 'LEFT', -8, 0)
    f.example:SetAlpha(EXAMPLE_ALPHA)
    f.value = createText(inputArea, 11, 'LEFT')
    f.value:SetPoint('LEFT', 10, 0)
    f.value:SetPoint('RIGHT', f.example, 'LEFT', -8, 0)

    f.Refresh = function(self)
        local tag = self.optionData.currentValue()
        self.value:SetText(textChoices:GetLabel(tag))
        self.example:SetText(textChoices:GetExample(tag))
        -- The example only takes what the name of the text leaves.
        local room = self:GetWidth() - FIELD_CHROME - math.ceil(self.value:GetUnboundedStringWidth()) - TEXT_SLACK
        local width = math.ceil(self.example:GetUnboundedStringWidth()) + TEXT_SLACK
        local fits = room >= math.min(width, MIN_EXAMPLE_WIDTH)
        self.example:SetShown(fits)
        self.example:SetWidth(fits and math.min(width, room) or 1)
    end

    f.SetOptionData = function(self, option)
        self.optionData = option
        self.label:SetText(option.label)
        self:Refresh()
    end

    f.SetFrameWidth = function(self, width)
        self:SetWidth(width)
    end

    f:SetScript('OnSizeChanged', function(self)
        if self.optionData then
            self:Refresh()
        end
    end)
    f:SetScript('OnEnter', function(self)
        self.inputArea:SetInputBorderActive(true)
    end)
    f:SetScript('OnLeave', function(self)
        self.inputArea:SetInputBorderActive(false)
    end)
    f:SetScript('OnHide', function(self)
        if picker.menu and picker.menu.anchor == self then
            picker.menu:Hide()
        end
    end)
    f:SetScript('OnClick', function(self)
        local option = self.optionData
        picker:ShowMenu(self, {
            kind = option.kind,
            unit = option.unit,
            current = option.currentValue() or '',
            minWidth = self:GetWidth(),
            onPick = function(tag)
                option.onChange(tag)
                self:Refresh()
            end,
        })
    end)

    f.Destroy = function(self)
        self.optionData = nil
        picker.pool:Release(self)
    end
end

picker.Create = function(self)
    self.pool = self.pool or CreateFramePool('Button', UIParent)
    local f = self.pool:Acquire()
    if not f.value then
        configureField(f)
    end
    f:Show()
    return f
end

local function updateTagError(f)
    local isWrong = f.isTagInput and not EXUI:GetModule('oUF-Tags'):IsValidTagString(f.editBox:GetText())
    f.tagError:SetShown(isWrong)
    f.editBox:SetTextColor(unpack(isWrong and INVALID_COLOR or EXFrames.Theme.text))
end

---Edit box that marks tags which are unknown or not finished.
picker.CreateTagInput = function(self)
    local f = EXFrames:GetFrame('edit-box-input'):Create({})
    f:SetHeight(40)
    f.isTagInput = true
    if not f.tagError then
        f.tagError = createText(f, 10, 'RIGHT')
        f.tagError:SetPoint('BOTTOMRIGHT', f.inputArea, 'TOPRIGHT', 0, 2)
        f.tagError:SetTextColor(unpack(INVALID_COLOR))
        f.tagError:SetText(L['Unknown or unfinished tag, not saved'])
        f.editBox:HookScript('OnTextChanged', function()
            updateTagError(f)
        end)
    end
    updateTagError(f)
    local destroy = f.Destroy
    f.Destroy = function(frame)
        frame.isTagInput = false
        updateTagError(frame)
        destroy(frame)
    end
    return f
end

---Shows the current text again in every visible field, for example while its tag is typed.
picker.RefreshFields = function(self)
    if not self.pool then
        return
    end
    for f in self.pool:EnumerateActive() do
        if f.optionData and f:IsVisible() then
            f:Refresh()
        end
    end
end

---Option fields for what a text shows. Advanced mode adds the tag itself.
---@param config { name: string, kind?: string, unit?: string, width?: number, get: function, set: function, refresh: function }
picker.GetFields = function(self, config)
    return {
        { type = 'title', label = 'Content', width = 100, size = 18 },
        {
            type = 'text-choice',
            label = 'What should it show?',
            name = config.name .. 'Choice',
            kind = config.kind,
            unit = config.unit,
            width = config.width or 50,
            currentValue = config.get,
            onChange = function(tag)
                config.set(tag)
                if optionsFields:IsAdvancedMode() then
                    config.refresh()
                end
            end,
        },
        {
            type = 'tag-input',
            label = 'Tag',
            name = config.name,
            width = 92,
            advanced = true,
            currentValue = config.get,
            onChange = function(value)
                if not EXUI:GetModule('oUF-Tags'):IsValidTagString(value) then
                    return
                end
                config.set(value)
                picker:RefreshFields()
            end,
        },
        {
            type = 'button',
            name = config.name .. 'Info',
            advanced = true,
            icon = {
                file = EXUI.const.textures.frame.icons.info,
                width = 16,
                height = 16,
            },
            onClick = function()
                EXUI:GetModule('uf-options-tags-info'):Show()
            end,
            tooltip = { text = 'Available tags' },
            color = { 3 / 255, 140 / 255, 252 / 255, 1 },
            width = 8,
            squareSize = 29,
            align = 'bottom',
        },
    }
end

---Button that asks what a new custom text should show.
picker.GetAddButton = function(self, unit, onPick)
    return {
        type = 'button',
        name = 'addCustomText',
        label = 'Add Custom Text',
        onClick = function(button)
            picker:ShowMenu(button, { unit = unit, title = L['What should it show?'], onPick = onPick })
        end,
        width = 100,
        color = { 30 / 255, 120 / 255, 0, 1 },
    }
end
