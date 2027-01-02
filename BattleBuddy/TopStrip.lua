BattleBuddyTopStrip = {}

local Strip = BattleBuddyTopStrip
local Theme, Loadout, Compatibility = BattleBuddyTheme, BattleBuddyLoadout, BattleBuddyCompatibility
local Public, Field, Read = Compatibility.PublicValueOfType, Compatibility.ReadField, Loadout.Call
local REVIVE = 125439
-- Battle Pet Bandage, Tidespray Pet Bandage, Little Buddy Biscuits.
local HEALING = { 86143, 158383, 223970 }
local LEVELING, UNKNOWN = "Interface\\Icons\\INV_Pet_BattlePetTraining", "Interface\\Icons\\INV_Misc_QuestionMark"
local frame, target, observed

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

function Strip.TeamPet(team, slot)
    local id, tag = team.pets[slot], (team.tags or {})[slot] or {}
    if type(id) == "string" and id:match("^BattlePet%-") then
        local species, custom, _, _, _, _, _, name, icon = Read(C_PetJournal and C_PetJournal.GetPetInfoByPetID, id)
        if Public(species, "number") then
            return { name = Public(custom, "string") or Public(name, "string"), icon = Public(icon, "number") or Public(icon, "string") }
        end
    end
    local species = tag.speciesID or type(id) == "number" and id > 0 and id
    if species then return SpeciesPet(species) end
    if id == 0 then return { name = "Leveling pet", icon = LEVELING } end
    if id == "ignored" then return { name = "Ignored slot" } end
    if type(id) == "string" and id:match("^random:") then return { name = "Random pet", icon = "Interface\\Icons\\INV_Misc_Dice_01" } end
    return { name = "Empty slot" }
end

--- Saves the pets in the slots as a new team for the target.
function Strip.SaveTarget()
    if not target then return end
    -- The strip remembers the last creature, but a passer-by is no reason to name a team after it.
    if observed and Read(UnitExists, "target") ~= true then return end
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
    target, observed = Public(value, "table"), false
    Strip.Refresh()
end

local function ObserveTarget()
    if Read(UnitExists, "target") ~= true or Read(UnitIsPlayer, "target") ~= false then return end
    local guid = Public(Read(UnitGUID, "target"), "string")
    if guid and not guid:match("^Creature%-") and not guid:match("^Vehicle%-") then return end
    target, observed = BattleBuddyTargetDetection.ForUnit("target"), true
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
    end
    root:CreateButton("Clear target", function() Strip.SetTarget(nil) end)
end

local function Queued()
    local state = Read(C_PetBattles and C_PetBattles.GetPVPMatchmakingInfo)
    return state == "queued" or state == "proposal" or state == "suspended"
end

function Strip.HealingItem()
    for _, id in ipairs(HEALING) do
        local count = Public(Read(C_Item and C_Item.GetItemCount, id), "number") or 0
        if count > 0 then return id, count end
    end
end

--- Until Revive Battle Pets is ready.
function Strip.ReviveSeconds()
    local cooldown = Read(C_Spell and C_Spell.GetSpellCooldown, REVIVE)
    local start, duration = Public(Field(cooldown, "startTime"), "number"), Public(Field(cooldown, "duration"), "number")
    -- Every spell reports the short global cooldown too.
    if not start or not duration or duration <= 2 then return 0 end
    return math.max(0, math.ceil(start + duration - GetTime()))
end

function Strip.PaintRevive(button)
    local left = Strip.ReviveSeconds()
    button:SetText(left > 0 and ("%d:%02d"):format(math.floor(left / 60), left % 60) or "Revive")
    button.icon:SetDesaturated(left > 0)
    if left > 0 and not button.ticking and C_Timer then
        button.ticking = true
        C_Timer.After(1, function()
            button.ticking = false
            if button:IsVisible() then Strip.PaintRevive(button) end
        end)
    end
    if InCombat() then return end
    local id, count = Strip.HealingItem()
    button:SetWidth(id and 74 or 112)
    button:SetAttribute("*item2", id and "item:" .. id or nil)
    button.item:SetAttribute("*item1", id and "item:" .. id or nil)
    button.item:SetShown(id ~= nil)
    button.item.icon:SetTexture(id and Read(C_Item and C_Item.GetItemIconByID, id) or UNKNOWN)
    button.item.count:SetText(id and count or "")
end

function Strip.Refresh()
    if not frame or not frame:IsVisible() or InCombat() then return end
    frame.hint:SetShown(target == nil)
    frame.label:SetShown(target ~= nil)
    frame.name:SetShown(target ~= nil)
    frame.name:SetText(TargetName() or "Unknown target")
    local teams = target and TargetTeams() or {}
    local loaded = LoadedIndex(teams)
    local team = teams[loaded or 1]
    local pending = team ~= nil and not loaded
    frame.arrow:SetShown(target ~= nil)
    frame.team:SetShown(target ~= nil)
    frame.detail:SetShown(target ~= nil)
    frame.team:SetText(team and team.name or "No team saved yet")
    for slot, cell in ipairs(frame.pets) do
        local pet = team and Strip.TeamPet(team, slot)
        cell:SetShown(pet ~= nil)
        cell.petName = pet and pet.name
        cell.texture:SetTexture(pet and (pet.icon or UNKNOWN))
    end
    frame.detail:SetPoint("TOPLEFT", team and 376 or 288, -5)
    frame.team:SetPoint("TOPLEFT", team and 376 or 288, -18)
    frame.more.others = #teams - 1
    frame.load.teamID = team and team.teamID
    frame.load:SetShown(pending)
    frame.again.teamID = team and team.teamID
    frame.again:SetShown(loaded ~= nil)
    frame.again:SetText(BattleBuddyRepeat.IsActive() and "Stop" or "Repeat")
    frame.more:SetShown(target ~= nil)
    frame.findBattle:SetText(Queued() and "Leave queue" or "Find battle")
    frame.pending = pending
    Strip.PaintXP()
    Strip.PaintRevive(frame.revive)
end

--- Only one button is gold: Load, then a missing buff, then Find battle.
function Strip.PaintXP()
    if not frame or not frame:IsVisible() or InCombat() then return end
    local missing = BattleBuddyXPBuffs.Refresh(frame.pending)
    frame.findBattle:SetPrimary(not frame.pending and not missing)
end

local function HealingItemsText()
    local lines = {}
    for _, id in ipairs(HEALING) do
        local count = Public(Read(C_Item and C_Item.GetItemCount, id), "number") or 0
        if count > 0 then
            lines[#lines + 1] = (Public(Read(C_Item.GetItemNameByID, id), "string") or "Healing item") .. " x" .. count
        end
    end
    return table.concat(lines, "\n")
end

--- Revive Battle Pets, with the first healing item from the bags beside it.
function Strip.ReviveButton(parent)
    local button = Theme.Button(parent, "Revive", 112, 26, "Interface\\Icons\\spell_misc_petheal", "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("*type1", "spell")
    button:SetAttribute("*spell1", REVIVE)
    button:SetAttribute("*type2", "item")
    Theme.Tooltip(button, function()
        local left, items = Strip.ReviveSeconds(), HealingItemsText()
        return "Heal and revive your pets", "Revive Battle Pets, " .. (left > 0 and "ready in " .. button:GetText() or "ready")
            .. (items ~= "" and "\n\nRight-click uses an item:\n" .. items or "")
    end, "ANCHOR_BOTTOMRIGHT")
    local item = Theme.Button(parent, "", 36, 26, UNKNOWN, "SecureActionButtonTemplate")
    button.item = item
    item:SetPoint("LEFT", button, "RIGHT", 2, 0)
    item:RegisterForClicks("AnyDown", "AnyUp")
    item:SetAttribute("*type1", "item")
    item.icon:ClearAllPoints()
    item.icon:SetPoint("CENTER")
    item.icon:SetSize(18, 18)
    item.count = item.face:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    item.count:SetPoint("BOTTOMRIGHT", -3, 2)
    Theme.Tooltip(item, function() return "Heal and revive your pets with an item", HealingItemsText() end, "ANCHOR_BOTTOMRIGHT")
    button:SetScript("OnShow", Strip.PaintRevive)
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
    frame.hint = Theme.Text(frame, "GameFontHighlightSmall", "muted", 500)
    frame.hint:SetPoint("TOPLEFT", 34, -13)
    frame.hint:SetText("No target. Target an enemy to see the team you saved for it.")
    frame.label = Theme.Text(frame, "GameFontHighlightSmall", "muted", 110)
    frame.label:SetPoint("TOPLEFT", 34, -5)
    frame.label:SetText("Your target")
    frame.name = Theme.Text(frame, "GameFontNormal", { 1, 0.45, 0.35 }, 222)
    frame.name:SetPoint("TOPLEFT", 34, -18)
    frame.arrow = frame:CreateTexture(nil, "ARTWORK")
    frame.arrow:SetSize(14, 14)
    frame.arrow:SetPoint("TOPLEFT", 264, -12)
    frame.arrow:SetAtlas("common-dropdown-icon-next")
    frame.pets = {}
    for slot = 1, 3 do
        local cell = Theme.Icon(frame, 28, 1)
        cell:SetPoint("TOPLEFT", 286 + (slot - 1) * 29, -5)
        cell:EnableMouse(true)
        Theme.Tooltip(cell, function() return cell.petName or "Unknown pet" end, "ANCHOR_BOTTOMRIGHT")
        frame.pets[slot] = cell
    end
    frame.detail = Theme.Text(frame, "GameFontHighlightSmall", "muted", 122)
    frame.detail:SetText("Team for this target")
    frame.team = Theme.Text(frame, "GameFontNormal", "text", 122)
    frame.load = Theme.Button(frame, "Load", 84)
    frame.load:SetPoint("TOPLEFT", 502, -5)
    frame.load:SetPrimary(true)
    frame.load:SetScript("OnClick", function(self) Loadout.RequestLoad(self.teamID) end)
    frame.again = Theme.Button(frame, "Repeat", 84)
    frame.again:SetPoint("TOPLEFT", 502, -5)
    frame.again:SetScript("OnClick", function(self)
        if BattleBuddyRepeat.IsActive() then BattleBuddyRepeat.Stop() else BattleBuddyRepeat.Start(target, self.teamID) end
    end)
    Theme.Tooltip(frame.again, function()
        if BattleBuddyRepeat.IsActive() then return "Stop repeating" end
        return "Fight this enemy again and again", "Your Autobattle key then does every step: heal, use XP buffs, talk to the enemy, "
            .. "start the battle and run the script. One press, one step.\n\nStand beside the enemy."
    end, "ANCHOR_BOTTOMRIGHT")
    frame.more = Theme.SignButton(frame, "common-dropdown-icon-next", 12, 24, 26, true, TeamsMenu)
    frame.more:SetPoint("TOPLEFT", 590, -5)
    Theme.Tooltip(frame.more, function()
        local others = frame.more.others or 0
        return others == 1 and "1 more team for this target" or others > 1 and others .. " more teams for this target"
            or "More for this target"
    end, "ANCHOR_BOTTOMRIGHT")
    frame.xp, frame.xpMore = BattleBuddyXPBuffs.Mount(frame)
    frame.xp:SetPoint("TOPLEFT", 620, -5)
    frame.revive = Strip.ReviveButton(frame)
    frame.revive:SetPoint("TOPLEFT", 750, -5)
    frame.findBattle = Theme.Button(frame, "Find battle", 112, 26, "Interface\\Icons\\tracking_wildpet")
    frame.findBattle:SetPoint("TOPLEFT", 868, -5)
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
        "PLAYER_REGEN_ENABLED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED", "TOYS_UPDATED" }) do
        Strip.events:RegisterEvent(event)
    end
    Strip.events:RegisterUnitEvent("UNIT_AURA", "player")
    Strip.events:SetScript("OnEvent", function(_, event)
        if event == "UNIT_AURA" or event == "TOYS_UPDATED" or event == "BAG_UPDATE_DELAYED" then Strip.PaintXP() end
        if event == "UNIT_AURA" or event == "TOYS_UPDATED" then return end
        if event == "PLAYER_TARGET_CHANGED" then ObserveTarget() end
        if event ~= "SPELL_UPDATE_COOLDOWN" and event ~= "BAG_UPDATE_DELAYED" then return Strip.Refresh() end
        if frame and frame:IsVisible() then Strip.PaintRevive(frame.revive) end
    end)
end
