BattleBuddyCompatibility = {}

local Compatibility = BattleBuddyCompatibility

function Compatibility.PublicValueOfType(value, expectedType)
    local ok, public = pcall(Compatibility.ClassifyValue, value)
    if ok and type(public) == expectedType then return public end
end

function Compatibility.ClassifyValue(value, inspectors)
    inspectors = inspectors or {}
    local isSecret = inspectors.isSecret or issecretvalue
    local canAccess = inspectors.canAccess or canaccessvalue

    if isSecret(value) then
        return nil, "secret"
    end

    if not canAccess(value) then
        return nil, "restricted"
    end

    if value == nil then
        return nil, "unavailable"
    end

    return value, "usable"
end

function Compatibility.PublicValue(value, inspectors)
    local ok, result, state = pcall(Compatibility.ClassifyValue, value, inspectors)
    if ok then return result, state end
    return nil, "unavailable"
end

function Compatibility.ReadField(container, key, inspectors)
    container = Compatibility.PublicValue(container, inspectors)
    key = Compatibility.PublicValue(key, inspectors)
    if type(container) ~= "table" or key == nil then return nil, "unavailable" end
    local ok, value = pcall(function() return container[key] end)
    if not ok then return nil, "unavailable" end
    return Compatibility.PublicValue(value, inspectors)
end

local function ReadCall(api, name, ...)
    local method = Compatibility.ReadField(api, name)
    if type(method) ~= "function" then return end
    local function Pack(...) return { n = select("#", ...), ... } end
    local values = Pack(pcall(method, ...))
    if not values[1] then return end
    for index = 2, values.n do values[index] = Compatibility.PublicValue(values[index]) end
    return unpack(values, 2, values.n)
end

local function Number(value)
    value = Compatibility.PublicValueOfType(value, "number")
    if value and value == value and value > -math.huge and value < math.huge then return value end
end

local function Identifier(value, maximum)
    value = Number(value)
    if value and value >= 1 and value % 1 == 0 and (not maximum or value <= maximum) then return value end
end

local knownAbilities = {}

function Compatibility.ReadPetCollection()
    local public = Compatibility.PublicValueOfType
    local rows, seenPets, seenSpecies, abilities = {}, {}, {}, {}
    local summoned = public(ReadCall(C_PetJournal, "GetSummonedPetGUID"), "string")
    local function Add(petID, speciesID, owned, customName, level, favorite, speciesName, icon, petType, xp, maxXP, canBattle)
        petID, speciesID = public(petID, "string"), Identifier(speciesID)
        owned = public(owned, "boolean")
        level = owned and Number(level) or nil
        if not speciesID or (petID and seenPets[petID]) or (not petID and seenSpecies[speciesID]) then return end
        if petID then seenPets[petID] = true end
        seenSpecies[speciesID] = true
        local name = public(customName, "string")
        speciesName = public(speciesName, "string")
        if not name or name == "" then name = speciesName end
        local current, health, power, speed, quality, wrapped
        if petID then current, health, power, speed, quality = ReadCall(C_PetJournal, "GetPetStats", petID) end
        if petID then wrapped = ReadCall(C_PetJournal, "PetNeedsFanfare", petID) == true end
        abilities[speciesID] = abilities[speciesID] or knownAbilities[speciesID]
        if not abilities[speciesID] then
            local list, complete = {}, true
            local source = ReadCall(C_PetJournal, "GetPetAbilityListTable", speciesID)
            if type(source) == "table" then
                for index = 1, #source do
                    local entry = Compatibility.ReadField(source, index)
                    local id = Identifier((Compatibility.ReadField(entry, "abilityID")))
                    if id then
                        local _, abilityName, _, _, description, _, family, noHints = ReadCall(C_PetBattles, "GetAbilityInfoByID", id)
                        list[#list + 1] = { name = public(abilityName, "string"),
                            description = public(description, "string"), petType = Identifier(family, 10),
                            noHints = public(noHints, "boolean") }
                    end
                    local last = list[#list]
                    complete = complete and id ~= nil and last.name ~= nil and last.description ~= nil and last.petType ~= nil
                end
                if complete and #source > 0 then knownAbilities[speciesID] = list end
            end
            abilities[speciesID] = list
        end
        local breeds = BattleBuddyBreeds.Find(speciesID, level, Number(quality), Number(health), Number(power), Number(speed))
        rows[#rows + 1] = { petID = petID, speciesID = speciesID, name = name, breeds = breeds,
            speciesName = speciesName, icon = Identifier(icon), petType = Identifier(petType, 10),
            level = level, xp = Number(xp), maxXP = Number(maxXP), canBattle = public(canBattle, "boolean"),
            currentHealth = Number(current), health = Number(health), wrapped = wrapped == true, power = Number(power),
            speed = Number(speed), quality = Number(quality),
            owned = owned, favorite = public(favorite, "boolean"),
            summoned = petID ~= nil and petID == summoned, abilities = abilities[speciesID] }
    end
    local owned = ReadCall(C_PetJournal, "GetOwnedPetIDs")
    if type(owned) == "table" then
        for index = 1, #owned do
            local id = public(Compatibility.ReadField(owned, index), "string")
            if id then
                local info = ReadCall(C_PetJournal, "GetPetInfoTableByPetID", id)
                local function Field(key) return Compatibility.ReadField(info, key) end
                Add(id, Field("speciesID"), true, Field("customName"), Field("petLevel"),
                    Field("isFavorite"), Field("name"), Field("icon"), Field("petType"),
                    Field("xp"), Field("maxXP"), Field("canBattle"))
            end
        end
    end
    local count = public(ReadCall(C_PetJournal, "GetNumPets"), "number")
    if count and count >= 0 and count < math.huge then
        for index = 1, count do
            local id, species, isOwned, custom, level, favorite, _, name, icon, family = ReadCall(C_PetJournal, "GetPetInfoByIndex", index)
            Add(id, species, isOwned, custom, level, favorite, name, icon, family)
        end
    end
    return rows
end

function Compatibility.PickupPet(petID)
    petID = Compatibility.PublicValueOfType(petID, "string")
    local pickup = Compatibility.ReadField(C_PetJournal, "PickupPet")
    if not petID or petID == "" or type(pickup) ~= "function" then return false end
    local ok, combat = pcall(InCombatLockdown)
    if not ok or Compatibility.PublicValueOfType(combat, "boolean") ~= false then return false end
    local info = ReadCall(C_PetJournal, "GetPetInfoTableByPetID", petID)
    if not Identifier((Compatibility.ReadField(info, "speciesID"))) then return false end
    return pcall(pickup, petID)
end

local creatureNames = {}

--- An enemy's name in the player's language. The game may need a moment to fetch it, so nil can change to a name later.
function BattleBuddyCompatibility.CreatureName(npcID)
    if creatureNames[npcID] then return creatureNames[npcID] end
    local get = BattleBuddyCompatibility.ReadField(C_TooltipInfo, "GetHyperlink")
    if type(get) ~= "function" or type(npcID) ~= "number" then return end
    local ok, data = pcall(get, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npcID))
    local lines = ok and BattleBuddyCompatibility.ReadField(data, "lines")
    local line = BattleBuddyCompatibility.ReadField(lines, 1)
    local name = BattleBuddyCompatibility.PublicValueOfType(BattleBuddyCompatibility.ReadField(line, "leftText"), "string")
    if not name or name == "" or name == UNKNOWN or name == RETRIEVING_DATA then return end
    creatureNames[npcID] = name
    return name
end
