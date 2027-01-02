BattleBuddySkin = {}

local Skin = BattleBuddySkin
local Theme = BattleBuddyTheme
local S

--- A skin that fails must not take the window with it.
local function Call(name, ...)
    if S and type(S[name]) == "function" then xpcall(S[name], geterrorhandler(), ...) end
end

Skin.Kinds = {
    window = function(frame)
        Call("Shell", frame)
        Call("FadeRegions", frame.Bg)
        Call("CloseButton", frame.close)
    end,
    well = function(frame) Call("Panel", frame, { inset = true }) end,
    button = function(button) Call("Button", button) end,
    edit = function(edit)
        Call("EditBox", edit)
        if edit.searchIcon then edit.searchIcon:SetAlpha(1) end
    end,
    check = function(check) Call("Checkbox", check) end,
    scrollbar = function(bar) Call("ScrollBar", bar) end,
    text = function(text) Call("Font", text) end,
}

local function Set(key, r, g, b)
    local color = Theme.colors[key]
    color[1], color[2], color[3] = math.min(r, 1), math.min(g, 1), math.min(b, 1)
end

local function Colors()
    if type(S.GetAccentColor) ~= "function" or type(S.GetPanelColor) ~= "function" then return end
    local r, g, b = S.GetAccentColor()
    local pr, pg, pb = S.GetPanelColor()
    if not (r and g and b and pr and pg and pb) then return end
    Set("accent", r, g, b)
    Set("window", pr, pg, pb)
    Set("panel", pr * 0.7, pg * 0.7, pb * 0.7)
    for key, lift in pairs({ row = 0.03, group = 0.07, hover = 0.12, line = 0.16 }) do Set(key, pr + lift, pg + lift, pb + lift) end
    Set("picked", pr * 0.6 + r * 0.17, pg * 0.6 + g * 0.17, pb * 0.6 + b * 0.17)
    Theme.Repaint()
end

--- Hands BattleBuddy's controls to EllesmereUI's function for other addons. Its options can turn that off.
function Skin.Register(ui)
    if type(ui) ~= "table" or type(ui.RegisterSkin) ~= "function" then return end
    ui.RegisterSkin("BattleBuddy", function(toolbox)
        S = toolbox
        Theme.SetSkin(function(kind, object) Skin.Kinds[kind](object) end)
        Colors()
        if type(S.OnLooksChanged) == "function" then S.OnLooksChanged(Colors) end
    end)
end

Skin.Register(EllesmereUI)
