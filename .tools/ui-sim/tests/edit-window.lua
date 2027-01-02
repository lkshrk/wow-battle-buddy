local K = BBSim
local Dialog, Teams = BattleBuddySaveTeamDialog, BattleBuddyTeams
local trio = { "Mechanical Squirrel", "Anubisath Idol", "Iron Starlette" }

local function Edit(extra)
    K.Open("teams")
    K.Later(Dialog.Close)
    local team = K.Team("Edited", trio, extra)
    K.True(Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID }), "the window did not open")
    K.Pump()
    return Dialog.frame, team
end

local function Saved(team) return Teams.GetTeam(BattleBuddyDB, team.teamID) end

local function Save()
    Dialog.frame.save:Click()
    K.Pump()
    K.True(not Dialog.frame:IsShown(), "the window stayed open: " .. K.Texts(Dialog.frame))
end

K.Test("the edit window shows the whole team on one page", function()
    local frame = Edit({ notes = "Open with Peck", script = "standby", targets = { { npcID = 11, name = "Aki the Chosen" } },
        winrecord = { wins = 6, losses = 2, draws = 0, battles = 8, pvp = { wins = 2, losses = 1, draws = 0 } } })
    K.Equal(nil, frame.tabs, "the tabs")
    K.Equal("Edited", frame.name:GetText(), "the name")
    K.Equal("Open with Peck", frame.note:GetText(), "the note")
    K.Equal("standby", frame.scriptEditor:GetText(), "the script")
    K.Sees(frame, "PvE  4 won, 1 lost", "the record")
    K.Sees(frame, "PvP  2 won, 1 lost", "the record")
    K.Sees(frame, "Aki the Chosen", "the targets")
    K.Sees(frame, "The script has no errors.", "the script's state")
    for slot, name in ipairs(trio) do K.Equal(name, frame.columns[slot].name:GetText(), "pet " .. slot) end
    K.True(not K.Texts(frame):find("Preferences", 1, true), "the leveling rules are still there")
end)

K.Test("a note is edited and saved", function()
    local frame, team = Edit()
    K.Type(frame.note, "Swap at half health")
    Save()
    K.Equal("Swap at half health", Saved(team).notes, "the note")
end)

K.Test("a click on an ability chooses it", function()
    local frame, team = Edit()
    local cells = frame.columns[1].cells
    K.True(cells[1].picked and not cells[2].picked, "the chosen ability is not marked")
    cells[2]:Click()
    K.True(cells[2].picked and not cells[1].picked, "the click did not choose the other ability")
    Save()
    K.Equal(2, Saved(team).tags[1].abilities[1], "the saved choice")
end)

K.Test("a dropped pet replaces the one in its column", function()
    local frame, team = Edit()
    K.Later(ClearCursor)
    C_PetJournal.PickupPet(K.Pet("Cat"))
    frame.columns[2]:GetScript("OnReceiveDrag")(frame.columns[2])
    K.Equal("Cat", frame.columns[2].name:GetText(), "the second pet")
    K.Equal(nil, (GetCursorInfo()), "the cursor after the drop")
    Save()
    K.Equal(K.Pet("Cat"), Saved(team).pets[2], "the saved pet")
end)

K.Test("alternatives open inside their column", function()
    local frame, team = Edit()
    K.Later(ClearCursor)
    Dialog.SetPet(2, K.Pet("Clockwork Gnome"))
    Dialog.ChooseAbility(2, 1, 1)
    local column = frame.columns[2]
    column.find:Click()
    K.Pump()
    K.Sees(column, "Pets you own that fit here", "the column")
    local choice = column.choices[1]
    K.True(choice:IsShown(), "no alternative is listed")
    local id = choice.petID
    choice:Click()
    K.Pump()
    K.Equal(id, Dialog.draft.pets[2], "the chosen pet")
    K.True(not choice:IsShown(), "the list stayed open")
    Save()
    K.Equal(id, Saved(team).pets[2], "the saved pet")
end)

K.Test("a slot becomes a leveling or ignored slot and back", function()
    local frame, team = Edit()
    local column = frame.columns[3]
    column.leveling:Click()
    K.Equal(0, Dialog.draft.pets[3], "the slot")
    K.Sees(column, "Leveling slot", "the column")
    column.ignore:Click()
    K.Equal("ignored", Dialog.draft.pets[3], "the slot")
    column.fixed:Click()
    K.Equal(team.pets[3], Dialog.draft.pets[3], "the slot after going back")
end)

K.Test("targets are added from the current target and removed", function()
    K.Stub(BattleBuddyTargetDetection, "ForUnit", function() return { state = "unique", npcID = 11, key = 11, name = "Aki the Chosen" }, {} end)
    local frame, team = Edit({ targets = { { npcID = 68, name = "Stormwind Guard" } } })
    frame.add:Click()
    K.Equal(11, Dialog.draft.targets[2], "the added target")
    frame.targetRows[1].remove:Click()
    K.Equal(11, Dialog.draft.targets[1], "the target left")
    Save()
    K.Equal(1, #Saved(team).targets, "the saved targets")
end)

K.Test("script errors are shown while typing", function()
    local frame = Edit()
    K.Type(frame.scriptEditor, "nonsense(")
    K.Sees(frame, "Line 1:", "the script's state")
    K.Type(frame.scriptEditor, "standby")
    K.Sees(frame, "The script has no errors.", "the script's state")
end)

K.Test("a shared script is taken when it is pasted", function()
    local frame = Edit()
    K.Type(frame.scriptEditor, BattleBuddyScript.Export("standby", { name = "Shared" }))
    K.Equal("standby", Dialog.draft.script, "the script")
    K.Equal("standby", frame.scriptEditor:GetText(), "the editor")
end)

K.Test("saved leveling rules survive an edit", function()
    local frame, team = Edit({ preferences = { minXP = 10 } })
    K.Type(frame.note, "Changed")
    Save()
    K.Equal(10, Saved(team).preferences.minXP, "the rule")
end)

K.Test("everything in the edit window stays inside it", function()
    local frame = Edit()
    for _, part in ipairs({ frame.name, frame.group, frame.note, frame.columns[1], frame.columns[3], frame.scriptEditor, frame.add, frame.save }) do
        K.True(part:GetLeft() >= frame:GetLeft() and part:GetRight() <= frame:GetRight(), "a part leaves the window at the side")
        K.True(part:GetTop() <= frame:GetTop() and part:GetBottom() >= frame:GetBottom(), "a part leaves the window")
    end
end)

local Loadout = BattleBuddyLoadout

local function EditLoaded(change)
    K.Open("teams")
    K.Later(Dialog.Close)
    local team = K.Team("Loaded", trio)
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Pump()
    K.True(not Loadout.HasChanges(), "the loaded team already has changes")
    if change then change() end
    K.True(Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID }), "the window did not open")
    K.Pump()
    return Dialog.frame, team
end

local function IsLoaded(team) return select(3, Loadout.Loaded()) == team.teamID end

K.Test("a new kind of slot in the loaded team reaches the journal", function()
    local frame, team = EditLoaded()
    frame.columns[3].leveling:Click()
    Save()
    K.True(IsLoaded(team), "the team is no longer loaded")
    K.Equal(0, Loadout.Mark(3), "the mark in the journal")
    K.True(not Loadout.HasChanges(), "the journal reports unsaved changes")
    K.True(Dialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID }), "the window did not open again")
    Dialog.SetPet(3, K.Pet("Cat"))
    Save()
    K.Equal(nil, Loadout.Mark(3), "the mark after a fixed pet")
    K.Equal(K.Pet("Cat"), K.Slot(3), "the third slot")
    K.True(not Loadout.HasChanges(), "the journal reports unsaved changes after a fixed pet")
end)

K.Test("new pets and abilities of the loaded team go into the slots", function()
    local frame, team = EditLoaded()
    frame.columns[1].cells[2]:Click()
    local ability = frame.columns[1].cells[2].abilityID
    Dialog.SetPet(2, K.Pet("Cat"))
    Save()
    K.True(IsLoaded(team), "the team is no longer loaded")
    K.Equal(ability, (select(2, C_PetJournal.GetPetLoadOutInfo(1))), "the ability in the first slot")
    K.Equal(K.Pet("Cat"), K.Slot(2), "the second slot")
    K.True(not Loadout.HasChanges(), "the journal reports unsaved changes")
end)

K.Test("editing pets leaves unsaved slot changes alone and unloads the team", function()
    local _, team = EditLoaded(function() K.True(Loadout.DropPet(2, K.Pet("Cat")), "the slot did not change") end)
    Dialog.SetPet(1, K.Pet("Clockwork Gnome"))
    Save()
    K.Equal(K.Pet("Clockwork Gnome"), Saved(team).pets[1], "the saved pet")
    K.Equal(team.pets[1], K.Slot(1), "the first slot")
    K.Equal(K.Pet("Cat"), K.Slot(2), "the second slot")
    K.Equal(nil, (Loadout.Loaded()), "the loaded team")
end)

K.Test("editing a note keeps unsaved slot changes and the loaded team", function()
    local frame, team = EditLoaded(function() K.True(Loadout.DropPet(2, K.Pet("Cat")), "the slot did not change") end)
    K.Type(frame.note, "Changed")
    Save()
    K.True(IsLoaded(team) and Loadout.HasChanges(), "the slot changes were forgotten")
    K.Equal(K.Pet("Cat"), K.Slot(2), "the second slot")
end)

K.Test("a question covers the window and only replaces the team it names", function()
    local frame = Edit()
    local alpha, beta = K.Team("Alpha", trio), K.Team("Beta", trio)
    K.Type(frame.name, "Alpha")
    frame.save:Click()
    K.Sees(frame.confirm, "already called Alpha", "the question")
    local veil = frame.confirm.veil
    K.True(veil and veil:IsVisible() and veil:IsMouseEnabled(), "the window behind the question still takes clicks")
    K.True(veil:GetLeft() <= frame:GetLeft() + 1 and veil:GetRight() >= frame:GetRight() - 1, "the cover is too narrow")
    K.True(veil:GetFrameLevel() < frame.confirm:GetFrameLevel(), "the cover lies over the question")
    Dialog.SetField("name", "Beta")
    frame.confirm.overwrite:Click()
    K.True(Saved(alpha) and Saved(beta), "a team was deleted")
    K.True(frame.confirm:IsShown(), "nothing asks about the other team")
    K.Sees(frame.confirm, "already called Beta", "the second question")
    frame.confirm.overwrite:Click()
    K.True(Saved(alpha) and not Saved(beta), "the named team was not replaced")
end)

K.Test("a long note with line breaks stays whole", function()
    local long = ("word "):rep(300) .. "\nlast line"
    local frame, team = Edit({ notes = long })
    K.Equal(#long, #frame.note:GetText(), "the letters in the field")
    K.True(frame.note:IsMultiLine(), "the note has no room for a second line")
    K.Type(frame.note, long .. "!")
    Save()
    K.Equal(long .. "!", Saved(team).notes, "the saved note")
end)

K.Test("a pet can be dropped anywhere on a column", function()
    local frame = Edit()
    K.Later(ClearCursor)
    local column = frame.columns[2]
    local names = { "Cat", "Clockwork Gnome" }
    for index, part in ipairs({ column.cells[1], column.find, column.leveling, column.ignore }) do
        for turn, script in ipairs({ "OnReceiveDrag", "OnClick" }) do
            local name = names[turn]
            C_PetJournal.PickupPet(K.Pet(name))
            local handler = part:GetScript(script)
            K.True(handler, "part " .. index .. " has no " .. script)
            handler(part, "LeftButton")
            K.Equal(name, column.name:GetText(), "the pet after " .. script .. " on part " .. index)
            K.Equal(nil, (GetCursorInfo()), "the cursor after the drop")
        end
    end
end)

K.Test("a pet from another column swaps places with its abilities", function()
    local frame, team = Edit()
    frame.columns[1].cells[2]:Click()
    Dialog.SetPet(3, team.pets[1])
    K.Equal(trio[3], frame.columns[1].name:GetText(), "the first pet")
    K.Equal(trio[1], frame.columns[3].name:GetText(), "the third pet")
    K.True(frame.columns[3].cells[2].picked, "the ability stayed behind")
end)

K.Test("the mouse wheel reaches every target", function()
    local targets = {}
    for index = 1, 5 do targets[index] = { npcID = index, name = "Enemy " .. index } end
    local frame = Edit({ targets = targets })
    local wheel = frame.targets:GetScript("OnMouseWheel")
    for _ = 1, 9 do wheel(frame.targets, -1) end
    K.Equal("Enemy 5", frame.targetRows[3].name:GetText(), "the last row")
    frame.targetRows[3].remove:Click()
    K.Equal(4, #Dialog.draft.targets, "the targets left")
    K.Equal("Enemy 4", frame.targetRows[3].name:GetText(), "the last row after removing one")
end)

K.Test("a damaged shared script says so", function()
    local frame = Edit()
    K.Type(frame.scriptEditor, "# Pet Battle Scripts\n# Version: 1\n# (Script) : abc")
    K.Sees(frame, "This shared script is incomplete or damaged.", "the script's state")
    K.True(not Dialog.scriptValid, "the damaged script counts as valid")
end)

K.Test("pets changed during a pet battle go into the slots after it", function()
    local _, team = EditLoaded()
    local fighting = true
    K.Stub(C_PetBattles, "IsInBattle", function() return fighting end)
    Dialog.SetPet(2, K.Pet("Cat"))
    Save()
    K.True(IsLoaded(team), "the team was unloaded during the battle")
    K.Equal(team.pets[2] ~= nil and K.Pet(trio[2]), K.Slot(2), "the second slot during the battle")
    A_Admin.FireEvent("PET_BATTLE_CLOSE")
    K.Equal(K.Pet(trio[2]), K.Slot(2), "the second slot while the battle still closes")
    fighting = false
    K.Pump(1.5)
    K.True(IsLoaded(team), "the team was unloaded after the battle")
    K.Equal(K.Pet("Cat"), K.Slot(2), "the second slot after the battle")
    K.True(not Loadout.HasChanges(), "the journal reports unsaved changes")
end)

K.Test("no greyed-out button lies in the way of a dropped pet", function()
    local frame = Edit()
    K.Stub(Dialog, "FixedPet", function() end)
    local column = frame.columns[2]
    for mark, button in pairs({ [0] = column.leveling, ignored = column.ignore }) do
        Dialog.SetMark(2, mark)
        for _, part in ipairs({ column.leveling, column.ignore, column.fixed }) do
            K.True(not part:IsVisible() or part:IsEnabled(), "a greyed-out button is in the way")
        end
        K.True(not button:IsShown(), "the button for the chosen kind is still there")
    end
end)

K.Test("replacing the loaded team leaves no team loaded", function()
    local _, beta = EditLoaded()
    Dialog.Close()
    local alpha = K.Team("Alpha", { "Cat" })
    K.True(Dialog.Open("save", { store = BattleBuddyDB, teamID = alpha.teamID }), "the window did not open")
    K.Type(Dialog.frame.name, beta.name)
    Dialog.frame.save:Click()
    Dialog.frame.confirm.overwrite:Click()
    K.Pump()
    K.True(not Saved(beta) and Saved(alpha), "the wrong team was replaced")
    K.Equal(nil, (Loadout.Loaded()), "the loaded team")
    K.Equal(nil, BattleBuddyDB.loadedTeam, "the team to bring back after a reload")
end)

K.Test("the mouse wheel reaches every alternative", function()
    local frame = Edit()
    local column = frame.columns[2]
    column.find:Click()
    local found = {}
    for index, name in ipairs({ "Cat", "Bombay Cat", "Clockwork Gnome", "Lil' Ragnaros", "Xu-Fu, Cub of Xuen" }) do
        found[index] = { pet = { petID = K.Pet(name) } }
    end
    K.Stub(BattleBuddyAlternatives, "Describe", function() return "" end)
    Dialog.found = found
    for _ = 1, 9 do column.list:GetScript("OnMouseWheel")(column.list, -1) end
    K.Equal(found[5].pet.petID, column.choices[3].petID, "the last row")
    column.choices[3]:Click()
    K.Equal(found[5].pet.petID, Dialog.draft.pets[2], "the chosen pet")
end)

K.Test("pets changed while saving from the slots go into the slots too", function()
    EditLoaded(function() K.True(Loadout.DropPet(2, K.Pet("Cat")), "the slot did not change") end)
    Dialog.Close()
    local team = Loadout.Loaded()
    K.True(Loadout.OpenSaveTeam("save"), "the window did not open")
    Dialog.SetPet(1, K.Pet("Clockwork Gnome"))
    Dialog.frame.save:Click()
    Dialog.frame.confirm.overwrite:Click()
    K.Pump()
    K.Equal(K.Pet("Clockwork Gnome"), Saved(team).pets[1], "the saved first pet")
    K.Equal(K.Pet("Clockwork Gnome"), K.Slot(1), "the first slot")
    K.Equal(K.Pet("Cat"), K.Slot(2), "the second slot")
    K.Equal(team.teamID, select(3, Loadout.Loaded()), "the loaded team")
    K.True(not Loadout.HasChanges(), "the journal reports unsaved changes")
end)

K.Test("pets changed while queued go into the slots after leaving the queue", function()
    local _, team = EditLoaded()
    local queue = "queued"
    K.Stub(C_PetBattles, "GetPVPMatchmakingInfo", function() return queue end)
    Dialog.SetPet(2, K.Pet("Cat"))
    Save()
    K.True(IsLoaded(team), "the team was unloaded in the queue")
    K.Equal(K.Pet(trio[2]), K.Slot(2), "the second slot in the queue")
    queue = nil
    A_Admin.FireEvent("PET_BATTLE_QUEUE_STATUS")
    K.Pump()
    K.True(IsLoaded(team), "the team was unloaded after the queue")
    K.Equal(K.Pet("Cat"), K.Slot(2), "the second slot after the queue")
end)

K.Test("the slots wait for a journal that unlocks after the battle", function()
    local _, team = EditLoaded()
    local fighting, unlocked = true, true
    K.Stub(C_PetBattles, "IsInBattle", function() return fighting end)
    K.Stub(C_PetJournal, "IsJournalUnlocked", function() return unlocked end)
    Dialog.SetPet(2, K.Pet("Cat"))
    Save()
    fighting, unlocked = false, false
    A_Admin.FireEvent("PET_BATTLE_CLOSE")
    K.Pump(1.5)
    K.True(IsLoaded(team), "the team was unloaded while the journal was locked")
    unlocked = true
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
    K.Equal(K.Pet("Cat"), K.Slot(2), "the second slot")
end)

K.Test("unsaved slot changes unload an edited team only after the battle", function()
    local _, team = EditLoaded(function() K.True(Loadout.DropPet(2, K.Pet("Cat")), "the slot did not change") end)
    local fighting = true
    K.Stub(C_PetBattles, "IsInBattle", function() return fighting end)
    Dialog.SetPet(1, K.Pet("Clockwork Gnome"))
    Save()
    K.True(IsLoaded(team), "the team was unloaded during the battle")
    fighting = false
    A_Admin.FireEvent("PET_BATTLE_CLOSE")
    K.Pump(1.5)
    K.Equal(nil, (Loadout.Loaded()), "the loaded team after the battle")
    K.Equal(K.Pet("Cat"), K.Slot(2), "the unsaved second slot")
    K.Equal(team.pets[1], K.Slot(1), "the first slot")
end)

K.Test("a drop that also counts as a click does not press the button", function()
    local frame = Edit()
    K.Later(ClearCursor)
    K.Stub(_G, "GetTime", function() return 100 end)
    local column = frame.columns[2]
    for _, part in ipairs({ column.ignore, column.leveling, column.cells[2] }) do
        C_PetJournal.PickupPet(K.Pet("Cat"))
        part:GetScript("OnReceiveDrag")(part)
        part:GetScript("OnClick")(part, "LeftButton")
        K.Equal(K.Pet("Cat"), Dialog.draft.pets[2], "the pet after a drop")
    end
    K.True((Dialog.draft.tags[2].abilities or {})[1] ~= 2, "the drop also chose an ability")
end)
