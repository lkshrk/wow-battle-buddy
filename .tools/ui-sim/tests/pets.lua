local K = BBSim

local function Names()
    local names = {}
    for _, row in ipairs(K.Rows(BattleBuddyPetList.frame.scrollBox)) do names[#names + 1] = row.name:GetText() end
    return table.concat(names, ", ")
end

local function Row(name)
    for _, row in ipairs(K.Rows(BattleBuddyPetList.frame.scrollBox)) do
        if row.name:GetText() == name then return row end
    end
    error("the pet list has no row " .. name, 2)
end

local function Open()
    local frame = K.Open()
    K.Later(function()
        local list = BattleBuddyPetList
        list.filters = { families = {}, strong = {}, tough = {} }
        list.frame.search:SetText("")
        for _, edit in pairs(list.frame.ranges) do edit:SetText("") end
        list.frame.expanded, list.frame.category = true, "families"
        list.Refresh()
    end)
    return frame, BattleBuddyPetList.frame
end

K.Test("the pet list shows the journal's pets", function()
    local frame, list = Open()
    K.Equal(list:GetParent(), frame.pets, "the list's column")
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets in the list")
    K.True(#K.Rows(list.scrollBox) >= 8, "only " .. #K.Rows(list.scrollBox) .. " rows are drawn")
    local row = Row("Anubisath Idol")
    K.Equal("25", row.level:GetText(), "the level")
    K.True(row.icon:GetTexture(), "the row has no icon")
    for _, shown in ipairs(K.Rows(list.scrollBox)) do
        K.True(shown:GetLeft() >= frame.pets:GetLeft() and shown:GetRight() <= frame.pets:GetRight(), "a row leaves the column")
    end
end)

K.Test("searching narrows the list and counts the matches", function()
    local _, list = Open()
    K.Type(list.search, "cat")
    K.Equal("Bombay Cat, Cat", Names(), "pets found")
    K.Sees(list, "2 pets", "the summary")
    K.Type(list.search, "")
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets after clearing the search")
end)

K.Test("the level and family filters narrow the list", function()
    local _, list = Open()
    list.level25:Click()
    K.Pump()
    K.True(not Names():find("Bombay Cat", 1, true), "a level 1 pet passed the level 25 filter: " .. Names())
    list.level25:Click()
    list.families[10]:Click()
    K.Pump()
    K.Equal("Clockwork Gnome, Iron Starlette, Mechanical Squirrel", Names(), "mechanical pets")
    K.Sees(list.tabs.families, "* Pet Type", "the filter tab")
    list.families[10]:Click()
    list.tabs.strong:Click()
    list.families[1]:Click()
    K.Pump()
    K.Sees(list.tabs.strong, "* Strong Vs", "the filter tab")
    K.True(#BattleBuddyPetList.results < C_PetJournal.GetNumPets(), "Strong Vs filtered nothing")
end)

K.Test("a stat range filters and a bad one turns red", function()
    local _, list = Open()
    K.Type(list.ranges.health, ">100000")
    K.Equal("", Names(), "pets with that much health")
    K.Type(list.ranges.health, "nonsense")
    local red, green = list.ranges.health:GetTextColor()
    K.True(red > 0.9 and green < 0.5, "a bad range is not red")
end)

K.Test("the filter header folds away", function()
    local _, list = Open()
    local top = list.scrollBox:GetTop()
    list.expand:Click()
    K.Pump()
    K.True(not list.familyBar:IsShown(), "the family buttons stayed")
    K.True(list.scrollBox:GetTop() > top, "the list did not grow")
end)

K.Test("clicking a pet selects it and dragging picks it up", function()
    Open()
    K.Later(ClearCursor)
    Row("Iron Starlette"):Click()
    K.Pump()
    K.True(Row("Iron Starlette").selected:IsShown(), "the row is not marked")
    local row = Row("Cat")
    row:GetScript("OnDragStart")(row)
    local kind, id = GetCursorInfo()
    K.Equal("battlepet", kind, "the cursor")
    K.Equal(K.Pet("Cat"), id, "the pet on the cursor")
end)

K.Test("the Summon button and a double click call and dismiss a pet", function()
    local frame = Open()
    local summon, calls = frame.bottom.summon, {}
    local current
    K.Later(function() BattleBuddyPetList.selectedPetID = nil; BattleBuddyWindow.RefreshSummon() end)
    K.Stub(C_PetJournal, "PetIsSummonable", function() return true end)
    K.Stub(C_PetJournal, "GetSummonedPetGUID", function() return current end)
    K.Stub(C_PetJournal, "SummonPetByGUID", function(id)
        calls[#calls + 1] = id
        current = current ~= id and id or nil
        A_Admin.FireEvent("COMPANION_UPDATE", "CRITTER")
    end)
    BattleBuddyPetList.selectedPetID = nil
    BattleBuddyWindow.RefreshSummon()
    K.True(not summon:IsEnabled(), "Summon works without a selected pet")
    Row("Iron Starlette"):Click()
    K.Pump()
    K.True(summon:IsEnabled(), "Summon stayed disabled")
    summon:Click()
    K.Pump()
    K.Equal(K.Pet("Iron Starlette"), calls[1], "the summoned pet")
    K.Equal("Dismiss", summon:GetText(), "the button")
    K.True(Row("Iron Starlette").summoned:IsShown(), "the row is not marked as summoned")
    local row = Row("Cat")
    row:GetScript("OnDoubleClick")(row, "LeftButton")
    K.Equal(K.Pet("Cat"), calls[2], "the double-clicked pet")
end)

K.Test("the X in the search box brings every pet back", function()
    K.Open()
    local list = BattleBuddyPetList
    local all = #list.results
    K.Type(list.frame.search, "Anubisath")
    K.Equal(1, #list.results, "pets found")
    K.True(list.frame.search.clearButton:IsShown(), "there is no X to click")
    list.frame.search.clearButton:Click()
    K.Pump()
    K.Equal("", list.frame.search:GetText(), "the search after the X")
    K.Equal(all, #list.results, "pets after the X")
end)
