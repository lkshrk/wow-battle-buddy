BattleBuddyXPBuffs = {}

local XP = BattleBuddyXPBuffs
local Theme, Loadout, Compatibility, Config = BattleBuddyTheme, BattleBuddyLoadout, BattleBuddyCompatibility, BattleBuddyConfig
local Public, Field, Read = Compatibility.PublicValueOfType, Compatibility.ReadField, Loadout.Call
local ICON = "Interface\\Icons\\INV_Pet_BattlePetTraining"
-- The first source the player has is used.
local BUFFS = {
    { key = "xpSafariHat", name = "Safari Hat", sources = {
        { toy = 110424, spell = 158474, value = 20 }, { toy = 92738, spell = 158486, value = 10 } } },
    { key = "xpLesserTreat", name = "Lesser Pet Treat", hour = true, sources = { { item = 98112, spell = 142204, value = 25 } } },
    { key = "xpTreat", name = "Pet Treat", hour = true, sources = { { item = 98114, spell = 142205, value = 50 } } },
    { key = "xpTopHat", name = "Darkmoon Top Hat", hour = true, sources = {
        { item = 171364, spell = 136583, value = 10 }, { item = 93730, spell = 136583, value = 10 } } },
}
-- Bonus week and other buffs that no item gives.
local PASSIVE = { { spell = 186406, value = 100 }, { spell = 204467, value = 10 }, { spell = 134635, value = 10 }, { spell = 1325313, value = 5 } }
local WAIT, LATE = 1.5, 10
local button, more, waiting

local function InCombat() return Read(InCombatLockdown) ~= false end

local function Aura(spell)
    if C_Secrets and Read(C_Secrets.ShouldSpellAuraBeSecret, spell) ~= false then return nil, true end
    return Public(Read(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID, spell), "table")
end

local function Stock(source)
    if source.toy then return Read(PlayerHasToy, source.toy) == true and 1 or 0 end
    return Public(Read(C_Item and C_Item.GetItemCount, source.item), "number") or 0
end

local function Growing()
    for slot = 1, 3 do
        local pet = Loadout.Pet(slot)
        if not pet.locked and pet.level and pet.level < Config.Policy.LevelingCompletionLevel then return true end
    end
    return false
end

function XP.State(skip)
    local state = { buffs = {}, passive = {}, values = {}, total = 0, growing = Growing() }
    local function Count(value)
        state.values[#state.values + 1] = value
        state.total = state.total + value
    end
    for _, buff in ipairs(BUFFS) do
        local entry = { buff = buff, source = buff.sources[#buff.sources], stock = 0, ticked = Config.GetSetting(buff.key) }
        for index = #buff.sources, 1, -1 do
            local stock = Stock(buff.sources[index])
            if stock > 0 then entry.source, entry.stock = buff.sources[index], stock end
        end
        for _, source in ipairs(buff.sources) do
            local aura, hidden = Aura(source.spell)
            state.hidden = state.hidden or hidden
            if aura and not entry.aura then
                entry.aura = aura
                if source.spell ~= entry.source.spell then entry.source = source end
                Count(source.value)
            end
        end
        state.buffs[#state.buffs + 1] = entry
        if entry.ticked and not entry.aura and entry.stock > 0 and not state.next and not (skip and skip[entry.source.spell]) then state.next = entry end
    end
    for _, source in ipairs(PASSIVE) do
        local aura = Aura(source.spell)
        if aura then
            state.passive[#state.passive + 1] = { source = source, aura = aura }
            Count(source.value)
        end
    end
    if state.hidden or not state.growing then state.next = nil end
    return state
end

local function Name(entry)
    local id = entry.source.toy or entry.source.item
    return Public(Read(C_Item and C_Item.GetItemNameByID, id), "string") or entry.buff.name
end

local function Icon(entry)
    return Read(C_Item and C_Item.GetItemIconByID, entry.source.toy or entry.source.item) or ICON
end

local function Effect(entry)
    return ("+%d%% XP%s"):format(entry.source.value, entry.buff.hour and " for 1 hour" or ", no time limit")
end

local function TimeLeft(aura)
    local ends = Public(Field(aura, "expirationTime"), "number") or 0
    local left = ends - GetTime()
    return ends > 0 and left > 0 and ("%d min left"):format(math.ceil(left / 60)) or "Active"
end

--- The buff arrives a moment after the click; until then a second click would waste another treat.
local function Held(state)
    if not waiting then return end
    for _, entry in ipairs(state.buffs) do
        if entry.aura and entry.source.spell == waiting.spell then waiting = nil return end
    end
    local used = waiting.source.item and Stock(waiting.source) < waiting.stock
    if GetTime() - waiting.since >= (used and LATE or WAIT) then waiting = nil return end
    return waiting.spell
end

--- The ticked buff to use next, without the skipped spells, and whether the last one is still on its way.
function XP.Next(skip)
    local state = XP.State(skip)
    local held = Held(state)
    return state.next, state.next ~= nil and held == state.next.source.spell
end

--- Call after a click has used the buff.
function XP.Used(entry)
    waiting = { source = entry.source, spell = entry.source.spell, stock = entry.stock, since = GetTime() }
    BattleBuddyTopStrip.PaintXP()
    C_Timer.After(WAIT + 0.1, BattleBuddyTopStrip.PaintXP)
    C_Timer.After(LATE + 0.1, BattleBuddyTopStrip.PaintXP)
end

--- Returns whether a missing buff wants to stand out.
function XP.Refresh(quiet)
    if not button or InCombat() then return false end
    local state = XP.State()
    local entry = state.next
    local source = entry and entry.source
    local held = Held(state)
    button.use = source and held ~= source.spell and source or nil
    button:SetAttribute("*type1", button.use and (source.toy and "toy" or "item") or nil)
    button:SetAttribute("*toy1", button.use and source.toy or nil)
    button:SetAttribute("*item1", button.use and source.item and "item:" .. source.item or nil)
    button.stock = entry and entry.stock
    button:SetText(state.hidden and "XP" or entry and ("Use +%d%%"):format(source.value) or ("XP +%d%%"):format(state.total))
    button.icon:SetTexture(entry and Icon(entry) or ICON)
    button:SetQuiet(state.hidden or not state.growing)
    button:SetPrimary(entry ~= nil and not quiet)
    if XP.list and XP.list:IsShown() then XP.PaintList(state) end
    if GameTooltip and GameTooltip:IsOwned(button) then button.ShowTip() end
    return entry ~= nil
end

local function PaintRow(row, name, effect, icon, aura, stock)
    row.name:SetText(name)
    row.effect:SetText(effect)
    row.icon.texture:SetTexture(icon)
    row.icon.texture:SetDesaturated(not aura and stock == 0)
    row.state:SetText(aura and TimeLeft(aura) or "Not active")
    Theme.Paint(row.state, aura and "good" or "muted")
    row.check:SetShown(stock ~= nil)
end

function XP.PaintList(state)
    local list = XP.list
    state = state or XP.State()
    for index, entry in ipairs(state.buffs) do
        local row = list.rows[index]
        PaintRow(row, Name(entry), Effect(entry), Icon(entry), entry.aura, entry.stock)
        row.check:SetChecked(entry.ticked)
        row.stock:SetText(entry.source.toy and (entry.stock > 0 and "Toy" or "Not collected")
            or entry.stock > 0 and entry.stock .. " in bags" or "None in bags")
    end
    for index, row in ipairs(list.passive) do
        local entry = state.passive[index]
        row:SetShown(entry ~= nil)
        if entry then
            PaintRow(row, Public(Field(entry.aura, "name"), "string") or "Pet experience", ("+%d%% XP"):format(entry.source.value),
                Public(Field(entry.aura, "icon"), "number") or ICON, entry.aura)
        end
    end
    list.own:SetShown(#state.passive > 0)
    local bottom = 218 + (#state.passive > 0 and 22 + #state.passive * 40 or 0)
    list.total:SetPoint("TOPLEFT", 14, -bottom - 10)
    list.total:SetText(state.hidden and "The game hides your buffs right now" or "Total now")
    list.sum:SetText(#state.values > 1 and not state.hidden and table.concat(state.values, " + ") or "")
    list.percent:SetText(state.hidden and "" or ("+%d%% XP"):format(state.total))
    list:SetHeight(bottom + 46)
end

local function Row(list, y)
    local row = CreateFrame("Frame", nil, list)
    row:SetSize(376, 38)
    row:SetPoint("TOPLEFT", 10, -y)
    Theme.Fill(row, "row")
    row.check = Theme.Check(row)
    row.check:SetPoint("LEFT", 5, 0)
    row.icon = Theme.Icon(row, 28)
    row.icon:SetPoint("LEFT", 36, 0)
    row.name = Theme.Text(row, "GameFontHighlight", nil, 175)
    row.name:SetPoint("TOPLEFT", 73, -5)
    row.effect = Theme.Text(row, "GameFontHighlightSmall", "muted", 175)
    row.effect:SetPoint("TOPLEFT", 73, -21)
    row.state = Theme.Text(row, "GameFontHighlightSmall", nil, 115, "RIGHT")
    row.state:SetPoint("TOPRIGHT", -8, -6)
    row.stock = Theme.Text(row, "GameFontHighlightSmall", "muted", 115, "RIGHT")
    row.stock:SetPoint("TOPRIGHT", -8, -21)
    return row
end

local function CreateList()
    local list = Theme.Window("BattleBuddyXPBuffsWindow", 396, 300, "Pet XP buffs")
    XP.list = list
    list:SetFrameStrata("DIALOG")
    list:SetPoint("TOPRIGHT", more, "BOTTOMRIGHT", 0, -4)
    local hint = Theme.Text(list, "GameFontHighlightSmall", "muted", 368)
    hint:SetPoint("TOPLEFT", 14, -34)
    hint:SetText("Each click on the button uses the next ticked buff.")
    list.rows, list.passive = {}, {}
    for index, buff in ipairs(BUFFS) do
        local row = Row(list, 54 + (index - 1) * 40)
        row.check:SetScript("OnClick", function(self)
            Config.SetSetting(buff.key, self:GetChecked() == true)
            BattleBuddyTopStrip.PaintXP()
        end)
        list.rows[index] = row
    end
    list.own = Theme.Text(list, "GameFontNormalSmall", "accent", 368)
    list.own:SetPoint("TOPLEFT", 14, -220)
    list.own:SetText("Active on its own")
    for index = 1, #PASSIVE do list.passive[index] = Row(list, 238 + (index - 1) * 40) end
    list.total = Theme.Text(list, "GameFontNormal", nil, 230)
    list.sum = Theme.Text(list, "GameFontHighlightSmall", "muted", 230)
    list.sum:SetPoint("TOPLEFT", list.total, "BOTTOMLEFT", 0, -3)
    list.percent = Theme.Text(list, "GameFontNormalLarge", "accent", 120, "RIGHT")
    list.percent:SetPoint("BOTTOMRIGHT", -14, 16)
    local function Tick()
        if not list:IsVisible() then list.ticking = false return end
        XP.PaintList()
        C_Timer.After(20, Tick)
    end
    list:SetScript("OnShow", function()
        XP.PaintList()
        if not list.ticking then
            list.ticking = true
            C_Timer.After(20, Tick)
        end
    end)
end

function XP.Toggle()
    if not XP.list then CreateList() end
    XP.list:SetShown(not XP.list:IsShown())
end

local function Help()
    local state = XP.State()
    local entry = state.next
    local title, detail = "Nothing to use", "Every ticked buff you have is active."
    if state.hidden then
        title, detail = "The game hides your buffs right now", "A click uses nothing."
    elseif not state.growing then
        title, detail = "No pet in the slots is below level 25", "A click uses nothing."
    elseif entry then
        title = "Click to use " .. Name(entry)
        detail = Effect(entry) .. (entry.source.item and ("\n%d in bags"):format(entry.stock) or "")
    end
    return title, detail .. "\n\nRight-click shows all buffs."
end

function XP.Mount(parent)
    button = Theme.Button(parent, "XP", 98, 26, ICON, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PostClick", function(self, mouse)
        if mouse == "RightButton" then return XP.Toggle() end
        local source = mouse == "LeftButton" and self.use
        if not source then return end
        XP.Used({ source = source, stock = self.stock })
    end)
    button:HookScript("OnHide", function() if XP.list then XP.list:Hide() end end)
    Theme.Tooltip(button, Help, "ANCHOR_BOTTOMRIGHT")
    more = Theme.SignButton(parent, "common-dropdown-icon-next", 12, 24, 26, true)
    more:SetPoint("LEFT", button, "RIGHT", 2, 0)
    more:SetScript("OnClick", XP.Toggle)
    Theme.Tooltip(more, function() return "All pet XP buffs" end, "ANCHOR_BOTTOMRIGHT")
    return button, more
end
