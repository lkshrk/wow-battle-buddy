local K = BBSim

K.Test("a closed window reads no pets", function()
    K.Open()
    K.CloseJournal()
    local reads = 0
    local read = BattleBuddyCompatibility.ReadPetCollection
    K.Stub(BattleBuddyCompatibility, "ReadPetCollection", function(...) reads = reads + 1; return read(...) end)
    for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "COMPANION_UPDATE", "PLAYER_REGEN_ENABLED" }) do
        A_Admin.FireEvent(event)
        K.Pump()
    end
    K.Equal(0, reads, "collection reads while closed")
    K.Open()
    K.True(reads > 0, "opening the window read nothing")
end)

K.Test("a menu stays open when the journal updates", function()
    K.Open()
    K.Team("With a menu", { "Cat" })
    K.Button(BattleBuddyTeamsPanel.frame.top, "All")
    BattleBuddyTeamsPanel.frame.menu:Click()
    K.Pump()
    K.True(Menu.GetManager():GetOpenMenu(), "the menu did not open")
    K.Later(function() Menu.GetManager():CloseMenus() end)
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
    K.True(Menu.GetManager():GetOpenMenu(), "the update closed the menu")
end)
