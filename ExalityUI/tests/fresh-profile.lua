local _, EXUI = ...

local data = EXUI:GetModule('data')

-- Defaults hold random IDs and timestamps, so entries are matched by what they contain.
local function Describe(value, depth)
    if type(value) ~= 'table' then
        return type(value) == 'string' and #value >= 6 and value:match('^%w+$') and 'id' or tostring(value)
    end
    local parts = {}
    for key, entry in pairs(value) do
        if key ~= 'createdAt' and key ~= 'ID' and key ~= 'id' and not (type(key) == 'string' and key:sub(1, 1) == '_') then
            local name = type(key) == 'string' and #key >= 10 and key:match('^%w+$') and key:match('%d') and 'id' or tostring(key)
            local text = Describe(entry, depth + 1)
            if text ~= 'nil' then
                table.insert(parts, name .. '=' .. text)
            end
        end
    end
    if #parts == 0 then
        return 'nil'
    end
    table.sort(parts)
    return '{' .. table.concat(parts, ',') .. '}'
end

test('a profile filled later matches the one of a first login', function()
    local first = CopyTable(data:GetData())
    local name = data:GetCurrentProfile()
    EXUI:GetModule('onboarding'):StartFresh('Filled')
    local filled = data:GetData()
    data:SetCurrentProfile(name)
    local differences = {}
    -- Made on first use
    first.cdm, first.minimapIcon = nil, nil
    for key, value in pairs(first) do
        if Describe(value, 0) ~= Describe(filled[key], 0) then
            local detail = {}
            if type(value) == 'table' then
                for inner, entry in pairs(value) do
                    if Describe(entry, 0) ~= Describe((filled[key] or {})[inner], 0) then
                        table.insert(detail, tostring(inner))
                    end
                end
            end
            table.insert(differences, tostring(key) .. '(' .. table.concat(detail, ' ') .. ')')
        end
    end
    assert(#differences == 0, table.concat(differences, ', '))
end)

test('filling one profile does not change the defaults of the next', function()
    local name = data:GetCurrentProfile()
    data:CreateProfile('One')
    data:SetCurrentProfile('One')
    data:FillDefaults()
    data:GetDataByKey('UF').party.nameFontColor.r = 0.123
    data:CreateProfile('Two')
    data:SetCurrentProfile('Two')
    data:FillDefaults()
    local red = data:GetDataByKey('UF').party.nameFontColor.r
    data:SetCurrentProfile(name)
    assert(red ~= 0.123)
end)
