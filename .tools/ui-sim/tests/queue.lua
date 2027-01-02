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
    K.Equal("Leveling queue (" .. number .. ")", BattleBuddyWindow.frame.tabs.queue:GetText(), "the tab")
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

K.Test("the queue refuses grown pets, and keeps a pet only once", function()
    local names, grown = Young(1)
    local frame = Open()
    Drop(grown)
    K.Equal("", Names(), "the queue after a grown pet")
    K.Sees(frame, "cannot be leveled", "the message")
    ClearCursor()
    Drop(names[1])
    Drop(names[1])
    K.Equal(names[1], Names(), "the queue after the same pet twice")
    K.Equal(nil, (GetCursorInfo()), "the cursor after the same pet twice")
end)

K.Test("the menu moves and removes queued pets", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    Menu(2, "Move to the top")
    K.Equal(names[2] .. ", " .. names[1], Names(), "after Move To Top")
    Menu(1, "Move to the end")
    K.Equal(names[1] .. ", " .. names[2], Names(), "after Move To End")
    Menu(2, "Remove from the queue")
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

K.Test("a queue row shows its place, its slot and the way to level 25", function()
    local names = Young(2)
    Open()
    K.Later(function() K.FillSlots("Cat") end)
    for _, name in ipairs(names) do Drop(name) end
    K.FillSlots(names[2], "Iron Starlette")
    Panel.Refresh()
    local rows = K.Rows(Panel.frame.scrollBox)
    K.Equal("1", rows[1].place:GetText(), "the first place")
    K.Equal("2", rows[2].place:GetText(), "the second place")
    K.Equal("In slot 1", rows[2].slot:GetText(), "the slot of the second pet")
    K.Equal("", rows[1].slot:GetText() or "", "the slot of the first pet")
    K.Equal("Level " .. rows[1].pet.level, rows[1].level:GetText(), "the level")
    K.True(rows[1].percent:GetText():match("^%d+%%$"), "the experience")
end)

K.Test("the X removes a pet and a dropped row changes the order", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    local first, second = unpack(K.Rows(Panel.frame.scrollBox))
    K.Later(ClearCursor)
    second:GetScript("OnDragStart")(second)
    first:GetScript("OnReceiveDrag")(first)
    K.Pump()
    K.Equal(names[2] .. ", " .. names[1], Names(), "after dragging the second row onto the first")
    K.Equal(nil, (GetCursorInfo()), "the cursor after the drop")
    K.Rows(Panel.frame.scrollBox)[1].remove:Click()
    K.Pump()
    K.Equal(names[1], Names(), "after the X")
    Counts(1)
end)

K.Test("a right click on a pet puts it in the queue", function()
    local names, grown = Young(1)
    Open()
    K.Later(function() _G.Menu.GetManager():CloseMenus() end)
    local function Choose(name, entry)
        for _, row in ipairs(K.Rows(BattleBuddyPetList.frame.scrollBox)) do
            if row.name:GetText() == name then row:Click("RightButton") end
        end
        K.Pump()
        if entry then K.Choose(entry) end
    end
    Choose(names[1], "Add to Queue")
    K.Equal(names[1], Names(), "the queue")
    Choose(names[1], "Remove from Queue")
    K.Equal("", Names(), "the queue after removing it")
    Choose(grown)
    K.True(not K.Texts(_G.Menu.GetManager():GetOpenMenu()):find("Queue", 1, true), "a level 25 pet can be queued")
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

K.Test("a queued pet dropped below the list moves to the end", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    Drop(names[1])
    K.Equal(names[2] .. ", " .. names[1], Names(), "the order")
    K.Equal(nil, (GetCursorInfo()), "the cursor after the drop")
end)

K.Test("the X takes a held pet instead of removing its row", function()
    local names = Young(2)
    Open()
    Drop(names[1])
    K.Later(ClearCursor)
    C_PetJournal.PickupPet(K.Pet(names[2]))
    K.Rows(Panel.frame.scrollBox)[1].remove:Click()
    K.Pump()
    K.Equal(names[2] .. ", " .. names[1], Names(), "after a click with a held pet")
    K.Equal(nil, (GetCursorInfo()), "the cursor after the click")
    C_PetJournal.PickupPet(K.Pet(names[1]))
    local remove = K.Rows(Panel.frame.scrollBox)[1].remove
    K.True(remove:GetScript("OnReceiveDrag"), "the X takes no dragged pet")
    remove:GetScript("OnReceiveDrag")(remove)
    K.Pump()
    K.Equal(names[1] .. ", " .. names[2], Names(), "after dragging onto the X")
end)

K.Test("a pet put into a slot is marked in the queue without a journal event", function()
    local names = Young(1)
    Open()
    K.Later(function() K.FillSlots("Cat") end)
    K.FillSlots("Iron Starlette", "Anubisath Idol", "Clockwork Gnome")
    Drop(names[1])
    K.Equal("", K.Rows(Panel.frame.scrollBox)[1].slot:GetText() or "", "the slot before")
    K.Stub(C_PetJournal, "GetPetLoadOutInfo", function(slot) return slot == 2 and K.Pet(names[1]) or nil end)
    BattleBuddyLoadout.Refresh()
    K.Pump()
    K.Equal("In slot 2", K.Rows(Panel.frame.scrollBox)[1].slot:GetText(), "the slot after")
end)

K.Test("a refresh keeps the queue's rows when the order is the same", function()
    local names = Young(2)
    Open()
    for _, name in ipairs(names) do Drop(name) end
    local box, calls = Panel.frame.scrollBox, 0
    local set = box.SetDataProvider
    K.Stub(box, "SetDataProvider", function(...) calls = calls + 1; return set(...) end)
    Panel.Refresh()
    K.Equal(0, calls, "new data providers for the same order")
    Queue.MoveToTop(BattleBuddyDB, K.Pet(names[2]))
    Panel.Refresh()
    K.Equal(1, calls, "new data providers for a new order")
    K.Equal(names[2] .. ", " .. names[1], Names(), "the new order")
end)
