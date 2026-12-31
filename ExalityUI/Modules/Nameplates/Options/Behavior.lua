---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUINameplatesOptionsHelpers
local helpers = EXUI:GetModule('np-options-helpers')

---@class EXUINameplatesOptionsBehavior
local behavior = EXUI:GetModule('np-options-behavior')

function behavior:GetMenu()
    return {
        {
            id = 'behavior',
            name = 'Behavior',
            options = function()
                local behindDistance = helpers.CVarRange('Target Behind Distance', 'targetBehindMaxDistance', 0, 60, 1, 50)
                behindDistance.advanced = true
                local occludedAlpha = helpers.CVarRange('Opacity Behind Walls', 'occludedAlphaMult', 0, 1, 0.05, 25)
                occludedAlpha.tooltip = { text = 'Opacity of nameplates for units out of line of sight, for example behind a wall.' }
                local offscreen = helpers.CVarToggle('Show Off-screen', 'showOffscreen')
                offscreen.tooltip = UNIT_NAMEPLATES_SHOW_OFFSCREEN_TOOLTIP and { text = UNIT_NAMEPLATES_SHOW_OFFSCREEN_TOOLTIP }
                local targetRadial = helpers.CVarDropdown('Target Radial', 'targetRadialPosition', function()
                    return {
                        [0] = 'Off',
                        [1] = 'Target only',
                        [2] = 'All in combat',
                    }
                end, 50)
                targetRadial.advanced = true
                targetRadial.tooltip = { text = 'Blizzard\'s setting nameplateTargetRadialPosition.' }
                return {
                    { type = 'title', label = 'Visibility', width = 100 },
                    helpers.CVarToggle('Always Show Nameplates', 'showAll'),
                    { type = 'title', label = 'Enemy', width = 100, size = 14 },
                    helpers.CVarToggle('Enemies', 'showEnemies', 33),
                    helpers.CVarToggle('Minions', 'showEnemyMinions', 33),
                    helpers.CVarToggle('Weak Enemies', 'showEnemyMinus', 33),
                    helpers.CVarToggle('Pets', 'showEnemyPets', 33),
                    helpers.CVarToggle('Guardians', 'showEnemyGuardians', 33),
                    helpers.CVarToggle('Totems', 'showEnemyTotems', 33),
                    { type = 'title', label = 'Friendly', width = 100, size = 14 },
                    helpers.CVarToggle('Players', 'showFriendlyPlayers', 33),
                    helpers.CVarToggle('Minions', 'showFriendlyPlayerMinions', 33),
                    helpers.CVarToggle('NPCs', 'showFriendlyNpcs', 33),
                    { type = 'title', label = 'Stacking', width = 100 },
                    helpers.CVarToggle('Stack Enemies', 'stackEnemies', 50),
                    helpers.CVarToggle('Stack Friendlies', 'stackFriendlies', 50),
                    helpers.CVarRange('Overlap Horizontal', 'overlapH', 0.1, 3, 0.05, 50),
                    helpers.CVarRange('Overlap Vertical', 'overlapV', 0.1, 3, 0.05, 50),
                    { type = 'title', label = 'Off-screen', width = 100 },
                    offscreen,
                    targetRadial,
                    behindDistance,
                    { type = 'title', label = 'Distance', width = 100 },
                    helpers.CVarRange('NPC Distance', 'maxDistance', 1, 100, 1, 50),
                    helpers.CVarRange('Player Distance', 'playerMaxDistance', 1, 100, 1, 50),
                    { type = 'title', label = 'Scale', width = 100 },
                    helpers.CVarRange('Target Scale', 'selectedScale', 0.5, 2, 0.05, 25),
                    helpers.CVarRange('Min Scale', 'minScale', 0.5, 2, 0.05, 25),
                    helpers.CVarRange('Max Scale', 'maxScale', 0.5, 2, 0.05, 25),
                    occludedAlpha,
                }
            end,
        },
    }
end
