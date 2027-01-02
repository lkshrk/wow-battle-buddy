BattleBuddyLoadout = {}

local Loadout = BattleBuddyLoadout
local Compatibility = BattleBuddyCompatibility
local Public, Field = Compatibility.PublicValueOfType, Compatibility.ReadField
local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local host, loadedStore, loadedID, target, allyID, registeredDev
local kept = {}
local inWorld = false
local families = { "Humanoid", "Dragon", "Flying", "Undead", "Critter", "Magical", "Elemental", "Beast", "Water", "Mechanical" }
local rarityColors = { { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 } }

local function Read(callback, ...)
    if type(callback) ~= "function" then return end
    local function Results(ok, ...)
        if not ok then return end
        local values = {}
        for i = 1, select("#", ...) do values[i] = Compatibility.PublicValue((select(i, ...))) end
        return unpack(values, 1, select("#", ...))
    end
    return Results(pcall(callback, ...))
end

local function Number(value)
    value = Public(value, "number")
    if value and value == value and value > -math.huge and value < math.huge then return value end
end

local function Index(value)
    value = Number(value)
    return value and value >= 1 and value <= 3 and value == math.floor(value) and value
end

local function Report(reason)
    if Loadout.message then Loadout.message:SetText(reason or "") end
    if reason and UIErrorsFrame then UIErrorsFrame:AddMessage(reason, 1, 0.3, 0.3) end
    return false, reason
end

local function LockReason(slot)
    if Read(InCombatLockdown) ~= false then return "Loadout changes are unavailable in combat." end
    if Read(C_PetBattles and C_PetBattles.IsInBattle) ~= false then return "Loadout changes are unavailable during a pet battle." end
    if not inWorld then return "Wait until the world has loaded." end
    if Read(C_PetJournal and C_PetJournal.IsJournalUnlocked) ~= true then return "The pet journal is locked." end
    if not C_PetBattles or type(C_PetBattles.GetPVPMatchmakingInfo) ~= "function" then return "Matchmaking status is unavailable." end
    local ok, rawQueue = pcall(C_PetBattles.GetPVPMatchmakingInfo)
    local queue, state = Compatibility.PublicValue(rawQueue)
    if not ok or state == "secret" or state == "restricted" then return "Matchmaking status is unavailable." end
    if queue then return "Leave pet battle matchmaking to edit the loadout." end
    local _, _, _, _, locked = Read(C_PetJournal and C_PetJournal.GetPetLoadOutInfo, slot)
    if locked ~= false then return "This battle pet slot is locked or unavailable." end
end

local function Pet(slot)
    local id, a, b, c, locked = Read(C_PetJournal and C_PetJournal.GetPetLoadOutInfo, slot)
    local pet = { id = Public(id, "string"), selected = { Number(a), Number(b), Number(c) }, locked = locked ~= false }
    if not pet.id then return pet end
    local species, custom, level, xp, maxXP, display, favorite, name, icon, family =
        Read(C_PetJournal and C_PetJournal.GetPetInfoByPetID, pet.id)
    pet.species, pet.custom, pet.name = Number(species), Public(custom, "string"), Public(name, "string")
    pet.level, pet.xp, pet.maxXP, pet.display = Number(level), Number(xp), Number(maxXP), Number(display)
    pet.icon, pet.family, pet.favorite = Number(icon) or Public(icon, "string"), Number(family), favorite == true
    local health, maximum, _, _, rarity = Read(C_PetJournal and C_PetJournal.GetPetStats, pet.id)
    pet.health, pet.maximum, pet.rarity = Number(health), Number(maximum), Number(rarity)
    if pet.species then
        pet.abilities, pet.levels = Read(C_PetJournal and C_PetJournal.GetPetAbilityList, pet.species)
    end
    return pet
end

--- What the loaded team saves for a slot it does not fill, until a pet is put there.
function Loadout.KeptSlot(slot)
    if kept[slot] then return kept[slot] end
    local team = loadedID and BattleBuddyTeams.GetTeam(loadedStore, loadedID)
    return team and Pet(slot).locked and team.pets[slot] or nil
end

function Loadout.Mark(slot) return kept[slot] end

--- Takes 0 for leveling, "ignored", "random:n" or nil, without touching the pet in the slot.
function Loadout.SetMark(slot, mark) kept[slot] = mark end

--- keepMark is for swaps the player did not make, such as a healthier copy of the same pet.
function Loadout.DropPet(slot, petID, keepMark)
    slot, petID = Index(slot), Public(petID, "string")
    if not slot or not petID or not petID:match("^BattlePet%-.+") then return Report("Choose an owned battle pet and a valid slot.") end
    local reason = LockReason(slot)
    if reason then return Report(reason) end
    local species, _, _, _, _, _, _, _, _, _, _, _, _, _, canBattle = Read(C_PetJournal.GetPetInfoByPetID, petID)
    if not Number(species) or canBattle ~= true or Read(C_PetJournal.PetIsRevoked, petID) ~= false
        or Read(C_PetJournal.PetIsLockedForConvert, petID) ~= false then
        return Report("This pet is unavailable for battles.")
    end
    if Read(PetJournal_IsPendingCage, petID) then return Report("This pet is being put in a cage.") end
    if StaticPopup_Hide then
        StaticPopup_Hide("BATTLE_PET_RELEASE", petID)
        StaticPopup_Hide("BATTLE_PET_PUT_IN_CAGE", petID)
    end
    local from
    for index = 1, 3 do
        if Read(C_PetJournal.GetPetLoadOutInfo, index) == petID then from = index end
    end
    if from == slot then
        Report(nil)
        return true
    end
    if type(C_PetJournal.SetPetLoadOutInfo) ~= "function" or not pcall(C_PetJournal.SetPetLoadOutInfo, slot, petID) then
        return Report("The journal could not change this slot.")
    end
    if Read(C_PetJournal.GetPetLoadOutInfo, slot) ~= petID then return Report("The journal has not confirmed this pet change.") end
    if from then
        kept[slot], kept[from] = kept[from], kept[slot]
    elseif not keepMark then
        kept[slot] = nil
    end
    Report(nil)
    Loadout.Refresh()
    return true
end

function Loadout.ChooseAbility(slot, tier, abilityID)
    slot, tier, abilityID = Index(slot), Index(tier), Number(abilityID)
    if not slot or not tier or not abilityID then return Report("Choose an available ability.") end
    local reason = LockReason(slot)
    if reason then return Report(reason) end
    local pet = Pet(slot)
    local usable = false
    for _, index in ipairs({ tier, tier + 3 }) do
        local id, level = Number(Field(pet.abilities, index)), Number(Field(pet.levels, index))
        if id == abilityID and level and pet.level and pet.level >= level then usable = true end
    end
    if not usable then return Report("This ability is not available at the pet's level.") end
    if type(C_PetJournal.SetAbility) ~= "function" or not pcall(C_PetJournal.SetAbility, slot, tier, abilityID) then
        return Report("The journal could not change this ability.")
    end
    if Pet(slot).selected[tier] ~= abilityID then return Report("The journal has not confirmed this ability change.") end
    if Loadout.flyout then Loadout.flyout:Hide() end
    Report(nil)
    Loadout.Refresh()
    return true
end

local function Label(parent, font, point, x, y)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    text:SetPoint(point, parent, point, x, y)
    text:SetWordWrap(false)
    text:SetText("")
    return text
end

local function Texture(parent, width, height, point, x, y, layer)
    local texture = parent:CreateTexture(nil, layer or "ARTWORK")
    texture:SetSize(width, height)
    texture:SetPoint(point, parent, point, x, y)
    return texture
end

local function Button(parent, width, height, point, x, y, template)
    local button = CreateFrame("Button", nil, parent, template)
    button:SetSize(width, height)
    button:SetPoint(point, parent, point, x, y)
    return button
end

local function Tooltip(button, text)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(text) == "function" and text() or text)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function Bar(parent, width, point, x, y, r, g, b)
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bar:SetSize(width, 8)
    bar:SetPoint(point, parent, point, x, y)
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 4 })
    bar:SetBackdropColor(0, 0, 0, 1)
    bar.fill = Texture(bar, width - 2, 6, "LEFT", 1, 0)
    bar.fill:SetColorTexture(r, g, b, 1)
    return bar
end

local function Fill(bar, value, maximum)
    local known = value and maximum and maximum > 0 and value >= 0
    bar.fill:SetShown(known and value > 0)
    if known then bar.fill:SetWidth((bar:GetWidth() - 2) * math.min(value / maximum, 1)) end
end

local function Ability(button, pet, id, level, selected)
    local petLevel = pet.level
    local name, icon
    if id then name, icon = Read(C_PetJournal and C_PetJournal.GetPetAbilityInfo, id) end
    button.icon:SetTexture(Number(icon) or Public(icon, "string"))
    local usable = id and level and petLevel and level <= petLevel
    button.icon:SetDesaturated(not usable)
    button.requirement:SetText(id and level and petLevel and level > petLevel and tostring(level) or "")
    button.selected:SetShown(selected == true)
    button.abilityID, button.petID, button.speciesID = id, pet.id, pet.species
    button.abilityName = Public(name, "string")
end

local function AbilityButton(parent, point, x, y)
    local button = Button(parent, 32, 32, point, x, y)
    button.icon = Texture(button, 30, 30, "CENTER", 0, 0)
    button.icon:SetTexCoord(0.075, 0.925, 0.075, 0.925)
    button.frame = Texture(button, 32, 32, "CENTER", 0, 0, "OVERLAY")
    button.frame:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    button.frame:SetTexCoord(0.18, 0.81, 0.18, 0.81)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    button.selected = Texture(button, 32, 32, "CENTER", 0, 0, "OVERLAY")
    button.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    button.requirement = Label(button, "GameFontNormal", "CENTER", 0, 0)
    button.requirement:SetTextColor(1, 0.25, 0.25)
    Tooltip(button, function() return button.abilityName or "Ability unavailable" end)
    local plain = button:GetScript("OnEnter")
    button:SetScript("OnEnter", function(self)
        if not self.abilityID or not self.speciesID or not PetJournal_ShowAbilityTooltip then return plain(self) end
        local required = self.requirement:GetText()
        PetJournal_ShowAbilityTooltip(self, self.abilityID, self.speciesID, self.petID,
            required and required ~= "" and "Requires level " .. required or nil)
    end)
    button:HookScript("OnLeave", function(self)
        if PetJournal_HideAbilityTooltip then PetJournal_HideAbilityTooltip(self) end
    end)
    return button
end

local function OpenFlyout(slot, tier, button)
    local reason = LockReason(slot)
    if reason then return Report(reason) end
    local flyout = Loadout.flyout
    if flyout:IsShown() and flyout.slot == slot and flyout.tier == tier then flyout:Hide(); return end
    local pet = Pet(slot)
    if not pet.id or not pet.abilities then return end
    flyout.slot, flyout.tier = slot, tier
    flyout:ClearAllPoints()
    flyout:SetPoint("BOTTOM", button, "TOP", 0, 12)
    for index, alternative in ipairs(flyout.alternatives) do
        local position = tier + (index - 1) * 3
        local id, level = Number(Field(pet.abilities, position)), Number(Field(pet.levels, position))
        Ability(alternative, pet, id, level, id ~= nil and id == pet.selected[tier])
    end
    flyout:Show()
end

local droppedAt

local function CursorDrop(slot)
    local kind, id = Read(GetCursorInfo)
    if kind == "battlepet" and Loadout.DropPet(slot, id) then
        droppedAt = Read(GetTime)
        if ClearCursor then ClearCursor() end
    end
end

local function PickUp(slot)
    -- One drop can fire both OnReceiveDrag and OnClick.
    if droppedAt and droppedAt == Read(GetTime) or Read(SpellIsTargeting) then return end
    local id = Loadout.slots[slot].petID
    if id and not LockReason(slot) then BattleBuddyCompatibility.PickupPet(id) end
end

local function ShowGlow()
    local carried = Read(GetCursorInfo) == "battlepet"
    for index, slot in ipairs(Loadout.slots or {}) do
        local shown = carried and not LockReason(index)
        slot.glow:SetShown(shown)
        if shown then slot.glow.animation:Play() end
    end
end

function Loadout.Flash()
    if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN) end
    for _, slot in ipairs(Loadout.slots or {}) do slot.flash.animation:Restart() end
end

local function Animate(texture, from, to, duration, looping)
    texture.animation = texture:CreateAnimationGroup()
    local fade = texture.animation:CreateAnimation("Alpha")
    fade:SetFromAlpha(from)
    fade:SetToAlpha(to)
    fade:SetDuration(duration)
    if looping then texture.animation:SetLooping(looping) end
end

local function OpenSaveTeam(mode, opts)
    if Read(InCombatLockdown) ~= false then return Report("Teams cannot be changed in combat.") end
    local opened, reason = BattleBuddySaveTeamDialog.Open(mode, opts)
    if not opened then
        return Report(type(reason) == "string" and reason:find(" ") and reason or "Save Team could not be opened.")
    end
    return true
end

local function SlotProblem(slot)
    local team = loadedStore and BattleBuddyTeams.GetTeam(loadedStore, loadedID)
    if not team then return "No saved team is loaded" end
    local species = ((team.tags or {})[slot] or {}).speciesID
    if species and species ~= Pet(slot).species then
        return "This slot holds a different pet than the loaded team. Load the team again first."
    end
end

local function ChangeMark(slot, mark)
    local reason = LockReason(slot)
    if reason then return Report(reason) end
    Loadout.SetMark(slot, mark)
    local ok, notes = true, {}
    if mark == 0 then ok, notes = BattleBuddySpecialSlots.FillMarked(loadedID) end
    Loadout.Refresh()
    if not ok then return Report(notes) end
    Report(#notes > 0 and table.concat(notes, "; ") or nil)
    return true
end

local function SlotMenu(owner, slot)
    if Read(InCombatLockdown) ~= false then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Battle Pet Slot " .. slot)
        local leveling, ignored = kept[slot] == 0, kept[slot] == "ignored"
        root:CreateButton(leveling and "Stop Leveling This Slot" or "Put Leveling Pet Here",
            function() ChangeMark(slot, not leveling and 0 or nil) end)
        root:CreateButton(ignored and "Stop Ignoring This Slot" or "Ignore This Slot",
            function() ChangeMark(slot, not ignored and "ignored" or nil) end)
        local problem = SlotProblem(slot)
        local button = root:CreateButton("Find Alternatives", function()
            local opened, reason = BattleBuddyAlternativesView.Open(loadedStore, loadedID, slot)
            if not opened then Report(reason) end
        end)
        button:SetEnabled(not problem)
        if problem then button:SetTooltip(function(tooltip) tooltip:AddLine(problem) end) end
    end)
end

local function TargetKey()
    if Public(Field(target, "state"), "string") == "ambiguous" then return end
    local key = Field(target, "key")
    return Number(key) or Public(key, "string") or Number(Field(target, "npcID"))
end

local function TargetName() return Public(Field(target, "name"), "string") end

local function TargetTeams()
    local key, name = TargetKey(), TargetName()
    if not key or not BattleBuddyDB or not BattleBuddyDB.targetsByID then return {} end
    local teams = BattleBuddyTeams.ListByTarget(BattleBuddyDB, key)
    if #teams == 0 and name then teams = BattleBuddyTeams.ListByTarget(BattleBuddyDB, { name = name }) end
    return teams
end

local function SelectedAlly(teams)
    for index, team in ipairs(teams) do
        if team.teamID == allyID then return index end
    end
    for index, team in ipairs(teams) do
        if loadedStore == BattleBuddyDB and team.teamID == loadedID then return index end
    end
    if BattleBuddyConfig and BattleBuddyConfig.GetSetting("preferUninjuredTeams") then
        for index, team in ipairs(teams) do
            if BattleBuddyHealthiestPets.IsUninjured(team) then return index end
        end
    end
    return teams[1] and 1
end

local function SpeciesPet(species)
    local name, icon = Read(C_PetJournal and C_PetJournal.GetPetInfoBySpeciesID, species)
    return { name = Public(name, "string"), icon = Number(icon) or Public(icon, "string") }
end

local function KnownEnemies()
    local given, enemies = Public(Field(target, "enemies"), "table"), {}
    if given then
        for index = 1, 3 do
            local pet = Field(given, index)
            local icon = Field(pet, "icon")
            enemies[index] = { name = Public(Field(pet, "name"), "string"), icon = Number(icon) or Public(icon, "string"),
                level = Number(Field(pet, "level")) }
        end
        return enemies
    end
    local npcID = TargetKey() and Number(Field(target, "npcID"))
    for _, record in ipairs(npcID and BattleBuddyEncounterContent.Records or {}) do
        for _, selector in ipairs(record.selectors) do
            if selector.npcID == npcID then
                for index, pet in ipairs(record.content.enemyPets or {}) do enemies[index] = SpeciesPet(pet.speciesID) end
                return enemies
            end
        end
    end
    return enemies
end

local function TeamPet(team, index)
    local id, tag = team.pets[index], team.tags[index] or {}
    if type(id) == "string" and id:match("^BattlePet%-.+") then
        local species, custom, level, _, _, _, _, name, icon = Read(C_PetJournal and C_PetJournal.GetPetInfoByPetID, id)
        if Number(species) then
            return { owned = true, name = Public(custom, "string") or Public(name, "string"), level = Number(level),
                icon = Number(icon) or Public(icon, "string"),
                dead = Number((Read(C_PetJournal.GetPetStats, id))) == 0 }
        end
    end
    local species = tag.speciesID or type(id) == "number" and id > 0 and id
    if species then return SpeciesPet(species) end
    if id == 0 then return { name = "Leveling pet" } end
    if id == "ignored" then return { name = "Ignored slot" } end
    if type(id) == "string" and id:match("^random:") then return { name = "Random pet" } end
    return { name = (id == nil or id == "empty") and "Empty slot" or nil }
end

function Loadout.SaveTarget()
    if not target then return end
    local key, name = TargetKey(), TargetName()
    local base = name or key and ("NPC " .. key) or "New Team"
    local draft = { name = base, pets = {}, tags = {},
        targets = { key }, targetNames = key and { [key] = base } or {} }
    local count = 1
    while BattleBuddyTeams.FindByName(BattleBuddyDB, draft.name) do
        count = count + 1
        draft.name = base .. " (" .. count .. ")"
    end
    for slot = 1, 3 do
        local pet = Pet(slot)
        draft.pets[slot], draft.tags[slot] = pet.id or "empty", {}
        if pet.species then
            local choices = {}
            for tier = 1, 3 do
                local chosen = pet.selected[tier]
                choices[tier] = chosen and (chosen == Number(Field(pet.abilities, tier)) and 1
                    or chosen == Number(Field(pet.abilities, tier + 3)) and 2) or 0
            end
            draft.tags[slot] = { speciesID = pet.species, abilities = choices }
        end
        if kept[slot] and kept[slot] ~= "empty" then draft.pets[slot], draft.tags[slot] = kept[slot], {} end
    end
    return OpenSaveTeam("saveAs", { store = BattleBuddyDB, draft = draft })
end

local function LoadAlly()
    if Read(InCombatLockdown) ~= false then return Report("Teams cannot be changed in combat.") end
    local teams = TargetTeams()
    local index = SelectedAlly(teams)
    if index then return BattleBuddyTeamsPanel.Load(teams[index].teamID) end
end

local function CycleAlly(offset)
    local teams = TargetTeams()
    local index = SelectedAlly(teams)
    if not index or not teams[index + offset] then return end
    allyID = teams[index + offset].teamID
    Loadout.Refresh()
end

function Loadout.SetTarget(value)
    target, allyID = Public(value, "table"), nil
    Loadout.Refresh()
end

local function ObserveTarget()
    if Read(UnitExists, "target") ~= true or Read(UnitIsPlayer, "target") ~= false then return end
    local guid = Public(Read(UnitGUID, "target"), "string")
    if guid and not guid:match("^Creature%-") and not guid:match("^Vehicle%-") then return end
    target, allyID = BattleBuddyTargetDetection.ForUnit("target"), nil
    if host and type(SetPortraitTexture) == "function" then
        target.portrait = pcall(SetPortraitTexture, host.target.portrait, "target")
    end
end

local function PaintCell(cell, pet)
    cell:SetShown(pet ~= nil)
    if not pet then return end
    cell.petName = pet.name
    cell.icon:SetTexture(pet.icon or QUESTION_MARK)
    cell.level:SetText(pet.level and tostring(pet.level) or "")
    cell.dead:SetShown(pet.dead == true)
end

local function RefreshTarget()
    local header = host.target
    header.name:SetText(target and (TargetName() or "Unknown target") or "No Target")
    header.portrait:SetShown(target ~= nil)
    if not target then header.portrait:SetTexture(nil)
    elseif target.portrait ~= true then header.portrait:SetTexture(Number(Field(target, "icon")) or QUESTION_MARK) end
    local enemies, shown = target and KnownEnemies() or {}, 0
    for index, cell in ipairs(header.enemies) do
        local pet = enemies[index]
        if not pet or not pet.icon then pet = nil else shown = index end
        PaintCell(cell, pet)
    end
    local teams = target and TargetTeams() or {}
    local selected = SelectedAlly(teams)
    header.allies:SetShown(selected ~= nil)
    header.load:SetShown(selected ~= nil)
    header.smallSave:SetShown(selected ~= nil)
    header.save:SetShown(target ~= nil and not selected)
    header.previous:SetShown(#teams > 1)
    header.next:SetShown(#teams > 1)
    header.clear:SetShown(target ~= nil)
    local compact = selected and shown > 0
    header.clear:ClearAllPoints()
    header.clear:SetPoint("TOPRIGHT", header, "TOPRIGHT", compact and -99 or -4, -3)
    local width = compact and 150 or selected and 214 or 240
    header.name:SetWidth(width)
    header.underline:SetWidth(width + 8)
    if not selected then return end
    header.load:SetSize(68, compact and 24 or 34)
    header.load:ClearAllPoints()
    if compact then header.load:SetPoint("TOPRIGHT", header, "TOPRIGHT", -3, -3)
    else header.load:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -8, 6) end
    header.smallSave:ClearAllPoints()
    header.smallSave:SetPoint("TOPRIGHT", header, "TOPRIGHT", compact and -73 or -24, -3)
    header.allies:ClearAllPoints()
    header.allies:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", compact and 75 + shown * 29 or 70, 3)
    header.previous:SetEnabled(selected > 1)
    header.next:SetEnabled(selected < #teams)
    header.allies.teamName = teams[selected].name
    for index, cell in ipairs(header.allies.cells) do
        local pet = TeamPet(teams[selected], index)
        PaintCell(cell, pet)
        cell.icon:SetDesaturated(not pet.owned)
    end
end

function Loadout.Refresh()
    if not host or not host:IsVisible() or Read(InCombatLockdown) ~= false then return end
    Loadout.flyout:Hide()
    RefreshTarget()
    local team = loadedStore and BattleBuddyTeams.GetTeam(loadedStore, loadedID)
    host.team.name:SetText(team and team.name or "Battle Pet Slots")
    host.team.favorite:SetShown(team ~= nil and team.favorite == true)
    local script = BattleBuddyScript and BattleBuddyScript.ActiveScript()
    host.team.script.hasScript = type(script) == "string" and script:match("%S") ~= nil
    host.team.script.hasDraft = team ~= nil and team.scriptDraft ~= nil
    host.team.script.icon:SetDesaturated(not host.team.script.hasScript and not host.team.script.hasDraft)
    for index, slot in ipairs(Loadout.slots) do
        local pet = Pet(index)
        slot.petID = pet.id
        slot.name:SetText(pet.custom or pet.name or (pet.id and "Unknown pet" or "Empty slot"))
        slot.species:SetText(pet.custom and pet.name or "")
        slot.icon:SetTexture(pet.icon)
        local color = rarityColors[pet.rarity] or { 1, 0.82, 0 }
        slot.border:SetVertexColor(unpack(color))
        slot.name:SetTextColor(unpack(color))
        slot.level:SetText(pet.level and tostring(pet.level) or "")
        slot.levelBack:SetShown(pet.level ~= nil)
        slot.breed:SetText("")
        slot.favorite:SetShown(pet.favorite == true)
        slot.dead:SetShown(pet.health == 0)
        local leveling, ignored = kept[index] == 0, kept[index] == "ignored"
        slot.leveling:SetShown(leveling)
        slot.ignored:SetShown(ignored)
        slot.back:SetVertexColor(leveling and 0.5 or 1, leveling and 0.75 or ignored and 0.5 or 1, ignored and 0.5 or 1)
        local health = ""
        if pet.health and pet.maximum and pet.maximum > 0 then
            health = pet.health == 0 and "Dead" or pet.health >= pet.maximum and tostring(pet.maximum)
                or (math.floor(pet.health / pet.maximum * 100) .. "%")
        end
        slot.healthText:SetText(health)
        Fill(slot.health, pet.health, pet.maximum)
        slot.xp:SetShown(pet.level ~= nil and pet.level < 25)
        Fill(slot.xp, pet.xp, pet.maxXP)
        local family = pet.family and families[pet.family]
        slot.family:SetTexture(family and ("Interface\\PetBattles\\PetIcon-" .. family) or nil)
        slot.model:SetShown(pet.display ~= nil)
        if pet.display ~= slot.display then
            slot.model:ClearModel()
            if pet.display then slot.model:SetDisplayInfo(pet.display) end
            slot.display = pet.display
        end
        local reason = LockReason(index)
        slot.lock:SetShown(reason ~= nil)
        slot.lock.text:SetText(reason or "")
        slot.abilityBar:SetShown(not pet.locked)
        for tier, button in ipairs(slot.abilities) do
            local id, required
            for _, position in ipairs({ tier, tier + 3 }) do
                local candidate = Number(Field(pet.abilities, position))
                if candidate and candidate == pet.selected[tier] then
                    id, required = candidate, Number(Field(pet.levels, position))
                end
            end
            Ability(button, pet, id, required, false)
        end
    end
end

local function PetCell(parent, x, y)
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetSize(28, 40)
    cell:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    cell:EnableMouse(true)
    cell.icon = Texture(cell, 28, 28, "TOP", 0, 0)
    cell.dead = Texture(cell, 28, 28, "TOP", 0, 0, "OVERLAY")
    cell.dead:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    cell.level = Label(cell, "GameFontHighlightSmall", "BOTTOM", 0, 0)
    return cell
end

local function Pager(header, direction, y, offset)
    local button = Button(header, 20, 20, "BOTTOMLEFT", 0, 0)
    button:ClearAllPoints()
    button:SetPoint("BOTTOMLEFT", header.allies, "BOTTOMRIGHT", 2, y)
    button:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. direction .. "Page-Up")
    button:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. direction .. "Page-Disabled")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    button:SetScript("OnClick", function() CycleAlly(offset) end)
    Tooltip(button, direction == "Prev" and "Previous team" or "Next team")
    return button
end

function Loadout.Mount(frame)
    if host or Read(InCombatLockdown) ~= false then return end
    host = frame
    for _, key in ipairs({ "target", "team", "loadout" }) do if host[key].label then host[key].label:Hide() end end
    local header = host.target
    header.name = Label(header, "GameFontHighlight", "TOPLEFT", 8, -8)
    header.name:SetWidth(240)
    header.name:SetJustifyH("LEFT")
    header.underline = Texture(header, 248, 3, "TOPLEFT", 8, -22)
    header.underline:SetAtlas("_UI-Frame-InnerTopTile")
    header.portrait = Texture(header, 44, 44, "BOTTOMLEFT", 4, 3)
    header.clear = Button(header, 18, 18, "TOPRIGHT", -4, -3)
    header.clear:SetNormalTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
    header.clear:SetScript("OnClick", function() Loadout.SetTarget(nil) end)
    Tooltip(header.clear, "Clear target")
    header.save = Button(header, 68, 34, "BOTTOMRIGHT", -8, 6, "UIPanelButtonTemplate")
    header.save:SetText("Save")
    header.save:SetScript("OnClick", Loadout.SaveTarget)
    Tooltip(header.save, "Save the pets in the slots as a team for this target")
    header.load = Button(header, 68, 34, "BOTTOMRIGHT", -8, 6, "UIPanelButtonTemplate")
    header.load:SetText("Load")
    header.load:SetScript("OnClick", LoadAlly)
    Tooltip(header.load, function() return "Load " .. (header.allies.teamName or "this team") end)
    header.smallSave = Button(header, 24, 24, "TOPRIGHT", -24, -3)
    header.smallSave:SetNormalTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
    header.smallSave:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    header.smallSave:SetScript("OnClick", Loadout.SaveTarget)
    Tooltip(header.smallSave, "Save the pets in the slots as another team for this target")
    header.enemies = {}
    for i = 1, 3 do
        local enemy = PetCell(header, 52 + (i - 1) * 29, 5)
        Tooltip(enemy, function() return enemy.petName or "Unknown pet" end)
        header.enemies[i] = enemy
    end
    header.allies = CreateFrame("Frame", nil, header)
    header.allies:SetSize(90, 44)
    header.allies.cells = {}
    for i = 1, 3 do
        local ally = PetCell(header.allies, (i - 1) * 29, 2)
        Tooltip(ally, function() return (header.allies.teamName or "") .. "\n" .. (ally.petName or "Unknown pet") end)
        header.allies.cells[i] = ally
    end
    header.previous = Pager(header, "Prev", 22, -1)
    header.next = Pager(header, "Next", 1, 1)
    host.team.back = Texture(host.team, 280, 26, "CENTER", 0, 0, "BACKGROUND")
    host.team.back:SetTexture("Interface\\PetBattles\\_PetJournalHorizTile")
    host.team.name = Label(host.team, "GameFontNormal", "LEFT", 8, 0)
    host.team.name:SetWidth(238)
    host.team.button = Button(host.team, 250, 26, "LEFT", 0, 0)
    host.team.button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    host.team.button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    host.team.button:SetScript("OnClick", function(self, button)
        if not loadedID then return end
        if Read(InCombatLockdown) ~= false then return Report("Teams cannot be changed in combat.") end
        if button ~= "RightButton" then BattleBuddyTeamsPanel.Load(loadedID); return end
        BattleBuddyTeamMenus.Team(self, loadedStore, loadedID, { refresh = BattleBuddyTeamsPanel.Refresh,
            load = BattleBuddyTeamsPanel.Load, loadedTeamID = loadedID, unload = function()
                BattleBuddyScript.SetLoadedTeam(nil, nil)
                return true
            end })
    end)
    Tooltip(host.team.button, function()
        return loadedID and host.team.name:GetText() .. "\nClick to load again, right-click for the team menu"
            or "No saved team is loaded"
    end)
    host.team.favorite = Texture(host.team.button, 20, 20, "TOPLEFT", 0, 0, "OVERLAY")
    host.team.favorite:SetAtlas("PetJournal-FavoritesIcon")
    host.team.script = Button(host.team, 24, 24, "RIGHT", -2, 0)
    host.team.script.icon = Texture(host.team.script, 20, 20, "CENTER", 0, 0)
    host.team.script.icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    host.team.script:SetScript("OnClick", function()
        if loadedID then OpenSaveTeam("save", { store = loadedStore, teamID = loadedID, tab = "script" }) end
    end)
    Tooltip(host.team.script, function()
        return not loadedID and "No saved team is loaded"
            or host.team.script.hasDraft and "This script is a draft with errors. Click to edit it."
            or host.team.script.hasScript and "Edit this team's script" or "Add a script to this team"
    end)
    Loadout.message = Label(host.loadout, "GameFontHighlightSmall", "BOTTOM", 0, 0)
    Loadout.message:SetWidth(276)
    Loadout.message:SetWordWrap(true)
    Loadout.slots = {}
    for i = 1, 3 do
        local slot = Button(host.loadout, 280, 137, "TOPLEFT", 0, -(i - 1) * 139, "InsetFrameTemplate")
        Loadout.slots[i] = slot
        slot.back = Texture(slot, 276, 133, "CENTER", 0, 0, "BACKGROUND")
        slot.back:SetAtlas("PetJournal-BattleSlot-Active")
        slot.family = Texture(slot, 77, 77, "TOPRIGHT", -4, -4, "BACKGROUND")
        slot.family:SetAlpha(0.6)
        slot.family:SetTexCoord(0.05, 0.9, 0, 0.425)
        slot.pet = Button(slot, 46, 46, "TOPLEFT", 15, -18)
        slot.icon = Texture(slot.pet, 42, 42, "CENTER", 0, 0)
        slot.border = Texture(slot.pet, 46, 46, "CENTER", 0, 0, "OVERLAY")
        slot.border:SetTexture("Interface\\Common\\WhiteIconFrame")
        slot.levelBack = Texture(slot.pet, 21, 21, "BOTTOMRIGHT", 6, -6, "OVERLAY")
        slot.levelBack:SetAtlas("PetJournal-LevelBubble")
        slot.level = Label(slot.pet, "GameFontNormalSmall", "CENTER", 0, 0)
        slot.level:ClearAllPoints()
        slot.level:SetPoint("CENTER", slot.levelBack, "CENTER", 0, 0)
        slot.favorite = Texture(slot.pet, 20, 20, "TOPLEFT", -3, 3, "OVERLAY")
        slot.favorite:SetAtlas("PetJournal-FavoritesIcon")
        slot.dead = Texture(slot.pet, 42, 42, "CENTER", 0, 0, "OVERLAY")
        slot.dead:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
        slot.glow = Texture(slot.pet, 56, 56, "CENTER", 0, 0, "OVERLAY")
        slot.glow:SetTexture("Interface\\Buttons\\CheckButtonGlow")
        slot.glow:SetBlendMode("ADD")
        slot.glow:Hide()
        Animate(slot.glow, 0.25, 1, 0.9, "BOUNCE")
        slot.flash = Texture(slot, 276, 133, "CENTER", 0, 0, "OVERLAY")
        slot.flash:SetColorTexture(1, 0.82, 0)
        slot.flash:SetBlendMode("ADD")
        slot.flash:SetAlpha(0)
        Animate(slot.flash, 0.35, 0, 0.5)
        slot.leveling = Texture(slot.pet, 19, 19, "TOPRIGHT", -1, -1, "OVERLAY")
        slot.leveling:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
        slot.ignored = Texture(slot.pet, 19, 19, "TOPRIGHT", -1, -1, "OVERLAY")
        slot.ignored:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
        slot.name = Label(slot, "GameFontNormal", "TOPLEFT", 70, -21)
        slot.name:SetWidth(194)
        slot.name:SetJustifyH("LEFT")
        slot.species = Label(slot, "GameFontHighlightSmall", "TOPLEFT", 70, -36)
        slot.species:SetWidth(194)
        slot.species:SetJustifyH("LEFT")
        slot.breed = Label(slot, "GameFontHighlightSmall", "TOPRIGHT", -14, -56)
        slot.health = Bar(slot, 60, "BOTTOMLEFT", 14, 26, 0.1, 0.9, 0.1)
        slot.healthText = Label(slot, "GameFontHighlightSmall", "BOTTOMLEFT", 30, 38)
        slot.heart = Texture(slot, 12, 12, "BOTTOMLEFT", 14, 38)
        slot.heart:SetTexture("Interface\\PetBattles\\PetBattle-StatIcons")
        slot.heart:SetTexCoord(0.5, 1, 0.5, 1)
        slot.xp = Bar(slot, 252, "BOTTOM", 0, 7, 0.18, 0.54, 0.9)
        slot.model = CreateFrame("PlayerModel", nil, slot)
        slot.model:SetSize(88, 100)
        slot.model:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
        slot.model:EnableMouse(false)
        slot.shadow = Texture(slot, 69, 42, "BOTTOMRIGHT", 4, 8, "BACKGROUND")
        slot.shadow:SetAtlas("PetJournal-BattleSlot-Shadow")
        slot.abilityBar = CreateFrame("Frame", nil, slot)
        slot.abilityBar:SetSize(112, 36)
        slot.abilityBar:SetPoint("BOTTOM", slot, "BOTTOM", 0, 24)
        slot.abilities = {}
        for tier = 1, 3 do
            local button = AbilityButton(slot.abilityBar, "LEFT", 2 + (tier - 1) * 38, 0)
            slot.abilities[tier] = button
            button:SetScript("OnClick", function() OpenFlyout(i, tier, button) end)
        end
        slot.lock = CreateFrame("Frame", nil, slot)
        slot.lock:SetAllPoints()
        slot.lock.back = Texture(slot.lock, 280, 137, "CENTER", 0, 0)
        slot.lock.back:SetColorTexture(0, 0, 0, 0.5)
        slot.lock.icon = Texture(slot.lock, 32, 32, "CENTER", 0, 8)
        slot.lock.icon:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
        slot.lock.text = Label(slot.lock, "GameFontHighlightSmall", "BOTTOM", 0, 22)
        slot.lock.text:SetWidth(260)
        slot.lock.text:SetWordWrap(true)
        for _, surface in ipairs({ slot, slot.pet }) do
            surface:SetScript("OnReceiveDrag", function() CursorDrop(i) end)
            surface:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            surface:SetScript("OnClick", function(self, button)
                if button == "RightButton" then SlotMenu(self, i)
                elseif Read(GetCursorInfo) == nil and self == slot.pet then PickUp(i)
                else CursorDrop(i) end
            end)
            surface:RegisterForDrag("LeftButton")
            surface:SetScript("OnDragStart", function() PickUp(i) end)
        end
    end
    Loadout.flyout = CreateFrame("Frame", nil, host.loadout, "BackdropTemplate")
    local flyout = Loadout.flyout
    flyout:SetSize(44, 81)
    flyout:SetFrameStrata("DIALOG")
    flyout:EnableMouse(true)
    flyout:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8 })
    flyout:SetBackdropColor(0.08, 0.06, 0.04, 1)
    flyout.arrow = Texture(flyout, 24, 24, "BOTTOM", 0, -18)
    flyout.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    flyout.alternatives = {}
    for i = 1, 2 do
        local button = AbilityButton(flyout, i == 1 and "TOP" or "BOTTOM", 0, i == 1 and -6 or 6)
        flyout.alternatives[i] = button
        button:SetScript("OnClick", function() Loadout.ChooseAbility(flyout.slot, flyout.tier, button.abilityID) end)
    end
    host:HookScript("OnShow", Loadout.Refresh)
    flyout:SetScript("OnHide", function()
        if not PetJournal_HideAbilityTooltip then return end
        for _, button in ipairs(flyout.alternatives) do PetJournal_HideAbilityTooltip(button) end
    end)
    host:HookScript("OnHide", function() flyout:Hide() end)
    ObserveTarget()
    Loadout.Refresh()
end

--- Loads the team of the last session again if its pets are still in the slots. Changes no slot.
function Loadout.Restore()
    if Loadout.restored or type(BattleBuddyDB) ~= "table" then return end
    local id = BattleBuddyDB.loadedTeam
    if loadedID or type(id) ~= "string" then Loadout.restored = true; return end
    local ready = false
    for slot = 1, 3 do ready = ready or Pet(slot).species ~= nil end
    if not ready then return end
    Loadout.restored = true
    local team = BattleBuddyTeams.GetTeam(BattleBuddyDB, id)
    if team and BattleBuddySaveTeamDialog.InSlots(team, true) then BattleBuddyScript.SetLoadedTeam(BattleBuddyDB, id)
    else BattleBuddyDB.loadedTeam = nil end
end

local function RegisterDev()
    if registeredDev or not BattleBuddyDev then return end
    BattleBuddyDev.RegisterView("window-loadout", function()
        if Read(InCombatLockdown) ~= false or not SetCollectionsJournalShown then return false end
        SetCollectionsJournalShown(true, COLLECTIONS_JOURNAL_TAB_INDEX_PETS)
        return BattleBuddyWindow.Show()
    end, function() BattleBuddyWindow.Hide() end, function() return BattleBuddyWindow.IsActive() end)
    registeredDev = true
end

if hooksecurefunc and BattleBuddyScript then
    hooksecurefunc(BattleBuddyScript, "SetLoadedTeam", function(store, id)
        if store == nil and id == nil then
            loadedStore, loadedID, kept = nil, nil, {}
        elseif type(store) == "table" and type(id) == "string" then
            local team = BattleBuddyTeams.GetTeam(store, id)
            if not team then return end
            loadedStore, loadedID, kept = store, id, {}
            for i = 1, 3 do
                local pet = team.pets[i] or "empty"
                if pet == 0 or type(pet) == "string" and not pet:match("^BattlePet%-") then kept[i] = pet end
            end
        end
        Loadout.Refresh()
    end)
end

if CreateFrame then
    Loadout.events = CreateFrame("Frame")
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_TARGET_CHANGED",
        "PET_JOURNAL_LIST_UPDATE", "PET_JOURNAL_PET_DELETED", "PET_JOURNAL_PETS_HEALED", "PET_BATTLE_LEVEL_CHANGED",
        "COMPANION_UPDATE", "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE", "PET_BATTLE_QUEUE_STATUS",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED" }) do Loadout.events:RegisterEvent(event) end
    Loadout.events:SetScript("OnEvent", function(_, event)
        if event == "CURSOR_CHANGED" then return ShowGlow() end
        if event == "PLAYER_ENTERING_WORLD" then inWorld = true end
        if event == "PLAYER_LEAVING_WORLD" then inWorld = false end
        if event == "PLAYER_TARGET_CHANGED" then ObserveTarget() end
        if inWorld then Loadout.Restore() end
        RegisterDev()
        if not host and BattleBuddyWindow and BattleBuddyWindow.frame then Loadout.Mount(BattleBuddyWindow.frame) end
        Loadout.Refresh()
    end)
    RegisterDev()
end
