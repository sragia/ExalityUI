---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

---@class EXUIOnboardingLayout
local layout = EXUI:GetModule('onboarding-layout')

---@class EXUIOnboardingPreset
local ownPreset = EXUI:GetModule('onboarding-preset')

-- Ready-made UIs. Each one is a set of answers to the guided setup, so it fits every class, screen and client.
---@class EXUIOnboardingPresets
local presets = EXUI:GetModule('onboarding-presets')

local PICTURES = [[Interface/AddOns/ExalityUI/Assets/Images/Presets/]]
local GAME_WINDOWS = { 'bags', 'characterFrame', 'talents', 'questLog', 'merchant', 'lootWindow', 'lootRolls' }

presets.PICTURE_ASPECT = 9 / 16

-- id: also the name of its pictures. base: starting point of layout.PRESETS. off: features that stay the game's own.
local LIST = {
    {
        id = 'clean',
        name = function() return L['Clean'] end,
        description = function()
            return L['Dark, quiet and out of the way. Your cooldowns sit under your character and the action bars only show when you point at them.']
        end,
        style = 'round-6',
        base = 'cooldowns',
        choices = {
            healthColor = 'dark',
            cooldowns = 'two',
            barVisibility = 'hover',
            minimap = 'round',
            minimapSize = 200,
            healthText = 'percent',
            chatSize = 'small',
        },
    },
    {
        id = 'overview',
        name = function() return L['Everything in View'] end,
        description = function()
            return L['Bars, health and meters always on screen, with buttons in the middle where you look. Good if you like to see it all.']
        end,
        style = 'cut-6',
        base = 'bars',
        choices = {
            bars = 'blocks',
            portrait = true,
            targetDebuffs = 'bars',
            meters = 'two',
            infoPlace = 'top',
            xpBar = 'bottom',
            plateSize = 'large',
        },
    },
    {
        id = 'classic',
        name = function() return L['Classic Feel'] end,
        description = function()
            return L['Everything where the game has always had it, just tidier. Bags, talents and other windows stay the game\'s own.']
        end,
        base = 'classic',
        choices = {
            barCount = 4,
            portrait = true,
            castbar = 'center',
            defensives = false,
            minimap = 'circle',
            minimapSize = 200,
            xpBar = 'bottom',
            healthText = 'amount',
        },
        off = GAME_WINDOWS,
    },
}

-- For healers: the group goes to the middle of the screen, whatever the preset.
local HEALER = { layout = 'healer', group = 'center', raid = 'rows', cooldowns = 'essential', resource = 'bar' }

presets.List = function(self)
    return LIST
end

presets.Get = function(self, id)
    for _, preset in ipairs(LIST) do
        if preset.id == id then
            return preset
        end
    end
end

presets.GetPicture = function(self, id)
    return PICTURES .. id .. '.png'
end

-- The author's own UI is a profile, not a set of answers. See Preset.lua.
presets.HasOwn = function(self)
    return ownPreset:IsAvailable()
end

presets.Apply = function(self, pending, id, healer)
    local preset = self:Get(id)
    local choices = pending.choices
    for _, values in ipairs({ layout.PRESETS[preset.base], preset.choices, healer and HEALER or {} }) do
        for key, value in pairs(values) do
            choices[key] = value
        end
    end
    -- Blocks in the middle would push the group down.
    if healer and choices.bars == 'blocks' then
        choices.bars = 'stack'
    end
    for _, feature in ipairs(preset.off or {}) do
        if pending.features[feature] ~= nil then
            pending.features[feature] = false
        end
    end
    pending.style = preset.style or pending.style
end

-- Without cooldowns from the game there may be nothing else on screen to show the spells.
presets.KeepBars = function(self, pending, context)
    if pending.choices.barVisibility == 'hover' and context.cooldowns.spells then
        pending.choices.barVisibility = 'always'
        return true
    end
    return false
end
