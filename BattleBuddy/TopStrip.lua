BattleBuddyTopStrip = {}

local Strip = BattleBuddyTopStrip
local Theme, Loadout, Compatibility = BattleBuddyTheme, BattleBuddyLoadout, BattleBuddyCompatibility
local Public, Field, Read = Compatibility.PublicValueOfType, Compatibility.ReadField, Loadout.Call
local REVIVE, BANDAGE = 125439, 86143
local frame, target

local function InCombat() return Read(InCombatLockdown) ~= false end

local function TargetKey()
    if Public(Field(target, "state"), "string") == "ambiguous" then return end
    local key = Field(target, "key")
    return Public(key, "number") or Public(key, "string") or Public(Field(target, "npcID"), "number")
end

local function TargetName() return Public(Field(target, "name"), "string") end

local function TargetTeams()
    local key, name = TargetKey(), TargetName()
    if not key or not BattleBuddyDB or not BattleBuddyDB.targetsByID then return {} end
    local teams = BattleBuddyTeams.ListByTarget(BattleBuddyDB, key)
    if #teams == 0 and name then teams = BattleBuddyTeams.ListByTarget(BattleBuddyDB, { name = name }) end
    return teams
end

local function LoadedIndex(teams)
    local _, store, id = Loadout.Loaded()
    for index, team in ipairs(teams) do
        if store == BattleBuddyDB and team.teamID == id then return index end
    end
end

local function SpeciesPet(species)
    local name, icon, family = Read(C_PetJournal and C_PetJournal.GetPetInfoBySpeciesID, species)
    return { name = Public(name, "string"), icon = Public(icon, "number") or Public(icon, "string"), family = Public(family, "number") }
end

local function KnownEnemies()
    local given, enemies = Public(Field(target, "enemies"), "table"), {}
    if given then
        for index = 1, 3 do
            local pet = Field(given, index)
            local icon = Field(pet, "icon")
            enemies[index] = { name = Public(Field(pet, "name"), "string"), icon = Public(icon, "number") or Public(icon, "string"),
                family = Public(Field(pet, "family"), "number") }
        end
        return enemies
    end
    local npcID = TargetKey() and Public(Field(target, "npcID"), "number")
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

--- Saves the pets in the slots as a new team for the target.
function Strip.SaveTarget()
    if not target then return end
    local key, name = TargetKey(), TargetName()
    local base = name or key and ("NPC " .. key) or "New Team"
    local draft = { name = base, targets = { key }, targetNames = key and { [key] = base } or {} }
    local count = 1
    while BattleBuddyTeams.FindByName(BattleBuddyDB, draft.name) do
        count = count + 1
        draft.name = base .. " (" .. count .. ")"
    end
    draft.pets, draft.tags = Loadout.Draft()
    return Loadout.OpenSaveTeam("saveAs", { store = BattleBuddyDB, draft = draft })
end

function Strip.SetTarget(value)
    target = Public(value, "table")
    Strip.Refresh()
end

local function ObserveTarget()
    if Read(UnitExists, "target") ~= true or Read(UnitIsPlayer, "target") ~= false then return end
    local guid = Public(Read(UnitGUID, "target"), "string")
    if guid and not guid:match("^Creature%-") and not guid:match("^Vehicle%-") then return end
    target = BattleBuddyTargetDetection.ForUnit("target")
end

local function TeamsMenu(_, root)
    local teams = TargetTeams()
    if #teams > 0 then
        root:CreateTitle("Teams for " .. (TargetName() or "this target"))
        for _, team in ipairs(teams) do
            root:CreateRadio(team.name, function()
                local _, store, id = Loadout.Loaded()
                return store == BattleBuddyDB and id == team.teamID
            end, function()
                Loadout.RequestLoad(team.teamID)
                return MenuResponse and MenuResponse.CloseAll
            end)
        end
        root:CreateDivider()
        root:CreateButton("Save the slots as another team", Strip.SaveTarget)
    end
    root:CreateButton("Clear target", function() Strip.SetTarget(nil) end)
end

local function Queued()
    local state = Read(C_PetBattles and C_PetBattles.GetPVPMatchmakingInfo)
    return state == "queued" or state == "proposal" or state == "suspended"
end

local function Describe(teams, loaded)
    if #teams == 0 then return "No team saved for this target" end
    if #teams == 1 then return "Saved for this target" end
    if loaded and loaded > 1 then return ("One of %d teams saved"):format(#teams) end
    return ("Preferred team, %d more saved"):format(#teams - 1)
end

local function PaintEnemies()
    local enemies = target and KnownEnemies() or {}
    for index, cell in ipairs(frame.enemies) do
        local pet = enemies[index]
        cell:SetShown(pet ~= nil and pet.icon ~= nil)
        cell.petName = pet and pet.name
        cell.texture:SetTexture(pet and pet.icon)
        local family = pet and Theme.FamilyIcon(pet.family)
        cell.badge:SetShown(family ~= nil)
        cell.badge.icon:SetTexture(family)
    end
end

local function PaintRevive()
    local cooldown = Read(C_Spell and C_Spell.GetSpellCooldown, REVIVE)
    local start, duration = Public(Field(cooldown, "startTime"), "number"), Public(Field(cooldown, "duration"), "number")
    frame.revive.cooldown:Clear()
    if start and duration and duration > 0 then frame.revive.cooldown:SetCooldown(start, duration) end
end

function Strip.Refresh()
    if not frame or not frame:IsVisible() or InCombat() then return end
    frame.name:SetText(target and (TargetName() or "Unknown target") or "No target")
    frame.subtitle:SetText(target and "Current target" or "Target a pet trainer")
    PaintEnemies()
    local teams = target and TargetTeams() or {}
    local loaded = LoadedIndex(teams)
    local team = teams[loaded or 1]
    local pending = team ~= nil and not loaded
    frame.rule:SetShown(target ~= nil)
    frame.team:SetShown(target ~= nil)
    frame.detail:SetShown(target ~= nil)
    frame.team:SetText(team and team.name or "No team yet")
    frame.detail:SetText(Describe(teams, loaded))
    frame.load.teamID = team and team.teamID
    frame.load:SetShown(pending)
    frame.loaded:SetShown(loaded ~= nil)
    frame.save:SetShown(target ~= nil and not team)
    frame.more:SetShown(target ~= nil)
    frame.findBattle:SetText(Queued() and "Leave queue" or "Find battle")
    frame.findBattle:SetPrimary(not pending)
    PaintRevive()
end

local function Enemy(index)
    local cell = Theme.Icon(frame, 30, 1)
    cell:SetPoint("TOPLEFT", 156 + (index - 1) * 44, -4)
    Theme.Paint(cell.rim, { 0.75, 0.25, 0.2 })
    cell:EnableMouse(true)
    Theme.Tooltip(cell, function() return cell.petName or "Unknown pet" end, "ANCHOR_BOTTOMRIGHT")
    cell.badge = CreateFrame("Frame", nil, cell)
    cell.badge:SetSize(16, 16)
    cell.badge:SetPoint("BOTTOMRIGHT", 6, -3)
    cell.badge:SetFrameLevel(cell:GetFrameLevel() + 2)
    cell.badge.icon = cell.badge:CreateTexture(nil, "ARTWORK")
    cell.badge.icon:SetAllPoints()
    return cell
end

local function Revive()
    local button = Theme.Button(frame, "Revive", 88, 28, "Interface\\Icons\\spell_misc_petheal", "SecureActionButtonTemplate")
    button:SetPoint("TOPLEFT", 768, -4)
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("*type1", "spell")
    button:SetAttribute("*spell1", REVIVE)
    button:SetAttribute("*type2", "item")
    button:SetAttribute("*item2", "item:" .. BANDAGE)
    button.cooldown = CreateFrame("Cooldown", nil, button.face, "CooldownFrameTemplate")
    button.cooldown:SetAllPoints(button.icon)
    Theme.Tooltip(button, function()
        local count = Public(Read(C_Item and C_Item.GetItemCount, BANDAGE), "number") or 0
        return "Heal and revive your pets", "Left-click: Revive Battle Pets\nRight-click: Battle Pet Bandage ("
            .. count .. " in your bags)"
    end, "ANCHOR_BOTTOMRIGHT")
    return button
end

function Strip.Mount(parent)
    frame = CreateFrame("Frame", nil, parent)
    Strip.frame = frame
    frame:SetSize(984, 38)
    local sign = frame:CreateTexture(nil, "ARTWORK")
    sign:SetSize(20, 20)
    sign:SetPoint("TOPLEFT", 8, -8)
    sign:SetTexture("Interface\\MINIMAP\\TRACKING\\Target")
    frame.name = Theme.Text(frame, "GameFontNormal", nil, 116)
    frame.name:SetPoint("TOPLEFT", 34, -4)
    frame.subtitle = Theme.Text(frame, "GameFontHighlightSmall", "muted", 116)
    frame.subtitle:SetPoint("TOPLEFT", 34, -20)
    frame.enemies = {}
    for index = 1, 3 do frame.enemies[index] = Enemy(index) end
    frame.rule = frame:CreateTexture(nil, "ARTWORK")
    frame.rule:SetSize(1, 28)
    frame.rule:SetPoint("TOPLEFT", 292, -5)
    Theme.Paint(frame.rule, "line")
    frame.team = Theme.Text(frame, "GameFontNormal", "text", 156)
    frame.team:SetPoint("TOPLEFT", 304, -4)
    frame.detail = Theme.Text(frame, "GameFontHighlightSmall", "muted", 156)
    frame.detail:SetPoint("TOPLEFT", 304, -20)
    frame.load = Theme.Button(frame, "Load", 76, 28)
    frame.load:SetPoint("TOPLEFT", 466, -4)
    frame.load:SetPrimary(true)
    frame.load:SetScript("OnClick", function(self) Loadout.RequestLoad(self.teamID) end)
    frame.save = Theme.Button(frame, "Save team", 84, 28)
    frame.save:SetPoint("TOPRIGHT", frame, "TOPLEFT", 542, -4)
    frame.save:SetScript("OnClick", Strip.SaveTarget)
    Theme.Tooltip(frame.save, function() return "Save the pets in the slots as a team for this target" end, "ANCHOR_BOTTOMRIGHT")
    frame.loaded = CreateFrame("Frame", nil, frame)
    frame.loaded:SetSize(70, 28)
    frame.loaded:SetPoint("TOPLEFT", 472, -4)
    local check = frame.loaded:CreateTexture(nil, "ARTWORK")
    check:SetSize(16, 16)
    check:SetPoint("LEFT", 0, 0)
    check:SetAtlas("common-icon-checkmark")
    local text = Theme.Text(frame.loaded, "GameFontHighlight", "good")
    text:SetPoint("LEFT", check, "RIGHT", 4, 0)
    text:SetText("Loaded")
    frame.more = Theme.SignButton(frame, "common-dropdown-icon-next", 12, 26, 28, true, TeamsMenu)
    frame.more:SetPoint("TOPLEFT", 548, -4)
    frame.revive = Revive()
    frame.findBattle = Theme.Button(frame, "Find battle", 118, 28, "Interface\\Icons\\tracking_wildpet")
    frame.findBattle:SetPoint("TOPLEFT", 862, -4)
    frame.findBattle:SetScript("OnClick", function()
        if InCombat() or not C_PetBattles then return end
        if Queued() then Read(C_PetBattles.StopPVPMatchmaking) else Read(C_PetBattles.StartPVPMatchmaking) end
        Strip.Refresh()
    end)
    frame:SetScript("OnShow", Strip.Refresh)
    ObserveTarget()
    return frame
end

if CreateFrame then
    Strip.events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PET_BATTLE_QUEUE_STATUS",
        "PLAYER_REGEN_ENABLED", "SPELL_UPDATE_COOLDOWN" }) do
        Strip.events:RegisterEvent(event)
    end
    Strip.events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_TARGET_CHANGED" then ObserveTarget() end
        if event ~= "SPELL_UPDATE_COOLDOWN" then return Strip.Refresh() end
        if frame and frame:IsVisible() then PaintRevive() end
    end)
end
