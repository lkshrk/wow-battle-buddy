local K = BBSim

K.Test("the options in Blizzard's settings change what BattleBuddy reads", function()
    for key, value in pairs({ onTarget = "prompt", loadHealthiestPets = true, battleInfo = false, enemyAbilities = false }) do
        local setting = Settings.GetSetting("BattleBuddy_" .. key)
        K.True(setting, "no setting for " .. key)
        local default = BattleBuddyConfig.Defaults[key]
        K.Equal(default, setting:GetValue(), key .. " to begin with")
        K.Later(function() setting:SetValue(default) end)
        setting:SetValue(value)
        K.Equal(value, BattleBuddyConfig.GetSetting(key), key .. " after a change")
    end
end)

K.Test("/bb autoload and Blizzard's settings show the same choice", function()
    local setting = Settings.GetSetting("BattleBuddy_onTarget")
    local said = print
    K.Later(function() print = said; setting:SetValue("autoload") end)
    print = function() end
    for _, choice in ipairs({ { "prompt", "prompt" }, { "on", "autoload" }, { "off", "none" }, { "on", "autoload" } }) do
        SlashCmdList.BATTLEBUDDY("autoload " .. choice[1])
        K.Equal(choice[2], setting:GetValue(), "the setting after /bb autoload " .. choice[1])
        K.Equal(choice[2], BattleBuddyConfig.GetSetting("onTarget"), "what BattleBuddy reads after /bb autoload " .. choice[1])
    end
end)
