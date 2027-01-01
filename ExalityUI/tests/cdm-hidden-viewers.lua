local _, EXUI = ...

local bridge = EXUI:GetModule('cdm-bridge')
local cdm = EXUI:GetModule('cdm')
local data = EXUI:GetModule('cdm-data')
local VISIBLE = Enum.EditModeCooldownViewerSetting.VisibleSetting
local SETTING = Enum.CooldownViewerVisibleSetting

-- Runs fn with the buff viewers hidden in a layout of the player, returns what was saved and how often it reloaded
local function WithHidden(value, activeLayout, fn)
    local getLayouts, saveLayouts, reload = C_EditMode.GetLayouts, C_EditMode.SaveLayouts, ReloadUI
    local tracked = bridge.IsTracked
    local presets = #EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    local saved, reloads = nil, 0
    local function Layout(name)
        return { layoutName = name, layoutType = 1, systems = {
            { system = Enum.EditModeSystem.CooldownViewer, systemIndex = 3, settings = {
                { setting = VISIBLE, value = value }, { setting = 5, value = 7 },
            } },
            { system = Enum.EditModeSystem.ActionBar, systemIndex = 1, settings = { { setting = VISIBLE, value = 2 } } },
        } }
    end
    C_EditMode.GetLayouts = function()
        return { activeLayout = activeLayout or presets + 2, layouts = { Layout('Other'), Layout('Mine') } }
    end
    C_EditMode.SaveLayouts = function(info) saved = info end
    ReloadUI = function() reloads = reloads + 1 end
    bridge.IsTracked = function() return nil end
    BuffIconCooldownViewer.visibleSetting = value
    ExalityUICharData.cdmViewersDismissed = nil
    local isRetail = EXUI.IsRetail
    EXUI.IsRetail = function() return false end

    wipe(data:GetNodes())
    local _, node = data:Create('item')
    node.source.type, node.source.unit, node.source.filter = 'aura', 'player', 'HELPFUL'
    node.source.spellIDs = { 195181 }
    node.visibility.auraState = 'active'
    EXUI:GetModule('cdm-defaults'):MergeNode(node)
    cdm:Rebuild()
    local ok, err = pcall(fn, function() return saved, reloads, presets end)

    EXUI.IsRetail = isRetail
    C_EditMode.GetLayouts, C_EditMode.SaveLayouts, ReloadUI = getLayouts, saveLayouts, reload
    bridge.IsTracked = tracked
    BuffIconCooldownViewer.visibleSetting = SETTING.Always
    ExalityUICharData.cdmViewersDismissed = nil
    if bridge.viewerDialog then
        bridge.viewerDialog:HideDialog()
    end
    wipe(data:GetNodes())
    cdm:Rebuild()
    Mecha.AdvanceTime(3)
    if not ok then
        error(err, 0)
    end
end

local function IsAsking()
    return bridge.viewerDialog ~= nil and bridge.viewerDialog:IsShown()
end

test('a hidden viewer that is needed offers a fix, which only changes the active layout', function()
    WithHidden(SETTING.Hidden, nil, function(result)
        assertEquals('viewers_hidden', bridge:GetTrackStatus({ 195181 }, 'buff'))
        Mecha.AdvanceTime(3)
        assertTrue(IsAsking())
        assertNil((result()))
        bridge:ShowViewersAndReload()
        local saved, reloads, presets = result()
        assertEquals(1, reloads)
        assertEquals(presets + 2, #saved.layouts)
        assertEquals(presets + 2, saved.activeLayout)
        local other, mine = saved.layouts[presets + 1], saved.layouts[presets + 2]
        assertEquals('Mine', mine.layoutName)
        assertEquals(SETTING.Always, mine.systems[1].settings[1].value)
        assertEquals(7, mine.systems[1].settings[2].value)
        assertEquals(2, mine.systems[2].settings[1].value)
        assertEquals(SETTING.Hidden, other.systems[1].settings[1].value)
    end)
end)

test('visible viewers and ones the player said no to are not asked about', function()
    WithHidden(SETTING.Always, nil, function()
        Mecha.AdvanceTime(3)
        assertFalse(IsAsking())
    end)
    WithHidden(SETTING.InCombat, nil, function()
        ExalityUICharData.cdmViewersDismissed = true
        Mecha.AdvanceTime(3)
        assertFalse(IsAsking())
        assertEquals('viewers_hidden', bridge:GetTrackStatus({ 195181 }, 'buff'))
    end)
end)

test('a preset layout is not saved', function()
    WithHidden(SETTING.Hidden, 1, function(result)
        bridge:ShowViewersAndReload()
        local saved, reloads = result()
        assertNil(saved)
        assertEquals(1, reloads)
    end)
end)

test('nothing is asked while the bridge is off', function()
    WithHidden(SETTING.Hidden, nil, function()
        bridge:SetEnabled(false)
        assertNil(bridge.viewerCheck)
        bridge:ScheduleViewerCheck()
        assertNil(bridge.viewerCheck)
        Mecha.AdvanceTime(3)
        assertFalse(IsAsking())
    end)
end)
