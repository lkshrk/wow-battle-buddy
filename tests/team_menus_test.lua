local root = (... or ".")
local combat = false
InCombatLockdown = function() return combat end
issecretvalue = function() return false end
canaccessvalue = function() return true end
dofile(root .. "/BattleBuddy/Config.lua")
dofile(root .. "/BattleBuddy/Compatibility.lua")
dofile(root .. "/BattleBuddy/Store.lua")
dofile(root .. "/BattleBuddy/Persistence.lua")
dofile(root .. "/BattleBuddy/Teams.lua")
dofile(root .. "/BattleBuddy/Script/Parser.lua")
dofile(root .. "/BattleBuddy/Script/Share.lua")
dofile(root .. "/BattleBuddy/TeamStrings.lua")
dofile(root .. "/BattleBuddy/Alternatives.lua")
dofile(root .. "/BattleBuddy/TeamMenus.lua")
local T, M = BattleBuddyTeams, BattleBuddyTeamMenus
local opened
BattleBuddySaveTeamDialog = { Open = function(mode, opts) opened = { mode = mode, opts = opts }; return true end }
local db = assert(T.Initialize(BattleBuddyStore.New()))
BattleBuddyDB = db
local team = assert(T.CreateTeam(db, { name = "Test", pets = { "empty", "empty", "empty" }, tags = {{}, {}, {}} }))
local dialog, refreshes = nil, 0
local callbacks = { dialog = function(value) dialog = value end, refresh = function() refreshes = refreshes + 1 end }
local function Find(entries, label)
    for _, entry in ipairs(entries) do if entry.label == label then return entry end end
    error("Missing menu entry: " .. label)
end
local entries = M.TeamEntries(db, team.teamID, callbacks)
assert(not Find(entries, "Edit Team").disabled)
Find(entries, "Edit Team").action()
assert(opened.mode == "save" and opened.opts.teamID == team.teamID and opened.opts.store == db)
Find(entries, "Edit Script").action()
assert(opened.opts.tab == "script" and opened.opts.teamID == team.teamID)
assert(Find(entries, "Set Notes").action)
assert(Find(entries, "Move Team").children)
assert(Find(entries, "Share").children)
Find(entries, "Delete Team").action()
assert(T.GetTeam(db, team.teamID), "Opening confirmation deleted team")
assert(dialog:Submit())
assert(not T.GetTeam(db, team.teamID))
assert(refreshes == 1)
local group = assert(T.CreateGroup(db, { name = "Group" }))
entries = M.GroupEntries(db, "group:none", callbacks)
assert(Find(entries, "Delete Group").disabled)
assert(Find(entries, "Delete Teams").disabled)
entries = M.TeamsEntries(db, callbacks)
for _, label in ipairs({ "Create New Group", "Team Herder", "Import Teams", "Backup All Teams", "Help", "Okay" }) do Find(entries, label) end
do
    local calls, shown = {}, nil
    BattleBuddyTopStrip = { SetTarget = function(value) shown = value end }
    BattleBuddyEncounterContent = { Records = { { selectors = { { npcID = 55 } }, display = { fallbackLabel = "Known Trainer" } } } }
    BattleBuddyTeamDialogs = {}
    for _, name in ipairs({ "Herder", "Preferences", "EditTarget" }) do
        BattleBuddyTeamDialogs[name] = function(...) calls[name] = { ... } end
    end
    Find(entries, "Team Herder").action()
    assert(calls.Herder[1] == db)
    local aimed = assert(T.CreateTeam(db, { name = "Aimed", targets = { { npcID = 77, name = "Trainer" }, 55, { name = "Nameless One" }, 99 } }))
    local menu = M.TeamEntries(db, aimed.teamID, callbacks)
    local load, edit = Find(menu, "Load Target"), Find(menu, "Edit Target")
    for _, parent in ipairs({ load, edit }) do
        local labels = {}
        for index, child in ipairs(parent.children) do labels[index] = child.label end
        assert(table.concat(labels, ",") == "Trainer,Known Trainer,Nameless One,NPC 99,Cancel", table.concat(labels, ","))
    end
    load.action()
    assert(shown.npcID == 77 and shown.name == "Trainer")
    load.children[3].action()
    assert(shown.npcID == nil and shown.key == "name:nameless one" and shown.name == "Nameless One")
    edit.action()
    assert(calls.EditTarget[1] == db and calls.EditTarget[2] == 77 and calls.EditTarget[3] == "Trainer")
    edit.children[2].action()
    assert(calls.EditTarget[2] == 55 and calls.EditTarget[3] == "Known Trainer")
    T.DeleteTeam(db, aimed.teamID, true)
    for _, entry in ipairs(M.TeamEntries(db, assert(T.CreateTeam(db, { name = "Aimless" })).teamID, callbacks)) do
        assert(entry.label ~= "Load Target" and entry.label ~= "Edit Target")
    end
    T.DeleteTeam(db, T.FindByName(db, "Aimless").teamID, true)

    Find(Find(M.GroupEntries(db, group.groupID, callbacks), "Edit Group").children, "Leveling Preferences").action()
    assert(calls.Preferences[1] == db and calls.Preferences[2] == group.groupID)
    assert(Find(M.GroupEntries(db, "group:none", callbacks), "Show Tab").disabled)
    Find(M.GroupEntries(db, group.groupID, callbacks), "Show Tab").action()
    assert(T.GetGroup(db, group.groupID).showTab)
    Find(M.GroupEntries(db, group.groupID, callbacks), "Hide Tab").action()
    assert(not T.GetGroup(db, group.groupID).showTab)
    local extra = {}
    for index = 1, 16 do extra[index] = assert(T.CreateGroup(db, { name = "Tab " .. index, showTab = true })).groupID end
    assert(Find(M.GroupEntries(db, group.groupID, callbacks), "Show Tab").disabled:find("16", 1, true))
    assert(not Find(M.GroupEntries(db, extra[16], callbacks), "Hide Tab").disabled)
    for _, id in ipairs(extra) do T.DeleteGroup(db, id, true) end
end
Find(entries, "Import Teams").action()
local importing = dialog
assert(importing:Submit("Imported:::::\nSecond:::::"))
assert(not T.FindByName(db, "Imported"), "Preview must not save teams")
assert(importing.preview and importing.acceptLabel == "Import 2 teams")
assert(importing:Submit())
assert(T.FindByName(db, "Imported"))
do
    local function Paste(conflicts)
        Find(M.TeamsEntries(db, callbacks), "Import Teams").action()
        assert(dialog:Submit("Imported:::::N:new\nThird:::::"))
        assert(dialog.conflicts == "copy", "A name conflict makes copies unless the player chooses otherwise")
        dialog.conflicts = conflicts
        return dialog:Submit()
    end
    local old = T.FindByName(db, "Imported")
    assert(Paste("replace"))
    assert(T.FindByName(db, "Imported").teamID == old.teamID and T.FindByName(db, "Imported").notes == "new")
    assert(not T.FindByName(db, "Imported (2)"))
    assert(Paste("copy"))
    assert(T.FindByName(db, "Imported (2)") and T.FindByName(db, "Third (2)"))
    for _, name in ipairs({ "Imported (2)", "Third", "Third (2)" }) do T.DeleteTeam(db, T.FindByName(db, name).teamID, true) end
    Find(M.TeamsEntries(db, callbacks), "Import Teams").action()
    assert(dialog:Submit("Fresh:::::\nFresher:::::") and dialog.conflicts == nil)

    local noted = assert(T.CreateTeam(db, { name = "Noted", pets = { 13 }, tags = { { speciesID = 13, abilities = { 1, 1, 1 } } },
        notes = "private words", preferences = { minXP = 7 } }))
    C_PetJournal = { GetPetInfoBySpeciesID = function(species) return species == 13 and "Clockwork Gnome" or nil end }
    local share = Find(M.TeamEntries(db, noted.teamID, callbacks), "Share").children
    Find(share, "Plain Text").action()
    assert(dialog.text:find("Clockwork Gnome", 1, true) and not dialog.text:find("Species", 1, true))
    Find(share, "Export Team").action()
    assert(dialog.text:find("private words", 1, true) and dialog.text:find("P:", 1, true))
    assert(not dialog.message:find("draft", 1, true))
    assert(T.EditTeam(db, noted.teamID, { scriptDraft = "oops(" }))
    local draftShare = Find(M.TeamEntries(db, noted.teamID, callbacks), "Share").children
    for _, export in ipairs({ function() Find(draftShare, "Export Team").action() end,
        function() Find(M.GroupEntries(db, "group:none", callbacks), "Export Group").action() end,
        function() Find(M.TeamsEntries(db, callbacks), "Backup All Teams").action() end }) do
        export()
        assert(dialog.message:find("Noted", 1, true) and dialog.message:find("draft", 1, true), dialog.message)
    end
    assert(T.EditTeam(db, noted.teamID, { scriptDraft = "", targets = { { name = "Aki" } } }))
    Find(Find(M.TeamEntries(db, noted.teamID, callbacks), "Share").children, "Export Team").action()
    assert(dialog.message:find("known only by name", 1, true) and dialog.message:find("Noted", 1, true), dialog.message)
    assert(not dialog.message:find("draft", 1, true))
    assert(T.EditTeam(db, noted.teamID, { targets = {} }))
    Find(share, "Export Team").action()
    dialog:SetOption("notes", false)
    assert(not dialog.text:find("private words", 1, true) and dialog.text:find("P:", 1, true))
    dialog:SetOption("preferences", false)
    assert(not dialog.text:find("P:", 1, true))
    for _, open in ipairs({ function() Find(M.TeamsEntries(db, callbacks), "Backup All Teams").action() end,
        function() Find(M.GroupEntries(db, "group:none", callbacks), "Export Group").action() end,
        function() Find(share, "Plain Text").action() end }) do
        open()
        assert(dialog.options.notes == false and dialog.options.preferences == false, "The choice is remembered")
        assert(not dialog.text:find("private words", 1, true))
    end
    dialog:SetOption("notes", true)
    dialog:SetOption("preferences", true)
    assert(dialog.text:find("private words", 1, true))
    local wanted
    BattleBuddyAlternativesView = { Open = function(...) wanted = { ... }; return true end }
    local slots = Find(M.TeamEntries(db, noted.teamID, callbacks), "Find Alternatives").children
    assert(slots[1].label == "Slot 1: Clockwork Gnome" and slots[2].label == "Slot 2" and slots[2].disabled and not slots[1].disabled)
    slots[1].action()
    assert(wanted[1] == db and wanted[2] == noted.teamID and wanted[3] == 1)
    T.DeleteTeam(db, noted.teamID, true)
end
local imported = T.FindByName(db, "Imported")
Find(M.TeamEntries(db, imported.teamID, callbacks), "Set Favorite").action()
assert(T.GetTeam(db, imported.teamID).favorite)
Find(M.TeamEntries(db, imported.teamID, callbacks), "Move Team").children[3].action()
assert(T.GetTeam(db, imported.teamID).groupID == group.groupID)
Find(M.GroupEntries(db, group.groupID, callbacks), "Delete Group").action()
assert(T.GetGroup(db, group.groupID))
assert(dialog.deleteTeams == false)
combat = true
assert(not dialog:Submit())
assert(T.GetGroup(db, group.groupID))
combat = false
assert(dialog:Submit())
assert(not T.GetGroup(db, group.groupID))
assert(T.GetTeam(db, imported.teamID).groupID == "group:none")
local rendered = {}
local function Description()
    local description = {}
    function description:CreateTitle(value) self.title = value end
    function description:CreateButton(label, action)
        local button = Description()
        button.label, button.action = label, action
        rendered[label] = button
        return button
    end
    function description:SetScrollMode(value) self.scroll = value end
    function description:SetEnabled(value) self.enabled = value end
    function description:SetTooltip(value) self.tooltip = value end
    return description
end
MenuUtil = { CreateContextMenu = function(owner, generate) generate(owner, Description()) end }
M.Team({}, db, imported.teamID, callbacks)
assert(rendered["Edit Team"].action and rendered["Edit Team"].enabled ~= false)
assert(rendered["Export Team"].action)
assert(rendered["Duplicate Team"].action() == nil, "A menu stays open when its action returns a value")
T.DeleteTeam(db, T.FindByName(db, "Imported (2)").teamID, true)
Find(M.TeamsEntries(db, callbacks), "Import Teams").action()
assert(not dialog:Submit("not a team string"))
assert(not dialog.preview)
local deleteGroup = assert(T.CreateGroup(db, { name = "Delete with teams" }))
assert(T.MoveTeam(db, imported.teamID, deleteGroup.groupID))
Find(M.GroupEntries(db, deleteGroup.groupID, callbacks), "Delete Group").action()
dialog.deleteTeams = true
assert(dialog:Submit())
assert(not T.GetTeam(db, imported.teamID))
combat = true
local oldDialog = dialog
assert(not Find(M.TeamsEntries(db, callbacks), "Create New Group").action())
assert(dialog == oldDialog)
combat = false
print("team_menus_test: ok")
