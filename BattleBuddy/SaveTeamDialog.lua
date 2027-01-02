BattleBuddySaveTeamDialog = {}

local Dialog = BattleBuddySaveTeamDialog
local Teams, Compatibility = BattleBuddyTeams, BattleBuddyCompatibility
local loadedStore, loadedID, registered
local function Refresh() BattleBuddyEditWindow.Refresh() end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = Copy(item) end
    return result
end

local function Equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

local function ReadAPI(api, name, ...)
    local fn = Compatibility.ReadField(api, name)
    if type(fn) ~= "function" then return end
    local function Pack(...) return {n = select("#", ...), ...} end
    local values = Pack(pcall(fn, ...))
    if not values[1] then return end
    for i = 2, values.n do values[i] = Compatibility.PublicValue(values[i]) end
    return unpack(values, 2, values.n)
end

local function Read(name, ...) return ReadAPI(C_PetJournal, name, ...) end

local function Sound(name)
    if PlaySound and SOUNDKIT and SOUNDKIT[name] then PlaySound(SOUNDKIT[name]) end
end

local function Number(value)
    value = Compatibility.PublicValueOfType(value, "number")
    if value and value >= 0 and value < math.huge then return value end
end

local function Target(value)
    local state = Compatibility.ReadField(value, "state")
    if state == "ambiguous" or state == "secret" then return end
    local id = Number(Compatibility.ReadField(value, "npcID"))
    local name = Compatibility.PublicValueOfType(Compatibility.ReadField(value, "name"), "string")
    if name then name = name:match("^%s*(.-)%s*$"); if name == "" then name = nil end end
    if id and id > 0 and id % 1 == 0 then return id, name or Compatibility.CreatureName(id) or "NPC " .. id end
    if name then
        local key = name:lower():gsub("[%p%s]+$", "")
        if key ~= "" then return "name:" .. key, name end
    end
end

local function UniqueName(name)
    if not Teams.FindByName(Dialog.store, name) then return name end
    local base, i = name:gsub(" %(%d+%)$", ""), 2
    while Teams.FindByName(Dialog.store, base .. " (" .. i .. ")") do i = i + 1 end
    return base .. " (" .. i .. ")"
end

local function Loadout()
    local pets, tags = {}, {}
    for slot = 1, 3 do
        local pet, a, b, c = Read("GetPetLoadOutInfo", slot)
        pet = Compatibility.PublicValueOfType(pet, "string")
        pets[slot], tags[slot] = pet or "empty", {}
        if pet then
            local species = Number(Read("GetPetInfoByPetID", pet))
            if species and species > 0 then
                local choices, selected = {}, {a, b, c}
                local abilities = Read("GetPetAbilityList", species)
                for tier = 1, 3 do
                    local first = Number(Compatibility.ReadField(abilities, tier))
                    local second = Number(Compatibility.ReadField(abilities, tier + 3))
                    local chosen = Number(selected[tier])
                    choices[tier] = chosen and first and chosen == first and 1
                        or chosen and second and chosen == second and 2 or 0
                end
                tags[slot] = {speciesID = species, abilities = choices}
            end
        end
    end
    return pets, tags
end

local function WithoutEmpty(team)
    team = Copy(team)
    for key, count in pairs(team.winrecord) do if count == 0 then team.winrecord[key] = nil end end
    if team.script == "" then team.script = nil end
    return team
end

function Dialog.IsDirty()
    return Dialog.draft ~= nil and Dialog.original ~= nil
        and not Equal(WithoutEmpty(Dialog.draft), WithoutEmpty(Dialog.original))
end

function Dialog.CanSave()
    local draft = Dialog.draft
    if not draft or not draft.name:find("%S") then return false, "Enter a team name." end
    local p = draft.preferences or {}
    for _, key in ipairs({ "minXP", "maxXP", "minHP", "maxHP", "expectedDD" }) do
        local value = p[key]
        if value ~= nil and (not Number(value) or (key:find("XP") and value > 25)
            or (key == "expectedDD" and (value < 1 or value > 10 or value % 1 ~= 0))) then
            return false, "Enter valid preference values."
        end
    end
    if (p.minXP and p.maxXP and p.minXP > p.maxXP) or (p.minHP and p.maxHP and p.minHP > p.maxHP) then
        return false, "Minimum must not exceed maximum."
    end
    for _, key in ipairs({ "wins", "losses", "draws" }) do
        local value = draft.winrecord and draft.winrecord[key] or 0
        if not Number(value) or value % 1 ~= 0 then return false, "Records require whole, non-negative counts." end
    end
    return true
end

function Dialog.IsPet(id)
    return type(id) == "number" and id > 0 or type(id) == "string" and id:match("^BattlePet%-.+") ~= nil
end

function Dialog.SetField(key, value)
    if key ~= "name" and key ~= "notes" then return false end
    Dialog.draft[key] = value
    Refresh()
    return true
end

function Dialog.SetGroup(groupID)
    Dialog.draft.groupID, Dialog.groupAssumed = groupID, false
    Refresh()
end

function Dialog.NameTaken()
    local name = Dialog.draft.name
    local owner = not (Dialog.stored and name == Dialog.stored.name) and Teams.FindByName(Dialog.store, name)
    return owner ~= nil and owner ~= false and owner.teamID ~= (Dialog.mode == "save" and Dialog.teamID)
end

function Dialog.ValidateScript()
    local _, errors = BattleBuddyScript.Parse(Dialog.draft.script or "")
    local messages = {}
    for _, err in ipairs(errors) do messages[#messages + 1] = "Line " .. err.line .. ": " .. err.message end
    if #messages > 0 and Dialog.hasDraft and Dialog.activeScript then
        table.insert(messages, 1, "Draft. Save empty to keep the last working script.")
    end
    -- A shared script that could be read no longer has its header.
    local script = Dialog.draft.script or ""
    if script:find("# Version: %d") or script:find("(Script)", 1, true) then
        messages = { "This shared script is incomplete or damaged. Copy the whole text again." }
    end
    Dialog.scriptValid = #messages == 0
    Dialog.scriptMessage = #messages > 0 and table.concat(messages, "\n") or "The script has no errors."
    Refresh()
    return Dialog.scriptValid, Dialog.scriptMessage
end

--- Takes a script or a shared one.
function Dialog.SetScript(value)
    Dialog.draft.script = BattleBuddyScript.Import(value) or value
    Dialog.ValidateScript()
end

function Dialog.ChooseAbility(slot, tier, side)
    local tag = Dialog.draft.tags[slot] or {}
    Dialog.draft.tags[slot] = tag
    tag.abilities = tag.abilities or { 0, 0, 0 }
    tag.abilities[tier] = side
    Refresh()
end

function Dialog.SetPet(slot, petID)
    local draft = Dialog.draft
    if type(petID) ~= "string" or not petID:match("^BattlePet%-.+") then return false end
    for other, id in ipairs(draft.pets) do
        if other ~= slot and id == petID then
            draft.pets[other], draft.pets[slot] = draft.pets[slot], petID
            draft.tags[other], draft.tags[slot] = draft.tags[slot] or {}, draft.tags[other] or {}
            Dialog.finding, Dialog.found = nil, nil
            Refresh()
            return true
        end
    end
    if draft.pets[slot] ~= petID then
        draft.tags[slot] = BattleBuddyAlternatives.Retag(draft.tags[slot] or {}, petID)
        draft.pets[slot] = petID
    end
    Dialog.finding, Dialog.found = nil, nil
    Refresh()
    return true
end

--- The pet a marked slot goes back to: its last one, or the one in the game's slot.
function Dialog.FixedPet(slot)
    local last = Dialog.fixed[slot]
    local id, tag
    if last then id, tag = last.id, last.tag
    else
        local pets, tags = Loadout()
        id, tag = pets[slot], tags[slot]
    end
    if not Dialog.IsPet(id) then return end
    for other = 1, 3 do if other ~= slot and Dialog.draft.pets[other] == id then return end end
    return id, tag
end

function Dialog.SetFixed(slot)
    local id, tag = Dialog.FixedPet(slot)
    if not id then return false end
    Dialog.draft.pets[slot], Dialog.draft.tags[slot] = id, Copy(tag or {})
    Refresh()
    return true
end

function Dialog.SetMark(slot, mark)
    local draft = Dialog.draft
    if Dialog.IsPet(draft.pets[slot]) then Dialog.fixed[slot] = { id = draft.pets[slot], tag = draft.tags[slot] } end
    draft.pets[slot], draft.tags[slot] = mark, {}
    Dialog.finding, Dialog.found = nil, nil
    Refresh()
end

--- Lists pets for one slot; without a slot the list closes.
function Dialog.FindAlternatives(slot)
    Dialog.finding, Dialog.found = slot, slot and BattleBuddyAlternatives.ForTeam(Dialog.draft, slot) or nil
    Refresh()
end

function Dialog.AddCurrentTarget()
    return Dialog.AddTarget((BattleBuddyTargetDetection.ForUnit("target")))
end

function Dialog.AddTarget(value)
    local id, name = Target(value)
    if not id then return false end
    local list = Dialog.draft.targets
    for _, existing in ipairs(list) do
        if existing == id then return true end
    end
    list[#list + 1], Dialog.draft.targetNames[id] = id, name
    Refresh()
    return true
end

function Dialog.RemoveTarget(index)
    local list = Dialog.draft.targets
    if not index or not list[index] then return false end
    Dialog.draft.targetNames[table.remove(list, index)] = nil
    Refresh()
    return true
end

function Dialog.Close()
    if Dialog.frame and Dialog.frame:IsShown() then Sound("IG_MAINMENU_CLOSE") end
    if Dialog.frame then Dialog.frame.confirm:Hide(); Dialog.frame.unsaved:Hide(); Dialog.frame:Hide() end
    Dialog.draft, Dialog.original, Dialog.onSaved, Dialog.pending, Dialog.confirmed = nil, nil, nil, nil, nil
end

local function ClearFocus()
    for _, edit in ipairs({ Dialog.frame.name, Dialog.frame.note, Dialog.frame.scriptEditor }) do edit:ClearFocus() end
end

local function AskUnsaved()
    ClearFocus()
    Dialog.frame.confirm:Hide()
    Dialog.frame.unsaved.save:SetEnabled(Dialog.CanSave())
    Dialog.frame.unsaved:Show()
end

function Dialog.KeepEditing()
    Dialog.pending, Dialog.confirmed = nil, nil
    Dialog.frame.unsaved:Hide(); Dialog.frame.confirm:Hide()
end

local function CloseAndContinue()
    local pending = Dialog.pending
    Dialog.Close()
    return pending and function() Dialog.Open(pending.mode, pending.opts) end or function() end
end

function Dialog.Discard() CloseAndContinue()() end

function Dialog.RequestClose()
    if Dialog.draft and Dialog.IsDirty() then AskUnsaved() else Dialog.Close() end
end

local function Confirm(kind, old)
    Dialog.confirmKind, Dialog.confirmed = kind, kind == "collision" and old.teamID or nil
    ClearFocus()
    Dialog.frame.unsaved:Hide()
    BattleBuddyEditWindow.Confirm(kind, old)
end

--- Whether the slots hold every pet and ability this team names.
--- A team without a pet of its own can't be told from the slots; trusted says what to assume.
function Dialog.InSlots(team, trusted)
    local pets, tags = Loadout()
    local found = false
    for slot = 1, 3 do
        local saved = team.pets[slot]
        if type(saved) == "number" and saved > 0 then return false end
        if type(saved) == "string" and saved:match("^BattlePet%-") then
            if saved ~= pets[slot] then return false end
            found = true
            local current = tags[slot].abilities or {}
            for tier, choice in ipairs((team.tags[slot] or {}).abilities or {}) do
                if choice ~= 0 and choice ~= current[tier] then return false end
            end
        end
    end
    return found or trusted == true
end

-- Fields that only make sense together; every other field stands alone.
local paired = { tags = "pets", targetNames = "targets" }

-- Leaves out what the player did not touch, so that changes made elsewhere since the dialog opened stay.
local function OnlyChanged(draft, scriptValid, current)
    local stored, edited = Dialog.stored, Dialog.draft
    local changed = {}
    for key in pairs(draft) do
        if not Equal(edited[key], stored[key]) then changed[paired[key] or key] = true end
    end
    for key in pairs(draft) do
        if key ~= "name" and key ~= "script" and key ~= "scriptDraft" and not changed[paired[key] or key] then draft[key] = nil end
    end
    if draft.winrecord then
        local now, before = current.winrecord or {}, stored.winrecord or {}
        for _, key in ipairs({ "wins", "losses", "draws" }) do
            draft.winrecord[key] = math.max(0, (now[key] or 0) + (edited.winrecord[key] or 0) - (before[key] or 0))
        end
        draft.winrecord.pvp = now.pvp
    end
    if Equal(edited.script, stored.script) and (scriptValid or Dialog.hasDraft) then draft.script, draft.scriptDraft = nil, nil end
end

function Dialog.Save(choice)
    local valid, reason = Dialog.CanSave()
    if not valid then return nil, reason end
    local scriptValid = Dialog.ValidateScript()
    local draft = Copy(Dialog.draft)
    draft.name = draft.name:match("^%s*(.-)%s*$")
    local destination = Dialog.mode == "save" and Dialog.teamID or nil
    local current = destination and Teams.GetTeam(Dialog.store, destination)
    if not current then destination = nil
    elseif Dialog.stored and Dialog.draft.name == Dialog.stored.name then draft.name = current.name end
    local owner = Teams.FindByName(Dialog.store, draft.name)
    if Dialog.mode == "saveAs" and not Dialog.imported and owner and Dialog.store == loadedStore and owner.teamID == loadedID and choice ~= "copy" then
        destination = loadedID
    end
    if owner and owner.teamID ~= destination then
        local asked = Dialog.confirmed
        if choice ~= "copy" and (choice ~= "overwrite" or asked and asked ~= owner.teamID) then Confirm("collision", owner); return nil, "name_conflict" end
        if choice == "copy" then destination = nil; draft.name = UniqueName(draft.name)
        else destination = destination or owner.teamID end
    elseif destination and Dialog.fromLoadout and not Equal(
        {Teams.GetTeam(Dialog.store, destination).pets, Teams.GetTeam(Dialog.store, destination).tags}, {draft.pets, draft.tags})
        and choice ~= "overwrite" then
        Confirm("loaded", Teams.GetTeam(Dialog.store, destination)); return nil, "loadout_changed"
    end
    draft.teamID = nil
    if owner and owner.teamID == destination and Dialog.groupAssumed then draft.groupID = nil end
    draft.notes, draft.script = draft.notes or "", draft.script or ""
    if not draft.script:find("%S") then draft.script = "" end
    draft.scriptDraft = ""
    if draft.script == "" and Dialog.hasDraft then draft.script = Dialog.activeScript or "" end
    if not scriptValid then
        local active = Dialog.activeScript
        if not active and not Dialog.imported and destination and destination == loadedID and Dialog.store == loadedStore then
            active = Teams.GetTeam(Dialog.store, destination).script
        end
        if active and #select(2, BattleBuddyScript.Parse(active)) > 0 then active = nil end
        draft.script, draft.scriptDraft = active or "", draft.script
    end
    if destination and destination == Dialog.teamID and Dialog.stored then OnlyChanged(draft, scriptValid, current) end
    local journal = not Dialog.fromLoadout and not Dialog.imported and destination and destination == loadedID
        and Dialog.store == loadedStore and BattleBuddyLoadout or nil
    local before = journal and Copy(Teams.GetTeam(loadedStore, loadedID))
    local unsaved = journal and journal.HasChanges()
    -- Validate the complete transaction before deleting a collided identity.
    local trial = Teams.Initialize(Dialog.store)
    if not trial then return nil, "unavailable_store" end
    if owner and choice == "overwrite" and owner.teamID ~= destination then Teams.DeleteTeam(trial, owner.teamID, true) end
    local result, err
    if destination then result, err = Teams.EditTeam(trial, destination, draft)
    else result, err = Teams.CreateTeam(trial, draft) end
    if not result then return nil, err end
    if owner and choice == "overwrite" and owner.teamID ~= destination then Teams.DeleteTeam(Dialog.store, owner.teamID, true) end
    if destination then result, err = Teams.EditTeam(Dialog.store, destination, draft)
    else result, err = Teams.CreateTeam(Dialog.store, draft) end
    if not result then return nil, err end
    local callback, store = Dialog.onSaved, Dialog.store
    local held = Dialog.InSlots(result)
    local replaced = Dialog.imported and destination and not held
    local fromSlots = held and (not Dialog.teamID or Dialog.teamID == loadedID)
    local stored = Dialog.fromLoadout and result.teamID == loadedID and BattleBuddyLoadout
    local edited = before and not Equal({ before.pets, before.tags }, { result.pets, result.tags })
        or stored and not Equal({ Dialog.original.pets, Dialog.original.tags }, { Dialog.draft.pets, Dialog.draft.tags })
    local marks = {}
    for slot = 1, before and 3 or 0 do
        if Equal(before.pets[slot], result.pets[slot]) then marks[slot] = { journal.Mark(slot) } end
    end
    local continue = CloseAndContinue()
    if stored then stored.Settle() end
    local reload = edited and not unsaved and BattleBuddyTeamsPanel
    if reload then BattleBuddyTeamsPanel.ReloadIfLoaded(store, result.teamID)
    elseif fromSlots then
        BattleBuddyScript.SetLoadedTeam(store, result.teamID)
        for slot, mark in pairs(marks) do journal.SetMark(slot, mark[1]) end
        if journal then journal.Refresh() end
    end
    if BattleBuddyTeamsPanel then
        if replaced then BattleBuddyTeamsPanel.UnloadReplaced(store, { result })
        elseif edited and not reload and not held then BattleBuddyTeamsPanel.LetGo(store, result.teamID) end
        BattleBuddyTeamsPanel.Refresh()
    end
    if callback then callback(result.teamID) end
    if not scriptValid then
        print("|cff00ff98BattleBuddy|r — The script has errors and is kept as a draft. Battles do not use it.")
    end
    continue()
    return result.teamID
end

function Dialog.Open(mode, opts)
    opts = opts or {}
    if mode ~= "save" and mode ~= "saveAs" then return nil, "invalid_mode" end
    if Compatibility.PublicValueOfType(InCombatLockdown(), "boolean") ~= false then return nil, "combat" end
    local store = opts.store or loadedStore or BattleBuddyDB
    if not store then return nil, "unavailable_store" end
    local id = opts.teamID or (mode == "save" and loadedID)
    local team = id and Teams.GetTeam(store, id)
    if id and not team then return nil, "unknown_team" end
    if mode == "save" and not team then return nil, "no_loaded_team" end
    if Dialog.frame and Dialog.frame:IsShown() and Dialog.IsDirty() then
        if opts.draft then return nil, "Save or discard the team you are editing first." end
        Dialog.pending = {mode = mode, opts = opts}
        AskUnsaved()
        return true
    end
    Dialog.store, Dialog.mode, Dialog.teamID = store, mode, id
    Dialog.imported = opts.draft ~= nil
    local draft = Copy(opts.draft or team or {name = "New Team", groupID = "group:none"})
    draft.name = draft.name or "New Team"
    Dialog.fromLoadout = not opts.teamID and not (opts.draft and opts.draft.pets)
    if Dialog.fromLoadout then draft.pets, draft.tags = Loadout() end
    if Dialog.fromLoadout and BattleBuddyLoadout then
        for slot = 1, 3 do
            local kept = mode == "save" and BattleBuddyLoadout.KeptSlot(slot) or BattleBuddyLoadout.Mark(slot)
            local same = team and team.pets[slot] == kept
            if kept and (mode == "save" or kept ~= "empty") then draft.pets[slot], draft.tags[slot] = kept, same and Copy(team.tags[slot] or {}) or {} end
        end
    end
    if mode == "saveAs" and not opts.draft then draft.name = UniqueName(opts.teamID and draft.name or "New Team") end
    draft.teamID = nil
    Dialog.groupMissing = not Teams.GetGroup(store, (opts.draft or team or {}).groupID)
    if not Teams.GetGroup(store, draft.groupID) then draft.groupID = "group:none" end
    draft.targets, draft.targetNames = draft.targets or {}, draft.targetNames or {}
    draft.preferences, draft.winrecord = draft.preferences or {}, draft.winrecord or {}
    draft.winrecord.battles = nil
    Dialog.activeScript = not opts.draft and team and team.script or nil
    Dialog.hasDraft = draft.scriptDraft ~= nil
    draft.script, draft.scriptDraft = draft.scriptDraft or draft.script, nil
    Dialog.draft, Dialog.onSaved, Dialog.stored = draft, opts.onSaved, nil
    if mode == "save" and not opts.draft then
        Dialog.stored = Copy(draft)
        Dialog.stored.pets, Dialog.stored.tags = Copy(team.pets), Copy(team.tags)
    end
    Dialog.fixed, Dialog.finding, Dialog.found = {}, nil, nil
    Dialog.frame = Dialog.frame or BattleBuddyEditWindow.Build()
    if Menu and Menu.GetManager then Menu.GetManager():CloseMenus() end
    if Dialog.fromLoadout and mode == "saveAs" and BattleBuddyTargetDetection then
        Dialog.AddTarget((BattleBuddyTargetDetection.ForUnit("target")))
    end
    Dialog.original, Dialog.groupAssumed = Copy(draft), Dialog.groupMissing
    Dialog.frame.confirm:Hide(); Dialog.frame.unsaved:Hide()
    Dialog.ValidateScript()
    Dialog.frame:Show()
    Sound("IG_MAINMENU_OPEN")
    return Dialog.frame
end

--- Enemies to choose from: seen lately, known to the addon, or used by other teams.
function Dialog.TargetChoices()
    local result, seen = {}, {}
    local function Add(value, group)
        local id, name = Target(value)
        if id and not seen[id] then
            seen[id] = true; result[#result + 1] = { name = name, group = group, target = { npcID = type(id) == "number" and id or nil, name = name } }
        end
    end
    local known = {}
    for _, record in ipairs(BattleBuddyEncounterContent and BattleBuddyEncounterContent.Records or {}) do
        for _, selector in ipairs(record.selectors) do known[selector.npcID] = record end
    end
    if BattleBuddyTargetDetection then
        Add(BattleBuddyTargetDetection.Current(), "Recent Targets")
        for _, id in ipairs(BattleBuddyTargetDetection.GetRecent()) do
            local record = known[id]
            Add({npcID = id, name = record and record.display.fallbackLabel}, "Recent Targets")
        end
    end
    seen = {}
    for _, record in ipairs(BattleBuddyEncounterContent and BattleBuddyEncounterContent.Records or {}) do
        for _, selector in ipairs(record.selectors) do
            Add({npcID = selector.npcID, name = record.display.fallbackLabel}, record.content.zone or "Known Targets")
        end
    end
    for _, team in ipairs(Teams.ListTeams(Dialog.store)) do
        for _, id in ipairs(team.targets or {}) do
            Add({npcID = type(id) == "number" and id or nil, name = (team.targetNames or {})[id]
                or (type(id) == "string" and id:sub(6))}, "Saved Targets")
        end
    end
    return result
end

function Dialog.RegisterDev()
    if registered or not BattleBuddyDev then return end
    registered = BattleBuddyDev.RegisterView("save-team-dialog", function()
        local store = Teams.Initialize(nil)
        local team = Teams.CreateTeam(store, {name = "Practice Team", pets = {39, 40, 41},
            tags = {{speciesID = 39, abilities = {1, 1, 1}}, {speciesID = 40, abilities = {1, 1, 1}},
                {speciesID = 41, abilities = {1, 1, 1}}},
            targets = {{npcID = 123, name = "Practice Opponent"}}, preferences = {minXP = 1, maxXP = 25},
            winrecord = {wins = 7, losses = 2, draws = 1}})
        Dialog.Open("save", {store = store, teamID = team.teamID})
    end, Dialog.Close, function() return Dialog.frame and Dialog.frame:IsShown() end)
end

if CreateFrame then
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:SetScript("OnEvent", Dialog.RegisterDev)
    if hooksecurefunc and BattleBuddyScript then
        hooksecurefunc(BattleBuddyScript, "SetLoadedTeam", function(store, id)
            if not store or Teams.GetTeam(store, id) then loadedStore, loadedID = store, id end
        end)
        -- A new team can get the ID of a deleted one.
        local function Forget(store)
            if store == Dialog.store and Dialog.teamID and not Teams.GetTeam(store, Dialog.teamID) then
                Dialog.teamID, Dialog.stored = nil, nil
            end
        end
        hooksecurefunc(Teams, "DeleteTeam", Forget)
        hooksecurefunc(Teams, "DeleteGroup", Forget)
    end
    Dialog.RegisterDev()
end
