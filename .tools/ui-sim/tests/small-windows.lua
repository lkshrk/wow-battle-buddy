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
    BattleBuddyWindow.frame.cog:OpenMenu()
    K.Pump()
    K.Choose("Settings")
    K.Pump()
    local frame = BattleBuddySettingsWindow.frame
    K.True(frame and frame:IsShown(), "the settings did not open")
    return frame
end

K.Test("the settings window changes all five settings", function()
    local frame = SettingsWindow()
    local read = BattleBuddyConfig.GetSetting
    for _, key in ipairs({ "loadHealthiestPets", "battleInfo", "enemyAbilities" }) do
        local before = read(key)
        K.Equal(before, frame.checks[key]:GetChecked(), key .. " in the window")
        frame.checks[key]:Click()
        K.Equal(not before, read(key), key .. " after a click")
        K.Equal(not before, Settings.GetSetting("BattleBuddy_" .. key):GetValue(), key .. " in Blizzard's settings")
    end
    frame.target:OpenMenu()
    K.Pump()
    K.Choose("Ask me")
    K.Equal("prompt", read("onTarget"), "the choice")
    K.Equal("Ask me", frame.target:GetText(), "the button")
    frame.key:Click()
    frame:GetScript("OnKeyDown")(frame, "LSHIFT")
    frame:GetScript("OnKeyDown")(frame, "G")
    K.Equal("G", read("battleAutobattleKey"), "the key")
    K.Equal("G", frame.key:GetText(), "the key's button")
    frame.key:Click()
    frame:GetScript("OnKeyDown")(frame, "ESCAPE")
    K.Equal("G", frame.key:GetText(), "the key after Escape")
    K.True(frame:IsShown(), "Escape closed the window while it asked for a key")
end)

K.Test("Defaults puts all five settings back", function()
    local frame = SettingsWindow()
    frame.checks.battleInfo:Click()
    BattleBuddyBattlePanel.SaveKey("G")
    frame.defaults:Click()
    for _, key in ipairs({ "onTarget", "loadHealthiestPets", "battleInfo", "enemyAbilities", "battleAutobattleKey" }) do
        K.Equal(BattleBuddyConfig.Defaults[key], BattleBuddyConfig.GetSetting(key), key)
    end
    K.Equal("A", frame.key:GetText(), "the key's button")
end)
