BattleBuddyQueuePanel = {}

local Panel = BattleBuddyQueuePanel
local Queue, List, C = BattleBuddyQueue, BattleBuddyPetList, BattleBuddyCompatibility
local ROW_HEIGHT, CONFIRM_SECONDS = 38, 3
local confirming, refreshing, droppedAt
local added = {}

local function Combat() return not InCombatLockdown or InCombatLockdown() end
local function Store() return type(BattleBuddyDB) == "table" and BattleBuddyDB.levelingQueue and BattleBuddyDB or nil end

local function CursorPet()
    if type(GetCursorInfo) ~= "function" then return end
    local ok, kind, id = pcall(GetCursorInfo)
    if ok and C.PublicValue(kind) == "battlepet" then return C.PublicValueOfType(id, "string") end
end

local function Report(text)
    if Panel.frame then Panel.frame.message:SetText(text or "") end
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

local function Drop()
    local id = CursorPet()
    if not id or Combat() or not Store() then return false end
    droppedAt = GetTime()
    if Queue.Contains(Store(), id) then return Report("This pet is already in the queue.") end
    local pets = Queue.ReadPets(Store(), id)
    if not Queue.Add(Store(), pets, id) then return Report("This pet cannot be leveled.") end
    if not Panel.settled then added[id] = true end
    if ClearCursor then ClearCursor() end
    Report(nil)
    Panel.Refresh(pets)
    return true
end

StaticPopupDialogs["BATTLEBUDDY_QUEUE_REMOVE"] = {
    text = "Remove %s from the leveling queue?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, petID) Change(Queue.Remove, petID) end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function RowMenu(row)
    local id, name = row.petID, row.pet.name or "this pet"
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(name)
        root:CreateButton("Move To Top Of Queue", function() Change(Queue.MoveToTop, id) end)
        root:CreateButton("Move To End Of Queue", function() Change(Queue.Move, id, math.huge) end)
        local label, allowed, reason = List.SummonState(id)
        local summon = root:CreateButton(label, function() List.Summon(id) end)
        summon:SetEnabled(allowed)
        if reason then summon:SetTooltip(function(tooltip) tooltip:AddLine(reason) end) end
        root:CreateButton("Remove from Leveling Queue", function() StaticPopup_Show("BATTLEBUDDY_QUEUE_REMOVE", name, nil, id) end)
    end)
end

function Panel.BindRow(row, data)
    if Combat() then return end
    local fresh = not row.face
    row.cardSide = "left"
    List.BindRow(row, data.pet)
    row.petID = data.petID
    row:SetAlpha(data.preferred and 1 or 0.65)
    if not fresh then return end
    local select = row:GetScript("OnClick")
    row:SetScript("OnClick", function(self, button)
        if Combat() or droppedAt == GetTime() then return end
        if CursorPet() then
            if button == "RightButton" then ClearCursor() else Drop() end
        elseif button == "RightButton" then RowMenu(self)
        else select(self, button) end
    end)
    row:SetScript("OnReceiveDrag", Drop)
end

local function Rows(store, pets)
    local rows = Queue.List(store, pets, LoadedTeam())
    for _, row in ipairs(rows) do
        row.pet = row.pet and row.pet.source or { petID = row.petID, name = "Unavailable pet" }
    end
    return rows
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
    frame.count:SetText("Leveling Pets: |cffffffff" .. #rows .. "|r")
    frame.empty:SetShown(#rows == 0)
    frame.scrollBox:SetDataProvider(CreateDataProvider(rows), true)
end

local function RefreshSoon()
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
    frame.top = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    frame.top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    frame.top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    frame.top:SetHeight(29)
    frame.count = frame.top:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.count:SetPoint("LEFT", frame.top, "LEFT", 8, 0)
    frame.scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
    frame.scrollBox:SetPoint("TOPLEFT", frame.top, "BOTTOMLEFT", 0, -2)
    frame.scrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 20)
    frame.scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
    frame.scrollBar:SetPoint("TOPLEFT", frame.scrollBox, "TOPRIGHT", 3, 0)
    frame.scrollBar:SetPoint("BOTTOMLEFT", frame.scrollBox, "BOTTOMRIGHT", 3, 0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementInitializer("Button", Panel.BindRow)
    view:SetElementExtent(ROW_HEIGHT)
    ScrollUtil.InitScrollBoxListWithScrollBar(frame.scrollBox, frame.scrollBar, view)
    frame.scrollBox:EnableMouse(true)
    table.insert(List.selectionBoxes, frame.scrollBox)
    frame.scrollBox:SetScript("OnReceiveDrag", Drop)
    frame.scrollBox:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and CursorPet() then ClearCursor() else Drop() end
    end)
    frame.drop = frame:CreateTexture(nil, "OVERLAY")
    frame.drop:SetAllPoints(frame.scrollBox)
    frame.drop:SetColorTexture(1, 0.82, 0, 0.12)
    frame.drop:Hide()
    frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.empty:SetPoint("CENTER", frame.scrollBox, "CENTER", 0, 16)
    frame.empty:SetWidth(200)
    frame.empty:SetTextColor(0.75, 0.75, 0.75)
    frame.empty:SetText("Drag pets below level 25 here to line them up for leveling.\n\nA pet leaves the queue when it reaches level 25.")
    frame.message = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.message:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 4, 4)
    frame.message:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 4)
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
        if event ~= "CURSOR_CHANGED" then return RefreshSoon() end
        if Panel.frame then Panel.frame.drop:SetShown(CursorPet() ~= nil) end
    end)
end

if hooksecurefunc then hooksecurefunc(BattleBuddyWindow, "SelectView", Panel.SelectView) end
