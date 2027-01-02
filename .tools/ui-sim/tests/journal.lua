local K = BBSim

K.Test("the window opens over the Pet Journal", function()
    local frame = K.Open()
    K.True(frame:IsVisible(), "the window is not visible")
    K.Equal(CollectionsJournal, frame:GetParent(), "the window's parent")
    K.True(not PetJournal:IsShown(), "the Pet Journal is still shown under the window")
    K.Sees(frame, "BattleBuddy", "the title")
    for _, label in ipairs({ "Teams", "Leveling queue (0)" }) do K.Sees(frame.shelf, label, "the right shelf") end
    local left, bottom, width, height = frame:GetRect()
    K.True(left >= -10 and bottom >= -10 and left + width <= UIParent:GetWidth() and bottom + height <= UIParent:GetHeight(),
        "the window is off the screen")
end)

K.Test("the strip, the team and both shelves sit inside the window without overlapping", function()
    local frame = K.Open()
    K.True(frame.strip:GetBottom() >= frame.stage:GetTop(), "the strip covers the team")
    K.True(frame.stage:GetBottom() >= frame.pets:GetTop(), "the team covers the pets")
    K.True(frame.stage:GetBottom() >= frame.shelf:GetTop(), "the team covers the right shelf")
    K.True(frame.pets:GetRight() <= frame.shelf:GetLeft(), "the pets cover the right shelf")
    K.Equal(frame.pets:GetWidth(), frame.shelf:GetWidth(), "the right shelf's width")
    for _, key in ipairs({ "strip", "stage", "pets", "shelf", "panel", "cog", "close" }) do
        local part = frame[key]
        K.True(part:GetLeft() >= frame:GetLeft() and part:GetRight() <= frame:GetRight()
            and part:GetBottom() >= frame:GetBottom() and part:GetTop() <= frame:GetTop(), key .. " leaves the window")
    end
    K.True(frame.cog:GetRight() <= frame.close:GetLeft(), "the cog covers the close button")
    for _, key in ipairs({ "cog", "close" }) do
        K.True(frame[key]:GetFrameLevel() > frame.TitleContainer:GetFrameLevel(), key .. " lies under the title bar")
    end
end)

local function ShowJournal(frame)
    frame.cog:Click()
    K.Pump()
    BattleBuddySettingsWindow.frame.journal:Click()
    K.Pump()
    K.True(not BattleBuddySettingsWindow.frame:IsShown(), "the settings stayed open")
end

K.Test("the settings switch to the Pet Journal, its checkbox switches back", function()
    local frame = K.Open()
    ShowJournal(frame)
    K.True(not BattleBuddyWindow.IsActive(), "the window stayed up")
    K.True(PetJournal:IsVisible(), "the Pet Journal did not come back")
    K.True(not BattleBuddyWindow.toggle:GetChecked(), "the journal's checkbox is still checked")
    BattleBuddyWindow.toggle:Click()
    K.Pump()
    K.True(BattleBuddyWindow.IsActive(), "checking did not bring the window back")
    K.True(not PetJournal:IsShown(), "the Pet Journal stayed")
end)

K.Test("the cog opens the settings and closes them again", function()
    local frame = K.Open()
    K.Later(function() BattleBuddySettingsWindow.frame:Hide() end)
    frame.cog:Click()
    K.True(BattleBuddySettingsWindow.frame:IsShown(), "the settings did not open")
    frame.cog:Click()
    K.True(not BattleBuddySettingsWindow.frame:IsShown(), "a second click left the settings open")
end)

K.Test("closing the window closes the journal, reopening brings it back", function()
    local frame = K.Open()
    frame.close:Click()
    K.Pump()
    K.True(not CollectionsJournal:IsShown(), "the journal stayed open")
    K.True(not frame:IsShown(), "the window stayed open")
    K.OpenJournal()
    K.True(BattleBuddyWindow.IsActive(), "the window did not come back")
end)

K.Test("the headings switch between teams and the leveling queue", function()
    local frame = K.Open()
    K.True(BattleBuddyTeamsPanel.frame:IsVisible(), "the teams list is hidden at first")
    frame.tabs.queue:Click()
    K.Pump()
    K.Equal("queue", BattleBuddyWindow.view, "the selected view")
    K.True(not BattleBuddyTeamsPanel.frame:IsShown(), "the teams list stays")
    K.True(BattleBuddyQueuePanel.frame:IsVisible(), "the queue is hidden")
    frame.tabs.teams:Click()
    K.Pump()
    K.True(BattleBuddyTeamsPanel.frame:IsVisible(), "the teams list did not come back")
    K.True(not BattleBuddyQueuePanel.frame:IsShown(), "the queue stays")
end)

K.Test("the queue's heading counts the queued pets", function()
    local frame = K.Open()
    K.Later(function() BattleBuddyQueue.Empty(BattleBuddyDB); BattleBuddyWindow.RefreshTabs() end)
    K.True(BattleBuddyQueue.Add(BattleBuddyDB, BattleBuddyQueue.ReadPets(BattleBuddyDB), K.Pet("Cat")), "the pet was not queued")
    K.Pump()
    K.Equal("Leveling queue (1)", frame.tabs.queue:GetText(), "the heading")
end)

K.Test("combat disables the journal's checkbox until it ends", function()
    local frame = K.Open()
    K.Later(function()
        A_Admin.SetInCombat(false)
        K.Pump()
        if BattleBuddyWindow.toggle:IsVisible() then BattleBuddyWindow.toggle:Click() end
    end)
    ShowJournal(frame)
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
    frame.strip.findBattle:Click()
    K.Pump()
    K.Equal("start", table.concat(calls, " "), "calls after Find Battle")
    K.Sees(frame.strip, "Leave queue", "the top strip")
    K.Sees(frame.stage, "Leave pet battle matchmaking to edit the loadout.", "the team")
    frame.strip.findBattle:Click()
    K.Pump()
    K.Equal("start stop", table.concat(calls, " "), "calls after Leave Queue")
    K.Sees(frame.strip, "Find battle", "the top strip")
end)

local function Bags(counts)
    K.Stub(C_Item, "GetItemCount", function(id) return counts[id] or 0 end)
    A_Admin.FireEvent("BAG_UPDATE_DELAYED")
    K.Pump()
end

local function Uses(button, kind, mouse)
    for _, held in ipairs({ "", "shift-", "ctrl-", "alt-" }) do
        K.Equal(kind, button:GetAttribute(held, "type", mouse), held .. "click " .. mouse)
    end
    return button:GetAttribute("", kind, mouse)
end

K.Test("Revive casts the spell and has the healing item beside it", function()
    local revive = K.Open().strip.revive
    Bags({})
    K.Equal(125439, Uses(revive, "spell", "1"), "the spell")
    K.True(not revive.item:IsShown(), "an item is offered without one in the bags")
    K.Equal(112, math.floor(revive:GetWidth() + 0.5), "the width without an item")
    for _, id in ipairs({ 223970, 158383, 86143 }) do
        Bags({ [id] = 12 })
        K.True(revive.item:IsVisible(), "item " .. id .. " is not offered")
        K.Equal("item:" .. id, Uses(revive.item, "item", "1"), "the item on the left button")
        K.Equal("item:" .. id, Uses(revive, "item", "2"), "the item on Revive's right button")
        K.Equal("12", revive.item.count:GetText(), "the count")
    end
    K.Equal(112, math.floor(revive.item:GetRight() - revive:GetLeft() + 0.5), "the width of both")
    K.Later(function() GameTooltip:Hide() end)
    revive:GetScript("OnEnter")(revive)
    K.Sees(GameTooltip, "Heal and revive your pets", "the tooltip")
end)

K.Test("Revive shows the time left instead of its name", function()
    local revive = K.Open().strip.revive
    local left, duration = 462, 480
    K.Stub(C_Spell, "GetSpellCooldown", function() return { startTime = GetTime() + left - duration, duration = duration } end)
    A_Admin.FireEvent("SPELL_UPDATE_COOLDOWN")
    K.True(revive:GetText():match("^7:4[12]$"), "the label: " .. tostring(revive:GetText()))
    K.True(not revive.cooldown, "a cooldown still lies on the icon")
    left, duration = 1, 1.5
    A_Admin.FireEvent("SPELL_UPDATE_COOLDOWN")
    K.Equal("Revive", revive:GetText(), "the label during the global cooldown")
    left, duration = 0, 0
    A_Admin.FireEvent("SPELL_UPDATE_COOLDOWN")
    K.Equal("Revive", revive:GetText(), "the label when the spell is ready")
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
    ShowJournal(frame)
    K.Later(function()
        if not BattleBuddyWindow.toggle:GetChecked() then BattleBuddyWindow.toggle:Click() end
    end)
    for _, key in ipairs({ "NineSlice", "TitleContainer", "PortraitContainer", "CloseButton" }) do
        K.Equal(1, CollectionsJournal[key]:GetAlpha(), "the opacity of " .. key .. " in the Pet Journal")
    end
    K.True(CollectionsJournal.CloseButton:IsMouseEnabled(), "the Pet Journal cannot be closed")
end)
