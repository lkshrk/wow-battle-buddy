local K = BBSim
local Auto, Teams = BattleBuddyAutoLoad, BattleBuddyTeams

local function Prompt()
    K.Open("teams")
    K.Later(Auto.Cancel)
    local targets = { { npcID = 11, name = "Aki the Chosen" } }
    K.Team("First", { "Cat", "Iron Starlette" }, { targets = targets, notes = "Open with Claw" })
    K.Team("Second", { "Clockwork Gnome" }, { targets = targets,
        winrecord = { wins = 3, losses = 1, draws = 0, battles = 4, pvp = { wins = 1 } } })
    K.Stub(BattleBuddyTargetDetection, "ForUnit", function()
        return { state = "unique", npcID = 11, key = 11, name = "Aki the Chosen" }, Teams.ListByTarget(BattleBuddyDB, 11)
    end)
    local setting = Settings.GetSetting("BattleBuddy_onTarget")
    K.Later(function() setting:SetValue("autoload") end)
    setting:SetValue("prompt")
    Auto.OnObservation()
    K.Pump()
    K.True(Auto.frame and Auto.frame:IsShown(), "nothing asks")
    return Auto.frame
end

K.Test("the load prompt lists every team for the target", function()
    local frame = Prompt()
    K.Sees(frame, "Aki the Chosen", "the prompt")
    K.Sees(frame, "You have 2 teams for this target", "the prompt")
    K.Equal("First", frame.rows[1].name:GetText(), "the first team")
    K.Equal("Open with Claw", frame.rows[1].note:GetText(), "the first team's note")
    K.Equal("Second", frame.rows[2].name:GetText(), "the second team")
    K.Equal("PvE 2-1   PvP 1-0", frame.rows[2].record:GetText(), "the second team's record")
    K.True(frame.rows[1].picked and not frame.rows[2].picked, "the first team is not picked")
    K.True(frame.rows[1].pets[2]:IsShown() and not frame.rows[2].pets[2]:IsShown(), "the portraits do not match the teams")
end)

K.Test("the load prompt shows a dice for a random slot", function()
    local pet = BattleBuddyTopStrip.TeamPet({ pets = { "random:0" }, tags = {} }, 1)
    K.Equal("Interface\\Icons\\INV_Misc_Dice_01", pet.icon, "the icon")
end)

K.Test("the load prompt loads the picked team", function()
    local frame = Prompt()
    frame.rows[2]:Click()
    K.True(frame.rows[2].picked and not frame.rows[1].picked, "the click picked nothing")
    frame.load:Click()
    K.Pump()
    K.Equal(K.Pet("Clockwork Gnome"), K.Slot(1), "the first slot")
    K.True(not frame:IsShown(), "the prompt stayed")
end)

K.Test("Not now closes the load prompt and loads nothing", function()
    local frame = Prompt()
    local before = K.Slot(1)
    K.Button(frame, "Not now"):Click()
    K.True(not frame:IsShown() and not Auto.prompt, "the prompt stayed")
    K.Equal(before, K.Slot(1), "the first slot")
end)

K.Test("the load prompt warns about unsaved changes", function()
    K.Stub(BattleBuddyLoadout, "HasChanges", function() return true end)
    K.Sees(Prompt(), "Loading replaces your unsaved changes.", "the prompt")
end)

local function SettingsWindow()
    K.Open()
    for _, key in ipairs({ "onTarget", "loadHealthiestPets", "battleInfo", "enemyAbilities" }) do
        K.Later(function() Settings.GetSetting("BattleBuddy_" .. key):SetValue(BattleBuddyConfig.Defaults[key]) end)
    end
    K.Later(function() BattleBuddyBattlePanel.SaveKey("A"); BattleBuddySettingsWindow.frame:Hide() end)
    BattleBuddyWindow.frame.cog:Click()
    K.Pump()
    local frame = BattleBuddySettingsWindow.frame
    K.True(frame and frame:IsShown(), "the settings did not open")
    return frame
end

K.Test("Save in the settings applies all five at once", function()
    local frame = SettingsWindow()
    local read = BattleBuddyConfig.GetSetting
    local before = {}
    K.True(not frame.save:IsEnabled(), "Save is offered without a change")
    for _, key in ipairs({ "loadHealthiestPets", "battleInfo", "enemyAbilities" }) do
        before[key] = read(key)
        K.Equal(before[key], frame.checks[key]:GetChecked(), key .. " in the window")
        frame.checks[key]:Click()
        K.Equal(not before[key], frame.checks[key]:GetChecked(), key .. " after a click")
        K.Equal(before[key], read(key), key .. " before Save")
    end
    frame.target:OpenMenu()
    K.Pump()
    K.Choose("Ask me")
    K.Equal("Ask me", frame.target:GetText(), "the button")
    frame.key:Click()
    frame:GetScript("OnKeyDown")(frame, "LSHIFT")
    frame:GetScript("OnKeyDown")(frame, "G")
    K.Equal("G", frame.key:GetText(), "the key's button")
    frame.key:Click()
    frame:GetScript("OnKeyDown")(frame, "ESCAPE")
    K.Equal("G", frame.key:GetText(), "the key after Escape")
    K.True(frame:IsShown(), "Escape closed the window while it asked for a key")
    K.Equal("autoload", read("onTarget"), "the choice before Save")
    K.Equal("A", read("battleAutobattleKey"), "the key before Save")
    frame.save:Click()
    K.True(not frame:IsShown(), "Save left the window open")
    for key, old in pairs(before) do
        K.Equal(not old, read(key), key .. " after Save")
        K.Equal(not old, Settings.GetSetting("BattleBuddy_" .. key):GetValue(), key .. " in Blizzard's settings")
    end
    K.Equal("prompt", read("onTarget"), "the choice after Save")
    K.Equal("G", read("battleAutobattleKey"), "the key after Save")
end)

K.Test("Cancel in the settings forgets the changes", function()
    local frame = SettingsWindow()
    local before = BattleBuddyConfig.GetSetting("battleInfo")
    frame.checks.battleInfo:Click()
    K.True(not frame.journal:IsEnabled(), "Show it would drop the change")
    frame.cancel:Click()
    K.True(not frame:IsShown(), "Cancel left the window open")
    K.Equal(before, BattleBuddyConfig.GetSetting("battleInfo"), "the setting")
    BattleBuddySettingsWindow.Open()
    K.Equal(before, frame.checks.battleInfo:GetChecked(), "the box after opening again")
end)

K.Test("Defaults fills in all five settings, away from Save", function()
    local frame = SettingsWindow()
    Settings.GetSetting("BattleBuddy_battleInfo"):SetValue(not BattleBuddyConfig.Defaults.battleInfo)
    BattleBuddyBattlePanel.SaveKey("G")
    K.True(frame.defaults:GetRight() < frame.cancel:GetLeft() and frame.cancel:GetRight() < frame.save:GetLeft(), "the order of the buttons")
    frame.defaults:Click()
    K.Equal("A", frame.key:GetText(), "the key's button")
    K.Equal("G", BattleBuddyConfig.GetSetting("battleAutobattleKey"), "the key before Save")
    frame.save:Click()
    for _, key in ipairs({ "onTarget", "loadHealthiestPets", "battleInfo", "enemyAbilities", "battleAutobattleKey" }) do
        K.Equal(BattleBuddyConfig.Defaults[key], BattleBuddyConfig.GetSetting(key), key)
    end
end)

K.Test("the load prompt follows healing and the revive cooldown", function()
    local frame = Prompt()
    local cat, hurt, start = K.Pet("Cat"), true, 0
    local stats = C_PetJournal.GetPetStats
    K.Stub(C_PetJournal, "GetPetStats", function(id)
        if id ~= cat then return stats(id) end
        return hurt and 10 or 100, 100, 10, 10, 3
    end)
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
    K.Equal("Injured: Cat", frame.rows[1].injured:GetText(), "the first row")
    hurt = false
    A_Admin.FireEvent("PET_JOURNAL_PETS_HEALED")
    K.Pump()
    K.Equal("", frame.rows[1].injured:GetText() or "", "the first row after healing")
    K.Stub(C_Spell, "GetSpellCooldown", function() return { startTime = start, duration = 180 } end)
    start = GetTime() - 60
    A_Admin.FireEvent("SPELL_UPDATE_COOLDOWN")
    K.True(frame.revive:GetText():match("^[12]:%d%d$"), "the time on the button: " .. frame.revive:GetText())
end)

K.Test("the mouse wheel in the load prompt reaches every team", function()
    K.Open("teams")
    for index = 1, 3 do K.Team("Extra " .. index, { "Cat" }, { targets = { { npcID = 11, name = "Aki the Chosen" } } }) end
    local frame = Prompt()
    local wheel, last = frame:GetScript("OnMouseWheel"), #Auto.prompt.teams
    for _ = 1, 9 do wheel(frame, -1) end
    K.Equal(Auto.prompt.teams[last].name, frame.rows[3].name:GetText(), "the last row")
    frame.rows[3]:Click()
    K.True(frame.rows[3].picked and Auto.prompt.index == last, "the click picked another team")
end)

K.Test("the open settings follow changes made elsewhere", function()
    local frame = SettingsWindow()
    SlashCmdList.BATTLEBUDDY("autoload prompt")
    K.Equal("Ask me", frame.target:GetText(), "the target choice after the chat command")
    local setting = Settings.GetSetting("BattleBuddy_loadHealthiestPets")
    setting:SetValue(not setting:GetValue())
    K.Equal(setting:GetValue(), frame.checks.loadHealthiestPets:GetChecked(), "the box after a change in Blizzard's settings")
    BattleBuddyBattlePanel.SaveKey("G")
    K.Equal("G", frame.key:GetText(), "the key after a change in the battle panel")
end)
