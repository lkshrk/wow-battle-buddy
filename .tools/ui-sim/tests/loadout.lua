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
