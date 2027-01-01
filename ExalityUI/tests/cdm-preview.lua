local _, EXUI = ...

local data = EXUI:GetModule('cdm-data')
local cdm = EXUI:GetModule('cdm')
local designer = EXUI:GetModule('cdm-designer')
local controller = EXUI:GetModule('options-controller')
local fields = EXUI:GetModule('options-fields')
local main = EXUI:GetModule('options-main')

local function Open(itemID, tabID)
    main:Show()
    fields:OpenPage('Cooldown Manager', tabID, itemID)
    Mecha.AdvanceTime(0.5)
end

local function AddItems(groupID, count, line)
    for _ = 1, count do
        local _, node = data:Create('item', groupID)
        node.source.spellID = 853
        node.line = line
    end
end

-- A group with a line of items and two groups below it, the last one a group of groups
local function CreateNested()
    controller:SetSelectedModule('Minimap')
    wipe(data:GetNodes())
    local rootID, root = data:Create('group')
    root.layout.mode = 'custom'
    AddItems(rootID, 6, 1)
    local innerID, inner = data:Create('group', rootID)
    inner.line = 2
    inner.layout.mode = 'custom'
    for line = 1, 3 do
        local id, node = data:Create('group', innerID)
        node.line = line
        AddItems(id, 4)
    end
    cdm:Rebuild()
    return rootID
end

local function AssertPinned(groupID)
    local frame, tabs = designer.frame, fields.innerTabs
    assertTrue(frame:IsVisible())
    assertEquals(groupID, frame.groupID)
    assertTrue(frame:GetBottom() > tabs:GetTop())
    assertTrue(frame:GetTop() <= tabs:GetParent():GetTop())
    assertTrue(tabs.contentHost:GetHeight() > tabs:GetParent():GetHeight() * 0.4)
end

test('the preview stays above every tab of a group', function()
    local groupID = CreateNested()
    Open(groupID, 'general')
    for _, tab in ipairs(cdm:GetSectionTabs(groupID)) do
        fields.innerTabs:onTabClick(tab.ID)
        Mecha.AdvanceTime(0.2)
        AssertPinned(groupID)
    end
end)

test('the preview has no more room around the lines than a new line needs', function()
    local groupID = CreateNested()
    Open(groupID, 'layout')
    local frame = designer.frame
    local content = frame.Inner:GetHeight() * frame.Inner:GetScale()
    assertTrue(frame:GetHeight() - content <= 61)
    assertTrue(frame:GetHeight() <= fields.innerTabs:GetParent():GetHeight() * 0.4 + 1)

    data:GetNode(groupID).layout.mode = 'grid'
    cdm:Rebuild()
    content = frame.Inner:GetHeight() * frame.Inner:GetScale()
    assertTrue(frame:GetHeight() - content <= 21)
end)

test('the preview is gone for items, free groups and other pages', function()
    local groupID = CreateNested()
    Open(groupID, 'general')
    AssertPinned(groupID)

    Open(data:GetContents(groupID)[1].id)
    assertFalse(designer.frame:IsVisible())
    assertTrue(math.abs(fields.innerTabs:GetParent():GetTop() - fields.innerTabs:GetTop()) < 6)

    Open(groupID, 'layout')
    AssertPinned(groupID)
    data:GetNode(groupID).layout.mode = 'free'
    fields:RefreshOptions()
    assertFalse(designer.frame:IsVisible())

    data:GetNode(groupID).layout.mode = 'grid'
    fields:RefreshOptions()
    AssertPinned(groupID)
    controller:SetSelectedModule('Minimap')
    Mecha.AdvanceTime(0.5)
    assertFalse(designer.frame:IsVisible())
end)

test('the preview follows the size of the options window', function()
    local groupID = CreateNested()
    Open(groupID, 'general')
    local height, windowHeight = designer.frame:GetHeight(), main.window:GetHeight()
    main.window:SetHeight(windowHeight - 150)
    Mecha.AdvanceTime(0.2)
    AssertPinned(groupID)
    local smaller = designer.frame:GetHeight()
    assertTrue(smaller < height)

    controller:SetSelectedModule('Minimap')
    Mecha.AdvanceTime(0.2)
    main.window:SetHeight(windowHeight)
    Mecha.AdvanceTime(0.2)
    assertEquals(smaller, designer.frame:GetHeight())
end)

test('an item dropped below every line starts a new one', function()
    local groupID = CreateNested()
    Open(groupID, 'general')
    local frame = designer.frame
    local itemID = data:GetContents(groupID)[1].id
    local lastLine = data:LastLine(groupID)
    for _, tile in ipairs(frame.childTiles) do
        if tile.childID == itemID then
            local _, y = tile:GetCenter()
            local scale = tile:GetEffectiveScale()
            local target = frame.Inner:GetBottom() * scale - 14 * frame:GetEffectiveScale()
            Mecha.Drag(tile, 0, (target - y * scale) / UIParent:GetEffectiveScale())
            break
        end
    end
    Mecha.AdvanceTime(0.3)
    assertNil(frame.dragging)
    assertEquals(lastLine + 1, data:GetNode(itemID).line)
    assertEquals(groupID, data:GetParentID(data:GetNode(itemID)))
end)
