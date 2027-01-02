BattleBuddyTeamsPanel = {}

local P, T, C, Theme = BattleBuddyTeamsPanel, BattleBuddyTeams, BattleBuddyCompatibility, BattleBuddyTheme
local TEAM_HEIGHT, GROUP_HEIGHT = 40, 22
local BANDAGE, TARGET, SCRIPT = "Interface\\Icons\\INV_Misc_Bandage_15", "Interface\\MINIMAP\\TRACKING\\Target", "Interface\\Icons\\INV_Scroll_03"
local EMPTY = { ["group:favorites"] = "No favorite teams", ["group:none"] = "No ungrouped teams" }
local query, loadedID, loadedStore = "", nil, nil
local drag, previewStore

local refreshing = false

local function Read(callback, ...)
    if type(callback) ~= "function" then return end
    local function Results(ok, ...)
        if not ok then return end
        local values = {}
        for i = 1, select("#", ...) do values[i] = C.PublicValue((select(i, ...))) end
        return unpack(values, 1, select("#", ...))
    end
    return Results(pcall(callback, ...))
end

local function Combat() return Read(InCombatLockdown) ~= false end
local function Store() return P.preview and previewStore or BattleBuddyDB end

local function Report(message)
    P.message = message or ""
    if P.frame then
        P.frame.message:SetText(P.message)
        P.frame.scrollBox:SetPoint("BOTTOMRIGHT", -7, P.message ~= "" and 32 or 3)
    end
    if message and UIErrorsFrame then UIErrorsFrame:AddMessage(message, 1, 0.7, 0.2) end
    return false, message
end

local function Pet(team, index)
    local id, tag = team.pets[index], team.tags[index] or {}
    local species, custom, name, icon
    if type(id) == "string" and id:match("^BattlePet%-.+") then
        local _
        species, custom, _, _, _, _, _, name, icon = Read(C_PetJournal.GetPetInfoByPetID, id)
    end
    species = C.PublicValueOfType(species, "number")
    local owned = species ~= nil
    if not species then species = tag.speciesID or (type(id) == "number" and id > 0 and id) end
    if species and not owned then name, icon = Read(C_PetJournal.GetPetInfoBySpeciesID, species) end
    return { id = owned and id or nil, species = species, name = C.PublicValueOfType(custom, "string")
        or C.PublicValueOfType(name, "string"), speciesName = C.PublicValueOfType(name, "string"),
        icon = C.PublicValueOfType(icon, "number") or C.PublicValueOfType(icon, "string") }
end

local function Matches(team, search)
    if search:match("^battlepet%-.+") then
        for _, id in ipairs(team.pets) do if type(id) == "string" and id:lower() == search then return true end end
        return false
    end
    local function Has(text) return text and text:lower():find(search, 1, true) ~= nil end
    if Has(team.name) then return true end
    for _, id in ipairs(team.targets or {}) do if Has(T.TargetName(team, id)) then return true end end
    for index = 1, 3 do
        local pet = Pet(team, index)
        if Has(pet.name) or Has(pet.speciesName) then return true end
    end
    return false
end

function P.Rows(store, search)
    if not store or not store.groupsByID then return {} end
    local rows = {}
    search = (search or ""):lower()
    for _, group in ipairs(T.ListGroups(store)) do
        local members, matching = T.ListTeams(store, group.groupID), {}
        local groupMatch = not search:match("^battlepet%-.+") and group.name:lower():find(search, 1, true)
        for _, team in ipairs(members) do
            if search == "" or groupMatch or Matches(team, search) then matching[#matching + 1] = team end
        end
        if search == "" or groupMatch or #matching > 0 then
            local expanded = search ~= "" or group.isExpanded == true
            if drag and drag.groupID ~= group.groupID then expanded = false end
            rows[#rows + 1] = { kind = "group", groupID = group.groupID, group = group, expanded = expanded }
            if expanded then
                for _, team in ipairs(matching) do
                    rows[#rows + 1] = { kind = "team", teamID = team.teamID, groupID = group.groupID, team = team }
                end
                if #matching == 0 then rows[#rows + 1] = { kind = "empty", groupID = group.groupID } end
            end
        end
    end
    return rows
end

local function RandomFamily(id)
    return type(id) == "string" and tonumber(id:match("^random:(%d+)$")) or nil
end

local function RandomLabel(family, index)
    local name = family > 0 and _G["BATTLE_PET_NAME_" .. family]
    return (name and ("random " .. name .. " pet") or "random pet") .. " (slot " .. index .. ")"
end

local function SlottedPet(index)
    return Read(C_PetJournal and C_PetJournal.GetPetLoadOutInfo, index)
end

-- A team of random slots only may use up the pets of other teams.
local function DrawPet(family, team, pets)
    local excluded, teamed = {}, {}
    for index = 1, 3 do
        if team.pets[index] then excluded[team.pets[index]] = true end
        local id = SlottedPet(index)
        if id then excluded[id] = true end
    end
    local store = Store()
    if store and not (RandomFamily(team.pets[1]) and RandomFamily(team.pets[2]) and RandomFamily(team.pets[3])) then
        for _, other in ipairs(T.ListTeams(store)) do
            for _, id in ipairs(other.pets) do teamed[id] = true end
        end
    end
    return BattleBuddyRandomPet.Pick(family, excluded, teamed, pets)
end

-- A slot this load will not fill keeps its pet, so no stand-in may come from it.
local function StandIns(team, pets, wanted, refilled, collect)
    local find, kept = BattleBuddyAlternatives.Resolver(collect), {}
    local function Keep(index)
        local id = SlottedPet(index)
        if id then kept[id] = true end
    end
    for index = 1, 3 do
        if not wanted[index] and not refilled[index] and not (pets[index] and pets[index].id) then Keep(index) end
    end
    local picks, unfilled
    repeat
        local used = {}
        for _, id in ipairs(team.pets) do used[id] = true end
        for id in pairs(kept) do used[id] = true end
        picks, unfilled = {}, nil
        for index = 1, 3 do
            if not unfilled and wanted[index] then
                local id = find(wanted[index], used)
                if id then picks[index], used[id] = id, true else unfilled = index end
            end
        end
        if unfilled then
            wanted[unfilled] = nil
            Keep(unfilled)
        end
    until not unfilled
    return picks
end

local function LockReason()
    if Combat() then return "Teams cannot be loaded in combat." end
    if Read(C_PetBattles and C_PetBattles.IsInBattle) ~= false then return "Teams cannot be loaded during a pet battle." end
end

local function Apply(team, store, teamID, keepDrawn)
    local collection
    local function Collect()
        collection = collection or BattleBuddyAlternatives.Collect()
        return collection
    end
    local before = { SlottedPet(1) or false, SlottedPet(2) or false, SlottedPet(3) or false }
    local missing, lacking, failures, changedSlots = {}, {}, {}, 0
    local pets, wanted, random, leveling, locks = {}, {}, {}, {}, {}
    for index = 1, 3 do
        local id = team.pets[index]
        local _, _, _, _, locked = Read(C_PetJournal.GetPetLoadOutInfo, index)
        if locked == true and id and id ~= "empty" and id ~= "ignored" then
            locks[#locks + 1] = "slot " .. index
        elseif id == 0 then
            leveling[#leveling + 1] = index
        elseif RandomFamily(id) then
            random[index] = RandomFamily(id)
        elseif id and id ~= "empty" and id ~= "ignored" then
            local pet = Pet(team, index)
            pet.label = (pet.name or tostring(id)) .. " (slot " .. index .. ")"
            local specific = type(id) == "number" and id > 0 or type(id) == "string" and id:match("^BattlePet%-.+")
            if not pet.id and specific then wanted[index] = pet.species end
            pets[index] = pet
        end
    end
    local lockNote = "Not unlocked yet: " .. table.concat(locks, ", ")
    if #locks > 0 and #leveling == 0 and not next(pets) and not next(random) then return Report(lockNote) end

    local function Fill(index, petID, substituted)
        local pet, tag = pets[index], team.tags[index] or {}
        local ok, reason = BattleBuddyLoadout.DropPet(index, petID)
        if not ok then
            if substituted then missing[index] = pet.label
            else failures[#failures + 1] = reason or ("Unable to load slot " .. index) end
            return
        end
        changedSlots = changedSlots + 1
        local list = pet.species and Read(C_PetJournal.GetPetAbilityList, pet.species)
        local short
        for tier, choice in ipairs(tag.abilities or {}) do
            if choice > 0 then
                local ability = C.PublicValueOfType(C.ReadField(list, tier + (choice - 1) * 3), "number")
                local changed, why
                if ability then changed, why = BattleBuddyLoadout.ChooseAbility(index, tier, ability) end
                if not changed then
                    if substituted then short = true
                    else failures[#failures + 1] = why or ("Ability unavailable in slot " .. index) end
                end
            end
        end
        if short then lacking[#lacking + 1] = pet.label end
    end

    for index = 1, 3 do
        if pets[index] and pets[index].id then Fill(index, pets[index].id) end
    end
    local function Reserved()
        local reserved = {}
        for index = 1, 3 do
            local id, slotted = team.pets[index], SlottedPet(index)
            if type(id) == "string" then reserved[#reserved + 1] = id end
            local redrawn = random[index] and not (keepDrawn and before[index] == slotted)
            if id ~= 0 and not redrawn then reserved[#reserved + 1] = slotted end
        end
        return reserved
    end
    local refilled = {}
    for index in pairs(random) do refilled[index] = true end
    if #leveling > 0 and next(wanted) and #failures == 0
        and BattleBuddySpecialSlots.CanFill(#leveling, teamID or team, Reserved()) then
        for _, index in ipairs(leveling) do refilled[index] = true end
    end
    -- Stand-ins follow the saved pets and can move pets, so a failing load takes none.
    local picks = #failures == 0 and StandIns(team, pets, wanted, refilled, Collect) or {}
    for index = 1, 3 do
        if pets[index] and not pets[index].id then
            if picks[index] then Fill(index, picks[index], true) else missing[index] = pets[index].label end
        end
    end
    local notes, undrawn = {}, {}
    if #leveling > 0 and #failures == 0 then
        local ok, result = BattleBuddySpecialSlots.Fill(leveling, teamID or team, Reserved())
        if ok then notes, changedSlots = result, changedSlots + 1
        else failures[#failures + 1], changedSlots = result, changedSlots + 1 end
    end
    for index = 1, 3 do
        local kept = keepDrawn and before[index] and before[index] == SlottedPet(index)
        if random[index] and #failures == 0 and not kept then
            local petID = DrawPet(random[index], team, Collect())
            local ok, reason
            if petID then ok, reason = BattleBuddyLoadout.DropPet(index, petID) end
            if ok then changedSlots = changedSlots + 1
            elseif petID then failures[#failures + 1] = reason or ("Unable to load slot " .. index)
            else undrawn[#undrawn + 1] = RandomLabel(random[index], index) end
        end
    end
    local absent = {}
    for index = 1, 3 do absent[#absent + 1] = missing[index] end
    if #absent > 0 then table.insert(notes, 1, "Missing pets: " .. table.concat(absent, ", ")) end
    if #lacking > 0 then notes[#notes + 1] = "Missing abilities: " .. table.concat(lacking, ", ") end
    if #locks > 0 then notes[#notes + 1] = lockNote end
    if #undrawn > 0 then notes[#notes + 1] = "No pet available: " .. table.concat(undrawn, ", ") end
    if not teamID and team.script then notes[#notes + 1] = "Paste it again and press Continue to save its script" end
    if #failures > 0 then
        for _, note in ipairs(notes) do failures[#failures + 1] = note end
        if changedSlots > 0 then
            BattleBuddyScript.SetLoadedTeam(nil, nil)
            loadedStore, loadedID = nil, nil
            P.Refresh()
        end
        return Report(table.concat(failures, "; "))
    end
    BattleBuddyScript.SetLoadedTeam(store, teamID)
    loadedStore, loadedID = store, teamID
    for index = 1, 3 do
        local id = team.pets[index]
        if not teamID and (id == 0 or id == "ignored" or random[index]) then BattleBuddyLoadout.SetMark(index, id) end
    end
    if type(P.afterLoad) == "function" then
        local ok, reason = P.afterLoad()
        if not ok then
            BattleBuddyScript.SetLoadedTeam(nil, nil)
            loadedStore, loadedID = nil, nil
            P.Refresh()
            return Report(reason)
        end
    end
    if BattleBuddyStage then BattleBuddyStage.Flash() end
    P.Refresh()
    Report(#notes > 0 and table.concat(notes, "; ") or nil)
    return true
end

function P.Load(teamID, keepDrawn)
    local reason = LockReason() or P.preview and "Preview teams cannot be loaded."
    if reason then return Report(reason) end
    local store = Store()
    local team = store and T.GetTeam(store, teamID)
    if not team then return Report("This team no longer exists.") end
    return BattleBuddyLoadout.Once(Apply, team, store, teamID, keepDrawn)
end

function P.LoadUnsaved(team)
    local reason = LockReason()
    if reason then return Report(reason) end
    return BattleBuddyLoadout.Once(Apply, team)
end

function P.UnloadReplaced(store, teams)
    for _, team in ipairs(teams) do
        if loadedStore == store and loadedID == team.teamID then
            BattleBuddyScript.SetLoadedTeam(nil, nil)
            loadedStore, loadedID = nil, nil
            return
        end
    end
end

local waiting

local function Blocked()
    return LockReason() or BattleBuddyLoadout and BattleBuddyLoadout.Blocked and BattleBuddyLoadout.Blocked()
end

--- Puts a changed team into the slots, after the fight if there is one.
function P.ReloadIfLoaded(store, teamID)
    if loadedStore ~= store or loadedID ~= teamID then return end
    if Blocked() then
        waiting = { store = store, teamID = teamID }
        local battle = Read(C_PetBattles and C_PetBattles.IsInBattle) ~= false
        return Report("The changed team goes into the slots " .. (Combat() and "after combat." or battle and "after the pet battle."
            or "as soon as they can change again."))
    end
    waiting = nil
    local ok, reason = P.Load(teamID, true)
    if not ok then P.UnloadReplaced(store, { { teamID = teamID } }) end
    return ok, reason
end

--- Unloads a team that no longer matches the player's own changes in the slots, but keeps its script for a running fight.
function P.LetGo(store, teamID)
    if Blocked() then waiting = { store = store, teamID = teamID, unload = true }
    else P.UnloadReplaced(store, { { teamID = teamID } }) end
end

local function Follow()
    if not waiting or Blocked() then return end
    local job = waiting
    waiting = nil
    if not job.unload then P.ReloadIfLoaded(job.store, job.teamID)
    elseif BattleBuddyLoadout.HasChanges() then P.LetGo(job.store, job.teamID) end
end

function P.Toggle(groupID)
    if Combat() or query ~= "" or drag then return end
    local store = Store()
    local group = store and T.GetGroup(store, groupID)
    if group then T.SetGroupExpanded(store, groupID, not group.isExpanded); P.Refresh() end
end

function P.ToggleAll()
    if Combat() or query ~= "" or drag then return end
    local store, any = Store(), false
    if not store then return end
    for _, group in ipairs(T.ListGroups(store)) do if group.isExpanded then any = true end end
    for _, group in ipairs(T.ListGroups(store)) do T.SetGroupExpanded(store, group.groupID, not any) end
    P.Refresh()
end

function P.Move(teamID, groupID, targetID, after)
    if Combat() then return Report("Teams cannot be moved in combat.") end
    if teamID == targetID then return false end
    local store, position = Store(), nil
    if targetID then
        position = 1
        local found = false
        for _, team in ipairs(T.ListTeams(store, groupID)) do
            if team.teamID == targetID then found = true; break end
            if team.teamID ~= teamID then position = position + 1 end
        end
        if not found then return false end
        if after then position = position + 1 end
    end
    local result, reason = T.MoveTeam(store, teamID, groupID, position)
    drag = nil
    P.Refresh()
    if not result then return Report(T.Explain(reason)) end
    return true
end

local function Callbacks()
    return { refresh = P.Refresh, toggleAll = P.ToggleAll, searching = query ~= "", loadedTeamID = loadedStore == Store() and loadedID or nil,
        unload = function()
            if Combat() then return Report("Teams cannot be unloaded in combat.") end
            BattleBuddyScript.SetLoadedTeam(nil, nil)
            loadedID, loadedStore = nil, nil
            P.Refresh()
            return true
        end }
end

local function CloseMenus()
    if refreshing then return end
    if Menu and Menu.GetManager then Menu.GetManager():CloseMenus() end
end

local function Drop(row)
    if not drag or Combat() then return end
    local data, after = row.data, false
    if data.kind == "team" or data.kind == "group" then
        local _, y = Read(GetCursorPosition)
        local top, scale = Read(row.GetTop, row), Read(row.GetEffectiveScale, row)
        if type(y) == "number" and type(top) == "number" and type(scale) == "number" and scale > 0 then
            after = y / scale < top - row:GetHeight() / 2
        end
    end
    if drag.teamID then P.Move(drag.teamID, data.groupID, data.teamID, after)
    elseif drag.groupID ~= data.groupID then
        local position = 1
        for _, group in ipairs(T.ListGroups(Store())) do
            if group.groupID == data.groupID then break end
            if group.groupID ~= drag.groupID then position = position + 1 end
        end
        if after then position = position + 1 end
        local result, reason = T.MoveGroup(Store(), drag.groupID, position)
        drag = nil
        P.Refresh()
        if not result then Report(T.Explain(reason)) end
    else drag = nil; P.Refresh() end
end

P.Drop = Drop

function P.DraggedTeam() return drag ~= nil and drag.teamID ~= nil end
function P.DragOver(frame) if drag then drag.over = frame end end
function P.DropTarget() return drag and drag.over end
function P.DragOut(frame) if drag and drag.over == frame then drag.over = nil end end

function P.GroupMenu(owner, groupID)
    BattleBuddyTeamMenus.Group(owner, Store(), groupID, Callbacks())
end

function P.Search(text)
    if not P.frame or Combat() then return end
    query = text
    P.frame.search:SetText(text)
    P.Refresh()
end

function P.ShowGroup(groupID)
    local store = Store()
    local group = store and T.GetGroup(store, groupID)
    if not group or Combat() then return end
    local searching = query ~= ""
    P.frame.search:SetText("")
    query = ""
    T.SetGroupExpanded(store, groupID, searching or not group.isExpanded)
    P.Refresh()
    P.frame.scrollBox:ScrollToElementDataByPredicate(function(data)
        return data.kind == "group" and data.groupID == groupID
    end)
end

function P.Injuries(team)
    local hurt, dead = {}, {}
    for index = 1, 3 do
        local pet = Pet(team, index)
        local health, maximum
        if pet.id then health, maximum = Read(C_PetJournal.GetPetStats, pet.id) end
        health, maximum = C.PublicValueOfType(health, "number"), C.PublicValueOfType(maximum, "number")
        if health and maximum and health < maximum then
            local list = health <= 0 and dead or hurt
            list[#list + 1] = pet.name or "Unknown pet"
        end
    end
    local lines = {}
    if #hurt > 0 then lines[1] = "Injured: " .. table.concat(hurt, ", ") end
    if #dead > 0 then lines[#lines + 1] = "Dead: " .. table.concat(dead, ", ") end
    return #lines > 0 and table.concat(lines, "\n") or nil
end

local function HasScript(team)
    return ((team.script or "") .. (team.scriptDraft or "")):match("%S") ~= nil
end

local function Note(team) return (team.notes or ""):gsub("%s+", " "):match("^ ?(.-) ?$") end

local function PetNames(team)
    local names = {}
    for index = 1, 3 do
        local id = team.pets[index]
        if id == 0 then names[#names + 1] = "Leveling pet"
        elseif RandomFamily(id) then names[#names + 1] = "Random pet"
        elseif id and id ~= "empty" and id ~= "ignored" then names[#names + 1] = Pet(team, index).name or "Unknown pet" end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

local function Describe(data)
    if data.kind ~= "team" then return end
    local team, lines = data.team, {}
    if Note(team) ~= "" then lines[1] = team.notes end
    lines[#lines + 1] = PetNames(team)
    local targets = {}
    for _, id in ipairs(team.targets or {}) do targets[#targets + 1] = BattleBuddyTeamMenus.TargetName(team, id) end
    if #targets > 0 then lines[#lines + 1] = "Target: " .. table.concat(targets, ", ") end
    if HasScript(team) then lines[#lines + 1] = team.scriptDraft and "Has a script with errors" or "Has a script" end
    lines[#lines + 1] = P.Injuries(team)
    return team.name, #lines > 0 and table.concat(lines, "\n") or nil
end

local function OpenMenu(row)
    local data = row.data
    if data.kind == "group" then BattleBuddyTeamMenus.Group(row, Store(), data.groupID, Callbacks())
    elseif data.kind == "team" then BattleBuddyTeamMenus.Team(row, Store(), data.teamID, Callbacks()) end
end

local function PaintRow(row)
    local data = row.data
    local loaded = data.kind == "team" and loadedStore == Store() and loadedID == data.teamID
    row.bar:SetShown(loaded)
    Theme.Paint(row.fill, loaded and "picked" or row.hovered and "hover" or data.kind == "group" and "group" or "row")
    if data.kind == "team" then Theme.Paint(row.name, loaded and "accent" or "text") end
end

local function Mark(row, x, texture)
    local mark = row.marks:CreateTexture(nil, "ARTWORK")
    mark:SetSize(16, 16)
    mark:SetPoint("TOPLEFT", x, -12)
    mark:SetTexture(texture)
    return mark
end

local function CreateRow(row)
    row.fill = Theme.Fill(row, "row")
    row.bar = row:CreateTexture(nil, "BORDER")
    row.bar:SetWidth(3)
    row.bar:SetPoint("TOPLEFT")
    row.bar:SetPoint("BOTTOMLEFT")
    Theme.Paint(row.bar, "accent")
    row.pets = {}
    for index = 1, 3 do
        row.pets[index] = Theme.Icon(row, 30, 1)
        row.pets[index]:SetPoint("TOPLEFT", 8 + (index - 1) * 31, -5)
    end
    row.marks = CreateFrame("Frame", nil, row)
    row.marks:SetAllPoints()
    row.sign = row.marks:CreateTexture(nil, "ARTWORK")
    row.sign:SetSize(12, 12)
    row.sign:SetPoint("LEFT", 6, 0)
    row.sign:SetAtlas("common-dropdown-icon-next")
    row.icon = Theme.Icon(row, 16, 1)
    row.icon:SetPoint("LEFT", 24, 0)
    row.name = Theme.Text(row, "GameFontNormal")
    row.subtitle = Theme.Text(row, "GameFontHighlightSmall", "muted", 208)
    row.subtitle:SetPoint("TOPLEFT", 108, -23)
    row.injured, row.target, row.script = Mark(row, 322, BANDAGE), Mark(row, 344, TARGET), Mark(row, 366, SCRIPT)
    row.pve = Theme.Text(row, "GameFontHighlightSmall", "text", 72, "RIGHT")
    row.pve:SetPoint("TOPRIGHT", -8, -7)
    row.pvp = Theme.Text(row, "GameFontHighlightSmall", "muted", 72, "RIGHT")
    row.pvp:SetPoint("TOPRIGHT", -8, -23)
    row.count = Theme.Text(row, "GameFontHighlightSmall", "muted", 72, "RIGHT")
    row.count:SetPoint("RIGHT", -8, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnClick", function(self, button)
        if self.dropClick then self.dropClick = nil; return end
        local data = self.data
        if drag and not Combat() then
            if button == "RightButton" then drag = nil; P.Refresh() else Drop(self) end
        elseif button == "RightButton" then
            if not Combat() then OpenMenu(self) end
        elseif data.kind == "group" then P.Toggle(data.groupID)
        elseif data.kind == "team" and P.herding and not Combat() then
            if not P.herd then Report("Choose a group first.")
            elseif data.groupID ~= P.herd then P.Move(data.teamID, P.herd) end
        elseif data.kind == "team" then BattleBuddyLoadout.RequestLoad(data.teamID) end
    end)
    row:SetScript("OnDragStart", function(self)
        if Combat() or self.noPickup or self.data.kind == "empty"
            or (self.data.kind == "group" and self.data.group.meta) then return end
        drag = { teamID = self.data.teamID, groupID = self.data.groupID }
        query = ""
        if P.frame then P.frame.search:SetText("") end
        CloseMenus()
        P.Refresh()
    end)
    row:SetScript("OnDragStop", function()
        if not drag then return end
        local destination = drag.over
        if destination then Drop(destination) else drag = nil; P.Refresh() end
    end)
    row:SetScript("OnMouseUp", function(self, button)
        if drag and button == "LeftButton" then
            self.dropClick = true
            Drop(self)
        end
    end)
    row:SetScript("OnReceiveDrag", Drop)
    row:SetScript("OnEnter", function(self)
        P.DragOver(self)
        self.hovered = true
        PaintRow(self)
    end)
    row:SetScript("OnLeave", function(self)
        P.DragOut(self)
        self.dropClick, self.hovered = nil, false
        PaintRow(self)
    end)
    Theme.Tooltip(row, function() return Describe(row.data) end)
end

function P.Score(label, record)
    if record.wins + record.losses + record.draws == 0 then return "" end
    return label .. " " .. record.wins .. "-" .. record.losses .. (record.draws > 0 and "-" .. record.draws or "")
end

local function BindTeam(row, team)
    row.name:SetPoint("TOPLEFT", 108, Note(team) ~= "" and -6 or -14)
    row.name:SetWidth(208)
    row.name:SetText(team.name)
    row.subtitle:SetText(Note(team))
    for index, face in ipairs(row.pets) do
        local pet, id = Pet(team, index), team.pets[index]
        local special = id == 0 and "Interface\\Icons\\INV_Pet_BattlePetTraining"
            or RandomFamily(id) and "Interface\\Icons\\INV_Misc_Dice_01"
        face:SetShown(id ~= nil and id ~= "empty" and id ~= "ignored")
        face.texture:SetTexture(special or pet.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        face.texture:SetDesaturated(not special and pet.id == nil)
    end
    local pve, pvp = T.SplitRecord(team)
    row.pve:SetText(P.Score("PvE", pve))
    row.pvp:SetText(P.Score("PvP", pvp))
    local both = P.Score("PvE", pve) ~= "" and P.Score("PvP", pvp) ~= ""
    row.pve:SetPoint("TOPRIGHT", -8, both and -7 or -15)
    row.pvp:SetPoint("TOPRIGHT", -8, both and -23 or -15)
end

local function BindGroup(row, group, expanded)
    row.name:SetPoint("TOPLEFT", 46, -5)
    row.name:SetWidth(300)
    row.name:SetText(group.name)
    local color = group.color
    Theme.Paint(row.name, color and { tonumber(color:sub(1, 2), 16) / 255, tonumber(color:sub(3, 4), 16) / 255,
        tonumber(color:sub(5, 6), 16) / 255 } or "accent")
    row.sign:SetRotation(expanded and -math.pi / 2 or 0)
    row.sign:SetDesaturated(query ~= "" or drag ~= nil)
    row.icon.texture:SetTexture(group.icon or "Interface\\Icons\\INV_Pet_BattlePetTraining")
    row.count:SetText(#group.teams == 1 and "1 team" or #group.teams .. " teams")
end

function P.BindRow(row, data)
    if Combat() then return end
    if not row.pets then CreateRow(row) end
    row.data = data
    local team, group = data.kind == "team" and data.team or nil, data.kind == "group" and data.group or nil
    row:SetHeight(team and TEAM_HEIGHT or GROUP_HEIGHT)
    for _, face in ipairs(row.pets) do face:SetShown(team ~= nil) end
    for _, part in ipairs({ row.sign, row.icon, row.count }) do part:SetShown(group ~= nil) end
    row.subtitle:SetShown(team ~= nil and Note(team) ~= "")
    row.pve:SetShown(team ~= nil)
    row.pvp:SetShown(team ~= nil)
    row.injured:SetShown(team ~= nil and P.Injuries(team) ~= nil)
    row.target:SetShown(team ~= nil and #(team.targets or {}) > 0)
    row.script:SetShown(team ~= nil and HasScript(team))
    if team then BindTeam(row, team)
    elseif group then BindGroup(row, group, data.expanded)
    else
        row.name:SetPoint("TOPLEFT", 46, -5)
        row.name:SetWidth(300)
        row.name:SetText(EMPTY[data.groupID] or "No teams in this group")
        Theme.Paint(row.name, "dim")
    end
    PaintRow(row)
end

function P.Refresh()
    local frame, store = P.frame, Store()
    if not frame or Combat() then return end
    if loadedStore and loadedID and not T.GetTeam(loadedStore, loadedID) then
        loadedStore, loadedID = nil, nil
        BattleBuddyScript.SetLoadedTeam(nil, nil)
    end
    if BattleBuddyLoadout and BattleBuddyLoadout.Held and BattleBuddyLoadout.Held("teams") then return end
    if BattleBuddyLoadout and BattleBuddyLoadout.Refresh then BattleBuddyLoadout.Refresh() end
    if not frame:IsVisible() then return end
    if P.herd and not T.GetGroup(store, P.herd) then P.herd = nil end
    refreshing = true
    frame.scrollBox:SetDataProvider(CreateDataProvider(P.Rows(store, query)), true)
    refreshing = false
    local groups = store and store.groupsByID and T.ListGroups(store) or {}
    frame.scrollBox.data = #groups > 0 and { kind = "empty", groupID = groups[#groups].groupID } or nil
    if BattleBuddyTeamTabs then BattleBuddyTeamTabs.Refresh(store and store.groupsByID and store) end
end

function P.SelectView(name)
    if not P.frame or Combat() then return end
    P.frame:SetShown(name == "teams")
    local placeholder = P.frame:GetParent()["label"]
    if placeholder then placeholder:SetShown(name ~= "teams") end
    if name == "teams" then P.Refresh() else P.preview, drag = nil, nil end
end

function P.SetPreview(enabled)
    if Combat() then return end
    P.preview = nil
    if enabled and BattleBuddyDB and #T.ListTeams(BattleBuddyDB) == 0 then
        previewStore = T.Initialize()
        local group = T.CreateGroup(previewStore, { name = "Preview group", isExpanded = true })
        T.CreateTeam(previewStore, { name = "Preview team", groupID = group.groupID, pets = { 39, 40, 41 },
            script = "standby", targets = { { npcID = 1, name = "Preview target" } } })
        P.preview = true
    end
    P.Refresh()
end

function P.Mount(parent)
    if P.frame or Combat() then return end
    local frame = CreateFrame("Frame", nil, parent)
    P.frame = frame
    frame:SetAllPoints()
    frame.search = Theme.Search(frame, 340, "Search teams, pets and targets")
    frame.search:SetPoint("TOPLEFT", 12, -4)
    frame.search:HookScript("OnTextChanged", function(self)
        query = C.PublicValueOfType(self:GetText(), "string") or ""
        Theme.Paint(self, query:lower():match("^battlepet%-.+") and "dim" or "text")
        P.Refresh()
    end)
    frame.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus(); query = ""; P.Refresh() end)
    frame.menu = Theme.ArrowButton(frame, "More", 112, 26, function(_, root)
        if not Combat() and Store() then BattleBuddyTeamMenus.Teams(root, Store(), Callbacks()) end
    end)
    frame.menu:SetPoint("TOPLEFT", 360, -2)
    local view = CreateScrollBoxListLinearView(0, 0, 0, 0, 1)
    view:SetElementInitializer("Button", P.BindRow)
    view:SetElementExtentCalculator(function(_, data) return data.kind == "team" and TEAM_HEIGHT or GROUP_HEIGHT end)
    frame.scrollBox, frame.scrollBar = Theme.ScrollList(frame, view)
    frame.scrollBox:SetPoint("TOPLEFT", 4, -34)
    frame.scrollBox:SetPoint("BOTTOMRIGHT", -7, 3)
    frame.scrollBox:RegisterCallback("OnScroll", CloseMenus, P)
    frame.scrollBox:SetScript("OnReceiveDrag", function()
        if not drag or not drag.teamID then return end
        local groups = T.ListGroups(Store())
        if #groups > 0 then P.Move(drag.teamID, groups[#groups].groupID) end
    end)
    frame.scrollBox:SetScript("OnEnter", function(self) if drag and self.data then drag.over = self end end)
    frame.scrollBox:SetScript("OnLeave", function(self) if drag and drag.over == self then drag.over = nil end end)
    frame.scrollBox:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then drag = nil; P.Refresh()
        elseif drag and self.data then Drop(self) end
    end)
    frame.message = Theme.Text(frame, "GameFontHighlightSmall", "hurt", 456)
    frame.message:SetPoint("BOTTOMLEFT", 8, 4)
    frame.message:SetWordWrap(true)
    frame.message:SetMaxLines(2)
    frame:SetScript("OnShow", P.Refresh)
    frame:SetScript("OnHide", function() P.preview, drag = nil, nil; CloseMenus() end)
    P.SelectView(BattleBuddyWindow.view or "teams")
end

if CreateFrame then
    P.events = CreateFrame("Frame")
    for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "PET_JOURNAL_PET_DELETED", "PET_JOURNAL_PETS_HEALED",
        "PET_BATTLE_CLOSE", "PLAYER_REGEN_ENABLED", "PET_BATTLE_QUEUE_STATUS", "PLAYER_ENTERING_WORLD" }) do
        P.events:RegisterEvent(event)
    end
    P.events:SetScript("OnEvent", function(_, event)
        BattleBuddyLoadout.Once(function()
            Follow()
            -- The game may still report the battle while it closes.
            if waiting and event == "PET_BATTLE_CLOSE" then C_Timer.After(1, Follow) end
            P.Refresh()
        end)
    end)
end

if hooksecurefunc and BattleBuddyWindow then hooksecurefunc(BattleBuddyWindow, "SelectView", P.SelectView) end
if hooksecurefunc and BattleBuddyScript then
    hooksecurefunc(BattleBuddyScript, "SetLoadedTeam", function(store, id)
        if not (store == nil and id == nil) and (type(store) ~= "table" or type(store.teamsByID) ~= "table"
            or type(id) ~= "string" or not T.GetTeam(store, id)) then return end
        loadedStore, loadedID = store, id
        P.Refresh()
    end)
end
