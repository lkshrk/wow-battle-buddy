-- luacheck: globals BattleBuddyCompatibility BattleBuddyQueue BattleBuddyRandomPet BattleBuddyLoadout BattleBuddyDB C_PetJournal
BattleBuddySpecialSlots = {}

local Special, C = BattleBuddySpecialSlots, BattleBuddyCompatibility

local function Slotted(slot)
    local call = C.ReadField(C_PetJournal, "GetPetLoadOutInfo")
    if type(call) ~= "function" then return end
    local ok, id, _, _, _, locked = pcall(call, slot)
    if ok then return C.PublicValueOfType(id, "string"), C.PublicValue(locked) == true end
end

local function Numbers(slots)
    return (#slots == 1 and "slot " or "slots ") .. table.concat(slots, ", ")
end

-- team is a team ID, or a team that is not saved.
local function Pick(count, team, reserved)
    local store = type(BattleBuddyDB) == "table" and type(BattleBuddyDB.levelingQueue) == "table" and BattleBuddyDB
    if not store or #(store.levelingQueue.entries or {}) == 0 then return {}, {} end
    local pets = BattleBuddyQueue.ReadPets(store)
    for _, pet in ipairs(pets) do
        if pet.summonable == true then pet.summonable = BattleBuddyRandomPet.Usable(pet.petID) end
    end
    return BattleBuddyQueue.Pick(store, pets, count, team, reserved)
end

function Special.CanFill(count, team, reserved)
    return #Pick(count, team, reserved) == count
end

--- Puts the next queued pets into the given slots. Returns false and a reason, or true and notes for the player.
function Special.Fill(slots, team, reserved)
    local picks, others = Pick(#slots, team, reserved)
    local empty, unfit, notes = {}, {}, {}
    for index, slot in ipairs(slots) do
        local id = picks[index]
        if id then
            local ok, reason = BattleBuddyLoadout.DropPet(slot, id, true)
            if not ok then return false, reason end
            if others[id] then unfit[#unfit + 1] = slot end
        else
            empty[#empty + 1] = slot
        end
    end
    if #empty > 0 then notes[#notes + 1] = "The leveling queue has no pet for " .. Numbers(empty) end
    if #unfit > 0 then
        notes[#notes + 1] = "No queued pet fits the leveling preferences for " .. Numbers(unfit) .. ", so another one was used"
    end
    return true, notes
end

--- Fills every marked slot around the pets in the other slots.
function Special.FillMarked(team)
    local slots, reserved = {}, {}
    for slot = 1, 3 do
        local id, locked = Slotted(slot)
        if BattleBuddyLoadout.KeptSlot(slot) == 0 and not locked then slots[#slots + 1] = slot
        else reserved[#reserved + 1] = id end
    end
    return Special.Fill(slots, team, reserved)
end
