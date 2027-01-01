---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUISkinsBigWigs
local bigWigs = EXUI:GetModule('big-wigs')

---@class EXUIStyles
local styles = EXUI:GetModule('styles')

bigWigs.skinApplied = false

local BORDER_THICKNESS = 1
local ROUNDED_STYLE = 'round-4'

---Inset fill/icon inside the PP border. Top/sides inset; bottom stays flush (bottom border is outward).
local function ApplyBarInsets(bar)
    local inset = EXUI:GetBorderInset(bar, BORDER_THICKNESS)
    local statusbar = bar.candyBarBar
    local icon = bar.candyBarIconFrame

    local reApplyIcon, reApplyAtlas
    if (icon:IsAnchoringSecret()) then
        if (bar:IsIconAtlas()) then
            reApplyAtlas = bar:GetIconAtlas()
        else
            reApplyIcon = bar:GetIcon()
        end
        icon:SetToDefaults()
    end

    statusbar:ClearAllPoints()
    icon:ClearAllPoints()

    if (bar:IsIconVisible()) then
        local iconSize = (bar.height or bar:GetHeight()) - inset
        icon:SetWidth(iconSize)
        if (bar:GetIconPosition() == 'RIGHT') then
            icon:SetPoint('TOPRIGHT', bar, 'TOPRIGHT', -inset, -inset)
            icon:SetPoint('BOTTOMRIGHT', bar, 'BOTTOMRIGHT', -inset, 0)
            statusbar:SetPoint('TOPRIGHT', icon, 'TOPLEFT', 0, 0)
            statusbar:SetPoint('BOTTOMRIGHT', icon, 'BOTTOMLEFT', 0, 0)
            statusbar:SetPoint('TOPLEFT', bar, 'TOPLEFT', inset, -inset)
            statusbar:SetPoint('BOTTOMLEFT', bar, 'BOTTOMLEFT', inset, 0)
        else
            icon:SetPoint('TOPLEFT', bar, 'TOPLEFT', inset, -inset)
            icon:SetPoint('BOTTOMLEFT', bar, 'BOTTOMLEFT', inset, 0)
            statusbar:SetPoint('TOPLEFT', icon, 'TOPRIGHT', 0, 0)
            statusbar:SetPoint('BOTTOMLEFT', icon, 'BOTTOMRIGHT', 0, 0)
            statusbar:SetPoint('TOPRIGHT', bar, 'TOPRIGHT', -inset, -inset)
            statusbar:SetPoint('BOTTOMRIGHT', bar, 'BOTTOMRIGHT', -inset, 0)
        end
    else
        statusbar:SetPoint('TOPLEFT', bar, 'TOPLEFT', inset, -inset)
        statusbar:SetPoint('BOTTOMRIGHT', bar, 'BOTTOMRIGHT', -inset, 0)
    end

    if (reApplyAtlas) then
        icon:SetAtlas(reApplyAtlas)
    elseif (reApplyIcon) then
        icon:SetTexture(reApplyIcon)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end

    if (bar:IsIconVisible()) then
        icon:Show()
    else
        icon:Hide()
    end
end

bigWigs.Init = function(self)
    if (BigWigsAPI and BigWigsAPI.RegisterBarStyle) then
        self:InstallSkin()
    else
        EXUI:RegisterEventHandler('ADDON_LOADED', 'BigWigs', function(event, addon)
            if (addon == 'BigWigs') then
                self:InstallSkin()
            end
        end)
    end
end

bigWigs.ApplyStyle = function(self, bar)
    bar.EXUI = bar.EXUI or {}
    if (not bar.EXUI.Border) then
        bar.EXUI.Border = EXUI:AddPixelPerfectBorder(bar, BORDER_THICKNESS, { layer = 'OVERLAY', register = false })
    end
    bar.EXUI.Border:Show()
    bar.EXUI.Border:SetBorderColor(0, 0, 0, 1)
    bar.EXUI.Border:SetBorderThickness(BORDER_THICKNESS)
    ApplyBarInsets(bar)
    bar.candyBarBackground:SetVertexColor(0, 0, 0, 0.7)
    bar.candyBarDuration:ClearAllPoints()
    bar.candyBarDuration:SetPoint('RIGHT', bar.candyBarBar, 'RIGHT', -5, 0)
end

bigWigs.BarStopped = function(self, bar)
    bar.EXUI.Border:Hide()
end

---Sliced art keeps its corner size on wide bars, icons stretch it whole like the other icon masks.
local function CreateRoundedArt(parent, region, sliced)
    local maskTexture, borderTexture, margins = styles:GetArt(ROUNDED_STYLE)

    local mask = parent:CreateMaskTexture()
    mask:SetTexture(maskTexture, 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
    mask:SetAllPoints(region)

    -- Lowest OVERLAY sublevel stays under the bar's texts
    local border = parent:CreateTexture(nil, 'OVERLAY', nil, -8)
    border:SetTexture(borderTexture)
    border:SetAllPoints(region)
    border:SetVertexColor(0, 0, 0, 1)

    if (sliced) then
        styles:ApplySlices(mask, margins)
        styles:ApplySlices(border, margins)
    end

    return { Mask = mask, Border = border }
end

bigWigs.ApplyRoundedStyle = function(self, bar)
    local statusbar = bar.candyBarBar
    local icon = bar.candyBarIconFrame

    bar.EXUI = bar.EXUI or {}
    if (not bar.EXUI.Rounded) then
        bar.EXUI.Rounded = {
            Bar = CreateRoundedArt(statusbar, statusbar, true),
            Icon = CreateRoundedArt(bar, icon, false),
        }
    end

    local rounded = bar.EXUI.Rounded
    statusbar:GetStatusBarTexture():AddMaskTexture(rounded.Bar.Mask)
    bar.candyBarBackground:AddMaskTexture(rounded.Bar.Mask)
    rounded.Bar.Border:Show()

    icon:AddMaskTexture(rounded.Icon.Mask)
    rounded.Icon.Border:SetShown(bar:IsIconVisible())
end

bigWigs.RoundedBarStopped = function(self, bar)
    local rounded = bar.EXUI.Rounded
    bar.candyBarBar:GetStatusBarTexture():RemoveMaskTexture(rounded.Bar.Mask)
    bar.candyBarBackground:RemoveMaskTexture(rounded.Bar.Mask)
    rounded.Bar.Border:Hide()

    bar.candyBarIconFrame:RemoveMaskTexture(rounded.Icon.Mask)
    rounded.Icon.Border:Hide()
end

bigWigs.InstallSkin = function(self)
    self.skinApplied = true

    if (BigWigsAPI and BigWigsAPI.RegisterBarStyle) then
        BigWigsAPI:RegisterBarStyle('ExalityUI', {
            apiVersion = 1,
            version = 1,
            barSpacing = 1,
            barHeight = 16,
            ApplyStyle = function(bar) self:ApplyStyle(bar) end,
            BarStopped = function(bar) self:BarStopped(bar) end,
            GetStyleName = function() return 'ExalityUI' end,
        })
        BigWigsAPI:RegisterBarStyle('ExalityUI Rounded', {
            apiVersion = 1,
            version = 1,
            barDecorationEnabled = true,
            barSpacing = 3,
            barHeight = 18,
            detachedIcon = true,
            iconOffset = 3,
            textOffsetX = 3,
            timeOffsetX = -3,
            spellIndicatorsOffset = 5,
            barBackground = { 0, 0, 0, 0.7 },
            ApplyStyle = function(bar) self:ApplyRoundedStyle(bar) end,
            BarStopped = function(bar) self:RoundedBarStopped(bar) end,
            GetStyleName = function() return 'ExalityUI Rounded' end,
        })
    end
end
