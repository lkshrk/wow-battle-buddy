BattleBuddySettingsWindow = {}

local Window = BattleBuddySettingsWindow
local Theme, Config = BattleBuddyTheme, BattleBuddyConfig
local modes = { { "autoload", "Load the team" }, { "prompt", "Ask me" }, { "none", "Do nothing" } }
local KEY = "battleAutobattleKey"
local frame, listening
local changed = {}

local function InCombat() return BattleBuddyCompatibility.PublicValue(InCombatLockdown()) ~= false end

local function Saved(key)
    if key == KEY then return BattleBuddyBattlePanel.AutoKey() end
    return Config.GetSetting(key)
end

local function Value(key)
    if changed[key] ~= nil then return changed[key] end
    return Saved(key)
end

local function Change(key, value)
    changed[key] = value
    if value == Saved(key) then changed[key] = nil end
    Window.Refresh()
end

local function Apply(key, value)
    if key == KEY then return BattleBuddyBattlePanel.SaveKey(value) end
    local setting = Settings.GetSetting and Settings.GetSetting("BattleBuddy_" .. key)
    if setting then setting:SetValue(value) else Config.SetSetting(key, value) end
    if key == "onTarget" then BattleBuddyAutoLoad.Cancel() end
end

local function Save()
    if InCombat() then return end
    local values = changed
    changed = {}
    for key, value in pairs(values) do Apply(key, value) end
    frame:Hide()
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
    check:SetScript("OnClick", function() Change(key, not Value(key)) end)
    frame.checks[key] = check
end

local function Build()
    frame = Theme.Window("BattleBuddySettingsFrame", 560, 404, "BattleBuddy settings")
    Window.frame = frame
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame.checks = {}
    frame.target = Theme.ArrowButton(Row(1, "When you target an enemy", "Applies to enemies that have a saved team"), "", 150, 26,
        function(_, root)
            for _, mode in ipairs(modes) do
                root:CreateRadio(mode[2], function() return Value("onTarget") == mode[1] end,
                    function() Change("onTarget", mode[1]) end)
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
        if button == "RightButton" then Change(KEY, "") end
        Listen(button ~= "RightButton")
    end)
    frame.journal = Theme.Button(Row(6, "Blizzard's pet journal", "Its BattleBuddy checkbox brings this window back"), "Show it", 150)
    frame.journal:SetPoint("LEFT", 372, 0)
    frame.journal:SetScript("OnClick", function()
        frame:Hide()
        BattleBuddyWindow.ShowJournal()
    end)
    frame.defaults = Theme.Button(frame, "Defaults", 112)
    frame.defaults:SetPoint("BOTTOMLEFT", 14, 14)
    frame.defaults:SetScript("OnClick", function()
        for _, key in ipairs({ "onTarget", "loadHealthiestPets", "battleInfo", "enemyAbilities", KEY }) do Change(key, Config.Defaults[key]) end
        Listen(false)
    end)
    frame.cancel = Theme.Button(frame, "Cancel", 112)
    frame.cancel:SetPoint("BOTTOMRIGHT", -132, 14)
    frame.cancel:SetScript("OnClick", function() frame:Hide() end)
    frame.save = Theme.Button(frame, "Save", 112)
    frame.save:SetPoint("BOTTOMRIGHT", -14, 14)
    frame.save:SetScript("OnClick", Save)
    frame:SetScript("OnKeyDown", function(_, key)
        if not listening or InCombat() then return end
        if key == "ESCAPE" then return Listen(false) end
        key = BattleBuddyBattlePanel.PressedKey(key)
        if not key then return end
        Change(KEY, key)
        Listen(false)
    end)
    -- This fires just before combat locks the keyboard settings.
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:SetScript("OnEvent", function() if listening then Listen(false) end end)
    frame:SetScript("OnHide", function()
        changed = {}
        if listening then Listen(false) end
    end)
end

function Window.Refresh()
    if not frame then return end
    for _, mode in ipairs(modes) do if mode[1] == Value("onTarget") then frame.target:SetText(mode[2]) end end
    for key, check in pairs(frame.checks) do
        local on = Value(key)
        check:SetChecked(on)
        check.label:SetText(on and "On" or "Off")
        Theme.Paint(check.label, on and "text" or "dim")
    end
    local key = Value(KEY)
    frame.key:SetText(listening and "Press a key" or key ~= "" and key or "No key")
    frame.key:SetPrimary(listening == true)
    frame.save:SetEnabled(next(changed) ~= nil)
    frame.journal:SetEnabled(next(changed) == nil)
    frame.save:SetPrimary(next(changed) ~= nil)
end

function Window.Open()
    if not frame then Build() end
    Window.Refresh()
    frame:Show()
    return true
end
