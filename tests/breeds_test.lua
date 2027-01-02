local root = (... or ".")
dofile(root .. "/BattleBuddy/BreedData.lua")
dofile(root .. "/BattleBuddy/Breeds.lua")
local Breeds = BattleBuddyBreeds

local function Is(expected, species, level, quality, health, power, speed)
    local found = table.concat(Breeds.Find(species, level, quality, health, power, speed), " ")
    assert(found == expected, ("species %s level %s: expected '%s', got '%s'"):format(
        tostring(species), tostring(level), expected, found))
end

-- Mechanical Squirrel, base 8.5/7.5/8, only S/B: (8.9 * 5 * 25 * 1.3) + 100, 7.9 * 25 * 1.3, 8.9 * 25 * 1.3.
Is("S/B", 39, 25, 4, 1546, 257, 289)
-- Snake, base 8/8/8, as B/B, H/H or H/P.
Is("B/B", 68, 25, 4, 1481, 276, 276)
Is("H/H", 68, 25, 4, 1725, 260, 260)
Is("H/P", 68, 25, 4, 1546, 289, 260)
Is("H/H", 68, 25, 1, 1350, 200, 200)

-- At level 1 rounding hides the difference: B/B is 142.5/8.5/8.5, P/B 142/8.9/8.4 and S/B 142/8.4/8.9.
Is("H/H", 68, 1, 1, 150, 8, 8)
Is("B/B", 68, 1, 1, 142, 8, 9)
BattleBuddyBreedData[999998] = "8 8 8"
Is("B/B P/B S/B", 999998, 1, 1, 142, 8, 9)
assert(#Breeds.Possible(999998) == 0)

-- Blizzard's numbers win over an outdated list of possible breeds.
Is("P/P", 68, 25, 4, 1400, 325, 260)

Is("", 68, 25, 4, 9999, 1, 1)
Is("", 999999, 25, 4, 1400, 325, 260)
Is("", 68, nil, 4, 1400, 325, 260)
Is("", 68, 25, 4, nil, 325, 260)
Is("", 68, 25, 9, 1400, 325, 260)
Is("", nil, 25, 4, 1400, 325, 260)

-- In battle a wild pet has less health and power, and a flying pet is half again as fast.
local function Battle(expected, what, ...)
    local found = table.concat(Breeds.FindInBattle(...), " ")
    assert(found == expected, ("%s: expected '%s', got '%s'"):format(what, expected, found))
end
local function Fighter(health, power, speed, fields)
    local pet = { species = 68, level = 25, quality = 4, health = health, power = power, speed = speed }
    for key, value in pairs(fields or {}) do pet[key] = value end
    return pet
end
Battle("H/P", "a trainer's or own pet", Fighter(1546, 289, 260))
Battle("H/P", "a wild pet", Fighter(1288, 231, 260, { wild = true }))
Battle("B/B", "a young wild pet", Fighter(313, 39, 55, { wild = true, level = 5 }))
Battle("H/H", "a flying pet", Fighter(1725, 260, 390, { flying = true }))
Battle("", "an unreadable pet", Fighter(nil, 260, 260))

do
    local health, power, speed = Breeds.At25(68, "P/P")
    Battle("", "a breed the species does not come in", Fighter(health, power, speed))
end

local health, power, speed = Breeds.At25(68, "H/P")
assert(health == 1546 and power == 289 and speed == 260, "rare H/P snake at 25: " .. tostring(health))
assert(Breeds.At25(999999, "H/P") == nil)

assert(Breeds.Text({ "P/S" }) == "P/S")
assert(Breeds.Text({ "B/B", "H/P" }) == "B/B or H/P")
assert(Breeds.Text({ "B/B", "H/P", "S/S" }) == "B/B, H/P or S/S")
assert(Breeds.Text({}) == nil)
assert(table.concat(Breeds.Possible(68), " ") == "B/B H/H H/P")
assert(#Breeds.Possible(999999) == 0)
assert(#Breeds.names == 10 and Breeds.names[1] == "B/B" and Breeds.names[10] == "H/B")
