BattleBuddyQueue = {}

local Queue = BattleBuddyQueue
local C = BattleBuddyCompatibility
local MaxLevel = BattleBuddyConfig.Policy.LevelingCompletionLevel
local MedianLevel, RareQuality, Magic, Mechanical = 10.5, 4, 6, 10

-- Indexed by the attacking pet type: the defending type that takes more or less damage from it.
local WeakTo = { 2, 6, 9, 1, 4, 3, 10, 5, 7, 8 }
local ResistantTo = { 8, 4, 2, 9, 1, 10, 5, 3, 6, 7 }

local LevelOrders = { ascending = true, median = true, descending = true }
local Groups = { "teams", "favorites", "rares" }
local Options = { activeSort = true, sortByName = true, paused = true, preferLiving = true, fullHealth = true }

local function Field(row, key, kind)
    return C.PublicValueOfType(C.ReadField(row, key), kind)
end

local function Finite(value)
    return type(value) == "number" and value >= 0 and value < math.huge
end

local function Number(row, key)
    local value = Field(row, key, "number")
    if Finite(value) then return value end
end

local function State(store)
    local state, entries, seen = store.levelingQueue, {}, {}
    for _, entry in ipairs(type(state.entries) == "table" and state.entries or {}) do
        local id = type(entry) == "table" and entry.petID
        if type(id) == "string" and id ~= "" and not seen[id] then
            entries[#entries + 1], seen[id] = entry, true
        end
    end
    state.entries = entries
    if not LevelOrders[state.order] then state.order = "ascending" end
    return state
end

local function Find(state, petID)
    for index, entry in ipairs(state.entries) do
        if entry.petID == petID then return index end
    end
end

-- Without pets.complete, a pet missing from the collection is unavailable, not unowned.
local function ReadJournal(pets)
    pets = C.PublicValueOfType(pets, "table") or {}
    local byID, readable, loaded = {}, true, false
    for index = 1, #pets do
        local row = Field(pets, index, "table")
        local id, owned = Field(row, "petID", "string"), Field(row, "owned", "boolean")
        if id then
            byID[id], loaded = row, true
        elseif owned ~= false then
            readable = false
        end
    end
    return byID, readable and loaded and Field(pets, "complete", "boolean") == true
end

local function Journal(name, ...)
    local call = C.ReadField(C_PetJournal, name)
    if type(call) ~= "function" then return end
    local ok, value = pcall(call, ...)
    if ok then return C.PublicValue(value) end
end

-- The collection's own rows call the maximum health "health".
function Queue.ReadPets(store, candidate)
    local pets, queued, readable = {}, { [candidate or 0] = true }, true
    for _, entry in ipairs(State(store).entries) do queued[entry.petID] = true end
    for _, row in ipairs(C.ReadPetCollection()) do
        if row.owned == true and row.petID then
            readable = readable and row.level ~= nil
            pets[#pets + 1] = { petID = row.petID, owned = true, speciesID = row.speciesID, name = row.name,
                petType = row.petType, level = row.level, xp = row.xp, maxXP = row.maxXP, quality = row.quality,
                favorite = row.favorite, canBattle = row.canBattle, health = row.currentHealth, maxHealth = row.health,
                summonable = queued[row.petID] and Journal("PetIsSummonable", row.petID) or nil, source = row }
        end
    end
    local ids = Journal("GetOwnedPetIDs")
    pets.complete = type(ids) == "table" and #ids > 0 and readable and #pets >= #ids
    return pets
end

function Queue.Contains(store, petID)
    return Find(State(store), petID) ~= nil
end

local function FullLevel(row)
    local level, xp, maximum = Number(row, "level"), Number(row, "xp"), Number(row, "maxXP")
    if level and xp and maximum and maximum > 0 and xp <= maximum then return level + xp / maximum end
end

function Queue.CanLevel(row)
    local level = Number(row, "level")
    return level ~= nil and level < MaxLevel and Field(row, "owned", "boolean") == true
        and Field(row, "canBattle", "boolean") == true
end

local function Rank(value)
    if value ~= nil then return value and 0 or 1 end
end

local Criteria = {
    ascending = FullLevel,
    descending = function(row)
        local level = FullLevel(row)
        return level and -level
    end,
    median = function(row)
        local level = FullLevel(row)
        return level and math.abs(level - MedianLevel)
    end,
    teams = function(row, teamed) return Rank(teamed[Field(row, "petID", "string")] == true) end,
    favorites = function(row) return Rank(Field(row, "favorite", "boolean")) end,
    rares = function(row)
        local quality = Number(row, "quality")
        return Rank(quality and quality >= RareQuality)
    end,
    name = function(row)
        local name = Field(row, "name", "string")
        return name and name:lower()
    end,
}

local function TeamedPets(store)
    local teamed = {}
    for _, team in pairs(store.teamsByID) do
        for _, petID in ipairs(type(team.pets) == "table" and team.pets or {}) do teamed[petID] = true end
    end
    return teamed
end

local function Ranks(row, criteria, teamed)
    if Field(row, "owned", "boolean") ~= true or not Number(row, "level") then return end
    local ranks = {}
    for index, criterion in ipairs(criteria) do
        ranks[index] = Criteria[criterion](row, teamed)
        if ranks[index] == nil then return end
    end
    return ranks
end

local function SortBy(store, pets, criteria)
    local state, byID, teamed, items = State(store), ReadJournal(pets), TeamedPets(store), {}
    if state.sortByName == true then criteria[#criteria + 1] = "name" end
    for index, entry in ipairs(state.entries) do
        items[index] = { entry = entry, index = index, ranks = Ranks(byID[entry.petID], criteria, teamed) }
    end
    table.sort(items, function(a, b)
        if (a.ranks == nil) ~= (b.ranks == nil) then return a.ranks ~= nil end
        for index = 1, a.ranks and #criteria or 0 do
            if a.ranks[index] ~= b.ranks[index] then return a.ranks[index] < b.ranks[index] end
        end
        return a.index < b.index
    end)
    for index, item in ipairs(items) do state.entries[index] = item.entry end
end

local function KeepSorted(store, pets)
    local state = State(store)
    if state.activeSort ~= true then return end
    local criteria = {}
    for _, group in ipairs(Groups) do
        if state[group] == true then criteria[#criteria + 1] = group end
    end
    criteria[#criteria + 1] = state.order
    SortBy(store, pets, criteria)
end

local function Remember(entry, row)
    for _, key in ipairs({ "speciesID", "level", "quality" }) do entry[key] = Number(row, key) or entry[key] end
end

local function Place(state, entry, position)
    table.insert(state.entries, math.max(1, math.min(position, #state.entries + 1)), entry)
end

local function Changed()
    if Queue.onChange then Queue.onChange() end
end

function Queue.Count(store) return #State(store).entries end

function Queue.Add(store, pets, petIDs, position)
    local state, byID, changed = State(store), ReadJournal(pets), false
    petIDs = C.PublicValue(petIDs)
    if type(position) ~= "number" then position = nil end
    if type(petIDs) ~= "table" then petIDs = { petIDs } end
    local added, reason = {}, nil
    for index = 1, #petIDs do
        local id = Field(petIDs, index, "string")
        local current = id and Find(state, id)
        if current and position and state.activeSort == true then
            reason = "active_sort"
        elseif id and Queue.CanLevel(byID[id]) and (position or not current) then
            changed = true
            local entry = current and table.remove(state.entries, current)
                or { petID = id, added = tonumber(date("%Y%m%d%H%M%S")) }
            Remember(entry, byID[id])
            added[#added + 1] = entry
        end
    end
    for index, entry in ipairs(added) do
        Place(state, entry, position and position + index - 1 or #state.entries + 1)
    end
    KeepSorted(store, pets)
    Changed()
    return changed, reason
end

function Queue.Remove(store, petID)
    local state = State(store)
    local index = Find(state, C.PublicValueOfType(petID, "string"))
    if not index then return false end
    table.remove(state.entries, index)
    Changed()
    return true
end

function Queue.Empty(store)
    State(store).entries = {}
    Changed()
end

function Queue.Move(store, petID, position)
    local state = State(store)
    if state.activeSort == true then return false, "active_sort" end
    local index = Find(state, C.PublicValueOfType(petID, "string"))
    if not index or type(position) ~= "number" then return false end
    Place(state, table.remove(state.entries, index), position)
    return true
end

function Queue.MoveToTop(store, petID)
    return Queue.Move(store, petID, 1)
end

function Queue.Sort(store, pets, criterion)
    local state = State(store)
    if LevelOrders[criterion] then
        state.order = criterion
    elseif criterion ~= "teams" and criterion ~= "favorites" and criterion ~= "rares" then
        return false
    elseif state.activeSort == true then
        state[criterion] = not state[criterion]
    end
    if state.activeSort == true then
        KeepSorted(store, pets)
    else
        SortBy(store, pets, { criterion })
    end
    return true
end

function Queue.SetOption(store, pets, key, value)
    if not Options[key] or type(value) ~= "boolean" then return false end
    State(store)[key] = value
    KeepSorted(store, pets)
    return true
end

function Queue.GetSettings(store)
    local state, settings = State(store), {}
    for key in pairs(Options) do settings[key] = state[key] == true end
    for _, group in ipairs(Groups) do settings[group] = state[group] == true end
    settings.order = state.order
    return settings
end

local function ValidPreference(key, value)
    if key == "allowMM" then return type(value) == "boolean" end
    if key == "expectedDD" then return Finite(value) and WeakTo[value] ~= nil end
    return (key == "minXP" or key == "maxXP" or key == "minHP" or key == "maxHP") and Finite(value)
end

local function Overlay(result, preferences)
    for key, value in pairs(type(preferences) == "table" and preferences or {}) do
        if ValidPreference(key, value) then result[key] = value end
    end
end

function Queue.SetDefaultPreferences(store, preferences)
    if type(preferences) ~= "table" then return false end
    for key, value in pairs(preferences) do
        if not ValidPreference(key, value) then return false end
    end
    local copy = {}
    Overlay(copy, preferences)
    State(store).preferences = copy
    return true
end

-- Takes a team ID, or a team that is not saved.
function Queue.EffectivePreferences(store, teamID)
    local result = {}
    local team = type(teamID) == "table" and teamID or teamID and store.teamsByID[teamID]
    local group = team and team.groupID and store.groupsByID[team.groupID]
    Overlay(result, State(store).preferences)
    Overlay(result, group and group.preferences)
    Overlay(result, team and team.preferences)
    return result
end

local function NeededHealth(preferences, family)
    local damage = preferences.expectedDD
    if not damage then return preferences.minHP end
    if not family then return math.huge end
    if family == WeakTo[damage] then return preferences.minHP * 3 / 2 end
    if family == ResistantTo[damage] then return preferences.minHP * 2 / 3 end
    return preferences.minHP
end

local function MeetsPreferences(row, preferences, state)
    local level, full, family = Number(row, "level"), FullLevel(row), Number(row, "petType")
    local health, maxHealth = Number(row, "health"), Number(row, "maxHealth")
    local maxXP, maxHP = preferences.maxXP, preferences.maxHP
    if maxXP and (maxXP % 1 == 0 and level or full or level + 1) > maxXP then return false end
    if maxHP and (not maxHealth or maxHealth > maxHP) then return false end
    if not (preferences.allowMM and (family == Magic or family == Mechanical)) then
        if preferences.minXP and (full or level) < preferences.minXP then return false end
        if preferences.minHP and (not maxHealth or maxHealth < NeededHealth(preferences, family)) then return false end
    end
    if state.preferLiving == true then
        if not health or health == 0 then return false end
        if state.fullHealth == true and (not maxHealth or health < maxHealth) then return false end
    end
    return true
end

function Queue.List(store, pets, teamID)
    local state, byID, rows = State(store), ReadJournal(pets), {}
    local preferences = Queue.EffectivePreferences(store, teamID)
    for index, entry in ipairs(state.entries) do
        local pet = byID[entry.petID]
        local available = Queue.CanLevel(pet) and Field(pet, "summonable", "boolean") == true
        rows[index] = { petID = entry.petID, pet = pet, available = available,
            preferred = available and (state.paused == true or MeetsPreferences(pet, preferences, state)) }
    end
    return rows
end

-- Also returns which of the picks miss the preferences.
function Queue.Pick(store, pets, count, teamID, exclude)
    local picks, others, used, rows = {}, {}, {}, Queue.List(store, pets, teamID)
    exclude = C.PublicValueOfType(exclude, "table") or {}
    for index = 1, #exclude do
        local petID = Field(exclude, index, "string")
        if petID then used[petID] = true end
    end
    for _, preferred in ipairs({ true, false }) do
        for _, row in ipairs(rows) do
            if #picks < count and row.available and row.preferred == preferred and not used[row.petID] then
                picks[#picks + 1] = row.petID
                others[row.petID] = not preferred or nil
            end
        end
    end
    return picks, others
end

local function FindCopy(state, pets, entry)
    for index = 1, #pets do
        local row = Field(pets, index, "table")
        local id = Field(row, "petID", "string")
        if id and not Find(state, id) and Queue.CanLevel(row) then
            local same = true
            for _, key in ipairs({ "speciesID", "level", "quality" }) do
                local value = Number(row, key)
                same = same and value ~= nil and value == entry[key]
            end
            if same then return id end
        end
    end
end

-- true or false from a complete reading, nil when the journal proves nothing.
function Queue.Absent(store, pets)
    local byID, complete = ReadJournal(pets)
    if not complete then return end
    for _, entry in ipairs(State(store).entries) do
        if not byID[entry.petID] then return true end
    end
    return false
end

function Queue.Signature(pets)
    local ids = {}
    for id in pairs((ReadJournal(pets))) do ids[#ids + 1] = id end
    table.sort(ids)
    return table.concat(ids, " ")
end

local function Process(store, pets, complete, atLogin, added)
    local state, byID = State(store), ReadJournal(pets)
    local missing, resolved, kept = {}, false, {}
    for _, entry in ipairs(state.entries) do
        local row = byID[entry.petID]
        missing[entry] = not row and complete or Field(row, "owned", "boolean") == false
        resolved = resolved or not missing[entry] and not (added and added[entry.petID])
    end
    for _, entry in ipairs(state.entries) do
        if missing[entry] then
            local id = not (atLogin and resolved) and FindCopy(state, pets, entry)
            if id then entry.petID, missing[entry] = id, false end
        end
        local row = byID[entry.petID]
        if not missing[entry] and (Number(row, "level") or 0) < MaxLevel then
            Remember(entry, row)
            kept[#kept + 1] = entry
        end
    end
    local before = #state.entries
    state.entries = kept
    KeepSorted(store, pets)
    if #kept ~= before then Changed() end
end

-- added holds the pets queued since login; they say nothing about reassigned IDs.
function Queue.Update(store, pets, atLogin, added)
    local _, complete = ReadJournal(pets)
    Process(store, pets, complete, atLogin, added)
end

function Queue.Progress(store, pets)
    Process(store, pets, false)
end
