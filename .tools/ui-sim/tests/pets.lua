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

K.Test("owned pets come first, favorites before the rest", function()
    Open()
    local favorite, unowned = K.Pet("Mechanical Squirrel")
    local read = BattleBuddyCompatibility.ReadPetCollection
    K.Stub(BattleBuddyCompatibility, "ReadPetCollection", function()
        local pets = read()
        for _, pet in ipairs(pets) do
            pet.favorite = pet.petID == favorite
            if pet.name == "Anubisath Idol" then pet.owned, pet.petID, unowned = false, nil, pet end
        end
        return pets
    end)
    BattleBuddyPetList.Refresh()
    local results = BattleBuddyPetList.results
    K.Equal(favorite, results[1].petID, "the first pet")
    K.Equal("Bombay Cat", results[2].name, "the first pet that is no favorite")
    local seen
    for _, pet in ipairs(results) do
        if pet.owned == false then seen = true else K.True(not seen, pet.name .. " comes after a pet you do not own") end
    end
    K.True(unowned and seen, "the unowned pet is missing")
end)

local function OpenMenu(name)
    K.Later(function() Menu.GetManager():CloseMenus() end)
    Row(name):Click("RightButton")
    K.Pump()
    return Menu.GetManager():GetOpenMenu()
end

K.Test("a right click on a pet opens its menu without selecting it", function()
    Open()
    BattleBuddyPetList.selectedPetID = nil
    local menu = OpenMenu("Cat")
    K.True(menu, "no menu opened")
    for _, text in ipairs({ "Cat", "Summon", "Find Teams", "Rename", "Set Favorite" }) do K.Sees(menu, text, "the menu") end
    K.Equal(nil, BattleBuddyPetList.selectedPetID, "the selected pet")
end)

K.Test("the pet menu changes the favorite and summons", function()
    Open()
    local cat, favorite, summoned = K.Pet("Cat"), nil, nil
    K.Stub(C_PetJournal, "IsJournalUnlocked", function() return true end)
    K.Stub(C_PetJournal, "PetIsSummonable", function() return true end)
    K.Stub(C_PetJournal, "PetIsFavorite", function() return favorite == 1 end)
    K.Stub(C_PetJournal, "SetFavorite", function(id, value) K.Equal(cat, id, "the pet"); favorite = value end)
    K.Stub(C_PetJournal, "SummonPetByGUID", function(id) summoned = id end)
    OpenMenu("Cat")
    K.Choose("Set Favorite")
    K.Equal(1, favorite, "the favorite")
    OpenMenu("Cat")
    K.Choose("Remove Favorite")
    K.Equal(0, favorite, "the favorite after removing it")
    OpenMenu("Cat")
    K.Choose("Summon")
    K.Equal(cat, summoned, "the summoned pet")
end)

K.Test("rename, release and cage ask in Blizzard's own dialogs", function()
    Open()
    local cat, shown = K.Pet("Cat"), {}
    K.Stub(C_PetJournal, "IsJournalUnlocked", function() return true end)
    K.Stub(C_PetJournal, "PetCanBeReleased", function() return true end)
    K.Stub(C_PetJournal, "PetIsTradable", function() return true end)
    K.Stub(C_PetJournal, "PetIsSlotted", function() return false end)
    K.Stub(C_PetJournal, "PetIsHurt", function() return false end)
    K.Stub(C_PetJournal, "ReleasePetByID", function() error("released without asking") end)
    K.Stub(C_PetJournal, "CagePetByID", function() error("caged without asking") end)
    K.Stub(_G, "StaticPopup_Show", function(which, _, _, data) shown[which] = data end)
    for text, which in pairs({ Rename = "BATTLE_PET_RENAME", Release = "BATTLE_PET_RELEASE", Cage = "BATTLE_PET_PUT_IN_CAGE" }) do
        OpenMenu("Cat")
        K.Choose(text)
        K.Equal(cat, shown[which], text)
    end
end)

K.Test("a pet in a slot cannot be released or caged", function()
    Open()
    local shown
    K.Stub(C_PetJournal, "PetCanBeReleased", function() return true end)
    K.Stub(C_PetJournal, "PetIsTradable", function() return true end)
    K.Stub(C_PetJournal, "PetIsSlotted", function() return true end)
    K.Stub(_G, "StaticPopup_Show", function(which) shown = which end)
    local menu = OpenMenu("Cat")
    for _, text in ipairs({ "Release", "Cage" }) do K.True(not K.Button(menu, text):IsEnabled(), text .. " is enabled") end
    K.Equal(nil, shown, "the dialog")
end)

K.Test("no pet can be released or caged during a pet battle", function()
    Open()
    K.Stub(C_PetJournal, "IsJournalUnlocked", function() return true end)
    K.Stub(C_PetJournal, "PetCanBeReleased", function() return true end)
    K.Stub(C_PetJournal, "PetIsTradable", function() return true end)
    K.Stub(C_PetJournal, "PetIsSlotted", function() return false end)
    K.Stub(C_PetJournal, "PetIsHurt", function() return false end)
    K.Stub(C_PetBattles, "IsInBattle", function() return true end)
    local menu = OpenMenu("Cat")
    for _, text in ipairs({ "Release", "Cage" }) do K.True(not K.Button(menu, text):IsEnabled(), text .. " is enabled") end
end)

K.Test("Find Teams lists the teams that use the pet", function()
    Open()
    K.Team("Uses the cat", { "Cat" })
    K.Team("Does not", { "Iron Starlette" })
    K.Later(function() BattleBuddyTeamsPanel.Search("") end)
    BattleBuddyWindow.SelectView("queue")
    OpenMenu("Cat")
    K.Choose("Find Teams")
    K.Equal("teams", BattleBuddyWindow.view, "the view")
    K.Sees(BattleBuddyTeamsPanel.frame, "Uses the cat", "the teams")
    K.True(not K.Texts(BattleBuddyTeamsPanel.frame):find("Does not", 1, true), "another team is listed")
    K.True(not K.Button(OpenMenu("Bombay Cat"), "Find Teams"):IsEnabled(), "Find Teams works for a pet in no team")
end)

K.Test("Find Teams knows teams that name only the species", function()
    Open()
    local species = C_PetJournal.GetPetInfoByPetID(K.Pet("Cat"))
    local team = K.Team("Any cat", { "Iron Starlette" })
    BattleBuddyTeams.EditTeam(BattleBuddyDB, team.teamID, { pets = { species }, tags = { { speciesID = species } } })
    K.Later(function() BattleBuddyTeamsPanel.Search("") end)
    OpenMenu("Cat")
    K.Choose("Find Teams")
    K.Sees(BattleBuddyTeamsPanel.frame, "Any cat", "the teams")
end)

K.Test("putting a pet in a slot closes the question whether to release or cage it", function()
    K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Iron Starlette")
    local cat = K.Pet("Cat")
    for _, which in ipairs({ "BATTLE_PET_RELEASE", "BATTLE_PET_PUT_IN_CAGE" }) do
        K.Later(function() StaticPopup_Hide(which) end)
        StaticPopup_Show(which, "Cat", nil, cat)
        K.True(BattleBuddyLoadout.DropPet(1, K.Pet("Bombay Cat")), "another pet was not put in the slot")
        K.True(StaticPopup_Visible(which), "another pet closed " .. which)
        K.True(BattleBuddyLoadout.DropPet(1, cat), "the pet was not put in the slot")
        K.True(not StaticPopup_Visible(which), which .. " is still open")
    end
end)

K.Test("a pet that is being caged cannot be put in a slot", function()
    K.Open()
    K.FillSlots("Mechanical Squirrel", "Anubisath Idol", "Iron Starlette")
    local cat = K.Pet("Cat")
    K.Later(PetJournal_ClearPendingCage)
    PetJournal_SetPendingCage(cat)
    K.True(not BattleBuddyLoadout.DropPet(1, cat), "the pet was put in the slot")
    K.Equal(K.Pet("Mechanical Squirrel"), K.Slot(1), "the slot")
end)

K.Test("hurt, dead and wrapped pets are marked in the list", function()
    Open()
    local health = { [K.Pet("Cat")] = 0, [K.Pet("Bombay Cat")] = 1 }
    local stats = C_PetJournal.GetPetStats
    K.Stub(C_PetJournal, "GetPetStats", function(id)
        local now, maximum, power, speed, rarity = stats(id)
        return health[id] or now, maximum, power, speed, rarity
    end)
    K.Stub(C_PetJournal, "PetNeedsFanfare", function(id) return id == K.Pet("Iron Starlette") end)
    BattleBuddyPetList.Refresh()
    K.Pump()
    K.True(Row("Cat").dead:IsShown() and not Row("Cat").injured:IsShown(), "the dead pet")
    K.True(Row("Bombay Cat").injured:IsShown() and not Row("Bombay Cat").dead:IsShown(), "the hurt pet")
    K.True(not Row("Anubisath Idol").dead:IsShown() and not Row("Anubisath Idol").injured:IsShown(), "the healthy pet is marked")
    local gift = UIParent:CreateTexture()
    gift:SetTexture(COLLECTIONS_FANFARE_ICON)
    K.Equal(gift:GetTexture(), Row("Iron Starlette").icon:GetTexture(), "the wrapped pet's icon")
    K.True(Row("Anubisath Idol").icon:GetTexture() ~= gift:GetTexture(), "another pet is shown wrapped")
end)
