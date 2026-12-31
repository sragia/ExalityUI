---@class ExalityUI
local EXUI = select(2, ...)

-- What players without addon experience see: which settings are only for fine tuning, and what a word means.
-- See docs/SIMPLE-ADVANCED.md.
---@class EXUIOptionsPlainWords
local plainWords = EXUI:GetModule('options-plain-words')

-- Field names (Lua patterns, whole name) hidden in Simple mode. A gradient version of a color follows the color.
local ADVANCED_NAMES = {
    -- Bars
    '.*[sS]parkColor', 'castbarEmpoweredStageColor', '.*ShowOverIndicator', 'healAbsorb.*', '.*Decimals',
    'smoothFill', '.*showEdge', '.*showBling', '.*reverseSwipe',
    -- Unit frame and nameplate colors
    'tappedColor', 'colorTapped', 'disconnectedColor', 'reactionColor%d', 'reactionGradientEnd',
    'colorCoTank', 'threatCoTank', 'threatPullingTank', 'rankOverThreatInDungeon', 'colorPet', 'petColor',
    'colorNeutral', 'neutralColor', 'unfriendlyColor', 'colorLevelDiff', 'levelDiffColor%d',
    'colorClassification', 'classification%u.*',
    -- Nameplate behavior
    'showEnemyPets', 'showEnemyGuardians', 'showEnemyTotems', 'minScale', 'maxScale',
    -- Damage meter texts
    '%l+UseDefaultFont', 'nameWidth', 'valueWidth', 'secondaryWidth', 'percentWidth',
    -- Quest tracker
    'hideCollapseButtons', 'hideModuleMinimizeButtons', 'hideQuestPOI',
    'color_QuestGroupHeader', 'color_Failed', 'color_TimeLeft',
    -- Mythic+ timer
    'timerBarBorder', 'timerBarBackground', 'forcesBarBorder', 'forcesBarBackground',
    'deathPenaltyFontSize', 'milestoneFontSize', 'forcesRawFontSize',
    -- Buffs and debuffs
    'flowLayoutAxis', 'sortMethod', 'sortDirection', 'maxDuration', 'forceNewRow', 'dispelBorderStyle', 'dispelBorderShowIcon',
}

local BAR_FILL = { tooltip = { text = 'Solid is one color, Gradient blends into a second one.' } }
local CORNERS = { tooltip = { text = 'The shape of the corners. The Styles page has them all.' } }
local SPARK = { tooltip = { text = 'The bright line at the moving end of a bar.' } }
local SWIPE = { tooltip = { text = 'The dark clock hand that moves over an icon until the spell is ready again.' } }
local TAPPED = { tooltip = { text = 'Enemies that somebody else attacked first. They give you nothing.' } }
local LAYER = { tooltip = { text = 'Decides what is drawn in front when frames overlap. Higher is in front.' } }
local RAID_MARKER = { tooltip = { text = 'The star, skull and other symbols that groups put on targets.' } }

-- By label. A field with its own tooltip keeps that; on a group it is the text of the info icon.
local EXPLAINED = {
    ['UI Scale'] = { tooltip = { text = 'Makes the whole game interface bigger or smaller.' } },
    ['Auto Scale'] = { tooltip = { text = 'Picks the size at which thin lines look sharp on your screen.' } },
    ['Skins'] = { tooltip = { text = 'Restyles Blizzard windows to match ExalityUI.' } },
    ['Shields'] = { tooltip = { text = 'Shields that soak up damage before health is lost.' } },
    ['Heal Absorb'] = { tooltip = { text = 'Debuffs that soak up healing before health goes up.' } },
    ['Mark Larger Shields'] = {
        tooltip = { text = 'Shows a line at the end of the bar when a shield is larger than what still fits.' },
    },
    ['Frame Strata'] = LAYER,
    ['Frame Level'] = LAYER,
    ['Bar Fill'] = BAR_FILL,
    ['Health Fill'] = BAR_FILL,
    ['Power Fill'] = BAR_FILL,
    ['Cast Bar Fill'] = BAR_FILL,
    ['XP Bar Fill'] = BAR_FILL,
    ['Bar Texture'] = { tooltip = { text = 'The pattern on the filled part of a bar.' } },
    ['Background Texture'] = { tooltip = { text = 'The pattern on the empty part of a bar.' } },
    ['Frame Style'] = CORNERS,
    ['Button Style'] = CORNERS,
    ['Bar Style'] = CORNERS,
    ['Cast Bar Style'] = CORNERS,
    ['Icon Style'] = CORNERS,
    ['Window Style'] = CORNERS,
    ['Spark Color'] = SPARK,
    ['Spark'] = SPARK,
    ['Spark Width'] = SPARK,
    ['Use Custom Color'] = {
        tooltip = { text = 'While off, players have their class color and creatures are colored by how friendly they are.' },
    },
    ['Only for This Frame'] = {
        tooltip = { text = 'These replace the settings under General, for this frame only.' },
    },
    ['Reaction Colors'] = { tooltip = { text = 'For creatures, by how friendly they are to you.' } },
    ['Tapped'] = TAPPED,
    ['Color Tapped'] = TAPPED,
    ['Color Threat'] = { tooltip = { text = 'Threat decides who an enemy attacks. Aggro means that it attacks you.' } },
    ['Stacking'] = { tooltip = { text = 'Moves overlapping nameplates apart so that each one can be read.' } },
    ['Show Off-screen'] = {
        tooltip = { text = 'Keeps nameplates at the edge of the screen while the enemy is out of view.' },
    },
    ['Minions'] = { tooltip = { text = 'Everything players summon: pets, guardians and totems.' } },
    ['Weak Enemies'] = { tooltip = { text = 'Small creatures with little health that often come in swarms.' } },
    ['Name Only'] = { tooltip = { text = 'Shows just the name, without a health bar.' } },
    ['Clickable Area'] = { tooltip = { text = 'How large the area around the name is that reacts to your mouse.' } },
    ['Raid Marker'] = RAID_MARKER,
    ['Defaults for All Bars'] = {
        tooltip = { text = 'Every bar uses these until you give it its own on its page.' },
    },
    ['Same as All Bars'] = {
        tooltip = { text = 'Uses the setting under General. Turn it off to give this bar its own.' },
    },
    ['Cooldown Swipe'] = SWIPE,
    ['Show Cooldown Sweep'] = SWIPE,
    ['Swipe'] = SWIPE,
    ['Paging'] = {
        tooltip = { text = 'Lets a bar switch to other buttons, for example in a form, in stealth or in a vehicle.' },
    },
    ['Game Menu Buttons'] = {
        tooltip = { text = 'Blizzard\'s small buttons for the character, talents, map and game menu.' },
    },
    ['Enable Button Drawer'] = {
        tooltip = { text = 'Collects the buttons of other addons in a small panel that opens at the minimap.' },
    },
    ['Show Addon Menu Button'] = { tooltip = { text = 'Blizzard\'s button that lists your addons.' } },
    ['Rested Bar Color'] = { tooltip = { text = 'Bonus experience you collect while resting in a city or an inn.' } },
    ['Completed Quest Bar Color'] = {
        tooltip = { text = 'Experience you will get for finished quests you have not handed in.' },
    },
    ['Click Through'] = { tooltip = { text = 'Your clicks go to the game behind the window.' } },
    ['Compare with Best Times'] = {
        tooltip = { text = 'Shows how far you are ahead of or behind your best run.' },
    },
    ['What to Show'] = { tooltip = { text = 'A check shows only these, a cross leaves them out.' } },
    ['Spell IDs'] = { tooltip = { text = 'Every spell has a number. The switch below shows it in tooltips.' } },
    ['Grow Direction'] = { tooltip = { text = 'The side on which the next ones are added.' } },
}

local nameCache = {}

plainWords.IsAdvancedName = function(self, name)
    if type(name) ~= 'string' then
        return false
    end
    if nameCache[name] == nil then
        local base = name:gsub('Gradient$', '')
        nameCache[name] = false
        for _, pattern in ipairs(ADVANCED_NAMES) do
            if base:find('^' .. pattern .. '$') then
                nameCache[name] = true
                break
            end
        end
    end
    return nameCache[name]
end

plainWords.GetTooltip = function(self, label)
    local entry = EXPLAINED[label]
    return entry and entry.tooltip
end
