---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

local LSM = LibStub('LibSharedMedia-3.0')

-- Plain names for what a unit frame or nameplate text can show, so nobody has to know the tag codes.
---@class EXUITextChoices
local textChoices = EXUI:GetModule('text-choices')

-- `units` limits an entry to the units it can show something for.
textChoices.GROUPS = {
    {
        id = 'name',
        label = 'Name',
        entries = {
            { label = 'Name', tag = '[name]' },
            { label = 'Name in Class Color', tag = '[classcolor][name]' },
            { label = 'Level and Name', tag = '[level] [name]' },
            { label = 'Nickname', tag = '[nsrt-name]', isAvailable = function() return NSAPI ~= nil end },
        },
    },
    {
        id = 'health',
        label = 'Health',
        entries = {
            { label = 'Health', tag = '[curhp:formatted]' },
            { label = 'Health %', tag = '[perhp]%' },
            { label = 'Health % with Decimal', tag = '[perhp:1]%' },
            { label = 'Health and Health %', tag = '[curhp:formatted] ([perhp]%)' },
            { label = 'Health and Maximum', tag = '[curhp] / [maxhp]' },
            { label = 'Missing Health', tag = '[missinghp]' },
        },
    },
    {
        id = 'power',
        label = 'Power (Mana, Rage, Energy)',
        entries = {
            { label = 'Power', tag = '[curpp]' },
            { label = 'Power in Its Color', tag = '[powercolor][curpp]' },
            { label = 'Power %', tag = '[perpp]%' },
            { label = 'Power and Maximum', tag = '[curpp] / [maxpp]' },
        },
    },
    {
        id = 'details',
        label = 'Level & Type',
        entries = {
            { label = 'Level', tag = '[level]' },
            { label = 'Level in Difficulty Color', tag = '[difficultycolor][level]' },
            { label = 'Level, + for Elites', tag = '[smartlevel]' },
            { label = 'Elite, Rare or Boss', tag = '[classification]' },
            { label = 'Class or Creature Type', tag = '[smartclass]' },
            { label = 'Arena Specialization', tag = '[arenaspec]', units = { arena = true } },
        },
    },
    {
        id = 'status',
        label = 'Status',
        entries = {
            { label = 'Dead, Ghost or Offline', tag = '[status:short]' },
            -- Frames of the player also show "zzz" for resting with this one.
            {
                label = 'Dead, Offline or Resting',
                tag = '[status]',
                units = { player = true, party = true, raid = true },
            },
            { label = 'Offline', tag = '[offline]' },
            { label = 'Resting', tag = '[resting]', units = { player = true } },
            {
                label = 'Group Leader',
                tag = '[leaderlong]',
                units = { player = true, target = true, targettarget = true, focus = true, party = true, raid = true },
            },
            { label = 'Raid Group Number', tag = '[group]', units = { player = true, target = true, raid = true } },
        },
    },
}

-- Pages of a single text only offer what belongs there. Custom texts offer everything.
local KIND_GROUPS = {
    name = { name = true, details = true },
    health = { health = true },
    healthperc = { health = true },
    offline = { status = true },
}

local samples

-- Made up values: real ones can be secret.
local function getSamples()
    if samples then
        return samples
    end
    local health, maxHealth = 1200000, 1850000
    if EXUI.IsForever() then
        health, maxHealth = 2400, 3700
    end
    samples = {
        ['name'] = 'Exality',
        ['np:name'] = 'Exality',
        ['nsrt-name'] = 'Exa',
        ['classcolor'] = '|cff3fc7eb',
        ['raidcolor'] = '|cff3fc7eb',
        ['curhp'] = health,
        ['curhp:formatted'] = AbbreviateNumbers(health),
        ['maxhp'] = maxHealth,
        ['missinghp'] = maxHealth - health,
        ['perhp'] = '64',
        ['perhp:1'] = '64.9',
        ['perhp:2'] = '64.86',
        ['perhp:decimal'] = '64.86',
        ['curpp'] = 80,
        ['maxpp'] = 100,
        ['missingpp'] = 20,
        ['perpp'] = 80,
        ['curmana'] = 80,
        ['maxmana'] = 100,
        ['powercolor'] = '|cff4d85e6',
        ['level'] = EXUI.IsForever() and 60 or 90,
        ['smartlevel'] = EXUI.IsForever() and '60+' or '90+',
        ['plus'] = '+',
        ['difficulty'] = '|cffffff00',
        ['difficultycolor'] = '|cffffff00',
        ['threatcolor'] = '|cffff0000',
        ['threat'] = 'Aggro',
        ['classification'] = 'Elite',
        ['shortclassification'] = '+',
        ['rare'] = 'Rare',
        ['affix'] = 'Affix',
        ['class'] = LOCALIZED_CLASS_NAMES_MALE.MAGE,
        ['smartclass'] = LOCALIZED_CLASS_NAMES_MALE.MAGE,
        ['arenaspec'] = 'Arcane',
        ['status'] = 'Dead',
        ['status:short'] = 'Dead',
        ['dead'] = 'Dead',
        ['offline'] = 'Offline',
        ['resting'] = 'zzz',
        ['pvp'] = 'PvP',
        ['leader'] = 'L',
        ['leaderlong'] = 'Leader',
        ['group'] = 3,
    }
    return samples
end

local function getBracketSample(bracket)
    local content = bracket:sub(2, -2)
    local prefix, rest = content:match('^(.-)%$>(.*)$')
    local name, suffix = (rest or content):gsub('%(.-%)$', ''):match('^(.-)<%$(.*)$')
    name = name or (rest or content):gsub('%(.-%)$', '')
    return (prefix or '') .. (getSamples()[name] or '...') .. (suffix or '')
end

---What a tag string looks like in game, made from sample values.
textChoices.GetExample = function(self, tag)
    if not tag or tag == '' then
        return ''
    end
    local text = tag:gsub('%[..-%]', getBracketSample)
    return text .. '|r'
end

---The named choice of a tag string, nil when it is a custom one.
textChoices.Find = function(self, tag)
    tag = strtrim(tag or '')
    for _, group in ipairs(self.GROUPS) do
        for _, entry in ipairs(group.entries) do
            if entry.tag == tag then
                return entry, group
            end
        end
    end
end

textChoices.GetLabel = function(self, tag)
    local entry = self:Find(tag)
    return L[entry and entry.label or 'Custom Text']
end

---Groups to pick from. The current choice is always among them.
---@param kind? string 'name', 'health', 'healthperc' or 'offline', everything otherwise
---@param unit? string
---@param currentTag? string
textChoices.GetGroups = function(self, kind, unit, currentTag)
    local current = self:Find(currentTag)
    local wanted = KIND_GROUPS[kind]
    local groups = {}
    for _, group in ipairs(self.GROUPS) do
        local entries = {}
        for _, entry in ipairs(group.entries) do
            local offered = (not wanted or wanted[group.id])
                and (not entry.units or entry.units[unit])
                and (not entry.isAvailable or entry.isAvailable())
            if offered or entry == current then
                table.insert(entries, entry)
            end
        end
        if #entries > 0 then
            table.insert(groups, { label = group.label, entries = entries })
        end
    end
    return groups
end

local INSET = 3
-- Inside the frame first, then right above and below it.
local SPOTS = {
    { 'CENTER', 'CENTER', 0, 0 },
    { 'TOP', 'TOP', 0, -INSET },
    { 'BOTTOM', 'BOTTOM', 0, INSET },
    { 'TOPLEFT', 'TOPLEFT', INSET, -INSET },
    { 'TOPRIGHT', 'TOPRIGHT', -INSET, -INSET },
    { 'BOTTOMLEFT', 'BOTTOMLEFT', INSET, INSET },
    { 'BOTTOMRIGHT', 'BOTTOMRIGHT', -INSET, INSET },
    { 'LEFT', 'LEFT', INSET, 0 },
    { 'RIGHT', 'RIGHT', -INSET, 0 },
    { 'BOTTOMLEFT', 'TOPLEFT', 0, INSET },
    { 'BOTTOMRIGHT', 'TOPRIGHT', 0, INSET },
    { 'BOTTOM', 'TOP', 0, INSET },
    { 'TOPLEFT', 'BOTTOMLEFT', 0, -INSET },
    { 'TOPRIGHT', 'BOTTOMRIGHT', 0, -INSET },
    { 'TOP', 'BOTTOM', 0, -INSET },
}

local measure

local function getTextSize(tag, font, size, flag)
    if not measure then
        measure = UIParent:CreateFontString(nil, 'ARTWORK')
        measure:Hide()
    end
    measure:SetFont(LSM:Fetch('font', font), size, flag)
    measure:SetText(textChoices:GetExample(tag))
    return measure:GetStringWidth(), size * 1.2
end

local function fraction(point, low, high)
    return point:find(low) and 0 or point:find(high) and 1 or 0.5
end

local function getRect(point, relativePoint, x, y, width, height, frameWidth, frameHeight)
    local left = fraction(relativePoint, 'LEFT', 'RIGHT') * frameWidth + x - fraction(point, 'LEFT', 'RIGHT') * width
    local bottom = fraction(relativePoint, 'BOTTOM', 'TOP') * frameHeight + y
        - fraction(point, 'BOTTOM', 'TOP') * height
    return { left = left, right = left + width, bottom = bottom, top = bottom + height }
end

local function getOverlap(a, b)
    local width = math.min(a.right, b.right) - math.max(a.left, b.left)
    local height = math.min(a.top, b.top) - math.max(a.bottom, b.bottom)
    return width > 0 and height > 0 and width * height or 0
end

---Moves a new custom text to the first spot where it covers no other text, or the least of them.
---@param text table the custom text's settings
---@param get function reads a setting of the unit frame or nameplate
textChoices.PlaceOnFreeSpot = function(self, text, get)
    local frameWidth, frameHeight = get('sizeWidth'), get('sizeHeight')
    local taken = {}
    for _, prefix in ipairs({ 'name', 'health', 'healthperc' }) do
        if get(prefix .. 'Enable') then
            local width, height = getTextSize(get(prefix .. 'Tag'), get(prefix .. 'Font'), get(prefix .. 'FontSize'),
                get(prefix .. 'FontFlag'))
            if prefix == 'name' then
                width = frameWidth * (get('nameMaxWidth') or 100) / 100
            end
            table.insert(taken, getRect(get(prefix .. 'AnchorPoint'), get(prefix .. 'RelativeAnchorPoint'),
                get(prefix .. 'XOffset'), get(prefix .. 'YOffset'), width, height, frameWidth, frameHeight))
        end
    end
    for _, other in pairs(get('customTexts') or {}) do
        local width, height = getTextSize(other.tag, other.font, other.fontSize, other.fontFlag)
        table.insert(taken, getRect(other.anchorPoint, other.relativeAnchorPoint, other.XOffset, other.YOffset,
            width, height, frameWidth, frameHeight))
    end

    local width, height = getTextSize(text.tag, text.font, text.fontSize, text.fontFlag)
    local best, bestOverlap
    for _, spot in ipairs(SPOTS) do
        local rect = getRect(spot[1], spot[2], spot[3], spot[4], width, height, frameWidth, frameHeight)
        local overlap = 0
        for _, other in ipairs(taken) do
            overlap = overlap + getOverlap(rect, other)
        end
        if not best or overlap < bestOverlap then
            best, bestOverlap = spot, overlap
        end
    end
    text.anchorPoint, text.relativeAnchorPoint, text.XOffset, text.YOffset = unpack(best)
end
