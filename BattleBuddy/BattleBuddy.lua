local addonName = ...

local function OpenPetJournal()
    local opened = BattleBuddyPetJournalSurface.Open()
    if opened then
        return true
    end

    return false
end

local function OpenSettings(category)
    if BattleBuddySettingsWindow then return BattleBuddySettingsWindow.Open() end
    if Settings and category then
        Settings.OpenToCategory(category:GetID())
        return true
    end

    return false
end

local function PrintHelp()
    print("|cff00ff98BattleBuddy|r — Available slash commands:")
    print("  |cffffd100/bb|r — Focus BattleBuddy in the Pet Journal when available; otherwise open settings.")
    print("  |cffffd100/bb config|r — Open BattleBuddy settings.")
    print("  |cffffd100/bb autoload on|r, |cffffd100off|r or |cffffd100prompt|r — Choose what targeting an enemy with a saved team does.")
    print("  |cffffd100/bb help|r — Show this command list.")
end

local targetModes = { on = "autoload", off = "none", prompt = "prompt" }
local targetAnswers = {
    autoload = "Targeting an enemy loads its team.",
    prompt = "Targeting an enemy asks before loading its team.",
    none = "Targeting an enemy does nothing.",
}

local function SetAutoLoad(choice)
    local mode = targetModes[choice]
    if choice ~= "" and not mode then
        print("|cffff0000BattleBuddy|r — Use /bb autoload on, off or prompt.")
        return
    end
    if mode then
        local setting = Settings.GetSetting and Settings.GetSetting("BattleBuddy_onTarget")
        if setting then setting:SetValue(mode) else BattleBuddyConfig.SetSetting("onTarget", mode) end
        BattleBuddyAutoLoad.Cancel()
    end
    print("|cff00ff98BattleBuddy|r — " .. targetAnswers[BattleBuddyConfig.GetSetting("onTarget")])
end

local function RegisterSettings()
    local category = Settings.RegisterVerticalLayoutCategory(addonName)
    BattleBuddyConfig.OpenSettings = function() return OpenSettings(category) end
    Settings.RegisterAddOnCategory(category)

    if type(Settings.RegisterAddOnSetting) == "function" and type(BattleBuddyDB) == "table"
        and type(BattleBuddyDB.settingOverrides) == "table" then
        local function Register(key, label, display)
            local default = BattleBuddyConfig.Defaults[key]
            local overrides = BattleBuddyDB.settingOverrides
            if overrides[key] ~= BattleBuddyConfig.GetSetting(key) then overrides[key] = nil end
            local setting = Settings.RegisterAddOnSetting(category, "BattleBuddy_" .. key, key, overrides,
                type(default) == "string" and Settings.VarType.String or Settings.VarType.Boolean, label, default)
            setting:SetValueChangedCallback(function()
                if display then display.Refresh() end
                if BattleBuddySettingsWindow then BattleBuddySettingsWindow.Refresh() end
            end)
            return setting
        end
        Settings.CreateDropdown(category, Register("onTarget", "When you target an enemy with a saved team"), function()
            local options = Settings.CreateControlTextContainer()
            options:Add("autoload", "Load the team")
            options:Add("prompt", "Ask first")
            options:Add("none", "Do nothing")
            return options:GetData()
        end, "What happens when you target an enemy you saved a team for.")
        for _, option in ipairs({
            { "loadHealthiestPets", "Load the healthiest copy of a pet",
                "If a pet of the team is hurt and you own a healthier copy, that copy is loaded instead." },
            { "battleInfo", "Show battle info", "The round, health, power and speed in pet battles.", BattleBuddyBattleStats },
            { "enemyAbilities", "Show enemy abilities", "The enemy pet's abilities with their cooldowns.", BattleBuddyEnemyAbilities },
        }) do
            Settings.CreateCheckbox(category, Register(option[1], option[2], option[4]), option[3])
        end
    end

    _G.SLASH_BATTLEBUDDY1 = "/bb"
    SlashCmdList.BATTLEBUDDY = function(command)
        command = type(command) == "string" and command:lower():match("^%s*(.-)%s*$") or ""
        if command == "config" then
            if not OpenSettings(category) then
                print("|cffff0000BattleBuddy|r — Settings are unavailable.")
            end
        elseif command == "autoload" or command:match("^autoload%s") then
            SetAutoLoad(command:match("^autoload%s*(.-)$"))
        elseif command == "help" then
            PrintHelp()
        elseif (command == "dev" or command:match("^dev%s")) and type(BattleBuddyDev) == "table" then
            BattleBuddyDev.HandleCommand(command:match("^dev%s*(.-)%s*$"))
        elseif not OpenPetJournal() and not OpenSettings(category) then
            print("|cffff0000BattleBuddy|r — The Pet Journal and settings are unavailable.")
        end
    end
end

local function Initialize()
    local status = BattleBuddyPersistence.Load()
    if status == "newer" or status == "malformed" then
        print("|cffff0000BattleBuddy|r — Your saved teams " .. (status == "newer" and "come from a newer version"
            or "cannot be read") .. ". They are kept as they are. Nothing you save in this session is stored.")
    end
    RegisterSettings()

    if type(BattleBuddyEncounterContent) ~= "table" or type(BattleBuddyEncounterCatalog) ~= "table" then
        return
    end

    local catalogInput = BattleBuddyEncounterContent.BuildCatalogInput()
    catalogInput.overrides = BattleBuddyDB and BattleBuddyDB.encounterOverrides
    local catalog = BattleBuddyEncounterCatalog.BuildView(catalogInput)
    if catalog.state == "invalid" then
        return
    end

    BattleBuddyEncounterCatalog.Current = catalog
    BattleBuddyTargetDetection.Start(catalog)
    BattleBuddyPetJournalSurface.SetEncounterBrowserInput(BattleBuddyEncounterCatalog.BuildBrowserInput(catalog))
end

EventUtil.ContinueOnAddOnLoaded(addonName, Initialize)
