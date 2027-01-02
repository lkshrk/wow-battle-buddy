BattleBuddyConfig = {
    Policy = {
        LevelingCompletionLevel = 25,
    },
    Defaults = {
        onTarget = "autoload",
        loadHealthiestPets = false,
        battleInfo = true,
        enemyAbilities = true,
        battleAutobattleKey = "A",
        journalWindow = true,
        xpSafariHat = true,
        xpLesserTreat = true,
        xpTreat = false,
        xpTopHat = false,
        devTools = false,
        enemyAbilityScale = 100,
        enemyAbilityMoved = false,
        enemyAbilityX = 0,
        enemyAbilityY = 0,
        repeatMoved = false,
        repeatX = 0,
        repeatY = 0,
        battlePanelScale = 100,
        battlePanelMoved = false,
        battlePanelX = 0,
        battlePanelY = 0,
        exportIncludePreferences = true,
        exportIncludeNotes = true,
    },
    Choices = {
        onTarget = { autoload = true, prompt = true, none = true },
    },
}

local Config = BattleBuddyConfig

local function Valid(key, value)
    local default, choices = Config.Defaults[key], Config.Choices[key]
    return default ~= nil and type(value) == type(default) and (not choices or choices[value] == true)
end

function Config.GetSetting(key)
    local overrides = type(BattleBuddyDB) == "table" and BattleBuddyDB.settingOverrides or nil
    if type(overrides) == "table" and Valid(key, overrides[key]) then return overrides[key] end
    return Config.Defaults[key]
end

function Config.SetSetting(key, value)
    if type(BattleBuddyDB) ~= "table" or type(BattleBuddyDB.settingOverrides) ~= "table" or not Valid(key, value) then
        return false
    end

    if value == Config.Defaults[key] then
        BattleBuddyDB.settingOverrides[key] = nil
    else
        BattleBuddyDB.settingOverrides[key] = value
    end
    return true
end
