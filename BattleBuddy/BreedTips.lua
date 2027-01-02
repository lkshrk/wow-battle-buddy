BattleBuddyBreedTips = {}

local Tips = BattleBuddyBreedTips
local Breeds, Theme, Loadout, Compatibility = BattleBuddyBreeds, BattleBuddyTheme, BattleBuddyLoadout, BattleBuddyCompatibility
local Public, Read = Compatibility.PublicValueOfType, Loadout.Call
local FLYING, WIDTH, ROW = 3, 260, 13
local STATS = { "health", "power", "speed" }
local CROPS = { health = "32:64:32:64", power = "0:32:0:32", speed = "0:32:32:64" }
local fighters, copies = {}, {}
local card

local function Number(value) return Public(value, "number") end
local function Battle(name, ...) return Read(C_PetBattles and C_PetBattles[name], ...) end

-- Two addons writing the same lines into one tooltip would show everything twice.
local function Other() return Read(C_AddOns and C_AddOns.IsAddOnLoaded, "BattlePetBreedID") == true end

local function Fighter(owner, index)
    local enemy = owner == Enum.BattlePetOwner.Enemy
    local pet = { species = Number(Battle("GetPetSpeciesID", owner, index)), level = Number(Battle("GetLevel", owner, index)),
        health = Number(Battle("GetMaxHealth", owner, index)), power = Number(Battle("GetPower", owner, index)),
        speed = Number(Battle("GetSpeed", owner, index)), wild = enemy and Battle("IsWildBattle") == true }
    local quality, now = Number(Battle("GetBreedQuality", owner, index)), Number(Battle("GetHealth", owner, index))
    -- Battles count quality from zero, everything else from one.
    pet.quality = quality and quality + 1
    pet.flying = Number(Battle("GetPetType", owner, index)) == FLYING and now ~= nil and pet.health ~= nil and now > pet.health / 2
    pet.breeds = Breeds.FindInBattle(pet)
    return pet
end

--- Stats change during a battle, so the breeds are worked out when it starts.
local function Snapshot()
    fighters = {}
    for _, owner in ipairs({ Enum.BattlePetOwner.Ally, Enum.BattlePetOwner.Enemy }) do
        fighters[owner] = {}
        for index = 1, Number(Battle("GetNumPets", owner)) or 0 do fighters[owner][index] = Fighter(owner, index) end
    end
end

--- The breed of a pet in the running battle, or nothing when it is not certain enough to name.
function Tips.InBattle(owner, index)
    if not next(fighters) and Battle("IsInBattle") == true then Snapshot() end
    local pet = fighters[owner] and fighters[owner][index]
    return pet and Breeds.Text(pet.breeds), pet
end

--- The breed to write beside a fighter's name, unless another addon already does.
function Tips.Beside(owner, index)
    return not Other() and Tips.InBattle(owner, index) or nil
end

local function Copies(species)
    if copies[species] then return copies[species] end
    local found = {}
    if (Number((Read(C_PetJournal and C_PetJournal.GetNumCollectedInfo, species))) or 0) > 0 then
        for _, id in ipairs(Public(Read(C_PetJournal.GetOwnedPetIDs), "table") or {}) do
            local kind, _, level = Read(C_PetJournal.GetPetInfoByPetID, id)
            if Number(kind) == species then
                local _, health, power, speed, quality = Read(C_PetJournal.GetPetStats, id)
                local breeds = Breeds.Find(species, Number(level), Number(quality), Number(health), Number(power), Number(speed))
                found[#found + 1] = "level " .. (Number(level) or "?") .. (#breeds > 0 and " " .. Breeds.Text(breeds) or "")
            end
        end
    end
    copies[species] = found
    return found
end

local function Stat(name, value)
    return "|TInterface\\PetBattles\\PetBattle-StatIcons:12:12:0:0:64:64:" .. CROPS[name] .. "|t " .. value
end

--- What the tooltips of caged and linked pets say about the breed.
function Tips.Lines(species, level, quality, health, power, speed)
    local breeds, possible, lines = Breeds.Find(species, level, quality, health, power, speed), Breeds.Possible(species), {}
    if #breeds > 0 then lines[1] = "Breed " .. Breeds.Text(breeds) end
    if #breeds == 1 and level ~= 25 then
        local best = { Breeds.At25(species, breeds[1]) }
        for index, name in ipairs(STATS) do best[index] = Stat(name, best[index]) end
        lines[#lines + 1] = "Rare at 25:  " .. table.concat(best, "  ")
    end
    if #possible > 1 and (#breeds ~= 1 or #possible < #Breeds.names) then
        lines[#lines + 1] = "Comes as " .. (#possible == #Breeds.names and "every breed" or Breeds.Text(possible))
    end
    local own = Copies(species)
    if #own > 0 then lines[#lines + 1] = "You own: " .. table.concat(own, ", ") end
    return lines
end

local function Extend(tooltip, species, level, quality, health, power, speed)
    species, quality = Number(species), Number(quality)
    if not species or not tooltip or not tooltip.AddLine or not tooltip:IsShown() or Other() then return end
    local lines = Tips.Lines(species, Number(level), quality and quality + 1, Number(health), Number(power), Number(speed))
    for index, line in ipairs(lines) do
        local r, g, b = 1, 1, 1
        if index == 1 and line:match("^Breed") then r, g, b = 1, 0.82, 0 end
        tooltip:AddLine(line, r, g, b, true)
    end
end

local function Row(index)
    local row = { name = Theme.Text(card, "GameFontHighlightSmall", nil, 40) }
    row.name:SetPoint("TOPLEFT", 14, 0)
    for column, stat in ipairs(STATS) do
        row[stat] = Theme.Text(card, "GameFontHighlightSmall", nil, 56)
        row[stat]:SetPoint("LEFT", row.name, "LEFT", 50 + (column - 1) * 60, 0)
    end
    card.rows[index] = row
    return row
end

local function Create()
    card = Theme.Card(UIParent, WIDTH, 60)
    Tips.card = card
    card:SetFrameStrata("TOOLTIP")
    card.rows = {}
    card.breed = Theme.Text(card, "GameFontNormal", "accent", WIDTH - 24)
    card.breed:SetPoint("TOPLEFT", 12, -10)
    card.own = Theme.Text(card, "GameFontHighlightSmall", "muted", WIDTH - 24)
    card.own:SetWordWrap(true)
    card.own:SetMaxLines(3)
    card.own:SetPoint("TOPLEFT", 12, -28)
    card.title = Theme.Text(card, "GameFontHighlightSmall", "muted", WIDTH - 24)
end

--- The breed block below the game's tooltip of a pet in battle.
function Tips.Show(tooltip, owner, index)
    if card then card:Hide() end
    if not BattleBuddyConfig.GetSetting("battleInfo") or Other() then return end
    local text, pet = Tips.InBattle(Number(owner), Number(index))
    if not pet or not pet.species then return end
    local possible, own = Breeds.Possible(pet.species), Copies(pet.species)
    if not text and #possible == 0 and #own == 0 then return end
    if not card then Create() end
    card:SetParent(tooltip)
    card:ClearAllPoints()
    if tooltip:GetPoint(1) == "BOTTOM" then card:SetPoint("BOTTOMLEFT", tooltip, "TOPLEFT", 0, -2)
    else card:SetPoint("TOPLEFT", tooltip, "BOTTOMLEFT", 0, 2) end
    card.breed:SetText(text and "Breed " .. text or "Breed unknown")
    card.own:SetText(#own > 0 and "You own: " .. table.concat(own, ", ") or "You own none")
    local top = 30 + math.max(12, card.own:GetStringHeight())
    card.title:SetShown(#possible > 0)
    card.title:SetPoint("TOPLEFT", 12, -top - 4)
    card.title:SetText("Rare at level 25")
    for line = 1, math.max(#possible, #card.rows) do
        local row, name = card.rows[line] or Row(line), possible[line]
        local stats, current = {}, false
        if name then
            stats.health, stats.power, stats.speed = Breeds.At25(pet.species, name)
            for _, breed in ipairs(pet.breeds) do current = current or breed == name end
        end
        row.name:SetText(name or "")
        row.name:SetPoint("TOPLEFT", 14, -top - 6 - line * ROW)
        Theme.Paint(row.name, current and "accent" or "text")
        for _, stat in ipairs(STATS) do
            row[stat]:SetText(stats[stat] and Stat(stat, stats[stat]) or "")
            Theme.Paint(row[stat], current and "accent" or "text")
        end
    end
    card:SetHeight(top + 10 + (#possible > 0 and (#possible + 1) * ROW + 2 or 0))
    card:Show()
end

Tips.events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE", "PET_JOURNAL_LIST_UPDATE",
    "PET_JOURNAL_PET_DELETED", "PET_BATTLE_LEVEL_CHANGED" }) do
    Tips.events:RegisterEvent(event)
end
Tips.events:SetScript("OnEvent", function(_, event)
    if event == "PET_BATTLE_CLOSE" then fighters = {}
    elseif event ~= "PLAYER_LOGIN" and event ~= "PET_BATTLE_OPENING_START" then copies = {}
    elseif Battle("IsInBattle") == true then Snapshot() end
end)
if PetBattleUnitTooltip_UpdateForUnit then hooksecurefunc("PetBattleUnitTooltip_UpdateForUnit", Tips.Show) end
if BattlePetToolTip_Show then
    hooksecurefunc("BattlePetToolTip_Show", function(...) Extend(BattlePetTooltip, ...) end)
end
if FloatingBattlePet_Show then
    hooksecurefunc("FloatingBattlePet_Show", function(...) Extend(FloatingBattlePetTooltip, ...) end)
end
