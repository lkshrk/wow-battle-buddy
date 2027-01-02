local K = BBSim
local ENEMY = Enum.BattlePetOwner.Enemy
local Panel, Stats, Abilities = BattleBuddyBattlePanel, BattleBuddyBattleStats, BattleBuddyEnemyAbilities

local function KeepSettings(...)
    for _, key in ipairs({ ... }) do
        local before = BattleBuddyConfig.GetSetting(key)
        K.Later(function() BattleBuddyConfig.SetSetting(key, before) end)
    end
end

local function LoadScript(script)
    K.OpenJournal()
    local team = K.Team("Scripted", { "Mechanical Squirrel" }, { script = script })
    K.CloseJournal()
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, team.teamID)
end

local function Inside(outer, inner, what)
    local left, bottom, width, height = outer:GetScaledRect()
    local x, y, w, h = inner:GetScaledRect()
    K.True(x >= left - 1 and y >= bottom - 1 and x + w <= left + width + 1 and y + h <= bottom + height + 1,
        what .. " reaches outside the panel")
end

K.Test("a battle puts Blizzard's buttons on BattleBuddy's panel", function()
    K.Battle()
    local frame, bottom = Panel.frame, PetBattleFrame.BottomFrame
    K.True(frame and frame:IsVisible(), "the panel is not shown")
    for name, button in pairs({ first = bottom.abilityButtons[1], second = bottom.abilityButtons[2],
        third = bottom.abilityButtons[3], swap = bottom.SwitchPetButton, trap = bottom.CatchButton,
        forfeit = bottom.ForfeitButton, pass = bottom.TurnTimer.SkipButton }) do
        K.True(button:IsVisible(), name .. " is not shown")
        K.Equal(frame, button:GetParent(), name .. "'s parent")
        Inside(frame, button, name)
    end
    for _, art in ipairs({ "Background", "LeftEndCap", "RightEndCap", "MicroButtonFrame", "xpBar" }) do
        K.True(not bottom[art]:IsShown(), "Blizzard's " .. art .. " still shows")
    end
    K.Sees(frame, "40 / 100", "the experience bar")
end)

K.Test("the panel goes away with the battle and comes back with the next one", function()
    local battle = K.Battle()
    battle.Close()
    for name, frame in pairs({ panel = Panel.frame, abilities = Abilities.frame, ["Blizzard's frame"] = PetBattleFrame }) do
        K.True(not frame:IsVisible(), name .. " stayed after the battle")
    end
    K.Battle()
    K.True(Panel.frame:IsVisible() and Abilities.frame:IsVisible(), "the second battle shows nothing")
end)

K.Test("Autobattle takes one action of the team's script for each click", function()
    LoadScript("use(#1)")
    local battle = K.Battle()
    local auto = Panel.frame.auto
    K.True(auto:IsEnabled(), "Autobattle is off: " .. tostring(Panel.frame.reason:GetText()))
    K.Equal(0, #battle.used, "actions before the click")
    auto:Click()
    K.Equal("ability 1", table.concat(battle.used, ","), "after one click")
    auto:Click()
    K.Equal("ability 1,ability 1", table.concat(battle.used, ","), "after two clicks")
end)

K.Test("without a script Autobattle is off and says why", function()
    local battle = K.Battle()
    K.True(not Panel.frame.auto:IsEnabled(), "Autobattle can be clicked")
    K.Sees(Panel.frame, "No active team script", "the panel")
    Panel.frame.auto:Click()
    Panel.Binding("down")
    Panel.Binding("up")
    K.Equal(0, #battle.used, "actions taken")
end)

K.Test("holding the Autobattle key acts once until it is let go", function()
    LoadScript("use(#2)")
    local battle = K.Battle()
    K.Stub(_G, "IsKeyDown", function() return false end)
    Panel.Binding("down")
    Panel.Binding("down")
    K.Equal("ability 2", table.concat(battle.used, ","), "while held")
    Panel.Binding("up")
    Panel.Binding("down")
    K.Equal("ability 2,ability 2", table.concat(battle.used, ","), "pressed again")
    Panel.Binding("up")
end)

K.Test("the + button takes a new Autobattle key, Escape keeps the old one", function()
    KeepSettings("battleAutobattleKey")
    K.Battle()
    local frame = Panel.frame
    local old = frame.key:GetText()
    local press = frame.capture:GetScript("OnKeyDown")
    frame.bind:Click("LeftButton")
    K.True(frame.capture:IsVisible(), "nothing asks for a key")
    press(frame.capture, "LSHIFT")
    K.True(frame.capture:IsVisible(), "a modifier alone was taken")
    press(frame.capture, "ESCAPE")
    K.True(not frame.capture:IsVisible(), "Escape left the question open")
    K.Equal(old, frame.key:GetText(), "the key after Escape")
    frame.bind:Click("LeftButton")
    press(frame.capture, "G")
    K.True(not frame.capture:IsVisible(), "the question stayed open")
    K.Equal("G", frame.key:GetText(), "the new key")
    frame.bind:Click("RightButton")
    K.Equal("", frame.key:GetText() or "", "the key after a right-click")
end)

K.Test("Control and the wheel scale the panel within its limits", function()
    KeepSettings("battlePanelScale", "battlePanelMoved", "battlePanelX", "battlePanelY")
    K.Battle()
    local frame, wheel = Panel.frame, Panel.frame:GetScript("OnMouseWheel")
    local before = BattleBuddyConfig.GetSetting("battlePanelScale")
    wheel(frame, 1)
    K.Equal(before, BattleBuddyConfig.GetSetting("battlePanelScale"), "the scale without Control")
    K.Stub(_G, "IsControlKeyDown", function() return true end)
    wheel(frame, 1)
    K.Equal(before + 1, BattleBuddyConfig.GetSetting("battlePanelScale"), "the scale after one step")
    BattleBuddyConfig.SetSetting("battlePanelScale", 200)
    wheel(frame, 1)
    K.Equal(200, BattleBuddyConfig.GetSetting("battlePanelScale"), "the largest scale")
end)

K.Test("strong and weak abilities are tinted, neutral ones are not", function()
    local battle = K.Battle()
    for _, case in ipairs({ { 1.5, true }, { 2 / 3, true }, { 1, false } }) do
        battle.modifier = case[1]
        battle.Fire("PET_BATTLE_PET_CHANGED", ENEMY)
        for index, hint in ipairs(Panel.frame.hints) do
            K.Equal(case[2], hint:IsShown(), ("the tint of ability %d at %.2f"):format(index, case[1]))
        end
    end
end)

K.Test("a player battle shows the turn timer", function()
    local battle = K.Battle({ npc = false, state = Enum.PetbattleState.WaitingForFrontPets })
    Panel.UpdateTimer()
    K.Equal("20", Panel.frame.timer:GetText(), "the timer")
    battle.waiting = true
    Panel.UpdateTimer()
    K.Equal(PET_BATTLE_WAITING_FOR_OPPONENT, Panel.frame.timer:GetText(), "the timer while waiting")
    Inside(Panel.frame, Panel.frame.timer, "the timer")
end)

K.Test("Battle Data opens beside the panel", function()
    K.Battle()
    K.True(not Panel.frame.dataView:IsShown(), "it starts open")
    Panel.frame.data:Click()
    K.Sees(Panel.frame, "Active pet: 1", "the battle data")
    Panel.frame.data:Click()
    K.True(not Panel.frame.dataView:IsShown(), "it stayed open")
end)

K.Test("health, power, speed and the round follow the battle", function()
    local battle = K.Battle()
    local ally, enemy = Stats.display.sides[1], Stats.display.sides[2]
    K.Equal("152", enemy.power.text:GetText(), "the enemy's power")
    K.Equal("226", enemy.speed.text:GetText(), "the enemy's speed")
    battle.pets[1][1].health = 350
    battle.Fire("PET_BATTLE_HEALTH_CHANGED", 1, 1, -1050)
    K.Equal("25%", ally.health.text:GetText(), "the health after a hit")
    battle.Fire("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", 0)
    K.Equal("1", Stats.display.round:GetText(), "the first round")
    battle.Fire("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", 4)
    K.Equal("5", Stats.display.round:GetText(), "a later round")
    battle.active[ENEMY] = 2
    battle.Fire("PET_BATTLE_PET_CHANGED", ENEMY)
    K.Equal("300", enemy.power.text:GetText(), "the next enemy's power")
end)

K.Test("the health bar marks a quarter and a half while the mouse is on it", function()
    K.Battle()
    local side = Stats.display.sides[1]
    side.hover:GetScript("OnEnter")(side.hover)
    K.True(side.ticks[25]:IsShown() and side.ticks[50]:IsShown(), "no marks on the health bar")
    K.True(side.ticks[25]:GetLeft() < side.ticks[50]:GetLeft(), "the marks are in the wrong order")
    side.hover:GetScript("OnLeave")(side.hover)
    K.True(not side.ticks[25]:IsShown() and not side.ticks[50]:IsShown(), "the marks stayed")
end)

K.Test("enemy abilities show what is on cooldown", function()
    local battle = K.Battle()
    local icons = Abilities.frame.icons
    for slot, icon in ipairs(icons) do
        K.True(icon:IsVisible(), "ability " .. slot .. " is not shown")
        K.Equal("", icon.cooldown:GetText() or "", "the cooldown of ability " .. slot)
    end
    battle.pets[ENEMY][1].abilities[3].cooldown = 2
    battle.pets[ENEMY][1].abilities[1].lockdown = 1
    battle.Fire("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", 1)
    K.Equal("2", icons[3].cooldown:GetText(), "the cooldown after use")
    K.Equal("1", icons[1].cooldown:GetText(), "a locked ability")
    battle.pets[ENEMY][1].abilities[2] = nil
    battle.Fire("PET_BATTLE_OVERRIDE_ABILITY", 2)
    K.True(not icons[2]:IsShown(), "an ability the enemy lacks is shown")
end)

K.Test("enemy abilities hide while a pet is chosen and explain themselves", function()
    local battle = K.Battle()
    local icon = Abilities.frame.icons[1]
    icon:GetScript("OnEnter")(icon)
    K.True(PetBattlePrimaryAbilityTooltip:IsShown(), "no tooltip")
    K.Sees(PetBattlePrimaryAbilityTooltip, battle.pets[ENEMY][1].abilities[1].name, "the tooltip")
    icon:GetScript("OnLeave")(icon)
    K.True(not PetBattlePrimaryAbilityTooltip:IsShown(), "the tooltip stayed")
    battle.select = true
    battle.Fire("PET_BATTLE_PET_CHANGED", 1)
    K.True(not Abilities.frame:IsShown(), "the abilities cover the pet selection")
end)

K.Test("Autobattle says so when no line of the script applies", function()
    LoadScript("use(#1)")
    local battle = K.Battle()
    battle.pets[1][1].abilities[1].usable = false
    battle.Fire("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", 1)
    Panel.frame.auto:Click()
    K.Equal(0, #battle.used, "actions taken")
    K.Sees(Panel.frame, "No line of the script applies now", "the panel")
    battle.pets[1][1].abilities[1].usable = true
    battle.Fire("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", 2)
    K.Equal("", Panel.frame.reason:GetText() or "", "the message in the next round")
end)

K.Test("Autobattle plays a turn against a player and then waits for the opponent", function()
    LoadScript("use(#1)")
    local battle = K.Battle({ npc = false, state = Enum.PetbattleState.WaitingPreBattle })
    Panel.frame.auto:Click()
    K.Equal("ability 1", table.concat(battle.used, ", "), "the first turn")
    battle.waiting = true
    Panel.frame.auto:Click()
    Panel.Binding("down")
    Panel.Binding("up")
    K.Equal("ability 1", table.concat(battle.used, ", "), "a press while the opponent chooses")
    battle.waiting = false
    battle.Fire("PET_BATTLE_PET_ROUND_RESULTS", 1)
    Panel.frame.auto:Click()
    K.Equal("ability 1, ability 1", table.concat(battle.used, ", "), "the second turn")
end)

K.Test("the battle settings take effect during a battle", function()
    K.Battle()
    local stats, abilities = BattleBuddyBattleStats.display, BattleBuddyEnemyAbilities.frame
    K.True(stats.round:IsShown() and abilities:IsShown(), "the displays are not up")
    for key, shown in pairs({ battleInfo = function() return stats.round:IsShown() end,
        enemyAbilities = function() return abilities:IsShown() end }) do
        local setting = Settings.GetSetting("BattleBuddy_" .. key)
        K.Later(function() setting:SetValue(true) end)
        setting:SetValue(false)
        K.True(not shown(), key .. " stays visible after turning it off")
        setting:SetValue(true)
        K.True(shown(), key .. " stays hidden after turning it on")
    end
end)
