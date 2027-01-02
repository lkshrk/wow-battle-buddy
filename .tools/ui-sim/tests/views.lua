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

K.Test("the auto load prompt steps through its teams and cancels", function()
    DevTools(true)
    K.Later(function() DevTools(false) end)
    K.Later(Close)
    SlashCmdList.BATTLEBUDDY("dev autoload-prompt")
    K.Pump()
    local prompt = BattleBuddyAutoLoad.frame
    for _, step in ipairs({ { ">", "Another preview team", "2 / 2" }, { "<", "Preview team", "1 / 2" } }) do
        K.Button(prompt, step[1]):Click()
        K.Pump()
        K.Sees(prompt, step[2], "the prompt")
        K.Sees(prompt, step[3], "the prompt")
    end
    K.Button(prompt, "Cancel"):Click()
    K.Pump()
    K.True(not prompt:IsShown(), "Cancel left the prompt open")
end)

K.Test("the Pet Journal panel lists encounters while the window is off", function()
    local window = K.Open()
    K.Later(function()
        if BattleBuddyWindow.toggle:IsVisible() and not BattleBuddyWindow.toggle:GetChecked() then
            BattleBuddyWindow.toggle:Click()
        end
    end)
    window.cog:OpenMenu()
    K.Pump()
    K.Choose("Show Blizzard's pet journal")
    SlashCmdList.BATTLEBUDDY("")
    K.Pump()
    local surface = BattleBuddyPetJournalSurface
    local panel = surface.frame
    K.True(panel:IsVisible(), "the panel is not shown")
    K.Equal(PetJournal, panel:GetParent(), "the panel's parent")
    K.Sees(panel, "Encounter content", "the panel")
    local first = surface.rows[1]
    K.True(first:IsShown() and first.encounterID, "no encounter is listed")
    local label = first.label:GetText()
    first:Click()
    K.Pump()
    K.Sees(panel, label .. "\n", "the panel's detail text")
    K.Type(surface.search, "no such encounter")
    K.True(not first:IsShown(), "the search left rows")
    K.Type(surface.search, "")
    K.True(first:IsShown(), "clearing the search brought nothing back")
    for _, expected in ipairs({ "Available", "Supported", "All" }) do
        surface.filterButton:Click()
        K.Equal(expected, surface.filterButton:GetText(), "the filter")
    end
    panel:Hide()
    surface.opener:Click()
    K.True(panel:IsShown(), "the button did not reopen the panel")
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
