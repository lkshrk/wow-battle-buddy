BattleBuddyPetCard = {}

local Card = BattleBuddyPetCard
local Theme, Query, C = BattleBuddyTheme, BattleBuddyPetQuery, BattleBuddyCompatibility
local OPEN_DELAY, CLOSE_DELAY, WIDTH, WIDE = 0.3, 0.05, 300, 470
local STATS = { "health", "power", "speed" }
local hovering = 0
local shownFor, shownPet

local function Call(api, name, ...)
    local method = C.ReadField(api, name)
    if type(method) ~= "function" then return end
    local function Public(ok, ...)
        if not ok then return end
        local values = { n = select("#", ...), ... }
        for index = 1, values.n do values[index] = C.PublicValue(values[index]) end
        return unpack(values, 1, values.n)
    end
    return Public(pcall(method, ...))
end

local abilityInfo
local function Explain(pet, ability)
    local text = ability.text
    if type(text) ~= "string" then return "" end
    if not SharedPetAbilityTooltip_ParseText or not SharedPetBattleAbilityTooltip_GetInfoTable then return text end
    abilityInfo = abilityInfo or SharedPetBattleAbilityTooltip_GetInfoTable()
    local function Own(value) return function(_, target) return (target == "self" or target == "default") and value or 0 end end
    abilityInfo.GetAbilityID = function() return ability.id end
    abilityInfo.IsInBattle = function() return false end
    abilityInfo.GetHealth, abilityInfo.GetMaxHealth = Own(pet.currentHealth), Own(pet.health)
    abilityInfo.GetAttackStat, abilityInfo.GetSpeedStat = Own(pet.power), Own(pet.speed)
    abilityInfo.GetPetType = function(_, target) return (target == "self" or target == "default") and pet.petType or nil end
    local ok, parsed = pcall(SharedPetAbilityTooltip_ParseText, abilityInfo, text)
    parsed = (ok and parsed or text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\r", "")
    -- Only a chance to miss is worth the room.
    parsed = parsed:gsub("^%s*100%%[^\n]*\n", ""):gsub("^%s+", "")
    return (parsed:gsub("([%w%%])%s*\n+%s*", "%1. "):gsub("%s*\n+%s*", " "))
end

local function Abilities(speciesID)
    local list = {}
    local source = Call(C_PetJournal, "GetPetAbilityListTable", speciesID)
    for index = 1, type(source) == "table" and math.min(#source, 6) or 0 do
        local entry = C.ReadField(source, index)
        local id = C.PublicValueOfType(C.ReadField(entry, "abilityID"), "number")
        local _, name, icon, _, text, _, family, noHints = Call(C_PetBattles, "GetAbilityInfoByID", id)
        list[index] = { id = id, text = text, level = C.PublicValueOfType(C.ReadField(entry, "level"), "number"), name = name, icon = icon,
            against = not noHints and Query.StrongAgainst(family) or nil }
    end
    return list
end

local function Small(parent, color, x, y, width, align)
    local text = Theme.Text(parent, "GameFontHighlightSmall", color, width, align)
    text:SetPoint("TOPLEFT", x, y)
    return text
end

local function Picture(parent, size, x, y)
    local texture = parent:CreateTexture(nil, "ARTWORK")
    texture:SetSize(size, size)
    texture:SetPoint("TOPLEFT", x, y)
    return texture
end

local function Versus(parent, x, label)
    local versus = { label = Small(parent, "muted", x, -122) }
    versus.label:SetText(label)
    versus.icon = parent:CreateTexture(nil, "ARTWORK")
    versus.icon:SetSize(14, 14)
    versus.icon:SetPoint("LEFT", versus.label, "RIGHT", 5, 0)
    versus.family = Theme.Text(parent, "GameFontHighlightSmall")
    versus.family:SetPoint("LEFT", versus.icon, "RIGHT", 4, 0)
    function versus:SetFamily(family)
        self.icon:SetTexture(Theme.FamilyIcon(family))
        self.family:SetText(Theme.families[family] or "")
        for _, region in ipairs({ self.label, self.icon, self.family }) do region:SetShown(family ~= nil) end
    end
    return versus
end

local function AbilityCell(frame, index)
    local cell = CreateFrame("Frame", nil, frame)
    -- The list holds the first ability of each tier, then the second.
    cell.column, cell.line = index > 3 and 1 or 0, (index - 1) % 3
    cell.fill = Theme.Fill(cell, "row")
    cell.icon = Picture(cell, 18, 2, -2)
    cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cell.name = Small(cell, "text", 25, -6, 74)
    cell.hint = Theme.Text(cell, "GameFontHighlightSmall", "muted", nil, "RIGHT")
    cell.strong = cell:CreateTexture(nil, "ARTWORK")
    cell.strong:SetSize(14, 14)
    cell.strong:SetPoint("TOPRIGHT", -4, -4)
    cell.text = Small(cell, "muted", 6, -23)
    cell.text:SetJustifyV("TOP")
    cell.text:SetWordWrap(true)
    cell.text:SetMaxLines(4)
    cell.text:SetHeight(48)
    return cell
end

local function Create()
    local frame = Theme.Card(BattleBuddyWindow.frame, WIDTH, 232)
    Card.frame = frame
    frame.face = Theme.Icon(frame, 34, 2)
    frame.face:SetPoint("TOPLEFT", 12, -12)
    frame.name = Theme.Text(frame, "GameFontNormal", nil, 232)
    frame.name:SetPoint("TOPLEFT", 56, -13)
    frame.family = Picture(frame, 14, 56, -30)
    frame.kind = Small(frame, "text", 74, -32, 214)
    frame.stats = {}
    for index, stat in ipairs(STATS) do
        local line = CreateFrame("Frame", nil, frame)
        line:SetSize(88, 16)
        line:SetPoint("TOPLEFT", 12 + (index == 1 and 0 or index == 2 and 116 or 200), -54)
        line.icon = Picture(line, 16, 0, 0)
        Theme.StatIcon(line.icon, stat)
        line.value = Small(line, "text", 20, -3)
        frame.stats[stat] = line
    end
    frame.breed = Small(frame, "text", 12, -74, 186)
    frame.trade = Theme.Text(frame, "GameFontHighlightSmall", nil, 90, "RIGHT")
    frame.trade:SetPoint("TOPRIGHT", -12, -74)
    frame.source = Small(frame, "text", 12, -89, WIDTH - 24)
    frame.source:SetHeight(24)
    frame.source:SetJustifyV("TOP")
    frame.source:SetWordWrap(true)
    frame.source:SetMaxLines(2)
    frame.rules = { Theme.Rule(frame, WIDTH - 24, -116), Theme.Rule(frame, WIDTH - 24, -140) }
    frame.weak, frame.tough = Versus(frame, 12, "Weak to"), Versus(frame, 151, "Resists")
    frame.abilities = {}
    for index = 1, 6 do frame.abilities[index] = AbilityCell(frame, index) end
    frame.lines = {}
    for index = 1, 4 do frame.lines[index] = Small(frame, index == 4 and "dim" or "muted", 12, 0, WIDTH - 24) end
    return frame
end

local function PaintAbility(cell, pet, ability, wanted, wide)
    local width, height = wide and 221 or 137, wide and 73 or 22
    cell:SetSize(width, height)
    cell:ClearAllPoints()
    cell:SetPoint("TOPLEFT", 12 + cell.column * (width + (wide and 4 or 2)), -145 - cell.line * (height + 2))
    cell.name:SetWidth(width - 63)
    cell.text:SetWidth(width - 12)
    cell.text:SetText(wide and ability and Explain(pet, ability) or "")
    cell:SetShown(ability ~= nil)
    cell.against, cell.matches = ability and ability.against, false
    if not ability then return end
    local locked = pet.level and ability.level and ability.level > pet.level
    cell.matches = ability.against ~= nil and wanted[ability.against] == true
    Theme.Paint(cell.fill, cell.matches and "picked" or "row")
    cell.icon:SetTexture(ability.icon)
    cell.icon:SetDesaturated(locked == true)
    cell.name:SetText(ability.name or "Unknown ability")
    Theme.Paint(cell.name, locked and "dim" or cell.matches and "accent" or "text")
    cell.hint:ClearAllPoints()
    cell.hint:SetPoint("TOPRIGHT", locked and -4 or -20, -6)
    cell.hint:SetText(locked and "Lv " .. ability.level or ability.against and "vs" or "")
    cell.strong:SetTexture(Theme.FamilyIcon(ability.against))
    cell.strong:SetShown(not locked and ability.against ~= nil)
end

local function Copies(pet)
    if pet.owned ~= true then return end
    local others = {}
    for _, other in ipairs(BattleBuddyPetList.Copies(pet.speciesID)) do
        if other.petID ~= pet.petID then
            others[#others + 1] = "level " .. (other.level or "?") .. (#other.breeds > 0 and " " .. BattleBuddyBreeds.Text(other.breeds) or "")
        end
    end
    if #others > 0 then return "You also own: " .. table.concat(others, ", ") end
end

local function Teams(pet)
    local names = {}
    for _, team in pairs(BattleBuddyDB and BattleBuddyDB.teamsByID or {}) do
        for _, id in ipairs(team.pets or {}) do
            if id == pet.petID or id == pet.speciesID then names[#names + 1] = tostring(team.name); break end
        end
    end
    table.sort(names)
    if #names == 0 then return end
    return ("%s: |cffffffff%s|r"):format(#names == 1 and "Team" or "Teams", table.concat(names, ", "))
end

local function Breeds(pet)
    local possible = BattleBuddyBreeds.Possible(pet.speciesID)
    if #possible == 0 then return end
    if #possible == #BattleBuddyBreeds.names then return "Comes as |cffffffffevery breed|r" end
    return "Comes as |cffffffff" .. BattleBuddyBreeds.Text(possible) .. "|r"
end

--- Where the species comes from and whether this pet can be traded.
local function Origin(pet)
    local _, _, _, _, source, _, _, _, tradeable = Call(C_PetJournal, "GetPetInfoBySpeciesID", pet.speciesID)
    source = type(source) == "string" and source:gsub("|n", "\n"):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s*[\r\n]+%s*", "   ") or ""
    local own = pet.owned == true and Call(C_PetJournal, "PetIsTradable", pet.petID)
    if type(own) == "boolean" and pet.owned == true then tradeable = own end
    return source ~= "" and source or "Source unknown", tradeable
end

local function Paint(frame, pet)
    local wide = IsShiftKeyDown() == true
    frame:SetWidth(wide and WIDE or WIDTH)
    frame.source:SetWidth((wide and WIDE or WIDTH) - 24)
    for _, rule in ipairs(frame.rules) do rule:SetWidth((wide and WIDE or WIDTH) - 24) end
    local quality = pet.owned == true and Theme.qualities[pet.quality]
    local color = quality and quality[2] or "dim"
    local family = Theme.families[pet.petType] or "Unknown family"
    frame.face.texture:SetTexture(pet.icon)
    frame.face.texture:SetDesaturated(pet.owned ~= true or pet.currentHealth == 0)
    Theme.Paint(frame.face.rim, color)
    frame.name:SetText(pet.name or pet.speciesName or "Unknown pet")
    Theme.Paint(frame.name, quality and color or "muted")
    frame.family:SetTexture(Theme.FamilyIcon(pet.petType))
    local breed = pet.breeds and BattleBuddyBreeds.Text(pet.breeds)
    frame.kind:SetText(pet.owned ~= true and family .. ", not owned"
        or ("Level %s, %s%s"):format(pet.level or "?", quality and quality[1]:lower() .. " " or "", family:lower()))
    frame.breed:SetText(pet.owned ~= true and "" or breed and "Breed " .. breed or "Breed unknown")
    for _, stat in ipairs(STATS) do
        local line, value = frame.stats[stat], pet[stat]
        line:SetShown(value ~= nil)
        local hurt = stat == "health" and pet.currentHealth and value and pet.currentHealth < value
        line.value:SetText(value and (hurt and ("%d / %d"):format(pet.currentHealth, value) or ("%d"):format(value)) or "")
        Theme.Paint(line.value, hurt and (pet.currentHealth == 0 and "bad" or "hurt") or "text")
    end
    frame.weak:SetFamily(Query.TakesMoreFrom(pet.petType))
    frame.tough:SetFamily(Query.TakesLessFrom(pet.petType))
    local abilities, wanted = Abilities(pet.speciesID), BattleBuddyPetList.filters.strong
    for index, cell in ipairs(frame.abilities) do PaintAbility(cell, pet, abilities[index], wanted, wide) end
    local source, tradeable = Origin(pet)
    frame.source:SetText(source)
    frame.trade:SetText(tradeable == true and "Tradeable" or tradeable == false and "Not tradeable" or "")
    Theme.Paint(frame.trade, tradeable == true and "good" or "bad")
    local texts = {}
    for _, describe in ipairs({ Teams, Copies, Breeds }) do texts[#texts + 1] = describe(pet) end
    local top = wide and 373 or 220
    for index, line in ipairs(frame.lines) do
        line:SetText(texts[index] or "")
        line:SetWidth((wide and WIDE or WIDTH) - 24)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 12, -top - (index - 1) * 12)
        if index == #texts + 1 and not wide then line:SetText("Hold Shift to see what the abilities do") end
    end
    frame:SetHeight(top + (#texts + (wide and 0 or 1)) * 12 + 6)
end

--- Beside the hovered row, but never below the shelf it lies on.
local function Place(frame, owner)
    local left = owner.cardSide == "left"
    local shelf = left and BattleBuddyWindow.frame.pets or BattleBuddyWindow.frame.shelf
    local top, bottom, own = shelf:GetTop(), shelf:GetBottom(), owner:GetTop()
    local down = top and bottom and own and math.min(math.max(0, top - own), top - bottom - frame:GetHeight()) or 0
    local corner = left and "TOPRIGHT" or "TOPLEFT"
    frame:ClearAllPoints()
    frame:SetPoint(corner, shelf, corner, 0, -down)
end

local function CursorBusy()
    return C.PublicValue((Call(_G, "GetCursorInfo"))) ~= nil
end

local function MenuOpen()
    return Menu and Menu.GetManager and Menu.GetManager():GetOpenMenu() ~= nil
end

local function Show(owner, pet)
    if not BattleBuddyWindow.frame or InCombatLockdown() or CursorBusy() or MenuOpen() then return Card.Hide() end
    local frame = Card.frame or Create()
    shownFor, shownPet = owner, pet
    Paint(frame, pet)
    Place(frame, owner)
    frame:Show()
end

function Card.Hide()
    hovering, shownFor = hovering + 1, nil
    if Card.frame then Card.frame:Hide() end
end

--- Opens after a moment; an open card moves on to the next pet at once.
function Card.Enter(owner, pet)
    hovering = hovering + 1
    if not pet then return end
    if Card.frame and Card.frame:IsShown() then return Show(owner, pet()) end
    local mine = hovering
    C_Timer.After(OPEN_DELAY, function()
        local current = mine == hovering and owner:IsVisible() and pet()
        if current then Show(owner, current) end
    end)
end

function Card.Leave()
    hovering = hovering + 1
    local mine = hovering
    C_Timer.After(CLOSE_DELAY, function() if mine == hovering then Card.Hide() end end)
end

--- Scrolling or a new team puts another pet under the mouse without leaving the row or slot.
function Card.Update(owner, pet)
    if shownFor ~= owner or not Card.frame or not Card.frame:IsShown() then return end
    if pet then Show(owner, pet) else Card.Hide() end
end

function Card.Attach(owner, pet)
    owner:HookScript("OnEnter", function()
        if pet() then Card.Enter(owner, pet) end
    end)
    owner:HookScript("OnLeave", Card.Leave)
    -- A rebuilt list hides its rows for a moment; the one under the mouse then takes the card over.
    owner:HookScript("OnHide", function()
        if shownFor ~= owner then return end
        shownFor = nil
        Card.Leave()
    end)
    owner:HookScript("OnDragStart", Card.Hide)
    owner:HookScript("OnMouseDown", function(_, button) if button == "RightButton" then Card.Hide() end end)
end

if CreateFrame then
    Card.events = CreateFrame("Frame")
    Card.events:RegisterEvent("MODIFIER_STATE_CHANGED")
    Card.events:SetScript("OnEvent", function(_, _, key)
        if (key == "LSHIFT" or key == "RSHIFT") and shownFor then Card.Update(shownFor, shownPet) end
    end)
end
