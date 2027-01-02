BattleBuddyPetList = {}

local List = BattleBuddyPetList
local Theme, Card = BattleBuddyTheme, BattleBuddyPetCard
local ROW_WIDTH, ROW_HEIGHT = 232, 37
local REFRESH_DELAY = 0.1
local collection, byID = {}, {}
local registeredDev, shown, waiting

local function NoFilters() return { families = {}, strong = {}, tough = {}, breeds = {} } end
List.filters, List.sort = NoFilters(), "name"

local function InCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

local function Journal(name, ...)
    local callback = BattleBuddyCompatibility.ReadField(C_PetJournal, name)
    if type(callback) ~= "function" then return end
    local ok, value = pcall(callback, ...)
    if ok then return (BattleBuddyCompatibility.PublicValue(value)) end
end

function List.SummonState(petID)
    petID = petID or List.selectedPetID
    if type(petID) ~= "string" then return "Summon", false, "Select a pet you own." end
    local summoned = Journal("GetSummonedPetGUID") == petID
    local label, reason = summoned and "Dismiss" or "Summon", nil
    if InCombat() then reason = "Pets cannot be summoned from here in combat."
    elseif Journal("PetNeedsFanfare", petID) ~= false then reason = "Unwrap this pet in Blizzard's Pet Journal first."
    elseif Journal("PetIsRevoked", petID) ~= false
        or not summoned and Journal("PetIsSummonable", petID) ~= true then
        reason = "This pet cannot be summoned right now."
    end
    return label, reason == nil, reason
end

function List.Summon(petID)
    local _, allowed, reason = List.SummonState(petID)
    if not allowed then return false, reason end
    return (pcall(C_PetJournal.SummonPetByGUID, petID))
end

local function PetsInTeams()
    local used = {}
    for _, team in pairs(BattleBuddyDB and BattleBuddyDB.teamsByID or {}) do
        for _, id in ipairs(team.pets or {}) do
            id = BattleBuddyCompatibility.PublicValue(id)
            if type(id) == "string" or type(id) == "number" then used[id] = true end
        end
    end
    return used
end

local function MenuButton(root, text, problem, action)
    local button = root:CreateButton(text, function() if not InCombat() then action() end end)
    button:SetEnabled(not problem)
    if problem then button:SetTooltip(function(tooltip) tooltip:AddLine(problem) end) end
    return button
end

local function PetMenu(row)
    Card.Hide()
    local pet = row.pet
    local id, name = pet.petID, pet.name or pet.speciesName or "Unknown pet"
    local teams = PetsInTeams()
    local used, anyOfSpecies = id ~= nil and teams[id], teams[pet.speciesID]
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(name)
        local owned = pet.owned == true and id ~= nil
        if owned then
            local label, _, reason = List.SummonState(id)
            MenuButton(root, label, reason, function() List.Summon(id) end)
        end
        MenuButton(root, "Find Teams", not (used or anyOfSpecies) and "No team uses this pet." or nil, function()
            BattleBuddyWindow.SelectView("teams")
            BattleBuddyTeamsPanel.Search(used and id or pet.speciesName or name)
        end)
        if owned and pet.level and pet.level < 25 and pet.canBattle and type(BattleBuddyDB) == "table" then
            local queued = BattleBuddyQueue.Contains(BattleBuddyDB, id)
            MenuButton(root, queued and "Remove from Queue" or "Add to Queue", nil, function()
                if queued then BattleBuddyQueuePanel.Remove(id) else BattleBuddyQueuePanel.Add(id) end
            end)
        end
        if not owned or Journal("PetNeedsFanfare", id) ~= false or Journal("PetIsRevoked", id) ~= false
            or Journal("PetIsLockedForConvert", id) ~= false then return end
        local locked = Journal("IsJournalUnlocked") ~= true and "The pet journal is locked." or nil
        MenuButton(root, "Rename", locked, function() StaticPopup_Show("BATTLE_PET_RENAME", nil, nil, id) end)
        local favorite = Journal("PetIsFavorite", id) == true
        MenuButton(root, favorite and "Remove Favorite" or "Set Favorite", locked, function()
            C_PetJournal.SetFavorite(id, favorite and 0 or 1)
        end)
        local battle = BattleBuddyCompatibility.ReadField(C_PetBattles, "IsInBattle")
        local known, fighting = pcall(battle)
        local kept = (not known or BattleBuddyCompatibility.PublicValue(fighting) ~= false) and "Not during a pet battle."
            or Journal("PetIsSlotted", id) ~= false and "This pet is in a battle pet slot." or nil
        local function Warn(button)
            if used then button:SetTooltip(function(tooltip) tooltip:AddLine("A saved team uses this pet.") end) end
        end
        if Journal("PetCanBeReleased", id) == true then
            local problem = locked or kept
            local button = MenuButton(root, "Release", problem, function()
                StaticPopup_Show("BATTLE_PET_RELEASE", name, nil, id)
            end)
            if not problem then Warn(button) end
        end
        if Journal("PetIsTradable", id) == true then
            local problem = locked or kept or Journal("PetIsHurt", id) ~= false and "Heal this pet first." or nil
            local button = MenuButton(root, "Cage", problem, function()
                StaticPopup_Show("BATTLE_PET_PUT_IN_CAGE", nil, nil, id)
            end)
            if not problem then Warn(button) end
        end
    end)
end

local function Restricted(value)
    local _, state = BattleBuddyCompatibility.PublicValue(value)
    return state ~= "usable"
end

List.selectionBoxes = {}

local function PaintRow(row)
    local id = row.pet.petID or row.pet.speciesID
    local selected = id ~= nil and List.selectedPetID == id
    row.selected:SetShown(selected)
    Theme.Paint(row.fill, selected and "picked" or row.hovered and "hover" or "row")
end

local function CreateRow(row)
    row.fill = Theme.Fill(row, "row")
    row.selected = row:CreateTexture(nil, "BORDER")
    row.selected:SetWidth(3)
    row.selected:SetPoint("TOPLEFT")
    row.selected:SetPoint("BOTTOMLEFT")
    Theme.Paint(row.selected, "accent")
    row.face = Theme.Icon(row, 32, 2)
    row.face:SetPoint("LEFT", 4, 0)
    row.favorite = row.face:CreateTexture(nil, "OVERLAY")
    row.favorite:SetSize(16, 16)
    row.favorite:SetPoint("TOPLEFT", -4, 4)
    row.favorite:SetAtlas("PetJournal-FavoritesIcon")
    row.name = Theme.Text(row, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 42, -6)
    row.name:SetPoint("RIGHT", -38, 0)
    row.icons = CreateFrame("Frame", nil, row)
    row.icons:SetAllPoints()
    row.family = row.icons:CreateTexture(nil, "ARTWORK")
    row.family:SetSize(13, 13)
    row.family:SetPoint("TOPLEFT", 42, -21)
    row.level = Theme.Text(row, "GameFontNormal", nil, 30, "RIGHT")
    row.level:SetPoint("TOPRIGHT", -6, -6)
    row.breed = Theme.Text(row, "GameFontHighlightSmall", "text", 30, "RIGHT")
    row.breed:SetPoint("TOPRIGHT", -6, -23)
    row.state = Theme.Text(row, "GameFontHighlightSmall", nil, nil, "RIGHT")
    row.state:SetPoint("TOPRIGHT", -40, -23)
    row.kind = Theme.Text(row, "GameFontHighlightSmall", "muted")
    row.kind:SetPoint("TOPLEFT", 58, -23)
    row.kind:SetPoint("RIGHT", row.state, "LEFT", -4, 0)
    row:RegisterForDrag("LeftButton")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnEnter", function() row.hovered = true; PaintRow(row) end)
    row:SetScript("OnLeave", function() row.hovered = false; PaintRow(row) end)
    row:SetScript("OnDragStart", function()
        if not InCombat() and row.pet.owned == true and row.pet.petID then
            BattleBuddyCompatibility.PickupPet(row.pet.petID)
        end
    end)
    row:SetScript("OnClick", function(_, button)
        if InCombat() then return end
        if button == "RightButton" then return PetMenu(row) end
        List.selectedPetID = row.pet.petID or row.pet.speciesID
        for _, box in ipairs(List.selectionBoxes) do box:ForEachFrame(PaintRow) end
        if List.onSelectionChanged then List.onSelectionChanged() end
    end)
    row:SetScript("OnDoubleClick", function(_, button)
        if button == "LeftButton" and row.pet.owned == true and row.pet.petID then List.Summon(row.pet.petID) end
    end)
    Card.Attach(row, function() return row.pet.speciesID and row.pet end)
end

local function State(pet)
    if pet.wrapped then return "New", "accent" end
    if pet.currentHealth == 0 and pet.health ~= 0 then return "Dead", "bad" end
    if pet.currentHealth and pet.health and pet.currentHealth < pet.health then return "Hurt", "hurt" end
    if pet.summoned == true then return "Summoned", "good" end
    return "", "muted"
end

function List.BindRow(row, pet)
    if InCombat() then return end
    row.pet = pet
    if not row.face then CreateRow(row) end
    local quality = pet.owned == true and Theme.qualities[BattleBuddyCompatibility.PublicValueOfType(pet.quality, "number")]
    local color = quality and quality[2] or "dim"
    row.face.texture:SetTexture(pet.wrapped and COLLECTIONS_FANFARE_ICON or pet.icon)
    row.face.texture:SetDesaturated(pet.owned ~= true or pet.currentHealth == 0)
    Theme.Paint(row.face.rim, color)
    row.name:SetText(pet.name or pet.speciesName or "Unknown pet")
    Theme.Paint(row.name, color)
    row.favorite:SetShown(pet.favorite == true)
    row.family:SetTexture(Theme.FamilyIcon(pet.petType))
    local family = Theme.families[pet.petType] or ""
    row.kind:SetText(quality and quality[1] .. " " .. family or pet.speciesID and pet.owned ~= true and family .. ", not owned" or family)
    local state, tone = State(pet)
    row.state:SetText(state)
    Theme.Paint(row.state, tone)
    row.level:SetText(pet.level and tostring(pet.level) or "")
    Theme.Paint(row.level, pet.level == 25 and "accent" or "text")
    local breeds = pet.breeds or {}
    row.breed:SetText(#breeds > 1 and "?" or breeds[1] or "")
    PaintRow(row)
    Card.Update(row, pet)
end

function List.Find(petID) return byID[petID] end

--- Every owned pet of a species.
function List.Copies(speciesID)
    local copies = {}
    for _, pet in ipairs(collection) do
        if pet.owned == true and pet.speciesID == speciesID then copies[#copies + 1] = pet end
    end
    return copies
end

local function Count(value)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(value) or tostring(value)
end

local function SamePets(before, now)
    if not before or #before ~= #now then return false end
    for index, pet in ipairs(now) do if before[index] ~= pet then return false end end
    return true
end

function List.ApplyFilters(retainScrollPosition)
    local frame = List.frame
    if not frame or InCombat() then return end
    List.query = BattleBuddyPetQuery.Parse(frame.search:GetText())
    -- A value typed halfway is left out, everything else still filters.
    local usable = { valid = true, terms = List.query.terms, constraints = List.query.constraints }
    List.results = BattleBuddyPetQuery.Filter(collection, usable, List.filters, Restricted, List.sort)
    Theme.Paint(frame.search, List.query.valid and "text" or "bad")
    local top = BattleBuddyPetFilters.Refresh(List.query.active)
    frame.scrollBox:SetPoint("TOPLEFT", 8, -top)
    local owned = 0
    for _, pet in ipairs(collection) do if pet.owned == true then owned = owned + 1 end end
    frame.total:SetText(#List.results < #collection and ("Showing %s, total pets: %s"):format(Count(#List.results), Count(owned))
        or "Total pets: " .. Count(owned))
    frame.empty:SetShown(#List.results == 0)
    -- A new data provider releases every row, which would take the card from the mouse.
    if SamePets(shown, List.results) then return frame.scrollBox:ForEachFrame(List.BindRow) end
    shown = List.results
    frame.scrollBox:SetDataProvider(CreateDataProvider(List.results), retainScrollPosition == true)
end

function List.SetFilter(key, value)
    List.filters[key] = value
    List.ApplyFilters()
end

function List.SetSort(sort)
    List.sort = sort
    List.ApplyFilters()
end

function List.Reset()
    List.filters, List.sort = NoFilters(), "name"
    List.frame.search:SetText("")
    List.ApplyFilters()
end

--- Puts new facts into the pets already known, so that rows and card keep theirs.
local function KeepKnown(rows)
    local known = {}
    for _, pet in ipairs(collection) do known[pet.petID or pet.speciesID or pet] = pet end
    for index, row in ipairs(rows) do
        local pet = known[row.petID or row.speciesID]
        if pet and pet ~= row then
            for key in pairs(pet) do pet[key] = nil end
            for key, value in pairs(row) do pet[key] = value end
            rows[index] = pet
        end
    end
    return rows
end

local function Ready()
    return List.frame ~= nil and List.frame:IsVisible() and not InCombat()
end

function List.MarkSummoned()
    if not Ready() then return end
    local summoned = Journal("GetSummonedPetGUID")
    for _, pet in ipairs(collection) do pet.summoned = pet.petID ~= nil and pet.petID == summoned end
    List.frame.scrollBox:ForEachFrame(List.BindRow)
end

function List.Refresh()
    if not Ready() then return end
    collection, byID = KeepKnown(BattleBuddyCompatibility.ReadPetCollection() or {}), {}
    local copies, used = {}, PetsInTeams()
    for _, pet in ipairs(collection) do
        if pet.owned == true and pet.speciesID then copies[pet.speciesID] = (copies[pet.speciesID] or 0) + 1 end
        if pet.petID then byID[pet.petID] = pet end
    end
    for _, pet in ipairs(collection) do
        pet.copies = pet.owned == true and copies[pet.speciesID] or 0
        pet.inTeam = used[pet.petID] == true or used[pet.speciesID] == true
    end
    List.ApplyFilters(true)
end

function List.Mount(parent)
    if InCombat() then return end
    if List.frame then return List.frame end
    local frame = CreateFrame("Frame", nil, parent)
    List.frame = frame
    frame:SetAllPoints()
    frame.title = Theme.Text(frame, "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", 10, -11)
    frame.title:SetText("Pets")
    frame.total = Theme.Text(frame, "GameFontHighlightSmall", "muted", 260, "RIGHT")
    frame.total:SetPoint("TOPRIGHT", -10, -14)
    frame.search = Theme.Search(frame, 340, "Search pets and abilities")
    frame.search:SetPoint("TOPLEFT", 16, -38)
    frame.search:HookScript("OnTextChanged", function() List.ApplyFilters() end)
    Theme.Tooltip(frame.search, function()
        return "Search pets and abilities", "Stats work too, such as level=25 health>1400 speed=250-300."
    end)
    BattleBuddyPetFilters.Mount(frame)
    local view = CreateScrollBoxListGridView(2, 0, 0, 0, 0, 3, 1)
    view:SetElementInitializer("Button", List.BindRow)
    view:SetElementSize(ROW_WIDTH, ROW_HEIGHT)
    frame.scrollBox, frame.scrollBar = Theme.ScrollList(frame, view)
    frame.scrollBox:SetPoint("TOPLEFT", 8, -96)
    frame.scrollBox:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -11, 7)
    table.insert(List.selectionBoxes, frame.scrollBox)
    frame.empty = Theme.Text(frame, "GameFontHighlight", "muted", 300, "CENTER")
    frame.empty:SetPoint("TOP", frame.scrollBox, "TOP", 0, -30)
    frame.empty:SetText("No pet matches.")
    frame:SetScript("OnShow", List.Refresh)
    frame:SetScript("OnHide", Card.Hide)
    List.Refresh()
    return frame
end

local function RegisterDev()
    if registeredDev or not BattleBuddyDev or not BattleBuddyDev.RegisterView then return end
    registeredDev = BattleBuddyDev.RegisterView("window-pets", function()
        if InCombat() or not SetCollectionsJournalShown then return false end
        SetCollectionsJournalShown(true, COLLECTIONS_JOURNAL_TAB_INDEX_PETS)
        return BattleBuddyWindow.Show()
    end, function()
        if not InCombat() and HideUIPanel and CollectionsJournal then HideUIPanel(CollectionsJournal) end
    end, function() return BattleBuddyWindow.IsActive() end)
end

if CreateFrame then
    List.events = CreateFrame("Frame")
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "PET_JOURNAL_LIST_UPDATE",
        "PET_JOURNAL_PET_DELETED", "PET_JOURNAL_PETS_HEALED", "PET_BATTLE_LEVEL_CHANGED", "COMPANION_UPDATE" }) do
        List.events:RegisterEvent(event)
    end
    List.events:SetScript("OnEvent", function(_, event)
        RegisterDev()
        if event == "COMPANION_UPDATE" then return List.MarkSummoned() end
        if waiting or not Ready() then return end
        waiting = true
        C_Timer.After(REFRESH_DELAY, function()
            waiting = false
            List.Refresh()
        end)
    end)
end
RegisterDev()
