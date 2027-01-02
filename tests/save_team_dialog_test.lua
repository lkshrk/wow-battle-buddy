local root = (... or ".")
local Frames = dofile(root .. "/tests/support/frames.lua")
local create = Frames.Create
CreateFrame = function(...)
    local f = create(...)
    for _, method in ipairs({ "SetMovable", "SetClampedToScreen", "RegisterForDrag", "StartMoving", "StopMovingOrSizing",
        "SetTextColor", "SetDesaturated", "SetVertexColor", "EnableKeyboard",
        "SetScrollChild", "SetVerticalScroll", "EnableMouseWheel", "SetMultiLine",
        "SetFontObject", "HighlightText" }) do
        f[method] = function() end
    end
    function f:SetEnabled(value) self.enabled = value end
    function f:SetFocus() self.focused = true end
    function f:ClearFocus() self.focused = false end
    function f:SetPropagateKeyboardInput(value) self.propagates = value end
    function f:SetChecked(value) self.checked = value end
    function f:SetupMenu(callback) self.menu = callback end
    function f:SetDefaultText(value) self.text = value end
    function f:OverrideText(value) self.text = value end
    if select(4, ...) == "ButtonFrameTemplate" then
        f.CloseButton = CreateFrame("Button", nil, f)
        function f:SetTitle(value) self.titleText = value end
    end
    return f
end
Frames.Create = CreateFrame
UIParent = CreateFrame("Frame")
local secret = {}
issecretvalue = function(v) return rawequal(v, secret) end
canaccessvalue = function(v) return not rawequal(v, secret) end
InCombatLockdown = function() return false end
local target = { npcID = 123, name = "Opponent" }
BattleBuddyTargetDetection = { Current = function() return target end, ForUnit = function() return target, {} end, GetRecent = function() return {123} end }
local mutations = 0
C_PetJournal = {
    GetPetLoadOutInfo = function(slot) return "BattlePet-" .. slot, 104, 102, 106 end,
    GetPetInfoByPetID = function() return 1, "Pet", 25, 0, 100, 0, true, "Species", 134400 end,
    GetPetAbilityList = function() return {101, 102, 103, 104, 105, 106} end,
    GetPetAbilityInfo = function() return "Ability", 134400 end,
    GetPetInfoBySpeciesID = function() return "Species", 134400 end,
    GetPetStats = function() return 100, 100, 20, 20, 4 end,
    SetPetLoadOutInfo = function() mutations = mutations + 1 end,
    SetAbility = function() mutations = mutations + 1 end,
}
local views = {}
BattleBuddyDev = { RegisterView = function(name, show) views[name] = show end }
BattleBuddyScript = {SetLoadedTeam = function() end}
hooksecurefunc = function(object, key, callback)
    local original = object[key]
    object[key] = function(...)
        local result, reason = original(...)
        callback(...)
        return result, reason
    end
end
for _, file in ipairs({ "Store", "Teams", "Compatibility", "EncounterContent", "Script/Parser", "Script/Share", "SaveTeamDialog" }) do
    dofile(root .. "/BattleBuddy/" .. file .. ".lua")
end
local D, T = BattleBuddySaveTeamDialog, BattleBuddyTeams
local store = T.Initialize(nil)
local function eq(a, b) assert(a == b, tostring(a) .. " ~= " .. tostring(b)) end
local function open(mode, options)
    options = options or {}; options.store = store
    assert(D.Open(mode or "saveAs", options))
end
open()
eq(D.draft.name, "New Team")
eq(D.draft.pets[1], "BattlePet-1")
eq(D.draft.tags[1].abilities[1], 2)
eq(D.draft.tags[1].abilities[2], 1)
eq(D.draft.tags[1].abilities[3], 2)
eq(D.draft.targets[1], 123)
eq(D.frame.preview.slots[1].border.color[3], 1)
Frames.AssertSize(D.frame, 366, 385)
for _, tab in ipairs({ "Team", "Targets", "Preferences", "Wins", "Script" }) do
    D.SelectTab(tab); assert(D.frame.pages[tab]:IsShown())
end
D.SetName("   "); assert(not D.CanSave())
D.SetName("First"); assert(D.IsDirty()); D.Reset(); eq(D.draft.name, "New Team"); eq(D.tab, "Team")
D.SetName("First")
local first = assert(D.Save()); eq(T.GetTeam(store, first).name, "First")
open("save", {teamID = first}); D.SetName("Renamed"); eq(D.Save(), first)
T.EditTeam(store, first, {script = "standby", preferences = {minHP = 10}, winrecord = {wins = 3}})
open("saveAs", {teamID = first}); assert(D.draft.name ~= "Renamed")
local second = assert(D.Save()); assert(second ~= first); eq(T.GetTeam(store, second).script, "standby")
open("saveAs"); D.SetName("RENAMED"); local id, status = D.Save(); eq(id, nil); eq(status, "name_conflict")
assert(D.frame.confirm:IsShown()); assert(D.Save("copy") ~= first)
open("saveAs"); D.SetName("renamed"); eq(D.Save("overwrite"), first)
open("save", {teamID = second}); D.SetName("renamed"); eq(select(2, D.Save()), "name_conflict")
eq(D.Save("overwrite"), second); eq(T.GetTeam(store, first), nil)
open("save", {teamID = second})
D.SetPreference("minXP", "2.5"); D.SetPreference("maxXP", "2"); assert(not D.CanSave())
D.SetPreference("maxXP", "25"); assert(D.CanSave())
D.SetPreference("minHP", "100"); D.SetPreference("maxHP", "50"); assert(not D.CanSave())
D.SetPreference("maxHP", "150"); assert(D.CanSave())
D.SetWins("wins", 2); D.SetWins("losses", 1); eq(D.WinSummary().battles, 3)
eq(D.WinSummary().rate, 200 / 3)
D.ClearTab("Wins"); eq(D.WinSummary().battles, 0)
D.ClearTab("Preferences"); D.ClearTab("Targets"); assert(D.Save())
local saved = T.GetTeam(store, second)
eq(saved.preferences, nil); eq(saved.targets, nil); eq(saved.winrecord, nil)
open("save", {teamID = second}); D.SetName("Discard this"); D.Close(); eq(T.GetTeam(store, second).name, "renamed")
open("save", {teamID = second}); Frames.Fire(D.frame, "OnKeyDown", "ESCAPE")
assert(not D.frame:IsShown(), "nothing to save: Escape closes at once")
open("save", {teamID = second}); Frames.Fire(D.frame.cancel, "OnClick"); assert(not D.frame:IsShown())
for _, leave in ipairs({
    function() Frames.Fire(D.frame.cancel, "OnClick") end,
    function() Frames.Fire(D.frame.CloseButton, "OnClick") end,
    function() Frames.Fire(D.frame, "OnKeyDown", "ESCAPE") end,
    function() Frames.Fire(D.frame.name, "OnEscapePressed") end,
    function() Frames.Fire(D.frame.preferences.minHP, "OnEscapePressed") end,
}) do
    open("save", {teamID = second}); D.SetName("Unsaved")
    leave()
    assert(D.frame:IsShown() and D.frame.unsaved:IsShown(), "unsaved edits ask first")
    Frames.Fire(D.frame, "OnKeyDown", "ESCAPE")
    assert(D.frame:IsShown() and not D.frame.unsaved:IsShown()); eq(D.draft.name, "Unsaved")
    leave(); Frames.Fire(D.frame.unsaved.keep, "OnClick")
    assert(D.frame:IsShown() and not D.frame.unsaved:IsShown()); eq(D.draft.name, "Unsaved")
    leave(); Frames.Fire(D.frame.unsaved.discard, "OnClick")
    assert(not D.frame:IsShown()); eq(T.GetTeam(store, second).name, "renamed")
    open("save", {teamID = second}); assert(not D.frame.unsaved:IsShown()); D.Close()
end
for index, name in pairs({[2] = "Dragon", [6] = "Magical", [9] = "Water"}) do
    eq(D.frame.types[index].familyIcon.texture, "Interface\\Icons\\Pet_Type_" .. name)
end
eq(D.frame.titleText, "Save Team"); eq(D.frame.unsaved.titleText, "Unsaved Changes")
local function Edits()
    return {D.frame.name, D.frame.search, D.frame.scriptEditor, D.frame.scriptShare, D.frame.preferences.minHP, D.frame.wins.wins}
end
for index in ipairs(Edits()) do
    open("save", {teamID = second}); D.SetName("Unsaved")
    local edit = Edits()[index]; edit:SetFocus(); Frames.Fire(D.frame.cancel, "OnClick")
    eq(edit.focused, false); D.Close()
end
open("save", {teamID = second}); D.SetWins("wins", 1); D.SetWins("wins", 0); assert(not D.IsDirty())
D.Close(); open(); eq(D.draft.script, nil); D.SetScript("x"); assert(D.IsDirty()); D.SetScript(""); assert(not D.IsDirty()); D.Close()
local another = assert(T.CreateTeam(store, {name = "Another", pets = {39}})).teamID
open("save", {teamID = second}); D.SetName("Unsaved")
assert(D.Open("save", {teamID = another, store = store, tab = "Script"}))
assert(D.frame.unsaved:IsShown()); eq(D.draft.name, "Unsaved")
Frames.Fire(D.frame.unsaved.keep, "OnClick"); eq(D.draft.name, "Unsaved")
Frames.Fire(D.frame.cancel, "OnClick"); Frames.Fire(D.frame.unsaved.discard, "OnClick")
assert(not D.frame:IsShown(), "Cancel in the prompt also drops the team that was to be opened")
open("save", {teamID = second}); D.SetName("Unsaved"); D.Open("save", {teamID = another, store = store, tab = "Script"})
Frames.Fire(D.frame.unsaved.discard, "OnClick")
assert(D.frame:IsShown() and not D.frame.unsaved:IsShown()); eq(D.draft.name, "Another"); eq(D.tab, "Script"); D.Close()
open("save", {teamID = second}); D.SetName("Saved first"); D.Open("save", {teamID = another, store = store})
Frames.Fire(D.frame.unsaved.save, "OnClick"); eq(T.GetTeam(store, second).name, "Saved first"); eq(D.draft.name, "Another"); D.Close()
open("save", {teamID = second}); D.SetName("Another"); D.Open("saveAs", {store = store})
Frames.Fire(D.frame.unsaved.save, "OnClick"); assert(D.frame.confirm:IsShown()); eq(D.frame.confirm.titleText, "Overwrite Team")
Frames.Fire(D.frame.cancel, "OnClick"); assert(D.frame.unsaved:IsShown() and not D.frame.confirm:IsShown(), "one prompt at a time")
Frames.Fire(D.frame.save, "OnClick"); assert(D.frame.confirm:IsShown() and not D.frame.unsaved:IsShown(), "one prompt at a time")
D.Close()
open("save", {teamID = second}); D.SetName("Unsaved"); D.Open("save", {teamID = another, store = store})
D.Reset(); D.SetName("Saved after reset"); D.Save(); assert(not D.frame:IsShown(), "Reset drops the team that was to be opened")
open("save", {teamID = second}); D.SetName("Unsaved")
local opened, why = D.Open("saveAs", {store = store, draft = {name = "Import", pets = {39}}})
eq(opened, nil); assert(why:find("first", 1, true)); eq(D.draft.name, "Unsaved"); assert(not D.frame.unsaved:IsShown())
D.Close(); assert(T.EditTeam(store, second, {name = "renamed"})); assert(T.DeleteTeam(store, another, true))
open("save", {teamID = second}); Frames.Fire(D.frame, "OnKeyDown", "W"); eq(D.frame.propagates, true)
D.SetName("Unsaved"); Frames.Fire(D.frame, "OnKeyDown", "ESCAPE"); eq(D.frame.propagates, false)
assert(D.frame.events.PLAYER_REGEN_DISABLED)
Frames.Fire(D.frame, "OnEvent", "PLAYER_REGEN_DISABLED"); eq(D.frame.propagates, true, "combat keys work behind the prompt")
InCombatLockdown = function() return true end
Frames.Fire(D.frame, "OnKeyDown", "ESCAPE"); eq(D.frame.propagates, true)
InCombatLockdown = function() return false end; D.Close()
open("save", {teamID = second}); D.SetName(""); Frames.Fire(D.frame.cancel, "OnClick")
eq(D.frame.unsaved.save.enabled, false); D.Close()
open("save", {teamID = second}); D.SetName("Kept"); Frames.Fire(D.frame.cancel, "OnClick")
eq(D.frame.unsaved.save.enabled, true); Frames.Fire(D.frame.unsaved.save, "OnClick")
assert(not D.frame:IsShown()); eq(T.GetTeam(store, second).name, "Kept")
assert(T.EditTeam(store, second, {name = "renamed"}))
open(); D.AddTarget({npcID = 456, name = "Other"}); D.AddTarget({npcID = 456}); eq(#D.draft.targets, 2)
D.MoveTarget(2, -1); eq(D.draft.targets[1], 456); D.RemoveTarget(1); eq(D.draft.targets[1], 123)
Frames.Fire(D.frame.add, "OnClick"); assert(D.picking)
D.frame.search:SetText("Squirt")
Frames.Fire(D.frame.search, "OnTextChanged", true)
assert(D.frame.targetRows[2]:GetText():find("Squirt", 1, true))
Frames.Fire(D.frame.targetRows[2], "OnClick"); assert(not D.picking)
eq(D.draft.targets[#D.draft.targets], 79179)
Frames.Fire(D.frame.add, "OnClick"); assert(D.picking)
Frames.Fire(D.frame.pickerCancel, "OnClick"); assert(not D.picking)
Frames.Fire(D.frame.tabs.Preferences, "OnClick"); eq(D.tab, "Preferences")
D.frame.preferences.minXP:SetText("3a.5")
Frames.Fire(D.frame.preferences.minXP, "OnTextChanged", true); eq(D.draft.preferences.minXP, 3.5)
D.frame.wins.wins:SetText("1a2")
Frames.Fire(D.frame.wins.wins, "OnTextChanged", true); eq(D.draft.winrecord.wins, 12)
D.Close(); target = {name = "Unknown"}; open(); eq(D.draft.targets[1], "name:unknown")
D.Close(); target = {npcID = secret, name = secret}; open(); eq(#D.draft.targets, 0)
D.Close(); D.RegisterDev(); assert(views["save-team-dialog"]); views["save-team-dialog"](); assert(D.frame:IsShown())
D.Close()
local loaded = T.CreateTeam(store, {name = "Loaded", pets = {"BattlePet-old"}, script = "standby"})
BattleBuddyScript.SetLoadedTeam(store, loaded.teamID)
open("save"); eq(D.draft.name, "Loaded"); eq(D.draft.pets[1], "BattlePet-1")
eq(select(2, D.Save()), "loadout_changed"); eq(T.GetTeam(store, loaded.teamID).pets[1], "BattlePet-old")
eq(D.Save("overwrite"), loaded.teamID); eq(T.GetTeam(store, loaded.teamID).script, "standby")
local group = T.CreateGroup(store, {name = "A Group"})
open("save", {teamID = loaded.teamID})
local menu = {CreateRadio = function(_, name, selected, callback)
    if name == "A Group" then assert(not selected()); callback() end
end}
D.frame.group.menu(D.frame.group, menu); eq(D.draft.groupID, group.groupID)
eq(D.frame.group:GetText(), "A Group"); D.Reset(); eq(D.frame.group:GetText(), "Ungrouped Teams")
D.Close()
local imported = {name = "Imported", pets = {39, "empty", "empty"},
    tags = {{speciesID = 39, abilities = {2, 1, 2}}, {}, {}}, targets = {456}, targetNames = {[456] = "Other"},
    preferences = {minHP = 123}, notes = "Imported notes", script = "standby"}
local count = #T.ListTeams(store)
open("saveAs", {draft = imported, tab = "script"})
eq(D.tab, "Script"); eq(D.draft.name, "Imported"); eq(D.draft.pets[1], 39)
eq(D.draft.tags[1].abilities[1], 2); eq(D.draft.targets[1], 456); eq(#D.draft.targets, 1)
eq(D.draft.preferences.minHP, 123); eq(D.draft.notes, "Imported notes")
eq(D.frame.preview.slots[1].unresolved:GetText(), "Unresolved")
eq(D.frame.scriptEditor:GetText(), "standby"); eq(#T.ListTeams(store), count)
D.frame.scriptEditor:SetText("use(1)"); Frames.Fire(D.frame.scriptEditor, "OnTextChanged", true)
eq(D.draft.script, "use(1)"); eq(imported.script, "standby")
D.SelectTab("Team"); D.SelectTab("Script"); eq(D.frame.scriptEditor:GetText(), "use(1)")
D.Reset(); eq(D.draft.script, "standby"); eq(D.frame.scriptEditor:GetText(), "standby")
D.SetScript("use(1)"); D.Close(); eq(#T.ListTeams(store), count)
open("saveAs", {draft = imported}); local importedID = assert(D.Save())
eq(T.GetTeam(store, importedID).script, "standby"); eq(T.GetTeam(store, importedID).pets[1], 39)
open("save", {teamID = importedID, tab = "script"})
D.SetScript("standby\nbad syntax")
local valid, reason = D.ValidateScript(); eq(valid, false); assert(reason:find("Line 2", 1, true))
eq(D.ExportScript(), nil); eq(T.GetTeam(store, importedID).script, "standby"); eq(D.tab, "Script")
assert(D.frame.scriptFeedback:GetText():find("Line 2", 1, true))
D.SetScript("standby"); local share = assert(D.ExportScript())
eq(BattleBuddyScript.Import(share), "standby")
for version = 0, 2 do
    assert(D.ImportScript(BattleBuddyScript.Export("use(1)", {version = version})))
    eq(D.draft.script, "use(1)")
end
eq(D.ImportScript("garbage"), nil); eq(D.draft.script, "use(1)")
eq(T.GetTeam(store, importedID).script, "standby")
Frames.Fire(D.frame.scriptExport, "OnClick"); eq(D.scriptTransfer, "export")
eq(BattleBuddyScript.Import(D.frame.scriptShare:GetText()), "use(1)")
Frames.Fire(D.frame.scriptBack, "OnClick"); eq(D.scriptTransfer, nil)
Frames.Fire(D.frame.scriptImport, "OnClick"); eq(D.scriptTransfer, "import")
D.frame.scriptShare:SetText(BattleBuddyScript.Export("standby"))
Frames.Fire(D.frame.scriptImport, "OnClick"); eq(D.scriptTransfer, nil); eq(D.draft.script, "standby")
eq(T.GetTeam(store, importedID).script, "standby")
D.ClearTab("Team"); eq(D.draft.script, "")
D.Reset(); eq(D.draft.script, "standby")
D.SetScript(" "); eq(D.Save(), importedID); eq(T.GetTeam(store, importedID).script, nil)
open("save", {teamID = importedID, tab = "script"}); D.SetScript("standby")
Frames.Fire(D.frame.scriptEditor, "OnEscapePressed")
assert(D.frame:IsShown() and D.frame.unsaved:IsShown()); eq(D.draft.script, "standby")
Frames.Fire(D.frame.unsaved.discard, "OnClick")
assert(not D.frame:IsShown()); eq(T.GetTeam(store, importedID).script, nil)
local printed, chat = {}, print
print = function(text) printed[#printed + 1] = text end
local scripted = assert(T.CreateTeam(store, {name = "Scripted", pets = {39}, script = "standby"}))
open("save", {teamID = scripted.teamID, tab = "script"})
D.SetScript("standby\nbad syntax"); D.SetName("Renamed too"); eq(D.Save(), scripted.teamID)
local kept = T.GetTeam(store, scripted.teamID)
eq(kept.name, "Renamed too"); eq(kept.script, "standby"); eq(kept.scriptDraft, "standby\nbad syntax")
eq(#printed, 1); assert(printed[1]:find("draft", 1, true))
open("save", {teamID = scripted.teamID, tab = "script"})
eq(D.draft.script, "standby\nbad syntax"); assert(not D.IsDirty())
assert(D.frame.scriptFeedback:GetText():find("Line 2", 1, true), "a draft opens with its errors")
D.SetName("Draft kept"); D.Save(); kept = T.GetTeam(store, scripted.teamID)
eq(kept.script, "standby"); eq(kept.scriptDraft, "standby\nbad syntax")
open("saveAs", {teamID = scripted.teamID}); local copied = T.GetTeam(store, assert(D.Save()))
eq(copied.script, "standby"); eq(copied.scriptDraft, "standby\nbad syntax")
open("save", {teamID = scripted.teamID, tab = "script"}); D.SetScript("use(1)"); D.Save()
kept = T.GetTeam(store, scripted.teamID); eq(kept.script, "use(1)"); eq(kept.scriptDraft, nil)
open("save", {teamID = scripted.teamID, tab = "script"}); D.SetScript("oops("); D.Save()
open("save", {teamID = scripted.teamID, tab = "script"})
eq(D.frame.scriptFeedback:GetText():match("^[^\n]+"), "Draft. Save empty to keep the last working script.")
D.ClearTab("Script"); D.Save()
kept = T.GetTeam(store, scripted.teamID); eq(kept.script, "use(1)"); eq(kept.scriptDraft, nil)
open("save", {teamID = scripted.teamID}); D.ClearTab("Script"); D.Save()
kept = T.GetTeam(store, scripted.teamID); eq(kept.script, nil); eq(kept.scriptDraft, nil)
local running = assert(T.CreateTeam(store, {name = "Running", pets = {39}, script = "use(1)"}))
BattleBuddyScript.SetLoadedTeam(store, running.teamID)
open("saveAs", {draft = {name = "Running", pets = {40}, tags = {{speciesID = 40, abilities = {1, 1, 1}}}, script = "oops("}})
D.Save("overwrite"); kept = T.GetTeam(store, assert(T.FindByName(store, "Running")).teamID)
eq(kept.pets[1], 40); eq(kept.script, nil); eq(kept.scriptDraft, "oops(")
running = assert(T.EditTeam(store, kept.teamID, {script = "use(1)", scriptDraft = ""}))
BattleBuddyScript.SetLoadedTeam(store, running.teamID)
open("saveAs"); D.SetName("Running"); D.SetScript("oops("); assert(D.Save("overwrite"))
kept = T.GetTeam(store, running.teamID); eq(kept.script, "use(1)"); eq(kept.scriptDraft, "oops(")
assert(T.EditTeam(store, running.teamID, {script = "was broken(", scriptDraft = ""}))
open("save", {teamID = running.teamID}); D.SetName("Ran"); D.Save()
kept = T.GetTeam(store, running.teamID); eq(kept.script, nil); eq(kept.scriptDraft, "was broken(")
BattleBuddyScript.SetLoadedTeam(store, loaded.teamID)
open("saveAs", {draft = {name = "Broken import", pets = {39}, tags = {{speciesID = 39, abilities = {1, 1, 1}}}, script = "oops("}})
local broken = T.GetTeam(store, assert(D.Save())); eq(broken.script, nil); eq(broken.scriptDraft, "oops(")
print = chat
open("saveAs", {draft = {script = "standby"}, tab = "script"})
eq(D.draft.pets[1], "BattlePet-1"); eq(D.draft.script, "standby"); eq(D.tab, "Script"); D.Close()
open("saveAs", {draft = {name = "Loaded", script = "use(1)"}})
eq(select(2, D.Save()), "name_conflict"); eq(T.GetTeam(store, loaded.teamID).script, "standby")
local copyID = assert(D.Save("copy")); assert(copyID ~= loaded.teamID)
eq(T.GetTeam(store, copyID).script, "use(1)")
dofile(root .. "/BattleBuddy/TeamStrings.lua")
dofile(root .. "/BattleBuddy/Alternatives.lua")
dofile(root .. "/BattleBuddy/TeamMenus.lua")
local fixtures = dofile(root .. "/tests/fixtures/team_strings/corpus.lua")
count = #T.ListTeams(store)
local popup = BattleBuddyTeamMenus.Import(store, {dialog = function() end})
assert(popup:Submit(fixtures.team .. "\nstandby"))
eq(#T.ListTeams(store), count); eq(D.draft.name, "Clockwork"); eq(D.draft.script, "standby")
eq(D.draft.notes, "first\nsecond: note"); eq(D.draft.preferences.minHP, 100)
D.Close(); eq(#T.ListTeams(store), count)
popup = BattleBuddyTeamMenus.Import(store, {dialog = function() end})
assert(popup:Submit(fixtures.team .. "\nstandby"))
eq(#T.ListTeams(store), count)
local refreshed = false
BattleBuddyTeamsPanel = {Refresh = function()
    refreshed = true; eq(T.FindByName(store, "Clockwork").script, "standby")
end}
local committed = assert(D.Save()); eq(#T.ListTeams(store), count + 1)
eq(T.GetTeam(store, committed).script, "standby"); assert(refreshed)
local home = assert(T.CreateGroup(store, {name = "Home"}))
local starred = assert(T.CreateTeam(store, {name = "Starred", groupID = home.groupID, pets = {39}}))
assert(T.SetFavorite(store, starred.teamID, true))
local unloaded
BattleBuddyTeamsPanel = {Refresh = function() end, UnloadReplaced = function(_, teams) unloaded = teams[1].teamID end}
local pasted = {name = "Starred", pets = {40}, tags = {{speciesID = 40, abilities = {1, 1, 1}}}}
open("saveAs", {draft = pasted}); eq(D.Save("overwrite"), starred.teamID)
starred = T.GetTeam(store, starred.teamID)
eq(starred.pets[1], 40); eq(starred.favorite, true); eq(starred.homeID, home.groupID); eq(unloaded, starred.teamID)
unloaded = nil
open("save", {teamID = starred.teamID}); D.SetName("Starred again"); D.Save(); eq(unloaded, nil)
local fielded = {name = "Starred again", pets = {}, tags = {}}
for slot = 1, 3 do fielded.pets[slot], fielded.tags[slot] = "BattlePet-" .. slot, {speciesID = 1, abilities = {2, 1, 2}} end
open("saveAs", {draft = fielded}); eq(D.Save("overwrite"), starred.teamID); eq(unloaded, nil)
fielded.tags[2].abilities = {0, 1, 2}
open("saveAs", {draft = fielded}); D.Save("overwrite"); eq(unloaded, nil)
fielded.tags[2].abilities = {1, 1, 2}
open("saveAs", {draft = fielded}); D.Save("overwrite"); eq(unloaded, starred.teamID)
open("saveAs", {draft = pasted}); D.SetName("Starred again")
D.draft.groupID, D.groupAssumed = home.groupID, false
D.Reset(); D.SetName("Starred again"); D.Save("overwrite"); eq(T.GetTeam(store, starred.teamID).favorite, true)
pasted.name, pasted.groupID = "Starred again", home.groupID
open("saveAs", {draft = pasted}); D.Save("overwrite")
starred = T.GetTeam(store, starred.teamID); eq(starred.groupID, home.groupID); eq(starred.favorite, nil)
eq(mutations, 0)
print("save team dialog tests passed")
