---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUICDMData
local data = EXUI:GetModule('cdm-data')

---@class EXUICDMDefaults
local defaults = EXUI:GetModule('cdm-defaults')

---@class EXUICDMCatalog
local catalog = EXUI:GetModule('cdm-catalog')

---@class EXUICDMPrefill
local prefill = EXUI:GetModule('cdm-prefill')

-- Edit Mode defaults per viewer, used until Edit Mode has applied its settings.
local FALLBACK = {
    essential = { IconLimit = 12, IconPadding = 2 },
    utility = { IconLimit = 7, IconPadding = 2 },
    buffs = { IconPadding = 5, HideWhenInactive = 1 },
    bars = { IconPadding = 5, Orientation = 1, IconDirection = 0, HideWhenInactive = 1 },
}

local function settingsOf(viewer)
    local frame = _G[viewer.frame]
    local ready = frame and frame.GetSettingValue and rawget(frame, 'settingMap') ~= nil
    local fallback = FALLBACK[viewer.key]
    return function(key, default)
        local enum = Enum.EditModeCooldownViewerSetting[key]
        if ready and enum then
            return frame:GetSettingValue(enum)
        end
        return fallback[key] or default
    end
end

-- Top of the main group, below the middle of the screen so it stays clear of the character.
local MAIN_GROUP_POSITION = { anchorPoint = 'TOP', relativePoint = 'CENTER', XOff = 0, YOff = -120 }
local MAIN_GROUP_SPACING = 6

local function applyGroupLook(node, viewer, setting)
    local scale = setting('IconSize', 100) / 100
    local padding = setting('IconPadding', 2)
    local hideInactive = setting('HideWhenInactive', 0) == 1
    local layout = node.layout
    layout.spacingX, layout.spacingY = padding, padding
    -- Blizzard's viewers only read the direction as left / right and always add rows downwards.
    layout.growX = setting('IconDirection', 1) == Enum.CooldownViewerIconDirection.Left and 'LEFT' or 'RIGHT'
    layout.growY = 'DOWN'
    if viewer.bar then
        layout.mode = 'row'
        layout.direction = 'vertical'
        layout.collapse = hideInactive
        node.barAppearance.width = math.floor(220 * setting('BarWidthScale', 100) / 100 * scale + 0.5)
        node.barAppearance.height = math.floor(viewer.size * scale + 0.5)
        node.texts = {
            { kind = 'name', anchorPoint = 'LEFT', relativePoint = 'LEFT', XOff = node.barAppearance.height + 4, justify = 'LEFT' },
            { kind = 'cooldown', anchorPoint = 'RIGHT', relativePoint = 'RIGHT', XOff = -4, justify = 'RIGHT' },
        }
        for _, text in ipairs(node.texts) do
            defaults:BuildText(text)
        end
        return
    end
    local size = math.floor(viewer.size * scale + 0.5)
    node.iconAppearance.width, node.iconAppearance.height = size, size
    layout.direction = setting('Orientation', 0) == Enum.CooldownViewerOrientation.Vertical and 'vertical'
        or 'horizontal'
    if viewer.aura then
        layout.mode = 'row'
        layout.align = 'center'
        layout.collapse = hideInactive
    else
        layout.mode = 'grid'
        layout.perLine = setting('IconLimit', 8)
    end
end

local function auraSource(source, entry)
    local ids = {}
    for _, spellID in ipairs(entry.spellIDs) do
        ids[#ids + 1] = tostring(spellID)
    end
    source.spellIDs = CopyTable(entry.spellIDs)
    source.input = table.concat(ids, ', ')
    source.unit = entry.unit
    source.filter = entry.filter
end

-- Cooldowns with an aura show it over the cooldown while it is up, like Blizzard's viewers do.
local function addLinkedAura(node, info)
    local entry = catalog.BuildAuraEntry(info)
    if not entry then
        return
    end
    local linked = { takeover = true, icon = 'aura', swipe = true }
    auraSource(linked, entry)
    defaults:BuildLinkedAura(linked)
    node.linkedAuras[#node.linkedAuras + 1] = linked
end

-- Contents of a filled group always belong to this class and specialization, whatever its root is scoped to.
local function createItem(groupID, name)
    local id, node = data:Create('item', groupID)
    data:SetContentMode(id, 'spec')
    node.name = name
    return node
end

-- What a group already got, by ID and name: a talent changes the name of a spell, a new rank its ID.
local function remember(given, source, name)
    if source.type == 'equipment' then
        given['slot:' .. source.slot] = true
        return
    end
    for _, spellID in ipairs(source.spellID and { source.spellID } or source.spellIDs or {}) do
        given['spell:' .. spellID] = true
    end
    if name then
        given[name] = true
    end
end

local function isGiven(given, source, name)
    if source.type == 'equipment' then
        return given['slot:' .. source.slot] == true
    end
    for _, spellID in ipairs(source.spellID and { source.spellID } or source.spellIDs or {}) do
        if given['spell:' .. spellID] then
            return true
        end
    end
    return given[name] == true
end

local function addItem(groupID, viewer, info, hideInactive, given)
    if viewer.aura then
        local entry = catalog.BuildAuraEntry(info)
        if not entry or isGiven(given, entry, entry.name) then
            return false
        end
        local node = createItem(groupID, entry.name)
        node.display = viewer.bar and 'bar' or 'icon'
        node.source.type = 'aura'
        auraSource(node.source, entry)
        node.visibility.auraState = hideInactive and 'active' or 'always'
        return true
    end
    local entry = catalog.BuildCooldownEntry(info)
    if not entry or isGiven(given, entry.source, entry.name) then
        return false
    end
    local node = createItem(groupID, entry.name)
    for key, value in pairs(entry.source) do
        node.source[key] = value
    end
    local auraHidden = bit.band(info.flags, Enum.CooldownSetSpellFlags.HideAura) ~= 0
    if info.hasAura and not auraHidden and not info.equipSlot then
        addLinkedAura(node, info)
    end
    return true
end

local function addSpell(groupID, spell)
    local node = createItem(groupID, spell.name)
    node.source.type = 'spell'
    node.source.spellID = spell.spellID
end

local VIEWER_BY_KEY = {}
for _, viewer in ipairs(catalog.VIEWERS) do
    VIEWER_BY_KEY[viewer.key] = viewer
end

-- What this specialization can be filled with: the viewers' lists, or the action bars' spells when those have nothing.
-- Returns nil and the reason while there is neither.
local function readSource(current)
    local lists, reason, loading = catalog:GetViewerLists(current)
    if loading then
        return nil, reason
    end
    for _, list in pairs(lists or {}) do
        if #list > 0 then
            return { lists = lists }
        end
    end
    local spells = catalog:GetActionBarSpells()
    if #spells > 0 then
        return { lists = {}, spells = spells }
    end
    if not reason or reason == '' then
        reason = 'Cooldown Manager has nothing to show for this spec.'
    end
    return nil, reason
end

local function sourceFor(groupID, source)
    local viewer = VIEWER_BY_KEY[data:GetNode(groupID).fill]
    local list = viewer and source.lists[viewer.key] or {}
    local spells = (not viewer or viewer.key == 'essential') and source.spells or {}
    return list, spells, viewer
end

-- A character that levels keeps learning spells, so its groups stay open for them.
local function markFilled(groupID, source, picked)
    if not prefill:IsLevelling() then
        data:SetFilledHere(groupID)
        return
    end
    local given = data:GetGivenHere(groupID) or {}
    local list, spells, viewer = sourceFor(groupID, source or { lists = {} })
    for _, info in ipairs(list) do
        local entry = (viewer.aura and catalog.BuildAuraEntry or catalog.BuildCooldownEntry)(info)
        if entry then
            remember(given, entry.source or entry, entry.name)
        end
    end
    for _, from in ipairs({ spells, picked or {} }) do
        for _, spell in ipairs(from) do
            remember(given, spell, spell.name)
        end
    end
    data:SetFilledHere(groupID, given)
end

-- Replaces this specialization's contents, or with given only adds what is not in it. Leaves the group alone when the
-- source has nothing for it.
local function fillGroup(groupID, source, given)
    local list, spells, viewer = sourceFor(groupID, source)
    if #list + #spells == 0 then
        return 0
    end
    local isNew = not given
    if isNew then
        data:ClearContentsHere(groupID)
        given = {}
    end
    -- After clearing, only the trinkets shared by every character would come twice
    for _, child in ipairs(data:GetContents(groupID)) do
        local own = child.node.source
        if own and (not isNew or own.type == 'equipment') then
            remember(given, own, own.spellID and C_Spell.GetSpellName(own.spellID))
        end
    end
    local made = 0
    local hideInactive = viewer and settingsOf(viewer)('HideWhenInactive', 0) == 1
    for _, info in ipairs(list) do
        if addItem(groupID, viewer, info, hideInactive, given) then
            made = made + 1
        end
    end
    for _, spell in ipairs(spells) do
        if not isGiven(given, spell, spell.name) then
            addSpell(groupID, spell)
            made = made + 1
        end
    end
    markFilled(groupID, source)
    return made
end

function prefill:IsLevelling()
    return not GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
end

-- Fills one group for this class and specialization, in place of what it had for them. spells: { { spellID, name }, ... }
-- to use instead of the group's own source. Returns the number of items made, and why when there was nothing.
function prefill:FillGroup(groupID, spells)
    if not data:IsGroup(groupID) then
        return 0
    end
    if spells then
        data:ClearContentsHere(groupID)
        for _, spell in ipairs(spells) do
            addSpell(groupID, spell)
        end
        markFilled(groupID, readSource(not data:GetNode(groupID).fillDefault), spells)
        return #spells
    end
    local source, reason = readSource(not data:GetNode(groupID).fillDefault)
    if not source then
        return 0, reason
    end
    return fillGroup(groupID, source)
end

local function createMainGroup()
    local mainID, main = data:Create('group')
    main.name = 'Cooldown Manager'
    main.layout.mode = 'custom'
    main.layout.direction = 'horizontal'
    main.layout.growY = 'DOWN'
    main.layout.align = 'center'
    main.layout.collapse = true
    main.layout.spacingX, main.layout.spacingY = MAIN_GROUP_SPACING, MAIN_GROUP_SPACING
    main.position = CopyTable(MAIN_GROUP_POSITION)
    return mainID
end

-- An empty group for one of Blizzard's viewers, laid out like it
function prefill:CreateViewerGroup(viewer, parentID)
    local groupID, group = data:Create('group', parentID)
    group.name = viewer.label
    group.fill = viewer.key
    applyGroupLook(group, viewer, settingsOf(viewer))
    return groupID, group
end

-- One shared main group with a group per Blizzard viewer, each on its own line and laid out like that viewer, filled for
-- this specialization. Others fill theirs when they load. current: the active Cooldown Manager layout, otherwise
-- Blizzard's defaults. Returns the main group's id.
function prefill:CreateGroups(current)
    local source, reason = readSource(current)
    if not source then
        EXUI.utils.printOut(reason)
        return nil
    end
    local mainID = createMainGroup()
    for line, viewer in ipairs(catalog.VIEWERS) do
        -- Forever's client has no viewers to fill the others from.
        if EXUI.IsRetail() or viewer.key == 'essential' or source.lists[viewer.key] then
            local groupID, group = self:CreateViewerGroup(viewer, mainID)
            group.line = line
            group.fillDefault = not current or nil
            fillGroup(groupID, source)
        end
    end
    return mainID
end

------------------------------------------------------------
-- Automatic fill: groups with a fill that never had contents for this class and specialization, or still get new spells

-- Blizzard's layout, the known spells or the action bars can still change after a login or specialization change.
local WAIT_EVENTS = { 'COOLDOWN_VIEWER_DATA_LOADED', 'SPELLS_CHANGED', 'ACTIONBAR_SLOT_CHANGED', 'PLAYER_REGEN_ENABLED' }
local SETTLE_TIME = 1

-- Groups the source had nothing for, asked again after the next login.
local nothingFor = {}

local function pendingGroups()
    local pending = {}
    local key = data:GetContentKey()
    for id, node in pairs(data:GetNodes()) do
        if node.kind == 'group' and node.fill and not data:IsFilledHere(id) and not nothingFor[id .. key]
            and data:IsEnabled(id) and data:ScopeLoadsHere(id) then
            pending[#pending + 1] = id
        end
    end
    return pending
end

-- idle: only listen, without checking once now
function prefill:SetWaiting(waiting, idle)
    if self.timer then
        self.timer:Cancel()
        self.timer = nil
    end
    if waiting and not idle then
        self.timer = C_Timer.NewTimer(SETTLE_TIME, function()
            self.timer = nil
            self:RunAutoFill()
        end)
    end
    if (self.waiting or false) == waiting then
        return
    end
    self.waiting = waiting
    if waiting then
        EXUI:RegisterEventHandler(WAIT_EVENTS, 'cdm-fill', function()
            self:SetWaiting(true)
        end)
    else
        EXUI:UnregisterEventHandler(WAIT_EVENTS, 'cdm-fill')
    end
end

-- Called when the loaded groups or the specialization may have changed. Listens only while something is left to fill.
function prefill:CheckAutoFill()
    local pending = pendingGroups()
    local needed = #pending > 0
    local unfilled = false
    for _, groupID in ipairs(pending) do
        unfilled = unfilled or not data:GetGivenHere(groupID)
    end
    if needed ~= (self.waiting or false) or (unfilled and not self.timer) then
        self:SetWaiting(needed)
    end
end

function prefill:RunAutoFill()
    if InCombatLockdown() then
        return
    end
    local pending = pendingGroups()
    if #pending == 0 then
        self:SetWaiting(false)
        return
    end
    local sources = { current = readSource(true), default = readSource(false) }
    if not sources.current and not sources.default then
        return
    end
    local key = data:GetContentKey()
    local made = 0
    for _, groupID in ipairs(pending) do
        local given = data:GetGivenHere(groupID)
        local source = sources[data:GetNode(groupID).fillDefault and 'default' or 'current']
        if not given and #data:GetContentsHere(groupID) > 0 then
            data:SetFilledHere(groupID)
        elseif source then
            local count = fillGroup(groupID, source, given)
            made = made + count
            nothingFor[groupID .. key] = count == 0 and not self:IsLevelling() or nil
        end
    end
    self:SetWaiting(#pendingGroups() > 0, true)
    if made > 0 then
        local cdm = EXUI:GetModule('cdm')
        cdm:Rebuild()
        cdm:RefreshOpenOptions()
    end
end
