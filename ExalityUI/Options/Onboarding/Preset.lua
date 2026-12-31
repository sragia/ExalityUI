---@class ExalityUI
local EXUI = select(2, ...)

-- Profile export string of "Exality's Preset", shown next to the ready-made UIs. Empty hides it.
-- Its picture is Assets/Images/Presets/exality.png, a 16:9 screenshot of 1024 x 576.
---@class EXUIOnboardingPreset
local preset = EXUI:GetModule('onboarding-preset')

local PRESET_STRING = ''

preset.GetString = function(self)
    return PRESET_STRING
end

preset.IsAvailable = function(self)
    return PRESET_STRING ~= ''
end
