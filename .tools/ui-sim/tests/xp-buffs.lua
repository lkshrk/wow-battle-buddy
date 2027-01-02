local K = BBSim
local SAVAGE, HAT, LESSER, TREAT, TOP = 158474, 158486, 142204, 142205, 136583

local function Player(options)
    local auras, bags, toys = options.auras or {}, options.bags or {}, options.toys or {}
    K.Stub(C_UnitAuras, "GetPlayerAuraBySpellID", function(id) return auras[id] end)
    K.Stub(C_Item, "GetItemCount", function(id) return bags[id] or 0 end)
    K.Stub(_G, "PlayerHasToy", function(id) return toys[id] == true end)
    K.Stub(_G, "C_Secrets", { ShouldSpellAuraBeSecret = function() return options.secret == true end })
    A_Admin.FireEvent("UNIT_AURA", "player")
    K.Pump()
    return auras
end

local function Aura(name, minutes) return { name = name, expirationTime = minutes and GetTime() + minutes * 60 or 0 } end

local function Open(...)
    local strip = K.Open().strip
    K.FillSlots(...)
    K.Pump()
    return strip.xp, strip
end

local function Growing() return Open("Cat", "Iron Starlette", "Anubisath Idol") end

local function Use(button) return button:GetAttribute("", "type", "1"), button:GetAttribute("", "toy", "1") or button:GetAttribute("", "item", "1") end

local function Tick(key)
    K.Later(function() BattleBuddyConfig.SetSetting(key, BattleBuddyConfig.Defaults[key]) end)
    BattleBuddyConfig.SetSetting(key, not BattleBuddyConfig.Defaults[key])
end

K.Test("the XP button uses the ticked buffs one after the other", function()
    local button = Growing()
    local auras = Player({ toys = { [92738] = true }, bags = { [98112] = 18, [98114] = 3 } })
    local kind, id = Use(button)
    K.Equal("toy 92738", kind .. " " .. id, "the first click")
    K.Equal("Use +10%", button:GetText(), "the label")
    auras[HAT] = Aura("Safari Hat")
    A_Admin.FireEvent("UNIT_AURA", "player")
    kind, id = Use(button)
    K.Equal("item item:98112", kind .. " " .. id, "the second click")
    K.Equal("Use +25%", button:GetText(), "the label")
    auras[LESSER] = Aura("Lesser Pet Treat", 42)
    A_Admin.FireEvent("UNIT_AURA", "player")
    K.Equal(nil, (Use(button)), "a click with every ticked buff active")
    K.Equal("XP +35%", button:GetText(), "the label")
end)

K.Test("the better Safari Hat is used first and counts with its own value", function()
    local button = Growing()
    local auras = Player({ toys = { [92738] = true, [110424] = true } })
    local _, id = Use(button)
    K.Equal(110424, id, "the hat")
    auras[SAVAGE] = Aura("Savage Safari Hat")
    A_Admin.FireEvent("UNIT_AURA", "player")
    K.Equal("XP +20%", button:GetText(), "the label")
end)

K.Test("a click uses nothing while no pet can gain experience", function()
    local button = Open("Iron Starlette", "Anubisath Idol", "Mechanical Squirrel")
    Player({ toys = { [92738] = true }, bags = { [98112] = 18 } })
    K.Equal(nil, (Use(button)), "the click")
    K.Equal("XP +0%", button:GetText(), "the label")
    K.Later(function() GameTooltip:Hide() end)
    button:GetScript("OnEnter")(button)
    K.Sees(GameTooltip, "level 25", "the tooltip")
end)

K.Test("a click uses nothing while the game hides the buffs", function()
    local button = Growing()
    Player({ toys = { [92738] = true }, bags = { [98112] = 18 }, secret = true })
    K.Equal(nil, (Use(button)), "the click")
    K.Equal("XP", button:GetText(), "the label")
end)

K.Test("a fast second click does not use the same treat again", function()
    local button = Growing()
    Player({ bags = { [98112] = 18 } })
    K.Equal("item", (Use(button)), "the first click")
    K.Equal(false, button:GetAttribute("useOnKeyDown"), "the click acts when the mouse button goes down")
    button:GetScript("PostClick")(button, "MiddleButton", false)
    K.Equal("item", (Use(button)), "a click after the middle button")
    button:GetScript("PostClick")(button, "LeftButton", false)
    K.Equal(nil, (Use(button)), "the second click")
    K.Pump(2)
    K.Equal("item", (Use(button)), "a click when no buff came")
end)

K.Test("a treat that left the bags is not used again before its buff arrives", function()
    local button = Growing()
    local bags = { [98112] = 18 }
    local auras = Player({ bags = bags })
    button:GetScript("PostClick")(button, "LeftButton", false)
    bags[98112] = 17
    K.Pump(3)
    K.Equal(nil, (Use(button)), "a click while the buff is late")
    auras[LESSER] = Aura("Lesser Pet Treat", 60)
    A_Admin.FireEvent("UNIT_AURA", "player")
    K.Equal("XP +25%", button:GetText(), "the label")
end)

K.Test("a moment without readable buffs does not end the wait", function()
    local button = Growing()
    Player({ bags = { [98112] = 18 } })
    button:GetScript("PostClick")(button, "LeftButton", false)
    Player({ bags = { [98112] = 18 }, secret = true })
    Player({ bags = { [98112] = 18 } })
    K.Equal(nil, (Use(button)), "the second click")
end)

K.Test("the tooltip follows the next buff while the mouse rests on the button", function()
    local button = Growing()
    local auras = Player({ toys = { [92738] = true }, bags = { [98112] = 18 } })
    K.Stub(C_Item, "GetItemNameByID", function() end)
    K.Later(function() GameTooltip:Hide() end)
    button:GetScript("OnEnter")(button)
    K.Sees(GameTooltip, "Click to use Safari Hat", "the tooltip")
    auras[HAT] = Aura("Safari Hat")
    A_Admin.FireEvent("UNIT_AURA", "player")
    K.Sees(GameTooltip, "Click to use Lesser Pet Treat", "the tooltip")
end)

K.Test("putting a low pet into a slot lights the button up", function()
    local button = Open("Iron Starlette", "Anubisath Idol", "Mechanical Squirrel")
    Player({ bags = { [98112] = 18 } })
    K.Equal(nil, (Use(button)), "a click with three level 25 pets")
    K.FillSlots("Cat")
    K.Equal("item", (Use(button)), "a click with a level 1 pet")
end)

K.Test("only one button in the strip is gold", function()
    local button, strip = Growing()
    local auras = Player({ bags = { [98112] = 18 } })
    K.True(button.primary and not strip.findBattle.primary, "the missing buff does not stand out alone")
    auras[LESSER] = Aura("Lesser Pet Treat", 42)
    A_Admin.FireEvent("UNIT_AURA", "player")
    K.True(strip.findBattle.primary and not button.primary, "Find battle does not stand out alone")
end)

K.Test("the buff list shows state, stock and total, and ticks are kept", function()
    local button, strip = Growing()
    Player({ toys = { [92738] = true }, bags = { [98112] = 18, [98114] = 3 },
        auras = { [HAT] = Aura("Safari Hat"), [LESSER] = Aura("Lesser Pet Treat", 41.5), [186406] = Aura("Sign of the Critter") } })
    button:GetScript("PostClick")(button, "RightButton", false)
    K.Pump()
    local list = BattleBuddyXPBuffs.list
    K.Later(function() list:Hide() end)
    K.True(list:IsVisible(), "a right-click does not open the list")
    for _, text in ipairs({ "+10% XP, no time limit", "42 min left", "18 in bags", "3 in bags", "None in bags",
        "Sign of the Critter", "10 + 25 + 100", "+135% XP" }) do K.Sees(list, text, "the list") end
    K.True(list.rows[1].check:GetChecked() and not list.rows[3].check:GetChecked(), "the wrong buffs are ticked")
    K.Later(function() BattleBuddyConfig.SetSetting("xpTreat", false) end)
    list.rows[3].check:Click()
    K.Equal(true, BattleBuddyConfig.GetSetting("xpTreat"), "the saved tick")
    local _, id = Use(button)
    K.Equal("item:98114", id, "the click after ticking Pet Treat")
    strip.xpMore:Click()
    K.True(not list:IsShown(), "the arrow does not close the list")
end)

K.Test("the buff list has its title bar on top and closes with the window", function()
    Growing()
    Player({})
    BattleBuddyXPBuffs.Toggle()
    local list = BattleBuddyXPBuffs.list
    K.Later(function() list:Hide() end)
    K.True(list.TitleContainer:GetFrameLevel() > list:GetFrameLevel(), "the title lies under the list")
    K.True(list.close:GetFrameLevel() > list:GetFrameLevel(), "the close button lies under the list")
    list.close:Click()
    K.True(not list:IsShown(), "the close button does not close it")
    BattleBuddyXPBuffs.Toggle()
    K.CloseJournal()
    K.True(not list:IsVisible(), "it stays open without the window")
end)

K.Test("a ticked buff that is not in the bags is not missing", function()
    local button = Growing()
    Tick("xpTopHat")
    Player({})
    K.Equal(nil, (Use(button)), "the click")
    Player({ bags = { [93730] = 1 }, auras = { [TREAT] = Aura("Pet Treat", 5) } })
    local _, id = Use(button)
    K.Equal("item:93730", id, "the old top hat")
    Player({ bags = { [93730] = 1 }, auras = { [TOP] = Aura("Darkmoon Top Hat", 5), [TREAT] = Aura("Pet Treat", 5) } })
    K.Equal("XP +60%", button:GetText(), "the label counts buffs that are not ticked too")
end)

K.Test("the XP button fits between its neighbours", function()
    local button, strip = Growing()
    K.True(strip.more:GetRight() < button:GetLeft(), "it runs into the target's arrow")
    K.True(strip.xpMore:GetRight() < strip.revive:GetLeft(), "it runs into Revive")
    Player({ auras = { [SAVAGE] = Aura("Savage Safari Hat"), [LESSER] = Aura("a", 9), [TREAT] = Aura("b", 9), [186406] = Aura("c") } })
    K.Equal("XP +195%", button:GetText(), "the label")
    K.True(button.label:GetRight() < button:GetRight() and button.icon:GetLeft() > button:GetLeft(),
        ("the longest label does not fit: button %.1f to %.1f, icon from %.1f, label %.1f to %.1f, %.1f wide"):format(button:GetLeft(),
            button:GetRight(), button.icon:GetLeft(), button.label:GetLeft(), button.label:GetRight(), button.label:GetStringWidth()))
end)
