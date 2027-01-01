---@class ExalityUI
local EXUI = select(2, ...)

local LAB = LibStub('LibActionButton-1.0')

---@class EXUIActionBarsCooldownBatch
local cooldownBatch = EXUI:GetModule('action-bars-cooldown-batch')

---@class EXUIActionBarsBar
local barMod = EXUI:GetModule('action-bars-bar')

local EVENT = 'ACTIONBAR_UPDATE_COOLDOWN'

-- The library updates every button on each event, and a cast sends several in one frame. Here the buttons update once
-- per frame, right before it is drawn, and only those that can be seen. The library updates a button when it is shown;
-- bars faded out with alpha catch up in UpdateBar.
local frame = CreateFrame('Frame')
frame:Hide()
frame:SetScript('OnEvent', frame.Show)
frame:SetScript('OnUpdate', function(self)
    self:Hide()
    for button in next, LAB.actionButtons do
        local bar = button.exuiBarId and barMod.instances[button.exuiBarId]
        if bar and bar:GetAlpha() == 0 then
            bar.exuiCooldownsStale = true
        elseif button:IsVisible() then
            button:UpdateAlpha() -- only updates the cooldown
        end
    end
end)

cooldownBatch.UpdateBar = function(self, bar)
    if not bar.exuiCooldownsStale or bar:GetAlpha() == 0 then
        return
    end
    bar.exuiCooldownsStale = nil
    for _, button in ipairs(bar.buttons) do
        if LAB.actionButtons[button] then
            button:UpdateAlpha()
        end
    end
end

-- The library registers its events with its first button.
cooldownBatch.Attach = function(self)
    if LAB.eventFrame:IsEventRegistered(EVENT) then
        LAB.eventFrame:UnregisterEvent(EVENT)
        frame:RegisterEvent(EVENT)
    end
end

cooldownBatch.Detach = function(self)
    if frame:IsEventRegistered(EVENT) then
        frame:UnregisterEvent(EVENT)
        frame:Hide()
        LAB.eventFrame:RegisterEvent(EVENT)
    end
end
