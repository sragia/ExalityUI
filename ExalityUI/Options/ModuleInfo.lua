---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

-- One plain sentence per options page, for players who don't know the module names.
---@class EXUIOptionsModuleInfo
local moduleInfo = EXUI:GetModule('options-module-info')

local descriptions

local function buildDescriptions()
    return {
        ['Home'] = L['Quick answers, and every part of your UI in one list.'],
        ['General'] = L["Size, fonts, language and the look of the game's own windows."],
        ['Unit Frames'] = L['Health bars for you, your target, your group and bosses.'],
        ['Nameplates'] = L["Bars above enemies' heads."],
        ['Action Bars'] = L['The buttons you press to use your abilities.'],
        ['Resource Displays'] = L['Bars for mana, energy, combo points and similar.'],
        ['Aura Displays'] = L['Icons for buffs and debuffs, placed anywhere.'],
        ['Damage Meters'] = L['Who does how much damage and healing.'],
        ['Cooldown Manager'] = L['Icons that show when your abilities are ready again.'],
        ['Bags'] = L['One window for all your bags and your bank.'],
        ['Chat'] = L['The chat window, its tabs and its text.'],
        ['Minimap'] = L['The small map in the corner of the screen.'],
        ['Data Brokers'] = L['Small texts such as gold, FPS and friends.'],
        ['Raid Tools'] = L['Battle resurrections, ready check and pull timer.'],
        ['XP Bar'] = L['Your experience and reputation progress.'],
        ['Objective Tracker'] = L['The list of quests and goals you are following.'],
        ['M+ Timer'] = L['Time, enemies left and deaths in Mythic+ dungeons.'],
        ['Notifications'] = L['Short pop-up messages, such as low durability.'],
        ['Tweaks/Bugfixes'] = L['Small extras and fixes for the game itself.'],
        ['Custom Windows'] = L['Our own character, talent, vendor, map and loot windows.'],
        ['Styles'] = L['Shapes, fonts and bar textures for every module.'],
    }
end

---@param name string what the module's GetName returns
moduleInfo.GetDescription = function(self, name)
    descriptions = descriptions or buildDescriptions()
    return descriptions[name]
end
