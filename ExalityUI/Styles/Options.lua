---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIIcons
local icons = EXUI:GetModule('icons')

local L = EXUI.L

---@class EXUIStyles
local styles = EXUI:GetModule('styles')

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIStylesGuide
local guide = EXUI:GetModule('styles-guide')

---@class EXUIStylesMediaOptions
local mediaOptions = EXUI:GetModule('styles-media-options')

---@class EXUIStylesOptions
local stylesOptions = EXUI:GetModule('styles-options')

stylesOptions.NAME = 'Styles'
stylesOptions.useSplitView = true
stylesOptions.splitViewItemStyle = 'advanced'
stylesOptions.useInnerTabs = true

local PREVIEW_ICON = 136081
local MISSING_ICON = 134400
local guideIcon = icons:Get('info', 14)
guideIcon.color = { 0.2, 0.4, 0.75, 1 }
local LIST_BORDER_COLOR = { 0.85, 0.85, 0.85, 1 }
local EVERYWHERE_COLOR = { 25 / 255, 120 / 255, 0, 1 }

-- Simple mode has one gallery page in place of a page per style.
local GALLERY_ID = 'shapes'

-- Edit boxes report every keystroke, styles are re-applied once typing stops.
local applyTimer
local function scheduleApply(id, refreshList)
    if applyTimer then
        applyTimer:Cancel()
    end
    applyTimer = C_Timer.NewTimer(0.5, function()
        applyTimer = nil
        styles:RegisterCustom(id)
        if refreshList then
            optionsFields:RefreshItemList()
        end
    end)
end

local function selectStyle(id)
    optionsFields:Refresh()
    optionsFields:SelectNewItem(id)
end

stylesOptions.Init = function(self)
    local createButton = {
        actions = {
            {
                icon = 'plus',
                text = L['Create'],
                onClick = function()
                    selectStyle(styles:CreateCustom())
                end,
            },
            {
                icon = guideIcon,
                align = 'right',
                tooltip = L['Guide'],
                onClick = function()
                    guide:Show()
                end,
            },
        },
    }
    self.splitViewExtraButton = function()
        return optionsFields:IsAdvancedMode() and createButton or nil
    end
    optionsController:RegisterModule(self)
end

stylesOptions.GetName = function(self)
    return self.NAME
end

stylesOptions.GetOrder = function(self)
    return 25
end

stylesOptions.GetProfileExportSpec = function(self)
    return styles:GetProfileExportSpec()
end

-- Opens this page from pickers elsewhere in the options.
stylesOptions.Open = function(self)
    optionsController:SetSelectedModule(self.NAME)
end

stylesOptions.ContextMenu = function(self, builtin)
    local menu = {
        {
            label = L['Duplicate'],
            color = { 2 / 255, 145 / 255, 227 / 255, 1 },
            onClick = function(itemID)
                selectStyle(styles:CreateCustom(itemID))
            end,
        },
    }
    if not builtin then
        table.insert(menu, {
            label = L['Delete'],
            color = EXUI.EXFrames.Theme.danger,
            onClick = function(itemID)
                styles:DeleteCustom(itemID)
                optionsFields.currItemID = nil
                optionsFields:Refresh()
            end,
        })
    end
    return menu
end

-- Row icon shows the style the way an aura icon would look with it.
local function iconDecorator(styleID)
    return function(icon, holder)
        local maskPath, borderPath, margins = styles:GetArt(styleID)
        local mask = holder.exuiStyleMask or holder:CreateMaskTexture()
        holder.exuiStyleMask = mask
        mask:SetAllPoints(icon)
        mask:SetTexture(maskPath, 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
        -- Same as Shape.lua: sliced icon masks squeeze the icon into a corner
        mask:ClearTextureSlice()
        icon:AddMaskTexture(mask)

        local border = holder.exuiStyleBorder or holder:CreateTexture(nil, 'OVERLAY')
        holder.exuiStyleBorder = border
        border:SetAllPoints(icon)
        border:SetTexture(borderPath)
        styles:ApplySlices(border, margins)
        border:SetVertexColor(unpack(LIST_BORDER_COLOR))
        border:Show()

        return function()
            icon:RemoveMaskTexture(mask)
            border:Hide()
        end
    end
end

-- Where a style is the default, for the row's second line.
local function usageText(styleID)
    local used = {}
    if styles:GetDefaultForNew() == styleID then
        table.insert(used, L['New items'])
    end
    for _, target in ipairs(styles:GetTargets()) do
        if target.get() == styleID then
            table.insert(used, L[target.label])
        end
    end
    return table.concat(used, ', ')
end

-- Places that have something to style. New items take the default style.
local function galleryPlaces()
    local places = {}
    for _, target in ipairs(styles:GetTargets()) do
        if target.get() then
            table.insert(places, target)
        end
    end
    return places
end

-- Shapes a player can pick in the gallery, own styles after the ones that come with the addon.
local function galleryShapes()
    local shapes = {
        { id = styles.NONE, label = L['Square'] },
        { id = 'round-4', label = L['Slightly rounded'] },
        { id = 'round-6', label = L['Rounded'] },
        { id = 'round-10', label = L['Very rounded'] },
        { id = 'cut-4', label = L['Slightly cut corners'] },
        { id = 'cut-6', label = L['Cut corners'] },
        { id = 'cut-10', label = L['Strongly cut corners'] },
    }
    for _, style in ipairs(styles:List()) do
        if not style.builtin then
            table.insert(shapes, { id = style.id, label = style.name })
        end
    end
    local targets = galleryPlaces()
    for _, shape in ipairs(shapes) do
        local count = 0
        for _, target in ipairs(targets) do
            if target.get() == shape.id then
                count = count + 1
            end
        end
        if count == #targets then
            shape.note = L['Used everywhere']
        elseif count > 0 then
            shape.note = string.format(L['Used in %d of %d places'], count, #targets)
        end
    end
    return shapes
end

local function gallerySelection()
    local selected = stylesOptions.gallerySelection
    if selected == styles.NONE or styles:IsStyle(selected) then
        return selected
    end
    return styles:GetShared() or styles:GetDefaultForNew() or styles.NONE
end

-- The row shows the shape everything uses.
local function refreshGallery()
    optionsFields:RefreshItemList()
    optionsFields:RefreshOptions()
end

local function galleryFields()
    local selected = gallerySelection()
    local fields = {
        { type = 'title', label = 'Shape', width = 100, size = 18 },
        {
            type = 'description',
            label = 'Pick the corners you like, then use them everywhere or only in some places.',
            width = 100,
        },
        {
            type = 'style-gallery',
            name = 'style-gallery',
            width = 100,
            getStyles = galleryShapes,
            currentValue = gallerySelection,
            onChange = function(id)
                stylesOptions.gallerySelection = id
                optionsFields:RefreshOptions()
            end,
        },
        {
            type = 'button',
            label = 'Use This Shape Everywhere',
            name = 'style-everywhere',
            width = 50,
            color = EVERYWHERE_COLOR,
            onClick = function()
                for _, target in ipairs(styles:GetTargets()) do
                    target.set(selected)
                end
                styles:SetDefaultForNew(selected ~= styles.NONE and selected or nil)
                refreshGallery()
            end,
        },
        { type = 'description', label = 'Frames that have their own Frame Style keep it.', width = 100 },
    }
    -- Square is what a place falls back to, so there is nothing to turn off.
    if selected == styles.NONE then
        table.insert(fields, {
            type = 'description',
            label = 'Pick another shape above to choose where it is used.',
            width = 100,
        })
        return fields
    end
    table.insert(fields, { type = 'title', label = 'Where to Use It', width = 100, size = 18 })
    for _, target in ipairs(galleryPlaces()) do
        table.insert(fields, {
            type = 'checkbox',
            label = target.label,
            name = 'target-' .. target.id,
            width = 33,
            currentValue = function()
                return target.get() == selected
            end,
            onChange = function(value)
                target.set(value and selected or styles.NONE)
                refreshGallery()
            end,
        })
    end
    return fields
end

stylesOptions.GetSplitViewItems = function(self)
    if not optionsFields:IsAdvancedMode() then
        local shared = styles:GetShared()
        local style = shared and styles:Get(shared)
        local items = {
            {
                ID = GALLERY_ID,
                label = L['Shape'],
                sublabel = '',
                reserveSubtext = true,
                icon = PREVIEW_ICON,
                iconDecorator = style and style.mask and iconDecorator(shared) or nil,
            },
        }
        return EXUI.utils.append(items, mediaOptions:GetSplitViewItems())
    end

    local items = {}
    local lastGroup
    for _, style in ipairs(styles:List()) do
        local group = style.builtin and 'Built-in' or 'Custom'
        if group ~= lastGroup then
            local label = style.builtin and L['Built-in'] or L['Custom']
            table.insert(items, { type = 'category', ID = 'category-' .. group, label = label })
            lastGroup = group
        end
        table.insert(items, {
            ID = style.id,
            label = style.name,
            sublabel = usageText(style.id),
            reserveSubtext = true,
            icon = style.mask and PREVIEW_ICON or MISSING_ICON,
            iconDecorator = style.mask and iconDecorator(style.id) or nil,
            contextMenuItems = self:ContextMenu(style.builtin),
        })
    end
    for _, item in ipairs(mediaOptions:GetSplitViewItems()) do
        table.insert(items, item)
    end
    return items
end

local function resolveStyleID(itemID)
    if styles:IsStyle(itemID) then
        return itemID
    end
    local first = styles:List()[1]
    return first and first.id
end

stylesOptions.UpdateOptionsChrome = function(self, fields)
    local preview = EXUI:GetModule('options-style-preview')
    if mediaOptions:IsItem(fields.currItemID) or not fields:IsAdvancedMode() then
        preview:Hide()
        return
    end
    preview:Show(resolveStyleID(fields.currItemID))
end

stylesOptions.TeardownOptionsChrome = function(self)
    EXUI:GetModule('options-style-preview'):Hide()
end

-- Built-in styles show the same fields as custom ones, read-only.
local function styleFields(id, style)
    local readOnly = style.builtin == true
    local custom = not readOnly and styles:GetCustom(id)

    local function get(key)
        if custom then
            return custom[key]
        end
        return style[key]
    end

    local function set(key, value, refreshList)
        custom[key] = value
        scheduleApply(id, refreshList)
    end

    local function fileField(key, label, tooltip)
        return {
            type = 'edit-box',
            label = label,
            name = key,
            width = 50,
            disabled = readOnly,
            tooltip = { text = tooltip },
            currentValue = function()
                return get(key) or ''
            end,
            onChange = function(value)
                set(key, value)
            end,
        }
    end

    local function marginField(index, side, label)
        return {
            type = 'range',
            label = label,
            name = 'margin' .. side,
            advanced = false,
            min = 0,
            max = 64,
            step = 1,
            width = 25,
            disabled = readOnly,
            currentValue = function()
                return custom and styles:GetCustomMargins(id)[index] or style.margins[index]
            end,
            onChange = function(value)
                styles:GetCustomMargins(id)[index] = value
                scheduleApply(id)
            end,
        }
    end

    local fields = {}
    if readOnly then
        table.insert(fields, {
            type = 'disclaimer',
            width = 100,
            label = L['Built-in style. Duplicate it to make your own version.'],
        })
    end
    local rest = {
        { type = 'title', label = L['General'], width = 100, size = 18 },
        {
            type = 'edit-box',
            label = L['Name'],
            name = 'name',
            width = 50,
            disabled = readOnly,
            currentValue = function()
                return get('name')
            end,
            onChange = function(value)
                set('name', value, true)
            end,
        },
        { type = 'title', label = L['Shape'], width = 100, size = 18 },
        fileField('mask', L['Mask File'],
            L['White shape on a transparent canvas. Everything inside the shape stays visible.']),
        fileField('border', L['Border File'],
            L['Outline drawn over the edge of the shape, same canvas size as the mask.']),
        { type = 'title', label = L['Margins'], width = 100, size = 14 },
        {
            type = 'disclaimer',
            width = 100,
            label = L['Margins: pixels from each side of the image that keep their size, the middle stretches. Use the corner size + 1. Set top and bottom to 0 for slanted sides, all 0 to stretch the whole image.'],
        },
        marginField(1, 'Left', L['Left']),
        marginField(2, 'Top', L['Top']),
        marginField(3, 'Right', L['Right']),
        marginField(4, 'Bottom', L['Bottom']),
        { type = 'title', label = L['Target Glow (optional)'], width = 100, size = 18, advanced = true },
        {
            type = 'disclaimer',
            width = 100,
            label = L['Used around targeted nameplates. The glow sits outside the plate, so it needs its own art with a cutout matching your shape. Leave empty to use the default glow.'],
        },
        fileField('glow', L['Glow File'],
            L['Glow band around a cutout. The cutout must match the shape and start Glow Band pixels from the edge.']),
        {
            type = 'range',
            label = L['Glow Band'],
            name = 'glowBand',
            min = 1,
            max = 64,
            step = 1,
            width = 50,
            disabled = readOnly,
            tooltip = { text = L['Width of the glow band in pixels, from canvas edge to cutout.'] },
            currentValue = function()
                return get('glowBand')
            end,
            onChange = function(value)
                set('glowBand', value)
            end,
        },
    }
    for _, field in ipairs(rest) do
        table.insert(fields, field)
    end
    return fields
end

local function targetFields(id)
    local fields = {
        { type = 'title', label = L['Use This Style'], width = 100, size = 18 },
        {
            type = 'checkbox',
            label = L['Default for New Items'],
            name = 'default-for-new',
            width = 100,
            tooltip = { text = L['New resource bars, buff and debuff icons, Cooldown Manager groups and items and Damage Meter windows start with this style.'] },
            currentValue = function()
                return styles:GetDefaultForNew() == id
            end,
            onChange = function(value)
                if value then
                    styles:SetDefaultForNew(id)
                elseif styles:GetDefaultForNew() == id then
                    styles:SetDefaultForNew(nil)
                end
                optionsFields:RefreshItemList()
            end,
        },
        { type = 'title', label = L['Where to Use It'], width = 100, size = 14 },
        {
            type = 'disclaimer',
            width = 100,
            label = L['Frames that have their own Frame Style keep it.'],
        },
    }
    for _, target in ipairs(styles:GetTargets()) do
        table.insert(fields, {
            type = 'checkbox',
            label = target.label,
            name = 'target-' .. target.id,
            width = 33,
            currentValue = function()
                return target.get() == id
            end,
            onChange = function(value)
                target.set(value and id or styles.NONE)
                optionsFields:RefreshItemList()
            end,
        })
    end
    return fields
end

stylesOptions.GetSectionTabs = function(self, itemID)
    if mediaOptions:IsItem(itemID) or not optionsFields:IsAdvancedMode() or not styles:IsStyle(resolveStyleID(itemID)) then
        return {}
    end
    return {
        { ID = 'style', label = L['Style'] },
        { ID = 'usage', label = L['Usage'] },
    }
end

stylesOptions.GetOptions = function(self, tabID, itemID)
    if mediaOptions:IsItem(itemID) then
        return mediaOptions:GetOptions(itemID)
    end
    if not optionsFields:IsAdvancedMode() then
        return galleryFields()
    end
    itemID = resolveStyleID(itemID)
    local style = styles:Get(itemID)
    if not style then
        return {}
    end
    if tabID == 'usage' then
        return targetFields(itemID)
    end
    return styleFields(itemID, style)
end
