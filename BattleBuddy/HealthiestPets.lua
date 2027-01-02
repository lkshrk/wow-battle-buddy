-- luacheck: globals BattleBuddyCompatibility BattleBuddyAlternatives BattleBuddyConfig BattleBuddyLoadout BattleBuddyTeamsPanel BattleBuddyScript C_PetJournal C_PetBattles InCombatLockdown CreateFrame
BattleBuddyHealthiestPets = {}

local H, C = BattleBuddyHealthiestPets, BattleBuddyCompatibility

local function Read(callback, ...)
    if type(callback) ~= "function" then return end
    local function Results(ok, ...)
        if not ok then return end
        local values = {}
        for index = 1, select("#", ...) do values[index] = C.PublicValue((select(index, ...))) end
        return unpack(values, 1, select("#", ...))
    end
    return Results(pcall(callback, ...))
end

local function Number(value)
    value = C.PublicValueOfType(value, "number")
    if value and value == value and value >= 0 and value < math.huge then return value end
end

local function Collection()
    local pets, byID = BattleBuddyAlternatives.Collect(), {}
    for _, pet in ipairs(pets) do byID[pet.petID] = pet end
    return pets, byID
end

function H.Apply()
    if BattleBuddyConfig.GetSetting("loadHealthiestPets") ~= true then return true end
    if Read(InCombatLockdown) ~= false then return false, "Loadout changes are unavailable in combat." end
    if Read(C_PetBattles and C_PetBattles.IsInBattle) ~= false then
        return false, "Loadout changes are unavailable during a pet battle."
    end
    local collection, byID = Collection()
    local slots, reserved = {}, {}
    for index = 1, 3 do
        local id, a, b, c = Read(C_PetJournal and C_PetJournal.GetPetLoadOutInfo, index)
        id = C.PublicValueOfType(id, "string")
        slots[index] = { id = id, abilities = { Number(a), Number(b), Number(c) } }
        if id then reserved[id] = true end
    end
    for index, slot in ipairs(slots) do
        local mark = BattleBuddyLoadout.KeptSlot(index)
        local pet = slot.id and mark ~= 0 and mark ~= "ignored" and byID[slot.id] or nil
        local health, maximum = Number(pet and pet.health), Number(pet and pet.maxHealth)
        if health and maximum and health < maximum
            and slot.abilities[1] and slot.abilities[2] and slot.abilities[3] then
            local best, bestHealth = nil, health
            for _, candidate in ipairs(BattleBuddyAlternatives.Find(pet, collection)) do
                local copy, usable = candidate.pet, true
                local available = {}
                for _, ability in ipairs(copy.abilities) do available[ability] = true end
                for _, ability in ipairs(slot.abilities) do
                    if not available[ability] then usable = false end
                end
                if candidate.tier == 1 and not reserved[copy.petID] and usable
                    and copy.health and copy.maxHealth and copy.health > bestHealth
                    and BattleBuddyAlternatives.Loadable(copy.petID) then
                    best, bestHealth = copy, copy.health
                end
            end
            if best then
                local ok, reason = BattleBuddyLoadout.DropPet(index, best.petID, true)
                if not ok then return false, reason end
                reserved[slot.id] = nil
                reserved[best.petID] = true
                for tier, ability in ipairs(slot.abilities) do
                    ok, reason = BattleBuddyLoadout.ChooseAbility(index, tier, ability, true)
                    if not ok then return false, reason end
                end
            end
        end
    end
    return true
end

BattleBuddyTeamsPanel.afterLoad = function() return H.Apply() end
