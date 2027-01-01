local K = BBSim

local function Slot(index) return BattleBuddyLoadout.slots[index] end

K.Test("the loadout shows the three battle pets", function()
    local frame = K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Cat")
    for index, name in ipairs({ "Mechanical Squirrel", "Anubisath Idol", "Cat" }) do
        K.Equal(name, Slot(index).name:GetText(), "slot " .. index)
        K.True(Slot(index):IsVisible(), "slot " .. index .. " is hidden")
        K.True(Slot(index):GetLeft() >= frame.loadout:GetLeft() - 5 and Slot(index):GetRight() <= frame.loadout:GetRight() + 5,
            "slot " .. index .. " leaves the column")
    end
    K.Equal("1", Slot(3).level:GetText(), "the Cat's level")
    K.True(Slot(3).xp:IsShown(), "a level 1 pet has no experience bar")
    K.True(not Slot(1).xp:IsShown(), "a level 25 pet has an experience bar")
    K.True((Slot(1).healthText:GetText() or "") ~= "", "no health is shown")
end)

K.Test("a pet dragged from the list lands in the slot", function()
    K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Cat")
    K.Later(ClearCursor)
    local row
    for _, shown in ipairs(K.Rows(BattleBuddyPetList.frame.scrollBox)) do
        if shown.name:GetText() == "Iron Starlette" then row = shown end
    end
    row:GetScript("OnDragStart")(row)
    Slot(2):GetScript("OnReceiveDrag")(Slot(2))
    K.Pump()
    K.Equal(K.Pet("Iron Starlette"), K.Slot(2), "the journal's second slot")
    K.Equal("Iron Starlette", Slot(2).name:GetText(), "the slot's name")
    K.Equal(nil, (GetCursorInfo()), "the cursor still holds the pet")
end)

K.Test("the ability flyout changes an ability", function()
    K.Open()
    K.FillSlots("Mechanical Squirrel")
    local _, before = C_PetJournal.GetPetLoadOutInfo(1)
    local flyout = BattleBuddyLoadout.flyout
    Slot(1).abilities[1]:Click()
    K.Pump()
    K.True(flyout:IsShown(), "the flyout did not open")
    local other
    for _, button in ipairs(flyout.alternatives) do
        if button.abilityID ~= before then other = button end
    end
    K.True(other, "the flyout offers nothing else")
    local wanted = other.abilityID
    other:Click()
    K.Pump()
    local _, after = C_PetJournal.GetPetLoadOutInfo(1)
    K.Equal(wanted, after, "the chosen ability")
    K.True(not flyout:IsShown(), "the flyout stayed open")
end)

K.Test("an ability above the pet's level is refused with a reason", function()
    local frame = K.Open()
    K.FillSlots("Cat")
    local _, before = C_PetJournal.GetPetLoadOutInfo(1)
    Slot(1).abilities[1]:Click()
    K.Pump()
    BattleBuddyLoadout.flyout.alternatives[2]:Click()
    K.Pump()
    local _, after = C_PetJournal.GetPetLoadOutInfo(1)
    K.Equal(before, after, "the ability")
    K.Sees(frame.loadout, "This ability is not available at the pet's level.", "the loadout")
end)

K.Test("the target header names the target and can be cleared", function()
    local frame = K.Open()
    K.Sees(frame.target, "No Target", "the target header")
    K.Later(function()
        A_Admin.ClearTarget()
        BattleBuddyLoadout.SetTarget(nil)
    end)
    A_Admin.SetTarget("Practice Tamer", 70, 1, true)
    A_Admin.FireEvent("PLAYER_TARGET_CHANGED")
    K.Pump()
    K.Sees(frame.target, "Practice Tamer", "the target header")
    frame.target.clear:Click()
    K.Pump()
    K.Sees(frame.target, "No Target", "the cleared header")
end)

local function Aim(npcID, name)
    K.Later(function() BattleBuddyLoadout.SetTarget(nil) end)
    BattleBuddyLoadout.SetTarget({ name = name, npcID = npcID })
    K.Pump()
end

K.Test("the target's Save opens Save Team with the target filled in", function()
    local frame = K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Cat")
    K.Later(BattleBuddySaveTeamDialog.Close)
    Aim(99182, "Sir Galveston")
    K.True(not frame.target.load:IsShown(), "Load is offered without a saved team")
    frame.target.save:Click()
    K.Pump()
    local draft = BattleBuddySaveTeamDialog.draft
    K.True(draft, "Save Team did not open")
    K.Equal("Sir Galveston", draft.name, "the team name")
    K.Equal(99182, draft.targets[1], "the target")
    K.Equal(1, #draft.targets, "targets")
    K.Equal(K.Pet("Anubisath Idol"), draft.pets[2], "the second pet")
    K.Later(K.ForgetTeams)
    K.True(BattleBuddySaveTeamDialog.Save(), "the team was not saved")
    K.Pump()
    K.True(frame.target.load:IsShown(), "Load is missing after saving")
    K.True(not frame.target.save:IsShown(), "the large Save stayed")
end)

K.Test("the target's Load fills the slots with the chosen team", function()
    local frame = K.Open()
    K.FillSlots("Cat", "Iron Starlette", "Anubisath Idol")
    local target = { { npcID = 79179, name = "Squirt" } }
    K.Team("First", { "Mechanical Squirrel" }, { targets = target })
    K.Team("Second", { "Clockwork Gnome" }, { targets = target })
    local lookup = C_PetJournal.GetPetInfoBySpeciesID
    K.Stub(C_PetJournal, "GetPetInfoBySpeciesID", function(id)
        if id >= 1400 and id <= 1402 then return "Enemy " .. id, 132599 end
        return lookup(id)
    end)
    Aim(79179, "Squirt")
    K.True(frame.target.enemies[3]:IsVisible(), "the enemy pets are hidden")
    K.Equal(K.Pet("Cat"), K.Slot(1), "the first slot before loading")
    frame.target.next:Click()
    K.Pump()
    for _, part in ipairs({ "load", "smallSave", "clear", "allies", "previous", "next" }) do
        K.True(frame.target[part]:IsVisible(), part .. " is hidden")
        K.True(frame.target[part]:GetRight() <= frame.target:GetRight(), part .. " leaves the header")
    end
    K.True(frame.target.previous:GetTop() <= frame.target.load:GetBottom(), "the arrows overlap Load")
    K.True(frame.target.name:GetRight() <= frame.target.clear:GetLeft(), "the name runs into the buttons")
    frame.target.load:Click()
    K.Pump()
    K.Equal(K.Pet("Clockwork Gnome"), K.Slot(1), "the first slot after loading")
    K.Sees(frame.team, "Second", "the team bar")
end)

K.Test("the team bar reloads the team, opens its menu and edits its script", function()
    local frame = K.Open()
    K.FillSlots("Cat", "Iron Starlette", "Anubisath Idol")
    K.Later(BattleBuddySaveTeamDialog.Close)
    local team = K.Team("Mine", { "Mechanical Squirrel" })
    BattleBuddyTeamsPanel.Load(team.teamID)
    K.FillSlots("Cat")
    frame.team.button:Click("LeftButton")
    K.Pump()
    K.Equal(K.Pet("Mechanical Squirrel"), K.Slot(1), "the reloaded slot")
    frame.team.script:Click()
    K.Pump()
    K.Equal("Script", BattleBuddySaveTeamDialog.tab, "the open tab")
    BattleBuddySaveTeamDialog.Close()
    frame.team.button:Click("RightButton")
    K.Pump()
    K.Choose("Unload Team")
    K.Sees(frame.team, "Battle Pet Slots", "the team bar")
end)
