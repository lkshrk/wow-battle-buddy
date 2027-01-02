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
    if (select(4, ...) or ""):find("DefaultPanelFlatTemplate", 1, true) then
        f.TitleContainer = CreateFrame("Frame", nil, f)
        f.TitleContainer.TitleText = f.TitleContainer:CreateFontString()
    end
    return f
end
Frames.Create = CreateFrame
UIParent = CreateFrame("Frame")
local secret = {}
issecretvalue = function(v) return rawequal(v, secret) end
canaccessvalue = function(v) return not rawequal(v, secret) end
InCombatLockdown = function() return false end
Frames.AllowUnknownMethods()
ScrollUtil = { InitScrollFrameWithScrollBar = function() end }
GetCursorInfo = function() end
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
for _, file in ipairs({ "Store", "Teams", "Compatibility", "EncounterContent", "Script/Parser", "Script/Share", "Theme", "Alternatives", "SaveTeamDialog", "EditWindow" }) do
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
Frames.AssertSize(D.frame, 764, 632)
D.SetField("name", "   "); assert(not D.CanSave())
D.SetField("name", "First"); assert(D.IsDirty()); D.SetField("name", "New Team"); assert(not D.IsDirty())
D.SetField("name", "First")
local first = assert(D.Save()); eq(T.GetTeam(store, first).name, "First")
open("save", {teamID = first}); D.SetField("name", "Renamed"); eq(D.Save(), first)
T.EditTeam(store, first, {script = "standby", preferences = {minHP = 10}, winrecord = {wins = 3}})
open("saveAs", {teamID = first}); assert(D.draft.name ~= "Renamed")
local second = assert(D.Save()); assert(second ~= first); eq(T.GetTeam(store, second).script, "standby")
open("saveAs"); D.SetField("name", "RENAMED"); local id, status = D.Save(); eq(id, nil); eq(status, "name_conflict")
assert(D.frame.confirm:IsShown()); assert(D.Save("copy") ~= first)
open("saveAs"); D.SetField("name", "renamed"); eq(D.Save("overwrite"), first)
open("save", {teamID = second}); D.SetField("name", "renamed"); eq(select(2, D.Save()), "name_conflict")
eq(D.Save("overwrite"), second); eq(T.GetTeam(store, first), nil)
open("save", {teamID = second})
local p = D.draft.preferences
p.minXP, p.maxXP = 2.5, 2; assert(not D.CanSave())
p.maxXP = 25; assert(D.CanSave())
p.minHP, p.maxHP = 100, 50; assert(not D.CanSave())
p.maxHP = 150; assert(D.CanSave())
D.draft.preferences, D.draft.winrecord, D.draft.targets, D.draft.targetNames = {}, {}, {}, {}
assert(D.Save())
local saved = T.GetTeam(store, second)
eq(saved.preferences, nil); eq(saved.targets, nil); eq(saved.winrecord, nil)
open("save", {teamID = second}); D.SetField("name", "Discard this"); D.Close(); eq(T.GetTeam(store, second).name, "renamed")
open("save", {teamID = second}); Frames.Fire(D.frame, "OnKeyDown", "ESCAPE")
assert(not D.frame:IsShown(), "nothing to save: Escape closes at once")
open("save", {teamID = second}); Frames.Fire(D.frame.cancel, "OnClick"); assert(not D.frame:IsShown())
for _, leave in ipairs({
    function() Frames.Fire(D.frame.cancel, "OnClick") end,
    function() Frames.Fire(D.frame.close, "OnClick") end,
    function() Frames.Fire(D.frame, "OnKeyDown", "ESCAPE") end,
    function() Frames.Fire(D.frame.name, "OnEscapePressed") end,
    function() Frames.Fire(D.frame.note, "OnEscapePressed") end,
    function() Frames.Fire(D.frame.scriptEditor, "OnEscapePressed") end,
}) do
    open("save", {teamID = second}); D.SetField("name", "Unsaved")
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
local function Edits()
    return {D.frame.name, D.frame.note, D.frame.scriptEditor}
end
for index in ipairs(Edits()) do
    open("save", {teamID = second}); D.SetField("name", "Unsaved")
    local edit = Edits()[index]; edit:SetFocus(); Frames.Fire(D.frame.cancel, "OnClick")
    eq(edit.focused, false); D.Close()
end
open("save", {teamID = second}); D.draft.winrecord.wins = 0; assert(not D.IsDirty())
D.Close(); open(); eq(D.draft.script, nil); D.SetScript("x"); assert(D.IsDirty()); D.SetScript(""); assert(not D.IsDirty()); D.Close()
local another = assert(T.CreateTeam(store, {name = "Another", pets = {39}})).teamID
open("save", {teamID = second}); D.SetField("name", "Unsaved")
assert(D.Open("save", {teamID = another, store = store}))
assert(D.frame.unsaved:IsShown()); eq(D.draft.name, "Unsaved")
Frames.Fire(D.frame.unsaved.keep, "OnClick"); eq(D.draft.name, "Unsaved")
Frames.Fire(D.frame.cancel, "OnClick"); Frames.Fire(D.frame.unsaved.discard, "OnClick")
assert(not D.frame:IsShown(), "Cancel in the prompt also drops the team that was to be opened")
open("save", {teamID = second}); D.SetField("name", "Unsaved"); D.Open("save", {teamID = another, store = store})
Frames.Fire(D.frame.unsaved.discard, "OnClick")
assert(D.frame:IsShown() and not D.frame.unsaved:IsShown()); eq(D.draft.name, "Another"); D.Close()
open("save", {teamID = second}); D.SetField("name", "Saved first"); D.Open("save", {teamID = another, store = store})
Frames.Fire(D.frame.unsaved.save, "OnClick"); eq(T.GetTeam(store, second).name, "Saved first"); eq(D.draft.name, "Another"); D.Close()
open("save", {teamID = second}); D.SetField("name", "Another"); D.Open("saveAs", {store = store})
Frames.Fire(D.frame.unsaved.save, "OnClick"); assert(D.frame.confirm:IsShown());
Frames.Fire(D.frame.cancel, "OnClick"); assert(D.frame.unsaved:IsShown() and not D.frame.confirm:IsShown(), "one prompt at a time")
Frames.Fire(D.frame.save, "OnClick"); assert(D.frame.confirm:IsShown() and not D.frame.unsaved:IsShown(), "one prompt at a time")
D.Close()
open("save", {teamID = second}); D.SetField("name", "Unsaved")
local opened, why = D.Open("saveAs", {store = store, draft = {name = "Import", pets = {39}}})
eq(opened, nil); assert(why:find("first", 1, true)); eq(D.draft.name, "Unsaved"); assert(not D.frame.unsaved:IsShown())
D.Close(); assert(T.EditTeam(store, second, {name = "renamed"})); assert(T.DeleteTeam(store, another, true))
open("save", {teamID = second}); Frames.Fire(D.frame, "OnKeyDown", "W"); eq(D.frame.propagates, true)
D.SetField("name", "Unsaved"); Frames.Fire(D.frame, "OnKeyDown", "ESCAPE"); eq(D.frame.propagates, false)
assert(D.frame.events.PLAYER_REGEN_DISABLED)
Frames.Fire(D.frame, "OnEvent", "PLAYER_REGEN_DISABLED"); eq(D.frame.propagates, true, "combat keys work behind the prompt")
InCombatLockdown = function() return true end
Frames.Fire(D.frame, "OnKeyDown", "ESCAPE"); eq(D.frame.propagates, true)
InCombatLockdown = function() return false end; D.Close()
open("save", {teamID = second}); D.SetField("name", ""); Frames.Fire(D.frame.cancel, "OnClick")
eq(D.frame.unsaved.save.enabled, false); D.Close()
open("save", {teamID = second}); D.SetField("name", "Kept"); Frames.Fire(D.frame.cancel, "OnClick")
eq(D.frame.unsaved.save.enabled, true); Frames.Fire(D.frame.unsaved.save, "OnClick")
assert(not D.frame:IsShown()); eq(T.GetTeam(store, second).name, "Kept")
assert(T.EditTeam(store, second, {name = "renamed"}))
open(); D.AddTarget({npcID = 456, name = "Other"}); D.AddTarget({npcID = 456}); eq(#D.draft.targets, 2)
eq(D.draft.targets[2], 456); D.RemoveTarget(1); eq(D.draft.targets[1], 456)
local squirt
for _, choice in ipairs(D.TargetChoices()) do if choice.name:find("Squirt", 1, true) then squirt = choice end end
D.AddTarget(squirt.target); eq(D.draft.targets[#D.draft.targets], 79179)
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
eq(D.frame.group:GetText(), "A Group");
D.Close()
local imported = {name = "Imported", pets = {39, "empty", "empty"},
    tags = {{speciesID = 39, abilities = {2, 1, 2}}, {}, {}}, targets = {456}, targetNames = {[456] = "Other"},
    preferences = {minHP = 123}, notes = "Imported notes", script = "standby"}
local count = #T.ListTeams(store)
open("saveAs", {draft = imported})
eq(D.draft.name, "Imported"); eq(D.draft.pets[1], 39)
eq(D.draft.tags[1].abilities[1], 2); eq(D.draft.targets[1], 456); eq(#D.draft.targets, 1)
eq(D.draft.preferences.minHP, 123); eq(D.draft.notes, "Imported notes")
assert(D.frame.columns[1].kind:GetText():find("not owned", 1, true))
eq(D.frame.scriptEditor:GetText(), "standby"); eq(#T.ListTeams(store), count)
D.frame.scriptEditor:SetText("use(1)"); Frames.Fire(D.frame.scriptEditor, "OnTextChanged", true)
eq(D.draft.script, "use(1)"); eq(imported.script, "standby")
eq(D.frame.scriptEditor:GetText(), "use(1)")
D.SetScript("standby"); eq(D.draft.script, "standby"); eq(D.frame.scriptEditor:GetText(), "standby")
D.SetScript("use(1)"); D.Close(); eq(#T.ListTeams(store), count)
open("saveAs", {draft = imported}); local importedID = assert(D.Save())
eq(T.GetTeam(store, importedID).script, "standby"); eq(T.GetTeam(store, importedID).pets[1], 39)
open("save", {teamID = importedID})
D.SetScript("standby\nbad syntax")
local valid, reason = D.ValidateScript(); eq(valid, false); assert(reason:find("Line 2", 1, true))
eq(T.GetTeam(store, importedID).script, "standby")
assert(D.frame.status:GetText():find("Line 2", 1, true))
for version = 0, 2 do
    D.SetScript(BattleBuddyScript.Export("use(1)", {version = version})); eq(D.draft.script, "use(1)")
end
eq(D.scriptValid, true); eq(D.frame.scriptEditor:GetText(), "use(1)")
eq(T.GetTeam(store, importedID).script, "standby")
D.SetScript(" "); eq(D.Save(), importedID); eq(T.GetTeam(store, importedID).script, nil)
open("save", {teamID = importedID}); D.SetScript("standby")
Frames.Fire(D.frame.scriptEditor, "OnEscapePressed")
assert(D.frame:IsShown() and D.frame.unsaved:IsShown()); eq(D.draft.script, "standby")
Frames.Fire(D.frame.unsaved.discard, "OnClick")
assert(not D.frame:IsShown()); eq(T.GetTeam(store, importedID).script, nil)
local printed, chat = {}, print
print = function(text) printed[#printed + 1] = text end
local scripted = assert(T.CreateTeam(store, {name = "Scripted", pets = {39}, script = "standby"}))
open("save", {teamID = scripted.teamID})
D.SetScript("standby\nbad syntax"); D.SetField("name", "Renamed too"); eq(D.Save(), scripted.teamID)
local kept = T.GetTeam(store, scripted.teamID)
eq(kept.name, "Renamed too"); eq(kept.script, "standby"); eq(kept.scriptDraft, "standby\nbad syntax")
eq(#printed, 1); assert(printed[1]:find("draft", 1, true))
open("save", {teamID = scripted.teamID})
eq(D.draft.script, "standby\nbad syntax"); assert(not D.IsDirty())
assert(D.frame.status:GetText():find("Line 2", 1, true), "a draft opens with its errors")
D.SetField("name", "Draft kept"); D.Save(); kept = T.GetTeam(store, scripted.teamID)
eq(kept.script, "standby"); eq(kept.scriptDraft, "standby\nbad syntax")
open("saveAs", {teamID = scripted.teamID}); local copied = T.GetTeam(store, assert(D.Save()))
eq(copied.script, "standby"); eq(copied.scriptDraft, "standby\nbad syntax")
open("save", {teamID = scripted.teamID}); D.SetScript("use(1)"); D.Save()
kept = T.GetTeam(store, scripted.teamID); eq(kept.script, "use(1)"); eq(kept.scriptDraft, nil)
open("save", {teamID = scripted.teamID}); D.SetScript("oops("); D.Save()
open("save", {teamID = scripted.teamID})
eq(D.frame.status:GetText():match("^[^\n]+"), "Draft. Save empty to keep the last working script.")
D.SetScript(""); D.Save()
kept = T.GetTeam(store, scripted.teamID); eq(kept.script, "use(1)"); eq(kept.scriptDraft, nil)
open("save", {teamID = scripted.teamID}); D.SetScript(""); D.Save()
kept = T.GetTeam(store, scripted.teamID); eq(kept.script, nil); eq(kept.scriptDraft, nil)
local running = assert(T.CreateTeam(store, {name = "Running", pets = {39}, script = "use(1)"}))
BattleBuddyScript.SetLoadedTeam(store, running.teamID)
open("saveAs", {draft = {name = "Running", pets = {40}, tags = {{speciesID = 40, abilities = {1, 1, 1}}}, script = "oops("}})
D.Save("overwrite"); kept = T.GetTeam(store, assert(T.FindByName(store, "Running")).teamID)
eq(kept.pets[1], 40); eq(kept.script, nil); eq(kept.scriptDraft, "oops(")
running = assert(T.EditTeam(store, kept.teamID, {script = "use(1)", scriptDraft = ""}))
BattleBuddyScript.SetLoadedTeam(store, running.teamID)
open("saveAs"); D.SetField("name", "Running"); D.SetScript("oops("); assert(D.Save("overwrite"))
kept = T.GetTeam(store, running.teamID); eq(kept.script, "use(1)"); eq(kept.scriptDraft, "oops(")
assert(T.EditTeam(store, running.teamID, {script = "was broken(", scriptDraft = ""}))
open("save", {teamID = running.teamID}); D.SetField("name", "Ran"); D.Save()
kept = T.GetTeam(store, running.teamID); eq(kept.script, nil); eq(kept.scriptDraft, "was broken(")
BattleBuddyScript.SetLoadedTeam(store, loaded.teamID)
open("saveAs", {draft = {name = "Broken import", pets = {39}, tags = {{speciesID = 39, abilities = {1, 1, 1}}}, script = "oops("}})
local broken = T.GetTeam(store, assert(D.Save())); eq(broken.script, nil); eq(broken.scriptDraft, "oops(")
print = chat
open("saveAs", {draft = {script = "standby"}})
eq(D.draft.pets[1], "BattlePet-1"); eq(D.draft.script, "standby"); D.Close()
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
open("save", {teamID = starred.teamID}); D.SetField("name", "Starred again"); D.Save(); eq(unloaded, nil)
local fielded = {name = "Starred again", pets = {}, tags = {}}
for slot = 1, 3 do fielded.pets[slot], fielded.tags[slot] = "BattlePet-" .. slot, {speciesID = 1, abilities = {2, 1, 2}} end
open("saveAs", {draft = fielded}); eq(D.Save("overwrite"), starred.teamID); eq(unloaded, nil)
fielded.tags[2].abilities = {0, 1, 2}
open("saveAs", {draft = fielded}); D.Save("overwrite"); eq(unloaded, nil)
fielded.tags[2].abilities = {1, 1, 2}
open("saveAs", {draft = fielded}); D.Save("overwrite"); eq(unloaded, starred.teamID)
open("saveAs", {draft = pasted}); D.SetField("name", "Starred again")
D.Save("overwrite"); eq(T.GetTeam(store, starred.teamID).favorite, true)
pasted.name, pasted.groupID = "Starred again", home.groupID
open("saveAs", {draft = pasted}); D.Save("overwrite")
starred = T.GetTeam(store, starred.teamID); eq(starred.groupID, home.groupID); eq(starred.favorite, nil)
eq(mutations, 0)
print("save team dialog tests passed")
