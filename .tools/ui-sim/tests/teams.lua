local K = BBSim

local function Teams() return BattleBuddyTeams.ListTeams(BattleBuddyDB) end

local function Named(name)
    for _, team in ipairs(Teams()) do
        if team.name == name then return team end
    end
end

local function SaveDialog()
    local frame = BattleBuddySaveTeamDialog.frame
    K.True(frame and frame:IsVisible(), "the Save Team dialog is not open")
    return frame
end

--- The import, export, rename and delete dialog.
local function TextDialog()
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if child.accept and child.edit and child:IsShown() then return child end
    end
    error("no text dialog is open", 2)
end

local function Accept(text)
    local dialog = TextDialog()
    if text then dialog.edit:SetText(text) end
    dialog.accept:Click()
    K.Pump()
end

local function Open()
    local frame = K.Open("teams")
    K.Later(function()
        BattleBuddySaveTeamDialog.Close()
        for _, child in ipairs({ UIParent:GetChildren() }) do
            if child.accept and child.edit then child:Hide() end
        end
        Menu.GetManager():CloseMenus()
        BattleBuddyTeamsPanel.frame.search:SetText("")
        K.ForgetTeams()
    end)
    return frame
end

local function MenuOf(name, choice)
    local row = K.TeamRow(name)
    K.True(row, "no row for " .. name)
    row:Click("RightButton")
    K.Pump()
    K.Choose(choice)
end

K.Test("Save As stores the loaded pets as a team and lists it", function()
    local frame = Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Cat")
    frame.stage.saveAs:Click()
    K.Pump()
    local dialog = SaveDialog()
    K.Type(dialog.name, "Sim Team")
    dialog.save:Click()
    K.Pump()
    K.True(not dialog:IsShown(), "the dialog stayed open")
    local team = Named("Sim Team")
    K.True(team, "no team was saved")
    for slot = 1, 3 do K.Equal(K.Slot(slot), team.pets[slot], "pet " .. slot) end
    local row = K.TeamRow("Sim Team")
    K.True(row and row:IsVisible(), "the team is not listed")
    K.True(row.pets[1].texture:GetTexture(), "the row shows no pet icons")
    K.True(row:GetLeft() >= frame.panel:GetLeft() and row:GetRight() <= frame.panel:GetRight(), "the row leaves the panel")
end)

K.Test("clicking a team loads it, Save stores the changed loadout", function()
    local frame = Open()
    local team = K.Team("Loader", { "Iron Starlette", "Clockwork Gnome", "Cat" })
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Bombay Cat")
    K.True(not frame.stage.save:IsEnabled(), "Save is offered with no team loaded")
    K.TeamRow("Loader"):Click()
    K.Pump()
    K.Equal(team.pets[1], K.Slot(1), "the first slot")
    K.Equal(team.pets[2], K.Slot(2), "the second slot")
    K.Equal(team.pets[3], K.Slot(3), "the third slot")
    K.Sees(frame.stage, "Loader", "the stage")
    K.FillSlots("Mechanical Squirrel")
    K.True(frame.stage.save:IsEnabled(), "Save is not offered")
    frame.stage.save:Click()
    K.Pump()
    local dialog = SaveDialog()
    dialog.save:Click()
    K.Pump()
    K.True(dialog.confirm:IsShown(), "saving a changed loadout did not ask")
    dialog.confirm.overwrite:Click()
    K.Pump()
    K.Equal(K.Pet("Mechanical Squirrel"), Named("Loader").pets[1], "the stored first pet")
end)

K.Test("a taken name asks before overwriting and can keep both", function()
    local frame = Open()
    K.Team("Taken", { "Cat" })
    K.FillSlots("Iron Starlette")
    frame.stage.saveAs:Click()
    K.Pump()
    local dialog = SaveDialog()
    K.Type(dialog.name, "Taken")
    K.Sees(dialog, "A team with this name exists.", "the dialog")
    dialog.save:Click()
    K.Pump()
    K.True(dialog.confirm:IsShown(), "no question about the taken name")
    dialog.confirm.copy:Click()
    K.Pump()
    K.Equal(2, #Teams(), "teams after keeping both")
    K.Equal(K.Pet("Cat"), Named("Taken").pets[1], "the first team's pet")
end)

K.Test("the dialog stores targets, preferences, wins and a script", function()
    local frame = Open()
    K.FillSlots("Mechanical Squirrel")
    frame.stage.saveAs:Click()
    K.Pump()
    local dialog = SaveDialog()
    K.Type(dialog.name, "Full")

    dialog.tabs.Targets:Click()
    local draft = BattleBuddySaveTeamDialog.draft
    for wanted = 1, 2 do
        dialog.add:Click()
        for _, row in ipairs(dialog.targetRows) do
            if #draft.targets < wanted and row:IsShown() and row:IsEnabled() then
                row:Click()
                K.Pump()
                if #draft.targets < wanted then
                    -- A header folds its group and a second click unfolds it; a chosen target closes the picker.
                    if BattleBuddySaveTeamDialog.picking then row:Click() else dialog.add:Click() end
                end
            end
        end
        K.Equal(wanted, #draft.targets, "targets added")
    end
    K.True(not BattleBuddySaveTeamDialog.picking, "choosing a target left the picker open")
    dialog.add:Click()
    dialog.pickerCancel:Click()
    local first = draft.targets[1]
    dialog.targetRows[1]:Click()
    dialog.down:Click()
    K.Equal(first, draft.targets[2], "the moved target")
    dialog.up:Click()
    dialog.delete:Click()
    K.Equal(1, #draft.targets, "targets after Delete")

    dialog.tabs.Preferences:Click()
    K.Type(dialog.preferences.minXP, "10")
    K.Type(dialog.preferences.maxXP, "5")
    K.True(not dialog.save:IsEnabled(), "Save accepts a minimum above the maximum")
    K.Type(dialog.preferences.maxXP, "20")
    dialog.allow:Click()
    dialog.types[3]:Click()

    dialog.tabs.Wins:Click()
    K.Type(dialog.wins.wins, "3")
    K.Type(dialog.wins.losses, "1")
    K.Sees(dialog, "Win Rate: 75.0%", "the wins tab")

    dialog.tabs.Script:Click()
    K.Type(dialog.scriptEditor, "nonsense(")
    dialog.scriptValidate:Click()
    K.Sees(dialog, "Line 1:", "the script tab")
    K.Type(dialog.scriptEditor, "standby")
    dialog.scriptValidate:Click()
    K.Sees(dialog, "Script is valid.", "the script tab")
    dialog.scriptExport:Click()
    K.True(dialog.scriptShare:GetText() ~= "", "no share string")
    dialog.scriptBack:Click()

    dialog.save:Click()
    K.Pump()
    local team = Named("Full")
    K.True(team, "the team was not saved: " .. K.Texts(dialog))
    K.Equal(10, team.preferences.minXP, "minimum level")
    K.Equal(true, team.preferences.allowMM, "allow Magic or Mechanical")
    K.Equal(3, team.preferences.expectedDD, "expected damage")
    K.Equal(20, team.preferences.maxXP, "maximum level")
    K.Equal(3, team.winrecord.wins, "wins")
    K.Equal(1, team.winrecord.losses, "losses")
    K.Equal("standby", team.script, "the script")
    K.Equal(1, #team.targets, "stored targets")

    local row = K.TeamRow("Full")
    K.Sees(row, "PvE 3-1", "the team's row")
    K.True(row.script:IsShown() and row.target:IsShown(), "the row marks neither script nor target")
    MenuOf("Full", "Edit")
    SaveDialog().tabs.Team:Click()
    SaveDialog().cancel:Click()
    K.True(not dialog:IsShown(), "Cancel left the dialog open")
end)

K.Test("the teams search shows matching teams only", function()
    Open()
    K.Team("Alpha", { "Cat" })
    K.Team("Beta", { "Iron Starlette" })
    local search = BattleBuddyTeamsPanel.frame.search
    K.Type(search, "alp")
    K.True(K.TeamRow("Alpha", false), "Alpha is not found")
    K.True(not K.TeamRow("Beta", false), "Beta passed the search")
    K.Type(search, "starlette")
    K.True(K.TeamRow("Beta", false), "a pet name does not find its team")
    K.Type(search, "")
end)

local function Labels(entries)
    local labels = {}
    for _, entry in ipairs(entries) do if entry.label then labels[#labels + 1] = entry.label end end
    return table.concat(labels, ", ")
end

local function Entry(name, label)
    for _, entry in ipairs(BattleBuddyTeamMenus.TeamEntries(BattleBuddyDB, Named(name).teamID, { refresh = BattleBuddyTeamsPanel.Refresh })) do
        if entry.label == label then return entry end
    end
    error("no entry " .. label, 2)
end

K.Test("the team menu holds seven entries", function()
    Open()
    local team = K.Team("Plain", { "Cat" })
    local function Team(loaded) return Labels(BattleBuddyTeamMenus.TeamEntries(BattleBuddyDB, team.teamID, { loadedTeamID = loaded })) end
    K.Equal("Load, Edit, Target, Move to group, Export, Duplicate, Delete", Team(), "the entries")
    K.Equal("Unload, Edit, Target, Move to group, Export, Duplicate, Delete", Team(team.teamID), "the loaded team's entries")
    MenuOf("Plain", "Edit")
    K.True(SaveDialog(), "Edit opened nothing")
    BattleBuddySaveTeamDialog.Close()
    Entry("Plain", "Move to group").children[1].action()
    K.Equal(true, Named("Plain").favorite, "a favorite")
    K.True(K.TeamRow("Plain", "Favorite Teams"), "the team is not among the favorites")
    MenuOf("Plain", "Duplicate")
    K.Equal(2, #Teams(), "teams after Duplicate")
    MenuOf("Plain", "Delete")
    Accept()
    K.True(not Named("Plain"), "the team was not deleted")
    K.Equal(1, #Teams(), "teams after Delete")
end)

K.Test("Load in the team menu loads, Unload forgets", function()
    Open()
    K.Team("By menu", { "Iron Starlette" })
    K.FillSlots("Cat")
    MenuOf("By menu", "Load")
    K.Equal(K.Pet("Iron Starlette"), K.Slot(1), "the first slot")
    MenuOf("By menu", "Unload")
    K.Equal(nil, (BattleBuddyLoadout.Loaded()), "the loaded team")
end)

K.Test("a team without a target opens its targets", function()
    Open()
    K.Team("Aimless", { "Cat" })
    MenuOf("Aimless", "Target")
    K.True(SaveDialog(), "nothing opened")
    K.Equal("Targets", BattleBuddySaveTeamDialog.tab, "the tab")
end)

K.Test("the group and Teams menus hold only what works", function()
    Open()
    local group = BattleBuddyTeams.CreateGroup(BattleBuddyDB, { name = "Own" })
    K.Later(function() BattleBuddyTeams.DeleteGroup(BattleBuddyDB, group.groupID, true) end)
    K.Equal("Edit, Sort, Show as side tab, Export, Import into this group, Delete group",
        Labels(BattleBuddyTeamMenus.GroupEntries(BattleBuddyDB, group.groupID, {})), "an empty group")
    K.Equal("Export, Import into this group", Labels(BattleBuddyTeamMenus.GroupEntries(BattleBuddyDB, "group:none", {})), "Ungrouped")
    K.Equal("Import teams, New group, Move several teams, Back up all teams, Expand all groups",
        Labels(BattleBuddyTeamMenus.TeamsEntries(BattleBuddyDB, { toggleAll = function() end })), "the Teams menu")
end)

K.Test("a team row shows note, marks and both records", function()
    Open()
    K.Team("Rich", { "Cat", "Iron Starlette" }, { notes = "Open with Peck\nthen swap", script = "standby",
        targets = { { npcID = 11, name = "Trainer" } },
        winrecord = { wins = 6, losses = 2, draws = 1, battles = 9, pvp = { wins = 2, losses = 1, draws = 0 } } })
    K.Team("Bare", { "Cat" })
    local row = K.TeamRow("Rich")
    K.Equal("Open with Peck then swap", row.subtitle:GetText(), "the note")
    K.Equal("PvE 4-1-1", row.pve:GetText(), "the record against the game")
    K.Equal("PvP 2-1", row.pvp:GetText(), "the record against players")
    K.True(row.target:IsShown() and row.script:IsShown(), "the marks are missing")
    K.True(not row.options, "the cog is still there")
    row:GetScript("OnEnter")(row)
    K.Sees(GameTooltip, "Target: Trainer", "the tooltip")
    K.Sees(GameTooltip, "Cat, Iron Starlette", "the pet names in the tooltip")
    row:GetScript("OnLeave")(row)
    local bare = K.TeamRow("Bare")
    K.True(not bare.target:IsShown() and not bare.script:IsShown() and not bare.subtitle:IsShown(), "a bare team is marked")
    K.Equal("", bare.pve:GetText() or "", "the record of a team that never fought")
end)

K.Test("empty and ignored slots show no portrait", function()
    Open()
    local team = K.Team("Gaps", { "Cat" })
    team.pets[2], team.pets[3] = "empty", "ignored"
    BattleBuddyTeamsPanel.BindRow(K.TeamRow("Gaps"), { kind = "team", team = team, teamID = team.teamID })
    local faces = K.TeamRow("Gaps").pets
    K.True(faces[1]:IsShown(), "the pet's portrait is missing")
    K.True(not faces[2]:IsShown(), "an empty slot shows a portrait")
    K.True(not faces[3]:IsShown(), "an ignored slot shows a portrait")
end)

K.Test("the Teams menu says why groups cannot fold during a search", function()
    Open()
    local entries = BattleBuddyTeamMenus.TeamsEntries(BattleBuddyDB, { toggleAll = function() end, searching = true })
    K.Equal("Clear the search first.", entries[#entries].disabled, "the reason")
    entries = BattleBuddyTeamMenus.TeamsEntries(BattleBuddyDB, { toggleAll = function() end })
    K.Equal(nil, entries[#entries].disabled, "the reason without a search")
end)

K.Test("a click on a team asks before it drops unsaved changes", function()
    Open()
    K.Team("First", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    K.Team("Next", { "Anubisath Idol" })
    K.Later(function() StaticPopup_Hide("BATTLEBUDDY_UNSAVED_SLOTS") end)
    K.TeamRow("First"):Click()
    K.Pump()
    K.FillSlots("Bombay Cat")
    K.TeamRow("Next"):Click()
    K.Pump()
    K.Equal(K.Pet("Bombay Cat"), K.Slot(1), "the first slot before the answer")
    local _, popup = StaticPopup_Visible("BATTLEBUDDY_UNSAVED_SLOTS")
    K.True(popup, "nothing asks")
    K.Button(popup, "Load anyway"):Click()
    K.Pump()
    K.Equal(K.Pet("Anubisath Idol"), K.Slot(1), "the first slot after the answer")
end)

K.Test("search and menu line up with those of the pets", function()
    local frame = Open()
    local teams, pets = BattleBuddyTeamsPanel.frame, BattleBuddyPetList.frame
    local toggle = BattleBuddyPetFilters.frame.toggle
    local function Round(value) return math.floor(value + 0.5) end
    K.Equal(Round(toggle:GetWidth()), Round(teams.menu:GetWidth()), "the button's width")
    K.Equal(Round(toggle:GetTop()), Round(teams.menu:GetTop()), "the button's top")
    K.Equal(Round(pets.search:GetTop()), Round(teams.search:GetTop()), "the search's top")
    K.Equal(Round(toggle:GetLeft() - frame.pets:GetLeft()), Round(teams.menu:GetLeft() - frame.shelf:GetLeft()), "the button's place")
end)

K.Test("the menus create and delete a group", function()
    Open()
    local panel = BattleBuddyTeamsPanel.frame
    panel.menu:OpenMenu()
    K.Pump()
    K.Choose("New group")
    Accept("Sim group")
    local row = K.TeamRow("Sim group", false)
    K.True(row, "the group is not listed")
    row:Click("RightButton")
    K.Pump()
    K.Choose("Delete group")
    Accept()
    K.True(not K.TeamRow("Sim group", false), "the group stayed")
    panel.menu:OpenMenu()
    K.Pump()
    K.Choose("Expand all groups")
    K.True(#K.Rows(panel.scrollBox) >= 4, "the groups did not open")
end)

K.Test("exported teams come back through the Teams menu", function()
    Open()
    K.Team("Round trip", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    K.Team("Second", { "Anubisath Idol" })
    BattleBuddyTeamsPanel.frame.menu:OpenMenu()
    K.Pump()
    K.Choose("Back up all teams")
    local backup = TextDialog().edit:GetText()
    K.True(backup:find("Round trip", 1, true), "the backup lacks the team")
    TextDialog():Hide()
    K.ForgetTeams()
    BattleBuddyTeamsPanel.frame.menu:OpenMenu()
    K.Pump()
    K.Choose("Import teams")
    Accept(backup)
    K.Equal("Import 2 teams", TextDialog().accept:GetText(), "the button after the preview")
    Accept()
    K.True(Named("Round trip") and Named("Second"), "the teams did not come back")
    local species = C_PetJournal.GetPetInfoByPetID(K.Pet("Iron Starlette"))
    K.Equal(species, Named("Round trip").tags[2].speciesID, "the second pet's species")

    local names = {}
    for i, group in ipairs(BattleBuddyTeams.ListGroups(BattleBuddyDB)) do names[i] = group.name end
    K.Equal("Favorite Teams, Ungrouped Teams", table.concat(names, ", "), "the groups after the restore")
    K.FillSlots("Mechanical Squirrel")
    BattleBuddyTeamsPanel.message = nil
    K.TeamRow("Round trip"):Click()
    K.Pump()
    K.Equal("", BattleBuddyTeamsPanel.message, "the panel's message after loading")
    for slot = 1, 3 do
        local wanted = Named("Round trip").tags[slot].speciesID
        K.Equal(wanted, (C_PetJournal.GetPetInfoByPetID(K.Slot(slot))), "the species in slot " .. slot)
    end
end)


K.Test("a pasted team loads without being saved", function()
    Open()
    local team = K.Team("Borrowed", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    local text = BattleBuddyTeamStrings.ExportTeam(BattleBuddyDB, team.teamID)
    K.ForgetTeams()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Bombay Cat")
    BattleBuddyTeamsPanel.frame.menu:OpenMenu()
    K.Pump()
    K.Choose("Import teams")
    local dialog = TextDialog()
    dialog.load:Click()
    K.True(dialog:IsShown() and dialog.error:GetText() ~= "", "an empty paste was loaded")
    dialog.edit:SetText(text)
    dialog.load:Click()
    K.Pump()
    K.True(not dialog:IsShown(), "the dialog stayed open: " .. tostring(dialog.error:GetText()))
    K.Equal(0, #Teams(), "saved teams")
    K.Equal(K.Pet("Cat"), K.Slot(1), "the first slot")
    K.Equal(K.Pet("Clockwork Gnome"), K.Slot(3), "the third slot")
end)

K.Test("exports leave out notes on request and name the pets", function()
    Open()
    K.Team("Shared", { "Cat" }, { notes = "Private words", preferences = { minXP = 5 } })
    K.Later(function()
        BattleBuddyConfig.SetSetting("exportIncludeNotes", true)
    end)
    local row = K.TeamRow("Shared")
    for _, entry in ipairs(BattleBuddyTeamMenus.TeamEntries(BattleBuddyDB, row.data.teamID, {})) do
        if entry.label == "Export" then entry.children[2].action() end
    end
    local dialog = TextDialog()
    K.True(dialog.edit:GetText():find("1. Cat", 1, true), dialog.edit:GetText())
    K.True(dialog.edit:GetText():find("Private words", 1, true), "the notes are missing")
    K.True(dialog.options.notes:IsShown() and dialog.options.notes:GetChecked(), "the notes box is not ticked")
    K.True(not dialog.load:IsShown(), "an export offers Load")
    dialog.options.notes:Click()
    K.True(not dialog.edit:GetText():find("Private words", 1, true), "the notes are still there")
    K.True(not dialog.options.notes:GetChecked() and dialog.options.preferences:GetChecked(), "the wrong box changed")
end)

K.Test("an import can replace the teams it names", function()
    Open()
    K.Team("One", { "Cat" })
    K.Team("Two", { "Cat" })
    local backup = BattleBuddyTeamStrings.ExportBackup(BattleBuddyDB)
    for _, team in ipairs(Teams()) do BattleBuddyTeams.EditTeam(BattleBuddyDB, team.teamID, { notes = "changed" }) end
    for _, choice in ipairs({ "replace", "copy" }) do
        BattleBuddyTeamsPanel.frame.menu:OpenMenu()
        K.Pump()
        K.Choose("Import teams")
        Accept(backup)
        local dialog = TextDialog()
        K.True(dialog.conflicts.copy:GetChecked() and not dialog.conflicts.replace:GetChecked(), "copies are not the default")
        dialog.conflicts[choice]:Click()
        K.Equal(choice == "replace", dialog.conflicts.replace:GetChecked(), "the replace choice")
        Accept()
        K.Equal(choice == "replace" and 2 or 4, #Teams(), "teams after " .. choice)
    end
    K.Equal(nil, Named("One").notes, "the replaced team's notes")
end)

local function Dialog(title)
    for _, root in ipairs({ UIParent, BattleBuddyTeamsPanel.frame }) do
        for _, child in ipairs({ root:GetChildren() }) do
            if child.TitleText and child:IsShown() and child.TitleText:GetText() == title then return child end
        end
    end
    error("no window " .. title, 2)
end

local function MenuShown()
    local menu = Menu.GetManager():GetOpenMenu()
    return menu and menu:IsShown()
end

local function Group(name, extra)
    local value = { name = name }
    for key, field in pairs(extra or {}) do value[key] = field end
    local group = BattleBuddyTeams.CreateGroup(BattleBuddyDB, value)
    K.Later(function() BattleBuddyTeams.DeleteGroup(BattleBuddyDB, group.groupID, true) end)
    BattleBuddyTeamsPanel.Refresh()
    return group
end

K.Test("Target shows the enemy and opens its teams", function()
    local frame = Open()
    K.Later(function() BattleBuddyTopStrip.SetTarget(nil) end)
    K.Team("Aimed", { "Cat" }, { targets = { { npcID = 11, name = "First trainer" }, { npcID = 12, name = "Second trainer" } } })
    MenuOf("Aimed", "Target")
    K.True(not MenuShown(), "the menu stayed open")
    K.Sees(frame.strip, "First trainer", "the top strip")
    Dialog("Edit Target"):Hide()
    Entry("Aimed", "Target").children[2].action()
    K.Sees(frame.strip, "Second trainer", "the top strip")
    Dialog("Edit Target"):Hide()
end)

K.Test("Edit Target orders, adds and removes a target's teams", function()
    Open()
    local first = K.Team("Mine", { "Cat" }, { targets = { { npcID = 11, name = "Trainer" } } })
    local other = K.Team("Other", { "Cat" })
    MenuOf("Mine", "Target")
    local dialog = Dialog("Edit Target")
    dialog.add:Click()
    K.Type(dialog.search, "oth")
    K.Button(dialog.content, "Other"):Click()
    dialog.up:Click()
    dialog.accept:Click()
    K.Pump()
    K.True(not dialog:IsShown(), "the window stayed open")
    local teams = BattleBuddyTeams.ListByTarget(BattleBuddyDB, 11)
    K.Equal(other.teamID, teams[1].teamID, "the preferred team")
    K.Equal(first.teamID, teams[2].teamID, "the second team")
    MenuOf("Other", "Target")
    K.Button(dialog.content, "Mine"):Click()
    dialog.down:Click()
    dialog.delete:Click()
    dialog.accept:Click()
    K.Equal(1, #BattleBuddyTeams.ListByTarget(BattleBuddyDB, 11), "teams after Delete")
    K.True(not K.TeamRow("Mine").target:IsShown(), "the row still shows a target")
end)

K.Test("Team Herder moves clicked teams instead of loading them", function()
    Open()
    local group = Group("Herd", { isExpanded = true })
    local team = K.Team("Stray", { "Iron Starlette" })
    K.FillSlots("Cat", "Bombay Cat", "Mechanical Squirrel")
    local slot = K.Slot(1)
    BattleBuddyTeamsPanel.frame.menu:OpenMenu()
    K.Pump()
    K.Choose("Move several teams")
    local herder = Dialog("Team Herder")
    herder.group:OpenMenu()
    K.Pump()
    K.Choose("Herd")
    Menu.GetManager():CloseMenus()
    K.TeamRow("Stray"):Click()
    K.Pump()
    K.Equal(group.groupID, BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID).groupID, "the team's group")
    K.Equal(slot, K.Slot(1), "the first slot")
    BattleBuddyWindow.SelectView("queue")
    BattleBuddyWindow.SelectView("teams")
    K.True(not herder:IsShown() and not BattleBuddyTeamsPanel.herd, "the herder outlived the Teams view")
    K.TeamRow("Stray"):Click()
    K.Pump()
    K.Equal(K.Pet("Iron Starlette"), K.Slot(1), "the first slot after Done")
end)

K.Test("Team Herder needs a group that still exists", function()
    Open()
    local group = Group("Brief", { isExpanded = true })
    local team = K.Team("Waiting", { "Iron Starlette" })
    K.FillSlots("Cat", "Bombay Cat", "Mechanical Squirrel")
    local slot = K.Slot(1)
    BattleBuddyTeamsPanel.frame.menu:OpenMenu()
    K.Pump()
    K.Choose("Move several teams")
    local herder = Dialog("Team Herder")
    K.TeamRow("Waiting"):Click()
    K.Pump()
    K.Equal(slot, K.Slot(1), "the first slot without a group")
    herder.group:OpenMenu()
    K.Pump()
    K.Choose("Brief")
    Menu.GetManager():CloseMenus()
    K.True(BattleBuddyTeams.DeleteGroup(BattleBuddyDB, group.groupID, true), "the group was not deleted")
    BattleBuddyTeamsPanel.Refresh()
    K.Equal(nil, BattleBuddyTeamsPanel.herd, "the herder's group")
    local before = BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID).groupID
    K.TeamRow("Waiting"):Click()
    K.Pump()
    K.Equal(before, BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID).groupID, "the team's group")
    K.Equal(slot, K.Slot(1), "the first slot after the group is gone")
    herder:Hide()
end)

K.Test("a group's leveling preferences are saved", function()
    Open()
    local group = Group("Picky")
    BattleBuddyTeamDialogs.Preferences(BattleBuddyDB, group.groupID, BattleBuddyTeamsPanel.Refresh)
    local dialog = Dialog("Leveling Preferences")
    dialog.values.minXP:SetText("30")
    dialog.accept:Click()
    K.Sees(dialog, "Enter valid preference values.", "the window")
    dialog.values.minXP:SetText("12")
    dialog.allow:Click()
    dialog.types[4]:Click()
    dialog.accept:Click()
    K.Pump()
    local saved = BattleBuddyTeams.GetGroup(BattleBuddyDB, group.groupID).preferences
    K.Equal(12, saved.minXP, "minimum level")
    K.Equal(true, saved.allowMM, "allow Magic or Mechanical")
    K.Equal(4, saved.expectedDD, "expected damage")
end)

K.Test("a group's tab opens the group and hides with the Teams view", function()
    local frame = Open()
    local group = Group("Tabbed")
    local row = K.TeamRow("Tabbed", false)
    row:Click("RightButton")
    K.Pump()
    K.Choose("Show as side tab")
    K.Equal(1, BattleBuddyTeamTabs.Visible(), "tabs")
    local tab = BattleBuddyTeamTabs.buttons[1]
    K.True(tab:IsVisible() and tab:GetLeft() >= frame:GetRight() - 2, "the tab is not beside the window")
    K.Type(BattleBuddyTeamsPanel.frame.search, "nothing like it")
    tab:Click()
    K.Pump()
    K.Equal("", BattleBuddyTeamsPanel.frame.search:GetText(), "the search")
    K.True(BattleBuddyTeams.GetGroup(BattleBuddyDB, group.groupID).isExpanded, "the group is not open")
    tab:Click()
    K.True(not BattleBuddyTeams.GetGroup(BattleBuddyDB, group.groupID).isExpanded, "a second click did not close the group")
    BattleBuddyWindow.SelectView("queue")
    K.True(not tab:IsVisible(), "the tab shows outside the Teams view")
    BattleBuddyWindow.SelectView("teams")
    tab:GetScript("OnEnter")(tab)
    tab:GetScript("OnLeave")(tab)
    tab:Click("RightButton")
    K.Pump()
    K.Choose("Hide side tab")
    K.Equal(0, BattleBuddyTeamTabs.Visible(), "tabs after Hide Tab")
end)

K.Test("Find Alternatives replaces one slot only after Replace", function()
    Open()
    local team = K.Team("Swapper", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    BattleBuddyAlternativesView.Open(BattleBuddyDB, team.teamID, 2)
    K.Pump()
    local view = BattleBuddyAlternativesView.frame
    K.True(view:IsVisible(), "no window")
    K.Sees(view, "Iron Starlette", "the window")
    K.True(not view.accept:IsEnabled(), "Replace is offered before a choice")
    local rows = K.Rows(view.scrollBox)
    K.True(#rows > 0, "no alternatives are listed")
    for _, row in ipairs(rows) do
        local id = row.data.pet.petID
        K.True(id ~= K.Pet("Iron Starlette") and id ~= K.Pet("Clockwork Gnome"), "a pet of the team is offered")
    end
    local chosen = rows[1].data.pet.petID
    rows[1]:GetScript("OnEnter")(rows[1])
    rows[1]:GetScript("OnLeave")(rows[1])
    rows[1]:Click()
    K.Equal(team.pets[2], BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID).pets[2], "the pet before Replace")
    view.accept:Click()
    K.Pump()
    local saved = BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID)
    K.Equal(chosen, saved.pets[2], "the second pet")
    K.Equal(team.pets[1], saved.pets[1], "the first pet")
    K.Equal(team.pets[3], saved.pets[3], "the third pet")
    K.True(not view:IsShown(), "the window stayed open")
end)

local function Replacement(team, slot)
    BattleBuddyAlternativesView.Open(BattleBuddyDB, team.teamID, slot)
    K.Pump()
    local view = BattleBuddyAlternativesView.frame
    local row = K.Rows(view.scrollBox)[1]
    row:Click()
    return view, row.data.pet.petID
end

K.Test("Replace also changes the slot when the team is loaded", function()
    Open()
    local team = K.Team("Fielded", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    K.FillSlots("Cat", "Bombay Cat", "Mechanical Squirrel")
    K.TeamRow("Fielded"):Click()
    K.Pump()
    K.Equal(K.Pet("Iron Starlette"), K.Slot(2), "the loaded pet")
    local view, chosen = Replacement(team, 2)
    view.accept:Click()
    K.Pump()
    K.Equal(chosen, K.Slot(2), "the second slot")
    K.Equal(K.Pet("Cat"), K.Slot(1), "the first slot")
end)

K.Test("Replace leaves the slots alone when another team is loaded", function()
    Open()
    local team = K.Team("Benched", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    K.FillSlots("Cat", "Bombay Cat", "Mechanical Squirrel")
    local view = Replacement(team, 2)
    view.accept:Click()
    K.Pump()
    K.Equal(K.Pet("Bombay Cat"), K.Slot(2), "the second slot")
end)

K.Test("Replace refuses a team that changed meanwhile and waits for the end of combat", function()
    Open()
    local team = K.Team("Moving", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    local view = Replacement(team, 2)
    local original = InCombatLockdown
    K.Later(function() InCombatLockdown = original end)
    InCombatLockdown = function() return true end
    view.accept:Click()
    InCombatLockdown = original
    K.Equal(team.pets[2], BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID).pets[2], "the pet in combat")
    local pets = BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID).pets
    pets[2] = K.Pet("Bombay Cat")
    K.True(BattleBuddyTeams.EditTeam(BattleBuddyDB, team.teamID, { pets = pets }), "the team was not edited")
    view.accept:Click()
    K.Equal(K.Pet("Bombay Cat"), BattleBuddyTeams.GetTeam(BattleBuddyDB, team.teamID).pets[2], "the edited pet")
    K.Sees(view, "changed meanwhile", "the window")
    view:Hide()
end)

K.Test("the import dialog says what it recognized in a paste", function()
    Open()
    local team = K.Team("Borrowed", { "Cat", "Iron Starlette", "Clockwork Gnome" }, { script = "standby" })
    local single = BattleBuddyTeamStrings.ExportTeam(BattleBuddyDB, team.teamID)
    K.Team("Second", { "Anubisath Idol" })
    local all = BattleBuddyTeamStrings.ExportBackup(BattleBuddyDB)
    BattleBuddyTeamMenus.Import(BattleBuddyDB, {})
    local dialog = TextDialog()
    K.Type(dialog.edit, single)
    K.Pump(0.5)
    for _, text in ipairs({ "Borrowed", "Cat", "Iron Starlette", "Clockwork Gnome" }) do K.Sees(dialog, text, "the preview") end
    K.Type(dialog.edit, all)
    K.Pump(0.5)
    K.Sees(dialog, "2 teams recognized, 2 with a name you already use.", "the preview")
    K.Type(dialog.edit, "something else entirely")
    K.Pump(0.5)
    K.Sees(dialog, "No team or script recognized yet.", "the preview")
    K.Type(dialog.edit, "")
    K.Pump(0.5)
    K.Equal("", dialog.error:GetText(), "the preview of nothing")
end)

K.Test("an import error stays when the button was quicker than the description", function()
    Open()
    for _, name in ipairs({ "accept", "load" }) do
        BattleBuddyTeamMenus.Import(BattleBuddyDB, {})
        local dialog = TextDialog()
        K.Type(dialog.edit, "something else entirely")
        dialog[name]:Click()
        local problem = dialog.error:GetText()
        K.True((problem or "") ~= "", name .. " showed no error")
        K.Pump(0.5)
        K.Equal(problem, dialog.error:GetText(), "the error after " .. name)
        dialog:Hide()
    end
end)

K.Test("describing a paste reads the pet collection once per dialog", function()
    Open()
    local team = K.Team("Borrowed", { "Cat", "Iron Starlette", "Clockwork Gnome" })
    local single = BattleBuddyTeamStrings.ExportTeam(BattleBuddyDB, team.teamID)
    local collect, reads = BattleBuddyAlternatives.Collect, 0
    K.Stub(BattleBuddyAlternatives, "Collect", function(...) reads = reads + 1; return collect(...) end)
    BattleBuddyTeamMenus.Import(BattleBuddyDB, {})
    local dialog = TextDialog()
    for _, text in ipairs({ single, single .. "\n", single .. "\n\n" }) do
        K.Type(dialog.edit, text)
        K.Pump(0.5)
        K.Sees(dialog, "Borrowed", "the preview")
    end
    K.Equal(1, reads, "collection reads in one dialog")
    dialog:Hide()
    BattleBuddyTeamMenus.Import(BattleBuddyDB, {})
    K.Type(dialog.edit, single)
    K.Pump(0.5)
    K.Equal(2, reads, "collection reads after opening it again")
    dialog:Hide()
end)

K.Test("loading a team draws a pet for its random slot and Save keeps the mark", function()
    Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Cat")
    local team = K.Team("With a random slot", { "Mechanical Squirrel", "Anubisath Idol", "Cat" })
    local pets, tags = team.pets, team.tags
    pets[3], tags[3] = "random:0", {}
    BattleBuddyTeams.EditTeam(BattleBuddyDB, team.teamID, { pets = pets, tags = tags })
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    local drawn = K.Slot(3)
    K.True(drawn and drawn ~= K.Pet("Cat") and drawn ~= K.Slot(1) and drawn ~= K.Slot(2), "no new pet was drawn")
    K.Equal(K.Pet("Mechanical Squirrel"), K.Slot(1), "the first slot")
    K.Equal("random:0", BattleBuddyLoadout.KeptSlot(3), "what Save stores for the random slot")
end)

K.Test("a team of random slots only is still loaded after a reload", function()
    Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Cat")
    local team = K.Team("All random", { "Cat" })
    BattleBuddyTeams.EditTeam(BattleBuddyDB, team.teamID, { pets = { "random:0", "random:0", "random:0" }, tags = { {}, {}, {} } })
    K.True(BattleBuddyTeamsPanel.Load(team.teamID), "the team did not load")
    local remembered = BattleBuddyDB.loadedTeam
    BattleBuddyScript.SetLoadedTeam(nil, nil)
    BattleBuddyDB.loadedTeam, BattleBuddyLoadout.restored = remembered, nil
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
    K.Equal(team.teamID, (select(2, BattleBuddyScript.LoadedTeam())), "the loaded team after a reload")
end)

K.Test("a swap for a healthier copy keeps the slot's random mark", function()
    Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Cat")
    local team = K.Team("Marked", { "Mechanical Squirrel", "Anubisath Idol", "Cat" })
    local pets, tags = team.pets, team.tags
    pets[3], tags[3] = "random:0", {}
    BattleBuddyTeams.EditTeam(BattleBuddyDB, team.teamID, { pets = pets, tags = tags })
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, team.teamID)
    K.True(BattleBuddyLoadout.DropPet(3, K.Pet("Iron Starlette"), true), "the pet was not swapped")
    K.Equal("random:0", BattleBuddyLoadout.KeptSlot(3), "the mark after a healthier copy")
    K.True(BattleBuddyLoadout.DropPet(3, K.Pet("Cat")), "the pet was not dropped")
    K.Equal(nil, BattleBuddyLoadout.KeptSlot(3), "the mark after the player's own pet")
end)
