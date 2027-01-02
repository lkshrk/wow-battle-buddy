BattleBuddyAlternativesView = {}

local V, A, C, Theme = BattleBuddyAlternativesView, BattleBuddyAlternatives, BattleBuddyCompatibility, BattleBuddyTheme
local tiers = { "Same pet", "Shared abilities", "Same family and attack types" }

local function Combat()
    local ok, value = pcall(InCombatLockdown)
    return not ok or C.PublicValue(value) ~= false
end

local function Info(pet)
    if pet.petID then
        local ok, _, custom, _, _, _, _, _, name, icon = pcall(C_PetJournal.GetPetInfoByPetID, pet.petID)
        name = ok and (C.PublicValueOfType(custom, "string") or C.PublicValueOfType(name, "string"))
        if name then return name, C.PublicValueOfType(icon, "number") end
    end
    return A.SpeciesName(pet.speciesID) or "Unknown pet"
end

local function PaintRow(row)
    local picked = V.frame.choice ~= nil and row.data.pet.petID == V.frame.choice.pet.petID
    Theme.Paint(row.fill, picked and "picked" or row.hovered and "hover" or "row")
end

local function Refresh()
    local frame = V.frame
    for _, row in ipairs(frame.rows) do PaintRow(row) end
    frame.accept:SetEnabled(frame.choice ~= nil)
    frame.status:SetText(frame.choice and "Replace " .. frame.petName .. " with " .. Info(frame.choice.pet) .. "?"
        or frame.count == 0 and "You own no pet that could fill this slot." or "Choose a pet.")
end

local function BindRow(row, data)
    if not row.name then
        V.frame.rows[#V.frame.rows + 1] = row
        row.fill = Theme.Fill(row, "row")
        row.face = Theme.Icon(row, 34, 2)
        row.face:SetPoint("LEFT", 5, 0)
        row.tier = Theme.Text(row, "GameFontHighlightSmall", "muted", 160, "RIGHT")
        row.tier:SetPoint("TOPRIGHT", -8, -8)
        row.name = Theme.Text(row, "GameFontNormal", nil, 260)
        row.name:SetPoint("TOPLEFT", 48, -7)
        row.differences = Theme.Text(row, "GameFontHighlightSmall", "muted", 420)
        row.differences:SetPoint("TOPLEFT", 48, -25)
        row:SetScript("OnClick", function(self)
            V.frame.choice = self.data
            Refresh()
        end)
        row:SetScript("OnEnter", function(self) self.hovered = true; PaintRow(self) end)
        row:SetScript("OnLeave", function(self) self.hovered = false; PaintRow(self) end)
        Theme.Tooltip(row, function() return row.name:GetText(), row.differences:GetText() end)
    end
    row.data = data
    local name, icon = Info(data.pet)
    row.face.texture:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.face.texture:SetDesaturated(data.pet.health == 0)
    row.name:SetText(name .. (data.pet.level and " (" .. data.pet.level .. ")" or ""))
    local quality = Theme.qualities[data.pet.quality]
    Theme.Paint(row.name, quality and quality[2] or "text")
    Theme.Paint(row.face.rim, quality and quality[2] or "line")
    row.tier:SetText(tiers[data.tier])
    row.differences:SetText(A.Describe(data))
    PaintRow(row)
end

local function Replace()
    local frame = V.frame
    if Combat() then frame.status:SetText("Team changes are unavailable in combat."); return end
    local team = BattleBuddyTeams.GetTeam(BattleBuddyDB, frame.teamID)
    if not team or team.pets[frame.slot] ~= frame.petID then
        frame.status:SetText("This team changed meanwhile. Close this window and open it again.")
        return
    end
    local _, store, loadedID = BattleBuddyLoadout.Loaded()
    local unsaved = store == BattleBuddyDB and loadedID == frame.teamID and BattleBuddyLoadout.HasChanges()
    if not A.Apply(team, frame.slot, frame.choice.pet.petID, true) then
        frame.status:SetText("This pet cannot be put in the team.")
        return
    end
    frame:Hide()
    BattleBuddyLoadout.Once(function()
        BattleBuddyTeamsPanel.Refresh()
        if unsaved then BattleBuddyLoadout.DropPet(frame.slot, frame.choice.pet.petID)
        else BattleBuddyTeamsPanel.ReloadIfLoaded(BattleBuddyDB, frame.teamID) end
    end)
end

local function Build()
    local frame = Theme.Window("BattleBuddyAlternativesWindow", 520, 420, "Find alternatives")
    V.frame = frame
    frame.rows = {}
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame.message = Theme.Text(frame, "GameFontHighlight", nil, 480)
    frame.message:SetPoint("TOPLEFT", 16, -36)
    local view = CreateScrollBoxListLinearView(0, 0, 0, 0, 2)
    view:SetElementInitializer("Button", BindRow)
    view:SetElementExtent(44)
    frame.scrollBox = Theme.ScrollList(frame, view)
    frame.scrollBox:SetPoint("TOPLEFT", 14, -60)
    frame.scrollBox:SetPoint("BOTTOMRIGHT", -24, 74)
    frame.status = Theme.Text(frame, "GameFontHighlightSmall", "muted", 480)
    frame.status:SetPoint("BOTTOMLEFT", 16, 50)
    frame.accept = Theme.Button(frame, "Replace", 112)
    frame.accept:SetPoint("BOTTOMRIGHT", -16, 14)
    frame.accept:SetPrimary(true)
    frame.accept:SetScript("OnClick", Replace)
    frame.cancel = Theme.Button(frame, "Cancel", 112)
    frame.cancel:SetPoint("BOTTOMRIGHT", -134, 14)
    frame.cancel:SetScript("OnClick", function() frame:Hide() end)
end

function V.Open(store, teamID, slot)
    if Combat() then return nil, "Team changes are unavailable in combat." end
    if not store or store ~= BattleBuddyDB then return nil, "This team is not saved." end
    local results, slotted = A.ForSlot(store, teamID, slot)
    if not results then return nil, slotted end
    if not V.frame then Build() end
    local frame, team = V.frame, BattleBuddyTeams.GetTeam(store, teamID)
    frame.teamID, frame.slot, frame.petID, frame.choice, frame.count = teamID, slot, team.pets[slot], nil, #results
    frame.petName = Info(slotted)
    frame.message:SetText(frame.petName .. ", slot " .. slot .. " of " .. team.name)
    frame.scrollBox:SetDataProvider(CreateDataProvider(results))
    Refresh()
    frame:Show()
    return frame
end
