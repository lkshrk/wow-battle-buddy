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
        BattleBuddyPetList.Reset()
        BattleBuddyPetFilters.SetOpen(false)
        BattleBuddyPetCard.Hide()
    end)
    return frame, BattleBuddyPetList.frame, BattleBuddyPetFilters.frame
end

local function Pick(filters, key, ...)
    K.Later(function() Menu.GetManager():CloseMenus() end)
    for index = 1, select("#", ...) do
        filters.picks[key]:OpenMenu()
        K.Pump()
        K.Choose((select(index, ...)))
        Menu.GetManager():CloseMenus()
        K.Pump()
    end
end

local function Family(family)
    return ("|T%s:16:16|t %s"):format(BattleBuddyTheme.FamilyIcon(family), BattleBuddyTheme.families[family])
end

K.Test("the pet list shows the journal's pets in two columns", function()
    local frame, list = Open()
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets in the list")
    local rows = K.Rows(list.scrollBox)
    K.True(#rows >= 10, "only " .. #rows .. " rows are drawn")
    local columns, bottom = {}, list.scrollBox:GetBottom()
    for _, row in ipairs(rows) do
        columns[math.floor(row:GetLeft() + 0.5)] = true
        K.True(row:GetLeft() >= frame.pets:GetLeft() and row:GetRight() <= frame.pets:GetRight(), "a row leaves the shelf")
    end
    local count = 0
    for _ in pairs(columns) do count = count + 1 end
    K.Equal(2, count, "columns")
    K.True(math.floor((list.scrollBox:GetTop() - bottom + 1) / 38) * 2 >= 14, "no room for 14 pets")
    local row = Row("Anubisath Idol")
    K.Equal("25", row.level:GetText(), "the level")
    K.Equal("Uncommon Humanoid", row.kind:GetText(), "the second line")
    K.True(row.face.texture:GetTexture(), "the row has no icon")
end)

K.Test("the number of pets is plain text", function()
    local _, list = Open()
    local owned = 0
    for _, pet in ipairs(BattleBuddyPetList.results) do if pet.owned then owned = owned + 1 end end
    K.Equal("Total pets: " .. owned, list.total:GetText(), "the total")
    K.Type(list.search, "cat")
    K.Equal("Bombay Cat, Cat", Names(), "pets found")
    K.Equal("Showing 2, total pets: " .. owned, list.total:GetText(), "the total while searching")
    K.Type(list.search, "no such pet")
    K.Sees(list, "No pet matches.", "the empty list")
    K.Type(list.search, "")
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets after clearing the search")
    K.True(not list.empty:IsShown(), "the empty text stayed")
end)

K.Test("a stat comparison in the search filters and a bad one turns red", function()
    local _, list = Open()
    K.Type(list.search, "health>100000")
    K.Equal("", Names(), "pets with that much health")
    K.Type(list.search, "health>nonsense")
    local red, green = list.search:GetTextColor()
    K.True(red > 0.9 and green < 0.5, "a bad comparison is not red")
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets while the comparison is unfinished")
end)

K.Test("the filters fold out between the search and the list", function()
    local _, list, filters = Open()
    local top = list.scrollBox:GetTop()
    K.True(not filters.picks.show:IsVisible() and filters.families[1]:IsVisible(), "the folded filters")
    filters.toggle:Click()
    K.Pump()
    K.True(filters.picks.show:IsVisible() and filters.picks.strong:IsVisible(), "the filters did not open")
    K.True(list.scrollBox:GetTop() < top, "the list did not make room")
    K.True(#K.Rows(list.scrollBox) >= 8, "fewer than 8 pets beside the open filters")
    filters.toggle:Click()
    K.Pump()
    K.Equal(top, list.scrollBox:GetTop(), "the list after folding in")
end)

K.Test("family, level and quality narrow the list", function()
    local _, _, filters = Open()
    filters.toggle:Click()
    Pick(filters, "level", "25")
    K.True(not Names():find("Bombay Cat", 1, true), "a level 1 pet passed the level 25 filter: " .. Names())
    Pick(filters, "level", "1-24")
    K.Equal("Bombay Cat, Cat", Names(), "young pets")
    Pick(filters, "level", "Any")
    filters.families[10]:Click()
    K.Equal("Clockwork Gnome, Iron Starlette, Mechanical Squirrel", Names(), "mechanical pets")
    K.Equal("Filters (1)", filters.toggle:GetText(), "the button")
    filters.families[10]:Click()
    Pick(filters, "strong", Family(1))
    K.True(#BattleBuddyPetList.results < C_PetJournal.GetNumPets(), "a strong ability filtered nothing")
    Pick(filters, "strong", Family(1))
    Pick(filters, "quality", "Rare")
    for _, pet in ipairs(BattleBuddyPetList.results) do K.Equal(4, pet.quality, "the quality of " .. pet.name) end
    Pick(filters, "quality", "Any")
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets of any quality")
    K.Equal("Filters", filters.toggle:GetText(), "the button without filters")
end)

K.Test("folded in, every filter is a chip that can be removed", function()
    local _, _, filters = Open()
    filters.toggle:Click()
    Pick(filters, "level", "25")
    Pick(filters, "strong", Family(5))
    K.True(not filters.line:IsVisible(), "chips beside the open filters")
    filters.toggle:Click()
    K.Pump()
    K.Equal("Strong against Critter", filters.chips[1].label:GetText(), "the first chip")
    K.Equal("Level 25", filters.chips[2].label:GetText(), "the second chip")
    K.True(not filters.chips[3] or not filters.chips[3]:IsShown(), "a third chip")
    filters.chips[1]:Click()
    K.Pump()
    K.Equal(nil, next(BattleBuddyPetList.filters.strong), "the removed filter")
    K.Equal("Level 25", filters.chips[1].label:GetText(), "the remaining chip")
    filters.chips[1]:Click()
    K.Pump()
    K.True(not filters.chips[1]:IsVisible() and not filters.reset:IsVisible(), "the chip line stayed")
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets without filters")
end)

K.Test("many filters do not run out of the shelf", function()
    local frame, _, filters = Open()
    filters.toggle:Click()
    for family = 1, 4 do filters.families[family]:Click(); Pick(filters, "strong", Family(family)); Pick(filters, "tough", Family(family)) end
    Pick(filters, "level", "25")
    Pick(filters, "quality", "Uncommon")
    BattleBuddyPetFilters.SetOpen(false)
    K.Pump()
    for _, chip in ipairs(filters.chips) do
        if chip:IsShown() then K.True(chip:GetRight() <= filters.reset:GetLeft(), chip.label:GetText() .. " lies on Reset") end
    end
    K.Sees(filters, "4 families", "the chips")
    K.True(filters.reset:GetRight() <= frame.pets:GetRight(), "Reset leaves the shelf")
end)

K.Test("Reset brings every pet back", function()
    local _, list, filters = Open()
    filters.toggle:Click()
    Pick(filters, "level", "25")
    filters.families[10]:Click()
    BattleBuddyPetList.SetSort("speed")
    K.Type(list.search, "gnome")
    K.Equal("Clockwork Gnome", Names(), "pets found")
    filters.reset:Click()
    K.Pump()
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets after Reset")
    K.Equal("", list.search:GetText(), "the search after Reset")
    K.Equal("Name", filters.picks.sort:GetText(), "the order after Reset")
    K.True(not filters.reset:IsEnabled(), "Reset has nothing left to do")
end)

K.Test("the menus sort by a stat and hold the rarer filters", function()
    local _, _, filters = Open()
    K.BreedStats()
    BattleBuddyPetList.Refresh()
    K.Later(function() Menu.GetManager():CloseMenus() end)
    filters.toggle:Click()
    filters.picks.sort:OpenMenu()
    K.Pump()
    K.Choose("Speed")
    K.Equal("Speed", filters.picks.sort:GetText(), "the order")
    local results = BattleBuddyPetList.results
    for index = 2, #results do K.True(not results[index].owned or results[index - 1].speed >= results[index].speed, "the order of speed") end
    K.Team("Uses the cat", { "Cat" })
    BattleBuddyPetList.Refresh()
    filters.picks.show:OpenMenu()
    K.Pump()
    K.Choose("In a team")
    K.True(Names():find("Cat", 1, true) and #results > #BattleBuddyPetList.results, "pets in a team: " .. Names())
    K.Equal("Filters (1)", filters.toggle:GetText(), "the button")
    BattleBuddyPetList.SetFilter("team", nil)
    BattleBuddyPetList.filters.breeds["B/B"] = true
    BattleBuddyPetList.ApplyFilters()
    for _, pet in ipairs(BattleBuddyPetList.results) do K.Equal("B/B", pet.breeds[1], "the breed of " .. pet.name) end
    K.True(#BattleBuddyPetList.results > 0, "no pet has the breed")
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

K.Test("a double click calls and dismisses a pet", function()
    Open()
    local calls = {}
    local current
    K.Later(function() BattleBuddyPetList.selectedPetID = nil end)
    K.Stub(C_PetJournal, "PetIsSummonable", function() return true end)
    K.Stub(C_PetJournal, "GetSummonedPetGUID", function() return current end)
    K.Stub(C_PetJournal, "SummonPetByGUID", function(id)
        calls[#calls + 1] = id
        current = current ~= id and id or nil
        A_Admin.FireEvent("COMPANION_UPDATE", "CRITTER")
    end)
    local function DoubleClick(name)
        local row = Row(name)
        row:GetScript("OnDoubleClick")(row, "LeftButton")
        K.Pump()
    end
    DoubleClick("Iron Starlette")
    K.Equal(K.Pet("Iron Starlette"), calls[1], "the summoned pet")
    K.True(Row("Iron Starlette").state:GetText() == "Summoned", "the row is not marked as summoned")
    DoubleClick("Iron Starlette")
    K.Equal(2, #calls, "calls after the second double click")
    K.True(Row("Iron Starlette").state:GetText() ~= "Summoned", "the row stays marked after dismissing")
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
    K.Equal("Dead", Row("Cat").state:GetText(), "the dead pet")
    K.Equal("Hurt", Row("Bombay Cat").state:GetText(), "the hurt pet")
    K.Equal("New", Row("Iron Starlette").state:GetText(), "the wrapped pet")
    K.Equal("", Row("Anubisath Idol").state:GetText() or "", "the healthy pet")
    local gift = UIParent:CreateTexture()
    gift:SetTexture(COLLECTIONS_FANFARE_ICON)
    K.Equal(gift:GetTexture(), Row("Iron Starlette").face.texture:GetTexture(), "the wrapped pet's icon")
    K.True(Row("Anubisath Idol").face.texture:GetTexture() ~= gift:GetTexture(), "another pet is shown wrapped")
end)

local function Hover(row)
    row:GetScript("OnEnter")(row)
    K.Pump(0.5)
    return BattleBuddyPetCard.frame
end

K.Test("hovering a pet opens its card over the other shelf", function()
    local frame = Open()
    K.BreedStats()
    BattleBuddyPetList.Refresh()
    K.Team("Card team", { "Iron Starlette" })
    BattleBuddyPetList.Refresh()
    local row = Row("Iron Starlette")
    row:GetScript("OnEnter")(row)
    K.True(not BattleBuddyPetCard.frame or not BattleBuddyPetCard.frame:IsShown(), "the card came without a delay")
    K.Pump(0.5)
    local card = BattleBuddyPetCard.frame
    K.True(card and card:IsVisible(), "no card")
    K.Equal(math.floor(frame.shelf:GetLeft()), math.floor(card:GetLeft()), "its left edge")
    K.True(card:GetRight() <= frame.shelf:GetRight() + 1 and card:GetBottom() >= frame.shelf:GetBottom() - 1, "the card leaves the shelf")
    K.True(card:GetWidth() <= 300 and card:GetHeight() <= 270, "the card is too big: " .. card:GetWidth() .. " x " .. card:GetHeight())
    for _, text in ipairs({ "Iron Starlette", "Level 25, uncommon mechanical", "Breed P/P", "Weak to", "Elemental", "Resists", "Magic",
        "Wind-Up", "Supercharge", "Card team", "Comes as" }) do K.Sees(card, text, "the card") end
    K.Equal(6, #card.abilities, "ability fields")
    row:GetScript("OnLeave")(row)
    K.Pump(0.5)
    K.True(not card:IsShown(), "the card stayed")
end)

K.Test("the card follows the mouse and leaves for a menu or a drag", function()
    Open()
    local first, second = Row("Iron Starlette"), Row("Cat")
    local card = Hover(first)
    first:GetScript("OnLeave")(first)
    second:GetScript("OnEnter")(second)
    K.Equal("Cat", card.name:GetText(), "the card of the next pet")
    K.Pump(0.5)
    K.True(card:IsShown(), "the first pet's card closed the second's")
    K.Later(ClearCursor)
    second:GetScript("OnDragStart")(second)
    K.True(not card:IsShown(), "the card covers the shelf while dragging")
    Hover(first)
    K.True(not card:IsShown(), "a card opened while a pet is on the cursor")
    ClearCursor()
    Hover(first)
    K.True(card:IsShown(), "no card after the drag")
    K.Later(function() Menu.GetManager():CloseMenus() end)
    first:Click("RightButton")
    K.True(not card:IsShown(), "the card covers the menu")
end)

K.Test("passing over pets quickly opens no card", function()
    Open()
    BattleBuddyPetCard.Hide()
    local row = Row("Cat")
    row:GetScript("OnEnter")(row)
    row:GetScript("OnLeave")(row)
    K.Pump(0.6)
    K.True(not BattleBuddyPetCard.frame or not BattleBuddyPetCard.frame:IsShown(), "a card opened")
end)

K.Test("the card names other copies and marks what the filter asks for", function()
    local _, _, filters = Open()
    K.BreedStats()
    local cat = K.Pet("Cat")
    local read = BattleBuddyCompatibility.ReadPetCollection
    K.Stub(BattleBuddyCompatibility, "ReadPetCollection", function()
        local pets = read()
        for _, pet in ipairs(pets) do
            if pet.name == "Bombay Cat" then
                for _, other in ipairs(pets) do if other.petID == cat then pet.speciesID = other.speciesID end end
            end
        end
        return pets
    end)
    BattleBuddyPetList.Refresh()
    K.Sees(Hover(Row("Cat")), "You also own: level 1", "the card")
    local strong
    for _, ability in ipairs(BattleBuddyPetCard.frame.abilities) do strong = strong or ability.against end
    K.True(strong, "no ability is strong against anything")
    BattleBuddyPetFilters.SetOpen(true)
    Pick(filters, "strong", Family(strong))
    BattleBuddyPetCard.Hide()
    Hover(Row("Cat"))
    for _, ability in ipairs(BattleBuddyPetCard.frame.abilities) do
        K.Equal(ability.against == strong, ability.matches, "the mark on " .. tostring(ability.name:GetText()))
    end
end)

K.Test("a pet you do not own has a card without stats", function()
    Open()
    local read = BattleBuddyCompatibility.ReadPetCollection
    K.Stub(BattleBuddyCompatibility, "ReadPetCollection", function()
        local pets = read()
        for _, pet in ipairs(pets) do
            if pet.name == "Cat" then
                pet.owned, pet.petID, pet.level, pet.quality, pet.health, pet.currentHealth = false, nil, nil, nil, nil, nil
                pet.power, pet.speed, pet.breeds = nil, nil, {}
            end
        end
        return pets
    end)
    BattleBuddyPetList.Refresh()
    K.Equal("Beast, not owned", Row("Cat").kind:GetText(), "the row")
    local card = Hover(Row("Cat"))
    K.Sees(card, "Beast, not owned", "the card")
    K.True(not card.stats.health:IsShown(), "the card shows health")
    K.True(not K.Texts(card):find("Drag to", 1, true), "the card offers to drag it")
end)

K.Test("hovering a pet in a slot opens its card too", function()
    Open()
    K.FillSlots("Iron Starlette")
    BattleBuddyPetList.Refresh()
    local face = BattleBuddyStage.cards[1].pet
    K.Equal("Iron Starlette", Hover(face).name:GetText(), "the card")
    K.True(not K.Texts(BattleBuddyPetCard.frame):find("Drag to", 1, true), "the card offers to drag a pet that is in a slot")
    K.FillSlots("Cat")
    K.Equal("Cat", BattleBuddyPetCard.frame.name:GetText(), "the card after the slot changed")
    face:GetScript("OnLeave")(face)
    K.Pump(0.5)
    K.True(not BattleBuddyPetCard.frame:IsShown(), "the card stayed")
end)

K.Test("a queued pet's card opens over the pet list", function()
    local frame = Open()
    BattleBuddyWindow.SelectView("queue")
    K.Later(function() BattleBuddyDB.levelingQueue.entries = {}; BattleBuddyWindow.SelectView("teams") end)
    BattleBuddyQueue.Add(BattleBuddyDB, BattleBuddyQueue.ReadPets(BattleBuddyDB, K.Pet("Cat")), K.Pet("Cat"))
    BattleBuddyQueuePanel.Refresh()
    K.Pump()
    local card = Hover(K.Rows(BattleBuddyQueuePanel.frame.scrollBox)[1])
    K.Equal(math.floor(frame.pets:GetRight()), math.floor(card:GetRight()), "its right edge")
end)

K.Test("an open card stays and shows what changed when the journal updates", function()
    Open()
    local card = Hover(Row("Cat"))
    K.Equal("Cat", card.name:GetText(), "the card")
    A_Admin.FireEvent("COMPANION_UPDATE", "CRITTER")
    K.Pump(0.5)
    K.True(card:IsShown(), "calling a pet closed the card")
    local stats, cat = C_PetJournal.GetPetStats, K.Pet("Cat")
    K.Stub(C_PetJournal, "GetPetStats", function(id)
        local now, maximum, power, speed, rarity = stats(id)
        return id == cat and 1 or now, maximum, power, speed, rarity
    end)
    A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE")
    K.Pump(0.5)
    K.True(card:IsShown(), "a journal update closed the card")
    K.Equal("1 / ", (card.stats.health.value:GetText():match("^1 / ")), "the card's health")
    K.Equal("Hurt", Row("Cat").state:GetText(), "the row")
end)

K.Test("a burst of journal updates reads the pets once, calling a pet not at all", function()
    Open()
    local refresh, count = BattleBuddyPetList.Refresh, 0
    K.Stub(BattleBuddyPetList, "Refresh", function() count = count + 1; refresh() end)
    for _ = 1, 5 do A_Admin.FireEvent("PET_JOURNAL_LIST_UPDATE") end
    K.Pump(0.5)
    K.Equal(1, count, "reads after five updates")
    local cat = K.Pet("Cat")
    K.Stub(C_PetJournal, "GetSummonedPetGUID", function() return cat end)
    A_Admin.FireEvent("COMPANION_UPDATE", "CRITTER")
    K.Pump(0.5)
    K.Equal(1, count, "reads after a pet was called")
    K.Equal("Summoned", Row("Cat").state:GetText(), "the called pet")
end)

K.Test("a pet you do not own shows neither level nor breed", function()
    Open()
    K.BreedStats()
    BattleBuddyPetList.Refresh()
    local missing
    for _, pet in ipairs(BattleBuddyPetList.results) do if not pet.owned then missing = pet end end
    K.True(missing, "the journal has no missing pet")
    K.Equal(nil, missing.level, "its level")
    K.Equal("", Row(missing.name).level:GetText() or "", "the row's level")
    K.Equal("", Row(missing.name).breed:GetText() or "", "the row's breed")
end)

K.Test("no card opens beside an open menu", function()
    Open()
    K.Later(function() Menu.GetManager():CloseMenus() end)
    Row("Cat"):Click("RightButton")
    K.Pump()
    Hover(Row("Iron Starlette"))
    K.True(not BattleBuddyPetCard.frame or not BattleBuddyPetCard.frame:IsShown(), "a card opened")
end)

K.Test("folded in, the order is a chip too", function()
    local _, _, filters = Open()
    BattleBuddyPetList.SetSort("speed")
    K.Pump()
    K.Equal("Sorted by speed", filters.chips[1] and filters.chips[1].label:GetText(), "the chip")
    K.True(filters.chips[1]:IsVisible() and filters.reset:IsVisible(), "the chip line is hidden")
    K.Equal("Filters", filters.toggle:GetText(), "the button")
    filters.chips[1]:Click()
    K.Pump()
    K.Equal("name", BattleBuddyPetList.sort, "the order")
end)

K.Test("the card spells out every breed a young pet can have", function()
    Open()
    local read = BattleBuddyCompatibility.ReadPetCollection
    K.Stub(BattleBuddyCompatibility, "ReadPetCollection", function()
        local pets = read()
        for _, pet in ipairs(pets) do if pet.name == "Cat" then pet.breeds = { "H/P", "H/S", "H/B" } end end
        return pets
    end)
    BattleBuddyPetList.Refresh()
    local breed = Hover(Row("Cat")).breed
    K.Equal("Breed H/P, H/S or H/B", breed:GetText(), "the breeds")
    K.True(breed:GetStringWidth() <= breed:GetWidth(), "the breeds are cut off")
end)

K.Test("More lists the pets you lack and those in no team", function()
    local _, _, filters = Open()
    K.Later(function() Menu.GetManager():CloseMenus() end)
    K.Team("Uses the cat", { "Cat" })
    BattleBuddyPetList.Refresh()
    filters.toggle:Click()
    Pick(filters, "show", "Not owned")
    K.True(#BattleBuddyPetList.results > 0, "no missing pet")
    for _, pet in ipairs(BattleBuddyPetList.results) do K.True(not pet.owned, pet.name .. " is owned") end
    Pick(filters, "show", "Not owned")
    K.Equal(nil, BattleBuddyPetList.filters.owned, "the filter after a second click")
    Pick(filters, "show", "In no team")
    K.True(#BattleBuddyPetList.results > 0, "no pet outside a team")
    for _, pet in ipairs(BattleBuddyPetList.results) do K.True(pet.name ~= "Cat", "the cat is in a team") end
end)

K.Test("the card says where a pet comes from and whether it can be traded", function()
    Open()
    local info, tradeable = C_PetJournal.GetPetInfoBySpeciesID, false
    K.Stub(C_PetJournal, "GetPetInfoBySpeciesID", function(species)
        local name, icon, family, creature, _, text, wild, battle = info(species)
        return name, icon, family, creature, "|cFFFFD200Drop:|r Ragnaros|n|cFFFFD200Zone:|r Molten Core", text, wild, battle, true
    end)
    K.Stub(C_PetJournal, "PetIsTradable", function() return tradeable end)
    local card = Hover(Row("Cat"))
    K.Sees(card, "Ragnaros", "the source")
    K.Sees(card, "Molten Core", "the source's zone")
    K.Equal("Not tradeable", card.trade:GetText(), "a pet bound to you")
    tradeable = true
    BattleBuddyPetCard.Hide()
    K.Equal("Tradeable", Hover(Row("Cat")).trade:GetText(), "a pet you can cage")
end)

K.Test("the card of a low row stays inside the window", function()
    local frame = Open()
    local rows = K.Rows(BattleBuddyPetList.frame.scrollBox)
    local card = Hover(rows[#rows])
    K.True(card:GetBottom() >= frame.shelf:GetBottom() - 1 and card:GetTop() <= frame.shelf:GetTop() + 1, "the card leaves the shelf")
end)

K.Test("the filters form a grid of equal buttons", function()
    local _, list, filters = Open()
    filters.toggle:Click()
    K.Pump()
    local buttons, columns = { filters.toggle, filters.reset }, {}
    for _, pick in pairs(filters.picks) do buttons[#buttons + 1] = pick end
    K.Equal(9, #buttons, "buttons")
    for _, button in ipairs(buttons) do
        K.Equal(112, math.floor(button:GetWidth() + 0.5), "the width of " .. button:GetText())
        columns[math.floor(button:GetLeft() + 0.5)] = true
        K.True(button:GetBottom() >= list.scrollBox:GetTop(), button:GetText() .. " lies on the list")
    end
    local count = 0
    for _ in pairs(columns) do count = count + 1 end
    K.Equal(4, count, "columns")
end)

K.Test("the buttons beside the target and the loaded team line up", function()
    local frame = Open()
    for _, pair in ipairs({ { frame.strip.revive, frame.stage.save }, { frame.strip.findBattle, frame.stage.saveAs } }) do
        K.Equal(math.floor(pair[1]:GetLeft() + 0.5), math.floor(pair[2]:GetLeft() + 0.5), "the left edge")
        K.Equal(math.floor(pair[1]:GetRight() + 0.5), math.floor(pair[2]:GetRight() + 0.5), "the right edge")
        K.Equal(math.floor(pair[1]:GetHeight() + 0.5), math.floor(pair[2]:GetHeight() + 0.5), "the height")
    end
end)

K.Test("Shift adds what the abilities do to the card", function()
    Open()
    local held = false
    K.Stub(_G, "IsShiftKeyDown", function() return held end)
    local card = Hover(Row("Iron Starlette"))
    local width = card:GetWidth()
    K.Sees(card, "Hold Shift", "the card")
    K.True(not K.Texts(card):find("Rams the target", 1, true), "the small card explains abilities")
    held = true
    A_Admin.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    K.Sees(card, "50% Hit Chance. Rams the target", "the card with Shift")
    K.True(not K.Texts(card):find("100%% Hit Chance"), "the card says that abilities always hit")
    local shelf = BattleBuddyWindow.frame.shelf
    K.True(card:GetRight() <= shelf:GetRight() + 1 and card:GetBottom() >= shelf:GetBottom() - 1, "the card leaves the shelf")
    for _, cell in ipairs(card.abilities) do
        K.True(cell.text:GetBottom() >= cell:GetBottom() - 1, cell.name:GetText() .. "'s text leaves its box")
    end
    held = false
    A_Admin.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
    K.Equal(width, card:GetWidth(), "the width without Shift")
end)
