BattleBuddyPetFilters = {}

local Filters = BattleBuddyPetFilters
local Theme = BattleBuddyTheme
local LEVELS = { { "growing", "1-24" }, { "max", "25" } }
local SORTS = { { "name", "Name" }, { "level", "Level" }, { "quality", "Quality" }, { "health", "Health" },
    { "power", "Power" }, { "speed", "Speed" } }
local SHOWN = { { "Owned", "owned", true }, { "Not owned", "owned", false }, { "In a team", "team", true },
    { "In no team", "team", false }, { "Favorites", "favorite", true }, { "More than one", "spare", true },
    { "Hurt or dead", "hurt", true } }
local LEFT, WIDTH, STEP = 10, 112, 118
local CHIPS_RIGHT = LEFT + 3 * STEP - 6
local frame

local function List() return BattleBuddyPetList end

local function Names(set, names, plural)
    local found = {}
    for index, name in ipairs(names) do if set[index] or set[name] then found[#found + 1] = name end end
    return #found > 0 and (#found > 2 and #found .. " " .. plural or table.concat(found, " or ")) or nil
end

--- What is filtered, in the order it is shown, each with the function that removes it.
local function Active()
    local filters, active = List().filters, {}
    local function Add(text, key, empty)
        if text then active[#active + 1] = { text = text, remove = function() List().SetFilter(key, empty and {} or nil) end } end
    end
    Add(Names(filters.families, Theme.families, "families"), "families", true)
    local strong, tough = Names(filters.strong, Theme.families, "families"), Names(filters.tough, Theme.families, "families")
    Add(strong and "Strong against " .. strong, "strong", true)
    Add(tough and "Little damage from " .. tough, "tough", true)
    Add(filters.level and (filters.level == "max" and "Level 25" or "Level 1-24"), "level")
    Add(filters.quality and Theme.qualities[filters.quality][1], "quality")
    Add(filters.owned ~= nil and (filters.owned and "Owned" or "Not owned"), "owned")
    Add(filters.favorite and "Favorites", "favorite")
    Add(filters.team ~= nil and (filters.team and "In a team" or "In no team"), "team")
    Add(filters.spare and "More than one", "spare")
    Add(filters.hurt and "Hurt or dead", "hurt")
    Add(Names(filters.breeds, BattleBuddyBreeds.names, "breeds"), "breeds", true)
    return active
end

local function PaintChips(active)
    local x, hidden = LEFT, 0
    for index, filter in ipairs(active) do
        local chip = frame.chips[index] or Theme.Chip(frame.line)
        frame.chips[index] = chip
        chip:SetText(filter.text)
        chip:SetScript("OnClick", filter.remove)
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", x, 0)
        local fits = hidden == 0 and x + chip:GetWidth() <= CHIPS_RIGHT - (index < #active and 34 or 0)
        chip:SetShown(fits)
        if fits then x = x + chip:GetWidth() + 6 else hidden = hidden + 1 end
    end
    for index = #active + 1, #frame.chips do frame.chips[index]:Hide() end
    frame.rest:SetText(hidden > 0 and "+" .. hidden or "")
    frame.rest:SetPoint("TOPLEFT", frame.line, x + 2, -6)
end

local function Chosen(key)
    local filters = List().filters
    if key == "sort" then
        for _, sort in ipairs(SORTS) do if sort[1] == List().sort then return sort[2] end end
    elseif key == "level" then
        for _, level in ipairs(LEVELS) do if level[1] == filters.level then return level[2] end end
    elseif key == "quality" then return filters.quality and Theme.qualities[filters.quality][1]
    elseif key == "show" then
        local count, text = 0, nil
        for _, entry in ipairs(SHOWN) do
            if filters[entry[2]] == entry[3] then count, text = count + 1, entry[1] end
        end
        return count > 1 and count .. " choices" or text
    else
        local count, text = 0, nil
        for value in pairs(filters[key]) do count, text = count + 1, key == "breeds" and value or Theme.families[value] end
        return count > 1 and count .. (key == "breeds" and " breeds" or " families") or text
    end
end

--- Returns how far down the filters reach.
function Filters.Refresh(searching)
    local families, active = List().filters.families, Active()
    frame.toggle:SetText(#active > 0 and ("Filters (%d)"):format(#active) or "Filters")
    frame.toggle:SetPrimary(#active > 0)
    frame.toggle.sign:SetRotation(frame.open and -math.pi / 2 or 0)
    for family, button in ipairs(frame.families) do button:SetPick(families[family] == true, next(families) ~= nil) end
    for key, pick in pairs(frame.picks) do
        local chosen = Chosen(key)
        pick:SetText(chosen or key == "show" and "All pets" or "Any")
        pick:SetPrimary(chosen ~= nil and key ~= "sort")
    end
    frame.panel:SetShown(frame.open)
    local chips = { unpack(active) }
    if List().sort ~= "name" then
        chips[#chips + 1] = { text = "Sorted by " .. Chosen("sort"):lower(), remove = function() List().SetSort("name") end }
    end
    local line = not frame.open and #chips > 0
    frame.line:SetShown(line)
    if line then PaintChips(chips) end
    frame.reset:SetShown(frame.open or line)
    frame.reset:SetEnabled(#chips > 0 or searching == true)
    frame.reset:ClearAllPoints()
    frame.reset:SetPoint("TOPLEFT", LEFT + 3 * STEP, frame.open and -158 or -94)
    return frame.open and 192 or line and 125 or 96
end

function Filters.SetOpen(open)
    frame.open = open
    List().ApplyFilters(true)
end

local function PickFamily(family)
    local group = List().filters.families
    if IsAltKeyDown() then
        for other = 1, 10 do group[other] = other == family or nil end
    elseif IsShiftKeyDown() then
        for other = 1, 10 do group[other] = other ~= family or nil end
    else
        group[family] = not group[family] or nil
    end
    local count = 0
    for _ in pairs(group) do count = count + 1 end
    List().SetFilter("families", count < 10 and group or {})
end

--- Several may be ticked; "Any" clears them.
local function SetMenu(key, entries)
    return function(_, root)
        root:CreateRadio("Any", function() return next(List().filters[key]) == nil end, function() List().SetFilter(key, {}) end)
        for _, entry in ipairs(entries) do
            root:CreateCheckbox(entry[2], function() return List().filters[key][entry[1]] == true end, function()
                List().filters[key][entry[1]] = not List().filters[key][entry[1]] or nil
                List().ApplyFilters()
            end)
        end
    end
end

local function OneMenu(key, entries)
    return function(_, root)
        root:CreateRadio("Any", function() return List().filters[key] == nil end, function() List().SetFilter(key, nil) end)
        for _, entry in ipairs(entries) do
            root:CreateRadio(entry[2], function() return List().filters[key] == entry[1] end, function()
                List().SetFilter(key, entry[1])
            end)
        end
    end
end

local function ShowMenu(_, root)
    for _, entry in ipairs(SHOWN) do
        local text, key, value = unpack(entry)
        root:CreateCheckbox(text, function() return List().filters[key] == value end, function()
            if List().filters[key] == value then List().SetFilter(key, nil) else List().SetFilter(key, value) end
        end)
    end
end

local function SortMenu(_, root)
    for _, sort in ipairs(SORTS) do
        root:CreateRadio(sort[2], function() return List().sort == sort[1] end, function() List().SetSort(sort[1]) end)
    end
end

local function Picks()
    local families, qualities, breeds = {}, {}, {}
    for family, name in ipairs(Theme.families) do
        families[family] = { family, ("|T%s:16:16|t %s"):format(Theme.FamilyIcon(family), name) }
    end
    for quality = 1, 4 do qualities[quality] = { quality, Theme.qualities[quality][1] } end
    for index, breed in ipairs(BattleBuddyBreeds.names) do breeds[index] = { breed, breed } end
    return {
        { "strong", "Strong against", SetMenu("strong", families) }, { "tough", "Little damage from", SetMenu("tough", families) },
        { "level", "Level", OneMenu("level", LEVELS) }, { "quality", "Quality", OneMenu("quality", qualities) },
        { "breeds", "Breed", SetMenu("breeds", breeds) }, { "show", "Show", ShowMenu }, { "sort", "Sort by", SortMenu },
    }
end

function Filters.Mount(parent)
    frame = CreateFrame("Frame", nil, parent)
    Filters.frame = frame
    frame:SetAllPoints()
    frame.open = false
    frame.toggle = Theme.ArrowButton(frame, "Filters", WIDTH)
    frame.toggle:SetPoint("TOPLEFT", LEFT + 3 * STEP, -36)
    frame.toggle:SetScript("OnClick", function() Filters.SetOpen(not frame.open) end)
    frame.panel = CreateFrame("Frame", nil, frame)
    frame.panel:SetAllPoints()
    frame.families, frame.picks, frame.chips = {}, {}, {}
    for family = 1, 10 do
        local button = Theme.FamilyPick(frame, family)
        button:SetPoint("TOPLEFT", 9 + (family - 1) * 27, -67)
        button:SetScript("OnClick", function() PickFamily(family) end)
        Theme.Tooltip(button, function()
            return Theme.families[family] .. " pets", "Shift-click picks all others, Alt-click only this one."
        end)
        frame.families[family] = button
    end
    for index, pick in ipairs(Picks()) do
        local x, y = LEFT + (index - 1) % 4 * STEP, index > 4 and -144 or -100
        local label = Theme.Text(frame.panel, "GameFontHighlightSmall", "muted", WIDTH)
        label:SetPoint("TOPLEFT", x + 2, y)
        label:SetText(pick[2])
        local button = Theme.ArrowButton(frame.panel, "", WIDTH, 24, pick[3])
        button:SetPoint("TOPLEFT", x, y - 14)
        frame.picks[pick[1]] = button
    end
    frame.line = CreateFrame("Frame", nil, frame)
    frame.line:SetPoint("TOPLEFT", 0, -95)
    frame.line:SetSize(CHIPS_RIGHT, 22)
    frame.rest = Theme.Text(frame.line, "GameFontHighlightSmall", "accent")
    frame.reset = Theme.Button(frame, "Reset", WIDTH, 24)
    frame.reset:SetScript("OnClick", function() List().Reset() end)
    return frame
end
