local root = (... or ".")
local Frames = dofile(root .. "/tests/support/frames.lua")
local secret = {}
issecretvalue = function(value) return value == secret end
canaccessvalue = function(value) return value ~= secret end
hooksecurefunc = function(object, key, callback)
    local original = object[key]
    object[key] = function(...)
        local result, reason = original(...)
        callback(...)
        return result, reason
    end
end
dofile(root .. "/BattleBuddy/Compatibility.lua")
dofile(root .. "/BattleBuddy/Config.lua")
dofile(root .. "/BattleBuddy/Store.lua")
dofile(root .. "/BattleBuddy/Teams.lua")
dofile(root .. "/BattleBuddy/TeamStrings.lua")
dofile(root .. "/BattleBuddy/EncounterCatalog.lua")
dofile(root .. "/BattleBuddy/TargetDetection.lua")
UIParent = CreateFrame("Frame")
local combat, battle, pvp, dead = false, false, false, false
InCombatLockdown = function() return combat end
C_PetBattles = { IsInBattle = function() return battle end,
    IsPlayerNPC = function() if pvp == secret then return secret end return not pvp end,
    GetNumPets = function() return 3 end, GetHealth = function() return dead and 0 or 100 end }
local units = {}
UnitExists = function(unit) return units[unit] ~= nil end
UnitIsPlayer = function() return false end
UnitGUID = function(unit)
    local id = units[unit]
    if id == secret then return secret end
    return id and ("Creature-0-1-2-3-" .. id .. "-123")
end
UnitName = function(unit) return units[unit] == secret and secret or units[unit] and ("NPC " .. units[unit]) end
local loads, opens, loaded = {}, 0
BattleBuddyScript = { SetLoadedTeam = function(_, id) loaded = id; return true end }
local unsaved = false
BattleBuddyLoadout = { HasChanges = function() return unsaved end }
BattleBuddyTeamsPanel = { Load = function(id)
    assert(not combat and not battle)
    loads[#loads + 1] = id
    BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, id)
    return true
end, Refresh = function() end }
BattleBuddyPetJournalSurface = { Open = function() opens = opens + 1; return true end }
BattleBuddyWindow = { IsActive = function() return false end }
local dev = {}
BattleBuddyDev = { RegisterView = function(name, show, hide) dev[name] = { show, hide } end }
BattleBuddyDB = BattleBuddyTeams.Initialize()
local T = BattleBuddyTeams
local function team(name, npc)
    return assert(T.CreateTeam(BattleBuddyDB, { name = name, targets = { { npcID = npc, name = "NPC " .. npc } } }))
end
local first, second = team("First", 101), team("Healthy", 101)
team("Mouse", 102)
team("Soft", 103)
local createFrame, detectionFrame = CreateFrame
CreateFrame = function(...)
    detectionFrame = createFrame(...)
    return detectionFrame
end
BattleBuddyTargetDetection.Start(BattleBuddyEncounterCatalog.BuildView({ schemaVersion = 1, catalogRevision = 1, records = {} }))
CreateFrame = createFrame
BattleBuddyLoadPrompt = { Show = function() end, Hide = function() end }
dofile(root .. "/BattleBuddy/AutoLoad.lua")
local A = BattleBuddyAutoLoad
local function set(key, value) assert(BattleBuddyConfig.SetSetting(key, value)) end
local function reset()
    A.Cancel()
    units = {}
    A.OnObservation()
    BattleBuddyScript.SetLoadedTeam(nil, nil)
    BattleBuddyDB.settingOverrides = {}
    loads, opens, combat, battle = {}, 0, false, false
end
assert(BattleBuddyConfig.GetSetting("onTarget") == "autoload")
units.target = 101
Frames.Fire(detectionFrame, "OnEvent", "PLAYER_TARGET_CHANGED")
assert(#loads == 1 and loaded == first.teamID and not A.prompt and opens == 0)
reset()
unsaved = true
units.target = 101
Frames.Fire(detectionFrame, "OnEvent", "PLAYER_TARGET_CHANGED")
assert(#loads == 0 and A.prompt and A.prompt.teams[1].teamID == first.teamID, "unsaved slots are not replaced without asking")
unsaved = false
reset()
local other = team("Other", 999)
units.target = 101
A.OnObservation()
units.target = nil
A.OnObservation()
units.target = 101
A.OnObservation()
assert(#loads == 1, "its team is still loaded")
BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, other.teamID)
A.OnObservation()
assert(#loads == 1 and loaded == other.teamID, "a team picked by hand stays while the target does")
assert(T.EditTeam(BattleBuddyDB, other.teamID, { notes = "edited" }))
A.OnObservation()
assert(#loads == 1 and loaded == other.teamID, "editing a team loads nothing")
reset()
units.target = 104
A.OnObservation()
local saved = team("Saved for the target", 104)
A.OnObservation()
assert(#loads == 0, "saving a team for the target loads nothing")
assert(T.DeleteTeam(BattleBuddyDB, saved.teamID, true) and T.DeleteTeam(BattleBuddyDB, other.teamID, true))
reset()
local load, attempts = BattleBuddyTeamsPanel.Load, 0
BattleBuddyTeamsPanel.Load = function() attempts = attempts + 1; return nil end
units.target = 101
for _ = 1, 3 do A.OnObservation() end
assert(attempts == 1, "a failed load is not repeated")
units.target = nil
A.OnObservation()
units.target = 101
A.OnObservation()
assert(attempts == 2, "targeting again retries")
BattleBuddyTeamsPanel.Load = load
reset()
set("onTarget", "none")
units.target = 101
A.OnObservation()
assert(#loads == 0 and not A.prompt)
set("onTarget", "prompt")
Frames.Fire(detectionFrame, "OnEvent", "PLAYER_TARGET_CHANGED")
assert(A.prompt and A.prompt.teams[1].teamID == first.teamID and #loads == 0)
A.Pick(3)
assert(A.prompt.index == 1, "there is no third team")
A.Pick(2)
assert(A.prompt.teams[A.prompt.index].teamID == second.teamID)
assert(A.LoadPrompt() and loaded == second.teamID and not A.prompt)
reset()
units.mouseover, units.softinteract = 102, 103
A.OnObservation()
assert(#loads == 0 and not A.prompt, "only the target loads a team")
reset()
set("onTarget", "autoload")
units.target = 999
A.OnObservation()
assert(#loads == 0)
units.target, combat = 101, true
A.OnObservation()
assert(#loads == 0)
combat, battle = false, true
A.OnObservation()
assert(#loads == 0)
battle = false
BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, second.teamID)
A.OnObservation()
assert(#loads == 0)
reset()
set("onTarget", "autoload")
units.target = secret
A.OnObservation()
assert(#loads == 0)
local original = BattleBuddyTargetDetection.ForUnit
BattleBuddyTargetDetection.ForUnit = function() return { state = "ambiguous", key = 101 }, { first } end
A.OnObservation()
assert(#loads == 0)
BattleBuddyTargetDetection.ForUnit = original
reset()
set("onTarget", "autoload")
units.target = 101
BattleBuddyTargetDetection.Refresh("target")
BattleBuddyTargetDetection.Current()
BattleBuddyTargetDetection.TeamsForCurrent(BattleBuddyDB)
assert(#loads == 0, "read-only target refresh cannot load")
reset()
set("onTarget", "autoload")
C_Scenario = { GetInfo = function() return "NPC 101" end }
A.OnObservation()
assert(#loads == 0, "scenario text without an NPC cannot trigger an interaction")
C_Scenario = nil
reset()
set("onTarget", "prompt")
units.target = secret
local unitName = UnitName
UnitName = function(unit) return unit == "nameplate1" and "NPC 101" or secret end
UnitIsUnit = function(left, right) return left == "nameplate1" and right == "target" end
BattleBuddyTargetDetection.Refresh("target", "nameplate1")
A.OnObservation()
assert(A.prompt and A.prompt.teams[1].teamID == first.teamID, "nameplate evidence reaches interaction")
UnitIsUnit = function() return false end
A.OnObservation()
assert(not A.prompt, "uncorrelated nameplate cannot retain interaction")
UnitName = unitName
reset()
units.target = 900
set("onTarget", "prompt")
A.OnObservation()
assert(not A.prompt)
local added = team("New target", 900)
assert(A.prompt and A.prompt.teams[1].teamID == added.teamID, "save reevaluates current target")
A.Cancel()
A.OnObservation()
assert(not A.prompt, "cancel suppresses repeated prompt")
assert(T.EditTeam(BattleBuddyDB, added.teamID, { name = "Edited" }))
assert(A.prompt and A.prompt.teams[1].name == "Edited")
combat = true
assert(not A.LoadPrompt() and #loads == 0)
combat = false
reset()
units.target = 901
set("onTarget", "prompt")
local importStore = T.Initialize()
local source = assert(T.CreateTeam(importStore, { name = "Imported", targets = { 901 } }))
local X = BattleBuddyTeamStrings
local text = assert(X.ExportTeam(importStore, source.teamID))
local preview = assert(X.Import(BattleBuddyDB, text))
assert(not A.prompt, "import preview does not interact")
assert(X.ApplyImport(BattleBuddyDB, preview))
assert(A.prompt and A.prompt.teams[1].name == "Imported", "committed import reevaluates")
A.Cancel()
assert(not X.ApplyImport(BattleBuddyDB, {}))
assert(not A.prompt, "failed mutation does not interact")
reset()
BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, first.teamID)
local function fire(event, ...)
    Frames.Fire(A.events, "OnEvent", event, ...)
end
fire("PET_BATTLE_OPENING_START")
fire("PET_BATTLE_FINAL_ROUND", 1)
fire("PET_BATTLE_OVER")
assert(T.GetTeam(BattleBuddyDB, first.teamID).winrecord.wins == 1, "every battle counts without a setting")
assert(T.EditTeam(BattleBuddyDB, first.teamID, { winrecord = {} }))
local function outcome(winner)
    A.OnEvent("PET_BATTLE_OPENING_START")
    A.OnEvent("PET_BATTLE_FINAL_ROUND", winner)
    A.OnEvent("PET_BATTLE_OVER")
    A.OnEvent("PET_BATTLE_OVER")
end
outcome(1)
outcome(2)
dead = true
outcome(0)
outcome(2)
dead = false
outcome(secret)
outcome(77)
local record = T.GetTeam(BattleBuddyDB, first.teamID).winrecord
assert(record.wins == 1 and record.losses == 1 and record.draws == 2 and record.battles == 4)
pvp = true
outcome(1)
outcome(2)
outcome(2)
pvp = secret
outcome(1)
pvp = false
outcome(1)
pvp = secret
A.OnEvent("PET_BATTLE_OPENING_START")
pvp = true
A.OnEvent("PET_BATTLE_FINAL_ROUND", 1)
A.OnEvent("PET_BATTLE_OVER")
A.OnEvent("PET_BATTLE_CLOSE")
-- After a /reload in a battle its start is never seen.
A.OnEvent("PET_BATTLE_FINAL_ROUND", 2)
A.OnEvent("PET_BATTLE_OVER")
A.OnEvent("PET_BATTLE_CLOSE")
-- Or it comes before the loaded team is restored.
BattleBuddyScript.SetLoadedTeam(nil, nil)
A.OnEvent("PET_BATTLE_OPENING_START")
BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, first.teamID)
A.OnEvent("PET_BATTLE_FINAL_ROUND", 2)
A.OnEvent("PET_BATTLE_OVER")
A.OnEvent("PET_BATTLE_CLOSE")
pvp = false
local pve, versus = T.SplitRecord(T.GetTeam(BattleBuddyDB, first.teamID))
assert(pve.wins == 3 and pve.losses == 1 and pve.draws == 2, "battles against NPCs")
assert(versus.wins == 2 and versus.losses == 4 and versus.draws == 0, "battles against players")
assert(dev["autoload-prompt"])
dev["autoload-prompt"][1]()
assert(A.prompt and A.prompt.preview)
assert(not A.LoadPrompt())
dev["autoload-prompt"][2]()
Frames.Reset()
