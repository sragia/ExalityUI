---@class ExalityUI
local EXUI = select(2, ...)

local L = EXUI.L

---@class EXUIOptionsController
local optionsController = EXUI:GetModule('options-controller')

---@class EXUIOptionsFields
local optionsFields = EXUI:GetModule('options-fields')

----------------

--- Finds settings in every options page. The index only lives while a search is open.
---@class EXUIOptionsSearch
local search = EXUI:GetModule('options-search')

local FRAME_BUDGET_MS = 6
local MAX_RESULTS = 40
local MIN_INSIDE_LENGTH = 3

local LABEL_SCORE = { word = 10, start = 8, inside = 4 }
local PATH_SCORE = { word = 4, start = 3, inside = 1 }
local SYNONYM_FACTOR = 0.7
local PHRASE_BONUS = 6
local EXACT_BONUS = 6
local PLACE_BONUS = 1
local MODULE_BONUS = 4
local CURRENT_PAGE_BONUS = 1
local OFF_PENALTY = 2
local ADVANCED_PENALTY = 1
local LENGTH_PENALTY = 0.02

local SKIPPED_TYPES = { ['module-tile'] = true, spacer = true, description = true, disclaimer = true, info = true, title = true }

local IGNORED_WORDS = {
    a = true, an = true, the = true, my = true, i = true, of = true, to = true, on = true, ['in'] = true,
    ['for'] = true, how = true, where = true, change = true, set = true, make = true, turn = true, ['and'] = true,
}

search.entries = nil
search.steps = nil

--- What players may type, and the words the options use for it. The typed words are translated, and matched in English too.
local function GetSynonyms()
    return {
        { L['hp, life'], 'hp, life', 'health' },
        { L['mana, energy, rage'], 'mana, energy, rage', 'power, resource' },
        { L['buff, debuff, dot'], 'buff, debuff, dot, aura', 'buff, debuff, aura' },
        { L['move, place, location'], 'move, place, location', 'position, edit mode' },
        { L['hide, show, invisible'], 'hide, show, invisible', 'hide, show, visibility, enable' },
        { L['size, big, bigger, small, smaller'], 'size, big, bigger, small, smaller', 'size, scale, width, height' },
        { L['skin, look, theme'], 'skin, look, theme', 'style, skins, texture' },
        { L['key, keybind, shortcut'], 'key, keybind, shortcut', 'keybind, hotkey' },
        { L['transparent, transparency'], 'transparent, transparency', 'opacity, alpha' },
        { L['dps, hps'], 'dps, hps', 'damage meters' },
        { L['letters, writing'], 'letters, writing', 'font, text' },
        { L['inventory, backpack'], 'inventory, backpack', 'bags' },
        { L['level, experience'], 'level, experience', 'experience bar' },
        { L['round, corner, corners'], 'round, corner, corners', 'shape, style' },
        { L['group, team'], 'group, team', 'party, raid' },
        { L['skull'], 'skull', 'marker' },
        { L['off, disable, remove'], 'off, disable, remove', 'enable, hide' },
        { L['backup, export, import'], 'backup, export, import', 'profiles' },
    }
end

-- Names that settings had before, or have in other addons.
local FORMER_LABELS = {
    ['Same as All Bars'] = 'Use Global Settings',
    ['Vehicle Bar'] = 'Override Bar',
    ['Game Menu Buttons'] = 'Micro Menu',
    ['Key Binding Text'] = 'Hotkey Text, Keybind Text',
    ['Item & Charge Count'] = 'Stack Text',
    ['Macro Name'] = 'Macro Text',
    ['Glow When a Spell Lights Up'] = 'Action Proc Glow',
    ['Who & Where'] = 'Load',
    ['Limit Who & Where'] = 'Enable Load Conditions',
    ['What to Show'] = 'Filter Tokens',
    ['Only These Spells'] = 'Include SpellIDs',
    ['Never These Spells'] = 'Exclude SpellIDs',
    ['Refresh Reminder'] = 'Pandemic',
    ['Glow When Worth Refreshing'] = 'Show Pandemic Glow',
    ['Size of This Window'] = 'Options Window Scale',
    ['Darken the Bottom of the Screen'] = 'Add Bottom Vignette',
    ['Show Addon Menu Button'] = 'Show Addon Compartment',
    ['Map Icon Size'] = 'POI Scale',
    ['Compare with Best Times'] = 'Splits',
    ['Low Health Highlight'] = 'Execute Range',
    ['Clickable Area'] = 'Hit Box',
    ['Shields'] = 'Absorbs',
    ['Raid Marker'] = 'Raid Target',
    ['Hide in Boss Fights'] = 'Hide On Encounter',
    ['Fight Timer'] = 'Encounter Timer',
    ['Color by Amount'] = 'Resource Color Curve',
    ['Faded Opacity'] = 'Faded Alpha, Dim Alpha',
    ['Fade Other Enemies'] = 'Dim Others',
    ['Background'] = 'Backdrop',
    ['Background Color'] = 'Backdrop Color',
    ['Custom Background Color'] = 'Custom Backdrop Color',
    ['Use Custom Background Color'] = 'Use Custom Backdrop Color',
    ['Use Class Color for Background'] = 'Use Class Colored Backdrop',
    ['Dispel Indicator'] = 'Dispel Overlay, Removable Debuffs',
    ['Place on the Map Edge'] = 'Orbit Angle',
    ['Taking Aggro'] = 'Overaggroing',
    ['Below Health %'] = 'Threshold %',
    ['Alignment'] = 'Justify',
    ['Color by Health Left'] = 'Use Smooth Health Color',
}

-- Split names and other spellings, before the text is cut into words.
local SPELLINGS = {
    { 'name plate', 'nameplate' },
    { 'mini map', 'minimap' },
    { 'cool down', 'cooldown' },
    { 'castbar', 'cast bar' },
    { 'hotbar', 'action bar' },
    { 'hot bar', 'action bar' },
    { 'actionbar', 'action bar' },
    { 'healthbar', 'health bar' },
    { 'key bind', 'keybind' },
    { 'colour', 'color' },
}

local ACCENTS = {
    a = 'ÀÁÂÃÄÅàáâãäåĀāĂăĄą',
    c = 'ÇçĆćČč',
    d = 'ĎďĐđ',
    e = 'ÈÉÊËèéêëĒēĖėĘęĚě',
    g = 'ĞğĢģ',
    i = 'ÌÍÎÏìíîïĪīĮįİı',
    k = 'Ķķ',
    l = 'ĹĺĻļĽľŁł',
    n = 'ÑñŃńŅņŇň',
    o = 'ÒÓÔÕÖØòóôõöøŌōŐő',
    r = 'ŔŕŘř',
    s = 'ŚśŞşŠš',
    ss = 'ß',
    t = 'ŢţŤť',
    u = 'ÙÚÛÜùúûüŪūŮůŰűŲų',
    y = 'ÝýÿŸ',
    z = 'ŹźŻżŽž',
}

local TWO_BYTES = '[\195-\210][\128-\191]'

local foldedCharacters

-- string.lower only knows ASCII: accents are dropped, and Cyrillic is made lower case.
local function GetFoldedCharacters()
    if foldedCharacters then
        return foldedCharacters
    end
    local folded = { ['Ґ'] = 'ґ' }
    for base, characters in pairs(ACCENTS) do
        for character in characters:gmatch(TWO_BYTES) do
            folded[character] = base
        end
    end
    for offset = 0, 15 do
        folded[string.char(208, 128 + offset)] = string.char(209, 144 + offset)
        folded[string.char(208, 144 + offset)] = string.char(208, 176 + offset)
        folded[string.char(208, 160 + offset)] = string.char(209, 128 + offset)
    end
    foldedCharacters = folded
    return folded
end

local function StripMarkup(text)
    return (text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', ''))
end

--- Lower case words separated by single spaces, with a space at both ends.
local function Fold(text)
    text = StripMarkup(text):lower():gsub(TWO_BYTES, GetFoldedCharacters())
    return ' ' .. strtrim((text:gsub('[%s%p]+', ' '))) .. ' '
end

local function IsText(text)
    return type(text) == 'string' and text ~= ''
end

----------------
-- Index

local function EnglishText(text)
    return search.reverseLocale[text] or text
end

local function SearchText(...)
    local texts = {}
    for i = 1, select('#', ...) do
        local text = select(i, ...)
        if IsText(text) then
            local shown, english = Fold(L[text]), Fold(EnglishText(text))
            table.insert(texts, shown)
            if english ~= shown then
                table.insert(texts, english)
            end
        end
    end
    return table.concat(texts)
end

local function AddEntry(entry)
    entry.index = #search.entries + 1
    local isModule = entry.kind == 'place' and #entry.path == 0
    entry.labelText = SearchText(entry.label, isModule and entry.module or FORMER_LABELS[entry.label])
    -- The former name of the module is found too.
    entry.pathText = SearchText(entry.module, unpack(entry.path))
    entry.key = entry.key or string.format('%s|%s|%s', entry.kind, entry.module or '', EnglishText(entry.label))
    table.insert(search.entries, entry)
end

local function AddPlace(page, path, label, isOff)
    AddEntry({
        kind = 'place',
        module = page.module,
        tabID = page.tabID,
        itemID = page.itemID,
        path = path,
        label = label,
        isOff = isOff,
        switch = isOff and 'module' or nil,
    })
end

local function Extend(path, label)
    local extended = { unpack(path) }
    if IsText(label) and extended[#extended] ~= label then
        table.insert(extended, label)
    end
    return extended
end

local function IsShown(node)
    return not node.depends or node.depends() and true or false
end

local function FieldTarget(node, heading)
    return { type = node.type, name = node.name, label = node.label, heading = heading }
end

-- Settings that a turned off toggle hides are kept, and lead to that toggle. Others that can't show now are left out.
local function ReadNodes(nodes, state, add)
    local switch = state.switch
    for _, node in ipairs(nodes) do
        local isAdvanced = state.isAdvanced or optionsFields:IsAdvancedField(node) and true or false
        local shown = IsShown(node)
        if not shown and not optionsFields:IsAdvancedMode() then
            local override = optionsFields.modeOverride
            optionsFields.modeOverride = 'advanced'
            shown = IsShown(node)
            optionsFields.modeOverride = override
            isAdvanced = isAdvanced or shown
        end
        shown = shown and not state.isHidden

        if node.children then
            local child = {
                heading = state.heading,
                path = state.path,
                isAdvanced = isAdvanced,
                isHidden = not shown,
                switch = switch,
                page = state.page,
            }
            local isGroup = node.type == 'optionGroup' and IsText(node.label)
            if isGroup then
                child.heading = node.label
                child.path = Extend(state.path, node.label)
            end
            local first
            local allAdvanced = true
            local childSwitch = ReadNodes(node.children, child, function(entry)
                if not first or first.switch and not entry.switch then
                    first = entry
                end
                allAdvanced = allAdvanced and entry.isAdvanced
                add(entry)
            end)
            if isGroup and first and #child.path > #state.path then
                add({
                    kind = 'place',
                    path = state.path,
                    label = node.label,
                    target = FieldTarget(node, state.heading),
                    isAdvanced = allAdvanced,
                    switch = first.switch,
                })
            elseif not isGroup then
                switch = childSwitch
            end
        elseif not SKIPPED_TYPES[node.type] and IsText(node.label) then
            if shown and node.type == 'toggle' then
                local isOff = node.currentValue and not node.currentValue()
                if isOff then
                    switch = FieldTarget(node, state.heading)
                end
                if state.page.firstToggle == nil then
                    state.page.firstToggle = isOff and switch or false
                end
            end
            local hiddenBy = not shown and (state.page.isModuleOff and 'module' or switch or state.page.firstToggle) or nil
            if shown or hiddenBy then
                add({
                    kind = 'field',
                    path = state.path,
                    label = node.label,
                    target = FieldTarget(node, state.heading),
                    isAdvanced = isAdvanced,
                    isModuleToggle = node.isModuleToggle,
                    switch = hiddenBy,
                })
            end
        end
    end
    return switch
end

local function ReadPage(page)
    local module = page.source
    local isOff = optionsController:IsModuleOff(module)
    local seen = {}

    local function Read(modeOverride)
        optionsFields.modeOverride = modeOverride
        optionsFields.modeRead = false
        local nodes = optionsFields:NormalizeOptions(module:GetOptions(page.tabID, page.itemID) or {})
        local dependsOnMode = optionsFields.modeRead
        ReadNodes(nodes, { path = page.path, page = { isModuleOff = isOff } }, function(entry)
            local heading = entry.target.heading or ''
            local id = string.format('%s|%s|%s|%s', entry.kind, heading, entry.label, entry.target.name or '')
            if modeOverride and seen[id] then
                return
            end
            seen[id] = true
            entry.module = page.module
            entry.tabID = page.tabID
            entry.itemID = page.itemID
            entry.isAdvanced = entry.isAdvanced or modeOverride ~= nil
            if isOff and not entry.isModuleToggle then
                entry.switch = 'module'
            end
            AddEntry(entry)
        end)
        return dependsOnMode
    end

    -- Pages can offer other settings in advanced mode.
    if Read() and not optionsFields:IsAdvancedMode() then
        Read('advanced')
    end
end

local function QueuePage(module, name, tabID, itemID, path)
    table.insert(search.steps, {
        run = ReadPage,
        source = module,
        module = name,
        tabID = tabID,
        itemID = itemID,
        path = path,
    })
end

local function ReadItems(module, name, tab, path, isOff)
    for _, item in ipairs(module:GetSplitViewItems()) do
        if item.ID and item.type ~= 'category' and (item.type ~= 'group' or item.selectable) then
            local itemPath = Extend(path, item.label)
            AddPlace({ module = name, tabID = tab and tab.ID, itemID = item.ID }, path, item.label, isOff)
            if optionsFields:HasInnerTabs(module, item.ID) then
                for _, section in ipairs(module:GetSectionTabs(item.ID)) do
                    AddPlace({ module = name, tabID = section.ID, itemID = item.ID }, itemPath, section.label, isOff)
                    QueuePage(module, name, section.ID, item.ID, Extend(itemPath, section.label))
                end
            else
                QueuePage(module, name, tab and tab.ID, item.ID, itemPath)
            end
        end
    end
end

local function ReadModule(step)
    local module, name = step.source, step.module
    local isOff = optionsController:IsModuleOff(module)
    local plainName = EXUI:GetModule('options-catalog'):GetPlainName(name)
    local path = { plainName }
    AddPlace({ module = name }, {}, plainName, isOff)
    for _, tab in ipairs(module.useTabs and module:GetTabs() or { false }) do
        local tabPath = path
        local tabID = tab and tab.ID or nil
        if tab then
            AddPlace({ module = name, tabID = tabID }, path, tab.label, isOff)
            tabPath = Extend(path, tab.label)
        end
        -- Lists can depend on the open tab.
        optionsFields.currTabID = tabID
        if optionsFields:ShowsSplitView(module, tabID) then
            ReadItems(module, name, tab, tabPath, isOff)
        else
            QueuePage(module, name, tabID, nil, tabPath)
        end
    end
end

-- Things that are not settings, but what many players look for.
local function AddActions()
    AddEntry({
        kind = 'action',
        label = 'Edit Mode',
        path = {},
        hint = L['Move and resize everything on your screen.'],
        run = function()
            EXUI:GetModule('options-main'):ToggleEditMode()
        end,
    })
    AddEntry({
        kind = 'action',
        label = 'Profiles',
        path = {},
        hint = L['Save, copy and share your settings.'],
        run = function()
            EXUI:GetModule('profiles'):Show()
        end,
    })
    AddEntry({
        kind = 'action',
        label = 'Setup',
        path = {},
        hint = L['Build your UI step by step.'],
        run = function()
            EXUI:GetModule('onboarding'):Show()
        end,
    })
end

search.Start = function(self)
    if self.entries then
        return
    end
    self.entries = {}
    self.steps = {}
    self.nextStep = 1
    self.reverseLocale = EXUI:GetReverseLocale()
    AddActions()
    for name, entry in EXUI.utils.spairs(optionsController:GetAllModules(), function(modules, a, b)
        local orderA, orderB = modules[a].module:GetOrder(), modules[b].module:GetOrder()
        return orderA < orderB or orderA == orderB and a < b
    end) do
        table.insert(self.steps, { run = ReadModule, source = entry.module, module = name })
    end
end

search.Stop = function(self)
    self.entries = nil
    self.steps = nil
    self.reverseLocale = nil
end

search.IsReady = function(self)
    return self.entries ~= nil and self.steps == nil
end

-- Where modules remember the page they were last asked for.
local PAGE_KEYS = { 'currTabID', 'currItemID', 'currTabId', 'currItemId', 'currItem', 'currGroupID', 'modeOverride' }

local function SavePage(source)
    local saved = {}
    for _, owner in ipairs({ optionsFields, source, EXUI:GetModule('np-options') }) do
        local values = {}
        for _, key in ipairs(PAGE_KEYS) do
            values[key] = owner[key]
        end
        saved[owner] = values
    end
    return saved
end

local function RestorePage(saved)
    for owner, values in pairs(saved) do
        for _, key in ipairs(PAGE_KEYS) do
            owner[key] = values[key]
        end
    end
end

-- Whether a page that was built since found the selected group. Tabs and items also change because some modules
-- remember the last page they built.
search.IsSamePage = function(saved)
    for owner, values in pairs(saved) do
        if values.currGroupID and owner.currGroupID ~= values.currGroupID then
            return false
        end
    end
    return true
end

-- For other code that builds pages without showing them
search.SavePage = SavePage
search.RestorePage = RestorePage

local function RunStep(step)
    optionsFields.currTabID = step.tabID
    optionsFields.currItemID = step.itemID
    step.run(step)
end

--- Reads pages for a few milliseconds. Call it every frame until it returns true.
search.Continue = function(self)
    if not self.steps then
        return true
    end
    local stopAt = debugprofilestop() + FRAME_BUDGET_MS
    local ok, err = true, nil
    while ok and self.steps[self.nextStep] and debugprofilestop() < stopAt do
        local step = self.steps[self.nextStep]
        self.nextStep = self.nextStep + 1
        local saved = SavePage(step.source)
        ok, err = pcall(RunStep, step)
        RestorePage(saved)
    end
    if not self.steps[self.nextStep] then
        self.steps = nil
    end
    if not ok then
        error(err, 0)
    end
    return self.steps == nil
end

----------------
-- Matching

local function Singular(word)
    if #word > 3 and word:sub(-1) == 's' and word:sub(-2) ~= 'ss' then
        return word:sub(1, -2)
    end
end

local function SplitList(list)
    local words = {}
    for word in list:gmatch('[^,]+') do
        table.insert(words, strtrim(Fold(word)))
    end
    return words
end

local function MeansWord(typed, word)
    return typed == word or Singular(typed) == word or #typed >= 4 and word:sub(1, #typed) == typed
end

local function MatchesAny(typed, words)
    for _, word in ipairs(words) do
        if MeansWord(typed, word) then
            return true
        end
    end
    return false
end

local function GetTerms(query)
    local text = Fold(query)
    for _, spelling in ipairs(SPELLINGS) do
        text = text:gsub(' ' .. spelling[1], ' ' .. spelling[2])
    end
    local words, all = {}, {}
    for word in text:gmatch('%S+') do
        table.insert(all, word)
        if not IGNORED_WORDS[word] then
            table.insert(words, word)
        end
    end
    words = #words > 0 and words or all

    local synonyms = GetSynonyms()
    local terms = {}
    for _, word in ipairs(words) do
        local term = { { text = word, factor = 1 } }
        if Singular(word) then
            table.insert(term, { text = Singular(word), factor = 0.95 })
        end
        for _, synonym in ipairs(synonyms) do
            if MatchesAny(word, SplitList(synonym[1])) or MatchesAny(word, SplitList(synonym[2])) then
                for _, meaning in ipairs(SplitList(synonym[3])) do
                    table.insert(term, { text = meaning, factor = SYNONYM_FACTOR })
                end
            end
        end
        table.insert(terms, term)
    end
    return terms, ' ' .. table.concat(words, ' ') .. ' '
end

local function ScoreText(term, text, scores)
    local best = 0
    for _, word in ipairs(term) do
        local score = 0
        if text:find(' ' .. word.text .. ' ', 1, true) then
            score = scores.word
        elseif text:find(' ' .. word.text, 1, true) then
            score = scores.start
        elseif #word.text >= MIN_INSIDE_LENGTH and text:find(word.text, 1, true) then
            score = scores.inside
        end
        best = math.max(best, score * word.factor)
    end
    return best
end

local function ScoreEntry(entry, terms, phrase, caches)
    local score, matched, inLabel = 0, 0, false
    for i, term in ipairs(terms) do
        local cache = caches[i]
        local label, path = cache.label[entry.labelText], cache.path[entry.pathText]
        if not label then
            label = ScoreText(term, entry.labelText, LABEL_SCORE)
            cache.label[entry.labelText] = label
        end
        if not path then
            path = ScoreText(term, entry.pathText, PATH_SCORE)
            cache.path[entry.pathText] = path
        end
        if label > 0 or path > 0 then
            matched = matched + 1
            inLabel = inLabel or label > 0
            score = score + math.max(label, path)
        end
    end
    if matched == 0 then
        return 0, 0, false
    end
    if entry.labelText:find(phrase, 1, true) then
        score = score + PHRASE_BONUS
        if Fold(entry.label) == phrase or Fold(L[entry.label]) == phrase then
            score = score + EXACT_BONUS
        end
    end
    score = score - #entry.labelText * LENGTH_PENALTY
    if entry.kind ~= 'field' then
        score = score + (#entry.path == 0 and MODULE_BONUS or PLACE_BONUS)
    end
    if entry.switch and #entry.path > 0 then
        score = score - OFF_PENALTY
    end
    if search:NeedsAdvanced(entry) then
        score = score - ADVANCED_PENALTY
    end
    if entry.module == optionsController:GetSelectedModuleName() and entry.tabID == optionsFields.currTabID then
        score = score + CURRENT_PAGE_BONUS
    end
    return score, matched, inLabel
end

local function SortMatches(a, b)
    if a.score ~= b.score then
        return a.score > b.score
    end
    return a.entry.index < b.entry.index
end

--- Results sorted by how well they match. The same setting in several places of a module is one result:
--- { entry, others = { entry, ... } }
search.Find = function(self, query)
    local terms, phrase = GetTerms(query)
    if #terms == 0 or not self.entries then
        return {}
    end
    local caches = {}
    for i in ipairs(terms) do
        caches[i] = { label = {}, path = {} }
    end

    local matches, mostWords, anyInLabel = {}, 0, false
    for _, entry in ipairs(self.entries) do
        local score, matched, inLabel = ScoreEntry(entry, terms, phrase, caches)
        -- Actions fit whatever else was typed, like Edit Mode for "move party frames".
        local isAction = entry.kind == 'action' and inLabel
        if isAction or matched > 0 and matched >= mostWords then
            if not isAction and matched > mostWords then
                mostWords, anyInLabel = matched, false
            end
            anyInLabel = anyInLabel or inLabel and not isAction
            table.insert(matches, {
                entry = entry,
                score = score,
                matched = matched,
                inLabel = inLabel,
                isAction = isAction,
            })
        end
    end

    local best = {}
    for _, match in ipairs(matches) do
        if match.isAction or match.matched == mostWords and (match.inLabel or not anyInLabel) then
            table.insert(best, match)
        end
    end
    table.sort(best, SortMatches)

    local results, byKey = {}, {}
    for _, match in ipairs(best) do
        local entry = match.entry
        local result = byKey[entry.key]
        if result then
            table.insert(result.others, entry)
        elseif #results < MAX_RESULTS then
            result = { entry = entry, others = {} }
            byKey[entry.key] = result
            table.insert(results, result)
        end
    end
    return results
end

----------------
-- Opening

search.NeedsAdvanced = function(self, entry)
    return entry.isAdvanced and not optionsFields:IsAdvancedMode()
end

--- Opens the page of a result. Returns the field to look at, if there is one.
search.Open = function(self, entry)
    if entry.run then
        entry.run()
        return
    end
    if self:NeedsAdvanced(entry) then
        EXUI:GetModule('data'):SetOptionsMode('advanced')
        EXUI:GetModule('options-main'):SyncModeToggle()
    end
    optionsFields:OpenPage(entry.module, entry.tabID, entry.itemID)
    if entry.switch == 'module' then
        return optionsFields:FindModuleSwitch()
    end
    local target = entry.switch or entry.target
    return target and optionsFields:FindField(target)
end
