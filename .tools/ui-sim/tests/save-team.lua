local K = BBSim
local Dialog, Teams = BattleBuddySaveTeamDialog, BattleBuddyTeams

local function Loaded(name, pets, extra)
    K.Open()
    K.FillSlots(unpack(pets))
    local team = K.Team(name, pets, extra)
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, team.teamID)
    K.Later(Dialog.Close)
    return team
end

local function Saved(team) return Teams.GetTeam(BattleBuddyDB, team.teamID) end

local function LoadedID() return select(2, BattleBuddyScript.LoadedTeam()) end

local trio = { "Mechanical Squirrel", "Anubisath Idol", "Iron Starlette" }

K.Test("saving keeps what changed elsewhere while the dialog was open", function()
    local team = Loaded("Open for long", trio)
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID })
    Teams.EditTeam(BattleBuddyDB, team.teamID, { winrecord = { wins = 5, losses = 0, draws = 0 } })
    Teams.AttachTarget(BattleBuddyDB, team.teamID, { npcID = 11, name = "Aki the Chosen" })
    local swapped = Saved(team)
    swapped.pets[3], swapped.tags[3] = K.Pet("Cat"), { speciesID = (C_PetJournal.GetPetInfoByPetID(K.Pet("Cat"))) }
    Teams.EditTeam(BattleBuddyDB, team.teamID, { pets = swapped.pets, tags = swapped.tags })
    K.Type(Dialog.frame.name, "Renamed")
    Dialog.frame.save:Click()
    K.Pump()
    local after = Saved(team)
    K.Equal("Renamed", after.name, "the name")
    K.Equal(5, after.winrecord and after.winrecord.wins, "the wins")
    K.Equal(11, (after.targets or {})[1], "the target")
    K.Equal(K.Pet("Cat"), after.pets[3], "the third pet")
end)

K.Test("a team deleted while its dialog is open is saved as a new one", function()
    local team = Loaded("Going away", trio)
    K.FillSlots("Cat")
    K.Button(BattleBuddyWindow.frame.stage, "Save"):Click()
    K.True(Dialog.frame:IsShown(), "Save did not open the dialog")
    Teams.DeleteTeam(BattleBuddyDB, team.teamID, true)
    BattleBuddyTeamsPanel.Refresh()
    Dialog.frame.save:Click()
    K.Pump()
    K.True(not Dialog.frame:IsShown(), "the dialog stayed open")
    K.True(Teams.FindByName(BattleBuddyDB, "Going away"), "the team is gone")
end)

K.Test("Save adds no target to the team, Save As takes the current one", function()
    local team = Loaded("No target", trio)
    K.Stub(BattleBuddyTargetDetection, "Current", function()
        return { state = "unique", npcID = 68, key = 68, name = "Stormwind Guard" }
    end)
    K.Stub(BattleBuddyTargetDetection, "ForUnit", function(unit)
        return unit == "target" and { state = "unique", npcID = 11, key = 11, name = "Aki the Chosen" } or { state = "none" }, {}
    end)
    Dialog.Open("save")
    K.Equal(0, #Dialog.draft.targets, "targets added by Save")
    Dialog.Close()
    Dialog.Open("saveAs")
    K.Equal(11, Dialog.draft.targets[1], "the target taken by Save As")
    K.Equal(nil, Dialog.draft.targets[2], "a second target")
    Dialog.Close()
    K.Equal(nil, Saved(team).targets, "the saved targets")
end)

K.Test("a team saved from the slots becomes the loaded team", function()
    Loaded("First", trio, { script = "standby" })
    C_PetJournal.SetPetLoadOutInfo(1, K.Pet("Cat"))
    BattleBuddyWindow.frame.stage.saveMenu:OpenMenu()
    K.Pump()
    K.Choose("Save as new team")
    K.Type(Dialog.frame.name, "Second")
    Dialog.frame.save:Click()
    K.Pump()
    local second = Teams.FindByName(BattleBuddyDB, "Second")
    K.Equal(second and second.teamID, LoadedID(), "the loaded team")
    K.Sees(BattleBuddyWindow.frame.stage, "Second", "the stage")
    K.True(not BattleBuddyScript.ActiveScript() or BattleBuddyScript.ActiveScript() == "", "the first team's script is still active")
end)

K.Test("Save keeps a leveling slot unless a pet was put there", function()
    K.Open()
    K.FillSlots(unpack(trio))
    local team = K.Team("With a leveling slot", trio)
    local pets, tags = team.pets, team.tags
    pets[3], tags[3] = 0, {}
    Teams.EditTeam(BattleBuddyDB, team.teamID, { pets = pets, tags = tags })
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, team.teamID)
    K.Later(Dialog.Close)
    Dialog.Open("save")
    K.Equal(0, Dialog.draft.pets[3], "the third slot")
    K.True(not Dialog.IsDirty(), "opening the dialog counts as a change")
    Dialog.Close()
    K.True(BattleBuddyLoadout.DropPet(3, K.Pet("Cat")), "the pet was not put in the slot")
    Dialog.Open("save")
    K.Equal(K.Pet("Cat"), Dialog.draft.pets[3], "the third slot after a drop")
end)

-- A reload forgets everything but the saved variables.
local function Reload()
    local remembered = BattleBuddyDB.loadedTeam
    BattleBuddyScript.SetLoadedTeam(nil, nil)
    BattleBuddyDB.loadedTeam, BattleBuddyLoadout.restored = remembered, nil
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
end

K.Test("the loaded team is still loaded after a reload", function()
    local team = Loaded("Stays loaded", trio, { script = "standby" })
    Reload()
    K.Equal(team.teamID, LoadedID(), "the loaded team")
    K.Equal("standby", BattleBuddyScript.ActiveScript(), "the active script")
    K.Sees(BattleBuddyWindow.frame.stage, "Stays loaded", "the stage")
    K.True(not BattleBuddyWindow.frame.stage.save:IsEnabled(), "the reload counts as a change")
end)

K.Test("a reload with other pets in the slots forgets the team", function()
    Loaded("Other pets", trio)
    C_PetJournal.SetPetLoadOutInfo(2, K.Pet("Cat"))
    Reload()
    K.Equal(nil, LoadedID(), "the loaded team")
    K.Equal(nil, BattleBuddyDB.loadedTeam, "the remembered team")
end)

K.Test("a battle counted while the record is edited is kept", function()
    local team = Loaded("Counting", trio, { winrecord = { wins = 5, losses = 1, draws = 0, pvp = { wins = 2 } } })
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID })
    Teams.EditTeam(BattleBuddyDB, team.teamID, { winrecord = { wins = 6, losses = 1, draws = 0, pvp = { wins = 3 } } })
    Dialog.draft.winrecord.losses = 4
    K.True(Dialog.Save(), "the team was not saved")
    local record = Saved(team).winrecord
    K.Equal(6, record.wins, "the wins")
    K.Equal(4, record.losses, "the losses")
    K.Equal(3, record.pvp.wins, "the wins against players")
end)

K.Test("saving keeps a new name the team got elsewhere", function()
    local team = Loaded("Before", trio)
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID })
    Teams.EditTeam(BattleBuddyDB, team.teamID, { name = "After" })
    local taken = K.Team("Before", { "Cat" })
    Dialog.draft.winrecord.wins = 3
    Dialog.frame.save:Click()
    K.Pump()
    K.True(not Dialog.frame:IsShown(), "the dialog asks about a name the player did not type")
    K.Equal("After", Saved(team).name, "the name")
    K.Equal(3, Saved(team).winrecord.wins, "the wins")
    K.True(Saved(taken), "the other team is gone")
end)

K.Test("a new team with the ID of a deleted one is not overwritten", function()
    local team = Loaded("Deleted", trio)
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID })
    Teams.DeleteTeam(BattleBuddyDB, team.teamID, true)
    local newcomer = K.Team("Newcomer", { "Cat" })
    K.Equal(team.teamID, newcomer.teamID, "the reused ID")
    Dialog.draft.winrecord.wins = 3
    Dialog.frame.save:Click()
    K.Pump()
    K.Equal("Newcomer", Saved(newcomer).name, "the new team's name")
    K.True(Teams.FindByName(BattleBuddyDB, "Deleted"), "the edited team is gone")
end)

K.Test("a deleted team's dialog asks before it replaces a loaded team of that name", function()
    local team = Loaded("Twice", trio)
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID })
    Teams.DeleteTeam(BattleBuddyDB, team.teamID, true)
    local newcomer = K.Team("Twice", trio, { notes = "Keep me" })
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, newcomer.teamID)
    Dialog.frame.save:Click()
    K.Pump()
    K.True(Dialog.frame.confirm:IsShown(), "nothing asks about the other team")
    K.Equal("Keep me", Saved(newcomer).notes, "the other team's notes")
end)

K.Test("a name the player did not edit raises no name warning", function()
    local team = Loaded("Former", trio)
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID })
    Teams.EditTeam(BattleBuddyDB, team.teamID, { name = "Current" })
    K.Team("Former", { "Cat" })
    K.Type(Dialog.frame.note, "Changed")
    K.True(not (Dialog.frame.feedback:GetText() or ""):find("exists", 1, true), "the dialog warns about the name")
end)

K.Test("Enter in a field explains why saving failed", function()
    local team = Loaded("Fails", trio)
    Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID })
    K.Stub(Teams, "EditTeam", function() return nil, "invalid_team" end)
    Dialog.frame.name:GetScript("OnEnterPressed")(Dialog.frame.name)
    K.Equal(Teams.Explain("invalid_team"), Dialog.frame.feedback:GetText(), "the feedback")
end)
