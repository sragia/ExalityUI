local _, EXUI = ...

local data = EXUI:GetModule('cdm-data')
local cdm = EXUI:GetModule('cdm')
local controller = EXUI:GetModule('options-controller')
local pixelPerfect = EXUI:GetModule('pixel-perfect')

-- Like after a reload, where no frame has a size from before
local function Setup(width, x, y, count)
    Mecha.LeaveCombat()
    controller:SetSelectedModule('Minimap')
    wipe(data:GetNodes())
    cdm:Rebuild()
    wipe(cdm.freeGroups)
    wipe(cdm.freeItems)
    local groupID, group
    if count > 1 then
        groupID, group = data:Create('group')
    end
    local itemID, item
    for _ = 1, count do
        itemID, item = data:Create('item', groupID)
        item.source.type, item.source.slot = 'equipment', 13
        item.iconAppearance.width, item.iconAppearance.height = width, width
        item.override.size = true
    end
    local node = group or item
    node.position = { anchorPoint = 'CENTER', relativePoint = 'CENTER', XOff = x, YOff = y }
    cdm:Rebuild()
    return groupID or itemID
end

local function Edges(id)
    local frame = cdm:GetFrame(id)
    local pixel = PixelUtil.GetPixelToUIUnitFactor() / frame:GetEffectiveScale()
    return { frame:GetLeft() / pixel, frame:GetRight() / pixel, frame:GetBottom() / pixel, frame:GetTop() / pixel }
end

local function AssertSame(expected, id, what)
    for index, value in ipairs(Edges(id)) do
        assertTrue(math.abs(value - Round(value)) < 0.02, what .. ': edge ' .. index .. ' is between pixels: ' .. value)
        assertTrue(math.abs(value - expected[index]) < 0.02,
            what .. ': edge ' .. index .. ' moved from ' .. expected[index] .. ' to ' .. value)
    end
end

local function CheckAll(count)
    for _, width in ipairs({ 31, 36, 40.3 }) do
        for _, offset in ipairs({ 0, 0.3, 7.7, -120.45 }) do
            local id = Setup(width, offset, -offset, count)
            local first = Edges(id)
            AssertSame(first, id, 'first')
            pixelPerfect:Refresh()
            AssertSame(first, id, 'scale refresh')
            cdm:Rebuild()
            AssertSame(first, id, 'rebuild')
            cdm:LayoutAll()
            AssertSame(first, id, 'layout')
        end
    end
end

test('a group is where it belongs right after a reload', function()
    CheckAll(3)
end)

test('an item on its own is where it belongs right after a reload', function()
    CheckAll(1)
end)

test('a group with closed gaps gets its size and position back after Edit Mode', function()
    local editor = EXUI:GetModule('editor')
    local groupID = Setup(31, 7.7, -7.7, 3)
    data:GetNode(groupID).layout.collapse = true
    data:GetContents(groupID)[2].node.visibility.cooldownState = 'cooldown'
    cdm:Rebuild()
    local first = Edges(groupID)
    editor:EnableEditor()
    Mecha.AdvanceTime(0.1)
    assertTrue(Edges(groupID)[2] - Edges(groupID)[1] > first[2] - first[1] + 10)
    editor:DisableEditor()
    Mecha.AdvanceTime(0.1)
    AssertSame(first, groupID, 'after Edit Mode')
end)
