-- luacheck: globals BattleBuddyTeams BattleBuddyTeamsPanel BattleBuddyCompatibility InCombatLockdown CreateFrame UIParent
BattleBuddyTeamDialogs = {}

local D, T = BattleBuddyTeamDialogs, BattleBuddyTeams
local families = { "Humanoid", "Dragon", "Flying", "Undead", "Critter", "Magical", "Elemental", "Beast", "Water", "Mechanical" }

local function Combat()
    local ok, value = pcall(InCombatLockdown)
    return not ok or BattleBuddyCompatibility.PublicValue(value) ~= false
end

local function Label(parent, font, x, y, text)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("TOPLEFT", x, y)
    label:SetJustifyH("LEFT")
    label:SetText(text or "")
    return label
end

local function Button(parent, text, width, point, x, y, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetPoint(point, x, y)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end

local function Window(parent, title, width, height)
    local name = "BattleBuddy" .. title:gsub(" ", "")
    local frame = CreateFrame("Frame", name, parent, "BasicFrameTemplateWithInset")
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = name end
    frame:SetSize(width, height)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    frame.TitleText:SetText(title)
    frame.message = Label(frame, "GameFontHighlightSmall", 16, -34)
    frame.message:SetSize(width - 32, 32)
    return frame
end

local function Buttons(frame, accept)
    frame.accept = Button(frame, "Save", 100, "BOTTOMRIGHT", -14, 12, function()
        if Combat() then frame.message:SetText("Team changes are unavailable in combat.") else accept() end
    end)
    frame.cancel = Button(frame, "Cancel", 100, "BOTTOMRIGHT", -120, 12, function() frame:Hide() end)
end

local function Done(frame)
    frame:Hide()
    if frame.refresh then frame.refresh() end
end

local function IndexOf(list, value)
    for index, item in ipairs(list) do if item == value then return index end end
end

local edit

local function PickerRows()
    local rows, search = {}, edit.search:GetText():lower()
    for _, group in ipairs(T.ListGroups(edit.store)) do
        local header = { name = group.name, color = { 0.6, 0.6, 0.6 } }
        for _, team in ipairs(T.ListTeams(edit.store, group.groupID)) do
            if not IndexOf(edit.teams, team.teamID) and team.name:lower():find(search, 1, true) then
                if header then rows[#rows + 1], header = header, nil end
                rows[#rows + 1] = { name = team.name, teamID = team.teamID }
            end
        end
    end
    if #rows == 0 then rows[1] = { name = "No other teams", color = { 0.6, 0.6, 0.6 } } end
    return rows
end

local function AssignedRows()
    local rows = {}
    for _, id in ipairs(edit.teams) do
        rows[#rows + 1] = { name = (T.GetTeam(edit.store, id) or { name = "Deleted team" }).name, teamID = id }
    end
    return rows
end

local function RefreshTarget()
    local rows = edit.picking and PickerRows() or AssignedRows()
    local index = edit.selected and IndexOf(edit.teams, edit.selected)
    edit.add:SetShown(not edit.picking)
    edit.delete:SetShown(not edit.picking)
    edit.up:SetShown(not edit.picking)
    edit.down:SetShown(not edit.picking)
    edit.search:SetShown(edit.picking)
    edit.back:SetShown(edit.picking)
    edit.accept:SetEnabled(not edit.picking)
    edit.delete:SetEnabled(index ~= nil)
    edit.up:SetEnabled(index ~= nil and index > 1)
    edit.down:SetEnabled(index ~= nil and index < #edit.teams)
    for _, row in ipairs(edit.rows) do row:Hide() end
    for position, data in ipairs(rows) do
        local row = edit.rows[position]
        if not row then
            row = Button(edit.content, "", 290, "TOPLEFT", 0, -(position - 1) * 24)
            row.selected = row:CreateTexture(nil, "OVERLAY")
            row.selected:SetSize(4, 18)
            row.selected:SetPoint("LEFT", 2, 0)
            row.selected:SetColorTexture(1, 0.82, 0)
            edit.rows[position] = row
        end
        row:SetText(data.name)
        row:SetEnabled(data.teamID ~= nil)
        row.selected:SetShown(not edit.picking and data.teamID == edit.selected)
        row:SetScript("OnClick", function()
            if edit.picking then
                edit.teams[#edit.teams + 1] = data.teamID
                edit.picking = false
            end
            edit.selected = data.teamID
            RefreshTarget()
        end)
        row:Show()
    end
    edit.content:SetHeight(math.max(1, #rows * 24))
end

local function TargetTeamIDs()
    local ids = {}
    for index, team in ipairs(T.ListByTarget(edit.store, edit.target)) do ids[index] = team.teamID end
    return ids
end

local function MoveTeam(offset)
    local index = IndexOf(edit.teams, edit.selected)
    if not index or not edit.teams[index + offset] then return end
    edit.teams[index], edit.teams[index + offset] = edit.teams[index + offset], edit.teams[index]
    RefreshTarget()
end

local function BuildTarget()
    edit = Window(UIParent, "Edit Target", 350, 380)
    edit.rows = {}
    edit.add = Button(edit, "Add", 74, "TOPLEFT", 14, -70, function()
        edit.picking = true
        edit.search:SetText("")
        RefreshTarget()
    end)
    edit.delete = Button(edit, "Delete", 74, "TOPLEFT", 92, -70, function()
        local index = IndexOf(edit.teams, edit.selected)
        if index then table.remove(edit.teams, index) end
        edit.selected = nil
        RefreshTarget()
    end)
    edit.up = Button(edit, "Up", 74, "TOPLEFT", 170, -70, function() MoveTeam(-1) end)
    edit.down = Button(edit, "Down", 74, "TOPLEFT", 248, -70, function() MoveTeam(1) end)
    edit.search = CreateFrame("EditBox", nil, edit, "SearchBoxTemplate")
    edit.search:SetSize(216, 24)
    edit.search:SetPoint("TOPLEFT", 20, -70)
    edit.search:SetAutoFocus(false)
    edit.search:HookScript("OnTextChanged", function() if edit.picking then RefreshTarget() end end)
    edit.back = Button(edit, "Back", 74, "TOPLEFT", 248, -70, function()
        edit.picking = false
        RefreshTarget()
    end)
    local scroll = CreateFrame("ScrollFrame", nil, edit, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -102)
    scroll:SetPoint("BOTTOMRIGHT", -36, 46)
    edit.content = CreateFrame("Frame", nil, scroll)
    edit.content:SetSize(290, 1)
    scroll:SetScrollChild(edit.content)
    Buttons(edit, function()
        if table.concat(TargetTeamIDs(), ",") ~= edit.opened
            or not T.SetTargetTeams(edit.store, { key = edit.target, name = edit.savedName }, edit.teams) then
            edit.message:SetText("The saved teams changed meanwhile. Close this window and open it again.")
            return
        end
        Done(edit)
    end)
end

function D.EditTarget(store, target, name, refresh)
    if Combat() then return end
    if not edit then BuildTarget() end
    edit.store, edit.target, edit.savedName, edit.refresh = store, target, nil, refresh
    edit.teams, edit.selected, edit.picking = TargetTeamIDs(), nil, false
    edit.opened = table.concat(edit.teams, ",")
    for _, id in ipairs(edit.teams) do
        edit.savedName = edit.savedName or (T.GetTeam(store, id).targetNames or {})[target]
    end
    edit.message:SetText("Teams for " .. name .. ". The first one is preferred.")
    RefreshTarget()
    edit:Show()
    return edit
end

local prefs

local function RefreshTypes()
    for index, button in ipairs(prefs.types) do
        button.icon:SetDesaturated(prefs.expectedDD ~= index)
        button.selected:SetShown(prefs.expectedDD == index)
    end
end

local function ReadPreferences()
    local values = { expectedDD = prefs.expectedDD, allowMM = prefs.allow:GetChecked() or nil }
    for key, box in pairs(prefs.values) do
        local text = box:GetText()
        if text ~= "" then
            local value = text:match("^%d+%.?%d*$") and tonumber(text)
            if not value or (key == "minXP" or key == "maxXP") and value > 25 then return nil, "Enter valid preference values." end
            values[key] = value
        end
    end
    if (values.minXP or 0) > (values.maxXP or math.huge) or (values.minHP or 0) > (values.maxHP or math.huge) then
        return nil, "Minimum must not exceed maximum."
    end
    return values
end

local function FillPreferences(values)
    for key, box in pairs(prefs.values) do box:SetText(values[key] and tostring(values[key]) or "") end
    prefs.allow:SetChecked(values.allowMM == true)
    prefs.expectedDD = values.expectedDD
    RefreshTypes()
end

local function BuildPreferences()
    prefs = Window(UIParent, "Leveling Preferences", 350, 270)
    prefs.values, prefs.types = {}, {}
    for index, field in ipairs({ { "minXP", "Level Min" }, { "maxXP", "Max" }, { "minHP", "Health Min" }, { "maxHP", "Max" } }) do
        local x, y = index % 2 == 1 and 16 or 190, index < 3 and -76 or -106
        Label(prefs, "GameFontNormal", x, y, field[2])
        local box = CreateFrame("EditBox", nil, prefs, "InputBoxTemplate")
        box:SetSize(56, 24)
        box:SetPoint("TOPLEFT", x + (index % 2 == 1 and 84 or 44), y + 6)
        box:SetAutoFocus(false)
        box:SetMaxLetters(6)
        prefs.values[field[1]] = box
    end
    prefs.allow = CreateFrame("CheckButton", nil, prefs, "UICheckButtonTemplate")
    prefs.allow:SetSize(24, 24)
    prefs.allow:SetPoint("TOPLEFT", 12, -130)
    Label(prefs, "GameFontNormal", 40, -136, "Allow any Magic or Mechanical")
    Label(prefs, "GameFontNormal", 16, -164, "Expected Damage Taken")
    for index, family in ipairs(families) do
        local button = CreateFrame("Button", nil, prefs)
        button:SetSize(24, 24)
        button:SetPoint("TOPLEFT", 16 + (index - 1) * 31, -186)
        button.selected = button:CreateTexture(nil, "BACKGROUND")
        button.selected:SetSize(28, 28)
        button.selected:SetPoint("CENTER", 0, 0)
        button.selected:SetColorTexture(1, 0.82, 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints()
        button.icon:SetTexture("Interface\\Icons\\Pet_Type_" .. family)
        button:SetScript("OnClick", function()
            prefs.expectedDD = prefs.expectedDD ~= index and index or nil
            RefreshTypes()
        end)
        prefs.types[index] = button
    end
    prefs.clear = Button(prefs, "Clear", 80, "BOTTOMLEFT", 14, 12, function() FillPreferences({}) end)
    Buttons(prefs, function()
        local values, reason = ReadPreferences()
        if values and not T.EditGroup(prefs.store, prefs.groupID, { preferences = values }) then
            values, reason = nil, "This group can no longer be changed."
        end
        if not values then prefs.message:SetText(reason) else Done(prefs) end
    end)
end

function D.Preferences(store, groupID, refresh)
    local group = not Combat() and T.GetGroup(store, groupID)
    if not group or group.meta then return end
    if not prefs then BuildPreferences() end
    prefs.store, prefs.groupID, prefs.refresh = store, groupID, refresh
    prefs.message:SetText("For teams in " .. group.name .. ". A team's own preferences win.")
    FillPreferences(group.preferences or {})
    prefs:Show()
    return prefs
end

local herder

function D.Herder(store)
    local panel = BattleBuddyTeamsPanel
    if Combat() or not panel.frame then return end
    if not herder then
        herder = Window(panel.frame, "Team Herder", 286, 140)
        herder:SetScript("OnHide", function(self)
            panel.herd, panel.herding = nil, nil
            self:Hide()
        end)
        herder.message:SetText("Choose a group, then click teams to move them there.")
        herder.group = CreateFrame("DropdownButton", nil, herder, "WowStyle1DropdownTemplate")
        herder.group:SetSize(250, 26)
        herder.group:SetPoint("TOPLEFT", 18, -72)
        herder.group:SetDefaultText("Choose a group")
        herder.accept = Button(herder, "Done", 100, "BOTTOMRIGHT", -14, 10, function() herder:Hide() end)
    end
    herder:ClearAllPoints()
    herder:SetPoint("TOPRIGHT", panel.frame, "TOPLEFT", -4, 0)
    panel.herd, panel.herding = nil, true
    herder.group:SetupMenu(function(_, menu)
        menu:SetScrollMode(400)
        for _, group in ipairs(T.ListGroups(store)) do
            menu:CreateRadio(group.name, function() return panel.herd == group.groupID end, function() panel.herd = group.groupID end)
        end
    end)
    herder:Show()
    return herder
end
