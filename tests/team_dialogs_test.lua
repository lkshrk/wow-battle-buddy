local root = (... or ".")
local Frames = dofile(root .. "/tests/support/frames.lua")
local create = Frames.Create
CreateFrame = function(...)
    local f = create(...)
    f.TitleText = create("FontString", nil, f)
    for _, method in ipairs({ "SetMultiLine", "SetFontObject", "SetScrollChild", "SetClampedToScreen", "SetMaxLetters", "ClearFocus",
        "SetNumeric", "SetMovable", "SetVerticalScroll", "GenerateMenu" }) do f[method] = function() end end
    function f:SetChecked(value) self.checked = value == true end
    function f:GetChecked() return self.checked end
    function f:SetEnabled(value) self.enabled = value == true end
    function f:SetupMenu(value) self.menu = value end
    function f:SetDefaultText(value) self.defaultText = value end
    local texture = f.CreateTexture
    function f:CreateTexture(...)
        local t = texture(self, ...)
        function t:SetDesaturated(value) self.desaturated = value end
        return t
    end
    return f
end
UIParent = create("Frame")
local combat = false
InCombatLockdown = function() return combat end
issecretvalue = function() return false end
canaccessvalue = function() return true end
for _, file in ipairs({ "Compatibility", "Store", "Teams", "TeamDialogs" }) do dofile(root .. "/BattleBuddy/" .. file .. ".lua") end
local T, D = BattleBuddyTeams, BattleBuddyTeamDialogs
local function Equal(a, b) assert(a == b, tostring(a) .. " ~= " .. tostring(b)) end
local function Click(button) Frames.Fire(button, "OnClick") end
local db = assert(T.Initialize())
local group = assert(T.CreateGroup(db, { name = "Group" }))
local ids = {}
for index, name in ipairs({ "Alpha", "Beta", "Gamma" }) do
    ids[index] = assert(T.CreateTeam(db, { name = name, groupID = index == 3 and group.groupID or nil,
        targets = index < 3 and { { npcID = 7, name = "Trainer" }, 8 } or nil })).teamID
end
local refreshes = 0
local function Refreshed() refreshes = refreshes + 1 end
local function Order(target)
    local names = {}
    for index, team in ipairs(T.ListByTarget(db, target)) do names[index] = team.name end
    return table.concat(names, ",")
end
local function Shown(frame)
    local names = {}
    for _, row in ipairs(frame.rows) do if row:IsShown() then names[#names + 1] = row.text end end
    return table.concat(names, ",")
end
local function Row(frame, text)
    for _, row in ipairs(frame.rows) do if row:IsShown() and row.text == text then return row end end
    error("no row " .. text)
end

local edit = D.EditTarget(db, 7, "Trainer", Refreshed)
assert(edit.message.text:find("Trainer", 1, true))
Equal(Shown(edit), "Alpha,Beta")
Click(Row(edit, "Beta")); Click(edit.up)
Equal(Shown(edit), "Beta,Alpha")
Equal(Order(7), "Alpha,Beta")
Click(edit.add)
Equal(Shown(edit), "Group,Gamma")
edit.search.text = "zzz"; Frames.Fire(edit.search, "OnTextChanged")
Equal(Shown(edit), "No other teams")
edit.search.text = "gam"; Frames.Fire(edit.search, "OnTextChanged")
Click(Row(edit, "Gamma"))
Equal(Shown(edit), "Beta,Alpha,Gamma")
Click(Row(edit, "Alpha")); Click(edit.delete)
combat = true; Click(edit.accept); Equal(Order(7), "Alpha,Beta"); combat = false
Click(edit.accept)
Equal(Order(7), "Beta,Gamma"); Equal(Order(8), "Alpha,Beta"); Equal(refreshes, 1)
Equal(T.GetTeam(db, ids[3]).targetNames[7], "Trainer")
assert(not edit:IsShown())
edit = D.EditTarget(db, 7, "Trainer", Refreshed)
Click(Row(edit, "Beta")); Click(edit.delete); Click(edit.cancel)
Equal(Order(7), "Beta,Gamma"); assert(not edit:IsShown())
T.DeleteTeam(db, ids[2], true)
edit = D.EditTarget(db, 7, "Trainer", Refreshed)
T.DeleteTeam(db, ids[3], true)
Click(edit.accept)
assert(edit:IsShown() and edit.message.text:find("changed", 1, true), "A team deleted meanwhile must not be written")
Click(edit.cancel)

local named = assert(T.CreateTeam(db, { name = "Named", targets = { { npcID = 9, name = "Aki" } } })).teamID
local nameless = assert(T.CreateTeam(db, { name = "Nameless", targets = { 9, 10 } })).teamID
edit = D.EditTarget(db, 9, "NPC 9", Refreshed)
Click(edit.accept)
Equal(T.GetTeam(db, named).targetNames[9], "Aki"); Equal(T.GetTeam(db, nameless).targetNames[9], "Aki")
edit = D.EditTarget(db, 10, "NPC 10", Refreshed)
Click(edit.accept)
Equal((T.GetTeam(db, nameless).targetNames or {})[10], nil)
edit = D.EditTarget(db, 9, "Aki", Refreshed)
local late = assert(T.CreateTeam(db, { name = "Late", targets = { { npcID = 9, name = "Aki" } } })).teamID
Click(edit.accept)
assert(edit:IsShown() and edit.message.text:find("changed", 1, true), "A team added meanwhile must keep its target")
Equal(T.GetTeam(db, late).targets[1], 9)
Click(edit.cancel)
for _, id in ipairs({ named, nameless, late }) do T.DeleteTeam(db, id, true) end

local prefs = D.Preferences(db, group.groupID, Refreshed)
prefs.values.minXP.text, prefs.values.maxXP.text = "20", "5"
Click(prefs.accept)
assert(prefs:IsShown() and prefs.message.text == "Minimum must not exceed maximum.")
prefs.values.maxXP.text = "26"; Click(prefs.accept); assert(prefs:IsShown())
prefs.values.maxXP.text = "x"; Click(prefs.accept); assert(prefs:IsShown())
Equal(T.GetGroup(db, group.groupID).preferences, nil)
prefs.values.maxXP.text, prefs.values.minHP.text = "24", "300"
prefs.allow:SetChecked(true); Click(prefs.types[3]); Click(prefs.types[4])
Click(prefs.accept)
local saved = T.GetGroup(db, group.groupID).preferences
Equal(saved.minXP, 20); Equal(saved.maxXP, 24); Equal(saved.minHP, 300); Equal(saved.maxHP, nil)
Equal(saved.allowMM, true); Equal(saved.expectedDD, 4); assert(not prefs:IsShown())
prefs = D.Preferences(db, group.groupID, Refreshed)
Equal(prefs.values.minXP.text, "20"); Equal(prefs.values.maxHP.text, "")
Click(prefs.clear); Click(prefs.accept)
Equal(T.GetGroup(db, group.groupID).preferences, nil)
Equal(D.Preferences(db, "group:none"), nil)

BattleBuddyTeamsPanel = { frame = create("Frame", nil, UIParent), Refresh = Refreshed }
local herder = D.Herder(db)
Equal(BattleBuddyTeamsPanel.herd, nil); Equal(BattleBuddyTeamsPanel.herding, true)
local radios = {}
herder.group.menu(nil, { CreateRadio = function(_, name, selected, choose) radios[name] = { selected = selected, choose = choose } end,
    SetScrollMode = function() end })
radios.Group.choose()
Equal(BattleBuddyTeamsPanel.herd, group.groupID); assert(radios.Group.selected() and not radios["Ungrouped Teams"].selected())
Click(herder.accept); Frames.Fire(herder, "OnHide")
Equal(BattleBuddyTeamsPanel.herd, nil); Equal(BattleBuddyTeamsPanel.herding, nil); assert(not herder:IsShown())
combat = true
Equal(D.Herder(db), nil); Equal(D.Preferences(db, group.groupID), nil); Equal(D.EditTarget(db, 7, "Trainer"), nil)
print("team_dialogs_test: ok")
