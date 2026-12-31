---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local LSM = LibStub('LibSharedMedia-3.0')

---@class EXUIData
local data = EXUI:GetModule('data')

local L = EXUI.L

---@class EXUIOnboarding
local onboarding = EXUI:GetModule('onboarding')

---@class EXUIOnboardingFeatures
local features = EXUI:GetModule('onboarding-features')

---@class EXUIOnboardingLayout
local layout = EXUI:GetModule('onboarding-layout')

---@class EXUIOnboardingApply
local apply = EXUI:GetModule('onboarding-apply')

---@class EXUIOnboardingStage
local stage = EXUI:GetModule('onboarding-stage')

---@class EXUIStyles
local styles = EXUI:GetModule('styles')

---@class EXUIStylesTypography
local typography = EXUI:GetModule('styles-typography')

---@class EXUIOnboardingWizard
local wizard = EXUI:GetModule('onboarding-wizard')

-- The questions of the guided setup. Each step is a column of controls that write to wizard.pending.
---@class EXUIOnboardingSteps
local steps = EXUI:GetModule('onboarding-steps')

local GAP = 8
local CHIP_HEIGHT = 28
local CHIP_PAD = 11
local CARD_PAD = 5
local SPELL_SIZE = 36
local SUMMARY_ROW = 28
local KEEP = '__keep'
local ZOOM = { zoom = 2.3, focusY = -0.17 }
local ZOOM_PLAYER = { zoom = 2.3, focusX = -0.17, focusY = -0.17 }
local ZOOM_TARGET = { zoom = 2.3, focusX = 0.17, focusY = -0.13 }

local function CreateText(parent, size, color)
    local text = parent:CreateFontString(nil, 'OVERLAY')
    text:SetFont(EXFrames.assets.font.default(), size, 'OUTLINE')
    text:SetJustifyH('LEFT')
    text:SetWordWrap(true)
    text:SetTextColor(unpack(color or EXFrames.Theme.text))
    return text
end

local function choices()
    return wizard.pending.choices
end

-- patch: values, or a function
local function matches(patch)
    if type(patch) == 'function' then
        return patch()
    end
    for key, value in pairs(patch) do
        if choices()[key] ~= value then
            return false
        end
    end
    return true
end

local function applyPatch(patch)
    return function(pending)
        for key, value in pairs(patch) do
            pending.choices[key] = value
        end
    end
end

------------------------------------------------------------
-- Controls. Each has Refresh(width), sets its own height and is skipped while shown() is false.

local builder = {}
builder.__index = builder

function builder:Add(frame, shown)
    frame.shownWhen = shown
    table.insert(self.controls, frame)
    return frame
end

function builder:Text(text, shown, size, color)
    local frame = CreateFrame('Frame', nil, self.page)
    local label = CreateText(frame, size or 11, color or EXFrames.Theme.text)
    label:SetPoint('TOPLEFT')
    frame.Refresh = function(_, width)
        label:SetWidth(width)
        label:SetText(type(text) == 'function' and text() or text)
        frame:SetHeight(label:GetStringHeight())
    end
    return self:Add(frame, shown)
end

function builder:Heading(text, shown)
    return self:Text(text, shown, 13, EXFrames.Theme.white)
end

-- options: list or function, each { label, selected(), click() }
function builder:Chips(options, shown)
    local frame = CreateFrame('Frame', nil, self.page)
    frame.chips = {}
    frame.Refresh = function(_, width)
        local list = type(options) == 'function' and options() or options
        local x, y = 0, 0
        for index, option in ipairs(list) do
            local chip = frame.chips[index]
            if not chip then
                chip = EXFrames:GetFrame('simple-button'):Create(frame)
                chip:SetHeight(CHIP_HEIGHT)
                frame.chips[index] = chip
            end
            chip:SetOptionData({ label = option.label, onClick = option.click,
                color = option.selected() and EXFrames.Theme.accentDark or nil })
            local chipWidth = math.ceil(chip.text:GetStringWidth()) + CHIP_PAD * 2
            if x > 0 and x + chipWidth > width then
                x, y = 0, y + CHIP_HEIGHT + 5
            end
            chip:SetWidth(math.min(chipWidth, width))
            chip:ClearAllPoints()
            chip:SetPoint('TOPLEFT', x, -y)
            chip:Show()
            x = x + chipWidth + 5
        end
        for index = #list + 1, #frame.chips do
            frame.chips[index]:Hide()
        end
        frame:SetHeight(y + CHIP_HEIGHT)
    end
    return self:Add(frame, shown)
end

-- entries: { patch, label }
function builder:Choice(entries, shown, group)
    local options = {}
    for _, entry in ipairs(entries) do
        table.insert(options, {
            label = entry[2],
            selected = function()
                return matches(entry[1])
            end,
            click = function()
                wizard:Change(applyPatch(entry[1]), group)
            end,
        })
    end
    return self:Chips(options, shown)
end

-- entries: { label, get(pending), set(pending, value) }
function builder:Toggles(entries, shown)
    local options = {}
    for _, entry in ipairs(entries) do
        table.insert(options, {
            label = entry[1],
            selected = function()
                return entry[2](wizard.pending)
            end,
            click = function()
                local value = not entry[2](wizard.pending)
                wizard:Change(function(pending)
                    entry[3](pending, value)
                end)
            end,
        })
    end
    return self:Chips(options, shown)
end

-- Labels that depend on the character are functions.
local function textOf(value)
    return type(value) == 'function' and value() or value
end

local function createCard(parent, option, canvasOptions)
    local card = EXFrames:GetFrame('panel-frame'):Create()
    card:SetParent(parent)
    card:SetSubtleChrome()
    card:EnableMouse(true)
    local canvas = stage:CreateCanvas(card, canvasOptions or {})
    canvas:SetPoint('TOPLEFT', CARD_PAD, -CARD_PAD)
    local label = CreateText(card, 12, EXFrames.Theme.white)
    label:SetPoint('TOPLEFT', canvas, 'BOTTOMLEFT', 2, -5)
    local description
    if option.description then
        description = CreateText(card, 10)
        description:SetPoint('TOPLEFT', label, 'BOTTOMLEFT', 0, -3)
        description:SetText(option.description)
    end
    card:SetScript('OnMouseUp', function(_, button)
        if button == 'LeftButton' and card:IsMouseOver() then
            option.click()
        end
    end)
    card:SetScript('OnEnter', function()
        card.hovered = true
        card:UpdateBorder()
    end)
    card:SetScript('OnLeave', function()
        card.hovered = false
        card:UpdateBorder()
    end)
    card.UpdateBorder = function()
        stage:SetOutline(card, card.selected and EXFrames.Theme.accent or card.hovered and EXFrames.Theme.gray or nil)
    end
    card.SetCardWidth = function(_, width, aspect)
        card:SetWidth(width)
        label:SetText(textOf(option.label))
        canvas:SetSize(width - CARD_PAD * 2, (width - CARD_PAD * 2) * aspect)
        label:SetWidth(width - CARD_PAD * 2 - 4)
        local height = CARD_PAD * 2 + canvas:GetHeight() + 5 + label:GetStringHeight()
        if description then
            description:SetWidth(width - CARD_PAD * 2 - 4)
            height = height + 3 + description:GetStringHeight()
        end
        return height
    end
    card.canvas = canvas
    return card
end

-- options: { label, description, selected(), click(), draw() -> pieces, context, look }
function builder:Cards(options, shown, canvasOptions, columns)
    columns = columns or 2
    local frame = CreateFrame('Frame', nil, self.page)
    local cards = {}
    for index, option in ipairs(options) do
        cards[index] = createCard(frame, option, canvasOptions)
    end
    frame.Refresh = function(_, width)
        local cardWidth = (width - (columns - 1) * GAP) / columns
        local y = 0
        for first = 1, #cards, columns do
            local rowHeight = 0
            for index = first, math.min(first + columns - 1, #cards) do
                local card, option = cards[index], options[index]
                local pieces, context, look = option.draw()
                rowHeight = math.max(rowHeight, card:SetCardWidth(cardWidth, context.height / context.width))
                card:ClearAllPoints()
                card:SetPoint('TOPLEFT', (index - first) * (cardWidth + GAP), -y)
                card.canvas:Render(pieces, context, look or wizard:GetLook())
                card.selected = option.selected()
                card:UpdateBorder()
            end
            for index = first, math.min(first + columns - 1, #cards) do
                cards[index]:SetHeight(rowHeight)
            end
            y = y + rowHeight + GAP
        end
        frame:SetHeight(math.max(1, y - GAP))
    end
    return self:Add(frame, shown)
end

-- Cards that show the whole screen with the patch applied. entries: { patch, label, description }
function builder:LayoutCards(entries, options)
    options = options or {}
    local list = {}
    for _, entry in ipairs(entries) do
        local patch = entry[1]
        table.insert(list, {
            label = entry[2],
            description = entry[3],
            selected = function()
                return matches(entry.match or patch)
            end,
            click = function()
                wizard:Change(function(pending)
                    applyPatch(patch)(pending)
                    if options.reset then
                        pending.choices.moved, pending.choices.scaled = {}, {}
                    end
                end, entry.group or options.group)
            end,
            draw = function()
                local preview = CopyTable(choices())
                for key, value in pairs(patch) do
                    preview[key] = value
                end
                if options.reset then
                    preview.moved, preview.scaled = {}, {}
                end
                return layout:Build(preview, wizard.context, entry.group or options.group or 'solo'), wizard.context,
                    wizard:GetLook({ portrait = preview.portrait })
            end,
        })
    end
    return self:Cards(list, options.shown, options.canvas)
end

-- get(pending), set(pending, value)
function builder:Range(option, get, set, shown)
    local range = EXUI:GetModule('options-fields'):CreateRange()
    range:SetParent(self.page)
    range:SetOptionData(option)
    range:SetHeight(40)
    range:SetOnChange(function(value)
        wizard:Change(function(pending)
            set(pending, tonumber(value))
        end)
    end)
    range.Refresh = function()
        range:SetState(get(wizard.pending))
    end
    return self:Add(range, shown)
end

function builder:Dropdown(label, getOptions, get, set, shown)
    local dropdown = EXFrames:GetFrame('dropdown'):Create({ label = label, height = 40 }, self.page)
    dropdown.onChange = function(value)
        if value ~= get(wizard.pending) then
            wizard:Change(function(pending)
                set(pending, value)
            end)
        end
    end
    dropdown.Refresh = function()
        dropdown:SetOptions(getOptions())
        dropdown:SetValue('value', get(wizard.pending))
    end
    return self:Add(dropdown, shown)
end

-- Spells from the action bars to pick cooldowns from
function builder:Spells(shown)
    local frame = CreateFrame('Frame', nil, self.page)
    local buttons = {}
    frame.Refresh = function(_, width)
        local spells = wizard.context.cooldowns.spells or {}
        local perRow = math.max(1, math.floor((width + 4) / (SPELL_SIZE + 4)))
        for index, spell in ipairs(spells) do
            local button = buttons[index]
            if not button then
                button = CreateFrame('Button', nil, frame)
                button:SetSize(SPELL_SIZE, SPELL_SIZE)
                button.back = button:CreateTexture(nil, 'BACKGROUND')
                button.back:SetAllPoints()
                button.icon = button:CreateTexture(nil, 'ARTWORK')
                button.icon:SetPoint('TOPLEFT', 2, -2)
                button.icon:SetPoint('BOTTOMRIGHT', -2, 2)
                button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                button:SetScript('OnEnter', function()
                    GameTooltip:SetOwner(button, 'ANCHOR_RIGHT')
                    GameTooltip:SetText(button.spell.name)
                    GameTooltip:Show()
                end)
                button:SetScript('OnLeave', function()
                    GameTooltip:Hide()
                end)
                button:SetScript('OnClick', function()
                    local spellID = button.spell.spellID
                    wizard.cooldowns = nil
                    wizard:Change(function(pending)
                        pending.spells[spellID] = not pending.spells[spellID]
                    end)
                end)
                buttons[index] = button
            end
            local picked = wizard.pending.spells[spell.spellID]
            button.spell = spell
            button.icon:SetTexture(spell.icon)
            button.icon:SetDesaturated(not picked)
            button.icon:SetAlpha(picked and 1 or 0.45)
            button.back:SetColorTexture(unpack(picked and EXFrames.Theme.accent or EXFrames.Theme.border))
            button:SetPoint('TOPLEFT', (index - 1) % perRow * (SPELL_SIZE + 4),
                -math.floor((index - 1) / perRow) * (SPELL_SIZE + 4))
            button:Show()
        end
        for index = #spells + 1, #buttons do
            buttons[index]:Hide()
        end
        frame:SetHeight(math.max(1, math.ceil(#spells / perRow) * (SPELL_SIZE + 4)))
    end
    return self:Add(frame, shown)
end

------------------------------------------------------------
-- Helpers for the steps

local function hasFeature(id)
    return function()
        return wizard.pending.features[id] == true
    end
end

local function featureToggles(ids)
    local entries = {}
    for _, id in ipairs(ids) do
        local entry = features:Get(id)
        if entry then
            table.insert(entries, {
                entry.label,
                function(pending) return pending.features[id] == true end,
                function(pending, value) pending.features[id] = value end,
            })
        end
    end
    return entries
end

local function choiceToggle(key, label)
    return {
        label,
        function(pending) return pending.choices[key] == true end,
        function(pending, value) pending.choices[key] = value end,
    }
end

-- Whether ExalityUI or the game draws something
local function ownerChips(B, id)
    local options = {}
    for _, value in ipairs({ true, false }) do
        table.insert(options, {
            label = value and 'ExalityUI' or L['Keep Blizzard\'s'],
            selected = function()
                return wizard.pending.features[id] == value
            end,
            click = function()
                wizard:Change(function(pending)
                    pending.features[id] = value
                end)
            end,
        })
    end
    B:Chips(options)
end

local function sampleCards(entries, target)
    local options = {}
    for _, entry in ipairs(entries) do
        table.insert(options, {
            label = entry[2],
            selected = function()
                return target.get(wizard.pending) == entry[1]
            end,
            click = function()
                wizard:Change(function(pending)
                    target.set(pending, entry[1])
                end)
            end,
            draw = function()
                local pieces, context = stage:GetSample()
                return pieces, context, wizard:GetLook({ [target.look] = entry[1] })
            end,
        })
    end
    return options
end

local function mediaOptions(kind)
    local options = { [KEEP] = { label = L['Default'], order = 0 } }
    local names = {}
    for _, name in ipairs(LSM:List(kind) or {}) do
        table.insert(names, name)
    end
    table.sort(names)
    for index, name in ipairs(names) do
        options[name] = { label = name, order = index }
    end
    return options
end

local function mediaDropdown(B, label, kind, key)
    B:Dropdown(label, function()
        return mediaOptions(kind)
    end, function(pending)
        return pending[key] or KEEP
    end, function(pending, value)
        pending[key] = value ~= KEEP and value or nil
    end)
end

local WINDOWS = { 'bags', 'characterFrame', 'talents', 'questLog', 'merchant', 'lootWindow', 'lootRolls' }

local function setWindows(value)
    return function()
        wizard:Change(function(pending)
            for _, id in ipairs(WINDOWS) do
                if pending.features[id] ~= nil then
                    pending.features[id] = value
                end
            end
        end)
    end
end

local function countWindows(pending)
    local enabled, total = 0, 0
    for _, id in ipairs(WINDOWS) do
        if pending.features[id] ~= nil then
            total = total + 1
            enabled = enabled + (pending.features[id] and 1 or 0)
        end
    end
    return enabled, total
end

------------------------------------------------------------
-- The steps

local LAYOUTS, FRAMES, PARTY, BARS, COOLDOWNS, RESOURCES, CLASS_RESOURCES, MINIMAPS, SHAPES, PLATE_COLORS, PLATE_NOTES

local function defineChoices()
    local presets = layout.PRESETS
    LAYOUTS = {
        { presets.cooldowns, L['Cooldowns'], L['Cooldowns near your character, action bars out of the way'],
            match = { layout = 'cooldowns' } },
        { presets.bars, L['Action Bars'], L['Your bars in the middle, always in view'], match = { layout = 'bars' } },
        { presets.classic, L['Classic'], L['Frames in the corner, bars at the bottom'], match = { layout = 'classic' } },
        { presets.healer, L['Healer'], L['Group frames in the middle'], match = { layout = 'healer' }, group = 'party' },
    }
    FRAMES = {
        { { frames = 'beside' }, L['Beside the middle'] },
        { { frames = 'below' }, L['Under the middle'] },
        { { frames = 'wide' }, L['Out to the sides'] },
        { { frames = 'corner' }, L['Top corner'] },
    }
    PARTY = {
        { { group = 'left' }, L['List on the left'] },
        { { group = 'center' }, L['Row in the middle'] },
    }
    BARS = {
        { { bars = 'stack' }, L['Rows'] },
        { { bars = 'blocks' }, L['Blocks'] },
        { { bars = 'sides' }, L['Two rows and side bars'] },
    }
    COOLDOWNS = {
        { { cooldowns = 'full' }, L['Everything'], L['Main, utility and tracked buffs'] },
        { { cooldowns = 'two' }, L['Two rows'], L['Main and utility'] },
        { { cooldowns = 'essential' }, L['Main only'] },
        { { cooldowns = 'off' }, L['None'] },
    }
    local function resourceLabel(text, class)
        return function()
            local power, classResource = apply:GetResourceNames()
            return string.format(text, class and classResource or power, classResource)
        end
    end
    local underFrame = { { resource = 'frame' }, resourceLabel(L['%s under your frame']) }
    local noResource = { { resource = 'off' }, L['None'] }
    RESOURCES = {
        { { resource = 'bar' }, resourceLabel('%s'), match = function()
            local resource = choices().resource
            return resource == 'bar' or resource == 'points' or resource == 'class'
        end },
        underFrame,
        noResource,
    }
    CLASS_RESOURCES = {
        { { resource = 'points' }, resourceLabel(L['%s and %s']) },
        { { resource = 'class' }, resourceLabel(L['%s only'], true), L['Characters without a class resource still get their bar.'] },
        { { resource = 'bar' }, resourceLabel(L['%s only']) },
        underFrame,
        noResource,
    }
    MINIMAPS = {
        { { minimap = 'square' }, L['Square'] },
        { { minimap = 'round' }, L['Rounded'] },
        { { minimap = 'circle' }, L['Circle'] },
    }
    SHAPES = {
        { styles.NONE, L['Square'] },
        { 'round-6', L['Rounded'] },
        { 'round-10', L['Very rounded'] },
        { 'cut-6', L['Cut corners'] },
    }
    PLATE_COLORS = {
        { { plateColor = 'threat' }, L['By threat'] },
        { { plateColor = 'health' }, L['By health'] },
        { { plateColor = 'single' }, L['One color'] },
    }
    PLATE_NOTES = {
        threat = L['Shows who has aggro. Bosses, elites and casters get their own colors.'],
        health = L['Green to red as the enemy loses health.'],
        single = L['Always red, yellow for neutral enemies.'],
    }
end

-- Depends on the specialization, which can change between two runs of the setup.
local function hasClassResource()
    return apply:GetClassResource() ~= nil
end

-- The label of the picked entry
local function picked(entries)
    for _, entry in ipairs(entries) do
        if matches(entry.match or entry[1]) then
            return textOf(entry[2])
        end
    end
end

local function joined(ids)
    local labels = {}
    for _, id in ipairs(ids) do
        local entry = features:Get(id)
        if entry and wizard.pending.features[id] then
            table.insert(labels, entry.label)
        end
    end
    return #labels > 0 and table.concat(labels, ', ') or L['None']
end

local EXTRAS = { 'objectiveTracker', 'raidTools', 'mythicPlusTimer', 'notifications' }

local SCALE_KEEP, SCALE_AUTO, SCALE_CUSTOM = 'keep', 'auto', 'custom'

local function scaleMode(pending)
    return pending.scaleMode or SCALE_KEEP
end

steps.LIST = {
    {
        id = 'layout',
        label = function() return L['Layout'] end,
        title = function() return L['What goes in the middle?'] end,
        tip = function() return L['Everything can move'] end,
        tipText = function() return L['Drag things on this small screen, or later on the real one: type /exui and press Edit Mode.'] end,
        summary = function() return picked(LAYOUTS) end,
        build = function(B)
            B:Text(L['Pick the one closest to how you play. It is the starting point for the next steps.'])
            B:LayoutCards(LAYOUTS, { reset = true })
        end,
    },
    {
        id = 'look',
        label = function() return L['Look'] end,
        title = function() return L['How should it look?'] end,
        tip = function() return L['Styles are shared'] end,
        tipText = function() return L['One style covers frames, bars and icons. Add your own on the Styles page, or give a single frame a different one.'] end,
        summary = function()
            local style = styles:Get(wizard.pending.style)
            return (style and style.name or L['Square']) .. ', '
                .. (choices().healthColor == 'dark' and L['Dark'] or L['Class Color'])
                .. (choices().barFill == 'gradient' and ', ' .. L['Gradient'] or '')
        end,
        build = function(B)
            B:Heading(L['Shape'])
            B:Cards(sampleCards(SHAPES, {
                look = 'style',
                get = function(pending) return pending.style end,
                set = function(pending, value) pending.style = value end,
            }), nil, { shaped = true })
            B:Heading(L['Health color'])
            B:Cards(sampleCards({ { 'class', L['Class Color'] }, { 'dark', L['Dark'] } }, {
                look = 'healthColor',
                get = function(pending) return pending.choices.healthColor end,
                set = function(pending, value) pending.choices.healthColor = value end,
            }), nil, { shaped = true })
            B:Heading(L['Bar Fill'])
            B:Cards(sampleCards({ { 'solid', L['Solid'] }, { 'gradient', L['Gradient'] } }, {
                look = 'barFill',
                get = function(pending) return pending.choices.barFill end,
                set = function(pending, value) pending.choices.barFill = value end,
            }), nil, { shaped = true })
            B:Dropdown(L['Direction'], function()
                local options = {}
                for key, direction in pairs(EXUI.barGradient:GetDirections()) do
                    options[key] = { label = L[direction.label], order = direction.order }
                end
                return options
            end, function(pending)
                return pending.choices.gradientDirection
            end, function(pending, value)
                pending.choices.gradientDirection = value
            end, function()
                return choices().barFill == 'gradient'
            end)
            B:Range({ label = L['Size of everything in %'], min = 80,
                max = layout:GetMaxSize(GetPhysicalScreenSize()) * 100, step = 5 }, function(pending)
                return Round(pending.choices.size * 100)
            end, function(pending, value)
                pending.choices.size = value / 100
            end)
            mediaDropdown(B, L['Font'], typography.KIND_FONT, 'font')
            mediaDropdown(B, L['Bar Texture'], typography.KIND_BAR_TEXTURE, 'barTexture')
            B:Toggles(featureToggles({ 'replaceFonts', 'skins' }))
            B:Dropdown(L['UI Scale'], function()
                return {
                    [SCALE_AUTO] = { label = string.format(L['Auto (pixel perfect, %.3f)'], wizard:GetAutoScale()), order = 1 },
                    [SCALE_KEEP] = { label = string.format(L['Keep current (%.3f)'], wizard:GetCurrentScale()), order = 2 },
                    [SCALE_CUSTOM] = { label = L['Custom'], order = 3 },
                }
            end, scaleMode, function(pending, value)
                pending.scaleMode = value
                if value == SCALE_AUTO then
                    pending.uiScale = wizard:GetAutoScale()
                elseif value == SCALE_KEEP then
                    pending.uiScale = nil
                else
                    pending.uiScale = math.floor(wizard:GetCurrentScale() * 1000 + 0.5) / 1000
                end
            end)
            B:Range({ label = L['Custom Scale'], min = 0.3, max = 1, step = 0.001 }, function(pending)
                return pending.uiScale
            end, function(pending, value)
                pending.uiScale = value
            end, function()
                return scaleMode(wizard.pending) == SCALE_CUSTOM
            end)
        end,
    },
    {
        id = 'frames',
        label = function() return L['Unit Frames'] end,
        title = function() return L['Where do your unit frames go?'] end,
        tip = function() return L['Frames hold more than health'] end,
        tipText = function() return L['Portraits, custom texts, buffs and cast bars are set for each frame on the Unit Frames page.'] end,
        summary = function()
            return wizard.pending.features.unitFrames and picked(FRAMES) or L['Keep Blizzard\'s']
        end,
        build = function(B)
            local on = hasFeature('unitFrames')
            ownerChips(B, 'unitFrames')
            B:LayoutCards(FRAMES, { shown = on })
            B:Heading(L['Size'], on)
            B:Choice({ { { frameSize = 'small' }, L['Small'] }, { { frameSize = 'medium' }, L['Medium'] },
                { { frameSize = 'large' }, L['Large'] } }, on)
            B:Heading(L['Your cast bar'], on)
            B:Choice({ { { castbar = 'center' }, L['In the middle'] }, { { castbar = 'frame' }, L['On your frame'] } }, on)
            B:Heading(L['Frames to replace'], on)
            local units = {}
            for _, entry in ipairs(features:GetUnits()) do
                table.insert(units, {
                    entry.label,
                    function(pending) return pending.units[entry.unit] == true end,
                    function(pending, value) pending.units[entry.unit] = value end,
                })
            end
            B:Toggles(units, on)
        end,
    },
    {
        id = 'details',
        label = function() return L['Frame Details'] end,
        title = function() return L['What do your frames show?'] end,
        tip = function() return L['Custom texts'] end,
        tipText = function() return L['Any text can go on a frame: names, levels, absorbs and more. Add them under Custom Texts on the page of each unit.'] end,
        summary = function()
            if not wizard.pending.features.unitFrames then
                return L['Keep Blizzard\'s']
            end
            local parts = {}
            if choices().portrait then
                table.insert(parts, L['Portrait'])
            end
            if choices().healthText ~= 'none' then
                table.insert(parts, L['Health text'])
            end
            if choices().powerBar then
                table.insert(parts, L['Power bar'])
            end
            return #parts > 0 and table.concat(parts, ', ') or L['None']
        end,
        build = function(B)
            local on = hasFeature('unitFrames')
            B:Text(L['Unit frames are off, so there is nothing to choose here.'], function()
                return not on()
            end)
            B:Heading(L['Portrait'], on)
            B:LayoutCards({ { { portrait = false }, L['None'] }, { { portrait = true }, L['Next to the frame'] } },
                { shown = on, canvas = ZOOM_PLAYER })
            B:Heading(L['Health text'], on)
            B:Choice({ { { healthText = 'percent' }, L['Percent'] }, { { healthText = 'amount' }, L['Amount'] },
                { { healthText = 'both' }, L['Both'] }, { { healthText = 'none' }, L['None'] } }, on)
            B:Heading(L['Power bar'], on)
            B:Choice({ { { powerBar = true }, L['Show'] }, { { powerBar = false }, L['Hide'] } }, on)
        end,
    },
    {
        id = 'groups',
        label = function() return L['Group Frames'] end,
        title = function() return L['And your group?'] end,
        group = 'party',
        tip = function() return L['Try it without a group'] end,
        tipText = function() return L['The Preview button on the Party and Raid pages shows sample players, so you can set them up alone.'] end,
        summary = function()
            return wizard.pending.features.unitFrames and picked(PARTY) or L['Keep Blizzard\'s']
        end,
        build = function(B)
            local on = hasFeature('unitFrames')
            B:Text(L['Unit frames are off, so the game draws your group.'], function()
                return not on()
            end)
            B:Heading(L['Party'], on)
            B:LayoutCards(PARTY, { shown = on, group = 'party' })
            B:Heading(L['Raid'], on)
            B:LayoutCards({ { { raid = 'columns' }, L['Groups as columns'] }, { { raid = 'rows' }, L['Groups as rows'] } },
                { shown = on, group = 'raid' })
        end,
    },
    {
        id = 'bars',
        label = function() return L['Action Bars'] end,
        title = function() return L['How many action bars?'] end,
        tip = function() return L['Quick keybinds'] end,
        tipText = function() return L['In keybind mode you hover a button and press a key. Each bar can also have its own size, look and visibility.'] end,
        summary = function()
            return wizard.pending.features.actionBars and string.format('%d, %s', choices().barCount, picked(BARS))
                or L['Keep Blizzard\'s']
        end,
        build = function(B)
            local on = hasFeature('actionBars')
            ownerChips(B, 'actionBars')
            B:Heading(L['Number of bars'], on)
            local counts = {}
            for count = 1, 5 do
                table.insert(counts, { { barCount = count }, tostring(count) })
            end
            B:Choice(counts, on)
            B:Heading(L['Arrangement'], on)
            B:LayoutCards(BARS, { shown = on })
            B:Heading(L['Show them'], on)
            B:Choice({ { { barVisibility = 'always' }, L['Always'] }, { { barVisibility = 'hover' }, L['On Mouseover'] } }, on)
        end,
    },
    {
        id = 'cooldowns',
        label = function() return L['Cooldowns'] end,
        title = function() return L['Which cooldowns do you want to see?'] end,
        tip = function() return L['Shared by your characters'] end,
        tipText = function() return L['Every class and specialization fills these places with its own cooldowns. Trinkets, items and other spells can be added on the Cooldown Manager page.'] end,
        summary = function()
            if choices().cooldowns ~= 'off' and wizard.context.cooldowns.spells then
                return L['Spells you pick']
            end
            return picked(COOLDOWNS)
        end,
        build = function(B)
            local on = function()
                return choices().cooldowns ~= 'off'
            end
            local picking = function()
                return on() and wizard.context.cooldowns.spells ~= nil
            end
            local hasLists = function()
                return wizard.context.cooldowns.spells == nil
            end
            B:LayoutCards(COOLDOWNS, { canvas = ZOOM, shown = hasLists })
            -- Picked spells make a single group.
            B:LayoutCards({ { { cooldowns = 'essential' }, L['Spells you pick'], match = on }, COOLDOWNS[#COOLDOWNS] },
                { canvas = ZOOM, shown = function()
                    return not hasLists()
                end })
            B:Range({ label = L['Icon Size'], min = 28, max = 56, step = 1 }, function(pending)
                return pending.choices.cooldownSize
            end, function(pending, value)
                pending.choices.cooldownSize = value
            end, on)
            B:Heading(L['Spells to track'], picking)
            B:Text(function()
                return #wizard.context.cooldowns.spells > 0
                    and L['The game\'s Cooldown Manager has nothing for you yet, so these come from your action bars.']
                    or L['No cooldowns found on your action bars yet. Add them later on the Cooldown Manager page.']
            end, picking)
            B:Spells(picking)
        end,
    },
    {
        id = 'resources',
        label = function() return L['Resources'] end,
        title = function() return L['How do you track your resource?'] end,
        tip = function() return L['It follows your class'] end,
        tipText = function() return L['Combo points, runes, holy power and others are picked for you. Colors can change at a value you choose.'] end,
        summary = function() return picked(hasClassResource() and CLASS_RESOURCES or RESOURCES) end,
        build = function(B)
            B:LayoutCards(CLASS_RESOURCES, { canvas = ZOOM, shown = hasClassResource })
            B:LayoutCards(RESOURCES, { canvas = ZOOM, shown = function() return not hasClassResource() end })
        end,
    },
    {
        id = 'auras',
        label = function() return L['Auras'] end,
        title = function() return L['Which auras matter to you?'] end,
        tip = function() return L['You can make your own'] end,
        tipText = function() return L['Your own buffs, debuffs and defensives are on the Buffs & Debuffs page, those of your target on the Unit Frames page. Add more there, with filters by type, spell or who cast it.'] end,
        summary = function()
            local count = 0
            for _, key in ipairs({ 'playerAuras', 'defensives', 'targetDebuffs', 'targetBuffs' }) do
                count = count + (choices()[key] and 1 or 0)
            end
            return string.format(L['%d displays'], count)
        end,
        build = function(B)
            B:Text(L['Switch on as many as you like.'])
            B:Toggles({
                choiceToggle('playerAuras', L['Your buffs and debuffs']),
                choiceToggle('defensives', L['Defensives on you']),
                {
                    L['Your Debuffs on Target'],
                    function(pending) return pending.choices.targetDebuffs ~= false end,
                    function(pending, value) pending.choices.targetDebuffs = value and 'icons' or false end,
                },
                choiceToggle('targetBuffs', L['Important buffs on target']),
            })
            local debuffs = function()
                return choices().targetDebuffs ~= false
            end
            B:Heading(L['Show debuffs on target as'], debuffs)
            B:LayoutCards({ { { targetDebuffs = 'icons' }, L['Icons'] }, { { targetDebuffs = 'bars' }, L['Timer bars'] } },
                { shown = debuffs, canvas = ZOOM_TARGET })
        end,
    },
    {
        id = 'nameplates',
        label = function() return L['Nameplates'] end,
        title = function() return L['How should nameplates look?'] end,
        tip = function() return L['Colors tell you more'] end,
        tipText = function() return L['Bosses, casters, quest targets and others can each have a color. The buffs and debuffs shown on nameplates have their own settings there.'] end,
        summary = function()
            return wizard.pending.features.nameplates and picked(PLATE_COLORS) or L['Keep Blizzard\'s']
        end,
        build = function(B)
            local on = hasFeature('nameplates')
            ownerChips(B, 'nameplates')
            B:Heading(L['Size'], on)
            B:Choice({ { { plateSize = 'small' }, L['Small'] }, { { plateSize = 'medium' }, L['Medium'] },
                { { plateSize = 'large' }, L['Large'] } }, on)
            B:Heading(L['Color of enemies'], on)
            B:Choice(PLATE_COLORS, on)
            B:Text(function()
                return PLATE_NOTES[choices().plateColor]
            end, on)
            B:Heading(L['Friendly players'], on)
            B:Choice({ { { plateFriendly = 'names' }, L['Names'] }, { { plateFriendly = 'bars' }, L['Health bars'] },
                { { plateFriendly = 'none' }, L['Hidden'] } }, on)
        end,
    },
    {
        id = 'minimap',
        label = function() return L['Minimap'] end,
        title = function() return L['What kind of minimap?'] end,
        tip = function() return L['Less clutter'] end,
        tipText = function() return L['Addon buttons are collected in a drawer. The clock, coordinates and zone text each have their own settings.'] end,
        summary = function()
            return wizard.pending.features.minimap and picked(MINIMAPS) or L['Keep Blizzard\'s']
        end,
        build = function(B)
            local on = hasFeature('minimap')
            ownerChips(B, 'minimap')
            local cards = {}
            for _, entry in ipairs(MINIMAPS) do
                table.insert(cards, {
                    label = entry[2],
                    selected = function() return matches(entry[1]) end,
                    click = function() wizard:Change(applyPatch(entry[1])) end,
                    draw = function() return stage:GetMinimapSample(entry[1].minimap) end,
                })
            end
            B:Cards(cards, on, nil, 3)
            B:Heading(L['Corner'], on)
            B:Choice({ { { corner = 'TOPLEFT' }, L['Top Left'] }, { { corner = 'TOPRIGHT' }, L['Top Right'] },
                { { corner = 'BOTTOMLEFT' }, L['Bottom Left'] }, { { corner = 'BOTTOMRIGHT' }, L['Bottom Right'] } }, on)
            B:Range({ label = L['Size'], min = 160, max = 320, step = 5 }, function(pending)
                return pending.choices.minimapSize
            end, function(pending, value)
                pending.choices.minimapSize = value
            end, on)
        end,
    },
    {
        id = 'chat',
        label = function() return L['Chat & Meters'] end,
        title = function() return L['What goes in the lower corners?'] end,
        tip = function() return L['Meters can show more'] end,
        tipText = function() return L['Click the title of a meter to switch between damage, healing, interrupts and others, or add more windows on the Damage Meters page.'] end,
        summary = function() return joined({ 'chat', 'damageMeters' }) end,
        build = function(B)
            B:Heading(L['Chat'])
            ownerChips(B, 'chat')
            B:Choice({ { { chatSize = 'small' }, L['Small'] }, { { chatSize = 'medium' }, L['Medium'] },
                { { chatSize = 'large' }, L['Large'] } }, hasFeature('chat'))
            if features:Get('damageMeters') then
                B:Heading(L['Damage Meters'])
                local options = {}
                for _, entry in ipairs({ { 'one', L['One window'] }, { 'two', L['Damage and healing'] }, { false, L['None'] } }) do
                    table.insert(options, {
                        label = entry[2],
                        selected = function()
                            if not wizard.pending.features.damageMeters then
                                return entry[1] == false
                            end
                            return choices().meters == entry[1]
                        end,
                        click = function()
                            wizard:Change(function(pending)
                                pending.features.damageMeters = entry[1] ~= false
                                pending.choices.meters = entry[1] or pending.choices.meters
                            end)
                        end,
                    })
                end
                B:Chips(options)
            end
        end,
    },
    {
        id = 'edges',
        label = function() return L['Info Bars'] end,
        title = function() return L['Anything along the edges?'] end,
        tip = function() return L['Info texts are data brokers'] end,
        tipText = function() return L['Other addons can add their own, like durability or mail. Place them on the Info Texts page.'] end,
        summary = function()
            local parts = {}
            if wizard.pending.features.xpBar then
                table.insert(parts, L['Experience Bar'])
            end
            if choices().infoPlace then
                table.insert(parts, L['Info Texts'])
            end
            return #parts > 0 and table.concat(parts, ', ') or L['None']
        end,
        build = function(B)
            local hasBar = hasFeature('xpBar')
            B:Heading(L['Experience Bar'])
            local options = {}
            for _, entry in ipairs({ { 'top', L['Top edge'] }, { 'bottom', L['Bottom'] }, { false, L['Keep Blizzard\'s'] } }) do
                table.insert(options, {
                    label = entry[2],
                    selected = function()
                        if not wizard.pending.features.xpBar then
                            return entry[1] == false
                        end
                        return choices().xpBar == entry[1]
                    end,
                    click = function()
                        wizard:Change(function(pending)
                            pending.features.xpBar = entry[1] ~= false
                            pending.choices.xpBar = entry[1] or pending.choices.xpBar
                        end)
                    end,
                })
            end
            B:Chips(options)
            B:Text(function()
                return wizard.context.maxLevel
                    and L['You are at the highest level, where the bar hides. It can show the reputation you watch instead.']
                    or L['At the highest level it can show the reputation you watch instead.']
            end, hasBar)
            B:Toggles({ choiceToggle('maxLevelReputation', L['Watched reputation']) }, hasBar)
            B:Heading(L['Info Texts'])
            B:Text(L['Small texts like the time or your gold.'])
            B:Choice({ { { infoPlace = false }, L['None'] }, { { infoPlace = 'bottom' }, L['Bottom'] },
                { { infoPlace = 'top' }, L['Top edge'] } })
            local texts = {}
            for _, name in ipairs(layout.INFO_TEXTS) do
                table.insert(texts, {
                    name == 'FPS' and 'FPS' or L[name],
                    function(pending) return pending.choices.infoTexts[name] == true end,
                    function(pending, value) pending.choices.infoTexts[name] = value end,
                })
            end
            B:Toggles(texts, function()
                return choices().infoPlace ~= false
            end)
        end,
    },
    {
        id = 'extras',
        label = function() return L['Extras'] end,
        title = function() return L['What else should be on screen?'] end,
        tip = function() return L['Not all of it is always visible'] end,
        tipText = function() return L['Raid tools, the Mythic+ timer and notifications only show up when they are needed.'] end,
        summary = function() return joined(EXTRAS) end,
        build = function(B)
            B:Text(L['Anything you leave off stays as the game\'s own version.'])
            B:Toggles(featureToggles(EXTRAS))
        end,
    },
    {
        id = 'windows',
        label = function() return L['Windows'] end,
        title = function() return L['Which windows should ExalityUI replace?'] end,
        tip = function() return L['One at a time is fine'] end,
        tipText = function() return L['Each window has its own switch in the options, so you can go back to the original for just that one.'] end,
        summary = function()
            return string.format(L['%d of %d'], countWindows(wizard.pending))
        end,
        build = function(B)
            B:Chips({
                { label = L['All of them'], click = setWindows(true), selected = function()
                    local enabled, total = countWindows(wizard.pending)
                    return enabled == total
                end },
                { label = L['None'], click = setWindows(false), selected = function()
                    return countWindows(wizard.pending) == 0
                end },
            })
            local cards = {}
            for _, id in ipairs(WINDOWS) do
                local entry = features:Get(id)
                if entry then
                    table.insert(cards, {
                        label = entry.label,
                        selected = hasFeature(id),
                        click = function()
                            wizard:Change(function(pending)
                                pending.features[id] = not pending.features[id]
                            end)
                        end,
                        draw = function()
                            return stage:GetWindowSample(id, wizard.pending.features[id])
                        end,
                    })
                end
            end
            B:Cards(cards, nil, nil, 3)
        end,
    },
    {
        id = 'finish',
        label = function() return L['Finish'] end,
        title = function() return L['Here is your UI'] end,
        tip = function() return L['Nothing has changed yet'] end,
        tipText = function() return L['Your choices are saved when you press Finish, then the UI reloads. Open this setup again any time with /exui setup.'] end,
        build = function(B)
            B:Heading(L['Save to'])
            local current = data:GetCurrentProfile()
            local options = {}
            for _, entry in ipairs({
                { 'current', string.format(L['This profile (%s)'], current) },
                { 'new', L['A new profile'] },
            }) do
                table.insert(options, {
                    label = entry[2],
                    selected = function() return wizard.pending.saveTo == entry[1] end,
                    click = function()
                        wizard:Change(function(pending)
                            pending.saveTo = entry[1]
                        end)
                    end,
                })
            end
            B:Chips(options)
            B:Text(function()
                local pending = wizard.pending
                if pending.saveTo == 'new' then
                    return string.format(L['Saved as "%s". Your current profile stays as it is.'],
                        onboarding:GetNewProfileName())
                end
                local backup = onboarding:GetBackupProfileName(pending)
                return backup and string.format(L['A copy of your current profile is saved as "%s".'], backup)
                    or L['Your choices go into the profile you already use.']
            end)
            B:Heading(L['After the reload'])
            B:Toggles({
                {
                    L['Open Edit Mode'],
                    function(pending) return pending.openEditMode == true end,
                    function(pending, value) pending.openEditMode = value end,
                },
                {
                    L['Show advanced options'],
                    function(pending) return pending.optionsMode == 'advanced' end,
                    function(pending, value) pending.optionsMode = value and 'advanced' or 'simple' end,
                },
            })
            B:Heading(L['Your choices'])
            for index, step in ipairs(steps.LIST) do
                if step.summary then
                    B:Add(steps:CreateSummaryRow(B.page, step, index))
                end
            end
        end,
    },
}

steps.CreateSummaryRow = function(self, parent, step, index)
    local row = CreateFrame('Frame', nil, parent)
    local label = CreateText(row, 11, EXFrames.Theme.white)
    label:SetPoint('LEFT')
    label:SetWidth(105)
    label:SetWordWrap(false)
    label:SetText(step.label())
    local button = EXFrames:GetFrame('simple-button'):Create(row)
    button:SetOptionData({ label = L['Change'], onClick = function() wizard:GoToStep(index, -1) end })
    button:SetSize(math.ceil(button.text:GetStringWidth()) + 16, SUMMARY_ROW - 6)
    button:SetPoint('RIGHT')
    local value = CreateText(row, 11)
    value:SetPoint('LEFT', label, 'RIGHT', GAP, 0)
    value:SetPoint('RIGHT', button, 'LEFT', -GAP, 0)
    value:SetWordWrap(false)
    row.Refresh = function()
        row:SetHeight(SUMMARY_ROW)
        value:SetText(step.summary())
    end
    return row
end

steps.CreatePage = function(self, parent, index)
    if not LAYOUTS then
        defineChoices()
    end
    local page = CreateFrame('Frame', nil, parent)
    page:SetPoint('TOPLEFT')
    page:SetPoint('TOPRIGHT', -12, 0)
    page:SetHeight(1)
    local B = setmetatable({ page = page, controls = {} }, builder)
    self.LIST[index].build(B)
    page.Refresh = function()
        local width = math.max(1, page:GetWidth())
        local y = 0
        for _, control in ipairs(B.controls) do
            local shown = not control.shownWhen or control.shownWhen() == true
            control:SetShown(shown)
            if shown then
                control:SetPoint('TOPLEFT', 0, -y)
                control:SetPoint('RIGHT')
                control:Refresh(width)
                y = y + control:GetHeight() + GAP
            end
        end
        page:SetHeight(math.max(1, y))
    end
    return page
end
