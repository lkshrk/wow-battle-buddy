local K = BBSim
local rows

local function N(v) return type(v) == "number" and string.format("%.1f", v) or "-" end
local function S(v) return (tostring(v or ""):gsub("[\t\r\n]", " ")) end

local function Rect(o)
    local l, b, w, h = o:GetRect()
    if not l then return end
    local s = o:GetEffectiveScale()
    return l * s, b * s, w * s, h * s
end

local function Add(...)
    local n, cells = select("#", ...), { ... }
    for i = 1, n do cells[i] = tostring(cells[i]) end
    rows[#rows + 1] = table.concat(cells, "\t")
end

local function Region(r, parent, clip, alpha)
    local l, b, w, h = Rect(r)
    if r:GetObjectType() == "FontString" then
        local text = r:GetText()
        if not text or text == "" then return end
        local _, size = r:GetFont()
        Add(0, parent, clip, "T", r:GetJustifyH(), N(l), N(b), N(w), N(h), N(r:GetAlpha() * alpha), S(text), N(r:GetStringWidth()),
            N(r:GetUnboundedStringWidth()), N(r:GetStringHeight()), N(size))
    elseif r:GetObjectType() == "Texture" then
        local _, _, _, a = r:GetVertexColor()
        Add(0, parent, clip, "X", r:GetDrawLayer(), N(l), N(b), N(w), N(h), N((a or 1) * r:GetAlpha() * alpha), S(r:GetAtlas() or r:GetTexture()))
    end
end

local id
local function Walk(f, parent, clip)
    if not f:IsVisible() then return end
    id = id + 1
    local me, l, b, w, h = id, Rect(f)
    if f:DoesClipChildren() or f:GetObjectType() == "ScrollFrame" then clip = me end
    Add(me, parent, clip, "F", f:GetObjectType(), N(l), N(b), N(w), N(h), N(f:GetEffectiveAlpha()), S(f:GetName()))
    for _, r in ipairs({ f:GetRegions() }) do
        if r:IsVisible() then Region(r, me, clip, f:GetEffectiveAlpha()) end
    end
    for _, child in ipairs({ f:GetChildren() }) do Walk(child, me, clip) end
end

--- Hands the layout of the given windows to scripts/ui-sim-lint.py.
local function Dump(windows)
    rows, id = {}, 0
    for _, window in ipairs(windows) do Walk(window, 0, 0) end
    local err = K.Errors()
    if err ~= "" then Add(0, 0, 0, "E", S(err)) end
    -- print never reaches the simulator's output; the dumped tree does.
    local out = CreateFrame("Frame", "BBOUT", UIParent)
    out:SetSize(1, 1)
    out:SetPoint("BOTTOMLEFT", -5000, -5000)
    for _, row in ipairs(rows) do out:CreateFontString(nil, "OVERLAY", "GameFontNormal"):SetText(row) end
end

-- Made-up teams, so the pictures show filled rows.
local function Sample()
    K.OpenJournal()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Iron Starlette")
    local group = BattleBuddyTeams.CreateGroup(BattleBuddyDB, { name = "Family battles", isExpanded = true })
    K.Team("Squirrel opener", { "Mechanical Squirrel", "Anubisath Idol", "Iron Starlette" },
        { groupID = group.groupID, script = "standby", winrecord = { wins = 8, losses = 1, draws = 0 } })
    K.Team("Dragon breaker", { "Sprite Darter Hatchling", "Xu-Fu, Cub of Xuen", "Clockwork Gnome" },
        { groupID = group.groupID, notes = "Swap on round three", winrecord = { wins = 2, losses = 3, draws = 0 } })
    K.Team("Leveling trio", { "Cat", "Bombay Cat", "Lil' Ragnaros" }, { favorite = true })
    K.TeamRow("Leveling trio", "Favorite Teams")
    K.TeamRow("Squirrel opener"):Click()
    K.Pump(1)
end

local function TextDialog()
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if child.accept and child.edit and child:IsShown() then return child end
    end
end

local function Menu(list, label, child)
    for _, entry in ipairs(list) do
        if entry.label == label then
            if child then return Menu(entry.children, child) end
            return entry.action()
        end
    end
    error("no menu entry " .. label)
end

local function Entries(name)
    for _, team in ipairs(BattleBuddyTeams.ListTeams(BattleBuddyDB)) do
        if team.name == name then return BattleBuddyTeamMenus.TeamEntries(BattleBuddyDB, team.teamID, {}) end
    end
end

-- Pictures of dialogs that need the sample teams behind them.
local Scenes = {
    ["team-export"] = function() Menu(Entries("Dragon breaker"), "Export") end,
    ["team-import"] = function()
        Menu(BattleBuddyTeamMenus.TeamsEntries(BattleBuddyDB, {}), "Import teams")
        TextDialog().load:Click()
    end,
    ["team-import-conflicts"] = function()
        Menu(BattleBuddyTeamMenus.TeamsEntries(BattleBuddyDB, {}), "Import teams")
        TextDialog().edit:SetText(BattleBuddyTeamStrings.ExportBackup(BattleBuddyDB))
        TextDialog().accept:Click()
    end,
}

local function Groups(count)
    for index = 1, count do
        BattleBuddyTeams.CreateGroup(BattleBuddyDB, { name = "Group " .. index, showTab = true, icon = 656555 + index,
            preferences = index == 1 and { minXP = 5 } or nil })
    end
    BattleBuddyTeamsPanel.Refresh()
end
Scenes["team-tabs"] = function() Groups(4) end
Scenes["team-tabs-full"] = function() Groups(16) end
local function EditTeam(name)
    for _, team in ipairs(BattleBuddyTeams.ListTeams(BattleBuddyDB)) do
        if team.name == name then BattleBuddySaveTeamDialog.Open("save", { store = BattleBuddyDB, teamID = team.teamID }) end
    end
    return BattleBuddySaveTeamDialog
end
Scenes["edit-team"] = function()
    local dialog = EditTeam("Dragon breaker")
    dialog.SetField("notes", "Open with Overtune, swap at half health")
    dialog.SetScript("change(#2) [self(#1).hpp<50]\nuse(Overtune) [round=1]\nstandby")
    dialog.SetMark(3, 0)
end
Scenes["edit-question"] = function()
    local dialog = EditTeam("Dragon breaker")
    for _, team in ipairs(BattleBuddyTeams.ListTeams(BattleBuddyDB)) do
        if team.name ~= "Dragon breaker" then dialog.SetField("name", team.name) break end
    end
    dialog.frame.save:Click()
end
Scenes["edit-alternatives"] = function() EditTeam("Dragon breaker").FindAlternatives(3) end
Scenes["team-herder"] = function() BattleBuddyTeamDialogs.Herder(BattleBuddyDB) end
Scenes["revive"] = function()
    C_Item.GetItemCount = function(item) return item == 86143 and 128 or 0 end
    C_Item.GetItemIconByID = function() return 133675 end
    C_Spell.GetSpellCooldown = function() return { startTime = GetTime() - 18, duration = 480 } end
    BattleBuddyTopStrip.Refresh()
end
Scenes["xp-buffs"] = function()
    K.FillSlots("Cat", "Iron Starlette", "Anubisath Idol")
    PlayerHasToy = function(toy) return toy == 92738 end
    C_Item.GetItemCount = function(item) return item == 98112 and 18 or item == 98114 and 3 or 0 end
    C_Item.GetItemNameByID = function() end
    C_Item.GetItemIconByID = function(item) return ({ [92738] = 774766, [98112] = 134009, [98114] = 134021 })[item] or 669449 end
    C_UnitAuras.GetPlayerAuraBySpellID = function(spell)
        return spell == 158486 and { expirationTime = 0 } or spell == 186406 and { name = "Sign of the Critter", expirationTime = 0 } or nil
    end
    BattleBuddyTopStrip.Refresh()
    BattleBuddyXPBuffs.Toggle()
end
Scenes["settings"] = function() BattleBuddySettingsWindow.Open() end
Scenes["import"] = function() BattleBuddyTeamMenus.Import(BattleBuddyDB, {}) end
Scenes["edit-target"] = function()
    local teams = BattleBuddyTeams.ListTeams(BattleBuddyDB)
    for index = 1, 2 do BattleBuddyTeams.AttachTarget(BattleBuddyDB, teams[index].teamID, { npcID = 11, name = "Aki the Chosen" }) end
    BattleBuddyTeams.EditTeam(BattleBuddyDB, teams[1].teamID, { preferences = { minXP = 5 } })
    BattleBuddyTeamsPanel.Refresh()
    BattleBuddyTeamDialogs.EditTarget(BattleBuddyDB, 11, "Aki the Chosen").rows[1]:Click()
end

-- A target with saved teams, a hurt, a dead and a leveling pet, and unsaved changes.
Scenes["stage-states"] = function()
    local stats, enemy = C_PetJournal.GetPetStats, C_PetJournal.GetPetInfoBySpeciesID
    local hurt = { [K.Pet("Anubisath Idol")] = 0.4, [K.Pet("Iron Starlette")] = 0 }
    K.Stub(C_PetJournal, "GetPetStats", function(petID)
        local health, maximum, power, speed, rarity = stats(petID)
        return math.floor(health * (hurt[petID] or 1)), maximum, power, speed, rarity
    end)
    K.Stub(C_PetJournal, "GetPetInfoBySpeciesID", function(speciesID)
        if speciesID >= 1400 and speciesID <= 1402 then return "Enemy " .. speciesID, 132599, speciesID - 1395 end
        return enemy(speciesID)
    end)
    for _, team in ipairs(BattleBuddyTeams.ListTeams(BattleBuddyDB)) do
        if team.name ~= "Squirrel opener" then
            BattleBuddyTeams.AttachTarget(BattleBuddyDB, team.teamID, { npcID = 79179, name = "Squirt" })
        else
            BattleBuddyTeams.EditTeam(BattleBuddyDB, team.teamID, { notes = "Open with Overtune, swap at half health" })
        end
    end
    K.FillSlots("Cat")
    BattleBuddyLoadout.SetMark(1, 0)
    BattleBuddyTopStrip.SetTarget({ name = "Squirt", npcID = 79179 })
    BattleBuddyLoadout.Refresh()
end

-- The open filters with a pet's card, as in the approved picture.
Scenes["pet-filters"] = function()
    BattleBuddyPetFilters.SetOpen(true)
    BattleBuddyPetList.SetFilter("level", "max")
    BattleBuddyPetList.SetFilter("strong", { [8] = true })
    K.FillSlots("Iron Starlette", "Anubisath Idol", "Cat")
    for _, row in ipairs(K.Rows(BattleBuddyPetList.frame.scrollBox)) do
        if row.pet.name == "Iron Starlette" then row:GetScript("OnEnter")(row) end
    end
    K.Pump(0.5)
end

Scenes["pet-chips"] = function()
    local filters = BattleBuddyPetFilters.frame
    filters.families[8]:Click()
    filters.families[10]:Click()
    BattleBuddyPetList.SetFilter("strong", { [5] = true })
    BattleBuddyPetList.SetFilter("owned", true)
    BattleBuddyPetList.SetFilter("level", "max")
end

Scenes["pet-card-shift"] = function()
    IsShiftKeyDown = function() return true end
    for _, row in ipairs(K.Rows(BattleBuddyPetList.frame.scrollBox)) do
        if row.pet.name == "Iron Starlette" then row:GetScript("OnEnter")(row) end
    end
    K.Pump(0.5)
end

Scenes["team-menu"] = function()
    for _, team in ipairs(BattleBuddyTeams.ListTeams(BattleBuddyDB)) do
        BattleBuddyTeams.AttachTarget(BattleBuddyDB, team.teamID, { npcID = 11, name = "Aki the Chosen" })
    end
    Groups(3)
    K.TeamRow("Dragon breaker"):Click("RightButton")
    K.Pump()
end

Scenes["queue-filled"] = function()
    BattleBuddyWindow.SelectView("queue")
    for _, name in ipairs({ "Cat", "Bombay Cat" }) do BattleBuddyQueuePanel.Add(K.Pet(name)) end
    K.FillSlots("Bombay Cat")
    BattleBuddyQueuePanel.Refresh()
end

Scenes["alternatives"] = function()
    for _, team in ipairs(BattleBuddyTeams.ListTeams(BattleBuddyDB)) do
        if team.name == "Dragon breaker" then BattleBuddyAlternativesView.Open(BattleBuddyDB, team.teamID, 3) end
    end
    local first = K.Rows(BattleBuddyAlternativesView.frame.scrollBox)[1]
    if first then first:Click() end
end

-- Scenes that need no sample teams behind them.
local function BreedBattle()
    local battle = K.Battle()
    local pet = battle.pets[2][1]
    pet.speciesID, pet.name, pet.level, pet.maximum, pet.health, pet.power, pet.speed = 68, "Snake", 25, 1288, 1288, 231, 260
    battle.Fire("PET_BATTLE_OPENING_START")
    battle.Fire("PET_BATTLE_OPENING_DONE")
    StartSplashTexture:Hide()
    return battle
end

local Bare = {
    ["repeat"] = function()
        K.OpenJournal()
        K.FillSlots("Anubisath Idol", "Iron Starlette", "Mechanical Squirrel")
        local team = K.Team("Squirt's team", { "Anubisath Idol", "Iron Starlette", "Mechanical Squirrel" },
            { targets = { { npcID = 79179, name = "Squirt" } } })
        BattleBuddyLoadout.RequestLoad(team.teamID)
        BattleBuddyRepeat.Start({ key = 79179, name = "Squirt" }, team.teamID)
    end,
    ["battle-breed"] = function()
        BreedBattle()
        local tip = PetBattlePrimaryUnitTooltip
        PetBattleUnitTooltip_Attach(tip, "TOPRIGHT", PetBattleFrame.ActiveEnemy, "BOTTOMRIGHT", 0, 0)
        PetBattleUnitTooltip_UpdateForUnit(tip, 2, 1)
        tip:Show()
    end,
    battle = function()
        local battle = K.Battle()
        battle.pets[1][1].health = 910
        battle.pets[2][1].abilities[3].cooldown = 2
        battle.Fire("PET_BATTLE_HEALTH_CHANGED", 1, 1, -490)
        battle.Fire("PET_BATTLE_PET_ROUND_PLAYBACK_COMPLETE", 2)
        StartSplashTexture:Hide()
    end,
}

local function Windows()
    local found = {}
    local function Take(frame)
        if frame and frame:IsShown() then found[#found + 1] = frame end
    end
    Take(CollectionsJournal)
    Take(BattleBuddySaveTeamDialog.frame)
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if child.TitleText and child.accept then Take(child) end
    end
    Take(BattleBuddyAutoLoad.frame)
    Take(BattleBuddyRepeat.frame)
    Take(BattleBuddySettingsWindow.frame)
    Take(BattleBuddyXPBuffs.list)
    Take(BattleBuddyBattlePanel.preview)
    Take(BattleBuddyBattleStats.preview)
    Take(BattleBuddyEnemyAbilities.preview)
    Take(PetBattleFrame)
    return found
end

local function Alone(windows)
    local keep = {}
    for _, window in ipairs(windows) do keep[window] = true end
    -- A hidden parent also hides a window whose own fade-in sets its alpha again.
    local hidden = CreateFrame("Frame")
    hidden:Hide()
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if not keep[child] then
            child:SetParent(hidden)
            child:Hide()
            child:SetAlpha(0)
        end
    end
end

function K.Shot(view)
    if Bare[view] then
        Bare[view]()
    elseif view == "journal" or Scenes[view] then
        K.BreedStats()
        Sample()
        if Scenes[view] then Scenes[view]() end
        K.Pump()
    else
        SlashCmdList.BATTLEBUDDY("dev on")
        local known = false
        for _, name in ipairs(BattleBuddyDev.Views()) do known = known or name == view end
        K.True(known, "no view named " .. view)
        SlashCmdList.BATTLEBUDDY("dev " .. view)
        K.Pump(1)
    end
    local windows = Windows()
    K.True(#windows > 0, view .. " showed no window")
    Alone(windows)
    K.Pump()
    -- BattleBuddy's window is larger than the journal holding it, so it is the bounds the lint checks.
    local window = BattleBuddyWindow.IsActive() and BattleBuddyWindow.frame
    if window then
        local dialogs = windows
        windows = { window }
        for _, dialog in ipairs(dialogs) do
            if dialog ~= CollectionsJournal then windows[#windows + 1] = dialog end
        end
    end
    Dump(windows)
end
