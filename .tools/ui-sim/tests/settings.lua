local K = BBSim

K.Test("the settings checkboxes change what BattleBuddy reads", function()
    for key, default in pairs({ showPetJournalPanel = true, showRevisionDetails = false }) do
        local setting = Settings.GetSetting("BattleBuddy_" .. key)
        K.True(setting, "no setting for " .. key)
        K.Equal(default, setting:GetValue(), key .. " to begin with")
        K.Later(function() setting:SetValue(default) end)
        setting:SetValue(not default)
        K.Equal(not default, BattleBuddyDB.settingOverrides[key], key .. " after a change")
    end
end)
