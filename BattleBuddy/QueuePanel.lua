BattleBuddyQueuePanel = {}

local Panel = BattleBuddyQueuePanel
local Queue, List, C, Theme = BattleBuddyQueue, BattleBuddyPetList, BattleBuddyCompatibility, BattleBuddyTheme
local HINT = "Drag a pet here to add it. Drag a row to change the order."
local ROW_HEIGHT, CONFIRM_SECONDS = 38, 3
local confirming, refreshing, droppedAt
local shown = {}
local added = {}

local function Combat() return not InCombatLockdown or InCombatLockdown() end
local function Store() return type(BattleBuddyDB) == "table" and BattleBuddyDB.levelingQueue and BattleBuddyDB or nil end

local function CursorPet()
    if type(GetCursorInfo) ~= "function" then return end
    local ok, kind, id = pcall(GetCursorInfo)
    if ok and C.PublicValue(kind) == "battlepet" then return C.PublicValueOfType(id, "string") end
end

local function Report(text)
    if Panel.frame then
        Panel.frame.message:SetText(text or HINT)
        Theme.Paint(Panel.frame.message, text and "hurt" or "muted")
    end
    return text == nil
end

local function LoadedTeam()
    local store, id = BattleBuddyScript.LoadedTeam()
    return store == BattleBuddyDB and id or nil
end

local function Change(callback, ...)
    if not Store() then return end
    local changed, reason = callback(Store(), ...)
    Report(not changed and (reason == "active_sort" and "Turn off Active Sort to move pets." or "The queue did not change.") or nil)
    Panel.Refresh()
end

--- Adds a pet, at the end unless a place is given.
function Panel.Add(id, position)
    if Combat() or not Store() then return false end
    local pets = Queue.ReadPets(Store(), id)
    if not Queue.Add(Store(), pets, id, position) then return Report("This pet cannot be leveled.") end
    if not Panel.settled then added[id] = true end
    Report(nil)
    Panel.Refresh(pets)
    return true
end

function Panel.Remove(id) Change(Queue.Remove, id) end

local function Drop(position)
    local id = CursorPet()
    if not id or Combat() or not Store() then return false end
    droppedAt = GetTime()
    if Queue.Contains(Store(), id) then
        Change(Queue.Move, id, position or math.huge)
    elseif not Panel.Add(id, position) then return false end
    if ClearCursor then ClearCursor() end
    return true
end

local function RowMenu(row)
    local id = row.petID
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(row.pet.name or "Unknown pet")
        root:CreateButton("Move to the top", function() Change(Queue.MoveToTop, id) end)
        root:CreateButton("Move to the end", function() Change(Queue.Move, id, math.huge) end)
        local label, allowed, reason = List.SummonState(id)
        local summon = root:CreateButton(label, function() List.Summon(id) end)
        summon:SetEnabled(allowed)
        if reason then summon:SetTooltip(function(tooltip) tooltip:AddLine(reason) end) end
        root:CreateButton("Remove from the queue", function() Panel.Remove(id) end)
    end)
end

local function Small(row, color, x, y, width, align)
    local text = Theme.Text(row, "GameFontHighlightSmall", color, width, align)
    text:SetPoint("TOPLEFT", x, y)
    return text
end

local function CreateRow(row)
    row.cardSide = "left"
    row.fill = Theme.Fill(row, "row")
    row.place = Theme.Text(row, "GameFontNormal", "muted", 22, "CENTER")
    row.place:SetPoint("LEFT", 4, 0)
    row.face = Theme.Icon(row, 32, 2)
    row.face:SetPoint("LEFT", 30, 0)
    row.name = Theme.Text(row, "GameFontNormal", nil, 166)
    row.name:SetPoint("TOPLEFT", 70, -6)
    row.family = row:CreateTexture(nil, "ARTWORK")
    row.family:SetSize(13, 13)
    row.family:SetPoint("TOPLEFT", 70, -21)
    row.kind = Small(row, "muted", 87, -23, 150)
    row.slot = Small(row, "good", 240, -13, 52)
    row.level = Small(row, "text", 298, -7, 70)
    row.percent = Small(row, "muted", 368, -7, 60, "RIGHT")
    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetSize(130, 7)
    row.bar:SetPoint("TOPLEFT", 298, -23)
    row.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    row.bar:SetStatusBarColor(0.25, 0.5, 0.9)
    Theme.Fill(row.bar, "window")
    row.remove = CreateFrame("Button", nil, row)
    row.remove:SetSize(20, 20)
    row.remove:SetPoint("RIGHT", -6, 0)
    row.remove.sign = row.remove:CreateTexture(nil, "ARTWORK")
    row.remove.sign:SetSize(13, 13)
    row.remove.sign:SetPoint("CENTER")
    row.remove.sign:SetAtlas("common-search-clearbutton")
    row.remove:SetScript("OnClick", function()
        if Combat() or droppedAt == GetTime() then return end
        if CursorPet() then Drop(row.position) else Panel.Remove(row.petID) end
    end)
    row.remove:SetScript("OnReceiveDrag", function() Drop(row.position) end)
    Theme.Tooltip(row.remove, function() return "Remove from the queue" end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnEnter", function() Theme.Paint(row.fill, "hover") end)
    row:SetScript("OnLeave", function() Theme.Paint(row.fill, "row") end)
    row:SetScript("OnDragStart", function() if not Combat() then C.PickupPet(row.petID) end end)
    row:SetScript("OnReceiveDrag", function() Drop(row.position) end)
    row:SetScript("OnClick", function(_, button)
        if Combat() or droppedAt == GetTime() then return end
        if CursorPet() then
            if button == "RightButton" then ClearCursor() else Drop(row.position) end
        elseif button == "RightButton" then RowMenu(row) end
    end)
    BattleBuddyPetCard.Attach(row, function() return row.pet.speciesID and row.pet end)
end

local function SlotOf(petID)
    for slot = 1, 3 do if BattleBuddyLoadout.Pet(slot).id == petID then return slot end end
end

function Panel.BindRow(row, data)
    if Combat() then return end
    if not row.face then CreateRow(row) end
    local pet, slot = data.pet, SlotOf(data.petID)
    row.pet, row.petID, row.position = pet, data.petID, data.position
    row:SetAlpha(data.preferred and 1 or 0.65)
    Theme.Paint(row.fill, "row")
    local quality = Theme.qualities[pet.quality]
    local color = quality and quality[2] or "dim"
    row.place:SetText(tostring(data.position))
    row.face.texture:SetTexture(pet.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.face.texture:SetDesaturated(pet.currentHealth == 0)
    Theme.Paint(row.face.rim, color)
    row.name:SetText(pet.name or "Unknown pet")
    Theme.Paint(row.name, color)
    row.family:SetTexture(Theme.FamilyIcon(pet.petType))
    row.kind:SetText((quality and quality[1] .. " " or "") .. (Theme.families[pet.petType] or ""))
    row.slot:SetText(slot and "In slot " .. slot or "")
    row.level:SetText(pet.level and "Level " .. pet.level or "")
    local share = pet.xp and pet.maxXP and pet.maxXP > 0 and math.min(pet.xp / pet.maxXP, 1) or nil
    row.percent:SetText(share and math.floor(share * 100) .. "%" or "")
    row.bar:SetShown(share ~= nil)
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetValue(share or 0)
    BattleBuddyPetCard.Update(row, pet.speciesID and pet)
end

local function Rows(store, pets)
    local rows = Queue.List(store, pets, LoadedTeam())
    for index, row in ipairs(rows) do
        row.position = index
        row.pet = row.pet and row.pet.source or { petID = row.petID, name = "Unavailable pet" }
    end
    return rows
end

--- Puts new facts into the rows already listed, if the order is still the same.
local function Keep(rows)
    if #rows ~= #shown then return false end
    for index, row in ipairs(rows) do if shown[index].petID ~= row.petID then return false end end
    for index, row in ipairs(rows) do
        for key in pairs(shown[index]) do shown[index][key] = nil end
        for key, value in pairs(row) do shown[index][key] = value end
    end
    return true
end

-- A pet only counts as gone when two complete readings some time apart list the same pets without it.
local function Confirm(pets)
    if confirming then return end
    local owned = Queue.Signature(pets)
    confirming = true
    C_Timer.After(CONFIRM_SECONDS, function()
        confirming = false
        local store = Store()
        if not store or Combat() then return end
        local again = Queue.ReadPets(store)
        if Queue.Absent(store, again) and Queue.Signature(again) == owned then
            Queue.Update(store, again, not Panel.settled, added)
            Panel.settled = true
        end
        Panel.Refresh(again)
    end)
end

function Panel.Refresh(pets)
    local frame, store = Panel.frame, Store()
    if not frame or not frame:IsVisible() or Combat() or not store then return end
    pets = pets or Queue.ReadPets(store)
    Queue.Progress(store, pets)
    local absent = Queue.Absent(store, pets)
    if absent then Confirm(pets) elseif absent == false then Panel.settled = true end
    local rows = Rows(store, pets)
    frame.empty:SetShown(#rows == 0)
    if Keep(rows) then return frame.scrollBox:ForEachFrame(Panel.BindRow) end
    shown = rows
    frame.scrollBox:SetDataProvider(CreateDataProvider(rows), true)
end

function Panel.RefreshSoon()
    if refreshing or not Panel.frame or not Panel.frame:IsVisible() then return end
    refreshing = true
    C_Timer.After(0, function()
        refreshing = false
        Panel.Refresh()
    end)
end

function Panel.SelectView(name)
    local frame = Panel.frame
    if not frame or Combat() then return end
    frame:SetShown(name == "queue")
    if name ~= "queue" then return end
    local placeholder = frame:GetParent()["label"]
    if placeholder then placeholder:Hide() end
    Report(nil)
    Panel.Refresh()
end

function Panel.Mount(parent)
    if Panel.frame or Combat() then return end
    local frame = CreateFrame("Frame", nil, parent)
    Panel.frame = frame
    frame:SetAllPoints()
    frame.about = Theme.Text(frame, "GameFontHighlightSmall", "muted", 460)
    frame.about:SetPoint("TOPLEFT", 8, -4)
    frame.about:SetText("The first pet that fits fills a leveling slot. It leaves the queue at level 25.")
    local view = CreateScrollBoxListLinearView(0, 0, 0, 0, 1)
    view:SetElementInitializer("Button", Panel.BindRow)
    view:SetElementExtent(ROW_HEIGHT)
    frame.scrollBox, frame.scrollBar = Theme.ScrollList(frame, view)
    frame.scrollBox:SetPoint("TOPLEFT", 4, -22)
    frame.scrollBox:SetPoint("BOTTOMRIGHT", -7, 22)
    frame.scrollBox:EnableMouse(true)
    frame.scrollBox:SetScript("OnReceiveDrag", function() Drop() end)
    frame.scrollBox:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and CursorPet() then ClearCursor() else Drop() end
    end)
    frame.drop = frame:CreateTexture(nil, "OVERLAY")
    frame.drop:SetAllPoints(frame.scrollBox)
    Theme.Paint(frame.drop, "accent")
    frame.drop:SetAlpha(0.12)
    frame.drop:Hide()
    frame.empty = Theme.Text(frame, "GameFontHighlight", "muted", 260, "CENTER")
    frame.empty:SetPoint("CENTER", frame.scrollBox, "CENTER", 0, 16)
    frame.empty:SetWordWrap(true)
    frame.empty:SetText("The queue is empty.\n\nRight-click a pet below level 25 and choose Add to Queue.")
    frame.message = Theme.Text(frame, "GameFontHighlightSmall", "muted", 460, "CENTER")
    frame.message:SetPoint("BOTTOM", 0, 5)
    frame:SetScript("OnShow", function() Panel.Refresh() end)
    Panel.SelectView(BattleBuddyWindow.view)
end

if CreateFrame then
    Panel.events = CreateFrame("Frame")
    for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "PET_JOURNAL_PET_DELETED", "PET_JOURNAL_PETS_HEALED",
        "PET_BATTLE_LEVEL_CHANGED", "PET_BATTLE_CLOSE", "COMPANION_UPDATE", "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED" }) do
        Panel.events:RegisterEvent(event)
    end
    Panel.events:SetScript("OnEvent", function(_, event, petID)
        if event == "PET_JOURNAL_PET_DELETED" and Store() then Queue.Remove(Store(), petID) end
        if event ~= "CURSOR_CHANGED" then return Panel.RefreshSoon() end
        if Panel.frame then Panel.frame.drop:SetShown(CursorPet() ~= nil) end
    end)
end

if hooksecurefunc then hooksecurefunc(BattleBuddyWindow, "SelectView", Panel.SelectView) end
