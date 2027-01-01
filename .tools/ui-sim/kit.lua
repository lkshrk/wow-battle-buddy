BBSim = {}
local K = BBSim
local errors = {}

A_Admin.SetManualClock(0)
seterrorhandler(function(err) errors[#errors + 1] = tostring(err) end)

local ran = {}
debug.sethook(function()
    local info = debug.getinfo(2, "S")
    local file = info.source:match("/BattleBuddy/(.+%.lua)$")
    if file then ran[file .. ":" .. info.linedefined] = true end
end, "c")

--- Writes every BattleBuddy function that ran to the log, for scripts/ui-sim-coverage.py.
function K.WriteCoverage()
    debug.sethook()
    for key in pairs(ran) do io.write("BBRAN ", key, "\n") end
    io.flush()
end

function K.Errors()
    local list = table.concat(errors, "\n")
    errors = {}
    return list
end

function K.Pump(seconds)
    for _ = 1, math.ceil((seconds or 0.2) / 0.05) do A_Admin.AdvanceTime(0.05) end
end

function K.True(value, what)
    if not value then error(what, 2) end
end

function K.Equal(expected, actual, what)
    if expected ~= actual then
        error(("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)), 2)
    end
end

local cleanups = {}

--- Runs fn when the test ends, also when it fails; the last one added runs first.
function K.Later(fn)
    cleanups[#cleanups + 1] = fn
end

--- Replaces owner[key] until the test ends.
function K.Stub(owner, key, value)
    local original = owner[key]
    K.Later(function() owner[key] = original end)
    owner[key] = value
end

--- A test that fails on any Lua error and cleans up even when it fails.
function K.Test(name, fn)
    test(name, function()
        K.Errors()
        local ok, err = pcall(fn)
        local undo = cleanups
        cleanups = {}
        for i = #undo, 1, -1 do
            local cleaned, problem = pcall(undo[i])
            if ok and not cleaned then ok, err = false, problem end
        end
        if not ok then error(err, 0) end
        local found = K.Errors()
        if found ~= "" then error(name .. ": " .. found, 0) end
    end)
end

function K.Walk(root, found)
    found = found or {}
    if root:IsShown() then
        found[#found + 1] = root
        for _, child in ipairs({ root:GetChildren() }) do K.Walk(child, found) end
    end
    return found
end

local function OwnTexts(frame)
    local out = {}
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "FontString" and region:IsShown() and (region:GetText() or "") ~= "" then
            out[#out + 1] = region:GetText()
        end
    end
    return out
end

function K.Texts(root)
    local out = {}
    for _, frame in ipairs(K.Walk(root)) do
        for _, text in ipairs(OwnTexts(frame)) do out[#out + 1] = text end
    end
    return table.concat(out, "\n")
end

function K.Sees(root, text, what)
    if not K.Texts(root):find(text, 1, true) then
        error((what or "the frame") .. " does not show " .. text .. ", only: " .. K.Texts(root), 2)
    end
end

function K.Button(root, text)
    for _, frame in ipairs(K.Walk(root)) do
        if frame:IsObjectType("Button") then
            for _, own in ipairs(OwnTexts(frame)) do
                if own == text then return frame end
            end
        end
    end
    error("no button reads " .. text, 2)
end

function K.Choose(text)
    local menu = Menu.GetManager():GetOpenMenu()
    K.True(menu and menu:IsShown(), "no menu is open for " .. text)
    K.Button(menu, text):Click()
    K.Pump()
end

function K.Rows(scrollBox)
    local rows = {}
    scrollBox:ForEachFrame(function(row) if row:IsShown() then rows[#rows + 1] = row end end)
    table.sort(rows, function(a, b) return a:GetTop() > b:GetTop() end)
    return rows
end

--- Types into an edit box the way a player's keys would.
function K.Type(edit, text)
    edit:SetText(text)
    local handler = edit:GetScript("OnTextChanged")
    handler(edit, true)
    K.Pump()
end

function K.OpenJournal()
    C_AddOns.LoadAddOn("Blizzard_Collections")
    SetCollectionsJournalShown(true, COLLECTIONS_JOURNAL_TAB_INDEX_PETS)
    K.Pump(1)
end

function K.CloseJournal()
    if CollectionsJournal and CollectionsJournal:IsShown() then HideUIPanel(CollectionsJournal) end
    K.Pump()
end

--- Opens BattleBuddy's journal window and closes the journal when the test ends.
function K.Open(view)
    K.OpenJournal()
    K.Later(K.CloseJournal)
    K.True(BattleBuddyWindow.IsActive(), "BattleBuddy's window is not over the Pet Journal")
    BattleBuddyWindow.SelectView(view or "teams")
    K.Pump()
    return BattleBuddyWindow.frame
end

function K.Pet(name)
    for index = 1, (C_PetJournal.GetNumPets()) do
        local id, _, owned, custom, _, _, _, species = C_PetJournal.GetPetInfoByIndex(index)
        if owned and (custom or species) == name then return id end
    end
    error("the journal has no pet named " .. name, 2)
end

function K.Slot(slot)
    return (C_PetJournal.GetPetLoadOutInfo(slot))
end

function K.FillSlots(...)
    for slot = 1, select("#", ...) do C_PetJournal.SetPetLoadOutInfo(slot, K.Pet((select(slot, ...)))) end
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
end

--- A saved team of these pets, deleted when the test ends.
function K.Team(name, pets, extra)
    local value = { name = name, groupID = "group:none", pets = {}, tags = {} }
    for i, pet in ipairs(pets) do
        value.pets[i] = K.Pet(pet)
        value.tags[i] = { speciesID = (C_PetJournal.GetPetInfoByPetID(value.pets[i])), abilities = { 1, 0, 0 } }
    end
    for key, field in pairs(extra or {}) do value[key] = field end
    local team, reason = BattleBuddyTeams.CreateTeam(BattleBuddyDB, value)
    K.True(team, "the team was not created: " .. tostring(reason))
    K.Later(K.ForgetTeams)
    BattleBuddyTeamsPanel.Refresh()
    return team
end

function K.ForgetTeams()
    BattleBuddyScript.SetLoadedTeam(nil, nil)
    for _, team in ipairs(BattleBuddyTeams.ListTeams(BattleBuddyDB)) do
        BattleBuddyTeams.DeleteTeam(BattleBuddyDB, team.teamID, true)
    end
    for _, group in ipairs(BattleBuddyTeams.ListGroups(BattleBuddyDB)) do
        BattleBuddyTeams.SetGroupExpanded(BattleBuddyDB, group.groupID, false)
    end
    BattleBuddyTeamsPanel.Refresh()
end

--- The teams panel's row for a team or group of this name, opening its group first.
function K.TeamRow(name, group)
    local box = BattleBuddyTeamsPanel.frame.scrollBox
    local function Find()
        for _, row in ipairs(K.Rows(box)) do
            if row.name:GetText() == name then return row end
        end
    end
    if not Find() and group ~= false then
        for _, row in ipairs(K.Rows(box)) do
            if row.data.kind == "group" and row.name:GetText() == (group or "Ungrouped Teams") then row:Click() end
        end
        K.Pump()
    end
    return Find()
end
