local _, EXUI = ...

local EXFrames = EXUI.EXFrames
local icons = EXUI:GetModule('icons')

local function Near(expected, actual)
    assert(math.abs(expected - actual) < 0.001, string.format('expected %s, got %s', expected, actual))
end

local function CreateButton(icon)
    local button = EXFrames:GetFrame('simple-button'):Create(UIParent)
    button:SetOptionData({ label = 'Label', icon = icon })
    button:SetPoint('CENTER')
    Mecha.AdvanceTime(0.1)
    return button
end

test('the texture reaches over the icon and keeps the icon in the middle', function()
    local texture = UIParent:CreateTexture()
    local insetX, insetY = icons:Set(texture, 'talentDelete', 20, 22)
    Near(20 * 80 / 54, texture:GetWidth())
    Near(22 * 80 / 58, texture:GetHeight())
    Near((texture:GetWidth() - 20) / 2, insetX)
    Near((texture:GetHeight() - 22) / 2, insetY)
    local left, top, _, _, right = texture:GetTexCoord()
    Near(0, left)
    Near(5 / 7, top)
    Near(1 / 8, right)
end)

test('room around an icon does not move the label of a button', function()
    local plain = CreateButton({ texture = EXFrames.assets.textures.icon.close, width = 12, height = 12 })
    local sheet = CreateButton(icons:Get('close', 12))
    Near(plain.text:GetLeft(), sheet.text:GetLeft())
    Near(plain.icon:GetCenter(), (sheet.icon:GetCenter()))
    sheet:Destroy()
    local again = CreateButton({ texture = EXFrames.assets.textures.icon.close, width = 12, height = 12 })
    Near(plain.text:GetLeft(), again.text:GetLeft())
    plain:Destroy()
    again:Destroy()
end)

test('a window goes back to its own close icon', function()
    local windows = EXFrames:GetFrame('window-frame')
    local window = windows:Create({ size = { 200, 200 }, closeIcon = icons:Get('close', 18) })
    Near(30, window.close.icon:GetWidth())
    window:SetCloseIcon(EXFrames.assets.textures.icon.close)
    Near(16, window.close.icon:GetWidth())
    local left, _, _, _, right = window.close.icon:GetTexCoord()
    Near(0, left)
    Near(1, right)
    window:Hide()
end)

test('icons in texts show only the icon', function()
    assertEquals('|TInterface/Addons/ExalityUI/Assets/Images/Icons/icons.png:16:16:0:0:640:560:256:304:16:64|t',
        icons:GetInline('reset', 16))
end)
