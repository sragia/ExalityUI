---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIData
local profileData = EXUI:GetModule('data')

---@class EXUICDMBridge
local bridge = EXUI:GetModule('cdm-bridge')

-- Reads "is this aura / effect active" from Blizzard's Cooldown Manager. Its item frames work out aura
-- presence in Blizzard code and keep plain flags (isActive on buff viewer items, wasSetFromAura on cooldown
-- viewer items), which addons cannot get any other way while auras are secret. Read only: hooks and reads.
-- The only calls into Blizzard frames are SetAlpha / SetMouseMotionEnabled to keep the viewers out of sight,
-- which the Hide Cooldown Manager skin also asks for while the bridge is off.

local VIEWERS = {
    { name = 'BuffIconCooldownViewer', kind = 'buff' },
    { name = 'BuffBarCooldownViewer', kind = 'buff' },
    { name = 'EssentialCooldownViewer', kind = 'cooldown' },
    { name = 'UtilityCooldownViewer', kind = 'cooldown' },
}

local CVAR = 'cooldownViewerEnabled'

bridge.enabled = false
bridge.forceHidden = false
bridge.states = {}
bridge.pandemicStates = {}
bridge.frameIDs = setmetatable({}, { __mode = 'k' })
bridge.frameKinds = setmetatable({}, { __mode = 'k' })
bridge.mouseHooked = setmetatable({}, { __mode = 'k' })
bridge.savedAlpha = {}
bridge.spellsByCooldown = {}
bridge.pendingReload = {}
bridge.maxLayoutsBlocked = false
bridge.deferredEnsure = false
bridge.reloadPrompted = false

local function eachViewer(callback)
    for _, entry in ipairs(VIEWERS) do
        local viewer = _G[entry.name]
        if viewer then
            callback(viewer, entry.kind)
        end
    end
end

------------------------------------------------------------
-- Static info per cooldownID: the spells it stands for and whether its aura is hidden

local function cooldownSpells(cooldownID)
    local cached = bridge.spellsByCooldown[cooldownID]
    if cached then
        return cached
    end
    local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldownID)
    cached = { spells = {} }
    if info then
        for _, spellID in pairs({ info.spellID, info.overrideSpellID }) do
            cached.spells[spellID] = true
        end
        for _, linked in ipairs(info.linkedSpellIDs) do
            cached.spells[linked] = true
        end
        cached.hideAura = bit.band(info.flags, Enum.CooldownSetSpellFlags.HideAura) ~= 0
    end
    bridge.spellsByCooldown[cooldownID] = cached
    return cached
end

------------------------------------------------------------
-- Change notifications, coalesced to one refresh per frame

local flusher = CreateFrame('Frame')
flusher:Hide()
flusher:SetScript('OnUpdate', function(self)
    self:Hide()
    if bridge.enabled and bridge.onChange then
        bridge.onChange()
    end
end)

function bridge:Notify()
    flusher:Show()
end

local function setState(cooldownID, value)
    local old = bridge.states[cooldownID]
    if old ~= value then
        if old == nil or value == nil then
            bridge.spellIndex = nil
        end
        bridge.states[cooldownID] = value
        bridge:Notify()
    end
end

local function setPandemicState(cooldownID, value)
    if bridge.pandemicStates[cooldownID] ~= value then
        bridge.pandemicStates[cooldownID] = value
        bridge:Notify()
    end
end

------------------------------------------------------------
-- Reading the viewers

function bridge:Unpublish(frame)
    local cooldownID = self.frameIDs[frame]
    if cooldownID then
        self.frameIDs[frame] = nil
        setState(cooldownID, nil)
        setPandemicState(cooldownID, nil)
    end
end

function bridge:PublishPandemic(frame, active)
    if not self.enabled or not self.frameKinds[frame] or frame:IsEditing() then
        return
    end
    if not frame:GetViewerFrame():IsVisible() then
        return
    end
    local cooldownID = self.frameIDs[frame] or frame.cooldownID
    if not cooldownID then
        return
    end
    setPandemicState(cooldownID, active and true or false)
end

function bridge:PublishFrame(frame)
    local kind = self.frameKinds[frame]
    if not self.enabled or not kind or frame:IsEditing() then
        return
    end
    -- Hidden viewers stop listening to events, so their frames would only hold stale data.
    if not frame:GetViewerFrame():IsVisible() then
        self:Unpublish(frame)
        return
    end
    local cooldownID = frame.cooldownID
    -- Frames are reused for other cooldowns without a reset, so the old entry goes first.
    if self.frameIDs[frame] ~= cooldownID then
        self:Unpublish(frame)
    end
    if not cooldownID then
        return
    end
    local value
    if kind == 'buff' then
        value = frame.isActive
    elseif cooldownSpells(cooldownID).hideAura then
        return
    else
        value = frame.wasSetFromAura
    end
    self.frameIDs[frame] = cooldownID
    setState(cooldownID, value and true or false)
    setPandemicState(cooldownID, frame.PandemicIcon ~= nil and frame.PandemicIcon:IsShown() or false)
end

-- Hidden viewers stop updating their frames, so their data is dropped until they show again.
function bridge:UnpublishViewer(viewer)
    for frame in pairs(self.frameIDs) do
        if frame:GetViewerFrame() == viewer then
            self:Unpublish(frame)
        end
    end
end

function bridge:Attach(frame, kind)
    if self.frameKinds[frame] then
        return
    end
    self.frameKinds[frame] = kind
    hooksecurefunc(frame, 'SetIsActive', function(itemFrame)
        bridge:PublishFrame(itemFrame)
    end)
    hooksecurefunc(frame, 'ShowPandemicStateFrame', function(itemFrame)
        bridge:PublishPandemic(itemFrame, true)
    end)
    hooksecurefunc(frame, 'HidePandemicStateFrame', function(itemFrame)
        bridge:PublishPandemic(itemFrame, false)
    end)
    hooksecurefunc(frame, 'ResetCooldownData', function(itemFrame)
        bridge:Unpublish(itemFrame)
    end)
end

-- Invisible viewers must not show tooltips; Blizzard re-enables mouse motion when it applies the setting.
function bridge:HideItemMouse(frame)
    if not self.mouseHooked[frame] then
        self.mouseHooked[frame] = true
        hooksecurefunc(frame, 'SetTooltipsShown', function(itemFrame)
            if bridge:IsHiding() then
                itemFrame:SetMouseMotionEnabled(false)
            end
        end)
    end
    frame:SetMouseMotionEnabled(false)
end

------------------------------------------------------------
-- Keeping Blizzard's display out of sight while it works for us

local settingAlpha = false

function bridge:IsHiding()
    return self.enabled or self.forceHidden
end

local function setViewerAlpha(viewer, alpha)
    settingAlpha = true
    viewer:SetAlpha(alpha)
    settingAlpha = false
end

-- Edit Mode opacity and the managed frame system (UI re-shown, override bars) both set the alpha; that value
-- is kept for restoring and replaced with 0 while enabled.
function bridge:OnViewerAlpha(viewer, alpha)
    if settingAlpha or not self:IsHiding() then
        return
    end
    self.savedAlpha[viewer] = alpha
    setViewerAlpha(viewer, 0)
end

function bridge:ApplyHidden(viewer)
    if self:IsHiding() then
        if self.savedAlpha[viewer] == nil then
            self.savedAlpha[viewer] = viewer:GetAlpha()
        end
        setViewerAlpha(viewer, 0)
        for frame in viewer.itemFramePool:EnumerateActive() do
            self:HideItemMouse(frame)
        end
    elseif self.savedAlpha[viewer] ~= nil then
        setViewerAlpha(viewer, self.savedAlpha[viewer])
        self.savedAlpha[viewer] = nil
        for frame in viewer.itemFramePool:EnumerateActive() do
            frame:SetMouseMotionEnabled(viewer.tooltipsShown)
        end
    end
end

function bridge:InstallHooks()
    if self.hooksInstalled then
        return
    end
    self.hooksInstalled = true
    eachViewer(function(viewer, kind)
        hooksecurefunc(viewer, 'OnAcquireItemFrame', function(_, frame)
            if bridge.enabled then
                bridge:Attach(frame, kind)
            end
            if bridge:IsHiding() then
                bridge:HideItemMouse(frame)
            end
        end)
        hooksecurefunc(viewer, 'SetAlpha', function(selfViewer, alpha)
            bridge:OnViewerAlpha(selfViewer, alpha)
        end)
        viewer:HookScript('OnHide', function(selfViewer)
            bridge:UnpublishViewer(selfViewer)
        end)
    end)
end

function bridge:SetForceHidden(hidden)
    self.forceHidden = hidden
    self:InstallHooks()
    eachViewer(function(viewer)
        self:ApplyHidden(viewer)
    end)
end

------------------------------------------------------------
-- Blizzard's Cooldown Manager setting. Turned on only when the user had it off, and turned off again when
-- nothing needs it. Kept account wide (outside profiles and exports); dropped if the user changes it.

local settingCVar = false

local function setCVar(value)
    settingCVar = true
    C_CVar.SetCVar(CVAR, value)
    settingCVar = false
end

local function ownsCVar()
    return profileData.data.cdmBridgeOwnsCVar == true
end

local function setOwnsCVar(owns)
    profileData.data.cdmBridgeOwnsCVar = owns or nil
    if owns then
        EXUI:RegisterEventHandler('CVAR_UPDATE', 'cdm-bridge-cvar', function(_, name)
            if name == CVAR and not settingCVar then
                setOwnsCVar(false)
            end
        end)
    else
        EXUI:UnregisterEventHandler('CVAR_UPDATE', 'cdm-bridge-cvar')
    end
end

-- Whether the CVar has to change for this state (it shows or hides managed frames, so not in combat).
local function cvarChange(enabled)
    if enabled then
        return not C_CVar.GetCVarBool(CVAR)
    end
    return ownsCVar()
end

------------------------------------------------------------
-- Enable / disable (only while a loaded CDM item relies on it)

function bridge:SetEnabled(enabled, onChange)
    self.wanted = enabled
    self.onChange = onChange
    local change = cvarChange(enabled)
    if enabled == self.enabled and not change then
        return
    end
    if change and InCombatLockdown() then
        EXUI:RegisterEventHandler('PLAYER_REGEN_ENABLED', 'cdm-bridge-combat', function()
            EXUI:UnregisterEventHandler('PLAYER_REGEN_ENABLED', 'cdm-bridge-combat')
            bridge:SetEnabled(bridge.wanted, bridge.onChange)
        end)
        return
    end
    self.enabled = enabled
    if enabled then
        if change then
            setCVar('1')
            setOwnsCVar(true)
        elseif ownsCVar() then
            setOwnsCVar(true)
        end
        self:InstallHooks()
        EXUI:RegisterEventHandler('COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED', 'cdm-bridge-override', function()
            wipe(bridge.spellsByCooldown)
            bridge.spellIndex = nil
            bridge:Notify()
        end)
        EXUI:RegisterEventHandler('EDIT_MODE_LAYOUTS_UPDATED', 'cdm-bridge-viewers', function()
            bridge:ScheduleViewerCheck()
        end)
        self:ScheduleViewerCheck()
        eachViewer(function(viewer, kind)
            for frame in viewer.itemFramePool:EnumerateActive() do
                self:Attach(frame, kind)
                self:PublishFrame(frame)
            end
        end)
        if self.pendingRequirements then
            self:FlushEnsureTracked()
        end
    else
        EXUI:UnregisterEventHandler('COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED', 'cdm-bridge-override')
        EXUI:UnregisterEventHandler({ 'EDIT_MODE_LAYOUTS_UPDATED', 'PLAYER_REGEN_ENABLED' }, 'cdm-bridge-viewers')
        self:CancelViewerCheck()
        if self.viewerDialog then
            self.viewerDialog:HideDialog()
        end
        EXUI:UnregisterEventHandler('PLAYER_REGEN_ENABLED', 'cdm-bridge-ensure-combat')
        EXUI:UnregisterEventHandler('COOLDOWN_VIEWER_DATA_LOADED', 'cdm-bridge-ensure-load')
        self.pendingRequirements = nil
        self.deferredEnsure = false
        self.maxLayoutsBlocked = false
        wipe(self.states)
        wipe(self.pandemicStates)
        self.spellIndex = nil
        wipe(self.frameIDs)
        if change then
            setOwnsCVar(false)
            setCVar('0')
        end
    end
    eachViewer(function(viewer)
        self:ApplyHidden(viewer)
    end)
end

------------------------------------------------------------
-- Queries

-- spellID -> cooldownIDs with a live entry, rebuilt after entries come or go.
local NO_COOLDOWNS = {}

local function spellIndex()
    local index = bridge.spellIndex
    if index then
        return index
    end
    index = {}
    for cooldownID in pairs(bridge.states) do
        for spellID in pairs(cooldownSpells(cooldownID).spells) do
            local cooldownIDs = index[spellID]
            if not cooldownIDs then
                cooldownIDs = {}
                index[spellID] = cooldownIDs
            end
            cooldownIDs[#cooldownIDs + 1] = cooldownID
        end
    end
    bridge.spellIndex = index
    return index
end

-- true / false when one of these spells has a live Blizzard Cooldown Manager entry, nil when none does.
function bridge:IsActive(spellIDs)
    if not self.enabled then
        return nil
    end
    local index = spellIndex()
    local tracked = nil
    for _, spellID in ipairs(spellIDs) do
        for _, cooldownID in ipairs(index[spellID] or NO_COOLDOWNS) do
            if self.states[cooldownID] then
                return true
            end
            tracked = false
        end
    end
    return tracked
end

function bridge:IsPandemic(spellIDs)
    if not self.enabled then
        return nil
    end
    local index = spellIndex()
    local tracked = nil
    for _, spellID in ipairs(spellIDs) do
        for _, cooldownID in ipairs(index[spellID] or NO_COOLDOWNS) do
            if self.pandemicStates[cooldownID] then
                return true
            end
            tracked = false
        end
    end
    return tracked
end

-- For option notices: whether Blizzard's Cooldown Manager has a live entry for these spells, nil while unknown.
-- kind: 'buff' or 'cooldown', the viewers the entry is expected in.
function bridge:IsTracked(spellIDs, kind)
    if not self.enabled then
        return nil
    end
    -- Viewers hidden by their Edit Mode visibility have no data, which says nothing about the spell.
    local shown = false
    eachViewer(function(viewer, viewerKind)
        if viewerKind == kind and viewer:IsShown() then
            shown = true
        end
    end)
    if not shown then
        return nil
    end
    return self:IsActive(spellIDs) ~= nil
end

------------------------------------------------------------
-- Viewers hidden by the player's Edit Mode layout have no data. The layout is only changed on a click that also
-- reloads, so Blizzard's Edit Mode never runs on a change made here.

local VIEWER_CHECK_DELAY = 2
local ALWAYS_SHOWN = Enum.CooldownViewerVisibleSetting and Enum.CooldownViewerVisibleSetting.Always

function bridge:HasHiddenViewer(kind)
    local hidden = false
    eachViewer(function(viewer, viewerKind)
        if viewerKind == kind and viewer.visibleSetting and viewer.visibleSetting ~= ALWAYS_SHOWN then
            hidden = true
        end
    end)
    return hidden
end

local function showViewersInLayout()
    local info = C_EditMode.GetLayouts()
    -- The active layout counts the presets, which are not in the list but have to be in it to save.
    local presets = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    local layout = info.layouts[info.activeLayout - #presets]
    local changed = false
    for _, system in ipairs(layout and layout.systems or {}) do
        for _, setting in ipairs(system.system == Enum.EditModeSystem.CooldownViewer and system.settings or {}) do
            if setting.setting == Enum.EditModeCooldownViewerSetting.VisibleSetting and setting.value ~= ALWAYS_SHOWN then
                setting.value = ALWAYS_SHOWN
                changed = true
            end
        end
    end
    if changed then
        for index, preset in ipairs(presets) do
            table.insert(info.layouts, index, preset)
        end
        C_EditMode.SaveLayouts(info)
    end
end

function bridge:ShowViewersAndReload()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
        return
    end
    showViewersInLayout()
    ReloadUI()
end

local function createViewerDialog()
    local dialog = EXUI.EXFrames:GetFrame('dialog-frame'):Create()
    dialog:SetButtons({
        {
            text = EXUI.L['Fix and Reload'],
            onClick = function()
                bridge:ShowViewersAndReload()
            end,
        },
        {
            text = EXUI.L['Not Now'],
            onClick = function()
                dialog:HideDialog()
                ExalityUICharData.cdmViewersDismissed = true
            end,
            color = EXUI.EXFrames.Theme.faded,
        },
    })
    dialog:SetText(EXUI.L["Some of your cooldowns and auras need Blizzard's Cooldown Manager, but your Edit Mode layout hides it. Set it to Always and reload? ExalityUI keeps it out of sight. Other characters with this layout get the change too."])
    return dialog
end

-- Asks once per character; the notices in the options stay.
function bridge:CheckViewers()
    if not self.enabled or not self.lastRequirements or (EditModeManagerFrame and EditModeManagerFrame:IsShown()) then
        return
    end
    if InCombatLockdown() then
        EXUI:RegisterEventHandler('PLAYER_REGEN_ENABLED', 'cdm-bridge-viewers', function()
            EXUI:UnregisterEventHandler('PLAYER_REGEN_ENABLED', 'cdm-bridge-viewers')
            bridge:CheckViewers()
        end)
        return
    end
    local hidden = false
    for _, requirement in ipairs(self.lastRequirements) do
        hidden = hidden or self:GetTrackStatus(requirement.spellIDs, requirement.kind) == 'viewers_hidden'
    end
    if not hidden then
        if not self:HasHiddenViewer('buff') and not self:HasHiddenViewer('cooldown') then
            ExalityUICharData.cdmViewersDismissed = nil
        end
        return
    end
    if ExalityUICharData.cdmViewersDismissed then
        return
    end
    -- One reload is enough for both
    local reloadDialog = EXUI:GetModule('options-reload-dialog').dialog
    if self.reloadPrompted and reloadDialog and reloadDialog:IsShown() then
        reloadDialog:HideDialog()
    end
    self.viewerDialog = self.viewerDialog or createViewerDialog()
    self.viewerDialog:ShowDialog()
end

function bridge:CancelViewerCheck()
    if self.viewerCheck then
        self.viewerCheck:Cancel()
        self.viewerCheck = nil
    end
end

-- Blizzard applies the layout some time after login and after changing it.
function bridge:ScheduleViewerCheck()
    self:CancelViewerCheck()
    if not self.enabled then
        return
    end
    self.viewerCheck = C_Timer.NewTimer(VIEWER_CHECK_DELAY, function()
        bridge.viewerCheck = nil
        bridge:CheckViewers()
    end)
end

------------------------------------------------------------
-- Auto-adding missing bridge entries to Blizzard's Cooldown Manager via SetLayoutData (taint-free; reload applies)

local SAVE_FIELD_VERSION = 1
local SAVE_FIELD_ACTIVE = 2
local SAVE_FIELD_LAYOUTS = 3
local SAVE_FIELD_NAMES = 4
local SAVE_FIELD_CATEGORY_OVERRIDES = 2

local ENCODING_VERSION = 1
local SAVE_FORMAT_VERSION = 5
local DEFAULT_LAYOUT_ID = 0
local MAX_LAYOUTS = 5

local CATEGORY = EXUI.IsRetail() and Enum.CooldownViewerCategory or nil

local BUFF_CATALOG_CATS = CATEGORY and {
    CATEGORY.TrackedBuff,
    CATEGORY.TrackedBar,
    CATEGORY.EquipSlotTracked,
    CATEGORY.SpecAgnosticTracked,
} or {}

local COOLDOWN_CATALOG_CATS = CATEGORY and {
    CATEGORY.Essential,
    CATEGORY.Utility,
    CATEGORY.EquipSlotEssential,
    CATEGORY.SpecAgnosticEssential,
} or {}

local function isActiveCategory(category, kind)
    if not CATEGORY then
        return false
    end
    if kind == 'buff' then
        return category == CATEGORY.TrackedBuff or category == CATEGORY.TrackedBar
    end
    return category == CATEGORY.Essential or category == CATEGORY.Utility
end

local function defaultCategoryOf(info)
    local hidden = bit.band(info.flags, Enum.CooldownSetSpellFlags.HideByDefault) ~= 0
    if not hidden then
        return info.category
    end
    if info.category == CATEGORY.Essential or info.category == CATEGORY.Utility then
        return CATEGORY.HiddenActive or -1
    elseif info.category == CATEGORY.TrackedBuff or info.category == CATEGORY.TrackedBar then
        return CATEGORY.HiddenPassive or -2
    end
    return info.category
end

local function targetCategoryOf(info, kind)
    if kind == 'buff' then
        return CATEGORY.TrackedBuff
    end
    if info.category == CATEGORY.Utility then
        return CATEGORY.Utility
    end
    return CATEGORY.Essential
end

local function findCatalogMatches(spellIDs, kind)
    if not EXUI.IsRetail() or not CATEGORY or not C_CooldownViewer or not C_CooldownViewer.GetCooldownViewerCategorySet then
        return {}
    end
    local wanted = {}
    for _, id in ipairs(spellIDs or {}) do
        if id then
            wanted[id] = true
        end
    end
    if not next(wanted) then
        return {}
    end
    local cats = kind == 'buff' and BUFF_CATALOG_CATS or COOLDOWN_CATALOG_CATS
    local matches, seen = {}, {}
    for _, cat in ipairs(cats) do
        for _, cooldownID in ipairs(C_CooldownViewer.GetCooldownViewerCategorySet(cat, false) or {}) do
            if not seen[cooldownID] then
                local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldownID)
                if info and info.isKnown
                    and (kind ~= 'cooldown' or bit.band(info.flags, Enum.CooldownSetSpellFlags.HideAura) == 0) then
                    local matched = (info.spellID and wanted[info.spellID])
                        or (info.overrideSpellID and wanted[info.overrideSpellID])
                    if not matched then
                        for _, linked in ipairs(info.linkedSpellIDs or {}) do
                            if wanted[linked] then
                                matched = true
                                break
                            end
                        end
                    end
                    if matched then
                        seen[cooldownID] = true
                        matches[#matches + 1] = {
                            cooldownID = cooldownID,
                            defaultCategory = defaultCategoryOf(info),
                            targetCategory = targetCategoryOf(info, kind),
                        }
                    end
                end
            end
        end
    end
    return matches
end

local function decodeLayoutData()
    local raw = C_CooldownViewer.GetLayoutData()
    if not raw or raw == '' then
        return {
            [SAVE_FIELD_VERSION] = SAVE_FORMAT_VERSION,
            [SAVE_FIELD_ACTIVE] = {},
            [SAVE_FIELD_LAYOUTS] = {},
            [SAVE_FIELD_NAMES] = {},
        }
    end
    local delim = raw:find('|', 1, true)
    if not delim or tonumber(raw:sub(1, delim - 1)) ~= ENCODING_VERSION then
        return nil
    end
    local decoded = C_EncodingUtil.DecodeBase64(raw:sub(delim + 1))
    local inflated = decoded and C_EncodingUtil.DecompressString(decoded, Enum.CompressionMethod.Deflate)
    local tbl = inflated and C_EncodingUtil.DeserializeCBOR(inflated)
    if type(tbl) ~= 'table' then
        return nil
    end
    local version = tbl[SAVE_FIELD_VERSION]
    if version ~= 4 and version ~= 5 then
        return nil
    end
    tbl[SAVE_FIELD_ACTIVE] = tbl[SAVE_FIELD_ACTIVE] or {}
    tbl[SAVE_FIELD_LAYOUTS] = tbl[SAVE_FIELD_LAYOUTS] or {}
    tbl[SAVE_FIELD_NAMES] = tbl[SAVE_FIELD_NAMES] or {}
    return tbl
end

local function encodeLayoutData(dataTable)
    local serialized = C_EncodingUtil.SerializeCBOR(dataTable)
    local compressed = serialized and C_EncodingUtil.CompressString(serialized, Enum.CompressionMethod.Deflate)
    local encoded = compressed and C_EncodingUtil.EncodeBase64(compressed)
    return encoded and (tostring(ENCODING_VERSION) .. '|' .. encoded) or nil
end

local function getOrCreateSpecLayout(dataTable, specTag, allowCreate)
    local activeMap = dataTable[SAVE_FIELD_ACTIVE]
    local layouts = dataTable[SAVE_FIELD_LAYOUTS]
    local names = dataTable[SAVE_FIELD_NAMES]
    local specLayouts = layouts[specTag]
    local activeID = activeMap[specTag]

    if activeID == DEFAULT_LAYOUT_ID then
        activeID = nil
    elseif activeID and specLayouts and specLayouts[activeID] then
        return specLayouts[activeID], activeID
    elseif not activeID and specLayouts then
        for id, layout in pairs(specLayouts) do
            return layout, id
        end
    end

    if not allowCreate then
        return nil, nil
    end

    local total, maxID = 0, 0
    for _, byID in pairs(layouts) do
        for id in pairs(byID) do
            total = total + 1
            if type(id) == 'number' and id > maxID then
                maxID = id
            end
        end
    end
    if total >= MAX_LAYOUTS then
        return nil, nil, 'max_layouts'
    end

    local newID = maxID + 1
    layouts[specTag] = layouts[specTag] or {}
    local newLayout = {}
    layouts[specTag][newID] = newLayout
    activeMap[specTag] = newID
    names[newID] = (CooldownViewerUtil and CooldownViewerUtil.GetClassAndSpecTagText(specTag)) or 'ExalityUI'
    return newLayout, newID
end

local function savedCategoryOf(layout, match)
    local overrides = layout and layout[SAVE_FIELD_CATEGORY_OVERRIDES]
    if overrides then
        for category, ids in pairs(overrides) do
            for _, id in ipairs(ids) do
                if id == match.cooldownID then
                    return tonumber(category)
                end
            end
        end
    end
    return match.defaultCategory
end

local function assignCategoryOverride(layout, match)
    local overrides = layout[SAVE_FIELD_CATEGORY_OVERRIDES]
    if overrides then
        for category, ids in pairs(overrides) do
            for index = #ids, 1, -1 do
                if ids[index] == match.cooldownID then
                    table.remove(ids, index)
                end
            end
            if #ids == 0 then
                overrides[category] = nil
            end
        end
    end
    if match.targetCategory ~= match.defaultCategory then
        if not overrides then
            overrides = {}
            layout[SAVE_FIELD_CATEGORY_OVERRIDES] = overrides
        end
        overrides[match.targetCategory] = overrides[match.targetCategory] or {}
        table.insert(overrides[match.targetCategory], match.cooldownID)
    elseif overrides and not next(overrides) then
        layout[SAVE_FIELD_CATEGORY_OVERRIDES] = nil
    end
end

local function isLayoutManagerReady()
    local settings = CooldownViewerSettings
    local manager = settings and settings:GetLayoutManager()
    return manager ~= nil and manager:IsLoaded() == true
end

local function refreshOpenOptions()
    local optionsFields = EXUI:GetModule('options-fields')
    if optionsFields and optionsFields.pageScroll and optionsFields.pageScroll:IsShown() then
        optionsFields:RefreshOptions()
    end
end

function bridge:InstallSettingsHideHook()
    if self.settingsHideHooked or not CooldownViewerSettings then
        return
    end
    self.settingsHideHooked = true
    CooldownViewerSettings:HookScript('OnHide', function()
        C_Timer.After(0, function()
            if bridge.enabled and bridge.lastRequirements then
                bridge:EnsureTracked(bridge.lastRequirements)
            end
        end)
    end)
end

function bridge:FlushEnsureTracked()
    if not self.enabled or not self.pendingRequirements then
        self.deferredEnsure = false
        return
    end
    local reqs = self.pendingRequirements
    self.pendingRequirements = nil
    self.deferredEnsure = false
    self:EnsureTracked(reqs)
end

-- requirements: { { spellIDs = { ... }, kind = 'buff' | 'cooldown' }, ... }
function bridge:EnsureTracked(requirements)
    self.lastRequirements = requirements
    if not self.wanted or not requirements or #requirements == 0 then
        return
    end
    self:ScheduleViewerCheck()
    if not EXUI.IsRetail() or not C_CooldownViewer or not C_CooldownViewer.SetLayoutData
        or not C_CooldownViewer.IsCooldownViewerAvailable() then
        return
    end
    self:InstallSettingsHideHook()

    if InCombatLockdown() then
        self.pendingRequirements = requirements
        self.deferredEnsure = true
        EXUI:RegisterEventHandler('PLAYER_REGEN_ENABLED', 'cdm-bridge-ensure-combat', function()
            EXUI:UnregisterEventHandler('PLAYER_REGEN_ENABLED', 'cdm-bridge-ensure-combat')
            bridge:FlushEnsureTracked()
        end)
        return
    end

    if not isLayoutManagerReady() then
        self.pendingRequirements = requirements
        self.deferredEnsure = true
        EXUI:RegisterEventHandler('COOLDOWN_VIEWER_DATA_LOADED', 'cdm-bridge-ensure-load', function()
            EXUI:UnregisterEventHandler('COOLDOWN_VIEWER_DATA_LOADED', 'cdm-bridge-ensure-load')
            C_Timer.After(0, function()
                bridge:FlushEnsureTracked()
            end)
        end)
        if not self.loadRetryScheduled then
            self.loadRetryScheduled = true
            C_Timer.After(0.5, function()
                bridge.loadRetryScheduled = false
                if bridge.deferredEnsure and isLayoutManagerReady() then
                    EXUI:UnregisterEventHandler('COOLDOWN_VIEWER_DATA_LOADED', 'cdm-bridge-ensure-load')
                    bridge:FlushEnsureTracked()
                end
            end)
        end
        return
    end

    if CooldownViewerSettings and CooldownViewerSettings:IsShown() then
        self.pendingRequirements = requirements
        self.deferredEnsure = true
        return
    end

    local specTag = CooldownViewerUtil and CooldownViewerUtil.GetCurrentClassAndSpecTag()
    if not specTag then
        return
    end

    local dataTable = decodeLayoutData()
    if not dataTable then
        return
    end

    local currentLayout = getOrCreateSpecLayout(dataTable, specTag, false)
    local toAdd = {}
    local seenAdd = {}
    for _, req in ipairs(requirements) do
        local matches = findCatalogMatches(req.spellIDs, req.kind)
        local alreadyInSaved = false
        for _, match in ipairs(matches) do
            if isActiveCategory(savedCategoryOf(currentLayout, match), req.kind) then
                alreadyInSaved = true
                break
            end
        end
        if not alreadyInSaved and matches[1] and not seenAdd[matches[1].cooldownID] then
            seenAdd[matches[1].cooldownID] = true
            toAdd[#toAdd + 1] = matches[1]
        end
    end

    if #toAdd == 0 then
        self.maxLayoutsBlocked = false
        return
    end

    local targetLayout, _, err = getOrCreateSpecLayout(dataTable, specTag, true)
    if not targetLayout then
        self.maxLayoutsBlocked = err == 'max_layouts'
        refreshOpenOptions()
        return
    end
    self.maxLayoutsBlocked = false

    for _, match in ipairs(toAdd) do
        assignCategoryOverride(targetLayout, match)
    end

    local encoded = encodeLayoutData(dataTable)
    if not encoded then
        return
    end

    local ok = pcall(C_CooldownViewer.SetLayoutData, encoded)
    if not ok then
        return
    end

    for _, match in ipairs(toAdd) do
        self.pendingReload[match.cooldownID] = true
    end
    refreshOpenOptions()

    if not self.reloadPrompted and not (self.viewerDialog and self.viewerDialog:IsShown()) then
        self.reloadPrompted = true
        local reloadDialog = EXUI:GetModule('options-reload-dialog')
        if reloadDialog and reloadDialog.ShowDialog then
            reloadDialog:ShowDialog(EXUI.L["Added missing spells to Blizzard's Cooldown Manager. Reload UI for them to take effect."])
        end
    end
end

-- Option notice status: 'tracked', 'viewers_hidden', 'pending_reload', 'max_layouts', 'deferred', 'not_in_catalog', 'untracked', 'unknown'.
function bridge:GetTrackStatus(spellIDs, kind)
    if not self.enabled then
        return 'unknown'
    end
    local live = self:IsTracked(spellIDs, kind)
    if live == true then
        return 'tracked'
    end
    local matches = findCatalogMatches(spellIDs, kind)
    if (#matches > 0 or not EXUI.IsRetail()) and self:HasHiddenViewer(kind) then
        return 'viewers_hidden'
    end
    for _, match in ipairs(matches) do
        if self.pendingReload[match.cooldownID] then
            return 'pending_reload'
        end
    end
    if live == nil then
        return 'unknown'
    end
    if #matches == 0 then
        return 'not_in_catalog'
    end
    if self.maxLayoutsBlocked then
        return 'max_layouts'
    end
    if self.deferredEnsure then
        return 'deferred'
    end
    return 'untracked'
end
