local _, EXUI = ...

local bigWigs = EXUI:GetModule('big-wigs')

local function InstallStyles()
    local registered = {}
    local previous = BigWigsAPI
    BigWigsAPI = { RegisterBarStyle = function(_, key, style) registered[key] = style end }
    bigWigs:InstallSkin()
    BigWigsAPI = previous
    return registered
end

local function CreateBar(iconVisible)
    local bar = CreateFrame('Frame', nil, UIParent)
    bar:SetSize(200, 18)
    bar:SetPoint('CENTER')
    bar.height = 18
    bar.candyBarIconFrame = bar:CreateTexture()
    bar.candyBarIconFrame:SetTexture(136243)
    bar.candyBarIconFrame:SetPoint('TOPLEFT')
    bar.candyBarIconFrame:SetSize(18, 18)
    bar.candyBarBar = CreateFrame('StatusBar', nil, bar)
    bar.candyBarBar:SetStatusBarTexture([[Interface\Buttons\WHITE8X8]])
    bar.candyBarBar:SetPoint('TOPLEFT', 18, 0)
    bar.candyBarBar:SetPoint('BOTTOMRIGHT')
    bar.candyBarBackground = bar.candyBarBar:CreateTexture(nil, 'BACKGROUND')
    bar.candyBarBackground:SetAllPoints()
    bar.candyBarDuration = bar.candyBarBar:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    bar.IsIconVisible = function() return iconVisible end
    bar.GetIconPosition = function() return 'LEFT' end
    return bar
end

local function MaskCounts(bar)
    return bar.candyBarBar:GetStatusBarTexture():GetNumMaskTextures(),
        bar.candyBarBackground:GetNumMaskTextures(),
        bar.candyBarIconFrame:GetNumMaskTextures()
end

test('the rounded BigWigs style masks the bar and cleans up when it stops', function()
    local rounded = InstallStyles()['ExalityUI Rounded']
    local bar = CreateBar(true)

    for _ = 1, 2 do
        rounded.ApplyStyle(bar)
        local fill, background, icon = MaskCounts(bar)
        assertEquals(1, fill)
        assertEquals(1, background)
        assertEquals(1, icon)
        assertTrue(bar.EXUI.Rounded.Bar.Border:IsShown())
        assertTrue(bar.EXUI.Rounded.Icon.Border:IsShown())

        rounded.BarStopped(bar)
        fill, background, icon = MaskCounts(bar)
        assertEquals(0, fill + background + icon)
        assertFalse(bar.EXUI.Rounded.Bar.Border:IsShown())
        assertFalse(bar.EXUI.Rounded.Icon.Border:IsShown())
    end
end)

test('the rounded BigWigs style has no icon border without an icon', function()
    local bar = CreateBar(false)
    InstallStyles()['ExalityUI Rounded'].ApplyStyle(bar)
    assertFalse(bar.EXUI.Rounded.Icon.Border:IsShown())
end)

test('a BigWigs bar can switch between both styles', function()
    local registered = InstallStyles()
    local bar = CreateBar(true)

    registered['ExalityUI'].ApplyStyle(bar)
    assertTrue(bar.EXUI.Border.Top:IsShown())
    registered['ExalityUI'].BarStopped(bar)
    assertFalse(bar.EXUI.Border.Top:IsShown())

    registered['ExalityUI Rounded'].ApplyStyle(bar)
    registered['ExalityUI Rounded'].BarStopped(bar)
    registered['ExalityUI'].ApplyStyle(bar)
    assertTrue(bar.EXUI.Border.Top:IsShown())
    assertEquals(0, (MaskCounts(bar)))
end)
