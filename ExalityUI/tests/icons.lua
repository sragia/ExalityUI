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

test('the minimap drawer shows the mail icon', function()
    local minimap = EXUI:GetModule('minimap')
    local buttons = CopyTable(minimap.Data:GetDB().blizzButtons)
    buttons.mail = 'drawer'
    minimap.Data:SetValue('blizzButtons', buttons)
    local texture, texCoord = icons:GetBody('mail')
    local entry
    for _, candidate in ipairs(minimap:GetDrawerMenuEntries()) do
        if type(candidate.icon) == 'table' then
            entry = candidate
        end
    end
    assertNotNil(entry)
    minimap:OpenDrawerMenu(UIParent)
    local found
    local frame = EnumerateFrames()
    while frame do
        local icon = rawget(frame, 'icon')
        if type(icon) == 'table' and icon.GetTexCoord and frame:IsVisible() then
            local left, top, _, bottom, right = icon:GetTexCoord()
            if math.abs(left - texCoord[1]) + math.abs(right - texCoord[2]) + math.abs(top - texCoord[3])
                + math.abs(bottom - texCoord[4]) < 0.001 then
                found = icon
            end
        end
        frame = EnumerateFrames(frame)
    end
    assertNotNil(found)
    assertEquals(texture, entry.icon.texture)
    minimap:CloseDrawerMenu()
end)

test('collapse buttons of the objective tracker show one icon', function()
    local button = EXUI:GetModule('objective-tracker-display'):CreateMinimizeButton(UIParent)
    for _, name in ipairs({ 'minus', 'plus' }) do
        local icon = name == 'minus' and button.iconMinus or button.iconPlus
        local left, top, _, _, right = icon:GetTexCoord()
        local expected = icons:Get(name, 10).texCoord
        Near(expected[1], left)
        Near(expected[2], right)
        Near(expected[3], top)
    end
end)

test('the search icon of the options stays at its place', function()
    EXUI:GetModule('options-main'):Show()
    Mecha.AdvanceTime(0.5)
    local panel = EXUI:GetModule('options-search-panel')
    panel:SetCompact(false)
    local center = panel.icon:GetCenter()
    Near(7 + 8, center - panel.holder:GetLeft())
    EXUI:GetModule('options-main').window:Hide()
end)
