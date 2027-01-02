BattleBuddyAlternatives = {}

local Alternatives = BattleBuddyAlternatives
local Compatibility = BattleBuddyCompatibility

local function Number(value)
    value = Compatibility.PublicValueOfType(value, "number")
    if value and value == value and value >= 0 and value < math.huge then return value end
end

local function Field(value, key)
    return Compatibility.ReadField(value, key)
end

local function Snapshot(value)
    local pet = { abilities = {}, abilityTypes = {} }
    pet.petID = Compatibility.PublicValueOfType(Field(value, "petID"), "string")
    for _, key in ipairs({ "speciesID", "family", "level", "quality", "health", "maxHealth", "breedID" }) do
        local raw, state = Field(value, key)
        pet[key] = Number(raw)
        if (key ~= "breedID" and pet[key] == nil) or state == "secret" or state == "restricted" then
            pet.unknown = true
        end
    end
    pet.unknown = pet.unknown or Field(value, "unknown") == true
    local abilities = Compatibility.PublicValueOfType(Field(value, "abilities"), "table")
    pet.abilitiesUnknown = not abilities or Field(value, "abilitiesUnknown") == true
    local types = Field(value, "abilityTypes")
    for index = 1, 6 do
        local raw, state = Field(abilities, index)
        local id = Number(raw)
        if id and id > 0 then
            pet.abilities[#pet.abilities + 1] = id
            pet.abilityTypes[id] = Number(Field(types, id))
            if not pet.abilityTypes[id] then pet.unknown = true end
        elseif raw ~= nil or (state ~= "unavailable" and state ~= "usable") then
            pet.abilitiesUnknown = true
        end
    end
    pet.unknown = pet.unknown or pet.abilitiesUnknown
    return pet
end

local function AbilitySet(pet)
    local ids, types = {}, {}
    for _, id in ipairs(pet.abilities) do
        ids[id] = true
        local kind = pet.abilityTypes[id]
        if kind then types[kind] = true end
    end
    return ids, types
end

local function Differences(slot, pet, missing)
    local differences = {}
    for _, key in ipairs({ "level", "quality", "family" }) do
        if slot[key] ~= nil and pet[key] ~= nil and slot[key] ~= pet[key] then
            differences[#differences + 1] = { kind = key, expected = slot[key], actual = pet[key] }
        end
    end
    if #missing > 0 and not pet.abilitiesUnknown and not slot.abilitiesUnknown then
        differences[#differences + 1] = { kind = "missingAbilities", abilityIDs = missing }
    end
    if pet.health == 0 then
        differences[#differences + 1] = { kind = "dead" }
    elseif pet.health and pet.maxHealth and pet.health < pet.maxHealth then
        differences[#differences + 1] = { kind = "injured" }
    end
    return differences
end

function Alternatives.Find(slot, collection)
    slot = Snapshot(slot)
    collection = Compatibility.PublicValueOfType(collection, "table") or {}
    local chosen = AbilitySet(slot)
    local results = {}
    for index = 1, #collection do
        local pet = Snapshot(Field(collection, index))
        if pet.petID and pet.petID ~= slot.petID then
            local available, types = AbilitySet(pet)
            local matches, missing, sameTypes, count = 0, {}, not slot.abilitiesUnknown, 0
            for id in pairs(chosen) do
                count = count + 1
                if available[id] then matches = matches + 1 else missing[#missing + 1] = id end
                local kind = slot.abilityTypes[id]
                if not kind or not types[kind] then sameTypes = false end
            end
            local tier
            if slot.speciesID and pet.speciesID == slot.speciesID then tier = 1
            elseif slot.speciesID and pet.speciesID and matches > 0 then tier = 2
            elseif slot.family and pet.family == slot.family and count > 0 and sameTypes then tier = 3 end
            if tier then
                table.sort(missing)
                results[#results + 1] = { pet = pet, tier = tier, differences = Differences(slot, pet, missing),
                    matches = matches, order = index,
                    unknown = pet.unknown or (slot.breedID ~= nil and pet.breedID == nil) }
            end
        end
    end
    table.sort(results, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.unknown ~= b.unknown then return not a.unknown end
        if a.tier == 2 and a.matches ~= b.matches then return a.matches > b.matches end
        for _, key in ipairs({ "level", "quality", "health" }) do
            local left, right = a.pet[key], b.pet[key]
            if left ~= right then
                if left == nil then return false end
                if right == nil then return true end
                return left > right
            end
        end
        return a.order < b.order
    end)
    for _, result in ipairs(results) do result.matches, result.order, result.unknown = nil, nil, nil end
    return results
end

local function Journal(name, ...)
    local api = Compatibility.PublicValueOfType(Field(C_PetJournal, name), "function")
    if not api then return end
    local ok, a, b, c, d, e = pcall(api, ...)
    if not ok then return end
    return Compatibility.PublicValue(a), Compatibility.PublicValue(b), Compatibility.PublicValue(c),
        Compatibility.PublicValue(d), Compatibility.PublicValue(e)
end

function Alternatives.Collect()
    local pets = {}
    local ids = Compatibility.PublicValueOfType(Journal("GetOwnedPetIDs"), "table") or {}
    for index = 1, #ids do
        local id = Compatibility.PublicValueOfType(Field(ids, index), "string")
        if id then
            local info = Journal("GetPetInfoTableByPetID", id)
            local canBattle = Compatibility.PublicValueOfType(Field(info, "canBattle"), "boolean")
            if canBattle ~= false then
                local health, maxHealth, _, _, quality = Journal("GetPetStats", id)
                local pet = { petID = id, speciesID = Number(Field(info, "speciesID")),
                    family = Number(Field(info, "petType")), level = Number(Field(info, "petLevel")),
                    health = Number(health), maxHealth = Number(maxHealth), quality = Number(quality),
                    abilities = {}, abilityTypes = {}, unknown = canBattle == nil }
                local abilities
                if pet.speciesID then abilities = Journal("GetPetAbilityListTable", pet.speciesID) end
                abilities = Compatibility.PublicValueOfType(abilities, "table")
                pet.abilitiesUnknown = not abilities
                for abilityIndex = 1, 6 do
                    local entry, state = Field(abilities, abilityIndex)
                    if entry ~= nil or state == "secret" or state == "restricted" then
                        local abilityID, level = Number(Field(entry, "abilityID")), Number(Field(entry, "level"))
                        if not abilityID or not level or not pet.level then
                            pet.abilitiesUnknown = true
                        elseif pet.level >= level then
                            pet.abilities[#pet.abilities + 1] = abilityID
                            local _, _, kind = Journal("GetPetAbilityInfo", abilityID)
                            pet.abilityTypes[abilityID] = Number(kind)
                        end
                    end
                end
                pets[#pets + 1] = Snapshot(pet)
            end
        end
    end
    return pets
end

local function Stronger(a, b)
    for _, key in ipairs({ "level", "quality", "health" }) do
        local left, right = a[key] or 0, b[key] or 0
        if left ~= right then return left > right end
    end
    return false
end

function Alternatives.Loadable(petID)
    return Journal("PetIsRevoked", petID) == false and Journal("PetIsLockedForConvert", petID) == false
end

local function CanUse(pet, choices)
    local _, levels = Journal("GetPetAbilityList", pet.speciesID)
    for tier, choice in ipairs(choices or {}) do
        if choice > 0 then
            local level = Number(Field(levels, tier + (choice - 1) * 3))
            if not level or not pet.level or pet.level < level then return false end
        end
    end
    return true
end

function Alternatives.Resolver(collect)
    local pets
    return function(speciesID, used, choices)
        if type(speciesID) ~= "number" or speciesID <= 0 then return end
        pets = pets or (collect or Alternatives.Collect)()
        local best
        for _, pet in ipairs(pets) do
            if pet.speciesID == speciesID and not used[pet.petID] and (not best or Stronger(pet, best))
                and Alternatives.Loadable(pet.petID) then best = pet end
        end
        if best and CanUse(best, choices) then return best.petID end
    end
end

function Alternatives.SpeciesName(speciesID)
    local name = speciesID and Compatibility.PublicValueOfType(Journal("GetPetInfoBySpeciesID", speciesID), "string")
    return name ~= "" and name or nil
end

local function ChosenAbilities(tag, speciesID)
    local list, ids = speciesID and Journal("GetPetAbilityList", speciesID), {}
    for tier, choice in ipairs(tag.abilities or {}) do
        local id = choice > 0 and Number(Field(list, tier + (choice - 1) * 3))
        if id then ids[#ids + 1] = id end
    end
    return ids
end

local function IsPet(value)
    return type(value) == "number" and value > 0 or type(value) == "string" and value:match("^BattlePet%-.+") ~= nil
end

function Alternatives.ForSlot(store, teamID, slotIndex)
    local team = BattleBuddyTeams.GetTeam(store, teamID)
    if not team then return nil, "This team no longer exists." end
    return Alternatives.ForTeam(team, slotIndex)
end

function Alternatives.ForTeam(team, slotIndex)
    local id, tag = team.pets[slotIndex], team.tags[slotIndex] or {}
    if not IsPet(id) then return nil, "This slot has no pet to replace." end
    local taken, slot, candidates = {}, nil, {}
    for _, member in ipairs(team.pets) do taken[member] = true end
    for _, pet in ipairs(Alternatives.Collect()) do
        if pet.petID == id then slot = pet
        elseif not taken[pet.petID] and Journal("PetIsRevoked", pet.petID) ~= true
            and Journal("PetIsLockedForConvert", pet.petID) ~= true then candidates[#candidates + 1] = pet end
    end
    if not slot then
        local species = tag.speciesID or type(id) == "number" and id or nil
        local _, _, family = Journal("GetPetInfoBySpeciesID", species)
        slot = { speciesID = species, family = Number(family) }
    end
    slot.abilities, slot.abilityTypes = ChosenAbilities(tag, slot.speciesID), {}
    for _, ability in ipairs(slot.abilities) do
        local _, _, kind = Journal("GetPetAbilityInfo", ability)
        slot.abilityTypes[ability] = Number(kind)
    end
    slot.abilitiesUnknown = false
    return Alternatives.Find(slot, candidates), slot
end

function Alternatives.Describe(result)
    local texts = {}
    if not result.pet.level then texts[1] = "level unknown" end
    for _, difference in ipairs(result.differences) do
        local kind, text = difference.kind
        if kind == "level" then text = "level " .. difference.actual .. " instead of " .. difference.expected
        elseif kind == "quality" or kind == "family" then
            local prefix = kind == "quality" and "BATTLE_PET_BREED_QUALITY" or "BATTLE_PET_NAME_"
            text = (_G[prefix .. difference.actual] or "?") .. " instead of " .. (_G[prefix .. difference.expected] or "?")
        elseif kind == "missingAbilities" then
            local names = {}
            for index, id in ipairs(difference.abilityIDs) do
                names[index] = Compatibility.PublicValueOfType(Journal("GetPetAbilityInfo", id), "string") or "unknown ability"
            end
            text = "lacks " .. table.concat(names, ", ")
        else text = kind end
        texts[#texts + 1] = text
    end
    if #texts == 0 then return "No differences" end
    return (table.concat(texts, ", "):gsub("^%l", string.upper))
end

--- The tag of a pet that takes over a slot, with the chosen abilities it also has.
function Alternatives.Retag(tag, petID)
    local species, _, level = Journal("GetPetInfoByPetID", petID)
    species, level = Number(species), Number(level)
    if not species or species == 0 then return {} end
    local old = tag.speciesID
    local list, levels = Journal("GetPetAbilityList", species)
    local choices = { 0, 0, 0 }
    for _, ability in ipairs(ChosenAbilities(tag, old)) do
        for position = 1, 6 do
            local tier, required = (position - 1) % 3 + 1, Number(Field(levels, position))
            if choices[tier] == 0 and Number(Field(list, position)) == ability and level and required and level >= required then
                choices[tier] = position > 3 and 2 or 1
                break
            end
        end
    end
    return { speciesID = species, abilities = choices }
end

function Alternatives.Apply(team, slotIndex, petID, confirmed)
    if Compatibility.PublicValue(confirmed) ~= true then return nil, "confirmation_required" end
    slotIndex = Number(slotIndex)
    petID = Compatibility.PublicValueOfType(petID, "string")
    local teamID = Compatibility.PublicValueOfType(Field(team, "teamID"), "string")
    if not slotIndex or slotIndex < 1 or slotIndex > 3 or slotIndex % 1 ~= 0
        or not petID or not petID:match("^BattlePet%-.+") then return nil, "invalid_slot_or_pet" end
    if not teamID or type(BattleBuddyDB) ~= "table" or type(BattleBuddyDB.teamsByID) ~= "table" then
        return nil, "unknown_team"
    end
    local current = BattleBuddyTeams.GetTeam(BattleBuddyDB, teamID)
    if not current then return nil, "unknown_team" end
    if not current.pets[slotIndex] then return nil, "invalid_slot_or_pet" end
    for index, member in ipairs(current.pets) do
        if index ~= slotIndex and member == petID then return nil, "pet_already_in_team" end
    end
    current.pets[slotIndex] = petID
    current.tags[slotIndex] = Alternatives.Retag(current.tags[slotIndex] or {}, petID)
    return BattleBuddyTeams.EditTeam(BattleBuddyDB, teamID, { pets = current.pets, tags = current.tags })
end
