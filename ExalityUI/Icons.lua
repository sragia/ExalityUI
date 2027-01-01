---@class ExalityUI
local EXUI = select(2, ...)

-- All icons of the addon are on one sheet. Every icon is in the middle of its cell, the room around it is for shadows
-- and glows. Sizes are always those of the icon itself, the texture gets bigger by the room around it.

---@class EXUIIcons
local icons = EXUI:GetModule('icons')

local SHEET = [[Interface/Addons/ExalityUI/Assets/Images/Icons/icons.png]]
local CELL = 80
local COLUMNS = 8

-- Name, width and height on the sheet, in the order of the sheet
local LIST = {
    { 'character', 48, 48 }, { 'undo', 48, 48 }, { 'redo', 48, 48 }, { 'reset', 48, 48 },
    { 'editMode', 48, 48 }, { 'profiles', 48, 48 }, { 'sidebarChevron', 22, 22 }, { 'close', 48, 48 },

    { 'plus', 48, 48 }, { 'minus', 48, 48 }, { 'delete', 48, 48 }, { 'duplicate', 48, 48 },
    { 'info', 32, 32 }, { 'more', 32, 18 }, { 'chevronLeft', 48, 48 }, { 'chevronRight', 48, 48 },

    { 'homeMove', 64, 64 }, { 'homeKeybinds', 64, 64 }, { 'homeGroup', 64, 64 }, { 'homeSetup', 64, 64 },
    { 'homeLook', 64, 64 }, { 'homeSize', 64, 64 }, { 'homeHelp', 64, 64 }, { 'preview', 44, 28 },

    { 'eye', 48, 48 }, { 'fullscreen', 48, 48 }, { 'minimize', 48, 48 }, { 'alignRight', 48, 48 },
    { 'sort', 44, 50 }, { 'deposit', 48, 48 }, { 'coins', 48, 48 }, { 'check', 48, 48 },

    { 'users', 48, 48 }, { 'skills', 48, 48 }, { 'toBlizzard', 29, 20 }, { 'settings', 34, 34 },
    { 'mail', 48, 48 }, { 'drawer', 48, 48 }, { 'skull', 48, 48 }, { 'search', 54, 54 },

    { 'talentDelete', 54, 58 }, { 'talentExport', 58, 58 }, { 'talentImport', 58, 50 }, { 'talentPvP', 54, 54 },
    { 'talentReset', 50, 58 }, { 'talentLoad', 54, 54 }, { 'talentSave', 40, 40 }, { 'talentSidebar', 54, 46 },

    { 'mapClose', 52, 52 }, { 'mapHome', 64, 66 },
}
local SHEET_WIDTH = COLUMNS * CELL
local SHEET_HEIGHT = math.ceil(#LIST / COLUMNS) * CELL

local function getCoords(centerX, centerY, width, height)
    return {
        (centerX - width / 2) / SHEET_WIDTH,
        (centerX + width / 2) / SHEET_WIDTH,
        (centerY - height / 2) / SHEET_HEIGHT,
        (centerY + height / 2) / SHEET_HEIGHT,
    }
end

local byName = {}
for index, entry in ipairs(LIST) do
    local name, width, height = unpack(entry)
    local centerX = ((index - 1) % COLUMNS + 0.5) * CELL
    local centerY = (math.floor((index - 1) / COLUMNS) + 0.5) * CELL
    byName[name] = {
        width = width,
        height = height,
        cell = getCoords(centerX, centerY, CELL, CELL),
        body = getCoords(centerX, centerY, width, height),
    }
end

--- For widgets of ExalityFrames. inset is how far the texture reaches over the icon on the left and right.
---@param height? number
---@return {texture: string, texCoord: number[], width: number, height: number, inset: number}
icons.Get = function(self, name, width, height)
    local icon = byName[name]
    local drawnWidth = width * CELL / icon.width
    return {
        texture = SHEET,
        texCoord = icon.cell,
        width = drawnWidth,
        height = (height or width) * CELL / icon.height,
        inset = (drawnWidth - width) / 2,
    }
end

--- Returns how far the texture reaches over the icon, to place it or something next to it by an edge.
---@param height? number
---@return number insetX
---@return number insetY
icons.Set = function(self, texture, name, width, height)
    local icon = self:Get(name, width, height)
    texture:SetTexture(icon.texture)
    texture:SetTexCoord(unpack(icon.texCoord))
    texture:SetSize(icon.width, icon.height)
    return icon.inset, (icon.height - (height or width)) / 2
end

--- Only the icon without the room around it, for textures whose size is not ours.
---@return string texture
---@return number[] texCoord
icons.GetBody = function(self, name)
    return SHEET, byName[name].body
end

--- For texts.
icons.GetInline = function(self, name, size)
    local left, right, top, bottom = unpack(byName[name].body)
    return string.format('|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d|t', SHEET, size, size, SHEET_WIDTH, SHEET_HEIGHT,
        left * SHEET_WIDTH, right * SHEET_WIDTH, top * SHEET_HEIGHT, bottom * SHEET_HEIGHT)
end
