BattleBuddyBreeds = {}
local Breeds = BattleBuddyBreeds

local BREEDS = {
    { 3, "B/B", 0.5, 0.5, 0.5 }, { 4, "P/P", 0, 2, 0 }, { 5, "S/S", 0, 0, 2 }, { 6, "H/H", 2, 0, 0 },
    { 7, "H/P", 0.9, 0.9, 0 }, { 8, "P/S", 0, 0.9, 0.9 }, { 9, "H/S", 0.9, 0, 0.9 },
    { 10, "P/B", 0.4, 0.9, 0.4 }, { 11, "S/B", 0.4, 0.4, 0.9 }, { 12, "H/B", 0.9, 0.4, 0.4 },
}
Breeds.names = {}
for index, breed in ipairs(BREEDS) do Breeds.names[index] = breed[2] end
local QUALITY = { 1, 1.1, 1.2, 1.3, 1.4, 1.5 }
local PLAIN = { health = 1, power = 1, speed = 1 }
local RARE = 4

local function Species(speciesID)
    local entry = speciesID and BattleBuddyBreedData[speciesID]
    if not entry then return end
    local numbers = {}
    for number in entry:gmatch("%S+") do numbers[#numbers + 1] = tonumber(number) end
    local possible, any = {}, #numbers > 3
    for index = 4, #numbers do possible[numbers[index]] = true end
    return numbers, possible, any
end

--- The breeds a species comes in, as far as they are known.
function Breeds.Possible(speciesID)
    local _, possible, any = Species(speciesID)
    local names = {}
    for _, breed in ipairs(any and BREEDS or {}) do
        if possible[breed[1]] then names[#names + 1] = breed[2] end
    end
    return names
end

--- Every breed that fits the stats: one from level 3 on, sometimes several below, none when something is unknown.
function Breeds.Find(speciesID, level, quality, health, power, speed, battle)
    local base, possible, any = Species(speciesID)
    local scale = level and QUALITY[quality] and level * QUALITY[quality]
    if not (base and scale and health and power and speed) then return {} end
    local strict = battle and any
    battle = battle or PLAIN
    local all, known = {}, {}
    for _, breed in ipairs(BREEDS) do
        local fits = math.abs(((base[1] + breed[3]) * 5 * scale + 100) / battle.health - health) < 1
            and math.abs((base[2] + breed[4]) * scale / battle.power - power) < 1
            and math.abs((base[3] + breed[5]) * scale * battle.speed - speed) < 1
        if fits then
            all[#all + 1] = breed[2]
            if any and possible[breed[1]] then known[#known + 1] = breed[2] end
        end
    end
    return (strict or #known > 0) and known or all
end

--- Like Find, for a fighter; auras can fake a breed the species lacks, so those are left out.
function Breeds.FindInBattle(pet)
    return Breeds.Find(pet.species, pet.level, pet.quality, pet.health, pet.power, pet.speed, {
        health = pet.wild and 1.2 or 1,
        power = pet.wild and ((pet.level or 0) < 6 and 1.4 or 1.25) or 1,
        speed = pet.flying and 1.5 or 1,
    })
end

--- Health, power and speed of a rare pet of this breed at level 25.
function Breeds.At25(speciesID, name)
    local base = Species(speciesID)
    if not base then return end
    for _, breed in ipairs(BREEDS) do
        if breed[2] == name then
            local scale = 25 * QUALITY[RARE]
            return math.floor((base[1] + breed[3]) * 5 * scale + 100.5), math.floor((base[2] + breed[4]) * scale + 0.5),
                math.floor((base[3] + breed[5]) * scale + 0.5)
        end
    end
end

function Breeds.Text(names)
    if #names < 2 then return names[1] end
    return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end
