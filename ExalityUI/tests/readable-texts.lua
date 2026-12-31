local _, EXUI = ...

local textChoices = EXUI:GetModule('text-choices')
local picker = EXUI:GetModule('text-choice-picker')
local fields = EXUI:GetModule('options-fields')
local controller = EXUI:GetModule('options-controller')
local main = EXUI:GetModule('options-main')
local data = EXUI:GetModule('data')
local ufCore = EXUI:GetModule('uf-core')
local npCore = EXUI:GetModule('np-core')
local ufTexts = EXUI:GetModule('uf-custom-texts')
local npTexts = EXUI:GetModule('np-custom-texts')

local UNITS = { 'player', 'target', 'targettarget', 'focus', 'pet', 'boss', 'arena', 'party', 'raid' }

-- Mecha.Click fails in the simulated Forever client.
local function Click(button)
    if EXUI.IsForever() then
        button:GetScript('OnClick')(button, 'LeftButton')
    else
        Mecha.Click(button)
    end
end

local function Open(module, tab, item)
    main:Show()
    controller:SetSelectedModule(module)
    Mecha.AdvanceTime(0.3)
    if controller:IsModuleOff(controller:GetSelectedModule().module) then
        controller:GetSelectedModule().module:GetModuleToggle().onChange(true)
        Mecha.AdvanceTime(0.5)
    end
    fields.tabs:onTabClick(tab)
    Mecha.AdvanceTime(0.3)
    fields:SetItemID(item)
    Mecha.AdvanceTime(0.5)
end

local function FindField(type)
    for _, field in ipairs(fields.fields) do
        if field:IsVisible() and field.optionData and field.optionData.type == type then
            return field
        end
    end
end

local function FindButton(label)
    for _, field in ipairs(fields.fields) do
        if field:IsVisible() and field.optionData and field.optionData.name == label then
            return field
        end
    end
end

local function Pick(tag)
    for row in picker.menu.rows:EnumerateActive() do
        if row.tag == tag then
            Click(row)
            Mecha.AdvanceTime(0.5)
            return
        end
    end
    error('not offered: ' .. tag)
end

local function Count(list)
    local count = 0
    for _ in pairs(list) do
        count = count + 1
    end
    return count
end

local function AssertNamed(tag, where)
    if not textChoices:Find(tag) then
        error(where .. ' has no named choice: ' .. tostring(tag))
    end
end

test('every default text has a named choice', function()
    local checked = 0
    local function Check(get, unit, texts)
        for _, prefix in ipairs({ 'name', 'health', 'healthperc', 'offline' }) do
            local tag = get(prefix .. 'Tag')
            if tag then
                AssertNamed(tag, unit .. ' ' .. prefix)
                checked = checked + 1
            end
        end
        for _, text in pairs(texts) do
            AssertNamed(text.tag, unit .. ' custom text')
            checked = checked + 1
        end
    end
    for _, unit in ipairs(UNITS) do
        Check(function(key) return ufCore:GetValueForUnit(unit, key) end, unit, ufTexts:List(unit))
    end
    Check(function(key) return npCore:GetValue(key) end, 'nameplate', npTexts:List())
    assertTrue(checked > 30)
end)

test('every choice is a valid, unique tag with an example', function()
    local seen = {}
    for _, group in ipairs(textChoices.GROUPS) do
        for _, entry in ipairs(group.entries) do
            assertNil(seen[entry.tag])
            seen[entry.tag] = true
            assertTrue(EXUI:GetModule('oUF-Tags'):IsValidTagString(entry.tag))
            local example = textChoices:GetExample(entry.tag)
            assertNil(example:find('[', 1, true))
            assertNil(example:find('...', 1, true))
        end
    end
end)

test('examples follow the tag syntax', function()
    assertEquals('64%|r', textChoices:GetExample('[perhp]%'))
    assertEquals('(64%) Dead|r', textChoices:GetExample('[($>perhp<$%)] [status]'))
    assertEquals('...|r', textChoices:GetExample('[some:addon]'))
    assertEquals('', textChoices:GetExample(''))
end)

test('single text pages only offer what fits, custom texts offer everything', function()
    assertEquals(1, #textChoices:GetGroups('health', 'player', '[perhp]%'))
    assertEquals(#textChoices.GROUPS, #textChoices:GetGroups(nil, 'player'))
    -- The current choice stays in the list, even from another group.
    assertEquals(2, #textChoices:GetGroups('health', 'player', '[status]'))
end)

test('simple mode picks a text by name and hides the tag', function()
    data:SetOptionsMode('simple')
    Open('Unit Frames', 'target', 'health')
    if not ufCore:GetValueForUnit('target', 'healthEnable') then
        ufCore:UpdateValueForUnit('target', 'healthEnable', true)
        fields:RefreshOptions()
    end
    assertNil(FindField('tag-input'))
    local field = FindField('text-choice')
    assertEquals('Health', field.value:GetText())
    Click(field)
    Pick('[curhp:formatted] ([perhp]%)')
    assertEquals('[curhp:formatted] ([perhp]%)', ufCore:GetValueForUnit('target', 'healthTag'))
    assertEquals('Health and Health %', field.value:GetText())
    assertFalse(picker.menu:IsShown())
end)

test('a custom tag shows as Custom and is kept', function()
    data:SetOptionsMode('simple')
    ufCore:UpdateValueForUnit('target', 'nameEnable', true)
    ufCore:UpdateValueForUnit('target', 'nameTag', '[name] <[level]>')
    Open('Unit Frames', 'target', 'name')
    local field = FindField('text-choice')
    assertEquals('Custom Text', field.value:GetText())
    Click(field)
    local custom
    for row in picker.menu.rows:EnumerateActive() do
        custom = custom or not row.tag and row
    end
    Click(custom)
    assertEquals('[name] <[level]>', ufCore:GetValueForUnit('target', 'nameTag'))
    assertFalse(picker.menu:IsShown())
end)

test('advanced mode keeps the tag box and the pick fills it', function()
    data:SetOptionsMode('advanced')
    Open('Nameplates', 'texts', 'name')
    local field = FindField('text-choice')
    Click(field)
    Pick('[level] [name]')
    assertEquals('[level] [name]', npCore:GetValue('nameTag'))
    assertEquals('[level] [name]', FindField('tag-input').editBox:GetText())
    assertNotNil(FindButton('nameTagInfo'))
    FindField('tag-input').optionData.onChange('[name]!')
    assertEquals('Custom Text', FindField('text-choice').value:GetText())
    data:SetOptionsMode('simple')
end)

test('adding a custom text asks what to show and finds a free spot', function()
    data:SetOptionsMode('simple')
    for _, case in ipairs({
        { 'Unit Frames', 'party', 'customtexts', function() return ufTexts:List('party') end },
        { 'Nameplates', 'texts', 'custom', function() return npTexts:List() end },
    }) do
        Open(case[1], case[2], case[3])
        local before = CopyTable(case[4]())
        for _ = 1, 2 do
            Click(FindButton('addCustomText'))
            Pick('[level]')
        end
        local spots = {}
        for id, text in pairs(case[4]()) do
            if not before[id] then
                assertEquals('[level]', text.tag)
                spots[text.anchorPoint .. text.relativeAnchorPoint] = true
            end
        end
        assertEquals(2, Count(spots))
        assertNotNil(FindField('custom-texts-list-item'))
    end
end)

test('a new text avoids the texts of the frame', function()
    local values = {
        sizeWidth = 200, sizeHeight = 16,
        nameEnable = true, nameTag = '[name]', nameFont = 'DMSans', nameFontSize = 12, nameFontFlag = 'OUTLINE',
        nameAnchorPoint = 'LEFT', nameRelativeAnchorPoint = 'LEFT', nameXOffset = 0, nameYOffset = 0,
        nameMaxWidth = 100,
    }
    local text = { tag = '[level]', font = 'DMSans', fontSize = 12, fontFlag = 'OUTLINE' }
    local function Get(key) return values[key] end
    textChoices:PlaceOnFreeSpot(text, Get)
    assertEquals('TOPLEFT', text.relativeAnchorPoint)
    assertEquals('BOTTOMLEFT', text.anchorPoint)
    values.nameEnable = false
    textChoices:PlaceOnFreeSpot(text, Get)
    assertEquals('CENTER', text.anchorPoint)
end)

test('custom texts are edited and deleted from the list', function()
    data:SetOptionsMode('simple')
    Open('Nameplates', 'texts', 'custom')
    local id = npTexts:Create('[level]')
    fields:RefreshOptions()
    local item
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.textID == id then
            item = field
        end
    end
    Click(item.EditButton)
    Mecha.AdvanceTime(0.5)
    local editor = EXUI:GetModule('np-custom-texts-editor')
    assertTrue(editor.window:IsShown())
    local tag = item.optionData.getTag()
    for _, field in ipairs(editor.fields) do
        if field.optionData.type == 'text-choice' then
            Click(field)
        end
    end
    Pick('[classification]')
    assertEquals('Elite, Rare or Boss', item.tagText:GetText())
    item.optionData.onDelete()
    Mecha.AdvanceTime(1)
    assertFalse(editor.window:IsShown())
    assertNotEquals(tag, item.optionData.getTag())
end)

test('the player status text leaves resting out', function()
    local tags = EXUI:GetModule('oUF-Tags')
    local entry = textChoices:Find('[status:short]')
    assertEquals('Dead, Ghost or Offline', entry.label)
    assertTrue(tags:IsValidTagString('[status:short]'))
    local original = IsResting
    IsResting = function() return true end
    assertEquals('zzz', EXUI.oUF.Tags.Methods['status']('player'))
    assertNil(EXUI.oUF.Tags.Methods['status:short']('player'))
    IsResting = original
    assertNotNil(textChoices:Find('[status]'))
end)

test('an unfinished or unknown tag is marked and not saved', function()
    data:SetOptionsMode('advanced')
    npCore:SetValue('nameTag', '[name]')
    Open('Nameplates', 'texts', 'name')
    local box = FindField('tag-input')
    assertFalse(box.tagError:IsShown())
    box.editBox:SetFocus()
    box.editBox:SetCursorPosition(6)
    for _, step in ipairs({
        { ' [', '[name] ' }, { 'level', '[name] ' }, { ']', '[name] [level]' }, { '[nope]', '[name] [level]' },
    }) do
        Mecha.Type(step[1])
        assertEquals(step[2], npCore:GetValue('nameTag'))
        assertEquals(box.editBox:GetText() ~= step[2], box.tagError:IsShown())
    end
    box.editBox:ClearFocus()

    local spare = picker:CreateTagInput()
    spare:SetEditorValue('[nope')
    Mecha.AdvanceTime(0.1)
    assertTrue(spare.tagError:IsShown())
    spare:Destroy()
    assertFalse(spare.tagError:IsShown())
    data:SetOptionsMode('simple')
end)

test('the list row follows its text after the list was rebuilt', function()
    data:SetOptionsMode('simple')
    local id = ufTexts:Create('pet', '[level]')
    Open('Unit Frames', 'pet', 'customtexts')
    local editor = EXUI:GetModule('custom-texts-editor')
    editor:Show('pet', id)
    Mecha.AdvanceTime(0.5)
    ufTexts:Create('pet', '[curpp]')
    ufTexts:Create('pet', '[perpp]%')
    fields:Refresh()
    Mecha.AdvanceTime(0.5)
    for _, field in ipairs(editor.fields) do
        if field.optionData.type == 'text-choice' then
            Click(field)
        end
    end
    Pick('[classification]')
    local labels = {}
    for _, field in ipairs(fields.fields) do
        if field.optionData and field.optionData.textID then
            labels[field.optionData.textID] = field.tagText:GetText()
        end
    end
    for textID, text in pairs(ufTexts:List('pet')) do
        assertEquals(textChoices:GetLabel(text.tag), labels[textID])
    end
    assertEquals('Elite, Rare or Boss', labels[id])
end)
