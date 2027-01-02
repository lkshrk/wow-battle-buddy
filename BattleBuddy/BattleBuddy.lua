local addonName = ...

local function OpenPetJournal()
    local opened = BattleBuddyPetJournalSurface.Open()
    if opened then
        return true
    end

    return false
end

local function OpenSettings(category)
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
    window = "Targeting an enemy with a saved team opens the window.",
    none = "Targeting an enemy does nothing.",
}

local function SetAutoLoad(choice)
    local mode = targetModes[choice]
    if choice ~= "" and not mode then
        print("|cffff0000BattleBuddy|r — Use /bb autoload on, off or prompt.")
        return
    end
    if mode then
        BattleBuddyConfig.SetSetting("onTarget", mode)
        BattleBuddyAutoLoad.Cancel()
    end
    print("|cff00ff98BattleBuddy|r — " .. targetAnswers[BattleBuddyConfig.GetSetting("onTarget")])
end

local function RegisterSettings()
    local category = Settings.RegisterVerticalLayoutCategory(addonName)
    Settings.RegisterAddOnCategory(category)

    if type(Settings.RegisterAddOnSetting) == "function" and type(Settings.CreateCheckbox) == "function"
        and type(BattleBuddyDB) == "table" and type(BattleBuddyDB.settingOverrides) == "table" then
        local panelSetting = Settings.RegisterAddOnSetting(category, "BattleBuddy_showPetJournalPanel", "showPetJournalPanel",
            BattleBuddyDB.settingOverrides, Settings.VarType.Boolean, "Show BattleBuddy in the Pet Journal", true)
        Settings.CreateCheckbox(category, panelSetting,
            "Show the additive BattleBuddy encounter panel when /bb opens the Pet Journal. This never starts a battle or applies a team.")

        local revisionSetting = Settings.RegisterAddOnSetting(category, "BattleBuddy_showRevisionDetails", "showRevisionDetails",
            BattleBuddyDB.settingOverrides, Settings.VarType.Boolean, "Show encounter revision details", false)
        Settings.CreateCheckbox(category, revisionSetting,
            "Show source and effective encounter record revisions in BattleBuddy's selected-encounter summary.")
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
