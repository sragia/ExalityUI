local _, EXUI = ...

local TYPES = {
    { name = 'Holy Power', power = 'HolyPower', token = 'HOLY_POWER', scale = 1 },
    { name = 'Chi', power = 'Chi', token = 'CHI', scale = 1 },
    { name = 'Combo Points', power = 'ComboPoints', token = 'COMBO_POINTS', scale = 1 },
    { name = 'Soul Shards', power = 'SoulShards', token = 'SOUL_SHARDS', scale = 10 },
}

-- The maximum is 3 until talents are applied, which happens after the displays are made at login.
for _, info in ipairs(TYPES) do
    test(info.name .. ' follows a maximum that arrives after login', function()
        local core = EXUI:GetModule('resource-displays-core')
        local original, max = UnitPowerMax, 3
        UnitPowerMax = function(unit, powerType, ...)
            if powerType == Enum.PowerType[info.power] then
                return max * info.scale
            end
            return original(unit, powerType, ...)
        end
        local ok, err = pcall(function()
            local frame = core:Create(info.name)
            frame.db = { resourceType = info.name, enable = true }
            frame.Update = core:GetPowerTypeControl(info.name).Update
            frame:Enable()
            frame:Update()
            assertEquals(3, #frame.ActiveFrames)
            assertTrue(frame:IsEventRegistered('UNIT_MAXPOWER'))
            local handler = frame:GetScript('OnEvent')
            max = 5
            handler(frame, 'UNIT_MAXPOWER', 'player', info.token)
            assertEquals(5, #frame.ActiveFrames)
            max = 6
            handler(frame, 'PLAYER_ENTERING_WORLD', true, false)
            assertEquals(6, #frame.ActiveFrames)
            frame:Disable()
        end)
        UnitPowerMax = original
        if not ok then
            error(err, 0)
        end
    end)
end
