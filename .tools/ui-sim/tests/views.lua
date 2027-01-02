local K = BBSim

local function Close()
    BattleBuddySaveTeamDialog.Close()
    BattleBuddyBattlePanel.HidePreview()
    if BattleBuddyBattleStats.preview then BattleBuddyBattleStats.preview:Hide() end
    BattleBuddyEnemyAbilities.HidePreview()
    BattleBuddyAutoLoad.Cancel()
    K.CloseJournal()
end

local function Window(view)
    return function()
        K.True(BattleBuddyWindow.IsActive(), "the window is not up")
        if view then K.Equal(view, BattleBuddyWindow.view, "the selected view") end
    end
end

local function Drawn(frame, text)
    K.True(frame and frame:IsVisible(), "nothing is shown")
    local left, bottom, width, height = frame:GetRect()
    K.True(width and width > 0 and height > 0, "it has no size")
    K.True(left >= -1 and bottom >= -1 and left + width <= UIParent:GetWidth() + 1
        and bottom + height <= UIParent:GetHeight() + 1, "it is off the screen")
    if text then K.Sees(frame, text) end
end

local SHOWS = {
    ["window-teams"] = Window("teams"),
    ["window-queue"] = Window("queue"),
    ["window-loadout"] = Window(),
    ["window-pets"] = Window(),
    ["save-team-dialog"] = function() Drawn(BattleBuddySaveTeamDialog.frame, "Edit team") end,
    ["battle-panel"] = function() Drawn(BattleBuddyBattlePanel.preview, "Pass") end,
    ["battle-stats"] = function() Drawn(BattleBuddyBattleStats.preview, "1363/1400") end,
    ["battle-enemy-abilities"] = function() Drawn(BattleBuddyEnemyAbilities.preview) end,
    ["autoload-prompt"] = function() Drawn(BattleBuddyAutoLoad.frame, "Preview team") end,
}

local function DevTools(on)
    SlashCmdList.BATTLEBUDDY(on and "dev on" or "dev off")
end

K.Test("every dev view shows on its own", function()
    DevTools(true)
    K.Later(function() DevTools(false) end)
    local seen = 0
    for _, name in ipairs(BattleBuddyDev.Views()) do
        local check = SHOWS[name]
        K.True(check, "no simulator check for the view " .. name)
        Close()
        SlashCmdList.BATTLEBUDDY("dev " .. name)
        K.Pump(1)
        local ok, err = pcall(check)
        K.True(ok, name .. ": " .. tostring(err))
        seen = seen + 1
    end
    for name in pairs(SHOWS) do seen = seen - 1 end
    K.Equal(0, seen, "views checked and views expected")
    Close()
end)

K.Test("a shots run steps through every view and puts them away", function()
    DevTools(true)
    K.Later(function() DevTools(false) end)
    K.Later(Close)
    local lines, captured = {}, 0
    K.True(BattleBuddyDev.RunShots({
        print = function(line) lines[#lines + 1] = line end,
        capture = function() captured = captured + 1 end,
    }), "the run did not start")
    for _ = 1, 60 do
        if lines[#lines] == "BattleBuddy shots: done" then break end
        K.Pump(1)
    end
    local all = table.concat(lines, "\n")
    K.Equal("BattleBuddy shots: done", lines[#lines], "the run's end")
    K.True(not all:find("error", 1, true), all)
    K.Equal(#BattleBuddyDev.Views(), captured, "pictures taken")
    for name, frame in pairs({
        dialog = BattleBuddySaveTeamDialog.frame, ["battle panel"] = BattleBuddyBattlePanel.preview,
        ["battle stats"] = BattleBuddyBattleStats.preview, ["enemy abilities"] = BattleBuddyEnemyAbilities.preview,
        ["auto load prompt"] = BattleBuddyAutoLoad.frame, journal = CollectionsJournal,
    }) do
        K.True(not frame:IsShown(), "the " .. name .. " was left open")
    end
end)

K.Test("the battle panel preview has Autobattle and binding off and opens its battle data", function()
    K.Later(BattleBuddyBattlePanel.HidePreview)
    K.True(BattleBuddyBattlePanel.ShowPreview(), "the preview did not open")
    local preview = BattleBuddyBattlePanel.preview
    K.True(not preview.auto:IsEnabled() and not preview.bind:IsEnabled(), "the preview can act")
    K.True(not preview.dataView:IsShown(), "the battle data starts open")
    preview.data:Click()
    K.Pump()
    K.Sees(preview, "Preview: public battle facts appear here", "the preview")
end)
