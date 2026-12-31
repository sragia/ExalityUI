---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

-- Order and wording of the sidebar. Module names are keys all over the addon, so a clearer name goes in `label`.
---@class EXUIOptionsCatalog
local catalog = EXUI:GetModule('options-catalog')

local GROUPS = {
    {
        modules = {
            { name = 'Home', tooltip = { text = 'Quick answers, and every part of your UI in one list.' } },
            { name = 'General', tooltip = { text = 'Size, fonts, language and the look of Blizzard\'s windows.' } },
            { name = 'Styles', tooltip = { text = 'The shape of corners, the fonts and the bar patterns for everything at once.' } },
        },
    },
    {
        label = 'Health Bars',
        modules = {
            {
                name = 'Unit Frames',
                label = 'Player & Group',
                tooltip = { text = 'Health and mana of you, your target, your group and bosses.' },
            },
            { name = 'Nameplates', tooltip = { text = 'The health bars above enemies and friends in the world.' } },
        },
    },
    {
        label = 'Combat',
        modules = {
            { name = 'Action Bars', tooltip = { text = 'The buttons for your spells and items.' } },
            { name = 'Cooldown Manager', tooltip = { text = 'Icons and bars that show when your spells are ready again.' } },
            {
                name = 'Resource Displays',
                label = 'Class Resources',
                tooltip = { text = 'Bars for mana, energy, combo points, runes and the like.' },
            },
            {
                name = 'Aura Displays',
                label = 'Buffs & Debuffs',
                tooltip = { text = 'Icons for the buffs and debuffs you want to keep an eye on.' },
            },
            { name = 'Damage Meters', tooltip = { text = 'Damage and healing meters built on the game\'s meter data.' } },
            { name = 'Raid Tools', tooltip = { text = 'Battle res counter, ready check and pull timer.' } },
            {
                name = 'M+ Timer',
                label = 'Mythic+ Timer',
                tooltip = { text = 'Key timer with forces and death counts.' },
            },
        },
    },
    {
        label = 'On Your Screen',
        modules = {
            { name = 'Minimap', tooltip = { text = 'Square minimap with a button drawer, clock and coordinates.' } },
            {
                name = 'Objective Tracker',
                label = 'Quest Tracker',
                tooltip = { text = 'The list of your quests and what is left to do.' },
            },
            { name = 'XP Bar', label = 'Experience Bar', tooltip = { text = 'Experience and reputation bar.' } },
            { name = 'Chat', tooltip = { text = 'Replaces the chat window.' } },
            { name = 'Data Brokers', label = 'Info Texts', tooltip = { text = 'Small texts like the time or your gold.' } },
            {
                name = 'Notifications',
                tooltip = { text = 'Small alerts used by other features, like low durability.' },
            },
        },
    },
    {
        label = 'Windows & Extras',
        modules = {
            { name = 'Bags', tooltip = { text = 'One combined bag and bank window.' } },
            {
                name = 'Custom Windows',
                label = 'Game Windows',
                tooltip = { text = 'ExalityUI\'s versions of the character, talent, vendor, map and loot windows.' },
            },
            {
                name = 'Tweaks/Bugfixes',
                label = 'Handy Extras',
                tooltip = { text = 'A flight timer, and reminders for full bags, repairs and loot.' },
            },
        },
    },
}

local byName = {}
for _, group in ipairs(GROUPS) do
    for _, entry in ipairs(group.modules) do
        byName[entry.name] = entry
    end
end

---The name players see, not translated.
catalog.GetPlainName = function(self, name)
    local entry = byName[name]
    return entry and entry.label or name
end

---The name players see, translated.
catalog.GetLabel = function(self, name)
    return L[self:GetPlainName(name)]
end

---What the module is for, and its former name for players who look for that.
catalog.GetTooltip = function(self, name)
    local entry = byName[name]
    if not entry then
        return nil
    end
    return L[entry.tooltip.text], entry.label and string.format(L['Also known as: %s'], L[name]) or nil
end

---Registered modules as { label, modules = names }. Modules that are not listed above come last.
catalog.GetGroups = function(self, registered)
    local groups = {}
    for index, group in ipairs(GROUPS) do
        local names = {}
        for _, entry in ipairs(group.modules) do
            if registered[entry.name] then
                table.insert(names, entry.name)
            end
        end
        if index == #GROUPS then
            for name in EXUI.utils.spairs(registered) do
                if not byName[name] then
                    table.insert(names, name)
                end
            end
        end
        if #names > 0 then
            table.insert(groups, { label = group.label and L[group.label], modules = names })
        end
    end
    return groups
end
