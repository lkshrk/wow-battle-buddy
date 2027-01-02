local root = (... or ".")
issecretvalue = function() return false end
canaccessvalue = function() return true end
local owned, barred = {}, {}
local function Own(id, species, family, level, quality, health, extra)
    owned[#owned + 1] = { id = id, species = species, family = family, level = level, quality = quality, health = health }
    for key, value in pairs(extra or {}) do owned[#owned][key] = value end
end
local function Find(id) for _, pet in ipairs(owned) do if pet.id == id then return pet end end end
C_PetJournal = {
    GetOwnedPetIDs = function()
        local ids = {}
        for i, pet in ipairs(owned) do ids[i] = pet.id end
        return ids
    end,
    GetPetInfoTableByPetID = function(id)
        local pet, canBattle = Find(id), nil
        if pet.canBattle ~= "unknown" then canBattle = pet.canBattle ~= false end
        return { speciesID = pet.species, petType = pet.family, petLevel = pet.level, canBattle = canBattle }
    end,
    GetPetStats = function(id) local pet = Find(id); return pet.health, 1000, 200, 200, pet.quality end,
    GetPetAbilityListTable = function() return {} end,
    PetIsRevoked = function(id) return Find(id).revoked == true end,
    PetIsLockedForConvert = function() return false end,
    PetIsSummonable = function(id) return not barred[id] end,
}
dofile(root .. "/BattleBuddy/Compatibility.lua")
dofile(root .. "/BattleBuddy/Alternatives.lua")
dofile(root .. "/BattleBuddy/RandomPet.lua")
local function Pick(family, excluded, teamed)
    return BattleBuddyRandomPet.Pick(family, excluded, teamed, BattleBuddyAlternatives.Collect())
end
local function Equal(a, b, what) assert(a == b, (what or "value") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end

Equal(Pick(0, {}, {}), nil, "an empty collection")

Own("cub", 1, 3, 10, 4, 1000)
Own("grown", 2, 8, 25, 3, 1000)
Own("rare", 3, 8, 25, 4, 400)
Equal(Pick(0, {}, {}), "rare", "quality beats health")
Equal(Pick(0, { rare = true }, {}), "grown", "level beats quality")
Equal(Pick(3, {}, {}), "cub", "the family beats level")
Equal(Pick(5, {}, {}), "rare", "a family without pets is no filter")
Equal(Pick(0, { rare = true, grown = true, cub = true }, {}), nil, "everything excluded")

Own("free", 4, 8, 25, 4, 400)
Equal(Pick(0, {}, { rare = true }), "free", "a pet without a team comes first")
Equal(Pick(0, { free = true }, { rare = true }), "rare", "a pet in a team is still allowed")
Own("fit", 5, 8, 25, 4, 1000)
Equal(Pick(0, {}, { rare = true }), "fit", "full health comes before hurt")
Equal(Pick(0, {}, { fit = true, rare = true }), "free", "no team beats full health")

for _, bad in ipairs({ { health = 0 }, { canBattle = false }, { revoked = true }, { species = 1426 } }) do
    local species, health = bad.species or 9, bad.health or 1000
    owned = {}
    Own("bad", species, 8, 25, 4, health, { canBattle = bad.canBattle, revoked = bad.revoked })
    Equal(Pick(0, {}, {}), nil, "a pet that must not be picked")
end
owned = {}
Own("busy", 9, 8, 25, 4, 1000)
barred.busy = true
Equal(Pick(0, {}, {}), nil, "a pet that cannot be summoned")

owned = {}
Own("caged", 9, 8, 25, 4, 1000)
Own("spare", 9, 8, 24, 4, 1000)
PetJournal_IsPendingCage = function(id) return id == "caged" end
Equal(Pick(0, {}, {}), "spare", "a pet that is being caged")
PetJournal_IsPendingCage = nil
owned[1].canBattle = "unknown"
Equal(Pick(0, {}, {}), "spare", "a pet that may not be able to battle")

owned = {}
for index = 1, 4 do Own("twin" .. index, index, 8, 25, 4, 1000) end
Own("weak", 9, 8, 24, 4, 1000)
local seen, original = {}, math.random
for index = 1, 4 do
    math.random = function(count) Equal(count, 4, "the pets to draw from"); return index end
    seen[Pick(0, {}, {})] = true
end
math.random = original
for index = 1, 4 do assert(seen["twin" .. index], "twin " .. index .. " was never drawn") end
print("ok")
