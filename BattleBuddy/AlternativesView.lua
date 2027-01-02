-- luacheck: globals BattleBuddyAlternatives BattleBuddyTeams BattleBuddyTeamsPanel BattleBuddyCompatibility BattleBuddyDB C_PetJournal InCombatLockdown CreateFrame CreateDataProvider CreateScrollBoxListLinearView ScrollUtil UIParent GameTooltip
BattleBuddyAlternativesView = {}

local V, A, C = BattleBuddyAlternativesView, BattleBuddyAlternatives, BattleBuddyCompatibility
local tiers = { "Same pet", "Shared abilities", "Same family and attack types" }
local rarityColors = { { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 } }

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

local function Label(parent, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

local function Refresh()
    local frame = V.frame
    for _, row in ipairs(frame.rows) do
        row.selected:SetShown(frame.choice ~= nil and row.data.pet.petID == frame.choice.pet.petID)
    end
    frame.accept:SetEnabled(frame.choice ~= nil)
    frame.status:SetText(frame.choice and "Replace " .. frame.petName .. " with " .. Info(frame.choice.pet) .. "?"
        or frame.count == 0 and "You own no pet that could fill this slot." or "Choose a pet.")
end

local function BindRow(row, data)
    if not row.name then
        V.frame.rows[#V.frame.rows + 1] = row
        row.selected = row:CreateTexture(nil, "BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(0.3, 0.24, 0.015, 0.9)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(34, 34)
        row.icon:SetPoint("LEFT", 4, 0)
        row.tier = Label(row, "GameFontDisableSmall")
        row.tier:SetPoint("TOPRIGHT", -6, -6)
        row.name = Label(row, "GameFontNormal")
        row.name:SetPoint("TOPLEFT", 46, -5)
        row.name:SetPoint("RIGHT", row.tier, "LEFT", -6, 0)
        row.differences = Label(row, "GameFontHighlightSmall")
        row.differences:SetPoint("BOTTOMLEFT", 46, 6)
        row.differences:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnClick", function(self)
            V.frame.choice = self.data
            Refresh()
        end)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.name:GetText())
            GameTooltip:AddLine(self.differences:GetText(), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    row.data = data
    local name, icon = Info(data.pet)
    row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.icon:SetDesaturated(data.pet.health == 0)
    row.name:SetText(name .. (data.pet.level and " (" .. data.pet.level .. ")" or ""))
    row.name:SetTextColor(unpack(rarityColors[data.pet.quality] or { 1, 0.82, 0 }))
    row.tier:SetText(tiers[data.tier])
    row.differences:SetText(A.Describe(data))
    row.selected:SetShown(V.frame.choice == data)
end

local function Button(frame, text, x, callback)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(100, 24)
    button:SetPoint("BOTTOMRIGHT", x, 12)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end

local function Replace()
    local frame = V.frame
    if Combat() then frame.status:SetText("Team changes are unavailable in combat."); return end
    local team = BattleBuddyTeams.GetTeam(BattleBuddyDB, frame.teamID)
    if not team or team.pets[frame.slot] ~= frame.petID then
        frame.status:SetText("This team changed meanwhile. Close this window and open it again.")
        return
    end
    if not A.Apply(team, frame.slot, frame.choice.pet.petID, true) then
        frame.status:SetText("This pet cannot be put in the team.")
        return
    end
    frame:Hide()
    BattleBuddyTeamsPanel.Refresh()
    BattleBuddyTeamsPanel.ReloadIfLoaded(BattleBuddyDB, frame.teamID)
end

local function Build()
    local frame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplateWithInset")
    V.frame = frame
    frame.rows = {}
    frame:SetSize(520, 420)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame.TitleText:SetText("Find Alternatives")
    frame.message = Label(frame, "GameFontHighlight")
    frame.message:SetPoint("TOPLEFT", 16, -36)
    frame.message:SetPoint("RIGHT", -16, 0)
    frame.scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
    frame.scrollBox:SetPoint("TOPLEFT", 12, -58)
    frame.scrollBox:SetPoint("BOTTOMRIGHT", -30, 66)
    frame.scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    frame.scrollBar:SetPoint("TOPLEFT", frame.scrollBox, "TOPRIGHT", 5, 0)
    frame.scrollBar:SetPoint("BOTTOMLEFT", frame.scrollBox, "BOTTOMRIGHT", 5, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementInitializer("Button", BindRow)
    view:SetElementExtent(44)
    ScrollUtil.InitScrollBoxListWithScrollBar(frame.scrollBox, frame.scrollBar, view)
    frame.status = Label(frame, "GameFontHighlightSmall")
    frame.status:SetPoint("BOTTOMLEFT", 16, 44)
    frame.status:SetPoint("RIGHT", -16, 0)
    frame.accept = Button(frame, "Replace", -14, Replace)
    Button(frame, "Cancel", -120, function() frame:Hide() end)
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
