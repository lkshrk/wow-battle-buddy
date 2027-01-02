BattleBuddyAddonImport = {}

local Import = BattleBuddyAddonImport
local Teams, Strings = BattleBuddyTeams, BattleBuddyTeamStrings
local sorts = { "alpha", "wins", "custom" }
local FAVORITES, UNGROUPED = "group:favorites", "group:none"

local function Table(value) return type(value) == "table" and value or {} end
local function Whole(value, least) return type(value) == "number" and value >= least and value < math.huge and value % 1 == 0 and value or nil end
local function ByText(a, b) return tostring(a) < tostring(b) end

--- What Rematch and Pet Battle Scripts have saved. The game only loads it while they are turned on.
function Import.Source()
    if type(Rematch5SavedTeams) ~= "table" or not next(Rematch5SavedTeams) then
        return nil, "Turn Rematch on in the game's add-on list and reload. Pet Battle Scripts too, for the scripts. You can turn both off again afterwards."
    end
    local global = Table(Table(TD_DB_BATTLEPETSCRIPT_GLOBAL).global)
    return { teams = Rematch5SavedTeams, groups = Table(Rematch5SavedGroups), order = Table(Table(Rematch5Settings).GroupOrder),
        scripts = Table(Table(global.scripts).Rematch) }
end

local function Preferences(value)
    local result = {}
    for _, key in ipairs({ "minHP", "maxHP", "minXP", "maxXP", "expectedDD" }) do
        local number = Table(value)[key]
        if type(number) == "number" and number >= 0 and number < math.huge then result[key] = number end
    end
    if type(Table(value).allowMM) == "boolean" then result.allowMM = value.allowMM end
    return next(result) and result or nil
end

-- Team strings only carry numbers, so a path would make later exports fail.
local function Icon(value)
    local id = tonumber(value)
    if not id and type(value) == "string" and value ~= "" and GetFileIDFromPath then id = GetFileIDFromPath(value) end
    return Whole(id, 1)
end

local function Group(id, source)
    if id == UNGROUPED then return Teams.GetGroup(Teams.Initialize(nil), id) end
    local name = type(source.name) == "string" and source.name:find("%S") and not source.name:find("[\r\n]") and source.name or "Group"
    return { name = name, sortMode = sorts[source.sortMode], isExpanded = source.isExpanded == true, showTab = source.showTab == true or nil,
        color = type(source.color) == "string" and source.color:match("^%x%x%x%x%x%x$") or nil,
        icon = Icon(source.icon), preferences = Preferences(source.preferences), teams = {} }
end

local function GroupOrder(source)
    local order, seen, rest = {}, { [FAVORITES] = true }, {}
    for _, id in ipairs(source.order) do
        if type(source.groups[id]) == "table" and not seen[id] then seen[id] = true; order[#order + 1] = id end
    end
    for id, group in pairs(source.groups) do
        if type(group) == "table" and not seen[id] then seen[id] = true; rest[#rest + 1] = id end
    end
    table.sort(rest, ByText)
    for _, id in ipairs(rest) do order[#order + 1] = id end
    if not seen[UNGROUPED] then table.insert(order, 1, UNGROUPED) end
    return order
end

-- The teams of each group in Rematch's order, those its lists leave out last.
local function Members(source)
    local members, left = {}, {}
    local function Home(team)
        local id = team.favorite and team.homeID or team.groupID
        return id ~= FAVORITES and type(source.groups[id]) == "table" and id or UNGROUPED
    end
    for id, team in pairs(source.teams) do if type(team) == "table" then left[id] = Home(team) end end
    for id, group in pairs(source.groups) do
        members[id] = {}
        for _, teamID in ipairs(Table(Table(group).teams)) do
            if left[teamID] == id then left[teamID] = nil; table.insert(members[id], teamID) end
        end
    end
    local rest = {}
    for id in pairs(left) do rest[#rest + 1] = id end
    table.sort(rest, ByText)
    for _, id in ipairs(rest) do
        members[left[id]] = members[left[id]] or {}
        table.insert(members[left[id]], id)
    end
    return members
end

local function Pets(team, species, find)
    local pets, tags, details, used = {}, {}, {}, {}
    for slot = 1, 3 do if type(Table(team.pets)[slot]) == "string" then used[team.pets[slot]] = true end end
    for slot = 1, 3 do
        local raw = Table(team.pets)[slot]
        local ok, pet, tag = pcall(Strings.PetTag, Table(team.tags)[slot] or "")
        if not ok or pet == "empty" then
            pet, tag = "empty", {}
            if raw == 0 or raw == "ignored" or type(raw) == "string" and raw:match("^random:%d+$") then pet = raw end
            local known = type(raw) == "number" and raw > 0 and raw or type(raw) == "string" and species(raw)
            if known then pet, tag = known, { speciesID = known } end
        end
        local resolved
        if type(pet) == "number" and pet > 0 then
            resolved = type(raw) == "string" and species(raw) and raw or find(pet, used, tag.abilities)
            if resolved then used[resolved] = true end
        end
        pets[slot], tags[slot] = pet, tag
        details[slot] = { resolvedPetID = resolved, unresolved = type(pet) == "number" and pet > 0 and not resolved }
    end
    return pets, tags, details
end

--- species(petID) names the species of an owned pet; find(speciesID, used, abilities) picks another copy.
function Import.Preview(store, source, species, find)
    local document = { teams = {}, groups = {}, entries = {}, pets = {}, favorites = {}, scripts = 0, drafts = 0, missing = 0, skipped = 0 }
    local members = Members(source)
    for _, groupID in ipairs(GroupOrder(source)) do
        local list = members[groupID] or {}
        if groupID ~= UNGROUPED or #list > 0 then
            local index = #document.groups + 1
            document.groups[index] = Group(groupID, source.groups[groupID])
            document.entries[#document.entries + 1] = { group = index }
            for _, id in ipairs(list) do
                local old = source.teams[id]
                local usable = type(old.name) == "string" and old.name:find("%S") ~= nil
                if usable then
                    local team = { name = old.name:gsub("%s+", " "):match("^ ?(.-) ?$"), notes = type(old.notes) == "string" and old.notes or nil,
                        preferences = Preferences(old.preferences), targets = {} }
                    for _, target in ipairs(Table(old.targets)) do
                        target = tonumber(target) or tonumber(tostring(target):match("^target:(%d+)$"))
                        if Whole(target, 1) then team.targets[#team.targets + 1] = target end
                    end
                    local record = Table(old.winrecord)
                    if Whole(record.battles, 1) then
                        team.winrecord = { wins = Whole(record.wins, 0) or 0, losses = Whole(record.losses, 0) or 0, draws = Whole(record.draws, 0) or 0 }
                    end
                    local pets
                    team.pets, team.tags, pets = Pets(old, species, find)
                    usable = Teams.IsValid(team)
                    local code = usable and Table(source.scripts[id]).code
                    if type(code) == "string" and code:find("%S") then
                        document.scripts = document.scripts + 1
                        if #select(2, BattleBuddyScript.Parse(code)) == 0 then team.script = code
                        else team.scriptDraft, document.drafts = code, document.drafts + 1 end
                    end
                    if usable then
                        local number = #document.teams + 1
                        document.teams[number], document.pets[number] = team, pets
                        for _, pet in ipairs(pets) do if pet.unresolved then document.missing = document.missing + 1 end end
                        document.favorites[number] = old.favorite == true or nil
                        document.entries[#document.entries + 1] = { team = number, group = index }
                    end
                end
                if not usable then document.skipped = document.skipped + 1 end
            end
        end
    end
    return Strings.Preview(store, document)
end
