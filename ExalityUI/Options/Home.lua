---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

local LSM = LibStub('LibSharedMedia-3.0')

---@class EXUIData
local data = EXUI:GetModule('data')

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsReloadDialog
local reloadDialog = EXUI:GetModule('options-reload-dialog')

---@class EXUIOnboardingFeatures
local features = EXUI:GetModule('onboarding-features')

-- First page of the options: starts from what a player wants to do instead of from module names.
---@class EXUIOptionsHome
local home = EXUI:GetModule('options-home')

home.scaleBefore = nil

local ICONS = [[Interface/Addons/ExalityUI/Assets/Images/Menu/home-icons.png]]
local ICON_COLUMNS, ICON_ROWS = 4, 3
local DROPDOWN_ROW_HEIGHT = 40
local BUTTON_ROW_HEIGHT = 29

local function iconCoords(index)
    local column, row = index % ICON_COLUMNS, math.floor(index / ICON_COLUMNS)
    return { column / ICON_COLUMNS, (column + 1) / ICON_COLUMNS, row / ICON_ROWS, (row + 1) / ICON_ROWS }
end

local function cardIcon(index)
    return { texture = ICONS, coords = iconCoords(index) }
end

local CARD_ICONS = {
    move = cardIcon(4),
    keybinds = cardIcon(5),
    group = cardIcon(6),
    setup = cardIcon(7),
    look = cardIcon(8),
    size = cardIcon(9),
    help = cardIcon(10),
}

home.Init = function(self)
    optionsController:RegisterModule(self)
end

home.GetName = function(self)
    return 'Home'
end

home.GetOrder = function(self)
    return 5
end

home.GetIcon = function(self)
    return { texture = ICONS, inactive = iconCoords(0), active = iconCoords(1) }
end

------------------------------------------------------------
-- What do you want to do?

local function moveCard()
    return {
        type = 'task-card',
        name = 'move',
        icon = CARD_ICONS.move,
        label = 'Move Things Around',
        description = 'Drag bars, frames and icons to where you want them.',
        onClick = function()
            EXUI:GetModule('options-main'):ToggleEditMode()
        end,
    }
end

local function keybindsCard()
    local actionBars = EXUI:GetModule('action-bars')
    if optionsController:IsModuleOff(actionBars) then
        return {
            type = 'task-card',
            name = 'keybinds',
            icon = CARD_ICONS.keybinds,
            label = 'Set Up Keybinds',
            description = 'Needs our Action Bars, which are turned off. Click to turn them on.',
            onClick = function()
                actionBars:GetModuleToggle().onChange(true)
            end,
        }
    end
    return {
        type = 'task-card',
        name = 'keybinds',
        icon = CARD_ICONS.keybinds,
        label = 'Set Up Keybinds',
        description = 'Point at an action button and press the key you want for it.',
        onClick = function()
            EXUI:GetModule('action-bars-keybind'):EnterQuickKeybindMode()
        end,
    }
end

local function setupCard()
    return {
        type = 'task-card',
        name = 'setup',
        icon = CARD_ICONS.setup,
        label = 'Run the Guided Setup',
        description = 'Build your UI step by step. Your current one is kept as a profile.',
        onClick = function()
            EXUI:GetModule('onboarding'):Show()
        end,
    }
end

local function shapeField()
    local styles = EXUI:GetModule('styles')
    return {
        type = 'dropdown',
        name = 'shape',
        label = 'Shape',
        tooltip = { text = 'The outline of frames, bars and icons, for everything at once.' },
        getOptions = function()
            local options = styles:GetDropdownOptions()
            options[styles.NONE].label = L['Square']
            if not styles:GetShared() then
                options[styles.MIXED] = { label = L['Mixed'], order = 0 }
            end
            return options
        end,
        currentValue = function()
            return styles:GetShared() or styles.MIXED
        end,
        onChange = function(value)
            if value == styles.MIXED then
                return
            end
            for _, target in ipairs(styles:GetTargets()) do
                target.set(value)
            end
            styles:SetDefaultForNew(styles:IsStyle(value) and value or nil)
            optionsFields:RefreshOptions()
        end,
    }
end

local function anyUnitFrame()
    return features:Get('unitFrames').get()
end

local function healthColorFields()
    local ufCore = EXUI:GetModule('uf-core')
    local function get(key)
        return ufCore:GetValueForUnit('general', key)
    end
    local function update()
        ufCore:UpdateAllFrames()
        ufCore:UpdateFrameForUnit('arena')
    end
    local function mode()
        return get('useSmoothHealthColor') and 'health' or get('useCustomHealthColor') and 'custom' or 'class'
    end
    local function setMode(smooth, custom)
        ufCore:UpdateValueForUnit('general', 'useSmoothHealthColor', smooth)
        ufCore:UpdateValueForUnit('general', 'useCustomHealthColor', custom)
        update()
        optionsFields:RefreshOptions()
    end
    return {
        type = 'dropdown',
        name = 'healthColor',
        label = 'Health Bars',
        tooltip = { text = 'The color of health bars on player, target and group frames. By health turns them red as health drops.' },
        depends = anyUnitFrame,
        getOptions = function()
            return {
                class = { label = 'Class Color', order = 1 },
                custom = { label = 'One Color', order = 2 },
                health = { label = 'By health', order = 3 },
            }
        end,
        currentValue = mode,
        onChange = function(value)
            setMode(value == 'health', value == 'custom')
        end,
        undo = {
            -- Both can be on in the advanced options
            read = function()
                return { smooth = get('useSmoothHealthColor') or false, custom = get('useCustomHealthColor') or false }
            end,
            write = function(value)
                setMode(value.smooth, value.custom)
            end,
        },
    }, {
        type = 'color-picker',
        name = 'customHealthColor',
        label = 'Color',
        width = 70,
        depends = function()
            return anyUnitFrame() and mode() == 'custom'
        end,
        currentValue = function()
            return get('customHealthColor')
        end,
        onChange = function(value)
            ufCore:UpdateValueForUnit('general', 'customHealthColor', value)
            update()
        end,
    }
end

local function mainFont()
    local typography = EXUI:GetModule('styles-typography')
    local _, counts = typography:Scan(typography.KIND_FONT)
    local font
    for name, count in pairs(counts) do
        if not font or count > counts[font] or (count == counts[font] and name < font) then
            font = name
        end
    end
    return font
end

local function fontField()
    return {
        type = 'dropdown',
        name = 'mainFont',
        label = 'Font',
        tooltip = { text = 'Replaces the font most of your texts use. Texts you gave another font keep it.' },
        isFontDropdown = true,
        getOptions = function()
            local options = {}
            for _, font in ipairs(LSM:List('font')) do
                options[font] = font
            end
            return options
        end,
        currentValue = mainFont,
        onChange = function(value)
            local typography = EXUI:GetModule('styles-typography')
            local changed = typography:Apply(typography.KIND_FONT, value, nil, mainFont())
            if changed > 0 then
                reloadDialog:ShowDialog(L['%d settings changed. Reload UI to apply changes.']:format(changed))
            end
        end,
    }
end

local function lookCard()
    local healthColor, customColor = healthColorFields()
    return {
        type = 'task-card',
        name = 'look',
        icon = CARD_ICONS.look,
        flex = 3,
        label = 'Change the Look',
        description = 'Shapes, health bars and text, for everything at once.',
        controlHeight = DROPDOWN_ROW_HEIGHT,
        children = { shapeField(), healthColor, customColor, fontField() },
    }
end

local function uiScale()
    return data:GetData().uiScale or UIParent:GetScale()
end

function home:SetUIScale(scale)
    self.scaleBefore = self.scaleBefore or uiScale()
    data:SetDataByKey('uiScale', scale)
    EXUI:GetModule('general-module'):UpdateUIScale(true)
    optionsFields:RefreshOptions()
end

local function sizeCard()
    return {
        type = 'task-card',
        name = 'size',
        icon = CARD_ICONS.size,
        flex = 2,
        label = 'Bigger or Smaller',
        description = 'Resizes the whole interface, including this window.',
        controlHeight = DROPDOWN_ROW_HEIGHT,
        children = {
            {
                type = 'range',
                name = 'uiScalePercent',
                label = 'Size in %',
                min = 30,
                max = 100,
                step = 1,
                currentValue = function()
                    return math.floor(uiScale() * 100 + 0.5)
                end,
                onChange = function(value)
                    home:SetUIScale(value / 100)
                end,
                undo = {
                    read = uiScale,
                    write = function(value)
                        home:SetUIScale(value)
                    end,
                },
            },
            {
                type = 'button',
                name = 'autoScale',
                label = 'Best Fit',
                width = 100,
                tooltip = { text = 'The size that looks sharpest on your screen.' },
                depends = function()
                    return not home:NeedsReload()
                end,
                onClick = function()
                    local _, screenHeight = GetPhysicalScreenSize()
                    home:SetUIScale(768 / screenHeight)
                end,
            },
            {
                type = 'button',
                name = 'reloadForScale',
                label = 'Reload UI',
                width = 100,
                tooltip = { text = 'Lines everything up for the new size.' },
                depends = function()
                    return home:NeedsReload()
                end,
                onClick = function()
                    ReloadUI()
                end,
            },
        },
    }
end

home.NeedsReload = function(self)
    return self.scaleBefore ~= nil and math.abs(self.scaleBefore - uiScale()) > 0.0001
end

-- Party and raid frames are only made while loading.
local function groupNeedsReload(unit)
    return features:IsUnitEnabled(unit) and not EXUI:GetModule('uf-core').headers[unit]
end

-- Made-up group members, or a way to turn the frames on
local function groupPreviewButton(unit, texts, headerKey, inSuchGroup)
    local ufCore = EXUI:GetModule('uf-core')
    if not features:IsUnitEnabled(unit) then
        return {
            type = 'button',
            name = unit .. 'Enable',
            label = texts.enable,
            onClick = function()
                features:SetUnitEnabled(unit, true)
                ufCore:UpdateFrameForUnit(unit)
                optionsFields:RefreshOptions()
                reloadDialog:ShowDialog()
            end,
        }
    end
    if groupNeedsReload(unit) then
        return {
            type = 'button',
            name = unit .. 'Reload',
            label = 'Reload UI',
            tooltip = { text = 'The frames you turned on appear after a reload.' },
            depends = function()
                return unit == 'party' or not groupNeedsReload('party')
            end,
            onClick = function()
                ReloadUI()
            end,
        }
    end
    local shown = ufCore.forcedHeaders[headerKey] ~= nil
    return {
        type = 'button',
        name = unit .. 'Preview',
        label = shown and texts.hide or texts.show,
        depends = function()
            return not inSuchGroup()
        end,
        onClick = function()
            if shown then
                ufCore:Unforce(unit)
            else
                ufCore:ForceShow(unit)
            end
            optionsFields:RefreshOptions()
        end,
    }
end

local function groupCard()
    return {
        type = 'task-card',
        name = 'group',
        icon = CARD_ICONS.group,
        label = 'See Your Group Frames',
        description = 'Shows made-up players while this window is open. Drag it aside if it covers them.',
        controlHeight = BUTTON_ROW_HEIGHT,
        children = {
            groupPreviewButton('party', {
                enable = L['Turn On Party'],
                show = L['Show Party'],
                hide = L['Hide Party'],
            }, 'party', function()
                return IsInGroup() and not IsInRaid()
            end),
            groupPreviewButton('raid', {
                enable = L['Turn On Raid'],
                show = L['Show Raid'],
                hide = L['Hide Raid'],
            }, 'raid1', function()
                return IsInRaid()
            end),
        },
    }
end

local function helpCard()
    return {
        type = 'task-card',
        name = 'help',
        icon = CARD_ICONS.help,
        label = 'Something Looks Wrong',
        description = "Go back to a saved setup, or to the game's own look. Nothing gets deleted.",
        controlHeight = BUTTON_ROW_HEIGHT,
        children = {
            {
                type = 'button',
                name = 'switchProfile',
                label = 'Switch Profile',
                flex = 2,
                onClick = function()
                    EXUI:GetModule('profiles'):Show()
                end,
            },
            {
                type = 'button',
                name = 'revertToBlizzard',
                label = 'Revert to Blizzard UI',
                flex = 3,
                hoverColor = EXFrames.Theme.danger,
                onClick = function()
                    EXUI:GetModule('onboarding'):ConfirmRevert()
                end,
            },
        },
    }
end

------------------------------------------------------------
-- Parts of your UI

-- How many parts are on, and of how many, for modules made of parts with their own switches
local function countParts(module)
    local on, total = 0, 0
    local function add(isOn)
        on = on + (isOn and 1 or 0)
        total = total + 1
    end
    local name = module:GetName()
    if name == 'Unit Frames' then
        for _, entry in ipairs(features:GetUnits()) do
            add(features:IsUnitEnabled(entry.unit))
        end
    elseif name == 'Raid Tools' or name == 'Custom Windows' then
        for _, item in ipairs(module:GetSplitViewItems()) do
            add(not item.isOff())
        end
    else
        return nil
    end
    return on, total
end

local function moduleTiles()
    local tiles = {}
    local catalog = EXUI:GetModule('options-catalog')
    local navIcons = EXUI:GetModule('options-nav-icons')
    for _, entry in ipairs(EXUI:GetModule('options-module-selector'):BuildNavList()) do
        local module = entry.kind == 'item' and entry.module.data
        if module and module ~= home then
            local name = module:GetName()
            local on, total = countParts(module)
            table.insert(tiles, {
                type = 'module-tile',
                name = 'module' .. name,
                label = catalog:GetPlainName(name),
                description = (catalog:GetTooltip(name)),
                icon = navIcons:Get(name, module),
                toggle = module.GetModuleToggle and module:GetModuleToggle() or nil,
                status = on and L['%d of %d on']:format(on, total) or nil,
                isOff = on == 0 or optionsController:IsModuleOff(module),
                onClick = function()
                    optionsController:SetSelectedModule(name)
                end,
            })
        end
    end
    return tiles
end

home.GetOptions = function(self)
    return {
        {
            type = 'optionGroup',
            label = 'What Do You Want to Do?',
            collapsible = false,
            children = {
                { type = 'row', children = { moveCard(), keybindsCard(), setupCard() } },
                { type = 'row', children = { lookCard(), sizeCard() } },
                { type = 'row', children = { groupCard(), helpCard() } },
            },
        },
        {
            type = 'optionGroup',
            label = 'Parts of Your UI',
            collapsible = false,
            children = {
                { type = 'columns', count = 2, children = moduleTiles() },
            },
        },
    }
end
