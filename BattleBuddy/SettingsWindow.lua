BattleBuddySettingsWindow = {}

local Window = BattleBuddySettingsWindow
local Theme, Config = BattleBuddyTheme, BattleBuddyConfig
local modes = { { "autoload", "Load the team" }, { "prompt", "Ask me" }, { "none", "Do nothing" } }
local frame, listening

local function InCombat() return BattleBuddyCompatibility.PublicValue(InCombatLockdown()) ~= false end

local function Set(key, value)
    local setting = Settings.GetSetting and Settings.GetSetting("BattleBuddy_" .. key)
    if setting then setting:SetValue(value) else Config.SetSetting(key, value) end
    if key == "onTarget" then BattleBuddyAutoLoad.Cancel() end
    Window.Refresh()
end

local function Listen(on)
    listening = on
    if not InCombat() then
        frame:EnableKeyboard(on)
        if on then frame:SetPropagateKeyboardInput(false) end
    end
    Window.Refresh()
end

local function Row(index, title, detail)
    local row = CreateFrame("Frame", nil, frame)
    row:SetSize(536, 48)
    row:SetPoint("TOPLEFT", 12, -34 - (index - 1) * 52)
    Theme.Fill(row, "row")
    local name = Theme.Text(row, "GameFontNormal", "accent", 340)
    name:SetPoint("TOPLEFT", 14, -9)
    name:SetText(title)
    local about = Theme.Text(row, "GameFontHighlightSmall", "muted", 345)
    about:SetPoint("TOPLEFT", 14, -27)
    about:SetText(detail)
    return row
end

local function Toggle(index, key, title, detail)
    local row = Row(index, title, detail)
    local check = Theme.Check(row, "Off")
    check:SetPoint("LEFT", 372, 0)
    check:SetScript("OnClick", function() Set(key, not Config.GetSetting(key)) end)
    frame.checks[key] = check
end

local function Build()
    frame = Theme.Window("BattleBuddySettingsFrame", 560, 352, "BattleBuddy settings")
    Window.frame = frame
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame.checks = {}
    frame.target = Theme.ArrowButton(Row(1, "When you target an enemy", "Applies to enemies that have a saved team"), "", 150, 26,
        function(_, root)
            for _, mode in ipairs(modes) do
                root:CreateRadio(mode[2], function() return Config.GetSetting("onTarget") == mode[1] end,
                    function() Set("onTarget", mode[1]) end)
            end
        end)
    frame.target:SetPoint("LEFT", 372, 0)
    Toggle(2, "loadHealthiestPets", "Load the healthiest copy of a pet", "Swaps in an equal pet with more health")
    Toggle(3, "battleInfo", "Battle info", "Shows the round, health, power and speed in battle")
    Toggle(4, "enemyAbilities", "Enemy abilities", "Shows what the enemy pet can use and when")
    frame.key = Theme.Button(Row(5, "Autobattle key", "Plays the next step of the team's script; right-click for no key"), "", 150)
    frame.key:SetPoint("LEFT", 372, 0)
    frame.key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame.key:SetScript("OnClick", function(_, button)
        if InCombat() then return end
        if button == "RightButton" then BattleBuddyBattlePanel.SaveKey("") end
        Listen(button ~= "RightButton")
    end)
    local note = Theme.Text(frame, "GameFontHighlightSmall", "muted")
    note:SetPoint("BOTTOMLEFT", 18, 21)
    note:SetText("Changes apply at once.")
    frame.defaults = Theme.Button(frame, "Defaults", 112)
    frame.defaults:SetPoint("BOTTOMRIGHT", -14, 14)
    frame.defaults:SetScript("OnClick", function()
        for _, key in ipairs({ "onTarget", "loadHealthiestPets", "battleInfo", "enemyAbilities" }) do Set(key, Config.Defaults[key]) end
        BattleBuddyBattlePanel.SaveKey(Config.Defaults.battleAutobattleKey)
        Listen(false)
    end)
    frame:SetScript("OnKeyDown", function(_, key)
        if not listening or InCombat() then return end
        if key == "ESCAPE" then return Listen(false) end
        key = BattleBuddyBattlePanel.PressedKey(key)
        if not key then return end
        BattleBuddyBattlePanel.SaveKey(key)
        Listen(false)
    end)
    -- This fires just before combat locks the keyboard settings.
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:SetScript("OnEvent", function() if listening then Listen(false) end end)
    frame:SetScript("OnHide", function() if listening then Listen(false) end end)
end

function Window.Refresh()
    if not frame then return end
    for _, mode in ipairs(modes) do if mode[1] == Config.GetSetting("onTarget") then frame.target:SetText(mode[2]) end end
    for key, check in pairs(frame.checks) do
        local on = Config.GetSetting(key)
        check:SetChecked(on)
        check.label:SetText(on and "On" or "Off")
        Theme.Paint(check.label, on and "text" or "dim")
    end
    local key = BattleBuddyBattlePanel.AutoKey()
    frame.key:SetText(listening and "Press a key" or key ~= "" and key or "No key")
    frame.key:SetPrimary(listening == true)
end

function Window.Open()
    if not frame then Build() end
    Window.Refresh()
    frame:Show()
    return true
end
