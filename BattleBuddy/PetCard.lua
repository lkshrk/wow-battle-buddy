BattleBuddyPetCard = {}

local Card = BattleBuddyPetCard
local Theme, Query, C = BattleBuddyTheme, BattleBuddyPetQuery, BattleBuddyCompatibility
local OPEN_DELAY, CLOSE_DELAY, WIDTH, HEIGHT = 0.3, 0.05, 486, 370
local STATS = { "health", "power", "speed" }
local hovering = 0
local shownFor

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
local function Describe(pet, abilityID, text)
    if type(text) ~= "string" then return "" end
    if not SharedPetAbilityTooltip_ParseText or not SharedPetBattleAbilityTooltip_GetInfoTable then return text end
    abilityInfo = abilityInfo or SharedPetBattleAbilityTooltip_GetInfoTable()
    local function Own(value) return function(_, target) return (target == "self" or target == "default") and value or 0 end end
    abilityInfo.GetAbilityID = function() return abilityID end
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
        local _, name, icon, cooldown, text, _, family, noHints = Call(C_PetBattles, "GetAbilityInfoByID", id)
        list[index] = { id = id, level = C.PublicValueOfType(C.ReadField(entry, "level"), "number"), name = name, icon = icon,
            cooldown = cooldown, text = text, family = family, against = not noHints and Query.StrongAgainst(family) or nil }
    end
    return list
end

local function Versus(parent, x, y, label)
    local versus = { label = Theme.Text(parent, "GameFontHighlightSmall", "muted") }
    versus.label:SetPoint("TOPLEFT", x, y - 3)
    versus.label:SetText(label)
    versus.icon = parent:CreateTexture(nil, "ARTWORK")
    versus.icon:SetSize(16, 16)
    versus.icon:SetPoint("LEFT", versus.label, "RIGHT", 6, 0)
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
    cell:SetSize(229, 66)
    -- The list holds the first ability of each tier, then the second.
    cell:SetPoint("TOPLEFT", index > 3 and 245 or 12, -110 - ((index - 1) % 3) * 69)
    cell.fill = Theme.Fill(cell, "row")
    cell.icon = Theme.Icon(cell, 32, 1)
    cell.icon:SetPoint("TOPLEFT", 6, -6)
    cell.family = cell:CreateTexture(nil, "ARTWORK")
    cell.family:SetSize(15, 15)
    cell.family:SetPoint("TOPLEFT", 14, -45)
    cell.name = Theme.Text(cell, "GameFontNormal", "text", 112)
    cell.name:SetPoint("TOPLEFT", 46, -6)
    cell.cooldown = Theme.Text(cell, "GameFontHighlightSmall", "muted", 66, "RIGHT")
    cell.cooldown:SetPoint("TOPRIGHT", -5, -8)
    cell.text = Theme.Text(cell, "GameFontHighlightSmall", "muted", 178)
    cell.text:SetPoint("TOPLEFT", 46, -22)
    cell.text:SetHeight(23)
    cell.text:SetJustifyV("TOP")
    cell.text:SetWordWrap(true)
    cell.text:SetMaxLines(2)
    cell.strong = Versus(cell, 46, -45, "Strong against")
    return cell
end

local function Create()
    local frame = Theme.Card(BattleBuddyWindow.frame, WIDTH, HEIGHT)
    Card.frame = frame
    frame.face = Theme.Icon(frame, 52, 2)
    frame.face:SetPoint("TOPLEFT", 14, -12)
    frame.name = Theme.Text(frame, "GameFontNormalLarge", nil, 244)
    frame.name:SetPoint("TOPLEFT", 76, -12)
    frame.family = frame:CreateTexture(nil, "ARTWORK")
    frame.family:SetSize(16, 16)
    frame.family:SetPoint("TOPLEFT", 76, -31)
    frame.kind = Theme.Text(frame, "GameFontHighlightSmall", "text", 226)
    frame.kind:SetPoint("TOPLEFT", 96, -33)
    frame.copies = Theme.Text(frame, "GameFontHighlightSmall", "muted", 244)
    frame.copies:SetPoint("TOPLEFT", 76, -51)
    frame.stats = {}
    for index, stat in ipairs(STATS) do
        local line = CreateFrame("Frame", nil, frame)
        line:SetSize(142, 16)
        line:SetPoint("TOPLEFT", 330, -12 - (index - 1) * 18)
        line.icon = line:CreateTexture(nil, "ARTWORK")
        line.icon:SetSize(16, 16)
        line.icon:SetPoint("LEFT")
        Theme.StatIcon(line.icon, stat)
        line.label = Theme.Text(line, "GameFontHighlightSmall", "text")
        line.label:SetPoint("LEFT", 20, 0)
        line.label:SetText(({ health = "Health", power = "Power", speed = "Speed" })[stat])
        line.value = Theme.Text(line, "GameFontHighlightSmall", "text", 86, "RIGHT")
        line.value:SetPoint("RIGHT")
        frame.stats[stat] = line
    end
    Theme.Rule(frame, 458, -73)
    frame.weak, frame.tough = Versus(frame, 14, -81, "Takes more damage from"), Versus(frame, 250, -81, "Takes less damage from")
    Theme.Rule(frame, 458, -104)
    frame.abilities = {}
    for index = 1, 6 do frame.abilities[index] = AbilityCell(frame, index) end
    frame.lines = {}
    for index = 1, 3 do
        frame.lines[index] = Theme.Text(frame, "GameFontHighlightSmall", index == 3 and "good" or "muted", 458)
        frame.lines[index]:SetPoint("TOPLEFT", 14, -319 - (index - 1) * 15)
    end
    return frame
end

local function PaintAbility(cell, pet, ability, wanted)
    cell:SetShown(ability ~= nil)
    cell.against, cell.matches = ability and ability.against, false
    if not ability then return end
    local locked = pet.level and ability.level and ability.level > pet.level
    cell.matches = ability.against ~= nil and wanted[ability.against] == true
    Theme.Paint(cell.fill, cell.matches and "picked" or "row")
    Theme.Paint(cell.icon.rim, cell.matches and "accent" or "line")
    cell.icon.texture:SetTexture(ability.icon)
    cell.icon.texture:SetDesaturated(locked == true)
    cell.family:SetTexture(Theme.FamilyIcon(ability.family))
    cell.name:SetText(ability.name or "Unknown ability")
    Theme.Paint(cell.name, locked and "dim" or "text")
    local cooldown = type(ability.cooldown) == "number" and ability.cooldown or 0
    cell.cooldown:SetText(locked and "From level " .. ability.level or cooldown > 0 and "Cooldown " .. cooldown or "")
    cell.text:SetText(Describe(pet, ability.id, ability.text))
    cell.strong:SetFamily(ability.against)
end

local function Copies(pet)
    if pet.owned ~= true then return "You don't own this pet." end
    local others = {}
    for _, other in ipairs(BattleBuddyPetList.Copies(pet.speciesID)) do
        if other.petID ~= pet.petID then
            others[#others + 1] = "level " .. (other.level or "?") .. (#other.breeds > 0 and " " .. BattleBuddyBreeds.Text(other.breeds) or "")
        end
    end
    return #others > 0 and "You also own: " .. table.concat(others, ", ") or "Your only one of this species."
end

local function Teams(pet)
    local names = {}
    for _, team in pairs(BattleBuddyDB and BattleBuddyDB.teamsByID or {}) do
        for _, id in ipairs(team.pets or {}) do
            if id == pet.petID or id == pet.speciesID then names[#names + 1] = tostring(team.name); break end
        end
    end
    table.sort(names)
    if #names == 0 then return "In no team" end
    return ("Used in %d %s: |cffffffff%s|r"):format(#names, #names == 1 and "team" or "teams", table.concat(names, ", "))
end

local function Breeds(pet)
    local possible = BattleBuddyBreeds.Possible(pet.speciesID)
    if #possible == 0 then return "Its possible breeds are unknown" end
    if #possible == #BattleBuddyBreeds.names then return "This species comes as |cffffffffevery breed|r" end
    return "This species comes as |cffffffff" .. BattleBuddyBreeds.Text(possible) .. "|r"
end

local function Source(pet)
    local _, _, _, _, source = Call(C_PetJournal, "GetPetInfoBySpeciesID", pet.speciesID)
    source = type(source) == "string" and source:gsub("|n", "\n"):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s*[\r\n]+%s*", "   ") or ""
    return source
end

local function Paint(frame, pet)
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
        or ("Level %s, %s%s, %s"):format(pet.level or "?", quality and quality[1]:lower() .. " " or "", family:lower(),
            breed and "breed " .. breed or "breed unknown"))
    frame.copies:SetText(Copies(pet))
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
    for index, cell in ipairs(frame.abilities) do PaintAbility(cell, pet, abilities[index], wanted) end
    frame.lines[1]:SetText(Teams(pet))
    frame.lines[2]:SetText(Breeds(pet))
    frame.lines[3]:SetText(pet.owned == true and "Drag to a slot or the queue. Right-click for more." or Source(pet))
end

local function CursorBusy()
    return C.PublicValue((Call(_G, "GetCursorInfo"))) ~= nil
end

local function Show(owner, pet)
    if not BattleBuddyWindow.frame or InCombatLockdown() or CursorBusy() then return Card.Hide() end
    local frame = Card.frame or Create()
    shownFor = owner
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", owner.cardSide == "left" and BattleBuddyWindow.frame.pets or BattleBuddyWindow.frame.shelf, 0, 0)
    Paint(frame, pet)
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

--- Scrolling puts another pet under the mouse without leaving the row.
function Card.Update(owner, pet)
    if shownFor == owner and Card.frame:IsShown() then Show(owner, pet) end
end

function Card.Attach(owner, pet)
    owner:HookScript("OnEnter", function()
        if pet() then Card.Enter(owner, pet) end
    end)
    owner:HookScript("OnLeave", Card.Leave)
    owner:HookScript("OnHide", function() if shownFor == owner then Card.Hide() end end)
    owner:HookScript("OnDragStart", Card.Hide)
    owner:HookScript("OnMouseDown", function(_, button) if button == "RightButton" then Card.Hide() end end)
end
