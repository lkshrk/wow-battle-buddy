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
    K.Equal("Showing 2 of " .. C_PetJournal.GetNumPets(), list.total:GetText(), "the total while searching")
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
    K.True(not filters.more:IsVisible() and filters.groups.families[1]:IsVisible(), "the folded filters")
    filters.toggle:Click()
    K.Pump()
    K.True(filters.more:IsVisible() and filters.groups.strong[1]:IsVisible(), "the filters did not open")
    K.True(list.scrollBox:GetTop() < top, "the list did not make room")
    K.True(#K.Rows(list.scrollBox) >= 8, "fewer than 8 pets beside the open filters")
    filters.toggle:Click()
    K.Pump()
    K.Equal(top, list.scrollBox:GetTop(), "the list after folding in")
end)

K.Test("family, level and quality narrow the list", function()
    local _, _, filters = Open()
    filters.toggle:Click()
    filters.levels.max:Click()
    K.True(not Names():find("Bombay Cat", 1, true), "a level 1 pet passed the level 25 filter: " .. Names())
    filters.levels.growing:Click()
    K.Equal("Bombay Cat, Cat", Names(), "young pets")
    filters.levels.any:Click()
    filters.groups.families[10]:Click()
    K.Equal("Clockwork Gnome, Iron Starlette, Mechanical Squirrel", Names(), "mechanical pets")
    K.Equal("Filters (1)", filters.toggle:GetText(), "the button")
    filters.groups.families[10]:Click()
    filters.groups.strong[1]:Click()
    K.True(#BattleBuddyPetList.results < C_PetJournal.GetNumPets(), "a strong ability filtered nothing")
    filters.groups.strong[1]:Click()
    filters.qualities[4]:Click()
    for _, pet in ipairs(BattleBuddyPetList.results) do K.Equal(4, pet.quality, "the quality of " .. pet.name) end
    filters.qualities[4]:Click()
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets after the second click")
    K.Equal("Filters", filters.toggle:GetText(), "the button without filters")
end)

K.Test("folded in, every filter is a chip that can be removed", function()
    local _, _, filters = Open()
    filters.toggle:Click()
    filters.levels.max:Click()
    filters.groups.strong[5]:Click()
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
    for family = 1, 4 do filters.groups.families[family]:Click(); filters.groups.strong[family]:Click(); filters.groups.tough[family]:Click() end
    filters.levels.max:Click()
    filters.qualities[3]:Click()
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
    filters.levels.max:Click()
    filters.groups.families[10]:Click()
    BattleBuddyPetList.SetSort("speed")
    K.Type(list.search, "gnome")
    K.Equal("Clockwork Gnome", Names(), "pets found")
    filters.reset:Click()
    K.Pump()
    K.Equal(C_PetJournal.GetNumPets(), #BattleBuddyPetList.results, "pets after Reset")
    K.Equal("", list.search:GetText(), "the search after Reset")
    K.Equal("Sort: Name", filters.sort:GetText(), "the order after Reset")
    K.True(not filters.reset:IsEnabled(), "Reset has nothing left to do")
end)

K.Test("the menus sort by a stat and hold the rarer filters", function()
    local _, _, filters = Open()
    K.BreedStats()
    BattleBuddyPetList.Refresh()
    K.Later(function() Menu.GetManager():CloseMenus() end)
    filters.toggle:Click()
    filters.sort:OpenMenu()
    K.Pump()
    K.Choose("Speed")
    K.Equal("Sort: Speed", filters.sort:GetText(), "the order")
    local results = BattleBuddyPetList.results
    for index = 2, #results do K.True(not results[index].owned or results[index - 1].speed >= results[index].speed, "the order of speed") end
    K.Team("Uses the cat", { "Cat" })
    BattleBuddyPetList.Refresh()
    filters.more:OpenMenu()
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
    for _, text in ipairs({ "Iron Starlette", "Level 25, uncommon mechanical, breed P/P", "Health", "Power", "Speed", "Elemental", "Magic",
        "Wind-Up", "Supercharge", "Card team", "This species comes as" }) do K.Sees(card, text, "the card") end
    K.Equal(6, #card.abilities, "ability fields")
    K.True(not K.Texts(card):find("100%% Hit Chance"), "the card says that abilities always hit")
    K.Sees(card, "50% Hit Chance. Rams the target", "an ability that can miss")
    for _, ability in ipairs(card.abilities) do K.True(not ability.text:GetText():find("^%s"), "a text starts with a space") end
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
    filters.groups.strong[strong]:Click()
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
    K.Equal(math.floor(frame.pets:GetLeft()), math.floor(card:GetLeft()), "its left edge")
end)
