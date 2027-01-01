---@class ExalityUI
local EXUI = select(2, ...)

---@class EXUIData
local data = EXUI:GetModule('data')

-- Changes to a profile that only this character has. Modules keep reading and writing one table, `live`. It is the
-- shared profile plus the character's changes, and what differs from `shared` is stored with the character.
--
-- A patch is { v = values to set, r = keys to remove, c = patches of the tables inside }.
---@class EXUICharacterSettings
local characterSettings = EXUI:GetModule('character-settings')
EXUI.utils.addObserver(characterSettings)

-- { name, live, shared, known }. `known` is `live` as of the last Flush, so the difference is new changes.
characterSettings.session = nil
characterSettings.enabled = false
-- Goes up when the shared profile changes
characterSettings.revision = 0

local LOGIN_EVENT_ID = 'character-settings'

-- A position only makes sense as a whole, so keys with the same start belong together
local POSITION_ENDINGS = {
    'relativeanchorpoint', 'relativepoint', 'anchorpoint', 'anchorframe', 'anchorto', 'relativeto',
    'xoffset', 'yoffset', 'offsetx', 'offsety', 'xoff', 'yoff', 'point',
}

local function positionGroup(key)
    if type(key) ~= 'string' then
        return nil
    end
    local lower = key:lower()
    if lower == 'x' or lower == 'y' then
        return ''
    end
    for _, ending in ipairs(POSITION_ENDINGS) do
        if lower:sub(-#ending) == ending then
            return lower:sub(1, -#ending - 1)
        end
    end
end

local function isColor(value)
    return type(value) == 'table' and type(value.r) == 'number' and type(value.g) == 'number' and type(value.b) == 'number'
end

local function isListOrColor(value)
    return value[1] ~= nil or isColor(value)
end

-- Lists, colors and gradients are kept or replaced as a whole
local function isWhole(value)
    return isListOrColor(value) or isColor(value.to)
end

local function copy(value)
    return type(value) == 'table' and CopyTable(value) or value
end

-- Edit Mode writes positions again when it closes, with tiny differences
local NUMBER_TOLERANCE = 0.0001

local function equal(a, b)
    if type(a) == 'number' and type(b) == 'number' then
        return math.abs(a - b) < NUMBER_TOLERANCE
    end
    if type(a) ~= 'table' or type(b) ~= 'table' then
        return a == b
    end
    for key, value in pairs(a) do
        if not equal(value, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

local function put(patch, kind, key, value)
    patch = patch or {}
    patch[kind] = patch[kind] or {}
    patch[kind][key] = value
    return patch
end

local function putValue(patch, key, value)
    if value == nil then
        return put(patch, 'r', key, true)
    end
    return put(patch, 'v', key, copy(value))
end

---The patch that turns `from` into `to`, nil when they are the same.
local function diff(from, to)
    local patch, groups
    local function compare(key, old, new)
        if type(old) == 'table' and type(new) == 'table' and not isWhole(old) and not isWhole(new) then
            local inner = diff(old, new)
            if inner then
                patch = put(patch, 'c', key, inner)
            end
        elseif not equal(old, new) then
            patch = putValue(patch, key, new)
            local group = positionGroup(key)
            if group then
                groups = groups or {}
                groups[group] = true
            end
        end
    end
    for key, new in pairs(to) do
        compare(key, from[key], new)
    end
    for key, old in pairs(from) do
        if to[key] == nil then
            compare(key, old, nil)
        end
    end
    if groups then
        for key, value in pairs(to) do
            if type(value) ~= 'table' and groups[positionGroup(key) or false] then
                patch = putValue(patch, key, value)
            end
        end
    end
    return patch
end

---Returns the patch that takes it back. Tables that are not there are skipped: what is inside them has no place.
local function apply(target, patch)
    local inverse
    for key, value in pairs(patch.v or {}) do
        inverse = putValue(inverse, key, target[key])
        target[key] = copy(value)
    end
    for key in pairs(patch.r or {}) do
        if target[key] ~= nil then
            inverse = putValue(inverse, key, target[key])
            target[key] = nil
        end
    end
    for key, inner in pairs(patch.c or {}) do
        -- Saved changes can still have parts of a gradient
        if type(target[key]) == 'table' and not isListOrColor(target[key]) then
            local innerInverse = apply(target[key], inner)
            if innerInverse then
                inverse = put(inverse, 'c', key, innerInverse)
            end
        end
    end
    return inverse
end

-- Entries can name the entry of the same table they belong to (Cooldown Manager groups)
local function parentOf(entry)
    return type(entry) == 'table' and type(entry.parentID) == 'string' and entry.parentID or nil
end

-- Where an entry is, which only makes sense together
local PLACEMENT = { 'parentID', 'scope', 'line', 'order' }

local function copyPlacement(entry, from)
    for _, key in ipairs(PLACEMENT) do
        entry[key] = copy(from[key])
    end
end

---`patch` for the shared profile: without what belongs to something that only this character has, and with everything
---inside of what it removes.
local function forShared(target, patch)
    local result
    local function exists(id, seen)
        local added = patch.v and patch.v[id]
        if added == nil then
            return target[id] ~= nil
        end
        local parentID = parentOf(added)
        seen = seen or {}
        if not parentID or seen[id] then
            return not parentID
        end
        seen[id] = true
        return exists(parentID, seen)
    end
    for key, value in pairs(patch.v or {}) do
        local parentID = parentOf(value)
        if not parentID or exists(parentID) then
            result = put(result, 'v', key, value)
        end
    end
    for key, inner in pairs(patch.c or {}) do
        local parentID = parentOf(inner.v)
        if parentID and not exists(parentID) then
            inner = { v = CopyTable(inner.v, true), r = inner.r and CopyTable(inner.r), c = inner.c and CopyTable(inner.c, true) }
            for _, kind in ipairs({ 'v', 'r', 'c' }) do
                for _, name in ipairs(inner[kind] and PLACEMENT or {}) do
                    inner[kind][name] = nil
                end
            end
        end
        inner = type(target[key]) == 'table' and forShared(target[key], inner) or nil
        if inner then
            result = put(result, 'c', key, inner)
        end
    end
    local function remove(key)
        if result and result.r and result.r[key] then
            return
        end
        result = put(result, 'r', key, true)
        for inside, entry in pairs(target) do
            local moved = result.c and result.c[inside]
            local isMoved = moved and ((moved.v and moved.v.parentID ~= nil) or (moved.r and moved.r.parentID))
            if parentOf(entry) == key and not isMoved and not (result.v and result.v[inside] ~= nil) then
                remove(inside)
            end
        end
    end
    for key in pairs(patch.r or {}) do
        remove(key)
    end
    return result
end

local function isInLoop(entries, key)
    local seen = {}
    local id = parentOf(entries[key])
    while id and not seen[id] do
        if id == key then
            return true
        end
        seen[id] = true
        id = parentOf(entries[id])
    end
    return false
end

-- The profile and the character can both have moved or deleted things. What is left without a place goes back to the one
-- it has in the profile, or is gone with what it was in.
local function repairParents(live, shared, patch)
    shared = type(shared) == 'table' and shared or {}
    local changed
    repeat
        changed = false
        for key, entry in pairs(live) do
            local parentID = parentOf(entry)
            local placed = type(shared[key]) == 'table' and shared[key] or {}
            if parentID and placed.parentID ~= parentID and isInLoop(live, key) then
                copyPlacement(entry, placed)
                changed = true
            elseif parentID and live[parentID] == nil then
                local original = type(shared[key]) == 'table' and shared[key]
                local originalParent = original and parentOf(original)
                if original and originalParent ~= parentID and (not originalParent or live[originalParent] ~= nil) then
                    copyPlacement(entry, original)
                    changed = true
                elseif not original or originalParent ~= parentID or shared[parentID] ~= nil then
                    live[key] = nil
                    changed = true
                end
            end
        end
    until not changed
    for key, inner in pairs(patch.c or {}) do
        if type(live[key]) == 'table' then
            repairParents(live[key], shared[key], inner)
        end
    end
end

---The part of `patch` that touches the same settings as `moved`, where `target` still is as `opposite` left it.
local function within(patch, moved, target, opposite)
    local result
    local function isExpected(key)
        return equal(target[key], opposite.v and opposite.v[key])
    end
    for _, kind in ipairs({ 'v', 'r' }) do
        for key, value in pairs(patch[kind] or {}) do
            if ((moved.v and moved.v[key] ~= nil) or (moved.r and moved.r[key]) or (moved.c and moved.c[key]))
                and isExpected(key) then
                result = put(result, kind, key, value)
            end
        end
    end
    -- Things inside of what comes back or goes, which this character may not have had
    local added
    repeat
        added = false
        for _, kind in ipairs({ 'v', 'r' }) do
            for key, value in pairs(patch[kind] or {}) do
                local parentID = parentOf(kind == 'v' and value or target[key])
                local isIncluded = result and result[kind] and result[kind][key] ~= nil
                if parentID and not isIncluded and result and result[kind] and result[kind][parentID] ~= nil
                    and isExpected(key) then
                    result[kind][key] = value
                    added = true
                end
            end
        end
    until not added
    for key, inner in pairs(patch.c or {}) do
        local innerMoved = moved.c and moved.c[key]
        local isWholeMoved = (moved.v and moved.v[key] ~= nil) or (moved.r and moved.r[key])
        local innerOpposite = opposite.c and opposite.c[key]
        innerMoved = isWholeMoved and inner or innerMoved
        if innerMoved and innerOpposite and type(target[key]) == 'table' then
            inner = within(inner, innerMoved, target[key], innerOpposite)
            if inner then
                result = put(result, 'c', key, inner)
            end
        end
    end
    return result
end

---`patch` without everything `own` has a say in.
local function without(patch, own)
    local result
    local function isOwn(key)
        return (own.v and own.v[key] ~= nil) or (own.r and own.r[key]) or false
    end
    for _, kind in ipairs({ 'v', 'r' }) do
        for key, value in pairs(patch[kind] or {}) do
            if not isOwn(key) and not (own.c and own.c[key]) then
                result = put(result, kind, key, value)
            end
        end
    end
    for key, inner in pairs(patch.c or {}) do
        if not isOwn(key) then
            local ownInner = own.c and own.c[key]
            inner = ownInner and without(inner, ownInner) or not ownInner and inner or nil
            if inner then
                result = put(result, 'c', key, inner)
            end
        end
    end
    return result
end

------------------------------------------------------------
-- Saved with the character

local function getSaved()
    if type(ExalityUICharData.profileChanges) ~= 'table' then
        ExalityUICharData.profileChanges = {}
    end
    return ExalityUICharData.profileChanges
end

local function addonVersion()
    return EXUI.GetChangelog()[1].version
end

-- Ties the changes to their profile, which another character can rename or replace
characterSettings.AddProfileID = function(_, profile)
    profile.profileID = EXUI.utils.generateRandomString(10)
end

local function followProfiles()
    local names = {}
    for name, profile in pairs(data.data.profiles) do
        if profile.profileID then
            names[profile.profileID] = name
        end
    end
    local saved = {}
    for oldName, entry in pairs(getSaved()) do
        local name = type(entry) == 'table' and entry.id and names[entry.id]
        -- A second game client can have written the profiles without IDs
        local profile = data.data.profiles[oldName]
        if not name and type(entry) == 'table' and profile and not profile.profileID then
            profile.profileID = entry.id
            name = oldName
        end
        if name then
            saved[name] = entry
        end
    end
    for _, profile in pairs(data.data.profiles) do
        if not profile.profileID then
            characterSettings:AddProfileID(profile)
        end
    end
    for name, entry in pairs(saved) do
        entry.id = data.data.profiles[name].profileID
    end
    ExalityUICharData.profileChanges = saved
end

------------------------------------------------------------
-- Session

local function startSession(self, own)
    local name = data:GetCurrentProfile()
    local live = data.data.profiles[name]
    local session = { name = name, live = live, shared = CopyTable(live) }
    if own then
        apply(live, own)
        repairParents(live, session.shared, own)
        session.loaded = own
    end
    session.known = CopyTable(live)
    self.session = session
end

---Before any module reads the profile.
characterSettings.Load = function(self)
    followProfiles()
    local saved = getSaved()[data:GetCurrentProfile()]
    if type(saved) == 'table' and type(saved.changes) == 'table' then
        startSession(self, saved.changes)
        self.session.loadedVersion = saved.version
        -- Also when a module fails to start and the rest of the login is skipped
        EXUI:RegisterEventHandler('PLAYER_LOGIN', LOGIN_EVENT_ID, function()
            self:FinishLoad()
        end)
    end
end

local function takeChanges(session)
    local changes = diff(session.known, session.live)
    if changes then
        apply(session.known, changes)
    end
    return changes
end

-- Settings of an older version are converted on their own, by what data:FillEverything runs. Conversions have to be there.
-- What is new since then is taken over, as it can hold random IDs.
local function convertShared(session)
    local isNew = {}
    for key in pairs(session.live) do
        isNew[key] = session.shared[key] == nil and not (session.loaded.v and session.loaded.v[key] ~= nil)
    end
    xpcall(data.FillEverything, CallErrorHandler, data)
    takeChanges(session)
    data:ReadFromProfile(session.shared, function()
        data:FillEverything()
    end)
    for key, value in pairs(session.live) do
        if isNew[key] ~= false and not (session.loaded.v and session.loaded.v[key] ~= nil) then
            session.shared[key] = copy(value)
        end
    end
end

---After every module started. They fill in and convert settings then, which must not carry the character's values
---over to the shared profile.
characterSettings.FinishLoad = function(self)
    local session = self.session
    if not session or not session.loaded then
        return
    end
    EXUI:UnregisterEventHandler('PLAYER_LOGIN', LOGIN_EVENT_ID)
    local changes = takeChanges(session)
    if session.loadedVersion ~= addonVersion() then
        convertShared(session)
    elseif changes then
        changes = without(changes, session.loaded)
        if changes then
            apply(session.shared, changes)
        end
    end
    session.loaded = nil
    self.revision = self.revision + 1
end

---Sorts out the changes since the last time: into the shared profile, or left to the character.
characterSettings.Flush = function(self)
    local session = self.session
    if not session or session.loaded then
        return
    end
    local changes = takeChanges(session)
    if changes and self.replayed then
        table.insert(self.replayed, changes)
        return
    end
    changes = changes and not self.enabled and forShared(session.shared, changes) or nil
    if not changes then
        return
    end
    local inverse = apply(session.shared, changes)
    if inverse then
        self.revision = self.revision + 1
        if self.tracked then
            table.insert(self.tracked, { forward = changes, inverse = inverse })
        end
    end
end

characterSettings.IsActive = function(self)
    return self.session ~= nil
end

characterSettings.IsEnabled = function(self)
    return self.enabled
end

characterSettings.SetEnabled = function(self, enabled)
    if self.enabled == enabled then
        return
    end
    self:Flush()
    if enabled and not self.session then
        startSession(self)
    end
    self:SetValue('enabled', enabled)
end

---The profile without this character's changes.
characterSettings.GetShared = function(self, name)
    local session = self.session
    if session and session.name == name then
        self:Flush()
        return session.shared
    end
    return data.data.profiles[name]
end

local function getOwn(self)
    self:Flush()
    return diff(self.session.shared, self.session.live)
end

characterSettings.HasChanges = function(self)
    return self.session ~= nil and getOwn(self) ~= nil
end

local function newEntry(profile, own)
    return { id = profile.profileID, version = addonVersion(), changes = own }
end

---Puts imported settings into the shared profile, also where they match the character's own values.
characterSettings.Import = function(self, settings)
    local session = self.session
    if not session or self.enabled then
        return
    end
    self:Flush()
    for key, value in pairs(settings) do
        session.shared[key] = copy(value)
    end
    self.revision = self.revision + 1
end

---Writes the session down and puts the shared profile back into the saved data.
characterSettings.Close = function(self)
    local session = self.session
    if not session then
        return
    end
    -- Half loaded, what is saved is still the best there is
    if not session.loaded then
        xpcall(function()
            local own = getOwn(self)
            getSaved()[session.name] = own and newEntry(session.shared, own) or nil
        end, CallErrorHandler)
    end
    data.data.profiles[session.name] = session.shared
    self.session = nil
    self:SetValue('enabled', false)
end

---Forgets the changes to one profile. Needs a reload when it is the current one.
characterSettings.Discard = function(self, name)
    if self.session and self.session.name == name then
        self:Close()
    end
    getSaved()[name] = nil
end

---A copy of a profile that is made to go back to it needs the character's changes too.
characterSettings.CopyTo = function(self, name)
    local own = self.session and getOwn(self)
    getSaved()[name] = own and newEntry(data.data.profiles[name], own) or nil
end

characterSettings.OnProfileRenamed = function(self, oldName, newName)
    local saved = getSaved()
    saved[oldName], saved[newName] = nil, saved[oldName]
    if self.session and self.session.name == oldName then
        self.session.name = newName
    end
end

------------------------------------------------------------
-- Undo. A change can touch the shared profile, the character's own value or both.

---Runs fn, which changes settings, and returns what undo needs to know about the shared profile.
characterSettings.Track = function(self, fn)
    if not self.session or self.replayed or self.tracked then
        fn()
        return nil
    end
    self:Flush()
    local tracked = {}
    self.tracked = tracked
    xpcall(fn, CallErrorHandler)
    self:Flush()
    self.tracked = nil
    return tracked
end

characterSettings.MergeTracked = function(self, tracked, added)
    if not tracked or not added then
        return tracked or added
    end
    tAppendAll(tracked, added)
    return tracked
end

---Runs fn as if the switch was on.
characterSettings.RunForCharacter = function(self, fn)
    self:Flush()
    local enabled = self.enabled
    self.enabled = true
    xpcall(fn, CallErrorHandler)
    self:Flush()
    self.enabled = enabled
end

---Runs fn, which puts the settings on screen back, and does the same to the shared profile.
characterSettings.Replay = function(self, tracked, isUndo, fn)
    local session = self.session
    if not session then
        fn()
        return
    end
    self:Flush()
    if not tracked then
        -- From before the character had changes of its own, when everything was shared
        local enabled = self.enabled
        self.enabled = false
        xpcall(fn, CallErrorHandler)
        self:Flush()
        self.enabled = enabled
        return
    end
    self.replayed = {}
    xpcall(fn, CallErrorHandler)
    self:Flush()
    local replayed = self.replayed
    self.replayed = nil
    -- Settings that fn left alone, because they were changed again since, stay in the profile too
    local first, last, direction = 1, #tracked, 1
    if isUndo then
        first, last, direction = #tracked, 1, -1
    end
    for i = first, last, direction do
        for _, moved in ipairs(replayed) do
            local patch, opposite = tracked[i].forward, tracked[i].inverse
            if isUndo then
                patch, opposite = opposite, patch
            end
            patch = within(patch, moved, session.shared, opposite)
            if patch then
                apply(session.shared, patch)
            end
        end
    end
    self.revision = self.revision + 1
end
