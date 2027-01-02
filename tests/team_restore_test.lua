local root = (... or ".")
InCombatLockdown = function() return false end
BATTLE_PET_NAME_3 = "Flying"
issecretvalue = function() return false end
canaccessvalue = function() return true end
C_PetBattles = { IsInBattle = function() return false end, GetPVPMatchmakingInfo = function() end }

-- { petID, speciesID, level, quality, health }
local owned = {
    { "BattlePet-low", 10, 3, 4, 300 },
    { "BattlePet-hurt", 10, 25, 4, 100 },
    { "BattlePet-best", 10, 25, 4, 1400 },
    { "BattlePet-common", 10, 25, 2, 1500 },
    { "BattlePet-only", 20, 25, 3, 900 },
    { "BattlePet-third", 30, 1, 1, 100, family = 3 },
    { "BattlePet-revoked", 40, 25, 4, 1500, revoked = true },
    { "BattlePet-converting", 40, 25, 4, 1500, locked = true },
    { "BattlePet-usable", 40, 25, 3, 900 },
    { "BattlePet-barred", 50, 25, 4, 1500, revoked = true },
    { "BattlePet-cub", 60, 1, 4, 100 },
    { "BattlePet-grown", 70, 25, 4, 100 },
    { "BattlePet-young", 70, 1, 4, 100 },
    { "BattlePet-worn", 80, 25, 4, 900 },
    { "BattlePet-struck", 80, 25, 4, 1500, revoked = true },
    { "BattlePet-solo", 90, 25, 4, 1500 },
}
local function Owned(id)
    for _, pet in ipairs(owned) do if pet[1] == id then return pet end end
end
local collections = 0
local loaded, chosen, lockedSlot = {}, {}, nil
C_PetJournal = {
    GetOwnedPetIDs = function()
        collections = collections + 1
        local ids = {}
        for i, pet in ipairs(owned) do ids[i] = pet[1] end
        return ids
    end,
    GetPetInfoTableByPetID = function(id)
        local pet = Owned(id)
        return { speciesID = pet[2], petType = pet.family or 1, petLevel = pet[3], canBattle = true }
    end,
    GetPetStats = function(id)
        local pet = Owned(id)
        return pet[5], 1500, 200, 200, pet[4]
    end,
    GetPetAbilityListTable = function()
        local list = {}
        for i, id in ipairs({ 11, 12, 13, 21, 22, 23 }) do
            list[i] = { abilityID = id, level = ({ 1, 2, 4, 10, 15, 20 })[i] }
        end
        return list
    end,
    GetPetAbilityInfo = function() return "Ability", 1, 1 end,
    PetIsRevoked = function(id) return Owned(id).revoked == true end,
    PetIsLockedForConvert = function(id) return Owned(id).locked == true end,
    PetIsSummonable = function() return true end,
    GetPetInfoByPetID = function(id)
        local pet = Owned(id)
        if pet then return pet[2], nil, pet[3], 0, 100, 1, false, "Species " .. pet[2], 1, 1, nil, nil, nil, nil, true end
    end,
    GetPetInfoBySpeciesID = function(species) return "Species " .. species, 1 end,
    GetPetAbilityList = function() return { 11, 12, 13, 21, 22, 23 }, { 1, 2, 4, 10, 15, 20 } end,
    IsJournalUnlocked = function() return true end,
    SetPetLoadOutInfo = function(slot, id)
        for other = 1, 3 do
            if other ~= slot and loaded[other] == id then loaded[other], chosen[other] = loaded[slot], chosen[slot] end
        end
        loaded[slot], chosen[slot] = id, {}
    end,
    GetPetLoadOutInfo = function(slot)
        local picks = chosen[slot] or {}
        return loaded[slot], picks[1], picks[2], picks[3], slot == lockedSlot
    end,
    SetAbility = function(slot, tier, ability) chosen[slot][tier] = ability end,
}
for _, file in ipairs({ "Compatibility", "Store", "Persistence", "Teams", "Script/Parser", "Script/Share", "TeamStrings",
    "Alternatives", "RandomPet", "TeamMenus", "TeamsPanel" }) do
    dofile(root .. "/BattleBuddy/" .. file .. ".lua")
end
local enterWorld
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, _, handler) enterWorld = handler end }
end
dofile(root .. "/BattleBuddy/Loadout.lua")
enterWorld(nil, "PLAYER_ENTERING_WORLD")
CreateFrame = nil
local attached, afterLoads = nil, 0
BattleBuddyScript.SetLoadedTeam = function(_, id) attached = id end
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
local function Load(store, name, start)
    BattleBuddyDB, loaded, chosen, attached = store, { unpack(start or {}, 1, 3) }, {}, nil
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
local unfillable = "BattleBuddy does not fill these slots yet: "
Equal(Load(special, "Special"), "Missing pets: BattlePet-gone (slot 3); " .. unfillable
    .. "leveling pet (slot 1)", "leveling and untagged slots take no substitute")
Equal(loaded[1], nil)
Equal(loaded[2], "BattlePet-third", "the random slot prefers the requested family")

local queued = Store()
assert(T.CreateTeam(queued, { name = "Queued", pets = { "BattlePet-best", 0, "random:3" },
    tags = { { speciesID = 10 }, {}, {} }, script = "standby" }))
assert(T.CreateTeam(queued, { name = "Any", pets = { "random:0", "ignored", "empty" }, tags = { {}, {}, {} } }))
local requeued = Store()
message = Restore(requeued, assert(X.ExportBackup(queued)))
assert(message:find("0 unresolved pets", 1, true), message)
Equal(Load(requeued, "Queued", { nil, "BattlePet-only", "BattlePet-third" }),
    unfillable .. "leveling pet (slot 2)", "restored leveling and random slots")
Equal(attached, T.FindByName(requeued, "Queued").teamID, "script of a team with leveling slots")
Equal(loaded[2], "BattlePet-only", "a leveling slot keeps its pet")
Equal(loaded[3], "BattlePet-solo", "a random slot gets a pet")
Equal(T.FindByName(requeued, "Queued").pets[2], 0, "stored leveling slot")
Equal(T.FindByName(requeued, "Queued").pets[3], "random:3", "stored random slot")
Equal(Load(requeued, "Any", { "BattlePet-solo" }), "", "a random slot of any family")
assert(loaded[1] and loaded[1] ~= "BattlePet-solo", "a random slot kept the pet it had")
do
    local triple = Store()
    assert(T.CreateTeam(triple, { name = "Triple", pets = { "random:0", "random:0", "random:0" }, tags = { {}, {}, {} } }))
    Team(triple, "Holder", { "BattlePet-solo" })
    Equal(Load(triple, "Triple"), "", "three random slots")
    Equal(loaded[1], "BattlePet-solo", "a pet in a team counts when all slots are random")
    assert(loaded[2] and loaded[3] and loaded[1] ~= loaded[2] and loaded[2] ~= loaded[3] and loaded[1] ~= loaded[3],
        "random slots share a pet")
    Team(triple, "Pair", { "random:0", "BattlePet-third" })
    assert(Load(triple, "Pair") == "" and loaded[1] and loaded[1] ~= "BattlePet-solo", "a pet in a team came before a free one")
    local every = {}
    for index, pet in ipairs(owned) do every[index] = pet end
    for index = #owned, 1, -1 do if owned[index][1] ~= "BattlePet-third" then table.remove(owned, index) end end
    Equal(Load(triple, "Pair"), "No pet available: random pet (slot 1)", "nothing to draw from")
    local idle = C_PetBattles.GetPVPMatchmakingInfo
    for index, pet in ipairs(every) do owned[index] = pet end
    C_PetBattles.GetPVPMatchmakingInfo = function() return "queued" end
    loaded, attached = {}, "previous"
    Equal((P.Load(T.FindByName(triple, "Triple").teamID)), false, "a load while queued")
    assert(P.message:find("matchmaking", 1, true) and not P.message:find("No pet available", 1, true), P.message)
    Equal(attached, "previous", "the loaded team after a refused load")
    C_PetBattles.GetPVPMatchmakingInfo = idle
    collections = 0
    Load(triple, "Triple")
    Equal(collections, 1, "collection reads for three random slots")
    local pair = T.FindByName(triple, "Pair").teamID
    Load(triple, "Pair")
    BattleBuddyScript.SetLoadedTeam(triple, pair)
    local drawn, draw = loaded[1], math.random
    math.random = function(count) return count end
    for turn = 1, 3 do
        assert(P.ReloadIfLoaded(triple, pair))
        Equal(loaded[1], drawn, "the drawn pet after reload " .. turn)
    end
    math.random = draw
    for index, pet in ipairs(every) do owned[index] = pet end
end
P.afterLoad = function() afterLoads = afterLoads + 1; return true end
local function LoadsShort(store, name, expected)
    local before = afterLoads
    Equal(Load(store, name), expected, name)
    Equal(attached, T.FindByName(store, name).teamID, name .. " script")
    Equal(afterLoads, before + 1, name .. " afterLoad")
end
local function Picks(slot)
    local picks = chosen[slot] or {}
    return tostring(picks[1]) .. " " .. tostring(picks[2]) .. " " .. tostring(picks[3])
end
local full = { abilities = { 1, 1, 1 } }
local function Tagged(species) return { speciesID = species, abilities = full.abilities } end

local young = Store()
assert(T.CreateTeam(young, { name = "Caged cub", pets = { "BattlePet-gone" }, tags = { Tagged(60) } }))
LoadsShort(young, "Caged cub", "Missing abilities: Species 60 (slot 1)")
Equal(loaded[1], "BattlePet-cub")
Equal(Picks(1), "11 nil nil", "the abilities its level allows")
assert(T.CreateTeam(young, { name = "Species cub", pets = { 60, 20 }, tags = { Tagged(60), Tagged(20) } }))
LoadsShort(young, "Species cub", "Missing abilities: Species 60 (slot 1)")
Equal(Picks(2), "11 12 13")

lockedSlot = 1
LoadsShort(young, "Species cub", "Not unlocked yet: slot 1")
Equal(loaded[2], "BattlePet-only")
lockedSlot = nil

local imported = Store()
Restore(imported, assert(X.ExportBackup(young)))
Equal(T.FindByName(imported, "Species cub").pets[1], 60, "an under-level copy is not stored")
Equal(T.FindByName(imported, "Species cub").pets[2], "BattlePet-only")
LoadsShort(imported, "Species cub", "Missing abilities: Species 60 (slot 1)")
Equal(loaded[1], "BattlePet-cub")

draft = nil
popup = M.Import(Store(), { dialog = function() end })
assert(popup:Submit(assert(X.ExportTeam(young, T.FindByName(young, "Species cub").teamID))))
Equal(draft.pets[1], 60, "single team draft with an under-level copy")

local pair = Store()
assert(T.CreateTeam(pair, { name = "Pair", pets = { 70, 70 }, tags = { Tagged(70), Tagged(70) } }))
local copy = Store()
Restore(copy, assert(X.ExportBackup(pair)))
Equal(T.FindByName(copy, "Pair").pets[1], "BattlePet-grown")
Equal(T.FindByName(copy, "Pair").pets[2], 70)
LoadsShort(copy, "Pair", "Missing abilities: Species 70 (slot 2)")
Equal(loaded[2], "BattlePet-young")

local both = Store()
assert(T.CreateTeam(both, { name = "Both", pets = { 60, 99 }, tags = { Tagged(60), Tagged(99) } }))
LoadsShort(both, "Both", "Missing pets: Species 99 (slot 2); Missing abilities: Species 60 (slot 1)")

-- A saved pet that is still owned keeps failing as before.
local owner = Store()
assert(T.CreateTeam(owner, { name = "Owned cub", pets = { "BattlePet-cub" }, tags = { Tagged(60) } }))
BattleBuddyDB, loaded, chosen, attached = owner, {}, {}, nil
local before = afterLoads
Equal((P.Load(T.FindByName(owner, "Owned cub").teamID)), false)
Equal(P.message, "This ability is not available at the pet's level.; This ability is not available at the pet's level.")
Equal(attached, nil)
Equal(afterLoads, before)
P.afterLoad = nil
-- X is not in any team here; the only species 90 pet sits in slot 2.
local X1, solo = "BattlePet-third", "BattlePet-solo"
local function Slots(a, b, c, what)
    Equal(loaded[1], a, what .. " slot 1")
    Equal(loaded[2], b, what .. " slot 2")
    Equal(loaded[3], c, what .. " slot 3")
end
local function Saved(pets)
    local store, tags = Store(), {}
    for i, pet in ipairs(pets) do tags[i] = (pet == "BattlePet-gone" or pet == 90 or pet == 99) and
        { speciesID = pet == 99 and 99 or 90 } or {} end
    assert(T.CreateTeam(store, { name = "Kept", pets = pets, tags = tags }))
    return store
end
for _, left in ipairs({ "ignored", "empty", 0 }) do
    local second = left == 0 and "; " .. unfillable .. "leveling pet (slot 2)" or ""
    Equal(Load(Saved({ "BattlePet-gone", left }), "Kept", { X1, solo }),
        "Missing pets: Species 90 (slot 1)" .. second, "stand-in beside " .. left)
    Slots(X1, solo, nil, "beside " .. left)
end
Equal(Load(Saved({ "BattlePet-gone", "random:3" }), "Kept", { X1, solo }), "", "stand-in out of a random slot")
Equal(loaded[1], solo, "the stand-in")
assert(loaded[2] and loaded[2] ~= solo and loaded[2] ~= X1, "the random slot was not drawn again")
Equal(Load(Saved({ "BattlePet-gone" }), "Kept", { X1, solo }), "Missing pets: Species 90 (slot 1)", "no second slot")
Slots(X1, solo, nil, "no second slot")
Equal(Load(Saved({ 90, "ignored" }), "Kept", { X1, solo }), "Missing pets: Species 90 (slot 1)", "species slot")
Slots(X1, solo, nil, "species slot")
Equal(Load(Saved({ 90, 99 }), "Kept", { X1, solo }), "Missing pets: Species 90 (slot 1), Species 99 (slot 2)",
    "beside a slot that stays unfilled")
Slots(X1, solo, nil, "beside a slot that stays unfilled")
Equal(Load(Saved({ 90, "ignored" }), "Kept", { solo, X1 }), "", "stand-in already in its own slot")
Slots(solo, X1, nil, "own slot")
Equal(Load(Saved({ 90, "BattlePet-third" }), "Kept", { X1, solo }), "", "stand-in from a slot the team fills")
Slots(solo, X1, nil, "filled slot")
-- The saved pet in slot 1 moves the species 90 pet into the ignored slot before a stand-in is picked.
Equal(Load(Saved({ "BattlePet-only", 90, "ignored" }), "Kept", { solo, "BattlePet-grown", "BattlePet-only" }),
    "Missing pets: Species 90 (slot 2)", "a pet moved into an ignored slot")
Slots("BattlePet-only", "BattlePet-grown", solo, "moved into ignored")

-- A load that fails anyway takes no stand-in.
local function Fails(start, pets, abilities, expected, what)
    local store, tags = Store(), {}
    for i, pet in ipairs(pets) do
        tags[i] = pet == "BattlePet-gone" and { speciesID = 90 } or abilities[i] or {}
    end
    local team = assert(T.CreateTeam(store, { name = "Fails", pets = pets, tags = tags }))
    BattleBuddyDB, loaded, chosen, attached = store, { unpack(start, 1, 3) }, {}, "previous"
    Equal((P.Load(team.teamID)), false, what)
    Equal(P.message, expected, what .. " message")
end
local absent = "; Missing pets: Species 90 (slot 1)"
local unavailable = "This pet is unavailable for battles." .. absent
Fails({ nil, solo }, { "BattlePet-gone", "BattlePet-barred", "ignored" }, {}, unavailable, "revoked saved pet")
Slots(nil, solo, nil, "revoked saved pet")
Equal(attached, "previous", "revoked saved pet script")
Fails({}, { "BattlePet-gone", "BattlePet-converting", "ignored" }, {}, unavailable, "converting saved pet")
Slots(nil, nil, nil, "converting saved pet")
Equal(attached, "previous", "converting saved pet script")
lockedSlot = 3
Equal(Load(Saved({ "BattlePet-best", "ignored", "BattlePet-third" }), "Kept", {}), "Not unlocked yet: slot 3", "locked slot")
Slots("BattlePet-best", nil, nil, "locked slot")
lockedSlot = nil
Fails({}, { "BattlePet-gone", "ignored", "BattlePet-cub" }, { [3] = Tagged(60) },
    "This ability is not available at the pet's level.; This ability is not available at the pet's level." .. absent,
    "missing saved ability")
Slots(nil, nil, "BattlePet-cub", "missing saved ability")
Equal(attached, nil, "missing saved ability script")
Fails({}, { "BattlePet-barred", "random:0", "ignored" }, {}, "This pet is unavailable for battles.",
    "failing load with a random slot")
Slots(nil, nil, nil, "failing load with a random slot")
Fails({ nil, solo }, { 0, "BattlePet-barred", "ignored" }, {}, "This pet is unavailable for battles.; " .. unfillable
    .. "leveling pet (slot 1)", "failing load with a leveling slot")

do
    local store = Store()
    local one = Team(store, "One", { "BattlePet-low", "BattlePet-only", "BattlePet-third" })
    Team(store, "Two", { "BattlePet-low", "BattlePet-only", "BattlePet-third" })
    local text = assert(X.ExportBackup(store))
    local function Import(choice, value)
        local popup = M.Import(store, { dialog = function() end })
        assert(popup:Submit(value or text))
        if choice then popup.conflicts = choice end
        assert(popup:Submit(popup.text))
        return popup
    end
    Load(store, "One"); Equal(attached, one.teamID)
    Import("copy"); Equal(attached, one.teamID, "copies leave the loaded team alone")
    Import("replace"); Equal(attached, nil, "a replaced team is no longer loaded")
    local warned = M.Import(store, { dialog = function() end })
    assert(warned:Submit(text))
    assert(warned.message:find("notes, script, targets", 1, true) and warned.message:find("win record", 1, true), warned.message)
end

BattleBuddyConfig = { GetSetting = function(key) return key == "loadHealthiestPets" end }
dofile(root .. "/BattleBuddy/HealthiestPets.lua")
local healthiest, results = P.afterLoad, {}
P.afterLoad = function()
    local ok, reason = healthiest()
    results[#results + 1] = ok
    return ok, reason
end
local function LoadsHealthiest(what)
    local store = Store()
    assert(T.CreateTeam(store, { name = "Worn", pets = { "BattlePet-gone" }, tags = { Tagged(80) } }))
    Equal(Load(store, "Worn"), "", what)
    Equal(attached, T.FindByName(store, "Worn").teamID, what .. " script")
    Equal(results[#results], true, what .. " healthiest pets")
end
LoadsHealthiest("healthier revoked copy")
Equal(loaded[1], "BattlePet-worn")
local struck = Owned("BattlePet-struck")
struck.revoked, struck.locked = nil, true
LoadsHealthiest("healthier converting copy")
Equal(loaded[1], "BattlePet-worn")
struck.locked = nil
local worn = Owned("BattlePet-worn")
worn[3], struck[3] = 25, 24
LoadsHealthiest("healthier usable copy")
Equal(loaded[1], "BattlePet-struck", "healthiest pets still swaps to a usable copy")
print("team_restore_test: ok")
