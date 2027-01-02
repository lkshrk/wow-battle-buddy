local K = BBSim

K.Test("the window opens over the Pet Journal", function()
    local frame = K.Open()
    K.True(frame:IsVisible(), "the window is not visible")
    K.Equal(CollectionsJournal, frame:GetParent(), "the window's parent")
    K.True(not PetJournal:IsShown(), "the Pet Journal is still shown under the window")
    K.Sees(frame.title, "BattleBuddy", "the title")
    local _, owned = C_PetJournal.GetNumPets()
    K.Sees(frame.toolbar, "Total Pets |cffffffff" .. owned, "the toolbar")
    for _, label in ipairs({ "Teams", "Targets", "Queue", "Options" }) do K.Sees(frame.tabs, label, "the tab bar") end
    local left, bottom, width, height = frame:GetRect()
    K.True(left >= -10 and bottom >= -10 and left + width <= UIParent:GetWidth() and bottom + height <= UIParent:GetHeight(),
        "the window is off the screen")
end)

K.Test("the tabs line up with the journal's own tab row", function()
    local frame = K.Open()
    local mounts = (CollectionsJournal.TabContainer or CollectionsJournal).MountsTab
    K.Equal(mounts:GetLeft() + 565, frame.tabs:GetLeft(), "the tab bar's left edge")
    K.Equal(mounts:GetTop(), frame.tabs:GetTop(), "the tab bar's top")
    K.Equal(mounts:GetHeight(), frame.tabs:GetHeight(), "the tab bar's height")
end)

K.Test("the columns sit side by side inside the window", function()
    local frame = K.Open()
    K.True(frame.pets:GetRight() <= frame.target:GetLeft(), "the pet list covers the middle column")
    K.True(frame.loadout:GetRight() <= frame.panel:GetLeft(), "the loadout covers the right panel")
    K.True(frame.target:GetBottom() >= frame.team:GetTop(), "the target covers the team name")
    K.True(frame.team:GetBottom() >= frame.loadout:GetTop(), "the team name covers the loadout")
    for _, key in ipairs({ "pets", "target", "team", "loadout", "panel", "toolbar", "bottom" }) do
        local part = frame[key]
        K.True(part:GetLeft() >= frame:GetLeft() and part:GetRight() <= frame:GetRight()
            and part:GetBottom() >= frame:GetBottom() and part:GetTop() <= frame:GetTop(), key .. " leaves the window")
    end
end)

K.Test("the checkbox switches to the Pet Journal and back", function()
    local frame = K.Open()
    frame.bottom.toggle:Click()
    K.Pump()
    K.True(not BattleBuddyWindow.IsActive(), "unchecking left the window up")
    K.True(PetJournal:IsVisible(), "the Pet Journal did not come back")
    K.True(not BattleBuddyWindow.toggle:GetChecked(), "the journal's checkbox is still checked")
    BattleBuddyWindow.toggle:Click()
    K.Pump()
    K.True(BattleBuddyWindow.IsActive(), "checking did not bring the window back")
    K.True(not PetJournal:IsShown(), "the Pet Journal stayed")
end)

K.Test("closing the window closes the journal, reopening brings it back", function()
    local frame = K.Open()
    frame.title.close:Click()
    K.Pump()
    K.True(not CollectionsJournal:IsShown(), "the journal stayed open")
    K.True(not frame:IsShown(), "the window stayed open")
    K.OpenJournal()
    K.True(BattleBuddyWindow.IsActive(), "the window did not come back")
end)

K.Test("the tabs switch the right panel", function()
    local frame = K.Open()
    K.True(BattleBuddyTeamsPanel.frame:IsVisible(), "the teams list is hidden on the Teams tab")
    for _, label in ipairs({ "Targets", "Queue", "Options" }) do
        K.Button(frame.tabs, label):Click()
        K.Pump()
        K.Equal(label:lower(), BattleBuddyWindow.view, "the selected view")
        K.True(not BattleBuddyTeamsPanel.frame:IsShown(), "the teams list stays on the " .. label .. " tab")
        K.Sees(frame.panel, label == "Queue" and "Leveling Pets" or label, "the right panel")
        K.Equal(label == "Queue", BattleBuddyQueuePanel.frame:IsShown(), "the queue on the " .. label .. " tab")
    end
    K.Button(frame.tabs, "Teams"):Click()
    K.Pump()
    K.True(BattleBuddyTeamsPanel.frame:IsVisible(), "the teams list did not come back")
end)

K.Test("combat disables the journal's checkbox until it ends", function()
    local frame = K.Open()
    K.Later(function()
        A_Admin.SetInCombat(false)
        K.Pump()
        if BattleBuddyWindow.toggle:IsVisible() then BattleBuddyWindow.toggle:Click() end
    end)
    frame.bottom.toggle:Click()
    K.Pump()
    A_Admin.SetInCombat(true)
    K.Pump()
    K.True(not BattleBuddyWindow.toggle:IsEnabled(), "the checkbox stays usable in combat")
    K.True(not BattleBuddyWindow.Show(), "the window opened in combat")
    K.True(not BattleBuddyWindow.IsActive(), "the window is up in combat")
    A_Admin.SetInCombat(false)
    K.Pump()
    K.True(BattleBuddyWindow.toggle:IsEnabled(), "the checkbox stays disabled after combat")
end)

K.Test("combat takes the window down and gives the journal its art back", function()
    local frame = K.Open()
    local art = CollectionsJournal.NineSlice
    K.Equal(0, art:GetAlpha(), "the journal's border under the window")
    K.Later(function()
        A_Admin.SetInCombat(false)
        K.Pump()
        frame:SetFrameRef("journal", PetJournal)
    end)
    -- The simulator cannot run the snippet's journal:Show(), so the test takes the reference away.
    frame:SetAttribute("frameref-journal", nil)
    A_Admin.SetInCombat(true)
    K.Pump()
    K.True(not frame:IsShown(), "the window stayed up in combat")
    K.True(art:GetAlpha() > 0, "the journal's border did not come back")
    K.True(not frame.bottom.toggle:IsEnabled(), "the window's checkbox stays usable in combat")
    K.True(not BattleBuddyWindow.toggle:IsEnabled(), "the journal's checkbox stays usable in combat")
end)

K.Test("Find Battle queues and leaves the queue", function()
    local frame = K.Open()
    local calls = {}
    local function Server(name, status)
        calls[#calls + 1] = name
        A_Admin.SetPetBattleMatchmakingInfo(status, 30, 0, false)
        A_Admin.FireEvent("PET_BATTLE_QUEUE_STATUS")
    end
    K.Later(function() A_Admin.SetPetBattleMatchmakingInfo(nil, 0, 0, false) A_Admin.FireEvent("PET_BATTLE_QUEUE_STATUS") end)
    K.Stub(C_PetBattles, "StartPVPMatchmaking", function() Server("start", "queued") end)
    K.Stub(C_PetBattles, "StopPVPMatchmaking", function() Server("stop", nil) end)
    frame.bottom.findBattle:Click()
    K.Pump()
    K.Equal("start", table.concat(calls, " "), "calls after Find Battle")
    K.Sees(frame.bottom, "Leave Queue", "the bottom bar")
    K.Sees(frame.loadout, "Leave pet battle matchmaking to edit the loadout.", "the loadout")
    frame.bottom.findBattle:Click()
    K.Pump()
    K.Equal("start stop", table.concat(calls, " "), "calls after Leave Queue")
    K.Sees(frame.bottom, "Find Battle", "the bottom bar")
end)

K.Test("the toolbar switches the heal button and greys out what is not built", function()
    local frame = K.Open()
    for _, button in ipairs(frame.toolbar.buttons) do
        K.True(button:IsVisible(), button.key .. " is not on the toolbar")
        local later = button.key == "export" or button.key == "random" or button.key == "summon"
        K.Equal(not later, button:IsEnabled() and true or false, button.key .. " enabled")
    end
    local heal = frame.toolbar.buttons[1]
    K.Equal("spell", heal:GetAttribute("type"), "the heal button before a choice")
    frame.toolbar.healArrow:OpenMenu()
    K.Pump()
    K.Sees(Menu.GetManager():GetOpenMenu(), "Revive Battle Pets", "the heal menu")
    K.Choose("Battle Pet Bandage (0) — Unavailable")
    K.Equal("item:86143", heal:GetAttribute("item"), "the heal button's item after choosing the bandage")
    frame.toolbar.healArrow:OpenMenu()
    K.Pump()
    K.Choose("Revive Battle Pets — Ready")
    K.Equal(125439, heal:GetAttribute("spell"), "the heal button's spell after choosing revive")
end)

K.Test("/bb opens the journal and /bb help lists the commands", function()
    K.CloseJournal()
    K.Later(K.CloseJournal)
    SlashCmdList.BATTLEBUDDY("")
    K.Pump(1)
    K.True(BattleBuddyWindow.IsActive(), "/bb did not open the window")
    local lines, original = {}, print
    K.Later(function() print = original end)
    print = function(line) lines[#lines + 1] = tostring(line) end
    SlashCmdList.BATTLEBUDDY("help")
    print = original
    K.True(table.concat(lines, "\n"):find("/bb config", 1, true), "/bb help does not list /bb config")
end)

K.Test("nothing of Blizzard's journal frame shows or takes clicks under the window", function()
    local frame = K.Open()
    for _, key in ipairs({ "NineSlice", "TitleContainer", "PortraitContainer", "CloseButton" }) do
        local part = CollectionsJournal[key]
        K.True(part, "the journal has no " .. key)
        K.Equal(0, part:GetAlpha(), "the opacity of " .. key)
    end
    K.True(not CollectionsJournal.CloseButton:IsMouseEnabled(), "the hidden close button still takes clicks")
    frame.bottom.toggle:Click()
    K.Pump()
    K.Later(function()
        if not BattleBuddyWindow.toggle:GetChecked() then BattleBuddyWindow.toggle:Click() end
    end)
    for _, key in ipairs({ "NineSlice", "TitleContainer", "PortraitContainer", "CloseButton" }) do
        K.Equal(1, CollectionsJournal[key]:GetAlpha(), "the opacity of " .. key .. " in the Pet Journal")
    end
    K.True(CollectionsJournal.CloseButton:IsMouseEnabled(), "the Pet Journal cannot be closed")
end)
