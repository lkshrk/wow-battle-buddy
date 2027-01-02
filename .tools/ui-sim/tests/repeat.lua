local K = BBSim
local KEY, BUTTON = "A", "BattleBuddyRepeatButton"
local REVIVE, BANDAGE, SQUIRT, LIO = 125439, 86143, 79179, 85418

-- The simulator has no trainers: this table answers for the target, its dialog, the pets' health and the bags.
local function World(extra)
    local world = { target = SQUIRT, near = true, health = {}, cooldown = 0, bags = {}, options = { 100 }, chosen = {}, spell = true }
    for key, value in pairs(extra or {}) do world[key] = value end
    local names = { [SQUIRT] = "Squirt", [LIO] = "Lio the Lioness" }
    K.Stub(BattleBuddyTargetDetection, "ForUnit", function(unit)
        local id = world.target
        if unit == "npc" then id = world.dialog end
        if not id then return { state = "unresolved" }, {} end
        return { state = "unique", key = id, npcID = id, name = names[id] }, BattleBuddyTeams.ListByTarget(BattleBuddyDB, id)
    end)
    K.Stub(BattleBuddyCompatibility, "CreatureName", function(id) return names[id] or "Serr'ah" end)
    K.Stub(_G, "UnitExists", function(unit) return unit == "target" and world.target ~= nil end)
    K.Stub(_G, "CheckInteractDistance", function() return world.near end)
    K.Stub(C_Garrison, "IsPlayerInGarrison", function() return world.garrison == true end)
    K.Stub(C_SpellBook, "IsSpellKnown", function(id) return id == REVIVE and world.spell end)
    K.Stub(C_Spell, "GetSpellCooldown", function() return { startTime = GetTime(), duration = world.cooldown } end)
    K.Stub(C_Item, "GetItemCount", function(id) return world.bags[id] or 0 end)
    K.Stub(_G, "PlayerHasToy", function() return false end)
    K.Stub(C_UnitAuras, "GetPlayerAuraBySpellID", function() end)
    K.Stub(C_GossipInfo, "GetOptions", function()
        local list = {}
        for index, id in ipairs(world.options) do list[index] = { gossipOptionID = id, name = "Option " .. id, status = 0, orderIndex = index, flags = 0, icon = 132053, rewards = {} } end
        return list
    end)
    K.Stub(C_GossipInfo, "GetAvailableQuests", function() return {} end)
    K.Stub(C_GossipInfo, "GetActiveQuests", function() return {} end)
    K.Stub(C_GossipInfo, "SelectOption", function(id) world.chosen[#world.chosen + 1] = id; BattleBuddyRepeat.OnOption(id) end)
    local stats = C_PetJournal.GetPetStats
    K.Stub(C_PetJournal, "GetPetStats", function(petID)
        local _, maximum, power, speed, rarity = stats(petID)
        return math.floor(maximum * (world.health[petID] or 1)), maximum, power, speed, rarity
    end)
    K.Stub(C_GossipInfo, "SelectOptionByIndex", function(index) BattleBuddyRepeat.OnIndex(index) end)
    --- The game's own button for an option, as the player clicks it.
    function world.Click(index)
        GossipOptionButtonMixin.OnClick({ GetID = function() return index end }, "LeftButton")
    end
    function world.Talk(id)
        world.dialog = id or SQUIRT
        A_Admin.FireEvent("GOSSIP_SHOW")
        K.Pump()
    end
    function world.Leave()
        world.dialog = nil
        A_Admin.FireEvent("GOSSIP_CLOSED", false)
        K.Pump()
    end
    return world
end

local function Press()
    local button = _G[BUTTON]
    button:GetScript("PostClick")(button, "LeftButton", true)
    button:GetScript("PostClick")(button, "LeftButton", false)
    K.Pump()
end

local function Settle() K.Pump(4) end
local function Action() return GetBindingAction(KEY, true) end
local function Attribute(name) return _G[BUTTON]:GetAttribute(name) end

local function Start(extra)
    local strip = K.Open().strip
    K.FillSlots("Anubisath Idol", "Iron Starlette", "Mechanical Squirrel")
    local team = K.Team("Squirt's team", { "Anubisath Idol", "Iron Starlette", "Mechanical Squirrel" },
        { targets = { { npcID = SQUIRT, name = "Squirt" } } })
    local world = World(extra)
    BattleBuddyLoadout.RequestLoad(team.teamID)
    BattleBuddyTopStrip.SetTarget({ name = "Squirt", key = SQUIRT, npcID = SQUIRT })
    K.Pump()
    K.Later(function() BattleBuddyRepeat.Stop() end)
    K.Later(function() BattleBuddyDB.battleOptions = nil end)
    strip.again:Click()
    K.Pump()
    return world, BattleBuddyRepeat.frame, team, strip
end

K.Test("Repeat closes the window and names the next step", function()
    local before = Action()
    local world, box = Start()
    K.True(not CollectionsJournal:IsShown(), "the window stayed open")
    K.Sees(box, "Talk to Squirt", "the box")
    K.Sees(box, "A", "the box")
    K.Equal("INTERACTTARGET", Action(), "the key beside the enemy")
    world.target = nil
    Settle()
    K.Sees(box, "Target Squirt", "the box")
    K.Equal("CLICK " .. BUTTON .. ":LeftButton", Action(), "the key without a target")
    K.Equal("/targetexact Squirt", Attribute("macrotext"), "the macro")
    K.Equal(false, Attribute("useOnKeyDown"), "acting when the key goes down")
    box.close:Click()
    K.True(not box:IsShown(), "the cross left the box")
    K.Equal(before, Action(), "the key after stopping")
end)

K.Test("the strip's button stops a running loop", function()
    local _, box, _, strip = Start()
    K.Open()
    K.Equal("Stop", strip.again:GetText(), "the button while it runs")
    strip.again:Click()
    K.True(not box:IsShown(), "the box stayed")
    K.Equal("Repeat", strip.again:GetText(), "the button afterwards")
end)

K.Test("one press chooses one option and waits for the battle", function()
    local world, box = Start()
    world.Talk()
    K.Sees(box, "Start the battle", "the box")
    Press()
    Press()
    K.Equal("100", table.concat(world.chosen, " "), "options chosen by two fast presses")
end)

K.Test("a release without its own press chooses nothing", function()
    local world = Start()
    world.Talk()
    _G[BUTTON]:GetScript("PostClick")(_G[BUTTON], "LeftButton", false)
    K.Equal(0, #world.chosen, "options chosen")
end)

K.Test("with several options the one that led to a battle is remembered", function()
    local world, box = Start({ options = { 100, 200 } })
    world.Talk()
    K.Sees(box, "Choose the battle yourself", "the box")
    Press()
    K.Equal(0, #world.chosen, "options chosen by guessing")
    world.Click(1)
    K.Pump(1)
    world.Click(2)
    local battle = K.Battle()
    world.Leave()
    battle.Close()
    Settle()
    world.Talk()
    Press()
    K.Equal("200", table.concat(world.chosen, " "), "the option the key chose")
end)

K.Test("the loop heals with the spell, then with an item only when it matters", function()
    local world, box = Start({ bags = { [BANDAGE] = 5 } })
    local pet = K.Slot(1)
    world.health[pet] = 0.8
    Settle()
    K.Sees(box, "Revive your pets", "the box")
    K.Equal("spell " .. REVIVE, Attribute("type") .. " " .. Attribute("spell"), "the click")
    Press()
    K.Equal(nil, Attribute("type"), "a second click before the spell took effect")
    world.cooldown = 239.5
    Settle()
    K.Sees(box, "Talk to Squirt", "the box with a scratch")
    world.health[pet] = 0.4
    Settle()
    K.Equal("item item:" .. BANDAGE, Attribute("type") .. " " .. Attribute("item"), "the click for a badly hurt pet")
    world.bags[BANDAGE] = nil
    world.health[pet] = 0
    Settle()
    K.Sees(box, "Revive is ready in 4:00", "the box")
end)

K.Test("in the garrison the stable master heals before items are used", function()
    local world, box = Start({ garrison = true, cooldown = 240, bags = { [BANDAGE] = 5 } })
    world.health[K.Slot(1)] = 0
    Settle()
    K.True(Attribute("macrotext"):find("/targetexact", 1, true), "no stable master is targeted")
    Press()
    world.target = LIO
    K.Pump(0.6)
    K.Equal("INTERACTTARGET", Action(), "the key beside the stable master")
    world.options = { 5, 43251 }
    world.Talk(LIO)
    Press()
    K.Equal("43251", table.concat(world.chosen, " "), "the option chosen")
    world.Leave()
    world.near = false
    Settle()
    K.Equal("item", Attribute("type"), "the click with the stable master out of reach")
    K.Sees(box, "healing item", "the box")
end)

K.Test("the key is free in combat and in battle", function()
    local before = Action()
    local _, box = Start()
    A_Admin.FireEvent("PLAYER_REGEN_DISABLED")
    K.Equal(before, Action(), "the key in combat")
    K.Sees(box, "Paused in combat", "the box")
    A_Admin.FireEvent("PLAYER_REGEN_ENABLED")
    K.Pump()
    K.Equal("INTERACTTARGET", Action(), "the key after combat")
    local battle = K.Battle()
    K.Equal("BATTLEBUDDY_AUTOBATTLE", Action(), "the key in battle")
    K.True(not box:IsShown(), "the box stayed in battle")
    battle.Close()
    Settle()
    K.True(box:IsShown(), "the box did not come back")
    K.Equal("INTERACTTARGET", Action(), "the key after the battle")
end)

local function Fight(winner)
    local battle = K.Battle()
    battle.Fire("PET_BATTLE_FINAL_ROUND", winner)
    battle.Close()
    Settle()
end

K.Test("the loop counts battles and stops after two losses in a row", function()
    local before = Action()
    local _, box = Start()
    Fight(2)
    Fight(1)
    Fight(2)
    K.Sees(box, "1 win, 2 losses", "the box")
    K.Equal("INTERACTTARGET", Action(), "the key after losses that were not in a row")
    Fight(2)
    K.Sees(box, "two losses in a row", "the box")
    K.Equal(before, Action(), "the key after stopping")
end)

K.Test("the loop stops when the enemy offers no battle", function()
    local world, box = Start({ options = {} })
    world.Talk()
    K.True(BattleBuddyRepeat.IsActive(), "a dialog that is still filling ended the loop")
    Settle()
    K.Sees(box, "offers no battle", "the box")
end)

K.Test("the loop stops when an option never starts a battle", function()
    local world, box = Start()
    world.Talk()
    for _ = 1, 3 do Press() Settle() end
    K.Equal(3, #world.chosen, "tries")
    K.Sees(box, "No battle started", "the box")
end)

K.Test("another team in the slots is put back first, a deleted one ends the loop", function()
    local _, box, team = Start()
    local other = K.Team("Other", { "Cat", "Bombay Cat", "Lil' Ragnaros" })
    BattleBuddyTeamsPanel.Load(other.teamID)
    Settle()
    K.Sees(box, "Load Squirt's team", "the box")
    Press()
    K.Equal(K.Pet("Anubisath Idol"), K.Slot(1), "the first slot")
    BattleBuddyTeams.DeleteTeam(BattleBuddyDB, team.teamID, true)
    Settle()
    K.Sees(box, "The team was deleted", "the box")
end)

K.Test("a missing buff is used once before the battle", function()
    local world = Start()
    K.FillSlots("Cat")
    BattleBuddyLoadout.Settle()
    world.bags[98112] = 3
    Settle()
    K.Equal("item item:98112", tostring(Attribute("type")) .. " " .. tostring(Attribute("item")), "the click")
    Press()
    K.Equal(nil, Attribute("type"), "a second click before the buff arrived")
end)

K.Test("Repeat asks for a key when none is set", function()
    K.Stub(BattleBuddyBattlePanel, "AutoKey", function() return "" end)
    Start()
    K.True(not BattleBuddyRepeat.IsActive(), "the loop runs without a key")
end)

K.Test("without the healing option the stable master is skipped", function()
    local world = Start({ garrison = true, cooldown = 240, bags = { [BANDAGE] = 5 }, target = LIO, options = { 5, 6 } })
    world.health[K.Slot(1)] = 0
    world.Talk(LIO)
    Settle()
    K.Equal("item", Attribute("type"), "the click")
    K.Equal(0, #world.chosen, "options chosen")
end)

K.Test("a stable master who does not heal is given up after one try", function()
    local world = Start({ garrison = true, cooldown = 240, bags = { [BANDAGE] = 5 }, target = LIO, options = { 43251 } })
    world.health[K.Slot(1)] = 0
    world.Talk(LIO)
    Press()
    Settle()
    K.Equal("43251", table.concat(world.chosen, " "), "the option chosen")
    K.Equal("item", Attribute("type"), "the click after healing failed")
end)

K.Test("a buff that never arrives does not hold up the battle", function()
    local world, box = Start()
    K.FillSlots("Cat")
    BattleBuddyLoadout.Settle()
    world.bags[98112] = 3
    Settle()
    for _ = 1, 2 do
        K.Equal("item", Attribute("type"), "the click")
        Press()
        Settle()
    end
    K.Sees(box, "Talk to Squirt", "the box")
end)

K.Test("an enemy saved by name is recognized when it is targeted", function()
    local world, box, team = Start()
    BattleBuddyRepeat.Stop()
    BattleBuddyRepeat.Start({ key = "name:squirt", name = "Squirt" }, team.teamID)
    K.Pump()
    K.Sees(box, "Talk to Squirt", "the box")
    world.Talk()
    K.Sees(box, "Start the battle", "the box")
end)

K.Test("a press from before the key changed does not count later", function()
    local world = Start({ target = false })
    _G[BUTTON]:GetScript("PostClick")(_G[BUTTON], "LeftButton", true)
    world.target = SQUIRT
    Settle()
    world.Talk()
    _G[BUTTON]:GetScript("PostClick")(_G[BUTTON], "LeftButton", false)
    K.Equal(0, #world.chosen, "options chosen by the lone release")
end)

K.Test("a dialog that empties after the choice does not end the loop", function()
    local world = Start()
    world.Talk()
    world.options = {}
    _G[BUTTON]:GetScript("PostClick")(_G[BUTTON], "LeftButton", true)
    _G[BUTTON]:GetScript("PostClick")(_G[BUTTON], "LeftButton", false)
    K.Pump(1)
    K.True(BattleBuddyRepeat.IsActive(), "the loop ended")
end)

K.Test("the loop ends when its key is cleared", function()
    local _, box = Start()
    K.Stub(BattleBuddyBattlePanel, "AutoKey", function() return "" end)
    Settle()
    K.Sees(box, "No Autobattle key", "the box")
    K.True(not BattleBuddyRepeat.IsActive(), "the loop goes on without a key")
end)

K.Test("battles against players and unreadable results are not counted", function()
    local _, box = Start()
    for _ = 1, 2 do
        local battle = K.Battle({ npc = false })
        battle.Fire("PET_BATTLE_FINAL_ROUND", 2)
        battle.Close()
        Settle()
    end
    for _ = 1, 2 do Fight(nil) end
    K.Sees(box, "0 wins, 0 losses", "the box")
    K.True(BattleBuddyRepeat.IsActive(), "the loop ended")
end)

K.Test("a box that says why it stopped goes away with the next battle", function()
    local _, box = Start()
    Fight(2)
    Fight(2)
    K.True(box:IsShown(), "no reason is shown")
    K.Battle()
    K.True(not box:IsShown(), "the box covers the battle")
end)
