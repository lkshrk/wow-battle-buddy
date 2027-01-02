BattleBuddyWindow = {}

local Window = BattleBuddyWindow
local Theme = BattleBuddyTheme
local Public = BattleBuddyCompatibility.PublicValue
local WIDTH, HEIGHT = 1000, 656
local views = { teams = true, queue = true }
local changing, attached, registeredDev
local hiddenArt = {}

local function InCombat()
    return not InCombatLockdown or Public(InCombatLockdown()) ~= false
end

local function RestoreArt()
    for region, alpha in pairs(hiddenArt) do region:SetAlpha(alpha) end
    hiddenArt = {}
    if CollectionsJournal and CollectionsJournal.CloseButton then CollectionsJournal.CloseButton:EnableMouse(true) end
end

local function HideArt()
    local regions = { CollectionsJournal:GetRegions() }
    for _, key in ipairs({ "NineSlice", "BorderFrame", "TitleContainer", "PortraitContainer", "CloseButton", "backdrop" }) do
        if CollectionsJournal[key] then regions[#regions + 1] = CollectionsJournal[key] end
    end
    for _, region in ipairs(regions) do
        if region:GetObjectType() ~= "FontString" and hiddenArt[region] == nil then
            hiddenArt[region] = region:GetAlpha()
            region:SetAlpha(0)
        end
    end
    if CollectionsJournal.CloseButton then CollectionsJournal.CloseButton:EnableMouse(false) end
end

function Window.RefreshTabs()
    local tabs = Window.frame and Window.frame.tabs
    if not tabs then return end
    local count = type(BattleBuddyDB) == "table" and BattleBuddyQueue and BattleBuddyQueue.Count(BattleBuddyDB) or 0
    tabs.queue:SetText("Leveling queue (" .. count .. ")")
    for name, tab in pairs(tabs) do tab:SetSelected(name == Window.view) end
end

function Window.SelectView(name)
    if not views[name] then return false end
    Window.view = name
    if type(BattleBuddyDB) == "table" then BattleBuddyDB.windowView = name end
    Window.RefreshTabs()
    return true
end

function Window.IsActive()
    return Window.frame ~= nil and CollectionsJournal ~= nil
        and Window.frame:GetParent() == CollectionsJournal and Window.frame:IsShown()
end

function Window.Hide()
    if InCombat() then return false end
    if Window.frame then
        Window.frame:SetAttribute("window-active", false)
        Window.frame:Hide()
        Window.frame:SetParent(UIParent)
    end
    RestoreArt()
    return true
end

local function SetJournalWindow(enabled)
    if InCombat() or not BattleBuddyConfig.SetSetting("journalWindow", enabled) then return end
    if enabled then
        Window.Show()
    else
        Window.Hide()
        if PetJournal then
            changing = true
            PetJournal:Show()
            changing = false
        end
        if Window.toggle then Window.toggle:SetChecked(false) end
    end
end

function Window.ShowJournal() SetJournalWindow(false) end

local function Shelf(frame, x)
    local shelf = Theme.Panel(frame, 486, 370)
    shelf:SetPoint("TOPLEFT", x, -278)
    return shelf
end

local function CreateWindow()
    if Window.frame then return end
    local frame = Theme.Window("BattleBuddyMainWindow", WIDTH, HEIGHT, "BattleBuddy", UIParent, "SecureHandlerStateTemplate")
    Window.frame = frame
    frame:SetFrameRef("journal", PetJournal)
    -- Secure descendants protect their ancestors; combat visibility must change securely.
    frame:SetAttribute("_onstate-combat", [[
        if newstate == "combat" and self:GetAttribute("window-active") then
            self:Hide()
            local journal = self:GetFrameRef("journal")
            if journal then journal:Show() end
        end
    ]])
    if RegisterStateDriver then RegisterStateDriver(frame, "combat", "[combat] combat; peace") end
    frame.close:SetScript("OnClick", function()
        if not InCombat() and HideUIPanel and CollectionsJournal then HideUIPanel(CollectionsJournal) end
    end)
    frame.cog = Theme.SignButton(frame, "QuestLog-icon-setting", 14, 22, 20)
    frame.cog:SetScript("OnClick", function()
        local settings = BattleBuddySettingsWindow and BattleBuddySettingsWindow.frame
        if settings and settings:IsShown() then return settings:Hide() end
        if not InCombat() and BattleBuddyConfig.OpenSettings then BattleBuddyConfig.OpenSettings() end
    end)
    frame.cog:SetPoint("RIGHT", frame.close, "LEFT", -2, 0)
    Theme.Tooltip(frame.cog, function() return "Settings" end)

    frame.strip = BattleBuddyTopStrip.Mount(frame)
    frame.strip:SetPoint("TOPLEFT", 8, -28)
    frame.stage = BattleBuddyStage.Mount(frame)
    frame.stage:SetPoint("TOPLEFT", 8, -70)
    frame.pets, frame.shelf = Shelf(frame, 8), Shelf(frame, 506)
    frame.tabs = { teams = Theme.Tab(frame.shelf, "Teams"), queue = Theme.Tab(frame.shelf, "Leveling queue") }
    frame.tabs.teams:SetPoint("TOPLEFT", 8, -4)
    frame.tabs.queue:SetPoint("LEFT", frame.tabs.teams, "RIGHT", 12, 0)
    for name, tab in pairs(frame.tabs) do tab:SetScript("OnClick", function() Window.SelectView(name) end) end
    frame.panel = CreateFrame("Frame", nil, frame.shelf)
    frame.panel:SetPoint("TOPLEFT", 4, -34)
    frame.panel:SetPoint("BOTTOMRIGHT", -4, 4)
    local saved = type(BattleBuddyDB) == "table" and BattleBuddyDB.windowView
    Window.SelectView(views[saved] and saved or "teams")
    frame:SetScript("OnShow", Window.RefreshTabs)
    if BattleBuddyPetList then BattleBuddyPetList.Mount(frame.pets) end
    if BattleBuddyTeamsPanel then BattleBuddyTeamsPanel.Mount(frame.panel) end
    if BattleBuddyQueuePanel then BattleBuddyQueuePanel.Mount(frame.panel) end
end

function Window.Show()
    if InCombat() or changing or not PetJournal or not CollectionsJournal or not UIParent
        or not CollectionsJournal:IsShown() or not CreateFrame then return false end
    CreateWindow()
    changing = true
    PetJournal:Hide()
    changing = false
    local frame = Window.frame
    frame:SetParent(CollectionsJournal)
    frame:SetFrameLevel(CollectionsJournal:GetFrameLevel() + 600)
    -- A new parent puts the two buttons under the title bar again.
    for _, button in ipairs({ frame.close, frame.cog }) do button:SetFrameLevel(frame.TitleContainer:GetFrameLevel() + 10) end
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", CollectionsJournal, "BOTTOMLEFT", -10, -5)
    frame:SetAttribute("window-active", true)
    HideArt()
    if Window.toggle then
        Window.toggle:SetChecked(false)
        Window.toggle:SetEnabled(true)
    end
    frame:Show()
    return true
end

local function JournalShown()
    if not changing and BattleBuddyConfig and BattleBuddyConfig.GetSetting
        and BattleBuddyConfig.GetSetting("journalWindow") then Window.Show() end
end

local function RegisterDevViews()
    if registeredDev or not BattleBuddyDev or not BattleBuddyDev.RegisterView then return end
    for _, name in ipairs({ "teams", "queue" }) do
        BattleBuddyDev.RegisterView("window-" .. name, function()
            if InCombat() or not SetCollectionsJournalShown or not COLLECTIONS_JOURNAL_TAB_INDEX_PETS then return false end
            SetCollectionsJournalShown(true, COLLECTIONS_JOURNAL_TAB_INDEX_PETS)
            if not Window.Show() then return false end
            Window.SelectView(name)
            if name == "teams" and BattleBuddyTeamsPanel then BattleBuddyTeamsPanel.SetPreview(true) end
            return true
        end, function()
            if not InCombat() and HideUIPanel and CollectionsJournal then HideUIPanel(CollectionsJournal) end
        end, function() return Window.IsActive() and Window.view == name end)
    end
    registeredDev = true
end

local function Checkbox(parent)
    local button = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    button:SetSize(24, 24)
    button.label = Theme.Text(button, "GameFontNormal")
    button.label:SetPoint("LEFT", button, "RIGHT", 0, 0)
    button.label:SetText("BattleBuddy")
    button:SetChecked(false)
    return button
end

local function Attach()
    RegisterDevViews()
    if attached or InCombat() or not CreateFrame or not PetJournal or not PetJournalSummonButton
        or not CollectionsJournal or not hooksecurefunc then return end
    attached = true
    Window.toggle = Checkbox(PetJournal)
    Window.toggle:SetPoint("LEFT", PetJournalSummonButton, "RIGHT", 0, -1)
    Window.toggle:SetScript("OnClick", function(self) SetJournalWindow(self:GetChecked()) end)
    hooksecurefunc(PetJournal, "Show", JournalShown)
    hooksecurefunc(PetJournal, "Hide", function() if not changing then Window.Hide() end end)
    hooksecurefunc(PetJournal, "SetShown", function(_, shown)
        if changing then return end
        if shown then JournalShown() else Window.Hide() end
    end)
    CollectionsJournal:HookScript("OnShow", function()
        if PetJournal:IsShown() then JournalShown() end
    end)
    CollectionsJournal:HookScript("OnHide", function()
        if InCombat() then RestoreArt(); return end
        local active = Window.IsActive()
        Window.Hide()
        if active then
            changing = true
            PetJournal:Show()
            changing = false
        end
    end)
    if PetJournal:IsShown() then JournalShown() end
end

if BattleBuddyQueue then BattleBuddyQueue.onChange = Window.RefreshTabs end
if CreateFrame then
    Window.events = CreateFrame("Frame")
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        Window.events:RegisterEvent(event)
    end
    Window.events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            RestoreArt()
            if Window.toggle then Window.toggle:SetEnabled(false) end
        elseif event == "PLAYER_REGEN_ENABLED" then
            if Window.toggle then Window.toggle:SetEnabled(true) end
            Attach()
            if PetJournal and CollectionsJournal and PetJournal:IsShown() and CollectionsJournal:IsShown() then
                JournalShown()
            else
                Window.Hide()
            end
        else
            Attach()
        end
    end)
end
RegisterDevViews()
if EventUtil and EventUtil.ContinueOnAddOnLoaded then
    EventUtil.ContinueOnAddOnLoaded("Blizzard_Collections", Attach)
end
