BattleBuddyLoadout = {}

local Loadout = BattleBuddyLoadout
local Compatibility = BattleBuddyCompatibility
local Public, Field = Compatibility.PublicValueOfType, Compatibility.ReadField
local loadedStore, loadedID, registeredDev
local kept, settled = {}, {}
local inWorld = false

function Loadout.Call(callback, ...)
    if type(callback) ~= "function" then return end
    local function Results(ok, ...)
        if not ok then return end
        local values = {}
        for i = 1, select("#", ...) do values[i] = Compatibility.PublicValue((select(i, ...))) end
        return unpack(values, 1, select("#", ...))
    end
    return Results(pcall(callback, ...))
end

local Read = Loadout.Call

local function Number(value)
    value = Public(value, "number")
    if value and value == value and value > -math.huge and value < math.huge then return value end
end

local function Index(value)
    value = Number(value)
    return value and value >= 1 and value <= 3 and value == math.floor(value) and value
end

--- The reason stays on the stage until something works again.
function Loadout.Report(reason)
    -- The stage shows what blocks every change by itself, for as long as it does.
    Loadout.problem = reason ~= Loadout.Blocked() and reason or nil
    if BattleBuddyStage then BattleBuddyStage.ShowMessage() end
    if reason and UIErrorsFrame then UIErrorsFrame:AddMessage(reason, 1, 0.3, 0.3) end
    return false, reason
end

local Report = Loadout.Report

--- Why nothing in the loadout can be changed right now.
function Loadout.Blocked()
    if Read(InCombatLockdown) ~= false then return "Loadout changes are unavailable in combat." end
    if Read(C_PetBattles and C_PetBattles.IsInBattle) ~= false then return "Loadout changes are unavailable during a pet battle." end
    if not inWorld then return "Wait until the world has loaded." end
    if Read(C_PetJournal and C_PetJournal.IsJournalUnlocked) ~= true then return "The pet journal is locked." end
    if not C_PetBattles or type(C_PetBattles.GetPVPMatchmakingInfo) ~= "function" then return "Matchmaking status is unavailable." end
    local ok, rawQueue = pcall(C_PetBattles.GetPVPMatchmakingInfo)
    local queue, state = Compatibility.PublicValue(rawQueue)
    if not ok or state == "secret" or state == "restricted" then return "Matchmaking status is unavailable." end
    if queue then return "Leave pet battle matchmaking to edit the loadout." end
end

function Loadout.LockReason(slot)
    local reason = Loadout.Blocked()
    if reason then return reason end
    local _, _, _, _, locked = Read(C_PetJournal and C_PetJournal.GetPetLoadOutInfo, slot)
    if locked ~= false then return "This battle pet slot is locked or unavailable." end
end

local LockReason = Loadout.LockReason

function Loadout.Pet(slot)
    local id, a, b, c, locked = Read(C_PetJournal and C_PetJournal.GetPetLoadOutInfo, slot)
    local pet = { id = Public(id, "string"), selected = { Number(a), Number(b), Number(c) }, locked = locked ~= false }
    if not pet.id then return pet end
    local species, custom, level, xp, maxXP, _, _, name, icon, family =
        Read(C_PetJournal and C_PetJournal.GetPetInfoByPetID, pet.id)
    pet.species, pet.custom, pet.name = Number(species), Public(custom, "string"), Public(name, "string")
    pet.level, pet.xp, pet.maxXP = Number(level), Number(xp), Number(maxXP)
    pet.icon, pet.family = Number(icon) or Public(icon, "string"), Number(family)
    local health, maximum, power, speed, rarity = Read(C_PetJournal and C_PetJournal.GetPetStats, pet.id)
    pet.health, pet.maximum, pet.power, pet.speed, pet.rarity =
        Number(health), Number(maximum), Number(power), Number(speed), Number(rarity)
    pet.breeds = BattleBuddyBreeds.Find(pet.species, pet.level, pet.rarity, pet.maximum, pet.power, pet.speed)
    if pet.species then
        pet.abilities, pet.levels = Read(C_PetJournal and C_PetJournal.GetPetAbilityList, pet.species)
    end
    return pet
end

local Pet = Loadout.Pet

--- What the loaded team saves for a slot it does not fill, until a pet is put there.
function Loadout.KeptSlot(slot)
    if kept[slot] then return kept[slot] end
    local team = loadedID and BattleBuddyTeams.GetTeam(loadedStore, loadedID)
    return team and Pet(slot).locked and team.pets[slot] or nil
end

function Loadout.Mark(slot) return kept[slot] end

--- Takes 0 for leveling, "ignored", "random:n" or nil, without touching the pet in the slot.
function Loadout.SetMark(slot, mark) kept[slot] = mark end

local function SettlePet(slot)
    local pet = Pet(slot)
    settled[slot] = settled[slot] or {}
    settled[slot].id, settled[slot].selected = pet.id, pet.selected
end

--- Takes the slots as they are now for what the loaded team holds.
function Loadout.Settle()
    for slot = 1, 3 do
        SettlePet(slot)
        settled[slot].mark = kept[slot]
    end
end

--- Whether the player changed the slots since the team was loaded or saved.
function Loadout.HasChanges()
    if not loadedID then return false end
    for slot = 1, 3 do
        local before, pet = settled[slot], Pet(slot)
        if before.mark ~= kept[slot] then return true end
        -- Only caging, releasing or trading a pet empties its slot.
        if not kept[slot] and not pet.locked and pet.id then
            if before.id ~= pet.id then return true end
            for tier = 1, 3 do
                if before.selected[tier] ~= pet.selected[tier] then return true end
            end
        end
    end
    return false
end

--- Whether saving would store other pets, also after a swap the player did not make.
function Loadout.CanSave()
    local team = Loadout.Loaded()
    if not team then return false end
    if Loadout.HasChanges() then return true end
    for slot = 1, 3 do
        local saved, pet = team.pets[slot], Pet(slot)
        local concrete = type(saved) == "string" and saved:match("^BattlePet%-") or type(saved) == "number" and saved > 0
        if concrete and not kept[slot] and pet.id and not pet.locked and pet.id ~= saved then return true end
    end
    return false
end

function Loadout.Loaded()
    local team = loadedStore and BattleBuddyTeams.GetTeam(loadedStore, loadedID)
    if team then return team, loadedStore, loadedID end
end

local function Drop(slot, petID, keepMark)
    slot, petID = Index(slot), Public(petID, "string")
    if not slot or not petID or not petID:match("^BattlePet%-.+") then return Report("Choose an owned battle pet and a valid slot.") end
    local reason = LockReason(slot)
    if reason then return Report(reason) end
    local species, _, _, _, _, _, _, _, _, _, _, _, _, _, canBattle = Read(C_PetJournal.GetPetInfoByPetID, petID)
    if not Number(species) or canBattle ~= true or Read(C_PetJournal.PetIsRevoked, petID) ~= false
        or Read(C_PetJournal.PetIsLockedForConvert, petID) ~= false then
        return Report("This pet is unavailable for battles.")
    end
    if Read(PetJournal_IsPendingCage, petID) then return Report("This pet is being put in a cage.") end
    if StaticPopup_Hide then
        StaticPopup_Hide("BATTLE_PET_RELEASE", petID)
        StaticPopup_Hide("BATTLE_PET_PUT_IN_CAGE", petID)
    end
    local from
    for index = 1, 3 do
        if Read(C_PetJournal.GetPetLoadOutInfo, index) == petID then from = index end
    end
    if from == slot then
        Report(nil)
        return true
    end
    if type(C_PetJournal.SetPetLoadOutInfo) ~= "function" or not pcall(C_PetJournal.SetPetLoadOutInfo, slot, petID) then
        return Report("The journal could not change this slot.")
    end
    if Read(C_PetJournal.GetPetLoadOutInfo, slot) ~= petID then return Report("The journal has not confirmed this pet change.") end
    if from then
        kept[slot], kept[from] = kept[from], kept[slot]
    elseif not keepMark then
        kept[slot] = nil
    end
    if keepMark and loadedID then
        SettlePet(slot)
        if from then
            SettlePet(from)
            settled[slot].mark, settled[from].mark = settled[from].mark, settled[slot].mark
        end
    end
    Report(nil)
    Loadout.Refresh()
    return true
end

--- keepMark is for swaps the player did not make, such as a healthier copy of the same pet.
function Loadout.DropPet(...) return Loadout.Once(Drop, ...) end

local function Choose(slot, tier, abilityID, settle)
    slot, tier, abilityID = Index(slot), Index(tier), Number(abilityID)
    if not slot or not tier or not abilityID then return Report("Choose an available ability.") end
    local reason = LockReason(slot)
    if reason then return Report(reason) end
    local pet = Pet(slot)
    -- A low pet's slot already holds abilities it has not unlocked.
    if pet.id and pet.selected[tier] == abilityID then
        Report(nil)
        return true
    end
    local usable = false
    for _, index in ipairs({ tier, tier + 3 }) do
        local id, level = Number(Field(pet.abilities, index)), Number(Field(pet.levels, index))
        if id == abilityID and level and pet.level and pet.level >= level then usable = true end
    end
    if not usable then return Report("This ability is not available at the pet's level.") end
    if type(C_PetJournal.SetAbility) ~= "function" or not pcall(C_PetJournal.SetAbility, slot, tier, abilityID) then
        return Report("The journal could not change this ability.")
    end
    if Pet(slot).selected[tier] ~= abilityID then return Report("The journal has not confirmed this ability change.") end
    if settle and loadedID then SettlePet(slot) end
    Report(nil)
    Loadout.Refresh()
    return true
end

function Loadout.ChooseAbility(...) return Loadout.Once(Choose, ...) end

function Loadout.ChangeMark(slot, mark)
    local reason = LockReason(slot)
    if reason then return Report(reason) end
    Loadout.SetMark(slot, mark)
    local ok, notes = true, {}
    if mark == 0 then ok, notes = BattleBuddySpecialSlots.FillMarked(loadedID) end
    Loadout.Refresh()
    if not ok then return Report(notes) end
    Report(#notes > 0 and table.concat(notes, "; ") or nil)
    return true
end

--- Why Find Alternatives cannot replace the pet in this slot.
function Loadout.SlotProblem(slot)
    local team = Loadout.Loaded()
    if not team then return "No saved team is loaded" end
    local species = ((team.tags or {})[slot] or {}).speciesID
    if species and species ~= Pet(slot).species then
        return "This slot holds a different pet than the loaded team. Load the team again first."
    end
end

--- The pets in the slots, their chosen abilities and the slot marks, as a team stores them.
function Loadout.Draft()
    local pets, tags = {}, {}
    for slot = 1, 3 do
        local pet = Pet(slot)
        pets[slot], tags[slot] = pet.id or "empty", {}
        if pet.species then
            local choices = {}
            for tier = 1, 3 do
                local chosen = pet.selected[tier]
                choices[tier] = chosen and (chosen == Number(Field(pet.abilities, tier)) and 1
                    or chosen == Number(Field(pet.abilities, tier + 3)) and 2) or 0
            end
            tags[slot] = { speciesID = pet.species, abilities = choices }
        end
        if kept[slot] and kept[slot] ~= "empty" then pets[slot], tags[slot] = kept[slot], {} end
    end
    return pets, tags
end

function Loadout.OpenSaveTeam(mode, opts)
    if Read(InCombatLockdown) ~= false then return Report("Teams cannot be changed in combat.") end
    local opened, reason = BattleBuddySaveTeamDialog.Open(mode, opts)
    if not opened then
        return Report(type(reason) == "string" and reason:find(" ") and reason or "Save Team could not be opened.")
    end
    Report(nil)
    return true
end

if StaticPopupDialogs then
    StaticPopupDialogs["BATTLEBUDDY_UNSAVED_SLOTS"] = {
        text = "The slots have changes that are not saved in %s.",
        button1 = "Load anyway",
        button2 = CANCEL or "Cancel",
        OnAccept = function(_, teamID) BattleBuddyTeamsPanel.Load(teamID) end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
end

--- Loads a team, asking first when that would drop changes to the loaded one.
function Loadout.RequestLoad(teamID)
    if Read(InCombatLockdown) ~= false then return Report("Teams cannot be changed in combat.") end
    local team = Loadout.Loaded()
    if team and Loadout.HasChanges() then
        StaticPopup_Show("BATTLEBUDDY_UNSAVED_SLOTS", team.name, nil, teamID)
        return
    end
    return BattleBuddyTeamsPanel.Load(teamID)
end

local holding, asked = 0, {}

--- Repaints asked for while this runs happen once, at the end.
function Loadout.Once(work, ...)
    holding = holding + 1
    local results = { pcall(work, ...) }
    holding = holding - 1
    if holding == 0 then
        local teams, slots = asked.teams, asked.slots
        asked = {}
        if teams then BattleBuddyTeamsPanel.Refresh() elseif slots then Loadout.Refresh() end
    end
    if not results[1] then error(results[2], 0) end
    return unpack(results, 2, 4)
end

function Loadout.Held(part)
    if holding > 0 then asked[part] = true end
    return holding > 0
end

function Loadout.Refresh()
    if Loadout.Held("slots") then return end
    if BattleBuddyStage then BattleBuddyStage.Refresh() end
    if BattleBuddyTopStrip then BattleBuddyTopStrip.Refresh() end
    if BattleBuddyQueuePanel then BattleBuddyQueuePanel.RefreshSoon() end
end

--- Loads the team of the last session again if its pets are still in the slots. Changes no slot.
function Loadout.Restore()
    if Loadout.restored or type(BattleBuddyDB) ~= "table" then return end
    local id = BattleBuddyDB.loadedTeam
    if loadedID or type(id) ~= "string" then Loadout.restored = true; return end
    local ready = false
    for slot = 1, 3 do ready = ready or Pet(slot).species ~= nil end
    if not ready then return end
    Loadout.restored = true
    local team = BattleBuddyTeams.GetTeam(BattleBuddyDB, id)
    if team and BattleBuddySaveTeamDialog.InSlots(team, true) then BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, id)
    else BattleBuddyDB.loadedTeam = nil end
end

local function RegisterDev()
    if registeredDev or not BattleBuddyDev then return end
    BattleBuddyDev.RegisterView("window-loadout", function()
        if Read(InCombatLockdown) ~= false or not SetCollectionsJournalShown then return false end
        SetCollectionsJournalShown(true, COLLECTIONS_JOURNAL_TAB_INDEX_PETS)
        return BattleBuddyWindow.Show()
    end, function() BattleBuddyWindow.Hide() end, function() return BattleBuddyWindow.IsActive() end)
    registeredDev = true
end

if hooksecurefunc and BattleBuddyScript then
    hooksecurefunc(BattleBuddyScript, "SetLoadedTeam", function(store, id)
        if store == nil and id == nil then
            loadedStore, loadedID, kept = nil, nil, {}
        elseif type(store) == "table" and type(id) == "string" then
            local team = BattleBuddyTeams.GetTeam(store, id)
            if not team then return end
            loadedStore, loadedID, kept = store, id, {}
            for i = 1, 3 do
                local pet = team.pets[i] or "empty"
                if pet == 0 or type(pet) == "string" and not pet:match("^BattlePet%-") then kept[i] = pet end
            end
            Loadout.Settle()
        end
        Loadout.problem = nil
        Loadout.Refresh()
    end)
end

if CreateFrame then
    Loadout.events = CreateFrame("Frame")
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
        "PET_JOURNAL_LIST_UPDATE", "PET_JOURNAL_PET_DELETED", "PET_JOURNAL_PETS_HEALED", "PET_BATTLE_LEVEL_CHANGED",
        "COMPANION_UPDATE", "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE", "PET_BATTLE_QUEUE_STATUS",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do Loadout.events:RegisterEvent(event) end
    Loadout.events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then inWorld = true end
        if event == "PLAYER_LEAVING_WORLD" then inWorld = false end
        RegisterDev()
        Loadout.Once(function()
            if inWorld then Loadout.Restore() end
            Loadout.Refresh()
        end)
    end)
    RegisterDev()
end
