-- luacheck: globals BattleBuddyCompatibility BattleBuddyAlternatives C_PetJournal PetJournal_IsPendingCage
BattleBuddyRandomPet = {}

local Random = BattleBuddyRandomPet
local Compatibility, Alternatives = BattleBuddyCompatibility, BattleBuddyAlternatives

-- Rematch never draws this species either.
local BARRED_SPECIES = 1426

local function Journal(name, petID)
    local call = Compatibility.ReadField(C_PetJournal, name)
    if type(call) ~= "function" then return end
    local ok, result = pcall(call, petID)
    if ok then return (Compatibility.PublicValue(result)) end
end

function Random.Usable(petID)
    if Journal("PetIsSummonable", petID) ~= true then return false end
    local info = Journal("GetPetInfoTableByPetID", petID)
    if Compatibility.PublicValueOfType(Compatibility.ReadField(info, "canBattle"), "boolean") ~= true then return false end
    if PetJournal_IsPendingCage and PetJournal_IsPendingCage(petID) then return false end
    return Alternatives.Loadable(petID)
end

local function Rank(pet, family, teamed)
    return { family > 0 and pet.family == family and 1 or 0, pet.level or 0, pet.quality or 0,
        teamed[pet.petID] and 0 or 1, pet.health and pet.health == pet.maxHealth and 1 or 0 }
end

local function Compare(a, b)
    for index = 1, #a do
        if a[index] ~= b[index] then return a[index] - b[index] end
    end
    return 0
end

--- Draws one of the best owned pets; family 0 means any, and another family only ranks lower.
function Random.Pick(family, excluded, teamed, pets)
    local best, rank = {}, nil
    for _, pet in ipairs(pets) do
        local id = pet.petID
        if id and not excluded[id] and pet.speciesID ~= BARRED_SPECIES and pet.health ~= 0 then
            local own = Rank(pet, family, teamed)
            local order = rank and Compare(own, rank) or 1
            if order >= 0 and Random.Usable(id) then
                if order > 0 then best, rank = {}, own end
                best[#best + 1] = id
            end
        end
    end
    if #best > 0 then return best[math.random(#best)] end
end
