local K = BBSim
local Tips = BattleBuddyBreedTips
local ALLY, ENEMY = Enum.BattlePetOwner.Ally, Enum.BattlePetOwner.Enemy
local SNAKE, SQUIRREL = 68, 39

-- The wild snake is a rare H/P at level 25, the squirrel a rare S/B.
local function Battle(options)
    local pets = K.Battle(options)
    local snake, squirrel = pets.pets[ENEMY][1], pets.pets[ALLY][1]
    for key, value in pairs({ speciesID = SNAKE, name = "Snake", level = 25, maximum = 1288, health = 1288, power = 231, speed = 260 }) do snake[key] = value end
    for key, value in pairs({ speciesID = SQUIRREL, level = 25, maximum = 1546, health = 1546, power = 257, speed = 289 }) do squirrel[key] = value end
    pets.Fire("PET_BATTLE_OPENING_START")
    pets.Fire("PET_BATTLE_OPENING_DONE")
    return pets
end

local function Hover(owner, index)
    K.Later(function() PetBattlePrimaryUnitTooltip:Hide() end)
    PetBattleUnitTooltip_Attach(PetBattlePrimaryUnitTooltip, "TOPRIGHT", PetBattleFrame.ActiveEnemy, "BOTTOMRIGHT", 0, 0)
    PetBattleUnitTooltip_UpdateForUnit(PetBattlePrimaryUnitTooltip, owner, index)
    PetBattlePrimaryUnitTooltip:Show()
    return Tips.card
end

K.Test("the breeds of both pets stand beside their stats and keep through the battle", function()
    local battle = Battle()
    local ally, enemy = BattleBuddyBattleStats.display.sides[1], BattleBuddyBattleStats.display.sides[2]
    K.Equal("S/B", ally.breed:GetText(), "the own pet's breed")
    K.Equal("H/P", enemy.breed:GetText(), "the wild pet's breed")
    battle.pets[ENEMY][1].speed = 130
    battle.Fire("PET_BATTLE_AURA_APPLIED", ENEMY, 1, 1)
    K.Equal("H/P", enemy.breed:GetText(), "the breed of a slowed pet")
    local name = PetBattleFrame.ActiveEnemy.Name
    K.True(enemy.breed:GetRight() <= name:GetRight() - name:GetStringWidth(), "the breed covers the enemy's name")
    name = PetBattleFrame.ActiveAlly.Name
    K.True(ally.breed:GetLeft() >= name:GetLeft() + name:GetStringWidth(), "the breed covers the own pet's name")
end)

K.Test("the next battle does not show the last one's breeds", function()
    Battle().Close()
    K.Battle()
    K.Equal("", BattleBuddyBattleStats.display.sides[2].breed:GetText() or "", "the breed of a pet with odd stats")
end)

K.Test("the tooltip in battle lists the breed, own copies and what each breed becomes", function()
    Battle()
    local card = Hover(ENEMY, 1)
    K.True(card:IsVisible(), "no breed block")
    for _, text in ipairs({ "Breed H/P", "You own: level 1", "Rare at level 25", "B/B", "1546", "289" }) do K.Sees(card, text, "the block") end
    K.Equal(3, select(2, K.Texts(card):gsub("%u/%u%s*\n|T", "")), "breeds listed")
    K.True(card:GetTop() <= PetBattlePrimaryUnitTooltip:GetBottom() + 3, "the block covers the tooltip")
    Hover(ALLY, 1)
    K.Sees(card, "Breed S/B", "the block")
    K.Sees(card, "You own: level", "the block")
    K.True(not K.Texts(card):find("B/B\n", 1, true), "the last pet's breeds stayed")
end)

K.Test("the breed block follows the battle info setting and another breed addon", function()
    Battle()
    local info, other, read, loaded = false, false, BattleBuddyConfig.GetSetting, C_AddOns.IsAddOnLoaded
    K.Stub(BattleBuddyConfig, "GetSetting", function(key) if key == "battleInfo" then return info end return read(key) end)
    K.Stub(C_AddOns, "IsAddOnLoaded", function(name) if name == "BattlePetBreedID" then return other end return loaded(name) end)
    local card = Hover(ENEMY, 1)
    K.True(not card or not card:IsShown(), "the block came although battle info is off")
    info = true
    K.True(Hover(ENEMY, 1):IsShown(), "no block with battle info on")
    other = true
    card = Hover(ENEMY, 1)
    K.True(not card or not card:IsShown(), "both addons show the breed")
    BattleBuddyBattleStats.Refresh()
    K.Equal("", BattleBuddyBattleStats.display.sides[2].breed:GetText() or "", "the breed beside a name the other addon extends")
end)

K.Test("the breed block stays off the pets to choose from", function()
    Battle()
    K.Later(function() PetBattlePrimaryUnitTooltip:Hide() end)
    PetBattleUnitTooltip_Attach(PetBattlePrimaryUnitTooltip, "BOTTOM", PetBattleFrame.BottomFrame.PetSelectionFrame.Pet2, "TOP", 0, 0)
    PetBattleUnitTooltip_UpdateForUnit(PetBattlePrimaryUnitTooltip, ALLY, 1)
    PetBattlePrimaryUnitTooltip:Show()
    K.True(Tips.card:GetBottom() >= PetBattlePrimaryUnitTooltip:GetTop() - 3, "the block hangs over the pet's button")
    Hover(ENEMY, 1)
    K.True(Tips.card:GetTop() <= PetBattlePrimaryUnitTooltip:GetBottom() + 3, "the block covers the next tooltip")
end)

K.Test("a hurt flying enemy keeps its breed after a reload", function()
    local battle = Battle()
    local snake = battle.pets[ENEMY][1]
    snake.family, snake.health = 3, 500
    Tips.events:GetScript("OnEvent")(Tips.events, "PLAYER_LOGIN")
    K.Equal("H/P", Tips.InBattle(ENEMY, 1), "the breed without the flying bonus")
    snake.health, snake.speed = 1288, 390
    Tips.events:GetScript("OnEvent")(Tips.events, "PLAYER_LOGIN")
    K.Equal("H/P", Tips.InBattle(ENEMY, 1), "the breed with the flying bonus")
end)

K.Test("own copies are read again after a pet is gone or gains a level", function()
    local read, gone = C_PetJournal.GetOwnedPetIDs, false
    local function Own() return table.concat(Tips.Lines(SNAKE), " "):find("You own", 1, true) ~= nil end
    local function Fire(event)
        K.True(Tips.events:IsEventRegistered(event), event .. " is not watched")
        Tips.events:GetScript("OnEvent")(Tips.events, event)
    end
    K.Later(function() Fire("PET_JOURNAL_LIST_UPDATE") end)
    K.Stub(C_PetJournal, "GetOwnedPetIDs", function() if gone then return {} end return read() end)
    for _, event in ipairs({ "PET_JOURNAL_PET_DELETED", "PET_BATTLE_LEVEL_CHANGED" }) do
        gone = false
        Fire("PET_JOURNAL_LIST_UPDATE")
        K.True(Own(), "the owned snake is missing")
        gone = true
        Fire(event)
        K.True(not Own(), "an outdated copy after " .. event)
    end
end)

K.Test("caged and linked pets name their breed", function()
    K.Later(function() BattlePetTooltip:Hide(); FloatingBattlePetTooltip:Hide() end)
    K.Later(function() GameTooltip:Hide() end)
    -- Blizzard puts the pet's tooltip where the item's tooltip is.
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    GameTooltip:SetPoint("CENTER")
    BattlePetToolTip_Show(SNAKE, 25, 3, 1546, 289, 260, "Snake")
    K.Sees(BattlePetTooltip, "Breed H/P", "the item tooltip")
    K.Sees(BattlePetTooltip, "Comes as B/B, H/H or H/P", "the item tooltip")
    K.True(not K.Texts(BattlePetTooltip):find("Rare at 25", 1, true), "a level 25 pet is projected")
    FloatingBattlePet_Show(SNAKE, 10, 3, 679, 116, 104, "Snake", "BattlePet-0-0")
    K.Sees(FloatingBattlePetTooltip, "Breed H/P", "the link's tooltip")
    K.Sees(FloatingBattlePetTooltip, "Rare at 25", "the link's tooltip")
    BattlePetToolTip_Show(SNAKE, 1, 3, 0, 0, 0, "Snake")
    K.True(not K.Texts(BattlePetTooltip):find("Breed", 1, true), "a pet without stats got a breed")
    K.Sees(BattlePetTooltip, "Comes as", "the item tooltip")
end)
