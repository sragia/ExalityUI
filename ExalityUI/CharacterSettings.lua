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

-- Lists and colors are kept or replaced as a whole
local function isWhole(value)
    return value[1] ~= nil or (type(value.r) == 'number' and type(value.g) == 'number' and type(value.b) == 'number')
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
        if type(target[key]) == 'table' and not isWhole(target[key]) then
            local innerInverse = apply(target[key], inner)
            if innerInverse then
                inverse = put(inverse, 'c', key, innerInverse)
            end
        end
    end
    return inverse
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

-- Profiles can be renamed or deleted on another character
local function followProfiles()
    local saved = getSaved()
    local renames = data.data.profileRenames or {}
    for _, name in ipairs(GetKeysArray(saved)) do
        if not data:HasProfile(name) then
            local newName, steps = renames[name], 0
            while newName and not data:HasProfile(newName) and steps < 20 do
                newName, steps = renames[newName], steps + 1
            end
            if newName and data:HasProfile(newName) and not saved[newName] then
                saved[newName] = saved[name]
            end
            saved[name] = nil
        end
    end
end

------------------------------------------------------------
-- Session

local function startSession(self, own)
    local name = data:GetCurrentProfile()
    local live = data.data.profiles[name]
    local session = { name = name, live = live, shared = CopyTable(live) }
    if own then
        apply(live, own)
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
    end
end

local function takeChanges(session)
    local changes = diff(session.known, session.live)
    if changes then
        apply(session.known, changes)
    end
    return changes
end

-- Settings of an older version are converted on their own. What is new since then is taken over, as it can hold random IDs.
local function convertShared(session)
    local isNew = {}
    for key in pairs(session.live) do
        isNew[key] = session.shared[key] == nil and not (session.loaded.v and session.loaded.v[key] ~= nil)
    end
    data:FillEverything()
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
    if not changes or self.enabled or self.isReplaying then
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

---Writes the session down and puts the shared profile back into the saved data.
characterSettings.Close = function(self)
    local session = self.session
    if not session then
        return
    end
    xpcall(function()
        local own = getOwn(self)
        getSaved()[session.name] = own and { version = addonVersion(), changes = own } or nil
    end, CallErrorHandler)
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
    getSaved()[name] = own and { version = addonVersion(), changes = own } or nil
end

characterSettings.OnProfileRenamed = function(self, oldName, newName)
    local saved = getSaved()
    saved[oldName], saved[newName] = nil, saved[oldName]
    if self.session and self.session.name == oldName then
        self.session.name = newName
    end
    data.data.profileRenames = data.data.profileRenames or {}
    data.data.profileRenames[oldName] = newName
    data.data.profileRenames[newName] = nil
end

------------------------------------------------------------
-- Undo. A change can touch the shared profile, the character's own value or both.

---Runs fn, which changes settings, and returns what undo needs to know about the shared profile.
characterSettings.Track = function(self, fn)
    if not self.session or self.isReplaying or self.tracked then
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
    local first, last, direction = 1, #tracked, 1
    if isUndo then
        first, last, direction = #tracked, 1, -1
    end
    for i = first, last, direction do
        apply(session.shared, isUndo and tracked[i].inverse or tracked[i].forward)
    end
    self.revision = self.revision + 1
    self.isReplaying = true
    xpcall(fn, CallErrorHandler)
    self:Flush()
    self.isReplaying = false
end
