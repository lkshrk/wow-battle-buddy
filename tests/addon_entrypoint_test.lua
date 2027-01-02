local sourceRoot = (... or ".")

local function AssertEqual(actual, expected)
    if actual ~= expected then
        error(("expected %s, got %s"):format(tostring(expected), tostring(actual)))
    end
end

local loadCallback
EventUtil = {
    ContinueOnAddOnLoaded = function(_, callback)
        loadCallback = callback
    end,
}
local openCalls = 0
BattleBuddyPetJournalSurface = {
    Open = function()
        openCalls = openCalls + 1
        return false
    end,
}
local loadCalls = 0
BattleBuddyPersistence = { Load = function() loadCalls = loadCalls + 1 end }
BattleBuddyDB = { encounterOverrides = { { targetEncounterID = "shipped.example" } }, settingOverrides = {} }
local capturedCatalogInput
BattleBuddyEncounterContent = { BuildCatalogInput = function() return { schemaVersion = 1, catalogRevision = 1, records = {} } end }
BattleBuddyEncounterCatalog = {
    BuildView = function(input)
        capturedCatalogInput = input
        return { state = "ready", records = {}, recordsByID = {} }
    end,
    BuildBrowserInput = function() return {} end,
}
BattleBuddyPetJournalSurface.SetEncounterBrowserInput = function() end
local detectionCatalog
BattleBuddyTargetDetection = { Start = function(catalog) detectionCatalog = catalog end }

local settingsOpenID
local registeredSettings = {}
Settings = {
    VarType = { Boolean = "boolean" },
    RegisterVerticalLayoutCategory = function()
        return { GetID = function() return "101" end }
    end,
    RegisterAddOnCategory = function() end,
    RegisterAddOnSetting = function(_, variable, key, values, kind, label, default)
        assert(type(variable) == "string" and type(values) == "table" and kind == "boolean" and type(label) == "string")
        registeredSettings[#registeredSettings + 1] = { key = key, label = label, default = default }
        return key
    end,
    CreateCheckbox = function() end,
    OpenToCategory = function(id) settingsOpenID = id end,
}
SlashCmdList = {}

dofile(sourceRoot .. "/BattleBuddy/BattleBuddy.lua")
loadCallback("BattleBuddy")
AssertEqual(loadCalls, 1)
AssertEqual(capturedCatalogInput.overrides, BattleBuddyDB.encounterOverrides)
AssertEqual(detectionCatalog, BattleBuddyEncounterCatalog.Current)
AssertEqual(#registeredSettings, 2)
AssertEqual(registeredSettings[1].key, "showPetJournalPanel")
AssertEqual(registeredSettings[2].key, "showRevisionDetails")
AssertEqual(registeredSettings[1].default, true)
AssertEqual(registeredSettings[2].default, false)

SlashCmdList.BATTLEBUDDY("")
AssertEqual(openCalls, 1)
AssertEqual(settingsOpenID, "101")

settingsOpenID = nil
SlashCmdList.BATTLEBUDDY("config")
AssertEqual(settingsOpenID, "101")

settingsOpenID = nil
SlashCmdList.BATTLEBUDDY(nil)
AssertEqual(openCalls, 2)
AssertEqual(settingsOpenID, "101")

dofile(sourceRoot .. "/BattleBuddy/Config.lua")
local cancelled, printed, chat = 0, {}, print
BattleBuddyAutoLoad = { Cancel = function() cancelled = cancelled + 1 end }
print = function(text) printed[#printed + 1] = text end
local function Say(command, mode, answer)
    printed = {}
    SlashCmdList.BATTLEBUDDY(command)
    AssertEqual(BattleBuddyConfig.GetSetting("onTarget"), mode)
    AssertEqual(#printed, 1)
    assert(printed[1]:find(answer, 1, true), printed[1])
end
Say("autoload", "autoload", "loads its team")
Say("autoload off", "none", "does nothing")
AssertEqual(cancelled, 1)
Say("autoload", "none", "does nothing")
Say("AutoLoad  Prompt", "prompt", "asks")
Say("autoload on", "autoload", "loads its team")
AssertEqual(BattleBuddyDB.settingOverrides.onTarget, nil)
Say("autoload maybe", "autoload", "/bb autoload on, off or prompt")
AssertEqual(openCalls, 2)
printed = {}
SlashCmdList.BATTLEBUDDY("help")
assert(table.concat(printed, "\n"):find("/bb autoload", 1, true))
print = chat
