---@class ExalityUI
local EXUI = select(2, ...)

---@class ExalityFrames
local EXFrames = EXUI.EXFrames

local L = EXUI.L

---@class EXUIData
local data = EXUI:GetModule('data')

---@class EXUIOptionsModuleSelector
local optionsModuleSelector = EXUI:GetModule('options-module-selector')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

---@class EXUIOptionsCatalog
local catalog = EXUI:GetModule('options-catalog')

---@class EXUIOptionsHistory
local history = EXUI:GetModule('options-history')

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUIEditor
local editor = EXUI:GetModule('editor')

---@class EXUICharacterSettings
local characterSettings = EXUI:GetModule('character-settings')

---@class EXUIProfiles
local profiles = EXUI:GetModule('profiles')

---@class EXUIChangelog
local changelog = EXUI:GetModule('changelog')

---@class EXUIOptionsSearchPanel
local searchPanel = EXUI:GetModule('options-search-panel')

---@class EXUICopyLinkDialog
local copyLinkDialog = EXUI:GetModule('copy-link-dialog')

----------------

---@class EXUIOptionsMain
local optionsMain = EXUI:GetModule('options-main')

local ASSETS = {
    topBar = [[Interface/Addons/ExalityUI/Options/Assets/top-bar.png]],
    mainBg = [[Interface/Addons/ExalityUI/Options/Assets/main-bg_2.png]],
    sidebarBg = [[Interface/Addons/ExalityUI/Options/Assets/sidebar-bg.png]],
    expandBg = [[Interface/Addons/ExalityUI/Options/Assets/expand-bg.png]],
    iconClose = [[Interface/Addons/ExalityUI/Options/Assets/icon-close.png]],
    iconCharacter = [[Interface/Addons/ExalityUI/Options/Assets/icon-character.png]],
    iconReset = [[Interface/Addons/ExalityUI/Options/Assets/icon-reset.png]],
    iconProfiles = [[Interface/Addons/ExalityUI/Options/Assets/icon-profiles.png]],
    iconEditMode = [[Interface/Addons/ExalityUI/Options/Assets/icon-editmode.png]],
    iconChevron = [[Interface/Addons/ExalityUI/Options/Assets/icon-chevron-right.png]],
    iconUndo = [[Interface/Addons/ExalityUI/Options/Assets/icon-undo.png]],
    iconRedo = [[Interface/Addons/ExalityUI/Options/Assets/icon-redo.png]],
}

local LAYOUT = {
    window = { 980, 755 },
    expanded = { nav = 198 },
    compact = { nav = 36 },
}

local NAV_ANIM_DURATION = 0.2
local NAV_PANEL_INSET = 8
-- Compact rail is 36. The icon button is 30, so 3px each side. The old 8px inset left a 20px clip.
local COMPACT_SCROLL_INSET = 3
local NAV_TOGGLE_WIDTH = 17
local NAV_TOGGLE_HEIGHT = 71
local NAV_TOGGLE_ICON_SIZE = 14
local SIDEBAR_GAP = 0
local SIDEBAR_VERTICAL_INSET = 4
local DISCORD_INVITE_URL = 'https://discord.gg/F8bhZUvQfz'

local HEADER_ICON_SIZE = 18
local MODE_TOGGLE_LABEL_GAP = 10
local BACKING_ALPHA = 0.6
local PAGE_HINT_GAP = 12
local HISTORY_BUTTON_SIZE = 28
local HISTORY_ICON_SIZE = 16
local HISTORY_GAP = 16
-- The logo left of the title
local HEADER_TITLE_INSET = 40

local HEADER_BUTTON = {
    close = { 0.34, 0.08, 0.08, 1 },
    profiles = {
        color = { 0.11, 0.13, 0.20, 1 },
        hover = { 0.15, 0.18, 0.28, 1 },
    },
    editMode = {
        color = { 0.20, 0.13, 0.09, 1 },
        hover = { 0.28, 0.18, 0.11, 1 },
    },
}

optionsMain.window = nil
optionsMain.sidebar = nil
optionsMain.isNavCompact = false
optionsMain.LAYOUT = LAYOUT
optionsMain.ASSETS = ASSETS

optionsMain.ApplyHeaderButtonChrome = function(self, window)
    if not window or not window.close or not window.close.bg then
        return
    end
    local closeBg = window.close.bg
    if window.close.icon then
        window.close.icon:SetSize(HEADER_ICON_SIZE, HEADER_ICON_SIZE)
    end
    closeBg:SetVertexColor(unpack(HEADER_BUTTON.close))
    window.close:SetScript('OnEnter', function()
        closeBg:SetVertexColor(unpack(EXFrames.Theme.dangerHover))
    end)
    window.close:SetScript('OnLeave', function()
        closeBg:SetVertexColor(unpack(HEADER_BUTTON.close))
    end)
end

---@param text string|function a function is asked for the text on every hover
local function AddHeaderTooltip(button, text)
    local isDynamic = type(text) == 'function'
    local tooltip = EXFrames:GetFrame('tooltip'):Get({ text = isDynamic and '' or text }, button)
    button.UpdateTooltip = isDynamic and function()
        tooltip:SetText(text())
    end or nil
    button:HookScript('OnEnter', function()
        if isDynamic then
            tooltip:SetText(text())
        end
        tooltip:ShowTooltip()
    end)
    button:HookScript('OnLeave', function()
        tooltip:HideTooltip()
    end)
end

optionsMain.ApplySidebarLayout = function(self, navWidth)
    if not self.sidebar or not self.window then
        return
    end
    self.sidebar:SetWidth(navWidth)
    self.sidebar:ClearAllPoints()
    self.sidebar:SetPoint('TOPRIGHT', self.window, 'TOPLEFT', -SIDEBAR_GAP, -SIDEBAR_VERTICAL_INSET)
    self.sidebar:SetPoint('BOTTOMRIGHT', self.window, 'BOTTOMLEFT', -SIDEBAR_GAP, SIDEBAR_VERTICAL_INSET)
end

optionsMain.UpdateNavToggleIcon = function(self)
    if not self.navToggleIcon then
        return
    end
    if self.isNavCompact then
        self.navToggleIcon:SetRotation(math.rad(180))
    else
        self.navToggleIcon:SetRotation(0)
    end
end

optionsMain.UpdateNavToggleLayout = function(self)
    if not self.navToggle or not self.menuScroll or not self.sidebar then
        return
    end

    self.navToggle:ClearAllPoints()
    self.navToggle:SetSize(NAV_TOGGLE_WIDTH, NAV_TOGGLE_HEIGHT)
    self.navToggle:SetPoint('RIGHT', self.sidebar, 'LEFT', 0, 0)

    self.menuScroll:ClearAllPoints()
    local sideInset = self.isNavCompact and COMPACT_SCROLL_INSET or 0
    local rightInset = self.isNavCompact and COMPACT_SCROLL_INSET or NAV_PANEL_INSET
    self.menuScroll:SetPoint('TOPLEFT', sideInset, -NAV_PANEL_INSET - searchPanel.HEIGHT)
    self.menuScroll:SetPoint('BOTTOMRIGHT', -rightInset, NAV_PANEL_INSET)
    self.menuScroll.hideScrollbar = self.isNavCompact and true or false
    if self.menuScroll.UpdateScrollbar then
        self.menuScroll:UpdateScrollbar()
    end

    searchPanel:SetCompact(self.isNavCompact)
    self:UpdateNavToggleIcon()
end

optionsMain.SetPageTitle = function(self, moduleName)
    self.pageName = moduleName
    if self.window then
        self.window:SetTitle(moduleName and optionsController:GetDisplayName(moduleName) or '')
        self:UpdateHistoryButtons()
        self:UpdatePageHint()
    end
end

---Says in plain words what the open page is about, next to its title. Simple mode only.
optionsMain.UpdatePageHint = function(self)
    local window = self.window
    local hint = window.exuiPageHint
    if not hint then
        hint = window.titleBar:CreateFontString(nil, 'OVERLAY')
        hint:SetFont(EXFrames.assets.font.default(), 11, '')
        hint:SetTextColor(unpack(EXFrames.Theme.textMuted))
        hint:SetJustifyH('LEFT')
        hint:SetWordWrap(false)
        hint:SetPoint('LEFT', window.title, 'RIGHT', PAGE_HINT_GAP, 0)
        window.exuiPageHint = hint
    end
    hint:SetPoint('RIGHT', self.backButton:IsShown() and self.backButton or self.resetPageButton, 'LEFT', -PAGE_HINT_GAP, 0)
    local isSimple = data:GetOptionsMode() == 'simple'
    hint:SetText(isSimple and catalog:GetTooltip(self.pageName) or '')
end

optionsMain.GetScale = function(self)
    local scale = ExalityUICharData and ExalityUICharData.optionsWindowScale
    if type(scale) ~= 'number' then
        return 1
    end
    return math.max(0.6, math.min(1.4, scale))
end

optionsMain.ApplyScale = function(self, scale)
    scale = scale or self:GetScale()
    if self.window then
        self.window:SetScale(scale)
    end
end

optionsMain.SetScale = function(self, scale)
    scale = math.max(0.6, math.min(1.4, scale or 1))
    ExalityUICharData.optionsWindowScale = scale
    data:Save()
    self:ApplyScale(scale)
end

---@param isTemporary? boolean Leaves the saved preference alone
optionsMain.SetNavCompact = function(self, compact, animate, isTemporary)
    if self.isNavCompact == compact then
        return
    end
    self.isNavCompact = compact

    if not isTemporary then
        searchPanel.compactAfter = nil
        ExalityUICharData.optionsNavCompact = compact
        data:Save()
    end

    local fromWidth = compact and LAYOUT.expanded.nav or LAYOUT.compact.nav
    local toWidth = compact and LAYOUT.compact.nav or LAYOUT.expanded.nav

    optionsModuleSelector:HideFlyout()

    local finish = function()
        if self.menuScroll then
            self.menuScroll:SetScrollbarSuppressed(false)
        end
        self:ApplySidebarLayout(toWidth)
        self:UpdateNavToggleLayout()
        if compact then
            optionsModuleSelector:Relayout()
        end
        optionsModuleSelector:UpdateScroll()
    end

    if not animate or not self.sidebar then
        optionsModuleSelector:SetCompactMode(compact)
        finish()
        return
    end

    optionsModuleSelector:SetCompactMode(compact)
    self:UpdateNavToggleLayout()
    if self.menuScroll then
        self.menuScroll:SetScrollbarSuppressed(true)
    end

    local elapsed = 0
    self.sidebar:SetScript('OnUpdate', function(sidebar, dt)
        elapsed = elapsed + dt
        local t = math.min(elapsed / NAV_ANIM_DURATION, 1)
        local width = fromWidth + (toWidth - fromWidth) * t
        self:ApplySidebarLayout(width)
        if t >= 1 then
            sidebar:SetScript('OnUpdate', nil)
            finish()
        end
    end)
end

optionsMain.CreateSidebar = function(self, window)
    local sidebar = CreateFrame('Frame', nil, window)
    sidebar:SetFrameLevel(window:GetFrameLevel() + 1)

    local bg = sidebar:CreateTexture(nil, 'BACKGROUND')
    bg:SetTexture(ASSETS.sidebarBg)
    bg:SetVertexColor(1, 1, 1, 1)
    bg:SetTexCoord(0, 1, 0, 1)
    bg:SetTextureSliceMargins(16, 16, 16, 16)
    bg:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    bg:SetAllPoints()
    sidebar.bg = bg

    local menuScroll = EXFrames:GetFrame('smooth-scroll-frame'):Create(sidebar)
    local navToggle = CreateFrame('Button', nil, sidebar)
    navToggle:SetSize(NAV_TOGGLE_WIDTH, NAV_TOGGLE_HEIGHT)
    navToggle:SetFrameLevel(sidebar:GetFrameLevel() + 5)

    local toggleBg = navToggle:CreateTexture(nil, 'BACKGROUND')
    toggleBg:SetTexture(ASSETS.expandBg)
    toggleBg:SetAllPoints()

    local toggleIcon = navToggle:CreateTexture(nil, 'OVERLAY')
    toggleIcon:SetTexture(ASSETS.iconChevron)
    toggleIcon:SetSize(NAV_TOGGLE_ICON_SIZE, NAV_TOGGLE_ICON_SIZE)
    toggleIcon:SetPoint('CENTER')
    self.navToggleIcon = toggleIcon

    navToggle:SetScript('OnClick', function()
        self:SetNavCompact(not self.isNavCompact, true)
    end)

    self.sidebar = sidebar
    self.menuScroll = menuScroll
    self.menuContainer = menuScroll.child
    self.navToggle = navToggle

    window:HookScript('OnHide', function()
        optionsModuleSelector:HideFlyout()
    end)

    return sidebar
end

optionsMain.CreateModeToggle = function(self, window)
    local toggle = EXFrames:GetFrame('toggle'):Create({
        text = L['Advanced Options'],
        value = data:GetOptionsMode() == 'advanced',
    }, window.titleBar)
    toggle:SetPoint('RIGHT', -12, 0)
    toggle:SetFrameWidth(toggle.switch:GetWidth() + MODE_TOGGLE_LABEL_GAP + toggle.label:GetUnboundedStringWidth())
    toggle.onChange = function(value)
        self:SetAdvancedMode(value)
    end
    AddHeaderTooltip(toggle, L['Shows fine tuning settings like offsets, spacing and strata.'])
    self.modeToggle = toggle
end

optionsMain.CreateCharacterToggle = function(self, window)
    local toggle = EXFrames:GetFrame('toggle'):Create({
        text = L['Only This Character'],
        value = characterSettings:IsEnabled(),
    }, window.titleBar)
    toggle:SetPoint('RIGHT', self.modeToggle, 'LEFT', -HISTORY_GAP, 0)
    local icon = toggle:CreateTexture(nil, 'OVERLAY')
    icon:SetTexture(ASSETS.iconCharacter)
    icon:SetSize(HISTORY_ICON_SIZE, HISTORY_ICON_SIZE)
    icon:SetPoint('LEFT', toggle.switch, 'RIGHT', MODE_TOGGLE_LABEL_GAP, 0)
    toggle.SetCompact = function(f, isCompact)
        icon:SetShown(isCompact)
        f.label:SetShown(not isCompact)
        f:SetFrameWidth(f.switch:GetWidth() + MODE_TOGGLE_LABEL_GAP
            + (isCompact and HISTORY_ICON_SIZE or f.label:GetUnboundedStringWidth()))
    end
    toggle:SetCompact(false)
    toggle.onChange = function(value)
        characterSettings:SetEnabled(value and true or false)
    end
    AddHeaderTooltip(toggle, L['Only This Character'] .. '\n' .. L['What you change or move while this is on is saved for this character only. Everything else still follows the profile. It turns off when the UI reloads.'])
    characterSettings:Observe('enabled', function(value)
        toggle.suppressOnChange = true
        toggle:SetValue('value', value)
        toggle.suppressOnChange = nil
    end)
    self.characterToggle = toggle
end

optionsMain.SetAdvancedMode = function(self, isAdvanced)
    data:SetOptionsMode(isAdvanced and 'advanced' or 'simple')
    self:UpdatePageHint()
    optionsFields:Refresh()
    searchPanel:Rebuild()
end

optionsMain.SyncModeToggle = function(self)
    self.modeToggle.suppressOnChange = true
    self.modeToggle:SetValue('value', data:GetOptionsMode() == 'advanced')
    self.modeToggle.suppressOnChange = nil
end

optionsMain.CreateBackButton = function(self, window)
    local theme = EXUI.const.theme
    local button = EXFrames:GetFrame('simple-button'):Create(window.titleBar)
    button:SetOptionData({
        label = L['Back to Edit Mode'],
        icon = { texture = EXUI.const.textures.frame.icons.chevronLeft, width = 10, height = 10 },
        color = theme.accentDark,
        hoverColor = theme.accent,
        hoverBorderColor = theme.accentLight,
        onClick = function()
            self:BackToEditMode()
        end,
    })
    button:SetSize(button.text:GetUnboundedStringWidth() + 36, 24)
    button:SetPoint('RIGHT', self.resetPageButton, 'LEFT', -HISTORY_GAP / 2, 0)
    button:Hide()
    self.backButton = button
end

local function CreateHistoryButton(parent, icon, onClick, getText)
    local button = CreateFrame('Button', nil, parent)
    button:SetSize(HISTORY_BUTTON_SIZE, HISTORY_BUTTON_SIZE)
    -- Disabled buttons explain themselves too
    button:SetMotionScriptsWhileDisabled(true)
    button.icon = button:CreateTexture(nil, 'ARTWORK')
    button.icon:SetTexture(icon)
    button.icon:SetSize(HISTORY_ICON_SIZE, HISTORY_ICON_SIZE)
    button.icon:SetPoint('CENTER')
    button.UpdateColor = function(self)
        local isEnabled = self:IsEnabled()
        self.icon:SetVertexColor(unpack(isEnabled and self:IsMouseOver() and EXFrames.Theme.accentLight or EXFrames.Theme.white))
        self.icon:SetAlpha(isEnabled and 1 or 0.3)
    end
    button:SetScript('OnEnter', button.UpdateColor)
    button:SetScript('OnLeave', button.UpdateColor)
    button:SetScript('OnClick', onClick)
    AddHeaderTooltip(button, getText)
    return button
end

optionsMain.CreateHistoryButtons = function(self, window)
    -- Search results cover the page that is about to change
    local function closeSearch()
        if searchPanel.results:IsShown() then
            searchPanel:Close(true)
        end
    end
    local redo = CreateHistoryButton(window.titleBar, ASSETS.iconRedo, function()
        closeSearch()
        history:Redo()
    end, function()
        return history:GetRedoText()
    end)
    redo:SetPoint('RIGHT', self.characterToggle, 'LEFT', -HISTORY_GAP, 0)
    local undo = CreateHistoryButton(window.titleBar, ASSETS.iconUndo, function()
        closeSearch()
        history:Undo()
    end, function()
        return history:GetUndoText()
    end)
    undo:SetPoint('RIGHT', redo, 'LEFT')

    local resetPage = CreateFrame('Button', nil, window.titleBar)
    resetPage:SetPoint('RIGHT', undo, 'LEFT', -HISTORY_GAP / 2, 0)
    resetPage.text = resetPage:CreateFontString(nil, 'OVERLAY')
    resetPage.text:SetFont(EXFrames.assets.font.default(), 11, 'OUTLINE')
    resetPage.text:SetPoint('CENTER')
    resetPage.text:SetTextColor(unpack(EXFrames.Theme.white))
    resetPage:SetScript('OnEnter', function(button)
        button.text:SetTextColor(unpack(EXFrames.Theme.accentLight))
    end)
    resetPage:SetScript('OnLeave', function(button)
        button.text:SetTextColor(unpack(EXFrames.Theme.white))
    end)
    resetPage:SetScript('OnClick', function()
        closeSearch()
        history:ConfirmResetPage()
    end)
    AddHeaderTooltip(resetPage, L['Puts the marked settings on this page back to their default. You see the list first.'])

    self.undoButton, self.redoButton, self.resetPageButton = undo, redo, resetPage
    history.onUpdate = function()
        self:UpdateHistoryButtons()
    end
    self:UpdateHistoryButtons()
end

optionsMain.UpdateHistoryButtons = function(self)
    self.undoButton:SetEnabled(history:CanUndo())
    self.redoButton:SetEnabled(history:CanRedo())
    self.undoButton:UpdateColor()
    self.redoButton:UpdateColor()
    self.undoButton:UpdateTooltip()
    self.redoButton:UpdateTooltip()

    local count = #history:GetChangedEntries()
    local button = self.resetPageButton
    button:SetShown(count > 0)
    local function setText(text)
        button.text:SetText(text)
        button:SetSize(count > 0 and button.text:GetUnboundedStringWidth() + 8 or 1, HISTORY_BUTTON_SIZE)
    end
    setText(string.format(L['Reset this page (%d)'], count))

    -- Long translations and the way back to Edit Mode need more room than there is
    self.characterToggle:SetCompact(false)
    if not self:HeaderFits() then
        self.characterToggle:SetCompact(true)
    end
    if count > 0 and not self:HeaderFits() then
        setText(string.format('|T%s:%d|t %d', ASSETS.iconReset, HISTORY_ICON_SIZE, count))
    end
end

optionsMain.HeaderFits = function(self)
    local window = self.window
    if not window or not self.backButton then
        return true
    end
    local used = window.title:GetUnboundedStringWidth() + HEADER_TITLE_INSET + self.modeToggle:GetWidth()
        + self.characterToggle:GetWidth() + HISTORY_BUTTON_SIZE * 2 + self.resetPageButton:GetWidth() + HISTORY_GAP * 4
    if self.backButton:IsShown() then
        used = used + self.backButton:GetWidth() + HISTORY_GAP
    end
    return used <= window.titleBar:GetWidth()
end

---The background art is slightly see-through. A second copy behind it keeps the game world from competing with the text.
optionsMain.AddBacking = function(self, window)
    local backing = window:CreateTexture(nil, 'BACKGROUND', nil, -8)
    backing:SetTexture(ASSETS.mainBg)
    backing:SetTextureSliceMargins(24, 24, 24, 24)
    backing:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    backing:SetAllPoints()
    backing:SetAlpha(BACKING_ALPHA)
end

---Close an ExalityFrames window with Escape. UISpecialFrames hides frames directly, so a named proxy
---stands in for the window and closes it through HideWindow (keeps onClose cleanup).
optionsMain.RegisterEscapeClose = function(self, window, name)
    local proxy = CreateFrame('Frame', name, UIParent)
    proxy:Hide()
    proxy:SetScript('OnHide', function()
        if proxy:IsShown() then
            return
        end
        if window:IsShown() and not window.fadeOut:IsPlaying() then
            window:HideWindow()
        end
    end)
    window:HookScript('OnShow', function()
        proxy:Show()
    end)
    window:HookScript('OnHide', function()
        if not window:IsShown() then
            proxy:Hide()
        end
    end)
    if window:IsShown() then
        proxy:Show()
    end
    tinsert(UISpecialFrames, name)
end

local COMBAT_CLOSE_EVENT_ID = 'options-combat-close'
local combatCloseWindows = {}

local function AnyCombatCloseWindowShown()
    for _, window in ipairs(combatCloseWindows) do
        if window:IsShown() then
            return true
        end
    end
    return false
end

local function CloseWindowsForCombat()
    EXUI:UnregisterEventHandler('PLAYER_REGEN_DISABLED', COMBAT_CLOSE_EVENT_ID)
    local closed = false
    for _, window in ipairs(combatCloseWindows) do
        if window:IsShown() and not window.fadeOut:IsPlaying() then
            window:HideWindowImmediate()
            closed = true
        end
    end
    EXUI:GetModule('share'):HideDialog()
    EXFrames:GetFrame('list-menu-frame'):Hide()
    if closed then
        EXUI.utils.printOut(L['Options closed because you entered combat.'])
    end
end

---Settings windows close when combat starts, so nothing is changed mid fight.
optionsMain.RegisterCombatClose = function(self, window)
    tinsert(combatCloseWindows, window)
    window:HookScript('OnShow', function()
        EXUI:RegisterEventHandler('PLAYER_REGEN_DISABLED', COMBAT_CLOSE_EVENT_ID, CloseWindowsForCombat)
    end)
    window:HookScript('OnHide', function()
        if not AnyCombatCloseWindowShown() then
            EXUI:UnregisterEventHandler('PLAYER_REGEN_DISABLED', COMBAT_CLOSE_EVENT_ID)
        end
    end)
    if window:IsShown() then
        EXUI:RegisterEventHandler('PLAYER_REGEN_DISABLED', COMBAT_CLOSE_EVENT_ID, CloseWindowsForCombat)
    end
end

---Opens the page of a frame picked in Edit Mode, with a button that leads back.
optionsMain.OpenPageFromEditMode = function(self, moduleName, tabID, itemID)
    self:Show()
    if not self.window or not self.window:IsShown() then
        return
    end
    optionsFields:OpenPage(moduleName, tabID, itemID)
end

optionsMain.BackToEditMode = function(self)
    if editor:EnableEditor() then
        self.window:HideWindow()
    end
end

optionsMain.ToggleEditMode = function(self)
    if editor:IsEditorEnabled() then
        editor:DisableEditor()
        return
    end
    if editor.resumeKey then
        self:BackToEditMode()
        return
    end
    local wasShown = self.window and self.window:IsShown() or false
    if not editor:EnableEditor() then
        return
    end
    self.reopenAfterEditMode = wasShown
    if self.reopenAfterEditMode then
        self.window:HideWindow()
    end
end

optionsMain.CreateWindow = function(self)
    local isCompact = ExalityUICharData.optionsNavCompact or false
    local navWidth = isCompact and LAYOUT.compact.nav or LAYOUT.expanded.nav

    local window = EXFrames:GetFrame('window-frame'):Create({
        size = LAYOUT.window,
        title = optionsController:GetDisplayName(optionsController:GetSelectedModuleName()),
        versionBottom = true,
        onVersionClick = function()
            changelog:Show()
        end,
        discordLink = {
            label = 'Discord',
            url = DISCORD_INVITE_URL,
            onClick = function(url)
                copyLinkDialog:Show(url, 'Discord')
            end,
        },
        onClose = function()
            if not editor:IsEditorEnabled() then
                editor.resumeKey = nil
                self.reopenAfterEditMode = false
                if InCombatLockdown() then
                    EXUI:RegisterEventHandler('PLAYER_REGEN_ENABLED', 'options-unforce', function()
                        EXUI:UnregisterEventHandler('PLAYER_REGEN_ENABLED', 'options-unforce')
                        EXUI:GetModule('uf-core'):UnforceAll()
                    end)
                else
                    EXUI:GetModule('uf-core'):UnforceAll()
                end
            end
            optionsModuleSelector:HideFlyout()
        end,
        headerTexture = ASSETS.topBar,
        backgroundTexture = ASSETS.mainBg,
        closeIcon = ASSETS.iconClose,
        headerInset = 5,
        headerButtonGap = 5,
    })

    self.isNavCompact = isCompact
    self.window = window
    window:SetClipsChildren(false)

    local profilesButton = window:AddHeaderButton({
        onClick = function()
            profiles:Show()
        end,
        icon = { texture = ASSETS.iconProfiles, width = HEADER_ICON_SIZE, height = HEADER_ICON_SIZE },
        color = HEADER_BUTTON.profiles.color,
        hoverColor = HEADER_BUTTON.profiles.hover,
    })
    AddHeaderTooltip(profilesButton, L['Profiles'])
    local editModeButton = window:AddHeaderButton({
        onClick = function()
            self:ToggleEditMode()
        end,
        icon = { texture = ASSETS.iconEditMode, width = HEADER_ICON_SIZE, height = HEADER_ICON_SIZE },
        color = HEADER_BUTTON.editMode.color,
        hoverColor = HEADER_BUTTON.editMode.hover,
    })
    AddHeaderTooltip(editModeButton, L['Edit Mode'])

    window:AddFooterLink({
        label = L['Setup'],
        onClick = function()
            EXUI:GetModule('onboarding'):Show()
        end,
    })
    self:CreateModeToggle(window)
    self:CreateCharacterToggle(window)
    self:CreateHistoryButtons(window)
    self:CreateBackButton(window)
    self:AddBacking(window)

    self:ApplyHeaderButtonChrome(window)

    self:CreateSidebar(window)
    searchPanel:Create(window, self.sidebar)
    self:ApplySidebarLayout(navWidth)
    self:UpdateNavToggleLayout()
    self:ApplyScale()

    optionsModuleSelector:Create(self.menuScroll, window)
    if isCompact then
        optionsModuleSelector:SetCompactMode(true)
    end

    optionsFields:Create(window.container)

    editor.onExitEditMode = function()
        if not optionsMain.reopenAfterEditMode then
            return
        end
        optionsMain.reopenAfterEditMode = false
        optionsMain:Show()
        optionsController:SetSelectedModule(optionsController:GetSelectedModuleName())
    end

    window:HookScript('OnHide', function()
        local selected = optionsController:GetSelectedModule()
        if not window:IsShown() and selected and selected.module.OnOptionsClosed then
            selected.module:OnOptionsClosed()
        end
    end)

    self:RegisterEscapeClose(window, 'ExalityUIOptionsEscape')
    self:RegisterCombatClose(window)

    optionsController:Observe('selectedModule', function(value)
        optionsMain:SetPageTitle(value)
    end)

    return window
end

optionsMain.Show = function(self)
    if InCombatLockdown() then
        EXUI.utils.printOut(L['You cannot open options during combat.'])
        return
    end
    if not self.window then
        self.window = self:CreateWindow()
    end
    self.backButton:SetShown(editor.resumeKey ~= nil)
    self:SetPageTitle(optionsController:GetSelectedModuleName())
    self:SyncModeToggle()
    self.window:ShowWindow()
    optionsFields:RefreshFields()
    C_Timer.After(0, function()
        if self.window and self.window:IsShown() then
            if self.isNavCompact then
                optionsModuleSelector:Relayout()
            end
            optionsModuleSelector:UpdateScroll()
            optionsFields:RefreshFields()
        end
    end)
end
