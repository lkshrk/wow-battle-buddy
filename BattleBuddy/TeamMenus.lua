BattleBuddyTeamMenus = {}

local M, T, X = BattleBuddyTeamMenus, BattleBuddyTeams, BattleBuddyTeamStrings
local dialogFrame
local exportSettings = { preferences = "exportIncludePreferences", notes = "exportIncludeNotes" }

local function Combat()
    local ok, value = pcall(InCombatLockdown)
    return not ok or BattleBuddyCompatibility.PublicValue(value) ~= false
end

local function Layout(frame)
    local model = frame.model
    local conflicts = model.conflicts ~= nil
    frame.load:SetShown(model.import == true and not model.preview)
    frame.scroll:SetPoint("BOTTOMRIGHT", -34, 48 + (model.import and 40 or 0) + ((conflicts or model.options) and 28 or 0))
    for key, check in pairs(frame.options) do
        check:SetShown(model.options ~= nil)
        check:SetChecked(model.options ~= nil and model.options[key])
    end
    for key, radio in pairs(frame.conflicts) do
        radio:SetShown(conflicts)
        radio:SetChecked(model.conflicts == key)
    end
end

local function Choice(frame, template, x, text, callback)
    local button = CreateFrame("CheckButton", nil, frame, template)
    button:SetSize(24, 24)
    button:SetPoint("BOTTOMLEFT", x, 42)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetPoint("LEFT", button, "RIGHT", 2, 0)
    button.label:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end

local function Present(model, callbacks)
    if callbacks.dialog then callbacks.dialog(model); return model end
    if not dialogFrame then
        local frame = CreateFrame("Frame", "BattleBuddyTeamText", UIParent, "BasicFrameTemplateWithInset")
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "BattleBuddyTeamText" end
        frame:SetSize(460, 350)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame.TitleText:SetText("BattleBuddy")
        frame.message = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        frame.message:SetPoint("TOPLEFT", 16, -34)
        frame.message:SetSize(424, 64)
        frame.message:SetJustifyH("LEFT")
        frame.deleteTeams = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        frame.deleteTeams:SetPoint("TOPLEFT", 16, -98)
        frame.deleteTeams.label = frame.deleteTeams:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        frame.deleteTeams.label:SetPoint("LEFT", frame.deleteTeams, "RIGHT", 4, 0)
        frame.deleteTeams.label:SetText("Also delete the teams in this group")
        frame.deleteTeams:SetScript("OnClick", function(self)
            frame.model.deleteTeams = self:GetChecked() == true
        end)
        local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        frame.scroll = scroll
        scroll:SetPoint("TOPLEFT", 16, -104)
        scroll:SetPoint("BOTTOMRIGHT", -34, 88)
        frame.edit = CreateFrame("EditBox", nil, scroll)
        frame.edit:SetSize(404, 180)
        frame.edit:SetMultiLine(true)
        frame.edit:SetAutoFocus(false)
        frame.edit:SetFontObject("ChatFontNormal")
        scroll:SetScrollChild(frame.edit)
        frame.edit:SetScript("OnCursorChanged", function(_, _, y, _, height)
            if not frame.model.import then return end
            local public = BattleBuddyCompatibility.PublicValueOfType
            y, height = public(y, "number"), public(height, "number")
            local offset = public(scroll:GetVerticalScroll(), "number")
            local visible = public(scroll:GetHeight(), "number")
            local range = public(scroll:GetVerticalScrollRange(), "number")
            if not y or not height or not offset or not visible or not range then return end
            local top = -y
            if top < offset then scroll:SetVerticalScroll(math.max(0, top))
            elseif top + height > offset + visible then
                scroll:SetVerticalScroll(math.min(range, top + height - visible))
            end
        end)
        frame.edit:SetScript("OnTextChanged", function(self)
            local current = frame.model
            if not current or not current.Describe or current.preview then return end
            local text, attempts = self:GetText(), current.attempts
            C_Timer.After(0.2, function()
                if frame.model == current and not current.preview and current.attempts == attempts and self:GetText() == text then
                    frame.error:SetText(current:Describe(text))
                end
            end)
        end)
        frame.error = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        frame.error:SetPoint("TOPLEFT", scroll, "BOTTOMLEFT", 0, -6)
        frame.error:SetSize(424, 36)
        frame.error:SetJustifyH("LEFT")
        frame.edit:SetScript("OnEscapePressed", function() frame:Hide() end)
        frame.accept = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        frame.accept:SetSize(120, 24)
        frame.accept:SetPoint("BOTTOMRIGHT", -16, 12)
        frame.accept:SetScript("OnClick", function()
            local current = frame.model
            current.attempts = (current.attempts or 0) + 1
            local ok, reason = current:Submit(frame.edit:GetText())
            frame.error:SetText("")
            if not ok then
                local feedback = current.import and frame.error or frame.message
                feedback:SetText(reason and T.Explain(reason) or "Unable to complete this action")
            elseif current.done then frame:Hide()
            else
                frame.message:SetText(current.message or "")
                frame.accept:SetText(current.acceptLabel or "Save")
                frame.edit:SetText(current.text or "")
                Layout(frame)
            end
        end)
        local cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        cancel:SetSize(100, 24)
        cancel:SetText("Cancel")
        cancel:SetPoint("RIGHT", frame.accept, "LEFT", -8, 0)
        cancel:SetScript("OnClick", function() frame:Hide() end)
        frame.load = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        frame.load:SetSize(100, 24)
        frame.load:SetText("Load")
        frame.load:SetPoint("RIGHT", cancel, "LEFT", -8, 0)
        frame.load:SetScript("OnClick", function()
            local current = frame.model
            current.attempts = (current.attempts or 0) + 1
            local ok, reason = current:Load(frame.edit:GetText())
            frame.error:SetText(not ok and reason or "")
            if ok then frame:Hide() end
        end)
        frame.options, frame.conflicts = {}, {}
        for index, option in ipairs({ { "preferences", "Include preferences" }, { "notes", "Include notes" } }) do
            frame.options[option[1]] = Choice(frame, "UICheckButtonTemplate", 16 + (index - 1) * 190, option[2], function()
                frame.model:SetOption(option[1], not frame.model.options[option[1]])
                frame.message:SetText(frame.model.message)
                frame.edit:SetText(frame.model.text)
                frame.edit:SetFocus()
                frame.edit:HighlightText()
                Layout(frame)
            end)
        end
        for index, choice in ipairs({ { "copy", "Create copies" }, { "replace", "Replace existing teams" } }) do
            frame.conflicts[choice[1]] = Choice(frame, "UIRadioButtonTemplate", 16 + (index - 1) * 190, choice[2], function()
                frame.model.conflicts = choice[1]
                Layout(frame)
            end)
        end
        dialogFrame = frame
    end
    local frame = dialogFrame
    frame.model = model
    Layout(frame)
    frame.scroll:SetVerticalScroll(0)
    frame.deleteTeams:SetShown(model.deleteTeams ~= nil)
    frame.deleteTeams:SetChecked(model.deleteTeams == true)
    frame.edit:SetShown(model.deleteTeams == nil)
    frame.edit:SetMultiLine(not model.line)
    frame.edit:SetScript("OnEnterPressed", model.line and function() frame.accept:Click() end or nil)
    frame.TitleText:SetText(model.title)
    frame.message:SetText(model.message or "")
    frame.error:SetText("")
    frame.edit:SetText(model.text or "")
    frame.accept:SetText(model.acceptLabel or "Save")
    frame:Show()
    if model.text ~= nil then frame.edit:SetFocus(); frame.edit:HighlightText() end
    return model
end

local function Action(callbacks, operation)
    return function(...)
        if Combat() then return nil, "Team changes are unavailable in combat." end
        local result, reason = operation(...)
        if result and callbacks.refresh then callbacks.refresh() end
        return result, reason
    end
end

local function Dialog(callbacks, title, text, operation, message, acceptLabel, deleteTeams)
    local model = { title = title, text = text, message = message, acceptLabel = acceptLabel, deleteTeams = deleteTeams }
    function model:Submit(value)
        if Combat() then return nil, "Team changes are unavailable in combat." end
        if self.done then return nil, "This dialog is already complete" end
        local result, reason = operation(value, self.deleteTeams)
        self.done = not not result
        return result, reason
    end
    model.line = text ~= nil and title ~= "Set Notes"
    return Present(model, callbacks)
end

local function Export(callbacks, title, generate, message)
    local model = { title = title, acceptLabel = "Okay", options = {} }
    for key, setting in pairs(exportSettings) do model.options[key] = BattleBuddyConfig.GetSetting(setting) end
    local function Generate()
        local text, reason = generate({ includePreferences = model.options.preferences, includeNotes = model.options.notes })
        model.text = text or ""
        model.message = reason and "Unable to export: " .. reason:gsub("^.-:%d+: ", "") or message or "Select the text and copy it."
    end
    function model:SetOption(key, value)
        self.options[key] = value
        BattleBuddyConfig.SetSetting(exportSettings[key], value)
        Generate()
    end
    function model:Submit()
        self.done = true
        return true
    end
    Generate()
    return Present(model, callbacks)
end

local function Names(names)
    local more = #names > 3 and " and " .. #names - 3 .. " more" or ""
    return table.concat(names, ", ", 1, math.min(#names, 3)) .. more .. "."
end

local function ExportWarning(teams)
    local drafts, unnumbered, lines = {}, {}, {}
    for _, team in ipairs(teams) do
        if team.scriptDraft then drafts[#drafts + 1] = team.name end
        for _, target in ipairs(team.targets or {}) do
            if type(target) == "string" then unnumbered[#unnumbered + 1] = team.name; break end
        end
    end
    if #drafts > 0 then lines[1] = "Script drafts with errors are left out: " .. Names(drafts) end
    if #unnumbered > 0 then lines[#lines + 1] = "Targets known only by name are left out: " .. Names(unnumbered) end
    if #lines > 0 then return table.concat(lines, " ") end
end

local function PlainText(team, options)
    options.petName = BattleBuddyAlternatives.SpeciesName
    options.familyName = function(family) return _G["BATTLE_PET_NAME_" .. family] end
    return X.PlainText(team, options)
end

local function ImportScript(text)
    if text:match("# Version: 2") and not text:match("^%s*#.-\n# Code Start\n.-\n# Code End%s*$") then
        return nil, "Incomplete script share string."
    end
    if text:match("^%s*#") and (text:match("# Version: [12]") or text:find("(Script)", 1, true)) then
        local document, reason = X.Decode(text)
        reason = reason and reason:gsub("^.-:%d+: ", "")
        if not document and reason ~= "Missing Rematch team metadata" and reason ~= "Missing team metadata" then
            return nil, reason
        end
    end
    return BattleBuddyScript.Import(text)
end

local function Classify(store, value, resolver)
    if type(value) ~= "string" or #value > 1024 * 1024 or value:find("%z") then
        return nil, nil, "Paste a team or PBS script (up to 1 MB)."
    end
    value = value:gsub("\r\n", "\n")
    local preview = X.Import(store, value, resolver)
    if preview then return preview end
    local lines, candidate, index = {}, nil, nil
    for line in (value .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = line
        local decoded = X.Import(store, line, resolver)
        if decoded and decoded.kind == "team" then
            if candidate then return nil, nil, "Paste multiple teams without a separate script." end
            candidate, index = decoded, #lines
        end
    end
    if candidate then table.remove(lines, index) end
    local scriptText = table.concat(lines, "\n"):match("^%s*(.-)%s*$")
    local script, reason = ImportScript(scriptText)
    if not script then
        return nil, nil, "Unable to read a team or PBS script: " .. tostring(reason):gsub("^.-:%d+: ", "")
    end
    if candidate then
        local draft = candidate.teams[1]
        if draft.script and draft.script ~= script then return nil, nil, "The pasted scripts differ. Keep only one script." end
        draft.script = script
        return candidate
    end
    return nil, { script = script }
end

local function Parse(store, value, find)
    find = find or BattleBuddyAlternatives.Resolver()
    local preview, draft, reason = Classify(store, value, function(pet, tag, _, _, used) return find(pet, used, tag.abilities) end)
    if preview and preview.kind == "team" then
        draft = preview.teams[1]
        for slot, pet in ipairs(preview.pets[1]) do draft.pets[slot] = pet.resolvedPetID or draft.pets[slot] end
    end
    return preview, draft, reason
end

local function Describe(store, text, find)
    if not text:find("%S") then return "" end
    local preview, draft = Parse(store, text, find)
    if preview and not draft then
        local taken = 0
        for _, conflict in ipairs(preview.conflicts) do if conflict.teamID then taken = taken + 1 end end
        return #preview.teams .. " teams recognized" .. (taken > 0 and ", " .. taken .. " with a name you already use." or ".")
    end
    if not draft then return "No team or script recognized yet." end
    if not preview then return "A script without a team." end
    local pets = {}
    for slot = 1, 3 do
        local id, tag = draft.pets[slot], (draft.tags or {})[slot] or {}
        local species = type(id) == "number" and id > 0 and id or tag.speciesID
        local name = BattleBuddyAlternatives.SpeciesName(species)
        if name then pets[#pets + 1] = name .. (type(id) == "number" and " (missing)" or "") end
    end
    return draft.name .. ": " .. (#pets > 0 and table.concat(pets, ", ") or "no pets") .. (draft.script and ", with a script" or "") .. "."
end

function M.Import(store, callbacks, groupID)
    callbacks = callbacks or {}
    if Combat() then return nil, "Team changes are unavailable in combat." end
    local model = { title = "Import Teams", text = "", acceptLabel = "Continue", import = true,
        message = "Paste a team, PBS script, or both. Load puts a single team in your slots without saving it." }
    local find = BattleBuddyAlternatives.Resolver()
    function model:Describe(value) return Describe(store, value, find) end
    function model:Load(value)
        if self.done then return nil, "This dialog is already complete" end
        local preview, draft, problem = Parse(store, value)
        if problem then return nil, problem end
        if not preview then return nil, "A script alone cannot be loaded." end
        if not draft then return nil, "Only a single team can be loaded without saving." end
        local ok, reason = BattleBuddyTeamsPanel.LoadUnsaved(draft)
        self.done = ok == true
        return ok, reason
    end
    function model:Submit(value)
        if Combat() then return nil, "Team changes are unavailable in combat." end
        if self.done then return nil, "This dialog is already complete" end
        if not self.preview then
            local preview, draft, reason = Parse(store, value)
            if not preview and not draft then return nil, reason end
            local scriptOnly = preview == nil
            if draft then
                draft.groupID = groupID or draft.groupID
                local result, problem = BattleBuddySaveTeamDialog.Open("saveAs", {
                    draft = draft, store = store, tab = scriptOnly and "script" or nil,
                })
                self.done = not not result
                return result, problem
            end
            self.preview, self.acceptLabel = preview, "Import " .. #preview.teams .. " teams"
            local names, unresolved = {}, 0
            for index, team in ipairs(preview.teams) do
                names[#names + 1] = team.name .. (preview.scriptPresent[index] and " (script included)" or "")
                for _, pet in ipairs(preview.pets[index]) do
                    if pet.unresolved then unresolved = unresolved + 1 end
                end
            end
            self.text = table.concat(names, "\n")
            for _, conflict in ipairs(preview.conflicts) do
                if conflict.teamID then self.conflicts = "copy" end
            end
            self.message = #preview.teams .. " teams; " .. #preview.conflicts .. " name conflicts; "
                .. unresolved .. " unresolved pets; " .. #preview.warnings .. " warnings. Confirm to import."
            if self.conflicts then
                self.message = self.message .. " Replace also overwrites notes, script, targets and preferences, and resets the win record."
            end
            return true
        end
        local result, reason = X.ApplyImport(store, self.preview, { groupID = groupID, conflicts = self.conflicts or "copy" })
        if result then
            self.done = true
            if BattleBuddyTeamsPanel then BattleBuddyTeamsPanel.UnloadReplaced(store, result.teams) end
            if callbacks.refresh then callbacks.refresh() end
        end
        return result, reason
    end
    return Present(model, callbacks)
end

local function Entry(label, action, disabled, children)
    local guarded
    if action then guarded = function(...)
        if Combat() then return nil, "Team changes are unavailable in combat." end
        return action(...)
    end end
    return { label = label, action = guarded, disabled = disabled, children = children }
end

local DIVIDER = { divider = true }

local function Danger(label, action)
    local entry = Entry(label, action)
    entry.danger = true
    return entry
end

local function NewGroup(store, callbacks)
    return Dialog(callbacks, "New Group", "", Action(callbacks, function(name)
        return T.CreateGroup(store, { name = name })
    end))
end

function M.TargetName(team, id)
    local name = (team.targetNames or {})[id]
    if name then return name end
    if type(id) == "string" then return id:sub(6) end
    for _, record in ipairs(BattleBuddyEncounterContent and BattleBuddyEncounterContent.Records or {}) do
        for _, selector in ipairs(record.selectors) do
            if selector.npcID == id then return record.display.fallbackLabel end
        end
    end
    return "NPC " .. id
end

--- Shows the enemy in the top strip and opens the teams saved for it.
local function TargetEntry(store, id, team, callbacks)
    if not team.targets or #team.targets == 0 then
        return Entry("Target", function()
            return BattleBuddySaveTeamDialog.Open("save", { teamID = id, store = store, tab = "Targets" })
        end)
    end
    local children = {}
    for index, target in ipairs(team.targets) do
        local name = M.TargetName(team, target)
        children[index] = Entry(name, function()
            BattleBuddyTopStrip.SetTarget({ key = target, npcID = type(target) == "number" and target or nil, name = name })
            BattleBuddyTeamDialogs.EditTarget(store, target, name, callbacks.refresh)
        end)
    end
    return Entry("Target", children[1].action, nil, #children > 1 and children or nil)
end

function M.TeamEntries(store, id, callbacks)
    callbacks = callbacks or {}
    local team = T.GetTeam(store, id)
    if not team then return {} end
    local destinations = {}
    for _, group in ipairs(T.ListGroups(store)) do
        if group.groupID ~= team.groupID then
            destinations[#destinations + 1] = Entry(group.name,
                Action(callbacks, function() return T.MoveTeam(store, id, group.groupID) end))
        end
    end
    return {
        callbacks.loadedTeamID == id and Entry("Unload", callbacks.unload)
            or Entry("Load", function() return BattleBuddyLoadout.RequestLoad(id) end),
        Entry("Edit", function() return BattleBuddySaveTeamDialog.Open("save", { teamID = id, store = store }) end),
        TargetEntry(store, id, team, callbacks),
        Entry("Move to group", nil, nil, destinations),
        Entry("Export", nil, nil, {
            Entry("To import again", function() Export(callbacks, "Export Team",
                function(options) return X.ExportTeam(store, id, options) end, ExportWarning({ team })) end),
            Entry("As readable text", function() Export(callbacks, "Plain Text",
                function(options) return PlainText(team, options) end, "Readable text to share. It cannot be imported again.") end),
        }),
        Entry("Duplicate", Action(callbacks, function() return T.DuplicateTeam(store, id) end)),
        DIVIDER,
        Danger("Delete", function()
            Dialog(callbacks, "Delete Team", nil, Action(callbacks, function() return T.DeleteTeam(store, id, true) end),
                "Delete " .. team.name .. "? This cannot be undone.", "Delete")
        end),
    }
end

local function EditEntries(store, id, group, callbacks)
    local entries = {}
    for index, field in ipairs({ { "Name", "name" }, { "Color (RGB hex)", "color" }, { "Icon (file ID)", "icon" } }) do
        local label, key = field[1], field[2]
        entries[index] = Entry(label, function()
            Dialog(callbacks, label, tostring(group[key] or ""), Action(callbacks, function(value)
                if key == "icon" and value ~= "" then
                    value = tonumber(value)
                    if not value then return nil, "Enter a numeric file ID or leave empty" end
                end
                return T.EditGroup(store, id, { [key] = value })
            end))
        end)
    end
    return entries
end

--- System groups only offer what they allow.
function M.GroupEntries(store, id, callbacks)
    callbacks = callbacks or {}
    local group = T.GetGroup(store, id)
    if not group then return {} end
    local entries = {}
    local function Add(...) entries[#entries + 1] = Entry(...) end
    if not group.meta then
        local sorts, tabs = {}, 0
        for index, sort in ipairs({ { "By name", "alpha" }, { "By wins", "wins" }, { "My order", "custom" } }) do
            sorts[index] = Entry(sort[1], Action(callbacks, function() return T.EditGroup(store, id, { sortMode = sort[2] }) end))
        end
        for _, other in ipairs(T.ListGroups(store)) do if other.showTab then tabs = tabs + 1 end end
        Add("Edit", nil, nil, EditEntries(store, id, group, callbacks))
        Add("Sort", nil, nil, sorts)
        Add(group.showTab and "Hide side tab" or "Show as side tab", Action(callbacks, function()
            return T.EditGroup(store, id, { showTab = not group.showTab })
        end), not group.showTab and tabs >= 16 and "16 of 16 tabs are in use" or nil)
    end
    Add("Export", function() Export(callbacks, "Export Group",
        function(options) return X.ExportGroup(store, id, options) end, ExportWarning(T.ListTeams(store, id))) end)
    Add("Import into this group", function() M.Import(store, callbacks, id) end)
    if group.meta and #group.teams == 0 then return entries end
    entries[#entries + 1] = DIVIDER
    if not group.meta then
        entries[#entries + 1] = Danger("Delete group", function()
            Dialog(callbacks, "Delete Group", nil, Action(callbacks, function(_, deleteTeams)
                return T.DeleteGroup(store, id, true, deleteTeams)
            end), "Delete this group? Teams move to Ungrouped unless you also choose to delete them.", "Delete", false)
        end)
    end
    if #group.teams > 0 then
        entries[#entries + 1] = Danger("Delete its teams", function()
            Dialog(callbacks, "Delete Teams", nil, Action(callbacks, function()
                for _, member in ipairs(T.ListTeams(store, id)) do T.DeleteTeam(store, member.teamID, true) end
                return true
            end), "Delete all teams in " .. group.name .. "? This cannot be undone.", "Delete")
        end)
    end
    return entries
end

function M.TeamsEntries(store, callbacks)
    callbacks = callbacks or {}
    local open = false
    for _, group in ipairs(T.ListGroups(store)) do open = open or group.isExpanded == true end
    return {
        Entry("Import teams", function() M.Import(store, callbacks) end),
        Entry("New group", function() NewGroup(store, callbacks) end),
        Entry("Move several teams", function() BattleBuddyTeamDialogs.Herder(store) end),
        Entry("Back up all teams", function() Export(callbacks, "Backup All Teams",
            function(options) return X.ExportBackup(store, options) end, ExportWarning(T.ListTeams(store))) end),
        Entry(open and "Collapse all groups" or "Expand all groups", callbacks.toggleAll,
            callbacks.searching and "Clear the search first." or nil),
    }
end

local function Populate(root, entries)
    for _, entry in ipairs(entries) do
        local button = not entry.divider and root:CreateButton(entry.danger and "|cffff5a4d" .. entry.label .. "|r" or entry.label, entry.action and function()
            entry.action()
            if entry.children then Menu.GetManager():CloseMenus() end
        end)
        if entry.divider then root:CreateDivider()
        elseif entry.disabled then
            button:SetEnabled(false)
            button:SetTooltip(function(tooltip) tooltip:AddLine(entry.disabled) end)
        elseif entry.children then
            button:SetScrollMode(400)
            Populate(button, entry.children)
        end
    end
end

function M.Team(owner, store, id, callbacks)
    if Combat() then return end
    if dialogFrame then dialogFrame:Hide() end
    local team = T.GetTeam(store, id)
    if not team then return end
    return MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(team.name)
        Populate(root, M.TeamEntries(store, id, callbacks))
    end)
end

function M.Group(owner, store, id, callbacks)
    if Combat() then return end
    if dialogFrame then dialogFrame:Hide() end
    local group = T.GetGroup(store, id)
    if not group then return end
    return MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(group.name)
        Populate(root, M.GroupEntries(store, id, callbacks))
    end)
end

--- Fills the menu of the Teams button.
function M.Teams(root, store, callbacks)
    if Combat() then return end
    if dialogFrame then dialogFrame:Hide() end
    Populate(root, M.TeamsEntries(store, callbacks))
end
