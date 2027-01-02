local root = (... or ".")
dofile(root .. "/BattleBuddy/PetQuery.lua")
local Q = BattleBuddyPetQuery
local pets = {
    { name = "Zebra", speciesName = "Striped Beast", level = 25, health = 1400, power = 300, speed = 275,
        quality = 4, petType = 8, owned = true, abilities = {{ name = "Bite", description = "Deals piercing damage", petType = 8 }} },
    { name = "Alpha", level = 12, health = 800, power = 200, speed = 300, quality = 3, petType = 3,
        abilities = {{ name = "Gust", description = "A chilling wind", petType = 3 }} },
    { name = "ALPHA", level = 25, health = 1000, power = 250, speed = 200, quality = 4, petType = 9,
        abilities = {{ name = "Wave", description = "Water damage", petType = 9 }} },
    { name = "Unknown", owned = false, petType = 1 },
}
local function Count(text, ranges, filters, expected)
    local query = Q.Parse(text, ranges)
    assert(query.valid, text)
    local results = Q.Filter(pets, query, filters)
    assert(#results == expected, text .. ": " .. #results .. " ~= " .. expected)
    return results
end
local all = Count("", nil, nil, 4)
assert(all[1] == pets[1] and all[2] == pets[2] and all[3] == pets[3] and all[4] == pets[4], "owned pets come first, then by name")
local owned = { { name = "A", owned = true }, { name = "C", owned = true, favorite = true }, { name = "B", owned = true, favorite = true } }
local order = Q.Filter(owned, Q.Parse(""))
assert(order[1] == owned[3] and order[2] == owned[2] and order[3] == owned[1], "favorites come before other owned pets")
assert(pets[1].name == "Zebra")
Count("zEbRa", nil, nil, 1)
Count("striped", nil, nil, 1)
Count("bite", nil, nil, 1)
Count("PIERCING damage", nil, nil, 1)
Count("wind", nil, nil, 1)
Count("nothing", nil, nil, 0)
Count("level=25", nil, nil, 2)
Count("health>1000", nil, nil, 1)
Count("power<250", nil, nil, 1)
Count("speed>=275", nil, nil, 2)
Count("speed<=275", nil, nil, 2)
Count("level=12-25", nil, nil, 3)
Count("level = 25 health >= 1000 power = 250 - 300", nil, nil, 2)
Count("alpha level=25", nil, nil, 1)
for _, field in ipairs({ "health", "power", "speed" }) do
    local value = pets[1][field]
    for _, expression in ipairs({ tostring(value), "=" .. value, ">=" .. value, "<=" .. value,
        ">" .. (value - 1), "<" .. (value + 1), (value - 1) .. " - " .. (value + 1) }) do
        local result = Q.Filter({ pets[1] }, Q.Parse("", {[field] = expression}))
        assert(#result == 1, field .. expression)
    end
end
for _, value in ipairs({ "abc", "=", ">=", "20-10", "1.5", "-1", "1e3", "==25", "25x", ">20-30", "1--2" }) do
    assert(not Q.Parse("", { health = value }).valid, value)
    local query = Q.Parse("health=" .. value)
    assert(not query.valid and #Q.Filter(pets, query) == 0, value)
end
assert(Q.Parse("", { health = "bad" }).errors.health)
assert(Q.Parse("level=bad").errors.search)
Count("", { health = "" }, nil, 4)
Count("", nil, { families = {[8] = true} }, 1)
Count("", nil, { strong = {[5] = true} }, 1)
Count("", nil, { tough = {[1] = true} }, 1)
Count("", nil, { families = {[8] = true}, strong = {[9] = true} }, 0)
Count("", nil, { level = "max" }, 2)
Count("", nil, { quality = 4 }, 2)
Count("", nil, { level = "max", quality = 4 }, 2)
local mixed = {
    {level = 25, quality = 3}, {level = 12, quality = 4}, {level = 25, quality = 4},
}
assert(#Q.Filter(mixed, Q.Parse(""), {level = "max"}) == 2)
assert(#Q.Filter(mixed, Q.Parse(""), {quality = 4}) == 2)
assert(#Q.Filter(mixed, Q.Parse(""), {level = "max", quality = 4}) == 1)
local unusual = {{petType = 6, abilities = {{petType = 8}}}}
assert(#Q.Filter(unusual, Q.Parse(""), {strong = {[5] = true}}) == 1)
assert(#Q.Filter(unusual, Q.Parse(""), {strong = {[3] = true}}) == 0)
unusual[1].abilities[1].noHints = true
assert(#Q.Filter(unusual, Q.Parse(""), {strong = {[5] = true}}) == 0)
assert(#Q.Filter(unusual, Q.Parse(""), {tough = {[9] = true}}) == 1)
assert(#Q.Filter(unusual, Q.Parse(""), {tough = {[1] = true}}) == 0)
Count("damage", { power = ">=250" }, { families = {[8] = true}, level = "max", quality = 4 }, 1)
local everything = {}
for id = 1, 10 do everything[id] = true end
Count("", nil, { strong = everything, tough = everything, families = everything }, 4)
local sentinel = setmetatable({}, { __lt = function() error("secret compared") end, __eq = function() error("secret compared") end })
for _, value in ipairs({ sentinel, "25", false, math.huge, 0/0 }) do
    assert(#Q.Filter({{level = value}}, Q.Parse("level>=1")) == 0)
end
assert(#Q.Filter({{level = 25}}, Q.Parse("level=25"), nil, function(value) return value == 25 end) == 0)
assert(#Q.Filter({{level = sentinel}}, Q.Parse(""), {level = "max"}) == 0)
assert(#Q.Filter({{quality = sentinel}}, Q.Parse(""), {quality = 4}) == 0)
local many = {
    { name = "A", owned = true, favorite = true, level = 3, copies = 2, inTeam = true, breeds = { "P/P", "S/S" }, currentHealth = 0, health = 100, speed = 10 },
    { name = "B", owned = true, level = 25, copies = 2, inTeam = false, breeds = { "S/S" }, currentHealth = 50, health = 100, speed = 30 },
    { name = "C", owned = true, level = 25, copies = 1, inTeam = false, breeds = {}, currentHealth = 100, health = 100, speed = 20 },
    { name = "D", owned = false, inTeam = false, speed = 99 },
}
local function Names(filters, sort)
    local names = {}
    for _, pet in ipairs(Q.Filter(many, Q.Parse(""), filters, nil, sort)) do names[#names + 1] = pet.name end
    return table.concat(names)
end
local function Equal(expected, actual) assert(expected == actual, "expected " .. expected .. ", got " .. actual) end
Equal("A", Names({ level = "growing" }))
Equal("ABC", Names({ owned = true }))
Equal("D", Names({ owned = false }))
Equal("A", Names({ favorite = true }))
Equal("A", Names({ team = true }))
Equal("BCD", Names({ team = false }))
Equal("AB", Names({ spare = true }))
Equal("AB", Names({ hurt = true }))
Equal("AB", Names({ breeds = { ["S/S"] = true } }))
Equal("A", Names({ breeds = { ["P/P"] = true, ["H/H"] = true } }))
Equal("ABCD", Names({ breeds = {} }))
Equal("BCAD", Names(nil, "speed"))
Equal("BCAD", Names(nil, "level"))
Equal("ABCD", Names(nil, "name"))
assert(Q.StrongAgainst(7) == 10 and Q.TakesMoreFrom(10) == 7 and Q.TakesLessFrom(10) == 6)
print("pet_query_test: ok")
