local K = BBSim
local Theme = BattleBuddyTheme

--- Stands in for ElvUI: like the original it empties textures, and draws its own look on the frame itself.
local function Elv(options)
    options = options or {}
    local faded, calls, register = {}, {}, nil
    local private = { skins = { blizzard = { enable = true, collections = options.collections ~= false } } }
    local function Backdrop(frame)
        frame.elvLook = frame:CreateTexture(nil, "BACKGROUND")
    end
    local S = { AddCallbackForAddon = function(_, addon, name, apply, _, _, _, check) register = { addon, name, apply, check } end }
    for _, name in ipairs({ "HandlePortraitFrame", "HandleCloseButton", "HandleButton", "HandleCheckBox",
        "HandleTrimScrollBar" }) do
        if name ~= options.omit then
            S[name] = function(self, object, extra)
                K.True(self == S and extra == nil, name .. " got unexpected arguments")
                if name == "HandleCloseButton" then object:SetHitRectInsets(6, 6, 7, 7) end
                if name == options.fail then
                    if object.cross then object.cross:SetTexture(nil) end
                    error("ElvUI changed", 0)
                end
                calls[name] = calls[name] or {}
                calls[name][object] = true
                if name ~= "HandleTrimScrollBar" then Backdrop(object) end
            end
        end
    end
    local E = { private = private, media = { rgbvaluecolor = { 0.1, 0.5, 0.9 }, backdropfadecolor = { 0.06, 0.06, 0.06, 0.8 } },
        GetModule = function(_, name) return name == "Skins" and S or nil end, UpdateMedia = function() end }
    local colors = {}
    for key, value in pairs(Theme.colors) do colors[key] = { unpack(value) } end
    K.Later(function()
        Theme.skin = nil
        for key, value in pairs(colors) do for i = 1, 3 do Theme.colors[key][i] = value[i] end end
        for region, alpha in pairs(faded) do region:SetAlpha(alpha) end
        Theme.Repaint()
    end)
    Theme.EachHanded(function(kind, object)
        if kind == "edit" then
            object.SetTemplate = function(field) calls.SetTemplate = calls.SetTemplate or {}; calls.SetTemplate[field] = true; Backdrop(field) end
            K.Later(function() object.SetTemplate = nil end)
        end
        if object:GetObjectType() ~= "FontString" then
            for _, region in ipairs({ object:GetRegions() }) do
                if region:GetObjectType() == "Texture" then faded[region] = region:GetAlpha() end
            end
        end
    end)
    BattleBuddySkin.RegisterElvUI({ E })
    K.Equal("BattleBuddy", register[1], "the addon it waits for")
    if register[4]() then register[3]() end
    return { E = E, got = function(kind, object) return calls[kind] ~= nil and calls[kind][object] == true end }
end

local function Accent() return ("%.1f %.1f %.1f"):format(unpack(Theme.colors.accent)) end

K.Test("ElvUI gets every control, also of windows opened later", function()
    local frame = K.Open("teams")
    local ui = Elv()
    K.True(ui.got("HandlePortraitFrame", frame) and ui.got("HandleCloseButton", frame.close), "the window was not handed over")
    K.True(ui.got("HandleButton", frame.strip.findBattle), "the buttons were not handed over")
    K.True(ui.got("SetTemplate", BattleBuddyTeamsPanel.frame.search), "the search was not handed over")
    K.True(ui.got("HandleTrimScrollBar", BattleBuddyTeamsPanel.frame.scrollBar), "the scroll bar was not handed over")
    local late = Theme.Window(nil, 200, 100, "Late")
    local button, check = Theme.Button(late, "Late button", 90), Theme.Check(late, "Late check")
    K.True(ui.got("HandlePortraitFrame", late) and ui.got("HandleButton", button) and ui.got("HandleCheckBox", check),
        "a later window was not handed over")
end)

K.Test("ElvUI's look replaces ours, and icons and signs stay", function()
    local frame = K.Open("teams")
    Elv()
    local button = frame.strip.findBattle
    K.Equal(0, button.art:GetAlpha(), "our button art")
    K.Equal(1, button.elvLook:GetAlpha(), "ElvUI's button")
    K.True(button.icon:GetAlpha() > 0 and frame.cog.sign:GetAlpha() > 0, "a button lost its icon")
    K.True(BattleBuddyTeamsPanel.frame.search.searchIcon:GetAlpha() > 0, "the search lost its magnifier")
    button:GetScript("OnEnter")(button)
    K.Equal(0, button.art:GetAlpha(), "our button art under the mouse")
    button:GetScript("OnLeave")(button)
    K.Equal(1, BattleBuddyTeamsPanel.frame.search.elvLook:GetAlpha(), "ElvUI's field")
end)

K.Test("under ElvUI, windows over the main one are solid", function()
    local frame = K.Open("teams")
    Elv()
    local late = Theme.Window(nil, 200, 100, "Late")
    K.Equal(1, late.customBackdropAlpha, "the small window's background")
    K.Equal(nil, frame.customBackdropAlpha, "the main window's background")
end)

K.Test("ElvUI's colors are used and followed", function()
    K.Open("teams")
    local ui = Elv()
    K.Equal("0.1 0.5 0.9", Accent(), "the accent")
    K.Equal("0.06", ("%.2f"):format(Theme.colors.window[1]), "the window color")
    ui.E.media.rgbvaluecolor = { 0.9, 0.2, 0.3 }
    ui.E:UpdateMedia()
    K.Equal("0.9 0.2 0.3", Accent(), "the accent after a change")
end)

K.Test("ElvUI's Collections switch turns its look off for BattleBuddy too", function()
    local frame = K.Open("teams")
    local before = Accent()
    local ui = Elv({ collections = false })
    K.True(not ui.got("HandlePortraitFrame", frame) and Theme.skin == nil, "the window was skinned")
    K.Equal(before, Accent(), "the accent")
end)

K.Test("a control keeps our look when ElvUI's function is missing or fails", function()
    local frame = K.Open("teams")
    Elv({ omit = "HandleButton" })
    K.Equal(1, frame.strip.findBattle.art:GetAlpha(), "the art without ElvUI's function")
end)

K.Test("a failing ElvUI function does not leave an invisible button", function()
    local errors = 0
    K.Stub(_G, "geterrorhandler", function() return function() errors = errors + 1 end end)
    local frame = K.Open("teams")
    Elv({ fail = "HandleButton" })
    K.Equal(1, frame.strip.findBattle.art:GetAlpha(), "the art after an error")
    K.True(errors > 0, "the error was swallowed")
end)

K.Test("under ElvUI the whole close button takes the click, and it survives a failure", function()
    K.Open("teams")
    Elv()
    local late = Theme.Window(nil, 200, 100, "Late")
    K.Equal("0 0 0 0", ("%d %d %d %d"):format(late.close:GetHitRectInsets()), "the insets")
    Theme.skin = nil
    K.Stub(_G, "geterrorhandler", function() return function() end end)
    Elv({ fail = "HandleCloseButton" })
    late = Theme.Window(nil, 200, 100, "Later")
    K.Equal("uitools-icon-close", late.close.cross:GetAtlas(), "the cross after an error")
end)

K.Test("the frame ElvUI puts behind the journal does not show through", function()
    K.CloseJournal()
    local back = CreateFrame("Frame", nil, CollectionsJournal)
    K.Stub(CollectionsJournal, "backdrop", back)
    K.Later(function() back:Hide() end)
    K.Open("teams")
    K.True(not back:IsVisible() or back:GetAlpha() == 0, "the journal's frame lies behind our window")
end)

K.Test("only the first of two interface addons skins BattleBuddy", function()
    local frame = K.Open("teams")
    Elv()
    local asked
    BattleBuddySkin.Register({ RegisterSkin = function(_, apply)
        apply({ Button = function() asked = true end, GetAccentColor = function() return 1, 0, 0 end,
            GetPanelColor = function() return 1, 0, 0 end })
    end })
    K.True(not asked, "a second look was put on top")
    K.Equal("0.1 0.5 0.9", Accent(), "the accent")
    K.True(frame:IsShown(), "the window closed")
end)

K.Test("without ElvUI nothing happens", function()
    BattleBuddySkin.RegisterElvUI(nil)
    BattleBuddySkin.RegisterElvUI({})
    BattleBuddySkin.RegisterElvUI({ { GetModule = function() end } })
    K.True(Theme.skin == nil, "a skin without an interface addon")
end)
