---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIOptionsNavIcons
local navIcons = EXUI:GetModule('options-nav-icons')

local DEFAULT_ICON = 'Interface/Icons/INV_Misc_QuestionMark'

local SPRITE = [[Interface/Addons/ExalityUI/Assets/Images/Menu/menu-icons-sprite.png]]
local SHEET_W = 261
local SHEET_H = 1171
local NAMES_SPRITE = [[Interface/Addons/ExalityUI/Assets/Images/Menu/menu-icons-names.png]]
local NAMES_W = 131
local NAMES_H = 521
local CELL = 64
local ORIGIN = 1
local STRIDE = 65

local function CellCoords(col, row, width, height)
    width, height = width or SHEET_W, height or SHEET_H
    local left = (ORIGIN + col * STRIDE) / width
    local top = (ORIGIN + row * STRIDE) / height
    return { left, left + CELL / width, top, top + CELL / height }
end

local function SpriteIcon(row)
    return {
        texture = SPRITE,
        inactive = CellCoords(0, row),
        active = CellCoords(1, row),
    }
end

local function SpriteIconAt(col, row)
    return {
        texture = SPRITE,
        inactive = CellCoords(col, row),
        active = CellCoords(col + 1, row),
    }
end

-- Initials of the names the sidebar shows (options-catalog).
local function NameIcon(row)
    return {
        texture = NAMES_SPRITE,
        inactive = CellCoords(0, row, NAMES_W, NAMES_H),
        active = CellCoords(1, row, NAMES_W, NAMES_H),
    }
end

-- Row order matches the collapsed options menu.
local icons = {
    ['General'] = SpriteIcon(0),
    ['Styles'] = NameIcon(7),
    ['Unit Frames'] = SpriteIcon(1),
    ['Nameplates'] = SpriteIcon(2),
    ['Action Bars'] = SpriteIcon(3),
    ['Resource Displays'] = NameIcon(1),
    ['Aura Displays'] = NameIcon(2),
    ['Damage Meters'] = SpriteIcon(6),
    ['Cooldown Manager'] = SpriteIcon(7),
    ['Bags'] = SpriteIcon(8),
    ['Chat'] = SpriteIconAt(2, 0),
    ['Minimap'] = SpriteIcon(9),
    ['Data Brokers'] = NameIcon(3),
    ['Raid Tools'] = SpriteIcon(11),
    ['XP Bar'] = SpriteIcon(12),
    ['Objective Tracker'] = NameIcon(4),
    ['M+ Timer'] = SpriteIcon(14),
    ['Notifications'] = SpriteIcon(15),
    ['Tweaks/Bugfixes'] = NameIcon(5),
    ['Custom Windows'] = NameIcon(6),
}

navIcons.Get = function(self, name, module)
    local icon = icons[name]
    if (icon) then
        return icon
    end
    if (module and module.GetIcon) then
        local moduleIcon = module:GetIcon()
        if (moduleIcon) then
            return moduleIcon
        end
    end
    return DEFAULT_ICON
end
