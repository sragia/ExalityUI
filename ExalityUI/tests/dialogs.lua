local _, EXUI = ...

test('dialogs are created on first use', function()
    local reload = EXUI:GetModule('options-reload-dialog')
    local copy = EXUI:GetModule('copy-link-dialog')
    assertNil(reload.dialog)
    assertNil(copy.window)
    reload:ShowDialog()
    copy:Show('https://example.com', 'Link')
    assertTrue(reload.dialog:IsShown())
    assertEquals('https://example.com', copy.editBox:GetText())
end)
