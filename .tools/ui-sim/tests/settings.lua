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
