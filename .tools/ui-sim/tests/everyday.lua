local K = BBSim
local Teams = BattleBuddyTeams

local function Entry(list, label)
    for _, entry in ipairs(list) do if entry.label == label then return entry end end
    error("no menu entry " .. label, 2)
end

local function TextDialog()
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if child.accept and child.edit and child:IsShown() then return child end
    end
end

local function Rename(team)
    local callbacks = { refresh = BattleBuddyTeamsPanel.Refresh }
    Entry(BattleBuddyTeamMenus.TeamEntries(BattleBuddyDB, team.teamID, callbacks), "Rename Team").action()
    K.Later(function() if TextDialog() then TextDialog():Hide() end end)
    return TextDialog()
end

K.Test("a closed window reads no pets", function()
    K.Open()
    K.CloseJournal()
    local reads = 0
    local read = BattleBuddyCompatibility.ReadPetCollection
    K.Stub(BattleBuddyCompatibility, "ReadPetCollection", function(...) reads = reads + 1; return read(...) end)
    for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "COMPANION_UPDATE", "PLAYER_REGEN_ENABLED" }) do
        A_Admin.FireEvent(event)
        K.Pump()
    end
    K.Equal(0, reads, "collection reads while closed")
    K.Open()
    K.True(reads > 0, "opening the window read nothing")
end)

K.Test("a menu stays open when the journal updates", function()
    K.Open()
    K.Team("With a menu", { "Cat" })
    K.Button(BattleBuddyTeamsPanel.frame.top, "All")
    BattleBuddyTeamsPanel.frame.menu:Click()
    K.Pump()
    K.True(Menu.GetManager():GetOpenMenu(), "the menu did not open")
    K.Later(function() Menu.GetManager():CloseMenus() end)
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
    K.True(Menu.GetManager():GetOpenMenu(), "the update closed the menu")
end)

K.Test("Enter accepts a new team name, a used one is explained", function()
    K.Open()
    local team = K.Team("Old name", { "Cat" })
    K.Team("Taken", { "Cat" })
    local dialog = Rename(team)
    dialog.edit:SetText("Taken")
    dialog.edit:GetScript("OnEnterPressed")(dialog.edit)
    K.Sees(dialog, "Another team already has this name.", "the dialog")
    dialog.edit:SetText("New name")
    dialog.edit:GetScript("OnEnterPressed")(dialog.edit)
    K.True(not dialog:IsShown(), "Enter left the dialog open")
    K.Equal("New name", Teams.GetTeam(BattleBuddyDB, team.teamID).name, "the name")
end)

K.Test("Escape closes the small dialogs and the load prompt", function()
    K.Open()
    local team = K.Team("Escape", { "Cat" })
    local dialog = Rename(team)
    CloseSpecialWindows()
    K.True(not dialog:IsShown(), "the text dialog stayed")
    Teams.AttachTarget(BattleBuddyDB, team.teamID, { npcID = 11, name = "Aki the Chosen" })
    local edit = BattleBuddyTeamDialogs.EditTarget(BattleBuddyDB, 11, "Aki the Chosen")
    K.True(edit:IsShown(), "Edit Target did not open")
    CloseSpecialWindows()
    K.True(not edit:IsShown(), "Edit Target stayed")
    SlashCmdList.BATTLEBUDDY("dev on")
    K.Later(function() SlashCmdList.BATTLEBUDDY("dev off") end)
    SlashCmdList.BATTLEBUDDY("dev autoload-prompt")
    K.True(BattleBuddyAutoLoad.prompt, "the prompt did not open")
    CloseSpecialWindows()
    K.True(not BattleBuddyAutoLoad.frame:IsShown() and not BattleBuddyAutoLoad.prompt, "the prompt stayed")
end)

K.Test("a team's portraits belong to its row", function()
    K.Open()
    local team = K.Team("Portraits", { "Cat" })
    local other = K.Team("Under it", { "Bombay Cat" })
    local row = K.TeamRow("Under it")
    for index, portrait in ipairs(row.petButtons) do
        K.True(not portrait:IsMouseClickEnabled(), "portrait " .. index .. " takes the clicks")
    end
    local dragged = K.TeamRow("Portraits")
    dragged:GetScript("OnDragStart")(dragged)
    row = K.TeamRow("Under it")
    row:GetScript("OnEnter")(row)
    row:GetScript("OnLeave")(row)
    row.petButtons[1]:GetScript("OnEnter")(row.petButtons[1])
    K.True(BattleBuddyTeamsPanel.DraggedTeam(), "nothing is being dragged")
    K.Equal(row, BattleBuddyTeamsPanel.DropTarget(), "the row under the mouse")
    BattleBuddyTeamsPanel.DragOut(row)
    row.options:GetScript("OnEnter")(row.options)
    K.Equal(row, BattleBuddyTeamsPanel.DropTarget(), "the row under its menu button")
    BattleBuddyTeamsPanel.frame.scrollBox:GetScript("OnMouseUp")(BattleBuddyTeamsPanel.frame.scrollBox, "RightButton")
    K.True(team and other and not BattleBuddyTeamsPanel.DraggedTeam(), "the drag did not end")
end)

K.Test("half a number in a stat box keeps the list", function()
    K.Open()
    local list = BattleBuddyPetList
    K.Later(function() K.Type(list.frame.ranges.power, "") end)
    local all = #list.results
    K.Type(list.frame.ranges.power, ">")
    K.Equal(all, #list.results, "pets after typing >")
    K.Type(list.frame.ranges.power, ">99999")
    K.Equal(0, #list.results, "pets after a whole number")
end)

K.Test("a locked slot is left out and the rest of the team loads", function()
    K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Iron Starlette")
    local team = K.Team("Two slots", { "Cat", "Bombay Cat", "Clockwork Gnome" })
    local read = C_PetJournal.GetPetLoadOutInfo
    K.Stub(C_PetJournal, "GetPetLoadOutInfo", function(slot)
        local id, a, b, c, locked = read(slot)
        return id, a, b, c, slot == 3 or locked
    end)
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load: " .. tostring(BattleBuddyTeamsPanel.message))
    K.Equal(K.Pet("Cat"), K.Slot(1), "the first slot")
    K.Equal(K.Pet("Bombay Cat"), K.Slot(2), "the second slot")
    K.Equal(team.teamID, select(2, BattleBuddyScript.LoadedTeam()), "the loaded team")
    K.True(BattleBuddyTeamsPanel.message:find("slot 3", 1, true), "nothing says that slot 3 is locked")
end)

local function Lock(from)
    local read = C_PetJournal.GetPetLoadOutInfo
    K.Stub(C_PetJournal, "GetPetLoadOutInfo", function(slot)
        if slot >= from then return nil, nil, nil, nil, true end
        return read(slot)
    end)
end

K.Test("saving a team keeps the pet of a locked slot", function()
    K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Iron Starlette")
    local team = K.Team("Third slot locked", { "Cat", "Bombay Cat", "Clockwork Gnome" })
    Lock(3)
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    K.Later(BattleBuddySaveTeamDialog.Close)
    BattleBuddySaveTeamDialog.Open("save")
    K.Equal(K.Pet("Clockwork Gnome"), BattleBuddySaveTeamDialog.draft.pets[3], "the third pet")
end)

K.Test("a team does not load when all its slots are locked", function()
    K.Open()
    BattleBuddyScript.SetLoadedTeam(nil, nil)
    local team = K.Team("All locked", { "Cat", "Bombay Cat", "Clockwork Gnome" })
    Lock(1)
    K.True(not BattleBuddyTeamsPanel.Load(team.teamID), "the load counts as done")
    K.Equal(nil, select(2, BattleBuddyScript.LoadedTeam()), "the loaded team")
    K.True(BattleBuddyTeamsPanel.message:find("Not unlocked yet", 1, true), "nothing says why")
end)

K.Test("the loaded team's name follows a rename on the other tabs", function()
    K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Iron Starlette")
    local team = K.Team("Old strip", { "Mechanical Squirrel", "Anubisath Idol", "Iron Starlette" })
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, team.teamID)
    BattleBuddyWindow.SelectView("queue")
    local dialog = Rename(team)
    dialog.edit:SetText("New strip")
    dialog.edit:GetScript("OnEnterPressed")(dialog.edit)
    K.Pump()
    K.Sees(BattleBuddyWindow.frame.team, "New strip", "the team strip")
end)

K.Test("other filters work while a stat box holds half a number", function()
    K.Open()
    local list = BattleBuddyPetList
    K.Later(function() K.Type(list.frame.search, ""); K.Type(list.frame.ranges.power, "") end)
    local all = #list.results
    K.Type(list.frame.ranges.power, ">")
    K.Type(list.frame.search, "squirrel")
    K.True(#list.results < all, "the search changed nothing")
end)
