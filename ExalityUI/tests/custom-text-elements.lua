local _, EXUI = ...

local function CountRegions(container)
    return select('#', container:GetRegions())
end

local function OnlyText(texts)
    local id, container = next(texts)
    assertNil(next(texts, id))
    return container
end

local function CheckReuse(element, frame, texts, create, delete)
    for id in pairs(CopyTable(texts())) do
        delete(id)
    end
    element:Update(frame)

    local id = create()
    element:Update(frame)
    local container = OnlyText(frame.CustomTexts)
    container.Text:SetText('Leftover')

    delete(id)
    element:Update(frame)
    assertNil(next(frame.CustomTexts))
    assertEquals('', container.Text:GetText() or '')

    create()
    element:Update(frame)
    local reused = OnlyText(frame.CustomTexts)
    assertEquals(container, reused)
    assertEquals(1, CountRegions(reused))
    assertEquals(reused.Text, (reused:GetRegions()))
    assertNotEquals('Leftover', reused.Text:GetText())
end

test('a unit frame custom text leaves nothing behind when deleted', function()
    local texts = EXUI:GetModule('uf-custom-texts')
    CheckReuse(EXUI:GetModule('uf-element-custom-texts'), EXUI:GetModule('uf-core').frames.player,
        function() return texts:List('player') end,
        function() return texts:Create('player') end,
        function(id) texts:Delete('player', id) end)
end)

test('a nameplate custom text leaves nothing behind when deleted', function()
    local texts = EXUI:GetModule('np-custom-texts')
    local element = EXUI:GetModule('np-element-custom-texts')
    element:Init()
    local frame = CreateFrame('Frame', nil, UIParent)
    frame.ElementFrame = CreateFrame('Frame', nil, frame)
    frame.Tag, frame.Untag = nop, nop
    frame.CustomTexts = element:Create(frame)
    frame.db = EXUI:GetModule('np-core'):GetDB()
    CheckReuse(element, frame,
        function() return texts:List() end,
        function() return texts:Create() end,
        function(id) texts:Delete(id) end)
end)
