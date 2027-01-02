local K = BBSim
local Panel, Queue = BattleBuddyQueuePanel, BattleBuddyQueue

-- Names of owned pets that can level, and one that cannot.
local function Young(count)
    local names, grown, seen = {}, nil, {}
    for _, pet in ipairs(BattleBuddyCompatibility.ReadPetCollection()) do
        if pet.owned and pet.canBattle and not seen[pet.name] then
            seen[pet.name] = true
            if pet.level < 25 and #names < count then names[#names + 1] = pet.name
            elseif pet.level == 25 then grown = pet.name end
        end
    end
    K.Equal(count, #names, "young pets in the simulated journal")
    return names, grown
end

local function Open()
    K.Later(function() Queue.Empty(BattleBuddyDB) end)
    Queue.Empty(BattleBuddyDB)
    K.Open("queue")
    K.Pump()
    return Panel.frame
end

local function Counts(number)
    K.Equal("Leveling Pets: |cffffffff" .. number .. "|r", Panel.frame.count:GetText(), "the top bar")
end

local function Names()
    local names = {}
    for index, row in ipairs(K.Rows(Panel.frame.scrollBox)) do names[index] = row.name:GetText() end
    return table.concat(names, ", ")
end

local function Drop(name)
    K.Later(ClearCursor)
    C_PetJournal.PickupPet(K.Pet(name))
    A_Admin.FireEvent("CURSOR_CHANGED")
    Panel.frame.scrollBox:GetScript("OnReceiveDrag")(Panel.frame.scrollBox)
    K.Pump()
end

local function Menu(index, entry)
    local row = K.Rows(Panel.frame.scrollBox)[index]
    row:GetScript("OnClick")(row, "RightButton")
    K.Pump()
    K.Choose(entry)
end

K.Test("the empty queue explains itself and takes dropped pets", function()
    local names = Young(2)
    local frame = Open()
    Counts(0)
    K.True(frame.empty:IsShown(), "nothing explains the empty queue")
    Drop(names[1])
    Drop(names[2])
    K.Equal(names[1] .. ", " .. names[2], Names(), "the queue")
    Counts(2)
    K.True(not frame.empty:IsShown(), "the explanation stayed")
    K.Equal(nil, (GetCursorInfo()), "the cursor after a drop")
end)

K.Test("the queue refuses grown and queued pets and says why", function()
    local names, grown = Young(1)
    local frame = Open()
    Drop(grown)
    K.Equal("", Names(), "the queue after a grown pet")
    K.Sees(frame, "cannot be leveled", "the message")
    ClearCursor()
    Drop(names[1])
    Drop(names[1])
    K.Equal(names[1], Names(), "the queue after the same pet twice")
    K.Sees(frame, "already in the queue", "the message")
end)

K.Test("the menu moves and removes queued pets", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    Menu(2, "Move To Top Of Queue")
    K.Equal(names[2] .. ", " .. names[1], Names(), "after Move To Top")
    Menu(1, "Move To End Of Queue")
    K.Equal(names[1] .. ", " .. names[2], Names(), "after Move To End")
    Menu(2, "Remove from Leveling Queue")
    K.Equal(names[1] .. ", " .. names[2], Names(), "before the confirmation")
    local _, popup = StaticPopup_Visible("BATTLEBUDDY_QUEUE_REMOVE")
    K.True(popup, "nothing asks before removing")
    K.Button(popup, YES):Click()
    K.Pump()
    K.Equal(names[1], Names(), "after Remove")
end)

K.Test("the drop area lights up while a pet is held", function()
    local names = Young(1)
    local frame = Open()
    K.Later(ClearCursor)
    K.True(not frame.drop:IsShown(), "it is lit for nothing")
    C_PetJournal.PickupPet(K.Pet(names[1]))
    A_Admin.FireEvent("CURSOR_CHANGED")
    K.True(frame.drop:IsShown(), "it is dark")
    ClearCursor()
    A_Admin.FireEvent("CURSOR_CHANGED")
    K.True(not frame.drop:IsShown(), "it stayed lit")
end)

-- Hides one pet from the journal until the returned function is called.
local function Hide(petID)
    local all, hidden = C_PetJournal.GetOwnedPetIDs(), true
    local byIndex = C_PetJournal.GetPetInfoByIndex
    K.Stub(C_PetJournal, "GetOwnedPetIDs", function()
        local ids = {}
        for _, id in ipairs(all) do if not hidden or id ~= petID then ids[#ids + 1] = id end end
        return ids
    end)
    K.Stub(C_PetJournal, "GetPetInfoByIndex", function(index)
        if not hidden or byIndex(index) ~= petID then return byIndex(index) end
    end)
    return function() hidden = false end
end

local function Update()
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
end

K.Test("one short journal reading costs no queued pet", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    local show = Hide(K.Pet(names[1]))
    Update()
    Counts(2)
    show()
    K.Pump(3.5)
    K.Equal(names[1] .. ", " .. names[2], Names(), "the queue after the journal came back")
end)

K.Test("events in one frame read the journal once", function()
    Open()
    local reads, read = 0, Queue.ReadPets
    K.Stub(Queue, "ReadPets", function(...) reads = reads + 1; return read(...) end)
    for _ = 1, 5 do A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE") end
    K.Pump()
    K.Equal(1, reads, "journal readings")
end)

K.Test("a confirmed removal also works in combat", function()
    local names = Young(1)
    Open()
    Drop(names[1])
    Menu(1, "Remove from Leveling Queue")
    local _, popup = StaticPopup_Visible("BATTLEBUDDY_QUEUE_REMOVE")
    K.Stub(_G, "InCombatLockdown", function() return true end)
    K.Button(popup, YES):Click()
    K.Equal(0, #BattleBuddyDB.levelingQueue.entries, "entries after Yes")
end)

K.Test("only one of the two lists shows the selected pet", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    local List = BattleBuddyPetList
    K.Later(function() List.selectedPetID = nil end)
    local queued = K.Rows(Panel.frame.scrollBox)[1]
    queued:GetScript("OnClick")(queued, "LeftButton")
    K.True(queued.selected:IsShown(), "the queued pet is not selected")
    for _, row in ipairs(K.Rows(List.frame.scrollBox)) do
        if row.pet.petID ~= queued.petID then row:GetScript("OnClick")(row, "LeftButton") break end
    end
    K.True(not queued.selected:IsShown(), "the queued pet stayed selected")
end)

K.Test("dropping a pet on a row does not select that row", function()
    local names = Young(2)
    Open()
    Drop(names[1])
    BattleBuddyPetList.selectedPetID = nil
    K.Later(ClearCursor)
    C_PetJournal.PickupPet(K.Pet(names[2]))
    local row = K.Rows(Panel.frame.scrollBox)[1]
    row:GetScript("OnReceiveDrag")(row)
    row:GetScript("OnClick")(row, "LeftButton")
    K.Equal(nil, BattleBuddyPetList.selectedPetID, "the selection")
    Counts(2)
end)

K.Test("a journal that is still loading costs no queued pet", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    Panel.settled = nil
    Hide(K.Pet(names[1]))
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump()
    K.Equal(2, #BattleBuddyDB.levelingQueue.entries, "entries while the journal loads")
    Counts(2)
    K.Pump(3.5)
    K.Equal(1, #BattleBuddyDB.levelingQueue.entries, "entries once the journal is steady without the pet")
end)

K.Test("a caged or released pet leaves the queue even while the tab is closed", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    K.Open("teams")
    A_Admin.FireEvent("PET_JOURNAL_PET_DELETED", K.Pet(names[1]))
    local entries = BattleBuddyDB.levelingQueue.entries
    K.Equal(1, #entries, "entries")
    K.Equal(K.Pet(names[2]), entries[1].petID, "the entry that is left")
end)
