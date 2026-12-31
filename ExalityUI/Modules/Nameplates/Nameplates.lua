---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUINameplatesCore
local npCore = EXUI:GetModule('np-core')

---@class EXUINameplatesDriver
local driver = EXUI:GetModule('np-driver')

---@class EXUINameplatesOptions
local npOptions = EXUI:GetModule('np-options')

---@class EXUINameplatesModule
local nameplates = EXUI:GetModule('nameplates')

nameplates.enabled = false

nameplates.ApplyCVars = function(self)
    if not self.enabled then
        return
    end
    EXUI:GetModule('np-cvars'):ApplyAll(npCore:GetDB())
end

nameplates.Init = function(self)
    npCore:EnsureDB()
    EXUI:GetModule('np-element-custom-texts'):Init()
    EXUI:GetModule('np-auras'):Init()
    EXUI:GetModule('np-preview'):Init()
    optionsController:RegisterModule(self)
    local styles = EXUI:GetModule('styles')
    styles:RegisterCallback(function()
        if self.enabled then
            npCore:UpdateAllPlates()
        end
    end)
    for order, target in ipairs({
        { id = 'np-frames', label = 'Nameplates', key = 'frameStyle' },
        { id = 'np-castbars', label = 'Nameplate Cast Bars', key = 'castbarStyle' },
    }) do
        styles:RegisterTarget(target.id, {
            label = target.label,
            order = 10 + order,
            get = function() return npCore:GetValue(target.key) end,
            set = function(styleID)
                npCore:SetValue(target.key, styleID)
                if self.enabled then
                    npCore:UpdateAllPlates()
                end
            end,
        })
    end

    if npCore:GetValue('enable') then
        self:Enable()
    end

    C_Timer.After(1, function()
        nameplates:ApplyCVars()
    end)
end

nameplates.GetName = function()
    return 'Nameplates'
end

nameplates.GetOrder = function()
    return 25
end

nameplates.GetProfileExportSpec = function()
    return { id = 'nameplates', keys = { 'nameplates' } }
end

nameplates.useTabs = true
nameplates.useSplitView = true

nameplates.GetTabs = function(self)
    return npOptions:GetTabs()
end

nameplates.HasSplitView = function(self, tabId)
    return npOptions:HasSplitView(tabId)
end

nameplates.GetSplitViewItems = function(self)
    return npOptions:GetSplitViewItems()
end

nameplates.GetModuleToggle = function()
    return EXUI:GetModule('np-options-general'):GetModuleToggle()
end

nameplates.GetOptions = function(self, tabId, itemId)
    return npOptions:GetOptions(tabId, itemId)
end

nameplates.HandleOptions = function(self)
    EXUI:GetModule('options-fields'):RefreshOptions()
end

nameplates.RefreshCurrentView = function(self)
    EXUI:GetModule('options-fields'):RefreshOptionsDelayed()
end

nameplates.UpdateOptionsChrome = function(self)
    EXUI:GetModule('np-preview'):Show()
    EXUI:GetModule('np-preview'):Refresh()
end

nameplates.TeardownOptionsChrome = function(self)
    EXUI:GetModule('np-preview'):Hide()
end

nameplates.Enable = function(self)
    if self.enabled then
        return
    end
    self.enabled = true
    npCore:UpdateHealthCurve()
    self:ApplyCVars()
    EXUI:GetModule('np-auras-apply'):Init()
    driver:Enable()
end
