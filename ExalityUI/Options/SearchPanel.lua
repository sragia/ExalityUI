---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsSearch
local search = EXUI:GetModule('options-search')

----------------

--- Search box above the sidebar and the results shown in place of the open page.
---@class EXUIOptionsSearchPanel
local searchPanel = EXUI:GetModule('options-search-panel')

local SEARCH_ICON = [[Interface/Addons/ExalityUI/Assets/Images/Talents/search-icon.png]]

local BOX_HEIGHT = 28
local BOX_INSET = 8
local COMPACT_INSET = 3
local UPDATE_DELAY = 0.08

local PADDING = 10
local HEADER_HEIGHT = 30
local ROW_HEIGHT = 44
local PLACE_HEIGHT = 28
local PLACE_INDENT = 20
local ROW_GAP = 4
local TEXT_INSET = 12
local MORE_WIDTH = 110
local NOTE_WIDTH = 190

local HIGHLIGHT_OUTSET = 4
local HIGHLIGHT_FILL_ALPHA = 0.18
local HIGHLIGHT_HOLD = 1.4
local HIGHLIGHT_FADE = 0.6

--- Space the box takes at the top of the sidebar.
searchPanel.HEIGHT = BOX_HEIGHT + BOX_INSET

searchPanel.rows = {}
searchPanel.expanded = {}

local function CreateText(parent, size, color)
    local text = parent:CreateFontString(nil, 'OVERLAY')
    text:SetFont(EXFrames.assets.font.default(), size, '')
    text:SetTextColor(unpack(color))
    text:SetJustifyH('LEFT')
    text:SetWordWrap(false)
    return text
end

local function PathText(entry)
    if entry.hint then
        return entry.hint
    end
    local parts = {}
    for i, part in ipairs(entry.path) do
        parts[i] = L[part]
    end
    return #parts > 0 and table.concat(parts, ' > ') or L['Opens this page']
end

----------------
-- Search box

searchPanel.CreateBox = function(self, sidebar)
    local theme = EXFrames.Theme
    local holder = CreateFrame('Button', nil, sidebar)
    holder:SetHeight(BOX_HEIGHT)
    EXFrames:ApplyPanelChrome(holder, { fillColor = theme.backgroundDeep })

    local icon = holder:CreateTexture(nil, 'OVERLAY')
    icon:SetTexture(SEARCH_ICON)
    icon:SetSize(16, 16)
    icon:SetVertexColor(unpack(theme.textMuted))

    local box = CreateFrame('EditBox', nil, holder)
    box:SetAutoFocus(false)
    box:SetFont(EXFrames.assets.font.default(), 12, '')
    box:SetTextColor(unpack(theme.text))
    box:SetPoint('TOPLEFT', 28, 0)
    box:SetPoint('BOTTOMRIGHT', -24, 0)
    box:SetMaxLetters(60)

    local hint = CreateText(holder, 12, theme.textMuted)
    hint:SetPoint('LEFT', box, 'LEFT')
    hint:SetPoint('RIGHT', box, 'RIGHT', 16, 0)
    hint:SetText(L['Search settings'])

    local clear = CreateFrame('Button', nil, holder)
    clear:SetSize(22, BOX_HEIGHT)
    clear:SetPoint('RIGHT')
    local clearIcon = clear:CreateTexture(nil, 'OVERLAY')
    clearIcon:SetTexture(EXFrames.assets.textures.icon.close)
    clearIcon:SetSize(10, 10)
    clearIcon:SetPoint('CENTER')
    clearIcon:SetVertexColor(unpack(theme.textMuted))
    clear:SetScript('OnEnter', function()
        clearIcon:SetVertexColor(unpack(theme.white))
    end)
    clear:SetScript('OnLeave', function()
        clearIcon:SetVertexColor(unpack(theme.textMuted))
    end)
    clear:SetScript('OnClick', function()
        self:Close(true)
    end)
    clear:Hide()

    local tooltip = EXFrames:GetFrame('tooltip'):Get({ text = L['Search settings'] }, holder)
    holder:SetScript('OnEnter', function()
        icon:SetVertexColor(unpack(theme.white))
        if self.isCompact then
            tooltip:ShowTooltip()
        end
    end)
    holder:SetScript('OnLeave', function()
        icon:SetVertexColor(unpack(theme.textMuted))
        if tooltip:IsShown() then
            tooltip:HideTooltip()
        end
    end)
    holder:SetScript('OnClick', function()
        self:Focus()
    end)

    box:SetScript('OnTextChanged', function()
        local isEmpty = box:GetText() == ''
        hint:SetShown(isEmpty)
        clear:SetShown(not isEmpty)
        self:QueueUpdate()
    end)
    box:SetScript('OnEditFocusGained', function()
        holder:SetPanelBorderColor(unpack(theme.accent))
        box:HighlightText()
        self:Update()
    end)
    box:SetScript('OnEditFocusLost', function()
        holder:SetPanelBorderColor(unpack(theme.border))
        box:HighlightText(0, 0)
        if strtrim(box:GetText()) == '' then
            self:Close(true)
        end
    end)
    box:SetScript('OnEscapePressed', function()
        if box:GetText() ~= '' then
            box:SetText('')
        else
            box:ClearFocus()
        end
    end)
    box:SetScript('OnEnterPressed', function()
        self:OpenFirst()
    end)

    self.holder = holder
    self.icon = icon
    self.box = box
    self.hint = hint
    self.clear = clear
end

searchPanel.SetCompact = function(self, compact)
    self.isCompact = compact
    local inset = compact and COMPACT_INSET or BOX_INSET
    self.holder:ClearAllPoints()
    self.holder:SetPoint('TOPLEFT', inset, -BOX_INSET)
    self.holder:SetPoint('TOPRIGHT', -inset, -BOX_INSET)
    self.icon:ClearAllPoints()
    self.icon:SetPoint(compact and 'CENTER' or 'LEFT', compact and 0 or 7, 0)
    local isEmpty = self.box:GetText() == ''
    self.box:SetShown(not compact)
    self.hint:SetShown(not compact and isEmpty)
    self.clear:SetShown(not compact and not isEmpty)
end

--- Puts the cursor into the search box. The compact sidebar expands until the search is closed.
searchPanel.Focus = function(self)
    if self.isCompact then
        self.compactAfter = true
        EXUI:GetModule('options-main'):SetNavCompact(false, true, true)
    end
    self.box:SetFocus()
end

----------------
-- Results

local function CreateRow(parent)
    local theme = EXFrames.Theme
    local row = CreateFrame('Button', nil, parent)
    EXFrames:ApplyPanelChrome(row, { fillColor = theme.backgroundPanel })

    local note = CreateText(row, 11, theme.accentLight)
    note:SetJustifyH('RIGHT')
    note:SetWidth(NOTE_WIDTH)
    row.note = note
    local noteDetail = CreateText(row, 11, theme.textMuted)
    noteDetail:SetJustifyH('RIGHT')
    noteDetail:SetWidth(NOTE_WIDTH)
    row.noteDetail = noteDetail

    row.label = CreateText(row, 13, theme.text)
    row.path = CreateText(row, 11, theme.textMuted)

    local more = CreateFrame('Button', nil, row)
    more:SetPoint('TOPRIGHT', -4, -4)
    more:SetPoint('BOTTOMRIGHT', -4, 4)
    more:SetWidth(MORE_WIDTH)
    EXFrames:ApplyPanelChrome(more, { fillColor = theme.faded })
    more.text = CreateText(more, 11, theme.text)
    more.text:SetPoint('LEFT', 4, 0)
    more.text:SetPoint('RIGHT', -4, 0)
    more.text:SetJustifyH('CENTER')
    more:SetScript('OnEnter', function()
        more:SetPanelFillColor(unpack(theme.backgroundLight))
    end)
    more:SetScript('OnLeave', function()
        more:SetPanelFillColor(unpack(theme.faded))
    end)
    more:SetScript('OnClick', function()
        local key = row.entry.key
        searchPanel.expanded[key] = not searchPanel.expanded[key]
        searchPanel:ShowResults()
    end)
    row.more = more

    row:SetScript('OnEnter', function()
        row:SetPanelFillColor(unpack(theme.backgroundLight))
    end)
    row:SetScript('OnLeave', function()
        row:SetPanelFillColor(unpack(theme.backgroundPanel))
    end)
    row:SetScript('OnClick', function()
        searchPanel:Open(row.entry)
    end)
    return row
end

local function SetNote(row, entry)
    local advanced = search:NeedsAdvanced(entry)
    local tags = {}
    if advanced then
        table.insert(tags, L['Advanced'])
    end
    if entry.switch then
        table.insert(tags, L['Turned Off'])
    end
    row.note:SetText(table.concat(tags, ', '))
    if advanced then
        row.noteDetail:SetText(L['Turns on Advanced Options'])
    elseif entry.switch then
        row.noteDetail:SetText(L['Opens the switch for it'])
    else
        row.noteDetail:SetText('')
    end
end

local function LayoutRow(row, isPlace, moreCount, isExpanded)
    local hasMore = moreCount > 0
    row.more:SetShown(hasMore)
    if hasMore then
        row.more.text:SetText(isExpanded and L['Show Less'] or L['%d more']:format(moreCount))
    end

    row.note:ClearAllPoints()
    row.noteDetail:ClearAllPoints()
    row.label:ClearAllPoints()
    row.path:ClearAllPoints()
    row.label:SetShown(not isPlace)
    row.noteDetail:SetShown(not isPlace)

    local noteRight = -(hasMore and MORE_WIDTH + 16 or TEXT_INSET)
    if isPlace then
        row.note:SetPoint('RIGHT', noteRight, 0)
        row.path:SetPoint('LEFT', TEXT_INSET, 0)
        row.path:SetPoint('RIGHT', row.note, 'LEFT', -10, 0)
        return
    end
    row.note:SetPoint('TOPRIGHT', noteRight, -8)
    row.noteDetail:SetPoint('BOTTOMRIGHT', noteRight, 8)
    row.label:SetPoint('TOPLEFT', TEXT_INSET, -7)
    row.label:SetPoint('RIGHT', row.note, 'LEFT', -10, 0)
    row.path:SetPoint('BOTTOMLEFT', TEXT_INSET, 8)
    row.path:SetPoint('RIGHT', row.noteDetail, 'LEFT', -10, 0)
end

searchPanel.CreateResults = function(self, window)
    local theme = EXFrames.Theme
    local results = CreateFrame('Frame', nil, window)
    results:SetAllPoints(window.container)
    results:SetFrameLevel(window.container:GetFrameLevel() + 1)
    results:Hide()

    local summary = CreateText(results, 11, theme.textMuted)
    summary:SetPoint('TOPLEFT', PADDING + 2, -PADDING)
    local enterHint = CreateText(results, 11, theme.textMuted)
    enterHint:SetPoint('TOPRIGHT', -PADDING - 2, -PADDING)
    enterHint:SetText(L['Enter opens the first result'])

    local empty = CreateText(results, 13, theme.text)
    empty:SetPoint('TOPLEFT', PADDING + 2, -PADDING)
    empty:SetPoint('RIGHT', -PADDING - 2, 0)
    empty:SetWordWrap(true)
    empty:SetSpacing(6)

    local scroll = EXFrames:GetFrame('smooth-scroll-frame'):Create(results)
    scroll:SetPoint('TOPLEFT', PADDING, -HEADER_HEIGHT)
    scroll:SetPoint('BOTTOMRIGHT', -PADDING, PADDING)

    self.results = results
    self.summary = summary
    self.enterHint = enterHint
    self.empty = empty
    self.scroll = scroll
end

searchPanel.PlaceRow = function(self, entry, options)
    self.rowCount = self.rowCount + 1
    local row = self.rows[self.rowCount]
    if not row then
        row = CreateRow(self.scroll.child)
        self.rows[self.rowCount] = row
    end
    row.entry = entry
    row.label:SetText(L[entry.label])
    row.path:SetText(PathText(entry))
    SetNote(row, entry)
    LayoutRow(row, options.isPlace, options.moreCount or 0, options.isExpanded)

    local height = options.isPlace and PLACE_HEIGHT or ROW_HEIGHT
    row:ClearAllPoints()
    row:SetPoint('TOPLEFT', options.isPlace and PLACE_INDENT or 0, -self.contentHeight)
    row:SetPoint('RIGHT', -2, 0)
    row:SetHeight(height)
    row:SetPanelBorderColor(unpack(self.rowCount == 1 and EXFrames.Theme.accent or EXFrames.Theme.border))
    row:Show()
    self.contentHeight = self.contentHeight + height + ROW_GAP
end

searchPanel.ShowResults = function(self)
    local query = strtrim(self.box:GetText())
    if not self.results:IsShown() then
        self.window.container:Hide()
        self.results:Show()
        EXUI:GetModule('options-main'):SetPageTitle(L['Search'])
    end
    if self.query ~= query then
        self.query = query
        wipe(self.expanded)
        self.scroll:SetVerticalScroll(0)
    end

    local isReady = search:IsReady()
    local found = isReady and search:Find(query) or {}
    self.found = found
    self.rowCount = 0
    self.contentHeight = 0
    for _, result in ipairs(found) do
        local isExpanded = self.expanded[result.entry.key]
        self:PlaceRow(result.entry, { moreCount = #result.others, isExpanded = isExpanded })
        if isExpanded then
            for _, other in ipairs(result.others) do
                self:PlaceRow(other, { isPlace = true })
            end
        end
    end
    for i = self.rowCount + 1, #self.rows do
        self.rows[i]:Hide()
    end

    self.enterHint:SetShown(#found > 0)
    self.summary:SetShown(not isReady or #found > 0)
    self.summary:SetText(isReady and L['Results: %d']:format(#found) or L['Looking through all settings...'])
    self.empty:SetShown(isReady and #found == 0)
    self.empty:SetText(L['Nothing found for "%s".']:format(query) ..
        '\n' .. L['Try fewer or other words, for example "health" or "font size".'])
    self.scroll:SetShown(#found > 0)
    self.scroll:UpdateScrollChild(self.scroll:GetWidth(), math.max(1, self.contentHeight))
end

searchPanel.HideResults = function(self)
    if not self.results:IsShown() then
        return
    end
    self.results:Hide()
    self.window.container:Show()
    self.query = nil
    self.found = nil
    EXUI:GetModule('options-main'):SetPageTitle(optionsController:GetSelectedModuleName())
end

----------------
-- Search session

local function StartIndex(self)
    search:Start()
    self.driver:SetScript('OnUpdate', function(driver)
        if search:Continue() then
            driver:SetScript('OnUpdate', nil)
            self:Update()
        end
    end)
end

-- The page can be changed once it shows again, so the index does not outlive the results.
local function StopIndex(self)
    self.driver:SetScript('OnUpdate', nil)
    search:Stop()
end

local function CancelUpdate(self)
    if self.updateTimer then
        self.updateTimer:Cancel()
        self.updateTimer = nil
    end
end

searchPanel.QueueUpdate = function(self)
    if strtrim(self.box:GetText()) == '' then
        self:Update()
        return
    end
    CancelUpdate(self)
    self.updateTimer = C_Timer.NewTimer(UPDATE_DELAY, function()
        self:Update()
    end)
end

searchPanel.Update = function(self)
    CancelUpdate(self)
    if strtrim(self.box:GetText()) == '' then
        StopIndex(self)
        self:HideResults()
        return
    end
    if not search.entries then
        if not self.box:HasFocus() then
            return
        end
        StartIndex(self)
    end
    self:ShowResults()
end

--- Pages can offer other settings after switching between simple and advanced options.
searchPanel.Rebuild = function(self)
    if search.entries then
        StopIndex(self)
        StartIndex(self)
        self:ShowResults()
    end
end

--- Shows the page again and drops the index. The text stays for the next search unless clearText is set.
searchPanel.Close = function(self, clearText)
    CancelUpdate(self)
    StopIndex(self)
    self:HideResults()
    if clearText then
        self.box:SetText('')
    end
    if self.box:HasFocus() then
        self.box:ClearFocus()
    end
    if self.compactAfter then
        self.compactAfter = nil
        EXUI:GetModule('options-main'):SetNavCompact(true, self.window:IsShown(), true)
    end
end

searchPanel.OpenFirst = function(self)
    if self.box:GetText() == '' or not search:IsReady() then
        return
    end
    self:Update()
    if self.found and self.found[1] then
        self:Open(self.found[1].entry)
    end
end

searchPanel.Open = function(self, entry)
    self.isOpening = true
    self:Close()
    local field = search:Open(entry)
    self.isOpening = nil
    if not field then
        return
    end
    -- The page measures itself again on the next frame.
    C_Timer.After(0.05, function()
        if self.window:IsShown() and tContains(optionsFields.fields, field) then
            optionsFields:RevealField(field)
            self:Highlight(field.header or field)
        end
    end)
end

----------------
-- Highlight

local function CreateHighlight()
    local theme = EXFrames.Theme
    local highlight = CreateFrame('Frame')
    local color = theme.accent
    EXFrames:ApplyPanelChrome(highlight, {
        fillColor = { color[1], color[2], color[3], HIGHLIGHT_FILL_ALPHA },
        borderColor = color,
    })
    local fade = highlight:CreateAnimationGroup()
    local alpha = fade:CreateAnimation('Alpha')
    alpha:SetFromAlpha(1)
    alpha:SetToAlpha(0)
    alpha:SetStartDelay(HIGHLIGHT_HOLD)
    alpha:SetDuration(HIGHLIGHT_FADE)
    fade:SetScript('OnFinished', function()
        highlight:Hide()
    end)
    highlight:SetScript('OnHide', function()
        fade:Stop()
        highlight:SetParent(UIParent)
        highlight:ClearAllPoints()
        highlight:Hide()
    end)
    highlight.fade = fade
    return highlight
end

searchPanel.Highlight = function(self, field)
    self.highlight = self.highlight or CreateHighlight()
    local highlight = self.highlight
    highlight:Hide()
    highlight:SetParent(field)
    highlight:SetFrameLevel(field:GetFrameLevel() + 20)
    highlight:SetPoint('TOPLEFT', -HIGHLIGHT_OUTSET, HIGHLIGHT_OUTSET)
    highlight:SetPoint('BOTTOMRIGHT', HIGHLIGHT_OUTSET, -HIGHLIGHT_OUTSET)
    highlight:Show()
    highlight.fade:Play()
end

----------------

-- Escape clears the results before it closes the window, also when the cursor is not in the box. Ctrl+F starts a search.
local function CreateKeyHandler(window)
    local handler = CreateFrame('Frame', nil, window)
    handler:EnableKeyboard(true)
    handler:SetPropagateKeyboardInput(true)
    handler:SetScript('OnKeyDown', function(_, key)
        if InCombatLockdown() then
            return
        end
        local isHandled = true
        if key == 'ESCAPE' and searchPanel.results:IsShown() then
            searchPanel:Close(true)
        elseif key == 'F' and IsControlKeyDown() and not IsShiftKeyDown() and not IsAltKeyDown() then
            searchPanel:Focus()
        else
            isHandled = false
        end
        handler:SetPropagateKeyboardInput(not isHandled)
    end)
end

searchPanel.Create = function(self, window, sidebar)
    self.window = window
    self.driver = CreateFrame('Frame', nil, window)
    self:CreateBox(sidebar)
    self:CreateResults(window)
    CreateKeyHandler(window)

    window:HookScript('OnHide', function()
        self:Close(true)
    end)
    optionsController:Observe('selectedModule', function()
        if not self.isOpening then
            self:Close(true)
        end
    end)
end
