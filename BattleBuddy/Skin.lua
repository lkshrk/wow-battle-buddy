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

local function Palette(r, g, b, pr, pg, pb)
    if not (r and g and b and pr and pg and pb) then return end
    Set("accent", r, g, b)
    Set("window", pr, pg, pb)
    Set("panel", pr * 0.7, pg * 0.7, pb * 0.7)
    for key, lift in pairs({ row = 0.03, group = 0.07, hover = 0.12, line = 0.16 }) do Set(key, pr + lift, pg + lift, pb + lift) end
    Set("picked", pr * 0.6 + r * 0.17, pg * 0.6 + g * 0.17, pb * 0.6 + b * 0.17)
    Theme.Repaint()
end

local function Colors()
    if type(S.GetAccentColor) ~= "function" or type(S.GetPanelColor) ~= "function" then return end
    local r, g, b = S.GetAccentColor()
    Palette(r, g, b, S.GetPanelColor())
end

--- Hands BattleBuddy's controls to EllesmereUI's function for other addons. Its options can turn that off.
function Skin.Register(ui)
    if type(ui) ~= "table" or type(ui.RegisterSkin) ~= "function" then return end
    ui.RegisterSkin("BattleBuddy", function(toolbox)
        if Theme.skin then return end
        S = toolbox
        Theme.SetSkin(function(kind, object) Skin.Kinds[kind](object) end)
        Colors()
        if type(S.OnLooksChanged) == "function" then S.OnLooksChanged(Colors) end
    end)
end

Skin.Register(EllesmereUI)

local elv, skins

--- Hides our art and lets ElvUI draw its own; if that fails, our art comes back.
local function Dress(object, draw, ...)
    if type(draw) ~= "function" then return end
    local hidden = {}
    for _, region in ipairs({ object:GetRegions() }) do
        if region:GetObjectType() == "Texture" and region ~= object.searchIcon then
            hidden[region] = { region:GetAlpha(), region:GetAtlas() }
            region:SetAlpha(0)
        end
    end
    if xpcall(draw, geterrorhandler(), ...) then return end
    for region, look in pairs(hidden) do
        region:SetAlpha(look[1])
        if look[2] then region:SetAtlas(look[2]) end
    end
    Theme.Repaint()
end

-- Texts need nothing: ElvUI changes the game's own fonts.
Skin.ElvKinds = {
    window = function(frame)
        -- The smaller windows lie over the main one, which would show through them.
        if frame ~= BattleBuddyMainWindow then frame.customBackdropAlpha = 1 end
        Dress(frame, skins.HandlePortraitFrame, skins, frame)
        Dress(frame.close, skins.HandleCloseButton, skins, frame.close)
        -- ElvUI shrinks the area for its bigger buttons.
        frame.close:SetHitRectInsets(0, 0, 0, 0)
    end,
    button = function(button) Dress(button, skins.HandleButton, skins, button) end,
    -- ElvUI's function for fields adds a frame that can cover the text.
    edit = function(edit) Dress(edit, edit.SetTemplate, edit) end,
    -- ElvUI reuses the tick's own texture, which must not stay hidden.
    check = function(check)
        if type(skins.HandleCheckBox) == "function" then xpcall(skins.HandleCheckBox, geterrorhandler(), skins, check) end
    end,
    scrollbar = function(bar)
        if type(skins.HandleTrimScrollBar) == "function" then xpcall(skins.HandleTrimScrollBar, geterrorhandler(), skins, bar) end
    end,
}

local function ElvColors()
    local accent, panel = elv.media and elv.media.rgbvaluecolor, elv.media and elv.media.backdropfadecolor
    if type(accent) == "table" and type(panel) == "table" then
        Palette(accent[1], accent[2], accent[3], panel[1], panel[2], panel[3])
    end
end

--- ElvUI's switch for its Collections skin also covers BattleBuddy, which replaces a part of that window.
local function ElvWanted()
    local blizzard = elv.private and elv.private.skins and elv.private.skins.blizzard
    return blizzard ~= nil and blizzard.enable == true and blizzard.collections == true
end

function Skin.RegisterElvUI(engine)
    local E = type(engine) == "table" and engine[1]
    if type(E) ~= "table" or type(E.GetModule) ~= "function" then return end
    local module = E:GetModule("Skins", true)
    if type(module) ~= "table" or type(module.AddCallbackForAddon) ~= "function" then return end
    elv, skins = E, module
    module:AddCallbackForAddon("BattleBuddy", "BattleBuddy", function()
        if Theme.skin then return end
        ElvColors()
        Theme.SetSkin(function(kind, object)
            if Skin.ElvKinds[kind] then Skin.ElvKinds[kind](object) end
        end)
        if type(E.UpdateMedia) == "function" then hooksecurefunc(E, "UpdateMedia", ElvColors) end
    end, nil, nil, nil, ElvWanted)
end

Skin.RegisterElvUI(ElvUI)
