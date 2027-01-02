local sourceRoot = (... or ".")

local function AssertEqual(actual, expected)
    if actual ~= expected then
        error(("expected %s, got %s"):format(tostring(expected), tostring(actual)), 2)
    end
end

local Frames = dofile(sourceRoot .. "/tests/support/frames.lua")
Frames.Reset()
Frames.Install()
Frames.AllowUnknownMethods()
local combat, attributes = false, 0
local secureExecution = false
local originalCreate = Frames.Create
local function HasSecureChild(frame)
    if frame.template and frame.template:find("Secure") then return true end
    for _, child in ipairs(frame.children) do
        if HasSecureChild(child) then return true end
    end
    return false
end
local function AssertMutable(frame)
    if combat and not secureExecution and HasSecureChild(frame) then error("protected frame mutation in combat") end
end
local function Enhance(frame)
    frame.alpha, frame.enabled, frame.checked = 1, true, false
    function frame:SetAlpha(value) self.alpha = value end
    function frame:GetAlpha() return self.alpha end
    function frame:GetObjectType() return self.frameType end
    function frame:IsObjectType(kind) return self.frameType == kind end
    function frame:GetRegions()
        local regions = {}
        for _, child in ipairs(self.children) do
            if child.frameType == "Texture" or child.frameType == "FontString" then regions[#regions + 1] = child end
        end
        return unpack(regions)
    end
    function frame:SetEnabled(value) self.enabled = not not value end
    function frame:Enable() self.enabled = true end
    function frame:Disable() self.enabled = false end
    function frame:IsEnabled() return self.enabled end
    function frame:SetChecked(value) self.checked = not not value end
    function frame:GetChecked() return self.checked end
    function frame:SetText(value) self.text = tostring(value) end
    function frame:SetAttribute(key, value)
        AssertEqual(combat, false)
        attributes = attributes + 1
        self.attributes = self.attributes or {}
        self.attributes[key] = value
    end
    function frame:GetAttribute(key) return self.attributes and self.attributes[key] end
    function frame:SetFrameRef(key, value)
        self.frameRefs = self.frameRefs or {}
        self.frameRefs[key] = value
    end
    function frame:GetFrameRef(key) return self.frameRefs and self.frameRefs[key] end
    function frame:CreateMaskTexture(name, layer) return self:CreateTexture(name, layer) end
    function frame:AddMaskTexture(mask) self.mask = mask end
    function frame:SetAtlas(value) self.atlas = value end
    function frame:SetDesaturated(value) self.desaturated = value end
    function frame:SetVertexColor(...) self.vertexColor = { ... } end
    function frame:SetTexCoord(...) self.texCoord = { ... } end
    function frame:SetCooldown(...) self.cooldown = { ... } end
    function frame:Clear() self.cooldown = nil end
    function frame:SetDrawEdge(value) self.drawEdge = value end
    function frame:SetHideCountdownNumbers(value) self.hideCountdown = value end
    function frame:SetNormalTexture(value) self.normalTexture = value end
    function frame:SetPushedTexture(value) self.pushedTexture = value end
    function frame:SetHighlightTexture(value) self.highlightTexture = value end
    function frame:SetDisabledTexture(value) self.disabledTexture = value end
    function frame:SetNormalFontObject(value) self.normalFont = value end
    function frame:SetHighlightFontObject(value) self.highlightFont = value end
    function frame:SetDisabledFontObject(value) self.disabledFont = value end
    function frame:RegisterForClicks(...) self.clicks = { ... } end
    function frame:SetMotionScriptsWhileDisabled(value) self.motionWhenDisabled = value end
    function frame:SetID(value) self.id = value end
    function frame:GetID() return self.id end
    function frame:LockHighlight() self.lockedHighlight = true end
    function frame:UnlockHighlight() self.lockedHighlight = false end
    local show, hide = frame.Show, frame.Hide
    function frame:Show()
        AssertMutable(self)
        local changed = not self.shown
        show(self)
        if changed then Frames.Fire(self, "OnShow") end
    end
    function frame:Hide()
        AssertMutable(self)
        local changed = self.shown
        hide(self)
        if changed then Frames.Fire(self, "OnHide") end
    end
    function frame:SetShown(value) if value then self:Show() else self:Hide() end end
    local setParent = frame.SetParent
    function frame:SetParent(parent) AssertMutable(self); setParent(self, parent) end
    return frame
end
Frames.Create = function(...) return Enhance(originalCreate(...)) end
CreateFrame = function(kind, name, parent, template)
    local frame = Frames.Create(kind, name, parent, template)
    if template and template:find("DefaultPanelFlatTemplate") then
        frame.TitleContainer = Frames.Create("Frame", nil, frame)
        frame.TitleContainer.TitleText = frame.TitleContainer:CreateFontString()
    end
    if template and template:find("CheckButton") then frame.Text = frame:CreateFontString(nil, "OVERLAY") end
    if kind == "DropdownButton" then
        function frame:SetupMenu(generator)
            self.menu = generator
        end
    end
    return frame
end
UIParent = CreateFrame("Frame", "UIParent")
CollectionsJournal = CreateFrame("Frame", "CollectionsJournal", UIParent)
CollectionsJournal:SetFrameLevel(12)
CollectionsJournal.TabContainer = CreateFrame("Frame", nil, CollectionsJournal)
CollectionsJournal.TabContainer.MountsTab = CreateFrame("Button", "CollectionsJournalTab1", CollectionsJournal.TabContainer)
issecretvalue = function() return false end
canaccessvalue = function() return true end
dofile(sourceRoot .. "/BattleBuddy/Compatibility.lua")
CollectionsJournal.NineSlice = CreateFrame("Frame", nil, CollectionsJournal)
CollectionsJournal.BorderFrame = CreateFrame("Frame", nil, CollectionsJournal)
CollectionsJournal.TitleContainer = CreateFrame("Frame", nil, CollectionsJournal)
CollectionsJournal.PortraitContainer = CreateFrame("Frame", nil, CollectionsJournal)
CollectionsJournal.CloseButton = CreateFrame("Button", nil, CollectionsJournal)
CollectionsJournal.CloseButton:EnableMouse(true)
CollectionsJournal.NineSlice:SetAlpha(0.7)
CollectionsJournal.BorderFrame:SetAlpha(0.6)
local backdrop = CollectionsJournal:CreateTexture(nil, "BACKGROUND")
backdrop:SetAlpha(0.8)
PetJournal = CreateFrame("Frame", "PetJournal", CollectionsJournal)
PetJournalSummonButton = CreateFrame("Button", "PetJournalSummonButton", PetJournal)
PetJournal:Hide()
InCombatLockdown = function() return combat end
local stateDrivers = {}
RegisterStateDriver = function(frame, state, condition)
    AssertEqual(state, "combat")
    AssertEqual(condition, "[combat] combat; peace")
    stateDrivers[#stateDrivers + 1] = frame
end
hooksecurefunc = function(object, method, callback)
    local original = object[method]
    object[method] = function(...)
        local result = original(...)
        callback(...)
        return result
    end
end
HideUIPanel = function(frame) frame:Hide() end
local loadCollections
EventUtil = { ContinueOnAddOnLoaded = function(name, callback)
    AssertEqual(name, "Blizzard_Collections")
    loadCollections = callback
end }
local views = {}
BattleBuddyDev = nil
COLLECTIONS_JOURNAL_TAB_INDEX_PETS = 2
SetCollectionsJournalShown = function(shown, tab)
    AssertEqual(shown, true)
    AssertEqual(tab, 2)
    CollectionsJournal:Show()
    PetJournal:Show()
end
BattleBuddyDB = { settingOverrides = {} }
dofile(sourceRoot .. "/BattleBuddy/Config.lua")
AssertEqual(BattleBuddyConfig.GetSetting("journalWindow"), true)
AssertEqual(BattleBuddyConfig.SetSetting("journalWindow", false), true)
AssertEqual(BattleBuddyDB.settingOverrides.journalWindow, false)
AssertEqual(BattleBuddyConfig.SetSetting("journalWindow", true), true)
AssertEqual(BattleBuddyDB.settingOverrides.journalWindow, nil)
dofile(sourceRoot .. "/BattleBuddy/Theme.lua")
UISpecialFrames = {}
local function Part(height)
    return { Mount = function(parent)
        local part = CreateFrame("Frame", nil, parent, "SecureActionButtonTemplate")
        part:SetSize(984, height)
        return part
    end }
end
BattleBuddyTopStrip, BattleBuddyStage = Part(38), Part(200)
local queued = 2
BattleBuddyQueue = { Count = function(store) AssertEqual(store, BattleBuddyDB); return queued end }
dofile(sourceRoot .. "/BattleBuddy/Window.lua")
loadCollections()
local Window = BattleBuddyWindow
AssertEqual(next(views), nil)
BattleBuddyDev = { RegisterView = function(name, show, hide, isShown)
    AssertEqual(type(show), "function")
    AssertEqual(type(hide), "function")
    AssertEqual(type(isShown), "function")
    views[name] = { show = show, hide = hide, isShown = isShown }
end }
Frames.Fire(Window.events, "OnEvent", "ADDON_LOADED", "BattleBuddy")
PetJournal:Show()
AssertEqual(Window.IsActive(), true)
Frames.AssertShown(PetJournal, false)
local frame = Window.frame
Frames.AssertSize(frame, 1000, 656)
AssertEqual(frame:GetParent(), CollectionsJournal)
AssertEqual(frame:GetFrameLevel(), 612)
AssertEqual(frame:GetNumPoints(), 1)
Frames.AssertAnchor(frame, 1, { "BOTTOMLEFT", CollectionsJournal, "BOTTOMLEFT", -10, -5 })
AssertEqual(#UISpecialFrames, 0)
AssertEqual(Window.view, "teams")
Frames.AssertText(frame.tabs.queue, "Leveling queue (2)")
for name, tab in pairs(frame.tabs) do
    Frames.Fire(tab, "OnClick")
    AssertEqual(Window.view, name)
    AssertEqual(BattleBuddyDB.windowView, name)
    for other, otherTab in pairs(frame.tabs) do AssertEqual(otherTab.selected, other == name) end
end
AssertEqual(Window.SelectView("options"), false)
Window.SelectView("teams")
queued = 3
BattleBuddyQueue.onChange()
Frames.AssertText(frame.tabs.queue, "Leveling queue (3)")
local entries = {}
local opened = 0
BattleBuddyConfig.OpenSettings = function() opened = opened + 1 end
frame.cog.menu(nil, { CreateButton = function(_, label, action) entries[label] = action end })
entries.Settings()
AssertEqual(opened, 1)
AssertEqual(backdrop:GetAlpha(), 0)
AssertEqual(CollectionsJournal.NineSlice:GetAlpha(), 0)
for _, key in ipairs({ "TitleContainer", "PortraitContainer", "CloseButton" }) do
    AssertEqual(CollectionsJournal[key]:GetAlpha(), 0)
end
AssertEqual(CollectionsJournal.CloseButton.mouseEnabled, false)
entries["Show Blizzard's pet journal"]()
AssertEqual(Window.IsActive(), false)
AssertEqual(frame:GetParent(), UIParent)
Frames.AssertShown(PetJournal, true)
AssertEqual(BattleBuddyDB.settingOverrides.journalWindow, false)
AssertEqual(backdrop:GetAlpha(), 0.8)
AssertEqual(CollectionsJournal.NineSlice:GetAlpha(), 0.7)
for _, key in ipairs({ "TitleContainer", "PortraitContainer", "CloseButton" }) do
    AssertEqual(CollectionsJournal[key]:GetAlpha(), 1)
end
AssertEqual(CollectionsJournal.CloseButton.mouseEnabled, true)
AssertEqual(CollectionsJournal.BorderFrame:GetAlpha(), 0.6)
PetJournal:Hide()
PetJournal:Show()
AssertEqual(Window.IsActive(), false)
Frames.AssertAnchor(Window.toggle, 1, { "LEFT", PetJournalSummonButton, "RIGHT", 0, -1 })
Window.toggle:SetChecked(true)
Frames.Fire(Window.toggle, "OnClick")
AssertEqual(Window.IsActive(), true)
AssertEqual(BattleBuddyDB.settingOverrides.journalWindow, nil)
PetJournal:Hide()
AssertEqual(Window.IsActive(), false)
PetJournal:SetShown(true)
AssertEqual(Window.IsActive(), true)
PetJournal:SetShown(false)
AssertEqual(Window.IsActive(), false)
PetJournal:Show()
AssertEqual(Window.IsActive(), true)
CollectionsJournal:Hide()
AssertEqual(Window.IsActive(), false)
AssertEqual(backdrop:GetAlpha(), 0.8)
CollectionsJournal:Show()
AssertEqual(Window.IsActive(), true)
combat = true
local beforeCombatAttributes = attributes
for _, driver in ipairs(stateDrivers) do
    local snippet = driver:GetAttribute("_onstate-combat")
    local handler = assert(loadstring("return function(self, newstate) " .. snippet .. " end"))()
    secureExecution = true
    handler(driver, "combat")
    secureExecution = false
end
Frames.Fire(Window.events, "OnEvent", "PLAYER_REGEN_DISABLED")
AssertEqual(Window.IsActive(), false)
Frames.AssertShown(PetJournal, true)
AssertEqual(Window.toggle:IsEnabled(), false)
Frames.Fire(Window.events, "OnEvent", "PLAYER_LOGIN")
Window.Show()
AssertEqual(attributes, beforeCombatAttributes)
combat = false
Frames.Fire(Window.events, "OnEvent", "PLAYER_REGEN_ENABLED")
AssertEqual(Window.IsActive(), true)
AssertEqual(Window.toggle:IsEnabled(), true)
AssertEqual(Window.Hide(), true)
AssertEqual(Window.IsActive(), false)
AssertEqual(frame:GetParent(), UIParent)
AssertEqual(backdrop:GetAlpha(), 0.8)
AssertEqual(Window.Show(), true)
AssertEqual(Window.IsActive(), true)
Frames.Fire(frame.close, "OnClick")
Frames.AssertShown(CollectionsJournal, false)
AssertEqual(Window.IsActive(), false)
AssertEqual(Window.Show(), false)
CollectionsJournal:Show()
PetJournal:Show()
combat = true
for _, driver in ipairs(stateDrivers) do
    local handler = assert(loadstring("return function(self, newstate) " .. driver:GetAttribute("_onstate-combat") .. " end"))()
    secureExecution = true
    handler(driver, "combat")
    secureExecution = false
end
Frames.Fire(Window.events, "OnEvent", "PLAYER_REGEN_DISABLED")
PetJournal:Hide()
combat = false
Frames.Fire(Window.events, "OnEvent", "PLAYER_REGEN_ENABLED")
AssertEqual(Window.IsActive(), false)
AssertEqual(frame:GetParent(), UIParent)
Frames.AssertShown(PetJournal, false)
AssertEqual(Window.toggle:IsEnabled(), true)
PetJournal:Show()
AssertEqual(Window.IsActive(), true)
AssertEqual(type(views["window-teams"]), "table")
AssertEqual(type(views["window-queue"]), "table")
views["window-queue"].show()
AssertEqual(Window.view, "queue")
AssertEqual(views["window-queue"].isShown(), true)
AssertEqual(views["window-teams"].isShown(), false)
views["window-queue"].hide()
AssertEqual(Window.IsActive(), false)
print("window_test.lua: passed")
