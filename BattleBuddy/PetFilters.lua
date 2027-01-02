BattleBuddyPetFilters = {}

local Filters = BattleBuddyPetFilters
local Theme = BattleBuddyTheme
local GROUPS = {
    { "families", "Family" }, { "strong", "Has a strong ability against" }, { "tough", "Takes little damage from" },
}
local LEVELS = { { "any", "Any", 40 }, { "growing", "1-24", 42 }, { "max", "25", 34 } }
local QUALITIES = { 42, 62, 74, 58 }
local SORTS = { { "name", "Name" }, { "level", "Level" }, { "quality", "Quality" }, { "health", "Health" },
    { "power", "Power" }, { "speed", "Speed" } }
local CHIPS_LEFT, CHIPS_RIGHT = 10, 400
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
    local x, hidden = CHIPS_LEFT, 0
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

local function Place(button, x, y)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", x, y)
end

--- Returns how far down the filters reach.
function Filters.Refresh(searching)
    local filters, active = List().filters, Active()
    frame.toggle:SetText(#active > 0 and ("Filters (%d)"):format(#active) or "Filters")
    frame.toggle:SetPrimary(#active > 0)
    frame.toggle.sign:SetRotation(frame.open and -math.pi / 2 or 0)
    for key, buttons in pairs(frame.groups) do
        for family, button in ipairs(buttons) do button:SetPick(filters[key][family] == true, next(filters[key]) ~= nil) end
    end
    for index, button in ipairs(frame.groups.families) do
        Place(button, (frame.open and 208 or 9) + (index - 1) * 27, frame.open and -69 or -67)
    end
    for key, button in pairs(frame.levels) do button:SetPicked((filters.level or "any") == key) end
    for quality, button in ipairs(frame.qualities) do button:SetPicked(filters.quality == quality) end
    for _, sort in ipairs(SORTS) do
        if sort[1] == List().sort then frame.sort:SetText("Sort: " .. sort[2]) end
    end
    frame.panel:SetShown(frame.open)
    local line = not frame.open and #active > 0
    frame.line:SetShown(line)
    if line then PaintChips(active) end
    frame.reset:SetShown(frame.open or line)
    frame.reset:SetEnabled(#active > 0 or searching or List().sort ~= "name")
    Place(frame.reset, 396, frame.open and -179 or -94)
    return frame.open and 212 or line and 123 or 96
end

function Filters.SetOpen(open)
    frame.open = open
    List().ApplyFilters(true)
end

local function PickFamily(key, family)
    local group = List().filters[key]
    if IsAltKeyDown() then
        for other = 1, 10 do group[other] = other == family or nil end
    elseif IsShiftKeyDown() then
        for other = 1, 10 do group[other] = other ~= family or nil end
    else
        group[family] = not group[family] or nil
    end
    local count = 0
    for _ in pairs(group) do count = count + 1 end
    List().SetFilter(key, count < 10 and group or {})
end

local function MoreMenu(_, root)
    local function Toggle(text, key, value)
        root:CreateCheckbox(text, function() return List().filters[key] == value end, function()
            List().SetFilter(key, List().filters[key] ~= value and value or nil)
        end)
    end
    Toggle("Owned", "owned", true)
    -- "a and false or nil" would never set false.
    for _, no in ipairs({ { "Not owned", "owned" }, { "In no team", "team" } }) do
        root:CreateCheckbox(no[1], function() return List().filters[no[2]] == false end, function()
            if List().filters[no[2]] == false then List().SetFilter(no[2], nil) else List().SetFilter(no[2], false) end
        end)
    end
    Toggle("In a team", "team", true)
    Toggle("Favorites", "favorite", true)
    Toggle("More than one", "spare", true)
    Toggle("Hurt or dead", "hurt", true)
    local breeds = root:CreateButton("Breed")
    for _, breed in ipairs(BattleBuddyBreeds.names) do
        breeds:CreateCheckbox(breed, function() return List().filters.breeds[breed] == true end, function()
            List().filters.breeds[breed] = not List().filters.breeds[breed] or nil
            List().ApplyFilters()
        end)
    end
end

local function SortMenu(_, root)
    for _, sort in ipairs(SORTS) do
        root:CreateRadio(sort[2], function() return List().sort == sort[1] end, function() List().SetSort(sort[1]) end)
    end
end

local function Label(text, x, y)
    local label = Theme.Text(frame.panel, "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
end

function Filters.Mount(parent)
    frame = CreateFrame("Frame", nil, parent)
    Filters.frame = frame
    frame:SetAllPoints()
    frame.open = false
    frame.toggle = Theme.ArrowButton(frame, "Filters", 108, 26)
    frame.toggle:SetPoint("TOPLEFT", 368, -36)
    frame.toggle:SetScript("OnClick", function() Filters.SetOpen(not frame.open) end)
    frame.panel = CreateFrame("Frame", nil, frame)
    frame.panel:SetAllPoints()
    frame.groups, frame.levels, frame.qualities, frame.chips = {}, {}, {}, {}
    for row, group in ipairs(GROUPS) do
        local key, buttons = group[1], {}
        frame.groups[key] = buttons
        Label(group[2], 12, -75 - (row - 1) * 27)
        for family = 1, 10 do
            local button = Theme.FamilyPick(key == "families" and frame or frame.panel, family)
            button:SetScript("OnClick", function() PickFamily(key, family) end)
            Theme.Tooltip(button, function()
                return (key == "families" and "%s pets" or key == "strong" and "Strong against %s" or "Little damage from %s")
                    :format(Theme.families[family]), "Shift-click picks all others, Alt-click only this one."
            end)
            Place(button, 208 + (family - 1) * 27, -69 - (row - 1) * 27)
            buttons[family] = button
        end
    end
    Label("Level", 12, -158)
    local x = 48
    for _, level in ipairs(LEVELS) do
        local button = Theme.Choice(frame.panel, level[2], level[3])
        button:SetPoint("TOPLEFT", x, -152)
        button:SetScript("OnClick", function() List().SetFilter("level", level[1] ~= "any" and level[1] or nil) end)
        frame.levels[level[1]], x = button, x + level[3] + 2
    end
    Label("Quality", 184, -158)
    x = 232
    for quality, width in ipairs(QUALITIES) do
        local button = Theme.Choice(frame.panel, Theme.qualities[quality][1], width)
        button:SetPoint("TOPLEFT", x, -152)
        button:SetScript("OnClick", function()
            List().SetFilter("quality", List().filters.quality ~= quality and quality or nil)
        end)
        frame.qualities[quality], x = button, x + width + 2
    end
    frame.sort = Theme.ArrowButton(frame.panel, "Sort: Name", 140, 24, SortMenu)
    frame.sort:SetPoint("TOPLEFT", 10, -179)
    frame.more = Theme.ArrowButton(frame.panel, "More", 110, 24, MoreMenu)
    frame.more:SetPoint("TOPLEFT", 156, -179)
    frame.line = CreateFrame("Frame", nil, frame)
    frame.line:SetPoint("TOPLEFT", 0, -95)
    frame.line:SetSize(CHIPS_RIGHT, 22)
    frame.rest = Theme.Text(frame.line, "GameFontHighlightSmall", "accent")
    frame.reset = Theme.Button(frame, "Reset", 80, 24)
    frame.reset:SetScript("OnClick", function() List().Reset() end)
    return frame
end
