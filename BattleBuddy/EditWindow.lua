BattleBuddyEditWindow = {}

local Window = BattleBuddyEditWindow
local Dialog, Theme, C = BattleBuddySaveTeamDialog, BattleBuddyTheme, BattleBuddyCompatibility
local Alternatives, Teams = BattleBuddyAlternatives, BattleBuddyTeams
local TARGET = "Interface\\Icons\\Ability_Hunter_MarkedForDeath"
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local CHOICES, TARGETS = 3, 3
local frame, droppedAt
local specials = {
    [0] = { "Leveling slot", "Takes the first pet that fits from the leveling queue each time the team loads.", "Interface\\Icons\\INV_Pet_BattlePetTraining" },
    ignored = { "Ignored slot", "Loading the team leaves the pet in this slot alone.", "Interface\\Icons\\INV_Pet_ExitBattle" },
    empty = { "Empty slot", "Drag a pet here.", "Interface\\Icons\\INV_Box_PetCarrier_01" },
    random = { "Random pet", "Gets a new high-level pet each time the team loads.", "Interface\\Icons\\INV_Misc_Dice_01" },
}

local function Read(name, ...)
    local fn = C.ReadField(C_PetJournal, name)
    if type(fn) ~= "function" then return end
    local function Public(ok, ...)
        if not ok then return end
        local values = { ... }
        for index = 1, select("#", ...) do values[index] = C.PublicValue(values[index]) end
        return unpack(values, 1, select("#", ...))
    end
    return Public(pcall(fn, ...))
end

local function Describe(id, tag)
    local pet = { species = tag.speciesID }
    if type(id) == "string" and id:match("^BattlePet%-") then
        local species, custom, level, _, _, _, _, name, icon, family = Read("GetPetInfoByPetID", id)
        local _, _, _, _, quality = Read("GetPetStats", id)
        pet.species, pet.level, pet.quality = species or pet.species, level, quality
        pet.name, pet.icon, pet.family = custom or name, icon, family
    elseif type(id) == "number" and id > 0 then pet.species, pet.missing = id, true end
    if pet.species and not pet.name then pet.name, pet.icon, pet.family = Read("GetPetInfoBySpeciesID", pet.species) end
    return pet
end

local function Heading(x, y, text, note)
    local label = Theme.Text(frame, "GameFontNormal", "accent")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    if not note then return end
    local detail = Theme.Text(frame, "GameFontHighlightSmall", "muted")
    detail:SetPoint("LEFT", label, "RIGHT", 10, -1)
    detail:SetText(note)
end

local function TakeCursor(slot)
    local kind, id = GetCursorInfo()
    if C.PublicValue(kind) ~= "battlepet" then return false end
    if Dialog.SetPet(slot, C.PublicValueOfType(id, "string")) then ClearCursor() end
    droppedAt = GetTime()
    return true
end

-- The game does not hand a drop on to the parent, so each button of a column takes it.
local function OnClick(button, slot, action)
    button:SetScript("OnReceiveDrag", function() TakeCursor(slot) end)
    button:SetScript("OnClick", function()
        -- One drop can fire both OnReceiveDrag and OnClick.
        if not TakeCursor(slot) and droppedAt ~= GetTime() then action() end
    end)
end

local function Cell(column, slot, tier, side)
    local cell = CreateFrame("Button", nil, column.pet)
    cell:SetSize(109, 32)
    cell:SetPoint("TOPLEFT", 8 + (side - 1) * 111, -58 - (tier - 1) * 34)
    cell.fill = Theme.Fill(cell, "group")
    cell.face = Theme.Icon(cell, 26, 1)
    cell.face:SetPoint("LEFT", 3, 0)
    cell.name = Theme.Text(cell, "GameFontHighlightSmall", "muted", 73)
    cell.name:SetPoint("LEFT", 34, 0)
    OnClick(cell, slot, function() if cell.usable then Dialog.ChooseAbility(slot, tier, side) end end)
    cell:SetScript("OnEnter", function()
        if PetJournal_ShowAbilityTooltip and cell.abilityID and cell.species then
            PetJournal_ShowAbilityTooltip(cell, cell.abilityID, cell.species, cell.petID,
                not cell.usable and cell.required and "Requires level " .. cell.required or nil)
        end
    end)
    cell:SetScript("OnLeave", function() if PetJournal_HideAbilityTooltip then PetJournal_HideAbilityTooltip(cell) end end)
    return cell
end

local function Choice(column, slot, index)
    local row = CreateFrame("Button", nil, column.list)
    row:SetSize(220, 36)
    row:SetPoint("TOPLEFT", 8, -76 - (index - 1) * 38)
    row.fill = Theme.Fill(row, "group")
    row.face = Theme.Icon(row, 28, 2)
    row.face:SetPoint("LEFT", 4, 0)
    row.name = Theme.Text(row, "GameFontHighlight", nil, 176)
    row.name:SetPoint("TOPLEFT", 40, -5)
    row.detail = Theme.Text(row, "GameFontHighlightSmall", "muted", 176)
    row.detail:SetPoint("TOPLEFT", 40, -20)
    row:SetScript("OnEnter", function() Theme.Paint(row.fill, "hover") end)
    row:SetScript("OnLeave", function() Theme.Paint(row.fill, "group") end)
    OnClick(row, slot, function() Dialog.SetPet(slot, row.petID) end)
    Theme.Tooltip(row, function() return row.name:GetText(), row.detail:GetText() end)
    return row
end

local function Scrolls(owner, key, visible, count)
    owner:EnableMouseWheel(true)
    owner:SetScript("OnMouseWheel", function(_, delta)
        owner[key] = math.max(0, math.min((owner[key] or 0) - delta, count() - visible))
        Window.Refresh()
    end)
end

local function Column(slot)
    local column = CreateFrame("Button", nil, frame)
    column:SetSize(236, 226)
    column:SetPoint("TOPLEFT", 18 + (slot - 1) * 245, -188)
    Theme.Fill(column, "row")
    column.face = Theme.Icon(column, 42, 2)
    column.face:SetPoint("TOPLEFT", 8, -8)
    column.name = Theme.Text(column, "GameFontNormal", nil, 170)
    column.name:SetPoint("TOPLEFT", 58, -11)
    column.family = column:CreateTexture(nil, "ARTWORK")
    column.family:SetSize(15, 15)
    column.family:SetPoint("TOPLEFT", 58, -28)
    column.kind = Theme.Text(column, "GameFontHighlightSmall", "muted", 150)
    column.kind:SetPoint("TOPLEFT", 77, -30)

    column.pet = CreateFrame("Frame", nil, column)
    column.pet:SetAllPoints()
    column.cells = {}
    for tier = 1, 3 do
        for side = 1, 2 do column.cells[#column.cells + 1] = Cell(column, slot, tier, side) end
    end
    column.find = Theme.Button(column.pet, "Find alternatives", 220)
    column.find:SetPoint("TOPLEFT", 8, -164)
    OnClick(column.find, slot, function() Dialog.FindAlternatives(slot) end)

    column.special = CreateFrame("Frame", nil, column)
    column.special:SetAllPoints()
    column.about = Theme.Text(column.special, "GameFontHighlightSmall", "muted", 214)
    column.about:SetPoint("TOPLEFT", 10, -66)
    column.about:SetWordWrap(true)
    column.fixed = Theme.Button(column.special, "Use a fixed pet", 220)
    column.fixed:SetPoint("TOPLEFT", 8, -164)
    OnClick(column.fixed, slot, function() Dialog.SetFixed(slot) end)

    column.marks = CreateFrame("Frame", nil, column)
    column.marks:SetAllPoints()
    column.leveling = Theme.Button(column.marks, "Leveling slot", 109)
    column.leveling:SetPoint("TOPLEFT", 8, -193)
    OnClick(column.leveling, slot, function() Dialog.SetMark(slot, 0) end)
    column.ignore = Theme.Button(column.marks, "Ignore slot", 109)
    column.ignore:SetPoint("TOPLEFT", 119, -193)
    OnClick(column.ignore, slot, function() Dialog.SetMark(slot, "ignored") end)

    column.list = CreateFrame("Frame", nil, column)
    column.list:SetAllPoints()
    column.listTitle = Theme.Text(column.list, "GameFontHighlightSmall", "muted", 216)
    column.listTitle:SetPoint("TOPLEFT", 10, -60)
    column.choices = {}
    for index = 1, CHOICES do column.choices[index] = Choice(column, slot, index) end
    column.keep = Theme.Button(column.list, "Keep this pet", 220)
    column.keep:SetPoint("TOPLEFT", 8, -193)
    OnClick(column.keep, slot, function() Dialog.FindAlternatives(nil) end)
    Scrolls(column.list, "offset", CHOICES, function() return #(Dialog.found or {}) end)

    column:SetScript("OnReceiveDrag", function() TakeCursor(slot) end)
    column:SetScript("OnClick", function() TakeCursor(slot) end)
    return column
end

local function PaintPet(column, id, tag)
    local pet = Describe(id, tag)
    local quality = Theme.qualities[pet.quality]
    local color = quality and quality[2] or "dim"
    column.name:SetText(pet.name or "Unknown pet")
    Theme.Paint(column.name, color)
    Theme.Paint(column.face.rim, color)
    column.face.texture:SetTexture(pet.icon or UNKNOWN)
    column.family:SetTexture(Theme.FamilyIcon(pet.family))
    column.kind:SetText((Theme.families[pet.family] or "") .. (pet.missing and ", not owned" or pet.level and ", level " .. pet.level or ""))
    local list, levels
    if pet.species then list, levels = Read("GetPetAbilityList", pet.species) end
    for index, cell in ipairs(column.cells) do
        local tier, side = math.ceil(index / 2), (index - 1) % 2 + 1
        local ability = C.PublicValueOfType(C.ReadField(list, tier + (side - 1) * 3), "number")
        local required = C.PublicValueOfType(C.ReadField(levels, tier + (side - 1) * 3), "number")
        local name, icon
        if ability then name, icon = Read("GetPetAbilityInfo", ability) end
        cell.abilityID, cell.species, cell.petID, cell.required = ability, pet.species, not pet.missing and id or nil, required
        cell.usable = ability ~= nil and not (required and pet.level and required > pet.level)
        cell.picked = (tag.abilities or {})[tier] == side
        cell:SetShown(ability ~= nil)
        cell.name:SetText(name or "")
        cell.face.texture:SetTexture(icon or UNKNOWN)
        cell.face.texture:SetDesaturated(not cell.picked)
        Theme.Paint(cell.fill, cell.picked and "picked" or "group")
        Theme.Paint(cell.face.rim, cell.picked and "accent" or "line")
        Theme.Paint(cell.name, cell.picked and "accent" or cell.usable and "text" or "dim")
    end
end

local function PaintSpecial(column, slot, id)
    local special = specials[id] or type(id) == "string" and id:match("^random:") and specials.random or specials.empty
    column.name:SetText(special[1])
    Theme.Paint(column.name, id == 0 and "good" or "text")
    Theme.Paint(column.face.rim, id == 0 and "good" or "line")
    column.face.texture:SetTexture(special[3])
    column.family:SetTexture(nil)
    column.kind:SetText("")
    column.about:SetText(special[2])
    column.fixed:SetShown(Dialog.FixedPet(slot) ~= nil)
end

local function PaintChoices(column)
    local found, offset = Dialog.found or {}, column.list.offset or 0
    column.listTitle:SetText(#found == 0 and "You own no pet that fits here."
        or "Pets you own that fit here" .. (#found > CHOICES and (" (%d to %d of %d)"):format(offset + 1, math.min(offset + CHOICES, #found), #found) or ""))
    for index, row in ipairs(column.choices) do
        local result = found[offset + index]
        row:SetShown(result ~= nil)
        row.petID = result and result.pet.petID
        if result then
            local pet = Describe(row.petID, {})
            local quality = Theme.qualities[pet.quality]
            row.name:SetText((pet.name or "Unknown pet") .. (pet.level and " (" .. pet.level .. ")" or ""))
            Theme.Paint(row.name, quality and quality[2] or "text")
            Theme.Paint(row.face.rim, quality and quality[2] or "line")
            row.face.texture:SetTexture(pet.icon or UNKNOWN)
            row.detail:SetText(Alternatives.Describe(result))
        end
    end
end

local function PaintColumn(column, slot)
    local id, tag = Dialog.draft.pets[slot], Dialog.draft.tags[slot] or {}
    local concrete, finding = Dialog.IsPet(id), Dialog.finding == slot
    column.pet:SetShown(concrete and not finding)
    column.special:SetShown(not concrete)
    column.marks:SetShown(not finding)
    column.list:SetShown(finding)
    -- A greyed-out button would take a dropped pet and do nothing.
    column.leveling:SetShown(id ~= 0)
    column.ignore:SetShown(id ~= "ignored")
    if concrete then PaintPet(column, id, tag) else PaintSpecial(column, slot, id) end
    if finding then PaintChoices(column) else
        column.list.offset = 0
        for _, row in ipairs(column.choices) do row:Hide() end
    end
end

local function Record(label, record)
    return ("%s  %d won, %d lost"):format(label, record.wins, record.losses)
        .. (record.draws > 0 and (", %d drawn"):format(record.draws) or "")
end

local function PaintTargets()
    local list = Dialog.draft.targets
    frame.targets.offset = math.max(0, math.min(frame.targets.offset or 0, #list - TARGETS))
    for index, row in ipairs(frame.targetRows) do
        local position = frame.targets.offset + index
        local id = list[position]
        row.position = position
        row:SetShown(id ~= nil)
        row.name:SetText(id and Teams.TargetName(Dialog.draft, id) or "")
    end
    frame.noTarget:SetShown(#list == 0)
end

function Window.Refresh()
    local draft = Dialog.draft
    if not frame or not draft then return end
    Dialog.refreshing = true
    for edit, value in pairs({ [frame.name] = draft.name, [frame.note] = draft.notes or "", [frame.scriptEditor] = draft.script or "" }) do
        if edit:GetText() ~= value then edit:SetText(value); edit:SetCursorPosition(0) end
    end
    frame.group:SetText((Teams.GetGroup(Dialog.store, draft.groupID) or {}).name or "Ungrouped Teams")
    local pve, pvp = Teams.SplitRecord(draft)
    frame.pve:SetText(Record("PvE", pve))
    frame.pvp:SetText(Record("PvP", pvp))
    for slot, column in ipairs(frame.columns) do PaintColumn(column, slot) end
    PaintTargets()
    local written = (draft.script or ""):find("%S") ~= nil
    frame.status:SetText(not written and "This team has no script." or Dialog.scriptMessage or "")
    Theme.Paint(frame.status, not written and "muted" or Dialog.scriptValid and "good" or "bad")
    local valid, reason = Dialog.CanSave()
    frame.save:SetEnabled(valid)
    frame.save:SetPrimary(true)
    frame.feedback:SetText(reason or Dialog.NameTaken() and "A team with this name exists. Save asks what to do." or "")
    Dialog.refreshing = false
end

local function Edit(key, width, x, y)
    local edit = Theme.Edit(frame, width)
    edit:SetPoint("TOPLEFT", x, y)
    edit:SetScript("OnTextChanged", function(self, user)
        if user and not Dialog.refreshing then Dialog.SetField(key, self:GetText()) end
    end)
    edit:SetScript("OnEnterPressed", function() frame.save:Click() end)
    edit:SetScript("OnEscapePressed", Dialog.RequestClose)
    return edit
end

local function BuildTargets()
    Heading(20, -428, "Targets")
    frame.targets = Theme.Well(frame, 236, 130)
    frame.targets:SetPoint("TOPLEFT", 18, -448)
    frame.targetRows = {}
    for index = 1, TARGETS do
        local row = CreateFrame("Frame", nil, frame.targets)
        row:SetSize(228, 26)
        row:SetPoint("TOPLEFT", 4, -4 - (index - 1) * 28)
        Theme.Fill(row, "row")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", 6, 0)
        row.icon:SetTexture(TARGET)
        row.name = Theme.Text(row, "GameFontHighlight", nil, 170)
        row.name:SetPoint("LEFT", 28, 0)
        row.remove = CreateFrame("Button", nil, row)
        row.remove:SetSize(20, 20)
        row.remove:SetPoint("RIGHT", -4, 0)
        row.remove.sign = row.remove:CreateTexture(nil, "ARTWORK")
        row.remove.sign:SetSize(12, 12)
        row.remove.sign:SetPoint("CENTER")
        row.remove.sign:SetAtlas("common-search-clearbutton")
        row.remove:SetScript("OnClick", function() Dialog.RemoveTarget(row.position) end)
        Theme.Tooltip(row.remove, function() return "Remove this target" end)
        frame.targetRows[index] = row
    end
    Scrolls(frame.targets, "offset", TARGETS, function() return #Dialog.draft.targets end)
    frame.noTarget = Theme.Text(frame.targets, "GameFontHighlightSmall", "muted", 210, "CENTER")
    frame.noTarget:SetPoint("TOP", 0, -34)
    frame.noTarget:SetWordWrap(true)
    frame.noTarget:SetText("The team loads when you target one of its enemies.")
    frame.add = Theme.Button(frame.targets, "Add current target", 198)
    frame.add:SetPoint("BOTTOMLEFT", 4, 4)
    frame.add:SetScript("OnClick", Dialog.AddCurrentTarget)
    frame.known = Theme.SignButton(frame.targets, "common-dropdown-icon-next", 12, 28, 26, true, function(_, root)
        local groups, choices = {}, Dialog.TargetChoices()
        root:CreateTitle(#choices > 0 and "Choose a target" or "No recent or saved targets")
        for _, choice in ipairs(choices) do
            groups[choice.group] = groups[choice.group] or root:CreateButton(choice.group)
            groups[choice.group]:SetScrollMode(400)
            groups[choice.group]:CreateButton(choice.name, function() Dialog.AddTarget(choice.target) end)
        end
        root:SetScrollMode(500)
    end)
    frame.known:SetPoint("BOTTOMRIGHT", -4, 4)
end

local function BuildScript()
    Heading(265, -428, "Script", "runs when you press the Autobattle key; paste a shared script here")
    local area = Theme.TextArea(frame, 481, 130)
    area:SetPoint("TOPLEFT", 263, -448)
    local edit = area.edit
    edit:SetScript("OnEscapePressed", Dialog.RequestClose)
    edit:SetScript("OnTextChanged", function(self, user)
        if user and not Dialog.refreshing then Dialog.SetScript(self:GetText()) end
    end)
    frame.scriptEditor = edit
    frame.status = Theme.Text(frame, "GameFontHighlightSmall", "muted", 481)
    frame.status:SetPoint("TOPLEFT", 265, -583)
    frame.status:SetHeight(26)
    frame.status:SetJustifyV("TOP")
    frame.status:SetWordWrap(true)
end

local function Question(width, height, title)
    local window = Theme.Window(nil, width, height, title, frame)
    window:SetPoint("CENTER")
    window:SetFrameStrata("FULLSCREEN_DIALOG")
    window:SetFrameLevel(50)
    window.veil = CreateFrame("Frame", nil, window)
    window.veil:SetAllPoints(frame)
    window.veil:SetFrameLevel(10)
    window.veil:EnableMouse(true)
    window.veil:EnableMouseWheel(true)
    window.veil:SetScript("OnMouseWheel", function() end)
    Theme.Fill(window.veil, { 0, 0, 0 }):SetAlpha(0.5)
    window.close:SetScript("OnClick", Dialog.KeepEditing)
    window.text = Theme.Text(window, "GameFontHighlight", nil, width - 40)
    window.text:SetPoint("TOPLEFT", 20, -40)
    window.text:SetWordWrap(true)
    return window
end

local function Answer(window, index, text, callback)
    local button = Theme.Button(window, text, 112)
    button:SetPoint("BOTTOMRIGHT", -14 - (3 - index) * 118, 14)
    button:SetScript("OnClick", callback)
    return button
end

local function Faces(window, y)
    local faces = { title = Theme.Text(window, "GameFontNormal", "accent", 200) }
    faces.title:SetPoint("TOPLEFT", 20, y - 12)
    for index = 1, 3 do
        faces[index] = Theme.Icon(window, 38, 1)
        faces[index]:SetPoint("TOPLEFT", 230 + (index - 1) * 44, y)
    end
    return faces
end

local function ShowFaces(faces, title, team)
    faces.title:SetText(title)
    for index, face in ipairs(faces) do
        local id = team.pets[index]
        local special = specials[id]
        face.texture:SetTexture(special and special[3] or Describe(id, team.tags[index] or {}).icon or UNKNOWN)
    end
end

function Window.Confirm(kind, old)
    local confirm = frame.confirm
    confirm.TitleText:SetText(kind == "collision" and "This name is taken" or "Save the changed pets?")
    confirm.text:SetText(kind == "collision" and "Another team is already called " .. old.name .. ". Replace it, or keep both?"
        or "The pets in your slots differ from the saved team. Save them in " .. old.name .. "?")
    ShowFaces(confirm.before, "Saved team", old)
    ShowFaces(confirm.after, "Your changes", Dialog.draft)
    confirm.overwrite:SetText(kind == "collision" and "Replace it" or "Save")
    confirm.copy:SetShown(kind == "collision")
    confirm:Show()
end

local function Save(choice)
    frame.confirm:Hide()
    local saved, reason = Dialog.Save(choice)
    if saved or frame.confirm:IsShown() then return end
    Dialog.KeepEditing()
    frame.feedback:SetText(Teams.Explain(reason))
end

function Window.Build()
    frame = Theme.Window(nil, 764, 660, "Edit team")
    Window.frame = frame
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.close:SetScript("OnClick", Dialog.RequestClose)
    frame:EnableKeyboard(true)
    frame:SetScript("OnKeyDown", function(self, key)
        if C.PublicValueOfType(InCombatLockdown(), "boolean") == false then self:SetPropagateKeyboardInput(key ~= "ESCAPE") end
        if key ~= "ESCAPE" then return end
        if frame.unsaved:IsShown() or frame.confirm:IsShown() then Dialog.KeepEditing() else Dialog.RequestClose() end
    end)
    -- This fires just before combat locks the propagation setting.
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:SetScript("OnEvent", function(self) self:SetPropagateKeyboardInput(true) end)

    Heading(20, -36, "Name")
    frame.name = Edit("name", 356, 18, -52)
    Heading(390, -36, "Group")
    frame.group = Theme.ArrowButton(frame, "", 170, 26, function(_, root)
        for _, group in ipairs(Teams.ListGroups(Dialog.store)) do
            root:CreateRadio(group.name, function() return Dialog.draft.groupID == group.groupID end,
                function() Dialog.SetGroup(group.groupID) end)
        end
    end)
    frame.group.label:SetWidth(132)
    frame.group:SetPoint("TOPLEFT", 388, -50)
    Heading(578, -36, "Record")
    frame.pve = Theme.Text(frame, "GameFontHighlightSmall", nil, 170)
    frame.pve:SetPoint("TOPLEFT", 578, -52)
    frame.pvp = Theme.Text(frame, "GameFontHighlightSmall", nil, 170)
    frame.pvp:SetPoint("TOPLEFT", 578, -66)
    Heading(20, -88, "Note", "shown under the team name")
    local note = Theme.TextArea(frame, 726, 50)
    note:SetPoint("TOPLEFT", 18, -104)
    frame.note = note.edit
    frame.note:SetScript("OnEscapePressed", Dialog.RequestClose)
    frame.note:SetScript("OnTextChanged", function(self, user)
        if user and not Dialog.refreshing then Dialog.SetField("notes", self:GetText()) end
    end)
    Heading(20, -168, "Pets", "click an ability to choose it, drag a pet here to replace one")
    frame.columns = {}
    for slot = 1, 3 do frame.columns[slot] = Column(slot) end
    BuildTargets()
    BuildScript()
    Theme.Rule(frame, 726, -614)
    frame.feedback = Theme.Text(frame, "GameFontHighlightSmall", "hurt", 480)
    frame.feedback:SetPoint("BOTTOMLEFT", 20, 19)
    frame.cancel = Theme.Button(frame, "Cancel", 112)
    frame.cancel:SetPoint("BOTTOMRIGHT", -136, 12)
    frame.cancel:SetScript("OnClick", Dialog.RequestClose)
    frame.save = Theme.Button(frame, "Save", 112)
    frame.save:SetPoint("BOTTOMRIGHT", -18, 12)
    frame.save:SetScript("OnClick", function() Save() end)

    frame.confirm = Question(384, 222, "")
    frame.confirm.before = Faces(frame.confirm, -84)
    frame.confirm.after = Faces(frame.confirm, -130)
    frame.confirm.overwrite = Answer(frame.confirm, 1, "", function() Save("overwrite") end)
    frame.confirm.copy = Answer(frame.confirm, 2, "Keep both", function() Save("copy") end)
    Answer(frame.confirm, 3, "Back", Dialog.KeepEditing)
    frame.unsaved = Question(384, 130, "Unsaved changes")
    frame.unsaved.text:SetText("Save your changes to this team?")
    frame.unsaved.save = Answer(frame.unsaved, 1, "Save", function() frame.unsaved:Hide(); Save() end)
    frame.unsaved.discard = Answer(frame.unsaved, 2, "Discard", Dialog.Discard)
    frame.unsaved.keep = Answer(frame.unsaved, 3, "Back", Dialog.KeepEditing)
    return frame
end
