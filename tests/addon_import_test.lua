local root = assert(arg[1])
local function Equal(a, b, what) assert(a == b, (what or "value") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
for _, file in ipairs({ "Compatibility", "Store", "Teams", "Script/Parser", "TeamStrings", "AddonImport" }) do
    dofile(root .. "/BattleBuddy/" .. file .. ".lua")
end
local I, T, X = BattleBuddyAddonImport, BattleBuddyTeams, BattleBuddyTeamStrings

Equal(I.Source(), nil, "a source without the addons")
assert(select(2, I.Source()):find("Rematch", 1, true))

Rematch5SavedTeams = {
    ["team:1"] = { teamID = "team:1", name = "Dragons", groupID = "group:2", notes = "Open big", targets = { 77 },
        pets = { "BattlePet-owned", "BattlePet-gone", 0 }, tags = { "1210D", "2110E", "ZL" }, preferences = { minXP = 5, odd = 1 },
        winrecord = { wins = 4, losses = 1, draws = 0, battles = 5 } },
    ["team:2"] = { teamID = "team:2", name = "Lucky", groupID = "group:favorites", homeID = "group:2", favorite = true,
        pets = { "random:0", "ignored", 15 }, tags = { "ZR0", "ZI", "0000F" } },
    ["team:3"] = { teamID = "team:3", name = "Lost", groupID = "group:9", pets = {}, tags = {} },
    ["team:4"] = { teamID = "team:4", name = " ", groupID = "group:2", pets = {}, tags = {} },
}
Rematch5SavedGroups = {
    ["group:favorites"] = { groupID = "group:favorites", name = "Lieblingsteams", meta = true, sortMode = 1, teams = { "team:2" }, icon = "a" },
    ["group:none"] = { groupID = "group:none", name = "Ohne Gruppe", meta = true, sortMode = 1, teams = {}, icon = "a" },
    ["group:2"] = { groupID = "group:2", name = "Raid", sortMode = 3, color = "ffffff", icon = "Interface\\Icons\\A", isExpanded = true, teams = { "team:4", "team:1" } },
    ["group:1"] = { groupID = "group:1", name = "Empty", sortMode = 2, icon = "", teams = {} },
}
Rematch5Settings = { GroupOrder = { "group:favorites", "group:none", "group:2", "group:1", "group:77" } }
TD_DB_BATTLEPETSCRIPT_GLOBAL = { global = { scripts = { Rematch = {
    ["team:1"] = { name = "Dragons", code = "standby" }, ["team:2"] = { name = "Lucky", code = "nonsense(" } } } } }
GetFileIDFromPath = function(path) return path == "Interface\\Icons\\A" and 134400 or nil end
local before = Rematch5SavedTeams["team:1"].preferences.odd

local function Species(id) return id == "BattlePet-owned" and 13 or nil end
local function Find(species, used) return species == 14 and not used["BattlePet-twin"] and "BattlePet-twin" or nil end
local store = assert(T.Initialize(nil))
local function Read() return assert(I.Preview(store, assert(I.Source()), Species, Find)) end

local preview = Read()
Equal(#preview.teams, 3, "teams"); Equal(preview.skipped, 1, "skipped teams")
Equal(preview.scripts, 2, "scripts"); Equal(preview.drafts, 1, "scripts with errors"); Equal(preview.missing, 1, "missing pets")
Equal(#T.ListTeams(store), 0, "teams saved by a preview")
assert(X.ApplyImport(store, preview, { conflicts = "copy" }))

local dragons, lucky, lost = T.FindByName(store, "Dragons"), T.FindByName(store, "Lucky"), T.FindByName(store, "Lost")
Equal(dragons.pets[1], "BattlePet-owned"); Equal(dragons.pets[2], "BattlePet-twin"); Equal(dragons.pets[3], 0)
Equal(dragons.tags[1].speciesID, 13); Equal(table.concat(dragons.tags[1].abilities, ","), "1,2,1")
Equal(dragons.notes, "Open big"); Equal(dragons.script, "standby"); Equal(dragons.targets[1], 77)
Equal(dragons.preferences.minXP, 5); Equal(dragons.preferences.odd, nil); Equal(dragons.winrecord.wins, 4)
local raid = T.GetGroup(store, dragons.groupID)
Equal(raid.name, "Raid"); Equal(raid.sortMode, "custom"); Equal(raid.color, "ffffff"); Equal(raid.icon, 134400)
assert(X.ExportBackup(store, {}))
Equal(lucky.favorite, true); Equal(lucky.homeID, raid.groupID)
Equal(lucky.pets[1], "random:0"); Equal(lucky.pets[2], "ignored"); Equal(lucky.pets[3], 15)
Equal(lucky.script, nil); Equal(lucky.scriptDraft, "nonsense(")
Equal(lost.groupID, "group:none")
local names = {}
for _, group in ipairs(T.ListGroups(store)) do names[#names + 1] = group.name end
Equal(table.concat(names, "|"):gsub("^.*Ungrouped Teams|", ""), "Raid|Empty", "the groups")
Equal(Rematch5SavedTeams["team:1"].preferences.odd, before, "Rematch's own data")

preview = Read()
Equal(#preview.conflicts, 3, "names already used")
assert(X.ApplyImport(store, preview, { conflicts = "replace" }))
Equal(#T.ListTeams(store), 3, "teams after replacing"); Equal(#T.ListGroups(store), 4, "groups after replacing")
Equal(T.FindByName(store, "Lucky").favorite, true); Equal(T.FindByName(store, "Dragons").winrecord.wins, 4)
assert(X.ApplyImport(store, Read(), { conflicts = "copy" }))
Equal(#T.ListTeams(store), 6, "teams after keeping both")

Rematch5SavedTeams["team:5"] = { teamID = "team:5", name = "Broken", groupID = "group:2", pets = { "BattlePet-owned", 14 }, tags = { "??" } }
store = assert(T.Initialize(nil)); assert(X.ApplyImport(store, Read(), {}))
local broken = T.FindByName(store, "Broken")
Equal(broken.pets[1], "BattlePet-owned"); Equal(broken.tags[1].speciesID, 13); Equal(broken.pets[2], "BattlePet-twin")
do
    local teams, groups = Rematch5SavedTeams, Rematch5SavedGroups
    Rematch5SavedTeams = {
        ["team:1"] = { name = "No tags", groupID = "group:1", pets = { 0, "ignored", "random:3" }, tags = {} },
        ["team:2"] = { name = "Odd", groupID = "group:1", pets = { 14 }, tags = {}, targets = { 1.5, 0, 88 }, preferences = { minXP = math.huge, maxHP = 9 },
            winrecord = { battles = "4", wins = "x", losses = -1 } },
        [7] = { name = "Number key", groupID = "group:1", pets = {}, tags = {} },
        ["team:3"] = { name = "Two\nlines", groupID = "group:1", pets = {}, tags = {} },
        ["team:4"] = { name = 5, groupID = "group:1" },
        ["team:5"] = "junk",
    }
    Rematch5SavedGroups = { ["group:1"] = { name = " ", icon = 1.5, teams = "junk" }, [3] = { teams = {} } }
    store = assert(T.Initialize(nil))
    local odd = Read()
    assert(X.ApplyImport(store, odd, {}))
    local plain, strange = T.FindByName(store, "No tags"), T.FindByName(store, "Odd")
    Equal(plain.pets[1], 0); Equal(plain.pets[2], "ignored"); Equal(plain.pets[3], "random:3")
    Equal(#strange.targets, 1); Equal(strange.targets[1], 88); Equal(strange.winrecord, nil)
    Equal(strange.preferences.minXP, nil); Equal(strange.preferences.maxHP, 9)
    assert(T.FindByName(store, "Number key"), "a team with an odd key")
    Equal(T.GetGroup(store, plain.groupID).name, "Group"); Equal(T.GetGroup(store, plain.groupID).icon, nil)
    assert(T.FindByName(store, "Two lines"), "a name with a line break")
    Equal(odd.skipped, 1, "teams that cannot be read")
    Rematch5SavedTeams, Rematch5SavedGroups = teams, groups
end
do
    local passes, list = 0, T.ListTeams
    local many = {}
    for index = 1, 400 do many["team:" .. index] = { name = "Team " .. index, groupID = "group:2", pets = { 14 }, tags = { "0000E" }, favorite = index % 9 == 0 or nil, homeID = "group:2" } end
    local teams = Rematch5SavedTeams
    Rematch5SavedTeams = many
    store = assert(T.Initialize(nil))
    local big = Read()
    T.onReconcile = function() passes = passes + 1 end
    assert(X.ApplyImport(store, big, {}))
    T.onReconcile = nil
    assert(passes <= 4, "the store was put in order " .. passes .. " times")
    Equal(#list(store), 400); Equal(#list(store, "group:favorites"), 44)
    Equal(T.FindByName(store, "Team 9").homeID, T.FindByName(store, "Team 1").groupID)
    Rematch5SavedTeams = teams
end
TD_DB_BATTLEPETSCRIPT_GLOBAL = nil
Equal(Read().scripts, 0, "scripts without Pet Battle Scripts")
print("addon_import_test.lua: passed")
