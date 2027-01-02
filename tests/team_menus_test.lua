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
assert(T.Explain("name_conflict") == "Another team already has this name.")
Find(entries, "Edit").action()
assert(opened.mode == "save" and opened.opts.teamID == team.teamID and opened.opts.store == db)
Find(entries, "Target").action()
assert(opened.opts.tab == "Targets" and opened.opts.teamID == team.teamID)
assert(#Find(entries, "Move to group").children == #T.ListGroups(db) - 1, "The team's own group is offered")
assert(#Find(entries, "Export").children == 2)
local requested
BattleBuddyLoadout = { RequestLoad = function(id) requested = id end }
Find(entries, "Load").action()
assert(requested == team.teamID)
Find(M.TeamEntries(db, team.teamID, { loadedTeamID = team.teamID, unload = function() requested = nil end }), "Unload").action()
assert(requested == nil)
Find(entries, "Delete").action()
assert(T.GetTeam(db, team.teamID), "Opening confirmation deleted team")
assert(dialog:Submit())
assert(not T.GetTeam(db, team.teamID))
assert(refreshes == 1)
local group = assert(T.CreateGroup(db, { name = "Group" }))
entries = M.GroupEntries(db, "group:none", callbacks)
assert(#entries == 2, "An empty system group can only export and import")
entries = M.TeamsEntries(db, callbacks)
for _, label in ipairs({ "New group", "Move several teams", "Import teams", "Back up all teams", "Expand all groups" }) do Find(entries, label) end
do
    local calls, shown = {}, nil
    BattleBuddyTopStrip = { SetTarget = function(value) shown = value end }
    BattleBuddyEncounterContent = { Records = { { selectors = { { npcID = 55 } }, display = { fallbackLabel = "Known Trainer" } } } }
    BattleBuddyTeamDialogs = {}
    for _, name in ipairs({ "Herder", "Preferences", "EditTarget" }) do
        BattleBuddyTeamDialogs[name] = function(...) calls[name] = { ... } end
    end
    Find(entries, "Move several teams").action()
    assert(calls.Herder[1] == db)
    local aimed = assert(T.CreateTeam(db, { name = "Aimed", targets = { { npcID = 77, name = "Trainer" }, 55, { name = "Nameless One" }, 99 } }))
    local aim = Find(M.TeamEntries(db, aimed.teamID, callbacks), "Target")
    local labels = {}
    for index, child in ipairs(aim.children) do labels[index] = child.label end
    assert(table.concat(labels, ",") == "Trainer,Known Trainer,Nameless One,NPC 99", table.concat(labels, ","))
    aim.action()
    assert(shown.npcID == 77 and shown.name == "Trainer")
    assert(calls.EditTarget[1] == db and calls.EditTarget[2] == 77 and calls.EditTarget[3] == "Trainer")
    aim.children[3].action()
    assert(shown.npcID == nil and shown.key == "name:nameless one" and shown.name == "Nameless One")
    aim.children[2].action()
    assert(calls.EditTarget[2] == 55 and calls.EditTarget[3] == "Known Trainer")
    T.DeleteTeam(db, aimed.teamID, true)

    Find(M.GroupEntries(db, group.groupID, callbacks), "Show as side tab").action()
    assert(T.GetGroup(db, group.groupID).showTab)
    Find(M.GroupEntries(db, group.groupID, callbacks), "Hide side tab").action()
    assert(not T.GetGroup(db, group.groupID).showTab)
    local extra = {}
    for index = 1, 16 do extra[index] = assert(T.CreateGroup(db, { name = "Tab " .. index, showTab = true })).groupID end
    assert(Find(M.GroupEntries(db, group.groupID, callbacks), "Show as side tab").disabled:find("16", 1, true))
    assert(not Find(M.GroupEntries(db, extra[16], callbacks), "Hide side tab").disabled)
    for _, id in ipairs(extra) do T.DeleteGroup(db, id, true) end
end
Find(entries, "Import teams").action()
local importing = dialog
assert(importing:Submit("Imported:::::\nSecond:::::"))
assert(not T.FindByName(db, "Imported"), "Preview must not save teams")
assert(importing.preview and importing.acceptLabel == "Import 2 teams")
assert(importing:Submit())
assert(T.FindByName(db, "Imported"))
do
    local function Paste(conflicts)
        Find(M.TeamsEntries(db, callbacks), "Import teams").action()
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
    Find(M.TeamsEntries(db, callbacks), "Import teams").action()
    assert(dialog:Submit("Fresh:::::\nFresher:::::") and dialog.conflicts == nil)

    local noted = assert(T.CreateTeam(db, { name = "Noted", pets = { 13 }, tags = { { speciesID = 13, abilities = { 1, 1, 1 } } },
        notes = "private words", preferences = { minXP = 7 } }))
    C_PetJournal = { GetPetInfoBySpeciesID = function(species) return species == 13 and "Clockwork Gnome" or nil end }
    local share = Find(M.TeamEntries(db, noted.teamID, callbacks), "Export").children
    Find(share, "As readable text").action()
    assert(dialog.text:find("Clockwork Gnome", 1, true) and not dialog.text:find("Species", 1, true))
    Find(share, "To import again").action()
    assert(dialog.text:find("private words", 1, true) and dialog.text:find("P:", 1, true))
    assert(not dialog.message:find("draft", 1, true))
    assert(T.EditTeam(db, noted.teamID, { scriptDraft = "oops(" }))
    local draftShare = Find(M.TeamEntries(db, noted.teamID, callbacks), "Export").children
    for _, export in ipairs({ function() Find(draftShare, "To import again").action() end,
        function() Find(M.GroupEntries(db, "group:none", callbacks), "Export").action() end,
        function() Find(M.TeamsEntries(db, callbacks), "Back up all teams").action() end }) do
        export()
        assert(dialog.message:find("Noted", 1, true) and dialog.message:find("draft", 1, true), dialog.message)
    end
    assert(T.EditTeam(db, noted.teamID, { scriptDraft = "", targets = { { name = "Aki" } } }))
    Find(Find(M.TeamEntries(db, noted.teamID, callbacks), "Export").children, "To import again").action()
    assert(dialog.message:find("known only by name", 1, true) and dialog.message:find("Noted", 1, true), dialog.message)
    assert(not dialog.message:find("draft", 1, true))
    assert(T.EditTeam(db, noted.teamID, { targets = {} }))
    Find(share, "To import again").action()
    dialog:SetOption("notes", false)
    assert(not dialog.text:find("private words", 1, true) and dialog.text:find("P:", 1, true))
    dialog:SetOption("preferences", false)
    assert(not dialog.text:find("P:", 1, true))
    for _, open in ipairs({ function() Find(M.TeamsEntries(db, callbacks), "Back up all teams").action() end,
        function() Find(M.GroupEntries(db, "group:none", callbacks), "Export").action() end,
        function() Find(share, "As readable text").action() end }) do
        open()
        assert(dialog.options.notes == false and dialog.options.preferences == false, "The choice is remembered")
        assert(not dialog.text:find("private words", 1, true))
    end
    dialog:SetOption("notes", true)
    dialog:SetOption("preferences", true)
    assert(dialog.text:find("private words", 1, true))
    T.DeleteTeam(db, noted.teamID, true)
end
local imported = T.FindByName(db, "Imported")
Find(M.TeamEntries(db, imported.teamID, callbacks), "Move to group").children[1].action()
assert(T.GetTeam(db, imported.teamID).favorite)
Find(Find(M.TeamEntries(db, imported.teamID, callbacks), "Move to group").children, "Group").action()
assert(T.GetTeam(db, imported.teamID).groupID == group.groupID)
Find(M.GroupEntries(db, group.groupID, callbacks), "Delete group").action()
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
    function description:CreateDivider() end
    function description:SetScrollMode(value) self.scroll = value end
    function description:SetEnabled(value) self.enabled = value end
    function description:SetTooltip(value) self.tooltip = value end
    return description
end
MenuUtil = { CreateContextMenu = function(owner, generate) generate(owner, Description()) end }
M.Team({}, db, imported.teamID, callbacks)
assert(rendered["Edit"].action and rendered["Edit"].enabled ~= false)
assert(rendered["To import again"].action)
assert(rendered["Duplicate"].action() == nil, "A menu stays open when its action returns a value")
T.DeleteTeam(db, T.FindByName(db, "Imported (2)").teamID, true)
Find(M.TeamsEntries(db, callbacks), "Import teams").action()
assert(not dialog:Submit("not a team string"))
assert(not dialog.preview)
local deleteGroup = assert(T.CreateGroup(db, { name = "Delete with teams" }))
assert(T.MoveTeam(db, imported.teamID, deleteGroup.groupID))
Find(M.GroupEntries(db, deleteGroup.groupID, callbacks), "Delete group").action()
dialog.deleteTeams = true
assert(dialog:Submit())
assert(not T.GetTeam(db, imported.teamID))
combat = true
local oldDialog = dialog
assert(not Find(M.TeamsEntries(db, callbacks), "New group").action())
assert(dialog == oldDialog)
combat = false
print("team_menus_test: ok")
