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
