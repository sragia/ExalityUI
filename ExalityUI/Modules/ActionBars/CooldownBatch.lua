---@class ExalityUI
local EXUI = select(2, ...)

local LAB = LibStub('LibActionButton-1.0')

---@class EXUIActionBarsCooldownBatch
local cooldownBatch = EXUI:GetModule('action-bars-cooldown-batch')

local EVENT = 'ACTIONBAR_UPDATE_COOLDOWN'

-- The library updates every button on each event, and a cast sends several in one frame. Here the library gets one
-- per frame, right before it is drawn.
local frame = CreateFrame('Frame')
frame:Hide()
frame:SetScript('OnEvent', frame.Show)
frame:SetScript('OnUpdate', function(self)
    self:Hide()
    LAB.eventFrame:GetScript('OnEvent')(LAB.eventFrame, EVENT)
end)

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
