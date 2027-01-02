BattleBuddyStage = {}

local Stage = BattleBuddyStage
local Theme, Loadout, Compatibility = BattleBuddyTheme, BattleBuddyLoadout, BattleBuddyCompatibility
local Public, Field, Read = Compatibility.PublicValueOfType, Compatibility.ReadField, Loadout.Call
local LEVELING = "Interface\\Icons\\INV_Pet_BattlePetTraining"
local CARRIER = "Interface\\Icons\\INV_Box_PetCarrier_01"
local LOCKED = "Interface\\Icons\\INV_Misc_Key_03"
local IGNORED = "Interface\\Icons\\INV_Pet_ExitBattle"
local frame, droppedAt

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
    local id = Stage.cards[slot].petID
    if id and not Loadout.LockReason(slot) then Compatibility.PickupPet(id) end
end

local function SlotMenu(owner, slot)
    if Read(InCombatLockdown) ~= false then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Battle Pet Slot " .. slot)
        local leveling, ignored = Loadout.Mark(slot) == 0, Loadout.Mark(slot) == "ignored"
        root:CreateButton(leveling and "Stop Leveling This Slot" or "Put Leveling Pet Here",
            function() Loadout.ChangeMark(slot, not leveling and 0 or nil) end)
        root:CreateButton(ignored and "Stop Ignoring This Slot" or "Ignore This Slot",
            function() Loadout.ChangeMark(slot, not ignored and "ignored" or nil) end)
        local problem = Loadout.SlotProblem(slot)
        local button = root:CreateButton("Find Alternatives", function()
            local _, store, id = Loadout.Loaded()
            local opened, reason = BattleBuddyAlternativesView.Open(store, id, slot)
            if not opened then Loadout.Report(reason) end
        end)
        button:SetEnabled(not problem)
        if problem then button:SetTooltip(function(tooltip) tooltip:AddLine(problem) end) end
    end)
end

local function TeamMenu(owner)
    local team, store, id = Loadout.Loaded()
    if not team or Read(InCombatLockdown) ~= false then return end
    BattleBuddyTeamMenus.Team(owner, store, id, { refresh = BattleBuddyTeamsPanel.Refresh,
        load = BattleBuddyTeamsPanel.Load, loadedTeamID = id, unload = function()
            BattleBuddyScript.SetLoadedTeam(nil, nil)
            return true
        end })
end

local function Animate(texture, from, to, duration, looping)
    texture.animation = texture:CreateAnimationGroup()
    local fade = texture.animation:CreateAnimation("Alpha")
    fade:SetFromAlpha(from)
    fade:SetToAlpha(to)
    fade:SetDuration(duration)
    if looping then texture.animation:SetLooping(looping) end
end

local function Badge(parent, size, x, y)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetSize(size, size)
    badge:SetPoint("BOTTOMRIGHT", x, y)
    badge:SetFrameLevel(parent:GetFrameLevel() + 5)
    badge.icon = badge:CreateTexture(nil, "ARTWORK")
    badge.icon:SetAllPoints()
    return badge
end

local function PaintAbility(button)
    local lit = button.usable and (button.isChosen or button.hovered)
    button.face.texture:SetDesaturated(not lit)
    local shade = lit and 1 or 0.65
    button.face.texture:SetVertexColor(shade, shade, shade)
    Theme.Paint(button.face.rim, lit and "accent" or "line")
end

local function AbilityButton(parent, size, chosen)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.isChosen = chosen
    button.face = Theme.Icon(button, size, chosen and 2 or 1)
    button.face:SetAllPoints()
    button.requirement = Theme.Text(button.face, "GameFontNormal", "bad", nil, "CENTER")
    button.requirement:SetPoint("CENTER")
    if chosen then button.badge = Badge(button, 15, 4, -3) end
    button:SetScript("OnEnter", function(self)
        self.hovered = true
        PaintAbility(self)
        if not self.abilityID or not self.speciesID or not PetJournal_ShowAbilityTooltip then return end
        local required = self.requirement:GetText()
        PetJournal_ShowAbilityTooltip(self, self.abilityID, self.speciesID, self.petID,
            required and required ~= "" and "Requires level " .. required or nil)
    end)
    button:SetScript("OnLeave", function(self)
        self.hovered = false
        PaintAbility(self)
        if PetJournal_HideAbilityTooltip then PetJournal_HideAbilityTooltip(self) end
    end)
    return button
end

local function SetAbility(button, pet, position)
    local id, level = Public(Field(pet.abilities, position), "number"), Public(Field(pet.levels, position), "number")
    local name, icon, family
    if id then name, icon, family = Read(C_PetJournal and C_PetJournal.GetPetAbilityInfo, id) end
    button.abilityID, button.petID, button.speciesID = id, pet.id, pet.species
    button.abilityName = Public(name, "string")
    button.usable = id and level and pet.level and level <= pet.level or false
    button.face.texture:SetTexture(Public(icon, "number") or Public(icon, "string"))
    button.requirement:SetText(id and level and pet.level and level > pet.level and tostring(level) or "")
    button:SetShown(id ~= nil)
    if button.badge then button.badge.icon:SetTexture(Theme.FamilyIcon(Public(family, "number"))) end
    PaintAbility(button)
end

local function Stat(card, x, what)
    local icon = card.filled:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("TOPLEFT", x, -65)
    Theme.StatIcon(icon, what)
    local text = Theme.Text(card.filled, "GameFontHighlightSmall")
    text:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    card[what] = text
end

local function Ability(card, slot, tier)
    local x = 12 + (tier - 1) * 102
    local ability = { chosen = AbilityButton(card.filled, 36, true), spare = AbilityButton(card.filled, 26) }
    ability.chosen:SetPoint("TOPLEFT", x + 10, -88)
    ability.spare:SetPoint("TOPLEFT", x + 56, -98)
    ability.spare:SetScript("OnClick", function(self) Loadout.ChooseAbility(slot, tier, self.abilityID) end)
    ability.name = Theme.Text(card.filled, "GameFontHighlightSmall", nil, 96, "CENTER")
    ability.name:SetPoint("TOPLEFT", x - 2, -129)
    return ability
end

local function Card(parent, slot)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(320, 148)
    card:SetPoint("TOPLEFT", 6 + (slot - 1) * 326, -46)
    card.fill = Theme.Fill(card, "row")
    card.edge = card:CreateTexture(nil, "BORDER")
    card.edge:SetAllPoints()
    card.edge:SetAtlas("campcollection-frame")

    card.filled = CreateFrame("Frame", nil, card)
    card.filled:SetAllPoints()
    card.pet = CreateFrame("Button", nil, card.filled)
    card.pet:SetSize(62, 62)
    card.pet:SetPoint("TOPLEFT", 12, -12)
    card.face = Theme.Icon(card.pet, 62, 2)
    card.face:SetAllPoints()
    local level = Badge(card.pet, 14, -2, 2)
    level:SetWidth(22)
    level.icon:SetColorTexture(0, 0, 0, 1)
    card.level = Theme.Text(level, "GameFontHighlightSmall", "accent", 22, "CENTER")
    card.level:SetPoint("CENTER")
    card.glow = level:CreateTexture(nil, "OVERLAY")
    card.glow:SetSize(76, 76)
    card.glow:SetPoint("CENTER", card.pet)
    card.glow:SetTexture("Interface\\Buttons\\CheckButtonGlow")
    card.glow:SetBlendMode("ADD")
    card.glow:Hide()
    Animate(card.glow, 0.25, 1, 0.9, "BOUNCE")
    card.name = Theme.Text(card.filled, "GameFontNormal", nil, 224)
    card.name:SetPoint("TOPLEFT", 84, -12)
    card.family = card.filled:CreateTexture(nil, "ARTWORK")
    card.family:SetSize(15, 15)
    card.family:SetPoint("TOPLEFT", 84, -29)
    card.kind = Theme.Text(card.filled, "GameFontHighlightSmall", "muted", 205)
    card.kind:SetPoint("TOPLEFT", 103, -31)
    card.health = Theme.HealthBar(card.filled, 224)
    card.health:SetPoint("TOPLEFT", 84, -46)
    Stat(card, 84, "power")
    Stat(card, 140, "speed")
    card.xp = Theme.Text(card.filled, "GameFontHighlightSmall", "muted", 112, "RIGHT")
    card.xp:SetPoint("TOPRIGHT", -12, -66)
    card.abilities = {}
    for tier = 1, 3 do card.abilities[tier] = Ability(card, slot, tier) end

    card.mark = CreateFrame("Frame", nil, card)
    card.mark:SetSize(76, 15)
    card.mark:SetPoint("TOPRIGHT", -12, -11)
    card.mark.icon = card.mark:CreateTexture(nil, "ARTWORK")
    card.mark.icon:SetSize(15, 15)
    card.mark.icon:SetPoint("LEFT")
    card.mark.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    card.mark.text = Theme.Text(card.mark, "GameFontNormalSmall")
    card.mark.text:SetPoint("LEFT", card.mark.icon, "RIGHT", 4, 0)

    card.vacant = CreateFrame("Frame", nil, card)
    card.vacant:SetAllPoints()
    card.vacant.face = Theme.Icon(card.vacant, 62, 1)
    card.vacant.face:SetPoint("TOP", 0, -16)
    card.vacant.face.texture:SetDesaturated(true)
    card.vacant.face.texture:SetVertexColor(0.55, 0.55, 0.55)
    card.vacant.title = Theme.Text(card.vacant, "GameFontNormal", nil, 280, "CENTER")
    card.vacant.title:SetPoint("TOP", 0, -88)
    card.vacant.text = Theme.Text(card.vacant, "GameFontHighlightSmall", "muted", 280, "CENTER")
    card.vacant.text:SetPoint("TOP", 0, -107)
    card.vacant.text:SetWordWrap(true)

    local flash = CreateFrame("Frame", nil, card)
    flash:SetAllPoints()
    flash:SetFrameLevel(card:GetFrameLevel() + 12)
    card.flash = Theme.Fill(flash, "accent", "OVERLAY")
    card.flash:SetBlendMode("ADD")
    card.flash:SetAlpha(0)
    Animate(card.flash, 0.35, 0, 0.5)

    for _, surface in ipairs({ card, card.pet }) do
        surface:SetScript("OnReceiveDrag", function() CursorDrop(slot) end)
        surface:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        surface:SetScript("OnClick", function(self, button)
            if button == "RightButton" then SlotMenu(self, slot)
            elseif Read(GetCursorInfo) == nil and self == card.pet then PickUp(slot)
            else CursorDrop(slot) end
        end)
        surface:RegisterForDrag("LeftButton")
        surface:SetScript("OnDragStart", function() PickUp(slot) end)
    end
    BattleBuddyPetCard.Attach(card.pet, function() return card.petID and BattleBuddyPetList.Find(card.petID) end)
    return card
end

local function PaintMark(card, mark)
    local leveling = mark == 0
    local label = leveling and "Leveling" or mark == "ignored" and "Ignored"
        or type(mark) == "string" and mark:match("^random:") and "Random"
    card.mark:SetShown(label ~= nil and label ~= false)
    card.name:SetWidth(label and 140 or 224)
    if not label then return end
    card.mark.text:SetText(label)
    Theme.Paint(card.mark.text, leveling and "good" or "muted")
    card.mark.icon:SetTexture(leveling and LEVELING or mark == "ignored" and IGNORED or "Interface\\Icons\\INV_Misc_Dice_01")
end

local function PaintVacant(card, slot, pet, mark)
    local icon, title, text = CARRIER, "is empty", "Drag a pet here."
    if pet.locked then
        icon, title, text = LOCKED, "is locked", _G["BATTLE_PET_UNLOCK_HELP_" .. slot] or "You have not unlocked this slot yet."
    elseif mark == "ignored" then
        icon, title, text = IGNORED, "is ignored", "Loading a team leaves this slot alone. Right-click to change."
    end
    card.vacant.face.texture:SetTexture(icon)
    card.vacant.title:SetText("Slot " .. slot .. " " .. title)
    card.vacant.text:SetText(text)
end

local function PaintCard(card, slot)
    local pet, mark = Loadout.Pet(slot), Loadout.Mark(slot)
    local filled = pet.id ~= nil and not pet.locked
    card.petID = filled and pet.id or nil
    BattleBuddyPetCard.Update(card.pet, card.petID and BattleBuddyPetList.Find(card.petID))
    card.filled:SetShown(filled)
    card.vacant:SetShown(not filled)
    PaintMark(card, filled and mark or nil)
    if not filled then return PaintVacant(card, slot, pet, mark) end
    local quality = Theme.qualities[pet.rarity]
    local color = quality and quality[2] or "text"
    card.name:SetText(pet.custom or pet.name or "Unknown pet")
    Theme.Paint(card.name, color)
    Theme.Paint(card.face.rim, color)
    card.face.texture:SetTexture(pet.icon)
    card.face.texture:SetDesaturated(pet.health == 0)
    card.level:SetText(pet.level and tostring(pet.level) or "")
    card.family:SetTexture(Theme.FamilyIcon(pet.family))
    card.kind:SetText((quality and quality[1] .. " " or "") .. (Theme.families[pet.family] or "")
        .. (#pet.breeds > 0 and ", " .. BattleBuddyBreeds.Text(pet.breeds) or "")
        .. (pet.custom and pet.name and ", " .. pet.name or ""))
    card.health:SetHealth(pet.health, pet.maximum)
    card.power:SetText(pet.power and tostring(pet.power) or "")
    card.speed:SetText(pet.speed and tostring(pet.speed) or "")
    local growing = pet.level and pet.level < 25 and pet.xp and pet.maxXP and pet.maxXP > 0
    card.xp:SetText(growing and ("%d%% to level %d"):format(pet.xp / pet.maxXP * 100, pet.level + 1) or "")
    for tier, ability in ipairs(card.abilities) do
        local second = Public(Field(pet.abilities, tier + 3), "number")
        local swapped = second ~= nil and second == pet.selected[tier]
        SetAbility(ability.chosen, pet, swapped and tier + 3 or tier)
        SetAbility(ability.spare, pet, swapped and tier or tier + 3)
        ability.name:SetText(ability.chosen.abilityName or "")
    end
end

local function Record(label, record)
    return ("%s  %d won, %d lost"):format(label, record.wins, record.losses)
        .. (record.draws > 0 and (", %d drawn"):format(record.draws) or "")
end

function Stage.ShowMessage()
    if not frame then return end
    local reason = Loadout.problem or Loadout.Blocked()
    frame.message:SetText(reason or "")
    frame.message:SetShown(reason ~= nil)
    frame.note:SetShown(reason == nil)
end

function Stage.Refresh()
    if not frame or not frame:IsVisible() or Read(InCombatLockdown) ~= false then return end
    local team = Loadout.Loaded()
    frame.name:SetText(team and team.name or "No team loaded")
    frame.note:SetText(team and (team.notes or ""):gsub("%s+", " ")
        or not team and "Load a team below, or drag pets into the slots and save them" or "")
    frame.pve:SetShown(team ~= nil)
    frame.pvp:SetShown(team ~= nil)
    if team then
        local pve, pvp = BattleBuddyTeams.SplitRecord(team)
        frame.pve:SetText(Record("PvE", pve))
        frame.pvp:SetText(Record("PvP", pvp))
    end
    local changed = Loadout.HasChanges()
    local filled = Loadout.Pet(1).id or Loadout.Pet(2).id or Loadout.Pet(3).id
    frame.save:SetEnabled(team and Loadout.CanSave() or not team and filled ~= nil)
    frame.save:SetPrimary(changed)
    Stage.ShowMessage()
    for slot, card in ipairs(Stage.cards) do PaintCard(card, slot) end
end

function Stage.Flash()
    if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN) end
    for _, card in ipairs(Stage.cards or {}) do card.flash.animation:Restart() end
end

local function SaveNew()
    if not BattleBuddyTopStrip or BattleBuddyTopStrip.SaveTarget() == nil then Loadout.OpenSaveTeam("saveAs") end
end

function Stage.Mount(parent)
    frame = Theme.Panel(parent, 984, 200)
    Stage.frame = frame
    frame.title = CreateFrame("Button", nil, frame)
    frame.title:SetSize(530, 40)
    frame.title:SetPoint("TOPLEFT", 6, -3)
    frame.title:RegisterForClicks("RightButtonUp")
    frame.title:SetScript("OnClick", TeamMenu)
    Theme.Tooltip(frame.title, function()
        local team = Loadout.Loaded()
        if team then return team.name, (team.notes and team.notes .. "\n\n" or "") .. "Right-click for the team's menu." end
    end, "ANCHOR_BOTTOMLEFT")
    frame.name = Theme.Text(frame, "GameFontNormalLarge", nil, 520)
    frame.name:SetPoint("TOPLEFT", 12, -7)
    frame.note = Theme.Text(frame, "GameFontHighlightSmall", "muted", 520)
    frame.note:SetPoint("TOPLEFT", 12, -27)
    frame.message = Theme.Text(frame, "GameFontHighlightSmall", "bad", 530)
    frame.message:SetPoint("TOPLEFT", 12, -27)
    frame.pve = Theme.Text(frame, "GameFontHighlightSmall", nil, 200)
    frame.pve:SetPoint("TOPLEFT", 560, -9)
    frame.pvp = Theme.Text(frame, "GameFontHighlightSmall", nil, 200)
    frame.pvp:SetPoint("TOPLEFT", 560, -25)
    frame.save = Theme.Button(frame, "Save", 84)
    frame.save:SetPoint("TOPLEFT", 868, -10)
    frame.save:SetScript("OnClick", function()
        if Loadout.Loaded() then Loadout.OpenSaveTeam("save") else SaveNew() end
    end)
    Theme.Tooltip(frame.save, function()
        local team = Loadout.Loaded()
        return team and "Save the slots in " .. team.name or "Save the slots as a new team"
    end)
    frame.saveMenu = Theme.SignButton(frame, "common-dropdown-icon-next", 12, 26, 26, true, function(_, root)
        root:CreateButton("Save as new team", SaveNew)
    end)
    frame.saveMenu:SetPoint("LEFT", frame.save, "RIGHT", 2, 0)
    Stage.cards = {}
    for slot = 1, 3 do Stage.cards[slot] = Card(frame, slot) end
    frame:SetScript("OnShow", function()
        Loadout.problem = nil
        Stage.Refresh()
    end)
    return frame
end

if CreateFrame then
    Stage.events = CreateFrame("Frame")
    Stage.events:RegisterEvent("CURSOR_CHANGED")
    Stage.events:SetScript("OnEvent", function()
        local carried = Read(GetCursorInfo) == "battlepet"
        for slot, card in ipairs(Stage.cards or {}) do
            local shown = carried and not Loadout.LockReason(slot)
            card.glow:SetShown(shown)
            if shown then card.glow.animation:Play() end
        end
    end)
end
