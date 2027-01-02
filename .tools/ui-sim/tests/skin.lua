local K = BBSim
local Theme = BattleBuddyTheme

--- Stands in for EllesmereUI: like the original it hides every texture lying directly on a frame it gets.
local function Ellesmere(omit)
    local faded, calls, looks = {}, {}, nil
    local accent, panel = { 0.1, 0.8, 0.6 }, { 0.08, 0.09, 0.1, 1 }
    local function Fade(frame)
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "Texture" then faded[region] = faded[region] or region:GetAlpha(); region:SetAlpha(0) end
        end
    end
    local S = { apiVersion = 4, OnLooksChanged = function(fn) looks = fn end,
        GetAccentColor = function() return unpack(accent) end, GetPanelColor = function() return unpack(panel) end }
    for _, name in ipairs({ "Shell", "CloseButton", "Panel", "Button", "EditBox", "Checkbox", "ScrollBar", "Font", "FadeRegions" }) do
        if name ~= omit then
            S[name] = function(object)
                calls[name] = calls[name] or {}
                calls[name][object] = true
                if name ~= "Font" and name ~= "ScrollBar" then Fade(object) end
            end
        end
    end
    local colors = {}
    for key, value in pairs(Theme.colors) do colors[key] = { unpack(value) } end
    K.Later(function()
        Theme.skin = nil
        for key, value in pairs(colors) do for i = 1, 3 do Theme.colors[key][i] = value[i] end end
        for region, alpha in pairs(faded) do region:SetAlpha(alpha) end
        Theme.Repaint()
    end)
    local name
    BattleBuddySkin.Register({ RegisterSkin = function(addon, apply) name = addon; apply(S) end })
    K.Equal("BattleBuddy", name, "the registered name")
    return { got = function(kind, object) return calls[kind] ~= nil and calls[kind][object] == true end,
        change = function(r, g, b) accent = { r, g, b }; looks() end }
end

K.Test("EllesmereUI gets every control, also of windows opened later", function()
    local frame = K.Open("teams")
    local ui = Ellesmere()
    K.True(ui.got("Shell", frame) and ui.got("CloseButton", frame.close), "the window was not handed over")
    K.True(ui.got("Button", frame.strip.findBattle) and ui.got("Button", frame.strip.xpMore), "the buttons were not handed over")
    K.True(ui.got("EditBox", BattleBuddyTeamsPanel.frame.search), "the search was not handed over")
    K.True(ui.got("ScrollBar", BattleBuddyTeamsPanel.frame.scrollBar), "the scroll bar was not handed over")
    K.True(ui.got("Font", frame.strip.hint), "the texts were not handed over")
    local late = Theme.Window(nil, 200, 100, "Late")
    local button, check = Theme.Button(late, "Late button", 90), Theme.Check(late, "Late check")
    K.True(ui.got("Shell", late) and ui.got("Button", button) and ui.got("Checkbox", check), "a later window was not handed over")
end)

K.Test("icons, signs and lines stay visible under EllesmereUI", function()
    local frame = K.Open("teams")
    Ellesmere()
    K.True(frame.strip.findBattle.icon:GetAlpha() > 0 and frame.cog.sign:GetAlpha() > 0, "a button lost its icon")
    local late = Theme.Window(nil, 200, 100, "Late")
    local line = Theme.Rule(late, 100, -40)
    K.True(line:GetParent() ~= late, "a line lies directly on the window")
    BattleBuddySkin.Kinds.window(late)
    K.True(line:GetAlpha() > 0 and line:IsShown(), "a line vanished")
end)

K.Test("EllesmereUI's colors are used and followed", function()
    local frame = K.Open("teams")
    local function Accent() return ("%.1f %.1f %.1f"):format(frame.tabs.teams.label:GetTextColor()) end
    local before = Accent()
    local ui = Ellesmere()
    K.Equal("0.1 0.8 0.6", Accent(), "the accent")
    ui.change(0.9, 0.2, 0.3)
    K.Equal("0.9 0.2 0.3", Accent(), "the accent after a change")
    K.True(before ~= Accent(), "the accent did not change")
end)

K.Test("fields keep their sign and show the focus, and Blizzard's panel does not shine through", function()
    local frame = K.Open("teams")
    local ui = Ellesmere()
    K.True(ui.got("FadeRegions", frame.Bg), "Blizzard's panel stays behind the window")
    K.True(BattleBuddyTeamsPanel.frame.search.searchIcon:GetAlpha() > 0, "the search lost its magnifier")
    local late = Theme.Window(nil, 200, 100, "Late")
    local edit = Theme.Edit(late, 120)
    K.True(not edit.focus:IsShown(), "a field shows the focus without having it")
    edit:GetScript("OnEditFocusGained")(edit)
    K.True(edit.focus:IsShown() and edit.focus:GetAlpha() > 0, "the focused field does not stand out")
    edit:GetScript("OnEditFocusLost")(edit)
    K.True(not edit.focus:IsShown(), "the focus mark stays")
end)

K.Test("without an interface addon a field shows the focus with its edge only", function()
    local edit = Theme.Edit(Theme.Window(nil, 200, 100, "Plain"), 120)
    edit:GetScript("OnEditFocusGained")(edit)
    K.True(not edit.focus:IsShown(), "a bar is added to Blizzard's look")
    edit:GetScript("OnEditFocusLost")(edit)
end)

K.Test("headings and titles follow EllesmereUI's accent", function()
    local frame = K.Open("teams")
    Ellesmere()
    local function Color(text) return ("%.1f %.1f %.1f"):format(text:GetTextColor()) end
    K.Equal("0.1 0.8 0.6", Color(frame.TitleText), "the window title")
    K.Equal("0.1 0.8 0.6", Color(BattleBuddyPetList.frame.title), "the heading of the pet list")
    K.Equal("0.1 0.8 0.6", Color(frame.stage.name), "the name of the loaded team")
end)

K.Test("a missing or failing EllesmereUI function leaves Blizzard's look", function()
    K.Open("teams")
    Ellesmere("Checkbox")
    K.True(Theme.Check(UIParent, "Plain"), "a checkbox needs EllesmereUI")
    BattleBuddySkin.Register(nil)
    BattleBuddySkin.Register({})
end)

K.Test("the main window has a name but no Escape entry of its own", function()
    local frame = K.Open()
    K.Equal(frame, _G[frame:GetName() or ""], "the named window")
    for _, name in ipairs(UISpecialFrames) do K.True(name ~= frame:GetName(), "Escape hides the protected window by itself") end
end)
