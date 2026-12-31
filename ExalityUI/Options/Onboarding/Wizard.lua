---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

---@class EXUIData
local data = EXUI:GetModule('data')

local L = EXUI.L

---@class EXUIOnboarding
local onboarding = EXUI:GetModule('onboarding')

---@class EXUIOnboardingApply
local apply = EXUI:GetModule('onboarding-apply')

---@class EXUIOnboardingStage
local stage = EXUI:GetModule('onboarding-stage')

---@class EXUIOnboardingLayout
local layout = EXUI:GetModule('onboarding-layout')

---@class EXUIOnboardingSteps
local steps = EXUI:GetModule('onboarding-steps')

---@class EXUIOnboardingPresets
local presets = EXUI:GetModule('onboarding-presets')

---@class EXUIOnboardingWizard
local wizard = EXUI:GetModule('onboarding-wizard')

local WINDOW_SIZE = { 1120, 720 }
local PAGE_WIDTH = 780
local STAGE_WIDTH = 690
local TOOLBAR_HEIGHT = 40
local MAX_HISTORY = 50
local PAD = 16
local GAP = 10
local NAV_HEIGHT = 30
local CARD_HEIGHT = 66
local CARD_BUTTON_WIDTH = 150
local CARD_INSET = GAP + 2
local BUTTON_TEXT_PAD = 12
local DOT_SIZE = 8
local SLIDE_OFFSET = 40
local SLIDE_IN_DURATION = 0.22
local SLIDE_OUT_DURATION = 0.12
local PRESET_THUMB_WIDTH = 176
local OWN_PRESET = 'exality'

wizard.window = nil
wizard.pages = {}
wizard.pending = nil
wizard.stepPages = {}
wizard.history = {}
wizard.stepIndex = 0
wizard.pageID = nil
wizard.finished = false

------------------------------------------------------------
-- Widgets

local function CreateText(parent, size, color)
    local text = parent:CreateFontString(nil, 'OVERLAY')
    text:SetFont(EXFrames.assets.font.default(), size, 'OUTLINE')
    text:SetJustifyH('LEFT')
    text:SetJustifyV('TOP')
    text:SetWordWrap(true)
    text:SetTextColor(unpack(color or EXFrames.Theme.text))
    return text
end

-- Grows the button to fit its label, never below minWidth.
local function FitButton(button, minWidth)
    button.minWidth = minWidth or button.minWidth or 0
    button:SetWidth(math.max(button.minWidth, math.ceil(button.text:GetStringWidth()) + BUTTON_TEXT_PAD * 2))
end

local function CreateButton(parent, label, onClick, color, minWidth)
    local button = EXFrames:GetFrame('simple-button'):Create(parent)
    button:SetOptionData({ label = label, onClick = onClick, color = color })
    button:SetHeight(NAV_HEIGHT)
    FitButton(button, minWidth or 0)
    return button
end

local function SetButtonText(button, label)
    button:SetText(label)
    FitButton(button)
end

local function SetButtonEnabled(button, enabled)
    button:SetAlpha(enabled and 1 or 0.4)
    button:EnableMouse(enabled)
end

local function CreatePanel(parent)
    local panel = EXFrames:GetFrame('panel-frame'):Create()
    panel:SetParent(parent)
    panel:SetSubtleChrome()
    return panel
end

-- Title and wrapped description on the left, button on the right. Height follows the description.
local function CreateCard(parent, title, description, buttonLabel, onClick, color, buttonWidth)
    local panel = CreatePanel(parent)
    panel:SetHeight(CARD_HEIGHT)
    local button = CreateButton(panel, buttonLabel, onClick, color, buttonWidth or CARD_BUTTON_WIDTH)
    button:SetPoint('RIGHT', -GAP, 0)
    local name = CreateText(panel, 14, EXFrames.Theme.white)
    name:SetPoint('TOPLEFT', CARD_INSET, -CARD_INSET)
    name:SetPoint('RIGHT', button, 'LEFT', -GAP, 0)
    name:SetWordWrap(false)
    name:SetText(title)
    local text = CreateText(panel, 10, EXFrames.Theme.textMuted)
    text:SetPoint('TOPLEFT', name, 'BOTTOMLEFT', 0, -6)
    text:SetText(description)
    panel.button = button
    panel.text = text

    panel.Layout = function(self)
        local width = self:GetWidth()
        if width <= 0 then
            return
        end
        local reserved = CARD_INSET + self.button:GetWidth() + GAP * 2
        if self.extra and self.extra:IsShown() then
            reserved = reserved + self.extra:GetWidth() + GAP
        end
        self.text:SetWidth(math.max(1, width - reserved))
        local height = CARD_INSET * 2 + name:GetStringHeight() + 6 + self.text:GetStringHeight()
        height = math.max(CARD_HEIGHT, math.ceil(height))
        if math.abs(self:GetHeight() - height) > 0.5 then
            self:SetHeight(height)
        end
    end
    panel:HookScript('OnSizeChanged', function(self)
        self:Layout()
    end)
    return panel
end

local function CreateDropdown(parent, label, onChange)
    local dropdown = EXFrames:GetFrame('dropdown'):Create({ label = label, height = 40 }, parent)
    dropdown.onChange = onChange
    return dropdown
end

local function SetDropdown(dropdown, options, value)
    dropdown:SetOptions(options)
    if value ~= nil then
        dropdown:SetValue('value', value)
    end
end

------------------------------------------------------------
-- Pages without the preview. build(frame) runs once, refresh(frame) on every show.

local PAGES = {}

local function PageHeader(frame, text)
    local description = CreateText(frame, 11, EXFrames.Theme.textMuted)
    description:SetPoint('TOPLEFT')
    description:SetPoint('TOPRIGHT')
    description:SetText(text)
    return description
end

PAGES.welcome = {
    title = function() return L['Welcome to ExalityUI'] end,
    build = function(frame)
        local intro = PageHeader(frame, L['Pick how you want to start. Everything can be changed later from /exui, and this setup can be opened again with /exui setup.'])

        local cards = {}
        local function card(...)
            local panel = CreateCard(frame, ...)
            table.insert(cards, panel)
            return panel
        end

        card(L['Ready-Made UI'], L['The quickest way to start. Look at a few finished UIs, pick one and play. Works for every class.'],
            L['Show Me'], function() wizard:ShowPage('presets', 1) end, EXFrames.Theme.accentDark)
        card(L['Guided Setup'], L['Build your UI step by step. Pick how things look and where they go, and see it on a small screen as you choose.'],
            L['Start Guided'], function() wizard:StartMode('guided') end)
        card(L['Minimal'],
            L['I\'ll figure it out myself. Keeps skins and fonts, turns everything else off and shows every option.'],
            L['Start Minimal'], function() wizard:StartMode('minimal') end)
        frame.profileCard = card(L['Use Existing Profile'], L['Switch to a profile you already have.'], L['Use Profile'],
            function() onboarding:UseProfile(frame.profileDropdown.value) end)
        card(L['Skip'], L['Keep the defaults and close. Run /exui setup any time.'], L['Skip Setup'],
            function() wizard:Skip() end)

        local dropdown = CreateDropdown(frame.profileCard, '')
        dropdown:SetHeight(28)
        dropdown:SetWidth(180)
        dropdown:SetPoint('RIGHT', frame.profileCard.button, 'LEFT', -GAP, 6)
        frame.profileCard.extra = dropdown
        frame.profileDropdown = dropdown

        local previous = intro
        for _, panel in ipairs(cards) do
            panel:SetPoint('TOPLEFT', previous, 'BOTTOMLEFT', 0, -GAP)
            panel:SetPoint('RIGHT', frame, 'RIGHT')
            previous = panel
        end
    end,
    refresh = function(frame)
        local others = onboarding:GetOtherProfiles()
        local first = next(others)
        SetDropdown(frame.profileDropdown, others, first)
        frame.profileDropdown:SetShown(first ~= nil)
        SetButtonEnabled(frame.profileCard.button, first ~= nil)
        frame.profileCard.text:SetText(first and L['Switch to a profile you already have.']
            or L['No other profiles yet.'])
        frame.profileCard:Layout()
    end,
}

-- A picture on the left, the presets on the right. The picture is a screenshot, or the preview with the player's own
-- character and screen.
PAGES.presets = {
    title = function() return L['Pick a finished UI'] end,
    wide = true,
    build = function(frame)
        local canvas = stage:CreateCanvas(frame, { shaped = true, texts = true })
        frame.canvas = canvas
        local picture = frame:CreateTexture(nil, 'ARTWORK')
        picture:SetPoint('TOPLEFT')
        picture:SetSize(STAGE_WIDTH, STAGE_WIDTH * presets.PICTURE_ASPECT)
        canvas:SetPoint('CENTER', picture)
        frame.picture = picture

        frame.views = {}
        local views = CreateFrame('Frame', nil, frame)
        views:SetPoint('TOPLEFT', picture, 'BOTTOMLEFT', 0, -GAP)
        views:SetSize(STAGE_WIDTH, NAV_HEIGHT)
        local previous
        for _, entry in ipairs({ { 'picture', L['Screenshot'] }, { 'solo', L['Your character'] }, { 'party', L['Party'] },
            { 'raid', L['Raid'] } }) do
            local button = CreateButton(views, entry[2], function()
                wizard.presetView = entry[1]
                wizard:RefreshPresets()
            end, nil, 60)
            button:SetPoint('LEFT', previous or views, previous and 'RIGHT' or 'LEFT', previous and 4 or 0, 0)
            button.label = entry[2]
            frame.views[entry[1]] = button
            previous = button
        end

        local description = CreateText(frame, 12)
        description:SetPoint('TOPLEFT', views, 'BOTTOMLEFT', 0, -GAP - 2)
        description:SetWidth(STAGE_WIDTH)
        frame.description = description
        local note = CreateText(frame, 11, EXFrames.Theme.textMuted)
        note:SetPoint('TOPLEFT', description, 'BOTTOMLEFT', 0, -6)
        note:SetWidth(STAGE_WIDTH)
        frame.note = note

        frame.cards = {}
        local anchor
        local function add(id, name, text)
            local card = wizard:CreatePresetCard(frame, id, name, text)
            card:SetPoint('RIGHT')
            if anchor then
                card:SetPoint('TOPLEFT', anchor, 'BOTTOMLEFT', 0, -GAP)
            else
                card:SetPoint('TOPLEFT', picture, 'TOPRIGHT', PAD, 0)
            end
            anchor = card
            frame.cards[id] = card
        end
        for _, entry in ipairs(presets:List()) do
            add(entry.id, entry.name(), entry.description())
        end
        if presets:HasOwn() then
            add(OWN_PRESET, L['Exality\'s Preset'], L['The setup Exality plays with, added as a new profile.'])
        end

        local healer = EXFrames:GetFrame('toggle'):Create({ text = L['I heal: put my group in the middle'], value = false },
            frame)
        healer:SetPoint('TOPLEFT', anchor, 'BOTTOMLEFT', 0, -PAD)
        healer:SetFrameWidth(healer.switch:GetWidth() + GAP + healer.label:GetUnboundedStringWidth())
        healer.onChange = function(value)
            wizard.presetHealer = value
            wizard.presetView = value and wizard.presetView == 'picture' and 'party' or wizard.presetView
            wizard:RefreshPresets()
        end
        frame.healer = healer
    end,
    refresh = function()
        wizard:RefreshPresets()
    end,
}

PAGES.finish = {
    title = function() return L['All Set'] end,
    build = function(frame)
        local intro = PageHeader(frame, L['These changes are saved when you press Finish, then the UI reloads.'])

        local revertPanel = CreateCard(frame, L['Changed your mind?'],
            L['Turn every module off and restore the game settings from before ExalityUI. Also available in General options.'],
            L['Revert to Blizzard UI'], function() onboarding:ConfirmRevert() end, EXFrames.Theme.danger,
            CARD_BUTTON_WIDTH + 20)
        revertPanel:SetPoint('BOTTOMLEFT')
        revertPanel:SetPoint('BOTTOMRIGHT')

        local summaryPanel = CreatePanel(frame)
        summaryPanel:SetPoint('TOPLEFT', intro, 'BOTTOMLEFT', 0, -GAP)
        summaryPanel:SetPoint('BOTTOMRIGHT', revertPanel, 'TOPRIGHT', 0, GAP)
        local summary = CreateText(summaryPanel, 11)
        summary:SetPoint('TOPLEFT', GAP + 2, -GAP - 2)
        summary:SetPoint('BOTTOMRIGHT', -GAP - 2, GAP + 2)
        summary:SetSpacing(6)
        frame.summary = summary
    end,
    refresh = function(frame)
        local lines = onboarding:DescribePending(wizard.pending)
        if #lines == 0 then
            lines = { L['Nothing to change, your current settings stay as they are.'] }
        end
        frame.summary:SetText('- ' .. table.concat(lines, '\n- '))
    end,
}

------------------------------------------------------------
-- Preview and choices

wizard.GetCurrentScale = function(self)
    local stored = data:GetData().uiScale
    if type(stored) == 'number' then
        return stored
    end
    return UIParent:GetScale()
end

-- One UI pixel is one screen pixel, or two on 4K screens where that would be tiny.
wizard.GetAutoScale = function(self)
    local _, screenHeight = GetPhysicalScreenSize()
    return 768 / screenHeight * (screenHeight >= 2160 and 2 or 1)
end

wizard.CreatePresetCard = function(self, parent, id, name, text)
    local card = CreatePanel(parent)
    card:SetHeight(PRESET_THUMB_WIDTH * presets.PICTURE_ASPECT + GAP * 2)
    card:EnableMouse(true)
    local thumb = card:CreateTexture(nil, 'ARTWORK')
    thumb:SetTexture(presets:GetPicture(id))
    thumb:SetSize(PRESET_THUMB_WIDTH, PRESET_THUMB_WIDTH * presets.PICTURE_ASPECT)
    thumb:SetPoint('LEFT', GAP, 0)
    local title = CreateText(card, 14, EXFrames.Theme.white)
    title:SetPoint('LEFT', thumb, 'RIGHT', PAD, 0)
    title:SetPoint('RIGHT', -GAP, 0)
    title:SetText(name)
    card.description = text
    card.UpdateBorder = function()
        local selected = wizard.presetID == id
        stage:SetOutline(card, selected and EXFrames.Theme.accent or card.hovered and EXFrames.Theme.gray or nil)
    end
    card:SetScript('OnEnter', function()
        card.hovered = true
        card:UpdateBorder()
    end)
    card:SetScript('OnLeave', function()
        card.hovered = false
        card:UpdateBorder()
    end)
    card:SetScript('OnMouseUp', function(_, button)
        if button == 'LeftButton' and card:IsMouseOver() then
            wizard.presetID = id
            wizard:RefreshPresets()
        end
    end)
    return card
end

wizard.RefreshPresets = function(self)
    local frame = self.pages.presets
    local isOwn = self.presetID == OWN_PRESET
    local keepsBars
    if isOwn then
        self.pending = nil
        self.presetView = 'picture'
    else
        self.pending = onboarding:NewPending('guided')
        self.cooldowns = nil
        presets:Apply(self.pending, self.presetID, self.presetHealer)
        self:UpdateContext()
        keepsBars = presets:KeepBars(self.pending, self.context)
    end
    local view = self.presetView
    for id, button in pairs(frame.views) do
        button:SetOptionData({ label = button.label, onClick = button.optionData.onClick,
            color = id == view and EXFrames.Theme.accentDark or nil })
        button:SetShown(not isOwn or id == 'picture')
    end
    for _, card in pairs(frame.cards) do
        card:UpdateBorder()
    end
    frame.healer:SetShown(not isOwn)
    frame.healer.suppressOnChange = true
    frame.healer:SetValue('value', self.presetHealer)
    frame.healer.suppressOnChange = nil
    frame.picture:SetShown(view == 'picture')
    frame.canvas:SetShown(view ~= 'picture')
    if view == 'picture' then
        frame.picture:SetTexture(presets:GetPicture(self.presetID))
    else
        local context = self.context
        local height = STAGE_WIDTH * presets.PICTURE_ASPECT
        local scale = math.min(STAGE_WIDTH / context.width, height / context.height)
        frame.canvas:SetSize(context.width * scale, context.height * scale)
        frame.canvas:Render(layout:Build(self.pending.choices, context, view), context, self:GetLook())
    end
    frame.description:SetText(frame.cards[self.presetID].description)
    frame.note:SetText(isOwn and L['Added as a new profile. Your current profile stays as it is.']
        or L['Spells, colors and resources follow your class. Sizes follow your screen.']
        .. (keepsBars and ' ' .. L['Your action bars stay visible while you are still learning spells.'] or ''))
    SetButtonText(self.doneButton, L['Adjust it first'])
    self.doneButton:SetShown(not isOwn)
end

wizard.UpdateContext = function(self)
    local pending = self.pending
    self.context = apply:GetContext(pending, pending.uiScale or self:GetCurrentScale(), self.cooldowns)
    local step = steps.LIST[self.stepIndex]
    self.context.step = step and step.id
    self.cooldowns = self.context.cooldowns
end

wizard.GetLook = function(self, override)
    local pending = self.pending
    local power = apply:GetPowerColor((UnitPowerType('player')))
    local class = RAID_CLASS_COLORS[select(2, UnitClass('player'))]
    local classResource = apply:GetClassResource()
    local look = {
        style = pending.style,
        healthColor = pending.choices.healthColor,
        barFill = pending.choices.barFill,
        gradientDirection = pending.choices.gradientDirection,
        font = pending.font,
        texture = pending.barTexture,
        powerColor = { power.r, power.g, power.b, 1 },
        pointColor = classResource and classResource.color or { class.r, class.g, class.b, 1 },
        portrait = pending.choices.portrait,
        healthText = pending.choices.healthText,
        powerBar = pending.choices.powerBar,
    }
    for key, value in pairs(override or {}) do
        look[key] = value
    end
    return stage:BuildLook(look)
end

-- Every choice goes through here so it can be undone. group: which group the preview should show.
wizard.Change = function(self, callback, group)
    table.insert(self.history, CopyTable(self.pending))
    if #self.history > MAX_HISTORY then
        table.remove(self.history, 1)
    end
    callback(self.pending)
    self.group = group or self.group
    self:RefreshGuide(true)
end

wizard.Undo = function(self)
    local previous = table.remove(self.history)
    if previous then
        self.pending = previous
        self.cooldowns = nil
        self:RefreshGuide(true)
    end
end

wizard.RefreshStage = function(self, flash)
    self.canvas:Render(layout:Build(self.pending.choices, self.context, self.group), self.context, self:GetLook(), flash)
end

wizard.RefreshToolbar = function(self)
    for group, button in pairs(self.groupButtons) do
        button:SetOptionData({ label = button.groupLabel, onClick = button.groupClick,
            color = group == self.group and EXFrames.Theme.accentDark or nil })
    end
    local id = self.canvas.selected
    self.hint:SetShown(id == nil)
    self.sizeRange:SetShown(id ~= nil)
    self.resetButton:SetShown(id ~= nil)
    if id then
        self.sizeRange:SetOptionData({ label = string.format(L['%s: size in %%'], layout:GetLabel(id)), min = 60,
            max = 160, step = 5 })
        self.sizeRange:SetState(Round((self.pending.choices.scaled[id] or 1) * 100))
        local choices = self.pending.choices
        SetButtonEnabled(self.resetButton, choices.moved[id] ~= nil or choices.scaled[id] ~= nil)
    end
end

wizard.RefreshGuide = function(self, flash)
    self:UpdateContext()
    self:RefreshStage(flash)
    self:RefreshToolbar()
    self:RefreshStep()
    SetButtonEnabled(self.undoButton, #self.history > 0)
end

wizard.RefreshStep = function(self)
    local page = self.stepPages[self.stepIndex]
    self.scroll:UpdateScrollChild(nil, page:GetHeight())
    page:Refresh()
    self.scroll:UpdateScrollChild(nil, page:GetHeight())
end

wizard.CreateStage = function(self, parent)
    local canvas = stage:CreateCanvas(parent, {
        interactive = true,
        shaped = true,
        texts = true,
        onSelect = function()
            wizard:RefreshToolbar()
        end,
        onMove = function(id, x, y)
            local fit = layout:GetFit(wizard.context)
            wizard:Change(function(pending)
                pending.choices.moved[id] = { x / fit, y / fit }
            end)
        end,
    })
    canvas:SetPoint('TOPLEFT')
    self.canvas = canvas

    local toolbar = CreateFrame('Frame', nil, parent)
    toolbar:SetPoint('TOPLEFT', canvas, 'BOTTOMLEFT', 0, -GAP)
    toolbar:SetSize(STAGE_WIDTH, TOOLBAR_HEIGHT)
    self.groupButtons = {}
    local previous
    for _, entry in ipairs({ { 'solo', L['Solo'] }, { 'party', L['Party'] }, { 'raid', L['Raid'] },
        { 'raid40', L['40 Players'] } }) do
        local group = entry[1]
        local click = function()
            wizard.group = group
            wizard:RefreshStage()
            wizard:RefreshToolbar()
        end
        local button = CreateButton(toolbar, entry[2], click, nil, 60)
        button.groupLabel, button.groupClick = entry[2], click
        if previous then
            button:SetPoint('LEFT', previous, 'RIGHT', 4, 0)
        else
            button:SetPoint('LEFT')
        end
        previous = button
        self.groupButtons[group] = button
    end
    self.hint = CreateText(toolbar, 11, EXFrames.Theme.textMuted)
    self.hint:SetPoint('LEFT', previous, 'RIGHT', PAD, 0)
    self.hint:SetPoint('RIGHT')
    self.hint:SetText(L['Drag anything to move it, click it to resize.'])

    self.resetButton = CreateButton(toolbar, L['Reset'], function()
        local id = canvas.selected
        wizard:Change(function(pending)
            pending.choices.moved[id] = nil
            pending.choices.scaled[id] = nil
        end)
    end, nil, 80)
    self.resetButton:SetPoint('RIGHT')
    local range = EXUI:GetModule('options-fields'):CreateRange()
    range:SetParent(toolbar)
    range:SetPoint('LEFT', previous, 'RIGHT', PAD, 0)
    range:SetPoint('RIGHT', self.resetButton, 'LEFT', -PAD, 0)
    range:SetOnChange(function(value)
        local id = canvas.selected
        wizard:Change(function(pending)
            pending.choices.scaled[id] = tonumber(value) / 100
        end)
    end)
    self.sizeRange = range

    local tip = CreatePanel(parent)
    tip:SetPoint('TOPLEFT', toolbar, 'BOTTOMLEFT', 0, -GAP)
    tip:SetWidth(STAGE_WIDTH)
    self.tipTitle = CreateText(tip, 12, EXFrames.Theme.accentLight)
    self.tipTitle:SetPoint('TOPLEFT', CARD_INSET, -CARD_INSET)
    self.tipText = CreateText(tip, 11)
    self.tipText:SetPoint('TOPLEFT', self.tipTitle, 'BOTTOMLEFT', 0, -6)
    self.tipText:SetWidth(STAGE_WIDTH - CARD_INSET * 2)
    self.tip = tip
end

-- The preview has the shape of the screen, up to the room above the tip.
wizard.SizeStage = function(self)
    local width, height = self.context.width, self.context.height
    local scale = math.min(STAGE_WIDTH / width, 400 / height)
    self.canvas:SetSize(width * scale, height * scale)
end

------------------------------------------------------------
-- Window and navigation

wizard.Create = function(self)
    local window = EXFrames:GetFrame('window-frame'):Create({
        size = WINDOW_SIZE,
        title = L['ExalityUI Setup'],
        onClose = function()
            wizard:OnClose()
        end,
    })
    window:DisableResize()
    self.window = window
    local container = window.container

    local header = CreateFrame('Frame', nil, container)
    header:SetPoint('TOPLEFT', PAD, -PAD)
    header:SetPoint('TOPRIGHT', -PAD, -PAD)
    header:SetHeight(40)
    local stepLabel = CreateText(header, 10, EXFrames.Theme.accentLight)
    stepLabel:SetPoint('TOPLEFT')
    local title = CreateText(header, 18, EXFrames.Theme.white)
    title:SetPoint('TOPLEFT', stepLabel, 'BOTTOMLEFT', 0, -4)
    local progress = CreateFrame('Frame', nil, header)
    progress:SetPoint('RIGHT')
    progress:SetSize(1, 24)
    self.progress = progress
    self.stepLabel = stepLabel
    self.title = title
    self.header = header
    self.dots = {}

    local nav = CreateFrame('Frame', nil, container)
    nav:SetPoint('BOTTOMLEFT', PAD, PAD)
    nav:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    nav:SetHeight(NAV_HEIGHT)
    self.nav = nav
    self.backButton = CreateButton(nav, L['Back'], function() wizard:Back() end, nil, 110)
    self.backButton:SetPoint('LEFT')
    self.nextButton = CreateButton(nav, L['Next'], function() wizard:Next() end, EXFrames.Theme.accentDark, 150)
    self.nextButton:SetPoint('RIGHT')
    self.doneButton = CreateButton(nav, L['Finish with these choices'], function()
        if wizard.pageID == 'presets' then
            wizard:UsePreset(1)
        else
            wizard:GoToStep(#steps.LIST, 1)
        end
    end, nil, 110)
    self.doneButton:SetPoint('RIGHT', self.nextButton, 'LEFT', -GAP, 0)
    self.undoButton = CreateButton(nav, L['Undo'], function() wizard:Undo() end, nil, 110)
    self.undoButton:SetPoint('LEFT', self.backButton, 'RIGHT', GAP, 0)

    local body = CreateFrame('Frame', nil, container)
    body:SetPoint('TOPLEFT', header, 'BOTTOMLEFT', 0, -PAD)
    body:SetPoint('TOPRIGHT', header, 'BOTTOMRIGHT', 0, -PAD)
    body:SetPoint('BOTTOM', nav, 'TOP', 0, PAD)
    body:SetClipsChildren(true)
    self.body = body
    self.container = container
end

wizard.CreateGuide = function(self)
    local guide = CreateFrame('Frame', nil, self.body)
    guide:SetAllPoints()
    self.guide = guide
    self:CreateStage(guide)
    local scroll = EXFrames:GetFrame('smooth-scroll-frame'):Create(guide)
    scroll:SetPoint('TOPLEFT', STAGE_WIDTH + PAD, 0)
    scroll:SetPoint('BOTTOMRIGHT')
    self.scroll = scroll
end

wizard.GetPage = function(self, id)
    local page = self.pages[id]
    if not page then
        page = CreateFrame('Frame', nil, self.body)
        page:SetPoint('TOP')
        page:SetPoint('BOTTOM')
        if PAGES[id].wide then
            page:SetAllPoints()
        else
            page:SetWidth(PAGE_WIDTH)
        end
        PAGES[id].build(page)
        self:CreatePageAnimations(page)
        self.pages[id] = page
    end
    return page
end

-- One clickable mark per step
wizard.UpdateDots = function(self, count, active)
    for index = #self.dots + 1, count do
        local dot = CreateFrame('Button', nil, self.progress)
        dot:SetSize(DOT_SIZE + 10, 24)
        local texture = dot:CreateTexture(nil, 'OVERLAY')
        texture:SetTexture(EXFrames.assets.textures.solidWhite)
        texture:SetSize(DOT_SIZE, DOT_SIZE)
        texture:SetPoint('CENTER')
        dot.texture = texture
        dot:SetScript('OnClick', function()
            if index ~= wizard.stepIndex then
                wizard:GoToStep(index, index > wizard.stepIndex and 1 or -1)
            end
        end)
        dot:SetScript('OnEnter', function()
            GameTooltip:SetOwner(dot, 'ANCHOR_BOTTOM')
            GameTooltip:SetText(steps.LIST[index].label())
            GameTooltip:Show()
        end)
        dot:SetScript('OnLeave', function()
            GameTooltip:Hide()
        end)
        self.dots[index] = dot
    end
    for index, dot in ipairs(self.dots) do
        dot:SetShown(index <= count)
        if index <= count then
            dot:ClearAllPoints()
            dot:SetPoint('RIGHT', self.progress, 'RIGHT', -(count - index) * (DOT_SIZE + 10), 0)
            local color = EXFrames.Theme.gray
            if index == active then
                color = EXFrames.Theme.accent
            elseif index < active then
                color = EXFrames.Theme.accentDark
            end
            dot.texture:SetVertexColor(unpack(color))
        end
    end
end

wizard.UpdateHeader = function(self)
    local onWelcome = self.pageID == 'welcome'
    local guided = self.pageID == nil
    self.nav:SetShown(not onWelcome)
    self.body:SetPoint('BOTTOM', onWelcome and self.container or self.nav, onWelcome and 'BOTTOM' or 'TOP', 0, PAD)
    self.undoButton:SetShown(guided)
    if not guided then
        self.title:SetText(PAGES[self.pageID].title())
        self.stepLabel:SetText(L['FIRST TIME SETUP'])
        self:UpdateDots(0, 0)
        self.doneButton:SetShown(self.pageID == 'presets' and self.presetID ~= OWN_PRESET)
        SetButtonText(self.nextButton, self.pageID == 'presets' and L['Use this UI'] or L['Finish & Reload'])
        return
    end
    local step, count = steps.LIST[self.stepIndex], #steps.LIST
    self.title:SetText(step.title())
    self.stepLabel:SetText(string.format(L['STEP %d OF %d'], self.stepIndex, count) .. ': ' .. step.label())
    self:UpdateDots(count, self.stepIndex)
    SetButtonText(self.doneButton, L['Finish with these choices'])
    self.doneButton:SetShown(self.stepIndex < count - 1)
    SetButtonText(self.nextButton, self.stepIndex == count and L['Finish & Reload'] or L['Next'])
end

local function AddTranslation(group, order, xOff, duration)
    local anim = group:CreateAnimation('Translation')
    anim:SetOrder(order)
    anim:SetOffset(xOff, 0)
    anim:SetDuration(duration)
    anim:SetSmoothing('OUT')
    return anim
end

local function AddAlpha(group, order, from, to, duration)
    local anim = group:CreateAnimation('Alpha')
    anim:SetOrder(order)
    anim:SetFromAlpha(from)
    anim:SetToAlpha(to)
    anim:SetDuration(duration)
    anim:SetSmoothing('OUT')
    return anim
end

wizard.CreatePageAnimations = function(self, page)
    local slideIn = page:CreateAnimationGroup()
    page.slideInStart = AddTranslation(slideIn, 1, 0, 0)
    page.slideInMove = AddTranslation(slideIn, 2, 0, SLIDE_IN_DURATION)
    AddAlpha(slideIn, 1, 0, 0, 0)
    AddAlpha(slideIn, 2, 0, 1, SLIDE_IN_DURATION)
    page.slideIn = slideIn

    local slideOut = page:CreateAnimationGroup()
    page.slideOutMove = AddTranslation(slideOut, 1, 0, SLIDE_OUT_DURATION)
    AddAlpha(slideOut, 1, 1, 0, SLIDE_OUT_DURATION)
    slideOut:SetToFinalAlpha(true)
    slideOut:SetScript('OnFinished', function()
        page:Hide()
        page:SetAlpha(1)
    end)
    page.slideOut = slideOut
end

-- Shows one page and slides out the one that was visible.
wizard.SwitchTo = function(self, page, direction)
    local previous = self.page
    if previous and previous ~= page then
        previous.slideIn:Stop()
        if direction and previous:IsVisible() then
            previous.slideOutMove:SetOffset(-direction * SLIDE_OFFSET, 0)
            previous.slideOut:Play()
        else
            previous:Hide()
        end
    end
    self.page = page
    page.slideOut:Stop()
    page.slideIn:Stop()
    page:SetAlpha(1)
    page:Show()
    if direction and previous ~= page then
        page.slideInStart:SetOffset(direction * SLIDE_OFFSET, 0)
        page.slideInMove:SetOffset(-direction * SLIDE_OFFSET, 0)
        page.slideIn:Play()
    end
end

wizard.ShowPage = function(self, id, direction)
    self.pageID = id
    self.stepIndex = 0
    if self.guide then
        self.guide:Hide()
    end
    local page = self:GetPage(id)
    self:SwitchTo(page, direction)
    PAGES[id].refresh(page)
    self:UpdateHeader()
end

wizard.GoToStep = function(self, index, direction)
    self.presetStep = nil
    if not self.guide then
        self:CreateGuide()
    end
    local page = self.stepPages[index]
    if not page then
        page = steps:CreatePage(self.scroll.child, index)
        self:CreatePageAnimations(page)
        self.stepPages[index] = page
    end
    if not self.guide:IsShown() or self.pageID then
        self.guide:Show()
    end
    self.pageID = nil
    self.stepIndex = index
    local step = steps.LIST[index]
    self.group = step.group or 'solo'
    if step.id == 'layout' and self.pending.choices.layout == 'healer' then
        self.group = 'party'
    end
    self.canvas.selected = nil
    self:SwitchTo(page, direction)
    self:UpdateHeader()
    self:UpdateContext()
    self:SizeStage()
    self:RefreshGuide(false)
    self.scroll:SetVerticalScroll(0)
    self.tipTitle:SetText(step.tip())
    self.tipText:SetText(step.tipText())
    self.tip:SetHeight(CARD_INSET * 2 + 6 + self.tipTitle:GetStringHeight() + self.tipText:GetStringHeight())
end

-- step: where the guided setup continues with the answers of the preset. Back leads to the presets again until
-- something was changed.
wizard.UsePreset = function(self, step)
    if self.presetID == OWN_PRESET then
        onboarding:ApplyPreset()
        return
    end
    self.history = {}
    self.fromPresets = true
    self:GoToStep(step, 1)
    self.presetStep = step
end

wizard.StartMode = function(self, mode)
    self.presetStep = nil
    self.fromPresets = false
    self.pending = onboarding:NewPending(mode)
    self.history = {}
    self.cooldowns = nil
    if mode == 'minimal' then
        self:ShowPage('finish', 1)
        return
    end
    self:GoToStep(1, 1)
end

wizard.Next = function(self)
    if self.pageID == 'presets' then
        self:UsePreset(#steps.LIST)
        return
    end
    if self.pageID == 'finish' or self.stepIndex == #steps.LIST then
        self:Finish()
        return
    end
    self:GoToStep(self.stepIndex + 1, 1)
end

wizard.Back = function(self)
    if not self.pageID and (self.stepIndex == self.presetStep and #self.history == 0
        or self.stepIndex == 1 and self.fromPresets) then
        self:ShowPage('presets', -1)
        return
    end
    if self.stepIndex <= 1 then
        self.pending = nil
        self:ShowPage('welcome', -1)
        return
    end
    self:GoToStep(self.stepIndex - 1, -1)
end

wizard.Finish = function(self)
    if InCombatLockdown() then
        EXUI.utils.printOut(L['You cannot finish the setup during combat.'])
        return
    end
    onboarding:ApplyPending(self.pending, self.pending.choices and self.context)
    self.finished = true
    self.window:HideWindow()
    onboarding:Reload()
end

wizard.Skip = function(self)
    self.finished = true
    onboarding:MarkDone()
    self.window:HideWindow()
    EXUI.utils.printOut(L['Setup skipped. Type /exui setup to run it any time.'])
end

wizard.OnClose = function(self)
    if not self.finished then
        onboarding:MarkDone()
        EXUI.utils.printOut(L['Setup closed. Type /exui setup to run it any time.'])
    end
    self.finished = true
    self.pending = nil
end

wizard.IsShown = function(self)
    return self.window ~= nil and self.window:IsShown()
end

wizard.Show = function(self)
    if not self.window then
        self:Create()
    end
    self.finished = false
    self.pending = nil
    self.presetStep = nil
    self.fromPresets = false
    self.presetHealer = false
    self.presetID = presets:List()[1].id
    self.presetView = 'picture'
    self.window:SetScale(math.min(1, UIParent:GetWidth() * 0.96 / WINDOW_SIZE[1], UIParent:GetHeight() * 0.96 / WINDOW_SIZE[2]))
    self.window:ShowWindow()
    self:ShowPage('welcome')
end
