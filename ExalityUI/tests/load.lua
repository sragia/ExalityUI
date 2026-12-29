local addonName, EXUI = ...

test('loads and initializes', function()
    assertTrue(C_AddOns.IsAddOnLoaded(addonName))
    assertEquals('function', type(SlashCmdList.EXALITYUI))
    assertEquals(EXUI.GetChangelog()[1].version, EXUI:GetModule('data').data.version)
end)
