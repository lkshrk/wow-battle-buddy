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

assert(Breeds.Text({ "P/S" }) == "P/S")
assert(Breeds.Text({ "B/B", "H/P" }) == "B/B or H/P")
assert(Breeds.Text({ "B/B", "H/P", "S/S" }) == "B/B, H/P or S/S")
assert(Breeds.Text({}) == nil)
assert(table.concat(Breeds.Possible(68), " ") == "B/B H/H H/P")
assert(#Breeds.Possible(999999) == 0)
assert(#Breeds.names == 10 and Breeds.names[1] == "B/B" and Breeds.names[10] == "H/B")
