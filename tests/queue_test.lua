local root = (... or ".")
local function Forbidden() error("secret value used") end
local secret = setmetatable({}, { __eq = Forbidden, __lt = Forbidden, __le = Forbidden, __add = Forbidden,
    __sub = Forbidden, __div = Forbidden, __unm = Forbidden, __concat = Forbidden, __index = Forbidden })
local hidden
issecretvalue = function(value) return rawequal(value, secret) or hidden ~= nil and rawequal(value, hidden) end
canaccessvalue = function(value) return not issecretvalue(value) end
date = os.date
for _, file in ipairs({ "Config", "Compatibility", "BreedData", "Breeds", "Store", "Teams", "Queue" }) do
    dofile(root .. "/BattleBuddy/" .. file .. ".lua")
end
local Q = BattleBuddyQueue

local function Equal(actual, expected, message)
    if actual ~= expected then
        error(("%s: expected %s, got %s"):format(message or "value", tostring(expected), tostring(actual)), 2)
    end
end

local function Pet(id, level, fields)
    local pet = { petID = id, speciesID = 100, name = id, petType = 1, level = level, xp = 0, maxXP = 100,
        quality = 3, favorite = false, owned = true, canBattle = true, summonable = true, health = 500, maxHealth = 500 }
    for key, value in pairs(fields or {}) do
        if value == "unknown" then pet[key] = nil else pet[key] = value end
    end
    return pet
end

local function Journal(...)
    return { complete = true, ... }
end

local function Order(store)
    local ids = {}
    for index, entry in ipairs(store.levelingQueue.entries) do ids[index] = entry.petID end
    return table.concat(ids, " ")
end

local function Picks(...)
    return table.concat(Q.Pick(...), " ")
end

local function Filled(pets)
    local store, ids = BattleBuddyStore.New(), {}
    for index, pet in ipairs(pets) do ids[index] = pet.petID end
    Q.Add(store, pets, ids)
    return store
end

local function WhileSecret(value, callback, ...)
    hidden = value
    local ok, result = pcall(callback, ...)
    hidden = nil
    assert(ok, result)
    return result
end

local tests = {}

local function WithJournal(owned, callback)
    local function Find(id) for _, pet in ipairs(owned) do if pet.id == id then return pet end end end
    C_PetJournal = {
        GetOwnedPetIDs = function()
            local ids = {}
            for index, pet in ipairs(owned) do ids[index] = pet.id end
            return ids
        end,
        GetPetInfoTableByPetID = function(id)
            local pet = Find(id)
            if pet.unread then return end
            return { speciesID = 7, name = id, petType = 2, petLevel = pet.level, xp = 30, maxXP = 120, isFavorite = false,
                icon = 1, canBattle = pet.canBattle ~= false }
        end,
        GetPetStats = function(id) return Find(id).health or 400, 500, 200, 200, 4 end,
        GetNumPets = function() return 0 end,
        PetIsSummonable = function(id) return Find(id).barred ~= true end,
    }
    local ok, problem = pcall(callback)
    C_PetJournal = nil
    assert(ok, problem)
end

function tests.reads_real_pets_from_the_journal()
    WithJournal({ { id = "young", level = 3 }, { id = "tame", level = 3, canBattle = false }, { id = "tired", level = 4, barred = true },
        { id = "grown", level = 25 } }, function()
        local store = BattleBuddyStore.New()
        local pets = Q.ReadPets(store)
        Equal(pets.complete, true, "a fully read journal")
        Equal(Q.Add(store, pets, { "young", "tame", "tired", "grown" }), true)
        Equal(Order(store), "young tired", "only pets that can level")
        pets = Q.ReadPets(store)
        Equal(pets[1].health, 400, "current health")
        Equal(pets[1].maxHealth, 500, "maximum health")
        Equal(pets[1].xp / pets[1].maxXP, 0.25, "experience")
        local rows = Q.List(store, pets)
        Equal(rows[1].available, true, "a pet that can be summoned")
        Equal(rows[2].available, false, "a pet that cannot be summoned")
        Equal(Picks(store, pets, 3), "young")
    end)
end

function tests.a_half_read_journal_is_not_complete()
    local store = BattleBuddyStore.New()
    WithJournal({}, function() Equal(Q.ReadPets(store).complete, false, "no pets") end)
    WithJournal({ { id = "a", level = 3 }, { id = "b", unread = true } }, function()
        Equal(Q.ReadPets(store).complete, false, "a pet without data")
    end)
    WithJournal({ { id = "a", level = 3 }, { id = "b" } }, function()
        Equal(Q.ReadPets(store).complete, false, "a pet without a level")
    end)
end

function tests.adds_one_or_many_in_order()
    local pets = Journal(Pet("a", 1), Pet("b", 2), Pet("c", 3), Pet("d", 4))
    local store = BattleBuddyStore.New()
    assert(Q.Add(store, pets, "a"))
    assert(Q.Add(store, pets, { "b", "c" }))
    Equal(Order(store), "a b c")
    assert(Q.Add(store, pets, "d", 2))
    Equal(Order(store), "a d b c")
    Equal(type(store.levelingQueue.entries[1].added), "number")
    local several = Filled(Journal(Pet("a", 1)))
    Q.Add(several, pets, { "b", "c", "d" }, 1)
    Equal(Order(several), "b c d a")
    Equal(Q.Add(several, pets, "a", "top"), false)
end

function tests.adding_again_never_duplicates()
    local pets = Journal(Pet("a", 1), Pet("b", 2), Pet("c", 3))
    local store = Filled(pets)
    Equal(Q.Add(store, pets, "a"), false)
    Equal(Order(store), "a b c", "no position keeps the place")
    assert(Q.Add(store, pets, "c", 1))
    Equal(Order(store), "c a b", "a position moves the entry")
    assert(Q.Add(BattleBuddyStore.New(), pets, { "a", "a" }))
    local twice = BattleBuddyStore.New()
    Q.Add(twice, pets, { "a", "a", "b" })
    Equal(Order(twice), "a b")
end

function tests.adds_only_pets_known_to_level()
    local pets = Journal(Pet("max", 25), Pet("wild", 3, { owned = false }), Pet("critter", 3, { canBattle = false }),
        Pet("hidden", secret), Pet("nolevel", 1, { level = "unknown" }), Pet("maybe", 3, { canBattle = secret }),
        Pet("unsure", 3, { owned = secret }), Pet("ok", 24))
    local store = Filled(pets)
    Equal(Order(store), "ok")
    Equal(Q.Add(store, pets, "absent"), false)
    Equal(Q.Add(store, pets, secret), false)
    Equal(Q.Add(store, pets, { secret }), false)
    Equal(Q.Add(store, secret, "ok", 1), false)
end

function tests.removes_and_empties()
    local store = Filled(Journal(Pet("a", 1), Pet("b", 2), Pet("c", 3)))
    assert(Q.Remove(store, "b"))
    Equal(Order(store), "a c")
    Equal(Q.Remove(store, "b"), false)
    Q.Empty(store)
    Equal(Order(store), "")
end

function tests.moves_to_a_position()
    local store = Filled(Journal(Pet("a", 1), Pet("b", 2), Pet("c", 3), Pet("d", 4)))
    assert(Q.Move(store, "a", 3))
    Equal(Order(store), "b c a d")
    assert(Q.Move(store, "d", 2))
    Equal(Order(store), "b d c a")
    assert(Q.Move(store, "b", 99))
    Equal(Order(store), "d c a b")
    assert(Q.Move(store, "b", -4))
    Equal(Order(store), "b d c a")
    assert(Q.MoveToTop(store, "c"))
    Equal(Order(store), "c b d a")
    Equal(Q.Move(store, "absent", 1), false)
    Equal(Q.Move(store, "a", "top"), false)
    Equal(Order(store), "c b d a")
end

function tests.active_sort_refuses_manual_moves()
    local pets = Journal(Pet("a", 1), Pet("b", 2))
    local store = Filled(pets)
    Q.SetOption(store, pets, "activeSort", true)
    local ok, reason = Q.Move(store, "b", 1)
    Equal(ok, false)
    Equal(reason, "active_sort")
    ok, reason = Q.MoveToTop(store, "b")
    Equal(ok, false)
    Equal(reason, "active_sort")
    Equal(Order(store), "a b")
    Q.SetOption(store, pets, "activeSort", false)
    assert(Q.MoveToTop(store, "b"))
    Equal(Order(store), "b a")
end

function tests.active_sort_refuses_moving_by_adding_again()
    local pets = Journal(Pet("low", 3), Pet("high", 9), Pet("tied", 9), Pet("new", 9), Pet("newer", 9))
    local store = BattleBuddyStore.New()
    Q.Add(store, pets, { "low", "high", "tied" })
    Q.SetOption(store, pets, "activeSort", true)
    for _, id in ipairs({ "high", "tied" }) do
        local ok, reason = Q.Add(store, pets, id, 1)
        Equal(ok, false, id)
        Equal(reason, "active_sort", id)
        Equal(Order(store), "low high tied", id)
    end
    local ok, reason = Q.Add(store, pets, "new", 1)
    Equal(ok, true)
    Equal(reason, nil)
    Equal(Order(store), "low new high tied", "a new pet is still added and sorted")
    ok, reason = Q.Add(store, pets, { "tied", "newer" }, 1)
    Equal(ok, true, "the new pet of a mixed list is added")
    Equal(reason, "active_sort", "the queued pet of a mixed list is reported")
    Equal(Order(store), "low newer new high tied")
    ok, reason = Q.Add(store, pets, "high")
    Equal(ok, false)
    Equal(reason, nil, "adding without a position is no move")
end

function tests.secret_pet_ids_are_not_used()
    local pets = Journal(Pet("a", 1), Pet("b", 2), Pet("c", 3))
    local store = Filled(pets)
    Equal(WhileSecret("b", Q.Remove, store, "b"), false)
    Equal(WhileSecret("b", Q.Move, store, "b", 1), false)
    Equal(WhileSecret("b", Q.MoveToTop, store, "b"), false)
    Equal(Order(store), "a b c")

    local list, rows = Q.List, Q.List(store, pets)
    Q.List = function() return rows end
    local excluded = { "a", "c" }
    local ok, message = pcall(function()
        Equal(Picks(store, pets, 3, nil, excluded), "b")
        Equal(WhileSecret("a", Picks, store, pets, 3, nil, excluded), "a b", "a secret ID excludes nothing")
        Equal(WhileSecret(excluded, Picks, store, pets, 3, nil, excluded), "a b c", "a secret list excludes nothing")
        local opaque = newproxy()
        Equal(WhileSecret(opaque, Picks, store, pets, 3, nil, opaque), "a b c", "an opaque list is not measured")
    end)
    Q.List = list
    assert(ok, message)
end

function tests.sorts_by_level()
    local pets = Journal(Pet("ten", 10), Pet("one", 1), Pet("twenty", 20), Pet("eleven", 11), Pet("half", 10, { xp = 50 }))
    local store = Filled(pets)
    assert(Q.Sort(store, pets, "ascending"))
    Equal(Order(store), "one ten half eleven twenty")
    assert(Q.Sort(store, pets, "descending"))
    Equal(Order(store), "twenty eleven half ten one")
    assert(Q.Sort(store, pets, "median"))
    Equal(Order(store), "half eleven ten twenty one","distance to 10.5, ties keep their order")
    Equal(Q.Sort(store, pets, "type"), false)
    Equal(Q.GetSettings(store).order, "median")
end

function tests.ties_keep_their_order()
    local pets = Journal()
    for index = 1, 40 do pets[index] = Pet("p" .. (index * 7 % 41), 5) end
    local store = Filled(pets)
    local before = Order(store)
    for _, criterion in ipairs({ "ascending", "descending", "median", "teams", "favorites", "rares" }) do
        Q.Sort(store, pets, criterion)
        Equal(Order(store), before, criterion)
    end
end

function tests.name_breaks_ties_only_when_enabled()
    local pets = Journal(Pet("1", 5, { name = "Beta" }), Pet("2", 5, { name = "alpha" }), Pet("3", 1, { name = "zeta" }))
    local store = Filled(pets)
    Q.Sort(store, pets, "ascending")
    Equal(Order(store), "3 1 2")
    Q.SetOption(store, pets, "sortByName", true)
    Equal(Order(store), "3 1 2", "a manual queue is not resorted by an option")
    Q.Sort(store, pets, "ascending")
    Equal(Order(store), "3 2 1")
end

local function Grouped()
    local pets = Journal(Pet("plain", 1), Pet("rare", 2, { quality = 4 }), Pet("fav", 3, { favorite = true }),
        Pet("team", 4), Pet("all", 5, { quality = 4, favorite = true }), Pet("favrare", 6, { quality = 4, favorite = true }))
    local store = Filled(pets)
    store.teamsByID["team:1"] = { teamID = "team:1", pets = { "team", 0, "all" }, groupID = "group:none" }
    return store, pets
end

function tests.grouping_sorts_once_while_manual()
    local store, pets = Grouped()
    Q.Sort(store, pets, "rares")
    Equal(Order(store), "rare all favrare plain fav team")
    Q.Sort(store, pets, "favorites")
    Equal(Order(store), "all favrare fav rare plain team")
    Q.Sort(store, pets, "teams")
    Equal(Order(store), "all team favrare fav rare plain")
    local settings = Q.GetSettings(store)
    Equal(settings.teams or settings.favorites or settings.rares or false, false, "one-off sorts stay unselected")
end

function tests.active_sort_ranks_teams_favorites_rares_then_level()
    local store, pets = Grouped()
    Q.SetOption(store, pets, "activeSort", true)
    Q.Sort(store, pets, "descending")
    Equal(Order(store), "favrare all team fav rare plain")
    Q.Sort(store, pets, "rares")
    Equal(Order(store), "favrare all rare team fav plain")
    Q.Sort(store, pets, "favorites")
    Equal(Order(store), "favrare all fav rare team plain")
    Q.Sort(store, pets, "teams")
    Equal(Order(store), "all team favrare fav rare plain")
    Q.Sort(store, pets, "teams")
    Equal(Order(store), "favrare all fav rare team plain", "choosing it again turns it off")
end

function tests.active_sort_stays_applied()
    local low, high = Pet("low", 3), Pet("high", 9)
    local pets = Journal(high, low)
    local store = Filled(pets)
    Equal(Order(store), "high low")
    Q.SetOption(store, pets, "activeSort", true)
    Equal(Order(store), "low high", "enabling sorts")
    pets[3] = Pet("mid", 5)
    Q.Add(store, pets, "mid", 1)
    Equal(Order(store), "low mid high", "adding sorts")
    low.level = 12
    Q.Update(store, pets)
    Equal(Order(store), "mid high low", "progress sorts")
    Q.SetOption(store, pets, "activeSort", false)
    Equal(Order(store), "mid high low", "disabling keeps the order")
    low.level = 1
    Q.Update(store, pets)
    Equal(Order(store), "mid high low", "manual order survives updates")
end

function tests.unavailable_pets_rank_last()
    local gone, hidden, partial = Pet("gone", 1), Pet("hidden", 1), Pet("partial", 1)
    local pets = Journal(gone, hidden, partial, Pet("b", 9, { quality = 4, favorite = true }), Pet("a", 5))
    local store = Filled(pets)
    hidden.level, partial.xp = secret, secret
    gone.owned = secret
    for criterion, expected in pairs({ ascending = "a b gone hidden partial", descending = "b a gone hidden partial",
        median = "b a gone hidden partial" }) do
        Q.Sort(store, pets, criterion)
        Equal(Order(store), expected, criterion)
        Q.Move(store, "partial", 1); Q.Move(store, "hidden", 1); Q.Move(store, "gone", 1)
    end
    hidden.quality = 4
    Q.Sort(store, pets, "rares")
    Equal(Order(store), "b partial a gone hidden", "an unknown level or owner outweighs a grouping")
    hidden.level, partial.xp, gone.owned, hidden.quality = 1, 0, true, 3
    Q.Move(store, "partial", 1); Q.Move(store, "hidden", 1); Q.Move(store, "gone", 1)
    hidden.favorite, partial.favorite = secret, secret
    Q.Sort(store, pets, "favorites")
    Equal(Order(store), "b gone a hidden partial", "an unknown favorite ranks after a known one")
    hidden.quality = secret
    Q.Sort(store, pets, "rares")
    Equal(Order(store), "b gone a partial hidden", "an unknown rarity ranks after a known one")
    hidden.name = secret
    Q.SetOption(store, pets, "sortByName", true)
    Q.Sort(store, pets, "ascending")
    Equal(Order(store), "gone partial a b hidden")
end

function tests.pets_leave_at_25()
    local done = Pet("done", 24)
    local pets = Journal(done, Pet("next", 3))
    local store = Filled(pets)
    done.level = 25
    Q.Update(store, pets)
    Equal(Order(store), "next")
end

function tests.pets_leave_when_no_longer_owned()
    local sold = Pet("sold", 4)
    local store = Filled(Journal(sold, Pet("caged", 5), Pet("kept", 3)))
    sold.owned = false
    Q.Update(store, Journal(sold, Pet("kept", 3)))
    Equal(Order(store), "kept")
end

function tests.unavailable_pets_stay()
    local pet = Pet("pet", 4)
    local store = Filled(Journal(pet, Pet("kept", 3)))
    local kept = Pet("kept", 3)
    Q.Update(store, { kept })
    Equal(Order(store), "pet kept", "an incomplete journal proves nothing")
    Q.Update(store, { complete = false, kept })
    Equal(Order(store), "pet kept", "a partial journal proves nothing")
    Q.Update(store, { complete = secret, kept })
    Equal(Order(store), "pet kept", "a secret completeness proves nothing")
    Q.Update(store, { complete = true })
    Equal(Order(store), "pet kept", "an unloaded journal proves nothing")
    Q.Update(store, Journal(kept, Pet(secret, 4)))
    Equal(Order(store), "pet kept", "an unreadable pet may be the missing one")
    Q.Update(store, Journal(kept, secret))
    Equal(Order(store), "pet kept", "an unreadable row may be the missing one")
    Q.Update(store, secret)
    Q.Update(store, nil)
    Equal(Order(store), "pet kept")
    for _, key in ipairs({ "level", "xp", "owned", "canBattle", "health", "quality", "summonable" }) do
        Q.Update(store, Journal(Pet("pet", 4, { [key] = secret }), kept))
        Q.Update(store, Journal(Pet("pet", 4, { [key] = "unknown" }), kept))
        Equal(Order(store), "pet kept", key)
    end
    Q.Update(store, Journal(kept, { owned = false, speciesID = 9 }))
    Equal(Order(store), "kept", "an uncollected species has no pet ID and hides nothing")
end

function tests.progress_drops_grown_pets_but_no_missing_ones()
    local done = Pet("done", 24)
    local store = Filled(Journal(done, Pet("gone", 4), Pet("kept", 3)))
    done.level = 25
    local short = Journal(done, Pet("kept", 3), Pet("copy", 4))
    Q.Progress(store, short)
    Equal(Order(store), "gone kept", "one short reading")
    Equal(Q.Absent(store, short), true, "a complete reading without the pet")
    Equal(Q.Absent(store, Journal(Pet("gone", 4), Pet("kept", 3))), false, "every queued pet was read")
    Equal(Q.Absent(store, { Pet("kept", 3) }), nil, "an incomplete reading")
end

function tests.the_owned_pets_are_compared_by_id()
    local first = Q.Signature(Journal(Pet("a", 1), Pet("b", 2)))
    Equal(Q.Signature(Journal(Pet("b", 2), Pet("a", 1))), first, "the order does not matter")
    Equal(Q.Signature(Journal(Pet("a", 1), Pet("c", 2))) ~= first, true, "same count, other pets")
end

function tests.a_pet_added_before_login_settles_does_not_lose_the_others()
    local store = Filled(Journal(Pet("old", 4), Pet("fresh", 2, { speciesID = 7 })))
    local pets = Journal(Pet("new", 4), Pet("fresh", 2, { speciesID = 7 }))
    Q.Update(store, pets, true, { fresh = true })
    Equal(Order(store), "new fresh")
end

function tests.missing_pets_are_replaced_by_a_matching_copy()
    local function Case(copy, atLogin, others)
        local store = Filled(Journal(Pet("old", 4), Pet("kept", 3, { speciesID = 7 })))
        local pets = Journal(copy)
        if others ~= false then pets[2] = Pet("kept", 3, { speciesID = 7 }) end
        Q.Update(store, pets, atLogin)
        return Order(store)
    end
    Equal(Case(Pet("new", 4)), "new kept")
    Equal(Case(Pet("new", 5)), "kept", "level differs")
    Equal(Case(Pet("new", 4, { speciesID = 101 })), "kept", "species differs")
    Equal(Case(Pet("new", 4, { quality = 4 })), "kept", "rarity differs")
    Equal(Case(Pet("new", 4, { quality = secret })), "kept", "rarity is unknown")
    Equal(Case(Pet("new", 4, { canBattle = false })), "kept", "copy cannot battle")
    Equal(Case(Pet("new", 4), true), "kept", "login drops single missing pets")
    Equal(Case(Pet("new", 4), true, false), "new", "login rebuilds a fully reassigned queue")
end

function tests.unknown_rarity_never_matches_a_copy()
    local store = Filled(Journal(Pet("old", 4, { quality = secret }), Pet("kept", 3, { speciesID = 7 })))
    Equal(Order(store), "old kept")
    Q.Update(store, Journal(Pet("new", 4, { quality = secret }), Pet("kept", 3, { speciesID = 7 })))
    Equal(Order(store), "kept")
end

function tests.a_copy_replaces_only_one_entry()
    local store = Filled(Journal(Pet("x", 4), Pet("y", 4), Pet("z", 4)))
    Q.Update(store, Journal(Pet("y", 4), Pet("new", 4)))
    Equal(Order(store), "new y")
end

function tests.a_copy_matches_the_last_known_level()
    local pet = Pet("old", 4)
    local pets = Journal(pet)
    local store = Filled(pets)
    pet.level = 6
    Q.Update(store, pets)
    pet.level = secret
    Q.Update(store, pets)
    Q.Update(store, Journal(Pet("four", 4), Pet("six", 6)))
    Equal(Order(store), "six")
end

local function Preferred(fields, preferences, options)
    local pets = Journal(Pet("pet", 10, fields))
    local store = Filled(Journal(Pet("pet", 10)))
    assert(Q.SetDefaultPreferences(store, preferences or {}))
    for key, value in pairs(options or {}) do assert(Q.SetOption(store, pets, key, value)) end
    return Q.List(store, pets)[1].preferred
end

function tests.level_preferences()
    Equal(Preferred({}), true)
    Equal(Preferred({}, { minXP = 10 }), true)
    Equal(Preferred({}, { minXP = 10.5 }), false)
    Equal(Preferred({ xp = 50 }, { minXP = 10.5 }), true)
    Equal(Preferred({ xp = 49 }, { minXP = 10.5 }), false)
    Equal(Preferred({ xp = 99 }, { maxXP = 10 }), true, "a whole maximum allows progress within the level")
    Equal(Preferred({}, { maxXP = 9 }), false)
    Equal(Preferred({ xp = 50 }, { maxXP = 10.5 }), true)
    Equal(Preferred({ xp = 51 }, { maxXP = 10.5 }), false)
    Equal(Preferred({ xp = secret }, { minXP = 10 }), true)
    Equal(Preferred({ xp = secret }, { minXP = 10.5 }), false)
    Equal(Preferred({ xp = secret }, { maxXP = 10.5 }), false)
end

function tests.health_preferences()
    Equal(Preferred({}, { minHP = 500 }), true)
    Equal(Preferred({}, { minHP = 501 }), false)
    Equal(Preferred({ health = 1 }, { minHP = 500 }), true, "maximum health counts")
    Equal(Preferred({}, { maxHP = 500 }), true)
    Equal(Preferred({}, { maxHP = 499 }), false)
    Equal(Preferred({ maxHealth = secret }, { minHP = 1 }), false)
    Equal(Preferred({ maxHealth = secret }, { maxHP = 9999 }), false)
end

function tests.expected_damage_scales_the_minimum()
    local weak = { 2, 6, 9, 1, 4, 3, 10, 5, 7, 8 }
    local resistant = { 8, 4, 2, 9, 1, 10, 5, 3, 6, 7 }
    for damage = 1, 10 do
        for family = 1, 10 do
            local needed = family == weak[damage] and 900 or family == resistant[damage] and 400 or 600
            local message = damage .. " against " .. family
            local preferences = { minHP = 600, expectedDD = damage }
            Equal(Preferred({ petType = family, maxHealth = needed }, preferences), true, message)
            Equal(Preferred({ petType = family, maxHealth = needed - 1 }, preferences), false, message)
        end
    end
    Equal(Preferred({ petType = secret, maxHealth = 9999 }, { minHP = 600, expectedDD = 1 }), false)
    Equal(Preferred({ petType = weak[1] }, { maxHP = 500, expectedDD = 1 }), true, "the maximum is not scaled")
end

function tests.magic_and_mechanical_skip_the_minimums()
    for family = 1, 10 do
        local exempt = family == 6 or family == 10
        Equal(Preferred({ petType = family }, { allowMM = true, minXP = 20 }), exempt, "level " .. family)
        Equal(Preferred({ petType = family }, { allowMM = true, minHP = 900 }), exempt, "health " .. family)
    end
    Equal(Preferred({ petType = 6 }, { allowMM = false, minXP = 20 }), false)
    Equal(Preferred({ petType = 6 }, { allowMM = true, maxXP = 5 }), false)
    Equal(Preferred({ petType = 6 }, { allowMM = true, maxHP = 5 }), false)
    Equal(Preferred({ petType = secret }, { allowMM = true, minXP = 20 }), false)
end

function tests.living_and_full_health_preferences()
    local living, full = { preferLiving = true }, { preferLiving = true, fullHealth = true }
    Equal(Preferred({ health = 0 }), true)
    Equal(Preferred({ health = 0 }, {}, living), false)
    Equal(Preferred({ health = 1 }, {}, living), true)
    Equal(Preferred({ health = 1 }, {}, full), false)
    Equal(Preferred({}, {}, full), true)
    Equal(Preferred({ health = 1 }, {}, { fullHealth = true }), true, "full health needs the living option")
    Equal(Preferred({ health = secret }, {}, living), false)
    Equal(Preferred({ maxHealth = secret }, {}, full), false)
end

function tests.merges_default_group_then_team()
    local store = BattleBuddyStore.New()
    store.teamsByID["team:1"] = { teamID = "team:1", pets = {}, groupID = "group:1",
        preferences = { minXP = 2, maxXP = 12, allowMM = false } }
    store.groupsByID["group:1"] = { groupID = "group:1", teams = { "team:1" }, preferences = { minXP = 3, maxHP = 900 } }
    assert(Q.SetDefaultPreferences(store, { minXP = 1, maxXP = 11, maxHP = 800, minHP = 100, allowMM = true }))
    local merged = Q.EffectivePreferences(store, "team:1")
    Equal(merged.minHP, 100, "default")
    Equal(merged.maxXP, 12, "team over default")
    Equal(merged.allowMM, false, "team false over default true")
    Equal(merged.minXP, 2, "team over group")
    Equal(merged.maxHP, 900, "group over default")
    local teams = BattleBuddyTeams.EffectivePreferences(store, "team:1",
        { minXP = 1, maxXP = 11, maxHP = 800, minHP = 100, allowMM = true })
    for key, value in pairs(teams) do Equal(merged[key], value, "same as Teams: " .. key) end
    Equal(Q.EffectivePreferences(store).minXP, 1, "no team")
    Equal(Q.EffectivePreferences(store, "team:9").minXP, 1, "unknown team")
    merged.minHP = 1
    Equal(Q.EffectivePreferences(store).minHP, 100, "the result is a copy")
end

function tests.default_preferences_are_validated()
    local store = BattleBuddyStore.New()
    assert(Q.SetDefaultPreferences(store, { minXP = 4 }))
    for _, bad in ipairs({ { minXP = "4" }, { minHP = -1 }, { maxHP = 0 / 0 }, { allowMM = 1 }, { expectedDD = 11 },
        { expectedDD = 1.5 }, { other = 1 }, "text" }) do
        Equal(Q.SetDefaultPreferences(store, bad), false)
    end
    Equal(Q.EffectivePreferences(store).minXP, 4)
end

function tests.pausing_ignores_every_criterion()
    local pets = Journal(Pet("dead", 2, { health = 0 }), Pet("fit", 10))
    local store = Filled(pets)
    Q.SetOption(store, pets, "preferLiving", true)
    Q.SetDefaultPreferences(store, { minXP = 5 })
    Equal(Picks(store, pets, 1), "fit")
    Q.SetOption(store, pets, "paused", true)
    Equal(Picks(store, pets, 1), "dead")
    pets[1].summonable = false
    Equal(Picks(store, pets, 2), "fit", "a viable pet is still required")
    Q.SetOption(store, pets, "paused", false)
    pets[1].summonable = true
    Equal(Picks(store, pets, 1), "fit")
end

function tests.picks_preferred_then_the_others()
    local pets = Journal(Pet("low", 1), Pet("a", 10), Pet("lower", 2), Pet("b", 11), Pet("c", 12))
    local store = Filled(pets)
    store.teamsByID["team:1"] = { teamID = "team:1", pets = {}, preferences = { minXP = 11 } }
    Q.SetDefaultPreferences(store, { minXP = 10 })
    Equal(Picks(store, pets, 0), "")
    Equal(Picks(store, pets, 2), "a b")
    Equal(Picks(store, pets, 4), "a b c low")
    Equal(Picks(store, pets, 9), "a b c low lower")
    Equal(Picks(store, pets, 3, "team:1"), "b c low")
    Equal(Picks(store, pets, 2, nil, { "a", "c" }), "b low", "pets in other slots are skipped")
    Equal(Order(store), "low a lower b c", "picking and failing preferences keep the queue")
end

function tests.picks_only_pets_known_to_be_available()
    for _, key in ipairs({ "level", "owned", "canBattle", "summonable" }) do
        for _, value in ipairs({ secret, "unknown", key == "level" and 25 or false }) do
            local pets = Journal(Pet("x", 1), Pet("ok", 2))
            local store = Filled(pets)
            pets[1] = Pet("x", 1, { [key] = value })
            Equal(Picks(store, pets, 2), "ok", key)
            local row = Q.List(store, pets)[1]
            Equal(row.available, false, key)
            Equal(row.preferred, false, key)
        end
    end
    local store = Filled(Journal(Pet("x", 1)))
    Equal(Picks(store, Journal(Pet("other", 1)), 1), "")
    Equal(Picks(store, secret, 1), "")
end

function tests.saved_queues_load()
    local pets = Journal(Pet("a", 1), Pet("b", 2))
    for _, saved in ipairs({ {}, { entries = "broken", order = "bogus", preferences = 5 },
        { entries = { false, {}, { petID = "" } } } }) do
        local raw = BattleBuddyStore.New()
        raw.levelingQueue = saved
        local store = BattleBuddyStore.Initialize(raw)
        Equal(#Q.List(store, pets), 0)
        Equal(Q.GetSettings(store).order, "ascending")
        Equal(next(Q.EffectivePreferences(store)), nil)
        assert(Q.Add(store, pets, { "a", "b" }))
        Equal(Order(store), "a b")
    end
    local raw = BattleBuddyStore.New()
    raw.levelingQueue = { entries = { { petID = "b" }, { petID = "a" }, { petID = "b" } } }
    Q.Update(raw, pets)
    Equal(Order(raw), "b a", "duplicates collapse to the first")
end

function tests.the_queue_survives_a_reload()
    local pets = Journal(Pet("a", 1), Pet("b", 2))
    local store = Filled(pets)
    Q.Move(store, "b", 1)
    Q.SetOption(store, pets, "paused", true)
    Q.SetDefaultPreferences(store, { minXP = 2 })
    pets[1].level, pets[1].quality = secret, secret
    Q.Update(store, pets)
    local loaded, status = BattleBuddyStore.Initialize(store)
    Equal(status, "current", "nothing secret or unsavable was stored")
    Equal(Order(loaded), "b a")
    Equal(Q.GetSettings(loaded).paused, true)
    Equal(Q.EffectivePreferences(loaded).minXP, 2)
end

function tests.options_are_checked()
    local pets = Journal(Pet("a", 1))
    local store = Filled(pets)
    Equal(Q.SetOption(store, pets, "unknown", true), false)
    Equal(Q.SetOption(store, pets, "paused", 1), false)
    Q.GetSettings(store).paused = true
    Equal(Q.GetSettings(store).paused, false, "settings are a copy")
end

local names, failures = {}, {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    local ok, message = pcall(tests[name])
    if not ok then failures[#failures + 1] = name .. ": " .. tostring(message) end
end
if #failures > 0 then error(#failures .. " of " .. #names .. " failed\n" .. table.concat(failures, "\n"), 0) end
print("queue_test: " .. #names .. " ok")
