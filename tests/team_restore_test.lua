local root = (... or ".")
InCombatLockdown = function() return false end
issecretvalue = function() return false end
canaccessvalue = function() return true end
C_PetBattles = { IsInBattle = function() return false end }

-- { petID, speciesID, level, quality, health }
local owned = {
    { "BattlePet-low", 10, 3, 4, 300 },
    { "BattlePet-hurt", 10, 25, 4, 100 },
    { "BattlePet-best", 10, 25, 4, 1400 },
    { "BattlePet-common", 10, 25, 2, 1500 },
    { "BattlePet-only", 20, 25, 3, 900 },
    { "BattlePet-third", 30, 1, 1, 100 },
    { "BattlePet-revoked", 40, 25, 4, 1500, revoked = true },
    { "BattlePet-converting", 40, 25, 4, 1500, locked = true },
    { "BattlePet-usable", 40, 25, 3, 900 },
    { "BattlePet-barred", 50, 25, 4, 1500, revoked = true },
}
local function Owned(id)
    for _, pet in ipairs(owned) do if pet[1] == id then return pet end end
end
local collections = 0
C_PetJournal = {
    GetOwnedPetIDs = function()
        collections = collections + 1
        local ids = {}
        for i, pet in ipairs(owned) do ids[i] = pet[1] end
        return ids
    end,
    GetPetInfoTableByPetID = function(id)
        local pet = Owned(id)
        return { speciesID = pet[2], petType = 1, petLevel = pet[3], canBattle = true }
    end,
    GetPetStats = function(id)
        local pet = Owned(id)
        return pet[5], 1500, 200, 200, pet[4]
    end,
    GetPetAbilityListTable = function() return {} end,
    PetIsRevoked = function(id) return Owned(id).revoked == true end,
    PetIsLockedForConvert = function(id) return Owned(id).locked == true end,
    GetPetInfoByPetID = function(id)
        local pet = Owned(id)
        if pet then return pet[2], nil, pet[3], nil, nil, nil, nil, "Species " .. pet[2], 1 end
    end,
    GetPetInfoBySpeciesID = function(species) return "Species " .. species, 1 end,
    GetPetAbilityList = function() return { 11, 12, 13, 21, 22, 23 } end,
}
local loaded = {}
BattleBuddyLoadout = {
    DropPet = function(slot, id) loaded[slot] = id; return true end,
    ChooseAbility = function() return true end,
}
for _, file in ipairs({ "Compatibility", "Store", "Persistence", "Teams", "Script/Parser", "Script/Share", "TeamStrings",
    "Alternatives", "TeamMenus", "TeamsPanel" }) do
    dofile(root .. "/BattleBuddy/" .. file .. ".lua")
end
BattleBuddyScript.SetLoadedTeam = function() end
local T, X, M, P = BattleBuddyTeams, BattleBuddyTeamStrings, BattleBuddyTeamMenus, BattleBuddyTeamsPanel
local draft
BattleBuddySaveTeamDialog = { Open = function(_, opts) draft = opts.draft; return true end }

local function Equal(a, b, what) assert(a == b, (what or "value") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local function Store() return assert(T.Initialize(BattleBuddyStore.New())) end
local function Team(store, name, pets, extra)
    local value = { name = name, pets = pets, tags = {} }
    for i, pet in ipairs(pets) do
        local record = Owned(pet)
        value.tags[i] = record and { speciesID = record[2], abilities = { 1, 0, 0 } } or {}
    end
    for key, item in pairs(extra or {}) do value[key] = item end
    return assert(T.CreateTeam(store, value))
end
local function Restore(store, text)
    local popup = M.Import(store, { dialog = function() end })
    assert(popup:Submit(text))
    local message = popup.message
    assert(popup:Submit(popup.text))
    return message
end
local function Load(store, name)
    BattleBuddyDB, loaded = store, {}
    local ok, reason = P.Load(assert(T.FindByName(store, name), name).teamID)
    assert(ok, reason)
    return P.message
end
local function Names(store)
    local names = {}
    for i, group in ipairs(T.ListGroups(store)) do names[i] = group.name end
    return table.concat(names, ", ")
end
local function Members(store, groupID)
    local names = {}
    for i, team in ipairs(T.ListTeams(store, groupID)) do names[i] = team.name end
    return table.concat(names, ", ")
end

local source = Store()
local mine = assert(T.CreateGroup(source, { name = "Mine" }))
local zulu = Team(source, "Zulu", { "BattlePet-best", "BattlePet-only", "BattlePet-third" })
local alpha = Team(source, "Alpha", { "BattlePet-only" })
assert(T.MoveTeam(source, alpha.teamID, "group:none", 2))
Team(source, "Liked", { "BattlePet-third" }, { favorite = true })
Team(source, "Grouped", { "BattlePet-best", "BattlePet-common" }, { groupID = mine.groupID })
local backup = assert(X.ExportBackup(source))

local restored = Store()
local message = Restore(restored, backup)
Equal(Names(restored), "Favorite Teams, Ungrouped Teams, Mine", "groups after a restore")
Equal(Members(restored, "group:favorites"), "Liked", "favorites")
Equal(T.FindByName(restored, "Liked").favorite, true, "favorite flag")
Equal(Members(restored, "group:none"), "Zulu, Alpha", "custom order")
assert(message:find("0 unresolved pets", 1, true), message)
Equal(Load(restored, "Zulu"), "", "message after loading a restored team")
Equal(loaded[1], "BattlePet-best", "highest level, quality and health")
Equal(loaded[2], "BattlePet-only")
Equal(loaded[3], "BattlePet-third")
Equal(T.FindByName(restored, "Zulu").pets[1], "BattlePet-best", "stored pet")
Equal(Load(restored, "Grouped"), "", "two pets of one species")
Equal(loaded[1], "BattlePet-best")
Equal(loaded[2], "BattlePet-hurt", "a second slot takes another pet")

Restore(restored, backup)
Equal(Names(restored), "Favorite Teams, Ungrouped Teams, Mine, Mine", "groups after restoring twice")
Equal(Members(restored, "group:none"), "Zulu, Alpha, Zulu (2), Alpha (2)", "existing order is kept")
Equal(Load(restored, "Zulu (2)"), "")

local sorted = Store()
Team(sorted, "Own", { "BattlePet-only" })
Restore(sorted, backup)
Equal(T.GetGroup(sorted, "group:none").sortMode, "alpha", "a group in use keeps its sort mode")

draft = nil
local popup = M.Import(Store(), { dialog = function() end })
assert(popup:Submit(assert(X.ExportTeam(source, zulu.teamID))))
Equal(draft.pets[1], "BattlePet-best", "single team draft")

-- Teams restored by earlier versions hold species IDs.
local old = Store()
assert(X.ApplyImport(old, assert(X.Import(old, backup))))
Equal(T.FindByName(old, "Zulu").pets[1], 10)
collections = 0
Equal(Load(old, "Zulu"), "", "message after loading a species team")
Equal(loaded[1], "BattlePet-best")
Equal(loaded[2], "BattlePet-only")
Equal(collections, 1, "collection reads per load")
Equal(T.FindByName(old, "Zulu").pets[1], 10, "loading must not rewrite the team")

local mixed = Store()
assert(T.CreateTeam(mixed, { name = "Mixed", pets = { 10, "BattlePet-best", 20 },
    tags = { { speciesID = 10 }, { speciesID = 10 }, { speciesID = 20 } } }))
Equal(Load(mixed, "Mixed"), "")
Equal(loaded[1], "BattlePet-hurt", "a saved pet is not taken by another slot")
Equal(loaded[2], "BattlePet-best")

local short = Store()
assert(T.CreateTeam(short, { name = "Short", pets = { 20, 20, 99 },
    tags = { { speciesID = 20 }, { speciesID = 20 }, { speciesID = 99 } } }))
Equal(Load(short, "Short"), "Missing pets: Species 20 (slot 2), Species 99 (slot 3)")
Equal(loaded[1], "BattlePet-only")
Equal(loaded[2], nil)
local barred = Store()
assert(T.CreateTeam(barred, { name = "Barred", pets = { 40, 40, 50 },
    tags = { { speciesID = 40 }, { speciesID = 40 }, { speciesID = 50 } } }))
Equal(Load(barred, "Barred"), "Missing pets: Species 40 (slot 2), Species 50 (slot 3)", "unusable pets")
Equal(loaded[1], "BattlePet-usable", "revoked and converting pets are passed over")
draft = nil
popup = M.Import(Store(), { dialog = function() end })
assert(popup:Submit(assert(X.ExportTeam(barred, T.FindByName(barred, "Barred").teamID))))
Equal(draft.pets[1], "BattlePet-usable", "import passes over unusable pets")
Equal(draft.pets[2], 40)
Equal(draft.pets[3], 50)

local caged = Store()
assert(T.CreateTeam(caged, { name = "Caged", pets = { "BattlePet-gone", "BattlePet-best", "BattlePet-sold" },
    tags = { { speciesID = 10 }, { speciesID = 10 }, { speciesID = 99 } } }))
Equal(Load(caged, "Caged"), "Missing pets: Species 99 (slot 3)", "a caged pet with another of its species")
Equal(loaded[1], "BattlePet-hurt")
Equal(loaded[2], "BattlePet-best")
Equal(T.FindByName(caged, "Caged").pets[1], "BattlePet-gone", "loading must not rewrite the team")

local special = Store()
assert(T.CreateTeam(special, { name = "Special", pets = { 0, "random:3", "BattlePet-gone" },
    tags = { { speciesID = 10 }, { speciesID = 20 }, {} } }))
Equal(Load(special, "Special"), "Missing pets: Species 10 (slot 1), Species 20 (slot 2), BattlePet-gone (slot 3)",
    "leveling, random and untagged slots take no substitute")
Equal(next(loaded), nil)
print("team_restore_test: ok")
