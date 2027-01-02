local K = BBSim
local Loadout, Queue, Dialog, Teams = BattleBuddyLoadout, BattleBuddyQueue, BattleBuddySaveTeamDialog, BattleBuddyTeams
local trio = { "Mechanical Squirrel", "Anubisath Idol", "Iron Starlette" }

local function Young()
    local names, seen = {}, {}
    for _, pet in ipairs(BattleBuddyCompatibility.ReadPetCollection()) do
        if pet.owned and pet.canBattle and pet.level < 25 and not seen[pet.name] then
            seen[pet.name], names[#names + 1] = true, pet.name
        end
    end
    K.True(#names >= 2, "too few young pets in the simulated journal")
    return names
end

-- Opens the journal with the trio in the slots and the named pets queued.
local function Open(...)
    K.Open()
    K.Later(function()
        Dialog.Close()
        Queue.Empty(BattleBuddyDB)
        BattleBuddyScript.SetLoadedTeam(nil, nil)
    end)
    BattleBuddyScript.SetLoadedTeam(nil, nil)
    Queue.Empty(BattleBuddyDB)
    K.FillSlots(unpack(trio))
    for _, name in ipairs({ ... }) do
        K.True(Queue.Add(BattleBuddyDB, Queue.ReadPets(BattleBuddyDB), K.Pet(name)), name .. " was not queued")
    end
end

local function Choose(slot, entry)
    BattleBuddyStage.cards[slot]:GetScript("OnClick")(BattleBuddyStage.cards[slot], "RightButton")
    K.Pump()
    K.Choose(entry)
end

local function Special(name, marks, extra)
    local team = K.Team(name, trio, extra)
    local pets, tags = team.pets, team.tags
    for slot, mark in pairs(marks) do pets[slot], tags[slot] = mark, {} end
    Teams.EditTeam(BattleBuddyDB, team.teamID, { pets = pets, tags = tags })
    return team
end

K.Test("marking a slot as leveling fills it from the queue and Save keeps the mark", function()
    local young = Young()
    Open(young[1], young[2])
    local team = K.Team("To level", trio)
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, team.teamID)
    Choose(2, "Put Leveling Pet Here")
    K.Equal(K.Pet(young[1]), K.Slot(2), "the pet in the marked slot")
    K.Equal(K.Pet(trio[1]), K.Slot(1), "the first slot")
    K.True(BattleBuddyStage.cards[2].mark:IsShown(), "the slot shows no mark")
    Dialog.Open("save")
    K.Equal(0, Dialog.draft.pets[2], "what Save stores")
    K.Equal(nil, next(Dialog.draft.tags[2]), "the old pet's details")
end)

K.Test("two leveling slots take two different pets", function()
    local young = Young()
    Open(young[1], young[2])
    Choose(1, "Put Leveling Pet Here")
    Choose(3, "Put Leveling Pet Here")
    K.Equal(K.Pet(young[1]), K.Slot(1), "the first slot")
    K.Equal(K.Pet(young[2]), K.Slot(3), "the third slot")
end)

K.Test("a slot that stops leveling keeps its pet", function()
    local young = Young()
    Open(young[1])
    Choose(1, "Put Leveling Pet Here")
    Choose(1, "Stop Leveling This Slot")
    K.Equal(K.Pet(young[1]), K.Slot(1), "the pet")
    K.True(not BattleBuddyStage.cards[1].mark:IsShown(), "the mark stayed")
    K.Equal(nil, Loadout.KeptSlot(1), "what Save stores")
end)

K.Test("an empty queue leaves the pet and says so", function()
    Open()
    Choose(1, "Put Leveling Pet Here")
    K.Equal(K.Pet(trio[1]), K.Slot(1), "the pet")
    K.True(BattleBuddyStage.cards[1].mark:IsShown(), "the slot shows no mark")
    K.Equal("The leveling queue has no pet for slot 1", Loadout.problem, "the message")
end)

K.Test("an ignored slot keeps its pet when the team loads and is saved as ignored", function()
    Open()
    Choose(3, "Ignore This Slot")
    K.True(BattleBuddyStage.cards[3].mark:IsShown(), "the slot shows no mark")
    Dialog.Open("saveAs")
    K.Equal("ignored", Dialog.draft.pets[3], "what Save As stores")
    Dialog.Close()
    Choose(3, "Stop Ignoring This Slot")
    K.True(not BattleBuddyStage.cards[3].mark:IsShown(), "the mark stayed")
    local team = Special("Ignores the third", { [3] = "ignored" })
    K.FillSlots(trio[1], trio[2], "Cat")
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Equal(K.Pet("Cat"), K.Slot(3), "the ignored slot")
    K.True(BattleBuddyStage.cards[3].mark:IsShown(), "the loaded team shows no mark")
end)

K.Test("loading a team fills its leveling slots in queue order", function()
    local young = Young()
    Open(young[2], young[1])
    local team = Special("Two to level", { [1] = 0, [3] = 0 })
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Equal(K.Pet(young[2]), K.Slot(1), "the first slot")
    K.Equal(K.Pet(trio[2]), K.Slot(2), "the second slot")
    K.Equal(K.Pet(young[1]), K.Slot(3), "the third slot")
    K.Equal("", BattleBuddyTeamsPanel.message or "", "the message")
end)

K.Test("a queued pet the team already uses is not taken for a leveling slot", function()
    local young = Young()
    Open(young[1], young[2])
    local team = Special("Uses a queued pet", { [2] = K.Pet(young[1]), [3] = 0 })
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Equal(K.Pet(young[1]), K.Slot(2), "the second slot")
    K.Equal(K.Pet(young[2]), K.Slot(3), "the third slot")
end)

K.Test("a queued pet outside the preferences is used when no other is left", function()
    local young = Young()
    Open(young[1])
    local team = Special("Wants grown pets", { [1] = 0 }, { preferences = { minXP = 20 } })
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Equal(K.Pet(young[1]), K.Slot(1), "the first slot")
    K.Equal("No queued pet fits the leveling preferences for slot 1, so another one was used",
        BattleBuddyTeamsPanel.message, "the message")
end)

K.Test("a pasted team that is not saved keeps its leveling slot for Save As", function()
    local young = Young()
    Open(young[1])
    local team = Special("Pasted", { [1] = 0 })
    K.True(BattleBuddyTeamsPanel.LoadUnsaved(Teams.GetTeam(BattleBuddyDB, team.teamID)), "the team did not load")
    K.Equal(K.Pet(young[1]), K.Slot(1), "the first slot")
    Dialog.Open("saveAs")
    K.Equal(0, Dialog.draft.pets[1], "what Save As stores")
end)

K.Test("the healthiest copy never replaces a leveling pet", function()
    local young = Young()
    Open(young[1])
    local asked
    local setting = BattleBuddyConfig.GetSetting
    K.Stub(BattleBuddyConfig, "GetSetting", function(key, ...) return key == "loadHealthiestPets" or setting(key, ...) end)
    K.Stub(BattleBuddyAlternatives, "Find", function(pet) asked = asked or pet.petID == K.Pet(young[1]); return {} end)
    local stats = C_PetJournal.GetPetStats
    K.Stub(C_PetJournal, "GetPetStats", function(id)
        local health, maximum, power, speed, quality = stats(id)
        return id == K.Pet(young[1]) and 1 or health, maximum, power, speed, quality
    end)
    local team = Special("Hurt and leveling", { [1] = 0 })
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Equal(K.Pet(young[1]), K.Slot(1), "the first slot")
    K.True(not asked, "a copy of the leveling pet was looked for")
end)

K.Test("saving from the target header keeps the slot marks", function()
    local young = Young()
    Open(young[1])
    Choose(1, "Put Leveling Pet Here")
    Choose(2, "Ignore This Slot")
    K.Later(function() BattleBuddyTopStrip.SetTarget(nil) end)
    BattleBuddyTopStrip.SetTarget({ npcID = 11, name = "Trainer" })
    K.True(BattleBuddyTopStrip.SaveTarget(), "the dialog did not open")
    K.Equal(0, Dialog.draft.pets[1], "the leveling slot")
    K.Equal("ignored", Dialog.draft.pets[2], "the ignored slot")
    K.Equal(K.Pet(trio[3]), Dialog.draft.pets[3], "the plain slot")
end)

K.Test("editing the loaded team's script leaves unsaved marks alone", function()
    Open()
    local team = K.Team("Scripted", trio)
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, team.teamID)
    Choose(3, "Ignore This Slot")
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID, tab = "script" })
    Dialog.draft.script = "standby"
    K.True(Dialog.Save(), "the script was not saved")
    K.Equal("ignored", Loadout.KeptSlot(3), "the mark set before the edit")
    Choose(3, "Stop Ignoring This Slot")
    local leveling = Special("Leveling", { [1] = 0 })
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, leveling.teamID)
    Choose(1, "Stop Leveling This Slot")
    Dialog.Open("save", { store = BattleBuddyDB, teamID = leveling.teamID, tab = "script" })
    Dialog.draft.script = "standby"
    K.True(Dialog.Save(), "the script was not saved")
    K.Equal(nil, Loadout.KeptSlot(1), "the mark removed before the edit")
end)

K.Test("a stand-in may come out of a leveling slot the queue fills", function()
    local young = Young()
    Open(young[1])
    local team = Special("Lost its squirrel", { [1] = 0 })
    local pets, tags = team.pets, team.tags
    pets[2], tags[2] = "BattlePet-0-0000DEAD", { speciesID = C_PetJournal.GetPetInfoByPetID(K.Pet("Cat")) }
    Teams.EditTeam(BattleBuddyDB, team.teamID, { pets = pets, tags = tags })
    K.FillSlots("Cat", trio[2], trio[3])
    local cat = K.Pet("Cat")
    K.Stub(BattleBuddyAlternatives, "Resolver", function()
        return function(_, used) if not used[cat] then return cat end end
    end)
    Queue.Remove(BattleBuddyDB, cat)
    if young[1] == "Cat" then Queue.Add(BattleBuddyDB, Queue.ReadPets(BattleBuddyDB), K.Pet(young[2])) end
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Equal(cat, K.Slot(2), "the slot of the missing pet")
    K.True(K.Slot(1) ~= cat and K.Slot(1) ~= K.Pet(trio[2]), "the leveling slot was not filled")
end)

K.Test("a pasted team's own preferences count before it is saved", function()
    local young = Young()
    Open(young[1])
    local team = Special("Picky", { [1] = 0 }, { preferences = { minXP = 20 } })
    local draft = Teams.GetTeam(BattleBuddyDB, team.teamID)
    K.True(BattleBuddyTeamsPanel.LoadUnsaved(draft), "the team did not load")
    K.Equal("No queued pet fits the leveling preferences for slot 1, so another one was used",
        BattleBuddyTeamsPanel.message, "the message")
end)

K.Test("a queued pet that cannot battle now is passed over", function()
    local young = Young()
    Open(young[1], young[2])
    local convert = C_PetJournal.PetIsLockedForConvert
    K.Stub(C_PetJournal, "PetIsLockedForConvert", function(id) return id == K.Pet(young[1]) or convert(id) end)
    local team = Special("Skips one", { [1] = 0 })
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Equal(K.Pet(young[2]), K.Slot(1), "the first slot")
end)

K.Test("marking a slot ignores another marked slot that is still locked", function()
    local young = Young()
    Open(young[1])
    Loadout.SetMark(3, 0)
    local info = C_PetJournal.GetPetLoadOutInfo
    K.Stub(C_PetJournal, "GetPetLoadOutInfo", function(slot)
        local id, a, b, c, locked = info(slot)
        return id, a, b, c, slot == 3 or locked
    end)
    Choose(1, "Put Leveling Pet Here")
    K.Equal(K.Pet(young[1]), K.Slot(1), "the first slot")
    K.Equal(nil, Loadout.problem, "the message")
end)

K.Test("a reload that keeps drawn pets does not level one of them", function()
    local young = Young()
    Open(young[1], young[2])
    local team = Special("Level and random", { [1] = 0, [3] = "random:0" })
    K.FillSlots(trio[1], trio[2], young[1])
    K.True(BattleBuddyTeamsPanel.Load(team.teamID, true), "the team did not load")
    K.Equal(K.Pet(young[2]), K.Slot(1), "the leveling slot")
    K.Equal(K.Pet(young[1]), K.Slot(3), "the drawn pet")
end)
