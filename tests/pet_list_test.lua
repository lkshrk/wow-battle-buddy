local root = (... or ".")
local Frames = dofile(root .. "/tests/support/frames.lua")
Frames.Reset()
Frames.Install()
Frames.AllowUnknownMethods()
local function eq(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
CreateScrollBoxListGridView = function()
    return { SetElementInitializer = function(self, _, callback) self.initialize = callback end, SetElementSize = function() end }
end
CreateDataProvider = function(data) return { data = data } end
ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, bar, view)
    box.view, box.bar = view, bar
    function box:SetDataProvider(provider, retain) self.provider, self.retain = provider, retain end
    function box:ForEachFrame() end
end }
local create = CreateFrame
CreateFrame = function(kind, name, parent, template)
    local frame = create(kind, name, parent, template)
    if template == "SearchBoxTemplate" then frame.Instructions = frame:CreateFontString() end
    return frame
end
local combat, reads, pickups, applies, summons = false, 0, 0, 0, 0
InCombatLockdown = function() return combat end
issecretvalue = function() return false end
canaccessvalue = function() return true end
C_Timer = { After = function(_, callback) callback() end, NewTimer = function() error("timer forbidden") end }
C_PetJournal = {
    SetPetLoadOutInfo = function() applies = applies + 1 end,
    SummonPetByGUID = function() summons = summons + 1 end,
}
local pets = {
    { petID = "BattlePet-a", speciesID = 1, name = "Azure", speciesName = "Azure", owned = true, breeds = { "P/S" },
      icon = 123, level = 25, health = 1500, power = 300, speed = 280, quality = 4, petType = 2,
      favorite = true, summoned = true, abilities = { { name = "Flame", description = "Burns enemies", petType = 7 } } },
    { petID = "BattlePet-b", speciesID = 1, name = "Azure", owned = true, breeds = { "B/B", "H/P" },
      level = 1, quality = 2, petType = 2, abilities = {} },
    { speciesID = 2, name = "Missing", owned = false, petType = 5, abilities = {}, breeds = {} },
}
BattleBuddyDB = { teamsByID = { ["team:1"] = { pets = { "BattlePet-a" } } } }
for _, file in ipairs({ "Compatibility", "BreedData", "Breeds", "Theme", "PetQuery", "PetCard", "PetFilters", "PetList" }) do
    dofile(root .. "/BattleBuddy/" .. file .. ".lua")
end
BattleBuddyCompatibility.ReadPetCollection = function() reads = reads + 1; return pets end
BattleBuddyCompatibility.PickupPet = function(id) eq(id, "BattlePet-a"); pickups = pickups + 1; return true end
UIParent = CreateFrame("Frame")
local parent = CreateFrame("Frame", nil, UIParent)
BattleBuddyWindow = { frame = { pets = parent } }

local List = BattleBuddyPetList
local frame = assert(List.Mount(parent))
eq(List.Mount(parent), frame)
eq(#List.results, 3)
eq(List.Find("BattlePet-b"), pets[2])
eq(#List.Copies(1), 2)
eq(pets[1].inTeam, true); eq(pets[2].inTeam, false)
eq(pets[1].copies, 2); eq(pets[3].copies, 0)

local function Row(pet)
    local row = CreateFrame("Button", nil, frame.scrollBox)
    List.BindRow(row, pet)
    return row
end
local row, other, missing = Row(pets[1]), Row(pets[2]), Row(pets[3])
eq(row.kind:GetText(), "Rare Dragonkin"); eq(row.breed:GetText(), "P/S"); eq(row.state:GetText(), "Summoned")
eq(row.favorite:IsShown(), true); eq(row.level:GetText(), "25")
eq(other.breed:GetText(), "?"); eq(other.favorite:IsShown(), false)
eq(missing.kind:GetText(), "Critter, not owned"); eq(missing.breed:GetText(), ""); eq(missing.level:GetText(), "")
Frames.Fire(row, "OnDragStart", "LeftButton")
Frames.Fire(missing, "OnDragStart", "LeftButton")
eq(pickups, 1)

local function Search(text)
    frame.search:SetText(text)
    Frames.Fire(frame.search, "OnTextChanged", true)
    return #List.results
end
eq(Search("burns"), 1)
assert(frame.scrollBox.retain ~= true, "changed search must reset scrolling")
eq(Search("health>1400"), 1)
eq(Search("health>nonsense"), 3); eq(List.query.valid, false)
eq(Search(""), 3); eq(List.query.valid, true)

local families = BattleBuddyPetFilters.frame.families
IsAltKeyDown, IsShiftKeyDown = function() return false end, function() return false end
Frames.Fire(families[2], "OnClick"); eq(#List.results, 2)
Frames.Fire(families[2], "OnClick"); eq(#List.results, 3)
IsAltKeyDown = function() return true end
Frames.Fire(families[2], "OnClick"); eq(#List.results, 2)
IsAltKeyDown, IsShiftKeyDown = function() return false end, function() return true end
Frames.Fire(families[2], "OnClick"); eq(#List.results, 1)
IsShiftKeyDown = function() return false end
Frames.Fire(families[2], "OnClick")
eq(next(List.filters.families), nil); eq(#List.results, 3)

local events = assert(List.events)
assert(events.events.PET_JOURNAL_LIST_UPDATE)
local before, built = reads, frame.scrollBox.provider
Frames.Fire(events, "OnEvent", "PET_JOURNAL_LIST_UPDATE")
assert(reads > before)
eq(frame.scrollBox.provider, built)
pets[4] = { speciesID = 3, name = "New", owned = false, petType = 5, abilities = {}, breeds = {} }
Frames.Fire(events, "OnEvent", "PET_JOURNAL_LIST_UPDATE")
assert(frame.scrollBox.provider ~= built, "a new pet did not reach the list")
eq(frame.scrollBox.retain, true)
pets[4] = nil
Frames.Fire(events, "OnEvent", "PET_JOURNAL_LIST_UPDATE")
combat, before = true, reads
Frames.Fire(events, "OnEvent", "PET_JOURNAL_LIST_UPDATE")
eq(reads, before)
combat = false
Frames.Fire(events, "OnEvent", "PLAYER_REGEN_ENABLED")
assert(reads > before)

Frames.Fire(row, "OnClick", "LeftButton")
local copy = {}
for key, value in pairs(pets[1]) do copy[key] = value end
pets[1] = copy
List.Refresh()
List.BindRow(row, pets[1])
eq(row.selected:IsShown(), true)

local publicValue = BattleBuddyCompatibility.PublicValue
BattleBuddyCompatibility.PublicValue = function(value)
    if value == "Azure" then return nil, "restricted" end
    return publicValue(value)
end
eq(Search("azure"), 0)
BattleBuddyCompatibility.PublicValue = publicValue
eq(Search(""), 3)
eq(applies, 0); eq(summons, 0)
local function noUpdates(object)
    assert(not object.scripts.OnUpdate, "OnUpdate forbidden")
    for _, child in ipairs(object.children) do noUpdates(child) end
end
noUpdates(UIParent)

local lateView
BattleBuddyDev = { RegisterView = function(name) lateView = name; return true end }
Frames.Fire(events, "OnEvent", "ADDON_LOADED", "BattleBuddy")
eq(lateView, "window-pets")

local summonable, revoked, fanfare, summonedID = true, false, false, "BattlePet-a"
C_PetJournal.PetIsSummonable = function() return summonable end
C_PetJournal.PetIsRevoked = function() return revoked end
C_PetJournal.PetNeedsFanfare = function() return fanfare end
C_PetJournal.GetSummonedPetGUID = function() return summonedID end
C_PetJournal.SummonPetByGUID = function(id)
    summons = summons + 1
    summonedID = summonedID ~= id and id or nil
end
local selections = 0
List.onSelectionChanged = function() selections = selections + 1 end
function frame.scrollBox:ForEachFrame(callback) callback(row); callback(other) end
local provider = frame.scrollBox.provider
Frames.Fire(other, "OnClick", "LeftButton")
eq(selections, 1)
eq(row.selected:IsShown(), false)
eq(other.selected:IsShown(), true)
eq(frame.scrollBox.provider, provider)
eq(summons, 0)
local label, allowed = List.SummonState()
eq(label, "Summon"); eq(allowed, true)
eq(List.Summon(List.selectedPetID), true)
eq(summons, 1); eq(summonedID, "BattlePet-b")
label, allowed = List.SummonState()
eq(label, "Dismiss"); eq(allowed, true)
Frames.Fire(other, "OnDoubleClick", "LeftButton")
eq(summons, 2); eq(summonedID, nil)
Frames.Fire(other, "OnDoubleClick", "RightButton")
eq(summons, 2)
local function Refused(reason)
    local _, enabled, why = List.SummonState()
    eq(enabled, false)
    eq(why, reason)
    Frames.Fire(other, "OnDoubleClick", "LeftButton")
    eq(summons, 2)
end
summonable = false; Refused("This pet cannot be summoned right now."); summonable = true
revoked = true; Refused("This pet cannot be summoned right now."); revoked = false
fanfare = true; Refused("Unwrap this pet in Blizzard's Pet Journal first."); fanfare = false
combat = true; Refused("Pets cannot be summoned from here in combat."); combat = false
List.BindRow(other, pets[3])
Frames.Fire(other, "OnClick", "LeftButton")
Refused("Select a pet you own.")
List.selectedPetID = nil
eq(select(2, List.SummonState()), false)
print("pet_list_test.lua: passed")
