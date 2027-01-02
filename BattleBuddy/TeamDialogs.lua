-- luacheck: globals BattleBuddyTeams BattleBuddyTeamsPanel BattleBuddyCompatibility InCombatLockdown CreateFrame UIParent
BattleBuddyTeamDialogs = {}

local D, T, Theme = BattleBuddyTeamDialogs, BattleBuddyTeams, BattleBuddyTheme

local function Combat()
    local ok, value = pcall(InCombatLockdown)
    return not ok or BattleBuddyCompatibility.PublicValue(value) ~= false
end

local function Button(parent, text, width, point, x, y, callback)
    local button = Theme.Button(parent, text, width)
    button:SetPoint(point, x, y)
    button:SetScript("OnClick", callback)
    return button
end

local function Window(parent, title, width, height)
    local frame = Theme.Window("BattleBuddy" .. title:gsub(" ", ""), width, height, title, parent)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame.message = Theme.Text(frame, "GameFontHighlightSmall", nil, width - 32)
    frame.message:SetPoint("TOPLEFT", 16, -36)
    frame.message:SetHeight(28)
    frame.message:SetJustifyV("TOP")
    frame.message:SetWordWrap(true)
    return frame
end

local function Buttons(frame, accept)
    frame.accept = Button(frame, "Save", 112, "BOTTOMRIGHT", -16, 14, function()
        if Combat() then frame.message:SetText("Team changes are unavailable in combat.") else accept() end
    end)
    frame.accept:SetPrimary(true)
    frame.cancel = Button(frame, "Cancel", 112, "BOTTOMRIGHT", -134, 14, function() frame:Hide() end)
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
        local header = { name = group.name }
        for _, team in ipairs(T.ListTeams(edit.store, group.groupID)) do
            if not IndexOf(edit.teams, team.teamID) and team.name:lower():find(search, 1, true) then
                if header then rows[#rows + 1], header = header, nil end
                rows[#rows + 1] = { name = team.name, teamID = team.teamID }
            end
        end
    end
    if #rows == 0 then rows[1] = { name = "No other teams" } end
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
            row = CreateFrame("Button", nil, edit.content)
            row:SetSize(322, 26)
            row:SetPoint("TOPLEFT", 0, -(position - 1) * 28)
            row.fill = Theme.Fill(row, "row")
            row.label = Theme.Text(row, "GameFontHighlight", nil, 300)
            row.label:SetPoint("LEFT", 10, 0)
            row.SetText = function(_, text) row.label:SetText(text) end
            row.GetText = function() return row.label:GetText() end
            edit.rows[position] = row
        end
        row:SetText(data.name)
        row:SetEnabled(data.teamID ~= nil)
        local picked = not edit.picking and data.teamID ~= nil and data.teamID == edit.selected
        Theme.Paint(row.fill, picked and "picked" or data.teamID and "row" or "panel")
        Theme.Paint(row.label, picked and "accent" or data.teamID and "text" or "muted")
        row:SetScript("OnEnter", function() Theme.Paint(row.fill, data.teamID and not picked and "hover" or picked and "picked" or "panel") end)
        row:SetScript("OnLeave", function() Theme.Paint(row.fill, picked and "picked" or data.teamID and "row" or "panel") end)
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
    edit.content:SetHeight(math.max(1, #rows * 28))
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
    edit = Window(UIParent, "Teams for a target", 372, 400)
    edit.rows = {}
    edit.add = Button(edit, "Add", 82, "TOPLEFT", 16, -70, function()
        edit.picking = true
        edit.search:SetText("")
        RefreshTarget()
    end)
    edit.delete = Button(edit, "Remove", 82, "TOPLEFT", 102, -70, function()
        local index = IndexOf(edit.teams, edit.selected)
        if index then table.remove(edit.teams, index) end
        edit.selected = nil
        RefreshTarget()
    end)
    edit.up = Button(edit, "Up", 82, "TOPLEFT", 188, -70, function() MoveTeam(-1) end)
    edit.down = Button(edit, "Down", 82, "TOPLEFT", 274, -70, function() MoveTeam(1) end)
    edit.search = Theme.Search(edit, 244, "Search teams")
    edit.search:SetPoint("TOPLEFT", 22, -72)
    edit.search:HookScript("OnTextChanged", function() if edit.picking then RefreshTarget() end end)
    edit.back = Button(edit, "Back", 82, "TOPLEFT", 274, -70, function()
        edit.picking = false
        RefreshTarget()
    end)
    local scroll = CreateFrame("ScrollFrame", nil, edit)
    scroll:SetPoint("TOPLEFT", 16, -104)
    scroll:SetPoint("BOTTOMRIGHT", -34, 50)
    local bar = CreateFrame("EventFrame", nil, edit, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
    bar:SetHideIfUnscrollable(true)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
    edit.content = CreateFrame("Frame", nil, scroll)
    edit.content:SetSize(322, 1)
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
    edit.message:SetText("Teams for " .. name .. ". The first one is loaded.")
    RefreshTarget()
    edit:Show()
    return edit
end

local herder

function D.Herder(store)
    local panel = BattleBuddyTeamsPanel
    if Combat() or not panel.frame then return end
    if not herder then
        herder = Window(panel.frame, "Move teams", 300, 152)
        herder:SetScript("OnHide", function(self)
            panel.herd, panel.herding = nil, nil
            self:Hide()
        end)
        herder.message:SetText("Choose a group, then click teams to move them there.")
        herder.group = Theme.ArrowButton(herder, "", 268, 26, function() end)
        herder.group.label:SetWidth(226)
        herder.group:SetPoint("TOPLEFT", 16, -72)
        herder.accept = Button(herder, "Done", 112, "BOTTOMRIGHT", -16, 14, function() herder:Hide() end)
    end
    herder:ClearAllPoints()
    herder:SetPoint("TOPRIGHT", panel.frame, "TOPLEFT", -4, 0)
    panel.herd, panel.herding = nil, true
    herder.group:SetText("Choose a group")
    herder.group:SetupMenu(function(_, menu)
        menu:SetScrollMode(400)
        for _, group in ipairs(T.ListGroups(store)) do
            menu:CreateRadio(group.name, function() return panel.herd == group.groupID end, function()
                panel.herd = group.groupID
                herder.group:SetText(group.name)
            end)
        end
    end)
    herder:Show()
    return herder
end
