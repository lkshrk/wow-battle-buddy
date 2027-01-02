BattleBuddyRepeat = {}

local Repeat = BattleBuddyRepeat
local Theme, Loadout, Compatibility, Config = BattleBuddyTheme, BattleBuddyLoadout, BattleBuddyCompatibility, BattleBuddyConfig
local Public, Field, Read = Compatibility.PublicValueOfType, Compatibility.ReadField, Loadout.Call
local BUTTON, REVIVE = "BattleBuddyRepeatButton", 125439
-- The garrison's stable masters, with the dialog option that heals battle pets.
local STABLE = { [79858] = 43647, [85418] = 43251 }
local GARRISON = 2
local REACH = 3
local SETTLE, HEALING, STARTING, CHOSEN = 1, 3, 2, 10
local MAX_LOSSES, MAX_TRIES, MAX_BUFFS = 2, 3, 2
local ICONS = {
    revive = "Interface\\Icons\\spell_misc_petheal", item = "Interface\\Icons\\INV_Misc_Bandage_05",
    stableTarget = "Interface\\Icons\\spell_misc_petheal", stableTalk = "Interface\\Icons\\spell_misc_petheal",
    stableHeal = "Interface\\Icons\\spell_misc_petheal", stableWalk = "Interface\\Icons\\spell_misc_petheal",
    rest = "Interface\\Icons\\spell_misc_petheal", buff = "Interface\\Icons\\INV_Pet_BattlePetTraining",
}
local DEFAULT_ICON = "Interface\\Icons\\tracking_wildpet"
local active, button, bound, dialogOpen, dialogSince, combat
local chosen, listed = {}, {}

--- The next step of the loop; every press does exactly one.
function Repeat.Next(state)
    if state.wait then return "wait" end
    if state.wrongTeam then return "load" end
    if state.hurt and state.reviveReady then return "revive" end
    if state.bad then
        if state.stable == "dialog" then return "stableHeal" end
        if state.stable == "near" then return "stableTalk" end
        if state.stable == "untargeted" then return "stableTarget" end
        if state.item then return "item" end
        if state.dead then return state.stable == "far" and "stableWalk" or "rest" end
    end
    if state.buff then return "buff" end
    if state.dialog then return state.option and "fight" or "choose" end
    if not state.targeted then return "target" end
    return state.near == false and "walk" or "talk"
end

function Repeat.IsActive() return active ~= nil and not active.stopped end

local function InBattle() return Read(C_PetBattles and C_PetBattles.IsInBattle) ~= false end

local function Seen(unit)
    local seen = BattleBuddyTargetDetection.ForUnit(unit)
    local key = Public(Field(seen, "key"), "number") or Public(Field(seen, "key"), "string")
    local enemy = key ~= nil and key == active.key
    -- A team can know its enemy by name only.
    if not enemy and type(active.key) == "string" then
        local name = Public(Field(seen, "name"), "string")
        enemy = name ~= nil and name:lower() == active.name:lower()
    end
    return enemy, Public(Field(seen, "npcID"), "number")
end

local function Health(state)
    for slot = 1, 3 do
        local id = Public((Read(C_PetJournal and C_PetJournal.GetPetLoadOutInfo, slot)), "string")
        local health, maximum = Read(id and C_PetJournal.GetPetStats, id)
        health, maximum = Public(health, "number"), Public(maximum, "number")
        if health and maximum and maximum > 0 then
            state.hurt = state.hurt or health < maximum
            state.bad = state.bad or health < maximum / 2
            state.dead = state.dead or health <= 0
        end
    end
end

--- The dialog options that can be chosen now: their IDs, and the IDs by the index the game's buttons use.
local function Options()
    local ids, byIndex = {}, {}
    for _, option in ipairs(Public(Read(C_GossipInfo and C_GossipInfo.GetOptions), "table") or {}) do
        local id = Public(Field(option, "gossipOptionID"), "number")
        if id and (Public(Field(option, "status"), "number") or 0) == 0 then
            ids[#ids + 1] = id
            local index = Public(Field(option, "orderIndex"), "number")
            if index then byIndex[index] = id end
        end
    end
    return ids, byIndex
end

local function BattleOption()
    local known, options, best = BattleBuddyDB.battleOptions or {}, Options(), nil
    for _, id in ipairs(options) do
        if known[id] and (not best or known[id] > known[best]) then best = id end
    end
    return best or #options == 1 and options[1] or nil, #options
end

local function HasQuests()
    for _, list in ipairs({ "GetAvailableQuests", "GetActiveQuests" }) do
        if #(Public(Read(C_GossipInfo and C_GossipInfo[list]), "table") or {}) > 0 then return true end
    end
    return false
end

local function Stable(state, npc)
    if active.stableFailed or Read(C_Garrison and C_Garrison.IsPlayerInGarrison, GARRISON) ~= true then return end
    local _, talking = Seen("npc")
    if dialogOpen and STABLE[talking] then
        for _, id in ipairs(Options()) do
            if id == STABLE[talking] and not active.stableHealed then state.stableOption = id; return "dialog" end
        end
        if GetTime() - dialogSince < SETTLE or state.wait then return "dialog" end
        active.stableFailed = true
        return
    end
    if STABLE[npc] then
        active.stableTried, active.stableFar = nil, state.near == false
        return active.stableFar and "far" or "near"
    end
    if active.stableTried and GetTime() - active.stableTried > SETTLE then active.stableFar = true end
    return active.stableFar and "far" or "untargeted"
end

local function State()
    local now = GetTime()
    local enemy, npc = Seen("target")
    local _, _, loaded = Loadout.Loaded()
    local state = { wrongTeam = loaded ~= active.teamID, targeted = enemy, wait = now < (active.hold or 0) }
    Health(state)
    if active.healing and not state.hurt then active.healing, active.hold, state.wait = nil, 0, false end
    if Read(UnitExists, "target") == true then state.near = Public(Read(CheckInteractDistance, "target", REACH), "boolean") end
    local known = Read(C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown, REVIVE) == true
    state.reviveIn = known and BattleBuddyTopStrip.ReviveSeconds() or nil
    state.reviveReady = state.reviveIn == 0
    state.item = BattleBuddyTopStrip.HealingItem()
    if state.bad and not state.reviveReady then state.stable = Stable(state, npc) end
    local held
    state.buff, held = BattleBuddyXPBuffs.Next(active.skip)
    state.wait = state.wait or held
    if dialogOpen and Seen("npc") then
        state.dialog = true
        state.option, state.count = BattleOption()
        if Read(StaticPopup_Visible, "GOSSIP_CONFIRM") then state.option = nil end
    end
    return state
end

local function Clock(seconds) return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60) end

local function Label(step, state)
    local name = active.name
    if step == "load" then return "Load " .. active.team
    elseif step == "revive" then return "Revive your pets"
    elseif step == "item" then return "Use a healing item"
    elseif step == "stableTarget" then return "Target the stable master"
    elseif step == "stableTalk" then return "Talk to the stable master"
    elseif step == "stableHeal" then return "Let your pets be healed"
    elseif step == "stableWalk" then return "Walk to the stable master"
    elseif step == "rest" then
        return state.reviveIn and "Revive is ready in " .. Clock(state.reviveIn) or "Heal your pets to go on"
    elseif step == "buff" then return ("Use +%d%% XP"):format(state.buff.source.value)
    elseif step == "fight" then return "Start the battle"
    elseif step == "choose" then return "Choose the battle yourself"
    elseif step == "target" then return "Target " .. name
    elseif step == "walk" then return "Walk to " .. name
    elseif step == "talk" then return "Talk to " .. name
    end
    return "One moment"
end

local function Bind(action)
    local key = action and BattleBuddyBattlePanel.AutoKey() or ""
    local want = key ~= "" and key .. " " .. action or nil
    if want == bound then return end
    if button then button.pressed = nil end
    ClearOverrideBindings(Repeat.events)
    bound = want
    if not want then return end
    if action == "click" then SetOverrideBindingClick(Repeat.events, true, key, BUTTON, "LeftButton")
    else SetOverrideBinding(Repeat.events, true, key, action) end
end

local function TargetMacro(...)
    local lines = {}
    for index = 1, select("#", ...) do
        local name = select(index, ...)
        if name then lines[#lines + 1] = "/targetexact " .. name end
    end
    return table.concat(lines, "\n")
end

local function StableNames()
    local names = {}
    for id in pairs(STABLE) do names[#names + 1] = Compatibility.CreatureName(id) end
    return unpack(names)
end

local function Arm(step, state)
    button.step, button.state = step, state
    local kind, value, macro
    if step == "revive" then kind, value = "spell", REVIVE
    elseif step == "item" then kind, value = "item", "item:" .. state.item
    elseif step == "buff" then
        local source = state.buff.source
        kind, value = source.toy and "toy" or "item", source.toy or "item:" .. source.item
    elseif step == "target" then kind, macro = "macro", TargetMacro(active.name)
    elseif step == "stableTarget" or step == "stableWalk" then kind, macro = "macro", TargetMacro(StableNames())
    end
    button:SetAttribute("type", kind)
    for _, name in ipairs({ "spell", "item", "toy" }) do button:SetAttribute(name, kind == name and value or nil) end
    button:SetAttribute("macrotext", macro)
end

local function Count(number, one, many) return number .. " " .. (number == 1 and one or many) end

local function Paint(text, icon, key)
    local frame = Repeat.frame
    frame.key:SetText(key or "")
    frame.key:SetWidth(key and 0 or 1)
    frame.step:SetText(text)
    frame.icon.texture:SetTexture(icon or DEFAULT_ICON)
    frame.detail:SetText(active.name .. ": " .. Count(active.wins, "win", "wins") .. ", " .. Count(active.losses, "loss", "losses"))
    frame:Show()
end

local function PaintStrip()
    if BattleBuddyTopStrip then BattleBuddyTopStrip.Refresh() end
end

--- With a reason the box stays and shows it; without one it goes away.
function Repeat.Stop(reason)
    if not active then return end
    active.stopped = true
    if Read(InCombatLockdown) ~= false then
        -- Entering combat has given the key back already.
        bound = nil
    else
        Bind()
        button:SetAttribute("type", nil)
    end
    if reason then Paint(reason) else active = nil; Repeat.frame:Hide() end
    PaintStrip()
end

local function Ended(state)
    if not BattleBuddyTeams.GetTeam(BattleBuddyDB, active.teamID) then return "The team was deleted" end
    if active.row >= MAX_LOSSES then return "Stopped: two losses in a row" end
    if active.tries >= MAX_TRIES and not state.wait then return "No battle started" end
    if BattleBuddyBattlePanel.AutoKey() == "" then return "No Autobattle key is set" end
    if state.dialog and state.count == 0 and not state.wait and GetTime() - dialogSince >= SETTLE and not HasQuests() then return "It offers no battle now" end
end

function Repeat.Refresh()
    if not Repeat.IsActive() or combat or Read(InCombatLockdown) ~= false then return end
    if InBattle() then Bind(); Repeat.frame:Hide(); return end
    local state = State()
    local reason = Ended(state)
    if reason then return Repeat.Stop(reason) end
    local step = Repeat.Next(state)
    Arm(step, state)
    Bind((step == "talk" or step == "stableTalk") and "INTERACTTARGET" or step ~= "walk" and "click" or nil)
    local idle = step == "wait" or step == "walk" or step == "rest" or step == "choose"
    Paint(Label(step, state), ICONS[step], not idle and BattleBuddyBattlePanel.AutoKey() or nil)
end

local function Pressed(self, mouse, down)
    if mouse ~= "LeftButton" then return end
    if down then self.pressed = true return end
    -- The key may have gone down for the binding before this one.
    if not self.pressed then return end
    self.pressed = nil
    local step, state = self.step, self.state
    if not Repeat.IsActive() or combat or InBattle() then return end
    local now = GetTime()
    if step == "revive" or step == "item" or step == "stableHeal" then active.healing, active.hold = true, now + HEALING
    elseif step == "fight" then active.hold, active.tries = now + STARTING, active.tries + 1
    elseif step == "buff" then
        local spell = state.buff.source.spell
        active.buffs[spell] = (active.buffs[spell] or 0) + 1
        if active.buffs[spell] >= MAX_BUFFS then active.skip[spell] = true end
        BattleBuddyXPBuffs.Used(state.buff)
    elseif step == "stableTarget" then active.stableTried = active.stableTried or now
    end
    if step == "load" then Loadout.RequestLoad(active.teamID)
    elseif step == "fight" then C_GossipInfo.SelectOption(state.option)
    elseif step == "stableHeal" and state.stableOption then
        active.stableHealed = true
        C_GossipInfo.SelectOption(state.stableOption)
    end
    Repeat.Refresh()
end

local function Position(frame)
    frame:ClearAllPoints()
    if Config.GetSetting("repeatMoved") then
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", Config.GetSetting("repeatX"), Config.GetSetting("repeatY"))
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
    end
end

local function Build()
    button = CreateFrame("Button", BUTTON, UIParent, "SecureActionButtonTemplate")
    button:SetSize(1, 1)
    button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PostClick", Pressed)
    local frame = Theme.Panel(UIParent, 270, 46)
    Repeat.frame = frame
    frame:Hide()
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local x, y = frame:GetCenter()
        if not x then return end
        Config.SetSetting("repeatX", math.floor(x + 0.5))
        Config.SetSetting("repeatY", math.floor(y + 0.5))
        Config.SetSetting("repeatMoved", true)
    end)
    frame.icon = Theme.Icon(frame, 30, 1)
    frame.icon:SetPoint("LEFT", 8, 0)
    frame.key = Theme.Text(frame, "GameFontNormal", "accent")
    frame.key:SetPoint("TOPLEFT", 46, -8)
    frame.step = Theme.Text(frame, "GameFontHighlight", "text")
    frame.step:SetPoint("LEFT", frame.key, "RIGHT", 6, 0)
    frame.step:SetPoint("RIGHT", -32, 0)
    frame.detail = Theme.Text(frame, "GameFontHighlightSmall", "muted", 190)
    frame.detail:SetPoint("BOTTOMLEFT", 46, 8)
    frame.close = Theme.SignButton(frame, "uitools-icon-close", 12, 22, 20)
    frame.close:SetPoint("TOPRIGHT", -4, -4)
    frame.close:SetScript("OnClick", function() Repeat.Stop() end)
    Theme.Tooltip(frame.close, function() return "Stop repeating" end, "ANCHOR_BOTTOMRIGHT")
    Position(frame)
end

local function Tick(run)
    if active ~= run or run.stopped then return end
    Repeat.Refresh()
    C_Timer.After(0.5, function() Tick(run) end)
end

function Repeat.Start(target, teamID)
    local team = BattleBuddyTeams.GetTeam(BattleBuddyDB, teamID)
    local key = Public(Field(target, "key"), "number") or Public(Field(target, "key"), "string") or Public(Field(target, "npcID"), "number")
    local name = Public(Field(target, "name"), "string")
    if not team or not key or not name then return Loadout.Report("Target the enemy first.") end
    if Read(InCombatLockdown) ~= false or InBattle() then return Loadout.Report("Repeat starts outside of combat.") end
    if BattleBuddyBattlePanel.AutoKey() == "" then return Loadout.Report("Set an Autobattle key in the settings first.") end
    if not button then Build() end
    active = { key = key, name = name, team = team.name, teamID = teamID, wins = 0, losses = 0, row = 0, tries = 0, hold = 0, buffs = {}, skip = {} }
    combat = false
    if HideUIPanel and CollectionsJournal and CollectionsJournal:IsShown() then HideUIPanel(CollectionsJournal) end
    Tick(active)
    return true
end

function Repeat.OnOption(id)
    id = Public(id, "number")
    if id then chosen[id] = GetTime() end
end

--- The game's own dialog buttons choose by index.
function Repeat.OnIndex(index)
    Repeat.OnOption(listed[Public(index, "number") or 0])
end

local function RememberOptions(npc)
    if not npc or type(BattleBuddyDB) ~= "table" then return end
    for id, at in pairs(chosen) do
        if GetTime() - at <= CHOSEN then
            BattleBuddyDB.battleOptions = BattleBuddyDB.battleOptions or {}
            -- The option chosen last wins where a dialog offers several.
            BattleBuddyDB.battleOptions[id] = time() - (GetTime() - at)
        end
    end
    chosen = {}
end

local function OnEvent(_, event, winner)
    if event == "GOSSIP_SHOW" then
        dialogOpen, dialogSince = true, GetTime()
        listed = select(2, Options())
    elseif event == "GOSSIP_OPTIONS_REFRESHED" then listed = select(2, Options())
    elseif event == "GOSSIP_CLOSED" then dialogOpen = false
    elseif event == "PET_BATTLE_OPENING_START" then
        dialogOpen = false
        local npc = Public(Read(C_PetBattles and C_PetBattles.IsPlayerNPC, Enum.BattlePetOwner.Enemy), "boolean") ~= false
        RememberOptions(npc)
        if active and active.stopped then Repeat.Stop() end
        if active then
            active.tries, active.buffs, active.skip, active.npc, active.finished = 0, {}, {}, npc, false
            active.stableTried, active.stableFar, active.stableFailed, active.stableHealed = nil, nil, nil, nil
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        combat = true
        if Repeat.IsActive() then Bind(); Paint("Paused in combat") end
    elseif event == "PLAYER_REGEN_ENABLED" then combat = false
    elseif event == "PET_BATTLE_FINAL_ROUND" and Repeat.IsActive() and active.npc and not active.finished then
        active.finished = true
        winner = Public(winner, "number")
        if winner == 1 then active.wins, active.row = active.wins + 1, 0
        elseif winner then active.losses, active.row = active.losses + 1, active.row + 1 end
    elseif event == "PET_BATTLE_CLOSE" and active then active.hold = GetTime() + SETTLE
    end
    Repeat.Refresh()
end

if CreateFrame then
    Repeat.events = CreateFrame("Frame")
    for _, event in ipairs({ "GOSSIP_SHOW", "GOSSIP_OPTIONS_REFRESHED", "GOSSIP_CLOSED", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "PET_BATTLE_OPENING_START", "PET_BATTLE_FINAL_ROUND", "PET_BATTLE_CLOSE", "PET_JOURNAL_PETS_HEALED" }) do
        Repeat.events:RegisterEvent(event)
    end
    Repeat.events:SetScript("OnEvent", OnEvent)
    if C_GossipInfo and C_GossipInfo.SelectOption then
        hooksecurefunc(C_GossipInfo, "SelectOption", Repeat.OnOption)
        hooksecurefunc(C_GossipInfo, "SelectOptionByIndex", Repeat.OnIndex)
    end
end
