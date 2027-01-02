local root = (... or ".")
InCombatLockdown = function() return false end
issecretvalue = function() return false end
canaccessvalue = function() return true end
for _, file in ipairs({ "Config", "Compatibility", "Store", "Persistence", "Teams", "Script/Parser", "Script/Share", "TeamStrings", "Alternatives", "TeamMenus" }) do
    dofile(root .. "/BattleBuddy/" .. file .. ".lua")
end
local T, M, S = BattleBuddyTeams, BattleBuddyTeamMenus, BattleBuddyScript
local fixtures = dofile(root .. "/tests/fixtures/team_strings/corpus.lua")
local references = dofile(root .. "/tests/fixtures/team_strings/reference.lua")
local db = assert(T.Initialize(BattleBuddyStore.New()))
local opened
BattleBuddySaveTeamDialog = { Open = function(mode, opts) opened = { mode = mode, opts = opts }; return true end }
local callbacks = { dialog = function() end }
local function Stage(text)
    opened = nil
    local popup = M.Import(db, callbacks)
    assert(popup.acceptLabel == "Continue")
    assert(#T.ListTeams(db) == 0)
    assert(popup:Submit(text))
    assert(#T.ListTeams(db) == 0, "Continue must never save a single team")
    assert(opened and opened.mode == "saveAs" and opened.opts.store == db and popup.done)
    return opened.opts.draft
end
local draft = Stage(fixtures.team)
assert(draft.name == "Clockwork" and draft.pets[1] == 13 and draft.tags[1].abilities[2] == 2)
assert(draft.notes == "first\nsecond: note" and draft.targets[2] == 1024 and draft.preferences.minHP == 100)
assert(Stage(references[8]).name == "Boss: Hero")
assert(Stage(fixtures.script).script == "standby")
assert(Stage(fixtures.team .. "\n\nstandby\nchange(next)").script == "standby\nchange(next)")
assert(Stage("standby\n" .. fixtures.empty).name == "Vacant")
assert(Stage("standby").script == "standby")
for version = 0, 2 do
    local share = S.Export("standby", { version = version })
    assert(Stage(share).script == "standby")
    assert(Stage(fixtures.team .. "\n" .. share).name == "Clockwork")
    assert(Stage(share .. "\n" .. fixtures.empty).name == "Vacant")
end
for version = 1, 2 do
    assert(Stage(S.Export("standby", { version = version, plugin = "Rematch", extra = fixtures.empty })).name == "Vacant")
    for _, bad in ipairs({
        { extra = 42, reason = "Invalid Rematch team metadata" },
        { extra = fixtures.empty .. "garbage", reason = "Invalid or truncated team" },
        { extra = fixtures.backup, reason = "Script share requires exactly one team" },
        { extra = fixtures.script, code = "change(next)", reason = "Conflicting attached scripts" },
    }) do
        local share = S.Export(bad.code or "standby", { version = version, plugin = "Rematch", extra = bad.extra })
        for _, wire in ipairs({ share, fixtures.team .. "\n" .. share, (share:gsub("# Version: 1\n", "")) }) do
            opened = nil
            local importing = M.Import(db, callbacks)
            local ok, reason = importing:Submit(wire)
            assert(not ok and not opened and not importing.done, "Invalid encoded team must not become a script-only draft")
            assert(reason:find(bad.reason, 1, true), reason)
            assert(#T.ListTeams(db) == 0)
        end
    end
end
for _, text in ipairs({ fixtures.group, fixtures.backup, fixtures.team .. "\n" .. fixtures.empty }) do
    opened = nil
    local popup = M.Import(db, callbacks)
    assert(popup:Submit(text) and popup.preview and not opened)
    assert(popup.acceptLabel == "Import " .. #popup.preview.teams .. " teams")
    assert(#T.ListTeams(db) == 0)
end
for _, text in ipairs({ "garbage", "", " \n ", fixtures.team .. "\nnot a script", fixtures.script .. "\nchange(next)" }) do
    opened = nil
    local popup = M.Import(db, callbacks)
    local ok, reason = popup:Submit(text)
    assert(not ok and type(reason) == "string" and not opened and not popup.done)
end
do
    local loaded
    BattleBuddyTeamsPanel = { LoadUnsaved = function(value) loaded = value; return true end }
    opened = nil
    local loading = M.Import(db, callbacks)
    assert(loading:Load(fixtures.team) and loading.done and not opened)
    assert(loaded.name == "Clockwork" and loaded.pets[1] == 13)
    assert(#T.ListTeams(db) == 0, "Load must not save the team")
    for _, text in ipairs({ "standby", fixtures.backup, "garbage", "" }) do
        loaded, loading = nil, M.Import(db, callbacks)
        local ok, reason = loading:Load(text)
        assert(not ok and type(reason) == "string" and not loaded and not loading.done and not loading.preview)
    end
    BattleBuddyTeamsPanel.LoadUnsaved = function() return false, "Teams cannot be loaded in combat." end
    loading = M.Import(db, callbacks)
    local ok, reason = loading:Load(fixtures.team)
    assert(not ok and reason == "Teams cannot be loaded in combat." and not loading.done)
end
local popup = M.Import(db, callbacks)
assert(not popup:Submit("garbage"))
assert(popup:Submit(fixtures.team), "A failed paste can be corrected")
assert(#T.ListTeams(db) == 0)
local Frames = dofile(root .. "/tests/support/frames.lua")
Frames.Install()
Frames.AllowUnknownMethods()
UIParent, UISpecialFrames = CreateFrame("Frame"), {}
ScrollUtil = { InitScrollFrameWithScrollBar = function() end }
dofile(root .. "/BattleBuddy/Theme.lua")
dofile(root .. "/BattleBuddy/TeamMenus.lua")
M = BattleBuddyTeamMenus
M.Import(db)
local frame = BattleBuddyTeamText
local scroll = frame.area.scroll
function scroll:GetVerticalScroll() return self.offset or 0 end
function scroll:SetVerticalScroll(value) self.offset = value end
function scroll:GetHeight() return 100 end
frame.edit:SetText("garbage")
Frames.Fire(frame.accept, "OnClick")
assert(frame:IsShown() and frame.error:GetText():find("Unable to read", 1, true))
assert(#T.ListTeams(db) == 0)
frame.edit:SetText(string.rep("standby\n", 80))
assert(not frame.edit:GetScript("OnUpdate"))
Frames.Fire(frame.edit, "OnCursorChanged", 0, -600, 1, 12)
assert(scroll.offset and scroll.offset > 0, "Cursor follows a long paste")
Frames.Fire(frame.edit, "OnCursorChanged", 0, 0, 1, 12)
assert(scroll.offset == 0)
Frames.Fire(frame.cancel, "OnClick")
assert(not frame:IsShown() and #T.ListTeams(db) == 0)
M.Import(db)
assert(frame.error:GetText() == "")
frame.edit:SetText(fixtures.team)
Frames.Fire(frame.accept, "OnClick")
assert(not frame:IsShown() and opened.opts.draft.name == "Clockwork")
assert(#T.ListTeams(db) == 0)
print("import_dialog_test: ok")
