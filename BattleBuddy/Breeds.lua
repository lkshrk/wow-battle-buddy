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
function Breeds.Find(speciesID, level, quality, health, power, speed)
    local base, possible, any = Species(speciesID)
    local scale = level and QUALITY[quality] and level * QUALITY[quality]
    if not (base and scale and health and power and speed) then return {} end
    local all, known = {}, {}
    for _, breed in ipairs(BREEDS) do
        local fits = math.abs((base[1] + breed[3]) * 5 * scale + 100 - health) < 1
            and math.abs((base[2] + breed[4]) * scale - power) < 1
            and math.abs((base[3] + breed[5]) * scale - speed) < 1
        if fits then
            all[#all + 1] = breed[2]
            if any and possible[breed[1]] then known[#known + 1] = breed[2] end
        end
    end
    return #known > 0 and known or all
end

function Breeds.Text(names)
    if #names < 2 then return names[1] end
    return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end
