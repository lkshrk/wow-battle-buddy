local root = (... or ".")
local Frames = dofile(root .. "/tests/support/frames.lua")
local function Equal(a, b) assert(a == b, tostring(a) .. " ~= " .. tostring(b)) end
local originalCreate = Frames.Create
Frames.Create = function(...)
    local f = originalCreate(...)
    function f:SetAlpha(v) self.alpha = v end
    function f:SetAtlas(v) self.atlas = v end
    function f:SetTexCoord(...) self.texCoord = { ... } end
    function f:SetVertexColor(...) self.tint = { ... } end
    function f:SetTextColor(...) self.textColor = { ... } end
    function f:SetDesaturated(v) self.desaturated = v end
    function f:SetEnabled(v) self.enabled = v end
    function f:SetDisabledTexture(v) self.disabledTexture = v end
    function f:SetNormalTexture(v) self.normalTexture = v end
    function f:SetHighlightTexture(v) self.highlightTexture = v end
    function f:RegisterForDrag(...) self.drags = { ... } end
    function f:RegisterForClicks(...) self.clicks = { ... } end
    function f:SetDisplayInfo(v) self.display = v end
    function f:ClearModel() self.display = nil end
    return f
end
CreateFrame = Frames.Create
UIParent = CreateFrame("Frame")
local secret = setmetatable({}, { __tostring = function() error("secret formatted") end })
issecretvalue = function(v) return rawequal(v, secret) end
canaccessvalue = function(v) return not rawequal(v, secret) end
local combat, battle, journalLocked, queued = false, false, false, false
local sets, choices, clears = 0, 0, 0
local current = { { "BattlePet-1", 101, 102, 103, false },
    { "BattlePet-2", 101, 102, 103, false }, { nil, nil, nil, nil, false } }
local health, petName, species, petIcon = 50, "My Pet", 1, 132199
local cursor, cursorPet, targetName
InCombatLockdown = function() return combat end
C_PetBattles = { IsInBattle = function() return battle end,
    GetPVPMatchmakingInfo = function() return queued and "queued" or nil end }
C_PetJournal = {
    GetPetLoadOutInfo = function(slot) return unpack(current[slot], 1, 5) end,
    GetPetInfoByPetID = function(id)
        if not id:match("^BattlePet%-%d+$") then return end
        return species, petName, 12, 20, 100, 200, false, "Species", petIcon, 8, 400, "Source", "Description", false, true, true, false
    end,
    GetPetStats = function() return health, 100, 20, 30, 3 end,
    GetPetAbilityList = function() return { 101, 102, 103, 104, 105, 106 }, { 1, 2, 4, 10, 15, 20 } end,
    GetPetAbilityInfo = function(id) return "Ability", id + 1000 end,
    PetIsSlotted = function() return false end,
    PetIsRevoked = function() return false end,
    PetIsLockedForConvert = function() return false end,
    IsJournalUnlocked = function() return not journalLocked end,
    SetPetLoadOutInfo = function(slot, id) sets = sets + 1; current[slot][1] = id end,
    SetAbility = function(slot, tier, id) choices = choices + 1; current[slot][tier + 1] = id end,
}
GetCursorInfo = function() return cursor, cursorPet end
ClearCursor = function() clears = clears + 1; cursor = nil end
UnitExists = function() return targetName ~= nil end
UnitIsPlayer = function() return false end
UnitName = function() return targetName end
UnitGUID = function() return "Creature-0-0-0-0-123-0" end
local views = {}
BattleBuddyDev = { RegisterView = function(name, show, hide, shown)
    views[name] = { show = show, hide = hide, shown = shown }
end }
Frames.AllowUnknownMethods()
local host = CreateFrame("Frame", nil, UIParent)
BattleBuddyWindow = { frame = host, Show = function() host:Show(); return true end,
    Hide = function() host:Hide() end, IsActive = function() return host:IsShown() end }
SetCollectionsJournalShown = function() end
COLLECTIONS_JOURNAL_TAB_INDEX_PETS = 2
hooksecurefunc = function(object, key, after)
    local before = object[key]
    object[key] = function(...) local result = before(...); after(...); return result end
end
dofile(root .. "/BattleBuddy/Compatibility.lua")
dofile(root .. "/BattleBuddy/BreedData.lua")
dofile(root .. "/BattleBuddy/Breeds.lua")
dofile(root .. "/BattleBuddy/Store.lua")
dofile(root .. "/BattleBuddy/Teams.lua")
BattleBuddyScript = {}
dofile(root .. "/BattleBuddy/Script/Runtime.lua")
BattleBuddyPetList = { Find = function() end }
BattleBuddyPetCard = { Attach = function() end, Update = function() end }
for _, name in ipairs({ "Theme", "EncounterCatalog", "EncounterContent", "TargetDetection", "Loadout", "Stage", "TopStrip" }) do
    dofile(root .. "/BattleBuddy/" .. name .. ".lua")
end
local L, Stage, Strip = BattleBuddyLoadout, BattleBuddyStage, BattleBuddyTopStrip
local stage, strip = Stage.Mount(host), Strip.Mount(host)
Frames.Fire(L.events, "OnEvent", "PLAYER_ENTERING_WORLD")
local cards = Stage.cards
Frames.AssertText(cards[1].name, "My Pet")
Frames.AssertText(cards[1].kind, "Uncommon Beast, Species")
Frames.AssertText(cards[1].health.text, "Hurt  50 / 100")
Frames.AssertText(cards[1].level, "12")
Frames.AssertText(cards[1].xp, "20% to level 13")
Equal(cards[1].face.texture.texture, 132199)
petName = nil
L.Refresh()
Frames.AssertText(cards[1].name, "Species")
petIcon = secret
L.Refresh()
Equal(cards[1].face.texture.texture, nil)
petName, petIcon = "My Pet", 132199
L.Refresh()
Frames.AssertShown(cards[3].vacant, true); Frames.AssertShown(cards[3].filled, false)
Frames.AssertText(cards[3].vacant.title, "Slot 3 is empty")
Equal(sets, 0); Equal(choices, 0)
health = 0
Frames.Fire(L.events, "OnEvent", "PET_JOURNAL_PETS_HEALED")
Frames.AssertText(cards[1].health.text, "Dead")
health = 100
Frames.Fire(L.events, "OnEvent", "PET_JOURNAL_LIST_UPDATE")
Frames.AssertText(cards[1].health.text, "100 / 100")

local first = cards[1].abilities[1]
Equal(first.chosen.abilityID, 101); Equal(first.spare.abilityID, 104)
Frames.Fire(first.spare, "OnClick")
Equal(choices, 1); Equal(current[1][2], 104)
Equal(first.chosen.abilityID, 104); Equal(first.spare.abilityID, 101)
local originalAbilitySetter = C_PetJournal.SetAbility
C_PetJournal.SetAbility = function() end
Equal(L.ChooseAbility(1, 1, 101), false)
Equal(current[1][2], 104)
C_PetJournal.SetAbility = originalAbilitySetter
Frames.AssertText(cards[1].abilities[2].spare.requirement, "15")
Frames.Fire(cards[1].abilities[2].spare, "OnClick")
Equal(choices, 1)

Equal(L.DropPet(2, "BattlePet-3"), true)
Equal(sets, 1); Equal(current[2][1], "BattlePet-3")
cursor, cursorPet = "battlepet", "BattlePet-4"
Frames.Fire(cards[3], "OnReceiveDrag")
Equal(sets, 2); Equal(clears, 1)
for _, state in ipairs({ "battle", "combat", "journal", "queue", "slot" }) do
    battle, combat, journalLocked, queued = state == "battle", state == "combat", state == "journal", state == "queue"
    current[1][5] = state == "slot"
    L.problem = nil
    L.Refresh()
    if state == "slot" then
        Frames.AssertText(cards[1].vacant.title, "Slot 1 is locked")
        Frames.AssertShown(stage.message, false)
    elseif not combat then
        Frames.AssertShown(stage.message, true); Frames.AssertShown(stage.note, false)
    end
    local beforeSets, beforeChoices = sets, choices
    L.DropPet(1, "BattlePet-5")
    L.ChooseAbility(1, 1, 101)
    cursor, cursorPet = "battlepet", "BattlePet-5"
    Frames.Fire(cards[1].pet, "OnReceiveDrag")
    Equal(sets, beforeSets); Equal(choices, beforeChoices)
    if state ~= "combat" then Frames.AssertShown(stage.message, true) end
    Equal(clears, 1)
end
battle, combat, journalLocked, queued, current[1][5] = false, false, false, false, false
local beforeSets, beforeChoices = sets, choices
L.DropPet(0, "BattlePet-1"); L.DropPet(1, "species:1"); L.ChooseAbility(1, 1, 999)
Equal(sets, beforeSets); Equal(choices, beforeChoices)

local store = BattleBuddyTeams.Initialize()
local team = assert(BattleBuddyTeams.CreateTeam(store, { name = "Own team", pets = { 0 }, script = "standby" }))
assert(BattleBuddyScript.SetLoadedTeam(store, team.teamID))
Frames.AssertText(stage.name, "Own team")
Equal(L.problem, nil)
Frames.AssertShown(cards[1].mark, true); Frames.AssertText(cards[1].mark.text, "Leveling")
Equal(L.HasChanges(), false)
local originalSetter = C_PetJournal.SetPetLoadOutInfo
C_PetJournal.SetPetLoadOutInfo = function() end
Equal(L.DropPet(1, "BattlePet-9"), false)
Equal(L.Mark(1), 0)
Equal(current[1][1], "BattlePet-1")
C_PetJournal.SetPetLoadOutInfo = originalSetter
local beforeConversion = sets
C_PetJournal.PetIsLockedForConvert = function() return true end
Equal(L.DropPet(1, "BattlePet-9"), false)
Equal(sets, beforeConversion)
C_PetJournal.PetIsLockedForConvert = function() return false end
Equal(L.DropPet(1, "BattlePet-8", true), true)
Equal(L.HasChanges(), false)
Equal(L.DropPet(2, "BattlePet-7", true), true)
Equal(L.HasChanges(), false)
L.SetMark(1, nil)
Equal(L.HasChanges(), true)
Equal(L.DropPet(1, "BattlePet-8", true), true)
Equal(L.HasChanges(), true)
L.SetMark(1, 0)
Equal(L.HasChanges(), false)
L.DropPet(1, "BattlePet-2")
Equal(L.Mark(1), nil); Equal(L.HasChanges(), true)
Frames.AssertShown(cards[1].mark, false)
Equal(stage.save.enabled, true)
Equal(BattleBuddyTeams.GetTeam(store, team.teamID).pets[1], 0)

petName, health, species = secret, secret, secret
Frames.Fire(L.events, "OnEvent", "PET_JOURNAL_LIST_UPDATE")
Frames.AssertText(cards[1].name, "Species")
Frames.AssertText(cards[1].health.text, "")
Frames.AssertShown(cards[1].abilities[1].chosen, false)
local beforeUnknownSets, beforeUnknownChoices = sets, choices
local originalBattle, originalCombat = C_PetBattles.IsInBattle, InCombatLockdown
C_PetBattles.IsInBattle = function() return secret end
Equal(L.DropPet(1, "BattlePet-1"), false)
L.ChooseAbility(1, 1, 101)
C_PetBattles.IsInBattle = originalBattle
InCombatLockdown = function() return secret end
Equal(L.DropPet(1, "BattlePet-1"), false)
L.ChooseAbility(1, 1, 101)
InCombatLockdown = originalCombat
local originalQueue = C_PetBattles.GetPVPMatchmakingInfo
C_PetBattles.GetPVPMatchmakingInfo = function() return secret end
Equal(L.DropPet(1, "BattlePet-1"), false)
C_PetBattles.GetPVPMatchmakingInfo = originalQueue
Equal(sets, beforeUnknownSets); Equal(choices, beforeUnknownChoices)
petName, health, species = "My Pet", 50, 1

local swept = 0
strip.revive.cooldown.SetCooldown = function() swept = swept + 1 end
for _, answer in ipairs({ function() error("unavailable") end, function() return secret end,
    function() return { startTime = secret, duration = 40 } end, function() return { startTime = 20, duration = secret } end }) do
    C_Spell = { GetSpellCooldown = answer }
    Frames.Fire(Strip.events, "OnEvent", "SPELL_UPDATE_COOLDOWN")
    Equal(swept, 0)
end
C_Spell = { GetSpellCooldown = function() return { startTime = 20, duration = 40 } end }
Frames.Fire(Strip.events, "OnEvent", "SPELL_UPDATE_COOLDOWN")
Equal(swept, 1)
Strip.SetTarget({ name = secret, enemies = secret })
Frames.AssertText(strip.name, "Unknown target")
for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "PET_JOURNAL_PETS_HEALED", "PET_JOURNAL_PET_DELETED",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE" }) do
    Equal(L.events.events[event], true)
end
Equal(views["window-loadout"].show(), true)
Equal(views["window-loadout"].shown(), true)
views["window-loadout"].hide()
Equal(views["window-loadout"].shown(), false)
host:Show()

C_PetJournal.GetPetInfoBySpeciesID = function(id) return "Species " .. id, 5000 + id, 3 end
BattleBuddyDB = BattleBuddyTeams.Initialize()
local npcID = 79179
targetName = "Squirt"
UnitGUID = function() return "Creature-0-0-0-0-" .. npcID .. "-0" end
local opened, openResult, loads, asked
BattleBuddySaveTeamDialog = { Open = function(mode, opts) opened = { mode = mode, opts = opts }; return openResult, "combat" end }
BattleBuddyTeamsPanel = { Load = function(id) loads = id; return true end, Refresh = function() L.Refresh() end }
StaticPopup_Show = function(...) asked = { ... } end
local function Target() Frames.Fire(Strip.events, "OnEvent", "PLAYER_TARGET_CHANGED") end

Target()
for index, id in ipairs({ 1400, 1401, 1402 }) do
    Frames.AssertShown(strip.enemies[index], true)
    Equal(strip.enemies[index].texture.texture, 5000 + id)
    Equal(strip.enemies[index].petName, "Species " .. id)
    Frames.AssertShown(strip.enemies[index].badge, true)
end
Frames.AssertShown(strip.save, true); Frames.AssertShown(strip.load, false); Frames.AssertShown(strip.loaded, false)

BattleBuddyScript.SetLoadedTeam(nil, nil)
openResult = {}
current[1] = { "BattlePet-1", 104, 102, 999, false }
current[3] = { nil, nil, nil, nil, false }
L.Refresh()
Frames.Fire(strip.save, "OnClick")
Equal(opened.mode, "saveAs"); Equal(opened.opts.store, BattleBuddyDB)
local draft = opened.opts.draft
Equal(draft.name, "Squirt")
Equal(draft.targets[1], 79179); Equal(draft.targetNames[79179], "Squirt")
Equal(draft.pets[1], "BattlePet-1"); Equal(draft.pets[3], "empty")
Equal(draft.tags[1].speciesID, 1)
Equal(table.concat(draft.tags[1].abilities, ","), "2,1,0")
openResult = nil
Frames.Fire(strip.save, "OnClick")
Frames.AssertText(stage.message, "Save Team could not be opened.")
local open = BattleBuddySaveTeamDialog.Open
BattleBuddySaveTeamDialog.Open = function() return nil, "Save or discard the team you are editing first." end
Frames.Fire(strip.save, "OnClick")
Frames.AssertText(stage.message, "Save or discard the team you are editing first.")
BattleBuddySaveTeamDialog.Open = open

local one = assert(BattleBuddyTeams.CreateTeam(BattleBuddyDB, { name = "Squirt", pets = { "BattlePet-1", 77, 0 },
    targets = { { npcID = 79179, name = "Squirt" } } }))
L.Refresh()
Frames.AssertShown(strip.save, false); Frames.AssertShown(strip.load, true)
Frames.AssertText(strip.detail, "Team for this target")
Equal(loads, nil)
Frames.Fire(strip.load, "OnClick")
Equal(loads, one.teamID)
openResult = {}
Strip.SaveTarget()
Equal(opened.opts.draft.name, "Squirt (2)")

local two = assert(BattleBuddyTeams.CreateTeam(BattleBuddyDB, { name = "Other", pets = { 77 },
    targets = { { npcID = 79179, name = "Squirt" } } }))
L.Refresh()
Frames.AssertText(strip.team, "Squirt"); Equal(strip.pets[1].petName, "My Pet"); Equal(strip.pets[2].petName, "Species 77"); Equal(strip.pets[3].petName, "Leveling pet")
BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, two.teamID)
Frames.AssertText(strip.team, "Other")
Frames.AssertShown(strip.loaded, true); Frames.AssertShown(strip.load, false)
loads = nil
L.DropPet(1, "BattlePet-6")
Equal(L.RequestLoad(one.teamID), nil)
Equal(loads, nil); Equal(asked[1], "BATTLEBUDDY_UNSAVED_SLOTS"); Equal(asked[2], "Other"); Equal(asked[4], one.teamID)
BattleBuddyScript.SetLoadedTeam(nil, nil)
combat = true
Equal(L.RequestLoad(one.teamID), false)
Equal(loads, nil); Equal(L.problem, "Teams cannot be changed in combat.")
combat = false

Equal(L.SlotProblem(2), "No saved team is loaded")
local held = L.Pet(2)
assert(BattleBuddyTeams.EditTeam(BattleBuddyDB, two.teamID, { pets = { 77, held.id }, tags = { {}, { speciesID = held.species + 1 } } }))
BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, two.teamID)
assert(L.SlotProblem(2):find("different pet", 1, true))
assert(BattleBuddyTeams.EditTeam(BattleBuddyDB, two.teamID, { tags = { {}, { speciesID = held.species } } }))
Equal(L.SlotProblem(2), nil)
BattleBuddyScript.SetLoadedTeam(nil, nil)

npcID, targetName = 555, "Stranger"
Target()
for _, enemy in ipairs(strip.enemies) do Frames.AssertShown(enemy, false) end
Frames.AssertShown(strip.load, false); Frames.AssertShown(strip.save, true)
assert(BattleBuddyTeams.CreateTeam(BattleBuddyDB, { name = "By name", pets = { 77 }, targets = { { name = "Stranger" } } }))
L.Refresh()
Frames.AssertShown(strip.load, true)
Strip.SetTarget({ name = "Two of them", state = "ambiguous" })
Frames.Fire(strip.save, "OnClick")
Equal(#opened.opts.draft.targets, 0)
Strip.SetTarget(nil)
for _, part in ipairs({ "load", "save", "loaded", "more", "team", "detail", "label", "arrow" }) do Frames.AssertShown(strip[part], false) end
for _, f in ipairs({ L.events, Strip.events, Stage.events, cards[1], host }) do Equal(f:GetScript("OnUpdate"), nil) end
print("loadout_test.lua: passed")
