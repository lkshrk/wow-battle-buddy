BattleBuddyLoadPrompt = {}

local Prompt = BattleBuddyLoadPrompt
local Theme, Teams = BattleBuddyTheme, BattleBuddyTeams
local UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local VISIBLE, ROW_HEIGHT = 3, 74
local frame, current

local function Row(index)
    local row = CreateFrame("Button", nil, frame)
    row:SetSize(396, ROW_HEIGHT - 4)
    row:SetPoint("TOPLEFT", 12, -80 - (index - 1) * ROW_HEIGHT)
    row.fill = Theme.Fill(row, "row")
    row.circle = row:CreateTexture(nil, "ARTWORK")
    row.circle:SetSize(16, 16)
    row.circle:SetPoint("LEFT", 9, 0)
    row.circle:SetAtlas("common-radiobutton-circle")
    row.dot = row:CreateTexture(nil, "OVERLAY")
    row.dot:SetAllPoints(row.circle)
    row.dot:SetAtlas("common-radiobutton-dot")
    row.name = Theme.Text(row, "GameFontNormal", nil, 205)
    row.name:SetPoint("TOPLEFT", 34, -8)
    row.record = Theme.Text(row, "GameFontHighlightSmall", nil, 145, "RIGHT")
    row.record:SetPoint("TOPRIGHT", -8, -9)
    row.pets = {}
    for slot = 1, 3 do
        row.pets[slot] = Theme.Icon(row, 34, 1)
        row.pets[slot]:SetPoint("TOPLEFT", 34 + (slot - 1) * 36, -28)
    end
    row.note = Theme.Text(row, "GameFontHighlightSmall", "muted", 236)
    row.note:SetPoint("TOPLEFT", 150, -30)
    row.injured = Theme.Text(row, "GameFontHighlightSmall", "hurt", 236)
    row.injured:SetPoint("TOPLEFT", 150, -47)
    row:SetScript("OnClick", function() BattleBuddyAutoLoad.Pick(row.index) end)
    return row
end

local function BindRow(row, team, index)
    row.index, row.picked = index, index == current.index
    row:SetShown(team ~= nil)
    if not team then return end
    Theme.Paint(row.fill, row.picked and "picked" or "row")
    Theme.Paint(row.name, row.picked and "accent" or "text")
    row.dot:SetShown(row.picked)
    row.name:SetText(team.name)
    row.note:SetText(((team.notes or ""):gsub("%s+", " ")))
    row.injured:SetText(((BattleBuddyTeamsPanel.Injuries(team) or ""):gsub("\n", ". ")))
    local pve, pvp = Teams.SplitRecord(team)
    pve, pvp = BattleBuddyTeamsPanel.Score("PvE", pve), BattleBuddyTeamsPanel.Score("PvP", pvp)
    row.record:SetText(pve .. (pve ~= "" and pvp ~= "" and "   " or "") .. pvp)
    for slot, face in ipairs(row.pets) do
        local id = team.pets[slot]
        face:SetShown(id ~= nil and id ~= "empty" and id ~= "ignored")
        face.texture:SetTexture(BattleBuddyTopStrip.TeamPet(team, slot).icon or UNKNOWN)
    end
end

local function Build()
    frame = Theme.Window("BattleBuddyLoadPromptWindow", 420, 300, "Load a team?")
    Prompt.frame = frame
    frame:SetPoint("CENTER", 0, 60)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetScript("OnHide", function() BattleBuddyAutoLoad.prompt = nil end)
    local sign = frame:CreateTexture(nil, "ARTWORK")
    sign:SetSize(22, 22)
    sign:SetPoint("TOPLEFT", 18, -38)
    sign:SetTexture("Interface\\MINIMAP\\TRACKING\\Target")
    frame.target = Theme.Text(frame, "GameFontNormalLarge", "accent", 220)
    frame.target:SetPoint("TOPLEFT", 48, -34)
    frame.detail = Theme.Text(frame, "GameFontHighlightSmall", "muted", 226)
    frame.detail:SetPoint("TOPLEFT", 48, -54)
    frame.enemies = {}
    for index = 1, 3 do
        frame.enemies[index] = BattleBuddyTopStrip.EnemyIcon(frame, 32)
        frame.enemies[index]:SetPoint("TOPLEFT", 280 + (index - 1) * 42, -35)
    end
    frame.rows = {}
    for index = 1, VISIBLE do frame.rows[index] = Row(index) end
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        frame.offset = math.max(0, math.min(frame.offset - delta, #current.teams - VISIBLE))
        Prompt.Show(current)
    end)
    frame.revive = BattleBuddyTopStrip.ReviveButton(frame)
    frame.revive:SetPoint("BOTTOMLEFT", 14, 14)
    for _, event in ipairs({ "PET_JOURNAL_LIST_UPDATE", "PET_JOURNAL_PETS_HEALED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED" }) do frame:RegisterEvent(event) end
    frame:SetScript("OnEvent", function(_, event)
        if not frame:IsShown() or BattleBuddyCompatibility.PublicValue(InCombatLockdown()) ~= false then return end
        if event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_DELAYED" then BattleBuddyTopStrip.PaintRevive(frame.revive) else Prompt.Show(current) end
    end)
    frame.cancel = Theme.Button(frame, "Not now", 112)
    frame.cancel:SetPoint("BOTTOMRIGHT", -132, 14)
    frame.cancel:SetScript("OnClick", function() BattleBuddyAutoLoad.Cancel() end)
    frame.load = Theme.Button(frame, "Load team", 112)
    frame.load:SetPoint("BOTTOMRIGHT", -14, 14)
    frame.load:SetPrimary(true)
    frame.load:SetScript("OnClick", function() BattleBuddyAutoLoad.LoadPrompt() end)
end

function Prompt.Show(prompt)
    if not frame then Build() end
    if prompt ~= current then frame.offset = 0 end
    current = prompt
    local count = #prompt.teams
    frame:SetHeight(132 + math.min(count, VISIBLE) * ROW_HEIGHT)
    frame.target:SetText(prompt.name)
    frame.detail:SetText(prompt.unsaved and "Loading replaces your unsaved changes."
        or count == 1 and "You have a team for this target"
        or "You have " .. count .. " teams for this target" .. (count > VISIBLE and ", scroll for more" or ""))
    Theme.Paint(frame.detail, prompt.unsaved and "hurt" or "muted")
    BattleBuddyTopStrip.PaintEnemies(frame.enemies, prompt.target)
    for index, row in ipairs(frame.rows) do BindRow(row, prompt.teams[frame.offset + index], frame.offset + index) end
    frame:Show()
end

-- The Revive button makes the window protected, so an already hidden one is left alone in combat.
function Prompt.Hide()
    if frame and frame:IsShown() then frame:Hide() end
end
